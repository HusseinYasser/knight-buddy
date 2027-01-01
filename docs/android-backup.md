# What is backed up

Knight Buddy keeps everything on the phone. So that a new phone, or a reinstall,
does not start from zero, Android's Auto Backup (Google backup) carries one
file:

| Backed up | Where it lives |
|---|---|
| The connected chess.com username | shared preferences |
| Each account's mistake profile (`mistake-profile:<username>`) | shared preferences |
| Each account's puzzle progress and level (`puzzle-progress:<username>`) | shared preferences |
| Each account's coach level (`coach-level:<username>`) | shared preferences |
| The last game opened, the last rapid rating, the piece set, the engine replies switch | shared preferences |

Not backed up, on purpose: caches, image files and the engine's files. They are
rebuilt by the app, and leaving them out keeps the backup small. Its size
depends on how much you use the app: a profile keeps up to 200 games, with the moves
of those that had a mistake to learn from, and each account has its own.
Android skips an app's backup entirely above 25 MB, which the data folder could
reach without these rules.

The rules are in `android/app/src/main/res/xml/backup_rules.xml` (Android 11 and
older) and `data_extraction_rules.xml` (Android 12 and newer), and are switched
on in `AndroidManifest.xml`.

Good to know:

* Backup happens when the phone is idle, charging and on Wi-Fi, about once a
  day, and only if Google backup is switched on for the phone. It is
  best effort, not instant.
* After a restore the app finds the saved account and, on opening, catches up
  on any games played since (see the profile catch-up).
* A restored profile can also be rebuilt at any time: More, Your profile,
  "Analyze more games".
* On iPhone, an app's preferences are part of the normal iCloud / iTunes
  backup, with no setting needed. Not tested (it needs a Mac).

## The analysis cache is not backed up

The per-game analysis cache (`analysis-v1/` in the app's cache folder, see
`lib/analysis/file_analysis_cache.dart`) is deliberately not part of the
backup: the rules above include only the shared preferences file, and the
cache folder is outside it. It can always be rebuilt by analyzing the game
again, so a restored phone just starts with an empty cache.
