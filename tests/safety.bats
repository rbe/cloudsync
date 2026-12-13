# id: ADR-0004

load helpers

setup() {
  setup_cloudsync
  printf 'NOTIFY=never\n' >"$CLOUDSYNC_CONFIG_DIR/config"
}

@test "a sync from an empty source aborts, runs no sync, and records aborted" {
  write_jobs 'photos\tsync\t/src\tNx:Photos'
  printf '/src\n' >"$FAKE_RCLONE_DIR/empty-paths"
  run_cloudsync run photos
  [ "$status" -eq 1 ]
  [[ "$output" == *"ABORT"*"lists 0 files"* ]]
  [[ "$output" == *"cloudsync run photos --force"* ]]
  [ -z "$(rclone_writes)" ]
  run_cloudsync status
  [[ "$output" == *"ABORTED"* ]]
}

@test "a sync from a source that rclone cannot read to the end aborts" {
  write_jobs 'photos\tsync\t/src\tNx:Photos'
  printf '/src\n' >"$FAKE_RCLONE_DIR/unreadable-paths"
  run_cloudsync run photos
  [ "$status" -eq 1 ]
  [[ "$output" == *"ABORT"*"lists 0 files (empty or unreadable)"* ]]
  [ -z "$(rclone_writes)" ]
}

@test "the empty-source check stops at the first file of a large source and lets the sync run" {
  write_jobs 'photos\tsync\t/src\tNx:Photos'
  : >"$FAKE_RCLONE_DIR/many-files"
  run_cloudsync run photos
  [ "$status" -eq 0 ]
  grep -q '^lsf /src --recursive --files-only --exclude /.cloudsync-backups/\*\*' "$CALLS"
  ! grep -q '^size ' "$CALLS"
  [[ "$(rclone_writes)" == "sync /src Nx:Photos"* ]]
}

@test "a sync that would delete more than MAX_DELETE files aborts" {
  write_jobs 'photos\tsync\t/src\tNx:Photos'
  printf 'Deleted: 60 (files), 0 (dirs)\n' >"$FAKE_RCLONE_DIR/dry-run-output"
  run_cloudsync run photos
  [ "$status" -eq 1 ]
  [[ "$output" == *"would delete 60 file(s)"*"limit 50"* ]]
  [ -z "$(rclone_writes)" ]
}

@test "a sync aborts when rclone refuses the preview with max-delete" {
  write_jobs 'photos\tsync\t/src\tNx:Photos'
  printf 'ERROR : Max delete exceeded\n' >"$FAKE_RCLONE_DIR/dry-run-output"
  run_cloudsync run photos
  [ "$status" -eq 1 ]
  [[ "$output" == *"exceed --max-delete 50"* ]]
}

@test "MAX_DELETE in the config file sets the limit" {
  write_jobs 'photos\tsync\t/src\tNx:Photos'
  printf 'NOTIFY=never\nMAX_DELETE=2\n' >"$CLOUDSYNC_CONFIG_DIR/config"
  printf 'Deleted: 3 (files), 0 (dirs)\n' >"$FAKE_RCLONE_DIR/dry-run-output"
  run_cloudsync run photos
  [ "$status" -eq 1 ]
  [[ "$output" == *"would delete 3 file(s)"*"limit 2"* ]]
}

@test "a sync within the limit keeps backups on the destination and excludes them" {
  write_jobs 'photos\tsync\t/src\tNx:Photos'
  printf 'Deleted: 3 (files), 0 (dirs)\n' >"$FAKE_RCLONE_DIR/dry-run-output"
  run_cloudsync run photos
  [ "$status" -eq 0 ]
  line="$(rclone_writes)"
  [[ "$line" == "sync /src Nx:Photos --backup-dir Nx:.cloudsync-backups/photos/"* ]]
  [[ "$line" == *"--exclude /.cloudsync-backups/**"* ]]
  [[ "$line" == *"--max-delete 50"* ]]
}

