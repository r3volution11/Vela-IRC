#!/bin/zsh
# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

# The local CI runner: runs each GitHub Actions job that asks for the
# vela-tart label in a throwaway Tart VM on this Mac, one job per VM, for the
# repository ctl.sh install recorded (Vela's, or a contributor's own fork).
#
#   scripts/ci-runner/host.sh             # what the launchd agent runs (ctl.sh install)
#   scripts/ci-runner/host.sh --dry-run   # one look at the queue: what it would start or cancel
#
# --dry-run says what the runner would do with the repository's queue right
# now, and does none of it: it starts no VM, cancels no run and leaves the
# repository's variables alone.
#
# Every 30 seconds it looks for queued jobs that want the label. For one, it
# clones the base image (vela-ci) into a VM named vela-ci-job-…, boots it with
# no window and no sound, asks GitHub for a just-in-time runner configuration,
# which is good for one job, and hands it to the VM's runner on tart exec's
# standard input. When the job ends, fails or runs out of time, when nothing
# picks it up within 10 minutes, or when this script is stopped, the VM is
# stopped and deleted, and the runner unregistered.
#
# What it never does:
# - put the gh token, a secret or Config/*.xcconfig in a VM: the VM gets only
#   the one-job configuration, which is never written to disk or printed;
# - run a fork's job: while a queued job from a fork asks for the label, no VM
#   starts and that run is cancelled, and a VM that got one anyway is stopped;
# - run more CI VMs than ci_max_vms (1), a second only while no other VM runs,
#   or more than two macOS VMs in all, Apple's limit (it waits instead);
# - stop or delete a VM it didn't make (theirs all start with vela-ci-job-).
#
# On start it switches local CI on (the LOCAL_CI repository variable), then
# writes a heartbeat (LOCAL_CI_HEARTBEAT) every 5 minutes. The workflows send
# the Mac jobs to GitHub's runners when the heartbeat is more than 15 minutes
# old, as when this Mac sleeps. A clean stop (SIGTERM, which launchd sends at
# logout and on `ctl.sh off`) switches it off.
#
# Settings: the top of scripts/lib/ci-runner.zsh, overridden by
# ~/Library/Application Support/vela-ci/settings.zsh. It logs to standard
# output (the launchd agent sends that to ~/Library/Logs/vela-ci/host.log), and
# each job's VM to ~/Library/Logs/vela-ci/jobs/<VM name>.log.
#
# Needs tart, gh (logged in, with the repo scope, as an admin of the
# repository) and jq. Exit codes: 0 stopped; 1 something it needs is missing
# (the repository too: ctl.sh install records it); 2 bad option.
set -euo pipefail

script="${0:A}"
cd "${0:A:h}/.."
source lib/ci-runner.zsh
zmodload zsh/datetime
# Where Homebrew puts tart, gh and jq, after what PATH has already (launchd's
# PATH, from ctl.sh's plist, is this list).
typeset -U path
path+=(/opt/homebrew/bin /usr/local/bin /usr/bin /bin /usr/sbin /sbin)

usage() { sed -n '6,/^set -euo/p' "$script" | sed -e '$d' -e 's/^# \{0,1\}//'; }

# ---------------------------------------------------------------------------
# One job's VM (host.sh --vm <name>, which the loop below starts).

vm_name=""
vm_log=""
vm_phase_file=""
integer vm_runner_id=0 vm_tart_pid=0 vm_exec_pid=0 vm_started=0
jit=""

vm_phase() { print -r -- "$1" > "$vm_phase_file"; }

vm_cleanup() {
  local code=$?
  trap - EXIT INT TERM HUP
  set +e
  jit=""
  (( vm_exec_pid )) && kill $vm_exec_pid 2> /dev/null
  if (( vm_tart_pid )); then
    tart stop "$vm_name" --timeout 20 > /dev/null 2>&1
    kill $vm_tart_pid 2> /dev/null
    wait $vm_tart_pid 2> /dev/null
  fi
  ci_delete_vm "$vm_name"
  # GitHub removes a one-job runner after its job; this is for one that never got a job.
  (( vm_runner_id )) && ci_gh -X DELETE "repos/$ci_repo/actions/runners/$vm_runner_id" > /dev/null 2>&1
  rm -f "$vm_phase_file"
  ci_log "$vm_name: VM deleted, $(( EPOCHSECONDS - vm_started )) s after it was cloned (exit $code)"
  exit $code
}

vm_fail() { ci_log "$vm_name: $1"; exit 1; }

