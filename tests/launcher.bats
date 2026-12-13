# id: ADR-0007
# id: ADR-0006

load helpers

bats_require_minimum_version 1.5.0

# The launcher is launcher.sh with the placeholders that make install fills in.
# Every tool of the Mac and Podman itself are fakes that record their calls in
# $TOOLS_LOG, so no test starts a container, calls launchd, or touches iCloud.

setup() {
  export HOME="$BATS_TEST_TMPDIR/home"
  export CLOUDSYNC_CONFIG_DIR="$BATS_TEST_TMPDIR/config"
  export CLOUDSYNC_STATE_DIR="$BATS_TEST_TMPDIR/state"
  export CLOUDSYNC_LOG_DIR="$BATS_TEST_TMPDIR/logs"
  unset XDG_CONFIG_HOME XDG_STATE_HOME XDG_CACHE_HOME CLOUDSYNC_IMAGE EDITOR TZ
  TOOLS_LOG="$BATS_TEST_TMPDIR/tools.log"
  : >"$TOOLS_LOG"
  FAKES="$BATS_TEST_TMPDIR/fakes"
  mkdir -p "$HOME" "$FAKES" "$BATS_TEST_TMPDIR/bin"
  write_fake_podman
  fake_tool launchctl "$FAKES"
  LAUNCHER="$BATS_TEST_TMPDIR/bin/cloudsync"
  sed -e 's|@NAME@|cloudsync|g' -e 's|@LOCAL_IMAGE@|localhost/cloudsync:local|g' \
    -e 's|@IMAGE@|ghcr.io/rbe/cloudsync|g' -e 's|@IMAGE_VAR@|CLOUDSYNC_IMAGE|g' \
    -e 's|@LAUNCH_ARGS@||' -e 's|@LAUNCH_PREPARE@||' \
    "$BATS_TEST_DIRNAME/../launcher.sh" >"$LAUNCHER"
  chmod 755 "$LAUNCHER"
  ICLOUD="$HOME/Library/Mobile Documents"
  mkdir -p "$ICLOUD"
}

# podman: `image exists` succeeds. `run ... prefetch-paths` prints the file
# prefetch-answer. Any other `run` exits with the number in the file podman-exit.
# The call is one line in $TOOLS_LOG: a newline in an argument becomes |.
write_fake_podman() {
  cat >"$FAKES/podman" <<FAKE
#!/bin/sh
if [ "\$1 \$2" = "image exists" ]; then exit 0; fi
printf '%s\n' "podman \$*" | tr '\n' '|' | sed 's/|\$/\n/' >>"$TOOLS_LOG"
case " \$* " in
*" prefetch-paths "*) cat "$BATS_TEST_TMPDIR/prefetch-answer" 2>/dev/null; exit 0 ;;
esac
if [ -f "$BATS_TEST_TMPDIR/podman-exit" ]; then exit "\$(cat "$BATS_TEST_TMPDIR/podman-exit")"; fi
FAKE
  chmod 755 "$FAKES/podman"
}

# A job map with one @prefetch job, so run, dry, and resync ask the image.
write_prefetch_jobs() {
  mkdir -p "$CLOUDSYNC_CONFIG_DIR"
  printf 'photos\tcopy\tiCloudAll\tNx:p\t@prefetch\n' >"$CLOUDSYNC_CONFIG_DIR/jobs.tsv"
}

run_launcher() {
  PATH="$FAKES:$PATH" run "$LAUNCHER" "$@"
}

