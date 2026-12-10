#!/bin/sh
# Installs the latest Readme release: downloads the zip if it is not already there,
# unpacks it, clears the quarantine flag (the build is ad-hoc signed, not notarized) and opens it.
set -eu

REPO="Mandrusian/thereadmeapp"
DL="${README_DOWNLOADS:-$HOME/Downloads}"
DEST="${README_APPS:-/Applications}"

[ "$(uname -s)" = "Darwin" ] || { echo "Readme is a macOS app." >&2; exit 1; }
[ "$(uname -m)" = "arm64" ] || { echo "The release is built for Apple Silicon only." >&2; exit 1; }

url=$(curl -fsSL "https://api.github.com/repos/$REPO/releases/latest" | sed -n 's/.*"browser_download_url": *"\([^"]*macos\.zip\)".*/\1/p' | head -n 1)
[ -n "$url" ] || { echo "Could not find the latest release." >&2; exit 1; }
zip="$DL/${url##*/}"

if [ -f "$zip" ]; then
  echo "Using $zip"
else
  echo "Downloading ${url##*/}"
  mkdir -p "$DL"
  curl -fL --progress-bar -o "$zip.part" "$url"
  mv "$zip.part" "$zip"
fi

[ -w "$DEST" ] || { DEST="$HOME/Applications"; mkdir -p "$DEST"; }
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
ditto -x -k "$zip" "$tmp"
[ -d "$tmp/Readme.app" ] || { echo "Readme.app is not in the zip." >&2; exit 1; }

rm -rf "$DEST/Readme.app"
mv "$tmp/Readme.app" "$DEST/Readme.app"
xattr -dr com.apple.quarantine "$DEST/Readme.app"
echo "Installed to $DEST/Readme.app"
[ -n "${README_NO_OPEN:-}" ] || open "$DEST/Readme.app"
