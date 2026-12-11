---
id: H-2026-12-11-image-and-launcher
title: cloudsync ships as an image with a launcher
status: started
adrs: [ADR-0007, ADR-0002, ADR-0003]
skills: [r-develop, r-shell, r-github-pipeline, r-record]
roadmap: []
proposals: []
---

# cloudsync ships as an image with a launcher

## Plan

`r-plan` was not invoked. On 11 December 2026 Ralf decided on a card that cloudsync becomes a container image with rclone and the job logic, and that a launcher on the Mac runs the macOS-only steps. [ADR-0007](../adr/ADR-0007.md) records the decision. Ralf tests the iCloud reads through the Podman machine on his Mac later. The cloud session had no Mac.

## Develop

`apm.yml` pins RalfSkills to commit `d610303a3049dd160112528bd6e648dcf4eb0de4` of PR 91, which becomes v0.34.0. The Makefile sets `INSTALL_LAUNCHER = 1`, `PUBLISH_IMAGE = 1`, and builds the image from `build/dist`. `make build` also copies the script and `examples/` to `build/dist`. The Containerfile uses the rclone image 1.76.1, which was the newest tag in the registry, and adds `bash` and `tzdata`. `ci.yml` follows the new template with the JAR blocks and the job `publish-container`.

The script has a container mode (`CLOUDSYNC_CONTAINER=1`), the commands `prefetch-paths` and `validate`, a date fallback for the age of a backup snapshot, and the variable `CLOUDSYNC_EXAMPLES_DIR`. `launcher.sh` is the template of the launcher. The tests `container.bats` and `launcher.bats` prove the new behaviour with fake tools. `README.md`, `CLAUDE.md`, `docs/pipeline-rules.md`, and the glossary describe the image. The language skill `r-shell` was used.

## Review

Not invoked yet.

## Release

Not invoked yet.
