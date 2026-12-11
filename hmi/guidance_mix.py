"""Transient PipeWire stream gain while the preview speaks a maneuver."""
import json
import math
import os
from pathlib import Path
import select
import subprocess
import sys
import time


def spotify_window(cmdline):
    # Chromium may rewrite argv as one display string in /proc.
    origin = b"--app=https://open.spotify.com"
    return any(arg == origin or arg.startswith(origin + b"/")
               for arg in cmdline.replace(b"\0", b" ").split())


def spotify_process(pid):
    # The Pulse stream belongs to Chromium's audio subprocess. Match its app window.
    while pid > 1:
        proc = Path("/proc", str(pid))
        try:
            args = (proc / "cmdline").read_bytes()
            if spotify_window(args):
                return True
            status = (proc / "status").read_text()
            pid = int(status.split("\nPPid:", 1)[1].split()[0])
        except (OSError, ValueError, IndexError):
            break
    return False


def streams():
    graph = subprocess.check_output(["pw-dump", "Node"], timeout=1)
    found = {}
    for node in json.loads(graph):
        info = node.get("info") or {}
        props = info.get("props", {})
        if props.get("media.class") != "Stream/Output/Audio":
            continue
        radio = props.get("media.name") == "CE437 Radio" and props.get("application.process.binary") == "ffmpeg"
        spotify = props.get("application.name") == "Chromium" and spotify_process(int(props.get("application.process.id") or 0))
        if radio or spotify:
            gain = next((p["volume"] for p in info.get("params", {}).get("Props", []) if "volume" in p), None)
            if gain is not None and "object.serial" in props:
                found[(node["id"], props["object.serial"])] = (gain, info.get("state") == "running")
    return found


def gain(node_id, value):
    # Scalar gain is independent of the user's per-channel volume and mute.
    subprocess.run(["pw-cli", "set-param", str(node_id), "Props", "{ volume: %.8f }" % value],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=1, check=True)


def reconcile(owned, speaking):
    live = streams()
    for key in tuple(owned):
        if key not in live:
            del owned[key]
    for key, (current, running) in live.items():
        if speaking and running and key not in owned:
            if current > 0:
                gain(key[0], current * 0.25)
                owned[key] = current
        elif (not speaking or not running) and key in owned:
            original = owned[key]
            if math.isclose(current, original * 0.25, rel_tol=1e-4, abs_tol=1e-6):
                gain(key[0], original)
            del owned[key]


def main():
    owned = {}
    speaking = False
    quitting = False
    deadline = 0
    while True:
        readable = select.select([sys.stdin], [], [], 0.3 if speaking or owned else None)[0]
        if readable:
            command = os.read(sys.stdin.fileno(), 4096)
            if not command:
                if not quitting:
                    deadline = time.monotonic() + 1
                quitting = True
            speaking = bool(command and command[-1:] == b"+")
        try:
            if speaking or owned:
                reconcile(owned, speaking)
        except (OSError, ValueError, subprocess.SubprocessError):
            if quitting:
                time.sleep(0.06)
        if quitting and (not owned or time.monotonic() >= deadline):
            return


if __name__ == "__main__":
    main()
