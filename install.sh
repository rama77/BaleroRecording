#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
destination=/Applications/Balero.app
identity_changed=false
case "${1:-}" in
    --check|"") ;;
    *) echo "Uso: ./install.sh [--check]" >&2; exit 2 ;;
esac

check_bundle() {
    local bundle="$1"
    [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$bundle/Contents/Info.plist")" == com.balero.recording ]] || {
        echo "Se esperaba Balero en $bundle." >&2
        exit 1
    }
    codesign --verify --deep --strict "$bundle"
}

check_bundle Balero.app
if [[ -e "$destination" ]]; then
    check_bundle "$destination"
    if diff -qr "$destination" Balero.app >/dev/null; then
        echo "Balero ya está actualizado. Se conserva la instalación y sus permisos."
        exit 0
    fi
    previous=$(codesign -d -r- "$destination" 2>&1 | sed -nE 's/^(# )?designated => //p')
    if [[ -z "$previous" ]] || ! codesign --verify -R "=$previous" Balero.app 2>/dev/null; then
        identity_changed=true
        echo "Cambió la identidad de firma. El permiso de pantalla anterior puede dejar de funcionar."
    else
        echo "La actualización conserva la identidad de firma."
    fi
else
    echo "Primera instalación de Balero."
fi
if [[ "${1:-}" == --check ]]; then exit 0; fi
if pgrep -f '/Balero[.]app/Contents/MacOS/Balero($| )' >/dev/null; then
    echo "Cerrá Balero antes de actualizar." >&2
    exit 1
fi
stage=$(mktemp -d /Applications/.balero.XXXXXX)
ditto Balero.app "$stage/Balero.app"
check_bundle "$stage/Balero.app"
if [[ -e "$destination" ]]; then
    backup="$HOME/.Trash/Balero-$(uuidgen).app"
    mv "$destination" "$backup"
fi
if ! mv "$stage/Balero.app" "$destination"; then
    if [[ -n "${backup:-}" ]]; then mv "$backup" "$destination"; fi
    exit 1
fi
rmdir "$stage"
echo "Balero instalado en $destination"

if [[ "$identity_changed" == true ]]; then
    if [[ -t 0 ]]; then
        read -r -p "¿Restablecer solo el permiso de pantalla de Balero para que puedas autorizar la versión nueva? [s/N] " answer || answer=n
        if [[ "$answer" == s || "$answer" == S ]]; then
            tccutil reset ScreenCapture com.balero.recording
            echo "Abrí la copia de Aplicaciones y pulsá Permitir grabación de pantalla."
            exit 0
        fi
    fi
    echo "Si no reconoce el permiso, cerrá Balero y ejecutá: tccutil reset ScreenCapture com.balero.recording"
fi
