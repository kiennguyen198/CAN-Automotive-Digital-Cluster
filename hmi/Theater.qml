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
    readonly property bool edgeToEdgeWeb: host.theaterView === "web" && (host.edition2 || ["YouTube", "TikTok"].includes(host.theaterServiceName))
    readonly property bool previewIsland: host.edition2
    readonly property bool textEntry: !!online.item && (online.item.searching || online.item.editingWeb)
    // Compile the web surface only while the app grid is in use.
    // No WebEngineView, network request, or account exists until the user picks a tile.
    property bool browserRequested: false
    readonly property Component browserTemplate: browserRequested
        ? Qt.createComponent(Qt.resolvedUrl("TheaterBrowser.qml"), Component.Asynchronous, root) : null
    function prepareBrowser() {
        if (visible && host && host.edition2 && host.videoAllowed && host.theaterView === "home")
            browserRequested = true
    }
    onVisibleChanged: if (visible) Qt.callLater(prepareBrowser)
    Component.onCompleted: if (visible) Qt.callLater(prepareBrowser)
    function leaveService() {
        if (webFullScreen) exitWebPresentation()
        if (appReturn.fromSaved && online.item) online.item.closeSearch()
        else if ((appReturn.fromTrailer || appReturn.fromProvider) && online.item) online.item.openTrailers()
        else host.theaterBack()
    }
    property bool webFullScreen: false
    property int previousVisibility: Window.Windowed
    function presentWeb(entering) {
        if (entering === webFullScreen) return
        if (entering) previousVisibility = host.visibility
        webFullScreen = entering
        host.visibility = entering ? Window.FullScreen : previousVisibility
    }
    function pauseForCall() {
        if (online.item) online.item.hold()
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
        anchors.margins: (root.edgeToEdgeWeb || root.webFullScreen || root.host.theaterView === "local" || root.host.theaterView === "home") ? 0 : 16
        spacing: root.webFullScreen ? 0 : 10
        RowLayout {
            visible: !root.edgeToEdgeWeb && !root.webFullScreen && root.host.theaterView !== "local" && root.host.theaterView !== "home"
            Layout.fillWidth: true
            Action { text: "‹  Back"; onClicked: { if (!online.item || !online.item.back()) root.host.theaterBack() } }
            Label { Layout.fillWidth: true; text: root.host.theaterView === "web" ? root.host.theaterServiceName : "Video library"; color: root.textInk; font.pixelSize: 23; font.weight: Font.DemiBold }
            Action { visible: online.active; text: "Theater"; onClicked: root.host.theaterBack() }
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
            sourceComponent: active ? root.browserTemplate : null
            onActiveChanged: {
                if (active) root.browserRequested = true
                else root.presentWeb(false)
            }
            onLoaded: {
                item.playbackAllowed = Qt.binding(() => online.active)
                item.presentationRequested.connect(root.presentWeb)
                item.host = root.host
                item.service = root.host.theaterServiceName
                item.presenting = Qt.binding(() => root.webFullScreen)
                item.address = root.host.theaterServiceUrl
                item.start()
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
                        visible: !root.previewIsland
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
    // Chromium can wait for the first response before mapping its Wayland surface.
    // Give immediate, cancellable feedback in the HMI, including during a cold start.
    Rectangle {
        id: external
        objectName: "kioskCurtain"
        anchors.fill: parent; z: 3
        visible: root.visible && root.host.theaterView === "home" && root.host.videoAllowed
                 && !root.host.callFocus && dashboard.kioskOpen
        color: "#0b0e14"
        MouseArea { anchors.fill: parent; onWheel: event => event.accepted = true }
        Column {
            anchors.centerIn: parent; spacing: 20
            Image {
                anchors.horizontalCenter: parent.horizontalCenter
                source: "brands/tiktok-night.svg"; width: 178; height: 58
                sourceSize.width: 260; fillMode: Image.PreserveAspectFit
            }
            Rectangle {
                width: 160; height: 3; radius: 2; color: "#282d36"
                anchors.horizontalCenter: parent.horizontalCenter
                Rectangle {
                    id: light; width: 54; height: parent.height; radius: 2; color: "#8df5e9"
                    SequentialAnimation on x {
                        running: external.visible && root.host.active
                        loops: Animation.Infinite
                        NumberAnimation { to: 106; duration: 810; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 0; duration: 810; easing.type: Easing.InOutSine }
                    }
                }
            }
        }
        Action {
            objectName: "cancelTikTok"
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom; anchors.bottomMargin: 28
            text: "Cancel"; surface: "#242931"; ink: "white"
            onClicked: dashboard.closeTikTok()
        }
    }
    ReturnIsland {
        id: appReturn
        slim: root.edgeToEdgeWeb
        readonly property bool fromTrailer: !!online.item && online.item.watchingTrailer
        sourceName: fromSaved ? "Saved" : fromTrailer ? "YouTube" : root.edgeToEdgeWeb ? root.host.theaterServiceName : "Video library"
        readonly property bool fromProvider: !!online.item && online.item.galleryFirst && online.item.showProvider && !online.item.trailers
        readonly property bool fromSaved: !!online.item && online.item.youtube && online.item.searching
        destination: fromSaved ? "YouTube" : fromTrailer || fromProvider ? "Trailers" : "Theater"
        enabled: !root.host.callFocus
        accent: ({"YouTube":"#ffa69e","Netflix":"#f19aab","Disney+":"#a8c8ff","Prime Video":"#96dce7","Apple TV":"#dfdbea"})[sourceName] || "#c9bdcf"
        visible: root.visible && root.previewIsland && root.host.videoAllowed
                 && (root.edgeToEdgeWeb || root.host.theaterView === "local")
        x: 6; y: 2; z: 2
        hasTools: root.edgeToEdgeWeb && !root.webFullScreen && !!online.item && online.item.browsing
        toolsWidth: dockRow.implicitWidth + 12
        onSavedRequested: if (online.item) online.item.openSaved()
        onReturnRequested: root.leaveService()
    }
    Item {
        id: edgeGrip
        objectName: "edgeGrip"
        visible: root.visible && root.edgeToEdgeWeb && !root.previewIsland
        x: 5; y: 4
        width: 64; height: 44
        property bool shown: false
        onVisibleChanged: shown = false
        function reveal() { shown = true; hide.restart() }
        Timer { id: hide; interval: 3400; onTriggered: {
            if (returnKey.down || cinemaDock.expanded || moreKey.down) restart()
            else edgeGrip.shown = false
        } }
        Rectangle {
            anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
            width: edgeGrip.shown ? returnKey.width + (cinemaDock.visible ? cinemaDock.width : 0) : 42
            height: edgeGrip.shown ? 44 : 8
            radius: height / 2
            color: "#ed161b22"; border.color: "#90abb4c0"
            Behavior on width { NumberAnimation { duration: 210; easing.type: Easing.OutCubic } }
            Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        }
        MouseArea {
            anchors.fill: parent
            enabled: !edgeGrip.shown
            property real sx
            onPressed: mouse => sx = mouse.x
            onPositionChanged: mouse => { if (pressed && mouse.x - sx > 18) edgeGrip.reveal() }
            onClicked: edgeGrip.reveal()
        }
    }
    Button {
        id: returnKey
        objectName: "leaveService"
        visible: edgeGrip.visible && opacity > 0
        enabled: edgeGrip.shown
        opacity: edgeGrip.shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 175 } }
        anchors.left: edgeGrip.left; anchors.top: edgeGrip.top
        width: 94; height: 44
        Accessible.name: "Back to Theater"
        background: Item {}
        contentItem: Text { text: "‹  Theater"; color: "white"; font.pixelSize: 15
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
        onClicked: {
            if (root.webFullScreen) root.exitWebPresentation()
            root.host.theaterBack()
        }
    }
    Item {
        id: cinemaDock
        visible: returnKey.visible && !root.webFullScreen
        opacity: returnKey.opacity
        enabled: edgeGrip.shown
        property bool expanded: false
        readonly property var browser: online.item
        onVisibleChanged: expanded = false
        function bump() {
            if (root.previewIsland) { appReturn.keepOpen(); return }
            expanded = true
            collapse.restart()
        }
        Timer { id: collapse; interval: 3400; onTriggered: { cinemaDock.expanded = false; edgeGrip.shown = false } }
        anchors.left: returnKey.right
        anchors.top: returnKey.top
        width: expanded ? dockRow.implicitWidth + 12 : 44
        height: 44
        Button {
            id: moreKey
            visible: !cinemaDock.expanded
            anchors.fill: parent
            Accessible.name: "Browser controls"
            background: Item {}
            contentItem: Text { text: "⋯"; color: "white"; font.pixelSize: 18; verticalAlignment: Text.AlignVCenter }
            onClicked: cinemaDock.bump()
            onPressAndHold: if (cinemaDock.browser) cinemaDock.browser.openSaved()
        }
        component DockKey: Button {
            id: dkey
            property bool accentPill: false
            property string symbol: ""
            implicitHeight: 42
            implicitWidth: symbol ? 50 : Math.max(48, buttonLabel.implicitWidth + 26)
            leftPadding: 11; rightPadding: 11
            opacity: enabled ? 1 : 0.38
            background: Rectangle {
                radius: 9
                color: dkey.down ? "#3b4959" : dkey.accentPill ? "#293544" : "transparent"
                border.width: dkey.visualFocus || dkey.accentPill ? 1 : 0
                border.color: dkey.visualFocus ? "white" : "#36ffffff"
            }
            contentItem: Item {
                Text {
                    id: buttonLabel
                    anchors.centerIn: parent
                    visible: !dkey.symbol
                    text: dkey.text
                    color: "white"
                    font.pixelSize: 14
                    font.weight: Font.Medium
                }
                HmiIcon {
                    anchors.centerIn: parent
                    visible: !!dkey.symbol
                    kind: dkey.symbol
                    width: 21; height: width
                    tint: kind === "star-fill" ? "#ffd675" : "#f7f8fb"
                }
            }
        }

        Row {
            id: dockRow
            parent: root.previewIsland ? appReturn.toolsHost : cinemaDock
            visible: root.previewIsland ? appReturn.toolsOpen : cinemaDock.expanded
            anchors.centerIn: parent
            spacing: 4

            DockKey {
                objectName: "browserBack"
                symbol: "browser-back"
                Accessible.name: "Previous page"
                enabled: !!cinemaDock.browser && cinemaDock.browser.browsing && cinemaDock.browser.canGoBack
                onClicked: { cinemaDock.bump(); cinemaDock.browser.back() }
            }
            DockKey {
                objectName: "browserHome"
                visible: !!cinemaDock.browser && !cinemaDock.browser.youtube && !cinemaDock.browser.watchingTrailer
                text: cinemaDock.browser && cinemaDock.browser.tiktok ? "Search" : "Home"
                onClicked: { cinemaDock.bump(); cinemaDock.browser.openServiceHome() }
            }
            DockKey {
                objectName: "browserSaved"
                visible: !!cinemaDock.browser && cinemaDock.browser.youtube && cinemaDock.browser.saves.length > 0
                         && cinemaDock.browser.firstPaintDone && !cinemaDock.browser.failed
                text: "Saved"
                onClicked: { cinemaDock.bump(); cinemaDock.browser.openSaved() }
            }
            DockKey {
                objectName: "browserTrailers"
                visible: !!cinemaDock.browser && cinemaDock.browser.hasTrailers && !cinemaDock.browser.watchingTrailer
                text: "Trailers"
                onClicked: { cinemaDock.bump(); cinemaDock.browser.openTrailers() }
            }
            DockKey {
                objectName: "browserLogin"
                visible: !!cinemaDock.browser && cinemaDock.browser.canOfferSignIn
                accentPill: true
                text: "Sign in"
                onClicked: { cinemaDock.bump(); cinemaDock.browser.openSignIn() }
            }
            DockKey {
                objectName: "browserSave"
                visible: !!cinemaDock.browser && !!cinemaDock.browser.mediaKey
                         && cinemaDock.browser.firstPaintDone && !cinemaDock.browser.failed
                symbol: cinemaDock.browser && cinemaDock.browser.currentSaved ? "star-fill" : "star"
                Accessible.name: cinemaDock.browser && cinemaDock.browser.currentSaved ? "Remove saved video" : "Save video"
                onClicked: { cinemaDock.bump(); cinemaDock.browser.toggleSaveCurrent() }
            }
            DockKey {
                visible: !!cinemaDock.browser && cinemaDock.browser.browsing
                objectName: "browserReload"
                symbol: "reload"
                Accessible.name: "Reload"
                onClicked: { cinemaDock.bump(); cinemaDock.browser.reloadPage() }
            }
        }
    }

}
