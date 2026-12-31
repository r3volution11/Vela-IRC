// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// Tests scripts/ci-log.sh, which CI's test steps run through: it prints
// all of a command's output, in order, and exits with the command's code,
// however fast the command writes (#269), and stopping it stops the command.
//
//   node --test scripts/ci-log.test.mjs
//
// It needs zsh, so CI's Linux jobs can't run it; run it when you change
// ci-log.sh.

import { test } from 'node:test';
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { existsSync, mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const script = join(dirname(fileURLToPath(import.meta.url)), 'ci-log.sh');

// run: starts ci-log.sh with a log in a fresh folder and a zsh command.
// Resolves with its exit code, its signal, what it printed, the log, and
// the pid the command wrote to child.pid, if it wrote one.
function run(command, { onStart } = {}) {
  const dir = mkdtempSync(join(tmpdir(), 'ci-log-test-'));
  const log = join(dir, 'logs', 'out.log');
  return new Promise((resolve, reject) => {
    const child = spawn(script, [log, 'zsh', '-c', command], { cwd: dir });
    const printed = [];
    child.stdout.on('data', (chunk) => printed.push(chunk));
    child.on('error', reject);
    child.on('close', (code, signal) => {
      const pidFile = join(dir, 'child.pid');
      const result = {
        code, signal,
        printed: Buffer.concat(printed),
        log: readFileSync(log),
        childPid: existsSync(pidFile) ? Number(readFileSync(pidFile, 'utf8').trim()) : null,
      };
      rmSync(dir, { recursive: true, force: true });
      resolve(result);
    });
    onStart?.(child);
  });
}

test('prints all of a command that writes fast, in bursts, in order (#269)', async () => {
  // 15 bursts of 3 MB, each a different letter, so order shows too. The old
  // print_new (tail into head) stopped here with a broken pipe.
  const result = await run(
    'for i in {1..15}; do head -c 3000000 /dev/zero | tr "\\0" "\\\\$(( 140 + i ))"; sleep 0.1; done',
  );
  assert.equal(result.code, 0);
  assert.equal(result.log.length, 45_000_000);
  assert.ok(result.printed.equals(result.log), 'what it printed is the log, byte for byte');
});

test("exits with the command's code, after printing all of it", async () => {
  const result = await run('print one; print -u2 two; exit 3');
  assert.equal(result.code, 3);
  assert.equal(result.printed.toString(), 'one\ntwo\n');
  assert.equal(result.log.toString(), 'one\ntwo\n');
});

test('stopping it stops the command', async () => {
  const result = await run('print -r -- $$ > child.pid; while true; do print tick; sleep 0.1; done', {
    onStart(child) {
      setTimeout(() => child.kill('SIGTERM'), 1500);
    },
  });
  assert.ok(result.code === 143 || result.signal === 'SIGTERM', `ended by TERM (code ${result.code}, signal ${result.signal})`);
  assert.match(result.printed.toString(), /^(tick\n)+$/);
  assert.ok(result.childPid > 0, 'the command wrote its pid');
  assert.throws(() => process.kill(result.childPid, 0), { code: 'ESRCH' }, 'the command is gone');
});
