from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import json
import os
import re
import secrets
import threading
import time
import subprocess
import tempfile
from urllib.parse import parse_qs, urlencode, urlsplit

PORT = 43871
ORIGIN = f"http://127.0.0.1:{PORT}"
SCOPES = "streaming user-read-private user-read-email user-read-playback-state user-modify-playback-state"
pending = {}
lock = threading.Lock()
pi_player = Path("/usr/bin/chromium")
device_file = Path.home() / ".config/ce437/spotify-playback-device"
player_lock = threading.Lock()
player_proc = None
back_proc = None


def launch_spotify_kiosk(background=False):
    global player_proc, back_proc
    with player_lock:
        if player_proc is not None and player_proc.poll() is None:
            if background or back_proc is not None:
                return False
            # A manual sign-in request must present the visible login URL even
            # if our minimized receiver is already waiting for sign-in.
            subprocess.Popen([str(pi_player), "--ozone-platform=wayland", "--app=https://open.spotify.com/"],
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            return False
        env = dict(os.environ, WAYLAND_DISPLAY=os.getenv("WAYLAND_DISPLAY", "wayland-0"),
                   XDG_RUNTIME_DIR=os.getenv("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}"))
        overlay = Path(__file__).with_name("theater_back.py")
        back = None if background else subprocess.Popen(["/usr/bin/python3", str(overlay), "‹  Music"],
                                env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        try:
            # The user taps Play in Qt, outside Chromium's window. Keep the
            # playback permission local to this Spotify app launch.
            # labwc can minimize this specific app ID without affecting a
            # foreground login at open.spotify.com/ or other Chromium windows.
            page = "https://open.spotify.com/collection/tracks" if background else "https://open.spotify.com/"
            args = [str(pi_player), "--ozone-platform=wayland", "--autoplay-policy=no-user-gesture-required",
                    "--app=" + page]
            proc = subprocess.Popen(args,
                                    env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        except OSError:
            if back is not None:
                back.terminate()
            raise
        player_proc, back_proc = proc, back

        def watch():
            if back is None:
                proc.wait()
                return
            while proc.poll() is None and back.poll() is None:
                time.sleep(0.25)
            if proc.poll() is None:
                proc.terminate()
            if back.poll() is None:
                back.terminate()
        threading.Thread(target=watch, daemon=True).start()
        return True

def client_id():
    config = Path.home() / ".config/ce437/spotify-client-id"
    return os.getenv("CE437_SPOTIFY_CLIENT_ID", "") or (config.read_text().strip() if config.is_file() else "")

def expire():
    for key in list(pending):
        if pending[key]["expiry"] <= time.monotonic():
            del pending[key]

def pactl(*args):
    return subprocess.check_output(["pactl", *args], text=True, timeout=2, stderr=subprocess.DEVNULL).strip()

def pi_output():
    name = pactl("get-default-sink")
    sinks = json.loads(pactl("--format=json", "list", "sinks"))
    for sink in sinks:
        if sink["name"] == name and name != "auto_null":
            levels = [ch["value"] for ch in sink["volume"].values()]
            if levels:
                percent = min(100, round(100 * max(levels) / 65536))
                return {"sink": name, "label": sink["description"], "percent": percent, "muted": sink["mute"]}
    return {"sink": None}

class MusicPage(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass  # OAuth callbacks contain a temporary authorization code.

    def json_reply(self, status, value):
        content = json.dumps(value).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(content)))
        self.end_headers()
        self.wfile.write(content)

    def redirect(self, location):
        self.send_response(303)
        self.send_header("Location", location)
        self.send_header("Cache-Control", "no-store")
        self.send_header("Referrer-Policy", "no-referrer")
        self.end_headers()

    def do_POST(self):
        if self.headers.get("Host") != f"127.0.0.1:{PORT}" or self.headers.get("Origin") != ORIGIN:
            return self.send_error(403)
        try:
            size = int(self.headers.get("Content-Length", 0))
            if not 0 < size <= 512:
                raise ValueError
            data = json.loads(self.rfile.read(size))
            if not isinstance(data, dict):
                raise ValueError
        except (ValueError, UnicodeError):
            return self.send_error(400)
        if self.path == "/pi-volume":
            percent = data.get("percent")
            if type(percent) is not int or not 0 <= percent <= 100:
                return self.json_reply(400, {"error": "Invalid volume"})
            try:
                output = pi_output()
                if not output["sink"] or output["sink"] != data.get("sink"):
                    return self.json_reply(409, {"error": "Audio output changed"})
                pactl("set-sink-volume", output["sink"], f"{percent}%")
                if percent and output["muted"]:
                    pactl("set-sink-mute", output["sink"], "0")
                return self.json_reply(200, pi_output())
            except (OSError, subprocess.SubprocessError, ValueError):
                return self.json_reply(503, {"error": "Audio output unavailable"})
        if self.path == "/car-device":
            device = data.get("device")
            if not isinstance(device, str) or not re.fullmatch(r"[A-Za-z0-9_-]{1,128}", device):
                return self.send_error(400)
            try:
                device_file.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
                with tempfile.NamedTemporaryFile(dir=device_file.parent, mode="w", delete=False) as tmp:
                    tmp.write(device)
                os.replace(tmp.name, device_file)
            except OSError:
                return self.send_error(503)
            return self.json_reply(200, {})
        if self.path == "/open-player" and pi_player.is_file():
            try:
                launched = launch_spotify_kiosk(data.get('background') is True)
            except OSError:
                return self.send_error(503)
            return self.json_reply(200, {'launched': launched})
        with lock:
            expire()
            if self.path == "/open-browser":
                pair = pending.get(str(data.get("ticket")))
                if not pair:
                    return self.send_error(410)
                subprocess.Popen(["xdg-open", ORIGIN + "/signin/" + pair["state"]],
                                 env=dict(os.environ, WAYLAND_DISPLAY=os.getenv("WAYLAND_DISPLAY", "wayland-0")),
                                 stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                return self.json_reply(200, {})
            challenge = data.get("challenge")
            if self.path != "/pair" or not isinstance(challenge, str) or not re.fullmatch(r"[A-Za-z0-9_-]{43}", challenge):
                return self.send_error(400)
            if len(pending) >= 16:
                return self.send_error(429)
            ticket, state = secrets.token_urlsafe(32), secrets.token_urlsafe(32)
            pending[ticket] = dict(state=state, challenge=challenge, expiry=time.monotonic()+600, result=None)
            return self.json_reply(201, dict(ticket=ticket, state=state))

    def do_GET(self):
        if self.headers.get("Host") != f"127.0.0.1:{PORT}":
            self.send_error(400)
            return
        path = urlsplit(self.path).path
        if path == "/local-player":
            with player_lock:
                running = player_proc is not None and player_proc.poll() is None
            return self.json_reply(200, {"running": running})
        if path == "/pi-volume":
            try:
                return self.json_reply(200, pi_output())
            except (OSError, subprocess.SubprocessError, ValueError):
                return self.json_reply(503, {"error": "Audio output unavailable"})
        if path == "/":
            content = Path(__file__).with_name("spotify.html").read_bytes()
            mime = "text/html; charset=utf-8"
        elif path == "/config":
            content = json.dumps({"client": client_id(), "systemPlayer": pi_player.is_file(),
                                  "carDevice": device_file.read_text().strip() if device_file.is_file() else ""}).encode()
            mime = "application/json"
        elif path == "/completed":
            content = b"You can close this tab and return to Music on Raspberry Pi."
            mime = "text/plain; charset=utf-8"
        elif path in ("/signin", "/callback") or path.startswith(("/signin/", "/result/")):
            with lock:
                expire()
                if path.startswith("/result/"):
                    ticket = path[8:]
                    pair = pending.get(ticket)
                    if not pair:
                        return self.send_error(410)
                    if pair["result"] is None:
                        return self.json_reply(202, {})
                    del pending[ticket]
                    return self.json_reply(200, pair["result"])
                query = parse_qs(urlsplit(self.path).query)
                state = path[8:] if path.startswith("/signin/") else query.get("state", [""])[0]
                candidates = [p for p in pending.values() if p["result"] is None and (p["state"] == state or path == "/signin")]
                if len(candidates) != 1:
                    return self.send_error(410, "Open Connect Spotify on Raspberry Pi")
                pair = candidates[0]
                if path == "/callback":
                    code = query.get("code", [""])[0]
                    pair["result"] = dict(state=state, code=code) if code and not query.get("error") else {"error":"denied"}
                    return self.redirect("/completed")
                args = dict(client_id=client_id(), response_type="code", redirect_uri=ORIGIN+"/callback",
                            code_challenge_method="S256", code_challenge=pair["challenge"], state=pair["state"], scope=SCOPES)
                return self.redirect("https://accounts.spotify.com/authorize?"+urlencode(args))
        else:
            self.send_error(404)
            return
        self.send_response(200)
        self.send_header("Content-Type", mime)
        self.send_header("Cache-Control", "no-store")
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header("Content-Length", str(len(content)))
        self.end_headers()
        self.wfile.write(content)

if __name__ == "__main__":
    ThreadingHTTPServer(("127.0.0.1", PORT), MusicPage).serve_forever()
