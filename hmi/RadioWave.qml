import QtQuick

Row {
    id: wave
    readonly property var levels: visible && previewRadioRelay ? previewRadioRelay.waveform : []
    readonly property var colors: ["#ffc6ab","#ffbb99","#ffb48e","#ffad86","#ffa47e","#ff9976","#ff9070","#fc866d","#fc7e6d","#f9766c","#f87170","#f37076","#ef6e7b"]
    spacing: 1
    height: 26
    Repeater {
        model: 13
        Rectangle {
            required property int index
            anchors.verticalCenter: parent.verticalCenter
            width: 2; radius: 1
            height: 2 + 24 * (wave.levels[index] || 0)
            color: wave.colors[index]
            Behavior on height { NumberAnimation { duration: 45; easing.type: Easing.OutQuad } }
        }
    }
}
