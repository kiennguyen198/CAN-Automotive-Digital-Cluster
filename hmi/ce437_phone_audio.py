import json
from pathlib import Path
from PySide6.QtCore import QObject, Property, QProcess, QTimer, Signal, Slot


PHONE_PROFILES = ("headset-audio-gateway", "hfp_ag", "hsp_ag")


def has_phone_audio(graph):
    """Only the phone-side HFP gateway, never the speaker mic or A2DP."""
    return phone_audio_observation(graph) is True


def phone_audio_observation(graph):
    """True=observed active, False=validated inactive, None=unknown.

    An incomplete node cannot prove a previously observed call has ended.
    Positive evidence still takes precedence over malformed unrelated nodes.
    """
    if not isinstance(graph, list):
        return None
    unknown = False
    for item in graph:
        if (not isinstance(item, dict) or not isinstance(item.get("type"), str)
                or not item["type"].startswith("PipeWire:Interface:")):
            unknown = True
            continue
        if item["type"] != "PipeWire:Interface:Node":
            continue
        info = item.get("info")
        if not isinstance(info, dict) or not isinstance(info.get("props"), dict):
            unknown = True
            continue
        profile = info["props"].get("api.bluez5.profile")
        state = info.get("state")
        if not isinstance(state, str) or (profile is not None and not isinstance(profile, str)):
            unknown = True
            continue
        if profile in PHONE_PROFILES:
            if state == "running":
                return True
            if state not in ("idle", "suspended"):
                unknown = True
    return None if unknown else False


class PhoneAudio(QObject):
    changed = Signal()

    def __init__(self, app):
        super().__init__(app)
        self.call = {}
        self.stopping = False
        self.retry_ms = 2000
        self.ancs_retry = QTimer(self, singleShot=True)
        self.ancs_retry.timeout.connect(self.start_ancs)
        self.ancs = QProcess(self)
        self.ancs.readyReadStandardOutput.connect(self.read_call)
        self.ancs.finished.connect(self.ancs_lost)
        self.ancs.errorOccurred.connect(self.ancs_error)
        self.ancs.setProcessChannelMode(QProcess.ForwardedErrorChannel)
        self.start_ancs()
        self.present = False
        self.observation = "unknown"
        self.probe = QProcess(self)
        self.probe.finished.connect(self.result)
        self.probe.errorOccurred.connect(self.probe_error)
        self.watchdog = QTimer(self, singleShot=True, interval=1600)
        self.watchdog.timeout.connect(self.probe.kill)
        self.expiry = QTimer(self, singleShot=True, interval=6500)
        self.expiry.timeout.connect(self.expire_audio)
        self.events = QProcess(self)
        self.debounce = QTimer(self, singleShot=True, interval=220)
        self.debounce.timeout.connect(self.refresh)
        self.events.readyReadStandardOutput.connect(self.on_events)
        self.events.start("pactl", ["subscribe"])
        self.fallback = QTimer(self, interval=2000)
        self.fallback.timeout.connect(self.refresh)
        self.fallback.start()
        app.aboutToQuit.connect(self.stop)
        self.refresh()

    def start_ancs(self):
        if not self.stopping and self.ancs.state() == QProcess.NotRunning:
            helper = Path(__file__).resolve().with_name("ce437_ancs.py")
            self.ancs.start("/usr/bin/python3", ["-u", str(helper)])

    def ancs_error(self, error):
        if error == QProcess.FailedToStart:
            self.ancs_lost()

    def ancs_lost(self, *_):
        if self.stopping:
            return
        self.call = {}
        self.changed.emit()
        if not self.ancs_retry.isActive():
            self.ancs_retry.start(self.retry_ms)
            self.retry_ms = min(30000, self.retry_ms * 2)

    def read_call(self):
        while self.ancs.canReadLine():
            try:
                call = json.loads(bytes(self.ancs.readLine()))
            except ValueError:
                continue
            if isinstance(call, dict) and call.get("state") in ("ringing", "idle"):
                if call.get("ready"):
                    self.retry_ms = 2000
                if self.call.get("state") != call["state"]:
                    print("Preview call notification:", call["state"], flush=True)
                self.call = call
                self.changed.emit()

    @Property("QVariantMap", notify=changed)
    def incoming(self):
        return self.call

    @Slot(str)
    def respond(self, action):
        if action in ("accept", "reject") and self.call.get("state") == "ringing" and self.call.get(action) and type(self.call.get("uid")) is int:
            self.ancs.write(f"{action} {self.call['uid']}\n".encode())

    def on_events(self):
        data = bytes(self.events.readAllStandardOutput())
        if any(key in data for key in (b"sink-input", b"source-output", b"card", b"sink ", b"source ")):
            if not self.debounce.isActive():
                self.debounce.start()

    def expire_audio(self):
        # Expiry means unobserved, not ended. Keep the last confirmed active
        # state as the media interlock until a fresh negative graph proves end.
        if not self.stopping and self.observation != "unknown":
            self.observation = "unknown"
            self.changed.emit()

    def refresh(self):
        if not self.stopping and self.probe.state() == QProcess.NotRunning:
            self.watchdog.start()
            self.probe.start("pw-dump", ["Node"])

    def probe_error(self, error):
        # FailedToStart does not emit finished; do not leave its timer running.
        if error == QProcess.FailedToStart:
            self.watchdog.stop()

    def result(self, code, status):
        self.watchdog.stop()
        if self.stopping:
            return
        output = bytes(self.probe.readAllStandardOutput())
        if code or status != QProcess.NormalExit:
            return
        try:
            active = phone_audio_observation(json.loads(output))
        except (ValueError, TypeError, AttributeError):
            return
        if active is None:
            return

        # All successful observations expire, including inactive. Unknown
        # does not invent an active call nor clear the last confirmed focus.
        self.expiry.start()
        observation = "active" if active else "inactive"
        changed = self.present != active or self.observation != observation
        if self.present != active:
            print("Preview Bluetooth call audio:", bool(active), flush=True)
        self.present = active
        self.observation = observation
        if changed:
            self.changed.emit()

    @Property(bool, notify=changed)
    def active(self):
        """Conservative media interlock: last confirmed HFP activity."""
        return self.present

    @Property(str, notify=changed)
    def audioState(self):
        """Observation freshness, independent of the media interlock."""
        return self.observation

    def stop(self):
        self.stopping = True
        self.ancs_retry.stop()
        self.fallback.stop()
        self.watchdog.stop()
        self.expiry.stop()
        self.debounce.stop()
        for p in (self.events, self.probe, self.ancs):
            if p.state() != QProcess.NotRunning:
                p.kill()
                p.waitForFinished(1000)