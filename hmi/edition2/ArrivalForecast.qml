import QtQuick
import QtQuick.Controls.Basic as Basic

// Exists only for a stationary, parked preview with a confirmed route.
Item {
    id: wx
    required property var service
    required property var navigation
    required property real keyPosition
    readonly property var forecast: service ? service.state : ({ "status": "idle" })
    readonly property string status: forecast.status || "idle"
    readonly property bool open: status !== "idle"
    readonly property bool dark: navigation.night
    readonly property color accent: dark ? "#87bdff" : "#215da4"
    readonly property color fill: dark ? "#314255" : "#dbe6f2"
    readonly property double minute: navigation.clockMinute
    readonly property double arrivalEpoch: (minute + Math.round(navigation.remainingSeconds / 60)) * 60
    readonly property bool stale: status === "ready" && (minute * 60 - forecast.fetched >= 900 || minute * 60 + 60 < forecast.fetched)
    readonly property var hours: {
        if (status !== "ready" || stale || !forecast.rows) return []
        const index = forecast.rows.findIndex(row => row.start <= arrivalEpoch && arrivalEpoch < row.start + 3600)
        return index < 0 ? [] : forecast.rows.slice(index, index + 5)
    }
    readonly property bool available: hours.length > 0 && (hours[0].percent != null || hours[0].temp != null)
    readonly property var upcoming: hours.slice(1)
    readonly property bool showRain: upcoming.some(row => row.percent > 0)
    readonly property bool canExpand: available && upcoming.length > 0 && height >= 303
    property bool expanded: false
    // The loader fills the viewport. Only its visible controls shield the map.
    function coversPoint(origin, pos) {
        return (card.visible && card.contains(card.mapFromItem(origin, pos.x, pos.y))) ||
               (toggle.visible && toggle.contains(toggle.mapFromItem(origin, pos.x, pos.y)))
    }
    function read() {
        info = false
        const target = navigation.destination
        if (service && visible && target.isValid && navigation.gear === "P" && navigation.speedKmh === 0) {
            expanded = true
            service.request(target.latitude, target.longitude)
        }
    }
    function close() {
        info = false
        expanded = false
        if (service) service.reset()
    }
    function hour(seconds) { return Qt.formatTime(new Date(seconds * 1000), "HH") }
    Connections {
        target: wx.navigation
        function onDestinationChanged() { wx.close() }
    }
    Component.onDestruction: if (service) service.reset()

    property bool info: false
    readonly property var first: available ? hours[0] : ({})
    readonly property string eta: Qt.formatTime(new Date(arrivalEpoch * 1000), "HH:mm")
    readonly property color ink: dark ? "#f6f8fb" : "#142231"
    readonly property color subtle: dark ? "#bac5d2" : "#485c70"
    readonly property color aqua: dark ? "#8ac8ff" : "#1266a5"
    function describe(row) {
        const code = row.code
        if (code == null) return row.percent == null ? "Forecast" : chance(row) + " rain"
        if (code === 0) return daytime(row) ? "Sunny" : "Clear"
        if (code === 1) return daytime(row) ? "Mostly sunny" : "Mostly clear"
        if (code === 2) return "Partly cloudy"
        if (code === 3) return "Overcast"
        if (code === 45 || code === 48) return "Fog"
        if (code >= 95) return "Thunderstorms"
        if (code >= 85 || (code >= 71 && code <= 77)) return "Snow"
        if (code >= 80) return "Showers"
        if (code >= 66) return "Freezing rain"
        if (code >= 61) return code === 61 ? "Light rain" : code === 65 ? "Heavy rain" : "Rain"
        return "Drizzle"
    }
    function temp(value) { return value == null ? "—" : value + "°" }
    function chance(row) { return row.percent == null ? "—" : row.percent + "%" }
    function daytime(row) {
        if (row.day != null) return !!row.day
        const h = new Date(row.start * 1000).getHours()
        return h >= 6 && h < 18
    }
    Basic.Button {
        id: toggle
        objectName: "arrivalWeatherKey"
        x: wx.keyPosition
        anchors.bottom: parent.bottom; anchors.bottomMargin: 12
        width: wx.width - wx.keyPosition >= 222 ? 132 : 56
        height: 57; padding: 0
        Accessible.name: wx.open ? "Close forecast" : "Check destination forecast"
        background: Rectangle {
            radius: 18
            color: toggle.down ? wx.fill : wx.navigation.panel
            border.color: toggle.visualFocus || wx.open ? wx.accent : wx.navigation.overlayBorder
        }
        contentItem: Item {
            Row {
                anchors.centerIn: parent; spacing: 8
                WeatherGlyph { width: 27; height: width; outline: true; accent: wx.accent; anchors.verticalCenter: parent.verticalCenter }
                Text {
                    visible: toggle.width > 80; anchors.verticalCenter: parent.verticalCenter
                    text: "Forecast"; font.pixelSize: 16; font.weight: Font.DemiBold; color: wx.navigation.ink
                }
            }
        }
        onClicked: wx.open ? wx.close() : wx.read()
    }

    Rectangle {
        id: card
        objectName: "forecastPanel"
        visible: wx.open
        x: 12; y: 12
        width: Math.min(318, wx.width - 100)
        readonly property bool details: wx.canExpand && wx.expanded
        readonly property bool credits: wx.available && wx.info
        readonly property int topH: details && !credits ? 88 : 60
        height: credits ? Math.min(166,wx.height-83) : topH + (details ? (wx.showRain ? 94 : 72) : 0)
        radius: 18
        gradient: Gradient {
            GradientStop { position: 0; color: wx.dark ? "#252f3b" : "#ffffff" }
            GradientStop { position: 1; color: wx.dark ? "#101821" : "#edf1f5" }
        }
        border.color: wx.dark ? "#475563" : "#bdc9d4"
        MouseArea { anchors.fill: parent }
        Basic.Button {
            id: label
            objectName: "forecastHeader"
            width: wx.available ? parent.width - (card.details || card.credits || !wx.canExpand ? 46 : 90) : parent.width; height: card.topH
            enabled: wx.status !== "loading" && (!wx.available || wx.info || wx.canExpand); padding: 0
            Accessible.name: !wx.available ? "Retry forecast" : wx.info ? "Back to forecast" : wx.expanded ? "Collapse hourly forecast" : "Show hourly forecast"
            onClicked: {
                if (wx.info) wx.info=false
                else if (wx.available) wx.expanded=!wx.expanded
                else wx.read()
            }
            background: Rectangle {color: label.down ? "#16ffffff" : "transparent";radius: 19}
            contentItem: Item {
                Item {
                    id: header
                    objectName: "arrivalWeatherSummary"
                    visible: wx.available
                    anchors.fill: parent
                    readonly property bool big: card.topH > 60
                    WeatherGlyph {
                        id: currentIcon
                        x: header.big ? 13 : 11
                        anchors.verticalCenter: parent.verticalCenter
                        width: header.big ? 46 : 32; height: width
                        hero: header.big; night: wx.dark
                        code: wx.first.code == null ? -1 : wx.first.code
                        daytime: wx.daytime(wx.first)
                    }
                    Text {
                        id: reading
                        anchors.left: currentIcon.right; anchors.leftMargin: header.big ? 9 : 7
                        anchors.verticalCenter: parent.verticalCenter
                        text: wx.temp(wx.first.temp); color: wx.ink
                        font.pixelSize: header.big ? 43 : 27
                        font.letterSpacing: header.big ? -1.6 : -0.8
                    }
                    Column {
                        anchors.left: reading.right; anchors.leftMargin: header.big ? 15 : 10
                        anchors.right: parent.right; anchors.rightMargin: 2
                        anchors.verticalCenter: parent.verticalCenter; spacing: 2
                        Text {
                            width: parent.width
                            text: "Arrival  ·  " + wx.eta
                            color: wx.subtle; font.pixelSize: header.big ? 14 : 13
                            minimumPixelSize: 11; fontSizeMode: Text.HorizontalFit
                        }
                        Text {
                            width: parent.width
                            text: wx.describe(wx.first); color: wx.ink
                            font.pixelSize: header.big ? 17 : 14; font.weight: Font.DemiBold
                            minimumPixelSize: 12; elide: Text.ElideRight; fontSizeMode: Text.HorizontalFit
                        }
                        Text {
                            visible: header.big && (wx.first.percent > 0 || wx.showRain) && wx.first.code != null
                            text: wx.first.percent == null ? "Rain chance N/A" : wx.chance(wx.first) + " rain chance"
                            color: wx.first.percent >= 50 ? wx.aqua : wx.subtle
                            font.pixelSize: 13
                        }
                    }
                }
                Column {
                    visible: !wx.available
                    x: 18; anchors.verticalCenter: parent.verticalCenter
                    Text {
                        color: wx.ink; font.pixelSize: 16; font.weight: Font.DemiBold
                        text: wx.status === "loading" ? "Checking forecast…" : wx.stale ? "Forecast expired"
                            : wx.status === "limited" ? "Please wait a minute" : "Forecast unavailable"
                    }
                    Text { text: wx.status === "loading" ? "At destination" : "Tap to retry"; color: wx.subtle; font.pixelSize: 13 }
                }
            }
        }
        Basic.Button {
            id: sourceKey
            objectName: "forecastInfo"
            width: 44; height: 44; x: parent.width - (card.details || card.credits || !wx.canExpand ? 46 : 90)
            y: card.topH > 60 ? 0 : 8; padding: 0
            visible: wx.available
            Accessible.name: wx.info ? "Close credits" : "Weather data by Open-Meteo · CC BY 4.0"
            background: Rectangle {radius: 22; color: sourceKey.down ? "#24ffffff" : "transparent"}
            contentItem: Item {
                Rectangle {
                    anchors.centerIn: parent; width: 18; height: 18; radius: 9; color: "transparent"
                    border.color: wx.subtle; border.width: 1.4
                    Text {anchors.centerIn: parent; text: wx.info?"×":"i"; font.pixelSize: 13; font.weight: Font.DemiBold; color: wx.subtle}
                }
            }
            onClicked: wx.info = !wx.info
        }
        Basic.Button {
            id: chevron
            objectName: "forecastChevron"
            visible: wx.canExpand && !card.credits
            x: card.width - 46; y: card.details ? 44 : 8
            width: 44; height: 44; padding: 0
            Accessible.name: card.details ? "Collapse hourly forecast" : "Show hourly forecast"
            background: Rectangle { radius: 22; color: chevron.down ? "#24ffffff" : "transparent" }
            contentItem: Item {
                Item {
                    anchors.centerIn: parent
                    width: 14; height: 9; rotation: card.details ? 180 : 0
                    Rectangle { x: 0; y: 3; width: 9; height: 2; color: wx.subtle; radius: 1; rotation: 42 }
                    Rectangle { x: 6; y: 3; width: 9; height: 2; color: wx.subtle; radius: 1; rotation: -42 }
                }
            }
            onClicked: wx.expanded = !wx.expanded
        }
        Item {
            id: strip
            visible: card.details && !card.credits
            x: 9; width: parent.width - 18; y: card.topH; height: card.height - y
            Rectangle {
                x: 7; width: parent.width - 14; height: 1
                color: wx.dark ? "#3b4856" : "#ccd6e0"
            }
            Row {
                anchors.fill: parent
                Repeater {
                    model: strip.visible ? wx.upcoming : []
                    delegate: Item {
                        required property var modelData
                        width: strip.width / Math.max(1, wx.upcoming.length); height: strip.height
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter; y: 10
                            text: wx.hour(modelData.start) + ":00"
                            color: wx.subtle; font.pixelSize: 14; font.weight: Font.Medium
                        }
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter; y: 32; spacing: 3
                            WeatherGlyph {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 23; height: width
                                code: modelData.code == null ? -1 : modelData.code
                                night: wx.dark; daytime: wx.daytime(modelData)
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: wx.temp(modelData.temp); color: wx.ink
                                font.pixelSize: 18; font.weight: Font.Medium
                            }
                        }
                        Text {
                            visible: modelData.percent > 0
                            anchors.horizontalCenter: parent.horizontalCenter; y: 60
                            text: wx.chance(modelData); color: modelData.percent >= 50 ? wx.aqua : wx.subtle
                            font.pixelSize: 13; font.weight: modelData.percent >= 50 ? Font.DemiBold : Font.Normal
                        }
                    }
                }
            }
        }
        Rectangle {
            objectName: "weatherAttribution"
            visible: card.credits
            x: 8; y: card.height < 111 ? 5 : 58; width: parent.width-(card.height < 111 ? 56 : 16); height: parent.height-y-6
            radius: 14; color: wx.dark ? "#151e28" : "#faffffff"
            Column {
                anchors.centerIn: parent; spacing: 1
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: card.height >= 136; text: "Hourly forecast · Updated " + (wx.available ? Qt.formatTime(new Date(wx.forecast.fetched*1000), "HH:mm") : "")
                    color: wx.ink; font.pixelSize: 14
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    Repeater {
                        model: [
                            {name: "Open-Meteo", url: "https://open-meteo.com/"},
                            {name: "CC BY 4.0", url: "https://creativecommons.org/licenses/by/4.0/"}
                        ]
                        delegate: Basic.Button {
                            required property var modelData
                            text: modelData.name; width: card.height < 111 ? 121 : 131; height: 43
                            background: Rectangle { radius: 12; color: parent.down ? wx.fill : "transparent" }
                            contentItem: Text {
                                text: parent.text; font.pixelSize: 16; font.weight: Font.DemiBold
                                color: wx.aqua; font.underline: true
                                horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                            }
                            onClicked: Qt.openUrlExternally(modelData.url)
                        }
                    }
                }
                Text {
                    visible: card.height >= 158; anchors.horizontalCenter: parent.horizontalCenter
                    text: "Local time · Rounded values"; color: wx.subtle; font.pixelSize: 13
                }
            }
        }
    }
}

