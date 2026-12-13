import json
from pathlib import Path
from PySide6.QtCore import QObject, Property, QProcess, QTimer, Signal, Slot


def has_phone_audio(graph):
    """Only the phone-side HFP gateway, never the speaker mic or A2DP."""
    return any(item.get("type") == "PipeWire:Interface:Node"
               and (item.get("info") or {}).get("state") == "running"
               and (item["info"].get("props") or {}).get("api.bluez5.profile")
                   in ("headset-audio-gateway", "hfp_ag", "hsp_ag")
               for item in graph)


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
        self.probe = QProcess(self)
        self.probe.finished.connect(self.result)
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

    def refresh(self):
        if self.probe.state() == QProcess.NotRunning:
            self.probe.start("pw-dump", ["Node"])

    def result(self, code, status):
        try:
            output = bytes(self.probe.readAllStandardOutput())
            if code:
                return
            active = has_phone_audio(json.loads(output))
        except (ValueError, TypeError):
            return
        if self.present != active:
            self.present = active
            self.changed.emit()
            print("Preview Bluetooth call audio:", bool(active), flush=True)

    @Property(bool, notify=changed)
    def active(self):
        return self.present

    def stop(self):
        self.stopping = True
        self.ancs_retry.stop()
        self.fallback.stop()
        self.debounce.stop()
        for p in (self.events, self.probe, self.ancs):
            if p.state() != QProcess.NotRunning:
                p.kill()
                p.waitForFinished(1000)