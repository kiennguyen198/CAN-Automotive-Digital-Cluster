import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic as Basic
import QtMultimedia

Item {
    id: media
    required property var host
    required property var player
    required property var prefs
    readonly property bool radio: host.lastAudioTab === 1
    readonly property var station: host.stations.find(s => s.name === prefs.last) || host.stations[0]
    readonly property int currentIndex: host.music.index
    readonly property var track: host.library[Math.max(0, currentIndex)] || ({})
    readonly property color accent: host.night ? "#a3ccf2" : "#235f97"
    readonly property bool live: radio && player.playing && player.mediaStatus !== MediaPlayer.StalledMedia
                                 && (player.mediaStatus === MediaPlayer.BufferedMedia || player.position > 0)
    readonly property string radioStatus: player.errorString ? "Stream unavailable" : live ? "●  LIVE" : player.playing ? "Connecting…" : "Internet radio"
    component Copy: Text {
        color: media.host.ink; font.pixelSize: 15
        elide: Text.ElideRight; verticalAlignment: Text.AlignVCenter
    }
    component Art: Rectangle {
        id: art
        required property string url
        color: media.host.surface; radius: 7; clip: true
        HmiIcon { visible: cover.status !== Image.Ready; anchors.centerIn: parent; width: Math.min(45,parent.width*0.4); height: width; kind: "music"; tint: media.host.muted }
        Image {
            id: cover; anchors.fill: parent; source: art.url; asynchronous: true
            fillMode: Image.PreserveAspectCrop
            sourceSize: art.width > 80 ? Qt.size(300,300) : Qt.size(88,88)
        }
    }
    component Transport: MediaTransport { dark: media.host.night }

    RowLayout {
        anchors.fill: parent; anchors.margins: media.radio ? 1 : 4; spacing: 12
        Rectangle {
            visible: media.radio; Layout.preferredWidth: 365; Layout.fillHeight: true; Layout.fillWidth: true
            radius: 9; border.color: "#592331"
            gradient: Gradient {
                GradientStop { position: 0; color: "#400c19" }
                GradientStop { position: 0.55; color: "#200911" }
                GradientStop { position: 1; color: "#350a15" }
            }
            ColumnLayout {
                anchors.fill: parent; anchors.margins: 10; spacing: 4
                Item {
                    Layout.fillWidth: true; Layout.fillHeight: true
                    Image { anchors.fill: parent; source: media.radio ? "edition2/vov.png" : ""; fillMode: Image.Stretch; mipmap: true }
                }
                Copy { Layout.alignment: Qt.AlignHCenter; text: media.radioStatus; color: "#ffcbd3"; font.pixelSize: 12 }
                Copy { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; text: media.station.name; color: "white"; font.pixelSize: 19; font.weight: Font.DemiBold }
                Transport {
                    objectName: "radioPlaybackV2"; primary: true; dark: true
                    Layout.alignment: Qt.AlignHCenter | Qt.AlignBottom
                    kind: media.player.playing ? "stop" : "play"
                    Accessible.name: media.player.playing ? "Stop live radio" : "Play live radio"
                    onClicked: media.player.playing ? media.player.stop() : media.host.tuneRadio(media.station)
                }
            }
        }
        Rectangle {
            visible: !media.radio
            Layout.preferredWidth: 421; Layout.fillWidth: true; Layout.fillHeight: true
            color: media.host.panel; border.color: media.host.line; radius: 14
            ColumnLayout {
                anchors.fill: parent; anchors.margins: 18; spacing: 4
                RowLayout {
                    Layout.fillWidth: true; Layout.fillHeight: true; spacing: 16
                    Item {
                        readonly property real side: Math.max(64, Math.min(160,media.width*0.195,media.height-154))
                        Layout.preferredWidth: side; Layout.preferredHeight: side
                        Art { anchors.fill: parent; url: media.track.artwork || "" }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 5
                        Copy {
                            Layout.fillWidth: true; color: media.accent; font.pixelSize: 13; font.weight: Font.DemiBold
                            text: media.host.music.playing ? "Now playing" : media.currentIndex >= 0 ? "Paused" : "Ready to play"
                        }
                        Copy {
                            Layout.fillWidth: true; font.pixelSize: 24; font.weight: Font.DemiBold
                            wrapMode: Text.Wrap; maximumLineCount: 3
                            text: media.track.title || "No tracks"
                        }
                        Copy {
                            Layout.fillWidth: true; color: media.host.muted
                            text: media.track.artist || "Local library"
                        }
                        Basic.Button {
                            visible: !!media.track.store; text: "Apple Music ↗"; Accessible.name: "Open in Apple Music"
                            leftPadding: 0; implicitHeight: 36
                            contentItem: Copy { text: parent.text; font.pixelSize: 12; color: media.host.muted }
                            background: Rectangle { color: "transparent"; border.color: parent.visualFocus ? media.accent : "transparent" }
                            onClicked: Qt.openUrlExternally(media.track.store)
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true; spacing: 7
                    Copy { text: media.host.duration(media.host.music.position); font.pixelSize: 12; color: media.host.muted }
                    MediaSlider {
                        id: seek; dark: media.host.night; scrub: true; implicitHeight: 40
                        Accessible.name: "Track position"; Layout.fillWidth: true; enabled: media.host.music.duration>0
                        Binding { target: seek; property: "value"; when: !seek.pressed; value: media.host.music.duration ? media.host.music.position / media.host.music.duration : 0 }
                        onMoved: dashboard.seek(value)
                    }
                    Copy { text: media.host.music.duration>0 ? media.host.duration(media.host.music.duration) : "–:––"; font.pixelSize: 12; color: media.host.muted }
                }
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter | Qt.AlignBottom; spacing: 14
                    Transport { objectName: "musicPreviousV2"; kind: "previous"; Accessible.name: "Previous"; enabled: media.currentIndex>0; onClicked: dashboard.select(media.currentIndex-1) }
                    Transport {
                        objectName: "musicPlaybackV2"; primary: true
                        kind: media.host.music.playing ? "pause" : "play"
                        enabled: media.host.library.length>0; Accessible.name: kind==="play" ? "Play" : "Pause"
                        onClicked: dashboard.playback()
                    }
                    Transport { objectName: "musicNextV2"; kind: "next"; Accessible.name: "Next"; enabled: media.currentIndex+1<media.host.library.length; onClicked: dashboard.select(media.currentIndex+1) }
                }
            }
        }
        ColumnLayout {
            Layout.preferredWidth: media.radio ? 390 : 289; Layout.fillWidth: true; Layout.fillHeight: true; spacing: media.radio ? 5 : 4
            RowLayout {
                Layout.fillWidth: true; Layout.preferredHeight: 39
                Copy { Layout.fillWidth: true; text: media.radio ? "STATIONS" : "Library"; font.pixelSize: media.radio ? 13 : 19; font.letterSpacing: media.radio ? 3 : 0; font.weight: Font.DemiBold }
                Basic.Button {
                    id: filter; visible: media.radio; enabled: media.prefs.favorites.length>0
                    text: "☆   Favorites"; Accessible.name: "Filter favorite stations"; implicitHeight: 40
                    onClicked: media.host.favoritesOnly=!media.host.favoritesOnly
                    contentItem: Copy { text: filter.text; font.pixelSize: 13; color: media.host.favoritesOnly ? media.accent : media.host.muted; horizontalAlignment: Text.AlignHCenter }
                    background: Rectangle { anchors.fill: parent; anchors.margins: 4; radius: 7; color: media.host.favoritesOnly ? media.host.surface : "transparent"; border.color: filter.visualFocus ? media.accent : media.host.line }
                }
            }
            ListView {
                id: list; Layout.fillWidth: true; Layout.fillHeight: true; clip: true; spacing: media.radio ? 8 : 3
                reuseItems: true; boundsBehavior: Flickable.StopAtBounds
                model: media.radio ? (media.host.favoritesOnly ? media.host.stations.filter(s=>media.prefs.favorites.includes(s.name)) : media.host.stations) : media.host.library
                delegate: Rectangle {
                    id: entry
                    required property var modelData
                    required property int index
                    readonly property bool current: media.radio ? modelData.name===media.station.name : index===media.currentIndex
                    width: list.width; height: media.radio ? Math.max(58,Math.min(79,(list.height-18)/3)) : 55; radius: 8
                    color: media.radio ? (current ? (media.host.night ? "#381722" : "#f5dce3") : media.host.panel) : current ? media.host.surface : "transparent"
                    border.color: media.radio ? media.host.line : "transparent"
                    Basic.Button {
                        id: pick; anchors.fill: parent; anchors.rightMargin: media.radio ? 44 : 0
                        padding: 6; Accessible.name: media.radio ? entry.modelData.name || "" : entry.modelData.title || ""
                        background: Rectangle { radius: 8; color: pick.down ? media.host.surface : "transparent"; border.color: pick.visualFocus ? media.accent : "transparent" }
                        onClicked: media.radio ? media.host.tuneRadio(entry.modelData) : dashboard.select(entry.index)
                        contentItem: RowLayout {
                            spacing: 10
                            Art { visible: !media.radio; Layout.preferredWidth: 40; Layout.preferredHeight: 40; url: entry.modelData.artwork || "" }
                            Rectangle {
                                visible: media.radio; Layout.preferredWidth: 46; Layout.preferredHeight: 42; radius: 6; color: "#e9ebee"
                                Copy { anchors.centerIn: parent; text: (entry.modelData.name || "").split(" ")[0]; color: "#aa182a"; font.pixelSize: 14; font.bold: true; font.italic: true }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 1
                                Copy { Layout.fillWidth: true; text: media.radio ? entry.modelData.name || "" : entry.modelData.title || ""; font.pixelSize: 15; font.weight: Font.DemiBold; maximumLineCount: 2; wrapMode: Text.Wrap }
                                Copy { visible: !media.radio && !!entry.modelData.artist; Layout.fillWidth: true; text: entry.modelData.artist || ""; color: media.host.muted; font.pixelSize: 12 }
                            }
                        }
                    }
                    Basic.Button {
                        id: star; visible: media.radio; anchors.right: parent.right; height: parent.height; width: 44
                        readonly property bool favorite: media.prefs.favorites.includes(entry.modelData.name)
                        Accessible.name: "Favorite " + (entry.modelData.name || "")
                        contentItem: Copy { text: star.favorite ? "★" : "☆"; color: star.favorite ? media.accent : media.host.muted; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 20 }
                        background: Rectangle { radius: 8; color: star.down ? media.host.surface : "transparent"; border.color: star.visualFocus ? media.accent : "transparent" }
                        onClicked: media.prefs.favorites = favorite ? media.prefs.favorites.filter(n=>n!==entry.modelData.name) : media.prefs.favorites.concat([entry.modelData.name])
                    }
                }
            }
            Copy { visible: !media.radio && (!!media.host.music.error || !media.host.library.length); Layout.fillWidth: true; wrapMode: Text.Wrap; text: media.host.music.error || "No tracks available"; font.pixelSize: 13 }
            MediaVolume {
                Layout.fillWidth: true; Layout.bottomMargin: media.radio ? 10 : 18
                dark: media.host.night; sliderName: media.radio ? "radioVolumeV2" : "musicVolumeV2"
            }
        }
    }
}
