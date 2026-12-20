# Facts: White Light My Book World Edition (firmware 01.02.14)

Everything here was read from the firmware, the NAS's own code, or a working unit.

## Identify the hardware

| | White Light (this kit) | Blue Rings (NOT this kit) |
|---|---|---|
| Front | white light bars/lines | round blue light rings |
| Models | WDH1NC (1 bay, "MBWE I"), WDH2NC (2 bays, "MBWE II"); label codes like `WD20000H2NC-00` | model codes overlap with White Light units; go by the lights |
| Firmware | `wdhxnc-01.xx.xx.img` (same file for 1- and 2-bay) | different; boot images do not work here |
| Boot area ends | sector 64320 | sector 48195 |

Using blue-ring rescue images on a white-light unit produces a NAS that never
reaches the network. That was the first dead end of the original rescue.

## Disk layout (512-byte sectors)

| Region | Start | Size (sectors) | Content |
|---|---|---|---|
| Protective MBR + boot pointers | 0 | 1 | GPT protective MBR; bytes 416-431 `2ndMBR`, 432-447 `1stMBR` (16-byte boot pointers) |
| GPT header + table | 1 | 33 | partition table |
| Boot area | 34 | 64286 | hidden boot data, not in any partition, **not mirrored by RAID** |
| Partition 1 | 64320 | 3919872 | `md0` RAID-1, ext3, **system** (`/`), ~1.9 GB |
| Partition 2 | 3984192 | 513984 | `md1` RAID-1, **swap**, ~251 MB |
| Partition 3 | 4498176 | 1976000 | `md3` RAID-1, ext3, **/var**, ~965 MB |
| Partition 4 | 6474176 | rest | `md2` RAID-1 (or other level), XFS, **DataVolume** |

The partition numbers come from `/etc/DSKPART` inside the firmware's root filesystem.
All partitions have type "Linux RAID". The arrays are numbered md0, md1, **md3**, md2
by partition 1-4 (the firmware fixes this; do not "correct" it).

### Inside the boot area

| Sector | Size | File (in firmware) | What |
|---|---|---|---|
| 36 | 1 | `stage1.wrapped` | stage-1 loader |
| 38 | ~217 | `u-boot.wrapped` | U-Boot |
| 274 | 2 | `default_env` | U-Boot settings incl. `mac_adr=` in `bootargs` |
| 290 | 1 | (zero) | upgrade flag; zero = normal boot |
| 336 | ~3113 | `uImage` | Linux kernel |
| 8482 | ~1852 | `uImage.1` | upgrade kernel |
| 16674 | ~483 | `uUpgradeRootfs` | upgrade ramdisk |
| 32178 | 1 | `stage1.wrapped` | backup stage-1 |
| 32180 | ~217 | `u-boot.wrapped` | backup U-Boot |
| 32416 | 2 | settings | backup U-Boot settings |
| 32478 | ~3113 | `uImage` | backup kernel |

- Boot settings: `bootcmd=run select0 load boot || run select0 load2 boot || run lightled select1 load ...`
  (tries disk 0, then disk 1), `bootargs=root=/dev/md0 console=ttyS0,115200 elevator=cfq mac_adr=0x00,0x90,...`.
- The firmware's `default_env` has **no** checksum header. Written raw, U-Boot ignores
  it and uses built-in defaults (which boot fine, with MAC `00:30:e0:00:00:01`).
  On first boot the NAS runs `mac_set.sh`, which rewrites both copies with a 4-byte
  checksum header and the real MAC.
- `setmac.sh` in the firmware writes the second disk's copy only on model `WXLXN`.
  On WDH2NC a MAC change may update only one disk: re-sync (RUNBOOK H).
- To check two disks match: md5 of sector 0 bytes 416-447, and of sectors 34-64319.

## RAID

| Array | Metadata | Notes |
|---|---|---|
| md0, md1, md3 | 0.90 | made by the installer; **must have no write-intent bitmap** |
| md2 | 0.90 from installer; **1.2** when re-created by the web UI | the web UI runs `mdadm -C /dev/md2 -l 1 -n 2 -e 1.2 --assume-clean` |

- NAS `mdadm` is v3.1.1 (Nov 2009). It cannot add members to arrays with an internal
  bitmap: "failed to write superblock". Modern `mdadm` adds bitmaps by default.
- 0.90 metadata sits at the end of each partition, so the ext3 filesystems on
  partitions 1 and 3 can be mounted directly (`mount -o ro,noload /dev/sdX1`).
  1.2 metadata (md2) sits near the start: assemble with `mdadm` before mounting.

## Firmware

| File | Version | Notes |
|---|---|---|
| `firmware/wdhxnc-01.02.14.img` | 01.02.14 (Feb 2012), latest | used; 55,480,708 bytes |
| `firmware/wdhxnc-01.02.06.img` | 01.02.06 (Feb 2011) | spare; the 2014 script also accepted it |

The images are not in the repository. Get them with `scripts/fw-download.sh`; see
`firmware/README.md` for URLs and SHA-256 sums.

Image format: blocks 0 and 15 (5120 bytes each) swapped → `.tar.gz` →
`upgrd-pkg-1nc.wdg` (shell script; payload after `__ARCHIVE_FOLLOWS__` is a `.tar.gz`)
→ files + `md5sum.lst`. `scripts/fw-extract.sh` does all of this.

## Defaults and behavior

| Item | Value |
|---|---|
| Web UI | `http://<IP>/`, user `admin`, password `admin`, pick "Network Storage Manager" |
| SSH | off by default; System → Advanced. User `root`, password `welc0me` |
| SSH algorithms | key exchange `diffie-hellman-group14-sha1`, host key `ssh-rsa` |
| Network | DHCP; if no answer within ~60 s: self-assigned `169.254.x.x` |
| mDNS name | `MyBookWorld.local` (`DeviceModel=WDH2NC`, `Vendor=WDC`) |
| MAC before first-boot setup | `00:30:e0:00:00:01` (firmware default) |
| Power | connecting power = standby; press the power button to boot. Hold ~3 s to shut down |
| Boot time | 3-5 minutes |
| Shell | BusyBox 1.1.1 (`tail -n N`, no `od`, no `strings`) |
| Logs | `/var/log` → RAM, cleared at every power cycle; `/var/log/messages`, `/var/log/mini_httpd.log` |
| Web UI code | `/proto/SxM_webui/admin/` (`inc/wixHooks.class`, `inc/wixVolume.class`, `inc/wixDisk.class`) |
| Shares | `/shares/Public`, `/shares/Download` (bind mounts of `/DataVolume/...`) |
| Disk naming on NAS | bay 1 → `sda`, bay 2 → `sdb` with both disks present; with one disk it is probably `sda` (check the model and serial) |
| Mirror rebuild speed | ~50 MB/s (about 5 h per TB) |

## Not known / not tested
- Whether the NAS boots with a single disk in **bay 2** and bay 1 empty.
- Disks over 2 TB (GPT layout supports it; md2 metadata choice untested).
- Non-WD disks in the web UI (see RUNBOOK "Non-WD disks").
