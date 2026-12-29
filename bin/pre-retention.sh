#!/bin/bash
# Pre-upload remote keep window. Started once per day by the custom transport
# before the first put of that day, so old dated folders are removed before
# new uploads need the space. Uses the same guarded `parspackctl retention
# --apply` as send-system.sh. Never fails the caller: problems are logged as
# WARN and the retention-failed-<day> marker is written.
set -euo pipefail
IFS=$' \t\n'
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
umask 077

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
source "$ROOT/lib/parspack-common.sh"
pp_bootstrap

day_name="$(date +%F)"
timeout_s="${PRE_RETENTION_TIMEOUT_SECONDS:-900}"

if [[ "${MODE:-}" != "PRODUCTION" || "${ALLOW_REMOTE_DELETE:-}" != "1" || ! "${REMOTE_KEEP_DAYS:-0}" =~ ^[1-9][0-9]*$ ]]; then
  pp_log INFO "pre-upload keep window skipped for $day_name (remote delete disabled or REMOTE_KEEP_DAYS=0)"
  exit 0
fi

pp_log INFO "Applying remote keep window of $REMOTE_KEEP_DAYS days before uploads ($day_name, timeout ${timeout_s}s)"
set +e
timeout -k 30 "$timeout_s" "$ROOT/bin/parspackctl" retention --apply
keep_rc=$?
set -e
if [[ "$keep_rc" -ne 0 ]]; then
  pp_log WARN "pre-upload keep window did not finish (rc=$keep_rc); uploads continue"
  # Same marker convention as send-system.sh; the report builder shows WARNING.
  printf 'day=%s\n' "$day_name" > "$STATE_DIR/retention-failed-$day_name.tmp"
  chmod 600 "$STATE_DIR/retention-failed-$day_name.tmp"
  mv -f -- "$STATE_DIR/retention-failed-$day_name.tmp" "$STATE_DIR/retention-failed-$day_name"
  chmod 600 "$STATE_DIR/retention-failed-$day_name"
else
  pp_log INFO "pre-upload keep window finished for $day_name"
fi
exit 0
