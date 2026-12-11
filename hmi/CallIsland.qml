import QtQuick
import QtQuick.Controls.Basic as Basic

Item {
    id: voicePane
    property var call: ({})
    property bool voice: false
    property bool detail: false
    property bool allowed: true
    signal respond(string action)
    readonly property bool ringing: call.state === "ringing"
    readonly property bool speaking: voice && !ringing
    property var previous: ({})
    property double started: 0
    property int seconds: 0
    readonly property string stamp: Math.floor(seconds/60)+":"+("0"+seconds%60).slice(-2)
    readonly property bool large: ringing || detail
    readonly property bool room: large && height>55 && width>255
    readonly property string name: previous.name || previous.number || (ringing ? "Incoming call" : "Phone call")
    readonly property string initials: (previous.name||"").trim().split(/ +/).filter(a=>a.length)
        .filter((x,i,a)=>i===0||i===a.length-1).map(x=>x[0]).join("").toUpperCase()
    onCallChanged: if (call.state==="ringing") { previous=call; forget.stop() }
    onRingingChanged: {
        cooldown.stop()
        if (!ringing && !voice) forget.restart()
    }
    onSpeakingChanged: {
        seconds=0
        if (speaking) { started=Date.now(); forget.stop() }
        else if (!ringing) forget.restart()
    }
    Timer { id: forget; interval: 1300; onTriggered: if (!voicePane.allowed) voicePane.previous=({}) }
    Timer { id: cooldown; interval: 1500 }
    Timer {
        interval: 250; running: voicePane.speaking && voicePane.visible; repeat: true
        onTriggered: voicePane.seconds=Math.max(0,Math.floor((Date.now()-voicePane.started)/1000))
    }
    opacity: allowed ? 1 : 0
    visible: opacity>.005; enabled: allowed
    Behavior on opacity { NumberAnimation { duration: 85 } }
    Item {
        anchors.fill: parent; visible: voicePane.room
        Rectangle {
            x: 10; width: 46; height: width; radius: 23; anchors.verticalCenter: parent.verticalCenter
            gradient: Gradient {
                GradientStop { position: 0; color:"#acb7ca" }
                GradientStop { position: 1; color:"#5d697e" }
            }
            Text { anchors.centerIn: parent; color: "white"; font.pixelSize: 17; font.weight: Font.Medium; text: voicePane.initials; textFormat: Text.PlainText }
            Image { anchors.centerIn: parent; visible: !voicePane.initials; width: 29; height: 29; source: "brands/call-person.svg" }
        }
        Column {
            x: 67; width: Math.max(0,parent.width-x-(voicePane.ringing ? 125 : 91))
            anchors.verticalCenter:parent.verticalCenter; spacing:1
            Text {
                width: parent.width; textFormat: Text.PlainText
                text: voicePane.ringing ? (voicePane.previous.name && voicePane.previous.number ? voicePane.previous.number : "mobile") : voicePane.stamp
                font.pixelSize: 13; color: voicePane.ringing ? "#aeafb6" : "#53ea76"; elide: Text.ElideRight
            }
            Text {
                width: parent.width; text: voicePane.name; textFormat: Text.PlainText; color: "white"
                font.pixelSize: 18; font.weight: Font.DemiBold; elide:Text.ElideRight
            }
        }
        Row {
            visible: voicePane.ringing; spacing: 5
            anchors.right:parent.right; anchors.rightMargin:8; anchors.verticalCenter:parent.verticalCenter
            Repeater {
                model: ["reject","accept"]
                Basic.Button {
                    id: key
                    required property string modelData
                    objectName:"call_"+modelData
                    readonly property bool answer: modelData==="accept"
                    enabled: voicePane.ringing && !!voicePane.call[modelData] && !cooldown.running
                    Accessible.name: answer ? "Answer call" : "Decline call"
                    width: 51; height: 52
                    background: Item {
                        Rectangle {
                            anchors.centerIn:parent; width:46; height:46; radius:23
                            color: key.answer ? "#30d158" : "#ff453a"
                            opacity: !key.enabled ? .36 : key.down ? .7 : 1
                            Image { anchors.centerIn:parent; width:25;height:25; source:"brands/call-handset.svg";rotation:key.answer?0:135 }
                        }
                    }
                    onClicked: { cooldown.restart(); voicePane.respond(modelData) }
                }
            }
        }
    }
    Row {
        x:10; spacing:4; visible:voicePane.speaking && !voicePane.large && voicePane.height<49
        anchors.verticalCenter:parent.verticalCenter
        Image { width:18;height:18;source:"brands/call-active.svg";anchors.verticalCenter:parent.verticalCenter }
        Text {
            color:"#55e676";text:voicePane.stamp;font.pixelSize:15;font.weight:Font.DemiBold
            font.features:({"tnum":1});anchors.verticalCenter:parent.verticalCenter
        }
    }
    MusicSpectrum {
        visible:voicePane.speaking; phone:true; width:53; height:23
        anchors.right:parent.right;anchors.rightMargin:voicePane.room?19:13;anchors.verticalCenter:parent.verticalCenter
    }
}
