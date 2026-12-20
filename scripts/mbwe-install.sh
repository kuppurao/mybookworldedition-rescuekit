#!/usr/bin/env bash
# Installs WD firmware 01.02.14 onto ONE disk so a White Light My Book World
# Edition (I or II) boots from it in factory state.
#
# Use for: rescue from scratch (no working disk left), or a brand-new NAS disk.
# Do NOT use it to replace one failed disk of a working mirror (RUNBOOK.md B).
#
#   sudo scripts/mbwe-install.sh --disk /dev/disk/by-id/ata-WDC_..._WD-XXXX [--dry-run]
#   sudo scripts/mbwe-install.sh --disk ... --boot-area-only     (repair boot area only)
#
# Options:
#   --disk NAME          permanent disk name from: sudo scripts/mbwe-disks.sh  (required)
#   --config FILE        default: mbwe.conf in the kit folder (serial, model, MAC)
#   --firmware DIR       default: firmware/extracted-01.02.14 (unpacked automatically)
#   --boot-area-only     rewrite only the hidden boot area (sectors 34-64319 and the
#                        sector-0 boot pointers). Partitions, RAID and data are not
#                        touched. For a disk whose data is fine but will not boot.
#   --dry-run            print every command, change nothing
#   --confirm-serial S   skip the typed confirmation (S must equal the disk serial)
#   --allow-non-wd       also patch the web UI so non-WD disks can be used in
#                        volumes (UNTESTED; see RUNBOOK.md 'Non-WD disks')
#
# Everything printed is also saved in logs/. Keep that log.
#
# Thanks to Krzysztof Przygoda (iknowsomething blog), whose 2011-2014 "ultra fast
# install" scripts this follows step by step (disk offsets, firmware handling,
# first-boot actions), and to the "Hacking WD MyBook World Ed" wiki community
# whose guides documented the boot layout. See CREDITS.md.
source "$(dirname "$0")/lib.sh"

CONFIG="$KIT_DIR/mbwe.conf"; FW_DIR="$FW_DIR_DEFAULT"; DISK_ARG=""; ALLOW_NON_WD=0; BOOT_ONLY=0
while [ $# -gt 0 ]; do
  case "$1" in
    --disk) DISK_ARG=$2; shift 2 ;;
    --config) CONFIG=$2; shift 2 ;;
    --firmware) FW_DIR=$2; shift 2 ;;
    --boot-area-only) BOOT_ONLY=1; shift ;;
    --dry-run) DRY_RUN=1; shift ;;
    --confirm-serial) ASSUME_SERIAL=$2; shift 2 ;;
    --allow-non-wd) ALLOW_NON_WD=1; shift ;;
    -h|--help) sed -n '2,25p' "$0"; exit 0 ;;
    *) die "unknown option: $1 (see --help)" ;;
  esac
done
[ -n "$DISK_ARG" ] || die "missing --disk. Find the name with: sudo scripts/mbwe-disks.sh"

require_linux; require_root; start_log
require_tools dd sfdisk wipefs partprobe blockdev mkfs.ext3 mkswap mount umount lsblk findmnt md5sum cmp stat
pick_mdadm

# --------------------------------------------------------------- helpers ----
write_boot_area() {
  w()  { run dd if="$FW_DIR/$1" of="$DEV" bs=512 seek="$2" conv=fsync,notrunc status=none; }
  wb() { run dd if="$FW_DIR/$1" of="$DEV" bs=1   seek="$2" conv=fsync,notrunc status=none; }
  # Same order and offsets as WD's upgrade1.sh and the 2014 community script.
  w  stage1.wrapped  "$STAGE1_BACKUP_START"
  wb 2ndMBR          "$MBR2ND_BYTE"
  w  u-boot.wrapped  "$UBOOT_BACKUP_START"
  w  default_env     "$MAC_START"
  w  default_env     "$MAC_BACKUP_START"
  w  uImage          "$KERNEL_BACKUP_START"
  w  stage1.wrapped  "$STAGE1_START"
  wb 1stMBR          "$MBR1ST_BYTE"
  w  u-boot.wrapped  "$UBOOT_START"
  w  uImage          "$KERNEL_START"
  w  uUpgradeRootfs  "$INITRD_START"
  w  uImage.1        "$INITK_START"
  run dd if=/dev/zero of="$DEV" bs=512 seek="$UPGRADE_FLAG_OFFSET" count=1 conv=fsync,notrunc status=none
}

