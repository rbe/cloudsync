# id: ADR-0007

load helpers

setup() {
  setup_cloudsync
  printf 'NOTIFY=always\n' >"$CLOUDSYNC_CONFIG_DIR/config"
  TOOLS_LOG="$BATS_TEST_TMPDIR/tools.log"
  : >"$TOOLS_LOG"
  fake_tool brctl "$CLOUDSYNC_BINDIR"
  fake_tool osascript "$CLOUDSYNC_BINDIR"
  fake_tool launchctl "$CLOUDSYNC_BINDIR"
  fake_tool curl "$CLOUDSYNC_BINDIR"
  fake_tool editor "$CLOUDSYNC_BINDIR"
  ICLOUD="$HOME/Library/Mobile Documents"
}

@test "container setup seeds the config folder and installs and downloads nothing" {
  rm -rf "$CLOUDSYNC_CONFIG_DIR"
  CLOUDSYNC_CONTAINER=1 run_cloudsync setup
  [ "$status" -eq 0 ]
  [ -f "$JOBS" ]
  [ -f "$CLOUDSYNC_CONFIG_DIR/config" ]
  [ -f "$CLOUDSYNC_CONFIG_DIR/icloud.filter" ]
  [ ! -e "$CLOUDSYNC_BINDIR/cloudsync" ]
  [ ! -s "$TOOLS_LOG" ]
}

@test "container setup works on a system that is not macOS" {
  CLOUDSYNC_CONTAINER=1 run_cloudsync setup
  [ "$status" -eq 0 ]
  [[ "$output" != *"is for macOS"* ]]
}

@test "container setup seeds from the examples folder that CLOUDSYNC_EXAMPLES_DIR names" {
  mkdir -p "$BATS_TEST_TMPDIR/examples"
  printf '#seeded-job\n' >"$BATS_TEST_TMPDIR/examples/jobs.tsv"
  rm -f "$JOBS"
  CLOUDSYNC_EXAMPLES_DIR="$BATS_TEST_TMPDIR/examples" CLOUDSYNC_CONTAINER=1 run_cloudsync setup
  [ "$status" -eq 0 ]
  [ "$(cat "$JOBS")" = "#seeded-job" ]
}

@test "container schedule refuses and does not call launchctl" {
  CLOUDSYNC_CONTAINER=1 run_cloudsync schedule install hourly
  [ "$status" -eq 1 ]
  [[ "$output" == *"schedule: runs on the Mac"* ]]
  [ ! -s "$TOOLS_LOG" ]
  [ ! -e "$HOME/Library/LaunchAgents" ]
}

@test "container edit refuses and does not start the editor" {
  write_jobs 'photos\tcopy\t/src\t/dst'
  EDITOR="$CLOUDSYNC_BINDIR/editor" CLOUDSYNC_CONTAINER=1 run_cloudsync edit
  [ "$status" -eq 1 ]
  [[ "$output" == *"edit: runs on the Mac"* ]]
  [ ! -s "$TOOLS_LOG" ]
}

@test "container run does not call brctl, even for an @prefetch job" {
  write_jobs "photos\tcopy\tiCloudAll\t/dst\t@prefetch"
  CLOUDSYNC_CONTAINER=1 run_cloudsync run photos
  [ "$status" -eq 0 ]
  [ -n "$(rclone_writes)" ]
  [ ! -s "$TOOLS_LOG" ]
}

@test "container run does not call osascript when a job fails" {
  write_jobs 'photos\tcopy\t/src\t/dst'
  printf '1\n' >"$FAKE_RCLONE_DIR/exit-code"
  CLOUDSYNC_CONTAINER=1 run_cloudsync run photos
  [ "$status" -eq 1 ]
  [ ! -s "$TOOLS_LOG" ]
}

@test "without the container variable a run calls brctl for the iCloud path of an @prefetch job" {
  write_jobs "photos\tcopy\tiCloudAll\t/dst\t@prefetch"
  run_cloudsync run photos
  [ "$status" -eq 0 ]
  [ "$(cat "$TOOLS_LOG")" = "brctl download $ICLOUD" ]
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

@test "prefetch-paths works in the container and prints the same paths" {
  write_jobs "a\tcopy\tiCloudAll\tNx:a\t@prefetch"
  CLOUDSYNC_CONTAINER=1 run_cloudsync prefetch-paths a
  [ "$status" -eq 0 ]
  [ "$output" = "$ICLOUD" ]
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
  CLOUDSYNC_CONTAINER=1 run_cloudsync list backups
  [ "$status" -eq 0 ]
  [[ "$output" == *"20200101-000000"* ]]
  [[ "$output" =~ photos\ +20200101-000000\ +[0-9]+d ]]
}

@test "container doctor accepts the rclone of the image and asks for no copy in the bin folder" {
  write_jobs 'photos\tcopy\t/src\t/dst'
  mkdir -p "$BATS_TEST_TMPDIR/image-bin"
  mv "$CLOUDSYNC_BINDIR/rclone" "$BATS_TEST_TMPDIR/image-bin/rclone"
  PATH="$BATS_TEST_TMPDIR/image-bin:$PATH" CLOUDSYNC_CONTAINER=1 run_cloudsync doctor
  [ "$status" -eq 0 ]
  [[ "$output" == *"image     : cloudsync and rclone run in the container image"* ]]
  [[ "$output" == *"rclone of the image (rclone v1.99.0)"* ]]
  [[ "$output" != *"FDA-stable"* ]]
  [[ "$output" != *"not $CLOUDSYNC_BINDIR/rclone"* ]]
}
