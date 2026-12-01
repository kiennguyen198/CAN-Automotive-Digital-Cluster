import QtQuick

Item {
    id: gauge

    property int speed: -1
    property string gear: "–"
    property bool night: true
    property color accent: "#7cdcf4"
    property color foreground: "#eef4f9"
    property color muted: "#a4b5c4"
    property bool startupSweepAllowed: false
    property bool roundDial: false
    property int startupSweepDelay: 0

    readonly property bool signalAvailable: speed >= 0
    readonly property real dialX: width / 2
    readonly property real dialY: (height - 43) / 2 - 5
    readonly property real radius: Math.min(width * 0.433, (height - 52) / 2)
    readonly property real start: 148 * Math.PI / 180
    readonly property real sweep: 244 * Math.PI / 180
    property real indicated: Math.max(0, Math.min(speed, 300))
    property real startupPosition: 0
    readonly property real needlePosition: startupSweep.running ? startupPosition : indicated

    Behavior on indicated {
        enabled: gauge.signalAvailable
        NumberAnimation { duration: 100; easing.type: Easing.OutCubic }
    }

    function playStartupSweep() {
        if (!startupSweepAllowed || startupSweep.running)
            return
        startupPosition = 0
        startupSweep.start()
    }

    SequentialAnimation {
        id: startupSweep
        PauseAnimation { duration: gauge.startupSweepDelay }
        NumberAnimation {
            target: gauge; property: "startupPosition"; from: 0; to: 300
            duration: 400; easing.type: Easing.InOutSine
        }
        NumberAnimation {
            target: gauge; property: "startupPosition"; from: 300; to: 0
            duration: 400; easing.type: Easing.InOutSine
        }
    }

    onStartupSweepAllowedChanged: if (!startupSweepAllowed) startupSweep.stop()
    onNightChanged: { dialFace.requestPaint(); needleArt.requestPaint() }

    function housing(ctx, scale) {
        ctx.beginPath()
        ctx.moveTo(-0.38 * scale, -0.985 * scale)
        ctx.lineTo(0.38 * scale, -0.985 * scale)
        ctx.quadraticCurveTo(0.43 * scale, -0.985 * scale, 0.48 * scale, -0.942 * scale)
        ctx.lineTo(0.795 * scale, -0.73 * scale)
        ctx.lineTo(0.978 * scale, -0.415 * scale)
        ctx.quadraticCurveTo(1.025 * scale, -0.35 * scale, 1.025 * scale, -0.255 * scale)
        ctx.lineTo(1.025 * scale, 0.255 * scale)
        ctx.quadraticCurveTo(1.025 * scale, 0.34 * scale, 0.98 * scale, 0.407 * scale)
        ctx.lineTo(0.752 * scale, 0.725 * scale)
        ctx.lineTo(0.486 * scale, 0.925 * scale)
        ctx.quadraticCurveTo(0.437 * scale, 0.968 * scale, 0.369 * scale, 0.968 * scale)
        ctx.lineTo(-0.369 * scale, 0.968 * scale)
        ctx.quadraticCurveTo(-0.437 * scale, 0.968 * scale, -0.486 * scale, 0.925 * scale)
        ctx.lineTo(-0.752 * scale, 0.725 * scale)
        ctx.lineTo(-0.98 * scale, 0.407 * scale)
        ctx.quadraticCurveTo(-1.025 * scale, 0.34 * scale, -1.025 * scale, 0.255 * scale)
        ctx.lineTo(-1.025 * scale, -0.255 * scale)
        ctx.quadraticCurveTo(-1.025 * scale, -0.35 * scale, -0.978 * scale, -0.415 * scale)
        ctx.lineTo(-0.795 * scale, -0.73 * scale)
        ctx.lineTo(-0.48 * scale, -0.942 * scale)
        ctx.quadraticCurveTo(-0.43 * scale, -0.985 * scale, -0.38 * scale, -0.985 * scale)
        ctx.closePath()
    }

    function trackCell(ctx, from, to, inner, outer, color) {
        ctx.fillStyle = color
        ctx.beginPath()
        ctx.arc(0, 0, outer, from, to, false)
        ctx.arc(0, 0, inner, to, from, true)
        ctx.closePath()
        ctx.fill()
    }

    function dot(ctx, radius, color) {
        ctx.fillStyle = color
        ctx.beginPath()
        ctx.arc(0, 0, radius, 0, 2 * Math.PI)
        ctx.fill()
    }

    Canvas {
        id: dialFace
        visible: !gauge.roundDial
        anchors.fill: parent
        anchors.topMargin: -12
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            ctx.clearRect(0, 0, width, height)
            const r = gauge.radius
            if (r < 55)
                return
            ctx.translate(gauge.dialX, gauge.dialY + 12)
            const dark = gauge.night
            ctx.save()
            ctx.scale(1.075, 1)
            ctx.save()
            ctx.translate(0, 4)
            ctx.shadowColor = dark ? "rgba(0,5,13,0.63)" : "rgba(45,74,97,0.32)"
            ctx.shadowBlur = 12
            ctx.shadowOffsetY = 5
            ctx.fillStyle = dark ? "#060e1b" : "#819bae"
            gauge.housing(ctx, r * 1.012)
            ctx.fill()
            ctx.restore()

            const edge = ctx.createLinearGradient(-r * 0.84, -r, r * 0.42, r)
            edge.addColorStop(0, dark ? "#7bc4d6" : "#7897ae")
            edge.addColorStop(0.20, dark ? "#729bad" : "#f0f9ff")
            edge.addColorStop(0.58, dark ? "#2e475c" : "#8baabb")
            edge.addColorStop(0.82, dark ? "#426575" : "#9ab2c2")
            edge.addColorStop(1, dark ? "#6aaab5" : "#6f91aa")
            const bevel = ctx.createLinearGradient(-r * 0.55, -r, r * 0.45, r)
            bevel.addColorStop(0, dark ? "#27485e" : "#e2eff6")
            bevel.addColorStop(0.39, dark ? "#111e2f" : "#adc1d0")
            bevel.addColorStop(0.72, dark ? "#0c1726" : "#c8dbe6")
            bevel.addColorStop(1, dark ? "#274655" : "#f0f8fb")
            ctx.lineWidth = 1.15
            ctx.strokeStyle = edge
            ctx.fillStyle = bevel
            gauge.housing(ctx, r)
            ctx.fill()
            ctx.stroke()

            const face = ctx.createRadialGradient(-r * 0.21, -r * 0.61, 1, 0, -r * 0.05, r * 1.16)
            face.addColorStop(0, dark ? "#1c364e" : "#fafdff")
            face.addColorStop(0.58, dark ? "#112236" : "#e7f1f8")
            face.addColorStop(1, dark ? "#07111e" : "#cfdee9")
            ctx.fillStyle = face
            ctx.strokeStyle = dark ? "rgba(146,190,213,0.17)" : "rgba(255,255,255,0.70)"
            ctx.lineWidth = 0.85
            gauge.housing(ctx, r * 0.985)
            ctx.fill()
            ctx.stroke()

            const light = ctx.createRadialGradient(0, r * 0.55, 0, 0, r * 0.57, r * 0.52)
            light.addColorStop(0, dark ? "rgba(45,94,116,0.52)" : "rgba(255,255,255,0.63)")
            light.addColorStop(1, "rgba(110,160,189,0)")
            ctx.fillStyle = light
            gauge.housing(ctx, r * 0.985)
            ctx.clip()
            ctx.beginPath()
            ctx.arc(0, r * 0.57, r * 0.52, 0, 2 * Math.PI)
            ctx.fill()
            ctx.restore()

            // Recess the scale into the face. Both rings share the pointer's pivot.
            const well = ctx.createRadialGradient(-r * 0.17, -r * 0.31, 0, 0, 0, r * 0.76)
            well.addColorStop(0, dark ? "#233e51" : "#f6fbfd")
            well.addColorStop(0.70, dark ? "#152a3c" : "#e2edf3")
            well.addColorStop(1, dark ? "#0b1927" : "#c6d6e0")
            ctx.fillStyle = well
            ctx.beginPath()
            ctx.arc(0, 0, r * 0.765, 0, 2 * Math.PI)
            ctx.closePath()
            ctx.fill()
            ctx.strokeStyle = dark ? "#527183" : "#90a9b8"
            ctx.lineWidth = 0.85
            ctx.beginPath()
            ctx.arc(0, 0, r * 0.845, gauge.start, gauge.start + gauge.sweep)
            ctx.stroke()

            const segment = gauge.sweep / 30
            const gap = segment * 0.22
            for (let i = 0; i < 30; ++i) {
                const from = gauge.start + i * segment
                gauge.trackCell(ctx, from + gap / 2, from + segment - gap / 2,
                                r * 0.774, r * 0.815, dark ? "#365365" : "#9fb6c8")
            }

            for (let i = 0; i <= 6; ++i) {
                const a = gauge.start + gauge.sweep * i / 6
                ctx.strokeStyle = dark ? "#e3eff5" : "#35576f"
                ctx.lineWidth = 2.0
                ctx.beginPath()
                ctx.moveTo(Math.cos(a) * r * 0.699, Math.sin(a) * r * 0.699)
                ctx.lineTo(Math.cos(a) * r * 0.754, Math.sin(a) * r * 0.754)
                ctx.stroke()
            }
            // One fine graduation per 10 km/h between the numbered 50 km/h marks.
            ctx.beginPath()
            for (let i = 1; i < 30; ++i) {
                if (i % 5 === 0) continue
                const a = gauge.start + gauge.sweep * i / 30
                ctx.moveTo(Math.cos(a) * r * 0.729, Math.sin(a) * r * 0.729)
                ctx.lineTo(Math.cos(a) * r * 0.751, Math.sin(a) * r * 0.751)
            }
            ctx.lineWidth = 1
            ctx.strokeStyle = dark ? "#91aabb" : "#587789"
            ctx.stroke()

            const line = ctx.createLinearGradient(-r * 0.4, 0, r * 0.4, 0)
            line.addColorStop(0, "rgba(136,174,198,0)")
            line.addColorStop(0.5, dark ? "#355367" : "#7d9db4")
            line.addColorStop(1, "rgba(136,174,198,0)")
            ctx.strokeStyle = line
            ctx.lineWidth = 1
            ctx.beginPath()
            ctx.moveTo(-r * 0.43, r * 0.30)
            ctx.lineTo(r * 0.43, r * 0.30)
            ctx.stroke()
        }
    }

    // Retain each division in the scene graph. Speed updates change opacity
    // and the needle transform without repainting a dial-sized texture.
    Repeater {
        model: gauge.roundDial ? 0 : 30
        Item {
            required property int index
            readonly property real angle: gauge.start + gauge.sweep * (index + 0.5) / 30
            x: gauge.dialX + gauge.radius * 0.795 * Math.cos(angle)
            y: gauge.dialY + gauge.radius * 0.795 * Math.sin(angle)
            rotation: angle * 180 / Math.PI
            visible: gauge.signalAvailable
            opacity: Math.max(0, Math.min(1, gauge.needlePosition / 10 - index))
            Rectangle {
                anchors.centerIn: parent
                width: gauge.radius * 0.040
                height: gauge.radius * 0.086
                radius: 1
                color: gauge.accent
                antialiasing: true
            }
        }
    }

    Item {
        x: gauge.dialX
        y: gauge.dialY
        visible: !gauge.roundDial && gauge.signalAvailable
        rotation: (gauge.start + gauge.sweep * gauge.needlePosition / 300) * 180 / Math.PI
        Canvas {
            id: needleArt
            x: -9; y: -9
            width: Math.ceil(gauge.radius * 0.78) + 18; height: 18
            onWidthChanged: requestPaint()
            onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            ctx.clearRect(0, 0, width, height)
            ctx.translate(9, 9)
            ctx.save()
            const r = gauge.radius
            const point = r * 0.758
            const needle = ctx.createLinearGradient(0, 0, point, 0)
            needle.addColorStop(0, gauge.night ? "#d6e4ef" : "#315d78")
            needle.addColorStop(0.74, gauge.night ? "#f0faff" : "#174f71")
            needle.addColorStop(1, gauge.night ? "#86f7ed" : "#007a99")
            ctx.beginPath()
            ctx.moveTo(-r * 0.035, 0)
            ctx.lineTo(r * 0.050, -2.05)
            ctx.lineTo(r * 0.54, -1.25)
            ctx.lineTo(point, 0)
            ctx.lineTo(r * 0.40, 1.45)
            ctx.lineTo(r * 0.050, 2.05)
            ctx.closePath()
            ctx.fillStyle = needle
            ctx.shadowBlur = 4
            ctx.shadowColor = gauge.night ? "#4a8d9aa1" : "#4068897a"
            ctx.fill()
            ctx.restore()

            const cap = ctx.createLinearGradient(-3, -5, 3, 5)
            cap.addColorStop(0, gauge.night ? "#d1e5ed" : "#7391a1")
            cap.addColorStop(0.47, gauge.night ? "#648597" : "#3e6278")
            cap.addColorStop(1, gauge.night ? "#304656" : "#adbec9")
            gauge.dot(ctx, 6, cap)
            gauge.dot(ctx, 4, gauge.night ? "#1a2c3a" : "#e0edf4")
            }
        }
    }

    Repeater {
        model: gauge.roundDial ? 0 : 7
        Text {
            required property int index
            readonly property real angle: gauge.start + gauge.sweep * index / 6
            readonly property real labelRadius: gauge.radius * [0.936, 0.965, 0.947, 0.910, 0.947, 0.965, 0.936][index]
            x: gauge.dialX + labelRadius * Math.cos(angle) - width / 2
            y: gauge.dialY + labelRadius * Math.sin(angle) - height / 2
            visible: gauge.radius >= 55
            text: index * 50
            color: gauge.night ? "#bcd1e0" : "#395c77"
            opacity: gauge.signalAvailable ? 1 : 0.6
            font.family: "Piboto"
            font.pixelSize: Math.min(16, gauge.radius * 0.113)
            font.weight: Font.Medium
        }
    }

    Column {
        visible: !gauge.roundDial
        anchors.horizontalCenter: parent.horizontalCenter
        y: gauge.dialY + gauge.radius * 0.185
        spacing: 1
        Text {
            objectName: "speedometerValue"
            anchors.horizontalCenter: parent.horizontalCenter
            text: gauge.signalAvailable ? Math.round(gauge.indicated) : "–"
            color: gauge.signalAvailable ? gauge.foreground : gauge.muted
            font.family: "Piboto"
            font.pixelSize: Math.min(65, gauge.radius * 0.45)
            lineHeightMode: Text.FixedHeight
            lineHeight: font.pixelSize
            font.weight: Font.Medium
            font.letterSpacing: -1.6
            font.features: ({ "tnum": 1 })
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "km/h"
            color: gauge.muted
            font.pixelSize: 13
            font.letterSpacing: 1.1
        }
    }

    Rectangle {
        visible: !gauge.roundDial
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        width: gears.width + 10
        height: 32
        radius: 7
        color: gauge.night ? "#0e1928" : "#deebf6"
        border.color: gauge.night ? "#38546a" : "#adc1d2"

        Row {
            id: gears
            anchors.centerIn: parent
            spacing: 2
            Repeater {
                model: ["P", "R", "N", "D"]
                delegate: Rectangle {
                    id: slot
                    required property string modelData
                    readonly property bool selected: gauge.gear === modelData
                    width: 35
                    height: 24
                    radius: 4
                    color: selected ? (gauge.night ? "#203f52" : "#c2dceb") : "transparent"

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        width: parent.width - 8
                        height: 1.6
                        radius: height / 2
                        color: gauge.accent
                        visible: slot.selected
                    }

                    Text {
                        anchors.centerIn: parent
                        text: slot.modelData
                        color: slot.selected ? gauge.accent : gauge.muted
                        font.pixelSize: 17
                        font.weight: slot.selected ? Font.DemiBold : Font.Normal
                    }
                }
            }
        }
    }
    Loader {
        anchors.fill: parent
        active: gauge.roundDial
        sourceComponent: RoundInstrument { instrument: gauge }
    }
}



