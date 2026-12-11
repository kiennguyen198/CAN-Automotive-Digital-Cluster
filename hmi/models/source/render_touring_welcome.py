"""Bake the V2 startup sequence using the same vehicle and lights as the dashboard."""
from pathlib import Path

from PySide6.QtCore import QTimer, Qt, QUrl, QObject
from PySide6.QtGui import QGuiApplication, QImage, QPainter
from PySide6.QtQml import QQmlApplicationEngine

here = Path(__file__).resolve().parents[2] / "edition2"
repo = here.parent
app = QGuiApplication([])
engine = QQmlApplicationEngine()
engine.loadData(b"""
import QtQuick
import QtQuick.Window

Window {
    width: 960
    height: 576
    visible: true
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: "#121e2e" }
            GradientStop { position: 1; color: "#080d16" }
        }
    }
    VehicleScene {
        objectName: "model"
        anchors.centerIn: parent
        width: parent.width * 0.89
        height: parent.height * 0.76
        lowProfile: true
        showRearPlate: true
        turnSide: 0
        orbitDistance: 484
        signalAvailable: true
        doorOpen: false
        driverBeltWarning: false
        passengerBeltWarning: false
        leftLamp: false
        rightLamp: false
        highBeam: false
        lowBeam: false
        driveSpeed: 0
        reverse: false
        reverseAssist: false
        allowOrbit: false
        orbitYaw: 39
        orbitPitch: 18
        warningInk: "#ff8b91"
        accentInk: "#7cdcf4"
        night: true
    }
}
""", QUrl.fromLocalFile(str(repo / "WelcomeRenderer.qml")))
assert engine.rootObjects()
window = engine.rootObjects()[0]
model = window.findChild(QObject, "model")

FRAME_COUNT = 48
FRAME_WIDTH, FRAME_HEIGHT = 810, 408
COLUMNS = 5
atlas = QImage(FRAME_WIDTH * COLUMNS, FRAME_HEIGHT * ((FRAME_COUNT + COLUMNS - 1) // COLUMNS), QImage.Format_RGB32)

atlas.fill(Qt.black)

def capture():
    assert model.property("ready"), "Vehicle model did not load"
    frame = window.grabWindow().scaled(960, 576, Qt.KeepAspectRatio, Qt.SmoothTransformation)
    assert frame.width() == 960 and frame.height() == 576
    assert sum(frame.pixelColor(x, y).value() > 120 for x in range(140, 660, 6) for y in range(110, 350, 6)) > 90
    frame.setDevicePixelRatio(1)
    return frame

def flash():
    try:
        assert capture().save(str(here / "TouringWelcomeFlash.png"))
        app.exit(0)
    except Exception:
        import traceback
        traceback.print_exc()
        app.exit(3)

def pose(index):
    position = index / (FRAME_COUNT - 1)

    model.setProperty("yaw", 60 - 21 * (position * position * (3 - 2 * position)))
    QTimer.singleShot(45, lambda: render(index))

def render(index):
    try:
        frame = capture()
        painter = QPainter(atlas)
        painter.drawImage(
            index % COLUMNS * FRAME_WIDTH, index // COLUMNS * FRAME_HEIGHT,
            frame.copy(110, 108, FRAME_WIDTH, FRAME_HEIGHT),
        )
        painter.end()
        if index + 1 < FRAME_COUNT:
            pose(index + 1)
        else:
            assert atlas.save(str(here / "TouringWelcomeTurn.png"))
            assert frame.save(str(here / "TouringWelcome.png"))
            model.setProperty("leftLamp", True)
            model.setProperty("rightLamp", True)
            QTimer.singleShot(250, flash)
    except Exception:
        import traceback
        traceback.print_exc()
        app.exit(2)

QTimer.singleShot(1750, lambda: pose(0))
raise SystemExit(app.exec())




