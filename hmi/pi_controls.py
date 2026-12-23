"""Nonblocking NetworkManager, BlueZ and PipeWire controls for the Pi display."""
from array import array
import math
import json
import os
import re
import subprocess
import threading
import time
from PySide6.QtCore import QObject, QProcess, Property, QSettings, QTimer, Signal, Slot


def run(*args, timeout=4, password=None):
    return subprocess.run(args, input=password, capture_output=True, text=True,
                          env=dict(os.environ, LC_ALL="C.UTF-8"), check=True,
                          timeout=timeout).stdout.strip()


def devices(kind=None):
    lines = run("bluetoothctl", "devices", *([kind] if kind else [])).splitlines()
    return {m[1]: m[2] for line in lines
            if (m := re.search(r"Device ([0-9A-F:]{17}) (.+)", line))}


def networks(scan):
    result = {}
    for line in run("nmcli", "-t", "-e", "no", "-f", "IN-USE,SIGNAL,SECURITY,SSID",
                    "dev", "wifi", "list", "--rescan", "yes" if scan else "no",
                    timeout=14).splitlines():
        fields = line.split(":", 3)
        if len(fields) != 4 or not fields[3]:
            continue
        active, signal, security, name = fields
        if name not in result or active == "*":
            result[name] = dict(key=name, name=name, active=active == "*",
                                detail=(security or "Open") + "   " + signal + "%",
                                secure=bool(security))
    return sorted(result.values(), key=lambda row: not row["active"])


