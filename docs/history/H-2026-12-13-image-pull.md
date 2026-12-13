---
id: H-2026-12-13-image-pull
title: The launcher pulls a newer published image
status: closed
adrs: [ADR-0007]
skills: [r-develop, r-review, r-record, r-shell]
roadmap: [W-7]
proposals: []
---

# The launcher pulls a newer published image

## Plan

`r-plan` was not invoked. The owner asked for the feature, and the brief fixed the design. Before, a scheduled run never got a newer published image, because the launcher pulled only when the image was absent.

## Develop

When the launcher uses the published image, it pulls before `run`, `dry`, and `resync` if the last pull is older than `IMAGE_PULL_DAYS` (default 7, 0 = never). A failed or hanging pull (`IMAGE_PULL_TIMEOUT`, default 120 s) only warns. The time is in `image-pulled`. `cloudsync update` pulls now. shell: bats tests with a stub `podman`.

## Review

`make gates` passed in a cloud session. security: no listener, no secret. privacy: no personal data. ux-ui-design: none. api-design: the new command `update`. observability: warnings on standard error. performance: one pull per week.

## Release

The merge of the branch `claude/project-thread-7otgov-image-pull` into `main` ships this slice.
