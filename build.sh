#!/bin/zsh
# Construit Glide.app.
#   --install : signe (certificat Apple Development s'il existe), remplace celle d'/Applications et la relance.
#   --release : Intel + Apple Silicon, signée par tools/sign.sh (un certificat Apple mettrait le nom et l'e-mail de son
#               propriétaire dans l'appli), puis build/Glide.zip et build/Glide.dmg à joindre à une Release GitHub.
set -euo pipefail
cd "$(dirname "$0")"
MODE="${1:-}"
FLAGS=(-c release -Xswiftc -file-prefix-map -Xswiftc "$PWD=.") # pas de chemin perso dans le binaire
[[ "$MODE" == "--release" ]] && FLAGS+=(--arch arm64 --arch x86_64)
swift build $FLAGS
BIN="$(swift build $FLAGS --show-bin-path)/Glide"
APP=build/Glide.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/"
cp Info.plist "$APP/Contents/"
cp -R Resources/*.lproj "$APP/Contents/Resources/"

rm -rf build/Glide.iconset && mkdir build/Glide.iconset
icon() {   # taille, nom : jusqu'à 32 pixels, un dessin plus simple, qui reste lisible
  local from=icon.png; [[ $1 -gt 32 ]] || from=icon-small.png
  sips -z $1 $1 docs/$from --out build/Glide.iconset/icon_$2.png >/dev/null
}
for s in 16 32 128 256 512; do
  icon $s ${s}x${s}
  icon $((s*2)) ${s}x${s}@2x
done
iconutil -c icns build/Glide.iconset -o build/Glide.icns
cp build/Glide.icns "$APP/Contents/Resources/"

ID=-
if [[ "$MODE" != "--release" ]] && security find-identity -v -p codesigning 2>/dev/null | grep "Apple Development" >/dev/null; then
  ID="Apple Development"
fi
if [[ "$MODE" == "--release" && -f ~/.secrets/apps/signature.p12 ]]; then tools/sign.sh "$APP"
else codesign --force --options runtime --sign "$ID" "$APP"; fi

if [[ "$MODE" == "--release" ]]; then
  if strings -a "$APP/Contents/MacOS/Glide" | grep -e "/Users/" -e "/Claude/" -e "@gmail" >/dev/null; then
    echo "Chemin personnel trouvé dans le binaire, zip annulé." >&2; exit 1
  fi
  rm -f build/Glide.zip build/Glide.dmg
  ditto -c -k --keepParent "$APP" build/Glide.zip
  python3 -m venv build/tools
  build/tools/bin/pip -q --disable-pip-version-check install dmgbuild==1.6.5
  build/tools/bin/dmgbuild -s tools/dmg.py Glide build/Glide.dmg >/dev/null
  echo "build/Glide.zip et build/Glide.dmg prêts."
fi

if [[ "$MODE" == "--install" ]]; then
  BIN=/Applications/Glide.app/Contents/MacOS/Glide
  OLD=$(pgrep -f "^$BIN$" || true)
  osascript -e 'with timeout of 5 seconds' -e 'quit app "Glide"' -e 'end timeout' 2>/dev/null || true
  sleep 1
  for p in $OLD; do kill -0 "$p" 2>/dev/null && kill "$p"; done
  rm -rf /Applications/Glide.app
  cp -R "$APP" /Applications/
  open /Applications/Glide.app
  sleep 1
  NEW=$(pgrep -f "^$BIN$" || true)
  if [[ -z "$NEW" || "$NEW" == "$OLD" ]]; then echo "Glide n'a pas été relancée." >&2; exit 1; fi
  echo "Installée et relancée."
fi
