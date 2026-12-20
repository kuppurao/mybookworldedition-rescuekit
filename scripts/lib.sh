# shellcheck shell=bash
# Shared helpers for the PC-side scripts (run on a Linux PC, as root).
# Sourced by the other scripts; do not run directly.

set -u
set -o pipefail

KIT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
FW_DIR_DEFAULT="$KIT_DIR/firmware/extracted-01.02.14"
LOG_DIR="${MBWE_LOG_DIR:-$KIT_DIR/logs}"
DRY_RUN=${DRY_RUN:-0}

# ---- Disk layout of a White Light MBWE disk (from firmware 01.02.14) ----
# Sectors are 512 bytes. See FACTS.md for the full map.
BOOT_AREA_FIRST=34          # first sector after the GPT header/array
BOOT_AREA_END=64320         # first sector of partition 1 (exclusive end of boot area)
P1_START=64320;   P1_SIZE=3919872   # md0  system  (ext3)   ~1.9 GB
P2_START=3984192; P2_SIZE=513984    # md1  swap             ~251 MB
P3_START=4498176; P3_SIZE=1976000   # md3  /var    (ext3)   ~965 MB
P4_START=6474176                    # md2  DataVolume (XFS) rest of disk
STAGE1_START=36; UBOOT_START=38; MAC_START=274; UPGRADE_FLAG_OFFSET=290
KERNEL_START=336; INITK_START=8482; INITRD_START=16674
STAGE1_BACKUP_START=32178; UBOOT_BACKUP_START=32180
MAC_BACKUP_START=32416; KERNEL_BACKUP_START=32478
MBR2ND_BYTE=416; MBR1ST_BYTE=432    # 16-byte boot pointers inside sector 0

# ---------------------------------------------------------------------------
c_red=$'\e[31m'; c_grn=$'\e[32m'; c_yel=$'\e[33m'; c_bld=$'\e[1m'; c_off=$'\e[0m'

start_log() {
  mkdir -p "$LOG_DIR"
  LOG_FILE="$LOG_DIR/$(basename "$0" .sh)-$(date +%Y%m%d-%H%M%S).log"
  exec > >(tee -a "$LOG_FILE") 2>&1
  echo "Log file: $LOG_FILE"
  echo "Started:  $(date)   Kit: $KIT_DIR   Dry run: $DRY_RUN"
}

info() { echo "${c_bld}==>${c_off} $*"; }
ok()   { echo "${c_grn}OK${c_off}  $*"; }
warn() { echo "${c_yel}WARNING:${c_off} $*"; }
die()  { echo "${c_red}STOP:${c_off} $*" >&2; exit 1; }

# Run a command, showing it first. Output is never hidden: every error is visible
# and logged (lesson: WD's own code sent everything to /dev/null).
run() {
  echo "${c_bld}\$${c_off} $*"
  if [ "$DRY_RUN" = 1 ]; then return 0; fi
  "$@" || die "command failed (exit $?): $*"
}

# Like run, but a failure is only reported, not fatal (for cleanup steps such as
# clearing RAID markers that may not exist).
try() {
  echo "${c_bld}\$${c_off} $*"
  if [ "$DRY_RUN" = 1 ]; then return 0; fi
  "$@" || echo "    (exit $? - ignored, this step is allowed to fail)"
}

# Same as run, but for shell pipelines/redirections given as one string.
run_sh() {
  echo "${c_bld}\$${c_off} $1"
  if [ "$DRY_RUN" = 1 ]; then return 0; fi
  bash -o pipefail -c "$1" || die "command failed (exit $?): $1"
}

require_root() {
  [ "$DRY_RUN" = 1 ] && return 0
  [ "$(id -u)" = 0 ] || die "run this as root:  sudo $0 $*"
}

require_linux() {
  [ "$(uname -s)" = Linux ] || die "this script must run on a Linux PC (booted Ubuntu USB is fine)."
}

