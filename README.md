# Riff

A lightweight YouTube Music client for macOS. Riff uses Swift, AppKit and a single WebKit view for both the full and mini players.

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

Press ⌘K, type a song or artist and hit Return. Once a song is playing, click the artwork in the lower left to open the full player. Press ⌘6 to see the queue and click a song to play it.

Closing the window leaves Riff running. Click the waveform in the menu bar to control playback or reopen the window. Press ⌘Q to quit.

| Shortcut | Action |
| --- | --- |
| ⌘K | Search |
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

## What gets saved locally?

Clicking the heart saves a song to Favorites. Recently Played keeps up to 80 songs. For each song, Riff stores the video ID, title, artist and artwork URL in the current macOS user's preferences. Both lists are shared across YouTube accounts used in Riff. They do not sync with your YouTube Music library. To clear the local history, open Recently Played and click **Clear history**.

WebKit stores cookies and website data separately from your browser. YouTube Music handles playback, recommendations and account access.

## Limitations

Riff is an independent client. It requires an internet connection and the usual YouTube Music ads and subscription requirements apply. Google may restrict sign-in in embedded browsers. The mini player works outside macOS full screen.

The interface depends on YouTube Music's page layout. If a change to the site breaks a control, press ⇧⌘Y to switch to the original layout.

## Testing

Run the quick playback test from the repository root.

```sh
./test.sh
(cd tests-run && ./Smoke.app/Contents/MacOS/Smoke --quick --front)
```

This opens a muted window in a temporary WebKit session, declines optional cookies if prompted in English and exercises playback, the mini player and search. Omit `--quick` to also test the queue, seeking, favorites and recent songs.

Inspect the screenshots in `tests-run/` and the playback times in the terminal. The test records the result of each step. It does not assert that every action succeeded. The results depend on the live site, network speed and ads.

To measure scrolling and clicks, run the following command after `./test.sh`.

```sh
(cd tests-run && ./Smoke.app/Contents/MacOS/Smoke --benchmark --front)
```

The test scrolls Home twice, makes 15 changes to the feed and opens Recently Played nine times with 80 synthetic songs. It reports frame intervals and the time from each click through layout in milliseconds. It also counts how often Riff queries the page and updates its controls. Keep the window visible during the test.

## License

[GNU General Public License, version 3](LICENSE).
