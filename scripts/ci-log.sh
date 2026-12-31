#!/bin/zsh
# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

# Runs a command with its output going to a file, and prints the file as it
# grows, so the command never waits on whoever reads this script's output.
# CI's Mac jobs run their tests through it: when the runner stops reading a
# step's output for a while, a test writing to it straight would stop with
# it, and a test with a time limit would fail (#238, where VelaCoreTests
# froze for over a minute). Here only the printing waits; the command goes
# on writing to the file.
#
#   scripts/ci-log.sh <file> <command> [arguments…]
#   scripts/ci-log.sh build/logs/package-tests.log swift test --package-path Packages/VelaKit
#
# The output is printed about a second after it's written, all of it, in
# order, ending when the command does. The file keeps it too; it's made
# (with its folder) if it's missing, and emptied if it isn't.
#
# Options: --help. Exits with the command's exit code, or 2 for a missing
# argument. Stopping this script (a cancelled job, or a step's time limit)
# stops the command, and the script ends when it does.
set -euo pipefail
script="${0:A}"

usage() { sed -n '6,/^set -euo/p' "$script" | sed -e '$d' -e 's/^# \{0,1\}//'; }

case ${1:-} in
  -h|--help) usage; exit 0 ;;
  -*) print -u2 "ci-log: unknown option $1 (see --help)"; exit 2 ;;
esac
(( $# >= 2 )) || { print -u2 "ci-log: give a file and a command (see --help)"; exit 2; }

log=$1
shift
mkdir -p "${log:h}"
: > "$log"

"$@" > "$log" 2>&1 < /dev/null &
integer pid=$! printed=0 size=0 code=0

# A background job doesn't get the shell's signals: pass them on.
trap 'kill -TERM $pid 2> /dev/null' INT TERM HUP

# print_new: prints what the command wrote since the last call.
print_new() {
  size=$(stat -f %z "$log")
  (( size > printed )) || return 0
  # The file may have grown since it was measured. head then stops before tail
  # has finished, and tail's broken pipe mustn't end this script (and the job)
  # with the command still running: head has printed all that was measured.
  tail -c +$(( printed + 1 )) "$log" 2> /dev/null | head -c $(( size - printed )) || true
  printed=size
}

while kill -0 $pid 2> /dev/null; do
  print_new
  sleep 1
done
wait $pid || code=$?
print_new
exit $code
