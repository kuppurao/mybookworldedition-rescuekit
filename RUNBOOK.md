# Runbook: White Light My Book World Edition

Every procedure assumes you have read **section 0** once. Commands in grey boxes are
typed exactly as shown, except values in `<ANGLE BRACKETS>`, which you replace.

Where a step is marked **(proven)** it was done on real hardware during the rescue
this kit came from. **(untested)** means it follows from the firmware's own code
but was not exercised.

---

## 0. Before any scenario

### 0.1 What you need
- Linux PC, x86-64 (a booted **Ubuntu live USB** is fine; tested with Ubuntu 26.04).
- USB-to-SATA adapter (powered, for 3.5-inch disks), Ethernet cable, screwdriver.
- This kit on a USB stick or on the PC.
- The WD firmware image, if you will install firmware (scenarios C and H): run
  `scripts/fw-download.sh` once while online, then keep the file in `firmware/`.

### 0.2 Open a terminal and become root
On Ubuntu: press Ctrl+Alt+T, then:
```
sudo -i
cd /path/to/mbwe-rescue          # where this kit is, e.g. /media/ubuntu/USBSTICK/mbwe-rescue
```
If the kit is on a USB stick formatted FAT/exFAT, scripts lose their "executable" flag.
Run them with `bash scripts/NAME.sh` instead of `scripts/NAME.sh`; it works the same.

### 0.3 Check the kit is not damaged
```
bash tools/verify-kit.sh
```
It must end with `ALL FILES OK`. If not, use another copy of the kit.

### 0.4 Find disks by their PERMANENT name
Drive letters (`sda`, `sdb`, `sdc`) **change** when disks are plugged in or the PC
reboots. During the original rescue they changed several times. Every script
therefore takes the disk's permanent name:
```
scripts/mbwe-disks.sh
```
Use the `Permanent name:` line (it looks like
`/dev/disk/by-id/ata-WDC_WD10EARS-00MVWB0_WD-WCAZ12345678` or `usb-...`).
The serial number in that name is also printed on the disk's own label.

### 0.5 The NAS's identity (`mbwe.conf`)
Turn the NAS over. The label shows **S/N** (e.g. `WU2NC1234567`), **MAC**
(e.g. `00:90:A9:12:34:56`) and the model (`WDH2NC` two-bay, `WDH1NC` one-bay).
```
cp mbwe.conf.example mbwe.conf
nano mbwe.conf                   # fill in the three values, Ctrl+O Enter, Ctrl+X
```

