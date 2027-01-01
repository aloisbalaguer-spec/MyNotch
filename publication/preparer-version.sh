#!/bin/sh
# Prépare une version publique : compile, signe, contrôle, fabrique le .dmg et écrit appcast.xml.
# N'envoie RIEN. Avant : augmenter MARKETING_VERSION et CURRENT_PROJECT_VERSION dans Xcode.
#   sh publication/preparer-version.sh notes.md      (une ligne « - Titre : phrase. » par nouveauté)
# Clés et versions restent hors du dépôt, dans MYNOTCH_PRIVE.
set -eu
base=$(cd "$(dirname "$0")/.." && pwd); notes=$1
prive=${MYNOTCH_PRIVE:-"$HOME/Projects/MyNotch-prive"}; cles="$prive/cles"
outils=${SPARKLE_BIN:-"$HOME/Projects/MyMoney/outils-sparkle"}
depot="https://github.com/aloisbalaguer-spec/MyNotch"
non() { echo "ARRÊT : $1" >&2; exit 1; }
[ -s "$notes" ] || non "notes vides"
journal=$(mktemp)
xcodebuild -project "$base/boringNotch.xcodeproj" -scheme boringNotch -configuration Release \
  -derivedDataPath "$prive/dd" ${PAQUETS:+-clonedSourcePackagesDirPath "$PAQUETS"} \
  -destination 'generic/platform=macOS' -skipMacroValidation -skipPackagePluginValidation \
  CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
  DEPLOYMENT_POSTPROCESSING=YES STRIP_INSTALLED_PRODUCT=YES STRIP_STYLE=debugging \
  build >"$journal" 2>&1 || { grep error: "$journal"; non "compilation ($journal)"; }
app="$prive/dd/Build/Products/Release/MyNotch.app"; info="$app/Contents/Info.plist"
# Lues par la page des mises à jour ; avant la signature.
cp "$notes" "$app/Contents/Resources/Nouveautes.md"
sh "$base/publication/signer.sh" "$app" "$cles"
lire() { /usr/libexec/PlistBuddy -c "Print $1" "$info"; }
version=$(lire CFBundleShortVersionString); numero=$(lire CFBundleVersion)
[ "$(lipo -archs "$app/Contents/MacOS/MyNotch")" = "x86_64 arm64" ] || non "app pas universelle"
codesign -d --entitlements - "$app" 2>/dev/null | grep -q get-task-allow && non "droit de débogage présent"
grep -rqa "$HOME" "$app" && non "chemin personnel dans l'app"
grep -rqa -- '--notch-check' "$app" && non "code de contrôle dans l'app"
[ "$(lire SUPublicEDKey)" = "$("$outils/generate_keys" --account MyNotch -p)" ] || non "clé publique différente du trousseau"
sortie="$prive/versions/$version"; [ -e "$sortie" ] && non "existe déjà : $sortie"
mkdir -p "$sortie"; cp "$notes" "$sortie/MyNotch.md"
sh "$base/publication/dmg/faire-dmg.sh" "$app" "$sortie/MyNotch.dmg"
"$outils/generate_appcast" --ed-key-file "$cles/mynotch-signature.key" --embed-release-notes --link "$depot" \
  --download-url-prefix "$depot/releases/download/v$version/" -o "$sortie/appcast.xml" "$sortie"
grep -q "sparkle:version>$numero<" "$sortie/appcast.xml" && grep -q edSignature "$sortie/appcast.xml" || non "appcast incomplet"
echo "PRÊT : $sortie (version $version, numéro $numero)"
