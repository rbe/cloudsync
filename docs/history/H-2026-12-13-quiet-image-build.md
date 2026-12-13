---
id: H-2026-12-13-quiet-image-build
title: Quiet apk install and kcov output in a log file
status: started
adrs: []
skills: [r-github-pipeline, r-shell, r-record]
roadmap: []
proposals: []
---

# Quiet apk install and kcov output in a log file

## Plan

`r-plan` was not invoked. On 13 December 2026 the owner accepted proposals P8 and P9 of the RalfSkills token cost report. RalfSkills states it as rule R-209 (rbe/ralfskills#122): a package install in a Containerfile sends its standard output to `/dev/null`, and errors stay on standard error.

## Develop

`Containerfile` runs `apk add -q`. `COVERAGE_CMD` in the `Makefile` writes each kcov run to `build/logs/kcov-<file>.log` and prints it only when kcov fails, as `templates/Makefile.shell` of `r-shell` does after rbe/ralfskills#122 (rule R-211).

## Review

`make gates` passed in Podman in a cloud session on 13 December 2026. The coverage log has 11 lines. Before, CI printed about 1,400 lines of kcov output. `make image` could not run here, because the proxy refuses cdn.alpinelinux.org. It still showed the apk error with `-q`. CI builds the image.