@test "the launcher mounts each host folder at its own path and sets HOME" {
  run_launcher status
  [ "$status" -eq 0 ]
  call="$(cat "$TOOLS_LOG")"
  [[ "$call" == "podman run --rm -i --pid=host "* ]]
  [[ "$call" == *"-v $ICLOUD:$ICLOUD "* ]]
  [[ "$call" == *"-v $CLOUDSYNC_CONFIG_DIR:$CLOUDSYNC_CONFIG_DIR "* ]]
  [[ "$call" == *"-v $CLOUDSYNC_STATE_DIR:$CLOUDSYNC_STATE_DIR "* ]]
  [[ "$call" == *"-v $CLOUDSYNC_LOG_DIR:$CLOUDSYNC_LOG_DIR "* ]]
  [[ "$call" == *"-v $HOME/.config/rclone:$HOME/.config/rclone "* ]]
  [[ "$call" == *"-v $HOME/.cache/rclone:$HOME/.cache/rclone "* ]]
  [[ "$call" == *"-e HOME=$HOME "* ]]
  [[ "$call" == *" localhost/cloudsync:local status" ]]
}

@test "the launcher names each mounted folder in CLOUDSYNC_MOUNTS" {
  mkdir -p "$CLOUDSYNC_CONFIG_DIR" "$BATS_TEST_TMPDIR/pictures"
  printf '%s\n%s\n' "$BATS_TEST_TMPDIR/pictures" "$BATS_TEST_TMPDIR/missing" >"$CLOUDSYNC_CONFIG_DIR/mounts"
  run_launcher status
  call="$(cat "$TOOLS_LOG")"
  [[ "$call" == *"-e CLOUDSYNC_MOUNTS=$CLOUDSYNC_CONFIG_DIR|$CLOUDSYNC_STATE_DIR|$CLOUDSYNC_LOG_DIR|$HOME/.config/rclone|$HOME/.cache/rclone|$ICLOUD|$BATS_TEST_TMPDIR/pictures "* ]]
  [[ "$call" != *"missing"* ]]
}

@test "the launcher creates the missing folders" {
  run_launcher status
  [ -d "$CLOUDSYNC_CONFIG_DIR" ]
  [ -d "$CLOUDSYNC_STATE_DIR" ]
  [ -d "$CLOUDSYNC_LOG_DIR" ]
  [ -d "$HOME/.config/rclone" ]
  [ -d "$HOME/.cache/rclone" ]
}

@test "the launcher defaults are under the home folder, and it passes each folder to the image" {
  unset CLOUDSYNC_CONFIG_DIR CLOUDSYNC_STATE_DIR CLOUDSYNC_LOG_DIR
  run_launcher status
  call="$(cat "$TOOLS_LOG")"
  [[ "$call" == *"-v $HOME/.config/cloudsync:$HOME/.config/cloudsync "* ]]
  [[ "$call" == *"-v $HOME/.local/state/cloudsync:$HOME/.local/state/cloudsync "* ]]
  [[ "$call" == *"-v $HOME/Library/Logs/cloudsync:$HOME/Library/Logs/cloudsync "* ]]
  [[ "$call" == *"-e CLOUDSYNC_CONFIG_DIR=$HOME/.config/cloudsync "* ]]
  [[ "$call" == *"-e CLOUDSYNC_STATE_DIR=$HOME/.local/state/cloudsync "* ]]
  [[ "$call" == *"-e CLOUDSYNC_LOG_DIR=$HOME/Library/Logs/cloudsync "* ]]
}

@test "the launcher follows the XDG variables for its folders" {
  export XDG_CONFIG_HOME="$BATS_TEST_TMPDIR/xdg-config"
  export XDG_CACHE_HOME="$BATS_TEST_TMPDIR/xdg-cache"
  export XDG_STATE_HOME="$BATS_TEST_TMPDIR/xdg-state"
  unset CLOUDSYNC_CONFIG_DIR CLOUDSYNC_STATE_DIR
  run_launcher status
  call="$(cat "$TOOLS_LOG")"
  [[ "$call" == *"-v $XDG_CONFIG_HOME/cloudsync:$XDG_CONFIG_HOME/cloudsync "* ]]
  [[ "$call" == *"-e CLOUDSYNC_CONFIG_DIR=$XDG_CONFIG_HOME/cloudsync "* ]]
  [[ "$call" == *"-e CLOUDSYNC_STATE_DIR=$XDG_STATE_HOME/cloudsync "* ]]
  [[ "$call" == *"-v $XDG_CONFIG_HOME/rclone:$XDG_CONFIG_HOME/rclone "* ]]
  [[ "$call" == *"-v $XDG_CACHE_HOME/rclone:$XDG_CACHE_HOME/rclone "* ]]
}

