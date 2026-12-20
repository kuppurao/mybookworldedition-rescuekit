#!/usr/bin/env bash
# Downloads a WD White Light firmware image from WD into firmware/ and checks its SHA-256.
#   scripts/fw-download.sh [01.02.14|01.02.06]      (default 01.02.14)
# If the image is already there and correct, nothing is downloaded.
set -euo pipefail
ver=${1:-01.02.14}
case "$ver" in
  01.02.14) sha=d9237574c4d3663a2ffdb6c33504ee1a694c991353589ddc5787b7561585e6a9 ;;
  01.02.06) sha=6073020ebe939c7ee5376741bd4ef6285cf27386922c050ba2dd9b207b4c13bd ;;
  *) echo "unknown version '$ver' (use 01.02.14 or 01.02.06)"; exit 1 ;;
esac
dir=$(cd "$(dirname "$0")/.." && pwd)/firmware
name=wdhxnc-$ver.img
url=https://download.wdc.com/nas/$name
sum() { if command -v sha256sum >/dev/null; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1; }
mkdir -p "$dir"
if [ -f "$dir/$name" ] && [ "$(sum "$dir/$name")" = "$sha" ]; then
  echo "OK: $dir/$name is already present and correct."; exit 0
fi
echo "Downloading $url"
tmp=$(mktemp "$dir/.dl.XXXXXX"); trap 'rm -f "$tmp"' EXIT
if command -v curl >/dev/null; then curl -fL --retry 3 -o "$tmp" "$url"
elif command -v wget >/dev/null; then wget -O "$tmp" "$url"
else echo "need curl or wget"; exit 1; fi
[ "$(sum "$tmp")" = "$sha" ] || { echo "BAD: SHA-256 of the download does not match. Not saved."; exit 1; }
mv "$tmp" "$dir/$name"; trap - EXIT
echo "OK: saved $dir/$name, SHA-256 matches."
