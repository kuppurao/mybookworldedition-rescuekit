# Lessons from a real rescue (December 2026)

A two-bay WDH2NC with a corrupted OS was brought back to a full two-disk mirror.
It took two days. These are the things that cost time, in order of impact.

1. **Identify the exact hardware first.** The first day went into a rescue guide and
   disk images for the older *blue rings* model. Every step "worked" and the NAS never
   came up. The front lights (white bars vs blue rings) settle this in one second.

2. **Hidden errors mislead.** The web UI said only "failed to create volume". WD's code
   runs every command with output sent to `/dev/null`. Running the same command by hand
   showed the real error in seconds: `mdadm: failed to write superblock to /dev/sdb1`.
   Every script in this kit shows and logs all output.

3. **Mixing tool generations fails without warning.** The 2014 community script builds
   the arrays on a modern Linux PC. Modern `mdadm` adds a write-intent bitmap by
   default. The NAS's 2009 `mdadm` can read those arrays but cannot add a second disk to
   them. Fix: `--bitmap=none` at creation (now built in), or `mdadm --grow --bitmap=none`.

4. **Test one layer at a time.** "The router shows nothing" looked like "it does not
   boot". A cable straight into a PC plus `tcpdump` showed the NAS booted fine and was
   asking for an address. Power → link light → packets → services → disk writes → RAID:
   checking each layer separately found the real fault.

5. **Never trust drive letters.** `sda`/`sdb`/`sdc` changed several times during the
   rescue, including once between two commands. Use `/dev/disk/by-id/...` names and
   confirm the serial before every write. At one point a check caught that "sda" had
   become a different disk.

6. **The boot area is not mirrored.** RAID copies partitions only. The hidden boot area
   (loader, kernel, MAC) must exist on both disks for either to boot the NAS alone.
   Compare checksums after every change (`nas-health.sh`).

7. **The NAS starts in standby.** Plugging in power does not boot it; the power button
   does. After the setup wizard it may switch itself off. Both looked like failures.

8. **Search by more than one MAC.** Before its first-boot setup the NAS uses the
   firmware default MAC `00:30:e0:00:00:01`, not the one on the label.

9. **Default tools are missing on live USB sticks.** Ubuntu's live session has no
   `mdadm`, `tcpdump` or `arp-scan`, and installing them needs internet. The kit
   carries its own copies.

10. **Mistakes made during the rescue, caught by checking results before moving on:**
    a partition command that placed partition 4 in the boot area (fixed before
    formatting); filters that would have hidden the NAS's default MAC; unclear wording
    in a cable test; a wrong theory that the MAC setup broke booting.

11. **Archives disappear.** WD's firmware download pages and the community script's host
    went away. The Internet Archive still had them. As of December 2026 WD's file server
    still serves the images; `firmware/README.md` has the links and SHA-256 sums, and the
    community script is kept in `original/`. Download the firmware once and keep a copy.
