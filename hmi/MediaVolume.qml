import QtQuick
import QtQuick.Layouts

Rectangle {
    id: control
    required property bool dark
    required property string sliderName
    readonly property alias pressed: slider.pressed
    readonly property bool systemManaged: typeof piControls !== "undefined" && piControls.managed && piControls.status.audio.length > 0
    readonly property real level: systemManaged ? piControls.status.volume / 100 : dashboard.mediaVolume
    implicitHeight: 52; implicitWidth: 210
    radius: 12
    color: dark ? "#151921" : "#ffffff"
    border.color: dark ? "#363c45" : "#c1cfdd"
    RowLayout {
        anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; spacing: 9
        HmiIcon {
            kind: control.level > 0 ? "voice" : "voice-off"
            tint: control.dark ? "#edf2f6" : "#112632"
            Layout.preferredWidth: 21; Layout.preferredHeight: 21
        }
        MediaSlider {
            id: slider; objectName: control.sliderName; Accessible.name: "Media volume"
            Layout.fillWidth: true; Layout.minimumWidth: 44
            dark: control.dark; stepSize: 0.01
            value: control.level
            onMoved: if (control.systemManaged) piControls.volume(Math.round(value * 100)); else dashboard.volume(value)
        }
        Text {
            Layout.preferredWidth: 40; text: Math.round(control.level * 100) + "%"
            horizontalAlignment: Text.AlignRight; verticalAlignment: Text.AlignVCenter
            font.pixelSize: 14; color: control.dark ? "#afbac5" : "#435968"
        }
    }
}
