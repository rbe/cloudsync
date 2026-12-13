# id: ADR-0005

load helpers

setup() {
  setup_cloudsync
}

@test "dry runs a valid copy job through rclone with --dry-run" {
  write_jobs '# a comment' '' 'photos\tcopy\t/src\t/dst'
  run_cloudsync dry photos
  [ "$status" -eq 0 ]
  grep -q '^copy /src /dst .*--dry-run' "$CALLS"
}

@test "a job path that starts with ~/ resolves to the home folder" {
  write_jobs 'photos\tcopy\t~/in\t~/out'
  run_cloudsync dry photos
  [ "$status" -eq 0 ]
  grep -q "^copy $HOME/in $HOME/out " "$CALLS"
}

@test "dry all runs every job in file order" {
  write_jobs 'one\tcopy\t/a\t/b' 'two\tcopy\t/c\t/d'
  run_cloudsync dry all
  [ "$status" -eq 0 ]
  [ "$(grep -c '^copy ' "$CALLS")" -eq 2 ]
  [ "$(grep '^copy ' "$CALLS" | head -1 | cut -d' ' -f2)" = "/a" ]
}

@test "an indented comment is no job for run all, list, and status" {
  write_jobs '   # old job\tcopy\t/x\t/y' 'one\tcopy\t/a\t/b'
  run_cloudsync run all
  [ "$status" -eq 0 ]
  [ "$(rclone_writes | wc -l | tr -d ' ')" -eq 1 ]
  [[ "$(rclone_writes)" == "copy /a /b "* ]]
  run_cloudsync list
  [[ "$output" != *"old job"* ]]
  run_cloudsync status
  [[ "$output" != *"#"* ]]
}

@test "the last line of the job map is a job also without a newline at its end" {
  printf 'one\tcopy\t/a\t/b\ntwo\tcopy\t/c\t/d' >"$JOBS"
  run_cloudsync dry all
  [ "$status" -eq 0 ]
  [ "$(grep -c '^copy ' "$CALLS")" -eq 2 ]
  run_cloudsync list
  [[ "$output" == *"two"* ]]
}

@test "dry without a job map exits 1 and names the file" {
  rm -f "$JOBS"
  run_cloudsync dry all
  [ "$status" -eq 1 ]
  [[ "$output" == *"No job map: $JOBS"* ]]
}

@test "dry of an unknown job exits 1" {
  write_jobs 'photos\tcopy\t/src\t/dst'
  run_cloudsync dry nope
  [ "$status" -eq 1 ]
  [[ "$output" == *"Unknown job: nope"* ]]
}

@test "a line with spaces and no TAB fails with the line number and starts no rclone" {
  write_jobs '# header' 'photos copy /src /dst'
  run_cloudsync dry photos
  [ "$status" -eq 1 ]
  [[ "$output" == *"$JOBS:2: no TAB"* ]]
  [ -z "$(grep -E '^(copy|sync|bisync) ' "$CALLS")" ]
}

@test "an unknown mode fails" {
  write_jobs 'photos\tmirror\t/src\t/dst'
  run_cloudsync dry photos
  [ "$status" -eq 1 ]
  [[ "$output" == *"unknown mode 'mirror'"* ]]
}

@test "a line with fewer than four columns fails" {
  write_jobs 'photos\tcopy\t/src'
  run_cloudsync dry photos
  [ "$status" -eq 1 ]
  [[ "$output" == *"need name, mode, source, dest"* ]]
}

@test "the placeholder remote Remote: fails" {
  write_jobs 'photos\tcopy\t/src\tRemote:backup'
  run_cloudsync dry photos
  [ "$status" -eq 1 ]
  [[ "$output" == *"placeholder remote 'Remote:'"* ]]
}

@test "run checks the job map as well and starts no rclone" {
  write_jobs 'photos copy /src /dst'
  run_cloudsync run photos
  [ "$status" -eq 1 ]
  [[ "$output" == *"no TAB"* ]]
  [ -z "$(rclone_writes)" ]
}

@test "resync checks the job map as well" {
  write_jobs 'photos\tbisync\t/src\tRemote:x'
  run_cloudsync resync photos
  [ "$status" -eq 1 ]
  [[ "$output" == *"placeholder remote"* ]]
}