class PiControls(QObject):
    changed = Signal()
    finished = Signal(object)
    spectrumChanged = Signal()

    def __init__(self, parent):
        super().__init__(parent)
        self.bands = [0.0] * 6
        self.monitor_name = ""
        self.reader = None
        self.meter_bytes = bytearray()
        self.last_meter_frame = 0.0
        self.meter_timer = QTimer(self)
        self.meter_timer.timeout.connect(self.sampleSpectrum)
        parent.aboutToQuit.connect(self.closeMonitor)
        self.prefs = QSettings(self)
        self._closing = False
        self._handoff = threading.Lock()
        self.state = dict(wifi=[], bt=[], audio=[], volume=0, busy=False, message="",
                          brightness=self.prefs.value("displayBrightness", 100, type=int))
        self.working = False
        self.queued = []
        self.volume_sink = ""
        self.retry = 0
        # An unattended Bluetooth retry must not block the PipeWire controls.
        self.reconnect = QProcess(self)
        self.reconnect.setStandardOutputFile(QProcess.nullDevice())
        self.reconnect.setStandardErrorFile(QProcess.nullDevice())
        self.connect_timeout = QTimer(self, singleShot=True, interval=7000)
        self.connect_timeout.timeout.connect(self.reconnect.kill)
        self.reconnect.finished.connect(self._reconnected)
        self.previous = ""
        self.available = os.path.exists("/usr/bin/pactl") and os.path.exists("/usr/bin/bluetoothctl")
        self.volume_timer = QTimer(self)
        self.volume_timer.setSingleShot(True)
        self.volume_timer.timeout.connect(self.set_volume)
        self.finished.connect(self.complete)
        self.timer = QTimer(self)
        self.timer.timeout.connect(self.poll)
        if self.available:
            self.timer.start(6000)
            self.poll()
        else:
            self.state["message"] = "Device controls available on Raspberry Pi"

    @Property("QVariantList", notify=spectrumChanged)
    def spectrum(self):
        return self.bands

    @Slot(str)
    def monitorOutput(self, source):
        if source:
            source = os.getenv("CE437_PREVIEW_MONITOR", "") or source
        if self.monitor_name == source and (not source or (self.reader and self.reader.state() != QProcess.NotRunning)):
            return
        self.stopMonitor()
        if source and os.path.isfile("/usr/bin/parec"):
            self.monitor_name = source
            self.reader = QProcess(self)
            self.reader.finished.connect(self._check_monitor)
            self.reader.start("/usr/bin/parec", ["--device=" + source, "--raw", "--format=s16le",
                              "--rate=16000", "--channels=1", "--latency-msec=50"])
            self.meter_timer.start(65)

    def _check_monitor(self):
        # Route switches (A2DP/HFP) can remove and recreate the same sink.
        if self.reader is self.sender() and self.monitor_name:
            QTimer.singleShot(1200, self._retry_monitor)

    def _retry_monitor(self):
        if self.monitor_name and self.reader and self.reader.state() == QProcess.NotRunning:
            self.monitorOutput(self.monitor_name)

    def stopMonitor(self):
        self.meter_timer.stop()
        reader, self.reader = self.reader, None
        if reader is not None:
            if reader.state() != QProcess.NotRunning:
                reader.finished.connect(reader.deleteLater)
                reader.kill()
            else:
                reader.deleteLater()
        self.meter_bytes.clear()
        self.last_meter_frame = 0.0
        self.monitor_name = ""
        self.bands = [0.0] * 6
        self.spectrumChanged.emit()

    def closeMonitor(self):
        # A BlueZ request may still be waiting for a disconnected speaker.
        # Close the mailbox without joining or waiting for the device.
        with self._handoff:
            self._closing = True
        self.timer.stop()
        self.volume_timer.stop()
        self.queued.clear()
        self.connect_timeout.stop()
        if self.reconnect.state() != QProcess.NotRunning:
            self.reconnect.kill()
        self.stopMonitor()
        for reader in self.findChildren(QProcess):
            if reader.state() != QProcess.NotRunning:
                reader.waitForFinished(500)

    def sampleSpectrum(self):
        if not self.reader:
            return
        self.meter_bytes.extend(bytes(self.reader.readAllStandardOutput()))
        now = time.monotonic()
        if len(self.meter_bytes) < 1024:
            if now - self.last_meter_frame < 0.18 or not any(self.bands):
                return
            self.bands = [0.0] * 6
            self.spectrumChanged.emit()
            return
        # Keep a partial int16 for the next pipe read.
        end = len(self.meter_bytes) & ~1
        samples = array("h", self.meter_bytes[end - 1024:end])
        del self.meter_bytes[:end]
        self.last_meter_frame = now
        levels = []
        for _ in range(6):
            pairs = list(zip(samples[::2], samples[1::2]))
            rms = math.sqrt(sum((a-b)**2 for a,b in pairs)/len(pairs)) / 65536
            levels.append(max(0.0,min(1.0,(20*math.log10(max(rms,1e-6))+64)/56)))
            samples = [(a+b)*0.5 for a,b in pairs]
        self.bands = levels[::-1]
        self.spectrumChanged.emit()

    @Property(bool, constant=True)
    def managed(self):
        return self.available

    @Property("QVariantMap", notify=changed)
    def status(self):
        return self.state

    @Slot(int)
    def brightness(self, value):
        value = max(25, min(value, 100))
        self.prefs.setValue("displayBrightness", value)
        self.state["brightness"] = value
        self.changed.emit()

    @Slot(int)
    def volume(self, percent):
        self.volume_sink = self.active_sink()
        self.state["volume"] = min(100, max(0, percent))
        self.volume_timer.start(160)
        self.changed.emit()

    def active_sink(self):
        return next((d["key"] for d in self.state["audio"] if d["active"]), "")

    def set_volume(self):
        if self.volume_sink and self.volume_sink == self.active_sink():
            self.action("level", self.volume_sink, str(self.state["volume"]))

    @Slot(object)
    def complete(self, values):
        if self._closing:
            return
        self.working = False
        # Only the main thread owns QSettings. Apply just the worker's changes
        # so that concurrent UI edits such as brightness are preserved.
        for key, value in values.pop("_audio_changes", {}).items():
            if value is None:
                self.prefs.remove(key)
            else:
                self.prefs.setValue(key, value)
        if "audio" in values:
            output = next((d for d in values["audio"] if d["active"]), {})
            sink = output.get("key", "")
            if sink != self.volume_sink:
                self.volume_timer.stop()
            pending = any(op == "level" and key == sink for op, key, _ in self.queued)
            if not self.volume_timer.isActive() and not pending:
                values["volume"] = output.get("volume", 0)
        target = values.pop("_reconnect", None)
        if (target and self.reconnect.state() == QProcess.NotRunning
                and not any(op in ("connect", "disconnect", "scan") for op, _, _ in self.queued)):
            self.reconnect.start("bluetoothctl", ["--timeout", "5", "connect", target])
            self.connect_timeout.start()
        self.state.update(values, busy=False)
        if self.queued:
            args = self.queued.pop(0)
            self.action(*args)
        self.changed.emit()

    def _reconnected(self, code, status):
        self.connect_timeout.stop()
        if not self._closing and code == 0 and status == QProcess.NormalExit:
            # Give PipeWire a moment to publish the sink before refreshing.
            QTimer.singleShot(600, self.poll)

    def poll(self):
        if not self._closing and not self.working:
            self.action("poll", "", "")

    @Slot(str, str, str)
    def action(self, op, key, secret):
        if self._closing:
            return
        if op in ("connect", "disconnect", "scan") and self.reconnect.state() != QProcess.NotRunning:
            self.reconnect.kill()
        if self.working or not self.available:
            if self.working and op != "poll":
                if op == "level" and self.queued and self.queued[-1][:2] == (op, key):
                    self.queued.pop()
                self.queued.append((op, key, secret))
                self.state["busy"] = True
                self.changed.emit()
            return
        self.working = True
        if op != "poll":
            self.state.update(busy=True, message="")
            self.changed.emit()
        prefs = {k: self.prefs.value(k) for k in self.prefs.allKeys()
                 if k in ("speaker", "output") or k.startswith("sinkVolume/")}
        threading.Thread(target=self.worker, args=(op, key, secret, prefs), daemon=True).start()

    def worker(self, op, key, secret, original):
        # Never create or access a Qt settings object on a daemon thread.
        prefs = original.copy()
        if self._closing:
            return
        try:
            result = self._collect(op, key, secret, prefs)
        except (KeyError, StopIteration, AttributeError, OverflowError, TypeError, ValueError):
            # A PipeWire device can disappear midway through a refresh.
            # Always release the busy state and let the next poll recover.
            result = {"audio": [], "message": "Audio device unavailable. Try again."}
        if self._closing:
            return
        delta = {k: prefs.get(k) for k in original.keys() | prefs.keys()
                 if prefs.get(k) != original.get(k)}
        if delta:
            result["_audio_changes"] = delta
        with self._handoff:
            if not self._closing:
                self.finished.emit(result)

    def _collect(self, op, key, secret, prefs):
        result = {}
        picked_audio = None
        try:
            if op == "level" and key == run("pactl", "get-default-sink"):
                run("pactl", "set-sink-volume", key, str(int(secret)) + "%")
            if op == "wifi":
                if not key or key.startswith("-") or "\n" in secret:
                    raise ValueError()
                if secret:
                    run("nmcli", "--wait", "20", "--ask", "device", "wifi", "connect", key,
                        password=secret + "\n", timeout=24)
                else:
                    run("nmcli", "--wait", "20", "device", "wifi", "connect", key, timeout=24)
            if op == "scan":
                subprocess.run(["bluetoothctl", "--timeout", "6", "scan", "on"],
                               capture_output=True, timeout=10)
            if op in ("connect", "disconnect"):
                if key not in devices():
                    raise ValueError()
                sink_prefix = "bluez_output." + key.replace(":", "_")
                if op == "disconnect":
                    if prefs.get("speaker") == key or prefs.get("output","").startswith(sink_prefix+"."):
                        prefs["speaker"] = "off"
                        prefs.pop("output", None)
                    run("bluetoothctl", "disconnect", key, timeout=10)
                    for _ in range(6):
                        if sink_prefix not in run("pactl", "list", "short", "sinks"):
                            break
                        time.sleep(0.15)
                else:
                    if key not in devices("Paired"):
                        run("bluetoothctl", "--timeout", "15", "pair", key, timeout=18)
                    run("bluetoothctl", "connect", key, timeout=14)
                    if key not in devices("Connected"):
                        raise ValueError()
                    run("bluetoothctl", "trust", key)
                    # A phone may expose an HFP gateway without being a speaker.
                    for _ in range(10):
                        if sink_prefix+"." in run("pactl", "list", "short", "sinks"):
                            prefs["speaker"] = key
                            prefs.pop("output", None)
                            self.previous = ""
                            break
                        time.sleep(0.15)
            if op == "audio":
                picked_audio = self.output(prefs, key)
        except (OSError, ValueError, subprocess.SubprocessError):
            result["message"] = "Connection failed. Check password or signal." if op == "wifi" else "Device unavailable. Try again."
        if self._closing:
            return result
        if op not in ("audio_refresh", "level", "audio"):
            try:
                result["wifi"] = networks(op == "refresh")
            except (OSError, subprocess.SubprocessError):
                result["wifi"] = []
            try:
                paired, connected = devices("Paired"), devices("Connected")
                known = devices()
                target = prefs.get("speaker", next((k for k,v in paired.items() if "thinkplus" in v.lower()), ""))
                if not self._closing and target in paired and target not in connected and time.monotonic() >= self.retry and op == "poll":
                    self.retry = time.monotonic() + 35
                    result["_reconnect"] = target
                result["bt"] = [dict(key=k, name=v, active=k in connected,
                                     detail="Connected" if k in connected else "Paired" if k in paired else "Pair")
                                for k,v in known.items() if k in paired or k in connected or v != k.replace(":", "-")]
            except (OSError, subprocess.SubprocessError):
                pass
        if self._closing:
            return result
        try:
            result["audio"] = picked_audio if picked_audio is not None else self.output(prefs)
        except (OSError, ValueError, KeyError, subprocess.SubprocessError):
            result["audio"] = []
        return result

    def output(self, prefs, pick=""):
        sinks = {s["name"]:s for s in json.loads(run("pactl", "-f", "json", "list", "sinks"))
                 if s["name"] != "auto_null"}
        current = run("pactl", "get-default-sink")
        preferred = prefs.get("output", "")
        speaker = prefs.get("speaker", "").replace(":", "_")
        if pick and pick not in sinks:
            raise ValueError()
        target = pick or (preferred if preferred in sinks else next(
            (k for k,v in sinks.items() if (speaker and speaker in k) or
             (not speaker and "thinkplus" in v["description"].lower())), current))
        if target in sinks:
            channels = sinks[target].get("volume")
            if not channels:
                raise ValueError("Sink not ready")
            volume = round(next(iter(channels.values()))["value"] * 100 / 65536)
            if self._closing:
                return []
            # PipeWire may allocate a new profile suffix after reconnection.
            stable = re.match(r"bluez_output\.([A-Fa-f0-9_]{17})", target)
            setting = "sinkVolume/" + (stable[1] if stable else target)
            if stable and setting not in prefs and "sinkVolume/" + target in prefs:
                prefs[setting] = prefs["sinkVolume/" + target]
            if self.previous != target and setting in prefs:
                try:
                    volume = min(100, max(0, int(prefs[setting])))
                except (ValueError, TypeError, OverflowError):
                    volume = min(100, max(0, volume))
                run("pactl", "set-sink-volume", target, str(volume) + "%")
            if current != target:
                run("pactl", "set-default-sink", target)
            if pick:
                prefs["output"] = target
            if str(prefs.get(setting)) != str(volume):
                prefs[setting] = volume
        self.previous = target if target in sinks else ""
        return [dict(key=k, name=s["description"], active=k == target, volume=volume if k == target else 0,
                     detail="Selected" if k == target else "Select") for k,s in sinks.items()]

