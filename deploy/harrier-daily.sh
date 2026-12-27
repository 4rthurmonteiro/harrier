#!/usr/bin/env bash
# Harrier's daily job: collect, then email the digest.
#
# Meant for cron or launchd, once a day. Everything goes to a log file per day
# in $HARRIER_HOME/logs. When a step fails, the end of the log is emailed with
# `harrier notify` and, if HARRIER_ALERT_URL is set, posted there too (an
# ntfy.sh topic, for example), so a broken Gmail setup still reaches you.
#
# Settings:
#   HARRIER_HOME      where criteria.yaml, harrier.db and the logs live (~/.harrier)
#   HARRIER_BIN       the harrier executable ($HARRIER_HOME/app/bundle/bin/harrier)
#   HARRIER_ENV_FILE  file with the Gmail variables, read before running ($HARRIER_HOME/env)
#   HARRIER_ALERT_URL optional URL that receives the end of the log by POST on failure
#   HARRIER_LOG_DAYS  days of logs to keep (30)
#
# Exits with 0 when every step worked and 1 otherwise.

set -u

HARRIER_HOME="${HARRIER_HOME:-$HOME/.harrier}"
export HARRIER_HOME
env_file="${HARRIER_ENV_FILE:-$HARRIER_HOME/env}"
if [ -f "$env_file" ]; then
  set -a
  # shellcheck source=/dev/null
  . "$env_file"
  set +a
fi
bin="${HARRIER_BIN:-$HARRIER_HOME/app/bundle/bin/harrier}"

log_dir="$HARRIER_HOME/logs"
mkdir -p "$log_dir"
log="$log_dir/$(date +%Y-%m-%d).log"
find "$log_dir" -name '*.log' -type f -mtime +"${HARRIER_LOG_DAYS:-30}" -delete 2>/dev/null

say() { printf '%s %s\n' "$(date '+%Y-%m-%dT%H:%M:%S%z')" "$*" >>"$log"; }

failed=()
step() {
  say "harrier $*"
  "$bin" "$@" >>"$log" 2>&1
  local status=$?
  say "harrier $1 exited with $status"
  [ "$status" -eq 0 ] || failed+=("$1 ($status)")
}

cd "$HARRIER_HOME" || exit 1
if [ ! -x "$bin" ]; then
  say "no harrier executable at $bin; build it with: dart build cli -o $HARRIER_HOME/app (in packages/harrier_cli)"
  failed+=("setup")
else
  # The digest goes out even when a source failed: the others still collected.
  step run
  step digest
fi

[ "${#failed[@]}" -eq 0 ] && exit 0

summary="Failed: ${failed[*]}. Log: $log"
tail_file="$(mktemp)"
{
  echo "$summary"
  echo
  tail -n 60 "$log"
} >"$tail_file"

if [ -x "$bin" ]; then
  "$bin" notify --file "$tail_file" >>"$log" 2>&1 || say "could not email the failure"
fi
if [ -n "${HARRIER_ALERT_URL:-}" ]; then
  curl -fsS -m 30 -H 'Title: Harrier: the daily run failed' --data-binary @"$tail_file" "$HARRIER_ALERT_URL" \
    >>"$log" 2>&1 || say "could not post the failure to HARRIER_ALERT_URL"
fi
rm -f "$tail_file"
exit 1
