#!/bin/zsh
# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

# Switches the local CI runner (scripts/ci-runner/host.sh) on and off, and
# says what it's doing.
#
#   scripts/ci-runner/ctl.sh install    # install the launchd agent and start it (local CI on)
#   scripts/ci-runner/ctl.sh install --repo <owner>/<name>   # for that repository, such as your fork
#   scripts/ci-runner/ctl.sh on         # start it again after `off`
#   scripts/ci-runner/ctl.sh off        # pull requests' Mac jobs go back to GitHub's runners
#   scripts/ci-runner/ctl.sh status     # the repository, the switch, the heartbeat, the VMs and the local jobs
#   scripts/ci-runner/ctl.sh logs       # follow the host's log (Control-C to stop)
#   scripts/ci-runner/ctl.sh logs last  # the newest job's log (or logs <VM name>)
#   scripts/ci-runner/ctl.sh uninstall  # off, and remove the agent, its copy of the scripts and the record
#
# The repository is the one whose pull requests run here: Vela's on the
# maintainer's Mac, your own fork on yours. install takes --repo, or else the
# one it recorded before, or else this checkout's origin; checks that gh's
# account is an admin of it; and records it in ~/Library/Application
# Support/vela-ci/repo, which every command here and the agent read. (An
# install from before the record existed served this checkout's origin.)
#
# install copies host.sh and scripts/lib/ci-runner.zsh to ~/Library/Application
# Support/vela-ci/app, so the agent keeps running whatever branch this
# checkout is on (run install again after changing them), writes
# ~/Library/LaunchAgents/io.github.r3volution11.vela-ci.plist, and starts it.
# It starts at every login after that, until `off`, which also keeps it from
# starting at login until `on`.
#
# The switch is the LOCAL_CI repository variable. The agent sets it on when it
# starts and off when it stops cleanly; `off` sets it off first, so new runs go
# to GitHub at once, then stops the agent, which deletes any job VM (that job
# fails: re-run it). Jobs already queued for this Mac stay queued until it's
# back on; `off` lists them, with the commands that move them to GitHub.
#
# Needs tart, gh (logged in, an admin of the repository) and jq. Exit codes: 0
# done; 1 failed; 2 bad option.
set -euo pipefail

script="${0:A}"
cd "${0:A:h}/.."
source lib/ci-runner.zsh
zmodload zsh/datetime

usage() { sed -n '6,/^set -euo/p' "$script" | sed -e '$d' -e 's/^# \{0,1\}//'; }
fail() { print -u2 -r -- "error: $1"; exit 1; }

domain="gui/$UID"
app="$ci_support/app"

# The repository: what install recorded, else this checkout's origin.
if [[ -z $ci_repo ]]; then ci_repo=$(ci_origin_repo) || ci_repo=""; fi

need_repo() {
  [[ -n $ci_repo ]] || fail "which repository? scripts/ci-runner/ctl.sh install --repo <owner>/<name>"
}

loaded() { launchctl print "$domain/$ci_agent" > /dev/null 2>&1; }

# Stops the agent and waits until it's gone: it deletes any job VM as it stops.
unload() {
  loaded || return 0
  launchctl bootout "$domain/$ci_agent" 2> /dev/null || true
  integer waited=0
  while loaded && (( waited < 150 )); do
    sleep 1
    waited+=1
  done
}

agent_pid() { launchctl print "$domain/$ci_agent" 2> /dev/null | awk '$1 == "pid" { print $3; exit }'; }

need_tools() {
  local tool
  for tool in tart gh jq; do
    command -v $tool > /dev/null || fail "$tool isn't installed (see scripts/ci-runner/README.md)"
  done
  gh auth status --hostname github.com > /dev/null 2>&1 || fail "gh isn't logged in: gh auth login"
}

write_plist() {
  mkdir -p "${ci_plist:h}" "$ci_logs"
  cat > "$ci_plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>$ci_agent</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/zsh</string>
    <string>$app/ci-runner/host.sh</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
  <key>KeepAlive</key>
  <dict>
    <key>SuccessfulExit</key>
    <false/>
  </dict>
  <key>ThrottleInterval</key>
  <integer>60</integer>
  <key>ExitTimeOut</key>
  <integer>120</integer>
  <key>StandardOutPath</key>
  <string>$ci_logs/host.log</string>
  <key>StandardErrorPath</key>
  <string>$ci_logs/host.log</string>
  <key>EnvironmentVariables</key>
  <dict>
    <key>PATH</key>
    <string>/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>
  </dict>
</dict>
</plist>
PLIST
  plutil -lint "$ci_plist" > /dev/null
}

