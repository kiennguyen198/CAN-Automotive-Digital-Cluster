import QtQuick
import QtQuick.Controls.Basic as Basic

Item {
    id: head
    required property var host
    readonly property int page: host.shownPage
    readonly property bool media: page === 3
    readonly property bool radio: media && host.mediaTab === 1
    readonly property bool hasBrand: page === 0 || page === 1 || media
    implicitHeight: radio ? 94 : media ? 57 : 42
    component Lettering: Text {
        color: head.host.ink
        font.family: "Segoe UI"; font.weight: Font.Medium
        font.letterSpacing: 4.5
    }
    Lettering {
        id: brand
        visible: head.hasBrand
        x: head.radio ? (parent.width-width)/2 : 20; y: head.radio ? 5 : (parent.height-height)/2
        text: "PORSCHE"; font.pixelSize: 14
        transform: Scale { origin.x: head.radio ? brand.width/2 : 0; origin.y: brand.height/2; xScale: 1.48; yScale: 0.78 }
    }
    Lettering {
        id: title
        visible: !head.media || head.radio
        x: head.page === 4 || head.page === 2 ? 20 : (parent.width-width)/2
        y: head.radio ? 23 : (parent.height-height)/2
        text: head.host.screens[head.page].toUpperCase()
        font.pixelSize: head.radio ? 19 : 14
        transform: Scale { origin.x: head.page === 4 || head.page === 2 ? 0 : title.width/2; origin.y: title.height/2; xScale: 1.4; yScale: 0.85 }
    }
    Row {
        anchors.right: parent.right; anchors.rightMargin: 14; y: head.radio ? 8 : (parent.height-height)/2; spacing: 8
        Text { visible: !head.host.signalAvailable; color: head.host.amber; text: "CAN offline"; font.pixelSize: 12 }
        Text { color: head.host.ink; text: head.host.clockText; font.pixelSize: 17; font.weight: Font.DemiBold }
    }
    Row {
        visible: head.media; anchors.horizontalCenter: parent.horizontalCenter; y: head.radio ? parent.height-height : (parent.height-height)/2; spacing: head.radio ? 0 : 2
        Repeater {
            model: ["Music","Radio","Theater"]
            Basic.Button {
                id: tab
                required property int index
                required property string modelData
                width: head.radio ? Math.min(head.width/5,146) : Math.min(head.width/7,106); height: 44
                text: modelData; enabled: index !== 2 || head.host.videoAllowed
                readonly property string lockHint: enabled ? "" : !head.host.signalAvailable ? "Waiting for vehicle" : "Park to watch"
                Accessible.name: text
                Accessible.description: lockHint
                onClicked: head.host.mediaTab=index
                background: Item {
                    Rectangle {
                        anchors.centerIn: parent; width: parent.width-(head.radio ? 12 : 4); height: head.radio ? 27 : 34; radius: head.radio ? 6 : 9
                        color: tab.index===head.host.mediaTab ? head.host.surface : "transparent"
                        border.color: tab.visualFocus ? head.host.ink : tab.index===head.host.mediaTab ? head.host.line : "transparent"
                    }
                }
                contentItem: Item {
                    Column {
                        anchors.centerIn: parent
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: head.radio ? tab.text.toUpperCase() : tab.text; color: (head.radio ? tab.enabled : tab.index===head.host.mediaTab) ? head.host.ink : head.host.muted
                            font.weight: !head.radio && tab.index===head.host.mediaTab ? Font.DemiBold : Font.Normal; font.pixelSize: head.radio ? 12 : 16; font.letterSpacing: head.radio ? 3 : 0
                        }
                        Text {
                            visible: !!tab.lockHint; anchors.horizontalCenter: parent.horizontalCenter
                            text: tab.lockHint; color: head.host.muted; font.pixelSize: 11
                        }
                    }
                }
            }
        }
    }
}
