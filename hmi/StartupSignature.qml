import QtQuick

Rectangle {
    id: signature
    color: "#030507"
    opacity: 0
    property real progress: 0
    property bool showCrest: false

    function smooth(t) {
        const c = Math.max(0, Math.min(1, t))
        return c * c * (3 - 2 * c)
    }

    readonly property real crestFadeIn: smooth(progress / 0.14)
    readonly property real crestFadeOut: smooth((0.95 - progress) / 0.14)
    readonly property real crestAlpha: showCrest ? Math.min(crestFadeIn, crestFadeOut) : 0
    readonly property real lettering: showCrest ? Math.max(0, Math.min(1, (progress - 0.53) / 0.32)) : Math.max(0, Math.min(1, progress / 0.82))
    readonly property real markAlpha: showCrest ? 0 : Math.min(smooth(lettering / 0.24), smooth((1.0 - lettering) / 0.24))
    readonly property bool holdCar: animation.running && progress < 0.78

    function cancel() {
        animation.stop()
        opacity = 0
    }
    function play(longIntro) {
        animation.stop()
        progress = 0
        opacity = 1
        showCrest = crest.status === Image.Ready
        animation.duration = longIntro ? 1000 : 390
        animation.start()
    }

    NumberAnimation {
        id: animation
        target: signature
        property: "progress"
        from: 0
        to: 1
        onFinished: signature.opacity = 0
    }
    onProgressChanged: {
        const fadeStart = showCrest ? 0.84 : 0.78
        opacity = progress <= fadeStart ? 1 : smooth((1 - progress) / (1 - fadeStart))
    }

    // Subtle static cockpit radial backdrop — painted once on resize.
    Canvas {
        anchors.fill: parent
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            const r = Math.max(width, height) * 0.62
            const bg = ctx.createRadialGradient(width * 0.5, height * 0.48, 0, width * 0.5, height * 0.48, r)
            bg.addColorStop(0, "#0a111a")
            bg.addColorStop(0.55, "#05080d")
            bg.addColorStop(1, "#020305")
            ctx.fillStyle = bg
            ctx.fillRect(0, 0, width, height)
        }
    }

    // Warm Stuttgart-gold ambient aura behind the Porsche crest (static texture, GPU-animated).
    Canvas {
        id: crestAura
        anchors.centerIn: parent
        width: Math.min(300, parent.height * 0.625)
        height: width
        visible: signature.showCrest && opacity > 0.005
        opacity: signature.crestAlpha * 0.92
        scale: 0.86 + 0.18 * signature.smooth(signature.progress / 0.46)
        onWidthChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            const c = width / 2
            const glow = ctx.createRadialGradient(c, c, width * 0.04, c, c, c)
            glow.addColorStop(0, "rgba(222, 178, 96, 0.30)")
            glow.addColorStop(0.36, "rgba(182, 130, 54, 0.13)")
            glow.addColorStop(0.70, "rgba(120, 82, 32, 0.04)")
            glow.addColorStop(1, "rgba(0, 0, 0, 0)")
            ctx.fillStyle = glow
            ctx.fillRect(0, 0, width, height)
        }
    }

    Image {
        id: crest
        source: "brands/porsche-crest.png"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: (1 - signature.smooth(signature.progress / 0.38)) * 5
        width: Math.min(90, parent.height * 0.1875)
        height: width * 4 / 3
        smooth: true
        visible: signature.showCrest && opacity > 0.005
        opacity: signature.crestAlpha
        scale: 0.93 + 0.07 * signature.smooth(signature.progress / 0.45)
        Canvas {
            anchors.fill: parent
            property real sweep: signature.progress * 2.9 - 0.72
            onSweepChanged: if (visible) requestPaint()
            onPaint: {
                const ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                if (sweep <= -0.6 || sweep >= 1.7)
                    return
                ctx.beginPath()
                ctx.moveTo(1, height * 0.05)
                ctx.quadraticCurveTo(width * 0.5, -height * 0.03, width - 1, height * 0.05)
                ctx.lineTo(width - 1, height * 0.57)
                ctx.quadraticCurveTo(width * 0.96, height * 0.9, width / 2, height - 1)
                ctx.quadraticCurveTo(width * 0.04, height * 0.9, 1, height * 0.57)
                ctx.closePath()
                const x = width * sweep
                const light = ctx.createLinearGradient(x - 24, 0, x + 24, 24)
                light.addColorStop(0, "transparent")
                light.addColorStop(0.42, "rgba(255, 246, 218, 0.16)")
                light.addColorStop(0.50, "rgba(255, 250, 232, 0.34)")
                light.addColorStop(0.58, "rgba(255, 240, 198, 0.16)")
                light.addColorStop(1, "transparent")
                ctx.fillStyle = light
                ctx.fill()
            }
        }
    }

    // Subtle cool-platinum ambient wash behind the PORSCHE wordmark.
    Canvas {
        anchors.centerIn: parent
        width: Math.min(parent.width * 0.72, 580)
        height: Math.min(parent.height * 0.34, 164)
        visible: opacity > 0.005
        opacity: signature.markAlpha * 0.8
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            ctx.save()
            ctx.translate(width / 2, height / 2)
            ctx.scale(1, height / width)
            const r = width / 2
            const wash = ctx.createRadialGradient(0, 0, r * 0.05, 0, 0, r)
            wash.addColorStop(0, "rgba(186, 208, 230, 0.14)")
            wash.addColorStop(0.55, "rgba(130, 160, 192, 0.05)")
            wash.addColorStop(1, "rgba(0, 0, 0, 0)")
            ctx.fillStyle = wash
            ctx.fillRect(-r, -r, r * 2, r * 2)
            ctx.restore()
        }
    }

    Item {
        id: mark
        width: Math.round(parent.width * 0.51)
        height: Math.round(width / 15)
        anchors.centerIn: parent
        opacity: signature.markAlpha
        scale: 0.975 + 0.03 * signature.smooth(signature.lettering)
        Image {
            id: base
            anchors.fill: parent
            source: "brands/porsche-wordmark-night.svg"
            sourceSize.width: 900
            opacity: 0.74
        }
        // Overlapping strips brighten only the lettering, including on the Pi renderer.
        Repeater {
            model: 5
            Item {
                required property int index
                width: mark.width * (0.42 - index * 0.075)
                height: mark.height
                x: mark.width * (signature.lettering * 1.65 - 0.33) - width / 2
                clip: true
                Image {
                    x: -parent.x
                    width: mark.width
                    height: mark.height
                    source: base.source
                    sourceSize.width: 900
                    opacity: 0.28
                }
            }
        }
    }

    // Minimal silver cockpit horizon accent line beneath the wordmark.
    Item {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: mark.bottom
        anchors.topMargin: 16
        width: Math.round(mark.width * 0.66 * signature.smooth(signature.lettering / 0.42))
        height: 3
        visible: width > 2 && opacity > 0.005
        opacity: signature.markAlpha * 0.72
        Rectangle {
            anchors.centerIn: parent
            width: parent.width
            height: 1
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop { position: 0.22; color: "#7690a8" }
                GradientStop { position: 0.50; color: "#dbe8f4" }
                GradientStop { position: 0.78; color: "#7690a8" }
                GradientStop { position: 1.0; color: "transparent" }
            }
        }
    }
}
