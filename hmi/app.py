import argparse
import io
import wave
from dataclasses import dataclass
import json
import math
import os
from pathlib import Path
import guidance_vi
from guidance_mix import spotify_window
import shutil
import signal
from can_feed import CanFeed
from vehicle_sounds import VehicleAudio
import subprocess
import threading
import struct
import sys
import time

from PySide6.QtCore import QObject, QBuffer, QIODevice, QProcess, Property, QSettings, QStandardPaths, QTimer, QUrl, Signal, Slot
from PySide6.QtGui import QGuiApplication, QSurfaceFormat
from PySide6.QtMultimedia import QAudio, QAudioFormat, QAudioSink, QMediaDevices, QAudioOutput, QMediaPlayer
from PySide6.QtQml import QQmlApplicationEngine
from PySide6.QtQuick import QQuickWindow


FRAME = struct.Struct("=IB3x8s")
DRIVE, CLIMATE, BELTS, COMMAND, ACK = 0x180, 0x181, 0x182, 0x200, 0x201
CAN_FILTERS = b"".join(struct.pack("=II", identifier, 0xC00007FF)
                       for identifier in (DRIVE, CLIMATE, BELTS, ACK))
EMPTY = dict(speed=-1, gear="–", ignition=False, hazards=False, beam=False,
             left=False, right=False, door=False, lowBeam=False, parked=False,
             welcomePhase=0, welcomeSupported=False, temperature=-1, humidity=-1)
UNKNOWN, UNBUCKLED, BUCKLED = range(3)
PASSENGER_OCCUPIED = 2
VEHICLE_COMMANDS = {
    1: ("hazards", "Hazard lights"),
    2: ("beam", "High beams"),
    3: ("ignition", "Start"),
}


@dataclass
class PendingCommand:
    sequence: int
    command: int
    value: bool
    deadline: float
    acknowledged: bool = False
    observed: bool = False
    issued: float = float("-inf")


def startup_phase(elapsed):
    # The display has more time for the crest and mirrors without an ECU clock.
    for end, phase in ((2.02, 5), (2.30, 1), (2.56, 2), (2.82, 3), (3.20, 4)):
        if elapsed < end:
            return phase
    return 0


class ClimateAlert:
    def __init__(self, low, high, margin):
        self.low, self.high, self.margin = low, high, margin
        self.reset()

    def reset(self):
        self.level = self.candidate = ""
        self.samples = 0
        self.last_sample = float("-inf")

    def update(self, value, now):
        if value < 0:
            self.reset()
            return
        low = self.low + (self.margin if self.level == "low" else 0)
        high = self.high - (self.margin if self.level == "high" else 0)
        candidate = "low" if value <= low else "high" if value >= high else ""
        if candidate != self.candidate:
            self.candidate = candidate
            self.samples = 0
            self.last_sample = float("-inf")
        if now - self.last_sample < 1.5:
            return
        self.last_sample = now
        self.samples = min(3, self.samples + 1)
        if self.samples == 3:
            self.level = candidate


def pause_spotify_player():
    """Wait for the Pi's Spotify player to release audio before starting VOV."""
    def bus(*args):
        return subprocess.check_output(
            ["busctl", "--user", "--no-pager", *args], text=True, timeout=2
        ).strip()

    for row in bus("--no-legend", "list").splitlines():
        fields = row.split()
        if not fields or not fields[0].startswith("org.mpris.MediaPlayer2.chromium"):
            continue
        try:
            args = Path("/proc", fields[1], "cmdline").read_bytes()
        except FileNotFoundError:
            continue
        if not spotify_window(args):
            continue
        target = [fields[0], "/org/mpris/MediaPlayer2", "org.mpris.MediaPlayer2.Player"]
        def playing():
            return bus("get-property", *target, "PlaybackStatus") == 's "Playing"'
        if playing():
            bus("call", *target, "Pause")
            for _ in range(12):
                if not playing():
                    break
                time.sleep(0.075)
            else:
                raise TimeoutError("Spotify did not pause")


