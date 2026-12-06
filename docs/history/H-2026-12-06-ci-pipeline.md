---
id: H-2026-12-06-ci-pipeline
title: cloudsync gets a CI pipeline without publish
status: closed
adrs: []
skills: [r-develop, r-github-pipeline, r-shell, r-review, r-record]
roadmap: []
proposals: []
---

# cloudsync gets a CI pipeline without publish

## Plan

`r-plan` was not invoked. On 6 December 2026 the owner decided that cloudsync gets CI without a publish job. The owner asked to install `r-github-pipeline`, to keep the schedule and the `skills-update` job, and to record the divergences: no `publish-container`, no `docs`.

## Develop

`apm.yml` pins RalfSkills v0.25.0 and lists `r-github-pipeline`, and the skills and `apm.lock.yaml` are installed from that tag. The Makefile includes `.claude/skills/r-github-pipeline/sdlc.mk` in place of `project.mk`, before any target, and sets `SDLC_JOBS` and `SDLC_CI` without a publish and a docs entry. `.github/workflows/ci.yml` is the template with the jobs `setup`, `build`, `test`, `report`, the nightly schedule, and the job `skills-update`. `docs/pipeline-rules.md` records the two divergences. `CLAUDE.md` lists the skill and states that the project still publishes nothing, with CI added. The language skill `r-shell` was used for the Makefile.

## Review

`make gates` passed in Podman mode in a cloud session on 6 December 2026. The workflow itself did not run: it needs GitHub. The owner must turn on the repository setting "Allow GitHub Actions to create and approve pull requests" for `skills-update`.

## Release

Not invoked yet.
