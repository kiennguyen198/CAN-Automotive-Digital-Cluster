import QtQuick
import QtQuick.Controls.Basic as Basic

Basic.Button {
    id: key
    required property string kind
    required property bool dark
    property bool primary: false
    readonly property color focusColor: dark ? "#a3ccf2" : "#235f97"
    implicitWidth: primary ? 52 : 48
    implicitHeight: implicitWidth
    padding: 0
    opacity: enabled ? 1 : 0.35
    background: Rectangle {
        anchors.centerIn: parent
        width: parent.width; height: width; radius: width / 2
        color: key.primary ? (key.down ? "#4c6076" : key.dark ? "#354353" : "#293848")
                           : key.down ? (key.dark ? "#252b34" : "#e1ebf4") : "transparent"
        border.color: key.visualFocus ? key.focusColor : key.primary && key.dark ? "#607184" : "transparent"
        border.width: key.visualFocus ? 2 : 1
    }
    contentItem: Item {
        HmiIcon {
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: key.kind === "play" ? 1 : 0
            width: key.primary ? 27 : 21; height: width
            kind: key.kind
            tint: key.primary ? "white" : key.dark ? "#edf2f6" : "#112632"
        }
    }
}
