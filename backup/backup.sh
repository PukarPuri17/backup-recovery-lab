#!/bin/sh
# Backs up the file share and the database to the vault. Runs in the backup container.
set -eu
restic cat config >/dev/null 2>&1 || restic init

# Dump first and list its contents: an unreadable dump must fail here, not on the day it is needed.
dump=/tmp/inventory.dump
pg_dump -Fc -f "$dump"
pg_restore --list "$dump" | grep -q 'TABLE DATA public equipment'

restic backup --quiet --host office /srv/office "$dump"
rm "$dump"
echo "backup ok: $(restic snapshots --json | jq -r 'max_by(.time).short_id')"
