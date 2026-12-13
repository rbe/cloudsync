# id: ADR-0007
# id: ADR-0008

load helpers

setup() {
  setup_cloudsync
  printf 'NOTIFY=always\n' >"$CLOUDSYNC_CONFIG_DIR/config"
  TOOLS_LOG="$BATS_TEST_TMPDIR/tools.log"
  : >"$TOOLS_LOG"
  fake_tool brctl "$FAKE_BIN"
  fake_tool osascript "$FAKE_BIN"
  fake_tool launchctl "$FAKE_BIN"
  fake_tool curl "$FAKE_BIN"
  fake_tool editor "$FAKE_BIN"
  ICLOUD="$HOME/Library/Mobile Documents"
}

@test "setup seeds the config folder and installs and downloads nothing" {
  rm -rf "$CLOUDSYNC_CONFIG_DIR"
  run_cloudsync setup
  [ "$status" -eq 0 ]
  [ -f "$JOBS" ]
  [ -f "$CLOUDSYNC_CONFIG_DIR/config" ]
  [ -f "$CLOUDSYNC_CONFIG_DIR/icloud.filter" ]
  [ ! -e "$FAKE_BIN/cloudsync" ]
  [ ! -s "$TOOLS_LOG" ]
}

@test "setup works on a system that is not macOS" {
  run_cloudsync setup
  [ "$status" -eq 0 ]
  [[ "$output" != *"is for macOS"* ]]
}

@test "setup seeds from the examples folder that CLOUDSYNC_EXAMPLES_DIR names" {
  mkdir -p "$BATS_TEST_TMPDIR/examples"
  printf '#seeded-job\n' >"$BATS_TEST_TMPDIR/examples/jobs.tsv"
  rm -f "$JOBS"
  CLOUDSYNC_EXAMPLES_DIR="$BATS_TEST_TMPDIR/examples" run_cloudsync setup
  [ "$status" -eq 0 ]
  [ "$(cat "$JOBS")" = "#seeded-job" ]
}

@test "schedule and edit exit 1 in the image, name the launcher, and call no Mac tool" {
  write_jobs 'photos\tcopy\t/src\t/dst'
  run_cloudsync schedule install hourly
  [ "$status" -eq 1 ]
  [[ "$output" == *"schedule: the launcher runs it on the Mac"* ]]
  EDITOR="$FAKE_BIN/editor" run_cloudsync edit
  [ "$status" -eq 1 ]
  [[ "$output" == *"edit: the launcher runs it on the Mac"* ]]
  [ ! -s "$TOOLS_LOG" ]
  [ ! -e "$HOME/Library/LaunchAgents" ]
}

@test "a run does not call brctl, even for an @prefetch job" {
  write_jobs "photos\tcopy\tiCloudAll\t/dst\t@prefetch"
  run_cloudsync run photos
  [ "$status" -eq 0 ]
  [ -n "$(rclone_writes)" ]
  [ ! -s "$TOOLS_LOG" ]
}

@test "a run does not call osascript when a job fails" {
  write_jobs 'photos\tcopy\t/src\t/dst'
  printf '1\n' >"$FAKE_RCLONE_DIR/exit-code"
  run_cloudsync run photos
  [ "$status" -eq 1 ]
  [ ! -s "$TOOLS_LOG" ]
}

@test "prefetch-paths prints the iCloud paths of the @prefetch jobs and changes nothing" {
  write_jobs \
    "a\tcopy\tiCloudAll\tNx:a\t@prefetch" \
    "b\tcopy\tiCloudDocs/Photos\tNx:b" \
    "c\tcopy\tNx:c\tiCloudDocs/Docs\t@prefetch --exclude x" \
    "d\tcopy\t/src\t/dst\t@prefetch"
  run_cloudsync prefetch-paths all
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "$ICLOUD" ]
  [ "${lines[1]}" = "$ICLOUD/com~apple~CloudDocs/Docs" ]
  [ "${#lines[@]}" -eq 2 ]
  run_cloudsync prefetch-paths a
  [ "$output" = "$ICLOUD" ]
  run_cloudsync prefetch-paths b
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ ! -s "$CALLS" ]
  [ ! -s "$TOOLS_LOG" ]
  [ ! -d "$HOME/.cloudsync-backups" ]
}

