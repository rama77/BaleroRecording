#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
destination=/Applications/Balero.app
identity_changed=false
usage() { echo "Uso: ./install.sh [--check | --allow-identity-change]" >&2; exit 2; }
[[ $# -le 1 ]] || usage
case "${1:-}" in
    --check|--allow-identity-change|"") ;;
    *) usage ;;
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
        echo "Cambió la identidad de firma. macOS puede dejar de reconocer los permisos de pantalla, micrófono y cámara."
    else
        echo "La actualización conserva la identidad de firma."
    fi
else
    echo "Primera instalación de Balero."
fi
if [[ "${1:-}" == --check ]]; then exit 0; fi
if [[ "$identity_changed" == true && "${1:-}" != --allow-identity-change ]]; then
    echo "Actualización bloqueada para conservar los permisos de Balero." >&2
    echo "Recompilá con la identidad anterior. Para migrar de firma deliberadamente, consultá el README." >&2
    exit 3
fi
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
    echo "La firma cambió. Si macOS pide permisos repetidamente, consultá la sección de permisos del README."
fi
