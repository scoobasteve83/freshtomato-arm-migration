# Tomato64 Migration Audit & Backup Tool (`t64_audit.sh`)

Universal diagnostic and pre-flash backup script for **FreshTomato**, **FreshTomato-T64migration**, and **Tomato64** across Linksys, Netgear, ASUS, D-Link, and Buffalo ARM routers.

## What It Does
1. **Passwordless SSH Setup:** Automatically generates an RSA SSH key (`~/.ssh/id_rsa`) if one does not exist and installs it onto the router (`/etc/dropbear/authorized_keys` and `/root/.ssh/authorized_keys`) on the first run.
2. **Full Migration & Hardware Audit (`audit_report.txt`):** Captures `/proc/mtd` layout and SHA-256 checksums, boot-slot variables (`bootpartition`, `partialboots`), `board_id`, MAC addresses, `/sbin/t64-status`, `/tmp/t64-migration.log`, Wi-Fi/network interfaces, and free RAM/flash.
3. **Bit-Exact Pre-Flash Backups:** Streams `nvram_dump.txt` and raw `.bin` images of critical MTD partitions (`boot`, `nvram`, `devinfo`, `s_env`, `board_data`, etc.) directly over SSH without using `/tmp` RAM on the router, verifying exact byte length and SHA-256 checksums.

## Quick Start
```bash
curl -fsSL https://raw.githubusercontent.com/scoobasteve83/freshtomato-arm-migration/tools/scripts/t64_audit.sh -o t64_audit.sh
chmod +x t64_audit.sh
./t64_audit.sh 192.168.1.1
```
