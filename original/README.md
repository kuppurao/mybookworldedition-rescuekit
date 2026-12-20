# Original 2014 community scripts (reference only)

`mbwe-2014/` is Krzysztof Przygoda's install kit (last revised 2014-02-07), unchanged
except that web links were replaced with `[link removed]`. It is kept so the method
can be compared and understood. **Use `scripts/mbwe-install.sh` instead.** Differences:

| 2014 script | This kit |
|---|---|
| picks the disk by letter (`DISK_LABEL=sdc`; on many PCs that is the boot stick) | permanent disk name + typed serial confirmation |
| downloads `mdadm` with `apt-get` (needs internet) | bundled `mdadm` |
| downloads firmware from WD (links dead) | firmware included |
| creates arrays with a write-intent bitmap (modern `mdadm` default) | `--bitmap=none` (the NAS cannot add a second disk otherwise) |
| stops every RAID array on the PC | stops only arrays on the target disk |
| hides most output | shows and logs everything; stops at the first error |
| needs a desktop (`gedit`, `palimpsest`) | runs in a plain terminal or over SSH |
| no verification | verifies the boot area, partitions and RAID markers |

The disk offsets, file names and first-boot actions are the same.