@test "the launcher mounts the paths that the file mounts lists" {
  mkdir -p "$CLOUDSYNC_CONFIG_DIR" "$BATS_TEST_TMPDIR/pictures" "$BATS_TEST_TMPDIR/photos with space"
  printf '# more folders\n%s\n\n%s\n%s\n' "$BATS_TEST_TMPDIR/pictures" "$BATS_TEST_TMPDIR/photos with space" "$BATS_TEST_TMPDIR/missing" >"$CLOUDSYNC_CONFIG_DIR/mounts"
  run_launcher status
  call="$(cat "$TOOLS_LOG")"
  [[ "$call" == *"-v $BATS_TEST_TMPDIR/pictures:$BATS_TEST_TMPDIR/pictures "* ]]
  [[ "$call" == *"-v $BATS_TEST_TMPDIR/photos with space:$BATS_TEST_TMPDIR/photos with space "* ]]
  [[ "$call" != *"missing"* ]]
}

@test "the variable CLOUDSYNC_IMAGE names the image" {
  CLOUDSYNC_IMAGE=example.test/cloudsync:1 run_launcher status
  [[ "$(cat "$TOOLS_LOG")" == *" example.test/cloudsync:1 status" ]]
}

@test "the container exit status is the launcher exit status" {
  printf '3\n' >"$BATS_TEST_TMPDIR/podman-exit"
  run_launcher status
  [ "$status" -eq 3 ]
}

@test "run asks the image for the paths, runs brctl on each, then runs the job" {
  fake_tool brctl "$FAKES"
  write_prefetch_jobs
  printf '%s\n%s\n' "$ICLOUD" "$ICLOUD/com~apple~CloudDocs/Docs" >"$BATS_TEST_TMPDIR/prefetch-answer"
  run_launcher run photos --force
  [ "$status" -eq 0 ]
  [ "$(wc -l <"$TOOLS_LOG" | tr -d ' ')" -eq 4 ]
  [[ "$(sed -n 1p "$TOOLS_LOG")" == *" localhost/cloudsync:local prefetch-paths photos" ]]
  [ "$(sed -n 2p "$TOOLS_LOG")" = "brctl download $ICLOUD" ]
  [ "$(sed -n 3p "$TOOLS_LOG")" = "brctl download $ICLOUD/com~apple~CloudDocs/Docs" ]
  [[ "$(sed -n 4p "$TOOLS_LOG")" == *" localhost/cloudsync:local run photos --force" ]]
}

@test "dry and resync prefetch too" {
  fake_tool brctl "$FAKES"
  write_prefetch_jobs
  printf '%s\n' "$ICLOUD" >"$BATS_TEST_TMPDIR/prefetch-answer"
  run_launcher dry all
  run_launcher resync photos
  [ "$(grep -c '^brctl download' "$TOOLS_LOG")" -eq 2 ]
  [[ "$(grep -c 'prefetch-paths' "$TOOLS_LOG")" -eq 2 ]]
}

@test "without @prefetch in a job line, run starts only the container of the run" {
  fake_tool brctl "$FAKES"
  mkdir -p "$CLOUDSYNC_CONFIG_DIR"
  printf '# old\tcopy\tiCloudAll\tNx:p\t@prefetch\nphotos\tcopy\t/src\tNx:p\n' >"$CLOUDSYNC_CONFIG_DIR/jobs.tsv"
  printf '%s\n' "$ICLOUD" >"$BATS_TEST_TMPDIR/prefetch-answer"
  run_launcher run all
  [ "$status" -eq 0 ]
  [ "$(grep -c '^podman' "$TOOLS_LOG")" -eq 1 ]
  [ "$(grep -c 'prefetch-paths' "$TOOLS_LOG")" -eq 0 ]
  [ "$(grep -c '^brctl' "$TOOLS_LOG")" -eq 0 ]
}

