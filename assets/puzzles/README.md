# Puzzle pack

`pack_v3.csv` is a small selection of the **Lichess puzzle database**.

- **Source:** https://database.lichess.org/ (section "Puzzles",
  `lichess_db_puzzle.csv.zst`, last updated 2026-12-02 on the page).
- **Retrieved:** 2026-12-19 (the whole file, about 6.2 million rows).
- **Licence:** the database page states: *"Database exports are released under
  the Creative Commons CC0 license. Use them for research, commercial purpose,
  publication, anything you like. You can download, modify and redistribute
  them, without asking for permission."* (re-read on 2026-12-19). CC0 asks for
  no attribution; the app credits Lichess anyway (More, About).
- **What was selected:** 5,126 puzzles. Only well-liked puzzles (popularity 90
  or more, or 80 or more below rating 900, where the database is thin; 500 or
  more plays; settled rating), rated 503 to 2399, with at most four moves for
  the player, in 24 themes the app has plain names for.
- **Mates are kept apart.** The database tags many puzzles for another theme
  (a hanging piece, a fork...) that also end in checkmate, and at low ratings
  most of those are "find the mate". In v1, 41% of the hanging-piece puzzles
  were like that and only 3 of 44 in the 500-800 range were not. Since v2, every
  theme that is not about mates is filled only from puzzles with no mate tag at
  all (`mate`, `mateInN`, any `...Mate` pattern, named by the app or not), and
  the mate themes (mate in 1/2/3, back-rank mate, smothered mate) are filled
  from the mate puzzles. A test plays every puzzle without a mate tag and checks
  that none ends in checkmate.
- **Not copied:** opening names and tags, game links, and anything else the
  database carries beyond position, solution, rating and themes.
- **Size:** about 570 KB.
- **Ids:** puzzle ids are the Lichess ids. All 3,527 puzzles of the previous
  pack are still in this one, so saved progress on them stays valid.

## Puzzles per theme and rating range

The app's levels are Easy (500 to 1099), Medium (1100 to 1599) and Hard (1600 to
2400). A puzzle with several themes counts for each; the themes that are not
about mates have no puzzles with a mate tag.

| Theme | Total | Easy | Medium | Hard |
|---|---:|---:|---:|---:|
| hangingPiece | 436 | 163 | 170 | 103 |
| fork | 590 | 190 | 251 | 149 |
| pin | 458 | 146 | 193 | 119 |
| skewer | 427 | 175 | 151 | 101 |
| discoveredAttack | 413 | 138 | 160 | 115 |
| deflection | 450 | 144 | 186 | 120 |
| attraction | 480 | 119 | 237 | 124 |
| sacrifice | 745 | 173 | 316 | 256 |
| defensiveMove | 387 | 130 | 153 | 104 |
| quietMove | 380 | 132 | 145 | 103 |
| trappedPiece | 316 | 87 | 129 | 100 |
| exposedKing | 415 | 137 | 177 | 101 |
| capturingDefender | 329 | 95 | 134 | 100 |
| promotion | 450 | 168 | 176 | 106 |
| advantage | 1759 | 511 | 769 | 479 |
| mateIn1 | 357 | 148 | 109 | 100 |
| mateIn2 | 351 | 110 | 141 | 100 |
| mateIn3 | 372 | 110 | 150 | 112 |
| backRankMate | 370 | 126 | 144 | 100 |
| smotheredMate | 301 | 127 | 92 | 82 |
| opening | 508 | 180 | 201 | 127 |
| endgame | 3003 | 1162 | 1149 | 692 |
| pawnEndgame | 413 | 147 | 155 | 111 |
| rookEndgame | 444 | 171 | 164 | 109 |

Four themes are rare in the database at 500-800 even with the relaxed filter
(it holds only 17 trapped-piece, 21 capturing-the-defender, 34 attraction and
41 sacrifice puzzles there without a mate tag), so the pack takes all of them;
`test/puzzles/real_pack_test.dart` has lower floors for exactly those.

## Rebuilding

`tool/build_puzzle_pack.py` is deterministic: the same input gives the same pack
byte for byte (two runs were compared). `tool/pack_v2_ids.txt` lists the ids of
the previous pack, which are preferred so saved progress stays valid.

```
curl -L https://database.lichess.org/lichess_db_puzzle.csv.zst -o full.zst
zstd -d -c full.zst > full.csv
python3 -I tool/build_puzzle_pack.py --input full.csv \
    --keep tool/pack_v2_ids.txt --output assets/puzzles/pack_v3.csv
```

## Format

`id,fen,moves,rating,themes`. `fen` is the position *before* the opponent's
first move; `moves` are UCI, the first one the opponent's and the rest the
solution, alternating, ending on the player's move; `themes` are separated by
spaces. `test/puzzles/real_pack_test.dart` checks that every row of the bundled
file plays out legally.
