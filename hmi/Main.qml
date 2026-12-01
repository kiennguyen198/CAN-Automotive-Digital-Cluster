import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Basic as Basic
import QtQuick.Layouts
import QtQuick.Dialogs
import QtMultimedia
import QtCore as Core
import "edition2" as Edition

ApplicationWindow {
    id: main
    property bool edition2: false
    readonly property bool expandedVehicle: edition2 && !showGuidance
    width: 800
    height: 480
    visible: true
    visibility: windowed ? Window.Windowed : Window.FullScreen
    title: "CE437 · Infotainment"
    color: night ? "#0a101d" : "#eaf0f7"
    Shortcut { sequence: "Escape"; onActivated: theater.webFullScreen ? theater.exitWebPresentation() : main.theaterOpen ? main.theaterBack() : main.close() }

    property int page: 0
    property bool favoritesOnly: false
    property int mediaTab: 0
    Core.Settings {
        id: radioPrefs
        category: "Radio"
        property string last: "VOV Giao thông TP.HCM"
        property var favorites: []
        onFavoritesChanged: if (!favorites.length) main.favoritesOnly = false
    }
    readonly property var stations: [
        {name:"VOV Giao thông TP.HCM", url:"https://str.vov.gov.vn/vovlive/vovGTHCM.sdp_aac/playlist.m3u8"},
        {name:"VOV1 · Thời sự", url:"https://audio-lss.vov.vn/live/vov1.m3u8"},
        {name:"VOV3 · Âm nhạc", url:"https://audio-lss.vov.vn/live/vov3.m3u8"}
    ]
    function tuneRadio(station) {
        if (music.playing) dashboard.playback()
        radioPrefs.last = station.name
        mediaStream.source = station.url
        mediaStream.play()
    }
    property url videoFile: initialVideo
    readonly property bool videoAllowed: signalAvailable && telemetry.parked && telemetry.gear === "P" && telemetry.speed === 0
    readonly property bool theaterOpen: shownPage === 3 && mediaTab === 2
    property string theaterView: "home"
    property int lastAudioTab: 0
    property url theaterServiceUrl: "https://m.youtube.com/"
    property string theaterServiceName: "YouTube"
    function openTheaterService(name, address) {
        if (!theaterOpen || !videoAllowed) return
        if (music.playing) dashboard.playback()
        mediaStream.stop()
        theaterServiceName = name
        theaterServiceUrl = address
        theaterView = "web"
    }
    function theaterBack() {
        if (theaterView === "home") mediaTab = edition2 ? lastAudioTab : 0
        else { stopVideo(); theaterView = "home" }
    }
    property url pausedFilm
    property int pausedAt: 0
    property int seekAfterLoad: 0
    property bool expandedFromCluster: false
    onPageChanged: if (page !== 1 && expandedFromCluster) {
        expandedFromCluster = false
        if (driveMapLoader.item) driveMapLoader.item.routeOverview = false
    }
    readonly property bool showGuidance: signalAvailable && telemetry.gear === "D"
                                         && !!driveMapLoader.item && !!driveMapLoader.item.nextInstruction
    property bool videoSession: false
    property bool theaterAudio: false
    function playVideo() {
        if (!videoAllowed || !String(videoFile) || shownPage !== 3 || mediaTab !== 2) return
        if (music.playing) dashboard.playback()
        seekAfterLoad = String(pausedFilm) === String(videoFile) ? pausedAt : 0
        mediaStream.source = videoFile
        theaterView = "local"
        videoSession = true
        mediaStream.play()
    }
    function openParkedVideo() {
        page = 3
        mediaTab = 2
        playVideo()
    }
    function stopVideo() {
        if (videoSession) {
            if (mediaStream.position > 0 && mediaStream.mediaStatus !== MediaPlayer.EndOfMedia) {
                pausedFilm = mediaStream.source
                pausedAt = mediaStream.position
            }
            videoSession = false
            mediaStream.stop()
        }
    }
    onVideoAllowedChanged: {
        if (!videoAllowed && page === 3 && mediaTab === 2) {
            stopVideo()
            page = 0
            if (edition2) mediaTab = lastAudioTab
        }
    }
    onTheaterOpenChanged: if (!theaterOpen) { stopVideo(); theaterView = "home" }
    onMediaTabChanged: {
        if (mediaTab < 2) lastAudioTab = mediaTab
        stopVideo()
        theaterAudio = false
        mediaStream.stop()
        mediaStream.source = ""
        if (mediaTab === 1 && page === 3) tuneRadio(stations.find(s => s.name === radioPrefs.last) || stations[0])
    }
    Shortcut { sequence: "D"; enabled: localPreview; onActivated: dashboard.previewGear("D") }
    Shortcut { sequence: "P"; enabled: localPreview; onActivated: dashboard.previewGear("P") }
    Shortcut { sequence: "F1"; enabled: localPreview; autoRepeat: false; onActivated: dashboard.previewHazardKey() }
    MediaPlayer {
        id: mediaStream
        objectName: "mediaStream"
        audioOutput: AudioOutput { volume: dashboard.mediaVolume * (dashboard.guidanceSpeaking ? 0.25 : 1) }
        videoOutput: theater.output
        loops: 1
        onMediaStatusChanged: {
            if (main.videoSession && main.seekAfterLoad && seekable) {
                position = main.seekAfterLoad
                main.seekAfterLoad = 0
            }
            if (mediaStatus === MediaPlayer.EndOfMedia && main.videoSession) main.pausedAt = 0
        }
        onPlayingChanged: if (!mediaStream.playing) main.theaterAudio = false
    }
    FileDialog {
        id: chooseFilm
        title: "Select a video"
        nameFilters: ["Video files (*.mp4 *.m4v *.webm *.mkv *.mov)"]
        onAccepted: { main.videoFile = selectedFile; main.playVideo() }
    }
    readonly property int shownPage: reverseViewPinned ? 0 : page
    readonly property var telemetry: dashboard.state
    readonly property var music: dashboard.media
    readonly property var tracks: dashboard.tracks
    readonly property var library: dashboard.trackDetails
    readonly property var selectedTrack: library[Math.max(0, music.index)] || ({})
    readonly property bool night: telemetry.dark
    readonly property color ink: night ? "#edf2f6" : "#112632"
    readonly property color muted: night ? "#afbac5" : "#435968"
    readonly property color panel: night ? (edition2 ? "#151921" : "#111d2d") : "#ffffff"
    readonly property color surface: night ? (edition2 ? "#252b34" : "#1d3044") : "#e1ebf4"
    readonly property color accent: edition2 ? (night ? "#f0f1f2" : "#283744") : night ? "#7cdcf4" : "#005f91"
    readonly property color line: night ? (edition2 ? "#363c45" : "#2c4359") : "#c1cfdd"
    readonly property color green: night ? "#55e49a" : "#076747"
    readonly property color amber: night ? "#ffc66b" : "#8b4a00"
    readonly property color red: night ? "#ff8b91" : "#a32032"
    readonly property string routeSummary: driveMapLoader.item ? driveMapLoader.item.routeSummary : ""
    readonly property var screens: ["Dashboard", "Navigation", "Diagnostics", "Media", "Settings"]
    readonly property var icons: ["gauge", "route", "car", "music", "settings"]
    readonly property bool signalAvailable: telemetry.speed >= 0
    readonly property bool reverseAssist: signalAvailable && telemetry.ignition && telemetry.gear === "R"
    property bool lastKnownReverse: false
    readonly property bool reverseViewPinned: reverseAssist || (telemetry.signalInterrupted && lastKnownReverse)
    readonly property bool movingDoorWarning: signalAvailable && telemetry.doorWarning
    readonly property bool hazardActive: signalAvailable && telemetry.hazards
    readonly property bool beltWarning: telemetry.driverBeltWarning || telemetry.passengerBeltWarning
    readonly property string vehicleAlertKind: {
        if (!signalAvailable)
            return "connection"
        if (telemetry.door)
            return "door"
        if (beltWarning)
            return "seatbelt"
        if (hazardActive)
            return "hazards"
        return ""
    }
    readonly property bool vehicleWarning: vehicleAlertKind.length > 0
    readonly property color vehicleWarningInk: telemetry.doorWarning || vehicleAlertKind === "seatbelt"
                                               || vehicleAlertKind === "hazards" ? red : amber
    readonly property bool leftActive: signalAvailable && (hazardActive || telemetry.left)
    readonly property bool rightActive: signalAvailable && (hazardActive || telemetry.right)
    readonly property int signalMode: telemetry.speed < 0 ? 0 : telemetry.hazards ? 4
                                     : (telemetry.left ? 1 : 0) + (telemetry.right ? 2 : 0)
    property int previousSignalMode: 0
    property bool flashOn: true
    property string clockText: Qt.formatTime(new Date(), "HH:mm")
    readonly property bool parkedAndQuiet: signalAvailable && telemetry.parked
                                           && !hazardActive && !leftActive && !rightActive
    readonly property bool standbyRequested: parkedAndQuiet && telemetry.welcomeSupported && !telemetry.ignition
    readonly property bool welcomeRequested: parkedAndQuiet && telemetry.ignition && telemetry.welcomePhase > 0
    readonly property bool welcomeTurning: welcomeShowing && telemetry.welcomePhase === 5
    readonly property bool welcomePulse: welcomeShowing && (telemetry.welcomePhase === 1 || telemetry.welcomePhase === 3)
    readonly property bool welcomeSettling: welcomeShowing && telemetry.welcomePhase === 4
    readonly property int welcomeFadeDuration: 300
    property bool standbyShowing: false
    property bool welcomeShowing: false
    property bool welcomePlayed: false
    property bool presentationReady: false
    readonly property bool startOverlayVisible: standbyShowing || welcomeShowing

    background: Canvas {
        readonly property bool darkPalette: main.night
        onDarkPaletteChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            if (main.edition2) {
                const wash = ctx.createRadialGradient(width*0.31,height*0.32,2,width*0.42,height*0.40,width*0.77)
                wash.addColorStop(0, darkPalette ? "#1b2230" : "#fafbfd")
                wash.addColorStop(0.64, darkPalette ? "#101622" : "#edf0f3")
                wash.addColorStop(1, darkPalette ? "#0a0f18" : "#dee3e8")
                ctx.fillStyle = wash
                ctx.fillRect(0,0,width,height)
                return
            }
            const base = ctx.createLinearGradient(0, 0, width, height)
            base.addColorStop(0, darkPalette ? "#102133" : "#f7fbff")
            base.addColorStop(0.60, darkPalette ? "#0b1727" : "#e4edf6")
            base.addColorStop(1, darkPalette ? "#080f1a" : "#d7e3ee")
            ctx.fillStyle = base
            ctx.fillRect(0, 0, width, height)
            const light = ctx.createRadialGradient(width * 0.24, height * 0.42, 20,
                                                   width * 0.24, height * 0.42, height * 0.55)
            light.addColorStop(0, darkPalette ? "rgba(37,111,145,0.24)" : "rgba(158,182,204,0.28)")
            light.addColorStop(1, "rgba(0,0,0,0)")
            ctx.fillStyle = light
            ctx.fillRect(0, 0, width, height)
        }
    }

    onSignalModeChanged: {
        if (signalMode && signalMode !== previousSignalMode) {
            flashOn = true
            flashTimer.restart()
            dashboard.indicatorTick(true)
        } else if (!signalMode && previousSignalMode && flashOn) {
            dashboard.indicatorTick(false)
        }
        previousSignalMode = signalMode
    }

    onTelemetryChanged: if (telemetry && telemetry.speed >= 0) {
        lastKnownReverse = telemetry.ignition && telemetry.gear === "R"
        if (!telemetry.ignition)
            welcomePlayed = false
    }
    onMovingDoorWarningChanged: if (movingDoorWarning) dashboard.doorWarningSound()
    onStandbyRequestedChanged: {
        if (!presentationReady)
            return
        if (standbyRequested) {
            standbyTimer.interval = 1800
            standbyTimer.restart()
        } else {
            standbyTimer.stop()
            standbyShowing = false
        }
    }
    onWelcomeRequestedChanged: updateWelcome()
    onWelcomePulseChanged: if (welcomePulse) dashboard.locatorSound()
    onWelcomeSettlingChanged: if (welcomeSettling) speedometer.playStartupSweep()
    Component.onCompleted: {
        const available = stations.map(station => station.name)
        if (!available.includes(radioPrefs.last))
            radioPrefs.last = stations[0].name
        const favorites = radioPrefs.favorites.filter(name => available.includes(name))
        if (favorites.length !== radioPrefs.favorites.length)
            radioPrefs.favorites = favorites
        presentationReady = true
        if (standbyRequested)
            standbyTimer.restart()
        updateWelcome()
    }

    function updateWelcome() {
        if (!presentationReady)
            return
        if (!welcomeRequested) {
            welcomeShowing = false
            welcomeLimit.stop()
        } else if (!welcomePlayed) {
            welcomePlayed = true
            welcomeShowing = true
            page = 0
            welcomeLimit.restart()
        }
    }

    Timer {
        id: standbyTimer
        interval: 1800
        onTriggered: main.standbyShowing = main.standbyRequested
    }

    Timer {
        id: welcomeLimit
        interval: 2210
        onTriggered: main.welcomeShowing = false
    }

    Timer {
        id: flashTimer
        interval: 500
        repeat: true
        running: main.signalMode !== 0
        onTriggered: {
            main.flashOn = !main.flashOn
            dashboard.indicatorTick(main.flashOn)
        }
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: main.clockText = Qt.formatTime(new Date(), "HH:mm")
    }

    function duration(ms) {
        const seconds = Math.floor(ms / 1000)
        return Math.floor(seconds / 60) + ":" + ("0" + seconds % 60).slice(-2)
    }

    function telltaleActive(kind) {
        switch (kind) {
        case "left": return leftActive && flashOn
        case "right": return rightActive && flashOn
        case "hazards": return hazardActive && flashOn
        case "lowBeam": return signalAvailable && telemetry.lowBeam && !telemetry.beam
        case "seatbelt": return beltWarning
        default: return signalAvailable && telemetry[kind]
        }
    }

    component TelltaleIcon: Canvas {
        id: mark
        property string kind
        property color tint: main.muted
        onKindChanged: requestPaint()
        onTintChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            ctx.clearRect(0, 0, width, height)
            ctx.scale(width / 24, height / 24)
            ctx.strokeStyle = tint
            ctx.lineWidth = 1.8
            ctx.lineCap = "round"
            ctx.lineJoin = "round"
            ctx.beginPath()
            if (kind === "hazards") {
                ctx.moveTo(12, 4); ctx.lineTo(21, 19); ctx.lineTo(3, 19); ctx.closePath()
                ctx.moveTo(12, 9); ctx.lineTo(12, 13)
                ctx.moveTo(12, 16); ctx.lineTo(12, 16.2)
            } else if (kind === "beam" || kind === "lowBeam") {
                ctx.moveTo(12, 5); ctx.quadraticCurveTo(22, 5, 22, 12)
                ctx.quadraticCurveTo(22, 19, 12, 19); ctx.closePath()
                for (let y = 7; y <= 17; y += 5) {
                    ctx.moveTo(2, y + (kind === "lowBeam" ? 3 : 0)); ctx.lineTo(8, y)
                }
            } else if (kind === "door") {
                ctx.moveTo(5, 19); ctx.lineTo(7, 9); ctx.lineTo(14, 5)
                ctx.lineTo(19, 9); ctx.lineTo(19, 19); ctx.closePath()
                ctx.moveTo(13, 12); ctx.lineTo(16, 12)
            } else if (kind === "seatbelt") {
                ctx.moveTo(14.7, 5); ctx.arc(12, 5, 2.7, 0, Math.PI * 2)
                ctx.moveTo(6, 19); ctx.lineTo(7, 13); ctx.quadraticCurveTo(8, 10, 12, 10)
                ctx.quadraticCurveTo(16, 10, 17, 13); ctx.lineTo(18, 19)
                ctx.moveTo(16, 10); ctx.lineTo(8, 20); ctx.lineTo(17, 20)
            } else {
                if (kind === "right") {
                    ctx.translate(24, 0)
                    ctx.scale(-1, 1)
                }
                ctx.moveTo(1, 12)
                ctx.lineTo(11, 3)
                ctx.lineTo(11, 8)
                ctx.lineTo(23, 8)
                ctx.lineTo(23, 16)
                ctx.lineTo(11, 16)
                ctx.lineTo(11, 21)
                ctx.closePath()
                ctx.fillStyle = tint
                ctx.fill()
                return
            }
            ctx.stroke()
        }
    }

    component Caption: Label {
        color: main.muted
        font.pixelSize: 15
    }

    component Heading: Label {
        color: main.ink
        font.pixelSize: 24
        font.bold: true
    }

    component Panel: Rectangle {
        id: shell
        color: main.panel
        radius: 15
        border.color: main.line
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.lighter(shell.color, main.night ? 1.24 : 1.0) }
            GradientStop { position: 1; color: Qt.darker(shell.color, main.night ? 1.08 : 1.04) }
        }
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 10
            anchors.topMargin: 1
            height: 1
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 0.25; color: Qt.alpha(main.accent, main.night ? 0.28 : 0.17) }
                GradientStop { position: 0.72; color: Qt.alpha(main.accent, main.night ? 0.12 : 0.08) }
                GradientStop { position: 1; color: "transparent" }
            }
        }
    }

    component ClimateReading: Item {
        id: climate
        required property string kind
        required property string label
        required property int value
        required property string unit
        required property string alert
        readonly property bool temperature: kind === "temperature"
        readonly property bool available: value >= 0
        readonly property bool highlighted: alert.length > 0
        readonly property color indicatorInk: highlighted ? main.amber : main.accent
        property real attention: 0
        implicitHeight: 47
        onAlertChanged: {
            if (alert.length > 0 && visible)
                newAlert.restart()
            else {
                newAlert.stop()
                attention = 0
            }
        }
        SequentialAnimation {
            id: newAlert
            NumberAnimation { target: climate; property: "attention"; from: 0; to: 1; duration: 170; easing.type: Easing.OutQuad }
            NumberAnimation { target: climate; property: "attention"; to: 0; duration: 570; easing.type: Easing.OutCubic }
        }

        Rectangle {
            anchors.fill: parent
            radius: 8
            color: Qt.alpha(main.amber, (main.night ? 0.11 : 0.08) + climate.attention * 0.12)
            opacity: climate.highlighted ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 250 } }
        }
        RowLayout {
            anchors.left: parent.left
            anchors.leftMargin: 11
            anchors.verticalCenter: parent.verticalCenter
            spacing: 9
            Rectangle {
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                radius: 9
                color: Qt.alpha(climate.indicatorInk, climate.highlighted ? 0.16 : 0.07)
                HmiIcon {
                    anchors.centerIn: parent
                    width: 21
                    height: 21
                    kind: climate.kind
                    tint: climate.available ? climate.indicatorInk : main.muted
                }
            }
            ColumnLayout {
                spacing: -2
                Caption {
                    text: climate.label + (climate.alert === "high" ? " high" : climate.alert === "low" ? " low" : "")
                    color: climate.highlighted ? main.amber : main.muted
                    font.pixelSize: 13
                }
                Label {
                    text: climate.available ? climate.value + " " + climate.unit : "–"
                    color: climate.highlighted ? main.amber : main.ink
                    font.family: "Piboto"
                    font.pixelSize: 25
                    font.weight: Font.DemiBold
                }
            }
        }


    }

    component TouchButton: Basic.Button {
        id: button
        property bool selected: false
        implicitHeight: 48
        contentItem: Label {
            text: button.text
            color: button.selected && !main.edition2 ? (main.night ? "#071926" : "#ffffff") : main.ink
            opacity: button.enabled ? 1 : 0.48
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            font.pixelSize: 16
            font.bold: button.selected
            elide: Text.ElideRight
        }
        background: Rectangle {
            color: button.selected ? (main.edition2 ? (main.night ? "#404955" : "#c2ccd6") : main.accent) : button.down ? main.line : main.surface
            radius: 9
            border.color: button.activeFocus ? main.accent : main.line
        }
    }

    component Cover: Rectangle {
        id: cover
        required property string artwork
        radius: 4
        color: main.surface
        HmiIcon {
            anchors.centerIn: parent
            width: parent.width * 0.36; height: width
            kind: "music"; tint: main.muted
            visible: picture.status !== Image.Ready
        }
        Image {
            id: picture
            anchors.fill: parent
            source: cover.visible ? cover.artwork : ""
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            mipmap: true
        }
    }

    component Transport: Basic.Button {
        id: transport
        required property string kind
        property bool primaryAction: false
        Layout.preferredHeight: primaryAction ? 56 : 48
        Layout.preferredWidth: primaryAction ? 68 : 48
        Accessible.name: text
        opacity: enabled ? 1 : 0.35
        background: Rectangle {
            radius: 24
            color: transport.primaryAction ? main.accent : transport.down ? main.line : main.surface
            border.color: transport.visualFocus ? main.ink : "transparent"
        }
        contentItem: Item {
            HmiIcon {
                anchors.centerIn: parent
                width: 24; height: 24
                kind: transport.kind
                tint: transport.primaryAction ? (main.night ? "#102532" : "white") : main.ink
            }
        }
    }

    component TouchSlider: Slider {
        id: slider
        implicitHeight: 44
        background: Rectangle {
            x: slider.leftPadding
            y: (slider.height - height) / 2
            width: slider.availableWidth
            height: 4
            radius: 2
            color: main.line
            Rectangle {
                width: slider.visualPosition * parent.width
                height: parent.height
                radius: parent.radius
                color: slider.enabled ? main.accent : main.muted
            }
        }
        handle: Rectangle {
            x: slider.leftPadding + slider.visualPosition * (slider.availableWidth - width)
            y: (slider.height - height) / 2
            width: 15
            height: 15
            radius: width / 2
            color: slider.pressed ? main.accent : main.ink
            opacity: slider.enabled ? 1 : 0.5
            border.color: slider.activeFocus ? main.accent : "transparent"
        }
    }

    ColumnLayout {
        visible: !main.theaterOpen
        enabled: !main.startOverlayVisible
        anchors.fill: parent
        spacing: 0
        EditionHeader {
            host: main; visible: main.edition2; Layout.fillWidth: true
        }
        RowLayout {
            visible: !main.edition2 && main.shownPage !== 1
            Layout.fillWidth: true
            Layout.preferredHeight: main.shownPage === 3 ? 48 : 38
            Layout.leftMargin: 20
            Layout.rightMargin: 18
            spacing: 12
            Image {
                visible: main.edition2
                Layout.preferredWidth: 93; Layout.preferredHeight: 15
                source: main.night ? "brands/porsche-wordmark-night.svg" : "brands/porsche-wordmark.svg"
                fillMode: Image.PreserveAspectFit
            }
            Heading {
                text: main.edition2 ? main.screens[main.shownPage].toUpperCase() : main.shownPage === 0 ? "Cockpit" : main.screens[main.shownPage]
                font.letterSpacing: main.edition2 ? 3 : 0
                font.weight: main.edition2 ? Font.Medium : Font.Bold
                color: main.ink
                font.pixelSize: 17
                Layout.fillWidth: true
            }
            TouchButton {
                visible: main.videoAllowed && main.pausedAt > 0 && main.shownPage === 0
                text: "Resume video"
                Layout.preferredHeight: 34
                onClicked: { main.videoFile = main.pausedFilm; main.openParkedVideo() }
            }
            TouchButton {
                visible: main.theaterAudio
                text: "Stop film audio"
                Layout.preferredHeight: 34
                onClicked: mediaStream.stop()
            }
            Repeater {
                model: main.shownPage === 3 ? ["Music", "Radio", "Theater"] : []
                TouchButton {
                    required property int index
                    required property string modelData
                    text: modelData
                    selected: main.mediaTab === index
                    enabled: !main.edition2 || index !== 2 || main.videoAllowed
                    Layout.preferredWidth: 76
                    Layout.preferredHeight: 44
                    onClicked: main.mediaTab = index
                }
            }
            Rectangle {
                visible: !main.edition2 || !main.signalAvailable
                Layout.preferredWidth: 7
                Layout.preferredHeight: 7
                radius: 3.5
                color: !main.signalAvailable ? main.amber : main.green
            }
            Caption {
                visible: !main.edition2 || !main.signalAvailable
                text: main.telemetry.status
                color: !main.signalAvailable ? main.amber : main.muted
                font.pixelSize: 15
            }
            Rectangle {
                Layout.preferredWidth: 1
                Layout.preferredHeight: 19
                color: main.line
            }
            Caption { text: main.clockText; font.pixelSize: 17; color: main.ink }
        }
        Rectangle { visible: main.edition2 || main.shownPage !== 1; Layout.fillWidth: true; Layout.preferredHeight: 1; color: main.line }

        StackLayout {
            currentIndex: main.edition2 && main.shownPage >= 3 ? main.shownPage + 2 : main.shownPage
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.leftMargin: main.shownPage === 1 ? 0 : 10
            Layout.rightMargin: main.shownPage === 1 ? 0 : 10
            Layout.topMargin: main.shownPage === 1 ? 0 : main.edition2 ? 6 : 12
            Layout.bottomMargin: main.shownPage === 1 ? 0 : 15
            RowLayout {
                spacing: 12

                Item {
                    id: cluster
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredWidth: main.edition2 ? 358 : 368

                    SpeedGauge {
                        id: speedometer
                        roundDial: main.edition2
                        objectName: "speedometer"
                        anchors.fill: parent
                        anchors.topMargin: main.edition2 ? 23 : 27
                        speed: main.telemetry.speed
                        gear: main.telemetry.gear
                        night: main.night
                        accent: main.accent
                        foreground: main.ink
                        muted: main.muted
                        startupSweepAllowed: main.parkedAndQuiet && main.telemetry.ignition && main.shownPage === 0
                        startupSweepDelay: main.welcomeFadeDuration
                    }
                    Repeater {
                        model: [
                            { name: "Left", kind: "left", slot: -3, label: "Left turn signal", color: main.green },
                            { name: "LowBeam", kind: "lowBeam", slot: -2, label: "Low beams", color: main.green },
                            { name: "Beam", kind: "beam", slot: -1, label: "High beams", color: main.night ? "#82b5ff" : "#004a9c" },
                            { name: "Hazard", kind: "hazards", slot: 0, label: "Hazard lights", color: main.red },
                            { name: "Door", kind: "door", label: "Door open",
                              slot: 1, color: main.telemetry.doorWarning ? main.red : main.amber },
                            { name: "Seatbelt", kind: "seatbelt", slot: 2, label: "Seat belt unfastened", color: main.red },
                            { name: "Right", kind: "right", slot: 3, label: "Right turn signal", color: main.green }
                        ]

                        delegate: Item {
                            required property var modelData
                            width: 30
                            height: 25
                            y: main.edition2 ? -3 : 0
                            x: (cluster.width - width) / 2
                               + modelData.slot * Math.min(41, (cluster.width - width) / 6)
                            TelltaleIcon {
                                objectName: "cluster" + modelData.name
                                anchors.fill: parent
                                kind: modelData.kind
                                tint: modelData.color
                                visible: main.telltaleActive(modelData.kind)
                                Accessible.name: modelData.label
                            }
                        }
                    }
                }

                ColumnLayout {
                    Layout.preferredWidth: 428
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 10

                    Rectangle {
                        visible: main.showGuidance
                        objectName: "turnCard"
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.min(190, cluster.height * 0.51)
                        radius: 12; clip: true; color: main.edition2 ? main.panel : "#07594e"
                        property var nav: driveMapLoader.item
                        RowLayout {
                            id: turnBanner
                            visible: main.showGuidance && !main.edition2
                            z: 1
                            anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
                            anchors.margins: main.edition2 ? 12 : 6; anchors.rightMargin: main.edition2 ? Math.max(12,parent.width-224) : 6; height: 51; spacing: 10
                            ManeuverArrow {
                                Layout.preferredWidth: 48; Layout.preferredHeight: 45
                                direction: driveMapLoader.item ? driveMapLoader.item.turnDirection : 0
                            }
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 0
                                Label { text: driveMapLoader.item ? driveMapLoader.item.turnDistance : ""; color: "white"; font.pixelSize: 26; font.bold: true }
                                Label {
                                    Layout.fillWidth: true; elide: Text.ElideRight
                                    text: driveMapLoader.item ? driveMapLoader.item.nextInstruction.replace(/^.*? onto /i,"") : ""
                                    color: "white"; font.pixelSize: 16
                                }
                            }
                        }
                        Item {
                            id: miniMapSlot
                            anchors { top: main.edition2 ? parent.top : turnBanner.bottom; topMargin: main.edition2 ? 0 : 8; bottom: parent.bottom; left: parent.left; right: parent.right }
                        }
                        Edition.TurnCue {
                            visible: main.edition2 && main.showGuidance; z: 1
                            navigation: driveMapLoader.item; compact: true
                            x: 7; y: 7; width: Math.min(parent.width * 0.55, implicitWidth)
                        }
                        TapHandler { onTapped: { if (driveMapLoader.item) { main.expandedFromCluster = true; driveMapLoader.item.routeOverview = true; main.page = 1 } } }
                    }
                    Panel {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        objectName: "vehicleHero"
                        clip: true
                        border.color: main.telemetry.doorWarning ? main.red : main.line

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 1
                            radius: 14
                            gradient: Gradient {
                                GradientStop { position: 0; color: main.night ? (main.edition2 ? "#1b2632" : "#152a3d") : "#f4f9fd" }
                                GradientStop { position: 0.58; color: main.night ? (main.edition2 ? "#14202c" : "#102236") : "#e6eff8" }
                                GradientStop { position: 1; color: main.night ? (main.edition2 ? "#101318" : "#0b1827") : "#d4e1ee" }
                            }
                        }

                        Canvas {
                            anchors.fill: parent
                            anchors.margins: 2
                            readonly property bool darkPalette: main.night
                            readonly property real lightX: main.edition2 ? vehicleStage.x + vehicleStage.width*0.52 : width*0.53
                            readonly property real lightY: main.edition2 ? vehicleStage.y + vehicleStage.height*0.42 : height*0.42
                            readonly property real floorY: main.edition2 ? vehicleStage.y + vehicleStage.height*0.78 : height*0.72
                            onLightXChanged: requestPaint()
                            onLightYChanged: requestPaint()
                            onFloorYChanged: requestPaint()
                            onDarkPaletteChanged: requestPaint()
                            onWidthChanged: requestPaint()
                            onHeightChanged: requestPaint()
                            onPaint: {
                                const ctx = getContext("2d")
                                ctx.reset()
                                ctx.clearRect(0, 0, width, height)
                                const x = lightX
                                const y = lightY
                                const wash = ctx.createRadialGradient(x, y, 8, x, y, width * 0.47)
                                wash.addColorStop(0, darkPalette ? "rgba(81,164,207,0.30)" : "rgba(255,255,255,0.91)")
                                wash.addColorStop(0.59, darkPalette ? "rgba(37,106,140,0.18)" : "rgba(255,255,255,0.33)")
                                wash.addColorStop(1, "rgba(0,0,0,0)")
                                ctx.fillStyle = wash
                                ctx.fillRect(0, 0, width, height)
                                // A broad pool of reflected light anchors the car to the floor.
                                ctx.save()
                                ctx.translate(main.edition2 ? lightX : width * 0.52, floorY)
                                ctx.scale(1, 0.22)
                                const r = width * 0.55
                                const floor = ctx.createRadialGradient(0, 0, 0, 0, 0, r)
                                floor.addColorStop(0, darkPalette ? "rgba(111,147,162,0.27)" : "rgba(122,152,171,0.28)")
                                floor.addColorStop(1, "rgba(111,149,166,0)")
                                ctx.fillStyle = floor
                                ctx.fillRect(-r, -r, 2*r, 2*r)
                                ctx.restore()
                            }
                        }

                        Item { id: cockpitCarSlot; anchors.fill: parent }
                        VehicleScene {
                            id: vehicleStage
                            readonly property bool inTheater: main.edition2 && main.theaterOpen && main.theaterView === "home" && !!theater.vehicleSlot
                            parent: inTheater ? theater.vehicleSlot : cockpitCarSlot
                            objectName: "vehicleScene"
                            anchors.fill: parent
                            anchors.topMargin: inTheater ? 0 : main.expandedVehicle ? 12 : main.showGuidance ? 2 : 40
                            // Reserve the alert row before its text appears so the car stays in place.
                            anchors.bottomMargin: inTheater ? 0 : main.expandedVehicle ? 100 : main.showGuidance ? 31 : 38
                            anchors.leftMargin: inTheater ? 0 : 8
                            anchors.rightMargin: inTheater ? 0 : main.edition2 && !main.expandedVehicle ? 108 : 8
                            lowProfile: main.edition2
                            keepCarInFrame: true
                            showRearPlate: main.edition2
                            signalAvailable: main.signalAvailable
                            doorOpen: main.signalAvailable && main.telemetry.door
                            driverBeltWarning: main.telemetry.driverBeltWarning
                            passengerBeltWarning: main.telemetry.passengerBeltWarning
                            leftLamp: main.telltaleActive("left")
                            rightLamp: main.telltaleActive("right")
                            turnSide: main.leftActive === main.rightActive ? 0 : main.leftActive ? 1 : -1
                            highBeam: main.telltaleActive("beam")
                            lowBeam: main.telltaleActive("lowBeam")
                            driveSpeed: main.signalAvailable ? main.telemetry.speed : 0
                            reverse: main.telemetry.gear === "R"
                            reverseAssist: main.reverseAssist
                            allowOrbit: main.signalAvailable && main.telemetry.parked && main.telemetry.speed === 0
                            warningInk: main.red
                            accentInk: main.accent
                            night: main.night
                        }

                        Rectangle {
                            visible: main.edition2
                            x: main.expandedVehicle ? 16 : parent.width - 112
                            y: main.expandedVehicle ? parent.height - 56 : parent.height * 0.16
                            width: main.expandedVehicle ? parent.width - 32 : 1
                            height: main.expandedVehicle ? 1 : parent.height * 0.68
                            color: main.line
                        }
                        Grid {
                            visible: main.edition2
                            columns: main.expandedVehicle ? 2 : 1
                            spacing: main.expandedVehicle ? 0 : 12
                            x: main.expandedVehicle ? (parent.width - width) / 2 : parent.width - width - 10
                            y: main.expandedVehicle ? parent.height - 28 - height / 2 : (parent.height - height) / 2 - (main.vehicleWarning ? 10 : 0)
                            Repeater {
                                model: ["temperature", "humidity"]
                                Item {
                                    id: sensor
                                    required property string modelData
                                    required property int index
                                    readonly property bool temperature: modelData === "temperature"
                                    readonly property int value: temperature ? main.telemetry.temperature : main.telemetry.humidity
                                    readonly property bool alert: temperature ? main.telemetry.temperatureAlert : main.telemetry.humidityAlert
                                    width: main.expandedVehicle ? Math.max(100,(vehicleStage.width - 16) / 2) : reading.implicitWidth
                                    height: reading.implicitHeight
                                    Rectangle {
                                        visible: main.expandedVehicle && index === 1
                                        width: 1; height: 26; anchors.verticalCenter: parent.verticalCenter
                                        color: main.line
                                    }
                                    Row {
                                        id: reading
                                        anchors.centerIn: parent
                                        spacing: main.expandedVehicle ? 12 : 7
                                        HmiIcon {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 20; height: 24; kind: sensor.modelData
                                            tint: sensor.alert ? main.amber : main.muted
                                        }
                                        Column {
                                            Label {
                                                visible: main.expandedVehicle
                                                text: sensor.temperature ? "Temperature" : "Humidity"
                                                color: main.muted; font.pixelSize: 12
                                            }
                                            Row {
                                                spacing: 3
                                                Label {
                                                    id: readingValue
                                                    text: sensor.value >= 0 ? sensor.value : "–"
                                                    color: sensor.alert ? main.amber : main.ink
                                                    font.pixelSize: main.expandedVehicle ? 21 : 20
                                                    font.weight: Font.DemiBold; font.features: ({"tnum":1})
                                                }
                                                Label {
                                                    anchors.baseline: readingValue.baseline
                                                    visible: sensor.value >= 0; text: sensor.temperature ? "°C" : "%"
                                                    font.pixelSize: 13; color: sensor.alert ? main.amber : main.muted
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        RowLayout {
                            visible: !main.edition2 && !main.showGuidance
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 16
                            anchors.rightMargin: 8
                            anchors.topMargin: 4
                            height: 44
                            spacing: 8
                            Image {
                                Layout.preferredWidth: 106; Layout.preferredHeight: 12
                                fillMode: Image.PreserveAspectFit; mipmap: true
                                source: main.night ? "brands/porsche-wordmark-night.svg" : "brands/porsche-wordmark.svg"
                                Accessible.name: "Porsche"
                            }
                            Item { Layout.fillWidth: true }
                            Caption { text: "911"; font.italic: true; font.weight: Font.DemiBold; font.pixelSize: 20; Layout.rightMargin: 8 }
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.margins: main.showGuidance ? 5 : 10
                            anchors.bottomMargin: main.expandedVehicle ? 61 : anchors.margins
                            visible: !main.edition2 || main.vehicleWarning || main.reverseAssist || main.leftActive || main.rightActive
                            height: main.showGuidance ? 28 : 36
                            radius: 8
                            color: main.vehicleWarning ? Qt.alpha(main.vehicleWarningInk, main.night ? 0.15 : 0.11) : "transparent"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: main.vehicleWarning ? 9 : 6
                                anchors.rightMargin: 8
                                spacing: 6
                                TelltaleIcon {
                                    visible: main.vehicleWarning
                                    kind: main.vehicleAlertKind === "connection" ? "hazards" : main.vehicleAlertKind
                                    tint: main.vehicleWarningInk
                                    Layout.preferredWidth: 22
                                    Layout.preferredHeight: 22
                                    Accessible.ignored: true
                                }
                                Heading {
                                    objectName: "vehicleAlert"
                                    Layout.fillWidth: true
                                    font.pixelSize: main.vehicleWarning ? 18 : 16
                                    font.weight: main.vehicleWarning ? Font.DemiBold : Font.Medium
                                    elide: Text.ElideRight
                                    color: main.vehicleWarning ? main.vehicleWarningInk
                                           : main.leftActive || main.rightActive ? main.green : main.ink
                                    text: main.vehicleAlertKind === "connection"
                                          ? (main.telemetry.signalInterrupted ? "Vehicle signal lost" : "Waiting for vehicle data")
                                          : main.vehicleAlertKind === "door" ? (main.telemetry.doorWarning ? "Door open while moving" : "Door open")
                                          : main.telemetry.driverBeltWarning && main.telemetry.passengerBeltWarning
                                            ? "Fasten both front seat belts"
                                          : main.telemetry.driverBeltWarning ? "Fasten driver seat belt"
                                          : main.telemetry.passengerBeltWarning ? "Fasten passenger seat belt"
                                          : main.hazardActive ? "Hazard lights on"
                                          : main.reverseAssist ? "Reverse · Reversing light on"
                                          : main.leftActive && main.rightActive ? "Both turn signals on"
                                          : main.leftActive ? "Left turn signal on"
                                          : main.rightActive ? "Right turn signal on"
                                          : !main.telemetry.ignition ? "Ignition off"
                                          : main.telemetry.parked ? "Parked"
                                          : main.telemetry.gear === "N" ? "Neutral"
                                          : main.telemetry.speed > 0 ? "Driving" : "Ready to drive"
                                }
                            }
                        }
                    }

                    Panel {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 65
                        visible: !main.edition2 && !main.showGuidance
                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 9
                            ClimateReading {
                                objectName: "temperatureReading"
                                Layout.fillWidth: true; Layout.preferredWidth: 1
                                kind: "temperature"; label: "Temperature"; value: main.telemetry.temperature; unit: "°C"
                                alert: main.telemetry.temperatureAlert
                            }
                            Rectangle { Layout.preferredWidth: 1; Layout.preferredHeight: 32; color: main.line }
                            ClimateReading {
                                objectName: "humidityReading"
                                Layout.fillWidth: true; Layout.preferredWidth: 1
                                kind: "humidity"; label: "Humidity"; value: main.telemetry.humidity; unit: "%"
                                alert: main.telemetry.humidityAlert
                            }
                        }
                    }

                }
            }

            Item {
                id: navigationPage
                Loader {
                    id: driveMapLoader
                    parent: main.shownPage === 0 && main.showGuidance ? miniMapSlot : navigationPage
                    visible: true
                    objectName: "driveMapLoader"
                    anchors.fill: parent
                    active: true
                    Component.onCompleted: setSource("DriveMap.qml", {
                        "edition2": main.edition2,
                        "gpsDevice": gpsPort,
                        "tileHost": mapTileHost, "routingHost": mapRoutingHost
                    })
                    onLoaded: {
                        item.compact = Qt.binding(() => driveMapLoader.parent === miniMapSlot)
                        item.night = Qt.binding(() => main.night)
                        item.gear = Qt.binding(() => main.signalAvailable ? main.telemetry.gear : "")
                    }
                    Connections {
                        target: driveMapLoader.item
                        function onGuidanceRequested(phrase) { dashboard.speakGuidance(phrase) }
                        function onCancelSpeech() { dashboard.stopGuidance() }
                    }
                    onVisibleChanged: {
                        if (visible)
                            active = true
                    }
                }
                Caption {
                    anchors.centerIn: parent
                    visible: driveMapLoader.status === Loader.Error
                    text: "Map unavailable"
                }
                TouchButton {
                    objectName: "backToCluster"
                    z: 2
                    visible: main.expandedFromCluster
                    anchors.top: parent.top; anchors.right: parent.right
                    anchors.rightMargin: 78; anchors.topMargin: 14
                    height: 46
                    text: main.edition2 ? "‹  Dashboard" : "‹  Cockpit"
                    onClicked: main.page = 0
                }
            }

            RowLayout {
                spacing: 12
                Panel {
                    Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredWidth: 460
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 18
                        spacing: 12
                        Heading { text: "Lights and signals" }
                        Caption { text: !main.signalAvailable ? "Waiting for vehicle connection" : main.videoAllowed ? "ECU controls" : "Shift to Park to test lights" }
                        TouchButton {
                            text: "High beams" + (main.signalAvailable ? (main.telemetry.beam ? " · On" : " · Off") : "")
                            selected: main.signalAvailable && main.telemetry.beam
                            enabled: !main.telemetry.pending && main.videoAllowed
                            Layout.fillWidth: true
                            Layout.preferredHeight: 62
                            onClicked: dashboard.control(2)
                        }
                        Item { Layout.fillHeight: true }
                    }
                }
                Panel {
                    Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredWidth: 310
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 18
                        spacing: 12
                        TouchButton { text: "‹  Settings"; onClicked: main.page = 4 }
                        Heading { text: "Command status" }
                        Caption {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: main.telemetry.feedback || "No commands sent"
                            color: main.telemetry.pending ? main.amber : main.ink
                        }
                        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: main.line }
                        Caption { text: "Ignition · " + (main.signalAvailable ? (main.telemetry.ignition ? "On" : "Off") : "–") }
                        Caption { text: "Door · " + (main.signalAvailable ? (main.telemetry.door ? "Open" : "Closed") : "–") }
                        Item { Layout.fillHeight: true }
                    }
                }
            }

            StackLayout {
                currentIndex: main.mediaTab
                RowLayout {
                    spacing: 12
                    Panel {
                    Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredWidth: 460
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 17
                        spacing: 8
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 12
                            border.color: main.line
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: main.edition2 ? main.surface : main.night ? "#193244" : "#cde5eb" }
                                GradientStop { position: 1; color: main.edition2 ? main.panel : main.night ? "#141d32" : "#e6ecf7" }
                            }
                            RowLayout {
                                anchors.fill: parent; anchors.margins: 14
                                spacing: 15
                                Cover {
                                    Layout.preferredWidth: Math.min(120, parent.height - 6)
                                    Layout.preferredHeight: Layout.preferredWidth
                                    artwork: main.selectedTrack.artwork || ""
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 4
                                    Caption {
                                        text: main.music.playing ? "Now playing" : main.music.index < 0 ? "Ready to play" : "Paused"
                                        color: main.muted
                                        font.pixelSize: 13
                                    }
                                    Heading {
                                        Layout.fillWidth: true
                                        font.pixelSize: 23
                                        wrapMode: Text.Wrap
                                        maximumLineCount: 2
                                        elide: Text.ElideRight
                                        text: main.selectedTrack.title || "No tracks"
                                    }
                                    Caption {
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        text: main.selectedTrack.artist || "Local library"
                                    }
                                    Basic.Button {
                                        id: storeLink
                                        visible: !!main.selectedTrack.store
                                        text: "Apple Music preview ↗"
                                        Accessible.name: "Open full song on Apple Music"
                                        leftPadding: 0; rightPadding: 0
                                        implicitHeight: 38
                                        contentItem: Text { text: storeLink.text; color: main.accent; verticalAlignment: Text.AlignVCenter; font.pixelSize: 14 }
                                        background: Rectangle { color: "transparent"; border.color: storeLink.visualFocus ? main.accent : "transparent" }
                                        onClicked: Qt.openUrlExternally(main.selectedTrack.store)
                                    }
                                }
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            Caption { text: main.duration(main.music.position) }
                            TouchSlider {
                                id: playhead
                                property real dragPosition: -1
                                Layout.fillWidth: true
                                enabled: main.music.duration > 0
                                onPressedChanged: {
                                    if (!pressed && dragPosition >= 0) {
                                        dashboard.seek(dragPosition)
                                        dragPosition = -1
                                    }
                                }
                                onMoved: {
                                    if (pressed)
                                        dragPosition = value
                                    else if (enabled)
                                        dashboard.seek(value)
                                }
                                Binding {
                                    target: playhead
                                    property: "value"
                                    when: !playhead.pressed
                                    restoreMode: Binding.RestoreNone
                                    value: main.music.duration ? main.music.position / main.music.duration : 0
                                }
                            }
                            Caption { text: main.duration(main.music.duration) }
                        }
                        RowLayout {
                            Layout.alignment: Qt.AlignHCenter
                            spacing: 15
                            Transport {
                                text: "Previous"
                                kind: "previous"
                                enabled: main.music.index > 0
                                onClicked: dashboard.select(main.music.index - 1)
                            }
                            Transport {
                                objectName: "musicPlayback"
                                text: main.music.playing ? "Pause" : "Play"
                                kind: main.music.playing ? "pause" : "play"
                                enabled: main.tracks.length > 0
                                primaryAction: true
                                onClicked: dashboard.playback()
                            }
                            Transport {
                                text: "Next"
                                kind: "next"
                                enabled: main.music.index + 1 < main.tracks.length
                                onClicked: dashboard.select(main.music.index + 1)
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            Caption { text: "Volume" }
                            TouchSlider { Layout.fillWidth: true; value: dashboard.mediaVolume; onMoved: dashboard.volume(value) }
                        }
                    }
                }
                Panel {
                    Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredWidth: 295
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 14
                        spacing: 9
                        Heading { text: main.edition2 ? "UP NEXT" : "Play queue"; font.pixelSize: main.edition2 ? 15 : 24; font.letterSpacing: main.edition2 ? 2 : 0 }
                        Caption {
                            visible: main.music.error.length > 0 || main.tracks.length === 0
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: main.music.error || "Add tracks to the Music folder and reopen the app."
                        }
                        ListView {
                            id: playlist
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            model: main.library
                            spacing: 5
                            ScrollBar.vertical: ScrollBar {}
                            delegate: Basic.Button {
                                id: entry
                                required property int index
                                required property var modelData
                                readonly property bool current: index === main.music.index
                                width: playlist.width
                                height: 66
                                padding: 8
                                text: modelData.title
                                Accessible.name: modelData.title + " " + modelData.artist
                                background: Rectangle {
                                    radius: 8
                                    color: entry.current ? Qt.alpha(main.accent, main.night ? 0.13 : 0.10) : entry.down ? main.surface : "transparent"
                                    border.color: entry.visualFocus ? main.accent : "transparent"
                                }
                                contentItem: RowLayout {
                                    spacing: 10
                                    Cover { Layout.preferredWidth: 45; Layout.preferredHeight: 45; artwork: entry.modelData.artwork }
                                    ColumnLayout {
                                        spacing: 2
                                        Layout.fillWidth: true
                                        Label {
                                            Layout.fillWidth: true
                                            text: entry.text; elide: Text.ElideRight
                                            wrapMode: Text.Wrap; maximumLineCount: 2
                                            color: entry.current ? main.accent : main.ink
                                            font.pixelSize: 16; font.weight: Font.DemiBold
                                        }
                                        Caption {
                                            Layout.fillWidth: true
                                            text: entry.modelData.artist || "Local file"; elide: Text.ElideRight
                                            font.pixelSize: 13
                                        }
                                    }
                                }
                                onClicked: dashboard.select(index)
                            }
                        }
                    }
                }
            }

                Panel {
                    ColumnLayout {
                        visible: !main.edition2
                        anchors.fill: parent; anchors.margins: 22; spacing: 12
                        RowLayout {
                            Layout.fillWidth: true
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 1
                                Caption { text: mediaStream.playing ? "On air" : mediaStream.mediaStatus === MediaPlayer.LoadingMedia ? "Connecting" : "Internet radio" }
                                Heading { Layout.fillWidth: true; elide: Text.ElideRight; text: radioPrefs.last }
                            }
                            TouchButton {
                                objectName: "radioFavorites"
                                enabled: radioPrefs.favorites.length > 0
                                selected: main.favoritesOnly
                                text: "Favorites  ·  " + radioPrefs.favorites.length
                                onClicked: main.favoritesOnly = !main.favoritesOnly
                            }
                        }
                        ListView {
                            Layout.fillWidth: true; Layout.fillHeight: true
                            clip: true; spacing: 4
                            model: main.favoritesOnly && radioPrefs.favorites.length ? main.stations.filter(s => radioPrefs.favorites.includes(s.name)) : main.stations
                            delegate: RowLayout {
                                required property var modelData
                                width: ListView.view.width; height: 45
                                TouchButton {
                                    Layout.fillWidth: true; Layout.fillHeight: true
                                    selected: mediaStream.playing && String(mediaStream.source) === modelData.url
                                    text: (selected ? "■   " : "▶   ") + modelData.name
                                    onClicked: selected ? mediaStream.stop() : main.tuneRadio(modelData)
                                }
                                TouchButton {
                                    Layout.preferredWidth: 48; Layout.fillHeight: true
                                    selected: radioPrefs.favorites.includes(modelData.name)
                                    text: selected ? "★" : "☆"
                                    Accessible.name: (selected ? "Remove favorite " : "Favorite ") + modelData.name
                                    onClicked: radioPrefs.favorites = selected ? radioPrefs.favorites.filter(n => n !== modelData.name) : radioPrefs.favorites.concat([modelData.name])
                                }
                            }
                        }
                        Caption { text: mediaStream.errorString; visible: text.length > 0; Layout.fillWidth: true; wrapMode: Text.Wrap }
                    }
                }
                Item {}
            }
            RowLayout {
                spacing: 12
                Panel {
                    Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredWidth: 4
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 18; spacing: 10
                        Heading { text: main.edition2 ? "DISPLAY & AUDIO" : "Display & audio"; font.pixelSize: main.edition2 ? 16 : 24; font.letterSpacing: main.edition2 ? 2 : 0 }
                        Caption { text: "Appearance" }
                        RowLayout {
                            Layout.fillWidth: true
                            Repeater {
                                model: ["Light", "Dark"]
                                TouchButton {
                                    required property int index
                                    required property string modelData
                                    objectName: index ? "darkTheme" : "lightTheme"
                                    Layout.fillWidth: true; Layout.preferredWidth: 1
                                    text: modelData
                                    selected: main.night === (index === 1)
                                    onClicked: if (!selected) dashboard.toggleTheme()
                                }
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            Caption { text: "Media volume"; Layout.fillWidth: true }
                            Heading { text: Math.round(dashboard.mediaVolume * 100) + "%" }
                        }
                        TouchSlider { Layout.fillWidth: true; value: dashboard.mediaVolume; onMoved: dashboard.volume(value) }
                        TouchButton {
                            objectName: "voiceSetting"
                            Layout.fillWidth: true
                            enabled: !!driveMapLoader.item
                            selected: enabled && !driveMapLoader.item.muted
                            text: "Navigation voice   ·   " + (selected ? "On" : "Off")
                            onClicked: driveMapLoader.item.muted = !driveMapLoader.item.muted
                        }
                        Item { Layout.fillHeight: true }
                    }
                }
                Panel {
                    Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredWidth: 3
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 18; spacing: 12
                        Heading { text: main.edition2 ? "CONNECTIONS" : "Connections"; font.pixelSize: main.edition2 ? 16 : 24; font.letterSpacing: main.edition2 ? 2 : 0 }
                        Caption { text: "Vehicle data" }
                        Heading { text: main.telemetry.status; Layout.fillWidth: true; wrapMode: Text.Wrap }
                        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: main.line }
                        Caption { text: "GPS" }
                        Heading { text: driveMapLoader.item && driveMapLoader.item.vehiclePosition.isValid ? "Position acquired" : gpsPort ? "Waiting for position" : "Not configured" }
                        Item { Layout.fillHeight: true }
                        TouchButton { objectName: "openDiagnostics"; Layout.fillWidth: true; text: "Diagnostics"; onClicked: main.page = 2 }
                    }
                }
            }

            Loader {
                active: main.edition2 && main.shownPage===3
                sourceComponent: EditionMedia { host: main; player: mediaStream; prefs: radioPrefs }
            }
            Loader {
                active: main.edition2 && main.shownPage===4
                sourceComponent: EditionSettings { host: main; navigation: driveMapLoader.item }
            }
        }

        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: main.line }
        RowLayout {
            Layout.leftMargin: 8
            Layout.rightMargin: 8
            Layout.topMargin: 4
            Layout.bottomMargin: 5
            spacing: 7
            Repeater {
                model: [0, 1, 3, 4]
                delegate: Basic.Button {
                    id: tab
                    required property int modelData
                    objectName: "nav" + main.screens[modelData]
                    readonly property bool selected: main.shownPage === modelData || (modelData === 4 && main.shownPage === 2)
                    readonly property string detail: modelData === 1 && main.shownPage !== 1 ? main.routeSummary
                        : modelData !== 3 ? ""
                        : main.mediaTab === 1 && mediaStream.playing ? radioPrefs.last
                        : main.music.playing && main.music.index >= 0 ? (main.tracks[main.music.index] || "") : ""
                    enabled: !main.reverseViewPinned
                    text: main.screens[modelData]
                    implicitHeight: 49
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    onClicked: main.page = modelData
                    background: Rectangle {
                        radius: 10
                        border.color: tab.visualFocus ? main.accent : "transparent"
                        color: main.edition2 && !tab.down ? "transparent" : tab.selected && !main.edition2 ? Qt.alpha(main.accent, main.night ? 0.12 : 0.09)
                              : tab.down || tab.hovered ? main.surface : "transparent"
                        Rectangle {
                            anchors.bottom: parent.bottom
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: main.edition2 ? parent.width * 0.78 : 36
                            height: 3
                            radius: 1
                            color: main.accent
                            visible: tab.selected
                        }
                    }
                    contentItem: Item {
                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 8
                            HmiIcon {
                                kind: main.icons[tab.modelData]
                                tint: main.edition2 ? main.ink : tab.selected ? main.accent : main.muted
                                Layout.preferredWidth: 25
                                Layout.preferredHeight: 25
                            }
                            Column {
                                spacing: 1
                                Label {
                                    text: tab.text
                                    color: main.edition2 || tab.selected ? main.ink : main.muted
                                    font.pixelSize: 15
                                    font.weight: Font.Medium
                                }
                                Label {
                                    visible: !main.edition2 && tab.detail.length > 0
                                    width: Math.min(implicitWidth, Math.max(48, tab.width - 46))
                                    text: tab.detail
                                    elide: Text.ElideRight
                                    color: main.accent
                                    font.pixelSize: 11
                                }
                            }
                        }
                    }
                }
            }
            Basic.Button {
                id: hazardSwitch
                objectName: "hazardControl"
                Layout.preferredWidth: 52
                Layout.preferredHeight: 48
                enabled: main.signalAvailable && !main.telemetry.pending
                Accessible.name: main.hazardActive ? "Turn hazard lights off" : "Turn hazard lights on"
                onClicked: dashboard.control(1)
                background: Rectangle {
                    radius: 10
                    color: main.hazardActive ? (main.night ? "#712932" : "#ffdbdc") : main.edition2 ? "transparent" : main.surface
                    border.color: hazardSwitch.visualFocus ? main.accent : main.hazardActive ? main.red : main.edition2 ? "transparent" : main.line
                }
                contentItem: Item {
                    TelltaleIcon {
                        anchors.centerIn: parent
                        width: 26; height: 24
                        kind: "hazards"
                        tint: main.red
                        opacity: main.signalAvailable ? 1 : 0.45
                    }
                }
            }
        }
    }

    Rectangle {
        id: welcomeOverlay
        anchors.fill: parent
        z: 2
        visible: main.startOverlayVisible
        color: "#080d16"
        clip: true
        readonly property int artFadeDuration: 100
        opacity: main.welcomeSettling ? 0 : 1
        Behavior on opacity {
            enabled: main.welcomeShowing
            SequentialAnimation {
                PauseAnimation { duration: welcomeOverlay.artFadeDuration }
                NumberAnimation {
                    duration: main.welcomeFadeDuration - welcomeOverlay.artFadeDuration
                    easing.type: Easing.InOutSine
                }
            }
        }

        Item {
            anchors.fill: parent
            opacity: main.welcomeSettling ? 0 : 1
            Behavior on opacity {
                enabled: main.welcomeShowing
                NumberAnimation { duration: welcomeOverlay.artFadeDuration }
            }

            Image {
                id: welcomeBody
                anchors.fill: parent
                source: "WelcomePorsche.png"
                fillMode: Image.PreserveAspectCrop
            }

            Item {
                id: welcomeTurn
                objectName: "welcomeTurn"
                anchors.centerIn: parent
                width: Math.max(parent.width, parent.height * 5 / 3)
                height: width * 3 / 5
                property real framePosition: 0
                readonly property int columns: 5
                readonly property int frameCount: 48
                readonly property int currentFrame: Math.min(frameCount - 1, Math.floor(framePosition))
                readonly property real imageScale: width / 960
                visible: main.welcomeTurning
                onVisibleChanged: {
                    if (visible)
                        turnFrames.restart()
                    else
                        turnFrames.stop()
                }
                NumberAnimation on framePosition {
                    id: turnFrames
                    from: 0
                    to: welcomeTurn.frameCount
                    duration: 960
                    running: false
                }
                Item {
                    id: turnCrop
                    // The atlas stores the car region at native resolution over the same background.
                    x: 110 * welcomeTurn.imageScale
                    y: 108 * welcomeTurn.imageScale
                    width: 810 * welcomeTurn.imageScale
                    height: 408 * welcomeTurn.imageScale
                    clip: true
                    Image {
                        id: welcomeAtlas
                        source: "WelcomePorscheTurn.png"
                        width: turnCrop.width * welcomeTurn.columns
                        height: turnCrop.height * Math.ceil(welcomeTurn.frameCount / welcomeTurn.columns)
                        x: -(welcomeTurn.currentFrame % welcomeTurn.columns) * turnCrop.width
                        y: -Math.floor(welcomeTurn.currentFrame / welcomeTurn.columns) * turnCrop.height
                    }
                }
            }

            Image {
                id: welcomeFlash
                anchors.fill: parent
                source: "WelcomePorscheFlash.png"
                fillMode: welcomeBody.fillMode
                visible: main.welcomePulse
            }
        }

        Canvas {
            anchors.fill: parent
            opacity: main.welcomeShowing ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: 95 } }
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                ctx.fillStyle = "#080d16"
                ctx.fillRect(0, 0, width, height)
                const glow = ctx.createRadialGradient(width / 2, height * 0.44, 0,
                                                      width / 2, height * 0.44, height * 0.69)
                glow.addColorStop(0, "#192c41")
                glow.addColorStop(0.46, "#101c2d")
                glow.addColorStop(1, "#080d16")
                ctx.fillStyle = glow
                ctx.fillRect(0, 0, width, height)
            }
        }

        Column {
            anchors.centerIn: parent
            enabled: main.standbyShowing
            visible: opacity > 0
            opacity: main.standbyShowing ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 120 } }
            spacing: 26

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: main.clockText
                color: "#e9f0f6"
                font.pixelSize: 64
                font.weight: Font.ExtraLight
                font.letterSpacing: 2
            }
            Basic.Button {
                id: standbyPowerButton
                objectName: "wakeDisplay"
                anchors.horizontalCenter: parent.horizontalCenter
                width: 60
                height: 60
                hoverEnabled: true
                Accessible.name: "Start vehicle"
                enabled: main.standbyRequested && !main.telemetry.pending
                background: Rectangle {
                    radius: width / 2
                    gradient: Gradient {
                        GradientStop { position: 0; color: standbyPowerButton.down ? "#294760" : "#23384d" }
                        GradientStop { position: 1; color: "#111d2c" }
                    }
                    border.width: standbyPowerButton.visualFocus ? 2 : 1
                    border.color: standbyPowerButton.visualFocus ? "#8bdfed" : "#405d73"
                }
                contentItem: Item {
                    HmiIcon {
                        anchors.centerIn: parent
                        width: 25
                        height: 25
                        kind: "power"
                        tint: standbyPowerButton.down ? "#dbf8ff" : "#a6dbe9"
                    }
                }
                onClicked: dashboard.control(3)
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: (main.telemetry.feedback || "").startsWith("Start")
                text: main.telemetry.feedback
                color: "#afbac5"
            }
        }
    }
    Theater {
        id: theater
        anchors.fill: parent
        visible: main.theaterOpen
        host: main
        player: mediaStream
        onBrowse: chooseFilm.open()
    }

}
