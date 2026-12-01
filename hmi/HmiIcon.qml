import QtQuick

Canvas {
    id: icon
    required property string kind
    property color tint: "#f1f3f5"
    onTintChanged: requestPaint()
    onKindChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d")
        ctx.reset()
        ctx.clearRect(0, 0, width, height)
        ctx.scale(width / 24, height / 24)
        ctx.strokeStyle = tint
        ctx.fillStyle = tint
        ctx.lineWidth = 1.65
        ctx.lineCap = "round"
        ctx.lineJoin = "round"
        ctx.beginPath()
        switch (kind) {
        case "display":
            ctx.rect(2,4,20,14)
            ctx.moveTo(12,18); ctx.lineTo(12,21)
            ctx.moveTo(8,21); ctx.lineTo(16,21)
            break
        case "voice":
        case "voice-off":
            ctx.moveTo(3, 9); ctx.lineTo(7, 9); ctx.lineTo(12, 5)
            ctx.lineTo(12, 19); ctx.lineTo(7, 15); ctx.lineTo(3, 15); ctx.closePath()
            if (kind === "voice") {
                ctx.moveTo(15, 8); ctx.quadraticCurveTo(20, 12, 15, 16)
                ctx.moveTo(18, 5); ctx.quadraticCurveTo(25, 12, 18, 19)
            } else {
                ctx.moveTo(16, 9); ctx.lineTo(22, 15); ctx.moveTo(22, 9); ctx.lineTo(16, 15)
            }
            break
        case "previous":
        case "next":
        case "play":
            if (kind === "previous") { ctx.translate(24, 0); ctx.scale(-1, 1) }
            ctx.moveTo(6, 4); ctx.lineTo(18, 12); ctx.lineTo(6, 20)
            ctx.closePath(); ctx.fill()
            if (kind !== "play") ctx.fillRect(18, 4, 2.5, 16)
            return
        case "pause":
            ctx.fillRect(6, 4, 4, 16)
            ctx.fillRect(14, 4, 4, 16)
            return
        case "stop":
            ctx.fillRect(6, 6, 12, 12)
            return
        case "gauge":
            ctx.arc(12, 13, 9, Math.PI * 0.83, Math.PI * 2.17)
            ctx.moveTo(6, 17.5); ctx.lineTo(18, 17.5)
            ctx.moveTo(12, 13); ctx.lineTo(16.5, 8)
            ctx.moveTo(13.2, 13); ctx.arc(12, 13, 1.2, 0, 2 * Math.PI)
            break
        case "power":
            ctx.arc(12, 12.5, 7.5, -Math.PI / 3, 4 * Math.PI / 3)
            ctx.moveTo(12, 3); ctx.lineTo(12, 11)
            break
        case "info":
            ctx.arc(12, 12, 9, 0, 2 * Math.PI)
            ctx.moveTo(12, 11); ctx.lineTo(12, 17)
            ctx.moveTo(12, 7.3); ctx.lineTo(12, 7.5)
            break
        case "route":
            ctx.moveTo(3, 11); ctx.lineTo(21, 3); ctx.lineTo(15, 21)
            ctx.lineTo(11, 14); ctx.closePath()
            break
        case "locate":
            ctx.arc(12, 12, 6.5, 0, 2 * Math.PI)
            ctx.moveTo(12, 2); ctx.lineTo(12, 6)
            ctx.moveTo(12, 18); ctx.lineTo(12, 22)
            ctx.moveTo(2, 12); ctx.lineTo(6, 12)
            ctx.moveTo(18, 12); ctx.lineTo(22, 12)
            ctx.moveTo(14, 12); ctx.arc(12, 12, 2, 0, 2 * Math.PI)
            break
        case "turn-right":
            ctx.lineWidth = 2.5
            ctx.moveTo(5, 20)
            ctx.lineTo(5, 13)
            ctx.quadraticCurveTo(5, 8, 10, 8)
            ctx.lineTo(20, 8)
            ctx.moveTo(15, 3)
            ctx.lineTo(20, 8)
            ctx.lineTo(15, 13)
            break
        case "car":
            ctx.moveTo(3, 13); ctx.lineTo(6, 7); ctx.quadraticCurveTo(12, 4, 18, 7)
            ctx.lineTo(21, 13); ctx.lineTo(21, 19); ctx.lineTo(18, 19)
            ctx.lineTo(17, 17); ctx.lineTo(7, 17); ctx.lineTo(6, 19)
            ctx.lineTo(3, 19); ctx.closePath()
            ctx.moveTo(5, 12); ctx.lineTo(19, 12)
            ctx.moveTo(6, 14.5); ctx.lineTo(8, 14.5)
            ctx.moveTo(16, 14.5); ctx.lineTo(18, 14.5)
            break
        case "music":
            ctx.moveTo(9, 17); ctx.lineTo(9, 6); ctx.lineTo(20, 3); ctx.lineTo(20, 14)
            ctx.moveTo(9, 9); ctx.lineTo(20, 6)
            ctx.moveTo(9, 17); ctx.ellipse(4, 16, 5, 4)
            ctx.moveTo(20, 14); ctx.ellipse(15, 13, 5, 4)
            break
        case "settings":
            for (let i = 0; i < 32; ++i) {
                const angle = i * Math.PI / 16
                const radius = i % 4 === 1 || i % 4 === 2 ? 10 : 8
                const x = 12 + radius * Math.cos(angle)
                const y = 12 + radius * Math.sin(angle)
                if (i === 0)
                    ctx.moveTo(x, y)
                else
                    ctx.lineTo(x, y)
            }
            ctx.closePath()
            ctx.moveTo(15, 12); ctx.arc(12, 12, 3, 0, 2 * Math.PI)
            break
        case "temperature":
            ctx.moveTo(9, 15); ctx.lineTo(9, 5); ctx.arc(12, 5, 3, Math.PI, 0)
            ctx.lineTo(15, 15); ctx.arc(12, 18, 4.25, -Math.PI / 4, 5 * Math.PI / 4)
            ctx.closePath()
            ctx.moveTo(12, 10); ctx.lineTo(12, 18)
            break
        case "seatbelt":
            ctx.moveTo(15, 5); ctx.arc(12, 5, 3, 0, Math.PI * 2)
            ctx.moveTo(6, 19); ctx.lineTo(7, 13); ctx.quadraticCurveTo(8, 10, 12, 10)
            ctx.quadraticCurveTo(16, 10, 17, 13); ctx.lineTo(18, 19)
            ctx.moveTo(17, 9.5); ctx.lineTo(8, 20); ctx.lineTo(17, 20)
            break
        case "humidity":
            ctx.moveTo(12, 3); ctx.bezierCurveTo(10, 7, 5, 12, 5, 15.5)
            ctx.bezierCurveTo(5, 24, 19, 24, 19, 15.5)
            ctx.bezierCurveTo(19, 12, 14, 7, 12, 3)
            ctx.closePath()
            ctx.moveTo(8, 16); ctx.quadraticCurveTo(8, 19, 11, 19)
            break
        }
        ctx.stroke()
    }
}
