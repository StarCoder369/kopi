# kopi

hiya this is kopi, a free open source lyrics display inspired by [verci](https://www.verci.xyz). yes this is built with ai, but hopefully it isnt low quality slop, and is rather a usable high quality app. if ur interested in technical or more details, find it at [kopi-lyrics.vercel.app](https://kopi-lyrics.vercel.app) or read below for some ai descriptions :D

**Download:** [Mac](https://github.com/amnotpopichu/kopi/releases/latest) · [Windows (early test)](https://github.com/amnotpopichu/kopi/releases/tag/windows-v0.1.0)

| | |
|---|---|
| ![Messages](site/media/messages.jpg) Messages | ![Lotus river](site/media/river.jpg) Lotus river |
| ![Cut sheet](site/media/cut.jpg) Cut sheet | ![Fly-through](site/media/fly.jpg) Fly-through |
| ![Constellation](site/media/constellation.jpg) Constellation | ![Cover art](site/media/cover.jpg) Cover art |

## What it does

- Shows synced lyrics over your desktop while Spotify or Apple Music plays
- Moves each word as it is sung, in a style you pick or one chosen for the song
- On Mac: a lyrics window, lock screen lyrics, album cover wallpaper, edge light and shortcuts
- Hides when the music pauses or the song goes quiet

## How it works

1. kopi asks your player what is playing and how far in it is.
2. It looks up timed lyrics for that song.
3. A see-through window draws the words in time. Clicks pass through it.

Song titles, artists or player IDs are sent to lyric and music data services. There is no account and no analytics.

## Technical

| | Mac | Windows |
|---|---|---|
| Needs | macOS 14.2 or later, Apple silicon | Windows 10 or 11 |
| Built with | Swift, SwiftUI, AppKit | Tauri, Rust, JavaScript canvas |
| Player | Apple events | Windows media controls |
| Lyrics | AMLL database, NetEase, LRCLIB | LRCLIB |
| Extras | Tempo from ReccoBeats and Deezer, beats from the player's audio, Apple Maps | |

- The lock screen uses a private macOS feature, so an update could break it.
- Neither app is signed by Apple or Microsoft, so you may see a warning the first time.
- The Windows version has fewer features and has had little testing.

### Build it yourself

Mac (Command Line Tools are enough). This runs the checks and makes `build/Kopi.app`:

```bash
scripts/build.sh
```

Windows (Node and Rust), from the `windows` folder:

```bash
npm ci
npm run build
```

Licensed under the [Mozilla Public License 2.0](LICENSE).
