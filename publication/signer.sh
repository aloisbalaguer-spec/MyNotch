#!/bin/sh
# Signe l'app avec le certificat MyNotch, du plus profond au plus haut.
#   sh signer.sh MyNotch.app dossier-des-clés
# Toujours le même certificat : macOS garde ainsi les accès (calendrier, accessibilité…) d'une version à l'autre.
set -eu
app=$1; cles=$2; trousseau="$cles/mynotch.keychain-db"
security unlock-keychain -p "$(cat "$cles/trousseau.mdp")" "$trousseau"
empreinte=$(openssl x509 -in "$cles/mynotch-certificat.pem" -noout -fingerprint -sha1 | cut -d= -f2 | tr -d :)
signer() {
  codesign --force --options runtime --timestamp=none --preserve-metadata=entitlements,identifier \
    --sign "$empreinte" --keychain "$trousseau" "$1" 2>&1 | grep -v 'replacing existing signature' || true
}
find "$app/Contents" -type f -perm +111 ! -path "$app/Contents/MacOS/*" | while read -r f; do
  file -b "$f" | grep -q Mach-O && signer "$f"
done
find "$app/Contents" -depth -type d \( -name '*.xpc' -o -name '*.app' -o -name '*.framework' \) | while read -r d; do signer "$d"; done
signer "$app"
codesign --verify --deep --strict "$app"
codesign -d -r- "$app" 2>/dev/null | grep -qi "certificate leaf = H\"$empreinte\"" || { echo "signature inattendue" >&2; exit 1; }