@test "a sync to a local destination keeps its backups under the home folder" {
  write_jobs 'photos\tsync\t/src\t/dst'
  run_cloudsync run photos
  [ "$status" -eq 0 ]
  [[ "$(rclone_writes)" == *"--backup-dir $HOME/.cloudsync-backups/photos/"* ]]
}

@test "--force skips the gate and runs the sync from an empty source" {
  write_jobs 'photos\tsync\t/src\tNx:Photos'
  printf '/src\n' >"$FAKE_RCLONE_DIR/empty-paths"
  run_cloudsync run photos --force
  [ "$status" -eq 0 ]
  [[ "$(rclone_writes)" == "sync /src Nx:Photos"* ]]
}

@test "--force does not skip the check of the job map" {
  write_jobs 'photos sync /src /dst'
  run_cloudsync run photos --force
  [ "$status" -eq 1 ]
  [[ "$output" == *"no TAB"* ]]
}

@test "--force does not skip the bisync baseline check" {
  write_jobs 'sync2\tbisync\t/srv/a\t/srv/b'
  run_cloudsync run sync2 --force
  [ "$status" -eq 1 ]
  [[ "$output" == *"no bisync baseline"* ]]
}

@test "a dry run of a sync from an empty source does not pass the gate" {
  write_jobs 'photos\tsync\t/src\tNx:Photos'
  printf '/src\n' >"$FAKE_RCLONE_DIR/empty-paths"
  run_cloudsync dry photos
  [ "$status" -eq 0 ]
  [[ "$output" != *"ABORT"* ]]
}

@test "a copy job from an empty source does not pass the gate" {
  write_jobs 'photos\tcopy\t/src\t/dst'
  printf '/src\n' >"$FAKE_RCLONE_DIR/empty-paths"
  run_cloudsync run photos
  [ "$status" -eq 0 ]
  [[ "$(rclone_writes)" == "copy /src /dst"* ]]
}

@test "a bisync run aborts when the destination is empty" {
  write_jobs 'sync2\tbisync\t/srv/a\t/srv/b'
  write_bisync_baseline /srv/a /srv/b
  printf '/srv/b\n' >"$FAKE_RCLONE_DIR/empty-paths"
  run_cloudsync run sync2
  [ "$status" -eq 1 ]
  [[ "$output" == *"ABORT"*"/srv/b"* ]]
  [ -z "$(rclone_writes)" ]
}

@test "a bisync run with a baseline and both sides listed calls rclone bisync" {
  write_jobs 'sync2\tbisync\t/srv/a\t/srv/b'
  write_bisync_baseline /srv/a /srv/b
  run_cloudsync run sync2
  [ "$status" -eq 0 ]
  [[ "$(rclone_writes)" == "bisync /srv/a /srv/b --workdir $CLOUDSYNC_STATE_DIR/bisync --resilient --recover --conflict-resolve newer"* ]]
}

@test "a real run records ok with the detail from the log" {
  write_jobs 'photos\tcopy\t/src\t/dst'
  printf 'Transferred:   1.5 KiB / 1.5 KiB, 100%%, 0 B/s, ETA -\nErrors: 0\n' >"$FAKE_RCLONE_DIR/log-lines"
  run_cloudsync run photos
  [ "$status" -eq 0 ]
  run_cloudsync status
  [[ "$output" == *"photos"*"OK"*"1.5 KiB"* ]]
}

@test "the recorded detail names the deletions and the errors of the last stats block" {
  write_jobs 'photos\tcopy\t/src\t/dst'
  {
    printf 'Transferred:   1 KiB / 1 KiB, 100%%, 0 B/s, ETA -\nErrors: 0\nDeleted: 0 (files), 0 (dirs)\n'
    printf '2026/01/01 03:00:00 INFO  :\nTransferred:   1.5 KiB / 1.5 KiB, 100%%, 0 B/s, ETA -\n'
    printf 'Errors:                 2 (retrying may help)\nDeleted:        3 (files), 0 (dirs)\n'
  } >"$FAKE_RCLONE_DIR/log-lines"
  run_cloudsync run photos
  [ "$status" -eq 0 ]
  [ "$(cut -f5 "$CLOUDSYNC_STATE_DIR/status/photos")" = "1.5 KiB / 1.5 KiB, 3 deleted, 2 errors" ]
}

