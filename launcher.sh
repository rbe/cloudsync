#!/bin/sh
# Launcher of @NAME@. make install of r-github-pipeline writes this file from
# launcher.sh of the repository. It runs the image of the project with Podman.
# The macOS steps run here, on the host: the editor, the launchd agent, brctl,
# and the notification. Every other command runs in the image.
#
# The image is, in this order:
#   1. the image that the variable @IMAGE_VAR@ names
#   2. @LOCAL_IMAGE@, when make image built it on this machine
#   3. @IMAGE@:latest, pulled when Podman does not have it, and pulled again
#      before run, dry, and resync when the last pull is older than
#      IMAGE_PULL_DAYS days (config file, default 7, 0 = never)
#
# Each host folder is mounted at the same path, and HOME is the host home, so
# a path in the job map means the same inside and outside the image.
set -eu

name="@NAME@"
label="com.user.cloudsync"
rclone_auth_port=53682

# The folders of cloudsync. The launcher is the only place of their defaults
# (ADR-0006). It mounts each folder and passes it to the image, and the script
# in the image stops when one of the three CLOUDSYNC_*_DIR values is missing.
config_dir="${CLOUDSYNC_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/cloudsync}"
state_dir="${CLOUDSYNC_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/cloudsync}"
log_dir="${CLOUDSYNC_LOG_DIR:-$HOME/Library/Logs/cloudsync}"
rclone_config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/rclone"
rclone_cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/rclone"
icloud_dir="$HOME/Library/Mobile Documents"
jobs_file="$config_dir/jobs.tsv"

mkdir -p "$config_dir" "$state_dir" "$log_dir" "$rclone_config_dir" "$rclone_cache_dir"

# The names of the stale jobs that the last run all of the script wrote to the
# file stale-jobs of the state folder, as the text " Stale jobs: a b." Nothing
# when the file is missing or empty. A quote or backslash is removed, because
# the text goes into an AppleScript string.
stale_note() {
  [ -s "$state_dir/stale-jobs" ] || return 0
  printf ' Stale jobs: %s.' "$(sed 's/["\\]//g' "$state_dir/stale-jobs" | tr '\n' ' ' | sed 's/ *$//')"
}

# The value of a name in the config file, or $2 when the file has none. The
# config file is sourced as bash by the script, and the launcher reads only the
# simple form NAME=value (quotes allowed), the last line that sets it.
config_value() {
  value=""
  if [ -f "$config_dir/config" ]; then
    value="$(sed -n "s/^$1=[\"']*\([A-Za-z0-9_.-]*\).*/\1/p" "$config_dir/config" | tail -n 1)"
  fi
  printf '%s' "${value:-$2}"
}

# The value of a name in the config file as a whole number, or $2 when the file
# has none or another text.
config_number() {
  number="$(config_value "$1" "$2")"
  case "$number" in '' | *[!0-9]*) number="$2" ;; esac
  printf '%s' "$number"
}

# A macOS notification after a failed run. NOTIFY in the config file is
# auto (only when no terminal shows the output), always, or never.
notify_failure() {
  command -v osascript >/dev/null 2>&1 || return 0
  mode="$(config_value NOTIFY auto)"
  case "$mode" in
  never) return 0 ;;
  always) ;;
  *) [ ! -t 1 ] || return 0 ;;
  esac
  osascript -e "display notification \"$1 failed with status $2.${3:-} See: $name logs\" with title \"$name\"" >/dev/null 2>&1 || true
}

# A scheduled run has no terminal, so a failure before the image starts must
# also reach the notification. The run commands notify; other commands only
# print the message.
stop_before_image() {
  printf '%s\n' "$name: $2" >&2
  case "${1:-}" in
  run | dry | resync) notify_failure "$name ${1:-}" "$3" ;;
  esac
  exit "$3"
}

if ! command -v podman >/dev/null 2>&1; then
  stop_before_image "${1:-}" "podman is not installed or not in PATH. Install Podman first." 127
fi

# The time of the last pull of the published image, in seconds since 1970, is
# in the file image-pulled of the state folder.
pull_stamp="$state_dir/image-pulled"

