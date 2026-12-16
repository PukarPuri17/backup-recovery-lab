#!/bin/sh
# Checks the vault, copies it offsite and applies the retention rule. Runs in the keeper container.
set -eu
export RESTIC_FROM_PASSWORD="$RESTIC_PASSWORD"
vault="$RESTIC_REPOSITORY"; offsite=/offsite/office

restic -r "$vault" check --read-data --quiet
[ -f "$offsite/config" ] || restic -r "$offsite" init --from-repo "$vault" --copy-chunker-params
restic -r "$offsite" copy --from-repo "$vault" --quiet
restic -r "$offsite" check --read-data --quiet

# Keep by age, not by count: an attacker who floods the vault with junk backups cannot push good ones out.
for repo in "$vault" "$offsite"; do
    restic -r "$repo" forget --keep-within-hourly 2d --keep-within-daily 14d --keep-within-weekly 56d --prune --quiet
done
# The vault server runs as root, like this container, so file ownership stays the same.
echo "keeper ok: vault checked, offsite copy up to date"