@test "list prints the header and each job and skips comments" {
  write_jobs '# comment' 'photos\tcopy\t/src\t/dst' '' 'docs\tsync\t/a\t/b'
  run_cloudsync list
  [ "$status" -eq 0 ]
  [[ "$output" == *"NAME"* ]]
  [[ "$output" == *"photos"*"copy"*"/src  ->  /dst"* ]]
  [[ "$output" == *"docs"*"sync"* ]]
  [[ "$output" != *"comment"* ]]
}

@test "a bisync run without a baseline stops and names resync" {
  write_jobs 'sync2\tbisync\t/srv/a\t/srv/b'
  run_cloudsync run sync2
  [ "$status" -eq 1 ]
  [[ "$output" == *"no bisync baseline. Run: cloudsync resync sync2"* ]]
  [ -z "$(rclone_writes)" ]
}

@test "a bisync dry run without a baseline stops too" {
  write_jobs 'sync2\tbisync\t/srv/a\t/srv/b'
  run_cloudsync dry sync2
  [ "$status" -eq 1 ]
  [[ "$output" == *"no bisync baseline"* ]]
}

@test "a bisync listing in error state stops and names resync" {
  write_jobs 'sync2\tbisync\t/srv/a\t/srv/b'
  mkdir -p "$(bisync_workdir)"
  : >"$(bisync_workdir)/srv_a..srv_b.path1.lst-err"
  run_cloudsync dry sync2
  [ "$status" -eq 1 ]
  [[ "$output" == *"listings in error state"* ]]
}

@test "a bisync dry run with a baseline calls rclone bisync" {
  write_jobs 'sync2\tbisync\t/srv/a\t/srv/b'
  write_bisync_baseline /srv/a /srv/b
  run_cloudsync dry sync2
  [ "$status" -eq 0 ]
  grep -q '^bisync /srv/a /srv/b .*--dry-run' "$CALLS"
}

@test "a bisync run passes the workdir in the state folder to rclone" {
  write_jobs 'sync2\tbisync\t/srv/a\t/srv/b'
  write_bisync_baseline /srv/a /srv/b
  run_cloudsync dry sync2
  [ "$status" -eq 0 ]
  grep -qF "bisync /srv/a /srv/b --workdir $CLOUDSYNC_STATE_DIR/bisync " "$CALLS"
  run_cloudsync resync sync2
  [ "$(grep -c -- "--workdir $CLOUDSYNC_STATE_DIR/bisync " "$CALLS")" -eq 2 ]
}

@test "a run copies the listings from the old rclone folder once and keeps them there" {
  write_jobs 'sync2\tbisync\t/srv/a\t/srv/b'
  write_bisync_baseline /srv/a /srv/b "$(old_bisync_workdir)"
  run_cloudsync run sync2
  [ "$status" -eq 0 ]
  [[ "$output" == *"copied the bisync listings"* ]]
  [ "$(cat "$(bisync_workdir)/srv_a..srv_b.path1.lst")" = "listing of /srv/a" ]
  [ "$(cat "$(bisync_workdir)/srv_a..srv_b.path2.lst")" = "listing of /srv/b" ]
  [ -f "$(old_bisync_workdir)/srv_a..srv_b.path1.lst" ]
  printf 'newer\n' >"$(bisync_workdir)/srv_a..srv_b.path1.lst"
  run_cloudsync run sync2
  [ "$status" -eq 0 ]
  [[ "$output" != *"copied the bisync listings"* ]]
  [ "$(cat "$(bisync_workdir)/srv_a..srv_b.path1.lst")" = "newer" ]
}

@test "resync passes --resync to rclone bisync without a baseline" {
  write_jobs 'sync2\tbisync\t/srv/a\t/srv/b'
  run_cloudsync resync sync2
  [ "$status" -eq 0 ]
  grep -q '^bisync /srv/a /srv/b .*--resync' "$CALLS"
}

@test "extra flags reach rclone and a leading ~/ is expanded" {
  write_jobs 'photos\tcopy\t/src\t/dst\t--filter-from ~/f.txt --exclude *.tmp'
  run_cloudsync dry photos
  [ "$status" -eq 0 ]
  grep -qF -- "--filter-from $HOME/f.txt --exclude *.tmp" "$CALLS"
}
