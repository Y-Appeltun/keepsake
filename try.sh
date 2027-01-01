#!/bin/sh
# A quick compile for working on the app: no optimizing, so it's fast.
export DEVELOPER_DIR=/Library/Developer/CommandLineTools; cd "$(dirname "$0")"; mkdir -p build
swiftc -Onone -swift-version 5 -target arm64-apple-macos14.0 -parse-as-library $1 Sources/Core/*.swift Sources/App/*.swift -o build/app-try 2>&1 | grep -E "error" -A3 | head -${2:-50}
