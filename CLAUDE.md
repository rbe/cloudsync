# cloudsync

cloudsync is one bash script that drives rclone jobs between iCloud, NextCloud, Filen, and OneDrive from a tab-separated job map.

The script `cloudsync` is bash, not POSIX `sh`, and it targets bash 3.2, the system bash of macOS. [ADR-0001](docs/adr/ADR-0001.md) holds the rule. The tests are bats files in `tests/`, and they run on Linux in Podman.

This project ships as the container image `ghcr.io/rbe/cloudsync`, with a manual publish, and `make install` writes the launcher `~/.local/bin/cloudsync` from `launcher.sh`. The launcher runs the image and does the macOS steps ([ADR-0007](docs/adr/ADR-0007.md)). It publishes no package and no GitHub release. `.github/workflows/ci.yml` runs the gates, tags each new version, and updates the skills, and [`docs/pipeline-rules.md`](docs/pipeline-rules.md) holds its facts.

@.claude/skills/r-project-setup/rules.md
