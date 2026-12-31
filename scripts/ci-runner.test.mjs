// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// Tests for where CI's Mac jobs go (.github/actions/mac-runner and the
// workflows' runs-on) and for the local CI runner (scripts/ci-runner,
// scripts/lib/ci-runner.zsh), on Vela's repository and on a contributor's
// fork: node --test scripts/ci-runner.test.mjs. The routing needs bash, the
// runner zsh and jq; without them those tests are skipped.
//
// Nothing here starts a VM or reaches GitHub or launchd: gh, tart and
// launchctl are stand-ins that answer from sample files and log what they're
// asked, HOME is a temporary folder, and the agent's label is a test one.

import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { chmodSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('..', import.meta.url));
const has = (tool) => spawnSync('sh', ['-c', `command -v ${tool}`]).status === 0;
const noBash = !has('bash') && 'needs bash';
const noZsh = !(has('zsh') && has('jq') && has('git')) && 'needs zsh, jq and git';
const scratch = mkdtempSync(join(tmpdir(), 'vela-ci-runner-'));
after(() => rmSync(scratch, { recursive: true, force: true }));

const vela = 'r3volution11/Vela-IRC';
const fork = 'contributor/Vela-IRC';
const forkOfFork = 'stranger/Vela-IRC';
const testAgent = 'io.github.example.vela-ci-test';
const now = () => Math.floor(Date.now() / 1000);
const read = (path) => readFileSync(join(root, path), 'utf8');

// ---------------------------------------------------------------------------
// The routing: the action's script, run as GitHub runs it, and runs-on.

const action = read('.github/actions/mac-runner/action.yml');

/** The action's script, its `run: |` block. */
function actionScript() {
  const lines = action.split('\n');
  const start = lines.findIndex((line) => /^\s+run: \|$/.test(line));
  assert.ok(start > 0, 'the action has a run block');
  const indent = lines[start + 1].match(/^ */)[0].length;
  const body = [];
  for (const line of lines.slice(start + 1)) {
    if (line.trim() && line.match(/^ */)[0].length < indent) break;
    body.push(line.slice(indent));
  }
  return body.join('\n');
}

/**
 * Where a run's Mac jobs go: the action's answer for a run in `repository`
 * on `event`, from a pull request whose head is in `head`, with that
 * repository's own LOCAL_CI and a heartbeat `heartbeatAge` seconds old (or
 * `heartbeat` as written). SAME_REPO is the action's expression, worked out
 * as GitHub does (its == ignores case).
 */
function route({ repository, event = 'pull_request', head = repository, localCI = 'on', heartbeatAge = 60, heartbeat }) {
  const sameRepo = event === 'pull_request' && head.toLowerCase() === repository.toLowerCase();
  const dir = mkdtempSync(join(scratch, 'route-'));
  const output = join(dir, 'output');
  const summary = join(dir, 'summary');
  writeFileSync(output, '');
  writeFileSync(summary, '');
  const run = spawnSync('bash', ['--noprofile', '--norc', '-eo', 'pipefail', '-c', actionScript()], {
    cwd: dir,
    encoding: 'utf8',
    env: {
      PATH: process.env.PATH,
      LOCAL_CI: localCI,
      HEARTBEAT: heartbeat ?? String(now() - heartbeatAge),
      SAME_REPO: String(sameRepo),
      GITHUB_OUTPUT: output,
      GITHUB_STEP_SUMMARY: summary,
    },
  });
  assert.equal(run.status, 0, run.stderr);
  const mac = readFileSync(output, 'utf8').match(/^mac=(.*)$/m)[1];
  return { mac, summary: readFileSync(summary, 'utf8').trim(), dir };
}

/** A Mac job's runs-on, as GitHub works it out when the job starts (it reads LOCAL_CI again). */
const runsOn = (localCI, mac) => (localCI.toLowerCase() === 'on' && mac === 'local' ? ['self-hosted', 'vela-tart'] : 'xcode-27');

