# cloudsync

macOS orchestrator for [rclone](https://rclone.org) jobs between iCloud, NextCloud, Filen, and OneDrive.

iCloud is read from local paths under `~/Library/Mobile Documents`, not rclone's `iclouddrive` backend. Stock `/bin/bash` 3.2 is enough — Homebrew is not required.

**TL;DR.** Write a tab-separated job map. Each row is one rclone job (copy, sync, or bisync). `cloudsync setup` copies this script and a stable rclone into `~/.local/bin`. Grant Full Disk Access to **that** rclone, then `cloudsync dry` / `run`. iCloud is a folder on disk; other clouds are rclone remotes.

## How it works

One job is one line in `~/.config/cloudsync/jobs.tsv` (tabs, not spaces):

```
photos	sync	iCloudDocs/Photos	Nx:Photos	@prefetch
```

That means: make NextCloud `Nx:Photos` match the Photos folder in iCloud Drive. `sync` mirrors (deletes extras on dest, keeping them under `.cloudsync-backups/`). `copy` only adds. `bisync` is two-way after a one-time `cloudsync resync photos`.

`cloudsync run photos` then:

1. Resolves `iCloudDocs/…` to `~/Library/Mobile Documents/com~apple~CloudDocs/…`. `Nx:Photos` is whatever `rclone config` named `Nx`.
2. `@prefetch` runs `brctl download` so dataless iCloud stubs become real bytes rclone can read.
3. Lists both sides. Aborts if the source looks empty (usual Full Disk Access miss) or a `sync` would delete more than `MAX_DELETE` files.
4. Runs rclone. Writes a log under `~/Library/Logs/cloudsync/`.

`cloudsync dry photos` is the same without writes. `cloudsync schedule install hourly` is the same on a timer (launchd does not inherit Terminal's Full Disk Access — grant it to `~/.local/bin/rclone`).

## Quick start

From this directory:

```bash
./cloudsync setup
```

That will:

- copy this script to `~/.local/bin/cloudsync` (not a symlink; the git clone is not load-bearing)
- install rclone at `~/.local/bin/rclone` (even if Homebrew already has one — that copy is the Full Disk Access target; `cloudsync setup --upgrade` refreshes it)
- seed `~/.config/cloudsync/` from `examples/` without overwriting files you already have

`make install` copies only the script to `~/.local/bin`. It does not fetch rclone or seed the config, so run `./cloudsync setup` for the full first-run path. `./cloudsync setup --upgrade` re-fetches rclone, and `cloudsync doctor` checks the setup.

If `~/.local/bin` is not **first** on your PATH, add this to `~/.zprofile` and open a new terminal:

```bash
export PATH="$HOME/.local/bin:$PATH"
```

### After setup

1. **Remotes:** `rclone config` — add NextCloud / Filen / OneDrive. Skip this if every job is local or iCloud-only.
2. **Full Disk Access:** grant it to **`~/.local/bin/rclone`** (confirm with `cloudsync doctor`).  
   System Settings → Privacy & Security → Full Disk Access.  
   Without this, iCloud looks empty and a `sync` job would try to wipe the destination; cloudsync aborts instead. Homebrew rclone is the wrong target — FDA on that path breaks after `brew upgrade rclone`.
3. **Jobs:** `cloudsync edit` — columns are **TAB**-separated (spaces will not parse). Uncomment an example and fix remote names and paths.
4. **Check:** `cloudsync doctor` — Full Disk Access, remotes used by jobs, bisync baselines.
5. **Preview:** `cloudsync dry <job|all>`
6. **Run:** `cloudsync run <job|all>`

`cloudsync help` lists every command. The rules of the tool are the ADRs in [docs/adr/](docs/adr/), and open work is [docs/ROADMAP.md](docs/ROADMAP.md).

## Commands

| Command | Purpose |
| --- | --- |
| `setup [--upgrade]` | copy this script + rclone into `~/.local/bin`; seed config |
| `dry <job\|all>` | preview, no writes; also validates the job map |
| `run <job\|all> [--force]` | real run (`--force` skips empty-source / max-delete only) |
| `resync <job>` | first-time bisync baseline |
| `status` / `verify` / `logs` / `doctor` | inspect last run, destination, logs, FDA + job map |
| `edit` | job map in `$EDITOR`, then validate tabs / placeholders |
| `list [jobs\|backups\|icloud-apps]` | job map, destination snapshots, iCloud containers |
| `schedule install …` | launchd (`hourly`, `daily HH:MM`, or interval seconds) |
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

In extra flags, `@prefetch` runs `brctl download` so dataless iCloud files become real bytes. A leading `~/` on a flag argument is expanded (rclone will not). See `examples/jobs.tsv` and `examples/icloud.filter`.

## Safety

On real `sync` / `bisync` runs, cloudsync aborts if a side lists 0 files (empty or unreadable — the usual Full Disk Access miss), or if a `sync` would delete more than `MAX_DELETE` files (default 50). `cloudsync run <job> --force` skips that gate only. It does **not** skip job-map validation or the bisync baseline check (`cloudsync resync <job>` is still required before the first bisync run).

Sync backups on the destination are **not** auto-pruned (`cloudsync clean backups`). Per-run logs are pruned after each run unless `AUTO_CLEAN=0` in the config file.

## Files

| What | Where |
| --- | --- |
| Installed command | `~/.local/bin/cloudsync` (copy; refresh with `./cloudsync setup` from the clone) |
| rclone (FDA target) | `~/.local/bin/rclone` (`cloudsync setup --upgrade` to refresh) |
| Job map | `~/.config/cloudsync/jobs.tsv` |
| Optional overrides | `~/.config/cloudsync/config` (sourced as bash) |
| Logs | `~/Library/Logs/cloudsync/` |
| State / locks | `~/.local/state/cloudsync/` |
| Sync backups | `<dest>/.cloudsync-backups/<job>/<timestamp>/` |
| Bisync listings | `~/Library/Caches/rclone/bisync/` |

Scheduled runs use a LaunchAgent whose PATH includes `~/.local/bin`, so they find the rclone that `setup` installed. Terminal often already has Full Disk Access; launchd does not inherit it — grant FDA to **`~/.local/bin/rclone`**, then `cloudsync schedule kick` and `cloudsync status` to confirm.

## Development

`make help` lists the targets. Every tool runs in Podman, so the host needs only Make, Git, and Podman.

| Target | Purpose |
| --- | --- |
| `make build` | check the syntax of `cloudsync` with `bash -n` (replaces the old `make check`) |
| `make test` | run the bats tests in `tests/`, on Linux, with a fake rclone |
| `make format` / `make format-fix` | check or rewrite the script with shfmt |
| `make lint` | run shellcheck |
| `make gates` | run the six gates |
| `make install` | copy `cloudsync` to `$(PREFIX)/bin`, `~/.local/bin` by default |
| `make uninstall` | remove that copy. rclone, the config, the logs, and the launchd agent stay. Remove the schedule with `cloudsync schedule uninstall` |
| `make skills-update` | update the installed RalfSkills |

The old `make setup`, `make upgrade`, and `make doctor` are script commands now: `./cloudsync setup`, `./cloudsync setup --upgrade`, and `cloudsync doctor`.

## License

MIT. See [LICENSE](LICENSE).