@test "a command that is not run, dry, or resync starts no brctl" {
  fake_tool brctl "$FAKES"
  run_launcher status
  run_launcher doctor
  [ "$(grep -c '^brctl' "$TOOLS_LOG")" -eq 0 ]
  [ "$(grep -c 'prefetch-paths' "$TOOLS_LOG")" -eq 0 ]
}

@test "the launcher notifies after a failed run with no terminal" {
  fake_tool osascript "$FAKES"
  printf '1\n' >"$BATS_TEST_TMPDIR/podman-exit"
  run_launcher run photos
  [ "$status" -eq 1 ]
  [[ "$(grep '^osascript' "$TOOLS_LOG")" == *"cloudsync run failed with status 1"* ]]
}

@test "the launcher does not notify after a good run or when NOTIFY is never" {
  fake_tool osascript "$FAKES"
  run_launcher run photos
  mkdir -p "$CLOUDSYNC_CONFIG_DIR"
  printf 'NOTIFY=never\n' >"$CLOUDSYNC_CONFIG_DIR/config"
  printf '1\n' >"$BATS_TEST_TMPDIR/podman-exit"
  run_launcher run photos
  [ "$(grep -c '^osascript' "$TOOLS_LOG")" -eq 0 ]
}

@test "edit starts the editor on the host, then validates in the image" {
  mkdir -p "$CLOUDSYNC_CONFIG_DIR"
  printf 'photos\tcopy\t/src\t/dst\n' >"$CLOUDSYNC_CONFIG_DIR/jobs.tsv"
  fake_tool editor "$FAKES"
  EDITOR=editor run_launcher edit
  [ "$status" -eq 0 ]
  [ "$(sed -n 1p "$TOOLS_LOG")" = "editor $CLOUDSYNC_CONFIG_DIR/jobs.tsv" ]
  [[ "$(sed -n 2p "$TOOLS_LOG")" == *" localhost/cloudsync:local validate" ]]
}

@test "edit exits 1 when the image finds an error in the job map" {
  mkdir -p "$CLOUDSYNC_CONFIG_DIR"
  printf 'photos\tcopy\t/src\t/dst\n' >"$CLOUDSYNC_CONFIG_DIR/jobs.tsv"
  fake_tool editor "$FAKES"
  printf '1\n' >"$BATS_TEST_TMPDIR/podman-exit"
  EDITOR=editor run_launcher edit
  [ "$status" -eq 1 ]
  [[ "$output" == *"job map has errors"* ]]
}

@test "edit without a job map exits 1 and starts nothing" {
  fake_tool editor "$FAKES"
  EDITOR=editor run_launcher edit
  [ "$status" -eq 1 ]
  [[ "$output" == *"No job map yet"* ]]
  [ ! -s "$TOOLS_LOG" ]
}

@test "schedule install writes the agent that calls the launcher with run all" {
  run_launcher schedule install hourly
  [ "$status" -eq 0 ]
  plist="$HOME/Library/LaunchAgents/com.user.cloudsync.plist"
  [ -f "$plist" ]
  grep -q '<integer>3600</integer>' "$plist"
  grep -q "<string>$LAUNCHER</string>" "$plist"
  tr -d ' \n' <"$plist" | grep -q '<string>run</string><string>all</string>'
  grep -q "$CLOUDSYNC_LOG_DIR/launchd.out.log" "$plist"
  grep -q '^launchctl bootstrap gui/' "$TOOLS_LOG"
  [ "$(grep -c '^podman' "$TOOLS_LOG")" -eq 0 ]
}

@test "schedule install daily writes the hour and the minute" {
  run_launcher schedule install daily 04:05
  [ "$status" -eq 0 ]
  plist="$HOME/Library/LaunchAgents/com.user.cloudsync.plist"
  grep -q '<key>Hour</key><integer>4</integer>' "$plist"
  grep -q '<key>Minute</key><integer>5</integer>' "$plist"
}

