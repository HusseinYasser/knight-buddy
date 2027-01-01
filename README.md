# Knight Buddy

**A free, friendly coach that turns your chess.com games into simple lessons and
puzzles, right on your phone.**

It finds the mistakes you keep making, explains them in plain words, and brings
them back as puzzles until they stick.

<table>
  <tr>
    <td><img src="docs/screenshots/home.png" width="200" alt="Home: buttons to analyze a game, play the coach or solve a puzzle, with the player's ratings below"></td>
    <td><img src="docs/screenshots/review.png" width="200" alt="Game review: a bishop move marked as a blunder, and the coach explaining that it lets the opponent take a bishop"></td>
    <td><img src="docs/screenshots/try-a-move.png" width="200" alt="Trying a different move in a finished game: the app says it was the best move"></td>
    <td><img src="docs/screenshots/coach-game.png" width="200" alt="A game against the coach, who explains why an early queen move was a mistake"></td>
  </tr>
  <tr>
    <td align="center"><b>Home</b></td>
    <td align="center"><b>See what went wrong</b></td>
    <td align="center"><b>Try a better move</b></td>
    <td align="center"><b>Play the coach</b></td>
  </tr>
  <tr>
    <td><img src="docs/screenshots/puzzle.png" width="200" alt="A solved puzzle made from a mistake in the player's own game"></td>
    <td><img src="docs/screenshots/themes.png" width="200" alt="Puzzle themes such as hanging pieces and forks, with suggestions based on the player's weak spots"></td>
    <td><img src="docs/screenshots/rapid-summary.png" width="200" alt="Summary of rapid games: how good the moves were, and a graph of accuracy over time"></td>
    <td><img src="docs/screenshots/profile.png" width="200" alt="Profile: the player's most common kinds of mistakes, with hanging pieces first"></td>
  </tr>
  <tr>
    <td align="center"><b>Fix your own mistakes</b></td>
    <td align="center"><b>Practice by theme</b></td>
    <td align="center"><b>Follow your progress</b></td>
    <td align="center"><b>Know your weak spots</b></td>
  </tr>
</table>

<sub>The player and the games in these pictures are made up.</sub>

## What you can do

