import QtQuick
import QtQuick.Controls.Basic as Basic
import QtCore as Core
import QtWebEngine
import "theater_cinema.js" as Cinema

Item {
    id: page
    objectName: "theaterServicePage"
    property url address
    property string service: ""
    property var host: ({ink:"#edf2f7",muted:"#a0adbb",panel:"#151b24",line:"#354151",surface:"#202a35",accent:"#77b8ff"})
    property bool playbackAllowed: false
    property bool presenting: false
    property bool profileReady: false
    property bool failed: false
    property bool firstPaintDone: false
    property bool slow: false
    property bool offerShortcut: false
    property bool appleFallback: false
    property bool initialHome: true
    property bool guestChannel: false
    property bool showProvider: false
    property bool restricted: false
    property bool trailers: false
    property bool watchingTrailer: false
    property bool searching: false
    property string target: ""
    property int feature: 0
    property int revision: 0
    readonly property bool youtube: service === "YouTube"
    readonly property bool tiktok: service === "TikTok"
    readonly property bool netflix: service === "Netflix"
    readonly property bool disney: service === "Disney+"
    readonly property bool prime: service === "Prime Video"
    readonly property bool appletv: service === "Apple TV"
    readonly property var collection: Cinema.collection(service)
    readonly property bool hasTrailers: collection.length > 0
    readonly property bool galleryFirst: netflix && hasTrailers
    readonly property bool browsing: profileReady && !trailers && !searching
    readonly property bool blocked: !playbackAllowed || !!host.callFocus
    readonly property var web: loader.item
    // WebEngine exposes the actual input caret. Do not turn a typed D or P
    // into a preview gear shortcut while editing the provider's own field.
    readonly property bool editingWeb: browsing && !!web && web.activeFocus
                                       && (Qt.inputMethod.visible || Qt.inputMethod.cursorRectangle.height > 0)
    readonly property bool canGoBack: searching || trailers || watchingTrailer || (galleryFirst && showProvider) || (!!web && web.canGoBack)
    readonly property string currentUrl: web ? String(web.url) : ""
    readonly property string mediaKey: publicVideo(currentUrl)
    readonly property string originHost: currentUrl ? currentUrl.split("/")[2] || "" : ""
    readonly property var saves: store.videos.filter(v => v.service === service)
    readonly property var savedTrailers: store.clips
    readonly property bool currentSaved: !!mediaKey && saves.some(v => v.url === mediaKey)
    readonly property string signInTarget: netflix ? "https://www.netflix.com/login"
        : disney ? "https://www.disneyplus.com/identity/login"
        : prime ? "https://www.primevideo.com/auth-redirect?signin=1&returnUrl=https%3A%2F%2Fwww.primevideo.com%2F"
        : ""
    readonly property bool canOfferSignIn: !!signInTarget && browsing && !watchingTrailer && !restricted && !failed
        && !/\/(login|signin|identity|ap\/signin|auth-redirect)/i.test(currentUrl)
    readonly property color brandAccent: netflix ? "#ff615f" : disney ? "#6ad6ff"
        : prime ? "#58c7ed" : youtube || watchingTrailer ? "#ff4951" : tiktok ? "#25f4ee" : "#d8e2ee"
    readonly property string brandLogo: netflix ? "brands/netflix.svg"
        : disney ? "brands/disneyplus.svg"
        : prime ? "brands/primevideo.svg"
        : appletv ? "brands/appletv.svg"
        : youtube ? "brands/youtube-night.svg"
        : tiktok ? "brands/tiktok-night.svg" : ""
    signal presentationRequested(bool fullScreen)

    function mayOpen() {
        return !blocked && host.videoAllowed && dashboard.parkedNow()
    }
    function start() {
        if (!playbackAllowed || !service || !String(address)) return
        // Do not start a provider request or a sign-in redirect behind the gallery.
        if (galleryFirst) {
            initialHome = false
            trailers = true
            firstPaintDone = true
            return
        }
        target = String(address)
        prepareProfile()
    }
    function prepareProfile() {
        if (profileReady) return
        account.active = true
        const theaterAccount = account.item
        if (!theaterAccount) { error(); return }
        // Set the profile up before creating the page. Never impersonate a different client.
        theaterAccount.storageName = "CE437Theater-" + service.replace(/[^a-zA-Z0-9]/g, "")
        theaterAccount.offTheRecord = false
        theaterAccount.persistentCookiesPolicy = WebEngineProfile.AllowPersistentCookies
        theaterAccount.httpCacheType = WebEngineProfile.DiskHttpCache
        profileReady = true
    }
    function resetLoad() {
        revision++
        firstPaintDone = slow = failed = false
        probe.outstanding = false
        probe.attempts = 0
        probe.hydrating = 0
        loadTimer.restart()
        offerShortcut = false
        if (hasTrailers && !showProvider && !watchingTrailer) offerTimer.restart()
        else offerTimer.stop()
    }
    function visit(url) {
        if (!mayOpen() || !String(url).startsWith("https://")) return
        target = String(url)
        initialHome = false
        guestChannel = target === "https://www.youtube.com/channel/UC-9-kyTW8ZkZNDHQJ6FgpwQ"
        searching = false
        resetLoad()
        if (trailers) {
            prepareProfile()
            trailers = false // Recreate the WebEngineView with target, not the previous URL.
        } else if (web) {
            if (String(web.url) === target) web.reload()
            else web.url = target
        }
    }
    function reloadPage() {
        if (!mayOpen() || !browsing || !web) return
        resetLoad()
        web.reload()
    }
    function openSignIn() {
        if (!canOfferSignIn) return
        showProvider = true
        visit(signInTarget)
    }
    function openServiceHome() {
        if (!mayOpen()) return
        if (tiktok) { openSearchDrawer(); return }
        watchingTrailer = false
        showProvider = true
        appleFallback = false
        visit(address)
    }
    function openTrailers() {
        if (!mayOpen() || !hasTrailers) return
        if (presenting) exitPresentation()
        revision++
        initialHome = slow = failed = searching = watchingTrailer = false
        showProvider = offerShortcut = false
        offerTimer.stop()
        loadTimer.stop()
        restrictedTimer.stop()
        if (web) web.stop()
        trailers = true
        firstPaintDone = true
    }
    function watchTrailer(code) {
        if (!mayOpen() || !collection.some(row => row[0] === code)) return
        watchingTrailer = true
        visit("https://www.youtube.com/watch?v=" + code)
    }
    function saveTrailer(code) {
        if (!collection.some(row => row[0] === code)) return
        store.clips = store.clips.includes(code) ? store.clips.filter(id => id !== code) : [code].concat(store.clips)
    }
    function removeVideo(key) {
        store.videos = store.videos.filter(v => v.url !== key || v.service !== page.service)
        if (youtube && searching && !saves.length) closeSearch()
    }
    function toggleSaveCurrent() {
        if (!mayOpen() || !mediaKey || !web || failed || !firstPaintDone) return
        if (currentSaved) removeVideo(mediaKey)
        else store.videos = [{service: page.service, url: mediaKey, title: web.title || service}].concat(store.videos).slice(0,100)
    }
    function openSearchDrawer() {
        if (!mayOpen() || !tiktok || !web) return
        hold()
        searching = true
    }
    function closeSearch() {
        searching = false
        if (web) web.forceActiveFocus()
    }
    function openSaved() {
        if (!mayOpen()) return
        if (youtube) {
            // Only an explicit request for existing bookmarks may cover YouTube.
            if (!web || !browsing || !firstPaintDone || failed || !saves.length) return
            Qt.inputMethod.hide()
            hold()
            searching = true
        } else if (tiktok) openSearchDrawer()
        else openTrailers()
    }
    function searchFor(words) {
        if (!tiktok) return
        const q = words.trim()
        const clip = publicVideo(q)
        if (clip) visit(clip)
        else if (q) visit("https://www.tiktok.com/search?q=" + encodeURIComponent(q))
    }
    function publicVideo(url) {
        const s = String(url).trim()
        if (youtube) {
            const m = s.match(/^https:\/\/(?:(?:m\.|www\.)?youtube\.com\/(?:watch\?(?:[^#]*&)?v=|shorts\/)|youtu\.be\/)([A-Za-z0-9_-]{11})(?:[?&#]|$)/)
            return m ? "https://www.youtube.com/watch?v=" + m[1] : ""
        }
        const m = tiktok && s.match(/^https:\/\/www\.tiktok\.com\/@([\w.-]+)\/video\/(\d+)(?:[?#]|$)/)
        return m ? "https://www.tiktok.com/@" + m[1] + "/video/" + m[2] : ""
    }
    function back() {
        if (presenting) { exitPresentation(); return true }
        if (searching) { closeSearch(); return true }
        if (watchingTrailer) { openTrailers(); return true }
        if (web && browsing && web.canGoBack) { web.goBack(); return true }
        if (galleryFirst && showProvider) { openTrailers(); return true }
        host.theaterBack()
        return true
    }
    function hold() {
        if (web) web.runJavaScript(Cinema.holdMedia(), WebEngineScript.ApplicationWorld)
    }
    function exitPresentation() { if (web) web.triggerWebAction(WebEngineView.ExitFullScreen) }
    function usable() {
        // A redirected feed can paint before LoadSucceeded (e.g. YouTube).
        // Bind its own document before accepting the first drag or selection.
        if (web && browsing && !firstPaintDone)
            web.runJavaScript(dashboard.theaterGestures, WebEngineScript.ApplicationWorld)
        firstPaintDone = true
        failed = slow = false
        loadTimer.stop()
        if (blocked || searching) hold()
    }
    function error() {
        revision++
        loadTimer.stop()
        slow = false
        failed = firstPaintDone = true
    }
    function checkAvailability(url) {
        if (!Cinema.restricted(service,url)) return false
        restricted = true
        if (showProvider || watchingTrailer || blocked) return false
        restrictedTimer.restart()
        return true
    }
    Core.Settings {
        id: store
        category: "TheaterOnline"
        property var videos: []
        property var clips: []
    }
    // The gallery is pure QML. Keep the optional profile in its own loader
    // so a first tap on Netflix never starts Chromium or opens the cookie store.
    Loader {
        id: account
        objectName: "theaterProfile"
        active: false
        sourceComponent: WebEngineProfile {}
    }
    Timer {
        id: restrictedTimer; interval: 1
        onTriggered: if (page.web && !page.showProvider && (page.appleFallback || Cinema.restricted(page.service,page.currentUrl))) page.openTrailers()
    }
    Timer {
        id: offerTimer; interval: 1350
        onTriggered: if (!page.firstPaintDone) page.offerShortcut = true
    }
    Timer { id: loadTimer; interval: 12000; onTriggered: if (!page.firstPaintDone) page.slow = true }
    Timer {
        id: probe
        interval: 210; repeat: true
        property bool outstanding: false
        property int attempts: 0
        property int hydrating: 0
        running: page.browsing && !!page.web && !page.firstPaintDone && !page.failed && attempts < 86
        onTriggered: {
            if (outstanding || !page.web || page.web.loadProgress < 5) return
            outstanding = true
            attempts++
            const token = page.revision
            const requested = page.currentUrl
            page.web.runJavaScript(Cinema.readiness(page.guestChannel), WebEngineScript.ApplicationWorld, state => {
                if (!page || token !== page.revision) return
                probe.outstanding = false
                if (page.firstPaintDone || !page.browsing || requested !== page.currentUrl || !page.web) return
                if (page.checkAvailability(requested)) return
                if (state === 2) {
                    // Never accept the previous, empty home DOM while its
                    // replacement is committing, or during a call.
                    if (page.guestChannel || page.blocked) return
                    if (page.initialHome && page.youtube) {
                        page.visit("https://www.youtube.com/channel/UC-9-kyTW8ZkZNDHQJ6FgpwQ")
                        return
                    }
                }
                if (state === 3 && ++probe.hydrating < (page.guestChannel ? 7 : 13)) return
                if (state || (probe.attempts >= 60 && !page.web.loading)) page.usable()
            })
        }
    }
    Loader {
        id: loader
        anchors.fill: parent
        active: page.profileReady && page.playbackAllowed && !page.trailers
        visible: page.browsing || (page.youtube && page.searching)
        onLoaded: {
            const gestures = WebEngine.script()
            gestures.name = "CE437 touch"
            gestures.injectionPoint = WebEngineScript.DocumentReady
            gestures.worldId = WebEngineScript.ApplicationWorld
            gestures.runsOnSubFrames = false
            gestures.sourceCode = dashboard.theaterGestures
            item.userScripts.insert(gestures)
            item.url = page.target
        }
        sourceComponent: WebEngineView {
            id: browser; objectName: "theaterBrowser"; profile: account.item
            enabled: !page.blocked && page.browsing && page.firstPaintDone && !page.failed
            audioMuted: page.blocked || !page.browsing || page.failed || !page.firstPaintDone
            backgroundColor: "#0a0d12"
            zoomFactor: page.tiktok ? 1 : (page.youtube || page.watchingTrailer) ? .88 : .86
            settings.fullScreenSupportEnabled: true
            settings.showScrollBars: false
            settings.playbackRequiresUserGesture: true
            settings.dnsPrefetchEnabled: true
            onUrlChanged: {
                if (!page.checkAvailability(String(url)) && page.youtube && page.firstPaintDone)
                    ensureTouch.restart()
            }
            // Some single-page views replace a document while it is becoming ready.
            // Reapply the idempotent listener once after navigation, never on a frame timer.
            Timer {
                id: ensureTouch; interval: 180
                onTriggered: if (page.browsing && page.playbackAllowed)
                    browser.runJavaScript(dashboard.theaterGestures, WebEngineScript.ApplicationWorld)
            }
            onFullScreenRequested: request => {
                if (request.toggleOn && (!page.mayOpen() || !page.browsing || !page.firstPaintDone)) {
                    request.reject()
                    return
                }
                const entering = request.toggleOn
                request.accept()
                page.presentationRequested(entering)
            }
            onNewWindowRequested: request => {
                if (request.userInitiated && page.mayOpen() && page.browsing && String(request.requestedUrl).startsWith("https://"))
                    request.openIn(browser)
            }
            onRenderProcessTerminated: {
                if (!page.playbackAllowed || page.trailers) return
                if (page.presenting) page.presentationRequested(false)
                page.error()
            }
            onLoadingChanged: info => {
                if (!page.playbackAllowed || page.trailers) return
                if (info.status === WebEngineView.LoadStartedStatus) {
                    if (!page.firstPaintDone || page.failed) page.resetLoad()
                    page.initialHome = page.initialHome && page.youtube
                } else if (info.status === WebEngineView.LoadSucceededStatus) {
                    if (page.checkAvailability(String(browser.url))) return
                    ensureTouch.restart()
                    if (page.blocked || page.searching) page.hold()
                    if ((!page.initialHome && !page.guestChannel) || probe.attempts >= 60) page.usable()
                } else if (info.status === WebEngineView.LoadFailedStatus && info.errorCode !== -3) {
                    if (page.appletv && !page.showProvider && !page.appleFallback && !page.blocked &&
                         /^https:\/\/tv\.apple\.com\/(vn\/?)?$/.test(String(info.url))) {
                        page.appleFallback = true
                        restrictedTimer.restart()
                    } else page.error()
                }
            }
        }
    }
    Rectangle {
        id: curtain; objectName: "serviceLoading"
        anchors.fill: parent; color: "#0b0e14"
        opacity: page.browsing && !page.firstPaintDone && !page.failed ? 1 : 0
        visible: opacity > .01
        Behavior on opacity { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
        Column {
            anchors.centerIn: parent; spacing: 22
            Image {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(190,curtain.width*.32); height: 58
                source: page.watchingTrailer ? "brands/youtube-night.svg" : page.brandLogo
                fillMode: Image.PreserveAspectFit; sourceSize.width: 310; mipmap: true
            }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 164; height: 3; radius: 2; color: "#242830"
                Rectangle {
                    height: parent.height; radius: 2; color: page.brandAccent
                    width: parent.width * Math.max(.08,page.web ? page.web.loadProgress/100 : 0)
                    Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutQuad } }
                }
            }
        }
    }
    Action {
        id: loadShortcut
        objectName: "serviceQuickAction"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.verticalCenter; anchors.topMargin: Math.max(48,Math.min(76,page.height*.15))
        visible: page.browsing && page.offerShortcut && !page.firstPaintDone && !page.failed &&
                 !page.presenting && !page.blocked && !page.showProvider && !page.watchingTrailer &&
                 page.hasTrailers
        enabled: visible
        text: "Browse trailers"
        onClicked: page.openTrailers()
    }
    Rectangle {
        visible: page.browsing && page.firstPaintDone && !!page.web && page.web.loading && !page.presenting
        height: 2; width: parent.width * (page.web ? page.web.loadProgress/100 : 0)
        color: page.brandAccent
    }
    component Action: Basic.Button {
        id: action
        implicitHeight: 44
        leftPadding: 18; rightPadding: 18
        background: Rectangle { radius: 22; color: action.down ? "#43505e" : "#272e39"; border.color: action.visualFocus ? "white" : "#38404b" }
        contentItem: Text { text: action.text; color: "white"; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; font.pixelSize: 16 }
    }
    Rectangle {
        visible: page.browsing && page.failed
        anchors.fill: parent; color: "#0b0e14"
        Column {
            anchors.centerIn: parent; spacing: 18
            Image {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 150; height: 42; source: page.watchingTrailer ? "brands/youtube-night.svg" : page.brandLogo
                fillMode: Image.PreserveAspectFit
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Could not connect to " + (page.watchingTrailer ? "YouTube" : page.service)
                color: "#f1f3f6"; font.pixelSize: 19
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter; spacing: 10
                Action { text: "Try again"; objectName: "retryService"; onClicked: page.reloadPage() }
                Action { visible: page.hasTrailers; text: "Trailers"; onClicked: page.openTrailers() }
            }
        }
    }
    Action {
        visible: page.browsing && page.slow && !page.failed && !page.presenting
        anchors.bottom: parent.bottom; anchors.right: parent.right; anchors.margins: 12
        text: "Still loading · Retry"
        onClicked: page.reloadPage()
    }
    // The optional saved list is separate from TikTok's entry pad. Never
    // instantiate a second input field or its keyboard on a YouTube page.
    Loader {
        anchors.fill: parent; active: page.searching && page.tiktok; enabled: !page.blocked
        sourceComponent: TheaterSearch { controller: page }
    }
    Loader {
        anchors.fill: parent; active: page.searching && page.youtube; enabled: !page.blocked
        sourceComponent: Rectangle {
            objectName: "theaterBookmarks"
            color: "#8205090e"
            MouseArea { anchors.fill: parent; onClicked: page.closeSearch() }
            Rectangle {
                x: 8; y: 54
                width: Math.min(518, parent.width - 16)
                height: Math.min(parent.height - y - 10, 58 + 75 * shelf.count)
                color: page.host.panel; border.color: page.host.line; radius: 18
                MouseArea { anchors.fill: parent }
                Text {
                    x: 18; height: 52; verticalAlignment: Text.AlignVCenter
                    text: "Saved videos"; color: page.host.ink
                    font.pixelSize: 18; font.weight: Font.DemiBold
                }
                Basic.Button {
                    objectName: "closeSavedVideos"
                    anchors.right: parent.right; anchors.rightMargin: 5; y: 4
                    width: 48; height: 44
                    Accessible.name: "Close saved videos"
                    background: Rectangle { radius: 22; color: parent.down || parent.visualFocus ? page.host.surface : "transparent" }
                    contentItem: Text {
                        text: "×"; color: page.host.ink; font.pixelSize: 24
                        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    }
                    onClicked: page.closeSearch()
                }
                ListView {
                    id: shelf
                    objectName: "savedVideos"
                    x: 9; y: 52; width: parent.width - 18; height: Math.max(0, parent.height - 61)
                    clip: true; spacing: 3; boundsBehavior: Flickable.StopAtBounds
                    model: page.saves
                    delegate: Item {
                        id: entry
                        required property var modelData
                        readonly property string key: page.publicVideo(modelData.url)
                        width: shelf.width; height: 72
                        Basic.Button {
                            objectName: "savedVideoEntry"
                            height: parent.height; width: parent.width - 52; padding: 0
                            enabled: !!entry.key
                            Accessible.name: entry.modelData.title || "YouTube"
                            onClicked: page.visit(entry.key)
                            background: Rectangle { radius: 10; color: parent.down || parent.visualFocus ? page.host.surface : "transparent" }
                            Image {
                                id: poster
                                x: 8; y: 7; width: 104; height: 58
                                source: entry.key ? "https://i.ytimg.com/vi/" + entry.key.slice(-11) + "/mqdefault.jpg" : ""
                                sourceSize.width: 208; asynchronous: true; fillMode: Image.PreserveAspectCrop
                            }
                            Text {
                                anchors.left: poster.right; anchors.leftMargin: 14
                                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                text: (entry.modelData.title || "YouTube").replace(/\s+-\s+YouTube$/i, "")
                                textFormat: Text.PlainText; elide: Text.ElideRight
                                maximumLineCount: 2; wrapMode: Text.Wrap
                                color: page.host.ink; font.pixelSize: 16; font.weight: Font.Medium
                            }
                        }
                        Basic.Button {
                            objectName: "removeSavedVideo"
                            anchors.right: parent.right; height: parent.height; width: 50
                            Accessible.name: "Remove from saved videos"
                            background: Rectangle { radius: 12; color: parent.down || parent.visualFocus ? page.host.surface : "transparent" }
                            HmiIcon {
                                anchors.centerIn: parent; width: 23; height: 23
                                kind: "star-fill"; tint: page.host.night ? "#ffd675" : "#a76808"
                            }
                            onClicked: page.removeVideo(entry.modelData.url)
                        }
                    }
                }
            }
        }
    }
    Loader {
        anchors.fill: parent; active: page.trailers; enabled: !page.blocked
        sourceComponent: TheaterTrailers { controller: page }
    }
}
