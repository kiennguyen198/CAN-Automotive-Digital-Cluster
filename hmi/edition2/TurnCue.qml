import QtQuick
import ".."

Rectangle {
    id: cue
    required property var navigation
    property bool compact: false
    readonly property string street: navigation ? navigation.nextInstruction.replace(/^.*? onto /i, "") : ""
    readonly property var measure: navigation ? navigation.turnDistance.split(" ") : []
    implicitWidth: Math.max(compact ? 132 : 159, Math.min(compact ? 215 : 308,
        Math.max(streetName.implicitWidth, distance.implicitWidth) + textStart + 14))
    implicitHeight: compact ? 55 : 67
    readonly property int textStart: compact ? 56 : 69
    radius: compact ? 15 : 19
    color: navigation ? navigation.panel : "#ffffff"
    border.color: navigation ? navigation.overlayBorder : "transparent"
    Rectangle {
        x: cue.compact ? 6 : 7; anchors.verticalCenter: parent.verticalCenter
        width: cue.compact ? 42 : 51; height: width; radius: cue.compact ? 11 : 14
        color: cue.navigation && cue.navigation.night ? "#1d3349" : "#eaf2ff"
        ManeuverArrow {
            anchors.centerIn: parent; width: parent.width * .84; height: width
            direction: cue.navigation ? cue.navigation.turnDirection : 0
            tint: cue.navigation && cue.navigation.night ? "#95cdff" : "#1e5dcc"
        }
    }
    Column {
        x: cue.textStart; anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, parent.width - x - 10); spacing: 0
        Row {
            id: distance
            spacing: 3
            Text {
                id: number
                text: cue.measure[0] || ""
                color: cue.navigation ? cue.navigation.ink : "#152635"
                font.pixelSize: cue.compact ? 23 : 29; font.weight: Font.DemiBold
                font.features: ({"tnum": 1})
            }
            Text {
                anchors.baseline: number.baseline
                text: cue.measure[1] || ""
                font.pixelSize: cue.compact ? 13 : 16; font.weight: Font.Medium
                color: cue.navigation ? cue.navigation.secondaryInk : "#4d6171"
            }
        }
        Text {
            id: streetName
            width: parent.width; text: cue.street; textFormat: Text.PlainText; elide: Text.ElideRight
            font.pixelSize: cue.compact ? 13 : 15
            color: cue.navigation ? cue.navigation.secondaryInk : "#4d6171"
        }
    }
}