@test "a failed rclone run exits 1 and records failed" {
  write_jobs 'photos\tcopy\t/src\t/dst'
  printf '3\n' >"$FAKE_RCLONE_DIR/exit-code"
  run_cloudsync run photos
  [ "$status" -eq 1 ]
  [[ "$output" == *"FAILED rc=3"* ]]
  run_cloudsync status
  [[ "$output" == *"FAILED"* ]]
}

@test "a dry run records no outcome" {
  write_jobs 'photos\tcopy\t/src\t/dst'
  run_cloudsync dry photos
  [ "$status" -eq 0 ]
  [ ! -e "$CLOUDSYNC_STATE_DIR/status/photos" ]
  run_cloudsync status
  [[ "$output" == *"never"* ]]
}

@test "a job whose lock belongs to a live process is not run twice" {
  write_jobs 'photos\tcopy\t/src\t/dst'
  sleep 30 &
  owner=$!
  mkdir -p "$CLOUDSYNC_STATE_DIR/locks/photos.lock"
  printf '%s\n' "$owner" >"$CLOUDSYNC_STATE_DIR/locks/photos.lock/pid"
  run_cloudsync run photos
  kill "$owner"
  [ "$status" -eq 1 ]
  [[ "$output" == *"already running (pid $owner"* ]]
  [ -z "$(rclone_writes)" ]
}

@test "a lock whose process is gone is cleared and the run goes on" {
  write_jobs 'photos\tcopy\t/src\t/dst'
  mkdir -p "$CLOUDSYNC_STATE_DIR/locks/photos.lock"
  printf '999999\n' >"$CLOUDSYNC_STATE_DIR/locks/photos.lock/pid"
  run_cloudsync run photos
  [ "$status" -eq 0 ]
  [[ "$output" == *"clearing stale lock"* ]]
  [ ! -d "$CLOUDSYNC_STATE_DIR/locks/photos.lock" ]
}

@test "backups are not removed by a run, and clean backups --dry-run only names them" {
  write_jobs 'photos\tsync\t/src\tNx:Photos'
  printf 'photos/\n' >"$FAKE_RCLONE_DIR/lsf-Nx_.cloudsync-backups"
  printf '20260101-000000/\n20260102-000000/\n' >"$FAKE_RCLONE_DIR/lsf-Nx_.cloudsync-backups_photos"
  run_cloudsync run photos
  [ "$status" -eq 0 ]
  ! grep -q '^purge ' "$CALLS"
  run_cloudsync clean backups --keep 1 --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"would purge: Nx:.cloudsync-backups/photos/20260101-000000"* ]]
  [[ "$output" != *"20260102-000000"*"would purge"* ]]
  ! grep -q '^purge ' "$CALLS"
}

@test "clean backups --keep purges the older snapshots" {
  write_jobs 'photos\tsync\t/src\tNx:Photos'
  printf 'photos/\n' >"$FAKE_RCLONE_DIR/lsf-Nx_.cloudsync-backups"
  printf '20260101-000000/\n20260102-000000/\n' >"$FAKE_RCLONE_DIR/lsf-Nx_.cloudsync-backups_photos"
  run_cloudsync clean backups --keep 1
  [ "$status" -eq 0 ]
  grep -qx 'purge Nx:.cloudsync-backups/photos/20260101-000000' "$CALLS"
  ! grep -q '^purge .*20260102-000000' "$CALLS"
}

