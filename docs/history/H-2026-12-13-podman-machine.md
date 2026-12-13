---
id: H-2026-12-13-podman-machine
title: The launcher starts a stopped Podman machine
status: closed
adrs: [ADR-0007]
skills: [r-develop, r-review, r-record, r-shell]
roadmap: [W-4]
proposals: []
---

# The launcher starts a stopped Podman machine

## Plan

`r-plan` was not invoked. The owner asked for the feature in a list of five, and the brief fixed the design. After a restart of the Mac the Podman machine is stopped, `podman image exists` fails, and the notification wrongly says "no image".

## Develop

`launcher.sh` checks `podman info` on macOS and starts the machine once, unless `PODMAN_MACHINE_START=0` (default 1). If it stays down, the launcher names it and notifies. shell: bats tests with stub `podman` and `uname`. [ADR-0007](../adr/ADR-0007.md) states the rule.

## Review

`make gates` passed in a cloud session. Tests ran in Podman, not on a Mac. security: no listener, no secret. privacy: no personal data. ux-ui-design: no screen. api-design: no API. observability: the launcher prints the cause. performance: one `podman info` call per start.

## Release

The merge of the branch `claude/project-thread-7otgov-podman-machine` into `main` ships this slice.
