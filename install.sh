#!/bin/bash
# Installs the latest Glide release into /Applications and opens it.
#   curl -fsSL https://raw.githubusercontent.com/Drayk0/glide/main/install.sh | bash
set -euo pipefail

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

echo "Downloading Glide…"
curl -fsSL -o "$tmp/Glide.zip" https://github.com/Drayk0/glide/releases/latest/download/Glide.zip
ditto -x -k "$tmp/Glide.zip" "$tmp"
[ -d "$tmp/Glide.app" ] || { echo "The download does not contain Glide.app." >&2; exit 1; }

pkill -x Glide 2>/dev/null || true # a running copy would keep the old version in memory
rm -rf /Applications/Glide.app
mv "$tmp/Glide.app" /Applications/
open /Applications/Glide.app
echo "Glide is installed in /Applications. Allow it in System Settings › Privacy & Security › Accessibility."
