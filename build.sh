#!/bin/sh
# Makes build/Keepsake.app and a drag-to-install disk image.
set -e; export DEVELOPER_DIR=/Library/Developer/CommandLineTools; cd "$(dirname "$0")"; A="build/Keepsake.app"
rm -rf "$A" build/dmg; mkdir -p "$A/Contents/MacOS" "$A/Contents/Resources" build/dmg
swiftc -O -swift-version 5 -target arm64-apple-macos14.0 -parse-as-library Sources/Core/*.swift Sources/App/*.swift -o "$A/Contents/MacOS/Keepsake"
cp Bundle/Info.plist "$A/Contents/"; cp Bundle/Help.html Bundle/Icon.icns "$A/Contents/Resources/"
mkdir "$A/Contents/Resources/Stock"; for s in mountain snow party dog flower family; do cp "Tests/Stock/$s-0.jpg" "$A/Contents/Resources/Stock/"; done          # the prints on the welcome page
codesign --force --sign - "$A"; codesign --verify --strict "$A"
cp -R "$A" build/dmg/; ln -s /Applications build/dmg/Applications
hdiutil create -quiet -ov -volname "Keepsake" -srcfolder build/dmg -format UDZO "build/Keepsake.dmg"
