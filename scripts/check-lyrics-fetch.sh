#!/bin/bash
set -euo pipefail

# Compiles the lyrics fetch beside the app and runs its composed branches: the
# shared GET helper's three answers, LRCLIB blocked with NetEase live, an empty
# NetEase answer, and both sources down.
cd "$(dirname "$0")/.."

mkdir -p build/check-lyrics-fetch
SOURCES=$(ls Sources/NotchPlayerCore/*.swift)
swiftc -o build/check-lyrics-fetch/run $SOURCES scripts/check-lyrics-fetch/main.swift

build/check-lyrics-fetch/run