@test "list backups prints each snapshot of the destinations" {
  write_jobs 'photos\tsync\t/src\tNx:Photos'
  printf 'photos/\n' >"$FAKE_RCLONE_DIR/lsf-Nx_.cloudsync-backups"
  printf '20260101-000000/\n' >"$FAKE_RCLONE_DIR/lsf-Nx_.cloudsync-backups_photos"
  run_cloudsync list backups
  [ "$status" -eq 0 ]
  [[ "$output" == *"photos"*"20260101-000000"*"Nx:.cloudsync-backups/photos/20260101-000000"* ]]
}

@test "list backups sums the sizes of each snapshot from one listing of the base" {
  write_jobs 'photos\tsync\t/src\tNx:Photos'
  printf 'photos/\n' >"$FAKE_RCLONE_DIR/lsf-Nx_.cloudsync-backups"
  printf '20260101-000000/\n20260102-000000/\n20260103-000000/\n' >"$FAKE_RCLONE_DIR/lsf-Nx_.cloudsync-backups_photos"
  {
    printf '[\n'
    printf '{"Path":"photos/20260101-000000/a","Name":"a","Size":1500,"IsDir":false},\n'
    printf '{"Path":"photos/20260101-000000/sub/b \\"q\\".txt","Name":"b","Size":3000000,"IsDir":false},\n'
    printf '{"Path":"photos/20260102-000000/c","Name":"c","Size":12,"IsDir":false}\n'
    printf ']\n'
  } >"$FAKE_RCLONE_DIR/lsjson-Nx_.cloudsync-backups"
  run_cloudsync list backups
  [ "$status" -eq 0 ]
  [[ "$output" =~ 20260101-000000\ +[0-9]+d\ +2.862\ MiB ]]
  [[ "$output" =~ 20260102-000000\ +[0-9]+d\ +12\ B ]]
  [[ "$output" =~ 20260103-000000\ +[0-9]+d\ +0\ B ]]
  [ "$(grep -c '^lsjson -R --files-only' "$CALLS")" -eq 1 ]
  ! grep -q '^size ' "$CALLS"
}

@test "clean backups --keep keeps the newest snapshots of each job from the one listing" {
  write_jobs 'photos\tsync\t/src\tNx:Photos' 'docs\tsync\t/d\tNx:Docs'
  printf 'photos/\ndocs/\n' >"$FAKE_RCLONE_DIR/lsf-Nx_.cloudsync-backups"
  printf '20260101-000000/\n20260103-000000/\n20260102-000000/\n' >"$FAKE_RCLONE_DIR/lsf-Nx_.cloudsync-backups_photos"
  printf '20250101-000000/\n' >"$FAKE_RCLONE_DIR/lsf-Nx_.cloudsync-backups_docs"
  run_cloudsync clean backups --keep 2
  [ "$status" -eq 0 ]
  [ "$(grep -c '^purge ' "$CALLS")" -eq 1 ]
  grep -qx 'purge Nx:.cloudsync-backups/photos/20260101-000000' "$CALLS"
  [ "$(grep -c '^lsf --dirs-only Nx:.cloudsync-backups/photos' "$CALLS")" -eq 1 ]
}

@test "clean backups with a --keep or --days that is no number purges nothing and exits 1" {
  write_jobs 'photos\tsync\t/src\tNx:Photos'
  printf 'photos/\n' >"$FAKE_RCLONE_DIR/lsf-Nx_.cloudsync-backups"
  printf '20200101-000000/\n' >"$FAKE_RCLONE_DIR/lsf-Nx_.cloudsync-backups_photos"
  run_cloudsync clean backups --keep two
  [ "$status" -eq 1 ]
  [[ "$output" == *"--keep needs a whole number"* ]]
  run_cloudsync clean backups --days ninety
  [ "$status" -eq 1 ]
  [[ "$output" == *"--days needs a whole number"* ]]
  ! grep -q '^purge ' "$CALLS"
}

