#!/usr/bin/env bash
# Checks every file in the kit against SHA256SUMS. Works on Linux and macOS.
#   bash tools/verify-kit.sh
#   bash tools/verify-kit.sh --update    (maintainers: rewrite SHA256SUMS)
cd "$(dirname "$0")/.." || exit 1
if command -v sha256sum >/dev/null; then SHA="sha256sum"; else SHA="shasum -a 256"; fi
list() { find . -type f ! -name SHA256SUMS ! -path './.git/*' ! -path './logs/*' \
           ! -path './firmware/extracted-*' ! -path './firmware/*.img' ! -name mbwe.conf ! -name '.DS_Store' | LC_ALL=C sort; }
if [ "${1:-}" = --update ]; then
  list | while read -r f; do $SHA "$f"; done > SHA256SUMS
  echo "SHA256SUMS updated ($(wc -l < SHA256SUMS) files)"; exit 0
fi
[ -f SHA256SUMS ] || { echo "SHA256SUMS missing"; exit 1; }
if $SHA -c --quiet SHA256SUMS; then echo "ALL FILES OK ($(wc -l < SHA256SUMS) files)"
else echo "SOME FILES ARE DAMAGED OR MISSING (see above). Use another copy of the kit."; exit 1; fi
