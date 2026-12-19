#!/bin/bash
# Builds transcribe.cpp (MIT, github.com/handy-computer/transcribe.cpp) as an iOS xcframework with Metal
# for the GGUF Cohere 2B experiment. Output: Packages/TranslateCore/Vendor/TranscribeCpp.xcframework
# (git-ignored). Needs cmake (brew install cmake or pip install cmake).
set -euo pipefail
REV=fcdf11c
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="${TRANSCRIBE_SRC:-${TMPDIR:-/tmp}/transcribe.cpp-build}"
[[ -d "$WORK/.git" ]] || git clone https://github.com/handy-computer/transcribe.cpp.git "$WORK"
git -C "$WORK" fetch -q origin && git -C "$WORK" checkout -q "$REV"
# llama.cpp's ggml (llama.xcframework) defines the same Objective-C class: rename ours.
export OBJCFLAGS="-DGGMLMetalClass=TranscribeGGMLMetalClass"
TRANSCRIBE_XCFRAMEWORK_SLICES="${SLICES:-ios-device}" IOS_MIN_OS_VERSION=18.0 bash "$WORK/scripts/ci/build_xcframework.sh"
mkdir -p "$ROOT/Packages/TranslateCore/Vendor"
rm -rf "$ROOT/Packages/TranslateCore/Vendor/TranscribeCpp.xcframework"
cp -R "$WORK/bindings/swift/build-apple/TranscribeCpp.xcframework" "$ROOT/Packages/TranslateCore/Vendor/"
echo "-> Packages/TranslateCore/Vendor/TranscribeCpp.xcframework"