test('the action takes "from this repository" from the pull request', () => {
  assert.ok(action.includes(
    "SAME_REPO: ${{ github.event_name == 'pull_request' && github.event.pull_request.head.repo.full_name == github.repository }}",
  ));
});

test('every Mac job asks for the local runner through the routing alone', () => {
  for (const [file, job] of [['.github/workflows/ci.yml', 'changes'], ['.github/workflows/media-sites.yml', 'where']]) {
    const guarded = `\${{ vars.LOCAL_CI == 'on' && needs.${job}.outputs.mac == 'local' && fromJSON('["self-hosted","vela-tart"]') || 'xcode-27' }}`;
    const text = read(file);
    const mac = [...text.matchAll(/^\s+runs-on: (.*)$/gm)].map((m) => m[1]).filter((value) => value !== 'ubuntu-latest');
    assert.ok(mac.length > 0, file);
    for (const value of mac) assert.equal(value, guarded, file);
    assert.equal(text.split('vela-tart').length - 1, mac.length, `${file} names the label only in runs-on`);
  }
});

test("a pull request from a fork into Vela's repository runs on GitHub's runners", { skip: noBash }, () => {
  for (const head of [fork, 'contributor/vela-irc', forkOfFork]) {
    const { mac, summary } = route({ repository: vela, head });
    assert.equal(mac, 'github', head);
    assert.equal(runsOn('on', mac), 'xcode-27');
    assert.match(summary, /GitHub's runners: this isn't a pull request from this repository/);
  }
});

