# Opening book (positions only)

`book_v1.txt` lists the positions of standard opening play, one hashed key per
line (7,983 positions, sorted). The app uses it to recognise "opening moves":
a move that leads into one of these positions (and is not a real error by the
engine's measure) is labelled "Opening move" and is left out of the good-move
counts and the accuracy average. **No opening names or ECO codes are stored or
shown**: only positions.

## Source and licence

* Source: the Lichess openings dataset, <https://github.com/lichess-org/chess-openings>
  (`a.tsv` .. `e.tsv`, 3,865 lines), retrieved 2026-12-19.
* Licence, quoted from the dataset's README ("Copyright"): "As a collection of
  facts, this data set is in the public domain. Considerable effort was spent
  curating and cleaning the data. Insofar as that qualifies for copyright, the
  work is released under the CC0 Public Domain Dedication."
  (<https://creativecommons.org/publicdomain/zero/1.0/>)

## How it is built

```
for f in a b c d e; do curl -sLO \
  https://raw.githubusercontent.com/lichess-org/chess-openings/master/$f.tsv; done
dart run tool/build_opening_book.dart <dir with the five .tsv> assets/openings/book_v1.txt
```

Every line is played from the start position and every position reached is
kept. The key is the FEN without its move counters (placement, side to move,
castling, en passant), hashed to 64 bits (`lib/analysis/opening_book_key.dart`).
The output is sorted, so two builds give identical bytes.
