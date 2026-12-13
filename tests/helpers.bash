# Shared setup of the bats tests of cloudsync. A test file loads it with
# `load helpers` and calls setup_cloudsync from its setup function.
#
# Every folder that cloudsync reads or writes is under BATS_TEST_TMPDIR. The
# fake rclone, the fake fzf, and the fake launchctl are the only tools of
# that name that the script can find first, so no test reaches a cloud, a
# network, launchd, or the real home folder.

setup_cloudsync() {
  SCRIPT="$BATS_TEST_DIRNAME/../cloudsync"
  export HOME="$BATS_TEST_TMPDIR/home"
  export CLOUDSYNC_CONFIG_DIR="$BATS_TEST_TMPDIR/config"
  export CLOUDSYNC_STATE_DIR="$BATS_TEST_TMPDIR/state"
  export CLOUDSYNC_LOG_DIR="$BATS_TEST_TMPDIR/logs"
  export FAKE_BIN="$BATS_TEST_TMPDIR/fake-bin"
  export PATH="$FAKE_BIN:$PATH"
  export FAKE_RCLONE_DIR="$BATS_TEST_TMPDIR/fake-rclone"
  unset XDG_CONFIG_HOME XDG_STATE_HOME XDG_CACHE_HOME EDITOR
  mkdir -p "$HOME" "$FAKE_BIN" "$CLOUDSYNC_CONFIG_DIR" "$FAKE_RCLONE_DIR"
  cp "$BATS_TEST_DIRNAME/fake-rclone" "$FAKE_BIN/rclone"
  printf '#!/bin/bash\nexit 1\n' >"$FAKE_BIN/fzf"
  chmod 755 "$FAKE_BIN/rclone" "$FAKE_BIN/fzf"
  JOBS="$CLOUDSYNC_CONFIG_DIR/jobs.tsv"
  CALLS="$FAKE_RCLONE_DIR/calls"
  : >"$CALLS"
}

# Run the script with the arguments. The result is in $status and $output.
run_cloudsync() {
  run bash "$SCRIPT" "$@"
}

# Write the job map from the lines given. \t in a line is a TAB.
write_jobs() {
  local line
  : >"$JOBS"
  for line in "$@"; do
    printf '%b\n' "$line" >>"$JOBS"
  done
}

# The folder that cloudsync passes to rclone bisync as --workdir.
bisync_workdir() {
  printf '%s/bisync' "$CLOUDSYNC_STATE_DIR"
}

# The default folder of rclone in the image, where the listings were before.
old_bisync_workdir() {
  printf '%s/.cache/rclone/bisync' "$HOME"
}

# Make both listing files of a bisync job exist. The paths are the resolved
# source and destination of the job, such as /srv/a and /srv/b. $3 is the
# folder, bisync_workdir by default.
write_bisync_baseline() {
  local dir="${3:-$(bisync_workdir)}" base
  base="$dir/$(canonical_path "$1")..$(canonical_path "$2")"
  mkdir -p "$dir"
  printf 'listing of %s\n' "$1" >"$base.path1.lst"
  printf 'listing of %s\n' "$2" >"$base.path2.lst"
}

# rclone names a listing file after the path with each slash as an underscore.
canonical_path() {
  printf '%s' "${1#/}" | tr '/' '_'
}

# The rclone commands that changed something, from the fake call record.
rclone_writes() {
  grep -E '^(copy|sync|bisync|purge|rmdirs) ' "$CALLS" | grep -v -- '--dry-run' || true
}

# A stand-in for a tool of the Mac, such as brctl, osascript, or launchctl. It
# records its name and arguments in $TOOLS_LOG, and exits with status $2.
# The folder $1 comes first on PATH.
fake_tool() {
  local name="$1" dir="$2" status="${3:-0}"
  mkdir -p "$dir"
  printf '#!/bin/sh\nprintf "%%s\\n" "%s $*" >>"%s"\nexit %s\n' "$name" "$TOOLS_LOG" "$status" >"$dir/$name"
  chmod 755 "$dir/$name"
}
