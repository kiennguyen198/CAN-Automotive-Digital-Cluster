import QtQuick
import QtQuick.Controls.Basic as Basic

Item {
    id: island
    property string idPrefix: "appReturn"
    objectName: idPrefix + "Island"
    property string sourceName: ""
    property color accent: "#c6d5e0"
    property string destination: "Theater"
    property bool slim: false
    property bool hasTools: false
    property real toolsWidth: 0
    property alias toolsHost: tray
    property bool toolsOpen: false
    property bool expanded: false
    property real progress: 0
    readonly property real returnWidth: Math.max(sourceName ? 126 : 112, Math.ceil(labelSize.advanceWidth) + 44)
    TextMetrics { id: labelSize; font: caption.font; text: island.destination }
    signal returnRequested()
    signal savedRequested()

    width: Math.max(48, face.width)
    height: 44
    function settle(open, delay) {
        expanded = open
        if (!open) toolsOpen = false
        fold.stop()
        glide.stop()
        glide.to = open ? 1 : 0
        glide.start()
        if (open) {
            fold.interval = delay === undefined ? 3200 : delay
            fold.start()
        }
    }
    function keepOpen() { settle(true, toolsOpen ? 6000 : 3200) }
    onVisibleChanged: {
        if (visible) settle(true, 1550)
        else {
            fold.stop()
            glide.stop()
            expanded = toolsOpen = false
            progress = 0
        }
    }
    onHasToolsChanged: if (!hasTools) toolsOpen = false
    NumberAnimation {
        id: glide; target: island; property: "progress"
        duration: island.expanded ? 350 : 300; easing.type: Easing.BezierSpline; easing.bezierCurve: [.22,.72,.22,1,1,1]
    }
    Timer {
        id: fold
        onTriggered: {
            if (grip.pressed || more.down) restart()
            else island.settle(false)
        }
    }

    Rectangle {
        id: face
        y: 2
        width: 46 + (island.returnWidth + (island.hasTools ? 43 : 0) - 46) * island.progress
        height: island.slim ? 15 + 29 * island.progress : 22 + 22 * island.progress
        radius: height / 2
        color: "#121418"
        gradient: Gradient {
            GradientStop { position: 0; color: grip.pressed ? "#363940" : "#26292e" }
            GradientStop { position: 1; color: "#0b0c10" }
        }
        border.color: grip.armed ? island.accent : "#68717b"
        border.width: 1
        antialiasing: true
        clip: true
        // Keep a recognizable back arrow even at the smallest size.
        Repeater {
            model: [-1, 1]
            Rectangle {
                required property int modelData
                x: 14 + 1 * island.progress
                y: face.height / 2 - height / 2
                width: 5 + 4 * island.progress; height: 2.4; radius: 1.2
                color: "#eef3f8"; antialiasing: true
                transformOrigin: Item.Left
                rotation: modelData < 0 ? -41 : 41
            }
        }
        Rectangle {
            x: 29; y: (face.height-height)/2; width: 5; height: 5; radius: 2.5
            color: island.accent; opacity: 1 - island.progress
        }
        Text {
            x: 36; y: 4; width: island.returnWidth-42; elide: Text.ElideRight
            text: island.sourceName; textFormat: Text.PlainText
            opacity: Math.max(0,(island.progress-.45)/.55)
            font.pixelSize: 11; font.weight: Font.Medium; color: island.accent
        }
        Text {
            id: caption
            x: 35
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: island.sourceName ? 7 : 0
            opacity: Math.min(1, Math.max(0, (island.progress - 0.38) / 0.62))
            text: grip.armed ? "Release" : island.destination
            font.pixelSize: 16; font.weight: Font.DemiBold; color: "white"
        }
    }

    MouseArea {
        id: grip
        objectName: island.idPrefix + "Grip"
        width: Math.min(parent.width, island.returnWidth)
        // Leave YouTube's own menu button (directly under this grip) reachable.
        height: island.slim ? Math.round(19 + 25 * island.progress) : 44
        acceptedButtons: Qt.LeftButton
        preventStealing: true
        property point origin
        property real startProgress
        property bool startedOpen
        property bool horizontal
        property bool vertical
        property bool armed: false
        property bool held: false
        pressAndHoldInterval: 370
        onPressAndHold: {
            if (horizontal || vertical) return
            held = true
            island.toolsOpen = island.hasTools
            island.keepOpen()
        }
        Accessible.role: Accessible.Button
        Accessible.name: "Back to " + island.destination
        Accessible.onPressAction: island.returnRequested()
        onPressed: event => {
            origin = Qt.point(event.x, event.y)
            startProgress = island.progress
            startedOpen = island.expanded && startProgress > 0.72
            horizontal = vertical = armed = held = false
            glide.stop()
            fold.stop()
        }
        function move(dx, dy) {
            if (!horizontal && !vertical && Math.max(Math.abs(dx), Math.abs(dy)) >= 9) {
                horizontal = Math.abs(dx) > 1.3 * Math.abs(dy)
                vertical = !horizontal
            }
            if (!horizontal) return
            island.progress = Math.max(0, Math.min(1, startProgress + dx / 96))
            armed = dx >= 100 && Math.abs(dy) <= 38
        }
        onPositionChanged: event => { if (pressed) move(event.x - origin.x, event.y - origin.y) }
        onReleased: event => {
            const dx = event.x - origin.x
            const dy = event.y - origin.y
            move(dx, dy)
            const tap = !vertical && !horizontal && Math.max(Math.abs(dx), Math.abs(dy)) < 9
            const leave = armed || (tap && !held)
            armed = false
            if (leave) island.returnRequested()
            else if (island.hasTools && (held || (horizontal && dx >= 18))) {
                island.toolsOpen = true
                island.keepOpen()
            } else island.settle(dy > -14 && (held || (horizontal && dx >= 18) || (startedOpen && dx > -18)))
        }
        onCanceled: { armed = false; if (island.visible) island.settle(startedOpen) }
    }

    Basic.Button {
        id: more
        objectName: island.idPrefix + "Tools"
        visible: island.hasTools && island.progress > 0.72
        enabled: island.expanded && !grip.pressed
        x: island.returnWidth - 2; width: 44; height: 44
        opacity: Math.max(0, (island.progress - 0.72) / 0.28)
        Accessible.name: "Browser controls"
        background: Item {
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 1; height: 18; color: "#46505b" }
        }
        contentItem: Row {
            spacing: 3
            leftPadding: 9
            Repeater {
                model: 3
                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 3; height: 3; radius: 1.5; color: "white" }
            }
        }
        onClicked: { island.toolsOpen = !island.toolsOpen; island.keepOpen() }
        onPressAndHold: { island.keepOpen(); island.savedRequested() }
    }
    Rectangle {
        id: tray
        y: face.y + face.height + 3
        width: Math.max(1, island.toolsWidth); height: 44; radius: 20
        color: "#16191e"; border.color: face.border.color
        visible: opacity > 0
        enabled: island.toolsOpen
        opacity: island.toolsOpen ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 150 } }
    }
}
