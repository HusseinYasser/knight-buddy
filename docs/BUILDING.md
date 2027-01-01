# Building Knight Buddy

How to turn the code into an app. You need a computer with Linux, macOS or
Windows; the steps below were tried on Linux.

## 1. Get ready

1. Install [Flutter](https://docs.flutter.dev/get-started/install) (stable), in
   the version that `pubspec.yaml` names under `environment`.
2. Get the code and, in its folder, run `flutter pub get`.
3. Run `flutter doctor` and fix what it reports for the kind of device you want.

## 2. Run it on an Android phone

You need the Android SDK and Java (a JDK, version 17 or newer). Android Studio
brings both. Without it:

1. Download Google's *command-line tools* and unpack them to
   `~/Android/Sdk/cmdline-tools/latest`.
2. Install a platform and the build tools:
   `sdkmanager "platform-tools" "platforms;android-36" "build-tools;36.0.0"`.
   The first build fetches the rest.
3. Tell Flutter where things are, and accept the licenses:

   ```bash
   flutter config --android-sdk ~/Android/Sdk --jdk-dir <path to your JDK>
   flutter doctor --android-licenses
   ```

4. On the phone, open Settings, About phone, and tap *Build number* seven times.
   Then turn on *USB debugging* in Developer options, plug the phone in and accept
   the question it asks.
5. `flutter devices` shows the phone's id. Start the app with
   `flutter run -d <id>`.

The first build takes several minutes, because it compiles Stockfish. It also
downloads Stockfish's two neural networks (109 MB) from stockfishchess.org.

While the app runs, press `r` to load your changes and `R` to restart it.

### Make a file to install

```bash
flutter build apk --release --split-per-abi
adb install -r build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```

- `--split-per-abi` makes one file for each type of processor: **arm64-v8a** for
  nearly all phones of recent years, **armeabi-v7a** for old ones and **x86_64**
  for emulators.
- `-r` updates the app and keeps its data.
- An app you built is signed with the debug key that Android's tools made on your
  computer. It cannot update one from the
  Releases page, or the other way round. Android then asks you to uninstall
  first, which deletes the app's data.

## 3. Run it on Linux

This is the quickest way to try a change. The phone version has Stockfish built
in; on a computer the app uses the `stockfish` program.

```bash
sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev mesa-utils stockfish
flutter run -d linux
```

If Stockfish is somewhere unusual, set `STOCKFISH_PATH` to it.

## 4. iPhone

You need a Mac with Xcode. The app builds (`flutter build ios --no-codesign`,
which GitHub checks once a week), but nobody has run it on an iPhone yet.

## 5. Check your changes

```bash
dart format lib test
flutter analyze        # looks for mistakes without running the app
flutter test           # runs all the tests; no phone needed
```

GitHub runs the same checks on every pull request and builds the Android app.

## 6. Take the screenshots again

After a change to the logo, the colors or a screen, one command makes all the
pictures in the README again:

```bash
SCREENSHOTS=docs/screenshots flutter test test/screenshots
```

Look at the pictures before you commit them. Install ImageMagick
(`sudo apt install imagemagick`) to get files a third of the size.

The pictures show made-up players and games, listed in
`test/screenshots/games.json`. Stockfish's answers about them are saved in
`engine_answers.json.gz` next to it. If you change a game or a move in a picture,
the test asks the `stockfish` program on your computer and saves the new answers.
That takes a fraction of a second for each new position.

## 7. Make a release (maintainer)

GitHub builds the app without a signature, and the maintainer signs it on their
own computer. The key is never on GitHub, and never in this folder. Merging a
pull request releases nothing: only a version tag starts a release.

1. In a pull request, raise the version in `pubspec.yaml` and write
   `docs/releases/v<version>.md`. The number after the `+` must go up every time,
   or phones refuse the update.
2. After the merge, tag that commit on `main`:
   ```bash
   git tag v1.0.0 && git push origin v1.0.0
   ```
   GitHub checks that the tag is the app's version and builds the app. The
   unsigned file stays with that run for 7 days. Phones do not install it.
3. When the run is done, sign it. The script downloads the file, asks where the key
   is and for its password, checks the signer and uploads a **draft** release:
   ```bash
   tool/sign_release.sh v1.0.0
   ```
   It needs `gh`, `java` and `apksigner` in your `PATH`. `apksigner` is in the
   Android SDK, under `build-tools/<version>`.
4. Install the signed file on a phone, over the version before, and try it. Then
   publish the draft on GitHub.

`docs/release-certificate.txt` holds the SHA-256 fingerprint of the signing
certificate, as `apksigner verify --print-certs` shows it. The script refuses to
upload anything signed with another key.

### Reproducible builds

Anyone can build a release and get the same file as GitHub, byte for byte, before it
is signed. That shows the app was made from this code and nothing else. To check a
release, from 1.0.1 on:

```bash
tool/verify_release.sh v1.0.1
```

It downloads the app, checks that it has our signature, builds the same version on
your computer and says `SAME` or `DIFFERENT`. It needs Linux, everything for building
the Android app (see above) with the Flutter version from `pubspec.yaml`, `apksigner`
from Android's build tools in your `PATH`, and
[apksigcopier](https://github.com/obfusk/apksigcopier)
(`sudo apt install apksigcopier`).

Two builds are only the same with:

- **The same folder**, `/home/runner/work/knight-buddy/knight-buddy`, because Dart
  writes the path of one file into the app. The script tells you how to create it.
- **A patch for Flutter** (`tool/flutter-sorted-assets.patch`), which otherwise lists
  pictures in the order the disk returns them. The script patches a copy.
- **No build IDs** in the libraries (`android/build.gradle.kts`), because those depend
  on the folder too.

## When something goes wrong

**`cannot find -lstdc++` (Ubuntu or Pop!_OS 24.04).** The compiler picked a newer
GCC than the files you have. Install the matching ones, for example
`sudo apt install libstdc++-14-dev`. The number is the GCC version that
`clang++ -v` shows.

**`Permission denied` while copying to `/usr/local/...`.** Left over from an
earlier failed build. Run `rm -rf build/linux` and try again.

**The build stops while downloading a file that ends in `.nnue`.** Those are
Stockfish's networks. Check your connection and build again.

## The copy of Stockfish

`packages/stockfish` is the published `stockfish` package, version 1.8.1, with
changes to its build files only: the Android ones so that it builds with today's
tools, and both the Android and iPhone ones so that the downloaded networks are
checked. It is under the GPL, see its `LICENSE`.
