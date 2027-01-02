#!/bin/sh
# Diet Tomato New Device & Security Log Backup Watcher (USB-first -> /jffs -> /tmp)
LOCKDIR="/tmp/newdev_watch.lock"
if ! mkdir "$LOCKDIR" 2>/dev/null; then
	OLD_PID=$(cat "$LOCKDIR/pid" 2>/dev/null)
	[ -n "$OLD_PID" ] && kill -0 "$OLD_PID" 2>/dev/null && exit 0
	rm -rf "$LOCKDIR"
	mkdir "$LOCKDIR" 2>/dev/null || exit 0
fi
echo $$ > "$LOCKDIR/pid"
trap 'rm -rf "$LOCKDIR" 2>/dev/null' EXIT

cap_file() {
	f="$1"
	max_lines="${2:-2000}"
	[ -f "$f" ] || return
	lines=$(wc -l < "$f" 2>/dev/null)
	[ "${lines:-0}" -gt "$max_lines" ] && tail -n "$max_lines" "$f" > "$f.tmp" && mv -f "$f.tmp" "$f"
}

get_store_dir() {
	for m in /mnt/*; do
		if [ -d "$m" ] && grep -qs " $m " /proc/mounts; then
			if mkdir -p "$m/diet_security" 2>/dev/null && [ -w "$m/diet_security" ]; then
				for fallback in /jffs/diet_security /tmp/diet_security; do
					if [ -d "$fallback" ] && [ ! -f "$m/diet_security/known_macs.txt" ] && [ -f "$fallback/known_macs.txt" ]; then
						cp -f "$fallback"/* "$m/diet_security/" 2>/dev/null
					fi
				done
				echo "$m/diet_security"
				return
			fi
		fi
	done
	if [ -d /jffs ] && [ -w /jffs ]; then
		if mkdir -p /jffs/diet_security 2>/dev/null && [ -w /jffs/diet_security ]; then
			echo "/jffs/diet_security"
			return
		fi
	fi
	mkdir -p /tmp/diet_security 2>/dev/null
	echo "/tmp/diet_security"
}

lookup_oui() {
	mac_up=$(echo "$1" | tr 'a-f' 'A-F')
	second_char=$(echo "$mac_up" | cut -c2)
	case "$second_char" in
		2|6|A|E) echo "Randomized/Private MAC (Locally Administered)"; return ;;
	esac
	oui_prefix=$(echo "$mac_up" | tr -d ':' | cut -c1-6)
	if [ -f /usr/share/oui.txt ]; then
		vendor=$(grep -i "^$oui_prefix" /usr/share/oui.txt 2>/dev/null | head -n 1 | cut -f2- -d' ' | sed 's/^[[:space:]]*//')
		[ -n "$vendor" ] && { echo "$vendor"; return; }
	fi
	echo "Unknown OUI ($oui_prefix)"
}

while true; do
	STORE=$(get_store_dir)
	KNOWN="$STORE/known_macs.txt"
	COUNT_F="$STORE/new_device_count.txt"
	DEV_LOG="$STORE/new_devices.log"
	ALERT_LOG="$STORE/security_alerts_backup.log"
	CURSOR_F="/tmp/diet_syslog_cursor"

	touch "$KNOWN" "$DEV_LOG" "$ALERT_LOG"
	[ -f "$COUNT_F" ] || echo "0" > "$COUNT_F"

	{
		awk 'NR>1 && $4!="00:00:00:00:00:00" {print $4 "|" $1 "|" $6}' /proc/net/arp 2>/dev/null
		awk '{print $2 "|" $3 "|dhcp"}' /var/lib/misc/dnsmasq.leases 2>/dev/null
	} | while IFS='|' read -r mac ip iface; do
		mac_norm=$(echo "$mac" | tr 'A-F' 'a-f')
		[ -z "$mac_norm" ] && continue
		if ! grep -Fxq "$mac_norm" "$KNOWN" 2>/dev/null; then
			{ cat "$KNOWN" 2>/dev/null; echo "$mac_norm"; } > "$KNOWN.tmp" && mv -f "$KNOWN.tmp" "$KNOWN"
			cnt=$(cat "$COUNT_F" 2>/dev/null)
			cnt=$(( ${cnt:-0} + 1 ))
			echo "$cnt" > "$COUNT_F.tmp" && mv -f "$COUNT_F.tmp" "$COUNT_F"

			host=$(awk -v m="$mac_norm" 'tolower($2)==m {print $4}' /var/lib/misc/dnsmasq.leases 2>/dev/null | head -n 1)
			[ -z "$host" ] && host="*"
			oui=$(lookup_oui "$mac_norm")
			ts=$(date "+%Y-%m-%d %H:%M:%S")

			msg="[NEW-DEVICE-ALERT] #$cnt | $ts | MAC: $mac_norm | IP: $ip | IF: $iface | Host: $host | OUI: $oui"
			note="Note: This alert may occur if a device is using a random MAC/OUI (Private Wi-Fi Address)."
			logger -t diet-security "$msg"
			logger -t diet-security "$note"
			{ cat "$DEV_LOG" 2>/dev/null; echo "$msg"; echo "$note"; } > "$DEV_LOG.tmp" && mv -f "$DEV_LOG.tmp" "$DEV_LOG"
		fi
	done

	if [ -f /var/log/messages ]; then
		total_lines=$(wc -l < /var/log/messages 2>/dev/null)
		last_line=$(cat "$CURSOR_F" 2>/dev/null)
		last_line=${last_line:-0}
		[ "${total_lines:-0}" -lt "$last_line" ] && last_line=0
		if [ "${total_lines:-0}" -gt "$last_line" ]; then
			start_line=$(( last_line + 1 ))
			sed -n "${start_line},${total_lines}p" /var/log/messages 2>/dev/null | grep -E "\[PUC-ALERT\]|\[NNorWG-ALERT\]|\[DNS-EXFIL-ALERT\]" >> "$ALERT_LOG"
			echo "$total_lines" > "$CURSOR_F.tmp" && mv -f "$CURSOR_F.tmp" "$CURSOR_F"
		fi
	fi

	cap_file "$DEV_LOG" 2000
	cap_file "$ALERT_LOG" 2000
	sleep 15
done