# podman pull, stopped after IMAGE_PULL_TIMEOUT seconds (default 120, 0 = no
# limit), so that
# a network that hangs cannot hold a scheduled run. Prints the reason on
# standard error and returns 1 when the pull fails or runs out of time.
pull_limited() {
  limit="$(config_number IMAGE_PULL_TIMEOUT 120)"
  podman pull -q "$1" >/dev/null &
  pull_pid=$!
  waited=0
  while kill -0 "$pull_pid" 2>/dev/null; do
    if [ "$limit" -gt 0 ] && [ "$waited" -ge "$limit" ]; then
      kill "$pull_pid" 2>/dev/null || true
      wait "$pull_pid" 2>/dev/null || true
      printf '%s\n' "$name: podman pull of $1 ran longer than IMAGE_PULL_TIMEOUT=${limit}s and was stopped." >&2
      return 1
    fi
    sleep 1
    waited=$((waited + 1))
  done
  wait "$pull_pid"
}

# Pull the published image, and keep the time when it worked.
pull_published_image() {
  pull_limited "$1" || return 1
  date +%s >"$pull_stamp" 2>/dev/null || true
}

# True when IMAGE_PULL_DAYS in the config file (default 7, 0 = never) has
# passed since the last pull. Without the file image-pulled the pull is due.
image_pull_due() {
  days="$(config_number IMAGE_PULL_DAYS 7)"
  [ "$days" -gt 0 ] || return 1
  last=""
  [ ! -f "$pull_stamp" ] || read -r last <"$pull_stamp" || true
  case "$last" in '' | *[!0-9]*) return 0 ;; esac
  [ $(($(date +%s) - last)) -ge $((days * 86400)) ]
}

# On macOS Podman runs in a virtual machine, and the machine is stopped after a
# restart. Then every Podman command fails, which looks like a missing image.
# podman info tells whether Podman reaches its engine. If it does not, the
# launcher starts the machine once, unless PODMAN_MACHINE_START is 0 in the
# config file, and stops with the real cause when the machine stays down.
podman_reachable() {
  podman info >/dev/null 2>&1
}

ensure_podman_machine() {
  [ "$(uname -s)" = Darwin ] || return 0
  ! podman_reachable || return 0
  if [ "$(config_value PODMAN_MACHINE_START 1)" != 0 ]; then
    printf '%s\n' "$name: the Podman machine is not running. Starting it with: podman machine start" >&2
    podman machine start >&2 </dev/null || true
    ! podman_reachable || return 0
  fi
  stop_before_image "${1:-}" "the Podman machine is not running. Start it with: podman machine start" 1
}

ensure_podman_machine "${1:-}"

# The command update pulls the published image now, whichever image the
# launcher would run. It is the only command that needs no image first.
if [ "${1:-}" = update ]; then
  if pull_published_image "@IMAGE@:latest"; then
    printf '%s\n' "$name: pulled @IMAGE@:latest" >&2
    exit 0
  fi
  printf '%s\n' "$name: cannot pull @IMAGE@:latest. Check the network, or run podman login ghcr.io when @IMAGE@ is private." >&2
  exit 1
fi

image="$(printenv @IMAGE_VAR@ || true)"
if [ -z "$image" ]; then
  if podman image exists "@LOCAL_IMAGE@"; then
    image="@LOCAL_IMAGE@"
  else
    image="@IMAGE@:latest"
    if ! podman image exists "$image"; then
      if ! pull_published_image "$image"; then
        stop_before_image "${1:-}" "no image. Run make image in the checkout of $name, or run podman login ghcr.io when @IMAGE@ is private." 1
      fi
    else
      # A scheduled run would never see a newer published image without this.
      # A failed pull only warns: the run goes on with the image it has.
      case "${1:-}" in
      run | dry | resync)
        if image_pull_due && ! pull_published_image "$image"; then
          printf '%s\n' "$name: warning: cannot pull a newer $image. Continuing with the image on this machine." >&2
        fi
        ;;
      esac
    fi
  fi
fi

@LAUNCH_PREPARE@

# The log timestamps and the age of a backup follow the time zone of the Mac.
if [ -z "${TZ:-}" ] && [ -L /etc/localtime ]; then
  TZ="$(readlink /etc/localtime | sed 's|.*/zoneinfo/||')"
fi
[ -z "${TZ:-}" ] || export TZ

tty=-i
if [ -t 0 ] && [ -t 1 ]; then tty=-it; fi

