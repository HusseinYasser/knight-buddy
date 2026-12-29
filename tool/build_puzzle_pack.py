#!/usr/bin/env python3
"""Builds assets/puzzles/pack_v3.csv from the Lichess puzzle database.

The pack is a small, deterministic selection of the database
(https://database.lichess.org/#puzzles, CC0): the same input always gives the
same output, byte for byte.

Usage (run with -I so no stray module in the current directory is imported):

    curl -L https://database.lichess.org/lichess_db_puzzle.csv.zst -o full.zst
    zstd -d -c full.zst > full.csv        # about 1.2 GB; a cut-off stream is
                                          # fine, the reader skips the broken
                                          # last row
    python3 -I tool/build_puzzle_pack.py --input full.csv \
        --keep tool/pack_v2_ids.txt --output assets/puzzles/pack_v3.csv

What is kept, and why:

* Only puzzles people liked (Popularity >= 90, or >= 80 below rating 900) and played a lot
  (NbPlays >= 500), whose rating is settled (RatingDeviation <= 90).
* Ratings 500 to 2400. These are Lichess ratings, which run a few hundred
  points higher than chess.com ones.
* Short ones: at most 8 moves in the line (the opponent's first move and up to
  three of the player's own moves), no "veryLong" ones.
* Only the themes the app has a name and a one-line explanation for (see
  THEMES, and lib/puzzles/puzzle_theme.dart, which must list the same names).
  The opening names the database also carries are NOT copied.

Per theme the pack holds QUOTA puzzles per rating band. A puzzle has several
themes, so one chosen for "fork" also counts for "pin" if it has both; the
rarest themes are filled first so every theme reaches its quota.

Mates are kept apart: the database tags many puzzles for another theme
(a hanging piece, a fork...) that also end in checkmate, and at low ratings
those are mostly "find the mate". So the themes that are not about mates are
filled ONLY from puzzles carrying no mate tag at all (mate, mateInN, or any
...Mate pattern, whether or not the app names it), and the mate themes
(mateIn1/2/3, backRankMate, smotheredMate) are filled from the mate puzzles.

Puzzle ids in --keep (the ids of the previous pack) always stay in, so a
user's saved progress on those puzzles stays valid; an id never gets another
position or solution.

Columns: id, fen, moves, rating, themes. `fen` is the position BEFORE the
opponent's first move; `moves` are UCI, the first of them the opponent's, the
rest the solution (the player and the opponent alternate, ending on the
player). Themes are separated by spaces.
"""

import argparse
import csv
import re
import sys

# (name, easy, medium, hard) puzzles wanted per rating band.
# The app's bands (lib/puzzles/puzzle_theme.dart) are Easy: low, easy and upper;
# Medium: medium; Hard: hard and expert. They are split here so every part of a
# band gets its share.
BANDS = (
    ("low", 500, 800),
    ("easy", 801, 899),
    ("upper", 900, 1099),
    ("medium", 1100, 1599),
    ("hard", 1600, 1999),
    ("expert", 2000, 2400),
)
QUOTA = {"low": 40, "easy": 30, "upper": 40, "medium": 90, "hard": 60, "expert": 40}
# The themes that are not about mates are the ones that run short at low
# ratings once mate-tagged puzzles are left out, so their easy quota is larger.
QUOTA_NO_MATE = {**QUOTA, "low": 60}
MATE_THEMES = ("mateIn1", "mateIn2", "mateIn3", "backRankMate", "smotheredMate")

THEMES = (
    "hangingPiece",
    "fork",
    "pin",
    "skewer",
    "discoveredAttack",
    "deflection",
    "attraction",
    "sacrifice",
    "defensiveMove",
    "quietMove",
    "trappedPiece",
    "exposedKing",
    "capturingDefender",
    "promotion",
    "advantage",
    "mateIn1",
    "mateIn2",
    "mateIn3",
    "backRankMate",
    "smotheredMate",
    "opening",
    "endgame",
    "pawnEndgame",
    "rookEndgame",
)

# End in checkmate without any mate tag (test/puzzles/real_pack_test.dart finds
# them).
HIDDEN_MATES = {"ODRDG"}

MIN_POPULARITY = 90
# Below 900 the database is thin, so a little less liked is accepted there.
MIN_POPULARITY_LOW = 80
MIN_PLAYS = 500
MAX_DEVIATION = 90
MAX_MOVES = 8
UCI = re.compile(r"^[a-h][1-8][a-h][1-8][qrbn]?$")
FEN = re.compile(r"^[1-8pnbrqkPNBRQK/]+ [wb] (?:-|[KQkq]+) (?:-|[a-h][36]) \d+ \d+$")