BOOT_FAIL=0
verify_boot_area() {
  chk() { # label file sector
    local sz; sz=$(stat -c %s "$FW_DIR/$2")
    if dd if="$DEV" bs=512 skip="$3" count=$(( (sz + 511) / 512 )) status=none | head -c "$sz" | cmp -s - "$FW_DIR/$2"; then
      ok "$1 at sector $3"; else echo "${c_red}BAD${c_off} $1 at sector $3"; BOOT_FAIL=1; fi
  }
  chk "stage-1 loader"        stage1.wrapped "$STAGE1_START"
  chk "stage-1 backup"        stage1.wrapped "$STAGE1_BACKUP_START"
  chk "u-boot"                u-boot.wrapped "$UBOOT_START"
  chk "u-boot backup"         u-boot.wrapped "$UBOOT_BACKUP_START"
  chk "boot settings"         default_env    "$MAC_START"
  chk "boot settings backup"  default_env    "$MAC_BACKUP_START"
  chk "kernel"                uImage         "$KERNEL_START"
  chk "kernel backup"         uImage         "$KERNEL_BACKUP_START"
  chk "upgrade kernel"        uImage.1       "$INITK_START"
  chk "upgrade ramdisk"       uUpgradeRootfs "$INITRD_START"
}

# ---------------------------------------------------------------- config ----
[ -f "$CONFIG" ] || die "config $CONFIG not found. Copy mbwe.conf.example to mbwe.conf and fill it in."
# shellcheck disable=SC1090
source "$CONFIG"
: "${MBWE_SERIAL:?set MBWE_SERIAL in $CONFIG}" "${MBWE_MODEL:?set MBWE_MODEL}" "${MAC_ADDRS:?set MAC_ADDRS}"
[[ "$MAC_ADDRS" =~ ^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$ ]] || die "MAC_ADDRS '$MAC_ADDRS' is not like 00:90:A9:12:34:56"
[[ "$MBWE_MODEL" =~ ^WDH[12]NC$ ]] || die "MBWE_MODEL must be WDH1NC (1 disk) or WDH2NC (2 disks)"
[[ "$MBWE_SERIAL" =~ ^[A-Z0-9]{8,16}$ ]] || die "MBWE_SERIAL '$MBWE_SERIAL' looks wrong (label under the NAS, e.g. WU2NC1234567)"
case "$MAC_ADDRS" in *xx*|*XX*) die "MAC_ADDRS in mbwe.conf is still the placeholder. Use the MAC from the NAS label." ;; esac
case "$MBWE_SERIAL" in *xxxx*|*XXXX*) die "MBWE_SERIAL in mbwe.conf is still the placeholder. Use the S/N from the NAS label." ;; esac
ok "config: model $MBWE_MODEL, NAS serial $MBWE_SERIAL, MAC $MAC_ADDRS"
check_firmware_dir "$FW_DIR"

# ------------------------------------------------------------ target disk ---
resolve_disk "$DISK_ARG"
show_disk
safety_checks
[ "$(( DISK_BYTES / 512 ))" -gt $(( P4_START + 2097152 )) ] || die "disk too small."

# ===================================================== boot-area-only mode ==
if [ "$BOOT_ONLY" = 1 ]; then
  p1=$(cat /sys/block/"$DEV_NAME"/"${DEV_NAME}"1/start 2>/dev/null || echo none)
  [ "$p1" = "$P1_START" ] || die "partition 1 starts at '$p1', not $P1_START. This is not a prepared NAS disk; use a full install."
  info "Current boot area (kept in the log):"
  echo "  md5 before: $(dd if="$DEV" bs=512 skip="$BOOT_AREA_FIRST" count=$(( BOOT_AREA_END - BOOT_AREA_FIRST )) status=none | md5sum | cut -d' ' -f1)"
  BK="$LOG_DIR/bootarea-$DEV_NAME-$(date +%Y%m%d-%H%M%S).bin"
  run dd if="$DEV" of="$BK" bs=512 count="$BOOT_AREA_END" status=none
  ok "old boot area saved to $BK (restore: dd if=$BK of=DISK bs=512 conv=notrunc)"
  confirm_serial "REWRITE the boot area (partitions and data stay untouched)"
  write_boot_area
  [ "$DRY_RUN" = 1 ] && { ok "dry run finished; nothing was changed."; exit 0; }
  verify_boot_area
  [ "$BOOT_FAIL" = 0 ] || die "boot area verification failed."
  ok "boot area rewritten."
  cat <<EOF