# vm_check_job: the job this VM's runner took must be the repository's own.
vm_check_job() {
  local line="" run repo job job_name
  for _ in {1..6}; do
    line=$(ci_job_of_runner "$vm_name" | head -1)
    [[ -n $line ]] && break
    sleep 5
  done
  if [[ -z $line ]]; then
    ci_log "$vm_name: couldn't find its job on GitHub to check it; going on"
    return 0
  fi
  read -r run repo job job_name <<< "$line"
  if ! ci_trusted "$repo"; then
    ci_gh -X POST "repos/$ci_repo/actions/runs/$run/cancel" > /dev/null 2>&1 || true
    vm_fail "took \"$job_name\" from $repo, not $ci_repo: stopped it and cancelled run $run"
  fi
  ci_log "$vm_name: running \"$job_name\", https://github.com/$ci_repo/actions/runs/$run/job/$job"
}

vm_main() {
  # What it says goes in its job's log (standard output) and, through file
  # descriptor 3, in the host's log as well.
  ci_log() {
    local line="$(date '+%Y-%m-%d %H:%M:%S') $*"
    print -r -- "$line"
    { print -r -- "$line" >&3 } 2> /dev/null || true
  }
  vm_name=$1
  vm_log="$ci_logs/jobs/$vm_name.log"
  vm_phase_file="$ci_support/state/$vm_name"
  vm_started=$EPOCHSECONDS
  trap vm_cleanup EXIT
  trap 'exit 143' INT TERM HUP
  vm_phase booting

  tart clone "$ci_base" "$vm_name" || vm_fail "couldn't clone $ci_base"
  tart set "$vm_name" --cpu $ci_cpu --memory $ci_memory --random-mac
  local -a net=()
  case $ci_softnet in
    on) net=(--net-softnet) ;;
    auto) ci_softnet_ready && net=(--net-softnet) ;;
  esac
  ci_log "$vm_name: booting (${ci_cpu} CPUs, $(( ci_memory / 1024 )) GB${net:+, Softnet})"
  tart run "$vm_name" --no-graphics --no-audio --no-clipboard "${net[@]}" > "$vm_log.tart" 2>&1 &
  vm_tart_pid=$!
  until tart exec "$vm_name" /usr/bin/true > /dev/null 2>&1; do
    kill -0 $vm_tart_pid 2> /dev/null || vm_fail "the VM stopped while booting (see $vm_log.tart)"
    (( EPOCHSECONDS - vm_started < 300 )) || vm_fail "the VM didn't boot in 5 minutes"
    sleep 3
  done
  ci_log "$vm_name: booted in $(( EPOCHSECONDS - vm_started )) s"

  # The runner's configuration for one job. It stays in this process's memory
  # and reaches the VM's runner only through tart exec's standard input.
  local -a reply
  reply=("${(@f)$(ci_gh -X POST "repos/$ci_repo/actions/runners/generate-jitconfig" \
    -f name="$vm_name" -F runner_group_id=1 -f work_folder=_work \
    -f 'labels[]=self-hosted' -f 'labels[]=macOS' -f 'labels[]=ARM64' -f "labels[]=$ci_label" \
    --jq '.runner.id, .encoded_jit_config')}") || vm_fail "GitHub refused a runner configuration"
  (( ${#reply} == 2 )) || vm_fail "GitHub's runner configuration wasn't what was expected"
  vm_runner_id=${reply[1]}
  jit=${reply[2]}
  reply=()

  print -r -- "$jit" | tart exec -i "$vm_name" /bin/zsh -c \
    'IFS= read -r ACTIONS_RUNNER_INPUT_JITCONFIG; export ACTIONS_RUNNER_INPUT_JITCONFIG; cd ~/actions-runner && exec ./run.sh' &
  vm_exec_pid=$!
  jit=""
  # Keep the Mac from sleeping while a job runs (not the display).
  caffeinate -i -w $vm_exec_pid &!
  vm_phase waiting

  integer ready=$EPOCHSECONDS picked=0
  while kill -0 $vm_exec_pid 2> /dev/null; do
    if (( ! picked )) && grep -q 'Running job:' "$vm_log" 2> /dev/null; then
      picked=1
      vm_phase running
      vm_check_job
    fi
    if (( ! picked && EPOCHSECONDS - ready >= ci_pickup_limit )); then
      ci_log "$vm_name: no job came in $(( ci_pickup_limit / 60 )) minutes"
      exit 0
    fi
    (( EPOCHSECONDS - vm_started < ci_job_limit )) \
      || vm_fail "still running after $(( ci_job_limit / 60 )) minutes: stopped it"
    sleep 10 & wait $! || true
  done
  local -i code=0
  wait $vm_exec_pid || code=$?
  vm_exec_pid=0
  ci_log "$vm_name: the runner finished (exit $code): $(grep -o 'Job .* completed with result: .*' "$vm_log" | tail -1)"
  exit $code
}

# ---------------------------------------------------------------------------
# The loop.

typeset -gA workers      # VM name → its host.sh --vm process
typeset -gA run_stamp    # run id → its updated_at when last looked at
typeset -gA run_queued   # run id → its queued jobs that want the label, then
typeset -ga untrusted_runs
integer queued_trusted=0 stopping=0 spawned=0 last_beat=0
host_tag=${(L)$(hostname -s)}
host_tag=${host_tag//[^a-z0-9]/-}

preflight() {
  local missing=""
  local tool
  for tool in tart gh jq; do
    command -v $tool > /dev/null || missing+=" $tool"
  done
  [[ -z $missing ]] || { ci_log "missing:$missing"; return 1; }
  [[ -n $ci_repo ]] || { ci_log "no repository recorded: scripts/ci-runner/ctl.sh install"; return 1; }
  gh auth status --hostname github.com > /dev/null 2>&1 || { ci_log "gh isn't logged in (gh auth login)"; return 1; }
  tart get "$ci_base" > /dev/null 2>&1 \
    || { ci_log "no base image \"$ci_base\": build it with scripts/ci-runner/build-image.sh"; return 1; }
}

clean_leftovers() {
  local name id runner state
  for name in ${(f)"$(ci_our_vms)"}; do
    ci_log "deleting a VM left from before: $name"
    ci_delete_vm "$name"
  done
  while read -r id runner state; do
    [[ $runner == ${ci_prefix}${host_tag}-* && $state == offline ]] || continue
    ci_gh -X DELETE "repos/$ci_repo/actions/runners/$id" > /dev/null 2>&1 \
      && ci_log "unregistered a runner left from before: $runner"
  done < <(ci_runners 2> /dev/null)
  rm -f "$ci_support/state/"*(N)
}

# reap: forgets the job VMs that are done; true when one was.
reap() {
  local name
  integer finished=0
  for name in ${(k)workers}; do
    kill -0 ${workers[$name]} 2> /dev/null && continue
    wait ${workers[$name]} 2> /dev/null || true
    unset "workers[$name]"
    finished+=1
  done
  (( finished ))
}

# How many of this runner's VMs are still waiting for a job (booting, or
# listening), so a queued job isn't given two.
waiting_workers() {
  local name
  integer n=0
  for name in ${(k)workers}; do
    [[ $(cat "$ci_support/state/$name" 2> /dev/null) == running ]] || n+=1
  done
  print $n
}

# can_start: is there room for another CI VM?
can_start() {
  integer mine=${#workers} ours others
  read -r ours others <<< "$(ci_running_counts)"
  (( ours > mine )) && mine=ours
  (( mine < ci_max_vms )) || return 1
  (( mine + others < ci_vm_limit )) || return 1
  (( mine == 0 || others == 0 ))
}

# scan_queue: counts the queued jobs that want the label, in queued_trusted
# (the repository's own) and untrusted_runs (runs from forks). A run's jobs
# are looked at again only when the run changed or had such jobs last time.
scan_queue() {
  local id stamp repo run_status
  local -A seen
  integer count
  queued_trusted=0
  untrusted_runs=()
  for run_status in queued in_progress; do
    while IFS=$'\t' read -r id stamp repo; do
      [[ -n $id ]] || continue
      seen[$id]=1
      if [[ ${run_stamp[$id]:-} != "$stamp" || ${run_queued[$id]:-0} != 0 ]]; then
        count=$(ci_gh "repos/$ci_repo/actions/runs/$id/jobs?filter=latest&per_page=100" \
          --jq "[.jobs[] | select(.status == \"queued\" and (.labels | index(\"$ci_label\")))] | length" 2> /dev/null) \
          || continue
        run_stamp[$id]=$stamp
        run_queued[$id]=$count
      fi
      (( run_queued[$id] > 0 )) || continue
      if ci_trusted "$repo"; then
        queued_trusted+=run_queued[$id]
      else
        untrusted_runs+=($id)
      fi
    done < <(ci_gh "repos/$ci_repo/actions/runs?status=$run_status&per_page=50" \
      --jq '.workflow_runs[] | [.id, .updated_at, (.head_repository.full_name // "")] | @tsv' 2> /dev/null)
  done
  for id in ${(k)run_stamp}; do
    (( ${+seen[$id]} )) || unset "run_stamp[$id]" "run_queued[$id]"
  done
}

spawn() {
  local name="${ci_prefix}${host_tag}-$(strftime %Y%m%d-%H%M%S $EPOCHSECONDS)-$(( ++spawned ))"
  "$script" --vm "$name" 3>&1 >> "$ci_logs/jobs/$name.log" 2>&1 &
  # Quoted: zsh stores an unquoted $! in an array element as the text "$!".
  workers[$name]="$!"
  ci_log "$name: starting, for $queued_trusted queued job(s)"
}

prune_logs() {
  local -a old
  old=("$ci_logs"/jobs/*.log(Nom[101,-1]))
  (( ${#old} )) && rm -f -- "${old[@]}" "${^old[@]}.tart"
  return 0
}

stop_all() {
  local name
  ci_log "stopping"
  if ci_set_var LOCAL_CI off; then ci_log "LOCAL_CI off: the Mac jobs go to GitHub's runners"; fi
  for name in ${(k)workers}; do
    ci_log "$name: stopping its job (re-run it from GitHub)"
    kill -TERM ${workers[$name]} 2> /dev/null || true
  done
  for name in ${(k)workers}; do
    wait ${workers[$name]} 2> /dev/null || true
  done
  ci_log "stopped"
}

host_main() {
  mkdir -p "$ci_logs/jobs" "$ci_support/state"
  if ! preflight; then
    # launchd starts this again when it fails: not more than every 5 minutes.
    sleep 300
    exit 1
  fi
  ci_log "starting for $ci_repo: base $ci_base, label $ci_label, up to $ci_max_vms VM(s) of $ci_cpu CPUs and $(( ci_memory / 1024 )) GB"
  clean_leftovers
  prune_logs
  trap 'stopping=1' INT TERM HUP
  if ci_set_var LOCAL_CI on; then ci_log "LOCAL_CI on: same-repository pull requests' Mac jobs come here"; fi
  integer last_scan=0
  while (( ! stopping )); do
    if (( EPOCHSECONDS - last_beat >= ci_heartbeat_every )); then
      if ci_set_var LOCAL_CI_HEARTBEAT $EPOCHSECONDS; then last_beat=$EPOCHSECONDS; else ci_log "couldn't write the heartbeat"; fi
    fi
    # Look at the queue every ci_poll seconds, and as soon as a job VM is done.
    if ! reap && (( EPOCHSECONDS - last_scan < ci_poll )); then
      sleep 5 & wait $! || true
      continue
    fi
    last_scan=$EPOCHSECONDS
    if can_start; then
      scan_queue
      if (( ${#untrusted_runs} )); then
        local id
        for id in $untrusted_runs; do
          ci_log "run $id is from a fork and asks for $ci_label: cancelling it, and starting no VM while it's queued"
          ci_gh -X POST "repos/$ci_repo/actions/runs/$id/cancel" > /dev/null 2>&1 || true
        done
      elif (( queued_trusted > $(waiting_workers) )); then
        spawn
        prune_logs
      fi
    fi
  done
  stop_all
}

# host.sh --dry-run: one look at the queue, and what the loop would do with
# it. It starts, cancels and switches nothing.
host_dry_run() {
  local tool
  for tool in gh jq; do
    command -v $tool > /dev/null || { ci_log "missing: $tool"; exit 1; }
  done
  [[ -n $ci_repo ]] || { ci_log "no repository recorded: scripts/ci-runner/ctl.sh install"; exit 1; }
  ci_log "dry run for $ci_repo: it starts no VM, cancels no run and sets no variable"
  scan_queue
  local id
  for id in $untrusted_runs; do
    ci_log "would cancel run $id: it isn't from $ci_repo, and asks for $ci_label"
  done
  if (( ${#untrusted_runs} )); then
    ci_log "would start no VM while those are queued"
  elif (( ! queued_trusted )); then
    ci_log "no queued job from $ci_repo asks for $ci_label"
  elif command -v tart > /dev/null && can_start; then
    ci_log "would start a VM for $queued_trusted queued job(s) from $ci_repo"
  else
    ci_log "$queued_trusted queued job(s) from $ci_repo would wait for room for a VM"
  fi
}

case "${1:-}" in
  -h|--help) usage; exit 0 ;;
  --dry-run) host_dry_run ;;
  --vm)
    [[ -n ${2:-} && $2 == $ci_prefix* ]] || { print -u2 "--vm needs a name that starts with $ci_prefix"; exit 2; }
    vm_main "$2" ;;
  "") host_main ;;
  *) print -u2 -r -- "unknown option: $1 (see --help)"; exit 2 ;;
esac
