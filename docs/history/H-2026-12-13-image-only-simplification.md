---
id: H-2026-12-13-image-only-simplification
title: cloudsync runs only in the image, and the script is simpler
status: started
adrs: [ADR-0004, ADR-0005, ADR-0006, ADR-0007, ADR-0008]
skills: [r-develop, r-shell, r-record]
roadmap: []
proposals: []
---

# cloudsync runs only in the image, and the script is simpler

## Plan

`r-plan` was not invoked. Ralf asked to implement every simplification of the last code-quality report, and decided that the image with the launcher is the only supported form. His goal is that cloudsync runs reliably and unattended from launchd. Each change keeps clear exit codes, the failure notification of the launcher, and the empty-source check of the safety gate.

## Develop

The script `cloudsync` has no native macOS mode now. [ADR-0008](../adr/ADR-0008.md) states the rule and supersedes [ADR-0003](../adr/ADR-0003.md). The native `setup`, `schedule`, `edit`, the rclone download, the bin folder on `PATH`, `brctl`, and `osascript` are gone from the script. `setup` only seeds the config folder. The tests of the native install, the native schedule, the native edit, and the doctor checks of the rclone copy were removed with that code: three in `command_line.bats`, three in `job_map.bats`, five in `doctor.bats`, and two in `container.bats`. The roadmap rows W-1 and W-2 and the proposal P-1 were deleted, because the native `setup` that they describe is gone.

The launcher holds the folder defaults alone, and the script stops when one of the three `CLOUDSYNC_*_DIR` values is missing ([ADR-0006](../adr/ADR-0006.md)). The script reads the job map through `job_rows` with one comment rule, and `for_target` runs one job or all. An indented comment line no longer makes `run all` fail, and a last line without a newline is a job ([ADR-0005](../adr/ADR-0005.md)). `run_job` no longer checks the job map again for each job. `_do_job` is split into `bisync_ready`, `safety_gate`, `job_command`, and `log_summary`, and the exclude of the backup folder is the one array `BACKUP_EXCLUDE`.

The empty-source check uses `rclone lsf --recursive --files-only` into `head -n 1` in place of `rclone size` ([ADR-0004](../adr/ADR-0004.md)). An rclone error other than SIGPIPE still stops the run. I ran the check against rclone v1.76.1, the version of the image, on Linux: a folder with 20000 files, an unreadable folder, a folder with an unreadable subfolder, an empty folder, and a missing folder gave the expected result.

`rclone bisync` gets `--workdir` in the state folder, and the baseline check reads that folder. A run copies the listings of a job once from `~/.cache/rclone/bisync`, the earlier default of rclone in the image, and keeps the old files. It runs no resync on its own.

The launcher starts no `prefetch-paths` container when no job line names `@prefetch`. `list backups` sums the sizes from one `rclone lsjson` for each backup base, and `clean backups --keep` reuses the listing of `backups_enumerate`. `clean backups` now exits 1 for a `--keep` or `--days` that is no number and for a failed purge. I read in the code that before, a `--keep` that was no number purged every snapshot, and a failed purge exited 0. `doctor` runs `rclone listremotes` once.

The finding to have the image print the local paths of the job map, so that the launcher mounts them, was not done. A job path can name a folder that does not exist yet or that the Podman machine does not share, and the extra flags can name more paths. In its place, the launcher passes the mounted folders in `CLOUDSYNC_MOUNTS`, and a job with a local path outside them stops before rclone starts ([ADR-0007](../adr/ADR-0007.md)). The `mounts` file stays. The Makefile was not changed: the image block comes from the shared makefiles, and `make coverage` stays one of the six gates.

Each new behaviour has a bats test with the `id:` line of its file. The regression tests for the comment rule, the last line, `--keep`, and the failed purge failed on the code before the fix. I ran them against that code.

The cloud session has no Podman, so the tools ran in host mode (`TOOLS=host`). `make host-tools` installed the Python tools and editorconfig-checker. No target installs shfmt, shellcheck, bats, or kcov for host mode. I installed shfmt v3.10.0, shellcheck v0.10.0, and bats v1.11.1, the versions of the images, in `/tmp/tools` outside the repository. kcov has no package here, so `make coverage` and `make test-changed` did not run. The language skill `r-shell` was used. `r-review` runs the gates.

Two launchd gaps were closed after the first push. The agent PATH now names the folder of the podman that ran `schedule install`, and `/opt/podman/bin`, where the Podman installer puts podman. A `run`, `dry`, or `resync` that stops before the image starts, because podman or the image is missing, now sends the failure notification. Each has a bats test in `tests/launcher.bats`.

## Review

`make gates TOOLS=host` passed after the last commit. kcov v44 was built from source for host mode; the image pins v42. Nothing ran under bash 3.2, in Podman, or under launchd.

## Release

Not invoked yet.
