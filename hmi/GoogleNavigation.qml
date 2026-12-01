import QtQuick
import QtQuick.Controls
import QtWebEngine

Item {
    id: page
    property var position
    function updateFix() {
        const fix = position && position.isValid ? {lat:position.latitude, lng:position.longitude} : null
        browser.runJavaScript("window.updateFix?.(" + JSON.stringify(fix) + ")")
    }
    onPositionChanged: if (browser.ready) updateFix()
    WebEngineView {
        id: browser
        objectName: "googleNavigationBrowser"
        anchors.fill: parent
        url: Qt.resolvedUrl("google-navigation.html")
        settings.localContentCanAccessRemoteUrls: true
        property bool ready: false
        onLoadingChanged: info => {
            ready = info.status === WebEngineView.LoadSucceededStatus
            if (ready) {
                runJavaScript("boot(" + JSON.stringify(googleMapsKey) + ")")
                page.updateFix()
            }
        }
    }
}
