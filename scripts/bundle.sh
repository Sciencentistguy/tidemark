#!/bin/zsh
# Builds build/Tidemark.app. Set CODESIGN_IDENTITY to sign with a certificate rather than ad hoc.
set -euo pipefail
cd "${0:A:h}/.."

version=${VERSION:-0.1.0}
app=build/Tidemark.app
icons=build/Tidemark.iconset

scripts/swiftpm.sh build -c release --product Tidemark
binaries=$(scripts/swiftpm.sh build -c release --show-bin-path)

rm -rf $app $icons
mkdir -p $app/Contents/{MacOS,Resources}
cp $binaries/Tidemark $app/Contents/MacOS/
cp LICENCE $app/Contents/Resources/
swift scripts/make-icon.swift $icons
iconutil --convert icns --output $app/Contents/Resources/Tidemark.icns $icons

cat > $app/Contents/Info.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>en-GB</string>
    <key>CFBundleExecutable</key><string>Tidemark</string>
    <key>CFBundleIconFile</key><string>Tidemark</string>
    <key>CFBundleIdentifier</key><string>dev.tidemark.Tidemark</string>
    <key>CFBundleName</key><string>Tidemark</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$version</string>
    <key>CFBundleVersion</key><string>$version</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
    <key>LSMinimumSystemVersion</key><string>15.0</string>
    <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST

codesign --force --options runtime --sign ${CODESIGN_IDENTITY:--} $app
echo "Built $app"
