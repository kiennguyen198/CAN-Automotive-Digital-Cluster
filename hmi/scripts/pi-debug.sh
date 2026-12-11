#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="/home/pi/ce437-infotainment-v2"
COLLAB_DIR="$PROJECT_DIR/.collab"
LOG_DIR="$COLLAB_DIR/logs"
CAP_DIR="$COLLAB_DIR/captures"
LOCK_FILE="/run/user/1000/ce437-hmi.lock"
HMI_LOG="$LOG_DIR/hmi.log"

export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/1000}"
export WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-wayland-0}"

mkdir -p "$LOG_DIR" "$CAP_DIR"

cmd="${1:-status}"
shift || true

# Select only this checkout, never another app.py or a different Pi project.
stop_hmi() {
  "$PROJECT_DIR/.venv/bin/python" - "$PROJECT_DIR" <<'PY'
import os, signal, sys, time
from pathlib import Path
home = Path(sys.argv[1]).resolve()
def hmi(proc):
    try:
        argv = (proc/"cmdline").read_bytes().decode(errors="replace").split("\0")
        if len(argv) < 2 or not Path(argv[0]).name.startswith("python"):
            return False
        return ((proc/"cwd").resolve()/argv[1]).resolve() == home/"app.py"
    except (OSError, RuntimeError):
        return False
running = [p for p in Path("/proc").glob("[0-9]*") if hmi(p)]
for proc in running:
    try:
        os.kill(int(proc.name), signal.SIGTERM)
    except ProcessLookupError:
        pass
deadline = time.monotonic()+5
while any(hmi(p) for p in running):
    if time.monotonic()>deadline:
        sys.exit("CE437 still stopping. Retry after audio and video helpers exit.")
    time.sleep(.08)
PY
  /usr/bin/flock -w 4 "$LOCK_FILE" /usr/bin/true || {
    echo "CE437 lock is busy. Check the running instance." >&2
    return 1
  }
}

case "$cmd" in
  status)
    echo "=== HMI & Services ==="
    ps -ef | grep -E "ce437-infotainment-v2|app\.py|spotify_service\.py|theater_back\.py" | grep -v grep || echo "(none running)"
    echo "=== Wayland & Lock ==="
    ls -la "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY" "$LOCK_FILE" 2>&1 || true
    echo "=== CAN ==="
    ip -details link show can0 2>&1 || true
    echo "=== PipeWire Audio ==="
    wpctl status 2>&1 | sed -n '/^Audio/,/^Video/p' | head -n 20 || true
    echo "=== Git Status ==="
    git -C "$PROJECT_DIR" status -sb 2>&1 || true
    ;;

  check)
    echo "=== Python Syntax Check ==="
    "$PROJECT_DIR/.venv/bin/python" -m py_compile "$PROJECT_DIR"/*.py "$PROJECT_DIR"/tests/*.py
    echo "Python syntax OK"
    echo "=== Git Diff Stat ==="
    git -C "$PROJECT_DIR" diff --stat 2>&1 || true
    ;;

  stop)
    systemctl --user stop ce437-hmi-debug.service 2>/dev/null || true
    stop_hmi
    echo "Stopped HMI."
    ;;

  restart)
    systemctl --user stop ce437-hmi-debug.service 2>/dev/null || true
    systemctl --user reset-failed ce437-hmi-debug.service 2>/dev/null || true
    stop_hmi
    if [ "$#" -eq 0 ]; then
      set -- --ui 2 --can can0 --standby
    fi
    : > "$HMI_LOG"
    systemd-run --user --unit=ce437-hmi-debug --collect \
      --working-directory="$PROJECT_DIR" \
      --setenv="WAYLAND_DISPLAY=$WAYLAND_DISPLAY" \
      --setenv="XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR" \
      --property="StandardOutput=append:$HMI_LOG" \
      --property="StandardError=append:$HMI_LOG" \
      /usr/bin/flock -n --close "$LOCK_FILE" "$PROJECT_DIR/launch.sh" "$@" >/dev/null
    sleep 2.2
    echo "Started HMI with args: $*"
    ps -ef | grep -E "app\.py" | grep -v grep || echo "WARNING: app.py not found in ps"
    echo "Log file: $HMI_LOG"
    ;;

  logs)
    lines="${1:-80}"
    if [ -f "$HMI_LOG" ]; then
      echo "=== $HMI_LOG (last $lines lines) ==="
      tail -n "$lines" "$HMI_LOG"
    else
      echo "No $HMI_LOG yet (HMI may have been started by autostart)."
      echo "=== ~/.xsession-errors (last $lines lines) ==="
      tail -n "$lines" "$HOME/.xsession-errors" 2>/dev/null || true
    fi
    ;;

  screenshot)
    name="${1:-screen_$(date +%Y%m%d_%H%M%S)}"
    out="$CAP_DIR/${name%.png}.png"
    grim "$out"
    echo "$out"
    ;;

  record)
    secs="${1:-6}"
    name="${2:-clip_$(date +%Y%m%d_%H%M%S)}"
    out="$CAP_DIR/${name%.mp4}.mp4"
    timeout -s INT "$secs" wf-recorder -f "$out" >/dev/null 2>&1 || true
    ls -lh "$out"
    echo "$out"
    ;;

  frames)
    src="${1:?Usage: pi-debug.sh frames <video.mp4> [fps]}"
    fps="${2:-2}"
    base="$(basename "${src%.*}")"
    out="$CAP_DIR/${base}_sheet.png"
    ffmpeg -y -i "$src" -vf "fps=${fps},scale=320:-1,tile=4x4" -frames:v 1 "$out" >/dev/null 2>&1
    echo "$out"
    ;;

  *)
    echo "Usage: $0 {status|check|stop|restart [app.py args...]|logs [lines]|screenshot [name]|record <secs> [name]|frames <video.mp4> [fps]}"
    exit 1
    ;;
esac