# The host folders that the image sees, one on each line: the folders of
# cloudsync and rclone, iCloud, and each existing path of the file mounts.
mounted_folders() {
  printf '%s\n' "$config_dir" "$state_dir" "$log_dir" "$rclone_config_dir" "$rclone_cache_dir"
  if [ -d "$icloud_dir" ]; then printf '%s\n' "$icloud_dir"; fi
  if [ -f "$config_dir/mounts" ]; then
    while IFS= read -r extra || [ -n "$extra" ]; do
      case "$extra" in '' | '#'*) continue ;; esac
      if [ -e "$extra" ]; then printf '%s\n' "$extra"; fi
    done <"$config_dir/mounts"
  fi
}

# Run the image. $1 is the entrypoint ("" keeps the entrypoint of the image).
# The other arguments go to the image. Podman options are put in front of the
# image name, one after the other. Each folder is mounted at its own path, and
# CLOUDSYNC_MOUNTS names them, so the script stops a job whose local path the
# image does not see.
run_container() {
  entry="$1"
  shift
  set -- "$image" "$@"
  [ -z "$entry" ] || set -- --entrypoint "$entry" "$@"
  [ -z "${publish_auth_port:-}" ] || set -- -p "127.0.0.1:$rclone_auth_port:$rclone_auth_port" "$@"
  folders="$(mounted_folders)"
  while IFS= read -r folder; do
    set -- -v "$folder:$folder" "$@"
  done <<EOF
$folders
EOF
  set -- \
    -e "HOME=$HOME" -e "CLOUDSYNC_MOUNTS=$folders" \
    -e "CLOUDSYNC_CONFIG_DIR=$config_dir" -e "CLOUDSYNC_STATE_DIR=$state_dir" -e "CLOUDSYNC_LOG_DIR=$log_dir" \
    -e XDG_CONFIG_HOME -e XDG_STATE_HOME -e XDG_CACHE_HOME -e TZ "$@"
  podman run --rm "$tty" --pid=host --security-opt label=disable @LAUNCH_ARGS@ "$@"
}

# The target of run, dry, and resync is the last argument that is not a flag.
target_of() {
  target=""
  for arg in "$@"; do
    case "$arg" in -*) ;; *) target="$arg" ;; esac
  done
  printf '%s' "$target"
}

# True when a job line of the job map (not a comment) names @prefetch.
jobs_prefetch() {
  [ -f "$jobs_file" ] || return 1
  grep -v '^[[:space:]]*#' "$jobs_file" | grep -q '@prefetch'
}

# Ask the image which iCloud paths the job would prefetch, then run brctl on
# each one. A failure here only skips the prefetch: the run reports the error.
# Without @prefetch in the job map, the launcher starts no extra container.
prefetch() {
  target="$(target_of "$@")"
  [ -n "$target" ] || return 0
  command -v brctl >/dev/null 2>&1 || return 0
  jobs_prefetch || return 0
  paths="$(run_container "" prefetch-paths "$target" 2>/dev/null </dev/null)" || return 0
  printf '%s\n' "$paths" | while IFS= read -r path; do
    [ -n "$path" ] || continue
    printf '%s\n' "  prefetch: materializing dataless files under $path" >&2
    brctl download "$path" 2>/dev/null || true
  done
}

host_edit() {
  if [ ! -f "$jobs_file" ]; then
    printf '%s\n' "No job map yet: $jobs_file" "Run: $name setup" >&2
    return 1
  fi
  "${EDITOR:-vi}" "$jobs_file" || return 1
  if run_container "" validate; then
    return 0
  fi
  printf '%s\n' "job map has errors — fix with: $name edit" >&2
  return 1
}

# The PATH of the launchd agent. launchd starts with a short PATH, so the
# agent names the folder of the podman that runs now, and the folders of the
# Podman installer (/opt/podman/bin) and of Homebrew.
launchd_path() {
  podman_dir="$(dirname "$(command -v podman)")"
  path="$HOME/.local/bin:/opt/podman/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
  case ":$path:" in
  *":$podman_dir:"*) ;;
  *) path="$podman_dir:$path" ;;
  esac
  printf '%s' "$path"
}

