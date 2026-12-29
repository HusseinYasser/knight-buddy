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

## What it does

- **Brings in your games.** Type your chess.com username (no password), or
  paste any game as text (PGN).
- **Rates every move**, from Brilliant to Blunder, with Stockfish, a very strong
  chess program that is built into the app.
- **Explains moves in plain words.** The coach tells you what a move does, what
  it allows, and what was better. It follows fixed rules and only says what the
  app has checked on the board.
- **Lets you try your own ideas.** Move a piece in any game to see how
  another move would have gone.
- **Finds your weak spots.** Each connected chess.com account has its own profile
  of the mistakes that keep coming back, such as leaving pieces unprotected.
- **Sums up your Rapid, Blitz and Bullet games**: results, move quality and
  accuracy. The accuracy is the app's own estimate and will differ from the
  number on chess.com.
- **Makes puzzles from your own mistakes**, and brings them back later so they
  stick.
- **Has more than 5,000 other puzzles** from Lichess, in 24 themes. They get
  harder or easier to suit you.
- **Plays against you.** The coach plays at a level from about 400 to 2000 and
  comments on your moves as you go.
- **Six piece sets** to choose from.

There is no sign-up, there are no ads, and nothing tracks you.

**Where it runs:** Android only for now. The code also builds for iPhone, but
that version has never been tried on a real phone and is not available.

## Install it

> **Coming with the first release.** There is nothing to download yet. These
> steps will work once the first version is on the Releases page.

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
does not look for updates by itself.

## Use it

1. On **Home**, type your chess.com username under **Connect chess.com**. The
   app gets your games of the last two months and looks at the newest ones
   in the background, a few at a time to spare your battery. To do more at once,
   tap **Analyze more games** in your profile.
2. Open a game from **Recent games** or the **Games** tab. Tap **Next mistake**
   to jump to the moves that matter, and read what the coach says.
3. Think you had something better? Move a piece on the board to try it. **To
   game** takes you back.
4. Go to **Puzzles** and tap **Train now** to practice on your own mistakes.
5. Tap **Rapid**, **Blitz** or **Bullet** on Home to see how you are doing, or
   **More**, then **Your profile**, for your weak spots.

No chess.com account? Tap **Analyze a game!** and paste a game or load the
sample. You can also play the coach and solve the themed puzzles. Pasted games
and games against the coach do not count in your profile.

You can change the pieces in **More**.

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