test("a branch of the fork into the fork's next runs on the fork's own Mac", { skip: noBash }, () => {
  const { mac, summary } = route({ repository: fork });
  assert.equal(mac, 'local');
  assert.deepEqual(runsOn('on', mac), ['self-hosted', 'vela-tart']);
  assert.match(summary, /this repository's own Mac/);
  assert.doesNotMatch(summary, /maintainer/);
});

test("in the fork, pull requests from anywhere else run on GitHub's runners", { skip: noBash }, () => {
  for (const head of [forkOfFork, vela]) {
    const { mac } = route({ repository: fork, head });
    assert.equal(mac, 'github', head);
    assert.equal(runsOn('on', mac), 'xcode-27');
  }
});

test("pushes, and a fork whose local CI is off, unset, asleep or never heard from, run on GitHub's runners", { skip: noBash }, () => {
  const cases = [
    { event: 'push' },
    { event: 'workflow_dispatch' },
    { event: 'schedule' },
    { localCI: 'off' },
    { localCI: '' },
    { localCI: 'ON' },
    { heartbeatAge: 16 * 60 },
    { heartbeat: '' },
  ];
  for (const options of cases) {
    const { mac } = route({ repository: fork, ...options });
    assert.equal(mac, 'github', JSON.stringify(options));
    assert.equal(runsOn(options.localCI ?? 'on', mac), 'xcode-27');
  }
});

test("a job re-run after local CI went off goes to GitHub's runners", { skip: noBash }, () => {
  const { mac } = route({ repository: fork });
  assert.equal(mac, 'local');
  assert.equal(runsOn('off', mac), 'xcode-27');
});

test('nothing in the variables runs', { skip: noBash }, () => {
  const cases = [
    { localCI: 'on$(touch pwned)' },
    { localCI: 'on; touch pwned' },
    { heartbeat: '$(touch pwned)' },
    { heartbeat: 'a[$(touch pwned)]' },
    { heartbeat: '1; touch pwned' },
  ];
  for (const options of cases) {
    const { mac, dir } = route({ repository: fork, ...options });
    assert.equal(mac, 'github', JSON.stringify(options));
    assert.ok(!existsSync(join(dir, 'pwned')), JSON.stringify(options));
  }
});

// ---------------------------------------------------------------------------
// The runner, for a contributor's fork.

const bin = join(scratch, 'bin');
mkdirSync(bin);
const stub = (name, body) => {
  writeFileSync(join(bin, name), `#!/bin/bash\nprintf '%s\\n' "$*" >> "$STUB_LOG/${name}"\n${body}\n`);
  chmodSync(join(bin, name), 0o755);
};
stub('gh', String.raw`
key() { printf '%s' "$1" | tr -c 'A-Za-z0-9._-' '_'; }
case "$1" in
  auth) exit 0 ;;
  variable)
    if [[ $2 == get ]]; then
      [[ -f "$GH_FIXTURES/var-$3" ]] || exit 1
      cat "$GH_FIXTURES/var-$3"
    fi
    exit 0 ;;
  api)
    shift
    path="" jq="" method=GET
    while (( $# )); do
      case "$1" in
        -H|-f|-F) shift 2 ;;
        -X) method=$2; shift 2 ;;
        --jq) jq=$2; shift 2 ;;
        *) path=$1; shift ;;
      esac
    done
    [[ $method == GET ]] || exit 0
    file="$GH_FIXTURES/api-$(key "$path")"
    [[ -f $file ]] || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; }
    if [[ -n $jq ]]; then jq -r "$jq" < "$file"; else cat "$file"; fi ;;
  *) exit 1 ;;
esac`);
stub('tart', String.raw`
case "$1" in
  list) printf '%s\n' "${'$'}{TART_LIST:-[]}" ;;
  get) [[ $2 == vela-ci ]] || exit 1; printf '{"CPU":8,"Memory":16384,"Size":90}\n' ;;
  *) exit 1 ;;
esac`);
stub('launchctl', 'case "$1" in print) exit 113 ;; *) exit 0 ;; esac');

let setups = 0;
/**
 * A Mac with the runner installed for `repo` (recorded, as install does;
 * null for none), and GitHub's answers: `api` maps a path to its JSON,
 * `vars` the repository's variables.
 */
function mac({ repo = fork, api = {}, vars = {} } = {}) {
  const dir = join(scratch, `mac-${++setups}`);
  const home = join(dir, 'home');
  const support = join(home, 'Library/Application Support/vela-ci');
  const fixtures = join(dir, 'github');
  const logs = join(dir, 'logs');
  for (const folder of [support, fixtures, logs]) mkdirSync(folder, { recursive: true });
  if (repo !== null) writeFileSync(join(support, 'repo'), `${repo}\n`);
  writeFileSync(join(support, 'settings.zsh'), `ci_agent=${testAgent}\n`);
  for (const [path, body] of Object.entries(api)) {
    writeFileSync(join(fixtures, `api-${path.replace(/[^A-Za-z0-9._-]/g, '_')}`), JSON.stringify(body));
  }
  for (const [name, value] of Object.entries(vars)) writeFileSync(join(fixtures, `var-${name}`), `${value}\n`);
  const env = { PATH: `${bin}:${process.env.PATH}`, HOME: home, GH_FIXTURES: fixtures, STUB_LOG: logs, LANG: 'en_US.UTF-8' };
  const result = (run) => ({ status: run.status, out: run.stdout, err: run.stderr });
  return {
    home,
    support,
    /** Runs a script in scripts/ci-runner. */
    script: (name, ...args) => result(spawnSync('zsh', [join(root, 'scripts/ci-runner', name), ...args], { env, encoding: 'utf8' })),
    /** Runs zsh code with the lib sourced, in `cwd`. */
    lib: (code, cwd = root) => result(spawnSync('zsh', ['-c', `set -euo pipefail; source ${JSON.stringify(join(root, 'scripts/lib/ci-runner.zsh'))}; ${code}`], { env, cwd, encoding: 'utf8' })),
    /** What a stand-in was asked, a line a call. */
    log: (name) => (existsSync(join(logs, name)) ? readFileSync(join(logs, name), 'utf8').split('\n').filter(Boolean) : []),
  };
}

/** GitHub's answers for runs in `repo`: each `{ id, head, branch, jobs: [[name, status, labels]] }`, queued. */
function runs(repo, list, { status = 'queued' } = {}) {
  const api = {
    [`repos/${repo}/actions/runs?status=${status}&per_page=50`]: {
      workflow_runs: list.map(({ id, head, branch = 'a-branch' }) => ({
        id, head_branch: branch, updated_at: '2026-12-30T12:00:00Z', head_repository: { full_name: head },
      })),
    },
  };
  for (const { id, jobs } of list) {
    api[`repos/${repo}/actions/runs/${id}/jobs?filter=latest&per_page=100`] = {
      jobs: jobs.map(([name, jobStatus, labels, runner = null], n) => ({ id: id * 10 + n, name, status: jobStatus, labels, runner_name: runner })),
    };
  }
  return api;
}

const local = ['self-hosted', 'vela-tart'];
const linux = ['ubuntu-latest'];

/** Every repository the gh stand-in was asked about. */
function reposAsked(log) {
  return new Set(log.flatMap((line) => [...line.matchAll(/(?:--repo |repos\/)([^/ ]+\/[^/ ?]+)/g)].map((m) => m[1])));
}

test('the runner serves the repository install recorded, and trusts only its runs', { skip: noZsh }, () => {
  const { lib } = mac();
  const run = lib(`print -r -- $ci_repo; for r in ${fork} ${vela} ${forkOfFork}; do ci_trusted $r && print "$r yes" || print "$r no"; done`);
  assert.equal(run.status, 0, run.err);
  assert.deepEqual(run.out.trim().split('\n'), [fork, `${fork} yes`, `${vela} no`, `${forkOfFork} no`]);
});

test("without a repository, or with one that isn't an owner/name, the runner doesn't start", { skip: noZsh }, () => {
  for (const repo of [null, 'contributor/Vela-IRC; touch pwned', '../Vela-IRC', 'contributor']) {
    const m = mac({ repo });
    assert.equal(m.lib('print -r -- "[$ci_repo]"').out.trim(), '[]', String(repo));
    const run = m.script('host.sh', '--dry-run');
    assert.equal(run.status, 1, String(repo));
    assert.match(run.out, /no repository recorded: scripts\/ci-runner\/ctl\.sh install/);
    assert.deepEqual(m.log('gh'), []);
  }
});

test("install finds the repository in the checkout's origin", { skip: noZsh }, () => {
  const { lib } = mac({ repo: null });
  const cases = {
    'git@github.com:contributor/Vela-IRC.git': fork,
    'https://github.com/contributor/Vela-IRC': fork,
    'https://github.com/contributor/Vela-IRC.git/': fork,
    'ssh://git@github.com/contributor/Vela-IRC.git': fork,
    'https://someone@github.com/contributor/Vela-IRC.git': fork,
    'https://gitlab.com/contributor/Vela-IRC.git': null,
    'https://github.com/contributor/Vela-IRC/tree/next': null,
    'git@github.com:contributor/Vela IRC.git': null,
  };
  for (const [url, expected] of Object.entries(cases)) {
    const checkout = mkdtempSync(join(scratch, 'checkout-'));
    spawnSync('git', ['init', '-q', checkout]);
    spawnSync('git', ['-C', checkout, 'remote', 'add', 'origin', url]);
    const run = lib('ci_origin_repo', checkout);
    assert.equal(run.status === 0 ? run.out.trim() : null, expected, url);
  }
  const bare = mkdtempSync(join(scratch, 'checkout-'));
  spawnSync('git', ['init', '-q', bare]);
  assert.notEqual(lib('ci_origin_repo', bare).status, 0, 'no origin');
});

test("install refuses a repository gh's account isn't an admin of, before touching anything", { skip: noZsh }, () => {
  const m = mac({ repo: null, api: { [`repos/${vela}`]: { full_name: vela, permissions: { admin: false, push: false } } } });
  const run = m.script('ctl.sh', 'install', '--repo', vela);
  assert.equal(run.status, 1);
  assert.match(run.err, /isn't an admin of r3volution11\/Vela-IRC/);
  assert.match(run.err, /ctl\.sh install --repo <you>\/<fork>/);
  assert.ok(!existsSync(join(m.support, 'repo')));
  assert.deepEqual(m.log('launchctl'), []);
  assert.ok(!m.log('tart').some((line) => !line.startsWith('get ')));

  for (const [args, status, message] of [
    [['--repo', 'contributor/Vela-IRC; touch pwned'], 1, /isn't a repository's owner\/name/],
    [['--repo', 'contributor/Missing'], 1, /no repository contributor\/Missing/],
    [['--repo'], 2, /--repo needs/],
    [['--bogus'], 2, /unknown option/],
  ]) {
    const other = mac({ repo: null });
    const result = other.script('ctl.sh', 'install', ...args);
    assert.equal(result.status, status, args.join(' '));
    assert.match(result.err, message);
    assert.deepEqual(other.log('launchctl'), []);
  }
});

test('install records the fork as GitHub spells it, and says when its workflows are off', { skip: noZsh }, () => {
  // GitHub lists none of a fork's workflows until they're turned on.
  const workflows = (list) => ({ [`repos/${fork}/actions/workflows?per_page=100`]: { total_count: list.length, workflows: list } });
  const admin = { 'repos/contributor/vela-irc': { full_name: fork, permissions: { admin: true } } };
  const ci = (state) => ({ path: '.github/workflows/ci.yml', state });
  for (const [list, note] of [
    [[], /GitHub lists no CI workflow in contributor\/Vela-IRC, as in a fork whose workflows are off/],
    [[ci('disabled_manually')], /CI's workflow is disabled_manually in contributor\/Vela-IRC/],
    [[ci('active')], null],
  ]) {
    const other = mac({ repo: null, api: { ...admin, ...workflows(list) } });
    const result = other.script('ctl.sh', 'install', '--repo', 'contributor/vela-irc');
    assert.equal(result.status, 0, result.err);
    if (note) assert.match(result.out, note);
    else assert.doesNotMatch(result.out, /Note:/);
  }

  const m = mac({ repo: null, api: { ...admin, ...workflows([]) } });
  const run = m.script('ctl.sh', 'install', '--repo', 'contributor/vela-irc');
  assert.equal(run.status, 0, run.err);
  assert.equal(readFileSync(join(m.support, 'repo'), 'utf8'), `${fork}\n`);
  assert.match(run.out, /Installed and started for contributor\/Vela-IRC/);
  assert.ok(existsSync(join(m.support, 'app/ci-runner/host.sh')));
  assert.ok(existsSync(join(m.support, 'app/lib/ci-runner.zsh')));
  const plist = readFileSync(join(m.home, 'Library/LaunchAgents/io.github.r3volution11.vela-ci.plist'), 'utf8');
  assert.ok(plist.includes(`<string>${testAgent}</string>`));
  for (const line of m.log('launchctl')) assert.ok(line.includes(testAgent) || line.includes(m.home), line);
  assert.ok(!m.log('gh').some((line) => line.startsWith('variable set')), 'the agent sets LOCAL_CI, not install');
  assert.deepEqual([...reposAsked(m.log('gh'))].sort(), ['contributor/vela-irc', fork].sort());
});

test("status and off act on the fork's switch, never on Vela's", { skip: noZsh }, () => {
  const m = mac({
    api: runs(fork, [{ id: 11, head: fork, branch: 'my-fix', jobs: [['Build & test', 'queued', local], ['What changed', 'completed', linux]] }]),
    vars: { LOCAL_CI: 'on', LOCAL_CI_HEARTBEAT: now() - 120 },
  });
  const status = m.script('ctl.sh', 'status');
  assert.equal(status.status, 0, status.err);
  assert.match(status.out, /^Repository: contributor\/Vela-IRC$/m);
  assert.match(status.out, /^LOCAL_CI: {3}on/m);
  assert.match(status.out, /^Heartbeat: {2}2 min/m);
  assert.match(status.out, /11 queued Build & test \(my-fix\)/);

  const off = m.script('ctl.sh', 'off');
  assert.equal(off.status, 0, off.err);
  assert.match(off.out, /LOCAL_CI is off in contributor\/Vela-IRC/);
  assert.match(off.out, /gh run cancel 11 --repo contributor\/Vela-IRC {3}then {3}gh run rerun 11 --failed --repo contributor\/Vela-IRC/);
  assert.ok(m.log('gh').includes(`variable set LOCAL_CI --repo ${fork} --body off`));
  assert.deepEqual([...reposAsked(m.log('gh'))], [fork]);
  assert.ok(m.log('launchctl').includes(`disable gui/${process.getuid()}/${testAgent}`));
  for (const line of m.log('launchctl')) assert.ok(line.endsWith(`/${testAgent}`), line);
});

test("the dry run would start a VM for the fork's own queued jobs, and does nothing", { skip: noZsh }, () => {
  const m = mac({
    api: runs(fork, [{ id: 21, head: fork, jobs: [['Build & test', 'queued', local], ['iOS core', 'queued', local], ['Website', 'queued', linux]] }]),
  });
  const run = m.script('host.sh', '--dry-run');
  assert.equal(run.status, 0, run.err);
  assert.match(run.out, /dry run for contributor\/Vela-IRC/);
  assert.match(run.out, /would start a VM for 2 queued job\(s\) from contributor\/Vela-IRC/);
  assert.ok(!m.log('gh').some((line) => / -X |^variable set/.test(` ${line}`)), m.log('gh').join('\n'));
  assert.deepEqual(m.log('tart'), ['list --format json']);
  assert.deepEqual([...reposAsked(m.log('gh'))], [fork]);
});

test("the dry run would refuse runs from a fork of the fork, or from Vela's repository, and cancels nothing", { skip: noZsh }, () => {
  const m = mac({
    api: runs(fork, [
      { id: 21, head: fork, jobs: [['Build & test', 'queued', local]] },
      { id: 22, head: forkOfFork, jobs: [['Build & test', 'queued', local]] },
      { id: 23, head: vela, jobs: [['iOS core', 'queued', local]] },
      { id: 24, head: forkOfFork, jobs: [['Website', 'queued', linux]] },
    ]),
  });
  const run = m.script('host.sh', '--dry-run');
  assert.equal(run.status, 0, run.err);
  assert.match(run.out, /would cancel run 22: it isn't from contributor\/Vela-IRC/);
  assert.match(run.out, /would cancel run 23: it isn't from contributor\/Vela-IRC/);
  assert.doesNotMatch(run.out, /run 24/);
  assert.doesNotMatch(run.out, /run 21/);
  assert.match(run.out, /would start no VM while those are queued/);
  assert.ok(!m.log('gh').some((line) => / -X /.test(` ${line}`)));
  assert.deepEqual(m.log('tart'), []);
});

test("a job VM that took a job from anywhere but the fork finds it isn't trusted", { skip: noZsh }, () => {
  const m = mac({
    api: runs(fork, [{ id: 31, head: forkOfFork, jobs: [['Build & test', 'in_progress', local, 'vela-ci-job-test-1']] }], { status: 'in_progress' }),
  });
  const run = m.lib('line=$(ci_job_of_runner vela-ci-job-test-1); print -r -- "$line"; read -r run repo rest <<< "$line"; ci_trusted "$repo" && print trusted || print refused');
  assert.equal(run.status, 0, run.err);
  assert.deepEqual(run.out.trim().split('\n'), [`31 ${forkOfFork} 310 Build & test`, 'refused']);
});
