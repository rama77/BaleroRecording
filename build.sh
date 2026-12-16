#!/bin/bash
set -eu
cd "$(dirname "$0")"
plutil -lint Info.plist
app="$PWD/Balero.app"
mkdir -p "$app/Contents/MacOS" .build
export CLANG_MODULE_CACHE_PATH="$PWD/.build/modules"
mkdir -p "$app/Contents/Resources" "$app/Contents/Helpers"
if [[ ! -x .build/speech/build/bin/whisper-cli || ! -f .build/speech/model.bin ]]; then
  Tools/build-whisper.sh
fi
cp .build/speech/build/bin/whisper-cli "$app/Contents/Helpers/whisper-cli.new"
mv -f "$app/Contents/Helpers/whisper-cli.new" "$app/Contents/Helpers/whisper-cli"
codesign --force --sign - "$app/Contents/Helpers/whisper-cli"
cp .build/speech/model.bin "$app/Contents/Resources/whisper-small.bin"
cp .build/speech/whisper.cpp-1.8.2/LICENSE "$app/Contents/Resources/whisper-cpp-LICENSE.txt"
swift Tools/Icon.swift "$app/Contents/Resources/Balero.icns"
swiftc -swift-version 5 -target "$(uname -m)-apple-macosx15.0" -O -parse-as-library Sources/*.swift -o .build/Balero
cp Info.plist "$app/Contents/"
cp .build/Balero "$app/Contents/MacOS/Balero.new"
mv -f "$app/Contents/MacOS/Balero.new" "$app/Contents/MacOS/Balero"
codesign --force --sign - "$app"