class Dashboard(QObject):
    changed = Signal()
    mediaChanged = Signal()
    queueChanged = Signal()
    guidanceChanged = Signal()
    volumeChanged = Signal()
    soundRequested = Signal(str)

    radioFocusReady = Signal(int, bool)
    kioskChanged = Signal()
    kioskFailed = Signal()
    parkInterrupted = Signal(bool)

    @Slot()
    def pauseExternalSpotify(self):
        if not sys.platform.startswith("linux"):
            return
        def worker():
            try:
                pause_spotify_player()
            except (OSError, ValueError, TimeoutError, subprocess.SubprocessError):
                pass
        threading.Thread(target=worker, daemon=True).start()

    @Slot(int)
    def requestRadioFocus(self, request):
        def pause_local_spotify():
            try:
                if sys.platform.startswith("linux"):
                    pause_spotify_player()
            except (OSError, ValueError, TimeoutError, subprocess.SubprocessError):
                self.radioFocusReady.emit(request, False)
            else:
                self.radioFocusReady.emit(request, True)
        threading.Thread(target=pause_local_spotify, daemon=True).start()

    def __init__(self, interface, music):
        super().__init__()
        self.return_overlay = "theater_back.py"
        self.tiktok = QProcess(self)
        self.tiktok.setStandardOutputFile(QProcess.nullDevice())
        self.tiktok.setStandardErrorFile(QProcess.nullDevice())
        self.tiktok_kill = QTimer(self, singleShot=True, interval=1000)
        self.theater_back = QProcess(self)
        self._kiosk_open = False
        self._kiosk_closing = False
        self.tiktok_kill.timeout.connect(self._end_stuck_kiosk)
        for process in (self.theater_back, self.tiktok):
            process.finished.connect(self._kiosk_finished)
            process.errorOccurred.connect(self._kiosk_error)
            process.started.connect(self._kiosk_started)
        QGuiApplication.instance().aboutToQuit.connect(self._shutdown_kiosk)
        self.interface = interface
        self.bus = None
        self.last_drive = self.last_climate = self.last_belts = float("-inf")
        self.retry_at = 0
        self.display_started = None
        self.display_phase = 0
        self.replay_parked = False
        self.pending = None
        self.sequence = int(time.monotonic() * 1000) % 256
        self.feedback = ""
        self.status = "Waiting for CAN"
        self.data = EMPTY.copy()
        self.moving = False
        self.temperature_alert = ClimateAlert(16, 35, 2)
        self.humidity_alert = ClimateAlert(30, 75, 5)
        self.belts = (UNKNOWN, UNKNOWN, UNKNOWN)
        self.had_drive_data = False
        self._last_state = None
        self.settings = QSettings("CE437", "Infotainment")
        self.dark = self.settings.value("dark", True, type=bool)
        self.library = [{"title": p.stem, "artist": "", "artwork": "", "store": "",
                         "url": QUrl.fromLocalFile(str(p.resolve())).toString()}
                        for p in sorted(music.iterdir()) if p.is_file() and
                        p.suffix.lower() in {".wav", ".mp3", ".ogg", ".flac", ".m4a"}] if music.is_dir() else []
        self.index = -1
        self.media_error = ""
        self.audio = QAudioOutput(self)
        self.media_volume = self.settings.value("mediaVolume", 0.45, type=float)
        self.audio.setVolume(self.media_volume)
        self.pcm_voice = None
        self.pcm_device_id = None
        self.pcm_format = None
        self.voice = QMediaPlayer(self)
        self.voice_audio = QAudioOutput(self)
        self.voice_audio.setVolume(0.93)
        self.voice.setAudioOutput(self.voice_audio)
        self.voice_buffer = QBuffer(self)
        self.reroute_notice_active = False
        self.deferred_guidance = None
        self.voice.mediaStatusChanged.connect(self._guidance_status)
        self.voice.playbackStateChanged.connect(self._voice_changed)
        self.voice.errorOccurred.connect(lambda *_: self.stopGuidance())
        self.sounds = VehicleAudio(self)
        self.soundRequested.connect(self.sounds.play)
        self.player = QMediaPlayer(self)
        self.player.setAudioOutput(self.audio)
        self._last_position_emit = 0.0
        self.player.positionChanged.connect(self._on_position_changed)
        self.player.durationChanged.connect(lambda _: self.mediaChanged.emit())
        self.player.playbackStateChanged.connect(lambda _: self.mediaChanged.emit())
        self.player.errorOccurred.connect(self.on_media_error)
        self.player.mediaStatusChanged.connect(self.on_media_status)
        self.timer = QTimer(self)
        self.timer.timeout.connect(self.tick)
        self.timer.start(100)
        self.tick()

    def _on_position_changed(self, position):
        now = time.monotonic()
        if position == 0 or now - self._last_position_emit >= 0.2:
            self._last_position_emit = now
            self.mediaChanged.emit()

    @Slot(result=bool)
    def parkedNow(self):
        # Re-check on the action itself. A stalled GUI can miss a watchdog tick.
        return (time.monotonic() - self.last_drive < 1 and self.data["parked"]
                and self.data["gear"] == "P" and self.data["speed"] == 0)

    @Slot(result="QVariantMap")
    def signalHealth(self):
        # This is read only by the visible diagnostics screen. Publishing it with
        # every drive packet would trigger all telemetry bindings on every frame.
        now = time.monotonic()
        def age(stamp):
            return max(0, int((now - stamp) * 1000)) if math.isfinite(stamp) else -1
        return dict(interface=self.interface, connected=self.bus is not None,
                    drive=age(self.last_drive), climate=age(self.last_climate),
                    belts=age(self.last_belts))

    @Property(str, constant=True)
    def theaterGestures(self):
        # The same packaged code handles mouse drags in Qt and the separate kiosk.
        try:
            return (Path(__file__).resolve().parent / "tiktok_touch/swipe.js").read_text(encoding="utf-8")
        except OSError:
            return ""

    @Property(bool, notify=kioskChanged)
    def kioskOpen(self):
        return self._kiosk_open and not self._kiosk_closing

    @Slot(result=bool)
    def openTikTok(self):
        if not self.parkedNow() or self._kiosk_closing:
            return False
        if self._kiosk_open:
            return True
        chromium = shutil.which("chromium")
        overlay = Path(__file__).with_name(self.return_overlay)
        if not chromium or not overlay.is_file():
            return False
        if any(p.state() != QProcess.NotRunning for p in (self.tiktok, self.theater_back)):
            return False
        profile = Path(QStandardPaths.writableLocation(QStandardPaths.AppDataLocation)) / "TikTokChromium"
        try:
            profile.mkdir(mode=0o700, parents=True, exist_ok=True)
        except OSError:
            return False
        gestures = Path(__file__).resolve().with_name("tiktok_touch")
        # Keep the user's own Chromium profile and its existing keyring.
        # Never block CAN or UI events on a new Chromium process or the GTK return control.
        self._kiosk_open = True
        self.kioskChanged.emit()
        self.theater_back.start("/usr/bin/python3", [str(overlay)])
        if not self.kioskOpen:
            return False
        self.tiktok.start(chromium, [
            f"--load-extension={gestures}",
            f"--user-data-dir={profile}", "--app=https://www.tiktok.com/explore",
            "--kiosk", "--ozone-platform=wayland", "--disable-background-mode",
            "--no-first-run", "--no-default-browser-check", "--autoplay-policy=user-gesture-required",
        ])
        return True

    @Slot()
    def _kiosk_started(self):
        # A gear change or call may arrive while either child is still starting.
        if not self.kioskOpen or not self.parkedNow():
            self.closeTikTok()

    def _kiosk_error(self, error):
        if error == QProcess.FailedToStart:
            report = self.kioskOpen
            self.closeTikTok()
            if report:
                self.kioskFailed.emit()

    @Slot()
    def _kiosk_finished(self):
        self.closeTikTok()

    @Slot()
    def _end_stuck_kiosk(self):
        for process in (self.tiktok, self.theater_back):
            if process.state() != QProcess.NotRunning:
                process.kill()

    @Slot()
    def _shutdown_kiosk(self):
        self.closeTikTok()
        # The Qt event loop won't run the kill timer after aboutToQuit.
        for process in (self.tiktok, self.theater_back):
            if process.state() != QProcess.NotRunning and not process.waitForFinished(700):
                process.kill()
                process.waitForFinished(300)

    @Slot()
    def closeTikTok(self):
        previous = self.kioskOpen
        self._kiosk_closing = True
        self._kiosk_open = False
        if previous:
            self.kioskChanged.emit()
        pending = False
        for process in (self.tiktok, self.theater_back):
            state = process.state()
            if state == QProcess.Running:
                process.terminate()
            if state != QProcess.NotRunning:
                pending = True
        if not pending:
            self.tiktok_kill.stop()
            self._kiosk_closing = False
        elif not self.tiktok_kill.isActive():
            self.tiktok_kill.start()

    def on_media_error(self, error, message):
        self.media_error = message
        self.mediaChanged.emit()

    def on_media_status(self, status):
        if status == QMediaPlayer.MediaStatus.EndOfMedia and self.index + 1 < len(self.library):
            self.select(self.index + 1)

    @Property("QVariantMap", notify=changed)
    def state(self):
        driver_belt, occupancy, passenger_belt = self.belts
        belt_reminder = self.data["speed"] >= 0 and (self.data["ignition"] or self.moving)
        return dict(self.data, displayPhase=self.display_phase, status=self.status, feedback=self.feedback,
                    pending=self.pending is not None, dark=self.dark,
                    signalInterrupted=self.had_drive_data and self.data["speed"] < 0,
                    doorWarning=self.moving and self.data["door"],
                    driverBeltWarning=belt_reminder and driver_belt == UNBUCKLED,
                    passengerBeltWarning=(belt_reminder and occupancy == PASSENGER_OCCUPIED
                                          and passenger_belt == UNBUCKLED),
                    temperatureAlert=self.temperature_alert.level, humidityAlert=self.humidity_alert.level)

    @Property("QVariantMap", constant=True)
    def climateLimits(self):
        return {
            "temperature": [self.temperature_alert.low, self.temperature_alert.high],
            "humidity": [self.humidity_alert.low, self.humidity_alert.high],
        }

    def publish(self, before=None):
        current = self.state
        baseline = self._last_state if before is None else before
        self._last_state = current
        if current != baseline:
            self.changed.emit()

    def command_feedback(self, command, message):
        self.feedback = f"{VEHICLE_COMMANDS[command][1]} · {message}"

    def finish_command_if_confirmed(self):
        pending = self.pending
        if pending and pending.acknowledged and pending.observed:
            self.command_feedback(pending.command, "Confirmed")
            self.pending = None

    @Slot(bool)
    def indicatorTick(self, lit):
        self.soundRequested.emit("indicator-make" if lit else "indicator-break")

    @Slot()
    def locatorSound(self):
        self.soundRequested.emit("locator-horn")

    @Slot()
    def doorWarningSound(self):
        self.soundRequested.emit("door-chime")

    @Property("QVariantList", constant=True)
    def musicLibrary(self):
        return self.original_library

    @Slot("QVariantList", int)
    def playCollection(self, entries, index):
        if not 0 <= index < len(entries):
            return
        self.library = entries
        self.index = -1
        self.queueChanged.emit()
        self.select(index)

    @Property("QStringList", notify=queueChanged)
    def tracks(self):
        return [track["title"] for track in self.library]

    @Property("QVariantList", notify=queueChanged)
    def trackDetails(self):
        return self.library

    @Property("QVariantMap", notify=mediaChanged)
    def media(self):
        return dict(index=self.index,
                    playing=self.player.playbackState() == QMediaPlayer.PlaybackState.PlayingState,
                    position=self.player.position(), duration=self.player.duration(),
                    error=self.media_error)

    @Slot()
    def toggleTheme(self):
        self.dark = not self.dark
        self.settings.setValue("dark", self.dark)
        self.publish()

    @Slot(int)
    def select(self, index):
        if 0 <= index < len(self.library):
            self.index = index
            self.media_error = ""
            self.player.setSource(QUrl(self.library[index]["url"]))
            self.player.setPosition(0)
            self.player.play()
            self.mediaChanged.emit()

    @Slot()
    def playback(self):
        if self.index < 0:
            self.select(0)
        elif self.media["playing"]:
            self.player.pause()
        else:
            self.player.play()

    @Slot(float)
    def seek(self, ratio):
        self.player.setPosition(int(self.player.duration() * max(0, min(1, ratio))))

    @Property(float, notify=volumeChanged)
    def mediaVolume(self):
        return self.media_volume

    @Slot(float)
    def volume(self, value):
        value = max(0.0, min(1.0, value))
        if self.media_volume == value:
            return
        self.media_volume = value
        self.settings.setValue("mediaVolume", value)
        self._apply_media_volume()
        self.volumeChanged.emit()

    @Property(bool, notify=guidanceChanged)
    def guidanceSpeaking(self):
        if self.pcm_voice is not None:
            return self.pcm_voice.state() == QAudio.State.ActiveState
        return self.voice.playbackState() == QMediaPlayer.PlayingState

    def _apply_media_volume(self):
        self.audio.setVolume(self.media_volume * (0.25 if self.guidanceSpeaking else 1.0))

    def prepare_navigation_audio(self):
        # The Pi prompts are 24 kHz mono PCM. Avoid rebuilding the
        # GStreamer decoding pipeline on the GUI thread at every maneuver.
        if sys.platform == "linux" and Path("/proc/device-tree/model").exists():
            fmt = QAudioFormat()
            fmt.setSampleRate(24000)
            fmt.setChannelCount(1)
            fmt.setSampleFormat(QAudioFormat.SampleFormat.Int16)
            self.pcm_format = fmt
            self.prompt_deadline = 0.0
            self.timer.timeout.connect(self._check_prompt_output)
            self._select_prompt_output()

    def _release_prompt_sink(self):
        self.pcm_voice.stateChanged.disconnect(self._pcm_state)
        self.pcm_voice.deleteLater()
        self.pcm_voice = None
        self.pcm_device_id = None

    def _check_prompt_output(self):
        # PulseAudio may leave a removed sink Active without emitting a change
        # until another appears. Check only during prompts on the existing tick.
        if self.pcm_voice is None or not self.voice_buffer.isOpen():
            return
        if time.monotonic() > self.prompt_deadline or not any(
                d.id() == self.pcm_device_id for d in QMediaDevices.audioOutputs()):
            self.stopGuidance()
            self._release_prompt_sink()
            # A failed stream need not report StoppedState before disposal.
            self._voice_changed(QAudio.State.StoppedState)

    def _select_prompt_output(self):
        # A QAudioSink keeps its original device. Resolve the current default
        # at a prompt boundary, never destroy a sink during an active sentence.
        if self.pcm_format is None:
            return True
        device = QMediaDevices.defaultAudioOutput()
        if self.pcm_voice is not None:
            if not device.isNull() and device.id() == self.pcm_device_id:
                return True
            self._release_prompt_sink()
        # During Bluetooth profile changes there may be no output. Asking
        # GStreamer to play then can stall the GUI and queue a stale turn.
        if device.isNull():
            return False
        if device.isFormatSupported(self.pcm_format):
            self.pcm_voice = QAudioSink(device, self.pcm_format, self)
            self.pcm_device_id = device.id()
            self.pcm_voice.setVolume(0.93)
            self.pcm_voice.stateChanged.connect(self._pcm_state)
        else:
            self.voice_audio.setDevice(device)
        return True

    def _pcm_state(self, state):
        self._voice_changed(state)
        if state == QAudio.State.IdleState and self.voice_buffer.atEnd():
            # Do not stop reentrantly from the audio callback.
            QTimer.singleShot(0, self._finish_prompt)

    def _finish_prompt(self):
        if (self.pcm_voice is not None and self.pcm_voice.state() == QAudio.State.IdleState
                and self.voice_buffer.atEnd()):
            self.pcm_voice.stop()
            self.voice_buffer.close()
            self._guidance_status(QMediaPlayer.MediaStatus.EndOfMedia)

    def _voice_changed(self, state):
        self._apply_media_volume()
        self.guidanceChanged.emit()

    @Slot()
    def stopGuidance(self):
        self.reroute_notice_active = False
        self.deferred_guidance = None
        if self.pcm_voice is not None:
            # Cancellation (call, loss of GPS, replacement turn) must not
            # wait on the GUI thread for obsolete audio to drain.
            self.pcm_voice.reset()
        else:
            self.voice.stop()
            self.voice.setSource(QUrl())
        self.voice_buffer.close()

    @Slot(int, int, str)
    @Slot(int, int, str, int, str)
    def speakGuidance(self, direction, meters, instruction, following=-1, following_text=""):
        keys = guidance_vi.prompts(direction, meters, instruction)
        if following >= 0:
            keys += ["then"] + guidance_vi.prompts(following, 0, following_text)
        if self.reroute_notice_active and meters > 0:
            self.deferred_guidance = keys
            return
        self._play_guidance(keys)

    @Slot(str, int)
    def speakNavigationStatus(self, event, heading):
        if event == "reroute":
            self._play_guidance(["reroute"], rerouting=True)
        elif event == "depart":
            self._play_guidance(["head_" + str(heading)] if 0 <= heading < 8 else ["depart"])

    def _guidance_status(self, status):
        if status == QMediaPlayer.MediaStatus.EndOfMedia and self.reroute_notice_active:
            self.reroute_notice_active = False
            QTimer.singleShot(0, self._resume_guidance)

    def _resume_guidance(self):
        if self.deferred_guidance:
            self._play_guidance(self.deferred_guidance)

    def _play_guidance(self, keys, rerouting=False):
        self.stopGuidance()
        if not self._select_prompt_output():
            return
        try:
            data = guidance_vi.audio(keys)
            if self.pcm_voice is not None:
                with wave.open(io.BytesIO(data), "rb") as stream:
                    data = stream.readframes(stream.getnframes())
            self.voice_buffer.setData(data)
        except OSError as error:
            print("Navigation audio unavailable:", error, file=sys.stderr)
            return
        self.voice_buffer.open(QIODevice.ReadOnly)
        self.reroute_notice_active = rerouting
        if self.pcm_voice is not None:
            # Bound ducking if the stream dies but its device ID is reused.
            duration = self.pcm_format.durationForBytes(len(data)) / 1_000_000
            # A cold Pulse sink can add ~2 seconds of startup latency.
            self.prompt_deadline = time.monotonic() + duration + 3.5
            self.pcm_voice.start(self.voice_buffer)
            return
        self.voice.setSourceDevice(self.voice_buffer, QUrl("navigation.wav"))
        self.voice.play()

    def receive(self, frame, now):
        if len(frame) != FRAME.size:
            return
        identifier, size, payload = FRAME.unpack(frame)
        if identifier == DRIVE and size in (4, 5):
            speed, gear, flags = struct.unpack_from("<HBB", payload)
            if gear < 4 and speed <= 3000:
                # Keep edges even when the last sample of this batch is P again.
                gap = self.had_drive_data and now - self.last_drive >= 1
                self.last_drive = now
                welcome_supported = size == 5 and payload[4] <= 5
                phase = payload[4] if welcome_supported else 0
                parked = speed == 0 and gear == 0
                off = not (flags & 1) and (self.data["ignition"] or self.data["speed"] < 0 or gap)
                was_safe = self.data["parked"] and self.data["ignition"] and not self.data["welcomePhase"]
                last = self.data["speed"]
                stable_speed = last if speed and last > 0 and abs(speed - 10 * last) < 7 else round(speed / 10)
                self.data.update(speed=stable_speed, gear="PRND"[gear], parked=parked,
                                 welcomePhase=phase if parked else 0, welcomeSupported=welcome_supported)
                self.moving = speed >= (5 if self.moving else 10)
                for bit, name in enumerate(("ignition", "hazards", "beam", "left", "right", "door", "lowBeam")):
                    self.data[name] = bool(flags & (1 << bit))
                if off or (was_safe and (gap or not parked or phase or not (flags & 1))):
                    self.parkInterrupted.emit(bool(off))
                pending = self.pending
                if pending and pending.issued <= now < pending.deadline:
                    name, _ = VEHICLE_COMMANDS[pending.command]
                    pending.observed = self.data[name] == pending.value
                    self.finish_command_if_confirmed()
        elif identifier == CLIMATE and size == 2:
            temperature, humidity = payload[:2]
            self.last_climate = now
            self.data.update(temperature=temperature if temperature <= 50 else -1,
                             humidity=humidity if humidity <= 100 else -1)
            self.temperature_alert.update(self.data["temperature"], now)
            self.humidity_alert.update(self.data["humidity"], now)
        elif identifier == BELTS and size == 3:
            driver, occupancy, passenger = payload[:3]
            if driver <= BUCKLED and occupancy <= PASSENGER_OCCUPIED and passenger <= BUCKLED:
                self.belts = (driver, occupancy, passenger)
                self.last_belts = now
        elif identifier == ACK and size == 3 and self.pending:
            sequence, command, result = payload[:3]
            pending = self.pending
            if (sequence, command) == (pending.sequence, pending.command) and pending.issued <= now < pending.deadline:
                if result:
                    self.command_feedback(command, "Rejected by ECU")
                    self.pending = None
                else:
                    pending.acknowledged = True
                    self.command_feedback(command, "Waiting for ECU state")
                    self.finish_command_if_confirmed()

    def can_tick(self, now):
        if self.bus is None and now >= self.retry_at:
            try:
                self.bus = CanFeed(self, self.interface, CAN_FILTERS, self.tick)
            except (OSError, AttributeError):
                self.retry_at = now + 1
        if self.bus:
            try:
                for frame, received in self.bus.read_batch(now, FRAME.size):
                    self.receive(frame, received)
                if getattr(self.bus, "backlogged", False):
                    # Overload is not a never-connected maintenance bench.
                    self.had_drive_data = True
                    self.last_drive = self.last_climate = self.last_belts = float("-inf")
            except OSError:
                self.bus.close()
                self.bus = None
                self.last_drive = self.last_climate = self.last_belts = float("-inf")
                self.retry_at = now + 1
                if self.pending:
                    self.command_feedback(self.pending.command, "CAN connection lost")
                    self.pending = None
        fresh = now - self.last_drive < 1
        if fresh:
            self.had_drive_data = True
            self.status = "CAN data received"
        elif self.bus is None:
            self.status = "CAN interface unavailable"
        elif self.had_drive_data:
            self.status = "CAN data lost"
        else:
            self.status = "Waiting for CAN data"
        if not fresh:
            if self.pending:
                self.command_feedback(self.pending.command, "CAN data lost")
                self.pending = None
            self.moving = False
            self.data.update({name: EMPTY[name] for name in EMPTY if name not in ("temperature", "humidity")})
        if now - self.last_climate >= 6:
            self.data.update(temperature=-1, humidity=-1)
            self.temperature_alert.reset()
            self.humidity_alert.reset()
        if now - self.last_belts >= 1:
            self.belts = (UNKNOWN, UNKNOWN, UNKNOWN)

    @Slot(result=bool)
    def canLeaveDashboard(self):
        # Preserve maintenance access on a bench that has never seen a drive
        # packet. A previously connected but now stale bus is not parking.
        offline_bench = not self.had_drive_data and self.data["speed"] < 0
        return ((offline_bench or self.parkedNow()) and not self.pending and
                not any(self.data.get(k) for k in ("hazards", "left", "right", "door")))

    @Slot(result=bool)
    def powerOffPi(self):
        if isinstance(self, LaptopPreview) or not Path("/proc/device-tree/model").exists():
            return False
        if not Path("/proc/device-tree/model").read_bytes().startswith(b"Raspberry Pi"):
            return False
        if not self.canLeaveDashboard():
            return False
        try:
            subprocess.run(["sudo", "-n", "/usr/bin/systemctl", "--no-block", "poweroff"],
                           check=True, timeout=2)
            return True
        except (OSError, subprocess.SubprocessError):
            return False

    def parked_for_replay(self):
        return (self.data["parked"] and self.data["ignition"] and not self.pending
                and not any(self.data.get(k) for k in ("left", "right", "hazards", "door")))

    @Slot()
    def replayStartup(self):
        if self.data["speed"] < 0:
            self.wakeDisplay()
        elif self.parkedNow() and self.parked_for_replay():
            self.replay_parked = True
            self.display_started = time.monotonic()
            self.tick()

    @Slot()
    def wakeDisplay(self):
        if self.data["speed"] < 0 and not self.had_drive_data:
            self.display_started = time.monotonic()
            self.tick()

    def tick(self):
        now = time.monotonic()
        if self._last_state is None:
            self._last_state = self.state
        self.can_tick(now)
        if self.display_started is not None:
            allowed = self.parked_for_replay() if self.replay_parked else self.data["speed"] < 0
            self.display_phase = startup_phase(now - self.display_started) if allowed else 0
            if not self.display_phase:
                self.replay_parked = False
                self.display_started = None
        if self.pending and now >= self.pending.deadline:
            pending = self.pending
            self.pending = None
            message = "ECU state not confirmed" if pending.acknowledged else "No response from ECU"
            self.command_feedback(pending.command, message)
        self.publish()

    @Slot(int)
    def control(self, command):
        if command not in VEHICLE_COMMANDS or self.pending:
            return
        if self._last_state is None:
            self._last_state = self.state
        name, _ = VEHICLE_COMMANDS[command]
        if command == 3 and (self.data["ignition"] or not self.data["parked"] or not self.data["welcomeSupported"]):
            return
        value = True if command == 3 else not self.data[name]
        if not self.bus or time.monotonic() - self.last_drive >= 1:
            self.command_feedback(command, "Fresh CAN data required")
        elif command == 2 and not self.parkedNow():
            self.command_feedback(command, "Shift to Park to test")
        else:
            self.sequence = (self.sequence + 1) % 256
            try:
                issued = time.monotonic()
                self.bus.send(FRAME.pack(COMMAND, 3, bytes((self.sequence, command, value))))
                self.pending = PendingCommand(self.sequence, command, value, issued + 1, issued=issued)
                self.command_feedback(command, "Command sent")
            except OSError:
                self.command_feedback(command, "Could not send CAN command")
        self.publish()


