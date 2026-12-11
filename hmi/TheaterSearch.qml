import QtQuick
import QtQuick.Controls.Basic as Basic
import QtQuick.Layouts

Rectangle {
    id: pane
    objectName: "theaterSearch"
    required property var controller
    readonly property var host: controller.host
    property bool digits: false
    property bool editing: false
    color: host.panel
    onVisibleChanged: {
        if (!visible) { editing = false; digits = false }
    }
    component SearchKey: Basic.Button {
        id: key
        implicitHeight: 44
        leftPadding: 7; rightPadding: 7
        background: Rectangle {
            radius: 10; color: key.down ? pane.host.line : pane.host.surface
            border.color: key.visualFocus ? pane.host.ink : pane.host.line
        }
        contentItem: Text {
            text: key.text; textFormat: Text.PlainText
            color: pane.host.ink; font.pixelSize: 16
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        opacity: enabled ? 1 : .45
    }
    ColumnLayout {
        anchors.fill: parent; anchors.leftMargin: 22; anchors.rightMargin: 22
        anchors.topMargin: pane.host.edition2 ? 56 : 5; anchors.bottomMargin: 12
        spacing: 10
        RowLayout {
            spacing: 9
            Basic.TextField {
                id: field
                objectName: "theaterQuery"
                Layout.fillWidth: true; implicitHeight: 48; leftPadding: 14; rightPadding: 48
                font.pixelSize: 17; color: pane.host.ink
                placeholderText: "Search " + pane.controller.service
                placeholderTextColor: pane.host.muted
                maximumLength: 260; selectByMouse: true
                onPressed: pane.editing = true
                onAccepted: pane.controller.searchFor(text)
                background: Rectangle { radius: 10; color: pane.host.surface; border.color: pane.editing ? pane.host.ink : pane.host.line }
                SearchKey {
                    objectName: "clearTheaterQuery"
                    Accessible.name: "Clear search"
                    visible: field.length > 0; width: 44
                    anchors.verticalCenter: parent.verticalCenter; anchors.right: parent.right; anchors.rightMargin: 2
                    text: "×"; background: Item {}
                    onClicked: { field.clear(); pane.editing = true; field.forceActiveFocus() }
                }
            }
            SearchKey {
                objectName: "submitTheaterQuery"
                text: "Search"; enabled: field.text.trim().length > 0; Layout.preferredWidth: 98
                onClicked: pane.controller.searchFor(field.text)
            }
            SearchKey {
                objectName: "closeTheaterQuery"
                text: "Done"; Layout.preferredWidth: 84
                onClicked: pane.controller.closeSearch()
            }
        }
        RowLayout {
            spacing: 8
            Repeater {
                model: ["Porsche", "Travel", "Music"]
                SearchKey {
                    required property string modelData
                    Layout.fillWidth: true; text: modelData
                    onClicked: { field.text = modelData; pane.controller.searchFor(modelData) }
                }
            }
            SearchKey {
                text: "Home"; onClicked: pane.controller.visit(pane.controller.address)
                Layout.preferredWidth: 94
            }
        }
        RowLayout {
            Layout.fillWidth: true; visible: !pane.editing
            Basic.Label { text: "Saved videos"; font.weight: Font.DemiBold; font.pixelSize: 18; color: pane.host.ink; Layout.fillWidth: true }
            SearchKey {
                visible: !!pane.controller.mediaKey
                text: pane.controller.currentSaved ? "Remove current" : "Save current video"
                onClicked: pane.controller.toggleSaveCurrent()
            }
        }
        ListView {
            id: saved
            objectName: "savedVideos"
            visible: !pane.editing
            Layout.fillWidth: true; Layout.fillHeight: true; model: pane.controller.saves; clip: true; spacing: 6
            Text {
                visible: !saved.count
                anchors.centerIn: parent; color: pane.host.muted
                text: "Open a video and tap the star to save it here."
                font.pixelSize: 16
            }
            delegate: RowLayout {
                required property var modelData
                width: saved.width; spacing: 8
                SearchKey { Layout.fillWidth: true; text: modelData.title; onClicked: pane.controller.visit(modelData.url) }
                SearchKey {
                    text: "×"; Layout.preferredWidth: 48; Accessible.name: "Remove video"
                    onClicked: pane.controller.removeVideo(modelData.url)
                }
            }
        }
        ColumnLayout {
            visible: pane.editing; Layout.fillWidth: true; Layout.fillHeight: true; spacing: 6
            Repeater {
                model: pane.digits ? ["1234567890","@#&-+()/","?!:,."] : ["qwertyuiop","asdfghjkl","zxcvbnm"]
                Row {
                    required property string modelData
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 5
                    Repeater {
                        model: modelData.split("")
                        SearchKey {
                            required property string modelData
                            objectName: "theaterKey_" + modelData
                            width: Math.floor((pane.width - 44 - 45) / 10); text: modelData
                            onClicked: pane.input(modelData)
                        }
                    }
                }
            }
            RowLayout {
                spacing: 7
                SearchKey { text: pane.digits ? "ABC" : "123"; Layout.preferredWidth: 83; onClicked: pane.digits = !pane.digits }
                SearchKey { text: "Space"; Layout.fillWidth: true; onClicked: pane.input(" ") }
                SearchKey {
                    objectName: "deleteTheaterChar"
                    Accessible.name: "Backspace"; text: "Delete"; autoRepeat: true
                    Layout.preferredWidth: 110
                    onClicked: {
                        if (field.selectedText) field.remove(field.selectionStart, field.selectionEnd)
                        else if (field.cursorPosition) field.remove(field.cursorPosition - 1, field.cursorPosition)
                        field.forceActiveFocus()
                    }
                }
                SearchKey { text: "Hide"; Layout.preferredWidth: 78; onClicked: pane.editing = false }
            }
        }
    }
    function input(ch) {
        if (field.selectedText) field.remove(field.selectionStart,field.selectionEnd)
        field.insert(field.cursorPosition, ch)
        field.forceActiveFocus()
    }
}
