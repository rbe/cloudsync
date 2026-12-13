# id: ADR-0004

load helpers

setup() {
  setup_cloudsync
  printf 'NOTIFY=never\n' >"$CLOUDSYNC_CONFIG_DIR/config"
  STATUS_DIR="$CLOUDSYNC_STATE_DIR/status"
  mkdir -p "$STATUS_DIR" "$CLOUDSYNC_STATE_DIR/last-ok"
}

# The status file of a job: the last result was $2 hours ago, with the outcome $3.
write_status() {
  printf '%s\t0\t5\t%s\tdetail\n' "$(($(date +%s) - $2 * 3600))" "$3" >"$STATUS_DIR/$1"
}

# The time of the last ok result of a job: $2 hours ago.
write_last_ok() {
  printf '%s\n' "$(($(date +%s) - $2 * 3600))" >"$CLOUDSYNC_STATE_DIR/last-ok/$1"
}

@test "status marks a job STALE when its last ok result is older than 48 hours" {
  write_jobs 'old\tcopy\t/a\t/b' 'fresh\tcopy\t/c\t/d'
  write_status old 72 ok
  write_status fresh 47 ok
  run_cloudsync status
  [ "$status" -eq 0 ]
  [[ "$(grep '^old' <<<"$output")" == *"STALE (last ok result 3d ago)"* ]]
  [[ "$(grep '^fresh' <<<"$output")" != *STALE* ]]
}

@test "status marks a job that never ran or never succeeded as STALE" {
  write_jobs 'new\tcopy\t/a\t/b' 'broken\tcopy\t/c\t/d'
  write_status broken 1 failed
  run_cloudsync status
  [[ "$(grep '^new' <<<"$output")" == *"STALE (no successful run yet)"* ]]
  [[ "$(grep '^broken' <<<"$output")" == *"STALE (no successful run yet)"* ]]
}

@test "a failed latest run is not stale while the last ok result is recent" {
  write_jobs 'one\tcopy\t/a\t/b' 'two\tcopy\t/c\t/d'
  write_status one 1 failed
  write_last_ok one 10
  write_status two 1 failed
  write_last_ok two 100
  run_cloudsync status
  [[ "$(grep '^one' <<<"$output")" != *STALE* ]]
  [[ "$(grep '^two' <<<"$output")" == *"STALE (last ok result 4d ago)"* ]]
}

@test "STALE_HOURS in the config file sets the limit, and 0 turns the check off" {
  write_jobs 'one\tcopy\t/a\t/b'
  write_status one 5 ok
  printf 'STALE_HOURS=4\n' >"$CLOUDSYNC_CONFIG_DIR/config"
  run_cloudsync status
  [[ "$output" == *STALE* ]]
  printf 'STALE_HOURS=0\n' >"$CLOUDSYNC_CONFIG_DIR/config"
  run_cloudsync status
  [[ "$output" != *STALE* ]]
}

@test "a job in a comment line of the job map is never stale" {
  write_jobs 'one\tcopy\t/a\t/b' '#off\tcopy\t/c\t/d'
  write_last_ok one 1
  printf '1\n' >"$FAKE_RCLONE_DIR/exit-code"
  run_cloudsync run all
  [[ "$output" != *"[off] STALE"* ]]
  [ ! -s "$CLOUDSYNC_STATE_DIR/stale-jobs" ]
}

@test "a real ok run writes the time of the last ok result" {
  write_jobs 'one\tcopy\t/a\t/b'
  run_cloudsync run all
  [ "$status" -eq 0 ]
  [ -s "$CLOUDSYNC_STATE_DIR/last-ok/one" ]
}

@test "run all exits 1 and names each stale job" {
  write_jobs 'one\tcopy\t/a\t/b' 'two\tcopy\t/c\t/d'
  write_status one 1 ok
  write_last_ok one 1
  mkdir -p "$CLOUDSYNC_LOG_DIR"
  printf '1\n' >"$FAKE_RCLONE_DIR/exit-code"
  run_cloudsync run all
  [ "$status" -eq 1 ]
  [[ "$output" == *"[two] STALE: no successful run yet (limit STALE_HOURS=48)"* ]]
  [[ "$output" != *"[one] STALE"* ]]
  [ "$(cat "$CLOUDSYNC_STATE_DIR/stale-jobs")" = two ]
}

@test "run all with no stale job exits 0 and empties the list of stale jobs" {
  write_jobs 'one\tcopy\t/a\t/b'
  printf 'old\n' >"$CLOUDSYNC_STATE_DIR/stale-jobs"
  run_cloudsync run all
  [ "$status" -eq 0 ]
  [[ "$output" != *STALE* ]]
  [ ! -s "$CLOUDSYNC_STATE_DIR/stale-jobs" ]
}

@test "dry all and run of one job report no stale job" {
  write_jobs 'one\tcopy\t/a\t/b' 'two\tcopy\t/c\t/d'
  run_cloudsync dry all
  [ "$status" -eq 0 ]
  [[ "$output" != *STALE* ]]
  run_cloudsync run one
  [ "$status" -eq 0 ]
  [[ "$output" != *STALE* ]]
}

@test "a STALE_HOURS that is no whole number warns and uses 48" {
  write_jobs 'one\tcopy\t/a\t/b'
  printf 'STALE_HOURS=-1\n' >"$CLOUDSYNC_CONFIG_DIR/config"
  run_cloudsync status
  [[ "$output" == *"STALE_HOURS in the config file is '-1', not a whole number. Using 48."* ]]
}
