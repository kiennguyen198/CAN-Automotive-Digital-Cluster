import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: page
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
        property url backgroundOverlay
        property bool fullTileArtwork: false
        property color paper: page.host.panel
        property color ink: page.host.ink
        Layout.fillWidth: true; Layout.fillHeight: true
        Layout.preferredWidth: 1; Layout.preferredHeight: 1
        opacity: enabled ? 1 : 0.52
        background: Rectangle {
            color: tile.down ? Qt.darker(tile.paper, 1.08) : tile.paper
            radius: 10
            border.color: tile.visualFocus ? page.host.accent : page.host.line
        }
        Accessible.name: tile.text
        contentItem: Item {
            Image {
                anchors.centerIn: parent
                width: tile.fullTileArtwork ? parent.width : parent.width * 0.76
                height: tile.fullTileArtwork ? parent.height : parent.height * 0.67
                source: page.visible ? tile.logo : ""
                fillMode: tile.fullTileArtwork ? Image.Stretch : Image.PreserveAspectFit
                sourceSize.width: tile.fullTileArtwork ? -1 : Math.max(1, Math.ceil(width * Screen.devicePixelRatio))
                mipmap: true
                Image {
                    anchors.fill: parent
                    source: page.visible ? tile.backgroundOverlay : ""
                    fillMode: Image.Stretch
                    mipmap: true
                }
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
            color: page.host.edition2 && page.host.night ? "#0e131a" : page.host.surface
            ColumnLayout {
                anchors.fill: parent; anchors.margins: 16; spacing: 7
                LinkButton { text: "‹   Media"; onClicked: page.host.theaterBack() }
                Row {
                    spacing: 10
                    Repeater {
                        model: ["P","R","N","D"]
                        Text { required property string modelData; text: modelData; font.pixelSize: 17; font.bold: page.host.telemetry.gear === modelData; color: font.bold ? page.host.ink : page.host.muted }
                    }
                    Text { visible: page.host.edition2; text: page.host.videoAllowed ? "  |   Parked" : ""; color: page.host.muted; font.pixelSize: 14 }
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
                        color: page.host.surface; radius: 3
                        Image {
                            id: miniCover; anchors.fill: parent
                            source: page.visible ? page.host.selectedTrack.artwork || "" : ""
                            fillMode: Image.PreserveAspectFit; asynchronous: true; mipmap: true
                        }
                        HmiIcon {
                            anchors.centerIn: parent; width: 21; height: 21
                            visible: miniCover.status !== Image.Ready
                            kind: "music"; tint: page.host.muted
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 2
                        Text {
                            Layout.fillWidth: true; text: page.host.selectedTrack.title || "No tracks"
                            font.pixelSize: 15; font.weight: Font.DemiBold; color: page.host.ink; elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true; text: page.host.selectedTrack.artist || "Local library"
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
                            readonly property string glyph: modelData === "play" && page.host.music.playing ? "pause" : modelData
                            objectName: "theaterMusic_" + modelData
                            Accessible.name: glyph
                            Layout.preferredWidth: 48; Layout.preferredHeight: 40
                            enabled: modelData === "previous" ? current > 0 : modelData === "next" ? current + 1 < page.host.tracks.length : page.host.tracks.length > 0
                            background: Rectangle { radius: 9; color: transport.down || transport.visualFocus ? page.host.surface : "transparent" }
                            contentItem: Item {
                                HmiIcon {
                                    anchors.centerIn: parent; width: 20; height: 20
                                    kind: transport.glyph; tint: transport.enabled ? page.host.ink : page.host.muted
                                }
                            }
                            onClicked: {
                                page.player.stop()
                                if (modelData === "play") dashboard.playback()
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
                Text { text: page.host.clockText; color: page.host.muted; font.pixelSize: 15 }
            }
            Item { visible: !page.host.edition2; Layout.fillHeight: true; Layout.maximumHeight: 12 }
            RowLayout {
                visible: page.host.edition2; Layout.fillWidth: true; Layout.preferredHeight: 63
                Column {
                    Layout.fillWidth: true; spacing: 5
                    Text { anchors.horizontalCenter: parent.horizontalCenter; color: page.host.ink; text: "P O R S C H E"; font.letterSpacing: 4; font.pixelSize: 14 }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; color: page.host.ink; text: "THEATER"; font.letterSpacing: 7; font.pixelSize: 30 }
                }
                Item {
                    Layout.preferredWidth: resumeLink.implicitWidth
                    Layout.preferredHeight: resumeLink.implicitHeight
                    LinkButton {
                        id: resumeLink; anchors.fill: parent; visible: page.host.pausedAt > 0
                        text: "Continue watching  ›"; enabled: page.host.videoAllowed
                        onClicked: { page.host.videoFile = page.host.pausedFilm; page.host.playVideo() }
                    }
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
                    model: [
                        {name:"Netflix", url:"https://www.netflix.com/", bg:page.host.panel, fg:"#be1520"},
                        {name:"hulu", url:"https://www.hulu.com/", bg:"#132720", fg:"#57e49a"},
                        {name:"Disney+", url:"https://www.disneyplus.com/", bg:"#122651", fg:"#f0f4ff"},
                        {name:"YouTube", url:"https://m.youtube.com/", bg:page.host.panel, fg:"#c52332", overlay:"edition2/youtube-background.svg"},
                        {name:"Twitch", url:"https://m.twitch.tv/", bg:page.host.panel, fg:"#d6baff", overlay:"edition2/twitch-background.svg"},
                        {name:"TikTok", url:"https://www.tiktok.com/", bg:page.host.panel, fg:"#8df3ed"}
                    ]
                    delegate: Tile {
                        required property var modelData
                        required property int index
                        padding: page.host.edition2 ? 1 : 6
                        objectName: "service" + modelData.name
                        text: modelData.name
                        readonly property string assetName: modelData.name === "Disney+" ? "disneyplus" : modelData.name.toLowerCase()
                        fullTileArtwork: page.host.edition2
                        backgroundOverlay: fullTileArtwork && modelData.overlay ? modelData.overlay : ""
                        paper: fullTileArtwork ? ["#330c13","#073725","#122651","#391217","#371c55","#171820"][index] : modelData.bg; ink: modelData.fg
                        logo: fullTileArtwork ? "edition2/" + assetName + ".png" : "brands/" + assetName + (page.host.night && ["TikTok", "YouTube"].includes(modelData.name) ? "-night" : "") + ".svg"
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
                    text: "Video library";  paper: "#223548"; ink: "white"
                    enabled: page.host.videoAllowed; onClicked: page.host.theaterView = "library"
                }
                Tile { text: "Music"; onClicked: page.host.mediaTab = 0 }
                Tile { text: "Radio"; onClicked: page.host.mediaTab = 1 }
            }
            LinkButton {
                id: libraryCard
                objectName: "theaterVideoLibrary"
                visible: page.host.edition2
                Layout.fillWidth: true; Layout.preferredHeight: 73
                enabled: page.host.videoAllowed
                text: "Video library"
                contentItem: RowLayout {
                    spacing: 14
                    Image { Layout.preferredWidth: 137; Layout.fillHeight: true; source: libraryCard.visible ? "edition2/video-library.png" : ""; asynchronous: true; fillMode: Image.PreserveAspectCrop; clip:true; mipmap:true }
                    Text { Layout.fillWidth:true; text:libraryCard.text; color:page.host.ink; font.pixelSize:16; font.weight:Font.DemiBold }
                    Text { text: "›"; color: page.host.muted; font.pixelSize: 23; Layout.rightMargin: 12 }
                }
                background: Rectangle { radius: 8; color: page.host.surface; border.color: page.host.line }
                onClicked: page.host.theaterView = "library"
            }
        }
    }
}