| You want to... | Go to |
|---|---|
| [See your ratings and games](#connect-your-chesscom-account) | **Home**, **Connect chess.com** |
| [Find out what went wrong in a game](#review-a-game) | **Home** or **Games**, tap a game |
| [Try a different move](#try-your-own-moves) | Any open game, move a piece |
| [Look at a game from somewhere else](#look-at-any-other-game) | **Games**, **Paste a game** |
| [Practice your own mistakes](#practice-your-own-mistakes) | **Home**, **Practice your mistakes** |
| [Practice a theme, such as forks](#practice-by-theme) | **Puzzles**, **Browse by theme** |
| [Play a game against the coach](#play-against-the-coach) | **Home**, **Fight the coach** |
| [See which mistakes keep coming back](#know-your-weak-spots) | **More**, **Your profile** |
| [See if you are getting better](#follow-your-progress) | **Home**, tap **Rapid**, **Blitz** or **Bullet** |

There is no sign-up, there are no ads, and nothing tracks you.

**Where it runs:** Android only for now. The code also builds for iPhone, but
that version has never been tried on a real phone and is not available.

## Install it

You need Android 7.0 or newer and a 64-bit phone, which nearly all phones of
recent years are.

1. On your phone, open the [Releases page](../../releases) and tap the newest
   version.
2. Under **Assets**, download the file with **arm64-v8a** in its name. It is
   about 137 MB, so use Wi-Fi. Most of that is Stockfish.
3. Open the file. The first time, Android says your browser may not install
   apps. Tap **Settings**, allow it, and go back.
4. Android may also warn that it does not know the app or its developer. That is
   normal for apps from outside the Play Store. Only go on if you got the file
   from this project's Releases page.
5. Tap **Install**. Afterwards you can turn the browser's permission off again.

**To update**, download the newer file and open it the same way. Do not
uninstall the old version first: installing over it keeps your data. The app
does not look for updates by itself. On GitHub, **Watch**, **Custom**, **Releases**
sends you an email when there is a new version.

**To check that a file is really ours**, run `apksigner verify --print-certs` on it.
The SHA-256 digest must be the one in
[docs/release-certificate.txt](docs/release-certificate.txt).

## How to use it

The bar at the bottom has four tabs: **Home**, **Games**, **Puzzles** and
**More**.

### Connect your chess.com account

1. On **Home**, type your chess.com username and tap **Connect**. The app never
   asks for your password.
2. Your Rapid, Blitz and Bullet ratings and your recent games appear on Home.
   The **Games** tab has the games of the last two months in which you played.

While the app is open, it looks through your newest games in the background: a
few at a time and at most 15 a day, to spare your battery. That fills your
profile and your puzzles.

You can also look up another player in **Games**. That is only for looking. It
does not change your account or your profile.

### Review a game

1. Tap a game on **Home** or in **Games**. The first time, the phone needs a
   little while to analyze it. After that it opens right away.
2. Tap **Next mistake** to jump to the moves that matter, or use **Back** and
   **Forward** to go through all of them.
3. Read what the coach says about the move. Tap her message if there is more to
   read.
4. After the last mistake, tap **Game takeaway**: one lesson from the game, a
   move that shows it, and, in your own chess.com games, puzzles from
   that game.

The board shows an arrow for the best move, and the bar shows who is ahead.
Every move gets one of these ratings:

| Rating | What it means |
|---|---|
| **Brilliant** | A sacrifice that works |
| **Great** | A move that decided something, such as the only good one |
| **Best** | The engine's own choice |
| **Excellent**, **Good** | Nothing much was lost |
| **Inaccuracy** | A small slip: 5% or more of your winning chances |
| **Mistake** | 10% or more |
| **Blunder** | 20% or more |
| **Miss** | Your opponent went wrong and you did not use it |

Tap **Options** to jump between misses, great moves or good moves instead of
mistakes, to look at one side only, or to change the pieces.

### Try your own moves

1. In any open game, just move a piece.
2. The app rates your move and answers it with the engine's best reply. Keep
   playing to see where it leads.
3. Tap **Play best** to see the engine's move, or **Replies on** to switch the
   answers off and move both sides yourself.
4. **To game** brings you back to where you were. The game itself never changes.

### Look at any other game

You do not need a chess.com account for this.

1. Open **Games** and tap **Paste a game**. (With no account connected, **Home**,
   **Analyze a game!** leads there too.)
2. Paste the game as text (called PGN, which most chess sites and apps can copy
   or export), or tap **Sample game**.
3. Tap **Analyze**.

Pasted games do not count in your profile.

### Practice your own mistakes

Serious mistakes and missed checkmates from your games become puzzles by
themselves.

1. On **Home**, tap **Practice your mistakes**. You can also open **Puzzles** and
   tap **Train now**.
2. Find the better move and play it on the board. When it wins a piece or
   more a few moves later, you play up to three moves, and the line above the
   board says how many. Stuck? Tap **Hint**, or **Show solution**.
3. Afterwards, use the arrows under the board to go through the moves again, or
   tap **Analyze** to try other ideas.

A puzzle you solve comes back after a day, then after longer and longer breaks.
One you miss comes back sooner.

### Practice by theme

There are more than 5,000 other puzzles, from Lichess, in 24 themes such as
forks, pins, checkmates and endgames.

1. In **Puzzles**, start with **Recommended for you**, which follows your weak
   spots, or pick one under **Browse by theme**.
2. Choose **For me**, **Easy**, **Medium** or **Hard**. **For me** gets harder or
   easier as you go.
3. You get 10 puzzles at a time, and can carry on for as long as you like.

### Play against the coach

1. On **Home**, tap **Fight the coach**.
2. Pick your color and the coach's level, from about 400 to 2000. The level is
   an estimate. It goes up when you win and down when you lose.
3. Tap **Start game**. The coach comments on your moves and says why they were
   good or bad.
4. Made a mistake? Tap **Take back**. The arrows under the board show earlier
   moves.
5. At the end, tap **Review game** or **Play again**.

There is no clock. A game you leave is not saved, and these games do not count
in your profile.

### Know your weak spots

Open **More**, then **Your profile**. It shows:

- **Top weak spots:** the kinds of mistakes you make most, such as leaving pieces
  unprotected. Tap **Practice this** for puzzles on one of them.
- **By phase of the game:** whether they happen early, in the middle or at the
  end.
- **Recent trend:** whether you make fewer big mistakes than before.

Tap **Analyze more games** to add up to 30 games at once. The profile keeps your
newest 200 games. Each chess.com account you connect has its own profile.

### Follow your progress

On **Home**, tap **Rapid**, **Blitz** or **Bullet** to see:

- **Results:** wins, draws and losses, also as White and as Black.
- **Move quality:** how many good moves, mistakes and blunders you play.
- **Accuracy:** a score from 0 to 100, and a graph of how it changes. This is the
  app's own estimate, so it will differ from the number on chess.com.

You can look at your last 20 games, the last 30 days, or all of them. Move
quality and accuracy only count games the app has analyzed.

### Change the look, account or storage

In **More** you can pick one of six piece sets, change or disconnect your
chess.com account, and clear saved analysis under **Storage**.

### Good to know

- Finding your games needs the internet. Puzzles, the coach and analyzing work
  without it.
- The coach follows fixed rules and only says what the app has checked on the
  board. The engine on a phone does not look as deep as one on a big computer, so
  now and then it can be wrong.

## Privacy

Your profile, puzzles and settings stay on your phone, apart from Android's own
backup if you use it. The app only goes online to get games, ratings and player
pictures from chess.com. The details are in
[docs/PRIVACY.md](docs/PRIVACY.md).

## Build it yourself

You need [Flutter](https://docs.flutter.dev/get-started/install). Then:

```bash
flutter pub get
flutter run
```

[docs/BUILDING.md](docs/BUILDING.md) has the full steps for an Android phone and
for Linux, and help when something goes wrong.
[docs/HOW_IT_WORKS.md](docs/HOW_IT_WORKS.md) explains the whole app without code.

## Report a bug or help out

- **Found a bug or have an idea?** [Open an issue](../../issues). Say what you
  did, what you expected and what happened, with your phone model and Android
  version. For a wrong explanation, paste the game and the move number. Issues
  are public, so leave out names you do not want to share.
- **Want to change the code?** For anything big, open an issue first. Run
  `dart format lib test`, `flutter analyze` and `flutter test`, then send a pull
  request.

## What comes from others, and what we add

Knight Buddy does not have its own chess engine. It stands on great free work:

- **[Stockfish](https://stockfishchess.org)** finds the best moves.
- **[Lichess](https://lichess.org)** made the board, the chess rules
  (`chessground` and `dartchess`), the formulas for winning chances and accuracy,
  and the data behind the themed puzzles and the opening moves.

On top of that we built the coach and her explanations, the profile of your weak
spots, the puzzles from your own mistakes, and the coach you can play against.

**Do you play on Lichess?** Then use its own free tools: it reviews your games,
lets you practice your mistakes and has detailed statistics. Knight Buddy is for
people who play on chess.com and want something simple.

## Credits and license

Everything we use from others is listed with its license in
[THIRD_PARTY.md](THIRD_PARTY.md).

The code is under the GNU General Public License, version 3 only. See
[LICENSE](LICENSE). The name and logo have their own rules, in
[TRADEMARKS.md](TRADEMARKS.md).

Knight Buddy is an independent project. It is not affiliated with or endorsed by
chess.com or Lichess.
