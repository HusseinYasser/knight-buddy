# Puzzle pack

`pack_v2.csv` is a small selection of the **Lichess puzzle database**.

- **Source:** https://database.lichess.org/ (section "Puzzles",
  `lichess_db_puzzle.csv.zst`, last updated 2026-12-02 on the page).
- **Retrieved:** 2026-12-19 (the whole file, about 6.2 million rows).
- **Licence:** the database page states: *"Database exports are released under
  the Creative Commons CC0 license. Use them for research, commercial purpose,
  publication, anything you like. You can download, modify and redistribute
  them, without asking for permission."* (re-read on 2026-12-19). CC0 asks for
  no attribution; the app credits Lichess anyway (More, About).
- **What was selected:** 3,527 puzzles. Only well-liked puzzles (popularity 90
  or more, or 80 or more below rating 900, where the database is thin; 500 or
  more plays; settled rating), rated 500 to 2000, with at most four moves for
  the player, in 24 themes the app has plain names for.
- **Mates are kept apart.** The database tags many puzzles for another theme
  (a hanging piece, a fork...) that also end in checkmate, and at low ratings
  most of those are "find the mate". In v1, 41% of the hanging-piece puzzles
  were like that and only 3 of 44 in the 500-800 range were not. In v2 every
  theme that is not about mates is filled only from puzzles with no mate tag at
  all (`mate`, `mateInN`, any `...Mate` pattern, named by the app or not), and
  the mate themes (mate in 1/2/3, back-rank mate, smothered mate) are filled
  from the mate puzzles. A test plays every puzzle without a mate tag and checks
  that none ends in checkmate.
- **Not copied:** opening names and tags, game links, and anything else the
  database carries beyond position, solution, rating and themes.
- **Size:** about 400 KB (about 150 KB compressed in the APK).
- **Ids:** puzzle ids are the Lichess ids. 2,591 of the 3,022 puzzles of the
  first pack (`pack_v1`) are still in v2, with the same position and solution,
  so saved progress on them stays valid. The v1 puzzles that were mate-tagged
  puzzles of a non-mate theme, or that were not chosen again, are gone; their
  progress is simply ignored.

## Puzzles per theme and rating range

Per theme, with "low" = 500-800, "easy" = 801-899 (the app's Easy band is both),
"medium" = 900-1299, "hard" = 1300-2000. A puzzle with several themes counts
for each; for the themes that are not about mates only puzzles with no mate tag
are counted.

| Theme | Total | low | easy | medium | hard |
|---|---:|---:|---:|---:|---:|
| hangingPiece | 267 | 67 | 30 | 90 | 80 |
| fork | 358 | 60 | 43 | 148 | 107 |
| pin | 260 | 60 | 30 | 90 | 80 |
| skewer | 302 | 82 | 41 | 98 | 81 |
| discoveredAttack | 260 | 60 | 30 | 90 | 80 |
| deflection | 269 | 60 | 31 | 96 | 82 |
| attraction | 271 | 34 | 32 | 106 | 99 |
| sacrifice | 241 | 41 | 30 | 90 | 80 |
| defensiveMove | 264 | 60 | 30 | 93 | 81 |
| quietMove | 263 | 60 | 32 | 91 | 80 |
| trappedPiece | 217 | 17 | 30 | 90 | 80 |
| exposedKing | 254 | 43 | 30 | 94 | 87 |
| capturingDefender | 230 | 21 | 34 | 94 | 81 |
| promotion | 282 | 72 | 36 | 92 | 82 |
| advantage | 1181 | 188 | 119 | 444 | 430 |
| mateIn1 | 257 | 54 | 33 | 90 | 80 |
| mateIn2 | 240 | 40 | 30 | 90 | 80 |
| mateIn3 | 249 | 40 | 30 | 90 | 89 |
| backRankMate | 256 | 56 | 30 | 90 | 80 |
| smotheredMate | 240 | 40 | 30 | 90 | 80 |
| opening | 260 | 60 | 30 | 90 | 80 |
| endgame | 1843 | 451 | 252 | 629 | 511 |
| pawnEndgame | 285 | 69 | 36 | 96 | 84 |
| rookEndgame | 283 | 71 | 36 | 95 | 81 |

Four themes are rare in the database at 500-800 even with the relaxed filter
(it holds only 17 trapped-piece, 21 capturing-the-defender, 34 attraction and
41 sacrifice puzzles there without a mate tag), so the pack takes all of them;
`test/puzzles/real_pack_test.dart` has lower floors for exactly those.

## Rebuilding

`tool/build_puzzle_pack.py` is deterministic: the same input gives the same pack
byte for byte (two runs were compared). `tool/pack_v1_ids.txt` lists the ids of
the previous pack, which are preferred so saved progress stays valid.

```
curl -L https://database.lichess.org/lichess_db_puzzle.csv.zst -o full.zst
zstd -d -c full.zst > full.csv
python3 -I tool/build_puzzle_pack.py --input full.csv \
    --keep tool/pack_v1_ids.txt --output assets/puzzles/pack_v2.csv
```

## Format

`id,fen,moves,rating,themes`. `fen` is the position *before* the opponent's
first move; `moves` are UCI, the first one the opponent's and the rest the
solution, alternating, ending on the player's move; `themes` are separated by
spaces. `test/puzzles/real_pack_test.dart` checks that every row of the bundled
file plays out legally.
