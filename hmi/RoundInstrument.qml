import QtQuick

Item {
    id: dial
    required property var instrument
    readonly property real span: Math.max(0, Math.min(width - 6, height - 4))
    readonly property color ink: instrument.foreground
    readonly property bool night: instrument.night
    Item {
        width: dial.span; height: width
        anchors.centerIn: parent
        Canvas {
            id: face
            visible: !dial.night
            anchors.fill: parent
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            Connections { target: dial; function onNightChanged() { face.requestPaint() } }
            onPaint: {
                const c = getContext("2d"), r = width / 2
                c.reset()
                if (r < 8) return
                c.translate(r,r)
                c.scale(r,r)
                function disc(radius, brush) {
                    c.fillStyle = brush
                    c.beginPath(); c.arc(0,0,radius,0,Math.PI*2); c.fill()
                }
                const rim = c.createLinearGradient(-0.6,-1,0.7,1)
                rim.addColorStop(0,"#90999e"); rim.addColorStop(0.15,"#31373c")
                rim.addColorStop(0.47,"#12161b"); rim.addColorStop(0.77,"#656b71"); rim.addColorStop(1,"#161a20")
                disc(0.995,rim); disc(0.965,"#15191d"); disc(0.948,"#5f6264")
                const enamel = c.createRadialGradient(-0.25,-0.42,0.04,0,0,1)
                enamel.addColorStop(0,dial.night ? "#32373b" : "#fafafa")
                enamel.addColorStop(0.65,dial.night ? "#191d21" : "#e2e4e5")
                enamel.addColorStop(1,dial.night ? "#070a0e" : "#b7bdc1")
                disc(0.941,enamel)
                c.strokeStyle = dial.ink
                for (let i=0; i<=60; i++) {
                    const angle=(146+i*248/60)*Math.PI/180
                    const major=i%6===0
                    const inner=major ? 0.815 : 0.857
                    c.lineWidth=major ? 0.016 : 0.007
                    c.beginPath(); c.moveTo(inner*Math.cos(angle),inner*Math.sin(angle))
                    c.lineTo(0.9*Math.cos(angle),0.9*Math.sin(angle)); c.stroke()
                }
            }
        }
        Image {
            anchors.fill: parent; visible: dial.night
            source: "edition2/dial-face.png"; mipmap: true
        }
        Repeater {
            model: dial.night ? 0 : 11
            Text {
                required property int index
                readonly property real angle: (146+index*24.8)*Math.PI/180
                x: (0.5+0.36*Math.cos(angle))*dial.span-width/2
                y: (0.5+0.36*Math.sin(angle))*dial.span-height/2
                text: index*30; color: dial.ink
                font.pixelSize: Math.max(10, dial.span*0.047); font.italic: true
                font.weight: Font.DemiBold
            }
        }
        Item {
            anchors.centerIn: parent
            rotation: (dial.night ? 144 : 146) + (dial.night ? 252 : 248) * dial.instrument.needlePosition/300
            visible: dial.instrument.signalAvailable
            Canvas {
                width: dial.span*0.44; height: 12; y: -6
                onWidthChanged: requestPaint()
                onPaint: {
                    const c=getContext("2d")
                    c.reset(); c.beginPath()
                    c.moveTo(0,2); c.lineTo(width-1,5.7); c.lineTo(0,9); c.closePath()
                    c.fillStyle="#e4e6e6"; c.fill(); c.strokeStyle="#72787b"; c.lineWidth=1; c.stroke()
                }
            }
        }
        Rectangle {
            anchors.centerIn: parent; width: dial.span*0.088; height: width; radius: width/2
            border.color: "#888e93"
            gradient: Gradient {
                GradientStop { position: 0; color: "#a6a9aa" }
                GradientStop { position: 0.35; color: "#53595c" }
                GradientStop { position: 1; color: "#171c20" }
            }
        }
        Image {
            anchors.centerIn: parent
            width: dial.span*0.104; height: width
            source: "edition2/dial-cap.png"; mipmap: true; visible: dial.night
        }
        Column {
            anchors.horizontalCenter: parent.horizontalCenter; y: dial.span*0.598
            spacing: 0
            Text {
                id: velocity
                objectName: "speedometerValueV2"
                anchors.horizontalCenter: parent.horizontalCenter
                text: dial.instrument.signalAvailable ? Math.round(dial.instrument.indicated) : "–"
                color: dial.ink; font.pixelSize: dial.span*0.099; font.italic: true
                transform: Scale { origin.x: velocity.width/2; xScale: 1.27 }
                font.weight: Font.DemiBold; font.features: ({"tnum":1})
            }
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: "km/h"; color: dial.instrument.muted; font.pixelSize: dial.span*0.043 }
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter; y: dial.span*0.802; spacing: dial.span*0.012
            Repeater {
                model: ["P","R","N","D"]
                Rectangle {
                    required property string modelData
                    readonly property bool selected: modelData === dial.instrument.gear
                    width: dial.span*0.073; height: dial.span*0.061; radius: height*0.24
                    color: selected ? (dial.night ? "#354653" : "#c2c9cc") : "transparent"
                    Text { anchors.centerIn: parent; text: parent.modelData; color: parent.selected ? dial.ink : dial.instrument.muted; font.bold: parent.selected; font.pixelSize: dial.span*0.043 }
                }
            }
        }
    }
}
