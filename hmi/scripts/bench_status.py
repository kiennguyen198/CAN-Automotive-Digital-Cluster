"""Read-only CE437 checks. Never transmit CAN frames or change the interface."""
import argparse
import collections
import json
import math
import os
import select
import socket
import struct
import subprocess
import time

DRIVE, CLIMATE, BELTS, COMMAND, ACK = 0x180, 0x181, 0x182, 0x200, 0x201
WINDOWS = {DRIVE: 1, CLIMATE: 6, BELTS: 1}
LABELS = {DRIVE: "Drive", CLIMATE: "Climate", BELTS: "Belts", COMMAND: "Request", ACK: "ECU ACK"}
FRAME = struct.Struct("=IB3x8s")
# Match only standard data IDs. CAN_ERR_FLAG in a raw filter would select
# error frames instead, silently discarding real 0x180/0x181/0x182 traffic.
MASKS = b"".join(struct.pack("=II", key, 0xC00007FF) for key in LABELS)


def valid(identifier, body):
    if identifier == DRIVE and len(body) in (4, 5):
        speed, gear = struct.unpack_from("<HB", body)
        return speed <= 3000 and gear < 4
    if identifier == CLIMATE and len(body) == 2:
        return (body[0] <= 50 or body[0] == 255) and (body[1] <= 100 or body[1] == 255)
    if identifier == BELTS:
        return len(body) == 3 and max(body) <= 2
    if identifier in (COMMAND, ACK):
        return len(body) == 3 and body[1] in (1, 2, 3) and (identifier == ACK or (body[2] == 1 if body[1] == 3 else body[2] <= 1))
    return False


def diagnose(interface, duration):
    if os.name != "posix" or not hasattr(socket, "AF_CAN"):
        print("Run this on the Pi with SocketCAN.")
        return 2
    try:
        index = socket.if_nametoindex(interface)
    except (OSError, ValueError):
        print(f"{interface} absent. Check the adapter, USB power and the SocketCAN interface name.")
        return 2
    data = json.loads(subprocess.check_output(
        ["ip", "-details", "-json", "link", "show", "dev", interface], timeout=3))[0]
    link = data.get("linkinfo", {})
    kind = link.get("info_kind")
    settings = link.get("info_data", {})
    if kind not in ("can", "vcan"):
        print(f"{interface} is not a CAN or virtual CAN interface.")
        return 2
    if "UP" not in data["flags"]:
        print(f"{interface} present but DOWN. No settings changed.")
        return 2
    line_rate = settings.get("bittiming", {}).get("bitrate", settings.get("bitrate"))
    if kind == "can":
        print(f"{interface} physical, state {settings.get('state', 'unknown')}, bitrate {line_rate or 'unknown'}.")
        if settings.get("state") in ("STOPPED", "BUS-OFF"):
            return 2
    else:
        print(f"{interface} virtual only. No physical adapter tested.")
    arrivals = collections.defaultdict(list)
    errors = collections.Counter()
    missing = collections.Counter()
    phases = collections.Counter()
    pairs = collections.Counter()
    issued = {}
    with socket.socket(socket.AF_CAN, socket.SOCK_RAW, socket.CAN_RAW) as bus:
        bus.setsockopt(socket.SOL_CAN_RAW, socket.CAN_RAW_FILTER, MASKS)
        bus.bind((interface,))
        if socket.if_nametoindex(interface) != index:
            print("Adapter changed while opening.")
            return 2
        print(f"Monitoring for {duration:g}s without sending any commands.", flush=True)
        start = time.monotonic()
        end = start + duration
        while (remaining := end - time.monotonic()) > 0:
            if not select.select([bus], [], [], remaining)[0]:
                break
            frame = bus.recv(FRAME.size)
            now = time.monotonic()
            if len(frame) != FRAME.size:
                continue
            identifier, size, raw = FRAME.unpack(frame)
            if identifier not in LABELS:
                continue
            body = raw[:size]
            if not valid(identifier, body):
                errors[identifier] += 1
                continue
            arrivals[identifier].append(now)
            if identifier == DRIVE:
                phases["5-byte startup" if size == 5 and body[4] <= 5 else "legacy / no startup"] += 1
            elif identifier == CLIMATE and 255 in body:
                missing["sensor unavailable"] += 1
            elif identifier == BELTS and 0 in body:
                missing["seat data unknown"] += 1
            elif identifier == COMMAND:
                issued[body[:2]] = now
            elif identifier == ACK:
                sent = issued.pop(body[:2], None)
                if sent is not None and now - sent < 1:
                    pairs["rejected" if body[2] else "matched"] += 1
                else:
                    pairs["no recent request seen"] += 1
        if socket.if_nametoindex(interface) != index:
            print("Adapter changed. Run the capture again.")
            return 2
    now = time.monotonic()
    ok = True
    for identifier, name in LABELS.items():
        seq = arrivals[identifier]
        line = f"0x{identifier:03X} {name:9s} {len(seq):5d} valid, {errors[identifier]:3d} malformed"
        if identifier in WINDOWS:
            interval = WINDOWS[identifier]
            gap = max(b - a for a, b in zip([start]+seq, seq+[now]))
            line += f", largest gap {gap:.3f}s"
            if not seq or gap >= interval or errors[identifier]:
                ok = False
                line += "  CHECK"
        print(line)
    for stats in (phases, missing, pairs):
        for key, value in stats.items():
            print(f"{key}: {value}")
    if not arrivals[COMMAND]:
        print("No HMI command in this sample. Two-way control was not exercised.")
    else:
        print("A matched ACK alone does not confirm the lamp or the observed ECU state.")
    if issued:
        print(f"{len(issued)} request(s) without an ACK in the capture window.")
    if missing or errors or pairs["rejected"] or pairs["no recent request seen"] or issued:
        ok = False
    print("Telemetry present" if ok else "Check the channels above before the hardware demo.")
    return 0 if ok else 1


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--can", default="can0")
    parser.add_argument("--seconds", type=float, default=10)
    args = parser.parse_args()
    if not math.isfinite(args.seconds) or not 1 <= args.seconds <= 120:
        parser.error("--seconds must be between 1 and 120")
    try:
        return diagnose(args.can, args.seconds)
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        print(f"Cannot monitor {args.can}: {error}")
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