@test "schedule uninstall and remove delete the agent file" {
  run_launcher schedule install hourly
  run_launcher schedule uninstall
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/Library/LaunchAgents/com.user.cloudsync.plist" ]
  run_launcher schedule install hourly
  run_launcher schedule remove
  [ ! -e "$HOME/Library/LaunchAgents/com.user.cloudsync.plist" ]
}

@test "schedule kick and status call launchctl, and a bad cadence or subcommand exits 1" {
  run_launcher schedule kick
  [ "$status" -eq 0 ]
  grep -q '^launchctl kickstart -k gui/' "$TOOLS_LOG"
  run_launcher schedule status
  [ "$status" -eq 0 ]
  run_launcher schedule install fortnightly
  [ "$status" -eq 1 ]
  [[ "$output" == *"bad cadence 'fortnightly'"* ]]
  run_launcher schedule bogus
  [ "$status" -eq 1 ]
  [[ "$output" == *"schedule: install"* ]]
}

@test "rclone runs rclone in the image with the same mounts" {
  run_launcher rclone config show
  [ "$status" -eq 0 ]
  call="$(cat "$TOOLS_LOG")"
  [[ "$call" == *"--entrypoint rclone "* ]]
  [[ "$call" == *"-p 127.0.0.1:53682:53682 "* ]]
  [[ "$call" == *"-v $HOME/.config/rclone:$HOME/.config/rclone "* ]]
  [[ "$call" == *" localhost/cloudsync:local config show" ]]
}

@test "the launcher stops with a message when no image exists" {
  printf '%s\n' '#!/bin/sh' 'case "$1" in image|pull) exit 1 ;; esac' "printf '%s\\n' \"podman \$*\" >>\"$TOOLS_LOG\"" >"$FAKES/podman"
  chmod 755 "$FAKES/podman"
  run_launcher status
  [ "$status" -eq 1 ]
  [[ "$output" == *"cloudsync: no image. Run make image in the checkout of cloudsync"* ]]
  ! grep -q 'podman run' "$TOOLS_LOG"
}

@test "a scheduled run without an image sends the failure notification" {
  fake_tool osascript "$FAKES"
  printf '%s\n' '#!/bin/sh' 'case "$1" in image|pull) exit 1 ;; esac' >"$FAKES/podman"
  chmod 755 "$FAKES/podman"
  run_launcher run all
  [ "$status" -eq 1 ]
  [[ "$output" == *"cloudsync: no image."* ]]
  [[ "$(grep '^osascript' "$TOOLS_LOG")" == *"cloudsync run failed with status 1"* ]]
}

@test "a scheduled run without podman exits 127 and sends the failure notification" {
  fake_tool osascript "$FAKES"
  rm "$FAKES/podman"
  PATH="$FAKES:/usr/bin:/bin" run -127 "$LAUNCHER" run all
  [[ "$output" == *"podman is not installed or not in PATH"* ]]
  [[ "$(grep '^osascript' "$TOOLS_LOG")" == *"cloudsync run failed with status 127"* ]]
}

@test "a command other than run, dry, or resync without podman sends no notification" {
  fake_tool osascript "$FAKES"
  rm "$FAKES/podman"
  PATH="$FAKES:/usr/bin:/bin" run -127 "$LAUNCHER" status
  [ "$(grep -c '^osascript' "$TOOLS_LOG")" -eq 0 ]
}

@test "the agent PATH names the folder of the current podman and the Podman installer folder" {
  run_launcher schedule install hourly
  [ "$status" -eq 0 ]
  plist="$HOME/Library/LaunchAgents/com.user.cloudsync.plist"
  path_line="$(grep -A1 '<key>PATH</key>' "$plist" | tr -d '\n')"
  [[ "$path_line" == *"<string>$FAKES:"* ]]
  [[ "$path_line" == *":/opt/podman/bin:"* ]]
}

