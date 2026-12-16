#!/bin/bash
set -eu
cd "$(dirname "$0")"
destination=/Applications/Balero.app
codesign --verify --deep --strict Balero.app
if [[ -e "$destination" ]]; then
    if [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$destination/Contents/Info.plist")" != com.balero.recording ]]; then
        echo "Ya existe otra aplicación con el mismo nombre." >&2
        exit 1
    fi
    if pgrep -f '^/Applications/Balero.app/Contents/MacOS/Balero' >/dev/null; then
        echo "Cerrá Balero antes de actualizar." >&2
        exit 1
    fi
fi
stage=$(mktemp -d /Applications/.balero.XXXXXX)
ditto Balero.app "$stage/Balero.app"
codesign --verify --deep --strict "$stage/Balero.app"
if [[ -e "$destination" ]]; then
    backup="$HOME/.Trash/Balero-$(date +%s).app"
    mv "$destination" "$backup"
fi
if ! mv "$stage/Balero.app" "$destination"; then
    if [[ -n "${backup:-}" ]]; then mv "$backup" "$destination"; fi
    exit 1
fi
rmdir "$stage"
echo "Balero instalado en $destination"