write_settings() {
  local file="$ci_support/settings.zsh"
  [[ -e $file ]] && return 0
  mkdir -p "$ci_support"
  cat > "$file" <<'SETTINGS'
# Settings for the local CI runner (scripts/ci-runner). Uncomment to change
# one, then: scripts/ci-runner/ctl.sh off && scripts/ci-runner/ctl.sh on
#
# ci_max_vms=1        # CI VMs at once: 2 runs a second job while no other VM is running
# ci_cpu=8            # each job VM's CPUs
# ci_memory=16384     # and memory, in MB
# ci_softnet=auto     # auto | on | off: keep job VMs off the local network (Softnet, set up as in the README)
# ci_base=vela-ci     # the base image (scripts/ci-runner/build-image.sh)
SETTINGS
}

start_agent() {
  launchctl enable "$domain/$ci_agent"
  if loaded; then
    launchctl kickstart "$domain/$ci_agent"
  else
    launchctl bootstrap "$domain" "$ci_plist"
  fi
}

# The runs with jobs that want this Mac: "<run id> <job status> <job name> <branch>".
local_jobs() {
  local id branch run_status
  for run_status in queued in_progress; do
    while IFS=$'\t' read -r id branch; do
      ci_gh "repos/$ci_repo/actions/runs/$id/jobs?filter=latest&per_page=100" \
        --jq ".jobs[] | select((.labels | index(\"$ci_label\")) and .status != \"completed\") | \"$id \(.status) \(.name) ($branch)\"" 2> /dev/null || true
    done < <(ci_gh "repos/$ci_repo/actions/runs?status=$run_status&per_page=50" \
      --jq '.workflow_runs[] | [.id, .head_branch] | @tsv' 2> /dev/null)
  done
}

# A note when CI's workflow isn't on in the repository. GitHub leaves a
# fork's workflows off until its owner turns them on in its Actions tab, and
# lists none of them until then.
note_workflow() {
  local state
  state=$(ci_gh "repos/$ci_repo/actions/workflows?per_page=100" \
    --jq '[.workflows[] | select(.path == ".github/workflows/ci.yml") | .state] | first // "missing"' 2> /dev/null) || return 0
  case $state in
    active) ;;
    missing) print -r -- "Note: GitHub lists no CI workflow in $ci_repo, as in a fork whose workflows are off. Turn them on in https://github.com/$ci_repo/actions, or no run reaches this Mac." ;;
    *) print -r -- "Note: CI's workflow is $state in $ci_repo. Turn it on in https://github.com/$ci_repo/actions, or no run reaches this Mac." ;;
  esac
}

cmd_install() {
  local repo=$ci_repo
  while (( $# )); do
    case "$1" in
      --repo)
        [[ -n ${2:-} ]] || { print -u2 -r -- "--repo needs <owner>/<name>"; exit 2; }
        repo=$2
        shift 2 ;;
      *) print -u2 -r -- "unknown option: $1 (see --help)"; exit 2 ;;
    esac
  done
  need_tools
  [[ -n $repo ]] || fail "this checkout's origin isn't on GitHub: scripts/ci-runner/ctl.sh install --repo <owner>/<name>"
  repo=$(ci_repo_check "$repo") || exit 1
  tart get "$ci_base" > /dev/null 2>&1 \
    || fail "there's no base image \"$ci_base\" yet: build it with scripts/ci-runner/build-image.sh"
  # Stopped first, an agent switches off the repository it was serving.
  unload
  mkdir -p "$app/ci-runner" "$app/lib" "$ci_logs/jobs" "$ci_support/state"
  print -r -- "$repo" > "$ci_support/repo"
  ci_repo=$repo
  install -m 755 ci-runner/host.sh "$app/ci-runner/host.sh"
  install -m 644 lib/ci-runner.zsh "$app/lib/ci-runner.zsh"
  write_settings
  write_plist
  start_agent
  print -r -- "Installed and started for $ci_repo. Local CI is on there; the log: scripts/ci-runner/ctl.sh logs"
  note_workflow
}

cmd_on() {
  [[ -f $ci_plist && -f $app/ci-runner/host.sh ]] || fail "not installed: scripts/ci-runner/ctl.sh install"
  if ! cmp -s ci-runner/host.sh "$app/ci-runner/host.sh" || ! cmp -s lib/ci-runner.zsh "$app/lib/ci-runner.zsh"; then
    print -r -- "Note: the installed scripts differ from this checkout's; ctl.sh install updates them."
  fi
  need_repo
  start_agent
  ci_set_var LOCAL_CI on
  print -r -- "Local CI is on for $ci_repo: its own pull requests' Mac jobs run here."
}

