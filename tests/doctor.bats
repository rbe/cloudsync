# id: ADR-0003
# id: ADR-0005

load helpers

setup() {
  setup_cloudsync
  printf 'Nx:\nFilen:\n' >"$FAKE_RCLONE_DIR/remotes"
}

@test "doctor reports the rclone copy in the bin folder as the stable copy" {
  write_jobs 'photos\tcopy\t/src\t/dst'
  run_cloudsync doctor
  [ "$status" -eq 0 ]
  [[ "$output" == *"FDA-stable copy (rclone v1.99.0)"* ]]
}

@test "cloudsync prefers the rclone of the bin folder over one earlier on PATH" {
  mkdir -p "$BATS_TEST_TMPDIR/other"
  printf '#!/bin/bash\necho other\n' >"$BATS_TEST_TMPDIR/other/rclone"
  chmod 755 "$BATS_TEST_TMPDIR/other/rclone"
  PATH="$BATS_TEST_TMPDIR/other:$PATH" run_cloudsync doctor
  [[ "$output" == *"rclone    : $CLOUDSYNC_BINDIR/rclone"* ]]
}

@test "doctor fails when the rclone in use is not the copy of the bin folder" {
  mkdir -p "$BATS_TEST_TMPDIR/other"
  mv "$CLOUDSYNC_BINDIR/rclone" "$BATS_TEST_TMPDIR/other/rclone"
  PATH="$BATS_TEST_TMPDIR/other:$PATH" run_cloudsync doctor
  [[ "$output" == *"not $CLOUDSYNC_BINDIR/rclone"* ]]
}

@test "doctor warns about an installed script that is a symlink" {
  ln -s "$SCRIPT" "$CLOUDSYNC_BINDIR/cloudsync"
  run_cloudsync doctor
  [[ "$output" == *"symlink into the git clone"* ]]
}

@test "doctor accepts an installed script that is a copy" {
  cp "$SCRIPT" "$CLOUDSYNC_BINDIR/cloudsync"
  run_cloudsync doctor
  [[ "$output" == *"installed copy"* ]]
}

@test "doctor says when the job map is missing" {
  rm -f "$JOBS"
  run_cloudsync doctor
  [[ "$output" == *"missing"* ]]
}

@test "doctor says when no job is active" {
  write_jobs '# nothing'
  run_cloudsync doctor
  [ "$status" -eq 0 ]
  [[ "$output" == *"none active"* ]]
}

@test "doctor accepts a job whose remotes rclone lists" {
  write_jobs 'photos\tsync\t/src\tNx:Photos'
  run_cloudsync doctor
  [ "$status" -eq 0 ]
  [[ "$output" == *"remote Nx: configured"* ]]
}

@test "doctor fails for a remote that rclone does not list" {
  write_jobs 'photos\tsync\t/src\tGone:Photos'
  run_cloudsync doctor
  [ "$status" -eq 1 ]
  [[ "$output" == *"remote Gone: not in rclone config"* ]]
}

@test "doctor fails for a job map line with spaces" {
  write_jobs 'photos sync /src /dst'
  run_cloudsync doctor
  [ "$status" -eq 1 ]
  [[ "$output" == *"no TAB"* ]]
}

@test "doctor fails for a bisync job without a baseline and names resync" {
  write_jobs 'sync2\tbisync\t/srv/a\t/srv/b'
  run_cloudsync doctor
  [ "$status" -eq 1 ]
  [[ "$output" == *"no bisync baseline. Run: cloudsync resync sync2"* ]]
}

@test "doctor accepts a bisync job with a baseline" {
  write_jobs 'sync2\tbisync\t/srv/a\t/srv/b'
  write_bisync_baseline /srv/a /srv/b
  run_cloudsync doctor
  [ "$status" -eq 0 ]
  [[ "$output" == *"bisync baseline present"* ]]
}

@test "doctor changes nothing" {
  write_jobs 'photos\tsync\t/src\tNx:Photos'
  run_cloudsync doctor
  [ -z "$(rclone_writes)" ]
}
