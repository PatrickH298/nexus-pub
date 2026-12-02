#!/usr/bin/env bash
# Runs Renovate every RUN_EVERY_SECONDS for as long as the container runs:
# Renovate itself does one pass over its repositories and exits.
#
#   run.sh          the loop (the container's command)
#   run.sh health   the health check: healthy while the current pass started
#                   less than RUN_EVERY_SECONDS + MAX_RUN_SECONDS ago, so a
#                   pass that hangs shows as unhealthy
#
# On SIGTERM (docker stop) it stops the pass in progress and exits; the next
# start begins a new pass. A failed pass is logged and tried again at the
# next interval: Renovate's own log says why.
set -u
every=${RUN_EVERY_SECONDS:-3600}
max_run=${MAX_RUN_SECONDS:-7200}
stamp=/tmp/renovate-pass-started

if [ "${1:-}" = health ]; then
  started=$(cat "$stamp" 2>/dev/null) || exit 1
  [ $(( $(date +%s) - started )) -lt $(( every + max_run )) ]
  exit
fi

child=
stop() {
  if [ -n "$child" ]; then kill -TERM "$child" 2>/dev/null; wait "$child" 2>/dev/null; fi
  exit 0
}
trap stop TERM INT

while :; do
  date +%s >"$stamp"
  renovate &
  child=$!
  wait "$child"
  status=$?
  if [ "$status" -ne 0 ]; then
    echo "run.sh: renovate exited with $status; the next pass is in $every s"
  fi
  sleep "$every" &
  child=$!
  wait "$child"
done