The boot settings are now the firmware defaults, so the NAS starts with the
default MAC 00:30:e0:00:00:01. After it boots, set the real MAC over SSH:
    /usr/local/wdc/uboot_env/mac_set.sh $MAC_ADDRS
then copy the boot area to the other disk:   sh nas-sync-bootarea.sh sda sdb
(RUNBOOK.md scenario H).
EOF
  exit 0
fi

# ========================================================= full install =====
# The NAS boots with root=/dev/md0. Arrays MUST be created as md0/md1/md2/md3
# (0.90 metadata records that number). Refuse if this PC already uses them.
for md in md0 md1 md2 md3; do
  grep -q "^$md " /proc/mdstat 2>/dev/null && die "/dev/$md is already active on this PC. Stop it (mdadm --stop /dev/$md) or use another PC."
done
case "$DISK_MODEL" in
  *WDC*|*WD*) ;;
  *) warn "disk model '$DISK_MODEL' is not WD. The NAS web UI only builds volumes on WD disks
          unless you use --allow-non-wd (untested)." ;;
esac
confirm_serial "ERASE the disk and install NAS firmware"

info "1/8 Clearing old RAID and partition data"
stop_arrays_on_disk
for n in 1 2 3 4 5 6 7 8; do p=$(part "$n"); [ -b "$p" ] && try "$MDADM" --zero-superblock --force "$p"; done
run wipefs -a "$DEV"
run dd if=/dev/zero of="$DEV" bs=512 count="$BOOT_AREA_END" conv=fsync status=none
run dd if=/dev/zero of="$DEV" bs=512 seek=$(( DISK_BYTES / 512 - 2048 )) count=2048 conv=fsync status=none

info "2/8 Creating the firmware's partition layout (GPT, same numbers as the firmware's /etc/DSKPART)"
RAID=A19D880F-05FC-4D3B-A006-743F0F84911E
run_sh "sfdisk --no-reread --wipe always $DEV <<'EOF'
label: gpt
start=$P1_START, size=$P1_SIZE, type=$RAID
start=$P2_START, size=$P2_SIZE, type=$RAID
start=$P3_START, size=$P3_SIZE, type=$RAID
start=$P4_START, type=$RAID
EOF"
wait_for_partitions
if [ "$DRY_RUN" != 1 ]; then
  [ "$(cat /sys/block/"$DEV_NAME"/"${DEV_NAME}"1/start)" = "$P1_START" ] || die "partition 1 is not at sector $P1_START."
fi

info "3/8 Writing boot loader, boot settings and kernels into the hidden boot area"
write_boot_area

# LESSON: --bitmap=none. Ubuntu's modern mdadm adds a write-intent bitmap by
# default; the NAS's 2009 mdadm then cannot add the second disk ("failed to
# write superblock") and the web UI's Mirror step fails without saying why.
info "4/8 Creating RAID-1 arrays with one member each (the second disk is added by the NAS later)"
P1=$(part 1); P2=$(part 2); P3=$(part 3); P4=$(part 4)
for p in "$P1" "$P2" "$P3" "$P4"; do try "$MDADM" --zero-superblock --force "$p"; done
mk() { run_sh "echo y | '$MDADM' --create /dev/$1 --run --metadata=$3 --bitmap=none --level=1 --raid-devices=2 $2 missing"; }
mk md0 "$P1" 0.90
mk md1 "$P2" 0.90
mk md3 "$P3" 0.90
p4_bytes=$(lsblk -bno SIZE "$P4" 2>/dev/null || echo 0)
if [ "${p4_bytes:-0}" -gt 2000000000000 ]; then
  warn "data partition is over 2 TB; using metadata 1.2 for md2 (0.90 cannot exceed 2 TB). UNTESTED on the NAS."
  mk md2 "$P4" 1.2
else
  mk md2 "$P4" 0.90
fi

info "5/8 Formatting system (md0), swap (md1) and /var (md3). DataVolume (md2) is formatted by the NAS on first boot."
run mkfs.ext3 -F -q /dev/md0
run mkfs.ext3 -F -q /dev/md3
run mkswap /dev/md1

info "6/8 Copying the NAS operating system from the firmware image"
T=$(mktemp -d /tmp/mbwe-install.XXXXXX); mkdir -p "$T/rootfs" "$T/md0" "$T/md3"
cleanup() { local m; for m in "$T/md0" "$T/md3" "$T/rootfs"; do mountpoint -q "$m" 2>/dev/null && umount "$m"; done; }
trap cleanup EXIT
run mount -o loop,ro "$FW_DIR/rootfs.arm.ext2" "$T/rootfs"
run mount -o rw,noatime /dev/md0 "$T/md0"
run mount -o rw,noatime /dev/md3 "$T/md3"
run_sh "cp -a '$T/rootfs/.' '$T/md0/'"
run_sh "cp -a '$T/rootfs/var/.' '$T/md3/'"

