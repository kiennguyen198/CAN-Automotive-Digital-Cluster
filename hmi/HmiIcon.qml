import QtQuick

Canvas {
    id: icon
    required property string kind
    property color tint: "#f1f3f5"
    onTintChanged: requestPaint()
    onKindChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onAvailableChanged: if (available) requestPaint()
    onVisibleChanged: if (visible && available) requestPaint()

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
        case "sun":
            ctx.arc(12,12,4.7,0,2*Math.PI)
            for (let k=0;k<8;k++) {
                const phi=k*Math.PI/4
                ctx.moveTo(12+7.65*Math.cos(phi),12+7.65*Math.sin(phi))
                ctx.lineTo(12+10.4*Math.cos(phi),12+10.4*Math.sin(phi))
            }
            break
        case "wifi":
            for (const r of [14.4,10.1,5.8]) {
                const start=1.235*Math.PI
                ctx.moveTo(12+r*Math.cos(start),20+r*Math.sin(start))
                ctx.arc(12,20,r,start,1.765*Math.PI)
            }
            ctx.moveTo(13,19);ctx.arc(12,19,1,0,2*Math.PI)
            break
        case "bt":
            ctx.moveTo(5.5,6);ctx.lineTo(17.5,16.5);ctx.lineTo(11.5,21.5);ctx.lineTo(11.5,2.5)
            ctx.lineTo(17.5,7.5);ctx.lineTo(5.5,18)
            break
        case "browser-back":
            ctx.moveTo(20,12); ctx.lineTo(4,12)
            ctx.moveTo(11,5); ctx.lineTo(4,12); ctx.lineTo(11,19)
            break
        case "reload":
            ctx.arc(12,12,8,0.08*Math.PI,1.77*Math.PI)
            ctx.moveTo(18.2,2.4); ctx.lineTo(18.2,7.2); ctx.lineTo(13.4,7.2)
            break
        case "return":
            ctx.moveTo(14.5,5.25);ctx.lineTo(7.75,12);ctx.lineTo(14.5,18.75)
            break
        case "star":
        case "star-fill":
            for (let i=0; i<10; ++i) {
                const angle=-Math.PI/2 + i*Math.PI/5
                const r=i%2 ? 5.2 : 10
                if (i===0) ctx.moveTo(12,2.5)
                else ctx.lineTo(12+Math.cos(angle)*r,12.5+Math.sin(angle)*r)
            }
            ctx.closePath()
            if (kind==="star-fill") ctx.fill()
            break
        case "broadcast":
            ctx.moveTo(12,12); ctx.lineTo(12,21)
            ctx.moveTo(10,21); ctx.lineTo(14,21)
            for (const r of [4, 8]) {
                for (const side of [0, Math.PI]) {
                    const start = side - 0.84
                    ctx.moveTo(12+r*Math.cos(start),10+r*Math.sin(start))
                    ctx.arc(12,10,r,start,side+0.84)
                }
            }
            ctx.moveTo(13.5,10); ctx.arc(12,10,1.5,0,2*Math.PI)
            break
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
        case "skip-back":
        case "skip-forward":
            if (kind === "skip-back") { ctx.translate(24,0); ctx.scale(-1,1) }
            for (const dx of [0,9.4]) {
                ctx.moveTo(2+dx,6.2)
                ctx.quadraticCurveTo(2+dx,4.5,3.6+dx,5.4)
                ctx.lineTo(12.4+dx,11.1)
                ctx.quadraticCurveTo(13.8+dx,12,12.4+dx,12.9)
                ctx.lineTo(3.6+dx,18.6)
                ctx.quadraticCurveTo(2+dx,19.5,2+dx,17.8)
                ctx.closePath()
            }
            ctx.fill()
            return
        case "bars":
            for (const x of [5.5,13.6]) {
                ctx.moveTo(x+1.3,4); ctx.lineTo(x+3.7,4)
                ctx.quadraticCurveTo(x+5,4,x+5,5.3)
                ctx.lineTo(x+5,18.7); ctx.quadraticCurveTo(x+5,20,x+3.7,20)
                ctx.lineTo(x+1.3,20);ctx.quadraticCurveTo(x,20,x,18.7)
                ctx.lineTo(x,5.3);ctx.quadraticCurveTo(x,4,x+1.3,4)
                ctx.closePath()
            }
            ctx.fill()
            return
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