def is_mate_theme(theme):
    """Any checkmate tag the database uses, named by the app or not."""
    return theme == "mate" or theme.startswith("mateIn") or theme.endswith("Mate")


def read(path):
    """Yields well-formed candidate puzzles from the database CSV."""
    wanted = set(THEMES)
    with open(path, newline="", encoding="utf-8") as handle:
        reader = csv.reader(handle)
        header = next(reader)
        col = {name: i for i, name in enumerate(header)}
        for row in reader:
            if len(row) < len(header) - 1:
                continue  # the cut-off last row
            try:
                rating = int(row[col["Rating"]])
                deviation = int(row[col["RatingDeviation"]])
                popularity = int(row[col["Popularity"]])
                plays = int(row[col["NbPlays"]])
            except ValueError:
                continue
            floor = MIN_POPULARITY_LOW if rating < 900 else MIN_POPULARITY
            if popularity < floor or plays < MIN_PLAYS:
                continue
            if deviation > MAX_DEVIATION or not 500 <= rating <= 2400:
                continue
            themes = row[col["Themes"]].split()
            if "veryLong" in themes:
                continue
            kept = [t for t in themes if t in wanted]
            if not kept:
                continue
            is_mate = any(is_mate_theme(t) for t in themes)
            if row[col["PuzzleId"]] in HIDDEN_MATES:
                continue
            fen = row[col["FEN"]]
            moves = row[col["Moves"]].split()
            # The line must end on the player's move, and stay short.
            if len(moves) < 2 or len(moves) % 2 or len(moves) > MAX_MOVES:
                continue
            if not FEN.match(fen) or not all(UCI.match(m) for m in moves):
                continue
            yield {
                "id": row[col["PuzzleId"]],
                "fen": fen,
                "moves": moves,
                "rating": rating,
                "themes": kept,
                "mate": is_mate,
                "pop": popularity,
                "plays": plays,
            }


def band_of(rating):
    for name, low, high in BANDS:
        if low <= rating <= high:
            return name
    return None


def choose(puzzles, keep):
    """Picks the pack: rarest themes first, kept ids first, best-liked next."""
    by_theme = {t: [] for t in THEMES}
    for p in puzzles:
        for t in p["themes"]:
            # A mate theme is filled from mate puzzles, every other theme only
            # from puzzles with no mate tag at all.
            if (t in MATE_THEMES) == p["mate"]:
                by_theme[t].append(p)
    for t in THEMES:
        # Earlier pack first, then most liked; ties broken by plays then id,
        # so it is stable.
        by_theme[t].sort(
            key=lambda p: (p["id"] not in keep, -p["pop"], -p["plays"], p["id"])
        )

    chosen = {}
    held = {t: {name: 0 for name, _, _ in BANDS} for t in THEMES}

    def take(p):
        chosen[p["id"]] = p
        band = band_of(p["rating"])
        for t in p["themes"]:
            if (t in MATE_THEMES) == p["mate"]:
                held[t][band] += 1

    for p in puzzles:
        if p["id"] in keep:
            take(p)
    for theme in sorted(THEMES, key=lambda t: (len(by_theme[t]), t)):
        quota = QUOTA if theme in MATE_THEMES else QUOTA_NO_MATE
        for band, _, _ in BANDS:
            for p in by_theme[theme]:
                if held[theme][band] >= quota[band]:
                    break
                if p["id"] in chosen or band_of(p["rating"]) != band:
                    continue
                take(p)
    return sorted(chosen.values(), key=lambda p: (p["rating"], p["id"])), held


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--input", required=True)
    parser.add_argument("--output", required=True)
    parser.add_argument("--keep", help="file of puzzle ids that must stay, one per line")
    args = parser.parse_args()

    keep = set()
    if args.keep:
        with open(args.keep, encoding="utf-8") as handle:
            keep = {line.strip() for line in handle if line.strip()}
    puzzles = list(read(args.input))
    pack, held = choose(puzzles, keep)
    with open(args.output, "w", encoding="utf-8", newline="\n") as out:
        out.write("id,fen,moves,rating,themes\n")
        for p in pack:
            out.write(
                f"{p['id']},{p['fen']},{' '.join(p['moves'])},{p['rating']},"
                f"{' '.join(p['themes'])}\n"
            )

    print(f"candidates: {len(puzzles)}", file=sys.stderr)
    print(f"pack: {len(pack)} puzzles", file=sys.stderr)
    print(f"kept from before: {sum(p['id'] in keep for p in pack)}", file=sys.stderr)
    for theme in THEMES:
        row = held[theme]
        total = sum(row.values())
        print(
            f"  {theme:18s}{total:5d}  "
            + "  ".join(f"{name}={row[name]}" for name, _, _ in BANDS),
            file=sys.stderr,
        )


if __name__ == "__main__":
    main()
