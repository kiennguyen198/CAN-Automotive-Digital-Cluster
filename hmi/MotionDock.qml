import QtQuick
import QtCore as Core

// A single persistent surface for every page. Size and position are animated on
// this item alone. Expanding it never resizes the map or the Quick3D viewport.
Item {
    id: dock
    required property var host
    required property real columnWidth
    required property real columnLeft
    readonly property bool dashboardPage: host.shownPage === 0
    readonly property bool parked: host.telemetry.parked && host.telemetry.gear === "P"
    readonly property bool calling: host.callFocus
    readonly property bool ringing: host.ringing
    readonly property bool playing: radio ? host.radioPlaying : !!track.playing
    readonly property var track: host.spotifyView && host.spotifyView.track || ({})
    property bool lastRadio: false
    readonly property bool radio: host.radioPlaying || host.radioStarting || lastRadio && !track.playing
    readonly property string title: radio ? host.stationName : track.title || ""
    readonly property bool known: title.length > 0 && (radio || track.selected!==false) && (playing || recent || host.radioStarting)
    property bool recent: false
    property bool expanded: false
    property bool showSong: false
    property bool voiceDetail: false
    property string previousSong: ""
    property string message: ""
    property int level: -1
    property int lastVolume: -1
    property string sink: ""
    property int btCount: -1
    readonly property bool canShow: host.edition2 && !host.startOverlayVisible
    readonly property bool notice: canShow && !calling && message !== "" && !host.theaterOpen
    readonly property bool audio: !calling && !notice && host.shownPage !== 3 && known && !host.reverseViewPinned
    readonly property bool openPlayer: audio && expanded
    readonly property bool showing: canShow && (calling || notice || audio)
    readonly property bool wide: openPlayer || ringing || calling && voiceDetail
    readonly property real available: Math.min(372,host.width-28)
    readonly property real panelWidth: dashboardPage ? Math.max(294,Math.min(available,host.width-columnLeft-81)) : available
    readonly property real targetWidth: !showing ? 94 : wide ? panelWidth : calling ? 177
                                         : notice ? (level >= 0 ? 203 : 228) : showSong ? 248 : 140
    readonly property real targetHeight: !showing ? 27 : calling && wide ? 66
                                          : openPlayer ? (radio ? 131 : 164) : 36
    readonly property real leftEdge: showing || opacity > .05 ? x : host.width
    readonly property real rightEdge: showing || opacity > .05 ? x+width : 0
    readonly property bool onScreen: opacity > .01
    readonly property string monitor: !canShow ? "" : host.phoneVoice ? "@DEFAULT_MONITOR@"
                                            : audio && !radio && playing ? (sink ? sink + ".monitor" : "@DEFAULT_MONITOR@") : ""
    onMonitorChanged: piControls.monitorOutput(monitor)
    Component.onDestruction: if (piControls) piControls.monitorOutput("")
    property bool dockRight: false
    Core.Settings {
        id: prefs
        category: "LiveActivity"
        Component.onCompleted: dock.dockRight = String(value("dockRight", false)) === "true"
    }
    property real dragX: -1
    readonly property real normalLeft: dashboardPage && wide ? columnLeft + 5 :
        (!wide && audio && dockRight ? host.width-targetWidth-(host.signalAvailable ? 86 : 206) : (host.width-targetWidth)/2)
    property real restingX: normalLeft
    x: dragX >= 0 ? dragX : restingX
    y: host.theaterOpen ? 7 : host.shownPage === 3 && !wide ? 10 : 5
    width: targetWidth
    height: targetHeight
    opacity: showing ? 1 : 0
    visible: onScreen
    enabled: showing
    Behavior on restingX { NumberAnimation { duration: dock.wide ? 295 : 245; easing.type: Easing.BezierSpline; easing.bezierCurve: [.22,.76,.24,1.035,1,1] } }
    Behavior on width {
        NumberAnimation { duration: dock.wide ? 295 : 245; easing.type: Easing.BezierSpline; easing.bezierCurve: [.22,.76,.24,1.035,1,1] }
    }
    Behavior on height {
        NumberAnimation { duration: dock.wide ? 314 : 215; easing.type: Easing.BezierSpline; easing.bezierCurve: [.24,.70,.25,1.035,1,1] }
    }
    Behavior on opacity { NumberAnimation { duration: 130; easing.type: Easing.OutQuad } }
    function close() {
        expanded=false; voiceDetail=false; showSong=false; dragX=-1
        idle.stop()
    }
    function toggle() {
        if (calling) {
            if (!ringing) { voiceDetail=!voiceDetail; idle.restart() }
        } else if (audio) {
            expanded=!expanded; showSong=false
            if (expanded) idle.restart()
            else idle.stop()
        } else if (notice) message=""
    }
    function notify(text,volume) {
        if (!canShow || calling || host.theaterOpen || expanded || host.shownPage===3) return
        level=volume; message=text; clear.restart()
    }
    function observe(data) {
        const output=data.audio.find(x=>x.active)
        const key=output ? output.key : ""
        const count=data.bt.filter(x=>x.active).length
        if (key && key===sink && lastVolume>=0 && data.volume!==lastVolume && host.shownPage!==4)
            notify("Volume",data.volume)
        if (btCount>=0 && btCount!==count)
            notify(count>btCount ? "Bluetooth connected" : "Bluetooth disconnected",-1)
        sink=key; lastVolume=data.volume; btCount=count
    }
    onPlayingChanged: {
        if (playing) { recent=true; fadePaused.stop() }
        else if (recent) fadePaused.restart()
    }
    Timer {
        id: fadePaused; interval: 30000
        onTriggered: if (!dock.playing) {
            if (dock.openPlayer || dock.calling || dock.host.radioStarting) restart()
            else dock.recent=false
        }
    }
    onKnownChanged: if (!known) close()
    onTrackChanged: {
        if (track.playing && !host.radioPlaying && !host.radioStarting) {
            lastRadio=false; recent=true
            if (previousSong && track.title && previousSong!==track.title && audio && !expanded) {
                showSong=true
                foldSong.restart()
            }
            previousSong=track.title || ""
        }
    }
    onCallingChanged: { close(); message="" }
    onRingingChanged: voiceDetail=false
    onParkedChanged: dragX=-1
    Connections {
        target: piControls
        function onChanged() { dock.observe(piControls.status) }
    }
    Connections {
        target: dock.host
        function onRadioPlayingChanged() { if (dock.host.radioPlaying) { dock.lastRadio=true; dock.recent=true; dock.showSong=false; foldSong.stop() } }
        function onShownPageChanged() { dock.close(); dock.message="" }
        function onStartOverlayVisibleChanged() { dock.close(); dock.message=""; if (dock.host.startOverlayVisible && !dock.playing) dock.recent=false }
        function onReverseViewPinnedChanged() { if (dock.host.reverseViewPinned) dock.close() }
        function onIslandTurnChanged() { if (dock.host.islandTurn) dock.close() }
    }
    NumberAnimation {
        id: returnToEdge; target: dock; property: "restingX"
        duration: 180; easing.type: Easing.OutCubic
        onStopped: dock.restingX=Qt.binding(()=>dock.normalLeft)
    }
    Timer { id: clear; interval: 1700; onTriggered: dock.message="" }
    Timer { id: idle; interval: dock.parked ? 7800 : 4700; onTriggered: dock.close() }
    Timer { id: foldSong; interval: 2200; onTriggered: dock.showSong=false }

    Repeater {
        model: 3
        Rectangle {
            required property int index
            x: -1-2*index; y: 1-index
            width: dock.width-2*x; height: dock.height-2*x
            radius: shell.radius+2*index
            color: "#000000"
            opacity: (dock.wide ? .13 : .068) / (index + 1)
        }
    }
    Rectangle {
        id: shell
        objectName: "audioIsland"
        anchors.fill: parent
        color: "black"; radius: Math.min(height/2,34)
        border.color: dock.host.night ? "#444850" : "#33000000"
        border.width: 1; antialiasing: true; clip: true
        // The receiver lives behind the controls; buttons own their presses.
        MouseArea {
            id: touch
            objectName: "islandTouch"
            anchors.fill: parent; preventStealing: true
            property point origin
            property real initialX
            property bool handled
            pressAndHoldInterval: 330
            onPressed: mouse=>{
                origin=mapToItem(null,mouse.x,mouse.y); initialX=dock.x; handled=false
                if (dock.wide) idle.stop()
            }
            onPositionChanged: mouse=>{
                if (!pressed || dock.ringing) return
                const p=mapToItem(null,mouse.x,mouse.y), dx=p.x-origin.x, dy=p.y-origin.y
                if (dock.wide && dy < -19 && !handled) { handled=true; dock.close() }
                else if (!dock.wide && dy>17 && Math.abs(dx)<18 && !handled) { handled=true; dock.toggle() }
                else if (dock.parked && dock.audio && !dock.wide && (!handled || dock.dragX>=0)
                      && Math.abs(dx)>14 && dock.dashboardPage) {
                    handled=true
                    const right=dock.host.width-dock.width-(dock.host.signalAvailable ? 86 : 206)
                    dock.dragX=Math.max((dock.host.width-dock.width)/2, Math.min(right,initialX+dx))
                }
            }
            onPressAndHold: {
                if (handled || dock.wide) return
                handled=true; dock.toggle()
            }
            onReleased: {
                if (dock.dragX>=0) {
                    const last=dock.dragX
                    const right = last+dock.width/2 > dock.host.width*.60
                    if (right !== dock.dockRight) {
                        dock.dockRight = right
                        prefs.setValue("dockRight", right)
                    }
                    dock.dragX=-1
                    returnToEdge.from=last
                    returnToEdge.to=dock.normalLeft
                    returnToEdge.restart()
                }
                if (dock.wide) idle.restart()
            }
            onClicked: if (!handled) dock.toggle()
            onCanceled: { dock.dragX=-1; if (dock.wide) idle.restart() }
            Accessible.role: Accessible.Button
            Accessible.name: dock.calling ? "Phone" : dock.notice ? dock.message : dock.title
            Accessible.onPressAction: dock.toggle()
        }
        NowPlayingIsland {
            anchors.fill: parent
            host: dock.host
            track: dock.track; title: dock.title; radio: dock.radio
            playing: dock.playing
            opened: dock.openPlayer
            shown: dock.audio && dock.showing
            labelShown: dock.showSong && !opened
            onInteracting: held=>{ if (held) idle.stop(); else idle.restart() }
            onOpenMusic: { dock.close(); dock.host.openIslandMedia(dock.radio) }
            onCommand: name=>{ idle.restart(); dock.host.islandAction(name,dock.radio) }
            onSeekRequested: (key,ms)=>{
                if (dock.host.spotifyView && dock.openPlayer && !dock.radio)
                    dock.host.spotifyView.seekTrack(key,ms)
            }
        }
        CallIsland {
            anchors.fill: parent
            objectName: "phoneAudioIsland"
            call: dock.host.incomingCall
            voice: dock.host.phoneVoice
            detail: dock.voiceDetail
            allowed: dock.calling && dock.showing
            onRespond: action=>{ if (dock.ringing && previewPhoneAudio) previewPhoneAudio.respond(action) }
        }
        Row {
            visible: dock.notice && shell.width > dock.targetWidth-10
            anchors.centerIn: parent; spacing: 9
            HmiIcon { visible: dock.level>=0; kind: dock.level===0 ? "voice-off" : "voice"; width:18; height:18; tint:"white";anchors.verticalCenter:parent.verticalCenter }
            Text { text: dock.message; color:"white";font.pixelSize:14;font.weight:Font.Medium }
            Rectangle {
                visible: dock.level>=0; anchors.verticalCenter:parent.verticalCenter; width:68;height:5;radius:2.5;color:"#343439"
                Rectangle { width:parent.width*Math.max(0,Math.min(100,dock.level))/100;height:5;radius:2.5;color:"white" }
            }
            Text { visible:dock.level>=0; text:dock.level+"%";color:"#dfdfe4";font.pixelSize:13 }
        }
    }
}
