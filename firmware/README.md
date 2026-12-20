# Firmware

The WD firmware images are not stored in this repository. WD still hosts them:

| Version | Date | Size (bytes) | Download | SHA-256 |
|---|---|---|---|---|
| 01.02.14 (used, latest) | Feb 2012 | 55,480,708 | https://download.wdc.com/nas/wdhxnc-01.02.14.img | `d9237574c4d3663a2ffdb6c33504ee1a694c991353589ddc5787b7561585e6a9` |
| 01.02.06 (spare) | Feb 2011 | 50,741,917 | https://download.wdc.com/nas/wdhxnc-01.02.06.img | `6073020ebe939c7ee5376741bd4ef6285cf27386922c050ba2dd9b207b4c13bd` |

The same image serves the one-bay `WDH1NC` and the two-bay `WDH2NC`.
WD's downloads page for the My Book World Edition: https://support.wdc.com/downloads.aspx?p=116

Fetch and verify with the helper script (needs `curl` or `wget`):

    scripts/fw-download.sh            # 01.02.14
    scripts/fw-download.sh 01.02.06

You can also download a file yourself, put it in this folder under its original name
and compare its SHA-256 with the table. The firmware is WD's property; this project
does not license or redistribute it.
