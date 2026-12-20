#!/bin/sh
# Run ON THE NAS (over SSH). Read-only health check.
#   sh nas-health.sh
# Shows: RAID state, both disks, whether their boot areas match (either disk can
# boot the NAS), leftover write-intent bitmaps, and the DataVolume.
# Written for the NAS's BusyBox 1.1.1 shell (no od, tail needs -n, etc.).

echo "=== RAID arrays (healthy: every array shows [2/2] [UU]) ==="
cat /proc/mdstat
echo
echo "=== Disks ==="
for d in sda sdb; do
  [ -e /sys/block/$d ] || continue
  model=`cat /sys/block/$d/device/model 2>/dev/null`
  size=`cat /sys/block/$d/size`
  p1=`cat /sys/block/$d/${d}1/start 2>/dev/null`
  echo "$d  model=$model  sectors=$size  partition1_start=$p1 (expected 64320)"
done
echo
echo "=== Boot areas (both lines must show the same two checksums) ==="
for d in sda sdb; do
  [ -e /sys/block/$d ] || continue
  p=`dd if=/dev/$d bs=1 skip=416 count=32 2>/dev/null | md5sum | cut -d' ' -f1`
  a=`dd if=/dev/$d bs=512 skip=34 count=64286 2>/dev/null | md5sum | cut -d' ' -f1`
  echo "$d  pointers=$p  bootarea=$a"
done
echo "If they differ: sh nas-sync-bootarea.sh GOOD OTHER   (copies the boot area)"
echo
echo "=== Write-intent bitmaps (should be none) ==="
if grep -q bitmap /proc/mdstat; then
  echo "WARNING: a bitmap exists. Adding a disk will fail. Remove with:"
  echo "  mdadm --grow /dev/mdN --bitmap=none"
else
  echo "none (good)"
fi
echo
echo "=== DataVolume ==="
df -h | grep -E 'Filesystem|md2'
mount | grep -q ' /DataVolume ' || echo "WARNING: /DataVolume is NOT mounted. Do not copy files to the shares (they would fill the 1.8 GB system partition)."