# A podman where the local image is missing (unless the file local-image
# exists) and the published image exists. `pull` is one line in $TOOLS_LOG. It fails when the file pull-fails exists,
# and hangs when the file pull-hangs exists.
write_published_podman() {
  cat >"$FAKES/podman" <<FAKE
#!/bin/sh
if [ "\$1 \$2" = "image exists" ]; then
  if [ "\$3" = "localhost/cloudsync:local" ]; then [ -f "$BATS_TEST_TMPDIR/local-image" ]; exit; fi
  [ ! -f "$BATS_TEST_TMPDIR/no-published-image" ]
  exit
fi
printf '%s\n' "podman \$*" | tr '\n' '|' | sed 's/|\$/\n/' >>"$TOOLS_LOG"
if [ "\$1" = pull ]; then
  [ ! -f "$BATS_TEST_TMPDIR/pull-hangs" ] || exec sleep 30
  [ ! -f "$BATS_TEST_TMPDIR/pull-fails" ] || exit 1
fi
FAKE
  chmod 755 "$FAKES/podman"
  STAMP="$CLOUDSYNC_STATE_DIR/image-pulled"
}

# The last pull was $1 days ago.
write_pull_stamp() {
  mkdir -p "$CLOUDSYNC_STATE_DIR"
  printf '%s\n' "$(($(date +%s) - $1 * 86400))" >"$STAMP"
}

@test "without a record of a pull, the published image is pulled before the run, and the time is kept" {
  write_published_podman
  run_launcher run photos
  [ "$status" -eq 0 ]
  [ "$(grep -n '^podman' "$TOOLS_LOG" | head -1 | cut -d: -f2-)" = "podman pull -q ghcr.io/rbe/cloudsync:latest" ]
  [[ "$(cat "$TOOLS_LOG")" == *"ghcr.io/rbe/cloudsync:latest run photos" ]]
  [ "$(cat "$STAMP")" -ge "$(($(date +%s) - 60))" ]
}

@test "a pull of less than 7 days ago keeps the image as it is" {
  write_published_podman
  write_pull_stamp 6
  run_launcher run photos
  [ "$status" -eq 0 ]
  ! grep -q '^podman pull' "$TOOLS_LOG"
}

@test "a pull of 8 days ago is pulled again before run, dry, and resync" {
  write_published_podman
  for command in run dry resync; do
    : >"$TOOLS_LOG"
    write_pull_stamp 8
    run_launcher "$command" photos
    [ "$status" -eq 0 ]
    [ "$(grep -c '^podman pull' "$TOOLS_LOG")" -eq 1 ]
  done
}

@test "IMAGE_PULL_DAYS in the config file sets the days, and 0 never pulls" {
  write_published_podman
  write_pull_stamp 2
  mkdir -p "$CLOUDSYNC_CONFIG_DIR"
  printf 'IMAGE_PULL_DAYS=1\n' >"$CLOUDSYNC_CONFIG_DIR/config"
  run_launcher run photos
  [ "$(grep -c '^podman pull' "$TOOLS_LOG")" -eq 1 ]
  : >"$TOOLS_LOG"
  rm -f "$STAMP"
  printf 'IMAGE_PULL_DAYS=0\n' >"$CLOUDSYNC_CONFIG_DIR/config"
  run_launcher run photos
  [ "$status" -eq 0 ]
  ! grep -q '^podman pull' "$TOOLS_LOG"
}

@test "a failed pull warns, keeps the old record, and the run goes on" {
  write_published_podman
  write_pull_stamp 8
  old="$(cat "$STAMP")"
  : >"$BATS_TEST_TMPDIR/pull-fails"
  run_launcher run photos
  [ "$status" -eq 0 ]
  [[ "$output" == *"warning: cannot pull a newer ghcr.io/rbe/cloudsync:latest. Continuing with the image on this machine."* ]]
  [[ "$(cat "$TOOLS_LOG")" == *"ghcr.io/rbe/cloudsync:latest run photos" ]]
  [ "$(cat "$STAMP")" = "$old" ]
}

