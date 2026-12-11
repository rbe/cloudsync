# Pipeline rules

The rules of the pipeline stand once, in the skills `r-project-setup` (the Make contract) and `r-github-pipeline` (the GitHub contract, the publish rules with `AUTO_PUBLISH`, versions, cleanup, and retention). This file does not repeat them. It holds only the facts of this repository and its divergences.

## This repository

| | |
| --- | --- |
| Image | `ghcr.io/rbe/cloudsync` |
| Default branch | `main` |
| Toolchain | The tools run in Podman through `r-shell` (`shfmt`, `shellcheck`, `bats`, `kcov`) and `r-project-setup`. The script is bash 3.2 ([ADR-0001](adr/ADR-0001.md)). |
| Jobs | `setup`, `build`, `test`, `publish-container`, `report`, and `skills-update` (nightly) |
| Delivery | The container image, with a manual publish, and the launcher that `make install` writes to `~/.local/bin` from `launcher.sh` ([ADR-0007](adr/ADR-0007.md)). |

`build` runs `bash -n` on the script and `sh -n` on the launcher, copies the script and `examples/` to `build/dist`, builds the image from them, and runs `cloudsync help` in it. `build` uploads `build/dist`, and `publish-container` builds the image for `linux/amd64` and `linux/arm64` from it. `test` runs the six gates: `make editorconfig`, `make format`, `make lint`, `make test`, `make integration`, and `make coverage`. `make integration` is `true`, because cloudsync has no integration entry. `report` is the last job.

## Divergences

Each entry names the shared rule, what differs, and why. A toolchain difference belongs here.

None. The image installs two third-party packages (`bash` and `tzdata`) with `apk` and compiles nothing, which the image rule allows.
