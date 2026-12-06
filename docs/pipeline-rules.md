# Pipeline rules

The rules of the pipeline stand once, in the skills `r-project-setup` (the Make contract) and `r-github-pipeline` (the GitHub contract, the publish rules with `AUTO_PUBLISH`, versions, cleanup, and retention). This file does not repeat them. It holds only the facts of this repository and its divergences.

## This repository

| | |
| --- | --- |
| Default branch | `main` |
| Toolchain | The tools run in Podman through `r-shell` (`shfmt`, `shellcheck`, `bats`, `kcov`) and `r-project-setup`. The script is bash 3.2 ([ADR-0001](adr/ADR-0001.md)). |
| Jobs | `setup`, `build`, `test`, `report`, and `skills-update` (nightly) |
| Delivery | The script `cloudsync`, copied by `make install` to `~/.local/bin`. |

`build` runs `bash -n` on the script. `test` runs the six gates: `make editorconfig`, `make format`, `make lint`, `make test`, `make integration`, and `make coverage`. `make integration` is `true`, because cloudsync has no integration entry. `report` is the last job.

## Divergences

Each entry names the shared rule, what differs, and why. A toolchain difference belongs here.

- Rule: the job graph includes `publish-container` after `build` and `test`. Here: `ci.yml` has no `publish-container` job, `SDLC_JOBS` has none, and the Makefile sets no `IMAGE` and no `PUBLISH_IMAGE`. Why: cloudsync is a script that `make install` copies to the machine of the user. It has no image.
- Rule: the job graph includes `docs` beside `build` and `test`. Here: `SDLC_CI` has no `docs`, and the workflow has no `docs` job. Why: nothing in this repository renders documentation.