info "7/8 Setting NAS identity and first-boot actions"
R="$T/md0"
run_sh "printf '%s\n' '#!/bin/sh' '/usr/local/wdc/uboot_env/mac_set.sh $MAC_ADDRS' 'rm -f /etc/init.d/S02mac_set' > '$R/etc/init.d/S02mac_set'"
run chmod +x "$R/etc/init.d/S02mac_set"
run_sh "echo final_tested_ok > '$R/etc/mfgtest_state'"
run_sh "echo '$MBWE_SERIAL' > '$R/etc/serialNumber'"
run_sh "echo '$MBWE_MODEL' > '$R/etc/modelNumber'"
FD="$R/proto/SxM_webui/admin/tools/factoryDefault.sh"
if [ "$DRY_RUN" = 1 ] || [ -f "$FD" ]; then
  run sed -i.orig 's|grep WDC|grep .|g' "$FD"   # factory reset no longer insists on a WD disk
fi
if [ "$ALLOW_NON_WD" = 1 ]; then
  HK="$R/proto/SxM_webui/admin/inc/wixHooks.class"
  warn "--allow-non-wd: patching $HK (UNTESTED)"
  run sed -i.orig "s/\['vendor'\] == 'WDC'/['vendor'] != ''/g" "$HK"
fi
run touch "$R/etc/.factory_restore"   # NAS builds a fresh DataVolume (md2) on first boot
if [ "$DRY_RUN" != 1 ]; then
  for f in etc/init.d/S02mac_set etc/serialNumber etc/modelNumber etc/mfgtest_state etc/.factory_restore etc/fstab; do
    [ -e "$R/$f" ] || die "expected file missing after copy: /$f"
  done
  ok "identity files present; NAS fstab:"; sed 's/^/    /' "$R/etc/fstab"
fi
run sync
cleanup; trap - EXIT
for md in md0 md1 md3 md2; do run "$MDADM" --stop "/dev/$md"; done
rmdir "$T/rootfs" "$T/md0" "$T/md3" "$T" 2>/dev/null || true

info "8/8 Verifying what was written"
[ "$DRY_RUN" = 1 ] && { ok "dry run finished; nothing was changed."; exit 0; }
verify_boot_area
for n in 1 2 3 4; do
  ex=$("$MDADM" --examine "$(part "$n")" 2>&1)
  if echo "$ex" | grep -qi 'bitmap'; then echo "${c_red}BAD${c_off} partition $n has a RAID bitmap"; BOOT_FAIL=1
  elif echo "$ex" | grep -q 'Raid Level : raid1'; then ok "partition $n: RAID-1 member, no bitmap ($(echo "$ex" | awk '/Version/{print "metadata "$3; exit}'))"
  else echo "${c_red}BAD${c_off} partition $n has no RAID superblock"; BOOT_FAIL=1; fi
done
sfdisk -d "$DEV" | sed 's/^/    /'
echo "Boot area md5 now (it changes once the NAS writes the MAC on first boot):"
echo "  $(dd if="$DEV" bs=512 skip="$BOOT_AREA_FIRST" count=$(( BOOT_AREA_END - BOOT_AREA_FIRST )) status=none | md5sum | cut -d' ' -f1)"
[ "$BOOT_FAIL" = 0 ] || die "verification failed; see the BAD lines above. Do not put this disk in the NAS."

echo; ok "${c_bld}Disk is ready.${c_off}"
cat <<EOF

NEXT (RUNBOOK.md scenario C, "First boot"):
  1. sudo udisksctl power-off -b $DEV     then unplug the disk.
  2. With the NAS unplugged: put this disk in BAY 1, leave bay 2 EMPTY.
  3. Plug in power, then PRESS the power button (it does not start by itself).
  4. Wait 3-5 minutes. Find it in the router's device list by MAC $MAC_ADDRS
     (it may briefly use 00:30:e0:00:00:01 before the first-boot MAC setup runs).
  5. Open http://<its IP>, log in admin / admin, finish the setup wizard,
     and wait until the volume status says Good.
  6. Only then add the second disk (RUNBOOK.md scenario D).
EOF
