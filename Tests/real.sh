#!/bin/sh
# Checks the app on your own Photos library without changing it, and prints counts only. macOS asks for access to Photos the first time.
# Your saved answers are copied for the check, and the copy is removed afterwards.
cd "$(dirname "$0")/.."; export DEVELOPER_DIR=/Library/Developer/CommandLineTools; A="build/Keepsake Check.app"; W=$(mktemp -d)
mkdir -p "$A/Contents/MacOS"; cp -R "$HOME/Library/Application Support/Photo Sorter/My photos" "$W/"
sed -e 's/local.photo-sorter.app/local.photo-sorter.check/; s/<string>Keepsake<\/string>/<string>Keepsake Check<\/string>/; s/<key>CFBundleIconFile<\/key><string>Icon<\/string>/<key>LSUIElement<\/key><true\/>/; s/Keepsake looks at your photos on this Mac to suggest albums. Your photos never leave your Mac, and nothing changes until you say so./This tests Keepsake on your own photos. It only reads them, on this Mac, and reports counts./' Bundle/Info.plist > "$A/Contents/Info.plist"
[ -n "$SKIP_BUILD" ] || { rm -f "$A/Contents/MacOS/Keepsake Check"; swiftc -O -D TESTING -swift-version 5 -target arm64-apple-macos14.0 -parse-as-library Sources/Core/*.swift Sources/App/*.swift Tests/Real.swift -o "$A/Contents/MacOS/Keepsake Check" 2>&1 | grep -A3 error:; }; [ -x "$A/Contents/MacOS/Keepsake Check" ] || { rm -rf "$W"; exit 1; }
codesign --force --sign - "$A" 2>/dev/null
rm -f build/real.txt; open -g -W -n --env WORK="$W" --stdout "$PWD/build/real.txt" --stderr /dev/null "$A"; rm -rf "$W"; cat build/real.txt
