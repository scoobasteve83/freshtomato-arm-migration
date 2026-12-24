#!/usr/bin/env python3
"""Cross-platform Netgear Broadcom ARM board_data.bin reconstruction tool for Tomato64 migration."""

import argparse
from pathlib import Path
import re
import secrets
import sys
from typing import Dict, Optional

NON_BOARD_DATA_MODELS = {
    "ea6400", "ea6500v2", "ea6700", "ea6900",
    "rt-ac56u", "rt-ac68u", "rt-n18u", "rt-ac3200", "rt-ac5300",
}

RPCAL_STD = [
    "rpcal2g=0x3ef", "rpcal5gb0=0x7005", "rpcal5gb1=0x8403",
    "rpcal5gb2=0x6ff9", "rpcal5gb3=0x8509",
]
RPCAL_R8000 = [
    "0:rpcal2g=0x3ef",
    "1:rpcal5gb0=0x7005", "1:rpcal5gb1=0x8403", "1:rpcal5gb2=0x6ff9", "1:rpcal5gb3=0x8509",
    "2:rpcal5gb0=0x7005", "2:rpcal5gb1=0x8403", "2:rpcal5gb2=0x6ff9", "2:rpcal5gb3=0x8509",
]

MODELS = {
    "r7000":   {"board_id": "U12H270T00_NETGEAR", "size": 0x40000, "bd_orig": 0x02200000, "mac_nvram": "et0macaddr", "rpcal": RPCAL_STD},
    "r6700v1": {"board_id": "U12H270T30_NETGEAR", "size": 0x40000, "bd_orig": 0x02200000, "mac_nvram": "et0macaddr", "rpcal": RPCAL_STD},
    "r6900":   {"board_id": "U12H270T11_NETGEAR", "size": 0x40000, "bd_orig": 0x02200000, "mac_nvram": "et0macaddr", "rpcal": RPCAL_STD},
    "r8000":   {"board_id": "U12H315T00_NETGEAR", "size": 0x80000, "bd_orig": 0x02600000, "mac_nvram": "et2macaddr", "rpcal": RPCAL_R8000},
    "r7900":   {"board_id": "U12H315T30_NETGEAR", "size": 0x80000, "bd_orig": 0x02600000, "mac_nvram": "et2macaddr", "rpcal": RPCAL_R8000},
    "r6400":   {"board_id": "U12H332T00_NETGEAR", "size": 0x80000, "bd_orig": 0x07200000, "mac_nvram": "et0macaddr", "rpcal": RPCAL_STD},
    "r6400v2": {"board_id": "U12H332T20_NETGEAR", "size": 0x80000, "bd_orig": 0x07200000, "mac_nvram": "et0macaddr", "rpcal": RPCAL_STD},
    "r6700v3": {"board_id": "U12H332T50_NETGEAR", "size": 0x80000, "bd_orig": 0x07200000, "mac_nvram": "et0macaddr", "rpcal": RPCAL_STD},
    "xr300":   {"board_id": "U12H332T70_NETGEAR", "size": 0x80000, "bd_orig": 0x07200000, "mac_nvram": "et0macaddr", "rpcal": RPCAL_STD},
    "ac1450":  {"board_id": "U12H240T10_NETGEAR", "size": 0x40000, "bd_orig": 0x02200000, "mac_nvram": "et0macaddr", "rpcal": RPCAL_STD},
    "r6200v2": {"board_id": "U12H240T00_NETGEAR", "size": 0x40000, "bd_orig": 0x02200000, "mac_nvram": "et0macaddr", "rpcal": RPCAL_STD},
    "r6250":   {"board_id": "U12H245T00_NETGEAR", "size": 0x40000, "bd_orig": 0x02200000, "mac_nvram": "et0macaddr", "rpcal": RPCAL_STD},
    "r6300v2": {"board_id": "U12H240T00_NETGEAR", "size": 0x40000, "bd_orig": 0x02200000, "mac_nvram": "et0macaddr", "rpcal": RPCAL_STD},
}

REGIONS = {
    "NA": b"\x00\x01", "WW": b"\x00\x02", "GR": b"\x00\x03", "PR": b"\x00\x04", "RU": b"\x00\x05",
    "BZ": b"\x00\x06", "IN": b"\x00\x07", "KO": b"\x00\x08", "JP": b"\x00\x09", "AU": b"\x00\x0a",
}


def default_output_dir() -> Path:
    desktop = Path.home() / "Desktop"
    return desktop if desktop.is_dir() else Path.cwd()


def wps_checksum(seven_digits: int) -> int:
    accum = 0
    pin = seven_digits
    for _ in range(7):
        accum += 3 * (pin % 10)
        pin //= 10
        if pin > 0:
            accum += pin % 10
            pin //= 10
    return (10 - (accum % 10)) % 10


def validate_or_generate_wps_pin(pin_str: Optional[str]) -> str:
    if pin_str:
        cleaned = pin_str.strip().replace("-", "").replace(" ", "")
        if not re.fullmatch(r"\d{8}", cleaned):
            raise ValueError("WPS PIN must be exactly 8 digits")
        if cleaned in ("00000000", "12345670"):
            raise ValueError("Refusing insecure/default WPS PIN")
        if wps_checksum(int(cleaned[:7])) != int(cleaned[7]):
            raise ValueError(f"Invalid 8-digit WPS PIN checksum: {cleaned}")
        return cleaned
    while True:
        base = secrets.randbelow(9000000) + 1000000
        pin = f"{base:07d}{wps_checksum(base)}"
        if pin != "12345670":
            return pin


