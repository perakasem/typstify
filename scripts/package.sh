#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# Typstify – release packaging script
#
# Builds both binaries, assembles a .app bundle, code-signs it, and produces
# a distributable .dmg.  Notarization is opt-in (requires a Developer ID).
#
# Usage:
#   ./scripts/package.sh                          # ad-hoc sign, no notarize
#   ./scripts/package.sh --sign "Developer ID Application: Your Name (TEAMID)"
#   ./scripts/package.sh --sign "..." --notarize
#
# Required env vars when using --notarize:
#   APPLE_ID       your Apple ID email
#   TEAM_ID        10-character Apple team ID
#   APP_PASSWORD   app-specific password (from appleid.apple.com)
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="$ROOT/build"
APP_BUNDLE="$BUILD_DIR/Typstify.app"
CONTENTS="$APP_BUNDLE/Contents"
ENTITLEMENTS="$ROOT/typstify-native/Typstify.entitlements"
INFO_PLIST="$ROOT/typstify-native/Info.plist"
ICON_SRC="$ROOT/typstify-native/Resources/AppIcon.icon"
ICON_OUT="$(mktemp -d)"

SIGN_IDENTITY="-"   # default: ad-hoc (runs locally, cannot be notarized)
NOTARIZE=false

# ── Parse arguments ──────────────────────────────────────────────────────────
while [[ $# -gt 0 ]]; do
    case "$1" in
        --sign)      SIGN_IDENTITY="$2"; shift 2 ;;
        --notarize)  NOTARIZE=true; shift ;;
        --help|-h)
            sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'
            exit 0 ;;
        *) echo "Unknown option: $1"; exit 1 ;;
    esac
done

if $NOTARIZE && [[ "$SIGN_IDENTITY" == "-" ]]; then
    echo "error: --notarize requires --sign with a Developer ID identity"
    exit 1
fi

# ── 1. Build Rust render server ───────────────────────────────────────────────
echo "▶ Building Rust render server (release)…"
cd "$ROOT/src-tauri"
cargo build --release --bin typstify-server --no-default-features

# ── 2. Build Swift app ────────────────────────────────────────────────────────
echo "▶ Building Swift app (release)…"
cd "$ROOT/typstify-native"
swift build -c release

# ── 3. Assemble .app bundle ───────────────────────────────────────────────────
echo "▶ Assembling Typstify.app…"
rm -rf "$APP_BUNDLE"
mkdir -p "$CONTENTS/MacOS"
mkdir -p "$CONTENTS/Resources"

cp "$ROOT/typstify-native/.build/release/typstify-native"   "$CONTENTS/MacOS/typstify-native"
cp "$ROOT/src-tauri/target/release/typstify-server"          "$CONTENTS/Resources/typstify-server"
cp "$INFO_PLIST"                                              "$CONTENTS/Info.plist"

# App icon — compile .icon → Assets.car (macOS 26 Liquid Glass) + AppIcon.icns (fallback)
if [[ -e "$ICON_SRC" ]]; then
    echo "▶ Compiling app icon…"
    actool \
        --target-device mac \
        --platform macosx \
        --minimum-deployment-target 26.0 \
        --app-icon AppIcon \
        --output-partial-info-plist "$ICON_OUT/icon-info.plist" \
        --compile "$ICON_OUT" \
        "$ICON_SRC" > /dev/null
    cp "$ICON_OUT/Assets.car"    "$CONTENTS/Resources/Assets.car"
    cp "$ICON_OUT/AppIcon.icns"  "$CONTENTS/Resources/AppIcon.icns"
    echo "  Included Assets.car (Liquid Glass) + AppIcon.icns (fallback)"
else
    echo "  No AppIcon.icon found at typstify-native/Resources/ — skipping icon"
fi

# ── 4. Code sign ─────────────────────────────────────────────────────────────
echo "▶ Code signing…"

# Sign the embedded server first (inside → out)
codesign \
    --force \
    --options runtime \
    --sign "$SIGN_IDENTITY" \
    "$CONTENTS/Resources/typstify-server"

# Sign the app bundle (seals all contents; main executable is covered here)
codesign \
    --force \
    --options runtime \
    --entitlements "$ENTITLEMENTS" \
    --sign "$SIGN_IDENTITY" \
    "$APP_BUNDLE"

echo "▶ Verifying signature…"
codesign --verify --deep --strict "$APP_BUNDLE" && echo "  Signature OK"

# spctl check only meaningful with Developer ID (ad-hoc will show "rejected")
if [[ "$SIGN_IDENTITY" != "-" ]]; then
    spctl --assess --type exec "$APP_BUNDLE" && echo "  Gatekeeper OK"
fi

# ── 5. Notarize (optional) ────────────────────────────────────────────────────
if $NOTARIZE; then
    : "${APPLE_ID:?APPLE_ID env var is required for notarization}"
    : "${TEAM_ID:?TEAM_ID env var is required for notarization}"
    : "${APP_PASSWORD:?APP_PASSWORD env var is required for notarization}"

    ZIP="$BUILD_DIR/Typstify-notarize.zip"
    echo "▶ Creating ZIP for notarization…"
    ditto -c -k --keepParent "$APP_BUNDLE" "$ZIP"

    echo "▶ Submitting to Apple notary service (this may take a few minutes)…"
    xcrun notarytool submit "$ZIP" \
        --apple-id  "$APPLE_ID" \
        --team-id   "$TEAM_ID" \
        --password  "$APP_PASSWORD" \
        --wait

    echo "▶ Stapling notarization ticket…"
    xcrun stapler staple "$APP_BUNDLE"

    rm -f "$ZIP"
fi

# ── 6. Create DMG ─────────────────────────────────────────────────────────────
echo "▶ Creating DMG…"
DMG="$BUILD_DIR/Typstify.dmg"
DMG_STAGING="$BUILD_DIR/_dmg-staging"

rm -f "$DMG"
rm -rf "$DMG_STAGING"
mkdir -p "$DMG_STAGING"
cp -R "$APP_BUNDLE" "$DMG_STAGING/"
ln -s /Applications "$DMG_STAGING/Applications"

hdiutil create \
    -volname "Typstify" \
    -srcfolder "$DMG_STAGING" \
    -ov -format UDZO \
    "$DMG"

rm -rf "$DMG_STAGING"

# Sign the DMG itself (required when notarizing)
if [[ "$SIGN_IDENTITY" != "-" ]]; then
    codesign --force --sign "$SIGN_IDENTITY" "$DMG"
fi

# ── Done ──────────────────────────────────────────────────────────────────────
echo ""
echo "✓ Build complete"
echo "  App bundle : $APP_BUNDLE"
echo "  DMG        : $DMG"
if $NOTARIZE; then
    echo "  Status     : signed + notarized + stapled"
elif [[ "$SIGN_IDENTITY" != "-" ]]; then
    echo "  Status     : signed with Developer ID (not notarized)"
else
    echo "  Status     : ad-hoc signed (runs on this Mac only — use --sign for distribution)"
fi
