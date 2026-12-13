# Glossary

Each row is one term that the user and the agents use for one thing. `r-record` writes each row. The communication contract says when an agent reads this file.

| Term | Meaning | Path |
| --- | --- | --- |
| ADR | An architecture decision record: one file that states a rule for every change, with the reason. | `docs/adr/` |
| backup folder | The folder `.cloudsync-backups` on a destination. It keeps the files that a `sync` job overwrote or deleted. | `cloudsync` |
| bisync baseline | The two listing files that rclone keeps for a `bisync` job after `cloudsync resync <job>`, in the folder `bisync` of the state folder. | `cloudsync` |
| Full Disk Access | The macOS permission that lets a program read iCloud Drive files. It belongs to the process of the Podman machine that runs the image. | none |
| job | One line of the job map: a name, a mode, a source, a destination, and optional rclone flags. | `examples/jobs.tsv` |
| job map | The file `jobs.tsv` in the config folder. It is TAB-separated and holds one job on each line. | `examples/jobs.tsv` |
| launcher | The POSIX `sh` script that `make install` writes to `~/.local/bin/cloudsync`. It runs the image with Podman and does the macOS steps on the host. | `launcher.sh` |
| lock | The folder in the state folder that marks a job as running, with the process number of the run. | `cloudsync` |
| mode | How a job moves files: `copy` adds, `sync` mirrors, and `bisync` goes both ways. | `cloudsync` |
| Podman machine | The virtual machine in which Podman runs containers on macOS. The launcher starts it when it is stopped. | `launcher.sh` |
| safety gate | The check before a real `sync` or `bisync` run that stops an empty source and too many deletions. | `cloudsync` |
| stale job | A job whose last ok result is older than `STALE_HOURS` hours, or that never succeeded. | `cloudsync` |