def parse_mac(mac_str: str) -> bytes:
    cleaned = mac_str.strip().replace("-", ":")
    if not re.fullmatch(r"([0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}", cleaned):
        raise ValueError(f"Invalid MAC address format: {mac_str}")
    raw = bytes(int(b, 16) for b in cleaned.split(":"))
    if raw in (b"\x00" * 6, b"\xff" * 6) or raw[:3] == b"\x00\x90\x4c":
        raise ValueError(f"Refusing placeholder/default MAC address: {mac_str}")
    return raw


def parse_nvram_backup(path: Path) -> Dict[str, str]:
    kv: Dict[str, str] = {}
    with path.open("r", encoding="utf-8", errors="ignore") as f:
        for line in f:
            line = line.strip()
            if "=" in line and not line.startswith("#"):
                k, v = line.split("=", 1)
                kv[k.strip()] = v.strip()
    return kv


def main() -> int:
    ap = argparse.ArgumentParser(description="Cross-platform Netgear board_data.bin reconstruction tool.")
    ap.add_argument("--model", required=True, help="Router model (e.g. r6900, r7000, r8000, r6400)")
    ap.add_argument("--mac", help="LAN MAC address from router sticker (XX:XX:XX:XX:XX:XX)")
    ap.add_argument("--wps-pin", help="8-digit WPS PIN from router sticker (random valid PIN if omitted)")
    ap.add_argument("--serial", help="Serial number from router sticker (random non-zero serial if omitted)")
    ap.add_argument("--region", default="NA", choices=sorted(REGIONS.keys()), help="Netgear region (default: NA)")
    ap.add_argument("--nvram-file", help="Optional nvram.txt dump to extract MAC, board_id, WPS PIN, and rpcal")
    ap.add_argument("--board-id", help="Override factory board_id string")
    ap.add_argument("-o", "--output", help="Output path (default: ~/Desktop/<model>-reconstructed-board_data.bin)")
    args = ap.parse_args()

    model = args.model.strip().lower()
    if model in NON_BOARD_DATA_MODELS:
        print(f"Model {model.upper()} uses CFE (mtd0) instead of a board_data partition; Tomato64 never overwrites CFE.")
        return 0
    if model not in MODELS:
        print(f"Unsupported model '{model}'. Supported: {', '.join(sorted(MODELS.keys()))}", file=sys.stderr)
        return 1

    spec = MODELS[model]
    nv = parse_nvram_backup(Path(args.nvram_file).expanduser()) if args.nvram_file else {}
    mac_str = args.mac or nv.get(spec["mac_nvram"]) or nv.get("et0macaddr")
    if not mac_str:
        print(f"Error: provide --mac XX:XX:XX:XX:XX:XX or --nvram-file containing {spec['mac_nvram']}", file=sys.stderr)
        return 1

    mac_bytes = parse_mac(mac_str)
    wps_pin = validate_or_generate_wps_pin(args.wps_pin or nv.get("secret_code") or nv.get("wps_device_pin"))
    serial = (args.serial or nv.get("serial_num") or f"R{secrets.token_hex(6).upper()}").strip()
    if len(serial) > 15 or set(serial) == {"0"}:
        print("Error: invalid serial number", file=sys.stderr)
        return 1

    board_id = (args.board_id or nv.get("board_id") or spec["board_id"]).encode("ascii")
    if len(board_id) > 63:
        print("Error: board_id exceeds 63 characters", file=sys.stderr)
        return 1

    rpcal_entries = [
        f"{e.split('=', 1)[0]}={nv[e.split('=', 1)[0]]}".encode("ascii")
        if nv.get(e.split("=", 1)[0]) else e.encode("ascii")
        for e in spec["rpcal"]
    ]

    buf = bytearray(spec["size"])
    buf[0x00:len(board_id)] = board_id
    buf[0x40:0x46] = mac_bytes
    buf[0x50:0x50 + len(serial)] = serial.encode("ascii")
    buf[0x60:0x68] = wps_pin.encode("ascii")
    buf[0x70:0x72] = REGIONS[args.region]
    buf[0x100:0x104] = b"MPFR"
    blob = b"\x00".join(rpcal_entries) + b"\x00"
    buf[0x200:0x200 + len(blob)] = blob

    out_path = Path(args.output).expanduser() if args.output else default_output_dir() / f"{model}-reconstructed-board_data.bin"
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_bytes(buf)

    print(f"Created {out_path} ({len(buf)} bytes / 0x{len(buf):X})")
    print(f"  Model:           {model.upper()}")
    print(f"  Board ID:        {board_id.decode('ascii')}")
    print(f"  LAN MAC (0x40):  {':'.join(f'{b:02X}' for b in mac_bytes)}")
    print(f"  Serial (0x50):   {serial}")
    print(f"  WPS PIN (0x60):  {wps_pin}")
    print(f"  Region (0x70):   {args.region}")
    print(f"  Factory Offset:  0x{spec['bd_orig']:08X} (board_data_orig)")
    print(f"  Backup Offset:   0x07E00000 (board_data)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