@test "a pull that hangs is stopped after IMAGE_PULL_TIMEOUT, and the run goes on" {
  write_published_podman
  write_pull_stamp 8
  : >"$BATS_TEST_TMPDIR/pull-hangs"
  mkdir -p "$CLOUDSYNC_CONFIG_DIR"
  printf 'IMAGE_PULL_TIMEOUT=1\n' >"$CLOUDSYNC_CONFIG_DIR/config"
  SECONDS=0
  run_launcher run photos
  [ "$SECONDS" -lt 15 ]
  [ "$status" -eq 0 ]
  [[ "$output" == *"ran longer than IMAGE_PULL_TIMEOUT=1s"* ]]
  [[ "$output" == *"warning: cannot pull a newer"* ]]
}

@test "the local image and the variable CLOUDSYNC_IMAGE are never pulled" {
  write_published_podman
  write_pull_stamp 30
  : >"$BATS_TEST_TMPDIR/local-image"
  run_launcher run photos
  [[ "$(cat "$TOOLS_LOG")" == *" localhost/cloudsync:local run photos" ]]
  ! grep -q '^podman pull' "$TOOLS_LOG"
  rm "$BATS_TEST_TMPDIR/local-image"
  : >"$TOOLS_LOG"
  CLOUDSYNC_IMAGE=example.test/cloudsync:1 run_launcher run photos
  ! grep -q '^podman pull' "$TOOLS_LOG"
}

@test "a command that is not run, dry, or resync does not pull" {
  write_published_podman
  write_pull_stamp 30
  run_launcher status
  [ "$status" -eq 0 ]
  ! grep -q '^podman pull' "$TOOLS_LOG"
}

@test "update pulls the published image now, keeps the time, and starts no container" {
  write_published_podman
  write_pull_stamp 1
  old="$(cat "$STAMP")"
  run_launcher update
  [ "$status" -eq 0 ]
  [[ "$output" == *"cloudsync: pulled ghcr.io/rbe/cloudsync:latest"* ]]
  [ "$(cat "$TOOLS_LOG")" = "podman pull -q ghcr.io/rbe/cloudsync:latest" ]
  [ "$(cat "$STAMP")" -gt "$old" ]
}

@test "update exits 1 and names the cause when the pull fails, and sends no notification" {
  fake_tool osascript "$FAKES"
  write_published_podman
  : >"$BATS_TEST_TMPDIR/pull-fails"
  run_launcher update
  [ "$status" -eq 1 ]
  [[ "$output" == *"cannot pull ghcr.io/rbe/cloudsync:latest"* ]]
  [ "$(grep -c '^osascript' "$TOOLS_LOG")" -eq 0 ]
}

@test "when the published image is missing and the pull fails, the launcher still says no image" {
  write_published_podman
  : >"$BATS_TEST_TMPDIR/no-published-image"
  : >"$BATS_TEST_TMPDIR/pull-fails"
  run_launcher run photos
  [ "$status" -eq 1 ]
}

@test "the notification of a failed run all names the stale jobs" {
  fake_tool osascript "$FAKES"
  printf '1\n' >"$BATS_TEST_TMPDIR/podman-exit"
  mkdir -p "$CLOUDSYNC_STATE_DIR"
  printf 'photos\nmusic "x"\n' >"$CLOUDSYNC_STATE_DIR/stale-jobs"
  run_launcher run all
  [ "$status" -eq 1 ]
  [[ "$(grep '^osascript' "$TOOLS_LOG")" == *"cloudsync run failed with status 1. Stale jobs: photos music x. See: cloudsync logs"* ]]
}

@test "the notification of a failed run of one job or with no stale job has no stale text" {
  fake_tool osascript "$FAKES"
  printf '1\n' >"$BATS_TEST_TMPDIR/podman-exit"
  mkdir -p "$CLOUDSYNC_STATE_DIR"
  printf 'photos\n' >"$CLOUDSYNC_STATE_DIR/stale-jobs"
  run_launcher run music
  : >"$CLOUDSYNC_STATE_DIR/stale-jobs"
  run_launcher run all
  [ "$(grep -c 'Stale' "$TOOLS_LOG")" -eq 0 ]
  [ "$(grep -c '^osascript' "$TOOLS_LOG")" -eq 2 ]
}

