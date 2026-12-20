# mbwe-rescue

A rescue kit for the **Western Digital My Book World Edition
(White Light)**: the one-bay MBWE I (`WDH1NC`) and two-bay MBWE II (`WDH2NC`).
These are the units with **white light bars** on the front. They are long out of
support; WD no longer offers help.

The folder holds the RAID tool (`mdadm`) and network tools as ready-to-run Linux
binaries, the scripts, and the instructions. The one thing it does not hold is WD's
firmware (01.02.14), which WD still hosts: run `scripts/fw-download.sh` once while
online, then keep a copy of the image with the kit. After that no internet is needed
to rescue the NAS.

> **No warranty. Use at your own risk.** These scripts and instructions write to and
> erase disks. Mistakes can destroy data permanently. Back up first, read each script's
> `--dry-run` output, and double-check the disk you select. The authors accept no
> liability for lost data or damaged hardware. See [LICENSE](LICENSE).

> Not for the older **"blue rings"** My Book World Edition (round blue lights).
> It uses different hardware and firmware. Nothing here works on it.

## Start here: what is wrong?

| Situation | Go to |
|---|---|
| Everything works; I want to check its health | [RUNBOOK.md](RUNBOOK.md#a-routine-health-check) **A** |
| One disk died or the web UI says a disk failed (two-bay) | **B** |
| NAS will not boot from any disk / disks are blank or new / OS is broken | **C** (rescue from scratch) |
| First disk works; now add the second disk and build the mirror | **D** |
| Web UI says *"failed to create volume"* or a disk will not join | **E** |
| NAS powers on but never appears on the network | **F** |
| NAS box itself is dead; I need my files off a disk | **G** |
| After a firmware update or changing the MAC address | **H** |
| Locking it down after a rescue | **I** |

Before starting any scenario, read [RUNBOOK.md](RUNBOOK.md) section **0** (what you
need and how to verify the kit). Background and the exact disk layout are in
[FACTS.md](FACTS.md). What went wrong the first time, and why the scripts work the
way they do, is in [LESSONS.md](LESSONS.md).

## What you need

- A **Linux PC** with an x86-64 (Intel/AMD) processor. A **Ubuntu "live" USB stick**
  booted on any old PC or Intel Mac is fine; nothing gets installed. Keep the stick
  with this kit.
- A **USB-to-SATA adapter** (3.5-inch disks need one with its own power supply).
- An **Ethernet cable**, and an Ethernet port or USB Ethernet adapter on the PC
  (for connecting the NAS directly when it will not show up on the router).
- A Phillips screwdriver to open the NAS case.

## Folder contents

| Path | What it is |
|---|---|
| `RUNBOOK.md` | Step-by-step procedures for every scenario |
| `FACTS.md` | Hardware facts: disk layout, boot area map, RAID, defaults, network behavior |
| `LESSONS.md` | Mistakes and dead ends from a real rescue, and the fixes |
| `CREDITS.md` | Thanks to the people whose work made this possible |
| `mbwe.conf.example` | NAS identity template (serial, model, MAC); copy to `mbwe.conf` |
| `scripts/` | Run on the Linux PC as root (see table below) |
| `nas-scripts/` | Run on the NAS itself over SSH |
| `firmware/` | Download links and checksums for WD firmware 01.02.14 (used) and 01.02.06 (spare); the images are fetched by `scripts/fw-download.sh` |
| `bin/linux-x86_64/` | `mdadm`, `lsblk`, `tcpdump`, `arp-scan` that run without installing anything |
| `bin/alpine-packages/` | The unmodified packages those binaries came from |
| `original/mbwe-2014/` | The 2014 community install script this kit is based on (reference) |
| `docs/references/` | Short summaries of the community guides this kit relied on |
| `tools/verify-kit.sh`, `SHA256SUMS` | Check that no file in the kit is damaged |

### PC scripts (`scripts/`, run with `sudo`)

| Script | Changes disks? | Purpose |
|---|---|---|
| `mbwe-disks.sh` | no | List disks with permanent names, serials, and whether they look like NAS disks |
| `mbwe-inspect.sh` | no | Health report for one NAS disk; compare boot areas of two disks; back up a boot area |
| `mbwe-install.sh` | **yes** | Install firmware on one disk (rescue from scratch); `--boot-area-only` repairs just the boot area |
| `mbwe-wipe.sh` | **yes** | Blank a disk so the NAS adopts it as a new second disk |
| `mbwe-recover-data.sh` | no | Mount the data volume read-only on the PC to copy files off |
| `mbwe-netfind.sh` | no | Find the NAS on a direct cable or the local network |
| `fw-download.sh` | no | Download WD firmware from WD and check its SHA-256 (needs internet) |
| `fw-extract.sh` | no | Unpack a firmware image (done automatically when needed) |

Every script that changes a disk: takes the disk only by its **permanent name**
(`/dev/disk/by-id/...`), refuses mounted system disks and the boot USB stick, makes
you **type the disk's serial number**, supports `--dry-run`, shows every command and
its errors, and saves a log in `logs/`.

## Status of this kit

The manual procedure in `RUNBOOK.md` was carried out end to end on a real WDH2NC in
December 2026 and the NAS was fully restored (both disks mirrored). The scripts
automate those same proven steps and add safety checks. Parts marked **untested**
in the runbook were not exercised on hardware; read them before relying on them.

## Thanks

This kit stands on the work of others, and they deserve the credit:

- **Krzysztof Przygoda** (*iknowsomething* blog), whose 2011-2014 install scripts are the basis of the installer here.
- **The "Hacking WD MyBook World Ed" community** (Wikidot wiki and forum) and its contributors, for the white-light install guides and years of shared findings.
- **SmallNetBuilder**, for showing where the white-light models hide their SSH switch.
- **Martin Hinner**, for early My Book World SSH notes.
- **The Internet Archive**, which kept the community script and pages alive after their hosts vanished.
- **Alpine Linux** and the authors of mdadm, util-linux, tcpdump, libpcap, arp-scan and musl.

Details in [CREDITS.md](CREDITS.md).

## License
The scripts and documentation written for this kit are under the [MIT License](LICENSE).
Other material keeps its own terms:
- `original/mbwe-2014/`: Krzysztof Przygoda's 2014 scripts, included unchanged for
  reference. The author did not state a license; the copyright stays with him.
- `bin/`: third-party programs under their own licenses (see `bin/README.md`).
- WD firmware: WD's property, downloaded from WD, not distributed here.

## Disclaimer
This project is not affiliated with or endorsed by Western Digital. "WD", "My Book"
and "My Book World Edition" are trademarks of their owners. The software is provided
"as is", without warranty of any kind; see [LICENSE](LICENSE).
