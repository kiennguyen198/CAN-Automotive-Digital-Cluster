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
    readonly property color accent: host.night ? "#ff8999" : "#aa1734"
    readonly property bool live: radio && (player === previewRadioRelay ? player.playing : player.playing && player.mediaStatus !== MediaPlayer.StalledMedia
                                 && (player.mediaStatus === MediaPlayer.BufferedMedia || player.position > 0))
    readonly property string radioStatus: host.radioNotice || (player.errorString ? "Stream unavailable" : live ? "Live" : (player.playing || (player === previewRadioRelay && player.loading)) ? "Connecting…" : "Internet radio")
    component Copy: Text {
        color: media.host.ink; font.pixelSize: 15
        elide: Text.ElideRight; verticalAlignment: Text.AlignVCenter
    }
    function changeStation(delta) {
        const stations = host.favoritesOnly ? host.stations.filter(s=>prefs.favorites.includes(s.name)) : host.stations
        if (!stations.length || host.callFocus) return
        const i=stations.findIndex(s=>s.name===station.name)
        host.tuneRadio(stations[i < 0 ? 0 : (i + delta + stations.length) % stations.length])
    }
    RowLayout {
        visible: media.radio
        anchors.fill: parent; anchors.margins: 2; spacing: 16
        Rectangle {
            id: tuner
            Layout.preferredWidth: 365; Layout.fillHeight: true; Layout.fillWidth: true
            radius: 19; border.color: "#70303a"
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "#580b20" }
                GradientStop { position: 0.48; color: "#2d0714" }
                GradientStop { position: 1; color: "#1b060e" }
            }
            Rectangle {
                anchors.fill: parent; anchors.margins: 1; radius: 18
                gradient: Gradient {
                    GradientStop { position: 0; color: "#16380819" }
                    GradientStop { position: .20; color: "#00380819" }
                    GradientStop { position: .49; color: "#9e390917" }
                    GradientStop { position: .68; color: "#ff260912" }
                    GradientStop { position: 1; color: "#ff450819" }
                }
            }
            ColumnLayout {
                anchors.fill: parent; anchors.margins: 3; spacing: 0
                Item { Layout.fillHeight: true }
                Image {
                    Layout.fillWidth: true
                    Layout.preferredHeight: width * 267 / 739
                    Layout.maximumHeight: Math.max(80, media.height - 150)
                    source: media.radio ? "edition2/vov-blended.png" : ""
                    fillMode: Image.PreserveAspectFit; mipmap: true; smooth: true
                }
                Item { Layout.preferredHeight: 11 }
                Row {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 8
                    MusicSpectrum {
                        width: 41; height: 18; radio: true; playing: visible
                        visible: media.live; anchors.verticalCenter: parent.verticalCenter
                    }
                    Copy {
                        width: Math.min(implicitWidth, tuner.width-44)
                        text: media.radioStatus; color: "#ffbccc"; font.pixelSize: 13
                        font.weight: Font.Medium
                    }
                }
                Item { Layout.preferredHeight: 4 }
                Copy {
                    Layout.fillWidth: true; Layout.leftMargin: 8; Layout.rightMargin: 8
                    horizontalAlignment: Text.AlignHCenter; text: media.station.name; color: "white"
                    font.pixelSize: 19; font.weight: Font.DemiBold; minimumPixelSize: 16; fontSizeMode: Text.Fit
                }
                Item { Layout.preferredHeight: 15 }
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 20
                    MediaTransport {
                        kind: "skip-back"; dark: true
                        objectName: "radioPrevious"; Accessible.name: "Previous station"
                        onClicked: media.changeStation(-1)
                    }
                    Basic.Button {
                        id: listen
                        objectName: "radioPlaybackV2"
                        implicitWidth: 56; implicitHeight: 56; padding: 0
                        readonly property bool stoppable: media.player.playing || (media.player === previewRadioRelay && media.player.loading) || media.host.radioNotice === "Connecting..."
                        Accessible.name: stoppable ? "Stop live radio" : "Play live radio"
                        enabled: !media.host.callFocus
                        background: Rectangle {
                            radius: width/2; color: listen.down ? "#ffcfd7" : "#fafafa"
                            border.color: listen.visualFocus ? media.accent : "transparent"
                        }
                        HmiIcon {
                            width: 28; height: 28; anchors.centerIn: parent
                            anchors.horizontalCenterOffset: listen.stoppable ? 0 : 1
                            kind: listen.stoppable ? "stop" : "play"; tint: "#4d0c1b"
                        }
                        onClicked: stoppable ? media.host.stopMedia() : media.host.tuneRadio(media.station)
                    }
                    MediaTransport {
                        kind: "skip-forward"; dark: true
                        objectName: "radioNext"; Accessible.name: "Next station"
                        onClicked: media.changeStation(1)
                    }
                }
                Item { Layout.fillHeight: true }
            }
        }
        ColumnLayout {
            Layout.preferredWidth: 390; Layout.fillWidth: true; Layout.fillHeight: true; spacing: 6
            RowLayout {
                Layout.fillWidth: true; Layout.preferredHeight: 39
                Copy { Layout.fillWidth: true; Layout.topMargin: media.host.ringing ? 6 : 0; text: "Stations"; font.pixelSize: 20; font.weight: Font.DemiBold }
                Basic.Button {
                    id: filter; visible: media.radio; enabled: media.prefs.favorites.length>0
                    text: "Favorites"; Accessible.name: "Filter favorite stations"; implicitHeight: 42; implicitWidth: 114
                    onClicked: media.host.favoritesOnly=!media.host.favoritesOnly
                    contentItem: Item {
                        Row {
                            anchors.centerIn: parent; spacing: 5
                            HmiIcon { width: 17; height: 17; kind: media.host.favoritesOnly ? "star-fill" : "star"; tint: media.host.favoritesOnly ? media.accent : media.host.muted }
                            Copy { text: filter.text; font.pixelSize: 13; color: media.host.favoritesOnly ? media.accent : media.host.muted }
                        }
                    }
                    background: Rectangle { anchors.fill: parent; anchors.margins: 3; radius: 18; color: media.host.favoritesOnly ? media.host.surface : "transparent"; border.color: filter.visualFocus ? media.accent : media.host.line }
                }
            }
            ListView {
                id: list; Layout.fillWidth: true; Layout.fillHeight: true; clip: true; spacing: 6
                reuseItems: true; boundsBehavior: Flickable.StopAtBounds
                model: (media.host.favoritesOnly ? media.host.stations.filter(s=>media.prefs.favorites.includes(s.name)) : media.host.stations)
                delegate: Rectangle {
                    id: entry
                    required property var modelData
                    required property int index
                    readonly property bool current: modelData.name===media.station.name
                    width: list.width; height: Math.max(48,Math.min(80,(list.height-18)/4)); radius: 14
                    color: current ? (media.host.night ? "#361924" : "#fff0f2") : media.host.panel
                    border.color: current ? Qt.alpha(media.accent,.55) : media.host.line
                    Basic.Button {
                        id: pick; objectName: "musicRow" + entry.index; anchors.fill: parent; anchors.rightMargin: 44
                        padding: 8; Accessible.name: entry.modelData.name || ""
                        background: Rectangle { radius: 14; color: pick.down ? media.host.surface : "transparent"; border.color: pick.visualFocus ? media.accent : "transparent" }
                        onClicked: media.host.tuneRadio(entry.modelData)
                        contentItem: RowLayout {
                            spacing: 10
                            Rectangle {
                                Layout.preferredWidth: 49; Layout.preferredHeight: Math.min(38,entry.height-12); radius: 9; color: "#f6f7f8"; border.color: "#17071a2c"
                                Copy { anchors.centerIn: parent; text: (entry.modelData.name || "").split(" ")[0]; color: "#aa182a"; font.pixelSize: 14; font.bold: true; font.italic: true }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 1
                                Copy { Layout.fillWidth: true; text: entry.modelData.name.replace(/^VOV[0-9]? *(· *)?/,""); font.pixelSize: 16; font.weight: entry.current ? Font.DemiBold : Font.Medium; maximumLineCount: 1 }
                            }
                        }
                    }
                    Basic.Button {
                        id: star; objectName: "favoriteTrack" + entry.index; anchors.right: parent.right; height: parent.height; width: 44
                        readonly property bool favorite: media.prefs.favorites.includes(entry.modelData.name)
                        Accessible.name: "Favorite " + (entry.modelData.name || entry.modelData.title || "")
                        contentItem: Item { HmiIcon { anchors.centerIn: parent; width: 21; height: 21; kind: star.favorite ? "star-fill" : "star"; tint: star.favorite ? media.accent : media.host.muted } }
                        background: Rectangle { radius: 8; color: star.down ? media.host.surface : "transparent"; border.color: star.visualFocus ? media.accent : "transparent" }
                        onClicked: {
                                media.prefs.favorites = favorite ? media.prefs.favorites.filter(n=>n!==entry.modelData.name) : media.prefs.favorites.concat([entry.modelData.name])
                        }
                    }
                }
            }
            MediaVolume {
                Layout.fillWidth: true; radius: 14; color: media.host.panel; border.color: media.host.line
                dark: media.host.night; sliderName: "radioVolumeV2"
            }
        }
    }

    property alias spotify: spotifyPanel.item
    Loader {
        id: spotifyPanel
        anchors.fill: parent
        visible: !media.radio && !media.host.theaterOpen
        enabled: !media.host.callFocus
        active: true
        source: "SpotifyBrowser.qml"
        onLoaded: {
            item.night = Qt.binding(() => media.host.night)
            item.hmiAwake = Qt.binding(() => !media.host.startOverlayVisible)
            item.playbackBlocked = Qt.binding(() => media.host.callFocus || media.host.standbyRequested || media.host.radioPlaying
                || media.host.radioNotice === "Connecting..." || !!(previewRadioRelay && previewRadioRelay.loading)
                || media.host.videoSession || (media.host.theaterOpen && media.host.theaterView === "web"))
            item.inTheater = Qt.binding(() => media.host.theaterOpen && media.host.theaterView === "home")
        }
    }
}
