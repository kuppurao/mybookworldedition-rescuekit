#!/bin/sh
# Run ON THE NAS (over SSH). Adds a replacement disk to the running NAS when the
# web UI cannot (it failed for us; the real error was hidden). Use the web UI first.
#   sh nas-add-disk.sh sdb        (sdb = the NEW disk; the other disk keeps running)
#
# Steps: checks, partitions the new disk like the good one, copies the boot area,
# removes write-intent bitmaps (the 2009 mdadm cannot add members to arrays that
# have one), then adds the new partitions to md0, md1, md3 and md2.
# The NEW disk is erased. The good disk and your data are not changed.

NEW=$1
case "$NEW" in sda) OLD=sdb ;; sdb) OLD=sda ;; *) echo "usage: sh nas-add-disk.sh sda|sdb  (the NEW disk)"; exit 1 ;; esac
PARTED=/usr/sbin/parted; [ -x $PARTED ] || PARTED=parted
[ -e /sys/block/$NEW ] || { echo "STOP: no disk $NEW. Is it inserted? (cat /proc/partitions)"; exit 1; }
[ -e /sys/block/$OLD ] || { echo "STOP: no disk $OLD (the good disk)."; exit 1; }
grep -q "${OLD}1" /proc/mdstat || { echo "STOP: $OLD is not in md0. $OLD must be the running good disk."; exit 1; }
if grep -q "$NEW[0-9]" /proc/mdstat; then echo "STOP: $NEW is already in an array:"; cat /proc/mdstat; exit 1; fi

nsz=`cat /sys/block/$NEW/size`; osz=`cat /sys/block/$OLD/size`
if [ "$nsz" -lt "$osz" ]; then echo "STOP: $NEW ($nsz sectors) is smaller than $OLD ($osz). Use a disk at least as large."; exit 1; fi
echo "GOOD disk: $OLD  `cat /sys/block/$OLD/device/model`  $osz sectors"
echo "NEW  disk: $NEW  `cat /sys/block/$NEW/device/model`  $nsz sectors   <-- WILL BE ERASED"
echo "Type ERASE $NEW to continue:"
read ans
[ "$ans" = "ERASE $NEW" ] || { echo "nothing changed"; exit 1; }

set -x
dd if=/dev/zero of=/dev/$NEW bs=512 count=64320 || exit 1
dd if=/dev/zero of=/dev/$NEW bs=512 seek=`awk "BEGIN{print $nsz-4096}"` count=4096 || exit 1
# Partition: prefer the NAS's own tool (the web UI uses it; it produced the correct
# layout during the original rescue). Fall back to parted with the firmware numbers.
PD=/proto/SxM_webui/admin/tools/partitionDisk.sh
if [ -f $PD ]; then
  sh $PD $NEW || exit 1
else
  END=`awk "BEGIN{print $nsz-35}"`
  $PARTED -s /dev/$NEW mklabel gpt || exit 1
  $PARTED -s /dev/$NEW unit s mkpart primary 64320 3984191 || exit 1
  $PARTED -s /dev/$NEW unit s mkpart primary 3984192 4498175 || exit 1
  $PARTED -s /dev/$NEW unit s mkpart primary 4498176 6474175 || exit 1
  $PARTED -s /dev/$NEW unit s mkpart primary 6474176 $END || exit 1
  for n in 1 2 3 4; do $PARTED -s /dev/$NEW set $n raid on || exit 1; done
fi
/usr/sbin/partprobe /dev/$NEW 2>/dev/null; sleep 2
for n in 1 2 3 4; do [ -b /dev/$NEW$n ] || { echo "STOP: /dev/$NEW$n missing"; exit 1; }; done
[ "`cat /sys/block/$NEW/${NEW}1/start`" = "64320" ] || { echo "STOP: partition 1 not at 64320"; exit 1; }
dd if=/dev/$OLD of=/dev/$NEW bs=512 skip=34 seek=34 count=64286 || exit 1
dd if=/dev/$OLD of=/dev/$NEW bs=1 skip=416 seek=416 count=32 || exit 1
for n in 1 2 3 4; do mdadm --zero-superblock /dev/$NEW$n 2>/dev/null; done
for md in md0 md1 md3 md2; do
  [ -e /dev/$md ] || continue
  if mdadm --detail /dev/$md 2>/dev/null | grep -q "Intent Bitmap"; then mdadm --grow /dev/$md --bitmap=none || exit 1; fi
done
mdadm /dev/md0 -a /dev/${NEW}1 || exit 1
mdadm /dev/md1 -a /dev/${NEW}2 || exit 1
mdadm /dev/md3 -a /dev/${NEW}3 || exit 1
if grep -q '^md2 ' /proc/mdstat; then
  mdadm /dev/md2 -a /dev/${NEW}4 || exit 1
else
  echo "md2 (DataVolume) is not running; create the volume in the web UI (Mirror)."
fi
set +x
sync
cat /proc/mdstat
echo "Rebuild runs in the background. Watch: cat /proc/mdstat  (1 TB takes about 5 hours)."
echo "Do not power off until every array shows [UU]. Then run: sh nas-health.sh"
