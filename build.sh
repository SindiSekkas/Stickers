#!/bin/sh
# Builds Stickers.app next to this script: a universal binary (Apple Silicon and Intel) for macOS 14+.
set -e
cd "$(dirname "$0")"
VERSION=1.0.0

mkdir -p Stickers.app/Contents/MacOS Stickers.app/Contents/Resources
tmp=$(mktemp -d)
for arch in arm64 x86_64; do
    swiftc -swift-version 5 -target "$arch-apple-macos14" -O Stickers.swift -o "$tmp/Stickers-$arch"
done
lipo -create "$tmp/Stickers-arm64" "$tmp/Stickers-x86_64" -output Stickers.app/Contents/MacOS/Stickers
rm -r "$tmp"
cp -R Resources/ Stickers.app/Contents/Resources/
cat > Stickers.app/Contents/Info.plist <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>local.stickers</string>
  <key>CFBundleName</key><string>Stickers</string>
  <key>CFBundleExecutable</key><string>Stickers</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>en</string><string>ru</string></array>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
EOF
# Sign with a fixed certificate from the keychain so macOS keeps the Accessibility permission across rebuilds.
# Without one (another Mac), fall back to an ad-hoc signature.
SIGN="Stickers Local Signing"
security find-certificate -c "$SIGN" >/dev/null 2>&1 || SIGN=-
codesign -s "$SIGN" --force Stickers.app
echo "OK: $(pwd)/Stickers.app ($VERSION)"
