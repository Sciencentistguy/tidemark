#!/bin/zsh
# Builds build/Tidemark.app. Set CODESIGN_IDENTITY to sign with a certificate rather than ad hoc.
set -euo pipefail
cd "${0:A:h}/.."

app=build/Tidemark.app

scripts/swiftpm.sh build -c release --product Tidemark
binaries=$(scripts/swiftpm.sh build -c release --show-bin-path)

rm -rf $app
mkdir -p $app/Contents/{MacOS,Resources}
cp $binaries/Tidemark $app/Contents/MacOS/
cp Resources/Info.plist $app/Contents/
cp LICENCE $app/Contents/Resources/
swift scripts/make-icon.swift $app/Contents/Resources/Tidemark.icns

codesign --force --options runtime --sign ${CODESIGN_IDENTITY:--} $app
echo "Built $app"
