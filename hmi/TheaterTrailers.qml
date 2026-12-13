import QtQuick
import QtQuick.Controls.Basic as Basic

// A separate HMI surface. Never draw a sign-in form, a subscriber home or a video over a site.
Rectangle {
    id: gallery
    objectName: "trailerGallery"
    required property var controller
    readonly property var titles: controller.collection
    readonly property int index: Math.min(titles.length - 1, Math.max(0, controller.feature))
    readonly property var titleData: titles[index] || ["","",""]
    readonly property string clipId: titleData[0]
    readonly property int gutter: Math.max(18, Math.round(width * .035))
    readonly property bool limited: controller.restricted
    readonly property bool netflix: controller.netflix
    readonly property bool starred: controller.savedTrailers.includes(clipId)
    color: "#090c12"
    clip: true

    function imageUrl(code, large) {
        return code ? "https://i.ytimg.com/vi/" + code + (large ? "/hqdefault.jpg" : "/mqdefault.jpg") : ""
    }
    component Action: Basic.Button {
        id: action
        property bool primary: false
        implicitHeight: 44
        implicitWidth: Math.max(46, contentItem.implicitWidth + 32)
        background: Rectangle {
            radius: 22
            color: action.down ? "#65707c" : action.primary ? "white" : "#ed20252e"
            border.color: action.visualFocus ? "white" : "#2bffffff"
        }
        contentItem: Text {
            text: action.text; color: action.primary ? "#0c1119" : "white"
            font.pixelSize: 15; font.weight: Font.DemiBold
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
        }
    }
    Item {
        id: feature
        width: parent.width; height: parent.height - rail.height - 36
        clip: true
        // Reuse the selected thumbnail while its higher resolution image arrives.
        // The new title must never sit on the previous film's poster.
        Image {
            anchors.fill: art
            source: gallery.imageUrl(gallery.clipId, false)
            sourceSize.width: 300
            asynchronous: true
            fillMode: Image.PreserveAspectCrop
            visible: status === Image.Ready && art.opacity < 1
        }
        Image {
            id: art
            anchors.right: parent.right
            width: Math.max(parent.height * 16/9, parent.width * .67)
            height: parent.height
            source: gallery.imageUrl(gallery.clipId, true)
            asynchronous: true; cache: true; fillMode: Image.PreserveAspectCrop
            opacity: status === Image.Ready ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
        }
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "#090c12" }
                GradientStop { position: .29; color: "#fe090c12" }
                GradientStop { position: .46; color: "#ad090c12" }
                GradientStop { position: .68; color: "#18090c12" }
                GradientStop { position: 1; color: "#08090c12" }
            }
        }
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0; color: "#a8090c12" }
                GradientStop { position: .39; color: "#00090c12" }
                GradientStop { position: .61; color: "#40090c12" }
                GradientStop { position: .815; color: "#b0090c12" }
                GradientStop { position: 1; color: "#090c12" }
            }
        }
        // Keep the top left clear for the retractable Theater return control.
        Row {
            anchors.top: parent.top; anchors.topMargin: 14
            anchors.right: parent.right; anchors.rightMargin: gallery.gutter
            spacing: 10
            Action {
                objectName: "openServiceSite"
                text: gallery.netflix ? "Open Netflix  ›" : "Open site  ›"
                Accessible.name: "Open " + gallery.controller.service + " website"
                onClicked: gallery.controller.openServiceHome()
            }
        }
        Column {
            anchors.left: parent.left; anchors.leftMargin: gallery.gutter
            width: parent.width - 2 * gallery.gutter
            anchors.bottom: parent.bottom; anchors.bottomMargin: 17
            spacing: 6
            Row {
                spacing: 14
                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    height: 36; width: gallery.controller.appletv ? 68 : gallery.controller.disney ? 72 : 92; source: gallery.controller.brandLogo
                    fillMode: Image.PreserveAspectFit; horizontalAlignment: Image.AlignLeft
                    sourceSize.width: 196; mipmap: true
                }
                Rectangle {
                    width: 1; height: 17; color: "#68ffffff"
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "TRAILERS"; font.pixelSize: 13; font.letterSpacing: 2
                    font.weight: Font.DemiBold; color: "#f2f4f8"
                }
            }
            Text {
                text: gallery.titleData[1]; textFormat: Text.PlainText
                color: "#ffffff"; font.weight: Font.DemiBold
                font.pixelSize: 35; font.letterSpacing: -.7
                width: parent.width * .77; elide: Text.ElideRight; minimumPixelSize: 24
                fontSizeMode: Text.HorizontalFit
            }
            Text {
                text: gallery.titleData[2]; color: "#d5dae4"; font.pixelSize: 16
                textFormat: Text.PlainText; width: parent.width; elide: Text.ElideRight
            }
            Item { width: 1; height: 4 }
            Row {
                spacing: 10
                Action {
                    objectName: "playTrailer"
                    primary: true; text: "▶   Watch trailer"
                    onClicked: gallery.controller.watchTrailer(gallery.clipId)
                }
                Action {
                    objectName: "saveTrailer"
                    implicitWidth: 112
                    text: gallery.starred ? "✓  Saved" : "＋  Save"
                    Accessible.name: gallery.starred ? "Remove from saved trailers" : "Save this trailer"
                    onClicked: gallery.controller.saveTrailer(gallery.clipId)
                }
            }
        }
    }
    Text {
        x: gallery.gutter; y: rail.y - 28
        width: parent.width - 2*x; elide: Text.ElideRight
        text: gallery.limited ? "Service unavailable here  ·  Public trailers on YouTube"
               : gallery.controller.appleFallback ? "Apple TV could not open  ·  Public trailers on YouTube"
               : "Public trailers on YouTube"
        color: "#b7c0cf"; font.pixelSize: 14
    }
    Text {
        visible: gallery.netflix
        anchors.right: parent.right; anchors.rightMargin: gallery.gutter
        y: rail.y - 28
        color: "#adb7c7"; font.pixelSize: 14
        text: (gallery.index+1) + " / " + gallery.titles.length
    }
    ListView {
        id: rail
        objectName: "trailerStrip"
        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
        anchors.leftMargin: gallery.gutter; anchors.rightMargin: gallery.gutter
        anchors.bottomMargin: 13
        height: Math.max(82,Math.min(130,Math.round(gallery.height * .26)))
        orientation: ListView.Horizontal; spacing: 12; clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: gallery.titles
        currentIndex: gallery.index
        highlightMoveDuration: 160
        delegate: Basic.AbstractButton {
            id: card
            required property var modelData
            required property int index
            objectName: "trailerItem" + index
            property bool selected: index === gallery.index
            width: Math.floor((rail.width - 36) / 4)
            height: rail.height
            Accessible.name: modelData[1]
            onClicked: {
                gallery.controller.feature = index
                rail.positionViewAtIndex(index,ListView.Contain)
            }
            background: Item {}
            contentItem: Item {
                Rectangle {
                    id: edge
                    width: parent.width; height: parent.height - 25; radius: 8
                    color: "#171d27"; border.width: 2
                    border.color: card.selected || card.visualFocus ? "#fafbfc" : "transparent"
                    Image {
                        anchors.centerIn: parent
                        width: parent.width * .47; height: parent.height * .36
                        visible: cardArt.status === Image.Error
                        source: visible ? gallery.controller.brandLogo : ""
                        fillMode: Image.PreserveAspectFit
                    }
                    Image {
                        id: cardArt
                        x: 4; y: 4; width: parent.width-8; height: parent.height-8
                        source: gallery.imageUrl(card.modelData[0],false)
                        sourceSize.width: 300; asynchronous: true; fillMode: Image.PreserveAspectCrop
                        opacity: card.down ? .65 : 1
                    }
                    Rectangle {
                        visible: gallery.controller.savedTrailers.includes(card.modelData[0])
                        anchors.top: parent.top; anchors.right: parent.right; anchors.margins: 7
                        width: 23; height: 23; radius: 12; color: "#e60d1016"
                        Text { anchors.centerIn: parent; text: "✓"; font.pixelSize: 14; color: "white" }
                    }
                }
                Text {
                    x: 3; y: edge.height+3
                    width: parent.width - 6; text: card.modelData[1]; textFormat: Text.PlainText
                    font.pixelSize: 14; font.weight: card.selected ? Font.DemiBold : Font.Normal
                    color: card.selected ? "white" : "#c4cdda"; elide: Text.ElideRight
                }
            }
        }
    }
}
