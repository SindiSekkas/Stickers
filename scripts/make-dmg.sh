#!/bin/zsh
# Builds Stickers.app and packs it into a drag-to-Applications disk image: build/Stickers-<version>.dmg
# Needs create-dmg (brew install create-dmg). Usage: scripts/make-dmg.sh
set -euo pipefail
cd "$(dirname "$0")/.."
sh build.sh
version=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Stickers.app/Contents/Info.plist)
dmg=build/Stickers-$version.dmg

staging=$(mktemp -d)
cp -R Stickers.app "$staging/"
mkdir -p build
rm -f "$dmg"
tiffutil -cathidpicheck dmg/background.png dmg/background@2x.png -out build/background.tiff

# create-dmg lays the window out through Finder, which is occasionally flaky; retry a few times.
for attempt in 1 2 3; do
    create-dmg \
        --volname Stickers \
        --volicon Resources/AppIcon.icns \
        --background build/background.tiff \
        --window-pos 200 120 \
        --window-size 660 400 \
        --icon-size 128 \
        --icon Stickers.app 160 185 \
        --app-drop-link 500 185 \
        --no-internet-enable \
        "$dmg" "$staging" && break
    [[ $attempt -lt 3 ]] || exit 1
    sleep 5
done
rm -rf "$staging"
echo "$dmg"
