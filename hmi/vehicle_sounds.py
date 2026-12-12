"""Short vehicle sounds. On the Pi audio callbacks must never block CAN dispatch."""
import os
from pathlib import Path
import sys

from PySide6.QtCore import QCoreApplication, QObject, QProcess, QSocketNotifier, QUrl, Slot
from PySide6.QtMultimedia import QMediaDevices, QSoundEffect


SOUNDS = {"indicator-break": 0.48, "indicator-make": 0.59, "door-chime": 0.69, "locator-horn": 0.66}
NAMES = tuple(SOUNDS)


class Effects(QObject):
    def __init__(self, parent):
        super().__init__(parent)
        self.effects = {}
        for name, volume in SOUNDS.items():
            sound = QSoundEffect(self)
            sound.setVolume(volume)
            sound.setSource(QUrl.fromLocalFile(str(Path(__file__).with_name("sounds") / (name + ".wav"))))
            self.effects[name] = sound
        self.devices = QMediaDevices(self)
        self.devices.audioOutputsChanged.connect(self.refresh)

    @Slot()
    def refresh(self):
        # Follow the system when HDMI is replaced by the Bluetooth sink.
        output = self.devices.defaultAudioOutput()
        if not output.isNull():
            for sound in self.effects.values():
                if sound.audioDevice().id() != output.id():
                    sound.setAudioDevice(output)

    def play(self, name):
        if name in self.effects:
            self.effects[name].play()


class VehicleAudio(QObject):
    """One warm Qt helper per Linux HMI. Only one byte per sound crosses the pipe."""
    def __init__(self, parent):
        super().__init__(parent)
        self.helper = None
        if sys.platform != "linux":
            self.local = Effects(self)
            return
        self.helper = QProcess(self)
        self.helper.setProcessChannelMode(QProcess.ForwardedChannels)
        self.helper.setProgram(sys.executable)
        self.helper.setArguments([str(Path(__file__).resolve())])
        self.helper.start()
        QCoreApplication.instance().aboutToQuit.connect(self.close)

    @Slot(str)
    def play(self, name):
        if name not in SOUNDS:
            return
        if self.helper is None:
            self.local.play(name)
            return
        if self.helper.state() == QProcess.NotRunning:
            self.helper.start()
        if self.helper.bytesToWrite() < 4:
            self.helper.write(bytes((NAMES.index(name),)))

    @Slot()
    def close(self):
        self.helper.closeWriteChannel()
        if self.helper.state() != QProcess.NotRunning and not self.helper.waitForFinished(600):
            self.helper.kill()
            self.helper.waitForFinished(400)


def serve():
    # The process uses its own main thread for all QSoundEffect operations.
    # EOF also stops it if a crash or forced shutdown kills the parent.
    app = QCoreApplication(sys.argv)
    effects = Effects(app)
    pipe = QSocketNotifier(0, QSocketNotifier.Read, app)

    def requests():
        packet = os.read(0, 256)
        if not packet:
            pipe.setEnabled(False)
            app.quit()
            return
        for index in packet:
            if index < len(NAMES):
                effects.play(NAMES[index])

    pipe.activated.connect(requests)
    return app.exec()


if __name__ == "__main__":
    sys.exit(serve())