cmd_off() {
  need_repo
  ci_set_var LOCAL_CI off
  print -r -- "LOCAL_CI is off in $ci_repo: new runs' Mac jobs go to GitHub's runners."
  if loaded; then
    unload
    print -r -- "Stopped the agent; it won't start at login until: scripts/ci-runner/ctl.sh on"
  fi
  launchctl disable "$domain/$ci_agent"
  local jobs
  jobs=$(local_jobs)
  if [[ -n $jobs ]]; then
    print -r -- ""
    print -r -- "These jobs were waiting for this Mac or running on it:"
    print -r -- "$jobs" | sed 's/^/  run /'
    print -r -- "To move a run's jobs to GitHub's runners, cancel it, and once it shows as"
    print -r -- "cancelled, re-run its cancelled jobs (with LOCAL_CI off, they go to GitHub):"
    local id
    for id in ${(u)${(f)"$(print -r -- "$jobs" | awk '{ print $1 }')"}}; do
      print -r -- "  gh run cancel $id --repo $ci_repo   then   gh run rerun $id --failed --repo $ci_repo"
    done
  fi
}

cmd_status() {
  local value beat pid
  need_repo
  value=$(ci_get_var LOCAL_CI)
  beat=$(ci_get_var LOCAL_CI_HEARTBEAT)
  print -r -- "Repository: $ci_repo$([[ -f $ci_support/repo ]] || print " (this checkout's origin; install records it)")"
  print -r -- "LOCAL_CI:   ${value:-not set} (repository variable)"
  if [[ $beat == <-> ]]; then
    integer age=$(( EPOCHSECONDS - beat ))
    print -r -- "Heartbeat:  $(( age / 60 )) min $(( age % 60 )) s ago$( (( age < 900 )) || print ' (stale: the Mac jobs go to GitHub)')"
  else
    print -r -- "Heartbeat:  none"
  fi
  if loaded; then
    pid=$(agent_pid)
    print -r -- "Agent:      loaded${pid:+, running as pid $pid}"
  elif [[ -f $ci_plist ]]; then
    print -r -- "Agent:      installed, not running (ctl.sh on)"
  else
    print -r -- "Agent:      not installed (ctl.sh install)"
  fi
  print -r -- "Base image: $(tart get "$ci_base" --format json 2> /dev/null | jq -r '"\(.CPU) CPUs, \(.Memory / 1024) GB, \(.Size) GB on disk"' 2> /dev/null || print 'missing')"
  print -r -- "VMs:"
  local name state
  while read -r name state; do
    [[ $state == running || $name == $ci_prefix* ]] || continue
    print -r -- "  $name ($state)$([[ $name == $ci_prefix* ]] && print ', a CI job')"
  done < <(ci_vms)
  print -r -- "Jobs for this Mac:"
  local jobs
  jobs=$(local_jobs)
  print -r -- "${jobs:-none}" | sed 's/^/  /'
  if [[ -f $ci_logs/host.log ]]; then
    print -r -- "Log ($ci_logs/host.log):"
    tail -n 8 "$ci_logs/host.log" | sed 's/^/  /'
  fi
}

cmd_logs() {
  local which=${1:-}
  if [[ -z $which ]]; then
    exec tail -n 40 -F "$ci_logs/host.log"
  fi
  local file
  if [[ $which == last ]]; then
    local -a newest
    newest=("$ci_logs"/jobs/*.log(Nom[1]))
    (( ${#newest} )) || fail "no job logs yet"
    file=${newest[1]}
  else
    file="$ci_logs/jobs/$which.log"
  fi
  [[ -f $file ]] || fail "no log at $file"
  exec tail -n 80 -F "$file"
}

cmd_uninstall() {
  cmd_off
  rm -f "$ci_plist"
  rm -rf "$app" "$ci_support/state" "$ci_support/repo"
  launchctl enable "$domain/$ci_agent" 2> /dev/null || true
  print -r -- "Uninstalled. Kept: the base image (tart delete $ci_base), the logs ($ci_logs) and the settings ($ci_support/settings.zsh)."
}

case "${1:-}" in
  install) shift; cmd_install "$@" ;;
  on) cmd_on ;;
  off) cmd_off ;;
  status) cmd_status ;;
  logs) cmd_logs "${2:-}" ;;
  uninstall) cmd_uninstall ;;
  -h|--help) usage ;;
  "") usage; exit 2 ;;
  *) print -u2 -r -- "unknown command: $1 (see --help)"; exit 2 ;;
esac
