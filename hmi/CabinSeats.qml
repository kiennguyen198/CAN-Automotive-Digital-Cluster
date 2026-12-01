import QtQuick

Item {
    id: cabin

    required property bool driverWarning
    required property bool passengerWarning
    required property bool night
    required property color warningInk
    required property color textInk

    Accessible.ignored: true

    component Seat: Item {
        id: seat
        required property bool warning
        required property string label
        readonly property color trim: warning ? cabin.warningInk : cabin.night ? "#6e879d" : "#728b9e"
        width: 50
        height: 75

        Rectangle {
            x: 8; y: 9
            width: 34; height: 47
            radius: 10
            color: Qt.alpha(seat.trim, seat.warning ? 0.29 : 0.12)
            border.color: seat.trim
        }
        Rectangle {
            x: 14; y: 1
            width: 22; height: 13
            radius: 5
            color: cabin.night ? "#263b4f" : "#d5e1ee"
            border.color: seat.trim
        }
        Rectangle {
            x: 11; y: 40
            width: 28; height: 16
            radius: 6
            color: seat.warning ? Qt.alpha(seat.trim, 0.37) : cabin.night ? "#23394c" : "#d5e1ee"
            border.color: seat.trim
        }
        Rectangle {
            visible: seat.warning
            x: 9; y: 27
            width: 33; height: 2.5
            radius: 1
            rotation: -42
            color: seat.trim
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            text: seat.label
            color: seat.warning ? seat.trim : cabin.textInk
            font.pixelSize: 12
            font.weight: seat.warning ? Font.DemiBold : Font.Normal
        }
    }

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: 148
        radius: 30
        border.color: cabin.night ? "#60778c" : "#91a9bc"
        gradient: Gradient {
            GradientStop { position: 0; color: cabin.night ? "#3b5369" : "#d3e2ef" }
            GradientStop { position: 0.35; color: cabin.night ? "#16293b" : "#fbfdff" }
            GradientStop { position: 1; color: cabin.night ? "#192738" : "#d9e7f2" }
        }

        Rectangle {
            anchors.top: parent.top
            anchors.topMargin: 12
            anchors.horizontalCenter: parent.horizontalCenter
            width: 104
            height: 24
            radius: 11
            color: cabin.night ? "#132433" : "#c3d6e7"
            border.color: cabin.night ? "#56738b" : "#97aec1"
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 9
            spacing: 12
            Seat { label: "Driver seat"; warning: cabin.driverWarning }
            Seat { label: "Passenger seat"; warning: cabin.passengerWarning }
        }
    }
}
