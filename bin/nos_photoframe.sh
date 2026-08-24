#!/bin/sh

# config variables (immutable) -------------------------------------------------
BASE_DIR="$(dirname "$0")"
ME="$(basename "$0" .sh)"
LOG_FILE="$BASE_DIR/../$ME.log"
PID_FILE="$BASE_DIR/../$ME.pid"
CONF_FILE="$BASE_DIR/../settings.cfg"
FBINK_BINARY="/usr/local/bin/fbink"

# evaluate config file variables (mutable) -------------------------------------
read_config() {
  # shellcheck disable=SC2034
  while IFS='=' read -r key value; do
      [ -z "$key" ] && continue
      eval "$key=\$value"
  done < "$CONF_FILE"

  if [ "$LOG_ENABLED" = 1 ]; then
    LOG_FILE="$BASE_DIR/../$ME.log"
  else
    LOG_FILE="/dev/null"
  fi
}

# getting config settings ------------------------------------------------------
read_config

# function: log_line -----------------------------------------------------------
log_line() {
  [ "$LOG_ENABLED" ] && echo "[$$] $(date): $1" >> "$LOG_FILE"
}

# check for running processes --------------------------------------------------
if [ -f "$PID_FILE" ]; then
  pid="$(cat "$PID_FILE")"
  if kill -0 "$pid" 2>/dev/null; then
    log_line "photoframe is already running pid=$pid"
    exit 1
  else
    log_line "starting photoframe base_dir=$BASE_DIR pid=$$"
    echo $$ > "$PID_FILE"
  fi
else
  log_line "starting photoframe base_dir=$BASE_DIR pid=$$"
  echo $$ > "$PID_FILE"
fi

# function: change_image--------------------------------------------------------
change_image() {
  RANDOM_PICTURE="$(find "$PRL_BASEDIR" -type f | awk 'BEGIN {srand()} {a[NR]=$0} END {print a[int(rand()*NR)+1]}')"
  echo "Selected: $RANDOM_PICTURE"

  BATTERY_PERCENT="$(lipc-get-prop com.lab126.powerd battLevel)"
  if [ "$BATTERY_PERCENT" -lt 10 ]; then
    $FBINK_BINARY -x -1 -y -1 "$BATTERY_PERCENT"
  fi

  $FBINK_BINARY -i "$RANDOM_PICTURE" -g h=-2,w=-2,halign=CENTER,valign=CENTER -B WHITE -c -f >"$LOG_FILE" 2>&1
  log_line "change_image [bat:${BATTERY_PERCENT}] $RANDOM_PICTURE"

}

# function: resume_kindle ------------------------------------------------------
resume_kindle() {
  POWERD_STATE=$(lipc-get-prop -s com.lab126.powerd state)
  log_line "resume_kindle: $POWERD_STATE"
  if [ "$POWERD_STATE" = "screenSaver" ] || [ "$POWERD_STATE" = "suspended" ] ; then
    change_image
  fi
}

# function: suspsend_kindle ----------------------------------------------------
suspend_kindle() {
  lipc-set-prop -i com.lab126.powerd rtcWakeup "$REFRESH_INTERVAL"
  log_line "suspend_kindle $REFRESH_INTERVAL"
}

# function: main ---------------------------------------------------------------
lipc-wait-event -m com.lab126.powerd goingToScreenSaver,resuming,wakeupFromSuspend,readyToSuspend | while read -r event; do
  log_line "lipc-event-trigger: $event"
  case "$event" in
    goingToScreenSaver*)
      change_image
    ;;
    resuming*)
      resume_kindle
    ;;
    wakeupFromSuspend*)
      resume_kindle
    ;;
    readyToSuspend*)
      suspend_kindle
    ;;
  esac
done;
