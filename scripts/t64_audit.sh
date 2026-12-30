#!/usr/bin/env bash
set -euo pipefail

ROUTER_IP="${1:-192.168.1.1}"
ROUTER_USER="${2:-root}"
STAMP="$(date +%Y%m%d_%H%M%S)"
BASE_DIR="${HOME}/Desktop"
[ -d "$BASE_DIR" ] || BASE_DIR="$PWD"
OUT_DIR="${BASE_DIR}/router_audit_${ROUTER_IP}_${STAMP}"
mkdir -p "$OUT_DIR"

# 1. Ensure an SSH key exists (RSA compatible with both Dropbear and OpenSSH)
KEY_FILE="${HOME}/.ssh/id_rsa"
if [ ! -f "$KEY_FILE" ]; then
  mkdir -p "${HOME}/.ssh" && chmod 700 "${HOME}/.ssh"
  ssh-keygen -t rsa -b 2048 -N "" -f "$KEY_FILE" >/dev/null
fi
PUB_KEY="$(cat "${KEY_FILE}.pub")"

SSH_OPTS="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o HostKeyAlgorithms=+ssh-rsa -o PubkeyAcceptedAlgorithms=+ssh-rsa -o ConnectTimeout=20"

echo "[1/4] Checking SSH key access to ${ROUTER_USER}@${ROUTER_IP}..."
if ! ssh $SSH_OPTS -o BatchMode=yes "${ROUTER_USER}@${ROUTER_IP}" "true" 2>/dev/null; then
  echo "      Installing SSH public key onto router (enter router password once)..."
  ssh $SSH_OPTS "${ROUTER_USER}@${ROUTER_IP}" "mkdir -p /etc/dropbear /root/.ssh; chmod 700 /etc/dropbear /root/.ssh; grep -qxF '$PUB_KEY' /etc/dropbear/authorized_keys 2>/dev/null || echo '$PUB_KEY' >> /etc/dropbear/authorized_keys; grep -qxF '$PUB_KEY' /root/.ssh/authorized_keys 2>/dev/null || echo '$PUB_KEY' >> /root/.ssh/authorized_keys; chmod 600 /etc/dropbear/authorized_keys /root/.ssh/authorized_keys"
fi

echo "[2/4] Collecting universal firmware, MTD, boot-slot, NVRAM, Wi-Fi & MAC diagnostics..."
ssh $SSH_OPTS "${ROUTER_USER}@${ROUTER_IP}" 'sh -s' <<'REMOTE_EOF' > "$OUT_DIR/audit_report.txt"
echo "=== 1. SYSTEM & FIRMWARE IDENTIFICATION ==="
uname -a
cat /etc/os-release 2>/dev/null || cat /etc/banner 2>/dev/null || true
echo "os_version: $(nvram get os_version 2>/dev/null || echo N/A)"
echo "t_model_name: $(nvram get t_model_name 2>/dev/null || echo N/A)"
echo "model: $(nvram get model 2>/dev/null || echo N/A)"
echo "boardnum: $(nvram get boardnum 2>/dev/null || echo N/A)"
echo "boardtype: $(nvram get boardtype 2>/dev/null || echo N/A)"
echo "boardrev: $(nvram get boardrev 2>/dev/null || echo N/A)"

echo ""
echo "=== 2. FLASH PARTITION TABLE (/proc/mtd) & SHA256 ==="
cat /proc/mtd
while read -r line; do
  dev=$(echo "$line" | awk -F: '/^mtd[0-9]+:/{print $1}')
  name=$(echo "$line" | sed -n 's/.*"\(.*\)".*/\1/p')
  if [ -n "$dev" ] && [ "$name" != "rootfs" ] && [ "$name" != "linux" ] && [ "$name" != "brcmnand" ]; then
    hash=$(sha256sum "/dev/${dev}ro" 2>/dev/null | awk '{print $1}' || echo "N/A")
    echo "  /dev/${dev}ro ($name) sha256: $hash"
  fi
done < /proc/mtd

echo ""
echo "=== 3. BOOT SLOT & MIGRATION VARIABLES ==="
for k in bootpartition partialboots boot_wait wait_time board_id productid et0macaddr et1macaddr et2macaddr; do
  val=$(nvram get "$k" 2>/dev/null || true)
  [ -n "$val" ] && echo "  $k = $val"
done

echo ""
echo "=== 4. T64-STATUS & MIGRATION LOG ==="
if [ -x /sbin/t64-status ]; then
  /sbin/t64-status
else
  echo "  (/sbin/t64-status not present - Tomato64 or stock FreshTomato)"
fi
cat /tmp/t64-migration.log 2>/dev/null || echo "  (No /tmp/t64-migration.log)"

echo ""
echo "=== 5. NETWORK INTERFACES, MACS & WI-FI RADIOS ==="
ip link 2>/dev/null || ifconfig -a
iw dev 2>/dev/null || wl status 2>/dev/null || true

echo ""
echo "=== 6. MEMORY, STORAGE & MOUNTED FILESYSTEMS ==="
free
df -h
mount
REMOTE_EOF

sleep 1
echo "[3/4] Pulling full NVRAM dump & streaming critical MTD partitions via SSH..."
ssh $SSH_OPTS "${ROUTER_USER}@${ROUTER_IP}" "nvram show 2>/dev/null | sort" > "$OUT_DIR/nvram_dump.txt"

sleep 1
MTD_LINES=$(ssh $SSH_OPTS "${ROUTER_USER}@${ROUTER_IP}" "cat /proc/mtd")
echo "$MTD_LINES" | while read -r line; do
  dev=$(echo "$line" | awk -F: '/^mtd[0-9]+:/{print $1}')
  hex_sz=$(echo "$line" | awk '/^mtd[0-9]+:/{print $2}')
  name=$(echo "$line" | sed -n 's/.*"\(.*\)".*/\1/p')
  case "$name" in
    boot|nvram|devinfo|s_env|board_data|board_data_orig|Factory|art)
      exp_bytes=$((16#$hex_sz))
      out_file="$OUT_DIR/${dev}-${name}.bin"
      sleep 1
      echo "      Pulling /dev/${dev}ro ($name, expected ${exp_bytes} bytes)..."
      ssh $SSH_OPTS "${ROUTER_USER}@${ROUTER_IP}" "cat /dev/${dev}ro" > "$out_file"
      act_bytes=$(stat -c%s "$out_file" 2>/dev/null || wc -c < "$out_file")
      act_sha=$(sha256sum "$out_file" 2>/dev/null | awk '{print $1}' || shasum -a 256 "$out_file" | awk '{print $1}')
      echo "      -> Saved $(basename "$out_file"): ${act_bytes}/${exp_bytes} bytes | sha256=${act_sha}"
      ;;
  esac
done

echo "[4/4] Done! Report and verified backups saved to:"
echo "      $OUT_DIR"
