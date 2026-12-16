# Recovery runbook

Run the commands from the lab folder. `R` stands for `docker compose -p office exec backup restore.sh`.

## First, for every case

1. **Stop the damage.** Ransomware: disconnect the affected computer from the network before anything else.
2. **Write down the time** the problem started, in UTC. You need it to choose the right backup.
3. **See what is available:** `R list`

## A file or folder was deleted

```bash
R files Finance/budget.txt     # one file
R files HR                     # one folder
```

Other files are not touched. Ask the user to open the file before closing the ticket.

## Ransomware

**Do not restore the newest backup.** The hourly backup may already have saved the encrypted files.

1. Make sure the infected computer is off the network, or the files will be encrypted again.
2. Find when it started: the oldest file with the strange ending shows the time.
3. Restore the last backup from before that time:

```bash
R files --before 2026-12-15T14:00:00
```

This puts the whole share back as it was and removes the encrypted copies. Work saved after that backup is
lost, so tell people which hours are affected. Change the passwords the infected computer used.

## The database is damaged

```bash
R db                                  # newest backup
R db --before 2026-12-15T14:00:00     # if the bad data was already backed up
```

It replaces the whole database in one step: if anything fails, the current data stays as it was. Rows added
since the backup are lost.

## The server and the vault are both lost

1. Install Docker on a new machine, then bring this folder and the saved `.env` file.
2. Put the offsite copy in place as the `office_offsite` volume.
3. Follow part 4 of `drill` in [`lab.sh`](../lab.sh), which does this from start to finish.

## Afterwards

Take a fresh backup (`docker compose -p office exec backup backup.sh`), check `status.sh`, and write down
what happened, what was lost and how long it took.
