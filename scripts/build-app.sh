#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."

swift build -c release --product NotchPlayer
swift build -c debug --product NotchPlayerChecks

APP="build/Notch Player.app"

# The installed app's signer is the one the current audio-capture grant is
# tied to; remember it before this build replaces the bundle.
PREVIOUS_SIGNER=""
if [[ -d "$APP" ]]; then
    PREVIOUS_SIGNER=$(codesign -dv --verbose=4 "$APP" 2>&1 | sed -n 's/^Authority=//p' | head -1 || true)
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/Fonts" "$APP/Contents/Resources/Wallpapers"

# The bundled faces travel with the app; AppTypography registers them with
# CoreText, and ATSApplicationFontsPath is the bundle's own fallback. The text
# files carry each face's licence/attribution beside it.
cp Resources/Fonts/*.ttf Resources/Fonts/*.txt "$APP/Contents/Resources/Fonts/"

# The wallpaper paintings and their public-domain credit file travel too.
cp Resources/Wallpapers/* "$APP/Contents/Resources/Wallpapers/"

cp ".build/release/NotchPlayer" "$APP/Contents/MacOS/NotchPlayer"

# The checks are their own binary, outside the app: the app never
# ships them, and `NotchPlayer --selftest` hands the command over.
mkdir -p build/selftest
cp ".build/debug/NotchPlayerChecks" build/selftest/NotchPlayerChecks
chmod +x build/selftest/NotchPlayerChecks

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>Notch Player</string>
    <key>CFBundleDisplayName</key>
    <string>Notch Player</string>
    <key>CFBundleIdentifier</key>
    <string>com.example.notchplayer</string>
    <key>CFBundleExecutable</key>
    <string>NotchPlayer</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>ATSApplicationFontsPath</key>
    <string>Fonts</string>
    <key>NSAppleEventsUsageDescription</key>
    <string>Notch Player reads what is playing in Music or Spotify and controls playback.</string>
    <key>NSAudioCaptureUsageDescription</key>
    <string>Notch Player reads the loudness of Music, Spotify and Amazon Music for Beat Glow, and filters their sound through its equalizer. Audio is processed in memory and never recorded.</string>
    <key>NSHumanReadableCopyright</key>
    <string>Local build</string>
</dict>
</plist>
PLIST

# Sign with a stable identity, so the audio-capture permission survives
# rebuilds. The permission follows the designated requirement that the
# certificate produces, not the hash that changes with every build. The
# requirement names this certificate, so renewing it will prompt once.
ALL_IDENTITIES=$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\([^"]*\)".*/\1/p' || true)
APPLE_IDENTITIES=$(printf '%s\n' "$ALL_IDENTITIES" | sed -n 's/^\(Apple Development: .*\)$/\1/p')
if [[ -n "${NP_SIGN_IDENTITY:-}" ]]; then
    SIGN_IDENTITY="$NP_SIGN_IDENTITY"
elif [[ -n "$PREVIOUS_SIGNER" && "$PREVIOUS_SIGNER" != "adhoc" ]] && printf '%s\n' "$ALL_IDENTITIES" | grep -Fxq "$PREVIOUS_SIGNER"; then
    SIGN_IDENTITY="$PREVIOUS_SIGNER"
elif [[ -n "$APPLE_IDENTITIES" ]] && [[ $(printf '%s\n' "$APPLE_IDENTITIES" | grep -c .) -eq 1 ]]; then
    SIGN_IDENTITY="$APPLE_IDENTITIES"
elif [[ -n "$APPLE_IDENTITIES" ]]; then
    echo "build-app: several Apple Development identities; set NP_SIGN_IDENTITY to one of:" >&2
    printf '  %s\n' "$APPLE_IDENTITIES" >&2
    exit 1
else
    echo "build-app: no Apple Development signing identity found" >&2
    echo "build-app: set NP_SIGN_IDENTITY to a code-signing identity" >&2
    exit 1
fi
if [[ -n "$PREVIOUS_SIGNER" && "$PREVIOUS_SIGNER" != "adhoc" && "$SIGN_IDENTITY" != "$PREVIOUS_SIGNER" ]]; then
    echo "warning: signer changed from $PREVIOUS_SIGNER to $SIGN_IDENTITY; audio permission will prompt again" >&2
fi
codesign --force --timestamp=none --sign "$SIGN_IDENTITY" "$APP"
codesign --verify --strict "$APP"
echo "signed: $SIGN_IDENTITY"
echo "requirement: $(codesign -dr - "$APP" 2>&1 | sed -n 's/^designated => //p')"

# The checks load the faces from the source tree, so they cannot prove the
# shipped app has them. Ask the built app itself which directory it chose.
FONTCHECK=$("$APP/Contents/MacOS/NotchPlayer" --fontcheck)
printf '%s\n' "$FONTCHECK"
case "$FONTCHECK" in
    *"Contents/Resources/Fonts"*) ;;
    *)
        echo "fontcheck: the app did not load its bundled fonts" >&2
        exit 1
        ;;
esac

echo "built: $APP"
echo "checks: build/selftest/NotchPlayerChecks"
