#!/bin/sh
# Builds the test version and walks through the whole app with stock photos. It never opens Photos.
# Tests/walk.sh [light|dark] ; MOUSE=1 also tries dragging with a real mouse, which takes the screen for some seconds ; HARD=1 runs the hard cases ; BIG=1 opens every page with hundreds of albums ; pictures of the window go in build/walk-light or build/walk-dark
cd "$(dirname "$0")/.."; export DEVELOPER_DIR=/Library/Developer/CommandLineTools; L=${1:-light}; W="$PWD/build/walk-${HARD:+hard-}${BIG:+big-}$L"
if [ -z "$SKIP_BUILD" ]; then rm -f build/walk; swiftc -O -D TESTING -swift-version 5 -target arm64-apple-macos14.0 -parse-as-library Sources/Core/*.swift Sources/App/*.swift Tests/Walk.swift -o build/walk 2>&1 | grep -E "error" -A3; fi
mkdir -p "$W"; rm -rf "$W/data"; WALK="$W" LOOK=$L ./build/walk 2>/dev/null
