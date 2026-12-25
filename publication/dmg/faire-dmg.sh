#!/bin/sh
# Fabrique MyNotch.dmg à partir d'une app déjà signée.
#   sh faire-dmg.sh "/chemin/MyNotch.app" "/chemin/MyNotch.dmg"
# Outils : python3 -m venv .venv && .venv/bin/pip install dmgbuild==2.0.0 pillow==13.0.0
set -eu
ici=$(cd "$(dirname "$0")" && pwd)
travail=$(mktemp -d)
app=$1; sortie=$2; py=${PYTHON:-"$ici/.venv/bin/python"}
[ -e "$sortie" ] && { echo "Existe déjà : $sortie" >&2; exit 1; }
codesign --verify --deep --strict "$app"
"$py" "$ici/fond.py" "$travail"
"$py" -m dmgbuild -s "$ici/reglages.py" -D app="$app" -D fond="$travail/fond.png" MyNotch "$sortie"
hdiutil verify -quiet "$sortie"
echo "OK : $sortie"
