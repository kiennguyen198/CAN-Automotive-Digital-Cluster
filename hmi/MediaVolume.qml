import QtQuick
import QtQuick.Layouts

Rectangle {
    id: control
    required property bool dark
    required property string sliderName
    readonly property alias pressed: slider.pressed
    implicitHeight: 52; implicitWidth: 210
    radius: 12
    color: dark ? "#151921" : "#ffffff"
    border.color: dark ? "#363c45" : "#c1cfdd"
    RowLayout {
        anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; spacing: 9
        HmiIcon {
            kind: dashboard.mediaVolume > 0 ? "voice" : "voice-off"
            tint: control.dark ? "#edf2f6" : "#112632"
            Layout.preferredWidth: 21; Layout.preferredHeight: 21
        }
        MediaSlider {
            id: slider; objectName: control.sliderName; Accessible.name: "Media volume"
            Layout.fillWidth: true; Layout.minimumWidth: 44
            dark: control.dark; stepSize: 0.01
            value: dashboard.mediaVolume; onMoved: dashboard.volume(value)
        }
        Text {
            Layout.preferredWidth: 40; text: Math.round(dashboard.mediaVolume * 100) + "%"
            horizontalAlignment: Text.AlignRight; verticalAlignment: Text.AlignVCenter
            font.pixelSize: 14; color: control.dark ? "#afbac5" : "#435968"
        }
    }
}
