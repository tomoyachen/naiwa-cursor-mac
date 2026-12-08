#!/bin/bash
# Rebuild the bundled universal binary macos/naiwa-cursor from macos/src/naiwa-cursor.m.
# Needs the Xcode command line tools (xcode-select --install).
set -euo pipefail
cd "$(dirname "$0")"
clang -O2 -fobjc-arc -arch arm64 -arch x86_64 -mmacosx-version-min=11.0 \
  -framework AppKit -framework ApplicationServices \
  -o naiwa-cursor src/naiwa-cursor.m
codesign --force --sign - naiwa-cursor
lipo -info naiwa-cursor
