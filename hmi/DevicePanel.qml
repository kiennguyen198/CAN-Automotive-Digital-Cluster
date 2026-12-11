import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic as Basic

Rectangle {
    id: pane
    required property var host
    required property string category
    signal back()
    readonly property var state: piControls.status
    property string selected: ""
    property bool upper: false
    property bool symbols: false
    color: host.panel
    radius: 18
    border.color: host.line
    component Label: Text {
        color: pane.host.ink; font.pixelSize: 16; elide: Text.ElideRight
        textFormat: Text.PlainText; verticalAlignment: Text.AlignVCenter
    }
    component Key: Basic.Button {
        id: key
        implicitHeight: 44; implicitWidth: 105
        background: Rectangle { radius:22; color:key.down ? pane.host.line : pane.host.surface; border.color:pane.host.line }
        contentItem: Label { text:key.text; horizontalAlignment:Text.AlignHCenter }
    }
    ColumnLayout {
        anchors.fill:parent; anchors.margins:12; spacing:8
        visible: !pane.selected
        RowLayout {
            Key { text:"‹  Settings"; onClicked:pane.back() }
            Label { Layout.fillWidth:true; horizontalAlignment:Text.AlignHCenter; font.bold:true
                text: pane.category === "bt" ? "Bluetooth" : pane.category === "wifi" ? "Wi-Fi" : "Sound output" }
            Key { text:pane.state.busy ? "Working…" : pane.category==="bt" ? "Scan" : "Refresh"
                enabled:!pane.state.busy
                onClicked: piControls.action(pane.category==="bt" ? "scan" : pane.category==="wifi" ? "refresh" : "audio_refresh","","") }
        }
        Label { visible: !!text; text:pane.state.message; color:pane.host.muted; Layout.fillWidth:true }
        ListView {
            id: rows
            Layout.fillHeight:true; Layout.fillWidth:true; clip:true
            model:pane.state[pane.category] || []
            Label { anchors.centerIn:parent; visible:!rows.count; text:pane.state.busy ? "Searching…" : "No devices found" }
            delegate: Rectangle {
                required property var modelData
                width:rows.width; height:58; radius: 10; color:touch.pressed ? pane.host.surface : "transparent"
                Rectangle { width:parent.width; height:1; color:pane.host.line }
                RowLayout {
                    anchors.fill:parent; anchors.margins:10; spacing:12
                    Rectangle { width:9; height:9; radius:5; color:modelData.active ? "#20c783" : pane.host.line }
                    Label { Layout.fillWidth:true; text:modelData.name }
                    Label { text:modelData.detail; font.pixelSize:14; color:pane.host.muted }
                    Label { text:modelData.active ? (pane.category==="bt" ? "Disconnect" : "✓") : "›"; font.pixelSize:16 }
                }
                MouseArea {
                    id:touch; anchors.fill:parent; enabled:!pane.state.busy
                    onClicked: {
                        const d=parent.modelData
                        if (pane.category==="bt") piControls.action(d.active?"disconnect":"connect",d.key,"")
                        else if (!d.active && pane.category==="wifi") {
                            if (d.secure) { pane.selected=d.key; password.forceActiveFocus() }
                            else piControls.action("wifi", d.key, "")
                        }
                        else if (!d.active) piControls.action("audio",d.key,"")
                    }
                }
            }
        }
    }
    ColumnLayout {
        visible:!!pane.selected
        anchors.fill:parent; anchors.margins:12; spacing:5
        RowLayout {
            Key { text:"‹  Cancel"; onClicked:{password.clear();pane.selected=""} }
            Label { text:pane.selected; Layout.maximumWidth:178 }
            Basic.TextField {
                id:password; Layout.fillWidth:true; implicitHeight:42
                echoMode:TextInput.Password; placeholderText:"Password · blank if saved or open"
                color:pane.host.ink; placeholderTextColor:pane.host.muted; font.pixelSize:14
                background:Rectangle {radius:6;color:pane.host.surface;border.color:pane.host.line}
                onAccepted:connectNow.clicked()
            }
            Key { id:connectNow; text:"Connect"; onClicked:{
                piControls.action("wifi",pane.selected,password.text);password.clear();pane.selected=""
            } }
        }
        Repeater {
            model:pane.symbols ? ["!@#$%^&*()", "-_=+[]{}|", ";:',.<>/?", "~`\\\""] : ["1234567890","qwertyuiop","asdfghjkl","zxcvbnm"]
            RowLayout {
                required property string modelData
                Layout.fillWidth:true; Layout.fillHeight:true
                Repeater {
                    model:parent.modelData.split("")
                    Key { required property string modelData; Layout.fillWidth:true; Layout.fillHeight:true
                        text:pane.upper ? modelData.toUpperCase() : modelData
                        onClicked:password.insert(password.cursorPosition,text) }
                }
            }
        }
        RowLayout {
            Key {text:pane.upper?"abc":"ABC";onClicked:pane.upper=!pane.upper}
            Key {text:pane.symbols?"Letters":"#+=";onClicked:pane.symbols=!pane.symbols}
            Key {Layout.fillWidth:true;text:"Space";onClicked:password.insert(password.cursorPosition," ")}
            Key {text:"Delete";onClicked:if(password.cursorPosition)password.remove(password.cursorPosition-1,password.cursorPosition)}
        }
    }
}