class LaptopPreview(Dashboard):
    """Local instrument inputs for viewing the production QML without SocketCAN."""

    def __init__(self, interface, music):
        self.started = time.monotonic()
        self.manual_gear = ""
        self.preview_speed = 0
        self.preview_ignition = True
        self.welcome_started = None
        self.preview_hazards = False
        self.preview_beams = False
        self.preview_extra_flags = 0
        self.preview_belts = None
        self.preview_climate = (27, 64)
        super().__init__(interface, music)
        catalog = Path(__file__).with_name("music-previews.json")
        self.library[:0] = json.loads(catalog.read_text(encoding="utf-8"))

    def can_tick(self, now):
        phase = (now - self.started) % 40
        parked = self.manual_gear == "P" if self.manual_gear else phase >= 32
        speed = 0 if parked else round(840 * math.sin(math.pi * phase / 32) ** 2)
        if self.manual_gear:
            speed = self.preview_speed if self.manual_gear == "D" else 0
        flags = int(self.preview_ignition) | (int(self.preview_hazards) << 1) | (int(self.preview_beams) << 2)
        drive = struct.pack("<HBB", speed, "PRND".index(self.manual_gear) if self.manual_gear else (0 if parked else 3), flags | self.preview_extra_flags)
        welcome = 0
        if self.welcome_started is not None:
            elapsed = now - self.welcome_started
            welcome = startup_phase(elapsed)
        drive += bytes([welcome])
        self.receive(FRAME.pack(DRIVE, len(drive), drive), now)
        self.receive(FRAME.pack(CLIMATE, 2, bytes(self.preview_climate)), now)
        if self.preview_belts is not None:
            self.receive(FRAME.pack(BELTS, 3, bytes(self.preview_belts)), now)
        self.status = "Local preview"

    @Slot(str)
    def previewGear(self, gear):
        if gear in ("P", "R", "N", "D"):
            if gear != "D":
                self.preview_speed = 0
            self.manual_gear = gear
            self.tick()

    @Slot(int)
    def previewSpeed(self, kmh):
        if self.manual_gear == "D":
            self.preview_speed = 10 * max(0, min(300, kmh))
            self.tick()

    @Slot(str, int)
    def previewSensor(self, field, number):
        t, h = self.preview_climate
        if field == "temperature":
            t = min(50, max(0, number))
        elif field == "humidity":
            h = min(100, max(0, number))
        else:
            return
        self.preview_climate = (t, h)
        self.tick()

    @Slot(str)
    def previewInput(self, name):
        if name in ("left", "right"):
            signal = 8 if name == "left" else 16
            self.preview_extra_flags = ((self.preview_extra_flags & ~24)
                                        | (0 if self.preview_extra_flags & signal else signal))
        elif name in ("lowBeam", "door"):
            self.preview_extra_flags ^= 64 if name == "lowBeam" else 32
        elif name in ("driver", "passenger"):
            belts = list(self.preview_belts or (BUCKLED, PASSENGER_OCCUPIED, BUCKLED))
            i = 0 if name == "driver" else 2
            belts[i] = UNBUCKLED if belts[i] == BUCKLED else BUCKLED
            self.preview_belts = tuple(belts)
        elif name == "reset":
            self.preview_speed = 0
            self.manual_gear = "P"
            self.preview_extra_flags = 0
            self.preview_beams = self.preview_hazards = False
            self.preview_belts = (BUCKLED, PASSENGER_OCCUPIED, BUCKLED)
            self.preview_climate = (27, 64)
            self.temperature_alert.reset()
            self.humidity_alert.reset()
            self.feedback = ""
        else:
            return
        self.tick()

    @Slot()
    def previewHazardKey(self):
        self.preview_hazards = not self.preview_hazards
        self.tick()

    @Slot(int)
    def control(self, command):
        if command == 1:
            self.preview_hazards = not self.preview_hazards
        elif command == 3 and self.data["parked"] and not self.preview_ignition:
            self.preview_ignition = True
            self.welcome_started = time.monotonic()
        elif command == 2 and self.parkedNow():
            self.preview_beams = not self.preview_beams
        else:
            return
        before = self.state
        self.command_feedback(command, "Preview")
        self.can_tick(time.monotonic())
        self.publish(before)


