---
id: H-2026-12-13-run-time-limit
title: A run time limit for the rclone command of a job
status: closed
adrs: [ADR-0004]
skills: [r-develop, r-review, r-record, r-shell]
roadmap: [W-5]
proposals: []
---

# A run time limit for the rclone command of a job

## Plan

`r-plan` was not invoked. The owner asked for the feature, and the brief fixed the design. A hung rclone keeps the job lock, so each later scheduled run skips the job.

## Develop

`run_limited` in `cloudsync` runs the rclone command under `timeout -k`. `MAX_RUNTIME` (default 21600, 0 = off) and `RUNTIME_KILL_GRACE` (30) are config values. A stop records `timeout` and exits 1. shell: bats tests with a sleeping fake rclone. [ADR-0004](../adr/ADR-0004.md) states the rule.

## Review

`make gates` passed in a cloud session. The image `timeout` is BusyBox, read in the image. security: no listener, no secret. privacy: no personal data. ux-ui-design: `status` shows TIMEOUT. api-design: none. observability: an error line. performance: none.

## Release

The merge of the branch `claude/project-thread-7otgov-run-time-limit` into `main` ships this slice.
