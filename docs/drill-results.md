# Drill results

Last run: 2026-12-16, 404 files (146.5M) and 50000 database rows. Written by `./lab.sh drill`.

| What happened | Recovery | Time to recover | Data lost |
|---|---|---|---|
| Deleted folder | `restore.sh files HR` | 8.3 s | Nothing |
| Ransomware on the file share | `restore.sh files --before TIME` | 13.0 s | Changes since the last clean backup |
| Database table dropped | `restore.sh db` | 3.8 s | 3 rows added after the last backup |
| Everything lost except the offsite copy | Rebuild, copy the vault back, restore both | 91.8 s | Changes since the last offsite copy |

The times cover the recovery commands only, not the time a person needs to notice and decide.
