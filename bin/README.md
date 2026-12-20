# Bundled Linux tools

`linux-x86_64/` holds ready-to-run copies of:

| Tool | Version | From package |
|---|---|---|
| `mdadm` | 4.3 | Alpine Linux 3.20 `mdadm-4.3-r0` |
| `lsblk` | 2.40.1 | `lsblk-2.40.1-r1` (util-linux) |
| `tcpdump` | 4.99.4 | `tcpdump-4.99.4-r1` |
| `arp-scan` | 1.10.0 | `arp-scan-1.10.0-r2` |

They carry their own C library (musl) in `lib/`, so they run on any x86-64 Linux
without installing anything: the small wrapper scripts (`mdadm`, `lsblk`, `tcpdump`,
`arp-scan`) start each program through `lib/ld-musl-x86_64.so.1`.

`alpine-packages/` holds the unmodified Alpine `.apk` files these were taken from
(an `.apk` is a gzip'd tar archive; `tar xzf FILE.apk` unpacks it).

## Licenses
These programs are free software. mdadm, util-linux and arp-scan are under the GNU
GPL; tcpdump and libpcap under BSD licenses; musl under the MIT license; OpenSSL
under the Apache 2.0 license. Their source code corresponds to the Alpine Linux 3.20
packages of the exact versions listed above (Alpine "aports" repository and each
project's own release archives).
