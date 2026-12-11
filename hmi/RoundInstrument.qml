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
        Image {
            anchors.fill: parent
            visible: dial.night
            source: "edition2/dial-face.png"
            mipmap: true
        }
        Canvas {
            id: face
            anchors.fill: parent
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            Connections { target: dial; function onNightChanged() { face.requestPaint() } }
            onPaint: {
                const c = getContext("2d"), r = width / 2
                c.reset()
                if (r < 8) return
                c.translate(r, r)
                c.scale(r, r)
                function disc(radius, brush) {
                    c.fillStyle = brush
                    c.beginPath(); c.arc(0, 0, radius, 0, Math.PI * 2); c.fill()
                }
                function ring(inner, outer, brush) {
                    c.strokeStyle = brush
                    c.lineWidth = outer - inner
                    c.beginPath()
                    c.arc(0, 0, (inner + outer) / 2, 0, 2 * Math.PI)
                    c.stroke()
                }
                // A continuous machined lip catches the same light in both modes.
                const metal = c.createLinearGradient(-0.68, -0.86, 0.75, 0.94)
                metal.addColorStop(0, dial.night ? "#313840" : "#89929a")
                metal.addColorStop(0.28, dial.night ? "#151b22" : "#53606a")
                metal.addColorStop(0.65, dial.night ? "#0d1219" : "#35404a")
                metal.addColorStop(1, dial.night ? "#29313b" : "#737e88")
                ring(0.918, 1, metal)
                // Thin, opposing reflections keep the rim distinct from the fascia.
                const silver = c.createLinearGradient(-0.25,-1,0.4,0.97)
                silver.addColorStop(0,dial.night ? "#535f6b" : "#bdc6cd")
                silver.addColorStop(.09,dial.night ? "#9ba4ac" : "#fbfdff")
                silver.addColorStop(.26,dial.night ? "#323d48" : "#a1aab1")
                silver.addColorStop(.56,dial.night ? "#131a22" : "#4f5a65")
                silver.addColorStop(.84,dial.night ? "#464f59" : "#bac6ce")
                silver.addColorStop(1,dial.night ? "#a4aaaf" : "#f7f8f8")
                ring(.970, .981, silver)
                ring(.943, .950, dial.night ? "#05090e" : "#38444e")
                ring(.930, .937, silver)
                ring(.990, 1, dial.night ? "#101823" : "#a4b2bf")
                ring(0.918, 0.927, "#232a30")
                if (dial.night) return

                const bevel = c.createLinearGradient(-0.45, -0.9, 0.55, 0.93)
                bevel.addColorStop(0, "#f8fafb"); bevel.addColorStop(0.22, "#a1aab0")
                bevel.addColorStop(0.55, "#525c65"); bevel.addColorStop(0.86, "#d9dfe2")
                bevel.addColorStop(1, "#78848e")
                disc(0.918, bevel)
                disc(0.886, "#343e48")
                disc(0.875, "#a1aab1")
                const enamel = c.createRadialGradient(-0.20, -0.35, 0.05, 0, 0, 0.87)
                enamel.addColorStop(0, "#fdfefe"); enamel.addColorStop(0.66, "#e5ebef")
                enamel.addColorStop(0.91, "#c6cfd7"); enamel.addColorStop(1, "#8595a2")
                disc(0.869, enamel)
                const track = c.createRadialGradient(0, 0, 0.743, 0, 0, 0.866)
                track.addColorStop(0, "#82909a"); track.addColorStop(0.08, "#4e5b65")
                track.addColorStop(0.63, "#424d57"); track.addColorStop(1, "#222a32")
                c.strokeStyle = track
                c.lineWidth = 0.123
                c.beginPath()
                c.arc(0, 0, 0.8045, 138*Math.PI/180, 402*Math.PI/180)
                c.stroke()
                const center = c.createRadialGradient(-0.13, -0.22, 0.015, 0, 0, 0.49)
                center.addColorStop(0, "#f9fafb"); center.addColorStop(0.88, "#dce3e9")
                center.addColorStop(1, "#b3bec9")
                // Let the inner bevel disappear behind the speed and unit.
                c.save()
                c.beginPath(); c.arc(0, 0, 0.488, 0, 2*Math.PI); c.clip()
                disc(0.488, bevel); disc(0.482, silver); disc(0.473, center)
                const fade = c.createLinearGradient(0, 0.14, 0, 0.46)
                fade.addColorStop(0, "rgba(224,228,230,0)")
                fade.addColorStop(1, "#e0e4e6")
                c.fillStyle = fade; c.fillRect(-0.49, 0.14, 0.98, 0.36)
                c.restore()
                for (let i = 0; i <= 60; ++i) {
                    const angle = (144 + i * 252 / 60) * Math.PI / 180
                    const major = i % 6 === 0
                    const inner = major ? 0.752 : 0.79
                    c.strokeStyle = major ? "#f8f9f9" : "#c1c9cf"
                    c.lineWidth = major ? 0.014 : 0.006
                    c.beginPath(); c.moveTo(inner*Math.cos(angle), inner*Math.sin(angle))
                    c.lineTo(0.823*Math.cos(angle), 0.823*Math.sin(angle)); c.stroke()
                }
            }
        }
        Repeater {
            model: dial.night ? 0 : 11
            Text {
                required property int index
                readonly property real angle: (144+index*25.2)*Math.PI/180
                x: (0.5+0.312*Math.cos(angle))*dial.span-width/2
                y: (0.5+0.332*Math.sin(angle))*dial.span-height/2
                text: index*30; color: dial.ink
                font.pixelSize: Math.max(10, dial.span*0.048); font.italic: true
                font.weight: Font.DemiBold
            }
        }
        Item {
            anchors.centerIn: parent
            rotation: 144 + 252 * dial.instrument.needlePosition/300
            visible: dial.instrument.signalAvailable || dial.instrument.sweeping
            Canvas {
                width: dial.span*0.416; height: 14; y: -7
                onWidthChanged: requestPaint()
                onPaint: {
                    const c=getContext("2d")
                    c.reset(); c.beginPath()
                    c.moveTo(0,4); c.lineTo(width-1,6.4); c.lineTo(width-1,7.4); c.lineTo(0,10); c.closePath()
                    const paint=c.createLinearGradient(0,0,width,0)
                    paint.addColorStop(0,"#a32930"); paint.addColorStop(.48,"#e64d46"); paint.addColorStop(1,"#ff7664")
                    c.fillStyle=paint; c.fill()
                    c.beginPath(); c.moveTo(2,4.5); c.lineTo(width-2,6.6)
                    c.strokeStyle="#ffb0a3"; c.lineWidth=.9; c.stroke()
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
            source: "edition2/dial-cap.png"; mipmap: true
        }
        Column {
            anchors.horizontalCenter: parent.horizontalCenter; y: dial.span*0.555
            spacing: -2
            Text {
                id: velocity
                objectName: "speedometerValueV2"
                anchors.horizontalCenter: parent.horizontalCenter
                text: dial.instrument.signalAvailable ? Math.round(dial.instrument.indicated) : "–"
                color: dial.ink; font.pixelSize: dial.span*0.135
                font.family: "Noto Sans"; font.weight: Font.Medium; font.features: ({"tnum":1})
            }
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: "km/h"; color: dial.instrument.muted; font.pixelSize: dial.span*0.039 }
        }
        Item {
            id: gearSelector
            readonly property int activeIndex: dial.instrument.gear === "P" ? 0
                : dial.instrument.gear === "R" ? 1
                : dial.instrument.gear === "N" ? 2
                : dial.instrument.gear === "D" ? 3 : -1
            readonly property real slotW: dial.span * 0.076
            readonly property real slotH: dial.span * 0.064
            readonly property real gap: dial.span * 0.012
            anchors.horizontalCenter: parent.horizontalCenter
            y: dial.span * 0.800
            width: slotW * 4 + gap * 3
            height: slotH
            Rectangle {
                visible: gearSelector.activeIndex >= 0
                x: Math.max(0, gearSelector.activeIndex) * (gearSelector.slotW + gearSelector.gap)
                width: gearSelector.slotW
                height: gearSelector.slotH
                radius: height * 0.26
                color: dial.instrument.gear === "R"
                       ? (dial.night ? "#56252c" : "#f5d0d2")
                       : (dial.night ? "#edf3f6" : "#273341")
                border.width: 1
                border.color: dial.instrument.gear === "R"
                              ? (dial.night ? "#d45d66" : "#c43c46")
                              : (dial.night ? "#ffffff" : "#354655")
                // A gear change is authoritative. Do not sweep through intervening gears.
            }
            Row {
                anchors.fill: parent
                spacing: gearSelector.gap
                Repeater {
                    model: ["P", "R", "N", "D"]
                    Item {
                        required property string modelData
                        readonly property bool selected: modelData === dial.instrument.gear
                        width: gearSelector.slotW; height: gearSelector.slotH
                        Text {
                            anchors.centerIn: parent
                            text: parent.modelData
                            color: !parent.selected ? dial.instrument.muted
                                   : parent.modelData === "R" ? (dial.night ? "#ffd1d4" : "#94172a")
                                   : (dial.night ? "#131b25" : "#ffffff")
                            font.bold: parent.selected
                            font.pixelSize: dial.span * 0.043
                        }
                    }
                }
            }
        }
    }
}
