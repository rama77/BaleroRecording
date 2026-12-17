#!/bin/bash
# Exercise the real signature checks with disposable bundles only.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
work=$(mktemp -d "$PWD/.build/install-test.XXXXXX")
trap 'rm -rf "$work"' EXIT
sed -e 's|^destination=/Applications/Balero.app$|destination="$PWD/Installed.app"|' \
    -e 's|/Applications/.balero.|./.balero.|' install.sh > "$work/install.sh"
cp Info.plist "$work"
export HOME="$work"
mkdir "$HOME/.Trash"
cd "$work"
mkdir -p Balero.app/Contents/MacOS
cp Info.plist Balero.app/Contents/
cp /usr/bin/true Balero.app/Contents/MacOS/Balero
codesign --force -s - Balero.app
bash install.sh --check | grep -F 'Primera instalación'
ditto Balero.app Installed.app
bash install.sh --check | grep -F 'ya está actualizado'
/usr/libexec/PlistBuddy -c 'Set :CFBundleVersion 999' Balero.app/Contents/Info.plist
if bash install.sh --check >/dev/null 2>&1; then
    echo "La verificación aceptó una firma dañada" >&2
    exit 1
fi
codesign --force -s - Balero.app
bash install.sh --check | grep -F 'Cambió la identidad'
ditto Installed.app Original.app
status=0
bash install.sh >result.log 2>&1 || status=$?
[[ "$status" == 3 ]]
grep -F 'Actualización bloqueada' result.log
diff -qr Original.app Installed.app
codesign --verify --deep --strict Installed.app
