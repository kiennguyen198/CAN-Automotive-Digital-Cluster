import argparse
from dataclasses import dataclass
import json
import math
import os
from pathlib import Path
import shutil
import socket
import struct
import sys
import time

from PySide6.QtCore import QObject, QProcess, Property, QSettings, QStandardPaths, QThread, QTimer, QUrl, Signal, Slot
from PySide6.QtGui import QGuiApplication, QSurfaceFormat
from PySide6.QtMultimedia import QAudioOutput, QMediaPlayer, QSoundEffect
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


class VehicleAudio(QObject):
    """Own the short sound effects and their audio devices outside the UI thread."""

    @Slot()
    def prepare(self):
        self.effects = {}
        for name, volume in (("indicator-break", 0.48), ("indicator-make", 0.59),
                             ("door-chime", 0.69), ("locator-horn", 0.66)):
            effect = QSoundEffect(self)
            path = Path(__file__).with_name("sounds") / f"{name}.wav"
            effect.setVolume(volume)
            effect.setSource(QUrl.fromLocalFile(str(path)))
            self.effects[name] = effect

    @Slot(str)
    def play(self, name):
        self.effects[name].play()


class Dashboard(QObject):
    changed = Signal()
    mediaChanged = Signal()
    guidanceChanged = Signal()
    volumeChanged = Signal()
    soundRequested = Signal(str)

    def __init__(self, interface, music):
        super().__init__()
        self.interface = interface
        self.bus = None
        self.last_drive = self.last_climate = self.last_belts = float("-inf")
        self.retry_at = 0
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
        self.voice = QProcess(self)
        self.voice.stateChanged.connect(self._voice_changed)
        self.speech_program = shutil.which("espeak-ng")
        self.sound_thread = QThread(self)
        self.sounds = VehicleAudio()
        self.sounds.moveToThread(self.sound_thread)
        self.sound_thread.started.connect(self.sounds.prepare)
        self.sound_thread.finished.connect(self.sounds.deleteLater)
        self.soundRequested.connect(self.sounds.play)
        QGuiApplication.instance().aboutToQuit.connect(self.stopSounds)
        QTimer.singleShot(0, self.sound_thread.start)
        self.player = QMediaPlayer(self)
        self.player.setAudioOutput(self.audio)
        self.player.positionChanged.connect(lambda _: self.mediaChanged.emit())
        self.player.durationChanged.connect(lambda _: self.mediaChanged.emit())
        self.player.playbackStateChanged.connect(lambda _: self.mediaChanged.emit())
        self.player.errorOccurred.connect(self.on_media_error)
        self.player.mediaStatusChanged.connect(self.on_media_status)
        self.timer = QTimer(self)
        self.timer.timeout.connect(self.tick)
        self.timer.start(100)
        self.tick()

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
        return dict(self.data, status=self.status, feedback=self.feedback,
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

    def publish(self, before):
        if self.state != before:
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
    def stopSounds(self):
        self.sound_thread.quit()
        self.sound_thread.wait()

    @Slot()
    def locatorSound(self):
        self.soundRequested.emit("locator-horn")

    @Slot()
    def doorWarningSound(self):
        self.soundRequested.emit("door-chime")

    @Property("QStringList", constant=True)
    def tracks(self):
        return [track["title"] for track in self.library]

    @Property("QVariantList", constant=True)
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
        self.changed.emit()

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
        return self.voice.state() == QProcess.ProcessState.Running

    def _apply_media_volume(self):
        self.audio.setVolume(self.media_volume * (0.25 if self.guidanceSpeaking else 1.0))

    def _voice_changed(self, state):
        self._apply_media_volume()
        self.guidanceChanged.emit()

    @Slot()
    def stopGuidance(self):
        if self.voice.state() != QProcess.ProcessState.NotRunning:
            self.voice.kill()

    @Slot(str)
    def speakGuidance(self, phrase):
        if self.speech_program and self.voice.state() == QProcess.ProcessState.NotRunning:
            self.voice.start(self.speech_program, ["-v", "en", "-s", "155", "--", phrase])

    def receive(self, frame, now):
        if len(frame) != FRAME.size:
            return
        identifier, size, payload = FRAME.unpack(frame)
        if identifier == DRIVE and size in (4, 5):
            speed, gear, flags = struct.unpack_from("<HBB", payload)
            if gear < 4 and speed <= 3000:
                self.last_drive = now
                welcome_supported = size == 5 and payload[4] <= 5
                phase = payload[4] if welcome_supported else 0
                parked = speed == 0 and gear == 0
                last = self.data["speed"]
                stable_speed = last if speed and last > 0 and abs(speed - 10 * last) < 7 else round(speed / 10)
                self.data.update(speed=stable_speed, gear="PRND"[gear], parked=parked,
                                 welcomePhase=phase if parked else 0, welcomeSupported=welcome_supported)
                self.moving = speed >= (5 if self.moving else 10)
                for bit, name in enumerate(("ignition", "hazards", "beam", "left", "right", "door", "lowBeam")):
                    self.data[name] = bool(flags & (1 << bit))
                pending = self.pending
                if pending and now < pending.deadline:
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
            if (sequence, command) == (pending.sequence, pending.command) and now < pending.deadline:
                if result:
                    self.command_feedback(command, "Rejected by ECU")
                    self.pending = None
                else:
                    pending.acknowledged = True
                    self.command_feedback(command, "Waiting for ECU state")
                    self.finish_command_if_confirmed()

    def can_tick(self, now):
        if self.bus is None and now >= self.retry_at:
            candidate = None
            try:
                candidate = socket.socket(socket.AF_CAN, socket.SOCK_RAW, socket.CAN_RAW)
                candidate.setsockopt(socket.SOL_CAN_RAW, socket.CAN_RAW_FILTER, CAN_FILTERS)
                candidate.setblocking(False)
                candidate.bind((self.interface,))
                self.bus = candidate
            except (OSError, AttributeError):
                if candidate:
                    candidate.close()
                self.retry_at = now + 2
        if self.bus:
            try:
                for _ in range(64):
                    self.receive(self.bus.recv(FRAME.size), now)
            except BlockingIOError:
                pass
            except OSError:
                self.bus.close()
                self.bus = None
                self.last_drive = self.last_climate = self.last_belts = float("-inf")
                self.retry_at = now + 2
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
            self.moving = False
            self.data.update({name: EMPTY[name] for name in EMPTY if name not in ("temperature", "humidity")})
        if now - self.last_climate >= 6:
            self.data.update(temperature=-1, humidity=-1)
            self.temperature_alert.reset()
            self.humidity_alert.reset()
        if now - self.last_belts >= 1:
            self.belts = (UNKNOWN, UNKNOWN, UNKNOWN)

    def tick(self):
        now = time.monotonic()
        before = self.state
        self.can_tick(now)
        if self.pending and now >= self.pending.deadline:
            pending = self.pending
            self.pending = None
            message = "ECU state not confirmed" if pending.acknowledged else "No response from ECU"
            self.command_feedback(pending.command, message)
        self.publish(before)

    @Slot(int)
    def control(self, command):
        if command not in VEHICLE_COMMANDS or self.pending:
            return
        before = self.state
        name, _ = VEHICLE_COMMANDS[command]
        if command == 3 and (self.data["ignition"] or not self.data["parked"] or not self.data["welcomeSupported"]):
            return
        value = True if command == 3 else not self.data[name]
        if not self.bus or time.monotonic() - self.last_drive >= 1:
            self.command_feedback(command, "Fresh CAN data required")
        else:
            self.sequence = (self.sequence + 1) % 256
            try:
                self.bus.send(FRAME.pack(COMMAND, 3, bytes((self.sequence, command, value))))
                self.pending = PendingCommand(self.sequence, command, value, time.monotonic() + 1)
                self.command_feedback(command, "Command sent")
            except OSError:
                self.command_feedback(command, "Could not send CAN command")
        self.publish(before)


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
        drive = struct.pack("<HBB", speed, "PRND".index(self.manual_gear) if self.manual_gear else (0 if parked else 3), flags)
        welcome = 0
        if self.welcome_started is not None:
            elapsed = now - self.welcome_started
            welcome = next((stage for end, stage in ((.96, 5), (1.20, 1), (1.38, 2), (1.62, 3), (1.96, 4)) if elapsed < end), 0)
        drive += bytes([welcome])
        self.receive(FRAME.pack(DRIVE, len(drive), drive), now)
        self.receive(FRAME.pack(CLIMATE, 2, bytes((27, 64))), now)
        self.status = "Local preview"

    @Slot(str)
    def previewGear(self, gear):
        if gear in ("P", "R", "N", "D"):
            self.manual_gear = gear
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
        elif command == 2:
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


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--ui", choices=("1", "2"), default="1", help="Interface edition (default: 1)")
    parser.add_argument("--can", metavar="INTERFACE", default="can0", help="SocketCAN interface, default can0")
    parser.add_argument("--gps", metavar="PORT", default="", help="Read live NMEA positions at 9600 baud")
    parser.add_argument("--music", type=Path, default=Path.home() / "Music")
    parser.add_argument("--windowed", action="store_true")
    parser.add_argument("--preview", action="store_true", help="Show the HMI with local example inputs")
    parser.add_argument("--parked", action="store_true", help="Start the local preview in Park until a gear is selected")
    parser.add_argument("--standby", action="store_true", help="Start local preview parked with ignition off")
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
    app.setOrganizationName("CE437")
    app.setApplicationName("CE437 Infotainment")
    dashboard_type = LaptopPreview if args.preview else Dashboard
    dashboard = dashboard_type(args.can, args.music)
    if args.preview and args.standby:
        dashboard.preview_ignition = False
        dashboard.previewGear("P")
    elif args.preview and (args.video or args.parked):
        dashboard.previewGear("P")
    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("dashboard", dashboard)
    engine.rootContext().setContextProperty("windowed", args.windowed)
    engine.rootContext().setContextProperty("localPreview", args.preview)
    engine.rootContext().setContextProperty("initialVideo", QUrl.fromLocalFile(str(args.video.resolve())) if args.video else QUrl())
    movie_folder = args.video.resolve().parent if args.video else Path.home() / "Videos"
    engine.rootContext().setContextProperty("movieLibrary", video_library(movie_folder))
    engine.rootContext().setContextProperty("gpsPort", args.gps)
    cache_folder = QStandardPaths.writableLocation(QStandardPaths.StandardLocation.CacheLocation)
    engine.rootContext().setContextProperty("routeTileCache", str(Path(cache_folder) / "osm"))
    engine.rootContext().setContextProperty("mapTileHost", os.getenv("CE437_MAP_TILE_HOST", "https://tile.openstreetmap.org/"))
    engine.rootContext().setContextProperty("mapRoutingHost", os.getenv("CE437_MAP_ROUTING_HOST",
                                                                       "https://routing.openstreetmap.de/routed-car/route/v1/driving/"))
    engine.rootContext().setContextProperty("googleMapsKey", os.getenv("CE437_GOOGLE_MAPS_KEY", ""))
    entry = "MainV2.qml" if args.ui == "2" else "Main.qml"
    engine.load(QUrl.fromLocalFile(str(Path(__file__).with_name(entry).resolve())))
    if not engine.rootObjects():
        return 1
    if args.preview and args.video and not args.standby:
        engine.rootObjects()[0].setProperty("page", 3)
        engine.rootObjects()[0].setProperty("mediaTab", 2)
    if args.play_music:
        engine.rootObjects()[0].setProperty("page", 3)
        dashboard.select(0)
    if args.capture:
        def capture():
            window = engine.rootObjects()[0]
            app.exit(0 if isinstance(window, QQuickWindow) and
                     window.grabWindow().save(str(args.capture)) else 2)
        QTimer.singleShot(1300, capture)
    elif args.smoke_test:
        QTimer.singleShot(1800, app.quit)
    result = app.exec()
    del engine
    return result


if __name__ == "__main__":
    sys.exit(main())
