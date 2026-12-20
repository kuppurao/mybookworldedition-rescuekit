# Sources (short summaries)
This kit relied on the community pages below. They were read and summarised in
December 2026. The original texts are not reproduced here; search for the titles to
find their current homes. Authors and sources are credited in `../../CREDITS.md`.

## "Ultra Fast Install For My Book World Edition I and II (White Light)"
Source: "Hacking WD MyBook World Ed" wiki (Wikidot).
Describes Krzysztof Przygoda's three-script installer for firmware 01.02.06 and
01.02.12. It works for one-bay and two-bay units with any disk size (the author
recommends WD Caviar Green disks). Steps: boot Ubuntu, edit a small config file (disk
label, model, serial, MAC), run `mbwe-install.sh`, put the disk in the NAS, wait about
three minutes, log in to the web UI. On a two-bay unit only one disk is prepared; the
NAS adopts the second.

## "Install Clean HDD in (white light) My Book World Edition"
Source: same wiki.
The manual method behind the scripts. Decode the WD firmware image (swap blocks 0 and
15, unpack the nested archives, check md5 sums), write the boot area with `dd` at fixed
sector offsets (MBR, stage 1, u-boot, MAC, kernel, upgrade rootfs and kernel, backup
copies, clear the upgrade flag), then create the partitions and RAID arrays and let the
first boot do a factory reset. Notes: offsets changed with firmware 01.01.18 and later;
use 0.90 RAID metadata; watch the disk's sector size; the kernel boot command is
checksum-protected, so the MAC cannot be edited as plain text. Boot-area offsets in
`FACTS.md` come from here and were checked against real disks.

## Przygoda's blog post introducing the install scripts (April 2011)
Source: *iknowsomething* blog (Internet Archive copy).
Explains why a new or broken-boot disk will not start in a White Light unit (the OS
lives on the disk and WD offers no repair procedure) and presents the script as the fix.
Warns that it erases the disk, and suggests copying data off first (the data volume is
partition 4). Recommends Ubuntu 10.10 for the install.

## SmallNetBuilder, "How To Back Up NAS to NAS - Part 3"
Source: SmallNetBuilder.
Shows the SSH root-access switch on the System > Advanced page of White Light units
(firmware 1.00.14 and later), the default root login, and how the author used the
unit as an rsync target. This kit uses it only for the location of the SSH switch.
