import QtQuick

// One static, resolution-independent drawing per weather condition.
Canvas {
    id: icon
    property int code: -1
    property bool daytime: true
    property bool night: false
    property bool hero: false
    property bool outline: false
    property color accent: night ? "#88c7ff" : "#1767b0"
    readonly property color stroke: night ? "#e2ebf6" : "#30455e"
    readonly property color warm: night ? "#ffd18b" : "#b16710"
    onCodeChanged: requestPaint()
    onDaytimeChanged: requestPaint()
    onNightChanged: requestPaint()
    onHeroChanged: requestPaint()
    onAccentChanged: requestPaint()
    onVisibleChanged: if (visible) requestPaint()
    onPaint: {
        const c = getContext("2d")
        c.reset()
        c.scale(width / 64, height / 64)
        c.lineCap = "round"
        c.lineJoin = "round"
        c.lineWidth = hero ? 3.2 : 4.4
        const rain = (code >= 51 && code <= 67) || (code >= 80 && code <= 82)
        const storm = code >= 95
        const snow = (code >= 71 && code <= 77) || code === 85 || code === 86
        const fog = code === 45 || code === 48
        const partial = code === 1 || code === 2 || code === 80 || code === 81 || outline
        const clear = code === 0
        const ink = outline ? accent : stroke
        function segment(x,y,u,v) { c.moveTo(x,y); c.lineTo(u,v) }
        if (code < 0 && !outline) {
            c.strokeStyle = ink
            c.beginPath(); segment(21,32,43,32); c.stroke()
            return
        }
        if (clear || partial) {
            c.save()
            if (partial) {
                c.beginPath()
                c.moveTo(0,0); c.lineTo(64,0); c.lineTo(64,37)
                c.lineTo(50,37); c.bezierCurveTo(44,14,13,12,9,37)
                c.lineTo(0,37); c.closePath(); c.clip()
                c.translate(45,19); c.scale(.57,.57)
                c.lineWidth = hero ? 5.3 : 7
            } else c.translate(32,32)
            if (daytime || outline) {
                c.strokeStyle = outline ? accent : warm
                c.beginPath(); c.arc(0,0,15,0,2*Math.PI); c.stroke()
                c.beginPath()
                for(let i=0;i<8;i++) {
                    const a=i*Math.PI/4, dx=Math.cos(a), dy=Math.sin(a)
                    segment(22*dx,22*dy,28*dx,28*dy)
                }
                c.stroke()
            } else {
                c.strokeStyle = ink
                c.beginPath(); c.moveTo(-3,-23)
                c.bezierCurveTo(-16,-21,-24,-11,-23,2)
                c.bezierCurveTo(-22,15,-11,24,2,23)
                c.bezierCurveTo(13,22,20,15,23,6)
                c.bezierCurveTo(5,10,-9,-6,-3,-23)
                c.closePath(); c.stroke()
            }
            c.restore()
        }
        if (clear) return
        const wet = storm || rain || snow || fog
        c.save()
        if (partial) {
            c.translate(0, wet ? 5 : 12)
            c.scale(.86,.86)
        } else c.translate(0,wet ? -6 : 1)
        c.strokeStyle = ink
        c.beginPath(); c.moveTo(16,48)
        c.bezierCurveTo(2,48,1,27,15,26)
        c.bezierCurveTo(19,6,46,8,48,26)
        c.bezierCurveTo(63,26,63,48,49,48)
        c.closePath(); c.stroke()
        c.restore()
        c.strokeStyle = accent
        c.beginPath()
        if (fog) {
            c.strokeStyle = ink
            segment(12,50,49,50); segment(22,58,54,58)
        } else if (storm) {
            c.strokeStyle = warm
            c.moveTo(34,48); c.lineTo(28,54); c.lineTo(36,54); c.lineTo(30,61)
        } else if (snow) {
            for (let x of [18,32,46]) {
                const y=x===32 ? 56 : 52
                segment(x-3,y,x+3,y); segment(x,y-3,x,y+3)
            }
        } else if (rain) {
            for(let i=0;i<3;i++) {
                const x=(partial?16:21)+i*12
                segment(x,50,x-3,56+(i%2)*4)
            }
        }
        c.stroke()
    }
}