### 0.6 Getting a shell on the NAS (needed for B, E, H)
1. Web UI → **System → Advanced** → enable **SSH Access**.
2. From the PC (the NAS's SSH server is from ~2010; modern SSH needs these options):
   ```
   ssh -o KexAlgorithms=+diffie-hellman-group14-sha1 -o HostKeyAlgorithms=+ssh-rsa \
       -o PubkeyAcceptedAlgorithms=+ssh-rsa root@<NAS-IP>
   ```
   Password: `welc0me` (with a zero) unless you changed it.
   - "REMOTE HOST IDENTIFICATION HAS CHANGED": expected after a reinstall (new keys).
     Check the IP belongs to the NAS's MAC in your router, then
     `ssh-keygen -R <NAS-IP>` and connect again.
   - "no matching cipher": add `-o Ciphers=+aes128-cbc`.
3. Copy the NAS scripts over, from the PC, same options with `scp -O`:
   ```
   scp -O -o KexAlgorithms=+diffie-hellman-group14-sha1 -o HostKeyAlgorithms=+ssh-rsa \
       -o PubkeyAcceptedAlgorithms=+ssh-rsa nas-scripts/*.sh root@<NAS-IP>:/tmp/
   ```
   If `scp` fails, copy them onto the NAS's `Public` share from any computer and use
   `/shares/Public/...` instead of `/tmp/...`, or paste their contents with `cat > /tmp/x.sh`.
4. The NAS shell is BusyBox from 2009: `tail` needs `-n 20` (not `-20`), there is no
   `od`, and `/var/log` is wiped at every power cycle.

### 0.7 Golden rules
- Never write to a disk you identified only by letter.
- Never pull a disk or power off while `/proc/mdstat` shows `recovery` or `resync`.
- Never boot the two disks separately and then put them back together without a
  rebuild: each would have its own changes, and one set would be overwritten.
- Copy nothing to the shares unless `/DataVolume` is mounted (see A).

---

## A. Routine health check

1. Web UI → **Storage**: volume **Good**, both disks present.
2. Over SSH (0.6): `sh /tmp/nas-health.sh`
   - Every array `[2/2] [UU]`.
   - Both disks: `partition1_start=64320`.
   - Both boot-area lines identical (means **either disk can start the NAS**).
   - Bitmaps: `none (good)`.
   - DataVolume mounted.
3. If the boot areas differ: scenario **H**.

---

## B. One disk failed (two-bay; NAS still running on the other)

**Goal:** replace the bad disk; the NAS copies everything onto the new one.

1. **Find which disk failed.** Web UI → Storage shows Disk 1 / Disk 2 state, or over SSH:
   `cat /proc/mdstat` — the healthy disk is the one still listed (`sda1[0]` etc.).
   Bay 1 is usually `sda`, bay 2 `sdb`, **but** with one disk missing the remaining
   disk may be called `sda` whatever bay it is in. Check the model/serial:
   `cat /sys/block/sda/device/model`.
2. **Back up anything precious first** (copy files off over the network). A single
   disk is now holding everything.
3. **Get a replacement**: same size or **larger**. WD disks are strongly preferred:
   the web UI only builds volumes on disks whose vendor reads `WDC`
   (see "Non-WD disks" at the end).
4. **Blank the replacement** if it was ever used (it must look new to the NAS).
   On the PC: `scripts/mbwe-wipe.sh --disk <PERMANENT-NAME>`. A brand-new disk
   needs nothing.
5. **Swap the disk.** Shut down from the web UI or hold the power button ~3 s until
   all lights go off. Unplug power. Replace the failed disk in **its** bay. Plug in,
   press the power button.
6. **Let the NAS adopt it.** Web UI → Storage. If it offers to rebuild/add the disk,
   do that. Watch progress over SSH with `cat /proc/mdstat`.
7. **If the web UI fails or offers nothing** (proven path, manual):
   ```
   sh /tmp/nas-add-disk.sh <NEW>          # NEW = sda or sdb, the new disk
   ```
   It refuses if `<NEW>` is part of an array, smaller than the good disk, or if the
   good disk is not running. It asks you to type `ERASE <NEW>`.
8. **Wait.** About 5 hours per TB. Until every array shows `[UU]`, do not power off.
9. **Confirm both disks can boot:** `sh /tmp/nas-health.sh` (boot-area lines match).
   If not: `sh /tmp/nas-sync-bootarea.sh <GOOD> <NEW>`.

### B2. The remaining disk will not start the NAS
1. Move it to **bay 1** with bay 2 empty and power on (booting from bay 2 alone was
   not tested).
2. Still nothing after 10 minutes: connect it to the PC and inspect it:
   `scripts/mbwe-inspect.sh --disk <PERMANENT-NAME>`.
   - "stage-1 loader area is all zeros" or no boot settings: repair only the boot area,
     data untouched: `scripts/mbwe-install.sh --disk <PERMANENT-NAME> --boot-area-only`
     (untested on hardware; it writes exactly what a full install writes there).
   - Partition 1 not at 64320, or no RAID markers: the disk is not a usable NAS disk.
     Recover data (G) if it held any, then rescue from scratch (C).
3. Put it back in bay 1 and power on. If it now boots with the default MAC
   `00:30:e0:00:00:01`, set the real one: scenario **H** step 3.

---

## C. Rescue from scratch (proven)

Use when no disk boots the NAS, the OS is corrupt, or you start with new disks.
**This erases the disk you install on.** If it held files you need, do G first.

1. Fill in `mbwe.conf` (0.5). Connect **only the one disk** you will install on.
2. Find its permanent name: `scripts/mbwe-disks.sh`.
3. Rehearse: `scripts/mbwe-install.sh --disk <PERMANENT-NAME> --dry-run`
   (prints every command, changes nothing).
4. Install: `scripts/mbwe-install.sh --disk <PERMANENT-NAME>`
   Type the disk's serial when asked. Takes about 2 minutes. It must end with
   `Disk is ready.` and no `BAD` lines. If it stops, the message names the step;
   the full log is in `logs/`.
5. Power the disk off: `udisksctl power-off -b /dev/sdX` (the script prints the exact command).
6. **First boot:**
   - NAS unplugged. Disk into **bay 1**. Bay 2 **empty**.
   - Plug in power. The front light flashes once and goes out: the NAS is in standby.
     **Press the power button.**
   - Lights come on and blink while it boots (3-5 min). On first boot it also sets
     its MAC and builds the DataVolume.
7. **Find it:** router device list, MAC from `mbwe.conf`. If it is not there after
   10 minutes, scenario **F**.
8. **Web UI:** `http://<NAS-IP>` → login `admin` / `admin` → setup wizard.
   After **Finish** the NAS may turn itself off (all lights off, network light on):
   press the power button again.
9. **Check:** Storage shows the volume; then over SSH `sh /tmp/nas-health.sh`.
10. Two-bay unit: continue with **D**. Then do **I**.

---

## D. Add the second disk and build the mirror (proven)

1. **Blank the second disk** on the PC: `scripts/mbwe-wipe.sh --disk <PERMANENT-NAME>`.
   (A disk with leftover RAID data can confuse the NAS.)
2. Shut the NAS down (hold power ~3 s until lights off), unplug, insert the disk into
   **bay 2**, plug in, press power.
3. Web UI → Storage → **Manage RAID** → choose **Mirror** → Submit.

   | Option | Space (2 × 1 TB) | One disk dies |
   |---|---|---|
   | **Mirror** (RAID 1) | 1 TB | **data safe** |
   | Span / Stripe | 2 TB | everything lost |
   | JBOD | 2 × 1 TB volumes | that disk's data lost |

4. Status goes **Formatting** (a few minutes) → **Good**.
   If it says **"failed to create volume"**: scenario **E**.
5. Over SSH: `sh /tmp/nas-health.sh`. All four arrays `[2/2] [UU]`
   (they may first show `recovery`; wait). Boot areas must match; if not: **H** step 4.

---

## E. "Failed to create volume" / a disk will not join (proven)

**Cause found during the original rescue:** the arrays had a **write-intent bitmap**
(created by a modern Linux `mdadm`). The NAS's own `mdadm` (v3.1.1, 2009) fails to add
a new member to such arrays. The web UI hides the error. The installer in this kit
now creates arrays without bitmaps, so this should not recur with kit-made disks.

1. Over SSH: `cat /proc/mdstat`. A line `bitmap: 1/1 pages` under an array = cause.
2. Remove bitmaps (safe; they only speed up resyncs) and add the disk by hand,
   for each array that lacks the new disk (`sdb` here; adjust):
   ```
   mdadm --grow /dev/md0 --bitmap=none
   mdadm /dev/md0 -a /dev/sdb1
   mdadm --grow /dev/md1 --bitmap=none
   mdadm /dev/md1 -a /dev/sdb2
   mdadm --grow /dev/md3 --bitmap=none
   mdadm /dev/md3 -a /dev/sdb3
   cat /proc/mdstat
   ```
   Wait until all show `[UU]`, reboot the NAS from the web UI, then retry **Mirror** (D3).
   Or let the script do all of it: `sh /tmp/nas-add-disk.sh sdb`.
3. If adding still fails, find the real error by running what the UI runs, without
   hiding output. The code is in `/proto/SxM_webui/admin/inc/wixVolume.class`
   (function `CreateVolume`) and `wixHooks.class`. Its steps per disk:
   partition (if new) → zero superblocks → size check → add to md0/md1/md3 →
   finally `mdadm -C /dev/md2 -l 1 -n 2 -e 1.2 --assume-clean sda4 sdb4`.
   Run the failing step by hand and read the message. Also:
   `dmesg | tail -n 60` for disk I/O errors.

---

## F. NAS powers on but is not on the network (proven diagnosis)

Work down the list; each step rules something out.

1. **Is it on?** Plugging in power only puts it in standby (one flash, then dark).
   Press the power button. If all front lights are off but the network port light is
   green, it is in standby or shut down (e.g. after the setup wizard): press power.
2. **Router side:** another device on the same cable and router port gets an address?
   If not, the cable/port is the problem.
3. **Direct cable test.** Cable from the NAS straight into the PC's Ethernet port.
   ```
   ip -br link                                   # find the Ethernet name, e.g. enp3s0 / enxAABBCC...
   scripts/mbwe-netfind.sh --listen <IFACE>
   ```
   Power the NAS on. Readings:
   - `carrier 0`: no link at all → cable or NAS port.
   - Nothing appears in 5 min, carrier 1 → the NAS is not booting far enough to start
     its network (boot area or disk problem: B2 / C).
   - `BOOTP/DHCP, Request from 00:90:a9:...` repeating → **it booted fine** and is
     asking for an address. With no DHCP server on the cable, after ~60 s it takes a
     `169.254.x.x` address and announces `MyBookWorld.local`.
4. **Use the web UI over the direct cable:** in a browser on that PC open
   `http://169.254.x.x` (the address seen in step 3, or run
   `scripts/mbwe-netfind.sh --scan <IFACE>`). Log in admin/admin. Set networking to
   **DHCP** (or a fixed address on your home network), then move the cable back to
   the router and power-cycle the NAS.
5. **Note on searching by MAC:** before its first-boot setup the NAS may use the
   firmware default MAC `00:30:e0:00:00:01`. Look for both that and the label MAC.
6. **Light patterns** seen during the original rescue (unofficial):
   top light blinking with no network = not booting (wrong firmware, missing boot area);
   lights blinking steadily during first boot = building DataVolume (wait).

---

## G. Get files off a disk on a PC (NAS box dead) (untested as a script; standard Linux)

1. Connect **one** NAS disk (either disk of a mirror holds everything).
2. `scripts/mbwe-recover-data.sh --disk <PERMANENT-NAME>`
3. Files appear read-only under `/mnt/mbwe-data` (folders `Public`, `Download`, ...).
   Copy them off: `rsync -a /mnt/mbwe-data/ /path/to/somewhere/`
4. When done: `scripts/mbwe-recover-data.sh --stop`.

The data volume is old-format (V4) XFS. Linux kernels may drop V4 support around 2030.
Ubuntu 26.04 mounts it. Keep an old Ubuntu live USB with the kit for this reason.

---

## H. After a firmware update or a MAC change (keep both disks bootable)

The hidden boot area (boot loader, MAC, kernel) is **not** mirrored by RAID.
WD's tools update the second disk only on some models.

1. SSH in (0.6).
2. `sh /tmp/nas-health.sh` → compare the two boot-area lines.
3. To set or reset the MAC (e.g. after `--boot-area-only` or if it shows
   `00:30:e0:00:00:01`):
   ```
   /usr/local/wdc/uboot_env/mac_set.sh <MAC-FROM-LABEL>
   ```
   Reboot the NAS from the web UI.
4. If the boot areas differ, copy from the disk that boots to the other:
   ```
   sh /tmp/nas-sync-bootarea.sh sda sdb
   ```
   It changes only the boot area, never partitions or data, and prints both checksums
   afterwards; they must be identical.

---

## I. Lock it down (after any rescue)

The firmware dates from 2012 and gets no security fixes. Treat it as home-network only.
1. Web UI: change the `admin` password.
2. SSH: `passwd` (root's default is `welc0me`). Then disable SSH in System → Advanced.
3. Leave remote access (MioNet / WD remote) disabled. No router port-forwarding to the NAS.
4. Reserve the NAS's IP address for its MAC in the router.
5. Test: copy a few files to `Public`, read them back, compare.
6. A mirror protects against **one disk** failing only. Keep a second copy of anything
   important somewhere else.

---

## Non-WD disks (untested)

- The web UI's volume code only counts disks whose vendor reads `WDC`
  (`wixHooks.class`, `CreateVolume`). A non-WD disk is ignored, so Mirror fails.
- `scripts/mbwe-install.sh --allow-non-wd` patches that check on a freshly installed
  disk. `nas-scripts/nas-add-disk.sh` does not care about the vendor.
- The factory-reset script's WD check is always patched by the installer (as the
  2014 community script did).

## Tools

The PC scripts use the system's `mdadm` if present, otherwise the bundled one in
`bin/linux-x86_64/`. The bundled tools run on any x86-64 Linux with nothing to
install (they carry their own C library). Run them directly if needed:
`bin/linux-x86_64/mdadm --examine /dev/sdX1`. On an ARM PC (Raspberry Pi, Apple
Silicon VM) the bundled tools will not run; install `mdadm` with the package manager.
