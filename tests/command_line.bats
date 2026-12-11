# id: ADR-0001
# id: ADR-0002

load helpers

setup() {
  setup_cloudsync
}

@test "the script uses no bash 4 feature" {
  run grep -nE 'declare -A|local -A|local -n|declare -n|mapfile|readarray|&>>|\|&|;;&|coproc|wait -n|\$\{[A-Za-z_]+(,,|\^\^)\}' "$SCRIPT"
  [ "$status" -eq 1 ]
}

@test "the script starts with the bash line" {
  [ "$(head -1 "$SCRIPT")" = "#!/bin/bash" ]
}

@test "help lists every command and exits 0" {
  run_cloudsync help
  [ "$status" -eq 0 ]
  for word in setup dry run resync status verify list logs doctor edit validate prefetch-paths clean schedule; do
    [[ "$output" == *"cloudsync $word"* ]]
  done
}

@test "--help and -h print the same usage as help" {
  run_cloudsync help
  expected="$output"
  run_cloudsync --help
  [ "$output" = "$expected" ]
  run_cloudsync -h
  [ "$output" = "$expected" ]
}

@test "an unknown command prints the usage and exits 1" {
  run_cloudsync frobnicate
  [ "$status" -eq 1 ]
  [[ "$output" == *"Unknown command: frobnicate"* ]]
  [[ "$output" == *"USAGE"* ]]
}

@test "dry without a job exits 1 and names the form" {
  run_cloudsync dry
  [ "$status" -eq 1 ]
  [[ "$output" == *"dry <job|all>"* ]]
}

@test "run without a job exits 1 and names the form" {
  run_cloudsync run
  [ "$status" -eq 1 ]
  [[ "$output" == *"run <job|all> [--force]"* ]]
}

@test "run with an unknown flag exits 1" {
  run_cloudsync run --bogus photos
  [ "$status" -eq 1 ]
  [[ "$output" == *"run: unknown flag '--bogus'"* ]]
}

@test "resync without a job exits 1 and names the form" {
  run_cloudsync resync
  [ "$status" -eq 1 ]
  [[ "$output" == *"resync <job>"* ]]
}

@test "verify without a job exits 1 and names the form" {
  run_cloudsync verify
  [ "$status" -eq 1 ]
  [[ "$output" == *"verify <job|all> [--deep]"* ]]
}

@test "verify with an unknown flag exits 1" {
  run_cloudsync verify --bogus
  [ "$status" -eq 1 ]
  [[ "$output" == *"verify: unknown flag '--bogus'"* ]]
}

@test "list with an unknown topic exits 1 and names the forms" {
  run_cloudsync list bogus
  [ "$status" -eq 1 ]
  [[ "$output" == *"list <jobs|backups|icloud-apps>"* ]]
}

@test "clean with an unknown topic exits 1 and names the forms" {
  run_cloudsync clean bogus
  [ "$status" -eq 1 ]
  [[ "$output" == *"clean <logs|backups> [options]"* ]]
}

@test "clean logs with an unknown flag exits 1" {
  run_cloudsync clean logs --bogus
  [ "$status" -eq 1 ]
  [[ "$output" == *"clean logs: unknown arg '--bogus'"* ]]
}

@test "clean backups with an unknown flag exits 1" {
  run_cloudsync clean backups --bogus
  [ "$status" -eq 1 ]
  [[ "$output" == *"backups clean: unknown arg '--bogus'"* ]]
}

@test "setup with an unknown flag exits 1 before it changes anything" {
  run_cloudsync setup --bogus
  [ "$status" -eq 1 ]
  [[ "$output" == *"setup: unknown flag '--bogus'"* ]]
  [ ! -e "$CLOUDSYNC_BINDIR/cloudsync" ]
}

@test "setup with an extra argument exits 1" {
  run_cloudsync setup extra
  [ "$status" -eq 1 ]
  [[ "$output" == *"setup: unexpected arg 'extra'"* ]]
}

@test "schedule with an unknown subcommand exits 1" {
  run_cloudsync schedule bogus
  [ "$status" -eq 1 ]
  [[ "$output" == *"schedule: install"* ]]
}

@test "schedule install with a bad cadence exits 1" {
  run_cloudsync schedule install fortnightly
  [ "$status" -eq 1 ]
  [[ "$output" == *"bad cadence 'fortnightly'"* ]]
}

@test "schedule install hourly writes the agent file and schedule uninstall removes it" {
  printf '#!/bin/bash\nexit 0\n' >"$CLOUDSYNC_BINDIR/launchctl"
  chmod 755 "$CLOUDSYNC_BINDIR/launchctl"
  run_cloudsync schedule install hourly
  [ "$status" -eq 0 ]
  plist="$HOME/Library/LaunchAgents/com.user.cloudsync.plist"
  [ -f "$plist" ]
  grep -q '<integer>3600</integer>' "$plist"
  grep -q '<string>all</string>' "$plist"
  run_cloudsync schedule uninstall
  [ "$status" -eq 0 ]
  [ ! -e "$plist" ]
}

@test "the menu exits 0 when the person cancels fzf" {
  write_jobs 'photos\tcopy\t/src\t/dst'
  run_cloudsync
  [ "$status" -eq 0 ]
}
