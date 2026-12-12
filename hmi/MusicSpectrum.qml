import QtQuick

// One native scene-graph meter. Input levels are measured by PipeWire/RadioPlayer.
Item {
    id: meter
    property bool playing: true
    property bool phone: false
    property bool radio: false
    property var bands: !visible || !playing ? [] : radio && previewRadioRelay ? previewRadioRelay.waveform : piControls.spectrum
    readonly property var palette: phone ?
        ["#47df70","#59ed7f","#6cf184","#87f78a","#a2f48b","#b9ed89","#d8e783","#f2dc79","#ffcb67","#ffb354","#ffa44e","#ff9942","#ff882e"] : radio ?
        ["#fff1da","#ffd79b","#ffbf72","#ffa466","#ff8759","#ff705a","#ff544f","#ff4e5c","#ff536c","#ff6386","#ff76a4","#ff90bb","#ffacd4"] :
        ["#34e5db","#32d5ff","#54beff","#789fff","#9585ff","#b375ff","#d66bff","#f46bea","#ff70b6","#ff748e","#ff886e","#ffac5b","#ffd592"]
    width: 50; height: 24
    Row {
        anchors.fill: parent
        spacing: (width-13*2.6)/12
        Repeater {
            model: 13
            Rectangle {
                required property int index
                anchors.verticalCenter: parent.verticalCenter
                width: 2.6; radius: 1.3
                readonly property real level: {
                    const b = meter.bands
                    if (!b || !b.length) return 0
                    const pos = index*(b.length-1)/12
                    const a = Math.floor(pos)
                    const amp = (b[a]||0)*(1-pos+a)+(b[Math.min(a+1,b.length-1)]||0)*(pos-a)
                    // Keep a quiet signal legible without manufacturing movement in silence.
                    return Math.min(1,Math.pow(Math.max(0,amp),.74)*1.25)
                }
                height: 2.6+(meter.height-2.6)*level*(index%2 ? .72 : 1)
                color: meter.palette[index]
                antialiasing: true
                Behavior on height { NumberAnimation { duration: 72; easing.type: Easing.OutQuad } }
            }
        }
    }
}
