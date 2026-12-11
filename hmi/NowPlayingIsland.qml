import QtQuick
import QtQuick.Controls.Basic as Basic

Item {
    id: player
    required property var host
    required property var track
    required property string title
    required property bool radio
    required property bool playing
    property bool opened: false
    property bool shown: true
    property bool labelShown: false
    signal command(string name)
    signal seekRequested(string key, real position)
    signal interacting(bool held)
    signal openMusic()
    readonly property real expansion: Math.max(0,Math.min(1,(height-36)/(radio ? 95 : 128)))
    readonly property real content: opened ? Math.min(1, Math.max(0,(expansion-.49)*2.35)) : 0
    readonly property real total: Math.max(0,Number(track.durationMs)||0)
    readonly property real elapsed: seeker.pressed ? seeker.value : Math.min(total, Math.max(0,(Number(track.positionMs)||0)+
        (playing && track.sampledAt ? Math.max(0,now-track.sampledAt) : 0)))
    property double now: Date.now()
    opacity: shown ? 1 : 0
    visible: opacity > .01
    enabled: shown
    Behavior on opacity { NumberAnimation { duration: 90 } }
    function stamp(ms) { return host.duration(Math.max(0,ms)) }
    onOpenedChanged: if (opened) now=Date.now()
    Timer { interval: 300; repeat:true;running:player.opened && player.playing && !player.radio;onTriggered:player.now=Date.now() }

    Item {
        id: art
        objectName: "islandCover"
        x: 6 + 11*player.expansion; y: 5 + 10*player.expansion
        width: 26+28*player.expansion; z: 0; height: width
        Rectangle {
            anchors.fill: parent; radius: width*.235
            gradient: Gradient {
                GradientStop { position: 0; color: player.radio ? "#ff5965" : "#41e998" }
                GradientStop { position: 1; color: player.radio ? "#bf183b" : "#0d9066" }
            }
            HmiIcon {
                anchors.centerIn: parent
                kind: player.radio ? "broadcast" : "music"; width: 30; height: 30
                scale: parent.width/42; tint: "white"
            }
        }
        Image {
            id: artImage; objectName:"islandArtwork"
            anchors.fill: parent
            source: player.radio ? "" : player.track.artwork || ""
            asynchronous: true; cache: true; smooth: true; mipmap: true; retainWhileLoading: true
            sourceSize: Qt.size(112,112); fillMode: Image.PreserveAspectCrop; clip:true
            visible: !player.radio && status === Image.Ready
            Image {
                anchors.fill: parent; source: "brands/art-matte.svg"
                sourceSize: Qt.size(120,120); mipmap: true
            }
        }
    }
    Text {
        visible: player.labelShown && player.width>175
        x: 42; width: Math.max(0,parent.width-107); anchors.verticalCenter: parent.verticalCenter
        color: "white"; font.pixelSize: 14; font.weight: Font.DemiBold; elide: Text.ElideRight
        textFormat: Text.PlainText; text:player.title
        opacity: Math.min(1,(parent.width-175)/70)
    }
    Item {
        id: meter
        anchors.right: parent.right; anchors.rightMargin: 12+6*player.expansion
        width: 46+9*player.expansion; height: 22+4*player.expansion; y: 7+20*player.expansion
        MusicSpectrum {
            anchors.fill: parent; visible: player.playing
            playing: player.playing; radio: player.radio
        }
        HmiIcon {
            visible: !player.playing && !player.opened; kind:"pause"; tint:"#dadade"
            width:17;height:17;anchors.verticalCenter:parent.verticalCenter;anchors.right:parent.right
        }
        Text {
            anchors.right:parent.right; anchors.verticalCenter:parent.verticalCenter
            visible: !player.playing && player.opened
            color:"#b2b2bb";font.pixelSize:11; font.weight:Font.Medium
            text:player.radio ? (player.host.radioStarting ? "Tuning" : "Stopped") : "Paused"
        }
    }
    Item {
        anchors.fill: parent
        visible: opacity>.01; enabled: player.shown && player.opened && opacity>.8
        opacity: player.content
        Column {
            x: 83; y: 19; width: Math.max(0,meter.x-94); spacing: 3
            Text {
                width: parent.width; text: player.title; color: "#fcfcfd"; textFormat: Text.PlainText
                elide: Text.ElideRight; font.pixelSize: 17; font.weight: Font.DemiBold
            }
            Row {
                spacing: 5
                Rectangle {
                    visible: player.radio && player.playing
                    width: 7; height: 7; radius: 3.5; color: "#ff5268";anchors.verticalCenter:parent.verticalCenter
                }
                Text {
                    width: Math.max(0,parent.parent.width-(player.radio ? 14 : 0))
                    text: player.radio ? (player.playing ? "Live radio" : "Internet radio") : player.track.artist || "Spotify"
                    color: player.radio && player.playing ? "#ff9c9b" : "#adadb6"
                    textFormat: Text.PlainText; elide: Text.ElideRight; font.pixelSize: 14
                }
            }
        }
        Basic.Button {
            objectName:"islandOpenMedia"
            x: 10; y: 8; width: 64; height: 63
            Accessible.name: player.radio ? "Open Radio" : "Open Music"
            background:Rectangle {radius:16;color:parent.down?"#33000000":"transparent"}
            onClicked: player.openMusic()
        }
        Item {
            visible: !player.radio && player.total>0
            x: 18; y: 72; height: 35; width: Math.max(0,parent.width-36)
            Text {
                id: start; anchors.verticalCenter: parent.verticalCenter
                color: "#bbbcc4"; font.pixelSize: 12; font.features: ({"tnum":1})
                text: player.stamp(player.elapsed)
            }
            IslandSeek {
                id: seeker; objectName: "islandSeek"
                anchors.left: start.right; anchors.right: end.left; anchors.margins: 3
                anchors.verticalCenter: parent.verticalCenter
                track: player.track
                onPressedChanged: player.interacting(pressed)
                onSeekRequested: (key,pos)=>player.seekRequested(key,pos)
            }
            Text {
                id: end; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                color:"#bbbcc4"; font.pixelSize:12; font.features: ({"tnum":1})
                text: "−"+player.stamp(player.total-player.elapsed)
            }
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom; anchors.bottomMargin: 7
            spacing: Math.min(30,player.width*.08)
            Repeater {
                model:["previous","play","next"]
                Basic.Button {
                    id: control
                    required property string modelData
                    objectName: "island_"+modelData
                    readonly property bool primary: modelData==="play"
                    readonly property string symbol: primary && player.playing ? (player.radio ? "stop" : "pause") : modelData
                    width: 60; height: 49
                    Accessible.name: symbol
                    enabled: !player.host.callFocus
                    onClicked: player.command(modelData)
                    background: Rectangle { radius: 24; color: control.down ? "#29292e" : "transparent" }
                    HmiIcon {
                        anchors.centerIn:parent
                        width:control.primary ? 33 : 34; height:width
                        kind: control.symbol==="previous" ? "skip-back" : control.symbol==="next" ? "skip-forward"
                              : control.symbol==="pause" ? "bars" : control.symbol
                        tint: "#f7f7fa"
                        scale: control.down ? .9 : 1
                        Behavior on scale { NumberAnimation { duration: 100 } }
                    }
                }
            }
        }
    }
}
