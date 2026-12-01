import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtMultimedia

Rectangle {
    id: root
    required property var host
    required property var player
    property alias output: movie
    property alias vehicleSlot: home.vehicleSlot
    property bool webFullScreen: false
    property int previousVisibility: Window.Windowed
    function presentWeb(entering) {
        if (entering === webFullScreen) return
        if (entering) previousVisibility = host.visibility
        webFullScreen = entering
        host.visibility = entering ? Window.FullScreen : previousVisibility
    }
    function exitWebPresentation() {
        if (online.item) online.item.exitPresentation()
    }
    signal browse()
    color: host.edition2 && host.theaterView !== "local" ? host.panel : "#0c1017"
    readonly property color textInk: host.edition2 ? host.ink : "white"
    component Action: Button {
        id: button
        property color surface: root.host.edition2 ? root.host.surface : "#26313e"
        property color ink: root.textInk
        implicitHeight: 44
        leftPadding: 16; rightPadding: 16
        background: Rectangle { radius: 8; color: button.down ? Qt.lighter(button.surface, 1.25) : button.surface; border.color: button.visualFocus ? "white" : "transparent" }
        contentItem: Text { text: button.text; color: button.ink; font.pixelSize: 15; font.weight: Font.Medium; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
        opacity: enabled ? 1 : 0.48
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: (root.webFullScreen || root.host.theaterView === "local" || root.host.theaterView === "home") ? 0 : 16
        spacing: root.webFullScreen ? 0 : 10
        RowLayout {
            visible: !root.webFullScreen && root.host.theaterView !== "local" && root.host.theaterView !== "home"
            Layout.fillWidth: true
            Action { text: "‹  Back"; onClicked: root.host.theaterBack() }
            Label { Layout.fillWidth: true; text: root.host.theaterView === "web" ? root.host.theaterServiceName : "Video library"; color: root.textInk; font.pixelSize: 23; font.weight: Font.DemiBold }
            Label { text: root.host.videoAllowed ? "P  ·  Parked" : "Shift to Park to watch"; font.pixelSize: 14; color: root.host.edition2 ? root.host.muted : "#c1d0df" }
        }
        TheaterHome {
            id: home
            visible: root.host.theaterView === "home"
            Layout.fillWidth: true; Layout.fillHeight: true
            host: root.host; player: root.player
        }
        ColumnLayout {
            visible: root.host.theaterView === "library"; Layout.fillHeight: true; Layout.fillWidth: true
            Action { text: "Open file…"; enabled: root.host.videoAllowed; onClicked: root.browse() }
            Label { visible: movieLibrary.length === 0; text: "Choose a video file to begin."; color: root.textInk; font.pixelSize: 16 }
            ListView {
                Layout.fillHeight: true; Layout.fillWidth: true; spacing: 6; clip: true; reuseItems: true
                model: movieLibrary
                delegate: Action {
                    id: film
                    required property var modelData
                    height: 57
                    width: ListView.view.width; text: modelData.title
                    contentItem: RowLayout {
                        spacing: 12
                        Item {
                            Layout.preferredWidth: 74; Layout.preferredHeight: 42; clip: true
                            HmiIcon { anchors.centerIn: parent; width: 19; height: width; kind: "play"; tint: root.textInk; visible: poster.status !== Image.Ready }
                            Image {
                                id: poster; anchors.fill: parent; source: film.modelData.poster || ""
                                asynchronous: true; fillMode: Image.PreserveAspectCrop
                            }
                        }
                        Text { Layout.fillWidth: true; text: film.text; color: root.textInk; font.pixelSize: 16; elide: Text.ElideMiddle }
                    }
                    enabled: root.host.videoAllowed
                    onClicked: { root.host.videoFile = modelData.url; root.host.playVideo() }
                }
            }
        }
        Loader {
            id: online; Layout.fillWidth: true; Layout.fillHeight: true
            visible: active
            active: root.visible && root.host.videoAllowed && root.host.theaterView === "web"
            source: active ? "TheaterBrowser.qml" : ""
            onActiveChanged: if (!active) root.presentWeb(false)
            onLoaded: {
                item.playbackAllowed = Qt.binding(() => online.active)
                item.presentationRequested.connect(root.presentWeb)
                item.address = root.host.theaterServiceUrl
            }
        }
        Label { visible: online.active && online.status === Loader.Error; color: "white"; text: root.host.theaterServiceName + " requires Qt WebEngine." }
        Rectangle {
            id: screen
            Layout.fillWidth: true; Layout.fillHeight: true; color: "black"
            visible: root.host.theaterView === "local" && root.host.videoAllowed
            VideoOutput {
                id: movie; anchors.fill: parent
                TapHandler { onTapped: controls.visible = !controls.visible }
            }
            Label { anchors.centerIn: parent; color: "white"; text: root.player.errorString; visible: text.length > 0 }
            Rectangle {
                id: controls
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 10
                height: root.host.edition2 ? 106 : 54; radius: 12; color: "#ef18212c"
                RowLayout {
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                    anchors.leftMargin: root.host.edition2 ? 16 : 6; anchors.rightMargin: root.host.edition2 ? 16 : 13
                    height: root.host.edition2 ? 44 : 54; spacing: 10
                    Action { visible: !root.host.edition2; text: "‹  Theater"; surface: "transparent"; ink: "white"; onClicked: root.host.theaterBack() }
                    Action {
                        visible: !root.host.edition2
                        text: root.player.playing ? "Pause" : "Play"; ink: "white"; surface: "#354453"
                        enabled: root.host.videoAllowed
                        onClicked: root.player.playing ? root.player.pause() : root.player.play()
                    }
                    Label { text: root.host.duration(root.player.position); color: "white"; font.pixelSize: 13 }
                    MediaSlider {
                        id: seek; objectName: "videoSeek"; dark: true; scrub: true
                        Layout.fillWidth: true; implicitHeight: 44; Accessible.name: "Video position"
                        property real pendingPosition: -1
                        enabled: root.host.videoAllowed && root.player.seekable && root.player.duration > 0
                        Binding { target: seek; property: "value"; when: !seek.pressed; value: root.player.duration ? root.player.position / root.player.duration : 0 }
                        onMoved: {
                            if (pressed) pendingPosition = value
                            else if (enabled) root.player.position = Math.round(value * root.player.duration)
                        }
                        onPressedChanged: {
                            if (!pressed && enabled && screen.visible && pendingPosition >= 0)
                                root.player.position = Math.round(pendingPosition * root.player.duration)
                            pendingPosition = -1
                        }
                    }
                    Label { text: root.host.duration(root.player.duration); color: "#cfdae5"; font.pixelSize: 13 }
                }
                Item {
                    visible: root.host.edition2
                    anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                    anchors.leftMargin: 8; anchors.rightMargin: 8; anchors.bottomMargin: 6; height: 52
                    Action {
                        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                        text: "‹  Back"; surface: "transparent"; ink: "white"
                        onClicked: root.host.theaterBack()
                    }
                    MediaTransport {
                        id: videoPlayback; objectName: "videoPlaybackV2"; anchors.centerIn: parent
                        dark: true; primary: true; kind: root.player.playing ? "pause" : "play"
                        Accessible.name: root.player.playing ? "Pause video" : "Play video"
                        enabled: root.host.videoAllowed
                        onClicked: root.player.playing ? root.player.pause() : root.player.play()
                    }
                    MediaVolume {
                        id: videoVolume; sliderName: "videoVolumeV2"; dark: true
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(240, parent.width * 0.36)
                    }
                }
                Timer {
                    interval: 3200
                    running: screen.visible && controls.visible && root.player.playing
                             && !seek.pressed && !videoVolume.pressed && !videoPlayback.down
                    onTriggered: controls.visible = false
                }
            }
            onVisibleChanged: if (visible) controls.visible = true
            Connections {
                target: root.player
                function onPlayingChanged() { if (screen.visible && !root.player.playing) controls.visible = true }
            }
        }
    }
}
