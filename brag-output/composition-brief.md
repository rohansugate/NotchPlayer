# Hyperframes Composition Brief: Notch Player

## Objective
Create a short launch-style brag video for Notch Player.

## Output
- Composition directory: `brag-output/composition/`
- Rendered video: `brag-output/brag.mp4`
- Format: landscape — 1920x1080, 30fps
- Duration: 20.5 seconds

## Source Material
- Project root: `/Users/rohan/.config/freebuff-desktop/local-projects/07758812-33ee-440a-b97e-77ee82a50b01/NotchPlayer`
- Primary files read: `site/index.html`, `site/css/styles.css`, `site/js/main.js`
- Product name: Notch Player
- Tagline / strongest claim: "Your music, right in the notch."
- Key UI or visual moment to recreate: the notch island (peek row and open player card with Afterglow — Mira Vale), the lyric style gallery (Lines, Flowers, Neon Title, Arcade), desktop lyrics behind windows, Beat Glow rim
- Copy that must appear verbatim:
  - "Your music, right in the notch."
  - "A whole player, folded into the notch."
  - "Hover to peek. Click to open."
  - "Twelve ways to see a song."
  - "The words belong in the background."
  - "See the beat. Shape the sound."
  - "Put your music in the notch."
  - "Download for Mac"
  - "we are golden in the afterglow" (demo lyric, Afterglow — Mira Vale)
  - Style names and numbers: 01 Lines, 08 Flowers, 09 Neon Title, 11 Arcade
  - "macOS 14 Sonoma or later", "Apple silicon", "No account"

## Creative Direction
- Tone preset: default
- Creative direction: sleek late-night Mac product film, warm orange light on near-black
- Interpretation: playful but restrained; fast blur-in titles, beat-snapped card arrivals, clean holds
- Angle: from the smallest stage on the Mac (the notch) to the whole desktop
- Hook: the notch unfolds into a full player card while "Your music, right in the notch." lands
- Outro / punchline: "Put your music in the notch." with logo, Download for Mac and meta
- Avoid: generic SaaS language, abstract filler, unrelated redesign

## Visual Identity
- Background: #070708
- Surface: #101013
- Text: #f5f1e8
- Muted: #a7a39c
- Accent: #ff6b4a
- Accent 2: #ffb07a
- Accent 3: #7a8cff
- Display font: Playfair Display (assets/fonts/PlayfairDisplay-Variable.ttf + Italic)
- Body / label font: DM Mono (assets/fonts/DMMono-Regular.ttf, DMMono-Medium.ttf)
- Style fonts: Monoton (assets/fonts/Monoton-Regular.ttf), Press Start 2P (assets/fonts/PressStart2P-Regular.ttf)
- Visual references: cover-afterglow.jpg, wallpaper.jpg, flowers-stage.png, brand notch mark and transport icons from the site

## Storyboard
Use `brag-output/brag-plan.md` as the creative contract.

Scene summary:
1. hook — 3.5s (0.0–3.5) — wallpaper desktop, menubar, notch unfolds into the island player card; "Your music, right in the notch."
2. island — 3.5s (3.5–7.0) — cursor hovers and clicks the notch; card opens; "A whole player, folded into the notch." + "Hover to peek. Click to open."
3. lyrics — 4.5s (7.0–11.5) — "Twelve ways to see a song."; four style cards arrive on beats: Lines, Flowers, Neon Title, Arcade
4. sound — 5.5s (11.5–17.0) — desktop lyric fill with windows and "The words belong in the background."; then Beat Glow rim pulsing with bass and "See the beat. Shape the sound." + Rim/Edges/Corners/Sides pills
5. outro — 3.5s (17.0–20.5) — logo, "Put your music in the notch.", Download for Mac, meta line and repo URL

## Audio
- Audio role: warm upbeat bed with sparse professional accents
- Audio arc: bed from 0:00, accents on UI actions, bell on the 17.02s strong cue, 1.4s fade-out
- Music: assets/music/happy-beats-business-moves-vol-1-by-ende-dot-app.mp3 at volume 0.34
- Music cue guidance: bundled preset (120.19 BPM). Beats: 3.52, 7.02, 7.52, 8.02, 8.52, 9.02, 11.52, 14.02, 17.02, 17.52, 18.02. Strong cues: 16.02s, 17.02s (outro, beat-locked)
- Audio-reactive treatment: subtle; Beat Glow rim and edge wash opacity follow extracted bass energy (work/audio-data.json, 30fps, 8 bands) across 14.4–17.0s
- Audio-coupled moments:
  - hook — soft impact on notch unfold, soft drop on headline
  - island — click on press, soft impact on unfold
  - lyrics — card slide on each of the four beat arrivals
  - sound — soft impact on the desktop-to-Beat-Glow swap; bass-reactive rim
  - outro — deep bell on the logo landing (beat-locked: 17.02s)
- SFX selection guidance: interface/click_003, ui/click2, interface/drop_001, impact/impactSoft_medium_001, casino/card-slide-1, impact/impactBell_heavy_000; low/medium high-frequency risk only
- SFX analysis guidance: brag skill `assets/sfx/sfx-analysis.md`
- Exact SFX choice: implemented below (chosen after the animation timings)

## Hyperframes Instructions
Built with the Hyperframes contract: root `index.html` hosts five sub-compositions under `compositions/`; every scene timeline is paused and registered in `window.__timelines`; timeline is fully seekable. Required follow-ups: `npx hyperframes check` must pass (zero errors, no contrast failures), then render to `../brag.mp4`, pick the poster frame into `../brag.jpg`, bake it as frame 0, write `../share-copy.txt`.
- Real project material: cover art, Flowers stage image, wallpaper, site fonts, brand mark and transport icons, site copy
- Audio files copied to `composition/assets/`
