#!/usr/bin/env bash
# ./lab.sh up      start the office and its backups (creates passwords and sample files the first time)
# ./lab.sh drill   break things on purpose, recover them and time it (writes docs/drill-results.md)
# ./lab.sh down    stop and delete everything, backups included
# shellcheck disable=SC2016  # the single-quoted scripts expand inside the containers, on purpose
set -euo pipefail
cd "$(dirname "$0")"
export COMPOSE_PROJECT_NAME=office MSYS_NO_PATHCONV=1
dc()  { docker compose "$@"; }
in_() { dc exec -T "$@" < /dev/null; }          # in_ SERVICE COMMAND...
sql() { in_ backup psql -qtAc "$1"; }

up() {
    if [[ ! -f .env ]]; then
        (umask 077; for n in SMB DB RESTIC VAULT; do echo "${n}_PASSWORD=$(openssl rand -hex 16)"; done > .env)
    fi
    dc up -d --build --wait --quiet-pull
    # Vault login for the office: it can add backups to its own repository and nothing else.
    in_ vault grep -q '^office:' /data/.htpasswd ||
        { in_ vault create_user office "$(sed -n 's/^VAULT_PASSWORD=//p' .env)" > /dev/null; dc restart vault; }
    in_ files sh -c 'test -d /srv/office/Finance' || in_ files sh -c '
        for d in Finance HR Sales Projects; do mkdir -p "/srv/office/$d"
            for i in $(seq 1 100); do head -c $((1024 * (i * 7 % 900 + 20))) /dev/urandom > "/srv/office/$d/report-$i.bin"; done
            echo "$d budget 2026" > "/srv/office/$d/budget.txt"
        done; chown -R staff /srv/office'
    echo "The office is running."
}

# --- drill helpers -----------------------------------------------------------------------------
failed=0; rows=()
check() { if "${@:2}" > /dev/null 2>&1; then echo "  PASS  $1"; else echo "  FAIL  $1"; failed=$((failed + 1)); fi; }
no()    { ! "$@"; }
now()   { in_ backup date -u +%Y-%m-%dT%H:%M:%S; }
tree()  { in_ files sh -c 'cd /srv/office && find . -type f -exec sha256sum {} + | sort -k2 | sha256sum'; }
same()  { [[ "$(tree)" == "$good" ]]; }
count() { [[ "$(sql 'SELECT count(*) FROM equipment')" == "$1" ]]; }
share() { in_ backup sh -c "smbclient //files/office -U staff%\$SMB_PASSWORD -c 'get $1 /tmp/x' && rm /tmp/x"; }
clock() { t0=$(date +%s%N); }
took()  { secs=$(awk "BEGIN { printf \"%.1f\", ($(date +%s%N) - $t0) / 1e9 }"); rows+=("| $1 | $2 | ${secs} s | $3 |"); echo "  recovered in ${secs} s"; }