# A podman for a Mac: `info` succeeds only after the file machine-running
# exists. `machine start` creates that file, unless the file machine-wont-start
# exists. Every other call is one line in $TOOLS_LOG.
write_machine_podman() {
  cat >"$FAKES/podman" <<FAKE
#!/bin/sh
case "\$1" in
info) [ -f "$BATS_TEST_TMPDIR/machine-running" ]; exit ;;
image) exit 0 ;;
esac
printf '%s\n' "podman \$*" >>"$TOOLS_LOG"
if [ "\$1 \$2" = "machine start" ] && [ ! -f "$BATS_TEST_TMPDIR/machine-wont-start" ]; then
  : >"$BATS_TEST_TMPDIR/machine-running"
fi
FAKE
  chmod 755 "$FAKES/podman"
  printf '#!/bin/sh\necho Darwin\n' >"$FAKES/uname"
  chmod 755 "$FAKES/uname"
}

@test "on a Mac with a stopped Podman machine the launcher starts it once, then runs the job" {
  write_machine_podman
  run_launcher run photos
  [ "$status" -eq 0 ]
  [ "$(grep -c '^podman machine start' "$TOOLS_LOG")" -eq 1 ]
  [[ "$(cat "$TOOLS_LOG")" == *" run photos" ]]
}

@test "with a running Podman machine the launcher does not start it" {
  write_machine_podman
  : >"$BATS_TEST_TMPDIR/machine-running"
  run_launcher run photos
  [ "$status" -eq 0 ]
  ! grep -q '^podman machine' "$TOOLS_LOG"
}

@test "when the Podman machine stays down the launcher names it, and a scheduled run notifies" {
  write_machine_podman
  fake_tool osascript "$FAKES"
  : >"$BATS_TEST_TMPDIR/machine-wont-start"
  run_launcher run all
  [ "$status" -eq 1 ]
  [ "$(grep -c '^podman machine start' "$TOOLS_LOG")" -eq 1 ]
  [[ "$output" == *"the Podman machine is not running. Start it with: podman machine start"* ]]
  [[ "$output" != *"no image"* ]]
  ! grep -q '^podman run' "$TOOLS_LOG"
  [[ "$(grep '^osascript' "$TOOLS_LOG")" == *"cloudsync run failed with status 1"* ]]
}

@test "PODMAN_MACHINE_START=0 stops the launcher before it starts the machine" {
  write_machine_podman
  mkdir -p "$CLOUDSYNC_CONFIG_DIR"
  printf 'PODMAN_MACHINE_START=0\n' >"$CLOUDSYNC_CONFIG_DIR/config"
  run_launcher run photos
  [ "$status" -eq 1 ]
  ! grep -q '^podman machine' "$TOOLS_LOG"
  [[ "$output" == *"Start it with: podman machine start"* ]]
}

@test "on Linux the launcher does not ask for the Podman machine" {
  printf '#!/bin/sh\nprintf "%%s\\n" "podman $*" >>"%s"\nexit 1\n' "$TOOLS_LOG" >"$FAKES/podman"
  chmod 755 "$FAKES/podman"
  printf '#!/bin/sh\necho Linux\n' >"$FAKES/uname"
  chmod 755 "$FAKES/uname"
  run_launcher status
  [[ "$output" != *"Podman machine"* ]]
  ! grep -q 'podman info' "$TOOLS_LOG"
}

@test "a missing image on a running Podman machine still reports no image" {
  write_machine_podman
  : >"$BATS_TEST_TMPDIR/machine-running"
  printf '%s\n' '#!/bin/sh' 'case "$1" in info) exit 0 ;; image|pull) exit 1 ;; esac' >"$FAKES/podman"
  run_launcher status
  [ "$status" -eq 1 ]
  [[ "$output" == *"cloudsync: no image. Run make image"* ]]
}
