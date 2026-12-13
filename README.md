# cloudsync

macOS orchestrator for [rclone](https://rclone.org) jobs between iCloud, NextCloud, Filen, and OneDrive.

iCloud is read from local paths under `~/Library/Mobile Documents`, not rclone's `iclouddrive` backend. cloudsync ships as a container image that holds rclone, bash, and the script. A small launcher on the Mac runs the image with Podman and does the steps that only macOS can do: the editor, the launchd schedule, and `brctl`.

**TL;DR.** Write a tab-separated job map. Each row is one rclone job (copy, sync, or bisync). `make install` writes the launcher `~/.local/bin/cloudsync`. Grant Full Disk Access to the Podman machine, then `cloudsync dry` / `run`. iCloud is a folder on disk; other clouds are rclone remotes.

## How it works

One job is one line in `~/.config/cloudsync/jobs.tsv` (tabs, not spaces):

```
photos	sync	iCloudDocs/Photos	Nx:Photos	@prefetch
```

That means: make NextCloud `Nx:Photos` match the Photos folder in iCloud Drive. `sync` mirrors (deletes extras on dest, keeping them under `.cloudsync-backups/`). `copy` only adds. `bisync` is two-way after a one-time `cloudsync resync photos`.

`cloudsync run photos` then:

1. Resolves `iCloudDocs/…` to `~/Library/Mobile Documents/com~apple~CloudDocs/…`. `Nx:Photos` is whatever `rclone config` named `Nx`.
2. `@prefetch`: the launcher on the Mac runs `brctl download` first, so dataless iCloud stubs become real bytes rclone can read. The image prints the paths with `cloudsync prefetch-paths <job|all>`.
3. Lists both sides. Aborts if the source looks empty (usual Full Disk Access miss) or a `sync` would delete more than `MAX_DELETE` files.
4. Runs rclone. Writes a log under `~/Library/Logs/cloudsync/`.

`cloudsync dry photos` is the same without writes. `cloudsync schedule install hourly` is the same on a timer. launchd calls the launcher with `run all`, and the Podman machine must be running.

## Quick start

You need Make, Git, and [Podman](https://podman.io) on the Mac. On a Mac, Podman runs in a virtual machine: run `podman machine init` and `podman machine start` once.

From this directory:

```bash
make setup && make build && make install
cloudsync setup
```

That will:

- `make build` check the syntax, build the image `localhost/cloudsync:local` from the tested script, and run `cloudsync help` in it
- `make install` write the launcher `~/.local/bin/cloudsync` (`PREFIX` changes the folder). The launcher runs `localhost/cloudsync:local`, or `ghcr.io/rbe/cloudsync:latest` when the local image does not exist. The variable `CLOUDSYNC_IMAGE` names another image. When the launcher uses the published image, it pulls a newer one before `run`, `dry`, and `resync` if the last pull is older than `IMAGE_PULL_DAYS` days (config file, default 7, `0` = never). A failed or hanging pull (`IMAGE_PULL_TIMEOUT`, default 120 seconds) only prints a warning, and the run goes on with the image on the machine. The time of the last pull is in `~/.local/state/cloudsync/image-pulled`. `cloudsync update` pulls the published image now. The old image stays on the machine until you run `podman image prune`
- `cloudsync setup` seed `~/.config/cloudsync/` from the examples in the image, without overwriting files you already have

If `~/.local/bin` is not **first** on your PATH, add this to `~/.zprofile` and open a new terminal:

```bash
export PATH="$HOME/.local/bin:$PATH"
```

### After setup

1. **Remotes:** `cloudsync rclone config` — runs rclone in the image with your `~/.config/rclone`. Add NextCloud / Filen / OneDrive. Skip this if every job is local or iCloud-only. A remote that needs a browser login may need `rclone authorize` on a machine with a browser, because the browser cannot reach the callback port in the image. This is untested.
2. **Full Disk Access:** grant it to the process that runs the Podman machine (System Settings → Privacy & Security → Full Disk Access). Confirm with `cloudsync doctor`.
   Without this, iCloud looks empty and a `sync` job would try to wipe the destination; cloudsync aborts instead.
3. **Jobs:** `cloudsync edit` — columns are **TAB**-separated (spaces will not parse). Uncomment an example and fix remote names and paths. The editor runs on the Mac, and the image checks the job map afterwards.
4. **Check:** `cloudsync doctor` — Full Disk Access, remotes used by jobs, bisync baselines.
5. **Preview:** `cloudsync dry <job|all>`
6. **Run:** `cloudsync run <job|all>`

`cloudsync help` lists every command. The rules of the tool are the ADRs in [docs/adr/](docs/adr/), and open work is one file for each row in `docs/roadmap/`. `make roadmap` prints the rows.

### What the image sees

The launcher mounts each of these Mac folders at the same path in the image, and sets `HOME` to your home folder: `~/Library/Mobile Documents`, the config folder, the state folder, the log folder, `~/.config/rclone`, and `~/.cache/rclone`. A job path outside these folders, such as `~/Pictures`, is not visible. List more Mac paths, one on each line, in `~/.config/cloudsync/mounts`. The launcher mounts each existing path read-write. A job whose local source or destination is outside the mounted folders stops before rclone starts, and `cloudsync doctor` names it. A file that the extra flags name, such as a `--filter-from` file, must also be in a mounted folder; cloudsync does not check that.

cloudsync keeps the bisync listings in the state folder, `~/.local/state/cloudsync/bisync`, and passes that folder to `rclone bisync --workdir`. An older image let rclone keep them in `~/.cache/rclone/bisync`. If the state folder has no listing of a job and that folder has one, the next `run` or `dry` copies it once and leaves the old file. A scheduled run then needs no `resync`. The old native script kept the listings in `~/Library/Caches/rclone/bisync`, which the image does not see: run `cloudsync resync <job>` once for each such bisync job.

The image with the launcher is the only supported form ([ADR-0008](docs/adr/ADR-0008.md)). The script has no native mode for a Mac: it installs nothing and downloads no rclone.

## Commands

| Command | Purpose |
| --- | --- |
| `setup` | seed the config folder; the image holds rclone |
| `dry <job\|all>` | preview, no writes; also validates the job map |
| `run <job\|all> [--force]` | real run (`--force` skips empty-source / max-delete only) |
| `resync <job>` | first-time bisync baseline |
| `status` / `verify` / `logs` / `doctor` | inspect last run, destination, logs, FDA + job map |
| `edit` | job map in `$EDITOR` on the Mac, then validate tabs / placeholders |
| `validate` | check the job map (tabs, modes, placeholders) |
| `prefetch-paths <job\|all>` | print the iCloud paths that `@prefetch` would materialize |
| `update` | launcher only: pull the newest published image `ghcr.io/rbe/cloudsync:latest` now |
| `rclone …` | launcher only: run rclone in the image with the same folders, such as `cloudsync rclone config` |
| `list [jobs\|backups\|icloud-apps]` | job map, destination snapshots, iCloud containers |
| `schedule install …` | launchd on the Mac (`hourly`, `daily HH:MM`, or interval seconds); also `kick`, `status`, `uninstall` |
| `clean logs` / `clean backups` | prune local logs or destination backup snapshots |

Bare `cloudsync` opens an interactive menu if [fzf](https://github.com/junegunn/fzf) is installed; otherwise it prints the job list. fzf is optional.

## Job map

`~/.config/cloudsync/jobs.tsv` — **one TAB between columns**, not spaces. `cloudsync edit`, `dry`, and `run` reject a space-separated row and leftover `Remote:` placeholders.

```
name<TAB>mode<TAB>source<TAB>dest<TAB>[extra rclone flags]
```

| mode | Behaviour |
| --- | --- |
| `copy` | add/update only; never deletes on dest |
| `sync` | dest mirrors source; deleted/overwritten files go to `.cloudsync-backups/` |
| `bisync` | two-way; run `cloudsync resync <name>` once before the first `run` |

Paths:

- `iCloudDocs/…` — iCloud Drive files (`com~apple~CloudDocs` only)
- `iCloudAll/…` — whole `Mobile Documents` tree (Finder's merged iCloud Drive)
- `Nx:path` / `Filen:path` — rclone remote (`rclone listremotes`); not the placeholder `Remote:`
- `~/…` or `/abs` — local

In extra flags, `@prefetch` makes `brctl download` run on the Mac, so dataless iCloud files become real bytes. A leading `~/` on a flag argument is expanded (rclone will not). See `examples/jobs.tsv` and `examples/icloud.filter`.

## Safety

On real `sync` / `bisync` runs, cloudsync aborts if a side lists 0 files (empty or unreadable — the usual Full Disk Access miss), or if a `sync` would delete more than `MAX_DELETE` files (default 50). `cloudsync run <job> --force` skips that gate only. It does **not** skip job-map validation or the bisync baseline check (`cloudsync resync <job>` is still required before the first bisync run).

A hung rclone would keep the lock of its job, and every later scheduled run of that job would print "already running" and skip. So cloudsync stops the rclone command of a job after `MAX_RUNTIME` seconds (default 21600, which is 6 hours; `0` means no limit). It sends TERM, and KILL after `RUNTIME_KILL_GRACE` seconds (default 30). The run records the outcome `timeout`, prints an error, exits with status 1 so that the launcher notifies you, and frees the lock. `cloudsync status` shows `TIMEOUT`. Both values are in the config file.

Sync backups on the destination are **not** auto-pruned (`cloudsync clean backups`). Per-run logs are pruned after each run unless `AUTO_CLEAN=0` in the config file.

## Files

| What | Where |
| --- | --- |
| Launcher | `~/.local/bin/cloudsync` (written by `make install`) |
| Image | `localhost/cloudsync:local`, or `ghcr.io/rbe/cloudsync` |
| Job map | `~/.config/cloudsync/jobs.tsv` |
| Optional overrides | `~/.config/cloudsync/config` (sourced as bash) |
| More folders for the image | `~/.config/cloudsync/mounts` (one path on each line) |
| Logs | `~/Library/Logs/cloudsync/` |
| State / locks | `~/.local/state/cloudsync/` |
| Sync backups | `<dest>/.cloudsync-backups/<job>/<timestamp>/` |
| Bisync listings | `~/.local/state/cloudsync/bisync/` |

**Stale jobs.** A job is STALE when its last ok result is older than `STALE_HOURS` hours (default 48, `0` turns the check off), or when it never succeeded. `cloudsync status` marks such a job. A job that is commented out in the job map is not checked. At the end of a real `cloudsync run all`, cloudsync prints one error line for each stale job and exits with status 1, so the launcher notification fires. A dry run and the run of one job do not check. cloudsync keeps the time of the last ok result of each job in `~/.local/state/cloudsync/last-ok/` and the names of the stale jobs in `~/.local/state/cloudsync/stale-jobs`.
Scheduled runs use a LaunchAgent that calls the launcher with `run all`. The agent needs a running Podman machine. If the machine is stopped, for example after a restart, the launcher runs `podman machine start` once before it runs the image, unless `PODMAN_MACHINE_START=0` is in the config file (default 1). If the machine stays down, the launcher stops with a message that names the stopped machine. After a failed run with no terminal, the launcher shows a macOS notification, unless `NOTIFY=never` is in the config file. After a failed `run all` the notification also names the stale jobs.

## Development

`make help` lists the targets. Every tool runs in Podman, so the host needs only Make, Git, and Podman.

| Target | Purpose |
| --- | --- |
| `make build` | check the syntax of `cloudsync` with `bash -n`, copy the script and the examples to `build/dist`, build the image, run `cloudsync help` in it, and save the image tar |
| `make test` | run the bats tests in `tests/`, on Linux, with a fake rclone, a fake podman, and fake macOS tools |
| `make format` / `make format-fix` | check or rewrite the scripts with shfmt |
| `make lint` | run shellcheck |
| `make gates` | run the six gates |
| `make install` | write the launcher to `$(PREFIX)/bin`, `~/.local/bin` by default |
| `make uninstall` | remove the launcher. The image, the config, the logs, and the launchd agent stay. Remove the schedule with `cloudsync schedule uninstall` |
| `make publish-container` | CI only: build the image for `linux/amd64` and `linux/arm64` from `build/dist` and push it to `ghcr.io/rbe/cloudsync` |
| `make skills-update` | update the installed RalfSkills |

The Containerfile compiles nothing. The image holds the script that `make build` tested.

## License

MIT. See [LICENSE](LICENSE).

