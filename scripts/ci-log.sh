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

zmodload zsh/system

"$@" > "$log" 2>&1 < /dev/null &
integer pid=$! code=0

# A background job doesn't get the shell's signals: pass them on. And if
# this script ends early, for any reason, the command ends with it, rather
# than running on with nothing printing it (#269).
trap 'kill -TERM $pid 2> /dev/null' INT TERM HUP
trap 'kill -0 $pid 2> /dev/null && kill -TERM $pid 2> /dev/null; true' EXIT

# One descriptor reads the log from start to end, so each call carries on
# where the last stopped, and no byte is skipped or printed twice.
exec {fd}< "$log"

# print_new: prints what the command wrote since the last call, up to the
# end of the file as it is now. No pipe here: a pipe that closed before its
# writer finished (tail into head, as it was) stopped the script (#269).
print_new() {
  local chunk
  while sysread -i $fd -s 65536 chunk; do
    print -rn -- "$chunk"
  done
  return 0
}

while kill -0 $pid 2> /dev/null; do
  print_new
  sleep 1
done
wait $pid || code=$?
print_new
exit $code
