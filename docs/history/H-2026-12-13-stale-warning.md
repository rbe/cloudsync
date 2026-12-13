---
id: H-2026-12-13-stale-warning
title: cloudsync reports a stale job
status: closed
adrs: [ADR-0004, ADR-0007]
skills: [r-develop, r-review, r-record, r-shell]
roadmap: [W-6]
proposals: []
---

# cloudsync reports a stale job

## Plan

`r-plan` was not invoked. The owner asked for the feature, and the brief fixed the design. A job can fail for days while each run only prints an error that nobody reads.

## Develop

`STALE_HOURS` (default 48, 0 = off) is a config value. `record_status` keeps the last ok time in `last-ok/<job>`. `status` marks a stale job. A real `run all` prints one error line per stale job, writes `stale-jobs`, and exits 1. The launcher adds the names to the notification. shell: bats tests in `tests/stale.bats` and `tests/launcher.bats`.

## Review

`make gates` passed in a cloud session. security: no listener, no secret. privacy: no personal data. ux-ui-design: `status` text only. api-design: none. observability: one error line per stale job. performance: one file read per job.

## Release

The merge of the branch `claude/project-thread-7otgov-stale-warning` into `main` ships this slice.
