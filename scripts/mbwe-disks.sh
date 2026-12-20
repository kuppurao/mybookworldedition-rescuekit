#!/usr/bin/env bash
# Lists every disk with its permanent name, model, serial and size, and says
# which ones look like White Light MBWE disks. Read-only; changes nothing.
#
#   sudo scripts/mbwe-disks.sh
source "$(dirname "$0")/lib.sh"
require_linux

echo "Disks on this PC (use the 'Permanent name' with the other scripts):"
echo
for dev in /sys/block/sd* /sys/block/nvme* /sys/block/vd*; do
  [ -e "$dev" ] || continue
  name=$(basename "$dev"); d=/dev/$name
  size=$(lsblk -dbno SIZE "$d" 2>/dev/null); [ -n "$size" ] || continue
  [ "$size" -gt 0 ] || continue
  model=$(lsblk -dno MODEL "$d" | sed 's/ *$//'); serial=$(lsblk -dno SERIAL "$d" | tr -d ' ')
  tran=$(lsblk -dno TRAN "$d")
  byid=$(find /dev/disk/by-id -maxdepth 1 -lname "*/$name" ! -name '*-part*' ! -name 'wwn-*' 2>/dev/null | sort | head -1)
  p1=$(cat "$dev/${name}1/start" 2>/dev/null || true)
  if [ "$p1" = "$P1_START" ]; then verdict="looks like a WHITE LIGHT MBWE disk (partition 1 at sector $P1_START)"
  elif [ -z "$(lsblk -nro NAME "$d" | sed 1d)" ]; then verdict="blank (no partitions)"
  else verdict="other / not an MBWE white-light layout"; fi
  echo "  /dev/$name  $(( size / 1000000000 )) GB  ${tran:-?}  ${model:-?}  serial ${serial:-?}"
  echo "     Permanent name: ${byid:-(none found)}"
  echo "     Verdict       : $verdict"
  lsblk -o NAME,SIZE,FSTYPE,MOUNTPOINTS "$d" | sed 1d | sed 's/^/       /'
  echo
done
echo "If a NAS disk is missing: check the USB-SATA adapter's power and cable, then run this again."
