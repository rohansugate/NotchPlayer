# Notch Player

**Your music, right in the notch.**

Notch Player is a tiny Mac music player that lives at the top of your screen. Follow Apple Music, Spotify and Amazon Music from the notch, see lyrics across your desktop in fourteen styles, put album art behind them, and feel the beat on the edges of your screen. You can control Music and Spotify from the notch too.

**Website:** https://rohansugate.github.io/NotchPlayer/

![Notch Player poster](brag-output/brag.jpg)

[Watch the launch video (20s, MP4)](brag-output/brag.mp4)

## Features

- **The island** — Hover the notch to peek at the cover, title, artist, and a live level mark. Click to open a full player card with artwork, progress, and transport controls.
- **Fourteen lyric styles** — Lines, Big Words, Lens, Crawl, Stars, Beacon, Collage, Flowers, Neon Title, Clouds, Arcade, Terminal, Newspaper Match Cut, and Native Apps. Every word fills in as it is sung.
- **On the desktop** — Show the current line in the style you picked. It sits under your icons and behind every window, and it ignores clicks.
- **Album art on the desktop** — Put the album cover, a blurred cover, a cover with your own blur amount, or a spinning vinyl record on the desktop behind your icons and windows. Pick Custom and drag the slider to set the blur. It works with every lyric style. Turn off “Lyrics on the desktop” and only the art shows.
- **Wallpapers** — Pick a public-domain painting or a calm photo for the desktop behind your icons and windows. Fifteen pictures come with the app: eleven paintings from The Metropolitan Museum of Art and four free photos from Unsplash. Put the album cover, a spinning vinyl record, or a CD over the wallpaper while music plays. Choose Off to go back to your own desktop picture.
- **Album cover color** — Pick Album as the word color and the words take the color that covers the most of the album sleeve. The app keeps it readable on black and white themes.
- **Beat Glow** — A glow around the edges of your screen that flares with the beat. Choose Rim, Edges, Corners, or Sides.
- **Headphones** — When your headphones connect, the island shows them for a moment with their battery. In the open player they show as a turning 360° model or a plain icon. Pick both on the Headphones page.
- **Keyboard shortcuts** — Open the Keys page and pick your own shortcuts for play or pause, next and previous track, earlier and later lyrics, desktop lyrics, the notch card and the Dashboard. They work while another app is in front. Press Delete to clear a shortcut, or Restore Defaults to bring them all back.
- **Equalizer** — Five bands from 60 Hz to 12 kHz, presets, and a preamp. Filters run in memory.
- **Native Dashboard and menu bar** — Pick styles, tune the sound, check permissions, and see what is playing.
- **Lyrics sources** — Your local `.lrc` files, then LRCLIB, then NetEase, then Kugou Music as fallbacks. Fetched lyrics are saved on disk, so a song you play again loads from the cache without a new lookup. A song with no lyrics is remembered for a week.
- **Private by design** — No account, no sign-in, no recordings. Audio is measured and filtered in memory and is never saved.

## Requirements

- macOS 14 Sonoma or later
- Apple silicon Mac
- Apple Music, Spotify or Amazon Music to play music
- No account needed

## Download and install on your Mac

1. Download `NotchPlayer-0.1.0-macOS.zip`. You can get it from the repo file [`site/downloads/NotchPlayer-0.1.0-macOS.zip`](site/downloads/NotchPlayer-0.1.0-macOS.zip) (click **Download raw file** on GitHub), or from the Download button on the [live site](https://rohansugate.github.io/NotchPlayer/).
2. Unzip the file. It contains `Notch Player.app`.
3. Drag `Notch Player.app` into your **Applications** folder.
4. Open the app from Applications. This build is signed locally, not notarized. If macOS blocks it, Control-click the app, choose **Open**, then confirm **Open**.
5. macOS asks once for **Automation** access to read and control Music or Spotify. Allow it so the player can show the current song and control playback. Amazon Music needs no Automation access: Notch Player reads it through macOS Now Playing, and cannot press play, pause or skip it.
6. Beat Glow and the equalizer ask for audio-capture permission separately, only when you switch them on. Both are off by default.

Optional checksum for the download:

```
SHA-256  e29ff5d5381cf402ec65b95246b04de183b5128029b896e2468588a7e465413e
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
- Wallpaper pictures: eleven public-domain paintings from The Metropolitan Museum of Art, Open Access (CC0 1.0), and four photos from Unsplash under the Unsplash License. Credits, photographer names and source links are in [`Resources/Wallpapers/CREDITS.txt`](Resources/Wallpapers/CREDITS.txt).
- Launch video music: "Happy Beats / Business Moves" by Sascha Ende ([ende.app](https://ende.app/en)), CC BY 4.0.
- Launch video sound effects: [Kenney](https://kenney.nl/), CC0.

Not affiliated with Apple. Apple Music, Spotify and Amazon Music are trademarks of their respective owners.
