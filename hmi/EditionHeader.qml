import QtQuick
import QtQuick.Controls.Basic as Basic

Item {
    id: head
    required property var host
    required property var activity
    readonly property int page: host.shownPage
    readonly property bool media: page === 3
    readonly property bool compactBrand: back.visible && head.width < 880
    readonly property bool displaced: Math.min(activity.leftEdge,miniTurn.active ? miniTurn.x : width)
                                        < section.x + section.implicitWidth + 9
    readonly property bool moveSignal: !host.signalAvailable && activity.rightEdge > clock.x - 114
    implicitHeight: media ? 56 : 46

    ReturnIsland {
        id: back
        idPrefix: "headerReturn"
        readonly property int returnPage: head.media ? head.host.audioReturnPage
                                      : head.page === 1 && head.host.expandedFromCluster ? 0 : -1
        visible: returnPage >= 0
        x: 6; anchors.verticalCenter: parent.verticalCenter; z: 2
        destination: returnPage >= 0 ? head.host.screens[returnPage] : ""
        onReturnRequested: if (returnPage >= 0) head.host.page = returnPage
    }
    PorscheWordmark {
        id: brand
        x: back.visible ? 63 : 18
        width: head.compactBrand ? 116 : 137
        color: head.host.ink
        anchors.verticalCenter: parent.verticalCenter
        opacity: (back.visible ? 1-back.progress : 1) * (head.moveSignal && canLabel.x < x + width + 5 ? 0 : 1)
    }
    Item {
        id: section
        x: brand.x + brand.width + 16
        implicitWidth: sectionText.implicitWidth + 16; height: parent.height
        opacity: head.media || head.displaced || head.moveSignal ? 0 : brand.opacity
        Behavior on opacity { NumberAnimation { duration: 95 } }
        Rectangle { width: 1; height: 15; color: head.host.line; anchors.verticalCenter: parent.verticalCenter }
        Text {
            id: sectionText
            x: 16; text: head.host.screens[head.page]; color: head.host.muted
            font.pixelSize: 15; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter
        }
    }
    Text {
        id: clock
        anchors.right: parent.right; anchors.rightMargin: 15
        anchors.verticalCenter: parent.verticalCenter
        text: head.host.clockText; color: head.host.ink
        font.pixelSize: 17; font.weight: Font.DemiBold; font.features: ({"tnum":1})
    }
    Rectangle {
        id: canLabel
        objectName: "vehicleSignalBadge"
        visible: !head.host.signalAvailable
        x: head.moveSignal ? Math.min(brand.x+brand.width+14, head.activity.leftEdge-width-7) : clock.x-width-14
        anchors.verticalCenter: parent.verticalCenter
        width: canText.implicitWidth + 20; height: 25; radius: 12.5
        color: Qt.alpha(head.host.amber, head.host.night ? .12 : .085)
        Text {
            id: canText; anchors.centerIn: parent
            text: head.host.telemetry.signalInterrupted ? "CAN lost" : "CAN offline"
            font.pixelSize: 12; font.weight: Font.DemiBold; color: head.host.amber
        }
    }
    // Keep the next maneuver in sight when the transport covers the inset,
    // and when driving with a different app open. No extra map instance.
    Basic.Button {
        id: miniTurn
        objectName: "activityManeuver"
        readonly property var route: head.host.previewNav
        readonly property bool active: !!route && head.host.signalAvailable && !head.host.reverseViewPinned
                && head.host.telemetry.gear==="D" && route.routeReady && route.onRoute && route.metersToTurn>=0
                && !!route.nextInstruction && (head.page===0 ? head.activity.openPlayer : head.page!==1)
        readonly property real nextX: head.page===0 ? head.activity.leftEdge - width - 7
            : Math.max((head.width-width)/2,head.activity.rightEdge+8,head.media ? tabs.x+tabs.width+12 : 0)
        x: nextX; anchors.verticalCenter: parent.verticalCenter
        width: Math.max(88, info.implicitWidth + 22); height: 44; padding: 0
        enabled: active && x>=brand.x+brand.width+8 && x+width<clock.x-8
        visible: opacity>.02; opacity: enabled ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 105; easing.type: Easing.OutQuad } }
        Accessible.name: route ? route.turnDistance + " " + route.nextInstruction : "Navigation"
        background: Item {
            Rectangle {
                anchors.centerIn: parent; width: parent.width; height: 36; radius: 18
                color: miniTurn.down ? "#173653" : "#020407"
                border.color: miniTurn.visualFocus ? "#81beff" : "#3a444e"
            }
        }
        contentItem: Item {
            Row {
                id: info; anchors.centerIn: parent; spacing: 6
                ManeuverArrow {
                    width: 23; height: 23; anchors.verticalCenter: parent.verticalCenter
                    direction: miniTurn.route ? miniTurn.route.turnDirection : 0; tint: "#75beff"
                }
                Text {
                    text: miniTurn.route ? miniTurn.route.turnDistance : ""
                    anchors.verticalCenter: parent.verticalCenter; color: "white"
                    font.pixelSize: 14; font.weight: Font.DemiBold; font.features: ({"tnum":1})
                }
            }
        }
        onClicked: {
            head.activity.close()
            if (route) { route.routeOverview = false; route.browsing = false }
            head.host.expandedFromCluster = head.page===0
            head.host.page = 1
        }
    }
    Rectangle {
        id: tabs
        objectName: "mediaSegments"
        visible: head.media && !head.host.callFocus && !head.activity.showing && !head.activity.onScreen
        anchors.centerIn: parent
        width: Math.min(head.width * .425, 358); height: 42; radius: 21
        color: head.host.night ? "#1d232c" : "#dfe5ea"
        Rectangle {
            x: 3 + head.host.mediaTab * width; y: 3
            width: (parent.width-6)/3; height: 36; radius: 18
            color: head.host.night ? "#363e49" : "#ffffff"
            border.color: head.host.night ? "#444d5a" : "#1000213c"
            Behavior on x { NumberAnimation { duration: 195; easing.type: Easing.OutCubic } }
        }
        Row {
            x: 3; anchors.verticalCenter: parent.verticalCenter
            Repeater {
                model: ["Music","Radio","Theater"]
                Basic.Button {
                    id: tab
                    required property int index
                    required property string modelData
                    objectName: "media" + modelData
                    width: (tabs.width-6)/3; height: 48
                    text: modelData; enabled: index !== 2 || head.host.canBrowseTheater
                    readonly property bool selected: index===head.host.mediaTab
                    Accessible.name: text
                    Accessible.description: enabled ? "" : !head.host.signalAvailable ? "Waiting for vehicle" : "Park to watch"
                    onClicked: head.host.mediaTab=index
                    background: Rectangle {
                        anchors.centerIn: parent; width: parent.width; height: 36; radius: 18
                        border.color: tab.visualFocus ? head.host.ink : "transparent"
                        color: tab.down ? Qt.alpha(head.host.ink,.08) : "transparent"
                    }
                    contentItem: Item {
                        Column {
                            anchors.centerIn: parent
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: tab.text; color: tab.selected ? head.host.ink : head.host.muted
                                font.weight: tab.selected ? Font.DemiBold : Font.Medium; font.pixelSize: tab.enabled ? 15 : 13
                            }
                            Text {
                                visible: !tab.enabled; anchors.horizontalCenter: parent.horizontalCenter
                                text: "Park to watch"; color: head.host.muted; font.pixelSize: 10
                            }
                        }
                    }
                }
            }
        }
    }
}
