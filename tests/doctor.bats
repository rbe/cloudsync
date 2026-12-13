# id: ADR-0005

load helpers

setup() {
  setup_cloudsync
  printf 'Nx:\nFilen:\n' >"$FAKE_RCLONE_DIR/remotes"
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

@test "doctor asks rclone for the remotes once, for any number of jobs" {
  write_jobs 'photos\tsync\t/src\tNx:Photos' 'docs\tcopy\tFilen:Docs\tNx:Docs' 'music\tcopy\t/m\tFilen:Music'
  run_cloudsync doctor
  [ "$status" -eq 0 ]
  [ "$(grep -c '^listremotes' "$CALLS")" -eq 1 ]
  [ "$(grep -c 'remote .*: configured' <<<"$output")" -eq 4 ]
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

@test "doctor accepts a baseline in the old rclone folder, names the copy, and copies nothing" {
  write_jobs 'sync2\tbisync\t/srv/a\t/srv/b'
  write_bisync_baseline /srv/a /srv/b "$(old_bisync_workdir)"
  run_cloudsync doctor
  [ "$status" -eq 0 ]
  [[ "$output" == *"the next run copies them to $CLOUDSYNC_STATE_DIR/bisync"* ]]
  [[ "$output" == *"bisync baseline present"* ]]
  [ ! -e "$(bisync_workdir)" ]
}

@test "doctor changes nothing" {
  write_jobs 'photos\tsync\t/src\tNx:Photos'
  run_cloudsync doctor
  [ -z "$(rclone_writes)" ]
}
