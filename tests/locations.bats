# id: ADR-0006
# id: ADR-0002

load helpers

setup() {
  setup_cloudsync
}

@test "the CLOUDSYNC variables set the folders that help prints" {
  run_cloudsync help
  [ "$status" -eq 0 ]
  [[ "$output" == *"jobs map : $CLOUDSYNC_CONFIG_DIR/jobs.tsv"* ]]
  [[ "$output" == *"config   : $CLOUDSYNC_CONFIG_DIR/config"* ]]
  [[ "$output" == *"logs     : $CLOUDSYNC_LOG_DIR"* ]]
}

@test "cloudsync creates the config, log, state, and lock folders" {
  rm -rf "$CLOUDSYNC_CONFIG_DIR"
  run_cloudsync help
  [ -d "$CLOUDSYNC_CONFIG_DIR" ]
  [ -d "$CLOUDSYNC_LOG_DIR" ]
  [ -d "$CLOUDSYNC_STATE_DIR/locks" ]
}

@test "the XDG variables set the config and state folders when no CLOUDSYNC variable is set" {
  unset CLOUDSYNC_CONFIG_DIR CLOUDSYNC_STATE_DIR
  XDG_CONFIG_HOME="$BATS_TEST_TMPDIR/xdg-config" XDG_STATE_HOME="$BATS_TEST_TMPDIR/xdg-state" run_cloudsync help
  [[ "$output" == *"jobs map : $BATS_TEST_TMPDIR/xdg-config/cloudsync/jobs.tsv"* ]]
  [ -d "$BATS_TEST_TMPDIR/xdg-state/cloudsync/locks" ]
}

@test "the defaults are under the home folder" {
  unset CLOUDSYNC_CONFIG_DIR CLOUDSYNC_STATE_DIR CLOUDSYNC_LOG_DIR
  run_cloudsync help
  [[ "$output" == *"jobs map : $HOME/.config/cloudsync/jobs.tsv"* ]]
  [[ "$output" == *"logs     : $HOME/Library/Logs/cloudsync"* ]]
  [ -d "$HOME/.local/state/cloudsync/locks" ]
}

@test "the config file replaces a default" {
  printf 'LOG_RETENTION_DAYS=7\n' >"$CLOUDSYNC_CONFIG_DIR/config"
  run_cloudsync clean logs --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"logs older than 7d"* ]]
}

@test "the option --days replaces the retention of the config" {
  run_cloudsync clean logs --days 3 --dry-run
  [[ "$output" == *"logs older than 3d"* ]]
}

@test "logs says so when there is no log" {
  run_cloudsync logs
  [ "$status" -eq 0 ]
  [[ "$output" == *"No logs yet in $CLOUDSYNC_LOG_DIR"* ]]
}

@test "a real run writes its log into the log folder" {
  write_jobs 'photos\tcopy\t/src\t/dst'
  run_cloudsync run photos
  [ "$status" -eq 0 ]
  [[ "$output" == *"log: $CLOUDSYNC_LOG_DIR/photos-"* ]]
}

@test "clean logs removes an old run log and keeps a new one" {
  mkdir -p "$CLOUDSYNC_LOG_DIR"
  : >"$CLOUDSYNC_LOG_DIR/old-1.log"
  : >"$CLOUDSYNC_LOG_DIR/new-1.log"
  touch -d "2000-01-01 00:00:00" "$CLOUDSYNC_LOG_DIR/old-1.log"
  run_cloudsync clean logs
  [ "$status" -eq 0 ]
  [ ! -e "$CLOUDSYNC_LOG_DIR/old-1.log" ]
  [ -e "$CLOUDSYNC_LOG_DIR/new-1.log" ]
}

@test "clean logs --dry-run removes nothing" {
  mkdir -p "$CLOUDSYNC_LOG_DIR"
  : >"$CLOUDSYNC_LOG_DIR/old-1.log"
  touch -d "2000-01-01 00:00:00" "$CLOUDSYNC_LOG_DIR/old-1.log"
  run_cloudsync clean logs --dry-run
  [ -e "$CLOUDSYNC_LOG_DIR/old-1.log" ]
  [[ "$output" == *"rm   $CLOUDSYNC_LOG_DIR/old-1.log"* ]]
}

@test "clean logs caps the launchd logs and clears a stale lock" {
  mkdir -p "$CLOUDSYNC_LOG_DIR" "$CLOUDSYNC_STATE_DIR/locks/stale.lock"
  seq 1 2500 >"$CLOUDSYNC_LOG_DIR/launchd.out.log"
  touch -d "2000-01-01 00:00:00" "$CLOUDSYNC_STATE_DIR/locks/stale.lock"
  run_cloudsync clean logs
  [ "$status" -eq 0 ]
  [ "$(wc -l <"$CLOUDSYNC_LOG_DIR/launchd.out.log" | tr -d ' ')" -eq 2000 ]
  [ ! -d "$CLOUDSYNC_STATE_DIR/locks/stale.lock" ]
}

@test "verify compares sizes by default and hashes with --deep" {
  write_jobs 'photos\tcopy\t/src\t/dst'
  run_cloudsync verify photos
  [ "$status" -eq 0 ]
  grep -q '^check /src /dst --one-way --log-file .* --size-only' "$CALLS"
  : >"$CALLS"
  run_cloudsync verify photos --deep
  [ "$status" -eq 0 ]
  grep -q '^check /src /dst --one-way' "$CALLS"
  ! grep -q -- '--size-only' "$CALLS"
}

@test "verify of an unknown job exits 1" {
  write_jobs 'photos\tcopy\t/src\t/dst'
  run_cloudsync verify nope
  [ "$status" -eq 1 ]
  [[ "$output" == *"Unknown job: nope"* ]]
}

@test "status lists a job that never ran" {
  write_jobs 'photos\tcopy\t/src\t/dst'
  run_cloudsync status
  [ "$status" -eq 0 ]
  [[ "$output" == *"photos"*"never"*"(not run yet)"* ]]
}
