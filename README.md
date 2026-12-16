# Backup and Recovery Lab

A small office with a file share and a database, its backups, and a script that breaks things on purpose
to prove they can be recovered. One command deletes a folder, encrypts the share like ransomware, drops a
database table and destroys everything except the offsite copy, then restores each one, checks every byte and times it.

## Results

| What happened | Recovery | Time to recover | Data lost |
|---|---|---|---|
| Deleted folder | `restore.sh files HR` | 8.3 s | Nothing |
| Ransomware on the file share | `restore.sh files --before TIME` | 13.0 s | Changes since the last clean backup |
| Database table dropped | `restore.sh db` | 3.8 s | 3 rows added after the last backup |
| Everything lost except the offsite copy | Rebuild, copy the vault back, restore both | 91.8 s | Changes since the last offsite copy |

Measured on 2026-12-16 from a clean start: 404 files (146.5 MB) and 50,000 database rows, on a small virtual
machine (1 CPU, 1.5 GB of memory). All 19 checks pass. The times cover the recovery commands, not the time a
person needs to notice and decide. The latest run is in [`docs/drill-results.md`](docs/drill-results.md).

The same run also proves that:
- an attacker in the office cannot delete backups from the vault and cannot reach the offsite copy;
- a damaged backup file is found by the nightly check, and a missed backup by the status check.

## Run it

You need Docker with Compose, and Bash.

```bash
./lab.sh up       # start the office and its hourly backups
./lab.sh drill    # break it, recover it, time it
./lab.sh down     # remove everything, backups included
```

Passwords are generated on first start and kept in `.env`, which is not in this repository.

## How the backups work

```
 OFFICE                      BACKUP SERVER              OFFSITE
 file share  ─┐   hourly     vault           nightly    second copy
 database    ─┴──────────►   append-only  ──────────►   the office has no route to it
```

| Part | What it does |
|---|---|
| [`backup.sh`](backup/backup.sh) | Every hour: dumps the database, checks that the dump is readable, and sends it with the files to the vault. Encrypted with [restic](https://restic.net) before it leaves the office. |
| Vault | Accepts new backups and refuses to delete or change old ones, so a hacked office computer cannot destroy them. |
| [`keeper.sh`](backup/keeper.sh) | Every night: reads back every byte in the vault, copies it offsite, checks that copy too, then removes old backups (hourly for 2 days, daily for 14 days, weekly for 8 weeks). |
| [`restore.sh`](backup/restore.sh) | Restores one file, the whole share or the database, from the newest backup or from before a given time. |
| [`status.sh`](backup/status.sh) | Fails if the newest backup is too old. |

Three copies (live, vault, offsite), in three separate places, one of them out of reach: the 3-2-1 rule,
except that here all three sit on one physical disk because it is a lab.

## Recovery targets

- **How much work can be lost (RPO):** one hour for a deleted file, a bad command or ransomware; one day if
  the vault is destroyed too.
- **How long recovery takes (RTO):** see the results above. They grow with the amount of data.

## When something goes wrong

[`docs/runbook.md`](docs/runbook.md) has the steps for each case, starting with the one that is easy to get
wrong: after ransomware, the newest backup may hold the encrypted files.

## Limits

- The encryption password is in `.env`. Without it no backup can be read, so a real company keeps a copy
  somewhere else, such as a password manager.
- Traffic between the containers is not encrypted (the backups inside it are). Across real machines, put
  the vault behind HTTPS.
- `status.sh` reports a problem but does not send an alert; connect it to the monitoring you use.

## Author

**Pukar Puri**: [GitHub](https://github.com/PukarPuri17) · [LinkedIn](https://www.linkedin.com/in/pukar-puri-pp2003) · [Portfolio](https://pukarpuri17.github.io)
