# Riff

A lightweight YouTube Music client for macOS. The interface is written in Swift using AppKit. Riff uses a single WebKit view for the YouTube Music session and playback.

> **Disclaimer**
>
> Riff is fully GPT-generated. GPT wrote all of the code, tests, build scripts and documentation, including this README. Review the code before running it or signing in.

![Riff’s home screen with playlists, search and the library sidebar](docs/home.png)

## Build and install

You need macOS 14 or later and the Xcode Command Line Tools. If you don't have the tools installed, run `xcode-select --install` and wait for the installation to finish.

```sh
git clone https://github.com/alexandrumeterez/riff.git
cd riff
./build.sh
open build/Riff.app
```

This builds the app for the current Mac and signs it locally. No API key or additional packages are needed.

To install Riff, quit it with ⌘Q, run `open build` and drag `Riff.app` into Applications. To update it, run `git pull --ff-only` and `./build.sh` from the repository, then replace the app in Applications.

## Usage

Click **Sign in** to use your YouTube Music account, or search and play public tracks without signing in. Press ⌘K, type a song or artist and hit Return. Once a song is playing, click the artwork in the lower left to open the full player. Press ⌘6 to see the queue and click a song to play it.

Closing the window leaves Riff running. Click the waveform in the menu bar to control playback or reopen the window. Press ⌘Q to quit.

| Shortcut | Action |
| --- | --- |
| ⌘K | Search |
| ⇧⌘K | Quick Play |
| ⌘1, ⌘2, ⌘3 | Home, Explore, Library |
| ⌘4, ⌘5, ⌘6 | Favorites, Recently Played, Queue |
| Space or ⌘P | Play or pause |
| ⌘← or ⌘→ | Previous or next track |
| ⌥⌘← or ⌥⌘→ | Seek backward or forward 10 seconds |
| ⌘L | Add or remove a favorite |
| ⌥⌘M | Mute or unmute |
| ⇧⌘M | Toggle the floating mini player |
| ⌘[ or ⌘] | Back or forward |
| ⇧⌘Y | Switch between Riff and the YouTube Music layout |
| ⇧⌘O | Open the current page in the default browser |
| ⌘R | Reload |

## Play a song from Spotlight

On macOS Tahoe or later, install Riff in Applications and open it once. Then run `./Spotlight/install.sh` and click **Add Shortcut**. This sends the three actions in [Play in Riff](Spotlight/Play%20in%20Riff.plist) to Apple for [validation](https://support.apple.com/guide/shortcuts-mac/apd455c82f02/mac). The file contains no account information or search history. The first time you run **Play in Riff**, macOS may ask for permission to open Riff.

1. Press ⌘Space, type **Play in Riff** and select the shortcut.
2. Enter a song or artist in Spotlight and press Return. For example, try `massive attack teardrop`.
3. Riff shows up to six matches. Use ↑ and ↓ to choose a song and press Return to play it. Press Esc to cancel or ⌘Return to see all results in Riff.

<img src="docs/quick-play.png" width="628" alt="Quick Play showing Teardrop by Massive Attack and five other matches">

To enter the query in one line, assign a [quick key](https://support.apple.com/guide/mac-help/mchl4953dfeb/mac) such as `rf` to **Play in Riff** in Spotlight. You can then type `rf massive attack teardrop`.

You can also open Quick Play with ⇧⌘K in Riff or from the waveform in the menu bar. Edit the search directly in Quick Play or clear it to see recently played songs. Riff searches YouTube Music when you submit the shortcut or edit the query in Quick Play.

## Notification Center

Open Riff from Applications. If you have just updated it, quit with ⌘Q and reopen it first.

1. Click the date and time in the menu bar and scroll down to **Edit Widgets**.
2. Search for **Riff** and add **Riff Controls** to Notification Center.
3. Click **Done**.

<img src="docs/widget.png" width="344" alt="Riff widget with previous, play or pause, next, queue and mini player controls">

Click the middle button or the background to play or pause. The buttons on either side go to the previous or next song in the current queue. Click the Riff logo to show the app. The two buttons in the top right open the queue and toggle the mini player.

The widget sends a `riffmusic://` link to Riff. When you control playback from another app, macOS may briefly switch to Riff before Riff returns focus. If you quit Riff, clicking play starts the most recent song from the beginning. If you haven't played anything yet, it opens search. The widget has no access to the account or the listening history.

## What gets saved locally?

Clicking the heart saves a song to Favorites. Recently Played keeps up to 80 songs. For each song, Riff stores the video ID, title, artist and artwork URL in the current macOS user's preferences. Both lists are shared across YouTube accounts used in Riff. They do not sync with your YouTube Music library. To clear the local history, open Recently Played and click **Clear history**.

WebKit stores cookies and website data separately from your browser. Updating from Riff 1 preserves the bundle identifier and the format of both lists.

## How does it work?

Riff fetches public search and browse results directly from YouTube Music with `URLSession`. The requests do not include your login cookies. To show your personalized Home and Library, Riff reads the catalog data from your YouTube Music session in WebKit. It keeps up to 22 pages in memory.

The main window and mini player use AppKit. For example, when you scroll through a playlist, `NSTableView` reuses the visible rows. Riff fetches and decodes the artwork in the background. When you select a song, it sends the video ID and, when available, the playlist ID to YouTube Music. The site handles streaming and the queue.

## Limitations

Riff is an independent client. It requires an internet connection and the usual YouTube Music ads and subscription requirements apply. Google may restrict sign-in in embedded browsers. The mini player works outside macOS full screen.

The catalog requests and playback controls depend on undocumented YouTube Music interfaces. Public results can differ from signed-in recommendations. Riff shows the songs and playlists returned by the service, which may be a subset of a long queue or library. Press ⇧⌘Y to access the full YouTube Music site, including videos, account settings and playlist editing. Sign-in, consent and ads use the original site.

## Testing

Build the test app and run the live test from the repository root.

```sh
./test.sh
(cd tests-run && ./Smoke.app/Contents/MacOS/Smoke --front)
```

This opens a muted window in a temporary WebKit session and declines optional cookies if prompted in English. It checks playback, the queue, seeking, favorites, history, the mini player, search and navigation. It sends the widget links through macOS to the test app and checks both playback and window focus. It saves screenshots to `tests-run/` and exits with a nonzero status on failure. The results depend on the live site, network speed and ads.

To check that the widget starts playback after quitting Riff, run the following command after the first test exits.

```sh
(
  cd tests-run || exit 1
  log=$(mktemp)
  open -W -n -a "$PWD/Smoke.app" --stdout "$log" 'riffmusictest://controls/toggle' --args --cold-widget
  cat "$log"
)
```

To test Quick Play, run the following command after the other tests exit. It starts the muted test app with a song query, selects a result with the keyboard, checks playback, edits a second search and cancels it.

```sh
(
  cd tests-run || exit 1
  logdir=$(mktemp -d)
  open -W -n -a "$PWD/Smoke.app" --stdout "$logdir/search.log" 'riffmusictest://search?q=massive%20attack%20teardrop' --args --picker
  cat "$logdir/search.log"
)
```

To measure the cost of opening a list and scrolling through it, run the following command after `./test.sh`.

```sh
(cd tests-run && ./Smoke.app/Contents/MacOS/Smoke --benchmark)
```

This test runs offline. We open Recently Played with 80 synthetic songs 11 times and scroll through a list of 650 songs in 180 steps. We report the time spent updating and laying out the views in milliseconds. These measurements exclude network requests, image decoding and the time it takes to display a frame.

## License

[GNU General Public License, version 3](LICENSE).
