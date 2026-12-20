#!/bin/sh
# Run ON THE NAS (over SSH). Copies the hidden boot area from a good disk to the
# other disk, so either disk can start the NAS alone.
#   sh nas-sync-bootarea.sh sda sdb      (copy FROM sda TO sdb)
#
# What is copied (nothing else is touched; partitions and data are safe):
#   - sectors 34..64319   boot loader, boot settings (incl. MAC), kernels
#   - sector 0 bytes 416..447   the two 16-byte boot pointers
# Do this after: a firmware update, a MAC change in the web UI, or replacing a disk.

SRC=$1; DST=$2
if [ -z "$SRC" ] || [ -z "$DST" ] || [ "$SRC" = "$DST" ]; then
  echo "usage: sh nas-sync-bootarea.sh FROM TO    e.g. sh nas-sync-bootarea.sh sda sdb"; exit 1
fi
for d in $SRC $DST; do
  [ -e /sys/block/$d ] || { echo "STOP: no disk $d"; exit 1; }
  s=`cat /sys/block/$d/${d}1/start 2>/dev/null`
  [ "$s" = "64320" ] || { echo "STOP: $d partition 1 starts at '$s', not 64320. Not a prepared NAS disk."; exit 1; }
done
a=`dd if=/dev/$SRC bs=512 skip=36 count=1 2>/dev/null | md5sum | cut -d' ' -f1`
z=`dd if=/dev/zero bs=512 count=1 2>/dev/null | md5sum | cut -d' ' -f1`
[ "$a" != "$z" ] || { echo "STOP: $SRC has no boot loader (sector 36 is empty). Pick the other disk as FROM."; exit 1; }

echo "Will copy the boot area FROM $SRC TO $DST. Type yes to continue:"
read ans
[ "$ans" = "yes" ] || { echo "nothing changed"; exit 1; }
dd if=/dev/$SRC of=/dev/$DST bs=512 skip=34 seek=34 count=64286 || { echo "STOP: copy failed"; exit 1; }
dd if=/dev/$SRC of=/dev/$DST bs=1 skip=416 seek=416 count=32 || { echo "STOP: pointer copy failed"; exit 1; }
sync
for d in $SRC $DST; do
  p=`dd if=/dev/$d bs=1 skip=416 count=32 2>/dev/null | md5sum | cut -d' ' -f1`
  b=`dd if=/dev/$d bs=512 skip=34 count=64286 2>/dev/null | md5sum | cut -d' ' -f1`
  echo "$d  pointers=$p  bootarea=$b"
done
echo "The two lines above must be identical."
