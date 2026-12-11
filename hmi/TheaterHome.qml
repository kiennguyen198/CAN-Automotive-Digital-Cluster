import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: page
    readonly property var miniTrack: host.edition2 ? host.previewMediaTrack : host.selectedTrack
    required property var host
    required property var player
    property alias vehicleSlot: stage
    color: page.host.panel
    component LinkButton: Button {
        id: link
        flat: true
        implicitHeight: 42
        contentItem: Text {
            text: link.text; color: page.host.ink; opacity: link.enabled ? 1 : 0.5
            verticalAlignment: Text.AlignVCenter; horizontalAlignment: Text.AlignHCenter
            font.pixelSize: 15
        }
        background: Rectangle {
            radius: 7; color: link.down ? page.host.surface : "transparent"
            border.color: link.visualFocus ? page.host.accent : "transparent"
        }
    }

    component Tile: Button {
        id: tile
        property url logo
        property bool branded: false
        property real logoWidth: 0.76
        property color paper: page.host.panel
        property color ink: page.host.ink
        Layout.fillWidth: true; Layout.fillHeight: true
        Layout.preferredWidth: 1; Layout.preferredHeight: 1
        opacity: enabled ? 1 : 0.52
        scale: tile.down ? 0.965 : 1.0
        Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
        background: Rectangle {
            clip: true
            color: tile.down ? Qt.darker(tile.paper, 1.08) : tile.paper
            radius: tile.branded ? 18 : 11
            gradient: tile.branded ? brandGradient : null
            Gradient {
                id: brandGradient
                GradientStop { position: 0; color: page.host.night ? (tile.down ? "#222f3b" : "#283440") : (tile.down ? "#e7eaed" : "#fcfdfe") }
                GradientStop { position: 1; color: page.host.night ? (tile.down ? "#111921" : "#18212b") : (tile.down ? "#d1d7de" : "#e1e6eb") }
            }
            border.width: tile.visualFocus ? 2 : 1
            border.color: tile.visualFocus ? page.host.accent : tile.branded ? (page.host.night ? "#384654" : "#ced6df") : page.host.line
        }
        Accessible.name: tile.text
        contentItem: Item {
            Image {
                anchors.centerIn: parent
                width: parent.width * tile.logoWidth
                height: parent.height * 0.65
                source: page.visible ? tile.logo : ""
                fillMode: Image.PreserveAspectFit
                sourceSize.width: Math.max(1, Math.ceil(width * Screen.devicePixelRatio * 1.5))
                mipmap: true
            }
            Text {
                anchors.centerIn: parent
                visible: !String(tile.logo)
                text: tile.text; color: tile.ink
                font.pixelSize: 17; font.weight: Font.DemiBold
            }
        }
    }

    RowLayout {
        anchors.fill: parent; spacing: 0
        Rectangle {
            Layout.fillHeight: true; Layout.preferredWidth: page.width * 0.32
            color: page.host.edition2 ? (page.host.night ? "#0d131c" : "#e5ebf1") : page.host.surface
            ColumnLayout {
                anchors.fill: parent; anchors.margins: 16; spacing: 7
                LinkButton {
                    objectName: "closeTheater"; text: "Media"; implicitWidth: 104; implicitHeight: 44
                    onClicked: page.host.theaterBack()
                    background: Rectangle { radius: 22; color: parent.down ? page.host.line : page.host.panel; border.color: page.host.line }
                    contentItem: Item {
                        Row {
                            anchors.centerIn: parent; spacing: 4
                            HmiIcon { anchors.verticalCenter: parent.verticalCenter; kind: "return"; width: 18; height: 18; tint: page.host.ink }
                            Text { text: "Media"; color: page.host.ink; font.pixelSize: 15; font.weight: Font.Medium }
                        }
                    }
                }
                Row {
                    spacing: 10
                    Repeater {
                        model: ["P","R","N","D"]
                        Text { required property string modelData; text: modelData; font.pixelSize: 17; font.bold: page.host.telemetry.gear === modelData; color: font.bold ? page.host.ink : page.host.muted }
                    }
                    Text { visible: page.host.edition2; text: page.host.videoAllowed ? "  |   Parked" : "  |   No CAN"; color: page.host.muted; font.pixelSize: 14 }
                }
                Text { visible: !page.host.edition2; text: page.host.videoAllowed ? "Parked" : "Shift to Park to watch"; color: page.host.muted; font.pixelSize: 14 }
                Item { Layout.fillHeight: true }
                Item {
                    id: stage
                    Layout.fillWidth: true; Layout.preferredHeight: width * 0.60
                    Loader {
                        anchors.fill: parent
                        active: !page.host.edition2 && page.host.theaterOpen
                        asynchronous: true
                        sourceComponent: VehicleScene {
                            lowProfile: page.host.edition2
                            showRearPlate: page.host.edition2
                            signalAvailable: page.host.signalAvailable
                            doorOpen: page.host.telemetry.door; driverBeltWarning: page.host.telemetry.driverBeltWarning
                            passengerBeltWarning: page.host.telemetry.passengerBeltWarning
                            leftLamp: page.host.telltaleActive("left"); rightLamp: page.host.telltaleActive("right")
                            turnSide: 0; highBeam: page.host.telemetry.beam; lowBeam: page.host.telemetry.lowBeam
                            driveSpeed: 0; reverse: false; reverseAssist: false; allowOrbit: page.host.videoAllowed
                            warningInk: page.host.red; accentInk: page.host.accent; night: page.host.night
                        }
                    }
                }
                Item { Layout.fillHeight: true }
                Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: page.host.line }
                RowLayout {
                    Layout.fillWidth: true; spacing: 9
                    Rectangle {
                        Layout.preferredWidth: 45; Layout.preferredHeight: 45
                        color: page.host.surface; radius: 10
                        Image {
                            id: miniCover; anchors.fill: parent
                            source: page.visible ? page.miniTrack.artwork || "" : ""
                            fillMode: Image.PreserveAspectFit; asynchronous: true; mipmap: true
                        }
                        HmiIcon {
                            anchors.centerIn: parent; width: 21; height: 21
                            visible: miniCover.status !== Image.Ready
                            kind: page.host.radioPlaying ? "broadcast" : "music"; tint: page.host.muted
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 2
                        Text {
                            Layout.fillWidth: true; text: page.miniTrack.title || (page.host.edition2 ? "Spotify" : "No tracks")
                            font.pixelSize: 15; font.weight: Font.DemiBold; color: page.host.ink; elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true; text: page.miniTrack.artist || (page.host.edition2 ? "Music" : "Local library")
                            font.pixelSize: 13; color: page.host.muted; elide: Text.ElideRight
                        }
                    }
                }
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter; spacing: 8
                    Repeater {
                        model: ["previous", "play", "next"]
                        Button {
                            id: transport
                            required property string modelData
                            readonly property int current: Math.max(0, page.host.music.index)
                            readonly property string glyph: modelData === "play" && (page.host.edition2 ? page.miniTrack.playing : page.host.music.playing) ? "pause" : modelData
                            objectName: "theaterMusic_" + modelData
                            Accessible.name: glyph
                            Layout.preferredWidth: 52; Layout.preferredHeight: 45
                            enabled: page.host.edition2 ? !!page.miniTrack.title && !page.host.callFocus : modelData === "previous" ? current > 0 : modelData === "next" ? current + 1 < page.host.tracks.length : page.host.tracks.length > 0
                            background: Rectangle { radius: 9; color: transport.down || transport.visualFocus ? page.host.surface : "transparent" }
                            contentItem: Item {
                                HmiIcon {
                                    anchors.centerIn: parent; width: 24; height: 24
                                    kind: transport.glyph==="previous"?"skip-back":transport.glyph==="next"?"skip-forward":transport.glyph==="pause"?"bars":transport.glyph
                                    tint: transport.enabled ? page.host.ink : page.host.muted
                                }
                            }
                            onClicked: {
                                if (page.host.callFocus) return
                                if (page.host.radioPlaying) { page.host.islandAction(modelData, true); return }
                                page.player.stop()
                                if (page.host.edition2) page.host.islandAction(modelData, false)
                                else if (modelData === "play") dashboard.playback()
                                else dashboard.select(current + (modelData === "next" ? 1 : -1))
                            }
                        }
                    }
                }
            }
        }
        ColumnLayout {
            Layout.fillWidth: true; Layout.fillHeight: true
            Layout.margins: page.host.edition2 ? 12 : 20; spacing: 10
            RowLayout {
                Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                Text { text: page.host.clockText; color: page.host.muted; font.pixelSize: 15; font.weight: Font.DemiBold }
            }
            Item { visible: !page.host.edition2; Layout.fillHeight: true; Layout.maximumHeight: 12 }
            Item {
                visible: page.host.edition2; Layout.fillWidth: true; Layout.preferredHeight: 62
                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    opacity: page.host.callFocus ? 0 : 1
                    Behavior on opacity { NumberAnimation { duration: 90 } }
                    PorscheWordmark { anchors.horizontalCenter: parent.horizontalCenter; color: page.host.ink }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter; color: page.host.ink
                        text: "THEATER"; font.letterSpacing: 7; font.pixelSize: 29; font.weight: Font.Medium
                    }
                }
                LinkButton {
                    id: resumeLink; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    visible: page.host.pausedAt > 0 && !page.host.callFocus; objectName: "theaterResume"
                    text: "Resume  ›"; enabled: page.host.videoAllowed
                    onClicked: { page.host.videoFile = page.host.pausedFilm; page.host.playVideo() }
                }
            }
            Column {
                visible: !page.host.edition2
                Layout.alignment: Qt.AlignHCenter
                spacing: 9
                Image {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 142; height: 12
                    source: page.host.night ? "brands/porsche-wordmark-night.svg" : "brands/porsche-wordmark.svg"; fillMode: Image.PreserveAspectFit
                    sourceSize.width: Math.ceil(width * Screen.devicePixelRatio)
                    Accessible.name: "Porsche"
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "THEATER"; color: page.host.ink
                    font.pixelSize: 31; font.weight: Font.Medium; font.letterSpacing: page.host.edition2 ? 5 : 1.2
                }
            }
            Item { visible: !page.host.edition2; Layout.preferredHeight: 9 }
            GridLayout {
                columns: 3; rowSpacing: 10; columnSpacing: 10
                Layout.fillWidth: true; Layout.fillHeight: true
                Repeater {
                    readonly property var tiktok: ({
                        name: "TikTok", url: "https://www.tiktok.com/explore",
                        bg: page.host.panel, fg: "#8df3ed", logoWidth: 0.72
                    })
                    model: [
                        {
                            name: "Netflix", url: "https://www.netflix.com/",
                            bg: page.host.panel, fg: "#be1520", logoWidth: 0.74
                        },
                        page.host.edition2
                            ? {
                                name: "Apple TV", asset: "appletv", url: "https://tv.apple.com/", logoWidth: 0.58
                              }
                            : {name: "hulu", url: "https://www.hulu.com/", bg: "#132720", fg: "#57e49a", logoWidth: 0.6},
                        {
                            name: "Disney+", url: "https://www.disneyplus.com/",
                            bg: "#122651", fg: "#f0f4ff", logoWidth: 0.76
                        },
                        {
                            name: "YouTube", url: "https://m.youtube.com/",
                            bg: page.host.panel, fg: "#c52332", logoWidth: 0.78
                        },
                        page.host.edition2
                            ? tiktok
                            : {name: "Twitch", url: "https://m.twitch.tv/", bg: page.host.panel, fg: "#d6baff", logoWidth: 0.73},
                        page.host.edition2
                            ? {
                                name: "Prime Video", asset: "primevideo", url: "https://www.primevideo.com/", logoWidth: 0.80
                              }
                            : tiktok
                    ]
                    delegate: Tile {
                        required property var modelData
                        padding: page.host.edition2 ? 1 : 6
                        objectName: "service" + modelData.name
                        text: modelData.name
                        readonly property string assetName: modelData.asset || (modelData.name === "Disney+" ? "disneyplus" : modelData.name.toLowerCase())
                        branded: page.host.edition2
                        logoWidth: branded ? modelData.logoWidth : 0.76
                        paper: branded ? "#141920" : ["YouTube", "Netflix"].includes(modelData.name) ? "#ffffff" : modelData.bg
                        ink: modelData.fg || "#ffffff"
                        readonly property string logoVariant: page.host.night && (modelData.name === "TikTok" || (branded && modelData.name === "YouTube")) ? "-night"
                            : branded && !page.host.night && ["Apple TV", "Disney+", "Prime Video"].includes(modelData.name) ? "-day" : ""
                        logo: "brands/" + assetName + logoVariant + ".svg"
                        enabled: page.host.videoAllowed
                        onClicked: page.host.openTheaterService(modelData.name, modelData.url)
                    }
                }
            }
            RowLayout {
                visible: !page.host.edition2
                Layout.fillWidth: true; Layout.preferredHeight: 44; Layout.maximumHeight: 44
                spacing: 10
                Tile {
                    text: "Video library"; paper: "#223548"; ink: "white"
                    enabled: page.host.videoAllowed; onClicked: page.host.theaterView = "library"
                }
                Tile { text: "Music"; onClicked: page.host.mediaTab = 0 }
                Tile { text: "Radio"; onClicked: page.host.mediaTab = 1 }
            }
            LinkButton {
                id: libraryCard
                objectName: "theaterVideoLibrary"
                visible: page.host.edition2
                Layout.fillWidth: true; Layout.preferredHeight: 74
                enabled: page.host.videoAllowed
                text: "Video library"
                scale: down ? 0.985 : 1.0
                Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                contentItem: RowLayout {
                    spacing: 14
                    Rectangle {
                        Layout.preferredWidth: 138; Layout.fillHeight: true; Layout.margins: 4
                        radius: 7; clip: true; color: "#0f151d"
                        Image {
                            anchors.fill: parent
                            source: libraryCard.visible ? "edition2/video-library.png" : ""
                            asynchronous: true; fillMode: Image.PreserveAspectCrop; mipmap: true
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 2
                        Text {
                            Layout.fillWidth: true; text: libraryCard.text
                            color: page.host.ink; font.pixelSize: 16; font.weight: Font.DemiBold
                        }
                        Text {
                            Layout.fillWidth: true
                            text: "Offline cinema  ·  " + movieLibrary.length + (movieLibrary.length === 1 ? " film" : " films")
                            color: page.host.muted; font.pixelSize: 12
                        }
                    }
                    Rectangle {
                        Layout.rightMargin: 12
                        width: 28; height: 28; radius: 14
                        color: page.host.night ? "#1b222c" : "#d4dde6"
                        border.color: page.host.line
                        Text { anchors.centerIn: parent; text: "›"; color: page.host.ink; font.pixelSize: 19 }
                    }
                }
                background: Rectangle {
                    radius: 17
                    color: libraryCard.down ? Qt.lighter(page.host.surface, 1.12) : page.host.surface
                    border.color: libraryCard.visualFocus ? page.host.accent : page.host.line
                }
                onClicked: page.host.theaterView = "library"
            }
        }
    }
}
