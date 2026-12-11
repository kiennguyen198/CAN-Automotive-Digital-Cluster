import QtQuick
import QtQuick.Controls.Basic as Basic

Basic.Slider {
    id: slider
    required property var track
    signal seekRequested(string key, real position)
    property string gestureKey: ""
    readonly property string key: track.seekKey || ""
    enabled: !!key && Number(track.durationMs)>0
    implicitHeight: 34
    from: 0
    to: Math.max(1, Number(track.durationMs)||0)
    leftPadding: 5
    rightPadding: 5
    Accessible.name: "Seek in track"
    live: true
    function sync() {
        if (!pressed) value=Math.min(to,(Number(track.positionMs)||0)+(track.playing && track.sampledAt ? Math.max(0,Date.now()-track.sampledAt) : 0))
    }
    onToChanged: sync()
    onTrackChanged: sync()
    Component.onCompleted: sync()
    Timer { interval: 400; running: slider.visible && !!slider.track.playing && !slider.pressed; repeat: true; onTriggered: slider.sync() }
    property bool dragged: false
    onPressedChanged: {
        if (pressed) { gestureKey=key; dragged=true }
        else if (dragged) {
            dragged=false
            if (enabled && gestureKey===key) seekRequested(key,Math.round(value))
        }
    }
    background: Rectangle {
        x: slider.leftPadding; y: (slider.height-height)/2
        width: slider.availableWidth; height: slider.pressed ? 8 : 5; radius: height/2; color: "#46464c"
        Behavior on height { NumberAnimation { duration:100; easing.type:Easing.OutCubic } }
        Rectangle { width: parent.width*slider.visualPosition; height: parent.height; radius: parent.radius; color: "#f4f3f5" }
    }
    handle: Rectangle { width: slider.pressed ? 13 : 5; height: width; radius: width/2; color: "#fff"; x: slider.leftPadding+(slider.availableWidth-width)*slider.visualPosition; y: (slider.height-height)/2 }
}
