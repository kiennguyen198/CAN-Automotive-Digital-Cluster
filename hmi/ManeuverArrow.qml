import QtQuick

Canvas {
    required property int direction
    property color tint: "white"
    onDirectionChanged: requestPaint()
    onTintChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onAvailableChanged: if (available) requestPaint()
    onVisibleChanged: if (visible && available) requestPaint()
    onPaint: {
        const c = getContext("2d")
        c.reset(); c.scale(width/60,height/60)
        c.strokeStyle = tint; c.fillStyle = tint
        c.lineWidth = 7; c.lineCap = "round"; c.lineJoin = "round"
        const d = direction
        if (d >= 7) { c.translate(60,0); c.scale(-1,1) }
        c.beginPath()
        let x = 30, y = 6, angle = 0
        if (d < 2) { c.moveTo(30,52); c.lineTo(30,14) }
        else if (d === 6 || d === 7) {
            c.moveTo(14,51); c.lineTo(14,25); c.bezierCurveTo(14,4,44,4,44,25); c.lineTo(44,32)
            x=44; y=43; angle=Math.PI
        } else if ([2,3,10,11].includes(d)) {
            c.moveTo(18,52); c.lineTo(18,38); c.quadraticCurveTo(18,31,23,26); c.lineTo(42,11)
            x=48; y=6; angle=0.9
        } else {
            c.moveTo(15,51); c.lineTo(15,33); c.quadraticCurveTo(15,20,28,20); c.lineTo(43,20)
            x=55; y=20; angle=Math.PI/2
        }
        c.stroke(); c.translate(x,y); c.rotate(angle)
        c.beginPath(); c.moveTo(0,0); c.lineTo(11,14); c.lineTo(-11,14); c.closePath(); c.fill()
    }
}
