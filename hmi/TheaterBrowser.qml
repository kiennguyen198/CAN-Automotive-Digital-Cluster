import QtQuick
import QtQuick.Controls
import QtWebEngine
Item {
    id: page
    property url address
    property bool playbackAllowed: false
    signal presentationRequested(bool fullScreen)
    function exitPresentation() { web.triggerWebAction(WebEngineView.ExitFullScreen) }
    WebEngineView {
        id: web; anchors.fill: parent
        objectName: "theaterBrowser"
        url: page.address
        settings.fullScreenSupportEnabled: true
        onFullScreenRequested: function(request) {
            if (request.toggleOn && !page.playbackAllowed) {
                request.reject()
                return
            }
            const entering = request.toggleOn
            request.accept()
            page.presentationRequested(entering)
        }
        property bool failed: false
        onLoadingChanged: info => failed = info.status === WebEngineView.LoadFailedStatus
    }
    Button { anchors.centerIn: parent; visible: web.failed; text: "Page unavailable · Retry"; onClicked: web.reload() }
}
