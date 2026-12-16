#!/bin/sh
# restore.sh files [--before TIME] [PATH]   one file or folder, or the whole share
# restore.sh db    [--before TIME]          the inventory database
# restore.sh list                           the backups you can choose from
# --before picks the last backup older than TIME (UTC, like 2026-12-15T14:00:00). Use it when the
# newest backup may already contain the damage.
set -eu
what="${1:?files, db or list}"; shift
before=9999
[ "${1:-}" = --before ] && { before="$2"; shift 2; }

if [ "$what" = list ]; then exec restic snapshots; fi

id=$(restic snapshots --json | jq -r --arg t "$before" '[.[] | select(.time < $t)] | max_by(.time).id // empty')
[ -n "$id" ] || { echo "No backup before $before" >&2; exit 1; }

case "$what" in
files)
    path="/srv/office${1:+/$1}"
    if [ -n "${1:-}" ]; then
        restic restore "$id" --quiet --target / --include "$path"
    else
        # --delete also removes files that were not in the backup, such as encrypted copies.
        restic restore "$id:/srv/office" --quiet --target /srv/office --delete
    fi ;;
db)
    restic dump "$id" /tmp/inventory.dump > /tmp/restore.dump
    pg_restore --clean --if-exists --single-transaction --no-owner -d "$PGDATABASE" /tmp/restore.dump
    rm /tmp/restore.dump ;;
*)  echo "Unknown: $what" >&2; exit 2 ;;
esac
echo "restored $what from backup $(echo "$id" | cut -c1-8)"
