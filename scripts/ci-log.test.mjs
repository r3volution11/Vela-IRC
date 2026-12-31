// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// Tests for scripts/ci-log.sh, which CI's Mac jobs run their tests through:
// node --test scripts/ci-log.test.mjs. It needs macOS (zsh, and its stat).

import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const script = fileURLToPath(new URL('ci-log.sh', import.meta.url));
const skip = process.platform !== 'darwin' && 'needs macOS';
const scratch = mkdtempSync(join(tmpdir(), 'vela-ci-log-'));
after(() => rmSync(scratch, { recursive: true, force: true }));

function run(name, command) {
  const log = join(scratch, name);
  const result = spawnSync(script, [log, process.execPath, '-e', command], { maxBuffer: 2 ** 30 });
  return { ...result, log: readFileSync(log) };
}

// The file grows while it's being printed: that once ended the script, and
// the CI job, with the command still running ("tail: stdout: Broken pipe").
test('prints everything a command writes, however fast', { skip }, () => {
  const { status, stdout, stderr, log } = run('fast.log', `
    const { writeSync } = require('node:fs');
    const until = Date.now() + 2500;
    const lines = 'a line of a test\\u2019s output\\n'.repeat(1500);
    // About 40 MB a second at most, so all of it fits in this test's memory.
    const pause = new Int32Array(new SharedArrayBuffer(4));
    while (Date.now() < until) {
      writeSync(1, lines);
      Atomics.wait(pause, 0, 0, 1);
    }
    writeSync(1, 'the end\\n');
  `);
  assert.equal(stderr.toString(), '');
  assert.equal(status, 0);
  assert.ok(log.toString('utf8', log.length - 8) === 'the end\n');
  assert.ok(stdout.equals(log), `printed ${stdout.length} of ${log.length} bytes`);
});

test("ends with the command's exit code", { skip }, () => {
  const { status, stdout } = run('code.log', "console.log('no'); process.exit(65)");
  assert.equal(status, 65);
  assert.equal(stdout.toString(), 'no\n');
});
