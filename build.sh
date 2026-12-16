#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
plutil -lint Info.plist
mkdir -p .build
signing_identity="${BALERO_SIGN_IDENTITY:-}"
identity_file="$HOME/Library/Application Support/Balero/signing-identity"
if [[ -z "$signing_identity" && -f "$identity_file" ]]; then
  signing_identity=$(cat "$identity_file")
  if [[ -z "$signing_identity" ]]; then
    echo "Falta la identidad configurada en $identity_file" >&2
    exit 1
  fi
fi
signing_identity="${signing_identity:--}"
stage=$(mktemp -d "$PWD/.build/bundle.XXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/Balero.app"
mkdir -p "$app/Contents/MacOS"
export CLANG_MODULE_CACHE_PATH="$PWD/.build/modules"
mkdir -p "$app/Contents/Resources" "$app/Contents/Helpers"
if [[ ! -x .build/speech/build/bin/whisper-cli || ! -f .build/speech/model.bin ]]; then
  Tools/build-whisper.sh
fi
cp .build/speech/build/bin/whisper-cli "$app/Contents/Helpers/whisper-cli.new"
mv -f "$app/Contents/Helpers/whisper-cli.new" "$app/Contents/Helpers/whisper-cli"
codesign --force --sign "$signing_identity" "$app/Contents/Helpers/whisper-cli"
cp .build/speech/model.bin "$app/Contents/Resources/whisper-small.bin"
cp .build/speech/whisper.cpp-1.8.2/LICENSE "$app/Contents/Resources/whisper-cpp-LICENSE.txt"
swift Tools/Icon.swift "$app/Contents/Resources/Balero.icns"
swiftc -swift-version 5 -target "$(uname -m)-apple-macosx15.0" -O -parse-as-library Sources/*.swift -o "$app/Contents/MacOS/Balero"
cp Info.plist "$app/Contents/"
codesign --force --sign "$signing_identity" "$app"
codesign --verify --deep --strict "$app"
if [[ -e Balero.app ]]; then
  [[ ! -L Balero.app && "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' Balero.app/Contents/Info.plist)" == com.balero.recording ]] || {
    echo "Ya existe un archivo ajeno a Balero en el destino." >&2
    exit 1
  }
  mv Balero.app "$stage/previous.app"
fi
if ! mv "$app" Balero.app; then
  if [[ -d "$stage/previous.app" ]]; then
    trap - EXIT
    mv "$stage/previous.app" Balero.app
  fi
  exit 1
fi
