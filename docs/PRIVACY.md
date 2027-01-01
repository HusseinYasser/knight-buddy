# Privacy

In short: Knight Buddy has no account, no ads and no tracking. Your data stays on
your phone. The app only goes online to get public information from chess.com.

This page describes what the app does today. If that changes, this page changes
with it.

## What the app does not have

- No sign-up and no password. "Connecting" a chess.com account only means
  that the app remembers the username you typed.
- No server of our own. We, the makers of the app, receive nothing from it.
- No ads, no analytics and no crash reports.
- No online AI. Stockfish and the coach run on your phone.

## What goes over the internet

The app talks to **chess.com only**, over its public data service, which anyone
may read:

| What is asked for | What is sent | When |
|---|---|---|
| A player's list of months with games, and the games of the newest two | The username | When you connect an account or load a player's games. With a connected account, also when you open the app, pull down to refresh, look for new games, or come back to the app after a while |
| A player's ratings (Rapid, Blitz, Bullet) | The username | When you connect an account, open the app with one connected, or pull down to refresh |
| A player's public profile, for the title and the picture's address | The username | As above, and for **both players** when you open a game that came from chess.com |
| The profile picture | The picture's address | When a picture is shown. Only from chess.com's own picture server, `images.chesscomfiles.com` |

Like any website you visit, chess.com also sees your internet address (IP
address). The requests for data carry the app's name (`KnightBuddy/1.0`), and
nothing about you or your phone. What chess.com does with this is covered by
[its own privacy policy](https://www.chess.com/legal/privacy).

Games you paste, your profile, your puzzle results and your games against the
coach are never sent to chess.com or to us. If you never connect an account or
look up a player, the app makes no requests at all.

## What is stored on your phone

In the app's private storage, which other apps cannot read:

- the chess.com username you connected and the last rapid rating seen,
- the last game you opened, including a pasted one, and the move you were on,
- a profile for each account you connected: results, accuracy and mistakes per
  game, with the opponent's name, and the moves of games that had a mistake to
  learn from,
- puzzle progress and the coach's level, for each account,
- your settings, such as the piece set,
- the engine's results for up to 300 games, in the app's cache.

## Android backup

If Google backup is on for your phone, Android copies the app's saved data
to **your own Google account**, so a new phone does not start from zero. The same
data is copied when you move directly from one Android phone to another.

This covers everything in the list above except the engine's results. We cannot
see it. You can turn backup off, or delete it, in your phone's settings under
Google, Backup (the names differ a little between phones).

More about it: [android-backup.md](android-backup.md).

## How to delete your data

- **One account's profile:** connect it, then More, Your profile, **Reset
  profile**. Its puzzle progress stays.
- **The engine's results:** More, Storage, **Clear**.
- **Everything:** in Android's settings, open Apps, Knight Buddy, Storage, and
  tap **Clear storage** (or **Clear data**). Uninstalling the app also removes it.
  If backup is on, delete the backup too, or Android may bring the data back when
  you install the app again.

**Disconnect** removes the username, the last rapid rating and, if it came from
chess.com, the last game you opened. A pasted game stays. The account's profile,
puzzle progress and coach level are only hidden. They come back when you connect
the same name again.

## Permissions

| Permission | Why |
|---|---|
| Internet (`INTERNET`) | To get games, ratings and pictures from chess.com |
| `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` | Added by a standard Android building block. It belongs to this app alone and keeps other apps from sending it messages. It gives no access to anything of yours |

The app does not ask for your location, contacts, files, camera or microphone. It
reads the clipboard only when you tap **Paste**.

## Questions

Open an issue in the project on GitHub. Issues are public, so do not put anything
private in them.