def video_library(user_folder):
    movies = []
    seen = set()
    for folder in (Path(__file__).with_name("videos"), user_folder):
        try:
            files = sorted(folder.iterdir(), key=lambda path: path.name.casefold())
        except OSError:
            continue
        for path in files:
            if path.suffix.lower() not in {".mp4", ".m4v", ".webm", ".mkv", ".mov"} or not path.is_file():
                continue
            path = path.resolve()
            if path in seen:
                continue
            seen.add(path)
            poster = path.with_suffix(".jpg")
            movies.append({
                "title": path.stem.removeprefix("CE437_").replace("_", " "),
                "url": QUrl.fromLocalFile(str(path)).toString(),
                "poster": QUrl.fromLocalFile(str(poster)).toString() if poster.is_file() else "",
            })
    return movies


def main(preview_type=LaptopPreview, preview_ready=None):
    parser = argparse.ArgumentParser()
    parser.add_argument("--ui", choices=("1", "2"), default="2", help="Interface edition (default: 2)")
    parser.add_argument("--can", metavar="INTERFACE", default="can0", help="SocketCAN interface, default can0")
    parser.add_argument("--gps", metavar="PORT", default="", help="Read live NMEA positions at 9600 baud")
    parser.add_argument("--music", type=Path, default=Path.home() / "Music")
    parser.add_argument("--windowed", action="store_true")
    parser.add_argument("--preview", action="store_true", help="Show the HMI with local example inputs")
    parser.add_argument("--preview-theater", action="store_true", help="Open Theater in parked preview")
    parser.add_argument("--parked", action="store_true", help="Start the local preview in Park until a gear is selected")
    parser.add_argument("--standby", action="store_true", help="Start at power button until vehicle data or user input")
    parser.add_argument("--play-music", action="store_true", help="Open Music and play the first track")
    parser.add_argument("--video", type=Path, help="Video file to offer in Media")
    parser.add_argument("--smoke-test", action="store_true")
    parser.add_argument("--capture", type=Path, help="Save a PNG of the current view")
    args = parser.parse_args()
    if sys.platform == "linux":
        os.environ.setdefault("QT_MEDIA_BACKEND", "gstreamer")
        hardware_model = Path("/proc/device-tree/model")
        if hardware_model.is_file() and hardware_model.read_bytes().startswith(b"Raspberry Pi 5"):
            # Qt's light-probe filter ships shaders for OpenGL ES 3.
            surface = QSurfaceFormat.defaultFormat()
            surface.setRenderableType(QSurfaceFormat.RenderableType.OpenGLES)
            surface.setVersion(3, 1)
            QSurfaceFormat.setDefaultFormat(surface)
    try:
        from PySide6.QtWebEngineQuick import QtWebEngineQuick
        QtWebEngineQuick.initialize()
    except ImportError:
        pass  # The native vehicle map remains available without WebEngine.
    app = QGuiApplication([sys.argv[0]])
    # Let aboutToQuit release helper processes and capture devices
    # during developer restarts, logout and normal systemd stops.
    # Exiting Qt inside the nested QML compiler loop can strand its loader
    # waiting for the GUI. Let the component settle, then quit from app.exec.
    stop_requested = False
    running = False

    def request_stop(*_):
        nonlocal stop_requested
        stop_requested = True
        if running:
            app.exit(0)  # Administrative stop, independent of kiosk close locks.

    if threading.current_thread() is threading.main_thread():
        signal.signal(signal.SIGTERM, request_stop)
    app.setOrganizationName("CE437")
    app.setApplicationName("CE437 Infotainment")
    # Cold Chromium startup can otherwise block several incoming drive frames
    # during the needle sweep. Initialise its default context before opening CAN.
    # This neither creates a page nor fetches any media on the standby screen.
    pi_v2 = sys.platform == "linux" and args.ui == "2" and hardware_model.is_file()
    if pi_v2:
        # Qt builds its default TLS trust store on first use. Do that once
        # alongside WebEngine startup, before a route request can block input.
        # This only reads local configuration and leaves verification intact.
        from PySide6.QtCore import QThreadPool
        from PySide6.QtNetwork import QSslConfiguration
        QThreadPool.globalInstance().start(QSslConfiguration.defaultConfiguration)
        try:
            from PySide6.QtWebEngineQuick import QQuickWebEngineProfile
            QQuickWebEngineProfile.defaultProfile()
        except ImportError:
            pass
    dashboard_type = preview_type if args.preview else Dashboard
    dashboard = dashboard_type(args.can, args.music)
    use_pi_media = sys.platform == "linux" and (args.preview or args.ui == "2")
    if use_pi_media:
        dashboard.prepare_navigation_audio()
    if args.ui == "2":
        dashboard.return_overlay = "return_island.py"
    dashboard.original_library = dashboard.library.copy()
    if args.preview and args.standby:
        dashboard.preview_ignition = False
        dashboard.previewGear("P")
    elif args.preview and (args.video or args.parked):
        dashboard.previewGear("P")
    engine = QQmlApplicationEngine()
    from pi_controls import PiControls
    controls = PiControls(app)
    if use_pi_media and Path("/usr/bin/pw-dump").is_file() and Path("/usr/bin/pw-cli").is_file():
        # The helper restores stream gain on EOF, including an unexpected HMI exit.
        mix = QProcess(app)
        def update_guidance_mix():
            speaking = dashboard.guidanceSpeaking
            if mix.state() == QProcess.NotRunning:
                if not speaking:
                    return
                mix.start(sys.executable, [str(Path(__file__).with_name("guidance_mix.py"))])
            mix.write(b"+" if speaking else b"-")
        def close_guidance_mix():
            if mix.state() != QProcess.NotRunning:
                mix.closeWriteChannel()
                mix.waitForFinished(1600)
        dashboard.guidanceChanged.connect(update_guidance_mix)
        app.aboutToQuit.connect(close_guidance_mix)
    engine.rootContext().setContextProperty("piControls", controls)
    from radio_relay import RadioPlayer
    relay = RadioPlayer(app) if (args.preview or use_pi_media) and shutil.which("ffmpeg") else None
    engine.rootContext().setContextProperty('previewRadioRelay', relay)
    from ce437_phone_audio import PhoneAudio
    phone_audio = PhoneAudio(app) if use_pi_media else None
    engine.rootContext().setContextProperty("previewPhoneAudio", phone_audio)

    engine.rootContext().setContextProperty("bootStandby", args.standby and not args.preview)
    engine.rootContext().setContextProperty("dashboard", dashboard)
    engine.rootContext().setContextProperty("windowed", args.windowed)
    engine.rootContext().setContextProperty("localPreview", args.preview)
    weather = None
    if args.preview and args.ui == "2":
        from arrival_weather import ArrivalWeather
        weather = ArrivalWeather(app)
    engine.rootContext().setContextProperty("arrivalWeather", weather)
    engine.rootContext().setContextProperty("initialVideo", QUrl.fromLocalFile(str(args.video.resolve())) if args.video else QUrl())
    movie_folder = args.video.resolve().parent if args.video else Path.home() / "Videos"
    engine.rootContext().setContextProperty("movieLibrary", video_library(movie_folder))
    gps_inputs = None
    if pi_v2 and not args.preview and not args.gps:
        from gps_inputs import GPS
        gps_inputs = GPS(app)
        app.aboutToQuit.connect(gps_inputs.stop)
    engine.rootContext().setContextProperty("gpsInputs", gps_inputs)
    engine.rootContext().setContextProperty("gpsPort", args.gps)
    cache_folder = QStandardPaths.writableLocation(QStandardPaths.StandardLocation.CacheLocation)
    engine.rootContext().setContextProperty("routeTileCache", str(Path(cache_folder) / "osm"))
    engine.rootContext().setContextProperty("mapTileHost", os.getenv("CE437_MAP_TILE_HOST", "https://tile.openstreetmap.org/"))
    engine.rootContext().setContextProperty("mapRoutingHost", os.getenv("CE437_MAP_ROUTING_HOST",
                                                                       "https://routing.openstreetmap.de/routed-car/route/v1/driving/"))
    engine.rootContext().setContextProperty("googleMapsKey", os.getenv("CE437_GOOGLE_MAPS_KEY", ""))
    entry = "MainV2.qml" if args.ui == "2" else "Main.qml"
    # CLI snapshot tests expect the complete model on their first timed grab.
    incremental = pi_v2 and not args.capture
    engine.rootContext().setContextProperty("incrementalStartup", incremental)
    source = QUrl.fromLocalFile(str(Path(__file__).with_name(entry).resolve()))
    if incremental:
        # Let the existing CAN notifier drain packets during QML compilation.
        # Keep the compiled unit alive until engine.load creates the root.
        from PySide6.QtCore import QEventLoop
        from PySide6.QtQml import QQmlComponent
        component = QQmlComponent(engine, source, QQmlComponent.Asynchronous)
        if component.isLoading():
            loop = QEventLoop()
            component.statusChanged.connect(loop.quit)
            if component.isLoading():
                loop.exec()
            component.statusChanged.disconnect(loop.quit)
            if component.isLoading():  # The application was stopped during startup.
                return 1
    engine.load(source)
    if not engine.rootObjects():
        return 1
    # Release the engine while Qt still drains DeferredDelete events. Never
    # complete or create QML objects from an aboutToQuit handler.
    app.aboutToQuit.connect(engine.deleteLater)

    if args.preview and preview_ready:
        preview_ready(dashboard, engine.rootObjects()[0], app)
    if args.preview and args.preview_theater and args.parked and not args.standby:
        window = engine.rootObjects()[0]
        window.setProperty("page", 3)
        window.setProperty("mediaTab", 2)
    if args.preview and args.video and not args.standby:
        engine.rootObjects()[0].setProperty("page", 3)
        engine.rootObjects()[0].setProperty("mediaTab", 2)
    if args.play_music:
        engine.rootObjects()[0].setProperty("page", 3)
        dashboard.select(0)
    if args.capture:
        def capture():
            window = engine.rootObjects()[0]
            saved = isinstance(window, QQuickWindow) and window.grabWindow().save(str(args.capture))
            # Return from the synchronous grab before tearing down Wayland.
            QTimer.singleShot(0, lambda: app.exit(0 if saved else 2))
        QTimer.singleShot(1300, capture)
    elif args.smoke_test:
        QTimer.singleShot(1800, app.quit)
    running = True
    if stop_requested:
        QTimer.singleShot(0, request_stop)
    return app.exec()


if __name__ == "__main__":
    sys.exit(main())
