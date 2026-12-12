#!/usr/bin/env bash
# Build llama.cpp (same tag as Package.swift) for the iOS Simulator and combine it with the official
# iOS-device + macOS slices into Packages/TranslateCore/Vendor/llama.xcframework (git-ignored).
# Package.swift uses that local framework automatically when it exists, so the app runs in the Simulator.
set -euo pipefail
TAG=b13122
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="${TMPDIR:-/tmp}/glose-llama-$TAG"
OUT="$ROOT/Packages/TranslateCore/Vendor/llama.xcframework"
mkdir -p "$WORK"; cd "$WORK"
command -v cmake >/dev/null || { python3 -m venv venv; ./venv/bin/pip -q install cmake; export PATH="$WORK/venv/bin:$PATH"; }
[ -d src ] || git clone -q --depth 1 --branch "$TAG" https://github.com/ggml-org/llama.cpp.git src
(cd src && bash build-xcframework.sh ios-sim)
curl -sL -o official.zip "https://github.com/ggml-org/llama.cpp/releases/download/$TAG/llama-$TAG-xcframework.zip"
rm -rf official && mkdir official && unzip -q official.zip -d official
OFF="$(find official -name llama.xcframework -maxdepth 3 | head -1)"
rm -rf "$OUT"; mkdir -p "$(dirname "$OUT")"
xcodebuild -create-xcframework \
  -framework "$OFF/ios-arm64/llama.framework" \
  -framework "$OFF/macos-arm64_x86_64/llama.framework" \
  -framework "src/build-ios-sim/framework/llama.framework" \
  -output "$OUT"
echo "Done: $OUT"