@test "clean backups exits 1 and names the snapshot when a purge fails" {
  write_jobs 'photos\tsync\t/src\tNx:Photos'
  printf 'photos/\n' >"$FAKE_RCLONE_DIR/lsf-Nx_.cloudsync-backups"
  printf '20200101-000000/\n' >"$FAKE_RCLONE_DIR/lsf-Nx_.cloudsync-backups_photos"
  printf '1\n' >"$FAKE_RCLONE_DIR/purge-exit-code"
  run_cloudsync clean backups --days 30
  [ "$status" -eq 1 ]
  [[ "$output" == *"purge failed: Nx:.cloudsync-backups/photos/20200101-000000"* ]]
}

@test "list backups says so when there is none" {
  write_jobs 'photos\tsync\t/src\tNx:Photos'
  run_cloudsync list backups
  [ "$status" -eq 0 ]
  [[ "$output" == *"No backup snapshots found"* ]]
}

@test "a run that outlasts MAX_RUNTIME is stopped, records timeout, exits 1, and frees the lock" {
  write_jobs 'photos\tcopy\t/src\t/dst'
  printf 'MAX_RUNTIME=1\nNOTIFY=never\n' >"$CLOUDSYNC_CONFIG_DIR/config"
  printf '30\n' >"$FAKE_RCLONE_DIR/sleep-seconds"
  SECONDS=0
  run_cloudsync run photos
  [ "$SECONDS" -lt 15 ]
  [ "$status" -eq 1 ]
  [[ "$output" == *"TIMEOUT"* ]]
  [[ "$output" == *"MAX_RUNTIME=1s"* ]]
  [[ "$(cut -f4,5 "$CLOUDSYNC_STATE_DIR/status/photos")" == "timeout"$'\t'"stopped after 1s (MAX_RUNTIME)"* ]]
  [ ! -d "$CLOUDSYNC_STATE_DIR/locks/photos.lock" ]
  run_cloudsync status
  [[ "$output" == *"TIMEOUT"* ]]
}

@test "a run that ignores TERM is killed after RUNTIME_KILL_GRACE" {
  write_jobs 'photos\tcopy\t/src\t/dst'
  printf 'MAX_RUNTIME=1\nRUNTIME_KILL_GRACE=1\n' >"$CLOUDSYNC_CONFIG_DIR/config"
  printf '30\n' >"$FAKE_RCLONE_DIR/sleep-seconds"
  : >"$FAKE_RCLONE_DIR/ignore-term"
  SECONDS=0
  run_cloudsync run photos
  [ "$SECONDS" -lt 15 ]
  [ "$status" -eq 1 ]
  [[ "$output" == *"TIMEOUT"* ]]
}

@test "MAX_RUNTIME=0 sets no limit" {
  write_jobs 'photos\tcopy\t/src\t/dst'
  printf 'MAX_RUNTIME=0\n' >"$CLOUDSYNC_CONFIG_DIR/config"
  printf '2\n' >"$FAKE_RCLONE_DIR/sleep-seconds"
  run_cloudsync run photos
  [ "$status" -eq 0 ]
  [[ "$(cut -f4 "$CLOUDSYNC_STATE_DIR/status/photos")" == ok ]]
}

@test "a run inside the default MAX_RUNTIME is not stopped" {
  write_jobs 'photos\tcopy\t/src\t/dst'
  printf '1\n' >"$FAKE_RCLONE_DIR/sleep-seconds"
  run_cloudsync run photos
  [ "$status" -eq 0 ]
}

@test "a MAX_RUNTIME that is no whole number warns and uses the default" {
  write_jobs 'photos\tcopy\t/src\t/dst'
  printf 'MAX_RUNTIME=soon\n' >"$CLOUDSYNC_CONFIG_DIR/config"
  run_cloudsync run photos
  [ "$status" -eq 0 ]
  [[ "$output" == *"MAX_RUNTIME in the config file is 'soon', not a whole number. Using 21600."* ]]
}
