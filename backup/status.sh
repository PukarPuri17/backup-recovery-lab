#!/bin/sh
# Exits 1 if the newest backup is older than MAX_AGE_HOURS. A backup job that stops is silent, so ask.
set -eu
max="${MAX_AGE_HOURS:-2}"
newest=$(restic snapshots --json | jq -r 'if length > 0 then max_by(.time).time[0:19] + "Z" | fromdate else 0 end')
age=$(( ($(date +%s) - newest) / 60 ))
echo "newest backup: $age minutes old (limit: $max hours)"
[ "$age" -lt $((max * 60)) ]