# Use the system mdadm if present, else the bundled one (needs no internet).
pick_mdadm() {
  if command -v mdadm >/dev/null 2>&1; then
    MDADM=$(command -v mdadm)
  elif [ "$(uname -m)" = x86_64 ] && [ -x "$KIT_DIR/bin/linux-x86_64/mdadm" ]; then
    MDADM="$KIT_DIR/bin/linux-x86_64/mdadm"
  else
    die "mdadm not found and the bundled copy only runs on x86_64 Linux. See RUNBOOK.md 'Tools'."
  fi
  echo "Using mdadm: $MDADM ($("$MDADM" --version 2>&1 | head -1))"
}

require_tools() {
  local missing=() t
  for t in "$@"; do command -v "$t" >/dev/null 2>&1 || missing+=("$t"); done
  [ ${#missing[@]} -eq 0 ] || die "missing tools: ${missing[*]} (all are standard on Ubuntu)."
}

# Resolve a disk given as /dev/disk/by-id/... (preferred) and run safety checks.
# Sets: DISK_ID, DEV (/dev/sdX), DEV_NAME (sdX), DISK_SERIAL, DISK_MODEL, DISK_BYTES
resolve_disk() {
  local arg=$1
  case "$arg" in
    /dev/disk/by-id/*) ;;
    *) die "give the disk by its permanent name, e.g. /dev/disk/by-id/ata-WDC_WD10EARS-..._WD-WCAZ...
       Letters like /dev/sdb change between reboots. List names with:  sudo scripts/mbwe-disks.sh" ;;
  esac
  [ -e "$arg" ] || die "$arg does not exist. Is the disk connected? List disks: sudo scripts/mbwe-disks.sh"
  case "$arg" in *-part[0-9]*) die "$arg is a partition. Give the whole disk (no -partN)." ;; esac
  DISK_ID=$arg
  DEV=$(readlink -f "$arg"); DEV_NAME=$(basename "$DEV")
  [ -b "$DEV" ] || die "$DEV is not a block device."
  DISK_SERIAL=$(lsblk -dno SERIAL "$DEV" 2>/dev/null | tr -d ' ')
  # Many USB-SATA adapters hide the serial from lsblk; try udev, then the name itself
  # (by-id names end in _SERIAL, e.g. ata-WDC_WD10EARS-00MVWB0_WD-WCAZ12345678).
  [ -n "$DISK_SERIAL" ] || DISK_SERIAL=$(udevadm info --query=property --name="$DEV" 2>/dev/null | sed -n 's/^ID_SERIAL_SHORT=//p' | head -1)
  [ -n "$DISK_SERIAL" ] || DISK_SERIAL=$(basename "$arg" | sed 's/.*_//; s/-0:0$//')
  DISK_MODEL=$(lsblk -dno MODEL "$DEV" 2>/dev/null | sed 's/ *$//')
  DISK_BYTES=$(lsblk -dbno SIZE "$DEV")
}

# Refuse disks that are clearly not a NAS disk being worked on.
safety_checks() {
  local root_src root_disk mnt
  root_src=$(findmnt -no SOURCE / 2>/dev/null || true)
  root_disk=$(lsblk -no PKNAME "$root_src" 2>/dev/null | head -1)
  [ -n "$root_disk" ] && [ "$root_disk" = "$DEV_NAME" ] && die "$DEV holds this PC's running system."
  mnt=$(lsblk -nro MOUNTPOINTS "$DEV" 2>/dev/null | grep -v '^$' || true)
  if [ -n "$mnt" ]; then
    warn "$DEV has mounted filesystems:"; echo "$mnt"
    if echo "$mnt" | grep -qE '^/(cdrom|isodevice|run/live|rofs)|casper'; then
      die "$DEV looks like the USB stick this PC booted from."
    fi
    info "Unmounting them (desktop auto-mounts are expected)."
    local m
    while read -r m; do [ -n "$m" ] && run umount "$m"; done <<< "$mnt"
  fi
  if lsblk -no TYPE "$DEV" | grep -q rom; then die "$DEV is an optical drive."; fi
  local gb=$(( DISK_BYTES / 1000000000 ))
  [ "$gb" -ge 10 ] || die "$DEV is only ${gb} GB; a NAS disk is much larger."
}

show_disk() {
  echo
  echo "  Disk name : $DISK_ID"
  echo "  Device now: $DEV   (letters can change; the name above does not)"
  echo "  Model     : ${DISK_MODEL:-unknown}"
  echo "  Serial    : ${DISK_SERIAL:-unknown}"
  echo "  Size      : $(( DISK_BYTES / 1000000000 )) GB ($DISK_BYTES bytes)"
  echo "  Partitions:"; lsblk -o NAME,SIZE,FSTYPE,LABEL,MOUNTPOINTS "$DEV" | sed 's/^/    /'
  echo
}

# Ask the operator to type the disk serial. Prevents wiping the wrong disk.
confirm_serial() {
  local what=$1 typed
  [ -n "${DISK_SERIAL:-}" ] || die "cannot read the serial of $DEV; refusing destructive action."
  if [ "${ASSUME_SERIAL:-}" = "$DISK_SERIAL" ]; then ok "serial confirmed by --confirm-serial"; return; fi
  echo "${c_red}${c_bld}This will $what on the disk above. Everything on it is lost.${c_off}"
  read -r -p "Type the disk's serial ($DISK_SERIAL) to continue, anything else to stop: " typed
  [ "$typed" = "$DISK_SERIAL" ] || die "serial not confirmed; nothing was changed."
}

# Stop any md arrays that use partitions of this disk (desktop may auto-assemble them).
stop_arrays_on_disk() {
  local md members
  [ -r /proc/mdstat ] || return 0
  for md in $(awk '/^md[0-9a-z_]+ *:/{print $1}' /proc/mdstat); do
    members=$(awk -v m="$md" '$1==m{for(i=5;i<=NF;i++)print $i}' /proc/mdstat)
    if echo "$members" | grep -q "^${DEV_NAME}[0-9]"; then
      info "Array /dev/$md uses $DEV_NAME; stopping it."
      run "$MDADM" --stop "/dev/$md"
    fi
  done
}

part() { # part N  -> partition device path of the target disk
  local n=$1
  if [ -e "${DISK_ID}-part$n" ]; then readlink -f "${DISK_ID}-part$n"; else echo "${DEV}$n"; fi
}

wait_for_partitions() {
  [ "$DRY_RUN" = 1 ] && return 0
  partprobe "$DEV" 2>/dev/null || blockdev --rereadpt "$DEV" 2>/dev/null || true
  udevadm settle 2>/dev/null || sleep 3
  local n
  for n in 1 2 3 4; do [ -b "$(part "$n")" ] || die "partition $n did not appear on $DEV."; done
}

# Unpacks firmware/wdhxnc-01.02.14.img into FW_DIR the first time it is needed.
# (The unpacked root filesystem is 100 MiB, too large to keep in git.)
ensure_firmware_extracted() {
  local fw=$1 img="$KIT_DIR/firmware/wdhxnc-01.02.14.img"
  [ -f "$fw/rootfs.arm.ext2" ] && return 0
  [ "$fw" = "$FW_DIR_DEFAULT" ] || die "firmware folder $fw is incomplete."
  [ -f "$img" ] || die "firmware image $img is missing. Run: $KIT_DIR/scripts/fw-download.sh"
  info "Unpacking firmware (first use only, about 10 seconds)"
  "$KIT_DIR/scripts/fw-extract.sh" "$img" "$fw" || die "firmware unpack failed."
}

# Checks a firmware directory: required files and WD's own md5 list.
check_firmware_dir() {
  local fw=$1 f
  ensure_firmware_extracted "$fw"
  for f in stage1.wrapped u-boot.wrapped uImage uImage.1 uUpgradeRootfs rootfs.arm.ext2 \
           default_env 1stMBR 2ndMBR md5sum.lst fw.ver; do
    [ -f "$fw/$f" ] || die "firmware file missing: $fw/$f"
  done
  ( cd "$fw" && md5sum -c --quiet md5sum.lst ) || die "firmware files in $fw fail WD's md5 check."
  ok "firmware $(cat "$fw/fw.ver") in $fw passes WD's md5 check"
}
