# How Knight Buddy works

A complete tour of the app. You do not need to know how to read code. Each
section says **what happens**, **the exact rules and numbers**, and **where it
lives** in the code, so you can always find the part you want to change. New to
the app? Start with the [README](../README.md). Unknown words are in the
[glossary](#21-glossary).

Contents

1. [The big picture](#1-the-big-picture)
2. [What happens when you open the app](#2-what-happens-when-you-open-the-app)
3. [Getting games](#3-getting-games)
4. [The chess engine](#4-the-chess-engine)
5. [Rating every move](#5-rating-every-move)
6. [The coach's explanations](#6-the-coachs-explanations)
7. [Accuracy](#7-accuracy)
8. [Mistake types and weak spots](#8-mistake-types-and-weak-spots)
9. [Your profile](#9-your-profile)
10. [Background analysis](#10-background-analysis)
11. [Rapid, Blitz and Bullet summaries](#11-rapid-blitz-and-bullet-summaries)
12. [Puzzles](#12-puzzles)
13. [Trying your own moves in a game](#13-trying-your-own-moves-in-a-game)
14. [Playing with the coach](#14-playing-with-the-coach)
15. [What is saved, and where](#15-what-is-saved-and-where)
16. [Screens and design](#16-screens-and-design)
17. [Tests](#17-tests)
18. [Building and installing](#18-building-and-installing)
19. [Known limits](#19-known-limits)
20. [Where to change things](#20-where-to-change-things)
21. [Glossary](#21-glossary)

---

## 1. The big picture

Knight Buddy is one app with no server. Everything is computed on the phone. The
only thing it talks to on the internet is chess.com: its public data service for
games and ratings, and its picture server for player pictures. There is no login,
no password, no tracking and no AI service. [PRIVACY.md](PRIVACY.md) lists every
request.

```
 chess.com (public games)        pasted game text
            \                       /
             v                     v
          a game: a list of moves and positions
                      |
                      v
        Stockfish scores every position (on the phone)
                      |
        +-------------+----------------+
        v             v                v
   move ratings    accuracy      mistake types
        |             |                |
        v             +-------+--------+
  coach's words               v
  on the game screen     your profile  --->  puzzles, weak spots, summaries
```

The most important idea: **almost everything is derived from one number**, the
engine's score of a position. Ratings, accuracy, mistakes, weak spots and your
own puzzles all come from comparing that score before and after a move.

**What it is built with**

| Part | What it does |
|---|---|
| Flutter and Dart | The toolkit and language the app is written in |
| Stockfish | The chess engine that judges positions |
| `dartchess` | The rules of chess: legal moves, checkmate, reading games |
| `chessground` | Draws the board and pieces and handles dragging |
| `shared_preferences` | Small saved data (your profile, progress, settings) |
| `path_provider` | Finds the phone's cache folder for saved analyses |
| `http` | Requests to chess.com |

**The folders in `lib/`**

| Folder | Contents |
|---|---|
| `engine/` | Starting Stockfish and talking to it |
| `analysis/` | Analyzing a whole game, rating moves, the saved-analysis cache, explore mode |
| `coach/` | Turning facts about a move into sentences |
| `learning/` | Mistake types, profile, accuracy, background analysis, summaries |
| `puzzles/` | Puzzles, your progress and level |
| `play/` | Playing against the coach |
| `services/` | The chess.com connection |
| `models/` | Plain descriptions of things: a game, a player, ratings |
| `data/` | What the app remembers between launches |
| `screens/` | Full screens |
| `widgets/` | Reusable pieces of screens |

Four files sit directly in `lib/`: `main.dart` starts the app, `app_shell.dart` holds
the four tabs, and `look.dart` and `theme.dart` decide what everything looks like.

---

## 2. What happens when you open the app

1. The app loads your chosen piece set and the opening book (`lib/main.dart`).
2. The splash screen plays for about 1.3 seconds.
3. Meanwhile the session loads: your connected chess.com name, your last game and
   last known rapid rating (`lib/data/app_session.dart`).
4. It opens **that account's** profile, puzzle progress and coach level.
5. If an account is connected, background analysis starts
   ([section 10](#10-background-analysis)).
6. The four tabs appear: Home, Games, Puzzles, More (`lib/app_shell.dart`). Each
   is built the first time you open it and then keeps its place.

---

## 3. Getting games

### From chess.com (`lib/services/chesscom_client.dart`)

chess.com offers public data that anyone may read. The app asks for a player's
list of monthly archives, then downloads the **newest two**. There is an archive only
for a month with games, so after a long break they can be from long ago.

- Variants (Chess960 and so on) and games without moves are skipped.
- Each request waits at most 20 seconds. No connection, an unknown player, or too
  many requests each give a plain message.
- The app identifies itself only as `KnightBuddy/1.0`.

Home also asks for your ratings and your profile picture. Opening a game from
chess.com asks for the picture and title of both players.

**Looking up and connecting are different.** Loading somebody's games only shows
them. **Connect** makes the app remember that username and build its profile and
puzzles. It is not a login: the app does not check that the account is yours.

### Pasted games (`lib/screens/import_screen.dart`)

You can paste any game as PGN, the standard text format for chess games. It is
analyzed the same way, but **never counts in your profile**.

Before a pasted game is read, `lib/models/pgn_moves.dart` checks every word among
the moves. Something that is not a move, such as the Spanish `Cf3`, is refused
with a message that names it, because skipping it would show another game.

### Inside the app

Both become a `ParsedGame` (`lib/models/parsed_game.dart`): the players and other
tags, plus a list of moves, each with the position it led to. One move by one
player is called a **ply**, so "move 3 for both sides" is plies 5 and 6.

---

## 4. The chess engine

### Talking to Stockfish

Stockfish is compiled into the app. The two exchange lines of text in a standard
language called UCI: the app sends a position and "search to depth 14", and the
engine answers with a score, the best move and the line it expects.

- **Score** is in centipawns: +100 means about one pawn better. A forced
  checkmate is given as "mate in N".
- **Depth** is how many plies ahead it looks. Game analysis uses **depth 14**.
- Scores are always stored **from White's side** and flipped when needed for
  Black (`lib/engine/score.dart`).
- Finished positions (checkmate, stalemate, not enough pieces) are scored by the
  rules, without asking the engine.

### Only one engine at a time (`lib/engine/engine_gate.dart`)

The phone version of Stockfish can only run once. Several parts of the app want
it, so they queue at a "gate". What you are doing goes first: if background
analysis is running and you open a game, it stops, hands over the engine and
later redoes the game it was on. Half-finished games are never counted.

### Analyzing a game (`lib/analysis/game_analysis_controller.dart`)

1. Look in the saved analyses. If the game is there, show it at once.
2. Otherwise start the engine and score every position in order. The screen fills
   in as results arrive.
3. For a move that might be Great or Brilliant, ask a second question: "how good
   is the best **other** move?"
4. Give the engine back, and save the result.

---

## 5. Rating every move

Code: `lib/analysis/move_review.dart` and `special_moves.dart`.

### From score to winning chances

A pawn matters a lot in an equal game and hardly at all when you are a queen up.
So scores are turned into **winning chances** with Lichess's public formula:

```
winning % = 50 + 50 x (2 / (1 + e^(-0.00368208 x centipawns)) - 1)
```

| Score | Winning chances |
|---:|---:|
| 0 | 50% |
| +1 pawn | 59% |
| +2 | 68% |
| +3 | 75% |
| +5 | 86% |
| +9 | 97% |

### The labels

A move is rated by the winning chances it **lost** compared with the best move.
The limits are the ones chess.com publishes:

| Label | Winning chances lost | From an equal position, about |
|---|---|---|
| Best | the engine's own move, a checkmate, or a forced mate that is just as fast | – |
| Excellent | up to 2% | up to 0.2 pawns |
| Good | up to 5% | up to 0.5 |
| Inaccuracy | 5% or more | 0.5 |
| Mistake | 10% or more | 1.1 |
| Blunder | 20% or more | 2.3 |

- **Opening move:** the move leads to a known opening position and loses no more
  than 4.5%. It gets no badge and is left out of the statistics. The book has
  7,983 positions and stores no opening names.
- **Miss:** you had a real chance and let it go. You were winning (80% or more), or
  your opponent had just made a mistake and your best move would have given at
  least 65%. Your move lost at least 10% and left you below 80%. If it left you
  below 40%, it is shown as the mistake or blunder it is.
- **Great:** the engine's first choice, and critical. Either every other move loses
  at least 10%, or it takes a chance your opponent just gave you and nothing else
  does. Taking back a piece is never Great.
- **Brilliant:** you give up a knight, bishop, rook or queen for real, you are still
  at least level (50%), the move loses at most 2%, and no other move was already
  winning.

chess.com describes Great and Brilliant only in general terms, so those two are
our own rules in the same spirit.

---

## 6. The coach's explanations

**No AI writes these.** They are sentences filled with facts the app has checked.

1. `coach/chess_facts.dart` and `move_purpose.dart` work out facts on the board:
   what was captured, what is attacked or unprotected, checks, castling,
   development, the center.
2. `coach/move_caption.dart` chooses what to say, most important first:
   - a checkmate within four moves, allowed or missed,
   - a piece the opponent can now win,
   - a free piece you could have taken,
   - what the opponent's best reply or the better move attacks, if the attacked
     piece has to move or is taken in the engine's line,
   - a king that can no longer castle.

   In an endgame it also says when a move pushes a passed pawn.
3. If nothing concrete is found, it only says how the game changed and which move was
   better. It does not invent a reason.

The reasons for a mistake come from one place, `coach/mistake_reason.dart` (see
[Puzzles](#12-puzzles)). The review, the practice game, the takeaway and the puzzles
all use it. It looks at the first seven half-moves of each engine line, because the end
of a line is guesswork.

The house rules: every claim must be true, bad moves are never praised, and no
opening names.

The coach's face follows the rating (`lib/widgets/coach_avatar.dart`): normal,
thinking, worried or celebrating.

---

## 7. Accuracy

Code: `lib/learning/accuracy.dart`. This is **Lichess's published method**, not
chess.com's, whose formula is private. The two numbers will not match.

1. Each of your moves scores from 0 to 100, depending on the winning chances lost:

   ```
   move score = 103.1668 x e^(-0.04354 x percent lost) - 3.1669
   ```

   | Lost | 0% | 2% | 5% | 10% | 20% | 40% |
   |---|---:|---:|---:|---:|---:|---:|
   | Score | 100 | 91 | 80 | 64 | 40 | 15 |

2. The game's accuracy is the middle of two averages: one that counts moves in
   tense moments more, and one (the harmonic mean) that punishes terrible moves
   harder.
3. Opening moves are left out. A game with no other moves of yours has no accuracy.

For this calculation, scores are capped at 10 pawns, and a forced mate counts as
10 pawns.

**Why a quiet move can score 100:** the engine's score already assumes you play the
best move. A move can only keep that or lose some of it.

---

## 8. Mistake types and weak spots

Code: `lib/learning/mistake_tag.dart`.

A **serious mistake** is a mistake, a blunder or a miss. Each one gets a type, but
only when the position proves it:

| Type | What proves it |
|---|---|
| Missed checkmates | You had a forced mate and no longer do |
| Allowed checkmate | Your opponent has a forced mate now and did not before |
| Lost the queen | The engine's reply wins your queen for much less |
| Hanging pieces | The engine's reply takes a piece for free, or with something cheaper |
| Missed free pieces | The best move took a piece for free, or with something cheaper |
| Missed forks | The best move safely attacked two valuable targets |
| Allowed forks | The engine's reply does that to you |
| Early king moves | A king move gave up castling, and the engine wanted something else |
| Early game, Endgames | None of the above, by phase of the game |
| Other slips | None of the above, in the middlegame |

- The checkmate types are used alone. Otherwise one mistake can have **two or more
  types**, so the types can add up to more than the number of mistakes.
- **Phases:** endgame means six or fewer knights, bishops, rooks and queens in
  total. Otherwise the first 10 moves are the opening and the rest the middlegame.
- Pins, skewers and discovered attacks are not detected, because they could not be
  proven reliably.

Your **weak spots** are simply your most common types, each with a habit that helps
where there is one. "Other slips" is left out
unless there is nothing else.

### The takeaway of one game (`lib/learning/game_takeaway.dart`)

When no mistake is left ahead in a review, the big button becomes **Game takeaway**.
It names one lesson: the kind of mistake that lost the most winning chances in that
game, how often it happened, and a habit that helps. Each mistake
counts for one lesson only: a checkmate within three moves, else the pieces it lost, else
the pieces it could have won, within two moves. What the move played won as well does not
count, and the same piece left hanging move after move counts once.

A lesson must have happened twice, or explain the most costly move. The move shown is the
most costly one the lesson is about. Without a lesson, the coach says that you gave back a
lead, or in which phase at least two thirds of three or more mistakes came, or else
only shows the most costly move. The card names the player it is for. Practice uses the same rules as every puzzle
from your mistakes, and only in the connected account's own chess.com games that the profile keeps.

---

## 9. Your profile

Code: `lib/learning/profile_store.dart`, `game_profile.dart`, `profile_stats.dart`.

### One record per game

When one of your games is analyzed, the app saves a small record: the game's
chess.com link, your color, date, time control, result, ratings, accuracy, how many
moves got each label, and the details of each flagged move.

**No totals are saved.** Every number on the screen is added up from the records
when it is shown, so totals cannot drift.

### What may count

1. The game was **downloaded from chess.com**. Pasted games and games against the
   coach never count.
2. The connected name is **one of the two players**.
3. The record names its **owner**, and a profile refuses anyone else's.

A game is stored under its chess.com link, so analyzing it again **replaces** the
record. It can never count twice.

### Separate accounts

Each account has its own saved profile. Switching hides one and shows the other;
nothing is deleted. **Reset profile** clears only the connected account.

### Limits

The newest **200** analyzed games, and results only (win, draw, loss) for the
newest **500**.

### Trend

Serious mistakes per game in the last 7 days against the games before. It needs at
least 3 games on each side, and a change of at least 10% to say better or worse.

### Old records

When the rating rules improve, records carry a version number, and old ones are
brought up to date by background analysis. Records from before owners were saved
stay only if the app can show they are yours.

---

## 10. Background analysis

Code: `lib/learning/profile_catch_up.dart`, started by
`lib/widgets/catch_up_scope.dart`.

It runs when the app opens or comes back to the front, when you connect an account,
and when you ask for it.

1. Download the two newest monthly archives.
2. Save every result for the win, draw and loss numbers.
3. Look at your **newest 30** games. Pick **5** that are not in the profile, or old
   records that need updating.
4. Analyze them one at a time and add each to the profile.

- To spare the battery it does 5 games, rests 10 minutes, and does 5 more if the app
  is still open. It stops at **15 a day**, and when nothing is left. The day's count
  is in `lib/learning/background_budget.dart`.
- It does nothing in battery saver mode, or below 20% battery when not charging.
- All of this is silent. The screen never mentions it, also when it fails.
- The **Analyze more games** button in your profile has none of these limits. Each tap
  does 30 games, newest first and then the older ones, until none are left.
- It pauses when the app is in the background and gives way when you need the engine.
- After it finishes, coming back within 5 minutes does not start it again.
- A game that fails is tried 4 times before the run gives up.
- Switching accounts ends the run.

---

## 11. Rapid, Blitz and Bullet summaries

Code: `lib/learning/summary_stats.dart`, `lib/screens/time_class_summary_screen.dart`.

Two different sets of games are used, and the screen says so:

| Section | Based on |
|---|---|
| Wins, draws, losses | Every game the app has seen, analyzed or not |
| Move quality, accuracy, weak spots | Analyzed games only |

You can choose the last 20 games, the last 30 days, or all. The accuracy graph
needs at least 3 games, and its smooth line averages each game with up to 4 before
it.

---

## 12. Puzzles

### From your own mistakes (`lib/puzzles/own_puzzle_builder.dart`)

A serious mistake becomes a puzzle when there is one clear thing to find:

- it cost at least 1.5 pawns (or involved a mate or a free piece), **and** at least
  15% winning chances,
- you were not already more than 8 pawns ahead or more than 2 pawns behind,
- the reason can be shown on the board: the better move wins something, or yours
  loses something, or lets the opponent checkmate, within about three moves.

The last rule leaves out moves that are only better for a deep reason. They stay in
the game review.

**The explanation** (`lib/coach/mistake_reason.dart`) follows the engine's two lines,
the one after your move and the one after the better move, until nobody can win
anything back, and counts the pieces: "After Nc5, Rxd5 wins your queen. Qc6 moves your
queen out of danger." If the winning move attacks two pieces at once, or the king and a
piece, it says so. "Avoids that" is only said when the engine's line after the better
move does not lose the same piece. If the engine's score disagrees with that count by more than 1.5
pawns, nothing is claimed. When the point of the better move only shows a few moves
later, you play them yourself or they are shown after you solve it (see below).

**Missed checkmates are an exception:** a missed checkmate in 1, 2 or 3 moves
becomes a puzzle even if you were still winning easily afterwards.

You are asked for the best move, and for more of the line, up to 3 moves of yours,
when it has a clear end: a forced mate, a win of more than a pawn (a rook for a knight
counts), or a new queen. The opponent's replies are played for you. Every move after
the first must take, check or promote. Otherwise you find only the first move, because
a quiet move in the middle is usually one of several good ones. What is not asked for
is shown afterwards: such a line, a win of one pawn, and simply taking back at the end.

If you play something else, the engine checks it, and accepts it when it is within
5% of the best move in that position. That solves the puzzle, on a later move too. A
move that misses by less than 12% gets a deeper look (depth 17) before it is refused.
A refused move that is no blunder and leaves you at least level is called a decent
move, but it still counts as a wrong try. After 10 seconds without an answer the coach
says so, and the try does not count against you.

Each move has its own two hints: first the piece, then where it goes.

### The puzzle library (`lib/puzzles/puzzle_library.dart`)

5,126 puzzles in 24 themes, chosen from Lichess's free database and stored in the
app. Only the intended move counts here, or any checkmate.
`assets/puzzles/README.md` records exactly how they were chosen.

**Recommended for you** maps your weak spots to themes, for example Hanging pieces to
the hanging-piece theme. The table is `tagThemes` in `lib/puzzles/puzzle_theme.dart`.

### Looking back at a puzzle (`lib/screens/puzzle_solver_screen.dart`)

The coach talks above the board, where your hand does not cover the message.

The arrows under the board step back and forward through the moves played so far,
without changing the puzzle. Once it is solved, or you have seen the solution, two
more buttons appear: **Analyze** opens the puzzle's moves on the game screen, so you
can try anything from any position, and **See game** opens the game a puzzle of your
own came from. **Analyze** saves nothing, and seeing a game again never counts it twice.

### Difficulty (`lib/puzzles/library_level.dart`)

The puzzles carry Lichess ratings, which run higher than chess.com ones. You can pick
a level: **Easy** (500 to 1099), **Medium** (1100 to 1599) or **Hard** (1600 to 2400).

**For me** follows you instead. It starts 300 above your chess.com rapid rating, or at
1000 if the app does not know your rating. **Three** clean solves in a row add 100.
**Two** puzzles in a row that were not clean take off 50. Always 500 to 2300.
"Clean" means no wrong move, no hint and no solution shown.

### When a puzzle comes back (`lib/puzzles/puzzle_progress_store.dart`)

| Clean solves in a row | Comes back after |
|---|---|
| Not clean | 4 hours |
| 1 | 1 day |
| 2 | 3 days |
| 3 | 7 days |
| 4 or more | 21 days |

(After a miss, the first clean solve brings it back after 1 day.) In a session,
puzzles that are due come first, with a new one after every two. **Train more** at the
end of a session starts the next one.

New ones from your games (`lib/puzzles/puzzle_queue.dart`) start with your most common
weak spot and your newest games, but a session is not ten times the same lesson:

- at most 4 of 10 new ones are about one weak spot, and it changes from puzzle to puzzle,
- one puzzle per game,
- of two mistakes within two moves of each other, only the costlier one.

When that leaves places empty, the rules are dropped, so a few puzzles still make a
full session.

---

## 13. Trying your own moves in a game

Code: `lib/analysis/explore_controller.dart`.

Play any piece while reviewing a game and you leave the real game to try an idea.
The engine takes a quick look (depth 8), then judges your move (depth 14), then looks
deeper (depth 18). With replies on, it answers with its best move.

There is one side line at a time, and nothing is saved. Great and Brilliant are not
given here.

---

## 14. Playing with the coach

Code: `lib/play/`, screens `play_setup_screen.dart` and `play_coach_screen.dart`.

### Strength (`coach_level.dart`)

Starts at your rapid rating, or 700, from 400 to 2000. A win adds 50, a loss takes
off 50, a draw changes nothing. A win after taking a move back does not raise it.
The number is **an estimate**, not a measured chess.com rating.

### How it chooses a move (`coach_move_picker.dart`)

Stockfish's own lowest strength is far above a beginner, and in our test games it
gave pieces away more often. So the coach does this instead:

1. Stockfish scores every legal move at a low depth (8, or 10 from level 1800).
2. Moves that lose under 10% and don't lose material are **sensible**. The coach
   picks one, preferring better and more natural moves.
3. Sometimes it **slips**: it overlooks a chance or drifts. The chance per move is
   about 80% at level 400, 52% at 700, 34% at 1000, 22% at 1300 and 1% at 2000. If
   there is nothing suitable to overlook, it plays a sensible move.
4. A slip never happens in the first moves, never right after another, never when it
   should take back, and never loses more than a pawn of material as far as that
   search can see.

It can still lose a piece to a tactic it did not see, as a person would.

### What it says (`coach_chat.dart`)

Your moves are judged at depth 14 with the same rules as a game review, and explained
with the same checked sentences, in the coach's voice. The arrows under the board
show earlier positions without changing the game.

---

## 15. What is saved, and where

Everything stays on the phone.

| What | Where | Backed up by Android |
|---|---|---|
| Connected account, last game, rapid rating, piece set | settings storage | yes |
| Profile, one per account (`mistake-profile:<name>`) | settings storage | yes |
| Puzzle progress, one per account (`puzzle-progress:<name>`) | settings storage | yes |
| Coach level, one per account (`coach-level:<name>`) | settings storage | yes |
| Whether the engine answers when you try a move | settings storage | yes |
| Saved engine analyses | cache folder, one small file per game | no |

**The analysis cache** (`lib/analysis/file_analysis_cache.dart`) keeps at most 300
games or 10 MB and drops the ones you have not opened for longest. It is shared by
all accounts, because it holds only what the engine said. Clearing it **never changes
your profile**; games just need analyzing again when opened.

`docs/android-backup.md` explains the backup.

---

## 16. Screens and design

| Screen | File |
|---|---|
| Home | `screens/home_screen.dart` |
| Games list and player lookup | `screens/chesscom_screen.dart` |
| Paste a game | `screens/import_screen.dart` |
| Game review | `screens/game_viewer.dart` |
| Puzzles tab, and its library part | `screens/puzzles_screen.dart`, `puzzle_library_section.dart` |
| Solving a puzzle | `screens/puzzle_solver_screen.dart` |
| Coach game setup and game | `screens/play_setup_screen.dart`, `play_coach_screen.dart` |
| Your profile | `screens/profile_screen.dart` |
| Rapid, Blitz, Bullet | `screens/time_class_summary_screen.dart` |
| More | `screens/more_screen.dart` |

A screen's file keeps its state and puts its parts together. The parts have a
folder of their own next to it: `home/`, `review/`, `solver/`, `play/`,
`puzzles/`, `library/`, `profile/`, `time_class/` and `more/`. What several
screens use is in `lib/widgets/`, such as the board (`play_board.dart`), the
arrows that step through moves (`step_arrows.dart`), the titled card
(`section_card.dart`) and the button styles (`button_styles.dart`).

The app has one look: a comic book, with cream paper, thick black outlines, hard
shadows and loud colors. There are no other themes to choose from.

- `lib/look.dart` has the colors, the outlines and shadows of cards and buttons, the
  board's colors and the title fonts.
- `lib/theme.dart` has the spacing and text sizes, and applies the look to every
  button and text.
- `lib/widgets/move_quality_style.dart` has the colors of the move ratings, and
  `move_badge.dart` draws the badges.
- `assets/coach/README.md` says where the fonts and the coach come from.

**Pieces.** You can choose from six piece sets, in More or in the Options of a game.
**Cburnett**, the set Lichess uses by default, is the default here too. The others are
Merida, Celtic, Fantasy, RhosGFX and mpchess. All six are free to use. The list, with
their licenses, is in `lib/widgets/piece_style.dart`.

---

## 17. Tests

There are about 1,000 automatic tests in `test/`, in folders matching `lib/`. They play
through games, tap through screens and check numbers. Most use a scripted stand-in
engine, so they are quick and always give the same answer. That also means they
cannot prove how the real engine behaves on a phone.

```
flutter analyze    # looks for mistakes in the code without running it
flutter test       # runs all the tests
```

**Random testing** (`test/audit/random_test.dart`) uses the whole app the way an
impatient child would: it taps, types, plays moves, goes back and turns the phone, at
random. Any error or broken layout fails the test and shows the steps that led to it.
A normal run does four short rounds. This does many more, and longer ones:

```
RANDOM_SEEDS=10-40 RANDOM_STEPS=400 flutter test test/audit/random_test.dart
```

**Checks on GitHub** (`.github/workflows/`). Every proposed change is checked
automatically: the formatting, `flutter analyze`, all the tests, and whether the
Android app still builds. Once a week, and whenever the iPhone files change, GitHub also
builds the iPhone app. That only proves that it builds, not that it works.

**Screenshots.** The pictures in the README are made by a test too, with made-up
players: see [BUILDING.md](BUILDING.md#6-take-the-screenshots-again).

---

## 18. Building and installing

```
flutter build apk --release --split-per-abi
adb install -r build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```

`--split-per-abi` makes one file per processor type, so a phone does not carry the
engine three times. **arm64-v8a** is for nearly all phones of recent years,
**armeabi-v7a** for old ones, **x86_64** for emulators. Stay with these files once you
use them: Android refuses to go back to the single big file without uninstalling,
because the split files get a higher version number.

The board library ships about 40 piece sets. The build keeps only the ones the app
offers (`bundledPieceSets` in `android/app/build.gradle.kts`).

`-r` updates the app and keeps your data. The setup steps are in
[BUILDING.md](BUILDING.md).

`packages/stockfish` is a copy of the published Stockfish package with only its build
files changed: the original no longer builds for Android, and the neural networks it
downloads while building are now checked.

`tool/` holds the scripts that made the opening book, the puzzle pack and the logo (the
knight is our own drawing, made by `tool/brand/knight.py`).

---

## 19. Known limits

- **Depth 14 is good, not perfect.** A stronger engine will sometimes disagree.
- **No adjustment for your rating.** chess.com makes one, so the same move can be
  labeled differently there.
- **Two months.** Only the last two months in which you played are downloaded.
- **Mistake types are cautious.** Some mistakes stay "Other slips" because no pattern
  could be proven.
- **Coach games are not saved.** Leaving one loses it.
- **iPhone is untested.** GitHub builds it every week, but nobody has run it on an
  iPhone, and it is not available to install.
- **The release is signed with a debug key.** That needs fixing before publishing.
- **The app is about 137 MB**, of which 109 MB is Stockfish's neural network.
- **Not every piece set can be added.** Many sets in the board library are for
  non-commercial use only, which does not fit an open-source app. The six offered are
  free to use (listed with their licenses in `lib/widgets/piece_style.dart`).
- **Accuracy is an estimate.** It follows Lichess's method and will differ from the
  number on chess.com.

---

## 20. Where to change things

| I want to change... | Go to |
|---|---|
| The limits for inaccuracy, mistake, blunder | `ReviewThresholds` in `analysis/move_review.dart` |
| The rules for Great and Brilliant | `SpecialThresholds` in `analysis/special_moves.dart` |
| How deep games are analyzed | `depth` in `analysis/game_analysis_controller.dart` and `learning/profile_catch_up.dart` |
| What the coach says about a move | `coach/move_caption.dart`, `coach/move_purpose.dart` |
| What the coach says in a game | `play/coach_chat.dart` |
| How strong the coach is | `CoachStyle` in `play/coach_move_picker.dart` |
| How many games are analyzed at once | `catchUpMaxGames` in `main.dart` |
| How many months are downloaded | `fetchRecentGames` in `services/chesscom_client.dart` |
| Which mistakes become puzzles | `PuzzleRules` in `puzzles/own_puzzle_builder.dart` |
| When puzzles come back | `intervalDays` in `puzzles/puzzle_progress_store.dart` |
| Colors, outlines and the board | `look.dart` |
| Spacing and text sizes | `theme.dart` |
| The piece sets on offer | `widgets/piece_style.dart`, and `bundledPieceSets` in `android/app/build.gradle.kts` |
| The app's name on the phone | `android/app/src/main/AndroidManifest.xml`, and `ios/Runner/Info.plist` for iPhone |

After changing a rating rule, raise `currentSchema` in `learning/game_profile.dart`,
so saved records are rated again.

---

## 21. Glossary

| Word | Meaning |
|---|---|
| **Ply** | One move by one player |
| **Centipawn** | A hundredth of a pawn, the engine's unit |
| **Depth** | How many plies ahead the engine looks |
| **PGN** | The standard text format for a whole game |
| **FEN** | One line of text describing one position |
| **SAN** | Moves as people write them: Nf3, exd5, O-O |
| **UCI** | Moves as the engine writes them (g1f3), and the language it speaks |
| **Winning chances** | The score turned into a percentage |
| **Cache** | Saved results that can be thrown away and made again |
| **Widget** | A piece of a Flutter screen |
| **APK** | The file that installs an Android app |
| **Pull request (PR)** | A proposed change, reviewed before it joins the main code |
