import QtQuick
import QtQuick.Controls.Basic as Basic
import QtQuick.Layouts

// The input controls exist only in LaptopPreview. SocketCAN never sees a
// simulated switch or gear. In the car we show actual frame age and ECU state.
Item {
    id: panel
    required property var host
    readonly property var state: host.telemetry
    readonly property bool ready: host.signalAvailable
    readonly property color activeTint: host.night ? "#86c2ff" : "#0059b0"
    readonly property color normal: host.night ? "#252f3b" : "#e8edf2"
    property var health: ({})
    Timer {
        interval: 250; repeat: true; triggeredOnStart: true
        running: panel.visible && !localPreview
        onTriggered: panel.health = dashboard.signalHealth()
    }
    component Copy: Text {
        color: panel.host.ink; font.pixelSize: 15
        verticalAlignment: Text.AlignVCenter
    }
    component Title: Copy { font.pixelSize: 20; font.weight: Font.DemiBold }
    component Rule: Rectangle {
        Layout.fillWidth: true; Layout.preferredHeight: 1; color: panel.host.line
    }
    component Card: Rectangle {
        Layout.fillWidth: true; Layout.preferredWidth: 1; Layout.fillHeight: true
        Layout.topMargin: 3; Layout.bottomMargin: 3
        radius: 19; border.color: panel.host.line
        gradient: Gradient {
            GradientStop { position: 0; color: panel.host.night ? "#1b2430" : "#ffffff" }
            GradientStop { position: 1; color: panel.host.panel }
        }
    }
    component SignalButton: Basic.Button {
        id: button
        property bool selected: false
        property bool small: false
        implicitWidth: 92; implicitHeight: 47
        opacity: enabled || selected ? 1 : .48
        background: Rectangle {
            color: button.selected ? Qt.alpha(panel.activeTint,.16)
                                  : button.down ? Qt.alpha(panel.host.ink,.16) : panel.normal
            border.color: button.visualFocus || button.selected ? panel.activeTint : "transparent"
            radius: button.small ? height / 2 : 13
        }
        contentItem: Copy {
            text: button.text; color: button.selected ? panel.activeTint : panel.host.ink
            horizontalAlignment: Text.AlignHCenter
            font.pixelSize: button.small ? 14 : 15
            font.weight: button.selected ? Font.DemiBold : Font.Medium
            elide: Text.ElideRight
        }
    }
    component Sensor: ColumnLayout {
        id: control
        required property string label
        required property string key
        required property string unit
        required property real maximum
        property bool warn: false
        readonly property bool available: panel.state[key] >= 0
        readonly property bool movable: key !== "speed" || panel.state.gear === "D"
        Layout.fillWidth: true
        Layout.fillHeight: true; spacing: 0
        RowLayout {
            Layout.fillWidth: true; spacing: 8
            HmiIcon {
                kind: control.key === "speed" ? "gauge" : control.key
                Layout.preferredWidth: 22; Layout.preferredHeight: 22; tint: panel.host.muted
            }
            Copy { text: control.label; Layout.fillWidth: true; color: panel.host.muted }
            Copy {
                text: control.available ? panel.state[control.key] + control.unit : "—"
                font.pixelSize: 19; font.weight: Font.DemiBold
                color: control.warn ? panel.host.amber : panel.host.ink
            }
        }
        Basic.Slider {
            id: scale
            objectName: "test_" + control.key
            Layout.fillWidth: true; Layout.preferredHeight: 40
            from: 0; to: control.maximum; stepSize: 1; leftPadding: 0; rightPadding: 0
            enabled: control.movable
            opacity: enabled ? 1 : .3
            value: Math.max(0,panel.state[control.key])
            onMoved: {
                if (control.key === "speed") dashboard.previewSpeed(Math.round(value))
                else dashboard.previewSensor(control.key, Math.round(value))
            }
            background: Rectangle {
                x: scale.leftPadding; y: (scale.height - height) / 2
                width: scale.availableWidth; height: 5; radius: 3; color: panel.host.line
                Rectangle {
                    height: parent.height; width: parent.width * scale.visualPosition; radius: parent.radius
                    color: control.warn ? panel.host.amber : panel.activeTint
                }
            }
            handle: Rectangle {
                width: 19; height: 19; radius: 10; color: scale.pressed ? panel.activeTint : panel.host.ink
                x: scale.leftPadding + scale.visualPosition * (scale.availableWidth - width)
                y: (scale.height - height) / 2
            }
        }
    }
    component Channel: RowLayout {
        id: channel
        required property string label
        required property string key
        required property string frame
        required property int limit
        readonly property int age: panel.health[key] ?? -1
        readonly property bool fresh: age >= 0 && age < limit
        Layout.fillWidth: true; Layout.fillHeight: true; spacing: 10
        Rectangle {
            Layout.preferredWidth: 9; Layout.preferredHeight: 9; radius: 5
            color: channel.fresh ? panel.host.green : channel.age < 0 ? panel.host.muted : panel.host.amber
        }
        Column {
            Layout.fillWidth: true; spacing: 3
            Copy { text: channel.label; font.weight: Font.DemiBold }
            Copy { text: channel.frame; color: panel.host.muted; font.pixelSize: 13 }
        }
        Copy {
            text: channel.age < 0 ? "Waiting" : !channel.fresh ? "Expired"
                : channel.age < 1000 ? channel.age + " ms" : (channel.age/1000).toFixed(1) + " s"
            color: channel.fresh ? panel.host.ink : channel.age < 0 ? panel.host.muted : panel.host.amber
            font.features: ({"tnum":1})
        }
    }
    component Lamp: SignalButton {
        objectName: "diagnosticBeam"
        enabled: panel.host.videoAllowed && !panel.state.pending
        selected: panel.ready && panel.state.beam
        text: "High beams"
        onClicked: dashboard.control(2)
    }
    RowLayout {
        anchors.fill: parent; spacing: 14
        Card {
            ColumnLayout {
                anchors.fill: parent; anchors.margins: 17; spacing: 7
                RowLayout {
                    Layout.fillWidth: true; Layout.preferredHeight: 33
                    Title { text: localPreview ? "Vehicle inputs" : "CAN signals"; Layout.fillWidth: true }
                    Copy {
                        color: panel.host.muted; font.pixelSize: 14
                        text: localPreview ? (panel.state.gear === "D" ? "Drive" : "Select D for speed") : panel.health.interface || "—"
                    }
                }
                Loader {
                    Layout.fillHeight: true; Layout.fillWidth: true
                    sourceComponent: localPreview ? previewInputs : liveChannels
                }
            }
        }
        Card {
            ColumnLayout {
                anchors.fill: parent; anchors.margins: 17; spacing: 10
                RowLayout {
                    Layout.fillWidth: true
                    Title { text: localPreview ? "Test signals" : "Vehicle status"; Layout.fillWidth: true }
                    SignalButton {
                        text: "‹  Settings"; objectName: "diagnosticBack"
                        small: true; implicitWidth: 106; implicitHeight: 40
                        onClicked: panel.host.page = 4
                    }
                }
                Loader {
                    Layout.fillHeight: true; Layout.fillWidth: true
                    sourceComponent: localPreview ? testSwitches : vehicleStatus
                }
            }
        }
    }
    Component {
        id: previewInputs
        ColumnLayout {
            spacing: 4
            RowLayout {
                spacing: 7; Layout.fillWidth: true
                Repeater {
                    model: ["P","R","N","D"]
                    SignalButton {
                        required property string modelData
                        Layout.fillWidth: true; Layout.preferredWidth: 1
                        objectName: "testGear" + modelData; text: modelData
                        selected: panel.state.gear === modelData
                        onClicked: dashboard.previewGear(modelData)
                    }
                }
            }
            Sensor { label: "Speed"; key: "speed"; unit: " km/h"; maximum: 300 }
            Rule {}
            Sensor { label: "Temperature"; key: "temperature"; unit: " °C"; maximum: 50; warn: !!panel.state.temperatureAlert }
            Sensor { label: "Humidity"; key: "humidity"; unit: " %"; maximum: 100; warn: !!panel.state.humidityAlert }
        }
    }
    Component {
        id: testSwitches
        GridLayout {
            columns: 2; rowSpacing: 9; columnSpacing: 9
            Repeater {
                model: [
                    ["Left signal","left","left"], ["Right signal","right","right"],
                    ["Driver belt off","driver","driverBeltWarning"],
                    ["Passenger belt off","passenger","passengerBeltWarning"],
                    ["Door open","door","door"], ["Low beams","lowBeam","lowBeam"]
                ]
                SignalButton {
                    required property var modelData
                    Layout.fillWidth: true; Layout.preferredWidth: 1; Layout.fillHeight: true
                    text: modelData[0]; objectName: "test_" + modelData[1]
                    selected: panel.state[modelData[2]]
                    onClicked: dashboard.previewInput(modelData[1])
                }
            }
            Lamp { Layout.fillWidth: true; Layout.preferredWidth: 1; Layout.fillHeight: true }
            SignalButton {
                Layout.fillWidth: true; Layout.preferredWidth: 1; Layout.fillHeight: true
                text: "Reset inputs"; objectName: "test_reset"; onClicked: dashboard.previewInput("reset")
            }
        }
    }
    Component {
        id: liveChannels
        ColumnLayout {
            spacing: 5
            Copy {
                text: panel.state.status
                color: panel.ready ? panel.host.green : panel.host.amber
                font.pixelSize: 15; objectName: "canChannelStatus"
            }
            Rule {}
            Channel { label: "Drive & lights"; key: "drive"; frame: "0x180"; limit: 1000 }
            Rule {}
            Channel { label: "Temperature & humidity"; key: "climate"; frame: "0x181"; limit: 6000 }
            Rule {}
            Channel { label: "Front seat belts"; key: "belts"; frame: "0x182"; limit: 1000 }
        }
    }
    Component {
        id: vehicleStatus
        ColumnLayout {
            spacing: 8
            RowLayout {
                Layout.fillWidth: true; Layout.fillHeight: true
                Copy { Layout.fillWidth: true; text: "Gear"; color: panel.host.muted }
                Title { text: panel.ready ? panel.state.gear : "—" }
                Item { Layout.preferredWidth: 23 }
                Copy { text: "Speed"; color: panel.host.muted }
                Title { text: panel.ready ? panel.state.speed + " km/h" : "—" }
            }
            Rule {}
            RowLayout {
                Layout.fillWidth: true; Layout.fillHeight: true
                Copy { Layout.fillWidth: true; text: "Ignition"; color: panel.host.muted }
                Copy { text: !panel.ready ? "—" : panel.state.ignition ? "On" : "Off" }
                Item { Layout.preferredWidth: 23 }
                Copy { text: "Door"; color: panel.host.muted }
                Copy { text: !panel.ready ? "—" : panel.state.door ? "Open" : "Closed" }
            }
            Rule {}
            Copy {
                Layout.fillWidth: true; wrapMode: Text.WordWrap; font.pixelSize: 14
                text: panel.state.feedback || "No command sent"
                color: panel.state.pending ? panel.host.amber : panel.host.ink
            }
            Lamp { Layout.fillWidth: true; implicitHeight: 52 }
            Copy {
                Layout.fillWidth: true; font.pixelSize: 13; color: panel.host.muted
                text: !panel.ready ? "Waiting for drive data" : !panel.host.videoAllowed
                    ? "Shift to Park to test lights" : panel.state.beam ? "High beams on" : "High beams off"
            }
        }
    }
}
