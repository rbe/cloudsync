# The Makefile of a shell project on project.mk, from the template of
# the r-shell skill.
#
# Every tool runs through a variable that is Podman on this machine:
# shfmt is the formatter, shellcheck is the linter, bats runs the tests,
# and kcov measures coverage. SHELL_FILES names the scripts, because a
# script may have no file extension. The bats tests are the files
# tests/*.bats. A project with no integration entry keeps that command
# as `true`.
#
# The target shell-tooling and the tool variables come from shell.mk of
# the r-shell skill. A new project, or a project with no tests/ folder
# yet, runs
#   make shell-tooling
# once. shell.mk has the details.
#
# format, lint, and build fail until a script of SHELL_FILES exists.
# test, coverage, and test-changed fail until the first bats test exists.

# shell.mk of the r-shell skill sets SHFMT, SHELLCHECK, BATS, SHELL_BASH,
# KCOV, and their images. A project that needs another value sets the
# variable before the include of shell.mk.

# The scripts of the project, relative to the root. Name each one, with
# or without an extension. launcher.sh is the template of the launcher that
# make install writes. A helper script that a test loads goes here too.
SHELL_FILES = cloudsync launcher.sh

SETUP_CMD = true
# A shell script has nothing to compile. The build checks the syntax, writes
# the tested script and its examples to build/dist, and builds the image from
# them (image-ci). The Containerfile compiles nothing.
BUILD_CMD = $(SHELL_BASH) -c 'set -eu; bash -n cloudsync; sh -n launcher.sh; rm -rf build/dist; mkdir -p build/dist; cp cloudsync build/dist/cloudsync; cp -R examples build/dist/examples' && $(MAKE) --no-print-directory image-ci
TEST_CMD = $(BATS) -r $(SHELL_TESTS)
INTEGRATION_CMD = true
FORMAT_CMD = $(SHFMT) -d $(SHELL_FILES) $(SHELL_TESTS)
FORMAT_FIX_CMD = $(SHFMT) -w $(SHELL_FILES) $(SHELL_TESTS)
LINT_CMD = $(SHELLCHECK) -x $(SHELL_FILES)
COVERAGE_CMD = $(SHELL_COVERAGE)
TEST_CHANGED_RUNNER = $(BATS)

# The image of cloudsync: rclone, bash, and the tested script. make install
# writes the launcher from launcher.sh, and the launcher runs the image. The
# launcher passes the mounts itself, so LAUNCH_ARGS and LAUNCH_PREPARE stay
# empty. HOST_PORT is empty because the image opens no port.
PUBLISH_IMAGE = 1
SMOKE_ARGS = help
INSTALL_LAUNCHER = 1
LAUNCHER_TEMPLATE = launcher.sh
HOST_PORT =
IMAGE_FROM_DIST = 1

# After a merge that raises the version in apm.yml, the CI job release-tag
# creates the tag vX.Y.Z.
TAG_VERSION_FILE = apm.yml

include .claude/skills/r-github-pipeline/sdlc.mk
include .claude/skills/r-shell/shell.mk

# Project targets.

.PHONY: clean

clean: ## Remove build/
	rm -rf build
