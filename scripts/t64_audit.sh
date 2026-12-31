#!/usr/bin/env bash
set -euo pipefail

ROUTER_IP="${1:-192.168.1.1}"
ROUTER_USER="${2:-root}"
STAMP="$(date +%Y%m%d_%H%M%S)"
REAL_HOME="$HOME"
if [ "$(id -u)" -eq 0 ]; then
  if [ -n "${SUDO_USER:-}" ] && [ -d "/home/${SUDO_USER}/Desktop" ]; then
    REAL_HOME="/home/${SUDO_USER}"
  elif [ -d "/home/debtom/Desktop" ]; then
    REAL_HOME="/home/debtom"
  fi
fi
BASE_DIR="${REAL_HOME}/Desktop"
[ -d "$BASE_DIR" ] || BASE_DIR="$PWD"
OUT_DIR="${BASE_DIR}/router_audit_${STAMP}"
mkdir -p "$OUT_DIR"

KEY_FILE="${HOME}/.ssh/id_rsa"
if [ ! -f "$KEY_FILE" ]; then
  mkdir -p "${HOME}/.ssh" && chmod 700 "${HOME}/.ssh"
  ssh-keygen -t rsa -b 2048 -N "" -f "$KEY_FILE" >/dev/null
fi
PUB_KEY="$(cat "${KEY_FILE}.pub")"

SSH_OPTS="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o HostKeyAlgorithms=+ssh-rsa -o PubkeyAcceptedAlgorithms=+ssh-rsa -o ConnectTimeout=15"

echo "[1/3] Checking SSH key access to ${ROUTER_USER}@${ROUTER_IP}..."
if ! ssh $SSH_OPTS -o BatchMode=yes "${ROUTER_USER}@${ROUTER_IP}" "true" 2>/dev/null; then
  echo "      Installing SSH public key onto router (enter router password once)..."
  ssh $SSH_OPTS "${ROUTER_USER}@${ROUTER_IP}" "mkdir -p /etc/dropbear /root/.ssh; chmod 700 /etc/dropbear /root/.ssh; grep -qxF '$PUB_KEY' /etc/dropbear/authorized_keys 2>/dev/null || echo '$PUB_KEY' >> /etc/dropbear/authorized_keys; grep -qxF '$PUB_KEY' /root/.ssh/authorized_keys 2>/dev/null || echo '$PUB_KEY' >> /root/.ssh/authorized_keys; chmod 600 /etc/dropbear/authorized_keys /root/.ssh/authorized_keys"
  sleep 1
fi

echo "[2/3] Collecting privacy-safe migration & MTD verification report..."
ssh $SSH_OPTS "${ROUTER_USER}@${ROUTER_IP}" 'sh -s' <<'REMOTE_EOF' > "$OUT_DIR/audit_report.txt"
echo "=== 1. SYSTEM & MODEL ==="
uname -srm
for k in os_version t_model_name model boardnum boardtype boardrev; do
  v=$(nvram get "$k" 2>/dev/null || true)
  [ -n "$v" ] && echo "  $k: $v"
done

echo ""
echo "=== 2. /proc/mtd & PARTITION SHA256 ==="
cat /proc/mtd
while read -r line; do
  dev=$(echo "$line" | awk -F: '/^mtd[0-9]+:/{print $1}')
  name=$(echo "$line" | sed -n 's/.*"\(.*\)".*/\1/p')
  if [ -n "$dev" ] && [ "$name" != "rootfs" ] && [ "$name" != "linux" ] && [ "$name" != "brcmnand" ]; then
    hash=$(sha256sum "/dev/${dev}ro" 2>/dev/null | awk '{print $1}' || echo "N/A")
    echo "  /dev/${dev}ro ($name): $hash"
  fi
done < /proc/mtd

echo ""
echo "=== 3. BOOT SLOT & HARDWARE CHECKS ==="
for k in bootpartition partialboots boot_wait wait_time board_id productid; do
  v=$(nvram get "$k" 2>/dev/null || true)
  [ -n "$v" ] && echo "  $k: $v"
done
for k in et0macaddr et1macaddr et2macaddr; do
  v=$(nvram get "$k" 2>/dev/null || true)
  if [ -n "$v" ]; then
    case "$v" in
      00:00:00:00:00:00|FF:FF:FF:FF:FF:FF|ff:ff:ff:ff:ff:ff)
        echo "  $k: INVALID (blank or broadcast MAC)" ;;
      ??:??:??:??:??:??)
        echo "  $k: OK (valid MAC present)" ;;
      *)
        echo "  $k: INVALID FORMAT" ;;
    esac
  fi
done

echo ""
echo "=== 4. T64-STATUS & MIGRATION LOG ==="
if [ -x /sbin/t64-status ]; then
  /sbin/t64-status | tr -d '\r'
else
  echo "  (/sbin/t64-status not present)"
fi
if [ -f /tmp/t64-migration.log ]; then
  cat /tmp/t64-migration.log | tr -d '\r'
else
  echo "  (No /tmp/t64-migration.log)"
fi

echo ""
echo "=== 5. MEMORY & TMPFS ==="
free
df -h / /tmp 2>/dev/null || true
echo "===NVRAM_SPLIT_MARKER==="
nvram show 2>/dev/null | sort
REMOTE_EOF

echo "[3/3] Splitting local NVRAM backup (never uploaded)..."
awk '/^===NVRAM_SPLIT_MARKER===$/{flag=1;next} flag{print}' "$OUT_DIR/audit_report.txt" > "$OUT_DIR/nvram_backup_local_only.txt"
sed -i '/^===NVRAM_SPLIT_MARKER===$/,$d' "$OUT_DIR/audit_report.txt"

chmod -R u+rwX,go+rX "$OUT_DIR"
if [ -n "${SUDO_USER:-}" ]; then
  chown -R "${SUDO_USER}:${SUDO_USER}" "$OUT_DIR"
elif [ "$(id -u)" -eq 0 ] && [ -d /home/debtom ]; then
  chown -R debtom:debtom "$OUT_DIR"
fi

echo "Saved clean report: $OUT_DIR/audit_report.txt ($(wc -l < "$OUT_DIR/audit_report.txt") lines)"
