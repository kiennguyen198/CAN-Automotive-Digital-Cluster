import QtQuick
import QtQuick.Controls.Basic as Basic
import QtQuick.Layouts

Item {
    id: settings
    required property var host
    required property var navigation
    property string category: ""
    readonly property var state: piControls.status
    function current(kind) {
        const items = state[kind] || []
        for (let i=0; i<items.length; i++) if (items[i].active) return items[i].name
        return kind === "audio" ? "Unavailable" : "Not connected"
    }
    Loader {
        anchors.fill: parent; anchors.topMargin: 3; anchors.bottomMargin: 3
        active: settings.category !== ""
        sourceComponent: settings.category === "gps" ? gpsPanel : devices
        Component { id: devices; DevicePanel { host:settings.host; category:settings.category; onBack:settings.category="" } }
    }
    readonly property bool dual: typeof gpsInputs !== "undefined" && !!gpsInputs
    readonly property var gps: dual ? gpsInputs.status : ({})
    Component {
        id: gpsPanel
        ColumnLayout {
            spacing: 10
            RowLayout {
                Layout.fillWidth:true
                Basic.Button {
                    id: gpsBack
                    objectName: "gpsBack"
                    implicitWidth: 115; implicitHeight: 44
                    background: Rectangle { radius: 14; color: gpsBack.down ? settings.host.line : settings.host.surface }
                    contentItem: Copy { text: "‹   Settings"; horizontalAlignment: Text.AlignHCenter }
                    onClicked: settings.category = ""
                }
                Title { text:"GPS source"; Layout.leftMargin: 10 }
                Item { Layout.fillWidth: true }
                Rectangle { width:8; height:8; radius:4; color:settings.gps.active ? "#26d777" : settings.host.muted }
                Copy { text: settings.gps.active ? settings.gps.active + " connected" : "Waiting for fix"; color:settings.host.muted; Layout.rightMargin:10 }
            }
            RowLayout {
                Layout.fillHeight:true; Layout.fillWidth:true; spacing:12
                Repeater {
                    model:["Auto", "External GPS", "Phone GPS"]
                    Basic.Button {
                        id: option
                        required property string modelData
                        required property int index
                        objectName: "gpsMode" + index
                        readonly property bool selected: settings.gps.mode === modelData
                        Layout.fillWidth:true; Layout.preferredWidth:1; Layout.fillHeight:true
                        padding:16
                        onClicked: gpsInputs.select(modelData)
                        background: Rectangle {
                            radius: 18
                            color: option.down ? settings.host.line : option.selected ? settings.host.surface : settings.host.panel
                            border.color: option.selected ? settings.host.ink : settings.host.line
                            border.width: option.selected ? 2 : 1
                        }
                        contentItem: ColumnLayout {
                            spacing:6
                            RowLayout {
                                Title { text:option.modelData; font.pixelSize:19; Layout.fillWidth:true }
                                Rectangle {
                                    width:20; height:20; radius:10; color:"transparent"
                                    border.width:2; border.color:option.selected ? settings.host.ink : settings.host.muted
                                    Rectangle { anchors.centerIn:parent; width:10; height:10; radius:5; visible:option.selected; color:settings.host.ink }
                                }
                            }
                            Copy {
                                Layout.fillWidth:true; Layout.fillHeight:true; wrapMode:Text.WordWrap
                                color:settings.host.muted; font.pixelSize:15
                                text:["Use NEO first. Switch to the phone if GPS is lost.", "Use only the NEO-6M connected to the Pi.", "Use only the location shared over Wi-Fi."][option.index]
                            }
                            Copy {
                                Layout.fillWidth:true; elide:Text.ElideRight; font.pixelSize:14
                                text:option.index === 0 ? (!option.selected ? "Off" : settings.gps.active ? "Using " + settings.gps.active : "No position") : option.index === 1 ? settings.gps.neo : settings.gps.phone
                                color:settings.host.ink; font.weight:Font.DemiBold
                            }
                        }
                    }
                }
            }
            Rectangle {
                Layout.fillWidth:true; Layout.preferredHeight:62; radius:15; color:settings.host.panel; border.color:settings.host.line
                RowLayout {
                    anchors.fill: parent; anchors.margins:14; spacing:10
                    Icon { kind:settings.gps.mode === "External GPS" ? "locate" : "wifi" }
                    Copy { text:settings.gps.mode === "External GPS" ? "NEO-6M" : "Phone · NMEA over UDP"; Layout.fillWidth:true }
                    Copy { text:settings.gps.mode === "External GPS" ? "GPIO 15   ·   9600 baud" : settings.gps.endpoint || settings.gps.phone; font.weight: Font.DemiBold }
                }
            }
        }
    }
    component Card: Rectangle {
        Layout.fillWidth: true; Layout.preferredWidth: 1; Layout.fillHeight: true
        Layout.topMargin: 3; Layout.bottomMargin: 3
        radius: 19; border.color: settings.host.line
        gradient: Gradient {
            GradientStop { position: 0; color: settings.host.night ? "#1b2430" : "#ffffff" }
            GradientStop { position: 1; color: settings.host.panel }
        }
    }
    component Copy: Text { color: settings.host.ink; font.pixelSize: 16; verticalAlignment: Text.AlignVCenter }
    component Title: Copy { font.pixelSize: 20; font.weight: Font.DemiBold }
    component Rule: Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: settings.host.line }
    component Icon: HmiIcon { tint: settings.host.muted; Layout.preferredWidth: 22; Layout.preferredHeight: 22 }
    RowLayout {
        anchors.fill: parent; visible: settings.category === ""; spacing: 14
    Card {
        ColumnLayout {
            anchors.fill: parent; anchors.margins: 17; spacing: 4
            Title { text: "Display & audio" }
            Item { Layout.fillHeight:true; Layout.maximumHeight:6 }
            RowLayout {
                Layout.fillWidth: true; Layout.preferredHeight: 43; spacing: 9
                Icon { kind:"display" }
                Copy { Layout.fillWidth: true; text: "Appearance" }
                Rectangle {
                    implicitWidth: 139; implicitHeight: 40; radius: 20
                    color: settings.host.night ? "#0d141d" : "#e5ebf0"
                    Rectangle {
                        height: 34; width: (parent.width-6)/2
                        anchors.verticalCenter: parent.verticalCenter
                        radius: height/2; x: settings.host.night ? 3+width : 3
                        color: settings.host.night ? "#354352" : "#ffffff"
                        Behavior on x { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                    }
                    Row {
                        anchors.centerIn: parent
                        Repeater {
                            model: ["Light","Dark"]
                            Basic.Button {
                                required property int index
                                required property string modelData
                                id: mode
                                readonly property bool current: settings.host.night === (index===1)
                                objectName: index ? "darkThemeV2" : "lightThemeV2"
                                width: 66.5; height: 46; text:modelData
                                onClicked: if (!current) dashboard.toggleTheme()
                                background: Rectangle { radius:18; color: "transparent"; border.color: mode.visualFocus ? settings.host.ink : "transparent" }
                                contentItem: Copy {
                                    text: mode.text; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 14
                                    font.weight: mode.current ? Font.DemiBold : Font.Medium
                                    color: mode.current ? settings.host.ink : settings.host.muted
                                }
                            }
                        }
                    }
                }
            }
            Rule {}
            Item { Layout.fillHeight:true; Layout.maximumHeight:4 }
            RowLayout {
                Icon { kind:"sun" }
                Copy { Layout.fillWidth:true; text:"Brightness" }
                Copy { text:settings.state.brightness+"%" }
            }
            Basic.Slider {
                id: dimmer; Layout.fillWidth:true; Layout.leftMargin:29; implicitHeight:41
                value: settings.state.brightness/100; from:0.25; onMoved:piControls.brightness(Math.round(value*100))
                background: Rectangle { x:dimmer.leftPadding; width:dimmer.availableWidth; anchors.verticalCenter:parent.verticalCenter; height:5; radius:3; color:settings.host.line
                    Rectangle { height:5; radius:3; width:parent.width*dimmer.visualPosition; color:settings.host.ink }
                }
                handle: Rectangle { x:dimmer.leftPadding+dimmer.visualPosition*(dimmer.availableWidth-width); anchors.verticalCenter:parent.verticalCenter; width:18; height:width; radius:9; color:settings.host.ink }
            }
            RowLayout {
                Icon { kind:"voice" }
                Copy { Layout.fillWidth:true; text:piControls.managed ? "Output volume" : "Media volume" }
                Copy { text:volume.enabled ? Math.round(volume.value*100)+"%" : "—" }
            }
            Basic.Slider {
                id: volume; Layout.fillWidth:true; Layout.leftMargin:29; implicitHeight:41
                enabled: !piControls.managed || settings.state.audio.length > 0
                opacity: enabled ? 1 : 0.35
                value:piControls.managed ? settings.state.volume/100 : dashboard.mediaVolume
                onMoved: if(settings.state.audio.length) piControls.volume(Math.round(value*100)); else dashboard.volume(value)
                background: Rectangle { x:volume.leftPadding; width:volume.availableWidth; anchors.verticalCenter:parent.verticalCenter; height:5; radius:3; color:settings.host.line
                    Rectangle { height:5; radius:3; width:parent.width*volume.visualPosition; color:settings.host.ink }
                }
                handle: Rectangle { x:volume.leftPadding+volume.visualPosition*(volume.availableWidth-width); anchors.verticalCenter:parent.verticalCenter; width:18; height:width; radius:9; color:settings.host.ink }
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
                            Rectangle { x:voice.on ? 25 : 2; anchors.verticalCenter:parent.verticalCenter; width:21; height:21; radius:11; color:"white"
                                Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                            }
                        }
                    }
                }
            }
        }
    }
    Card {
        ColumnLayout {
            anchors.fill:parent; anchors.margins:12; spacing:3
            Title { text:"Connections"; Layout.leftMargin: 4; Layout.topMargin: 5; Layout.bottomMargin: 3 }
            Repeater {
                model:["wifi","bt","audio"]
                Basic.Button {
                    id:device; required property string modelData
                    objectName: "device_" + modelData
                    Layout.fillWidth:true; implicitHeight:40; leftPadding: 3; rightPadding: 6
                    onClicked:settings.category=modelData
                    background:Rectangle {color:device.down ? settings.host.surface : "transparent";radius:6}
                    contentItem:RowLayout {
                        spacing: 8
                        Icon { kind: device.modelData === "audio" ? "voice" : device.modelData }
                        Copy { text:device.modelData==="wifi"?"Wi-Fi":device.modelData==="bt"?"Bluetooth":"Sound output" }
                        Copy { Layout.fillWidth:true; horizontalAlignment:Text.AlignRight; textFormat:Text.PlainText
                            text:settings.current(device.modelData); elide:Text.ElideRight;color:settings.host.muted;font.pixelSize:14 }
                        HmiIcon { kind:"return"; rotation:180; tint:settings.host.muted; Layout.preferredWidth:15; Layout.preferredHeight:15 }
                    }
                }
            }
            Rule {}
            Repeater {
                model:[{icon:"car",title:"Vehicle data", value:settings.host.telemetry.status,ok:settings.host.signalAvailable},
                       {icon:"locate",title:settings.dual ? "GPS source" : "GPS",value:settings.dual ? settings.gps.mode + (settings.gps.mode === "Auto" && settings.gps.active ? " · " + settings.gps.active : "") : settings.navigation && settings.navigation.vehiclePosition.isValid ? "Position acquired" : gpsPort ? "Waiting for fix" : "Not configured",ok:settings.dual ? !!settings.gps.active : !!settings.navigation && settings.navigation.vehiclePosition.isValid}]
                ColumnLayout {
                    required property var modelData
                    Layout.fillWidth:true; Layout.fillHeight:true
                    RowLayout {
                        Layout.fillWidth:true; Layout.fillHeight:true; spacing:8; Layout.leftMargin:3; Layout.rightMargin:6
                        id: connectionRow
                        readonly property bool gpsRow: settings.dual && modelData.icon === "locate"
                        TapHandler {
                            objectName: "gpsOpen"
                            enabled: connectionRow.gpsRow
                            onTapped: settings.category="gps"
                        }
                        Icon { kind:modelData.icon }
                        Copy { text:modelData.title }
                        Item { Layout.fillWidth:true }
                        Rectangle { width:8; height:8; radius:4; color:modelData.ok ? "#26d777" : settings.host.muted }
                        Copy { text:modelData.value; Layout.maximumWidth:connectionRow.gpsRow ? 162 : 185; elide:Text.ElideRight; font.pixelSize:14 }
                        HmiIcon { visible:connectionRow.gpsRow; kind:"return"; rotation:180; tint:settings.host.muted; Layout.preferredWidth:15; Layout.preferredHeight:15 }
                    }
                    Rule {}
                }
            }
            RowLayout {
                Layout.fillWidth:true; spacing:8
                ActionKey {
                    objectName: "openDiagnosticsV2"
                    text: "Diagnostics"
                    onClicked: settings.host.page=2
                }
                ActionKey {
                    objectName: "exitApp"
                    text: "Exit to desktop"
                    enabled: settings.safe && !settings.host.callFocus
                    onClicked: confirm.ask(true)
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                ActionKey {
                    objectName: "replayLogo"
                    text: "Replay startup"
                    enabled: settings.safe
                    onClicked: settings.host.replayStartup()
                }
                ActionKey {
                    objectName: "powerDialog"
                    text: "Shut down"
                    danger: true
                    enabled: settings.dialogAllowed && piControls.managed && !localPreview
                    onClicked: confirm.ask(false)
                }
            }
        }
    }
}

    readonly property bool safe: (host.parkedAndQuiet || (!host.signalAvailable && !host.telemetry.signalInterrupted))
                                 && !host.telemetry.pending && !host.telemetry.door && !host.startOverlayVisible
    readonly property bool dialogAllowed: safe && !host.callFocus && host.page === 4 && !category
    onDialogAllowedChanged: if (!dialogAllowed && confirm) confirm.close()
    component ActionKey: Basic.Button {
        id: key
        property bool danger: false
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: 44
        opacity: enabled ? 1 : 0.42
        background: Rectangle {
            radius: 13
            color: key.down ? settings.host.line : key.danger ? Qt.alpha(key.contentItem.color,0.10) : settings.host.surface
            border.color: key.visualFocus ? settings.host.accent : key.danger ? Qt.alpha(key.contentItem.color,0.38) : settings.host.line
        }
        contentItem: Copy {
            text: key.text
            font.pixelSize: 15; font.weight: Font.Medium
            horizontalAlignment: Text.AlignHCenter
            color: key.danger ? (settings.host.night ? "#ff8984" : "#ac242b") : settings.host.ink
        }
    }
    Basic.Popup {
        id: confirm
        objectName: "confirmShutdown"
        parent: Basic.Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(400,parent.width-32); padding: 22
        modal: true; dim: true
        property bool exiting: false
        function ask(exitOnly) {
            if (!settings.dialogAllowed) return
            exiting = exitOnly
            open()
        }
        property bool failed: false
        property bool sent: false
        onOpened: { failed=false; sent=false }
        background: Rectangle { radius: 16; color: settings.host.panel; border.color: settings.host.line }
        contentItem: ColumnLayout {
            spacing: 16
            Copy { text: confirm.exiting ? "Exit to desktop?" : "Shut down Raspberry Pi?"; font.bold: true; font.pixelSize: 21 }
            Copy {
                Layout.fillWidth: true; wrapMode: Text.WordWrap; color: settings.host.muted
                text: confirm.exiting ? "This closes the dashboard and vehicle alerts. The Pi will stay on." :
                      confirm.failed ? "Unable to shut down. Check the system and try again." :
                      confirm.sent ? "Shutting down…" : "This stops all apps on the Pi. Wait for shutdown to finish before unplugging power."
            }
            RowLayout {
                spacing: 10
                ActionKey { text: "Cancel"; objectName: "cancelPower"; onClicked: confirm.close() }
                ActionKey {
                    objectName: confirm.exiting ? "confirmExitButton" : "confirmPowerButton"
                    text: confirm.exiting ? "Exit" : "Shut down"; danger: true
                    enabled: settings.dialogAllowed && !confirm.sent && (confirm.exiting || !localPreview)
                    onClicked: {
                        if (!settings.dialogAllowed) return
                        if (confirm.exiting) {
                            confirm.close()
                            if (dashboard.canLeaveDashboard()) settings.host.close()
                            return
                        }
                        confirm.sent = dashboard.powerOffPi()
                        confirm.failed = !confirm.sent
                    }
                }
            }
        }
    }
}
