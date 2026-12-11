# cloudsync

cloudsync is one bash script that drives rclone jobs between iCloud, NextCloud, Filen, and OneDrive from a tab-separated job map.

`CLAUDE.md` is the only entry file. The skills are under `.claude/skills/`.

Stages, in order: `r-plan`, `r-develop`, `r-review`, `r-release`. A new or vague request starts at `r-plan`. A request that names a source file, a failing test, or a roadmap defect starts at `r-develop`. Other skills: `r-record`, `r-project-report`, `r-project-setup`, `r-onboard`, `r-migrate-docs`, `r-github-pipeline`, `r-system-state-report` (say `state report`), `r-board-merge-report`, `r-board-merge`, `r-skills-review`, `r-component-upgrade`. Language skills: `r-shell`. Subskills `r-plan` asks and `r-review` checks: `r-security`, `r-privacy`, `r-ux-ui-design`, `r-api-design`, `r-observability`, `r-performance`. A project skill is an extra name listed here. If `CLAUDE.md` lists a project skill `<project>-<stage>`, the stage reads it after its own steps. The addendum holds only what is true for that project. There is no project skill.

The script `cloudsync` is bash, not POSIX `sh`, and it targets bash 3.2, the system bash of macOS. [ADR-0001](docs/adr/ADR-0001.md) holds the rule. The tests are bats files in `tests/`, and they run on Linux in Podman.

This project ships as the container image `ghcr.io/rbe/cloudsync`, with a manual publish, and `make install` writes the launcher `~/.local/bin/cloudsync` from `launcher.sh`. The launcher runs the image and does the macOS steps ([ADR-0007](docs/adr/ADR-0007.md)). It publishes no package and no GitHub release. `.github/workflows/ci.yml` runs the gates and updates the skills, and [`docs/pipeline-rules.md`](docs/pipeline-rules.md) holds its facts. The skills are installed with APM from `apm.yml`, and `apm.lock.yaml` pins the commit of `rbe/ralfskills`.

In-progress work is a row in `docs/ROADMAP.md`. A defect and an open question are rows there too. An architecture or development rule is an ADR in `docs/adr/`. Work for later is a file in `docs/proposals/`. A started slice is a file in `docs/history/`. A test names the ADR it proves with `id:`. An id in a document is a link. `make links` writes the links.

The general rules, the Agents section, and the communication contract stand once, in `rules.md` of `r-project-setup`. The next line imports that file. Do not copy it here.

@.claude/skills/r-project-setup/rules.md
