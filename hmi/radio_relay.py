"""VOV player. Report playback after FFmpeg writes decoded audio to Pulse."""
from array import array
import math
import time
from urllib.parse import urlsplit
from PySide6.QtCore import QObject, Property, QProcess, QTimer, Signal, Slot

class RadioPlayer(QObject):
    changed = Signal()
    spectrumChanged = Signal()

    def __init__(self, app):
        super().__init__(app)
        self.history = [0.] * 13
        self.last_frame = 0.
        self.bands = [0.0] * 6
        self.proc = None
        self.active = False
        self.error = ""
        self.deadline = QTimer(self, singleShot=True, interval=15000)
        self.deadline.timeout.connect(self._stalled)
        app.aboutToQuit.connect(self.shutdown)

    @Property('QVariantList', notify=spectrumChanged)
    def spectrum(self):
        return self.bands

    @Property("QVariantList", notify=spectrumChanged)
    def waveform(self):
        return self.history

    @Property(bool, notify=changed)
    def playing(self):
        return self.active

    @Property(str, notify=changed)
    def errorString(self):
        return self.error

    @Property(bool, notify=changed)
    def loading(self):
        return self.proc is not None and not self.active

    def _stalled(self):
        if self.proc is not None:
            self.proc.kill()

    @Slot()
    def stop(self):
        self.deadline.stop()
        proc, self.proc = self.proc, None
        if proc is None and not self.active and not self.error:
            return
        if proc and proc.state() != QProcess.NotRunning:
            proc.kill()
        self.active = False
        self.bands = [0.] * 6
        self.history = [0.] * 13
        self.spectrumChanged.emit()
        self.error = ""
        self.changed.emit()

    def shutdown(self):
        self.stop()
        for proc in self.findChildren(QProcess):
            if proc.state() != QProcess.NotRunning:
                proc.waitForFinished(500)

    @Slot(str)
    def play(self, url):
        self.stop()
        parts = urlsplit(url)
        if parts.scheme != "https" or parts.hostname not in {"str.vov.gov.vn","audio-lss.vov.vn"}:
            return
        proc = self.proc = QProcess(self)
        def progress():
            data = bytes(proc.readAllStandardOutput())
            if self.proc is not proc or len(data) < 128:
                return
            samples = array("h", data[-1024:][:len(data[-1024:])//2*2])
            now = time.monotonic()
            if now - self.last_frame < 0.045:
                return
            self.last_frame = now
            self.deadline.start()
            rms = math.sqrt(sum(v*v for v in samples)/len(samples))/32768
            db = 20*math.log10(max(rms, 1e-6))
            level = max(0., min(1., (db + 46.)/34.))
            self.history = self.history[1:] + [level**1.4]
            levels = []
            for _ in range(6):
                pairs = list(zip(samples[::2], samples[1::2]))
                rms = math.sqrt(sum((a-b)**2 for a,b in pairs)/len(pairs)) / 65536
                levels.append(max(0., min(1., (20*math.log10(max(rms,1e-6))+64)/56)))
                samples = [(a+b)*0.5 for a,b in pairs]
            self.bands = levels[::-1]
            self.spectrumChanged.emit()
            if not self.active:
                self.active = True
                self.changed.emit()
        def finished(*args):
            if self.proc is proc:
                self.deadline.stop()
                self.proc = None
                self.active = False
                self.error = "Stream unavailable"
                self.changed.emit()
            proc.deleteLater()
        def on_error(error):
            if error == QProcess.FailedToStart:
                finished()
        proc.errorOccurred.connect(on_error)
        proc.readyReadStandardOutput.connect(progress)
        proc.finished.connect(finished)
        self.deadline.start()
        proc.start("ffmpeg", ["-nostdin","-loglevel","error","-rw_timeout","8000000","-i",url,"-vn","-f","pulse","-stream_name","CE437 Radio","default","-vn","-ac","1","-ar","8000","-f","s16le","pipe:1"])
        self.changed.emit()
