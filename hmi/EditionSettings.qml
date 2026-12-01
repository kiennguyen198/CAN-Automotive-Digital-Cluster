import QtQuick
import QtQuick.Controls.Basic as Basic
import QtQuick.Layouts

RowLayout {
    id: settings
    required property var host
    required property var navigation
    spacing: 14
    component Card: Rectangle {
        Layout.fillWidth: true; Layout.preferredWidth: 1; Layout.fillHeight: true
        Layout.topMargin: 12; Layout.bottomMargin: 20
        radius: 9; border.color: settings.host.line
        gradient: Gradient {
            GradientStop { position: 0; color: settings.host.night ? "#19212e" : "#f8fafb" }
            GradientStop { position: 1; color: settings.host.panel }
        }
    }
    component Copy: Text { color: settings.host.ink; font.pixelSize: 16; verticalAlignment: Text.AlignVCenter }
    component Title: Copy { font.pixelSize: 13; font.letterSpacing: 3; font.bold: true }
    component Rule: Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: settings.host.line }
    component Icon: HmiIcon { tint: settings.host.ink; Layout.preferredWidth: 24; Layout.preferredHeight: 24 }
    Card {
        ColumnLayout {
            anchors.fill: parent; anchors.margins: 17; spacing: 7
            Title { text: "DISPLAY & AUDIO" }
            Item { Layout.fillHeight:true; Layout.maximumHeight:18 }
            RowLayout {
                Layout.fillWidth: true; Layout.preferredHeight: 43; spacing: 9
                Icon { kind:"display" }
                Copy { Layout.fillWidth: true; text: "Appearance" }
                Row {
                    Repeater {
                        model: ["Light","Dark"]
                        Basic.Button {
                            required property int index
                            required property string modelData
                            id: mode
                            objectName: index ? "darkThemeV2" : "lightThemeV2"
                            width: 56; height: 36; text:modelData
                            onClicked: if (settings.host.night !== (index===1)) dashboard.toggleTheme()
                            background: Rectangle { radius:5; color: settings.host.night === (mode.index===1) ? settings.host.surface : "transparent"; border.color: mode.visualFocus ? settings.host.ink : settings.host.line }
                            contentItem: Copy { text:mode.text; horizontalAlignment:Text.AlignHCenter; font.pixelSize:14 }
                        }
                    }
                }
            }
            Rule {}
            Item { Layout.fillHeight:true; Layout.maximumHeight:12 }
            RowLayout {
                Icon { kind:"voice" }
                Copy { Layout.fillWidth:true; text:"Media volume" }
                Copy { text:Math.round(dashboard.mediaVolume*100)+"%" }
            }
            Basic.Slider {
                id: volume; Layout.fillWidth:true; Layout.leftMargin:32; implicitHeight:31
                value:dashboard.mediaVolume; onMoved:dashboard.volume(value)
                background: Rectangle { x:volume.leftPadding; width:volume.availableWidth; anchors.verticalCenter:parent.verticalCenter; height:5; radius:3; color:settings.host.line
                    Rectangle { height:5; radius:3; width:parent.width*volume.visualPosition; color:settings.host.ink }
                }
                handle: Rectangle { x:volume.leftPadding+volume.visualPosition*(volume.availableWidth-width); anchors.verticalCenter:parent.verticalCenter; width:16; height:width; radius:8; color:settings.host.ink }
            }
            Rule {}
            RowLayout {
                Layout.fillHeight:true
                Icon { kind:"route" }
                Copy { Layout.fillWidth:true; text:"Navigation voice" }
                Basic.Button {
                    id: voice
                    objectName:"voiceSettingV2"; Accessible.name:"Navigation voice"
                    enabled:!!settings.navigation; readonly property bool on:enabled && !settings.navigation.muted
                    onClicked:settings.navigation.muted=!settings.navigation.muted
                    implicitWidth:52; implicitHeight:44
                    background: Item {
                        Rectangle { anchors.centerIn:parent; width:48; height:25; radius:13; color:voice.on ? "#1ac772" : settings.host.line
                            Rectangle { x:voice.on ? 25 : 2; anchors.verticalCenter:parent.verticalCenter; width:21; height:21; radius:11; color:"white" }
                        }
                    }
                }
            }
        }
    }
    Card {
        ColumnLayout {
            anchors.fill:parent; anchors.margins:17; spacing:10
            Title { text:"CONNECTIONS" }
            Repeater {
                model:[{icon:"car",title:"Vehicle data", value:settings.host.telemetry.status,ok:settings.host.signalAvailable},
                       {icon:"locate",title:"GPS",value:settings.navigation && settings.navigation.vehiclePosition.isValid ? "Position acquired" : gpsPort ? "Waiting for fix" : "Not configured",ok:!!settings.navigation && settings.navigation.vehiclePosition.isValid}]
                ColumnLayout {
                    required property var modelData
                    Layout.fillWidth:true; Layout.fillHeight:true
                    RowLayout {
                        Layout.fillWidth:true; Layout.fillHeight:true; spacing:8
                        Icon { kind:modelData.icon }
                        Copy { text:modelData.title }
                        Item { Layout.fillWidth:true }
                        Rectangle { width:8; height:8; radius:4; color:modelData.ok ? "#26d777" : settings.host.muted }
                        Copy { text:modelData.value; Layout.maximumWidth:135; wrapMode:Text.Wrap; font.pixelSize:14 }
                    }
                    Rule {}
                }
            }
            Basic.Button {
                id: diag; Layout.fillWidth:true; implicitHeight:48; objectName:"openDiagnosticsV2"; text:"Diagnostics"; onClicked:settings.host.page=2
                background:Rectangle { color:settings.host.surface; radius:6; border.color:diag.visualFocus ? settings.host.ink : settings.host.line }
                contentItem:RowLayout { Icon {kind:"settings"} Copy { Layout.fillWidth:true; text:diag.text } Copy { text:"›"; font.pixelSize:23 } }
            }
        }
    }
}