# The path of this launcher, which the launchd agent calls.
self_path() {
  self="$0"
  case "$self" in */*) ;; *) self="$(command -v "$self")" ;; esac
  case "$self" in
  /*) ;;
  *) self="$(cd "$(dirname "$self")" && pwd)/$(basename "$self")" ;;
  esac
  printf '%s' "$self"
}

schedule_install() {
  arg="${1:-manual}"
  time="${2:-03:00}"
  uid="$(id -u)"
  plist="$HOME/Library/LaunchAgents/$label.plist"
  case "$arg" in
  manual | disabled | none)
    trigger=""
    desc="manual only — run with: launchctl kickstart gui/$uid/$label"
    ;;
  hourly)
    trigger="  <key>StartInterval</key><integer>3600</integer>"
    desc="every hour"
    ;;
  daily)
    hour="${time%%:*}"
    minute="${time##*:}"
    hour="${hour#0}"
    minute="${minute#0}"
    trigger="  <key>StartCalendarInterval</key>
  <dict><key>Hour</key><integer>${hour:-0}</integer><key>Minute</key><integer>${minute:-0}</integer></dict>"
    desc="daily at $time"
    ;;
  *[!0-9]*)
    printf '%s\n' "schedule install: bad cadence '$arg' (manual | hourly | daily [HH:MM] | <seconds>)" >&2
    return 1
    ;;
  *)
    trigger="  <key>StartInterval</key><integer>$arg</integer>"
    desc="every ${arg}s"
    ;;
  esac
  mkdir -p "$HOME/Library/LaunchAgents"
  cat >"$plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>            <string>$label</string>
  <key>ProgramArguments</key>
  <array>
    <string>$(self_path)</string>
    <string>run</string>
    <string>all</string>
  </array>
$trigger
  <key>RunAtLoad</key>        <false/>
  <key>StandardOutPath</key>  <string>$log_dir/launchd.out.log</string>
  <key>StandardErrorPath</key><string>$log_dir/launchd.err.log</string>
  <key>EnvironmentVariables</key>
  <dict><key>PATH</key><string>$(launchd_path)</string></dict>
</dict>
</plist>
PLIST
  launchctl bootout "gui/$uid/$label" 2>/dev/null || true
  launchctl bootstrap "gui/$uid" "$plist" && printf '%s\n' "Installed ($label): '$name run all' — $desc" >&2
  printf '%s\n' "plist: $plist" >&2
}

host_schedule() {
  sub="${1:-status}"
  [ $# -eq 0 ] || shift
  uid="$(id -u)"
  plist="$HOME/Library/LaunchAgents/$label.plist"
  case "$sub" in
  install) schedule_install "$@" ;;
  kick | run | run-now)
    launchctl kickstart -k "gui/$uid/$label" && printf '%s\n' "Kicked off a run via launchd. Watch: $name logs" >&2
    ;;
  uninstall | remove)
    launchctl bootout "gui/$uid/$label" 2>/dev/null || true
    rm -f "$plist" && printf '%s\n' "Schedule removed." >&2
    ;;
  status)
    if launchctl print "gui/$uid/$label" >/dev/null 2>&1; then
      printf '%s\n' "Schedule loaded ($label)" >&2
      launchctl print "gui/$uid/$label" | grep -iE 'state|runs|interval|calendar' || true
    else
      printf '%s\n' "Not loaded. Install with: $name schedule install [manual|hourly|daily [HH:MM]|<seconds>]" >&2
    fi
    ;;
  *)
    printf '%s\n' "schedule: install [manual|hourly|daily [HH:MM]|<seconds>] | kick | uninstall | status" >&2
    return 1
    ;;
  esac
}

command="${1:-}"
case "$command" in
edit)
  host_edit
  ;;
schedule)
  shift
  host_schedule "$@"
  ;;
rclone)
  shift
  publish_auth_port=1
  run_container rclone "$@"
  ;;
run | dry | resync)
  shift
  prefetch "$@"
  status=0
  run_container "" "$command" "$@" || status=$?
  if [ "$status" -ne 0 ]; then
    note=""
    [ "$command $(target_of "$@")" != "run all" ] || note="$(stale_note)"
    notify_failure "$name $command" "$status" "$note"
  fi
  exit "$status"
  ;;
*)
  run_container "" "$@"
  ;;
esac