drill() {
    up
    in_ backup backup.sh; in_ keeper keeper.sh
    good=$(tree); total=$(sql 'SELECT count(*) FROM equipment')
    local files size; files=$(in_ files sh -c 'find /srv/office -type f | wc -l'); size=$(in_ files du -sh /srv/office | cut -f1)

    echo; echo "1. Someone deletes a folder"
    in_ files rm -rf /srv/office/HR
    check "the folder is gone" no share HR/budget.txt
    clock; in_ backup restore.sh files HR; took "Deleted folder" "\`restore.sh files HR\`" "Nothing"
    check "every file is back, byte for byte" same
    check "staff can open it on the share" share HR/budget.txt

    echo; echo "2. Ransomware encrypts the share, and the hourly backup runs before anyone notices"
    sleep 1; local attack; attack=$(now); sleep 1
    in_ files sh -c 'apk info -e openssl >/dev/null || apk add -q openssl; find /srv/office -type f | while read -r f; do
        openssl enc -aes-256-ctr -pbkdf2 -iter 1 -pass pass:ransom -in "$f" -out "$f.locked" && rm "$f"; done'
    in_ backup backup.sh
    check "the files are encrypted" no share HR/budget.txt
    local id; id=$(in_ backup sh -c 'restic snapshots --json | jq -r "min_by(.time).id"')
    in_ backup restic forget "$id" > /dev/null 2>&1 || true
    check "the attacker cannot delete backups from the vault" in_ backup restic cat snapshot "$id"
    check "the attacker cannot reach the offsite copy" no in_ backup ls /offsite
    clock; in_ backup restore.sh files --before "$attack"; took "Ransomware on the file share" "\`restore.sh files --before TIME\`" "Changes since the last clean backup"
    check "every file is back and no encrypted copies are left" same

    echo; echo "3. A bad command empties the database"
    sql "INSERT INTO equipment (tag, kind, bought_on) VALUES ('NEW-1', 'Laptop', now()), ('NEW-2', 'Laptop', now()), ('NEW-3', 'Dock', now())"
    sql "DROP TABLE equipment"
    check "the table is gone" no count "$total"
    clock; in_ backup restore.sh db; took "Database table dropped" "\`restore.sh db\`" "3 rows added after the last backup"
    check "all $total backed-up rows are back" count "$total"
    sql "INSERT INTO equipment (tag, kind, bought_on) VALUES ('AFTER-1', 'Laptop', now())"
    check "the database accepts new rows" count $((total + 1))
    sql "DELETE FROM equipment WHERE tag = 'AFTER-1'"

    echo; echo "4. The building burns down: share, database and vault are all lost"
    in_ backup backup.sh; in_ keeper keeper.sh
    clock
    dc rm -sfv files db backup vault > /dev/null 2>&1; dc stop keeper > /dev/null 2>&1; dc rm -f keeper > /dev/null 2>&1
    docker volume rm office_files office_db office_vault > /dev/null
    check "only the offsite copy is left" test "$(docker volume ls -q -f name=office_ | xargs)" = office_offsite
    dc up -d --wait > /dev/null 2>&1
    in_ keeper cp -a /offsite/office /vault/office
    in_ vault create_user office "$(sed -n 's/^VAULT_PASSWORD=//p' .env)" > /dev/null; dc restart vault > /dev/null 2>&1
    until in_ backup restic cat config > /dev/null 2>&1; do sleep 1; done
    in_ backup restore.sh files; in_ backup restore.sh db
    took "Everything lost except the offsite copy" "Rebuild, copy the vault back, restore both" "Changes since the last offsite copy"
    check "every file is back, byte for byte" same
    check "staff can open files on the share" share Finance/budget.txt
    check "all $total database rows are back" count "$total"
    check "new backups work again" in_ backup backup.sh

    echo; echo "5. The backups themselves go wrong"
    check "status passes after a fresh backup" in_ backup status.sh
    check "status fails when the newest backup is too old" no in_ -e MAX_AGE_HOURS=0 backup status.sh
    in_ keeper sh -c 'f=$(find /vault/office/data -type f -size +100k | head -1); cp -p "$f" /tmp/pack; echo "$f" > /tmp/name; chmod u+w "$f"
        printf XXXX | dd of="$f" bs=1 seek=5000 conv=notrunc 2>/dev/null'
    check "the nightly check finds a damaged backup file" no in_ keeper keeper.sh
    in_ keeper sh -c 'cat /tmp/pack > "$(cat /tmp/name)"'
    check "and passes once it is repaired" in_ keeper keeper.sh

    mkdir -p docs
    { echo "# Drill results"; echo
      echo "Last run: $(date -u +%Y-%m-%d), $files files ($size) and $total database rows. Written by \`./lab.sh drill\`."; echo
      echo "| What happened | Recovery | Time to recover | Data lost |"; echo "|---|---|---|---|"
      printf '%s\n' "${rows[@]}"; echo
      echo "The times cover the recovery commands only, not the time a person needs to notice and decide."; } > docs/drill-results.md
    echo; cat docs/drill-results.md; echo
    if ((failed)); then echo "$failed checks failed"; exit 1; fi
    echo "All checks passed"
}

case "${1:-}" in
    up) up ;;
    drill) drill ;;
    down) dc down -v --remove-orphans ;;
    *) sed -n '2,4s/^# //p' "$0"; exit 2 ;;
esac
