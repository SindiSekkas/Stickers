#!/bin/sh
# Собирает Stickers.app рядом с этим скриптом.
set -e
cd "$(dirname "$0")"
mkdir -p Stickers.app/Contents/MacOS Stickers.app/Contents/Resources
swiftc -swift-version 5 -target "$(uname -m)-apple-macos14" -O Stickers.swift -o Stickers.app/Contents/MacOS/Stickers
cp -R Resources/ Stickers.app/Contents/Resources/
cat > Stickers.app/Contents/Info.plist <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>local.stickers</string>
  <key>CFBundleName</key><string>Stickers</string>
  <key>CFBundleExecutable</key><string>Stickers</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>en</string><string>ru</string></array>
  <key>LSUIElement</key><true/>
</dict></plist>
EOF
# Постоянная подпись из связки ключей: с ней разрешения macOS не слетают после пересборки.
# Если сертификата нет (другой Mac), подписываем временной подписью.
SIGN="Stickers Local Signing"
security find-certificate -c "$SIGN" >/dev/null 2>&1 || SIGN=-
codesign -s "$SIGN" --force Stickers.app
echo "OK: $(pwd)/Stickers.app"
