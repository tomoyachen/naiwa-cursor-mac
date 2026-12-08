#!/bin/bash
# Rebuild the bundled universal binary bin/naiwa-cursor from src/naiwa-cursor.m.
# Needs the Xcode command line tools (xcode-select --install).
set -euo pipefail
cd "$(dirname "$0")/.."
clang -O2 -fobjc-arc -arch arm64 -arch x86_64 -mmacosx-version-min=11.0 \
  -framework AppKit -framework ApplicationServices \
  -o bin/naiwa-cursor src/naiwa-cursor.m
codesign --force --sign - bin/naiwa-cursor
lipo -info bin/naiwa-cursor
