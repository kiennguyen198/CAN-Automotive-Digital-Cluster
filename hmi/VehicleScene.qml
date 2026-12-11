import QtQuick
import QtQuick3D
import QtQuick3D.AssetUtils

Item {
    id: scene
    clip: true

    required property bool signalAvailable
    required property bool doorOpen
    required property bool driverBeltWarning
    required property bool passengerBeltWarning
    required property bool leftLamp
    required property bool rightLamp
    required property int turnSide
    required property bool highBeam
    required property bool lowBeam
    required property real driveSpeed
    required property bool reverse
    required property bool reverseAssist
    required property bool allowOrbit
    required property color warningInk
    required property color accentInk
    required property bool night

    readonly property bool cabin: viewMode === "cabin"
    // RuntimeLoader imports a glTF synchronously. Spread its work across
    // rendered frames and keep the entire car hidden until all parts are ready.
    property bool incremental: false
    property bool fallbackBody: false
    readonly property bool splitBody: incremental && !fallbackBody
    readonly property var parts: [part0, part1, part2, part3, part4, part5]
    // On the Pi, loading the canopy first compiles too many material variants
    // in one frame. Warm shared shaders with the wheels and smaller meshes.
    // Each axle, canopy, door and plate gets a separate turn. Keep the nodes
    // in their original draw order and change only when their sources load.
    readonly property int lastStep: 5 + parts.length
    property int progress: 0
    readonly property int loadStep: incremental ? progress : lastStep
    FrameAnimation {
        running: scene.loadStep < scene.lastStep && scene.visible
        // A render and a CAN event-loop turn between import batches.
        onTriggered: if (currentFrame % 3 === 0) scene.progress++
    }
    // A quick jump to Media can hide the car before its first batch.
    // Let that transition finish before quietly continuing the import.
    // A visible scene always uses the normal frame-paced path above.
    Timer {
        id: hiddenLoad
        property bool underway: false
        running: scene.incremental && !scene.visible && scene.loadStep < scene.lastStep
        interval: underway ? 170 : 900
        repeat: true
        onRunningChanged: if (!running) underway = false
        onTriggered: {
            if (scene.visible || scene.loadStep >= scene.lastStep) return
            underway = true
            scene.progress++
        }
    }
    readonly property bool bodyReady: splitBody
        ? parts.every(part => part.status === RuntimeLoader.Success)
        : body.status === RuntimeLoader.Success
    readonly property bool ready: bodyReady && canopy.status === RuntimeLoader.Success
                                  && door.status === RuntimeLoader.Success && wheels.every(wheel => wheel.ready)
                                  && (!showRearPlate || rearPlate.status === RuntimeLoader.Success)
    readonly property bool failed: body.status === RuntimeLoader.Error || canopy.status === RuntimeLoader.Error
                                   || door.status === RuntimeLoader.Error || wheels.some(wheel => wheel.failed)
                                   || (showRearPlate && rearPlate.status === RuntimeLoader.Error)
    readonly property var wheels: [frontLeft, frontRight, rearLeft, rearRight]
    property real wheelAngle: 0
    property bool interactionBlocked: false
    readonly property bool canOrbit: !interactionBlocked && ready && allowOrbit && turnSide === 0 && !reverseAssist && !doorOpen && !driverBeltWarning
                                     && !passengerBeltWarning && cabinReveal < 0.02
                                     && !(automaticFlight && cameraMove.running)
                                     && (signalAvailable || !hasTelemetry)
    property bool hasTelemetry: false
    property string viewMode: "exterior"
    // +1 = driver seat, -1 = passenger seat, 0 = both front seats.
    property int seatFocus: 0
    property bool lowProfile: false
    property bool showRearPlate: false
    property bool keepCarInFrame: false
    readonly property real homePitch: lowProfile ? 12 : 17
    readonly property real homeYaw: lowProfile ? 35 : 44
    readonly property real homeDistance: lowProfile ? 490 : 480
    property real orbitYaw: homeYaw
    property real orbitPitch: homePitch
    property real orbitDistance: homeDistance
    property real yaw: orbitYaw
    property real pitch: orbitPitch
    property real distance: exteriorDistance()
    property real aimX: 0
    property real aimY: 42
    property real aimZ: 15
    property real roll: 0
    property real cabinReveal: 0
    property real flight: 1
    property bool automaticFlight: false
    property var flightStart
    property var flightEnd
    onFlightChanged: if (flightStart && flightEnd) applyCameraFrame()

    function updateFromTelemetry() {
        if (!signalAvailable)
            return
        if (signalAvailable)
            hasTelemetry = true
        const nextMode = reverseAssist ? "reverse"
                                 : doorOpen ? "door"
                                 : (driverBeltWarning || passengerBeltWarning) ? "cabin"
                                 : turnSide === 1 ? "turnLeft" : turnSide === -1 ? "turnRight" : "exterior"
        const nextSeat = nextMode === "cabin" ? Number(driverBeltWarning) - Number(passengerBeltWarning) : 0
        if (viewMode === nextMode && seatFocus === nextSeat)
            return
        seatFocus = nextSeat
        viewMode = nextMode
        animateCamera()
    }

    onSignalAvailableChanged: Qt.callLater(updateFromTelemetry)
    onDoorOpenChanged: Qt.callLater(updateFromTelemetry)
    onDriverBeltWarningChanged: Qt.callLater(updateFromTelemetry)
    onPassengerBeltWarningChanged: Qt.callLater(updateFromTelemetry)
    onReverseAssistChanged: Qt.callLater(updateFromTelemetry)
    onTurnSideChanged: Qt.callLater(updateFromTelemetry)
    Component.onCompleted: updateFromTelemetry()

    function animateCamera(duration) {
        cameraMove.stop()
        automaticFlight = !duration
        const showingDoor = viewMode === "door"
        const showingRear = viewMode === "reverse"
        const turnView = viewMode === "turnLeft" || viewMode === "turnRight"
        const rearYaw = lowProfile ? 153 : 170
        const targetYaw = showingDoor ? 99 : showingRear ? rearYaw : cabin ? (lowProfile ? 120 : 180) - seatFocus * 13
                          : turnView ? turnSide * 49 : orbitYaw
        const yawDelta = ((targetYaw - yaw) % 360 + 540) % 360 - 180
        flightStart = {
            yaw: yaw, pitch: pitch, distance: distance, roll: roll,
            x: aimX, y: aimY, z: aimZ, reveal: cabinReveal
        }
        flightEnd = {
            yaw: yaw + yawDelta,
            pitch: showingDoor ? 31 : showingRear ? (lowProfile ? 13 : 19) : cabin ? (lowProfile ? 62 : 74) : turnView ? 16 : orbitPitch,
            distance: showingDoor ? 585 : showingRear ? (lowProfile ? 535 : 515) : cabin ? (lowProfile ? 665 : seatFocus === 0 ? 405 : 375) : turnView ? 495 : exteriorDistance(),
            roll: showingDoor ? -3 : 0,
            x: cabin ? seatFocus * 18 : 0,
            y: cabin && !lowProfile ? 61 : 42,
            z: showingRear ? (lowProfile ? 0 : -25) : cabin ? (lowProfile ? 0 : 28) : 15,
            reveal: cabin ? 1 : 0
        }
        flight = 0
        cameraMove.duration = duration || (cabinReveal > 0 || cabin ? 850 : 690)
        cameraMove.start()
    }

    function mix(from, to, progress) {
        return from + (to - from) * progress
    }

    function applyCameraFrame() {
        const from = flightStart
        const to = flightEnd
        // Arc over the roof before closing in on the cabin.
        const lift = Math.max(0, to.reveal - from.reveal) * Math.sin(Math.PI * flight)
        const zoomProgress = flight - 0.16 * lift
        yaw = mix(from.yaw, to.yaw, flight)
        pitch = mix(from.pitch, to.pitch, flight) + 6 * lift
        distance = mix(from.distance, to.distance, zoomProgress)
        roll = mix(from.roll, to.roll, flight)
        aimX = mix(from.x, to.x, flight)
        aimY = mix(from.y, to.y, flight)
        aimZ = mix(from.z, to.z, flight)
        cabinReveal = mix(from.reveal, to.reveal, flight)
    }

    function exteriorDistance() {
        const heading = Math.cos(orbitYaw * Math.PI / 180)
        const frontOrRear = Math.pow(heading, 4)
        // The rear wing projects beyond the wheelbase in three-quarter rear views.
        const orbitAllowance = 0.007 * Math.max(0, orbitPitch - 26)
                             + 0.09 * frontOrRear * orbitPitch / 26 + 0.17 * Math.max(0, -heading)
        return orbitDistance * (1 + orbitAllowance)
    }

    // Outside the GT3 silhouette (cm), including wheels, mirrors and the fixed wing.
    // Each [half-width, height, lengthwise position] represents both sides.
    readonly property var framingPoints: [
        [0,33,-249], [0,114,-240], [16,13,-235], [70,20,-233], [81,116,-225],
        [99,69,-162], [101,7,-153], [72,-4,-135], [98,-3,-135],
        [0,133,-26], [55,129,-22], [0,128,13], [108,94,21], [94,-4,130],
        [98,65,155], [76,79,173], [94,9,193], [89,43,201], [69,43,218],
        [49,9,232], [0,46,237], [0,9,239]
    ]

    function furthestPoint(nx, ny, nz, doorCos, doorSin) {
        // Transform the frame edge into the moving door's local coordinates.
        const doorX = doorCos * nx - doorSin * nz
        const doorZ = doorSin * nx + doorCos * nz
        let farthest = hinge.x * nx + hinge.y * ny + hinge.z * nz
                     + 22 * Math.abs(doorX) + Math.max(-39 * ny, 57 * ny)
                     + Math.max(-126 * doorZ, 4 * doorZ)
        const absX = Math.abs(nx)
        for (const point of framingPoints)
            farthest = Math.max(farthest, absX * point[0] + ny * point[1] + nz * point[2])
        return farthest - (aimX * nx + aimY * ny + aimZ * nz)
    }

    function fittedDistance() {
        if (!keepCarInFrame || width < 2 || height < 2)
            return distance
        const inset = Math.min(width, height) * 0.04
        const tanHalfFov = Math.tan(vehicleCamera.fieldOfView * Math.PI / 360)
        const horizontal = height / ((width - 2 * inset) * tanHalfFov)
        const vertical = height / ((height - 2 * inset) * tanHalfFov)
        const back = cameraAxes.forward.times(-1)
        const right = cameraAxes.right.times(horizontal)
        const up = cameraAxes.up.times(vertical)
        const radians = hinge.angle * Math.PI / 180
        const doorCos = Math.cos(radians), doorSin = Math.sin(radians)
        // Minimum camera distance satisfying all four perspective frame edges.
        let result = distance
        for (const axis of [right, up]) {
            for (const side of [-1, 1]) {
                result = Math.max(result, furthestPoint(back.x + side * axis.x,
                    back.y + side * axis.y, back.z + side * axis.z, doorCos, doorSin))
            }
        }
        return result
    }

    function adjustZoom(value, immediate) {
        glide.stop()
        orbitDistance = Math.max(lowProfile ? 425 : 465, Math.min(950, value))
        if (immediate) {
            cameraMove.stop()
            distance = exteriorDistance()
        } else {
            animateCamera(380)
        }
    }

    // Integrate the final drag velocity over a short, decelerating release.
    property real releaseYaw: 0
    property real releaseTravel: 0
    property real releaseProgress: 0
    onReleaseProgressChanged: if (glide.running && canOrbit) {
        orbitYaw = releaseYaw + releaseTravel * releaseProgress
        yaw = orbitYaw
        distance = exteriorDistance()
    }
    NumberAnimation {
        id: glide
        target: scene; property: "releaseProgress"; from: 0; to: 1
        duration: 320; easing.type: Easing.OutCubic
    }
    onCanOrbitChanged: if (!canOrbit) glide.stop()
    onAllowOrbitChanged: if (!allowOrbit && signalAvailable) {
        glide.stop()
        const needsReset = Math.abs(orbitYaw - homeYaw) > 0.1 || Math.abs(orbitPitch - homePitch) > 0.1
                           || Math.abs(orbitDistance - homeDistance) > 0.1 || cameraMove.running
        orbitYaw = homeYaw
        orbitPitch = homePitch
        orbitDistance = homeDistance
        if (needsReset && viewMode === "exterior" && !reverseAssist && !doorOpen
                && !driverBeltWarning && !passengerBeltWarning)
            animateCamera(440)
    }

    NumberAnimation {
        id: cameraMove
        target: scene
        property: "flight"
        from: 0
        to: 1
        easing.type: Easing.InOutSine
    }

    FrameAnimation {
        running: scene.visible && scene.ready && scene.driveSpeed > 0
        onTriggered: {
            // Compress the whole speed range into a readable visual rotation rate.
            const speedFraction = Math.min(scene.driveSpeed / 300, 1)
            const degreesPerSecond = 840 * Math.sqrt(speedFraction)
            // Limit time per frame so fast wheels do not appear to spin backwards on a dropped frame.
            const animationSeconds = Math.min(frameTime, 1 / 56)
            const direction = scene.reverse ? -1 : 1
            scene.wheelAngle = (scene.wheelAngle + direction * degreesPerSecond * animationSeconds) % 360
        }
    }


    Text {
        visible: scene.failed
        anchors.centerIn: parent
        text: "Vehicle model unavailable"
        color: scene.warningInk
        font.pixelSize: 14
    }

    View3D {
        id: viewport
        anchors.fill: parent
        camera: vehicleCamera
        // Supersample the 3D layer while keeping the cluster text at native resolution.
        readonly property real supersample: Qt.platform.os === "linux" ? 1.2 : 1.5
        explicitTextureWidth: Math.ceil(width * supersample * Screen.devicePixelRatio)
        explicitTextureHeight: Math.ceil(height * supersample * Screen.devicePixelRatio)
        visible: !scene.failed
        opacity: scene.ready ? 1 : 0.001
        Behavior on opacity { NumberAnimation { duration: 200 } }

        environment: SceneEnvironment {
            backgroundMode: SceneEnvironment.Transparent
            antialiasingMode: SceneEnvironment.MSAA
            antialiasingQuality: scene.lowProfile && Qt.platform.os === "windows" ? SceneEnvironment.High : SceneEnvironment.Medium
            tonemapMode: SceneEnvironment.TonemapModeFilmic
            lightProbe: Texture { source: "models/studio-small-03.ktx" }
            probeExposure: scene.lowProfile ? 0.82 : 0.69
            probeOrientation: Qt.vector3d(0, -50, 0)
            probeHorizon: 0.30
            specularAAEnabled: true
        }
        Node {
            position: Qt.vector3d(scene.aimX, scene.aimY, scene.aimZ)
            eulerRotation.y: scene.yaw
            Node {
                eulerRotation.x: -scene.pitch
                Node {
                    id: cameraAxes
                    eulerRotation.z: scene.roll
                    PerspectiveCamera {
                        id: vehicleCamera
                        z: scene.fittedDistance()
                        clipNear: 5
                        clipFar: 2400
                        fieldOfView: 32
                    }
                }
            }
        }
        DirectionalLight {
            eulerRotation: Qt.vector3d(-52, 35, 0)
            color: "#fff4e7"
            brightness: 1.48
            ambientColor: scene.lowProfile ? "#394853" : "#505e6c"
        }
        DirectionalLight {
            eulerRotation: Qt.vector3d(-27, -131, 0)
            color: "#c5dae9"
            brightness: scene.lowProfile ? 1.06 : 0.83
        }
        DirectionalLight {
            eulerRotation: Qt.vector3d(-11 - 56 * scene.cabinReveal, 95, 0)
            color: "#eff5ff"
            brightness: 0.62 + 0.58 * scene.cabinReveal
        }

        // A single textured ground plane keeps the contact shadow tied to the wheels
        // through orbit and zoom, without rendering another shadow-map pass.
        Model {
            source: "#Rectangle"
            y: -2
            eulerRotation.x: -90
            scale: Qt.vector3d(3.2, 5.65, 1)
            opacity: (1 - scene.cabinReveal) * (scene.night ? 0.90 : 0.48)
            materials: DefaultMaterial {
                lighting: DefaultMaterial.NoLighting
                diffuseMap: Texture { source: "models/contact-shadow.png" }
            }
        }
        component BodyPart: RuntimeLoader {
            required property int part
            required property int batch
            scale: Qt.vector3d(100, 100, 100)
            source: scene.splitBody && scene.loadStep >= batch
                    ? "models/porsche/body-stage-" + part + ".gltf" : ""
            onStatusChanged: if (status === RuntimeLoader.Error) {
                console.warn("Loading original body instead:", errorString)
                Qt.callLater(() => { scene.fallbackBody = true })
            }
        }
        BodyPart { id: part0; part: 0; batch: 2 }
        BodyPart { id: part1; part: 1; batch: 9 }
        BodyPart { id: part2; part: 2; batch: 3 }
        BodyPart { id: part3; part: 3; batch: 11 }
        BodyPart { id: part4; part: 4; batch: 4 }
        BodyPart { id: part5; part: 5; batch: 5 }
        RuntimeLoader {
            id: body
            source: scene.splitBody ? "" : scene.lowProfile ? "models/porsche/body-v2.gltf" : "models/porsche/body.glb"
            scale: Qt.vector3d(100, 100, 100)
            onStatusChanged: if (status === RuntimeLoader.Error) console.warn(errorString)
        }
        RuntimeLoader {
            id: canopy
            source: scene.loadStep >= 6 ? "models/porsche/canopy.glb" : ""
            scale: Qt.vector3d(100, 100, 100)
            // Reveal the seats once the camera can see down into the cabin.
            readonly property real cutaway: Math.max(0, Math.min(1, (scene.pitch - 34) / 22,
                                                                  (scene.cabinReveal - 0.32) / 0.58))
            opacity: 1 - cutaway * cutaway * (3 - 2 * cutaway)
            visible: opacity > 0
            onStatusChanged: if (status === RuntimeLoader.Error) console.warn(errorString)
        }
        RuntimeLoader {
            id: rearPlate
            objectName: "vehicleRearPlate"
            source: scene.showRearPlate && scene.loadStep >= 10 ? "models/porsche/rear-plate-911.glb" : ""
            scale: Qt.vector3d(100, 100, 100)
            onStatusChanged: if (status === RuntimeLoader.Error) console.warn(errorString)
        }
        Node {
            id: hinge
            objectName: "driverDoorHinge"
            position: Qt.vector3d(79.6, 62, 64.5)
            property real angle: scene.viewMode === "door" || (scene.viewMode === "reverse" && scene.doorOpen) ? -38 : 0
            eulerRotation.y: angle
            Behavior on angle { NumberAnimation { duration: 610; easing.type: Easing.InOutSine } }

            RuntimeLoader {
                id: door
                // Its glTF origin is the hinge, not the center of the vehicle.
                source: scene.loadStep >= 7 ? "models/porsche/driver-door.glb" : ""
                scale: Qt.vector3d(100, 100, 100)
                onStatusChanged: if (status === RuntimeLoader.Error) console.warn(errorString)
            }
        }

        component Wheel: Node {
            id: wheel
            // The GLBs already contain camber. Roll about the tilted spindle so
            // the wheel face stays in its original plane throughout a revolution.
            required property url model
            required property real camberDegrees
            readonly property real camberRadians: camberDegrees * Math.PI / 180
            readonly property real halfRoll: scene.wheelAngle * Math.PI / 360
            readonly property bool ready: geometry.status === RuntimeLoader.Success
            readonly property bool failed: geometry.status === RuntimeLoader.Error
            rotation: Qt.quaternion(Math.cos(halfRoll),
                                    Math.cos(camberRadians) * Math.sin(halfRoll),
                                    Math.sin(camberRadians) * Math.sin(halfRoll), 0)

            RuntimeLoader {
                id: geometry
                source: scene.loadStep >= (wheel.z > 0 ? 1 : 8) ? wheel.model : ""
                scale: Qt.vector3d(100, 100, 100)
                onStatusChanged: if (status === RuntimeLoader.Error) console.warn(errorString)
            }
        }
        Wheel {
            id: frontLeft
            camberDegrees: 1
            objectName: "frontLeftWheel"
            model: "models/porsche/wheel-front-left.glb"
            position: Qt.vector3d(78.886, 34.610, 119.640)
        }
        Wheel {
            id: frontRight
            camberDegrees: -1
            model: "models/porsche/wheel-front-right.glb"
            position: Qt.vector3d(-78.886, 34.610, 119.640)
        }
        Wheel {
            id: rearLeft
            camberDegrees: 2
            model: "models/porsche/wheel-rear-left.glb"
            position: Qt.vector3d(77.158, 36.420, -125.600)
        }
        Wheel {
            id: rearRight
            camberDegrees: -2
            model: "models/porsche/wheel-rear-right.glb"
            position: Qt.vector3d(-77.158, 36.420, -125.600)
        }

        component Lamp: RuntimeLoader {
            scale: Qt.vector3d(100, 100, 100)
            onStatusChanged: if (status === RuntimeLoader.Error) console.warn(errorString)
        }
        Lamp {
            source: "models/porsche/low-beams.glb"
            objectName: "vehicleLowBeams"
            visible: scene.signalAvailable && scene.lowBeam
        }
        Lamp {
            source: "models/porsche/high-beams.glb"
            objectName: "vehicleHighBeams"
            visible: scene.signalAvailable && scene.highBeam
        }
        Lamp {
            source: "models/porsche/turn-left.glb"
            objectName: "vehicleTurnLeft"
            visible: scene.leftLamp
        }
        Lamp {
            source: "models/porsche/turn-right.glb"
            objectName: "vehicleTurnRight"
            visible: scene.rightLamp
        }
        Lamp {
            source: "models/porsche/reverse-light.glb"
            objectName: "vehicleReverseLight"
            visible: scene.reverseAssist
        }
    }

    component ProjectorGlow: Canvas {
        required property int side
        readonly property bool strong: scene.highBeam
        readonly property bool lit: scene.signalAvailable && (scene.lowBeam || strong)
        readonly property real angle: scene.yaw * Math.PI / 180
        readonly property real front: Math.cos(angle)
        readonly property real facing: Math.max(0, Math.min(1,
            (front * 0.72 + side * Math.sin(angle) * 0.28 - 0.12) / 0.60))
        readonly property real spread: Math.min(28, viewport.height * (strong ? 0.070 : 0.048))
        readonly property vector3d projection: {
            const pose = scene.yaw + scene.pitch + vehicleCamera.z + scene.aimX + scene.aimY + scene.aimZ + scene.roll
            return lit && front > 0.14 && scene.cabinReveal < 0.2 && pose && viewport.width > 0 && viewport.height > 0
                ? viewport.mapFrom3DScene(Qt.vector3d(side * 69.9, 71.2, 173))
                : Qt.vector3d(0, 0, -1)
        }
        x: projection.x - spread
        y: projection.y - spread
        width: spread * 2
        height: width
        visible: scene.ready && projection.z > 0 && facing > 0
        opacity: facing
        onStrongChanged: requestPaint()
        onWidthChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            ctx.clearRect(0, 0, width, height)
            if (!isFinite(spread) || spread <= 0) return
            const halo = ctx.createRadialGradient(spread, spread, 0, spread, spread, spread)
            halo.addColorStop(0, "#ffffff")
            halo.addColorStop(strong ? 0.15 : 0.11, "#faffffff")
            halo.addColorStop(strong ? 0.33 : 0.24, "#aafffbf5")
            halo.addColorStop(0.57, strong ? "#42fff9ed" : "#23fff9ed")
            halo.addColorStop(1, "transparent")
            ctx.fillStyle = halo
            ctx.fillRect(0, 0, width, height)
        }
        Accessible.ignored: true
    }

    ProjectorGlow { side: 1 }
    ProjectorGlow { side: -1 }

    Rectangle {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 11
        opacity: scene.lowProfile ? 0 : scene.cabinReveal * 0.76
        visible: opacity > 0
        gradient: Gradient {
            GradientStop { position: 0; color: scene.night ? "#192b3e" : "#edf5fa" }
            GradientStop { position: 1; color: "transparent" }
        }
    }
    Rectangle {
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: 11
        opacity: scene.lowProfile ? 0 : scene.cabinReveal * 0.76
        visible: opacity > 0
        gradient: Gradient {
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 1; color: scene.night ? "#152538" : "#dae8f2" }
        }
    }

    component SeatMarker: Item {
        id: marker
        required property bool warning
        required property real seatX
        required property string caption
        property real pulse: 0
        readonly property vector3d projection: {
            // Re-evaluate after the orbit rig moves. Projection uses the active 3D camera.
            const pose = scene.yaw + scene.pitch + vehicleCamera.z + scene.aimX + scene.aimY + scene.aimZ + scene.roll
            return warning && scene.cabinReveal > 0.60 && pose && viewport.width > 0 && viewport.height > 0
                   ? viewport.mapFrom3DScene(Qt.vector3d(seatX, 55, -12)) : Qt.vector3d(0, 0, -1)
        }
        x: projection.x - width / 2
        y: projection.y - 11
        width: 66
        height: 44
        opacity: scene.ready && scene.cabin && warning && scene.cabinReveal > 0.78 && projection.z > 0 ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 190 } }
        onVisibleChanged: if (visible) markerArrival.restart()

        NumberAnimation {
            id: markerArrival
            target: marker
            property: "pulse"
            from: 0
            to: 1
            duration: 530
            easing.type: Easing.OutCubic
        }
        Rectangle {
            anchors.centerIn: aimPoint
            width: 22 + marker.pulse * 15
            height: width
            radius: width / 2
            color: "transparent"
            border.color: scene.warningInk
            opacity: (1 - marker.pulse) * 0.60
        }
        Rectangle {
            id: aimPoint
            anchors.horizontalCenter: parent.horizontalCenter
            width: 21
            height: 21
            radius: 11
            color: scene.lowProfile ? "#a82e3b" : Qt.alpha(scene.warningInk, 0.26)
            border.color: scene.lowProfile ? "#ffc6c3" : scene.warningInk
            HmiIcon {
                anchors.centerIn: parent
                width: 12
                height: 12
                kind: "seatbelt"
                tint: scene.lowProfile ? "#fff7f1" : scene.warningInk
            }
        }
        Rectangle {
            anchors.top: aimPoint.bottom
            visible: marker.warning && !(scene.driverBeltWarning && scene.passengerBeltWarning)
            anchors.horizontalCenter: parent.horizontalCenter
            width: 1
            height: 5
            color: scene.warningInk
            opacity: 0.65
        }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            visible: marker.warning && !(scene.driverBeltWarning && scene.passengerBeltWarning)
            width: nameLabel.implicitWidth + 11
            height: 18
            radius: 5
            color: scene.night ? "#182130" : "#f6f9fe"
            border.color: Qt.alpha(scene.warningInk, 0.54)
            Text {
                id: nameLabel
                anchors.centerIn: parent
                text: marker.caption
                color: scene.night ? "#ffd0d4" : scene.warningInk
                font.pixelSize: 11
                font.weight: Font.DemiBold
            }
        }
        Accessible.ignored: true
    }

    SeatMarker { warning: scene.driverBeltWarning; seatX: 34; caption: "Driver seat" }
    SeatMarker { warning: scene.passengerBeltWarning; seatX: -34; caption: "Passenger seat" }

    DragHandler {
        id: orbit
        target: null
        enabled: scene.canOrbit
        maximumPointCount: 1
        property real startYaw
        property real startPitch
        onActiveChanged: {
            if (active) {
                glide.stop()
                cameraMove.stop()
                startYaw = scene.yaw
                startPitch = scene.pitch
            } else if (scene.canOrbit && !zoom.active && Math.abs(centroid.velocity.x) > 65) {
                scene.releaseYaw = scene.yaw
                scene.releaseTravel = Math.max(-30, Math.min(30, -centroid.velocity.x * 0.058))
                glide.restart()
            }
        }
        onActiveTranslationChanged: if (active && scene.canOrbit && !zoom.active) {
            cameraMove.stop()
            const angle = startYaw - activeTranslation.x * 0.58
            scene.orbitYaw = ((angle % 360) + 540) % 360 - 180
            scene.orbitPitch = Math.max(12, Math.min(65, startPitch + activeTranslation.y * 0.27))
            scene.yaw = scene.orbitYaw
            scene.pitch = scene.orbitPitch
            scene.distance = scene.exteriorDistance()
        }
    }
    PinchHandler {
        id: zoom
        target: null
        enabled: scene.canOrbit
        minimumPointCount: 2
        maximumPointCount: 2
        rotationAxis.enabled: false
        xAxis.enabled: false
        yAxis.enabled: false
        property real startDistance
        onActiveChanged: if (active) {
            glide.stop()
            startDistance = scene.orbitDistance
        }
        onActiveScaleChanged: if (active && scene.canOrbit) scene.adjustZoom(startDistance / activeScale, true)
    }
    WheelHandler {
        target: null
        enabled: scene.canOrbit
        onWheel: event => scene.adjustZoom(scene.orbitDistance - event.angleDelta.y * 0.6, false)
    }
    TapHandler {
        enabled: scene.canOrbit
        onDoubleTapped: scene.adjustZoom(scene.orbitDistance > 495 ? 465 : 620, false)
    }
}
