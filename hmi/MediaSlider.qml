import QtQuick
import QtQuick.Controls.Basic as Basic

Basic.Slider {
    id: slider
    required property bool dark
    property bool scrub: false
    readonly property color accent: dark ? "#a3ccf2" : "#235f97"
    implicitHeight: 48; implicitWidth: 88; leftPadding: 5; rightPadding: 5
    background: Rectangle {
        x: slider.leftPadding; width: slider.availableWidth; anchors.verticalCenter: parent.verticalCenter
        color: slider.dark ? "#363c45" : "#c1cfdd"; height: slider.scrub ? 4 : 3; radius: 2
        Rectangle { height: parent.height; width: parent.width * slider.visualPosition; color: slider.accent; radius: 2 }
    }
    handle: Rectangle {
        x: slider.leftPadding + slider.visualPosition * (slider.availableWidth - width)
        anchors.verticalCenter: parent.verticalCenter
        width: slider.pressed ? 14 : 10; height: width; radius: width / 2
        visible: slider.enabled; color: slider.scrub ? slider.accent : slider.dark ? "#edf2f6" : "#112632"
        border.color: slider.visualFocus ? slider.accent : "transparent"
    }
}
