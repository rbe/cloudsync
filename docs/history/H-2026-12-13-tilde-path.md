---
id: H-2026-12-13-tilde-path
title: A job map path that starts with ~/ resolves to the home folder
status: closed
adrs: [ADR-0005]
skills: [r-develop, r-review, r-record, r-shell]
roadmap: [W-3]
proposals: [P-2]
---

# A job map path that starts with ~/ resolves to the home folder

## Plan

The slice starts from proposal P-2. `resolve_path` in `cloudsync` now removes the leading `~/` with the pattern `\~/`, as `parse_extra` does. Nothing else changes.

## Develop

`resolve_path` in `cloudsync` writes `${1#\~/}`. The new bats test in `tests/job_map.bats` fails on the old code and passes now. shell: the language skill.

## Review

`make gates` passed in a cloud session. security, privacy, ux-ui-design, api-design, observability, performance: no listener, no secret, no personal data, no screen, no API, no new message, no new work.

## Release

The merge of the branch `claude/project-thread-7otgov-tilde-path` into `main` ships this slice.
