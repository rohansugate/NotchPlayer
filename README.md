# Notch Player

**Your music, right in the notch.**

Notch Player is a tiny Mac music player that lives at the top of your screen. Control Apple Music and Spotify from the notch, see lyrics across your desktop in twelve styles, and feel the beat on the edges of your screen.

**Website:** https://rohansugate.github.io/NotchPlayer/

![Notch Player poster](brag-output/brag.jpg)

[Watch the launch video (20s, MP4)](brag-output/brag.mp4)

## Features

- **The island** — Hover the notch to peek at the cover, title, artist, and a live level mark. Click to open a full player card with artwork, progress, and transport controls.
- **Twelve lyric styles** — Lines, Big Words, Lens, Crawl, Stars, Beacon, Collage, Flowers, Neon Title, Clouds, Arcade, and Terminal. Every word fills in as it is sung.
- **On the desktop** — Show the current line in the style you picked. It sits under your icons and behind every window, and it ignores clicks.
- **Beat Glow** — A glow around the edges of your screen that flares with the beat. Choose Rim, Edges, Corners, or Sides.
- **Equalizer** — Five bands from 60 Hz to 12 kHz, presets, and a preamp. Filters run in memory.
- **Native Dashboard and menu bar** — Pick styles, tune the sound, check permissions, and see what is playing.
- **Lyrics sources** — Your local `.lrc` files, then LRCLIB, then NetEase as a fallback.
- **Private by design** — No account, no sign-in, no recordings. Audio is measured and filtered in memory and is never saved.

## Requirements

- macOS 14 Sonoma or later
- Apple silicon Mac
- Apple Music or Spotify to play music
- No account needed

## Download and install on your Mac

1. Download `NotchPlayer-0.1.0-macOS.zip`. You can get it from the repo file [`site/downloads/NotchPlayer-0.1.0-macOS.zip`](site/downloads/NotchPlayer-0.1.0-macOS.zip) (click **Download raw file** on GitHub), or from the Download button on the [live site](https://rohansugate.github.io/NotchPlayer/).
2. Unzip the file. It contains `Notch Player.app`.
3. Drag `Notch Player.app` into your **Applications** folder.
4. Open the app from Applications. This build is signed locally, not notarized. If macOS blocks it, Control-click the app, choose **Open**, then confirm **Open**.
5. macOS asks once for **Automation** access to read and control Music or Spotify. Allow it so the player can show the current song and control playback.
6. Beat Glow and the equalizer ask for audio-capture permission separately, only when you switch them on. Both are off by default.

Optional checksum for the download:

```
SHA-256  ed02e769b0b181c23fc41019357c0d74652d31e3eb82cae2a513d0e02b313ddc
```

## Build from source

Open Terminal in the project folder.

```bash
swift build -c release --product NotchPlayer
.build/release/NotchPlayer
```

To make the app bundle, you need an Apple Development signing identity:

```bash
NP_SIGN_IDENTITY="Apple Development: you@example.com" scripts/build-app.sh
```

This writes `build/Notch Player.app`. The script signs the app and runs a font check.

## Local stub server (optional, for development)

The app can use a local stand-in for the licence and update endpoints:

```bash
node server/stub-api.mjs
```

It listens on `http://127.0.0.1:8787` and makes a new local key file when it starts.

## Launch video

The launch video, poster, plan, and share copy are in [`brag-output/`](brag-output):

- [`brag-output/brag.mp4`](brag-output/brag.mp4) — the 20.5s launch video (1920x1080, 30fps)
- [`brag-output/brag.jpg`](brag-output/brag.jpg) — the poster frame
- [`brag-output/share-copy.txt`](brag-output/share-copy.txt) — a caption ready to post
- [`brag-output/brag-plan.md`](brag-output/brag-plan.md) — the storyboard and plan
- [`brag-output/composition/`](brag-output/composition) — the editable video project

The video was made with the [`brag`](https://github.com/latent-spaces/brag) skill and [Hyperframes](https://hyperframes.heygen.com/). To re-render it, run this inside `brag-output/composition/`:

```bash
npx hyperframes render --quality delivery --output ../brag.mp4
```

## License and credits

**Notch Player is licensed under the PolyForm Noncommercial License 1.0.0.** You may use, copy, change, and share it for any noncommercial purpose, including personal use, study, hobby projects, and use by charitable, educational, public research, and government organizations. You may not use it for any commercial purpose, such as selling it, using it in a business, or including it in a paid product or service. You must also credit **rohansugate** as the author, with a link to this repository (`https://github.com/rohansugate/NotchPlayer`), wherever and whenever you use, copy, change, or share the app or anything based on it. You may not remove or hide that credit. See [`LICENSE`](LICENSE) for the full terms.

Third-party parts keep their own licenses:

- Fonts: Playfair Display, DM Mono, Monoton, Sniglet, and Press Start 2P under the SIL Open Font License 1.1. License texts are in [`Resources/Fonts`](Resources/Fonts).
- Launch video music: "Happy Beats / Business Moves" by Sascha Ende ([ende.app](https://ende.app/en)), CC BY 4.0.
- Launch video sound effects: [Kenney](https://kenney.nl/), CC0.

Not affiliated with Apple. Apple Music and Spotify are trademarks of their respective owners.
