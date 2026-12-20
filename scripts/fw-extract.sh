#!/usr/bin/env bash
# Decodes a WD White Light firmware image (wdhxnc-*.img) into its parts and checks
# WD's checksums. Other scripts call it automatically for firmware/extracted-01.02.14
# (download the image first with scripts/fw-download.sh); run it yourself only to
# use another firmware version.
#
#   scripts/fw-extract.sh firmware/wdhxnc-01.02.14.img  OUTPUT_DIR
#
# How WD hides the image: blocks 0 and 15 (5120 bytes each) are swapped; after
# swapping back it is a .tar.gz holding upgrd-pkg-1nc.wdg (+ .md5, fw.ver). The .wdg
# is a shell script; after the line __ARCHIVE_FOLLOWS__ comes a .tar.gz with the
# firmware files and their md5sum.lst. Works on Linux and macOS.
set -euo pipefail
img=${1:?firmware .img}; out=${2:?output dir}
[ -f "$img" ] || { echo "no such file: $img"; exit 1; }
mkdir -p "$out"; tmp=$(mktemp -d)
dd if="$img" of="$tmp/b0" bs=5120 count=1 2>/dev/null
dd if="$img" of="$tmp/b15" bs=5120 skip=15 count=1 2>/dev/null
cp "$img" "$tmp/fw.tgz"
dd if="$tmp/b15" of="$tmp/fw.tgz" bs=5120 seek=0 conv=notrunc 2>/dev/null
dd if="$tmp/b0"  of="$tmp/fw.tgz" bs=5120 seek=15 conv=notrunc 2>/dev/null
mkdir "$tmp/outer"; tar xzf "$tmp/fw.tgz" -C "$tmp/outer"
md5() { if command -v md5sum >/dev/null; then md5sum "$1" | cut -d' ' -f1; else md5 -q "$1"; fi; }
[ "$(md5 "$tmp/outer/upgrd-pkg-1nc.wdg")" = "$(cut -d' ' -f1 "$tmp/outer/upgrd-pkg-1nc.wdg.md5")" ] \
  || { echo "BAD: upgrd-pkg-1nc.wdg checksum"; exit 1; }
skip=$(awk '/^__ARCHIVE_FOLLOWS__/ {print NR + 1; exit 0}' "$tmp/outer/upgrd-pkg-1nc.wdg")
tail -n +"$skip" "$tmp/outer/upgrd-pkg-1nc.wdg" | gunzip | tar xm -C "$out"
cp "$tmp/outer/fw.ver" "$tmp/outer/model" "$out/" 2>/dev/null || true
( cd "$out" && while read -r h f; do f=${f#\*}; [ "$(md5 "$f")" = "$h" ] || { echo "BAD: $f"; exit 1; }; done < md5sum.lst )
rm -rf "$out/CVS" "$tmp"
echo "OK: firmware $(cat "$out/fw.ver") extracted to $out, all WD checksums match."
