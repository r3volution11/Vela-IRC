# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

# Shared by scripts/ci-runner/host.sh, ctl.sh and build-image.sh (sourced,
# not run): the settings of the local CI runner, its GitHub calls and its
# bookkeeping of VMs. See scripts/ci-runner/README.md.
#
# Every GitHub call goes through gh, which reads its own token from the
# keychain each time: nothing here holds, prints or saves a token.

# The repository whose pull requests run here: Vela's own on the maintainer's
# Mac, a contributor's fork on theirs. ctl.sh install records it in
# $ci_support/repo (read below) once gh's account is an admin of it.
typeset -g ci_repo=""

# Settings. ~/Library/Application Support/vela-ci/settings.zsh may set any
# of these (ctl.sh install writes it with the defaults, commented out).
typeset -g ci_base=vela-ci             # the image each job's VM is cloned from
typeset -g ci_label=vela-tart          # the runs-on label the workflows ask for
typeset -gi ci_max_vms=1               # CI VMs at once (1 or 2); a second only while no other VM runs
typeset -gi ci_cpu=8                   # each job VM's CPUs
typeset -gi ci_memory=16384            # and memory, in MB
typeset -gi ci_poll=30                 # seconds between looks at the queue
typeset -gi ci_heartbeat_every=300     # seconds between heartbeats (the workflows allow 15 minutes)
typeset -gi ci_job_limit=6000          # seconds a job's VM may live (the longest job's limit is 75 minutes)
typeset -gi ci_pickup_limit=600        # seconds a new runner waits for a job before it gives up
typeset -g ci_softnet=auto             # auto: isolate the VMs from the local network when Softnet can run

# Fixed names. The VMs and runners this makes all start with ci_prefix, and
# it never stops or deletes any other.
typeset -g ci_prefix=vela-ci-job-
typeset -g ci_agent=io.github.r3volution11.vela-ci
typeset -g ci_support="$HOME/Library/Application Support/vela-ci"
typeset -g ci_logs="$HOME/Library/Logs/vela-ci"
typeset -g ci_plist="$HOME/Library/LaunchAgents/$ci_agent.plist"
typeset -gi ci_vm_limit=2              # Apple's limit: macOS VMs running at once on one Mac

# ci_valid_repo <name>: is it an owner/name, and nothing else?
ci_valid_repo() { [[ $1 =~ '^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$' ]]; }

[[ -r "$ci_support/repo" ]] && ci_repo=$(< "$ci_support/repo")
ci_valid_repo "$ci_repo" || ci_repo=""
[[ -r "$ci_support/settings.zsh" ]] && source "$ci_support/settings.zsh"

ci_log() { print -r -- "$(date '+%Y-%m-%d %H:%M:%S') $*"; }

ci_gh() { gh api -H 'X-GitHub-Api-Version: 2022-11-28' "$@"; }

# ci_set_var <name> <value>: sets a repository variable (LOCAL_CI, LOCAL_CI_HEARTBEAT).
ci_set_var() { gh variable set "$1" --repo "$ci_repo" --body "$2" > /dev/null; }

# ci_get_var <name>: prints a repository variable, or nothing.
ci_get_var() { gh variable get "$1" --repo "$ci_repo" 2> /dev/null || true; }

# ci_origin_repo: the owner/name of this checkout's origin on GitHub, from
# its URL (git@github.com:…, https://github.com/…, ssh://git@github.com/…).
ci_origin_repo() {
  local url
  url=$(git remote get-url origin 2> /dev/null) || return 1
  url=${${url%/}%.git}
  [[ $url =~ '^(https://|ssh://)?([^@/]+@)?github\.com[:/]([^/]+/[^/]+)$' ]] || return 1
  ci_valid_repo "${match[3]}" || return 1
  print -r -- "${match[3]}"
}

# ci_repo_check <owner/name>: prints the repository's name as GitHub spells
# it, which is what the runs it lists say, when gh's account is an admin of
# it (registering runners and setting its variables take that); otherwise
# says why and fails.
ci_repo_check() {
  local name="" admin=""
  ci_valid_repo "$1" || { print -u2 -r -- "error: \"$1\" isn't a repository's owner/name"; return 1; }
  IFS=$'\t' read -r name admin < <(ci_gh "repos/$1" --jq '[.full_name, (.permissions.admin // false)] | @tsv' 2> /dev/null) || true
  [[ -n $name ]] || { print -u2 -r -- "error: GitHub has no repository $1 that gh's account can see"; return 1; }
  if [[ $admin != true ]]; then
    print -u2 -r -- "error: gh's account isn't an admin of $name, and the runner needs that. For your own fork: ctl.sh install --repo <you>/<fork>"
    return 1
  fi
  print -r -- "$name"
}

# ci_vms: every VM Tart has, one per line: "<name> <running|stopped>".
ci_vms() {
  tart list --format json | jq -r '.[] | "\(.Name) \(if .Running then "running" else "stopped" end)"'
}

# ci_running_counts: prints "<ours> <others>", the running VMs that are
# this runner's and the ones that aren't (agents' test VMs, say).
ci_running_counts() {
  local name state
  local -i ours=0 others=0
  while read -r name state; do
    [[ $state == running ]] || continue
    if [[ $name == $ci_prefix* ]]; then ours+=1; else others+=1; fi
  done < <(ci_vms)
  print -r -- "$ours $others"
}

# ci_our_vms: the names of this runner's VMs, running or not.
ci_our_vms() {
  local name state
  while read -r name state; do
    [[ $name == $ci_prefix* ]] && print -r -- "$name"
  done < <(ci_vms)
  return 0
}

# ci_delete_vm <name>: stops and deletes one of this runner's VMs.
ci_delete_vm() {
  [[ $1 == $ci_prefix* ]] || { ci_log "refusing to delete $1: not one of the runner's VMs"; return 1; }
  tart stop "$1" --timeout 20 > /dev/null 2>&1 || true
  tart delete "$1" > /dev/null 2>&1 || true
}

# ci_softnet_ready: can Tart run Softnet (it must be setuid root)?
ci_softnet_ready() {
  local softnet
  softnet=$(command -v softnet 2> /dev/null) || return 1
  softnet=${softnet:A}
  [[ -u $softnet && $(stat -f %Su "$softnet") == root ]]
}

# ci_trusted <head repository>: is this run's code the repository's own?
# A fork's never runs on this Mac.
ci_trusted() { [[ $1 == "$ci_repo" ]]; }

# ci_runners: this runner's registrations on GitHub: "<id> <name> <status>".
ci_runners() {
  ci_gh "repos/$ci_repo/actions/runners?per_page=100" \
    --jq ".runners[] | select(.name | startswith(\"$ci_prefix\")) | \"\(.id) \(.name) \(.status)\""
}

# ci_job_of_runner <runner name>: the job a runner took, as
# "<run id> <head repository> <job id> <job name>", or nothing yet. A run
# whose other jobs are still queued is "queued" itself, so both are looked at.
ci_job_of_runner() {
  local run repo run_status
  for run_status in in_progress queued; do
    while read -r run repo; do
      ci_gh "repos/$ci_repo/actions/runs/$run/jobs?filter=latest&per_page=100" \
        --jq ".jobs[] | select(.runner_name == \"$1\") | \"$run $repo \(.id) \(.name)\"" 2> /dev/null || true
    done < <(ci_gh "repos/$ci_repo/actions/runs?status=$run_status&per_page=50" \
      --jq '.workflow_runs[] | "\(.id) \(.head_repository.full_name // "")"' 2> /dev/null)
  done
}
