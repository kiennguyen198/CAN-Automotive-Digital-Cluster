import QtQuick
import QtQuick.Controls
import QtWebEngine

Item {
    id: surface
    property bool night: true
    property bool hmiAwake: true
    property bool playbackBlocked: false
    onPlaybackBlockedChanged: syncFlags(false)
    property bool inTheater: false
    property bool contentReady: false
    property bool unavailable: false
    property var track: ({})
    onNightChanged: if (view.item && contentReady) view.item.runJavaScript("window.hmiSetTheme && window.hmiSetTheme(" + JSON.stringify(night ? "night" : "day") + ")")
    function syncFlags(wake) {
        if (!view.item || !contentReady) return
        const flags = "window.hmiAwake = " + hmiAwake + "; window.theaterActive = " + inTheater
            + "; window.hmiSetBlocked && window.hmiSetBlocked(" + playbackBlocked + ")"
        view.item.runJavaScript(flags + (wake && hmiAwake ? "; window.hmiWake && window.hmiWake()" : ""))
    }
    onHmiAwakeChanged: syncFlags(hmiAwake)
    onInTheaterChanged: syncFlags(inTheater)
    onVisibleChanged: {
        if (visible && contentReady) wakeFrame.restart()
        else if (!visible) wakeFrame.stop()
        // The visibility-bound timer below performs the one immediate read.
        // Avoid a second Chromium round trip during the dashboard handoff.
    }
    function seekTrack(key, position) {
        if (!playbackBlocked && contentReady && view.item && key && key===track.seekKey && Number.isFinite(position))
            view.item.runJavaScript("window.hmiSeek && window.hmiSeek("+JSON.stringify(key)+","+Math.round(position)+")")
    }
    function command(name) {
        if (playbackBlocked && name !== "pause") return
        if (view.item && ["previous","play","next","pause"].includes(name))
            view.item.runJavaScript("window.hmiControl && window.hmiControl(" + JSON.stringify(name) + ")")
    }
    property int readVersion: 0
    function syncTrack() {
        if (!view.item || !contentReady) return
        const stamp = ++readVersion
        view.item.runJavaScript("window.hmiTrack || null", function(data) {
            if (surface && stamp===surface.readVersion && surface.contentReady && data && (data.title !== surface.track.title || data.artist !== surface.track.artist
                    || data.sampledAt !== surface.track.sampledAt || data.durationMs !== surface.track.durationMs
                    || data.playing !== surface.track.playing || data.artwork !== surface.track.artwork
                    || data.selected !== surface.track.selected || data.seekKey !== surface.track.seekKey || data.positionMs !== surface.track.positionMs))
                surface.track = data
        })
    }
    Timer {
        // Fallback for a restored page that missed a state notification.
        interval: 6000
        running: surface.contentReady && surface.hmiAwake && (surface.inTheater || !surface.visible)
        triggeredOnStart: true
        repeat: true
        onTriggered: Qt.callLater(surface.syncTrack)
    }
    WebEngineProfile { id: accountProfile }
    Component.onCompleted: {
        // Qt 6.8 requires a storage name before changing offTheRecord.
        accountProfile.storageName = "CE437Spotify"
        accountProfile.offTheRecord = false
        accountProfile.httpCacheType = WebEngineProfile.MemoryHttpCache
        view.active = true
    }
    // A hidden Chromium surface can take a frame to reattach on the Pi.
    // This is an underlay only: no stale screenshot, timer delay or input
    // interception on a warm return. Drop the nodes once the view is painted.
    Timer { id: wakeFrame; interval: 240 }
    Rectangle {
        anchors.fill: parent
        visible: wakeFrame.running && surface.contentReady
        color: surface.night ? "#0e151e" : "#eff3f6"
        readonly property color soft: surface.night ? "#232f3b" : "#dce5eb"
        id: skeleton
        Row {
            x: 8; y: 9; spacing: 7
            Rectangle { width: 26; height: width; radius: 13; color: surface.night ? "#3ce681" : "#006d38" }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                font.pixelSize: 19; font.bold: true; text: "Spotify"
                color: surface.night ? "#f6f8fa" : "#132130"
            }
        }
        Rectangle {
            x: 2; y: 45; width: Math.round((parent.width-20)*1.04/2.04)
            height: Math.max(0,parent.height-48); radius: 19
            gradient: Gradient {
                GradientStop { position: 0; color: surface.night ? "#123e32" : "#ccf3dd" }
                GradientStop { position: .83; color: surface.night ? "#151e28" : "white" }
            }
            Rectangle { id: art; x: 17; y: 15; radius: 11
                width: Math.min(145, Math.max(88, skeleton.height*.34)); height: width
                color: surface.night ? "#295248" : "#afdaca" }
            Rectangle { x: art.x+art.width+14; y: 11+art.height*.45; width: parent.width-x-28
                height: 14; radius: 7; color: surface.night ? "#386055" : "#aed4c1" }
            Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: height+parent.height*.44
                width: 52; height: width; radius: 26; color: surface.night ? "#25895c" : "#66be8a" }
        }
        Column {
            x: Math.round((parent.width-20)*1.04/2.04)+18; y: 45
            width: parent.width-x-2; spacing: 12
            Rectangle { width: parent.width; height: 43; radius: 22; color: skeleton.soft }
            Repeater {
                model: Math.max(0,Math.floor((skeleton.height-100)/58))
                Row {
                    spacing: 10; x: 7
                    Rectangle { width: 46; height: 46; radius: 7; color: skeleton.soft }
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: skeleton.width*.22
                        height: 11; radius: 6; color: skeleton.soft }
                }
            }
        }
    }
    Loader {
        id: view
        anchors.fill: parent
        active: false
        asynchronous: true
        sourceComponent: WebEngineView {
            id: player
            objectName: "spotifyBrowser"
            profile: accountProfile
            Component.onCompleted: url = "http://127.0.0.1:43871/?theme=" + (surface.night ? "night" : "day")
            onVisibleChanged: if (visible) runJavaScript("window.hmiWake && window.hmiWake()")
            backgroundColor: surface.night ? "#0e151e" : "#eff3f6"
            // A one-word notification only. The metadata travels by local
            // runJavaScript just as before, never in console logs or a URL.
            onJavaScriptConsoleMessage: (level, message, lineNumber, sourceId) => {
                if (message==="CE437_TRACK" && url.toString().indexOf("http://127.0.0.1:43871/") === 0)
                    Qt.callLater(surface.syncTrack)
            }
            onTitleChanged: {
                if (title === "Spotify • Ready") {
                    surface.unavailable = false
                    surface.contentReady = true
                    runJavaScript("window.hmiSetTheme && window.hmiSetTheme(" + JSON.stringify(surface.night ? "night" : "day") + ")")
                    surface.syncFlags(false)
                    surface.syncTrack()
                } else if (title === "Spotify • Unavailable") surface.unavailable = true
            }
            onRenderProcessTerminated: {
                // Invalidate pending bridge replies before exposing the existing retry action.
                // A renderer crash can leave the old title and a blank WebEngine surface.
                surface.readVersion++
                surface.track = ({})
                surface.contentReady = false
                surface.unavailable = true
            }
            onLoadingChanged: info => {
                if (info.status === WebEngineView.LoadStartedStatus) {
                    surface.contentReady = false
                    surface.readVersion++
                    surface.track = ({})
                    surface.unavailable = false
                } else if (info.status === WebEngineView.LoadFailedStatus) surface.unavailable = true
            }
        }
    }
    Timer {
        interval: 12000
        running: surface.visible && !surface.contentReady && !surface.unavailable
        onTriggered: surface.unavailable = true
    }
    Rectangle {
        anchors.fill: parent
        visible: !surface.contentReady
        color: surface.night ? "#0e151e" : "#eff3f6"
        // Keep the web controls out of reach until the first usable frame.
        MouseArea { anchors.fill: parent }
        Column {
            anchors.centerIn: parent
            spacing: 12
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 4; visible: !surface.unavailable
                Repeater {
                    model: 5
                    Rectangle {
                        required property int index
                        anchors.verticalCenter: parent.verticalCenter
                        width: 5; radius: 2.5; height: [13,22,29,22,13][index]
                        color: surface.night ? "#2be574" : "#08793c"
                        SequentialAnimation on opacity {
                            loops: Animation.Infinite; running: surface.visible && !surface.unavailable && !surface.contentReady
                            PauseAnimation { duration: index*95 }
                            NumberAnimation { from: .33; to: 1; duration: 265 }
                            NumberAnimation { to: .33; duration: 290 }
                            PauseAnimation { duration: (4-index)*95 }
                        }
                    }
                }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: surface.unavailable ? "Spotify unavailable" : "Opening Spotify…"
                color: surface.night ? "#b1bdc9" : "#495964"
                font.pixelSize: 16
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                objectName: "spotifyRetry"
                visible: surface.unavailable
                text: "Retry"
                implicitHeight: 46; implicitWidth: 118
                background: Rectangle { radius: 23; color: parent.down ? "#20ab58" : "#1ed760" }
                contentItem: Text { text: "Retry"; font.pixelSize: 15; font.weight: Font.DemiBold; color: "#08190d"; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                onClicked: if (view.item) { surface.unavailable = false; view.item.reload() }
            }
        }
    }
}
