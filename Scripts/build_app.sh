#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
swift build -c release
products="$(swift build -c release --show-bin-path)"
destination="$PWD/.build/distribution"
mkdir -p "$destination"
stage="$(mktemp -d "$destination/.package.XXXXXXXX")"
trap 'rm -rf -- "$stage"' EXIT

app="$stage/BenQ3DPlayer.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$stage/AppIcon.iconset"
install -m 755 "$products/BenQ3DPlayer" "$app/Contents/MacOS/BenQ3DPlayer"

swift Scripts/make_app_icon.swift "$stage/icon.png"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$stage/icon.png" --out "$stage/AppIcon.iconset/icon_${size}x${size}.png" >/dev/null
    double=$((size * 2))
    sips -z "$double" "$double" "$stage/icon.png" --out "$stage/AppIcon.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$stage/AppIcon.iconset" -o "$app/Contents/Resources/AppIcon.icns"

cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>BenQ3DPlayer</string>
  <key>CFBundleIdentifier</key><string>local.benq3dplayer</string>
  <key>CFBundleName</key><string>BenQ3DPlayer</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.5.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>CFBundleDocumentTypes</key>
  <array><dict>
    <key>CFBundleTypeName</key><string>Vídeo local</string>
    <key>CFBundleTypeRole</key><string>Viewer</string>
    <key>LSHandlerRank</key><string>Alternate</string>
    <key>CFBundleTypeExtensions</key><array><string>mp4</string><string>mov</string><string>mkv</string><string>mk3d</string></array>
  </dict></array>
</dict></plist>
PLIST

plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
result="$destination/BenQ3DPlayer.app"
if [[ -e "$result" ]]; then
    result="$destination/BenQ3DPlayer-$(date +%Y%m%d-%H%M%S)-${stage##*.}.app"
fi
mv "$app" "$result"
printf '%s\n' "$result"
