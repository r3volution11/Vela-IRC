# The Local CI Runner

CI's Mac jobs can run on the maintainer's Mac instead of GitHub's hosted runners: each job in a throwaway [Tart](https://github.com/openai/tart) VM, cloned from a base image made to match GitHub's `xcode-27` runner. GitHub's Mac runners take one or two jobs at a time, and a pull request needs over two hours of them, so a busy day queued pull requests for hours. This runs them as soon as they're queued, one after another, and a pull request's Mac jobs take about an hour here ([Where the Mac Jobs Run](../../CONTRIBUTING.md#where-the-mac-jobs-run) has the times).

A runner serves one repository: Vela's, on the maintainer's Mac, or a contributor's fork, on the contributor's own Mac. Pull requests from forks into Vela's repository never run on the maintainer's Mac, so a contributor who doesn't want to wait for GitHub's runners runs CI on their fork, with this, on their own Mac: [Running CI on Your Own Mac](../../CONTRIBUTING.md#running-ci-on-your-own-mac) walks through it. Below, "the repository" is the one a runner serves, and "this Mac" the one it runs on.

| File | What it is |
| --- | --- |
| `host.sh` | The runner: watches for queued jobs and runs each in its own VM. A launchd agent runs it |
| `ctl.sh` | Installs the agent, switches local CI on and off, and says what it's doing |
| `build-image.sh` | Builds the base image, `vela-ci` |
| `image-setup.sh` | What `build-image.sh` runs inside the VM |
| `../lib/ci-runner.zsh` | Their settings and shared code |
| `../ci-runner.test.mjs` | Their tests, and the routing's ([Testing It](#testing-it)) |
| `../../.github/actions/mac-runner` | The workflows' half: where a run's Mac jobs go |

Each script's header is its manual (`--help`).

## How It Works

1. **The workflows choose.** The first job of a run (CI's "What changed", the media check's "Where the Mac job runs") asks `.github/actions/mac-runner` where the Mac jobs go. They go to this Mac only when local CI is switched on (the `LOCAL_CI` repository variable is `on`), the Mac was heard from in the last 15 minutes (`LOCAL_CI_HEARTBEAT`), and the run is a pull request from this repository. Otherwise they go to GitHub's `xcode-27` runners, as before. Each repository's variables are its own, so a fork's runner switches only the fork's, and Vela's switch means nothing to a fork. So:
   - **Pushes** to `main`, `next` and `vela-2`, the weekly media check and manual runs stay on GitHub's runners, which keeps checking that everything works on GitHub's own image and Xcode.
   - **Pull requests from forks** always run on GitHub's runners. A fork's code never runs on this Mac (see [Security](#security)). For a fork's runner, that goes for pull requests into the fork from anywhere else, Vela's repository included.
2. **The host runs them.** `host.sh` looks for queued jobs that ask for the `vela-tart` label every 30 seconds, and as soon as a job's VM is gone. For one, it clones `vela-ci` into a VM named `vela-ci-job-<host>-<time>-<n>`, boots it with no window and no sound, asks GitHub for a just-in-time runner configuration (it registers a runner for exactly one job), and hands it to the VM's runner through `tart exec`'s standard input. When the job ends, fails or runs out of time, when no job reaches it within 10 minutes, or when the host stops, the VM is stopped and deleted and its runner unregistered. When nothing is queued, it does nothing but look.
3. **One VM at a time.** A Mac may run two macOS VMs at once (Apple's limit), and agents use VMs to test on older macOS too. The host runs one job VM at a time by default and never starts one that would make three VMs. With `ci_max_vms=2` (below), it runs a second job while no other VM is running.
4. **Heartbeat and switch.** While it runs, the host writes the time to `LOCAL_CI_HEARTBEAT` every 5 minutes. It switches `LOCAL_CI` on when it starts, and off when it stops cleanly (`ctl.sh off`, logging out, shutting down). If this Mac sleeps or loses its connection, the heartbeat stops and, 15 minutes later, new runs go to GitHub's runners again on their own.

Jobs already sent to this Mac wait for it, whatever happens to the switch after. Asleep, it picks them up when it wakes; switched off, `ctl.sh off` lists them, with the commands that move them to GitHub.

## Install

You need [Tart](https://github.com/openai/tart) (`brew install openai/tools/tart`), jq, the [GitHub CLI](https://cli.github.com), logged in (`gh auth login`) as an admin of the repository with the `repo` scope (the maintainer for Vela's, the owner for a fork), Xcode 27.3 (see [The Base Image](#the-base-image)), about 200 GB of free disk space, and an Apple silicon Mac with 32 GB of memory or more (each job VM takes 8 CPUs and 16 GB). A fork also needs its workflows turned on, in its Actions tab: GitHub leaves them off in a fork.

```sh
scripts/ci-runner/build-image.sh     # about 30 minutes, after an 80 GB download the first time
scripts/ci-runner/ctl.sh install     # installs the launchd agent and starts it: local CI is on
scripts/ci-runner/ctl.sh status
```

`ctl.sh install` serves `--repo <owner>/<name>` when you give it, or else the repository it served before, or else this checkout's `origin` (on a contributor's Mac, `ctl.sh install --repo <you>/Vela-IRC` says it plainly). It checks that `gh`'s account is an admin of it, records its name as GitHub spells it in `~/Library/Application Support/vela-ci/repo`, which the agent and every `ctl.sh` command read, and says when GitHub lists no CI workflow there, as in a fork whose workflows are still off. An agent installed before the record existed served this checkout's `origin`, and `ctl.sh` takes that until `install` runs again.

`ctl.sh install` copies `host.sh` and `lib/ci-runner.zsh` to `~/Library/Application Support/vela-ci/app`, so the agent doesn't depend on which branch the checkout is on. Run it again after changing either. The agent, `~/Library/LaunchAgents/io.github.r3volution11.vela-ci.plist`, starts at login, restarts if it crashes, never shows a window or takes the focus, and logs to `~/Library/Logs/vela-ci/host.log`, and each job's VM to `~/Library/Logs/vela-ci/jobs/`.

## The Switch

```sh
scripts/ci-runner/ctl.sh off      # Mac jobs go to GitHub's runners; the agent stops, and stays off at login
scripts/ci-runner/ctl.sh on       # back on
scripts/ci-runner/ctl.sh status   # the repository, the switch, the heartbeat, the VMs and the jobs waiting for this Mac
scripts/ci-runner/ctl.sh logs     # follow the host's log; `logs last` for the newest job's
```

Switch it off before taking the Mac away for a while, or when it's needed for something heavy: a job's VM uses 8 of its CPUs and 16 GB of its memory. `off` sets `LOCAL_CI` first, so new runs go to GitHub at once, then stops the agent, which deletes any job VM: that job fails, so re-run it. Without `off`, a sleeping Mac falls back to GitHub by itself after 15 minutes, as above.

While a job runs, the host keeps the Mac from sleeping when idle (`caffeinate -i`, not the display), so a job isn't cut off part-way.

## Settings

`~/Library/Application Support/vela-ci/settings.zsh` (`ctl.sh install` writes it, all commented out) can change:

| Setting | Default | What it does |
| --- | --- | --- |
| `ci_max_vms` | `1` | Job VMs at once. `2` runs a second job while no other VM (an agent's test VM, say) is running |
| `ci_cpu` | `8` | Each job VM's CPUs |
| `ci_memory` | `16384` | Each job VM's memory, in MB |
| `ci_softnet` | `auto` | `auto` keeps job VMs off the local network when Softnet can run (below); `on` requires it; `off` never uses it |
| `ci_base` | `vela-ci` | The base image |

Then `ctl.sh off && ctl.sh on`.

## The Base Image

`build-image.sh` builds `vela-ci` from Cirrus Labs' `macos-golden-gate-xcode:27.1` (macOS 27.0 and Xcode 27.1), to match GitHub's `xcode-27` image, whose default Xcode is 27.1:

- Xcode 27.1 at `/Applications/Xcode_27.1.app`, with `Xcode.app` a link to it, selected, as on GitHub's image;
- the iOS 27.2 Simulator runtime (24B8117), and GitHub's iPhones and iPads for it. The audit runs on iPhone 18 Pro, as on GitHub's runner. iOS core takes the first iPhone the Simulator lists, which is iPhone 18 Pro here and iPhone 18 Pro Max there (its tests don't depend on the model). Each is booted once in the image, so a job's first boot isn't a cold one. Xcode 27.1 won't download that runtime, so `build-image.sh` downloads it on the Mac (`xcodebuild -downloadPlatform`, from Apple's public downloads, which installs it there too if it's missing) and shares it with the VM, read-only;
- the system packages of Xcode 27.3, the newest Xcode on GitHub's image, so the Simulator service is the same version (1215.3). They're copied from that Xcode on the Mac, when it has it; without it, the image keeps Xcode 27.1's;
- Reduce Motion and Reduce Transparency on, as GitHub's image has them on its Mac (not in its Simulators);
- Automation Mode without a password, developer mode, and no sleep, screen saver, Spotlight indexing, Handoff or software updates, as `configure-system.sh` and `configure-machine.sh` in `actions/runner-images` set them;
- Node 24 and the newest GitHub Actions runner, checked against the checksum GitHub publishes;
- a 1024×768 display, which the Mac accessibility audit needs;
- public DNS servers, since the host's DNS forwarder has timed out in Tart VMs.

It checks all of that after a restart, and only then replaces `vela-ci`; job VMs running already carry on with the old one. Rebuild it when GitHub's image moves to another Xcode or Simulator runtime (each job's "Toolchain" step and `xcrun simctl list runtimes` show what a run used), or when the Actions runner falls more than a few versions behind: GitHub stops accepting old runners. `--xcode`, `--ios`, `--from` and `--runner` pick other versions; `--keep` keeps a failed build to look into.

Where it differs from GitHub's image: macOS 27.0 (26A428) rather than 27.0.1 (26A434), no other Xcode versions (GitHub's has 27.0, 27.2 and 27.3 too, unused by Vela's jobs), and no Android, .NET, browsers and the rest. Its VM is also bigger and faster: 8 CPUs and 16 GB against GitHub's 3 and 7, so a test that's slow only on GitHub's runner can pass here. Pushes still run on GitHub's runners, which catch those.

## Security

The repository is public, so anyone can open a pull request, and a pull request's workflow file is its own: a fork could ask for `vela-tart` in it. So:

- **No fork's code runs here.** While a queued job from a fork asks for `vela-tart`, the host starts no VM and cancels that run. If a job VM gets a fork's job anyway, it's stopped at once and the run cancelled. Pull requests from forks also never route here (`.github/actions/mac-runner`), and first-time contributors' runs wait for the maintainer's approval, as before. "A fork" is any repository but the one the runner serves: for a contributor's runner, a fork of their fork and a pull request from Vela's own repository into the fork alike.
- **No secrets go in.** The gh token stays on the host: `gh` reads it from the keychain for each call, and nothing here holds or prints it. A VM gets only its one-job runner configuration, on standard input, never on a command line, in a file or in a log. No `Config/*.xcconfig`, no signing keys, no Apple ID.
- **Every VM is thrown away** after its job, and shares no folder with the Mac.
- **Off the local network (optional).** With [Softnet](https://github.com/openai/softnet) set up, job VMs reach the internet but not this Mac's network. Softnet has to run as root, which takes the maintainer's password once:

  ```sh
  brew install openai/tools/softnet
  sudo chown root "$(readlink -f "$(command -v softnet)")"
  sudo chmod u+s "$(readlink -f "$(command -v softnet)")"
  ```

  `ctl.sh status` says whether it's in use. Homebrew upgrades replace the binary, so repeat this after `brew upgrade softnet`.

For the strictest setting, set **Settings → Actions → General → Approval for running fork pull request workflows from contributors** to require approval for all outside contributors, not only first-time ones. That goes for a contributor's fork too.

## Testing It

Without a VM, launchd or a change to anything on GitHub:

```sh
node --test scripts/ci-runner.test.mjs   # the routing and the runner, on Vela's repository and on a fork
scripts/ci-runner/host.sh --dry-run      # what the runner would do with the repository's queue right now
```

The tests run the routing's script (`.github/actions/mac-runner`) as GitHub does, for pull requests from a fork into Vela's repository, inside a fork, from a fork of the fork and from Vela's repository into a fork, for pushes, for a switch that's off, unset or stale, and with commands in the variables, and check that every Mac job's `runs-on` asks for the local runner through the routing alone. Then they run `ctl.sh` and `host.sh` for a fork, with stand-ins for `gh`, `tart` and `launchctl` and a temporary home folder: `install` refuses a repository `gh`'s account isn't an admin of and records the fork's name, `status` and `off` switch only the fork's variables, and the dry run would start a VM only for the fork's own jobs, would cancel every run from elsewhere, and does neither. Run them after changing anything here, the action or the workflows' `runs-on`. They need zsh, bash and jq, and skip what they can't run.

`host.sh --dry-run` asks GitHub for the repository's queued and running jobs, once, and says what the runner would start and what it would cancel, but starts no VM, cancels no run and sets no variable.

## Moving to Another Mac

On a Mac mini, say:

1. On the old Mac: `scripts/ci-runner/ctl.sh uninstall`.
2. On the new one: install Tart, `gh auth login` (an admin of the repository), clone the repository, then `scripts/ci-runner/build-image.sh` and `scripts/ci-runner/ctl.sh install`.
3. To copy the image instead of building it again: `tart export vela-ci vela-ci.tvm` on the old Mac, then `tart import vela-ci.tvm vela-ci` on the new one.

The runner names its VMs and runners after the Mac (`vela-ci-job-<host>-…`), so two Macs can run at once while you switch. A Mac mini that's always on and never used for anything else can raise `ci_max_vms` to 2 and run two jobs at a time.

## Uninstall

```sh
scripts/ci-runner/ctl.sh uninstall   # off, then removes the agent, its copy of the scripts and its record of the repository
tart delete vela-ci                  # the base image
tart delete ghcr.io/cirruslabs/macos-golden-gate-xcode:27.1   # what it was built from (about 96 GB)
rm -rf ~/Library/Logs/vela-ci "$HOME/Library/Application Support/vela-ci"
rm -rf ~/Library/Caches/vela-ci      # the Simulator runtime and packages the build shared (about 8 GB)
```

`build-image.sh` keeps those two downloads so a rebuild doesn't fetch them again; delete them to free the space between rebuilds too. With Xcode 27.3, the runtime download also installed iOS 27.2 on the Mac if it didn't have it: `xcrun simctl runtime list` shows it, and it's an ordinary Simulator runtime to keep or delete.

The `LOCAL_CI` and `LOCAL_CI_HEARTBEAT` variables can stay (`off` means GitHub's runners), or go: `gh variable delete LOCAL_CI --repo <owner>/<name>`, and the same for `LOCAL_CI_HEARTBEAT`.
