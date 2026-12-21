import QtQuick
import QtCore as Core
import QtQuick.Controls
import QtQuick.Controls.Basic as Basic
import QtWebEngine
import QtLocation
import QtPositioning
import "edition2" as Edition

Item {
    id: drive
    objectName: "driveMap"
    // Use the same context on first construction and on a cold start.
    // Explicit properties remain overridable by a standalone test host.
    property string gpsDevice: gpsPort
    property string tileHost: mapTileHost
    property string routingHost: mapRoutingHost
    property bool night: true
    property bool edition2: ApplicationWindow.window ? ApplicationWindow.window.edition2 : false
    readonly property color panel: night ? "#101c28" : "#ffffff"
    readonly property color ink: night ? "#eef5fa" : "#152635"
    readonly property color routeInk: night ? "#71bfff" : "#286ce3"
    readonly property color overlayBorder: night ? "#394b5b" : "#cbd3d7"
    readonly property color secondaryInk: night ? "#c0d0dc" : "#475d6c"
    readonly property geoCoordinate vehiclePosition: gpsPosition
    readonly property bool previewAtUit: localPreview && !gpsDevice
    // Demo position on a routable segment at UIT, within the 45 m match radius.
    property geoCoordinate gpsPosition: previewAtUit ? QtPositioning.coordinate(10.87028, 106.803402) : QtPositioning.coordinate()
    property geoCoordinate destination
    property bool seenFix: false
    property bool timedOut: false
    readonly property bool routeReady: routes.status === RouteModel.Ready && routes.count > 0
    readonly property string routeSummary: {
        if (!routeReady)
            return ""
        const route = routes.get(0)
        const minutes = Math.max(1, Math.round(route.travelTime / 60))
        const distance = (route.distance / 1000).toLocaleString(Qt.locale("en_US"), "f", 1)
        return minutes + " min · " + distance + " km"
    }
    readonly property string routeMessage: {
        if (map.error !== Map.NoError)
            return "Map unavailable"
        if (!drive.vehiclePosition.isValid && drive.destination.isValid && !drive.routeReady)
            return "Waiting for GPS to calculate route"
        if (drive.routeFailed)
            return "Route unavailable"
        if (requestDelay.running || routes.status === RouteModel.Loading)
            return "Calculating route…"
        return drive.routeSummary || "Tap the map to choose a destination"
    }
    readonly property bool routeFailed: destination.isValid && vehiclePosition.isValid
        && (timedOut || routes.status === RouteModel.Error || (routes.status === RouteModel.Ready && !routeReady))

    property int nextSegment: 0
    property var routePath: []
    property var pathMeters: []
    property var maneuverMeters: []
    property real routeProgress: -1
    readonly property real completedFraction: routeReady && pathMeters.length > 1 && pathMeters[pathMeters.length - 1] > 0
        ? Math.min(1, Math.max(0, routeProgress / pathMeters[pathMeters.length - 1])) : 0
    readonly property real remainingMeters: routeReady ? routes.get(0).distance * (1 - completedFraction) : 0
    property var secondsAtTurns: []
    readonly property real remainingSeconds: {
        if (!routeReady) return 0
        const duration = routes.get(0).travelTime
        // Allocate time using the routing engine's segment durations where available.
        const i = nextSegment - 1
        if (i >= 0 && i + 1 < secondsAtTurns.length && secondsAtTurns[i] >= 0 &&
                secondsAtTurns[i + 1] >= secondsAtTurns[i] && maneuverMeters[i] >= 0 &&
                maneuverMeters[i + 1] > maneuverMeters[i] && routeProgress >= maneuverMeters[i] &&
                routeProgress <= maneuverMeters[i + 1]) {
            const part = (routeProgress - maneuverMeters[i]) / (maneuverMeters[i + 1] - maneuverMeters[i])
            return Math.max(0, duration - secondsAtTurns[i] - part * (secondsAtTurns[i + 1] - secondsAtTurns[i]))
        }
        return duration * (1 - completedFraction)
    }
    property double clockMinute: Math.floor(Date.now() / 60000)
    Timer {
        interval: 1000; repeat: true; running: drive.edition2 && drive.visible && !drive.compact && drive.routeReady
        triggeredOnStart: true
        onTriggered: drive.clockMinute = Math.floor(Date.now() / 60000)
    }
    readonly property string arrivalTime: Qt.formatTime(new Date((clockMinute + Math.round(remainingSeconds / 60)) * 60000), "HH:mm")
    readonly property string remainingDistance: remainingMeters < 950 ? Math.round(remainingMeters / 10) * 10 + " m"
        : (remainingMeters / 1000).toFixed(1) + " km"
    property geoCoordinate matchedFix
    property bool onRoute: false
    property int metersToTurn: -1
    property string nextInstruction: ""
    readonly property string turnDistance: metersToTurn < 0 ? "" : metersToTurn < 1000 ? metersToTurn + " m" : (metersToTurn / 1000).toFixed(1) + " km"
    property bool compact: false
    property size vectorViewport: Qt.size(0, 0)
    property bool routeOverview: false
    onRouteOverviewChanged: { browsing = false; Qt.callLater(camera) }
    property geoCoordinate junction
    onCompactChanged: { browsing = false; Qt.callLater(camera) }
    onWidthChanged: Qt.callLater(camera)
    onHeightChanged: Qt.callLater(camera)
    property string gear: ""
    property real speedKmh: -1
    readonly property int advanceMeters: speedKmh > 80 ? 500 : speedKmh >= 40 ? 200 : 100
    readonly property int finalMeters: speedKmh > 80 ? 50 : speedKmh >= 40 ? 30 : 20
    property bool departurePending: false
    property int chainedStep: -1
    property double lastRerouteTime: -Infinity
    Core.Settings {
        id: navPrefs
        category: "Navigation"
        Component.onCompleted: {
            drive.muted = String(value("muteVoice", false)) === "true"
            drive.voicePrefsReady = true
        }
    }
    property int pickRevision: 0
    property bool voiceSuspended: false
    onVoiceSuspendedChanged: if (!voiceSuspended) Qt.callLater(updateGuidance)
    property bool voicePrefsReady: false
    property bool muted: false
    property real course: -1
    property bool browsing: false
    property int announcedStep: -1
    property int nearStep: -1
    property int turnDirection: 0
    readonly property string turnArrow: ["•","↑","↗","↗","→","↱","↶","↶","↰","←","↖","↖"][turnDirection] || "↑"
    signal guidanceRequested(int direction, int meters, string instruction, int following, string followingText)
    signal navigationStatus(string event, int heading)
    signal cancelSpeech()
    function camera() {
        if (!routeReady || browsing || !visible || width < 1 || height < 1) return
        if (compact && vehiclePosition.isValid && junction.isValid) {
            const distance = vehiclePosition.distanceTo(junction)
            const bearing = vehiclePosition.azimuthTo(junction)
            map.bearing = distance > 10 ? bearing : Math.max(0, course)
            const metersPerPixel = Math.max(0.8, distance / Math.max(1,height * 0.46))
            map.zoomLevel = Math.min(18,Math.max(14,Math.log2(156543 * Math.cos(junction.latitude * Math.PI / 180) / metersPerPixel)))
            map.alignCoordinateToPoint(junction, Qt.point(width * (edition2 ? 0.62 : 0.5),height * 0.37))
        } else if (gear === "P" || routeOverview) {
            map.bearing = 0
            map.fitViewportToMapItems(vehiclePosition.isValid ? [routeLine, vehicleMarker, destinationMarker]
                                                               : [routeLine, destinationMarker])
        } else if (gear === "D" && vehiclePosition.isValid) {
            map.bearing = course >= 0 ? course : 0
            const turnAhead = edition2 && onRoute && metersToTurn >= 0
            // Use a continuous scale so GPS samples don't switch between zoom presets.
            map.zoomLevel = turnAhead ? 17.35 - Math.min(1, Math.max(0, (metersToTurn - 45) / 535)) * 1.75 : 16
            map.alignCoordinateToPoint(vehiclePosition, Qt.point(width / 2, height * 0.67))
        }
    }
    onVisibleChanged: { ++pickRevision; if (visible) Qt.callLater(camera) }
    onCourseChanged: if (edition2 && gear === "D") Qt.callLater(camera)
    onGearChanged: { offRouteSamples = 0; browsing = false; Qt.callLater(camera); updateGuidance(); if (gear !== "D") cancelSpeech() }
    onMutedChanged: {
        if (voicePrefsReady) navPrefs.setValue("muteVoice", muted)
        if (muted) cancelSpeech()
        else updateGuidance()
    }
    function indexRoute() {
        nextSegment = 0
        announcedStep = -1
        nearStep = -1
        chainedStep = -1
        routeProgress = -1
        matchedFix = QtPositioning.coordinate()
        onRoute = false
        const route = routeReady ? routes.get(0) : null
        const path = route ? route.path : []
        const meters = [0], turns = [], seconds = []
        let elapsed = 0
        for (let i = 1; i < path.length; ++i)
            meters.push(meters[i - 1] + path[i - 1].distanceTo(path[i]))
        let vertex = 0
        if (route) for (const step of route.segments) {
            seconds.push(elapsed)
            elapsed += step.travelTime
            const turn = step.maneuver.position
            let best = Infinity, found = -1
            if (turn.isValid) for (let j = vertex; j < path.length; ++j) {
                const d = turn.distanceTo(path[j])
                if (d < best) { best = d; found = j }
                if (d < 2) break
            }
            if (best <= 20) vertex = found
            turns.push(best <= 20 ? meters[found] : -1)
        }
        routePath = path
        pathMeters = meters
        maneuverMeters = turns
        secondsAtTurns = elapsed > 0 && Math.abs(elapsed - route.travelTime) <= Math.max(5, route.travelTime * 0.05) ? seconds : []
        matchPosition()
    }

    function updateGuidance() {
        const steps = routeReady && vehiclePosition.isValid ? routes.get(0).segments : []
        for (let i = nextSegment; i < steps.length; ++i) {
            const m = steps[i].maneuver
            if (!m.position.isValid || !m.instructionText) continue
            const direct = vehiclePosition.distanceTo(m.position)
            const offset = maneuverMeters[i] ?? -1
            const remaining = offset - routeProgress
            const distance = onRoute && offset >= 0 ? Math.max(0, remaining) : direct
            const passed = onRoute && (offset >= 0 ? remaining < -5 || (Math.abs(remaining) <= 8 && direct < 8) : direct < 18)
            if (passed && i + 1 < steps.length) { nextSegment = i + 1; continue }
            nextInstruction = m.instructionText
            metersToTurn = Math.round(distance)
            junction = m.position
            turnDirection = m.direction
            if (gear === "D" && !muted && !voiceSuspended && onRoute)
                announceTurn(steps, i, distance)
            return
        }
        nextInstruction = ""
        metersToTurn = -1
        junction = QtPositioning.coordinate()
    }

    function announceTurn(steps, i, distance) {
        const maneuver = steps[i].maneuver
        const arrival = /\b(arrive|arrived|destination)\b/i.test(maneuver.instructionText)
        if (arrival)
            distance = Math.max(distance, vehiclePosition.distanceTo(maneuver.position))
        const finalDistance = arrival ? 12 : finalMeters
        const movingMetersPerSecond = Math.max(2, speedKmh / 3.6)
        if (departurePending) {
            departurePending = false
            if (distance > advanceMeters + 4 * movingMetersPerSecond) {
                const vertex = pathMeters.findIndex(d => d >= routeProgress + 20)
                const angle = vertex < 0 ? NaN : vehiclePosition.azimuthTo(routePath[vertex])
                navigationStatus("depart", isFinite(angle) ? Math.round(angle / 45) % 8 : -1)
            }
        }
        if (distance > advanceMeters) return
        const near = distance <= finalDistance
        const advanced = announcedStep === i || chainedStep === i
        if (nearStep === i || (advanced && (!near || (!arrival && maneuver.direction <= 1)))) return
        // A late first fix can leave too little driving time for two separate prompts.
        if (near || (!arrival && distance - finalDistance < movingMetersPerSecond * 4))
            nearStep = i
        const wasAnnounced = announcedStep === i
        announcedStep = i
        let following = -1, followingText = ""
        const next = steps[i + 1]
        const gap = maneuverMeters[i + 1] - maneuverMeters[i]
        const chainDistance = Math.min(90, Math.max(25, movingMetersPerSecond * 5))
        if (!wasAnnounced && next && maneuver.direction > 1 && next.maneuver.direction > 1 &&
                !arrival && !/\b(arrive|arrived|destination)\b/i.test(next.maneuver.instructionText) &&
                maneuverMeters[i] >= 0 && gap > 0 && gap <= chainDistance) {
            following = next.maneuver.direction
            followingText = next.maneuver.instructionText
            chainedStep = i + 1
        }
        guidanceRequested(maneuver.direction, near ? 0 : Math.round(distance),
                          maneuver.instructionText, following, followingText)
    }
    property int offRouteSamples: 0
    function matchPosition() {
        const path = routePath
        if (!vehiclePosition.isValid || path.length < 2) { onRoute = false; return }
        const scaleX = 111320 * Math.cos(vehiclePosition.latitude * Math.PI / 180)
        const delta = matchedFix.isValid ? matchedFix.distanceTo(vehiclePosition) : 0
        const window = Math.max(75, 2 * delta + 35)
        let bestScore = Infinity, bestProgress = -1
        let first = 1
        if (routeProgress > window) {
            let end = path.length
            while (first < end) {
                const mid = Math.floor((first + end) / 2)
                if (pathMeters[mid] < routeProgress - window) first = mid + 1
                else end = mid
            }
        }
        for (let i = first; i < path.length; i++) {
            // At a crossing, favour a reachable point on the same part of the route.
            if (routeProgress >= 0 && pathMeters[i - 1] > routeProgress + window) break
            const ax = (path[i-1].longitude - vehiclePosition.longitude) * scaleX
            const ay = (path[i-1].latitude - vehiclePosition.latitude) * 111320
            const bx = (path[i].longitude - vehiclePosition.longitude) * scaleX
            const by = (path[i].latitude - vehiclePosition.latitude) * 111320
            const dx = bx - ax, dy = by - ay
            const t = Math.max(0, Math.min(1, -(ax * dx + ay * dy) / (dx * dx + dy * dy || 1)))
            const lateral = Math.hypot(ax + t * dx, ay + t * dy)
            if (lateral > 45) continue
            const along = pathMeters[i-1] + t * (pathMeters[i] - pathMeters[i-1])
            if (routeProgress >= 0 && Math.abs(along - routeProgress) > window) continue
            const score = lateral + (routeProgress < 0 ? 0 : 0.04 * Math.abs(along - routeProgress))
            if (score < bestScore) { bestProgress = along; bestScore = score }
        }
        onRoute = bestProgress >= 0
        if (onRoute) { routeProgress = bestProgress; matchedFix = vehiclePosition }
    }
    onVehiclePositionChanged: {
        matchPosition()
        if (gear !== "D" || !routeReady || !vehiclePosition.isValid || onRoute) offRouteSamples = 0
        else if (++offRouteSamples >= 3) {
            queueRoute()
            if (!muted && !voiceSuspended && Date.now() - lastRerouteTime > 15000) {
                lastRerouteTime = Date.now()
                navigationStatus("reroute", -1)
            }
        }
        updateGuidance()
        if (gear === "D") camera()
    }
    onRouteReadyChanged: { if (!routeReady) cancelSpeech(); indexRoute(); updateGuidance() }

    function chooseDestination(coordinate) {
        ++pickRevision
        if (!coordinate.isValid)
            return
        browsing = false
        departurePending = true
        lastRerouteTime = -Infinity
        destination = coordinate
        queueRoute()
    }

    function chooseAt(point) {
        if (!edition2 || mapStartup.useBasic || vectorMap.title !== "Map ready") {
            chooseDestination(map.toCoordinate(point))
            return
        }
        // Pick against the visible vector camera, including its pitch and padding.
        const revision = ++pickRevision
        const pixel = JSON.stringify([point.x, point.y])
        vectorMap.runJavaScript("map.unproject(" + pixel + ").toArray()", function(coordinate) {
            if (drive && drive.visible && !drive.compact && revision === drive.pickRevision && coordinate && coordinate.length === 2)
                drive.chooseDestination(QtPositioning.coordinate(coordinate[1], coordinate[0]))
        })
    }

    function queueRoute() {
        offRouteSamples = 0
        requestDelay.stop()
        routes.cancel()
        routes.reset()
        routeDeadline.stop()
        timedOut = false
        if (vehiclePosition.isValid && destination.isValid)
            requestDelay.restart()
    }

    Plugin {
        id: osm
        name: "osm"
        PluginParameter { name: "osm.mapping.custom.host"; value: drive.tileHost }
        PluginParameter { name: "osm.mapping.providersrepository.disabled"; value: true }
        PluginParameter { name: "osm.mapping.prefetching_style"; value: "NoPrefetching" }
        PluginParameter { name: "osm.mapping.cache.directory"; value: routeTileCache }
        PluginParameter { name: "osm.useragent"; value: "CE437Infotainment/1.0" }
        PluginParameter { name: "osm.routing.host"; value: drive.routingHost }
    }

    RouteQuery {
        id: query
        travelModes: RouteQuery.CarTravel
        numberAlternativeRoutes: 0
    }

    RouteModel {
        id: routes
        objectName: "driveRoutes"
        plugin: osm
        query: query
        autoUpdate: false
        onStatusChanged: {
            if (status !== RouteModel.Loading)
                routeDeadline.stop()
            if (status === RouteModel.Ready && count > 0) {
                Qt.callLater(function() {
                    if (drive.routeReady)
                        drive.camera()
                })
            }
        }
    }

    Timer {
        id: requestDelay
        interval: 400
        onTriggered: {
            if (!drive.vehiclePosition.isValid || !drive.destination.isValid)
                return
            query.waypoints = [drive.vehiclePosition, drive.destination]
            routeDeadline.start()
            routes.update()
        }
    }

    Timer {
        id: routeDeadline
        interval: 12000
        onTriggered: {
            drive.timedOut = true
            routes.cancel()
        }
    }

    Loader {
        id: receiver
        active: drive.gpsDevice.length > 0
        sourceComponent: PositionSource {
            name: "nmea"
            active: true
            PluginParameter { name: "nmea.source"; value: "serial:" + drive.gpsDevice }
            PluginParameter { name: "nmea.baudrate"; value: 9600 }
            onPositionChanged: {
                if (position.coordinate.isValid)
                    drive.acceptFix(position.coordinate, position.directionValid && position.speedValid && position.speed >= 1.5 ? position.direction : -1)
            }
        }
    }
    readonly property bool dualGps: typeof gpsInputs !== "undefined" && !!gpsInputs && !gpsDevice && !localPreview
    Connections {
        target: drive.dualGps ? gpsInputs : null
        function onFix(lat, lon, heading) {
            drive.acceptFix(QtPositioning.coordinate(lat, lon), heading)
        }
        function onLost() { fixDeadline.stop(); drive.clearFix() }
        Component.onCompleted: if (drive.dualGps) gpsInputs.current()
    }
    function acceptFix(point, heading) {
        const regainedFix = !drive.gpsPosition.isValid
        drive.course = heading
        drive.gpsPosition = point
        fixDeadline.restart()
        if (!drive.seenFix) {
            drive.seenFix = true
            map.center = drive.gpsPosition
            map.zoomLevel = 15
        }
        if (regainedFix && drive.destination.isValid && !drive.routeReady && routes.status !== RouteModel.Loading)
            drive.queueRoute()
    }
    function clearFix() {
        gpsPosition = QtPositioning.coordinate()
        course = -1
        cancelSpeech()
    }

    Timer {
        id: fixDeadline
        interval: 5000
        onTriggered: {
            // Keep the downloaded path and last progress through a tunnel.
            // An invalid fix already clears the marker, match and next turn.
            drive.clearFix()
        }
    }

    // The compact viewport crops the full map. Keep a pending pin in view
    // without moving the full map, inventing a fix or disturbing a saved route.
    Binding {
        target: map
        property: "center"
        when: drive.edition2 && drive.compact && drive.destination.isValid
              && !drive.vehiclePosition.isValid && !drive.routeReady
        value: drive.destination
    }

    Map {
        id: map
        objectName: "nativeDriveMap"
        anchors.fill: parent
        plugin: osm
        opacity: drive.edition2 && !mapStartup.useBasic ? 0 : 1
        activeMapType: supportedMapTypes[supportedMapTypes.length - 1]
        layer.enabled: drive.night && opacity > 0
        layer.effect: ShaderEffect { fragmentShader: "navigation-night.frag.qsb" }
        copyrightsVisible: false
        color: "#dfe8de"
        // Initial map viewport near UIT; only a GPS fix may position the vehicle marker.
        center: QtPositioning.coordinate(10.870, 106.803)
        zoomLevel: 14

        TapHandler {
            enabled: !drive.compact
            gesturePolicy: TapHandler.DragThreshold
            // The card can shrink before this passive handler receives the release.
            property bool pressedOnForecast: false
            function overForecast(pos) {
                const forecast = forecastLoader.item
                return !!forecast && forecast.coversPoint(map, pos)
            }
            onPressedChanged: if (pressed) pressedOnForecast = overForecast(point.position)
            onTapped: (eventPoint) => {
                if (!pressedOnForecast && !overForecast(eventPoint.position))
                    drive.chooseAt(eventPoint.position)
            }
        }

        DragHandler {
            enabled: !drive.compact
            target: null
            onActiveChanged: if (active && !drive.browsing && drive.edition2 && drive.gear === "D" && drive.vehiclePosition.isValid) {
                map.center = drive.vehiclePosition
            }
            onTranslationChanged: (delta) => { drive.browsing = true; map.pan(-delta.x, -delta.y) }
        }

        PinchHandler {
            enabled: !drive.compact
            id: pinch
            target: null
            property geoCoordinate anchor
            grabPermissions: PointerHandler.TakeOverForbidden
            onActiveChanged: {
                if (active && !drive.browsing && drive.edition2 && drive.gear === "D" && drive.vehiclePosition.isValid)
                    map.center = drive.vehiclePosition
                if (active) drive.browsing = true
                if (active)
                    anchor = map.toCoordinate(centroid.position, false)
            }
            onScaleChanged: (delta) => {
                map.zoomLevel = Math.max(map.minimumZoomLevel, Math.min(map.maximumZoomLevel, map.zoomLevel + Math.log2(delta)))
                map.alignCoordinateToPoint(anchor, centroid.position)
            }
        }

        WheelHandler {
            enabled: !drive.compact
            onWheel: (event) => { drive.browsing = true; map.zoomLevel += event.angleDelta.y / 120 }
        }

        MapPolyline {
            id: routeLine
            z: 1
            path: drive.routeReady ? routes.get(0).path : []
            line.width: 9
            line.color: "#ffffff"
        }
        MapPolyline {
            z: 2
            path: routeLine.path
            line.width: 5
            line.color: "#165cdb"
        }

        MapQuickItem {
            id: vehicleMarker
            z: 3
            coordinate: drive.vehiclePosition
            visible: coordinate.isValid
            anchorPoint: Qt.point(21, 21)
            sourceItem: Rectangle {
                width: 42
                height: 42
                radius: 21
                color: "#353a85f5"
                Rectangle {
                    anchors.centerIn: parent
                    width: 19
                    height: 19
                    radius: width / 2
                    color: "#206ae2"
                    border.color: "white"
                    border.width: 3
                }
            }
        }

        MapQuickItem {
            id: destinationMarker
            z: 4
            coordinate: drive.destination
            visible: coordinate.isValid
            anchorPoint: Qt.point(16, 39)
            sourceItem: Canvas {
                width: 32; height: 40
                onPaint: {
                    const c = getContext("2d")
                    c.reset(); c.beginPath(); c.moveTo(16,38)
                    c.bezierCurveTo(14,32,2,22,2,16)
                    c.bezierCurveTo(2,-2,30,-2,30,16)
                    c.bezierCurveTo(30,22,18,32,16,38)
                    c.fillStyle="#d94646"; c.fill()
                    c.strokeStyle="white"; c.lineWidth=2; c.stroke()
                    c.beginPath(); c.arc(16,15,5,0,2*Math.PI)
                    c.fillStyle="white"; c.fill()
                }
            }
        }
    }

    WebEngineView {
        id: vectorMap
        objectName: "vectorDriveMap"
        // Preserve the Chromium surface across full/compact transitions. The
        // dashboard card clips the centered view, so its local camera scale
        // stays the same without reallocating a WebGL buffer on every tap.
        anchors.centerIn: parent
        width: drive.edition2 && drive.vectorViewport.width > 0 ? drive.vectorViewport.width : drive.width
        height: drive.edition2 && drive.vectorViewport.height > 0 ? drive.vectorViewport.height : drive.height
        backgroundColor: drive.edition2 ? (drive.night ? "#19242e" : "#eff0eb") : "white"
        enabled: false
        opacity: drive.edition2 ? (mapStartup.useBasic ? 0 : 1) : (title === "Map ready" ? 1 : 0)
        onRenderProcessTerminated: {
            // Keep the existing route, vehicle and touch coordinates on the native map.
            if (drive.edition2) {
                ++drive.pickRevision
                mapStartup.useBasic = true
            }
        }
        url: Qt.resolvedUrl(drive.edition2 ? "vector-map.html?ui=2" : "vector-map.html")
        settings.localContentCanAccessRemoteUrls: true
        property var viewState: [map.center.longitude, map.center.latitude, map.zoomLevel - 1, map.bearing,
            drive.vehiclePosition.isValid ? [drive.vehiclePosition.longitude,drive.vehiclePosition.latitude] : null,
            drive.destination.isValid ? [drive.destination.longitude,drive.destination.latitude] : null, drive.night, drive.gear === "D",
            drive.edition2 && drive.gear === "D" && drive.course >= 0 ? drive.course - map.bearing : null,
            drive.edition2 && drive.gear === "D" && drive.routeReady && drive.course >= 0 &&
                drive.vehiclePosition.isValid && !drive.browsing && !drive.compact && !drive.routeOverview,
            drive.edition2 ? drive.completedFraction : 0,
            drive.edition2 && drive.gear === "D" && drive.routeReady && drive.vehiclePosition.isValid &&
                !drive.browsing && !drive.compact && !drive.routeOverview]
        function canSync() { return title === "Map initialized" || title === "Map ready" }
        function syncView() { if (canSync()) runJavaScript("updateView("+JSON.stringify(viewState)+")") }
        function syncRoute() {
            if (!canSync()) return
            const coords = []
            const path = drive.routeReady ? routes.get(0).path : []
            for (let i = 0; i < path.length; i++) coords.push([path[i].longitude,path[i].latitude])
            runJavaScript("updateRoute("+JSON.stringify(coords)+")")
        }
        onTitleChanged: {
            if (title === "Map ready" && drive.edition2)
                mapStartup.useBasic = false
            syncRoute()
            syncView()
        }
        onViewStateChanged: Qt.callLater(syncView)
        Connections { target: drive; function onRouteReadyChanged() { Qt.callLater(vectorMap.syncRoute) } }
        onWidthChanged: if (drive.edition2) Qt.callLater(syncView)
        onHeightChanged: if (drive.edition2) Qt.callLater(syncView)
    }

    Rectangle {
        id: mapStartup
        objectName: "mapStartup"
        anchors.fill: parent
        z: 10
        property bool useBasic: false
        property bool delayed: false
        visible: drive.edition2 && vectorMap.title !== "Map ready" && !useBasic
        color: drive.night ? "#151d29" : "#f1f4f6"
        // Block destination picks on the full map while loading. In the
        // cluster the entire card remains a shortcut to Navigation.
        MouseArea { anchors.fill: parent; enabled: !drive.compact }
        Timer {
            interval: 10000
            running: mapStartup.visible && !mapStartup.delayed
            onTriggered: mapStartup.delayed = true
        }
        Column {
            anchors.centerIn: parent
            spacing: 10
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: mapStartup.delayed ? "Map is taking longer to load" : "Loading map…"
                color: drive.secondaryInk
            }
            Basic.Button {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: mapStartup.delayed && !drive.compact
                text: "Use basic map"
                onClicked: mapStartup.useBasic = true
            }
        }
    }

    Rectangle {
        id: guidanceBanner
        objectName: "gpsStatusBanner"
        MouseArea { anchors.fill: parent; enabled: !drive.compact; preventStealing: true }
        readonly property bool turning: !!drive.nextInstruction && (!drive.edition2 || (drive.gear === "D" && !drive.routeOverview))
        visible: (!drive.compact && !drive.edition2) ||
                 (drive.edition2 && !drive.vehiclePosition.isValid && !turning && (!drive.compact || drive.routeReady))
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.margins: 14
        width: turning ? Math.min(parent.width * 0.51, drive.edition2 ? Math.max(211, positionLabel.implicitWidth + 100) : 360) : positionLabel.implicitWidth + 28
        height: turning ? 76 : 38
        radius: drive.edition2 ? 16 : 12
        color: turning ? (drive.edition2 ? "#152e41" : "#07594e") : drive.panel
        border.width: drive.edition2 ? 1 : 0
        border.color: turning ? "#365266" : drive.night ? "#384859" : "#d4dcdf"
        Rectangle {
            visible: drive.edition2 && guidanceBanner.turning
            anchors.verticalCenter: parent.verticalCenter
            x: 8; width: 60; height: 60; radius: 13
            color: "#146478"
        }
        ManeuverArrow {
            id: maneuver
            visible: guidanceBanner.turning
            anchors.left: parent.left; anchors.leftMargin: 12; anchors.verticalCenter: parent.verticalCenter
            width: 50; height: 50; direction: drive.turnDirection
        }
        Label {
            visible: maneuver.visible
            anchors.left: maneuver.right; anchors.leftMargin: drive.edition2 ? 18 : 12; anchors.top: parent.top; anchors.topMargin: 5
            text: drive.turnDistance; color: "white"; font.pixelSize: drive.edition2 ? 30 : 27; font.bold: true
        }
        Label {
            id: positionLabel
            anchors.left: parent.left; anchors.leftMargin: maneuver.visible ? (drive.edition2 ? 80 : 74) : 14
            anchors.right: parent.right; anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: maneuver.visible ? 15 : 0
            elide: Text.ElideRight
            text: guidanceBanner.turning ? drive.nextInstruction.replace(/^.*? onto /i,"")
                : drive.seenFix && !drive.vehiclePosition.isValid ? "GPS signal lost"
                : drive.previewAtUit ? "UIT · Preview"
                : drive.vehiclePosition.isValid ? "GPS connected"
                : !drive.gpsDevice && !drive.dualGps ? "GPS not connected"
                : receiver.item && receiver.item.sourceError !== PositionSource.NoError ? "GPS unavailable"
                : "Waiting for GPS"
            color: maneuver.visible ? "white" : drive.ink
            font.pixelSize: maneuver.visible ? 17 : 14
            font.weight: Font.DemiBold
        }
    }

    Edition.TurnCue {
        objectName: "mapTurnCue"
        visible: drive.edition2 && !drive.compact && guidanceBanner.turning
        navigation: drive
        anchors.left: parent.left; anchors.top: parent.top; anchors.margins: 12
        width: Math.min(parent.width * 0.53, implicitWidth)
        MouseArea { anchors.fill: parent }
    }

    Rectangle {
        id: arrival
        objectName: "routeArrival"
        visible: drive.edition2 && !drive.compact && drive.routeReady
        anchors.left: parent.left; anchors.bottom: parent.bottom; anchors.margins: 12
        width: tripRow.implicitWidth + 30 + 62; height: 57; radius: 18
        color: drive.panel; border.color: drive.overlayBorder
        MouseArea { anchors.fill: parent }
        Row {
            id: tripRow
            x: 15; anchors.verticalCenter: parent.verticalCenter; spacing: 12
            Column {
                Text { text: drive.arrivalTime; color: drive.ink; font.pixelSize: 20; font.weight: Font.DemiBold }
                Text { text: "Arrival"; color: drive.secondaryInk; font.pixelSize: 12 }
            }
            Rectangle { width: 1; height: 25; anchors.verticalCenter: parent.verticalCenter; color: drive.overlayBorder }
            Column {
                Text {
                    text: (drive.remainingSeconds > 0 && drive.remainingSeconds < 30 ? "<1" : Math.round(drive.remainingSeconds / 60)) + " min"
                    color: drive.night ? "#9de0c6" : "#12684d"; font.pixelSize: 16; font.weight: Font.DemiBold
                }
                Text { text: drive.remainingDistance; color: drive.secondaryInk; font.pixelSize: 13; font.weight: Font.Medium }
            }
        }
        Rectangle {
            anchors.right: parent.right; anchors.rightMargin: 62; anchors.verticalCenter: parent.verticalCenter
            width: 1; height: 25; color: drive.overlayBorder
        }
    }
    Rectangle {
        id: routeStatus
        visible: !drive.compact && (!drive.edition2 || !drive.routeReady)
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.margins: 14
        anchors.bottomMargin: 24
        width: Math.min(parent.width - (drive.edition2 && drive.destination.isValid ? 126 : 90), Math.max(drive.edition2 ? 145 : 230, routeLabel.implicitWidth + 42 + (retry.visible ? 78 : 0)))
        height: drive.edition2 ? 46 : 54
        radius: drive.edition2 ? 15 : 18
        color: drive.panel
        border.width: drive.edition2 ? 1 : 0
        border.color: drive.night ? "#384859" : "#d4dcdf"
        MouseArea { anchors.fill: parent; enabled: drive.edition2 }
        Rectangle {
            x: 13; anchors.verticalCenter: parent.verticalCenter
            width: 4; height: 23; radius: 2
            color: drive.routeFailed ? "#e89539" : drive.edition2 && drive.routeReady ? (drive.night ? "#70d9ab" : "#187a54") : "#4285f4"
        }
        Label {
            id: routeLabel
            x: 26; anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 38 - (retry.visible ? 78 : 0)
            elide: Text.ElideRight
            text: drive.routeMessage
            color: drive.ink
            font.pixelSize: 16
            font.weight: Font.DemiBold
        }
        Basic.Button {
            id: retry
            objectName: "retryRoute"
            anchors.right: parent.right; anchors.rightMargin: 5; anchors.verticalCenter: parent.verticalCenter
            width: 70; height: 44
            visible: drive.routeFailed
            text: "Retry"
            onClicked: drive.queueRoute()
        }
    }

    // On the full V2 map the three map tools share a single touch surface.
    Rectangle {
        id: toolRail
        visible: drive.edition2 && !drive.compact
        anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 12
        width: 50; height: (drive.destination.isValid ? 3 : 2) * 46 + 4
        radius: 21; color: drive.panel; border.color: drive.overlayBorder
        MouseArea { anchors.fill: parent }
        Repeater {
            model: drive.destination.isValid ? 2 : 1
            Rectangle {
                required property int index
                x: 13; y: 2 + (index + 1) * 46
                width: 24; height: 1; color: drive.overlayBorder
            }
        }
    }

    component MapAction: Basic.Button {
        id: action
        required property string glyph
        property int glyphSize: 22
        property color glyphColor: drive.ink
        property bool inRail: drive.edition2 && !drive.compact
        padding: 0
        contentItem: Item {
            HmiIcon {
                anchors.centerIn: parent
                width: action.glyphSize; height: width; kind: action.glyph
                tint: action.enabled ? action.glyphColor : drive.secondaryInk
                opacity: action.enabled ? 1 : 0.55
            }
        }
        background: Rectangle {
            anchors.fill: parent; anchors.margins: action.inRail ? 3 : 0
            radius: action.inRail ? 9 : action.glyph === "voice" || action.glyph === "voice-off" ? 12 : width / 2
            color: action.down ? (drive.night ? "#263d51" : "#e3edf9") : action.inRail ? "transparent" : drive.panel
            border.width: action.visualFocus ? 2 : drive.edition2 && !action.inRail ? 1 : 0
            border.color: action.visualFocus ? drive.routeInk : drive.overlayBorder
        }
    }

    MapAction {
        objectName: "mapVoice"
        visible: !drive.compact && drive.destination.isValid
        width: inRail ? 46 : 54; height: 46
        x: inRail ? toolRail.x + 2 : drive.width - width - 14
        y: inRail ? toolRail.y + 2 : 14
        glyph: drive.muted ? "voice-off" : "voice"
        glyphSize: inRail ? 22 : 25
        Accessible.name: drive.muted ? "Unmute directions" : "Mute directions"
        onClicked: drive.muted = !drive.muted
    }
    MapAction {
        id: locate
        objectName: "recenterMap"
        visible: !drive.compact
        width: inRail ? 46 : 50; height: width
        x: inRail ? toolRail.x + 2 : drive.width - width - 14
        y: inRail ? toolRail.y + toolRail.height - 94 : drive.height - height - 42
        glyph: "locate"; glyphSize: inRail ? 23 : 38
        glyphColor: inRail && drive.vehiclePosition.isValid && !drive.browsing ? drive.routeInk : drive.ink
        enabled: drive.vehiclePosition.isValid
        Accessible.name: "Center on vehicle"
        onClicked: { drive.routeOverview = false; drive.browsing = false; map.center = drive.vehiclePosition; map.zoomLevel = 16; drive.camera() }
    }
    Basic.Button {
        id: endRoute
        objectName: "clearRoute"
        visible: !drive.compact && drive.destination.isValid
        width: drive.edition2 ? 60 : 50
        height: drive.edition2 ? 44 : 50
        x: !drive.edition2 ? locate.x : drive.routeReady ? arrival.x + arrival.width - width - 1 : routeStatus.x + routeStatus.width + 6
        y: !drive.edition2 ? locate.y - height - 9 : drive.routeReady ? arrival.y + (arrival.height - height) / 2 : routeStatus.y + (routeStatus.height - height) / 2
        Accessible.name: "Clear route"
        text: drive.edition2 ? (drive.routeReady ? "End" : "Cancel") : "×"
        padding: 0
        contentItem: Text {
            text: endRoute.text
            color: drive.edition2 ? (drive.night ? "#ffb7ae" : "#a0332a") : drive.ink
            font.pixelSize: drive.edition2 ? 15 : 27
            font.weight: drive.edition2 ? Font.DemiBold : Font.Normal
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle {
            radius: 10
            color: endRoute.down ? (drive.night ? "#4a3235" : "#fae7e4") : drive.edition2 && drive.routeReady ? "transparent" : drive.panel
            border.width: endRoute.visualFocus ? 2 : drive.edition2 && !drive.routeReady ? 1 : 0
            border.color: endRoute.visualFocus ? drive.routeInk : drive.overlayBorder
        }
        onClicked: {
            drive.cancelSpeech()
            ++drive.pickRevision
            drive.departurePending = false
            drive.destination = QtPositioning.coordinate()
            drive.queueRoute()
        }
    }
    // Forecast is opt-in and specific to the parked preview, never the CAN screen.
    Loader {
        id: forecastLoader
        readonly property real actionX: arrival.x + arrival.width + 8
        anchors.fill: parent
        active: drive.edition2 && localPreview && drive.visible && !drive.compact &&
                !drive.voiceSuspended && drive.routeReady && drive.destination.isValid &&
                drive.vehiclePosition.isValid && drive.gear === "P" && drive.speedKmh === 0 &&
                drive.width >= Math.max(448, actionX + 164) && drive.height >= 165 && typeof arrivalWeather !== "undefined" && !!arrivalWeather
        sourceComponent: Edition.ArrivalForecast {
            navigation: drive
            service: arrivalWeather
            keyPosition: forecastLoader.actionX
        }
    }
    MapAction {
        id: credits
        objectName: "mapCredits"
        width: inRail ? 46 : 34; height: width
        x: inRail ? toolRail.x + 2 : drive.width - width - 3
        y: inRail ? toolRail.y + toolRail.height - height - 2 : drive.height - height - 3
        glyph: "info"; glyphSize: inRail ? 20 : 21
        glyphColor: checked ? drive.routeInk : drive.secondaryInk
        checkable: true
        Accessible.name: "Map attribution"
    }
    Label {
        visible: credits.checked
        x: Math.max(3, credits.x - width - 5)
        y: Math.max(3, Math.min(parent.height - height - 3, credits.y + (credits.height - height)/2))
        width: Math.min(implicitWidth, Math.max(50, credits.x - 9))
        wrapMode: Text.Wrap
        padding: 7
        text: '<a href="https://openfreemap.org">OpenFreeMap</a> · <a href="https://openmaptiles.org">© OpenMapTiles</a> · <a href="https://www.openstreetmap.org/copyright">© OpenStreetMap contributors</a>'
        textFormat: Text.RichText
        linkColor: drive.ink
        color: drive.ink
        font.pixelSize: 11
        background: Rectangle { radius: 6; color: drive.panel }
        onLinkActivated: link => { if (typeof windowed === "undefined" || windowed) Qt.openUrlExternally(link) }
    }
}