@test "prefetch-paths exits 1 for an unknown job and for a missing argument" {
  write_jobs 'photos\tcopy\t/src\t/dst'
  run_cloudsync prefetch-paths nope
  [ "$status" -eq 1 ]
  [[ "$output" == *"Unknown job: nope"* ]]
  run_cloudsync prefetch-paths
  [ "$status" -eq 1 ]
  [[ "$output" == *"prefetch-paths <job|all>"* ]]
}

@test "validate accepts a good job map and rejects a line with spaces" {
  write_jobs 'photos\tcopy\t/src\t/dst'
  run_cloudsync validate
  [ "$status" -eq 0 ]
  [[ "$output" == *"job map OK"* ]]
  printf 'bad line here\n' >>"$JOBS"
  run_cloudsync validate
  [ "$status" -eq 1 ]
  [[ "$output" == *"no TAB"* ]]
}

@test "list backups reads the age of a snapshot with the date of the image" {
  write_jobs 'photos\tsync\t/src\tNx:Photos'
  printf 'photos/\n' >"$FAKE_RCLONE_DIR/lsf-Nx_.cloudsync-backups"
  printf '20200101-000000/\n' >"$FAKE_RCLONE_DIR/lsf-Nx_.cloudsync-backups_photos"
  run_cloudsync list backups
  [ "$status" -eq 0 ]
  [[ "$output" == *"20200101-000000"* ]]
  [[ "$output" =~ photos\ +20200101-000000\ +[0-9]+d ]]
}

@test "doctor reports the rclone of the image" {
  write_jobs 'photos\tcopy\t/src\t/dst'
  run_cloudsync doctor
  [ "$status" -eq 0 ]
  [[ "$output" == *"image     : cloudsync and rclone run in the container image"* ]]
  [[ "$output" == *"rclone of the image (rclone v1.99.0)"* ]]
}

@test "setup installs no script and no rclone, and setup --upgrade is gone" {
  run_cloudsync setup --upgrade
  [ "$status" -eq 1 ]
  [[ "$output" == *"setup: unknown flag '--upgrade'"* ]]
  run_cloudsync setup
  [ "$status" -eq 0 ]
  [ "$(ls "$FAKE_BIN" | sort | tr '\n' ' ')" = "brctl curl editor fzf launchctl osascript rclone " ]
  [ ! -e "$HOME/.local/bin" ]
}

@test "a job with a local path outside the mounted folders stops, also with --force, and runs no rclone" {
  write_jobs 'photos\tcopy\t/srv/in\t/Volumes/Backup/photos'
  export CLOUDSYNC_MOUNTS="$CLOUDSYNC_CONFIG_DIR
/srv/in/
/Volumes/Back"
  run_cloudsync run photos --force
  [ "$status" -eq 1 ]
  [[ "$output" == *"ABORT: '/Volumes/Backup/photos' is not in a folder that the launcher mounts"* ]]
  [[ "$output" == *"$CLOUDSYNC_CONFIG_DIR/mounts"* ]]
  [[ "$output" != *"'/srv/in' is not"* ]]
  [ ! -s "$CALLS" ]
  [ "$(cut -f4 "$CLOUDSYNC_STATE_DIR/status/photos")" = aborted ]
  run_cloudsync doctor
  [ "$status" -eq 1 ]
  [[ "$output" == *"'/Volumes/Backup/photos' is not in a folder"* ]]
}

@test "a job whose local paths are in mounted folders runs" {
  write_jobs 'photos\tcopy\t/srv/in\t/Volumes/Backup/photos' 'cloud\tcopy\tNx:a\tNx:b'
  export CLOUDSYNC_MOUNTS="/srv
/Volumes/Backup"
  run_cloudsync run all
  [ "$status" -eq 0 ]
  [ "$(rclone_writes | wc -l | tr -d ' ')" -eq 2 ]
}
