import QtCore
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import QtWebSockets
import org.kde.kirigami as Kirigami
import org.kde.ksysguard.sensors as Sensors
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support
import org.kde.plasma.plasmoid

PlasmoidItem {
    id: root

    readonly property color ink: "#f2f3f5"
    readonly property color muted: "#80848e"
    // Same numerals and text face as the Nothing island, when it's installed.
    readonly property string fonts: StandardPaths.writableLocation(StandardPaths.GenericDataLocation)
                                    + "/plasma/plasmoids/org.omar.nothingisland/contents/fonts/"
    // The desktop behind this widget, used for the blurred card backgrounds.
    property Item desktop: null
    readonly property url wallpaperImage: desktop?.wallpaper?.configuration?.Image ?? ""
    readonly property bool blurred: wallpaperImage.toString() !== ""
    // Bumped to re-read card positions: a dragged desktop widget doesn't report its own moves.
    property int tick: 0
    property var weather: null
    readonly property string city: Plasmoid.configuration.city
    onCityChanged: fetchWeather()
    // Audio levels from cava, how many dots are lit in each column.
    property var levels: []
    readonly property int dotColumns: 49
    readonly property int dotRows: 10

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation

    FontLoader { id: dots; source: root.fonts + "ndot-47-inspired-by-nothing.otf" }
    FontLoader { id: sans; source: root.fonts + "SpaceGrotesk.ttf" }

    // Plasma attaches a widget to its desktop some time after creating it.
    Timer {
        interval: 500
        running: root.desktop === null
        repeat: true
        onTriggered: {
            for (let item = root.parent; item; item = item.parent) {
                if (item.wallpaper) {
                    root.desktop = item;
                    break;
                }
            }
        }
    }

    Timer {
        interval: 2000
        running: root.blurred
        repeat: true
        onTriggered: root.tick++
    }

    Timer {
        interval: 30 * 60 * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.fetchWeather()
    }

    function get(url, done) {
        const request = new XMLHttpRequest();
        request.open("GET", url);
        request.onreadystatechange = () => {
            if (request.readyState === XMLHttpRequest.DONE && request.status === 200) {
                try {
                    done(JSON.parse(request.responseText));
                } catch (e) {
                    console.warn("glance:", e);
                }
            }
        };
        request.send();
    }

    function fetchWeather() {
        if (city === "") {
            weather = null;
            return;
        }
        get(`https://geocoding-api.open-meteo.com/v1/search?count=1&name=${encodeURIComponent(root.city)}`, geo => {
            const place = geo.results?.[0];
            if (place) {
                get(`https://api.open-meteo.com/v1/forecast?latitude=${place.latitude}&longitude=${place.longitude}`
                    + "&current=temperature_2m,weather_code,is_day"
                    + "&daily=weather_code,temperature_2m_max,temperature_2m_min&timezone=auto&forecast_days=6",
                    w => root.weather = w);
            }
        });
    }

    // WMO weather codes, as Open-Meteo reports them.
    function isSnow(code) { return (code >= 71 && code <= 77) || code === 85 || code === 86; }
    function icon(code, day) {
        if (code >= 95) return "weather-storm";
        if (isSnow(code)) return "weather-snow";
        if (code >= 51) return "weather-showers";
        if (code >= 45) return "weather-fog";
        if (code === 3) return "weather-overcast";
        return (code === 0 ? "weather-clear" : "weather-few-clouds") + (day === 0 ? "-night" : "");
    }
    function describe(code) {
        return code >= 95 ? "Thunderstorm" : isSnow(code) ? "Snow" : code >= 80 ? "Showers"
             : code >= 61 ? "Rain" : code >= 51 ? "Drizzle" : code >= 45 ? "Fog"
             : code === 3 ? "Overcast" : code === 0 ? "Clear" : "Partly cloudy";
    }

    P5Support.DataSource {
        id: clock
        engine: "time"
        connectedSources: ["Local", Plasmoid.configuration.zone]
        interval: 60000
        intervalAlignment: P5Support.Types.AlignToMinute
    }
    readonly property date now: clock.data.Local?.DateTime ?? new Date()
    readonly property int zoneShift: (clock.data[Plasmoid.configuration.zone]?.Offset ?? 0) - (clock.data.Local?.Offset ?? 0)
    readonly property date zoneNow: new Date(now.getTime() + zoneShift * 1000)

    WebSocketServer {
        id: audio
        listen: true
        onClientConnected: socket => socket.onTextMessageReceived.connect(
            message => root.levels = message.split(";").slice(0, -1).map(Number))
    }
    P5Support.DataSource {
        engine: "executable"
        connectedSources: audio.url.toString() === "" ? []
            : [`python3 '${Qt.resolvedUrl("../code/cava.py").toString().slice(7)}' ${audio.url} ${root.dotColumns} ${root.dotRows}`]
    }

    P5Support.DataSource {
        id: power
        engine: "powermanagement"
        connectedSources: ["Battery", "AC Adapter"]
    }

    component Stat: Sensors.Sensor { updateRateLimit: 2000 }
    Stat { id: cpu; sensorId: "cpu/all/usage" }
    Stat { id: cpuTemp; sensorId: "cpu/all/averageTemperature" }
    Stat { id: gpu; sensorId: "gpu/gpu0/usage" }
    Stat { id: gpuTemp; sensorId: "gpu/gpu0/temperature" }
    Stat { id: ram; sensorId: "memory/physical/usedPercent" }
    Stat { id: ramUsed; sensorId: "memory/physical/used" }
    Stat { id: down; sensorId: "network/all/download" }
    Stat { id: up; sensorId: "network/all/upload" }

    component Label: Text {
        color: root.ink
        font.family: sans.name
        font.pixelSize: 14
    }
    component Caption: Label {
        color: root.muted
        font.pixelSize: 11
        font.letterSpacing: 1.5
        font.capitalization: Font.AllUppercase
    }
    component Digits: Label {
        font.family: dots.name
        font.pixelSize: 40
    }
    component Divider: Rectangle {
        implicitWidth: 1
        implicitHeight: 1
        color: "#1affffff"
    }
    component Meter: RowLayout {
        id: meter
        property string label
        property real value
        property string detail
        spacing: 12
        Caption { text: meter.label; Layout.preferredWidth: 36 }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 4
            radius: 2
            color: "#1affffff"
            Rectangle {
                width: parent.width * Math.min(1, Math.max(0, meter.value / 100))
                height: parent.height
                radius: 2
                color: root.ink
            }
        }
        Label { text: Math.round(meter.value) + "%"; Layout.preferredWidth: 40; horizontalAlignment: Text.AlignRight }
        Label { text: meter.detail; color: root.muted; Layout.preferredWidth: 72; horizontalAlignment: Text.AlignRight }
    }

    // A frosted card, drawn the same way as the Discord Voice widget's.
    component Card: Item {
        id: card
        default property alias content: body.data
        Layout.fillWidth: true

        Rectangle {
            id: shape
            anchors.fill: parent
            radius: Kirigami.Units.gridUnit
            visible: false
            layer.enabled: true
        }
        ShaderEffectSource {
            id: behind
            anchors.fill: parent
            visible: false
            hideSource: true
            sourceItem: wallpaperCopy
            sourceRect: {
                root.tick;
                const origin = root.desktop ? card.mapToItem(root.desktop, 0, 0) : Qt.point(0, 0);
                return Qt.rect(origin.x, origin.y, card.width, card.height);
            }
        }
        MultiEffect {
            anchors.fill: parent
            source: behind
            visible: root.blurred
            autoPaddingEnabled: false
            blurEnabled: true
            blur: 1
            blurMax: 48
            maskEnabled: true
            maskSource: shape
        }
        Rectangle {
            anchors.fill: parent
            radius: shape.radius
            color: root.blurred ? "#b80c0d10" : "#e60c0d10"
            border.color: "#1affffff"
            border.width: 1
        }
        Item {
            id: body
            anchors.fill: parent
            anchors.margins: 20
        }
    }

    fullRepresentation: Item {
        Layout.preferredWidth: 528
        Layout.preferredHeight: 720

        // Plasma's wallpaper item can't be captured, so blur a copy of its image.
        Image {
            id: wallpaperCopy
            visible: root.blurred
            width: root.desktop?.width ?? 0
            height: root.desktop?.height ?? 0
            source: root.wallpaperImage
            sourceSize: Qt.size(width / 2, height / 2)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 16

            Card {
                Layout.preferredHeight: 192

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0

                    RowLayout {
                        spacing: 14
                        Kirigami.Icon {
                            implicitWidth: 52
                            implicitHeight: 52
                            source: root.weather ? root.icon(root.weather.current.weather_code, root.weather.current.is_day) : "weather-none-available"
                            isMask: true
                            color: root.ink
                        }
                        Digits {
                            text: root.weather ? Math.round(root.weather.current.temperature_2m) + "°" : "--"
                            font.pixelSize: 52
                        }
                        Item { Layout.fillWidth: true }
                        ColumnLayout {
                            spacing: 2
                            Label {
                                Layout.alignment: Qt.AlignRight
                                text: Plasmoid.configuration.city
                                font.pixelSize: 16
                            }
                            Label {
                                Layout.alignment: Qt.AlignRight
                                color: root.muted
                                font.pixelSize: 12
                                text: root.weather ? `${root.describe(root.weather.current.weather_code)}  ·  `
                                      + `H ${Math.round(root.weather.daily.temperature_2m_max[0])}°  L ${Math.round(root.weather.daily.temperature_2m_min[0])}°`
                                      : root.city ? "Loading" : "Set a city in this widget's settings"
                            }
                        }
                    }

                    Item { Layout.fillHeight: true }
                    Divider { Layout.fillWidth: true }
                    Item { Layout.fillHeight: true }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Repeater {
                            model: root.weather ? 5 : 0
                            ColumnLayout {
                                required property int index
                                readonly property int day: index + 1
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                spacing: 6
                                Caption {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    text: Qt.formatDate(new Date(root.weather.daily.time[parent.day] + "T12:00"), "ddd")
                                }
                                Kirigami.Icon {
                                    Layout.alignment: Qt.AlignHCenter
                                    implicitWidth: 22
                                    implicitHeight: 22
                                    source: root.icon(root.weather.daily.weather_code[parent.day], 1)
                                    isMask: true
                                    color: root.ink
                                }
                                Label {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    font.pixelSize: 12
                                    textFormat: Text.StyledText
                                    text: `${Math.round(root.weather.daily.temperature_2m_max[parent.day])}°  `
                                          + `<font color="${root.muted}">${Math.round(root.weather.daily.temperature_2m_min[parent.day])}°</font>`
                                }
                            }
                        }
                    }
                }
            }

            Card {
                Layout.preferredHeight: 144

                RowLayout {
                    anchors.fill: parent
                    spacing: 20

                    Repeater {
                        model: [
                            { label: root.city || "Local", time: root.now, note: Qt.formatDate(root.now, "ddd d MMM") },
                            { label: Plasmoid.configuration.zoneLabel, time: root.zoneNow,
                              note: (root.zoneShift >= 0 ? "+" : "−") + Math.abs(root.zoneShift / 3600) + "h  ·  " + Qt.formatDate(root.zoneNow, "ddd d MMM") }
                        ]
                        ColumnLayout {
                            required property var modelData
                            required property int index
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            spacing: 4
                            Caption { text: modelData.label }
                            Item { Layout.fillHeight: true }
                            RowLayout {
                                spacing: 6
                                Digits { text: Qt.formatTime(modelData.time, "h:mm AP").split(" ")[0] }
                                Caption { text: Qt.formatTime(modelData.time, "AP"); Layout.alignment: Qt.AlignTop }
                            }
                            Label { text: modelData.note; color: root.muted; font.pixelSize: 12 }
                        }
                    }
                }
                Divider {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                }
            }

            Card {
                Layout.preferredHeight: 144

                // Nothing-style dot matrix; only repaints when cava sends a frame.
                Canvas {
                    anchors.fill: parent
                    readonly property var levels: root.levels
                    onLevelsChanged: requestPaint()
                    onPaint: {
                        const ctx = getContext("2d");
                        const step = 10, dot = 6;
                        const left = (width - (root.dotColumns * step - step + dot)) / 2;
                        const bottom = (height + root.dotRows * step - step + dot) / 2 - dot;
                        ctx.reset();
                        for (const lit of [false, true]) {
                            ctx.fillStyle = lit ? root.ink : "rgba(255, 255, 255, 0.12)";
                            for (let c = 0; c < root.dotColumns; c++) {
                                const level = levels[c] || 0;
                                for (let r = 0; r < root.dotRows; r++) {
                                    if ((r < level) === lit) {
                                        ctx.fillRect(left + c * step, bottom - r * step, dot, dot);
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Card {
                Layout.fillHeight: true

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0

                    RowLayout {
                        Caption { text: "System"; Layout.fillWidth: true }
                        Caption {
                            visible: power.data.Battery?.["Has Battery"] ?? false
                            text: (power.data["AC Adapter"]?.["Plugged in"] ? "AC  ·  " : "Battery  ·  ") + (power.data.Battery?.Percent ?? 0) + "%"
                        }
                    }
                    Item { Layout.fillHeight: true }
                    Meter { label: "CPU"; value: cpu.value || 0; detail: Math.round(cpuTemp.value || 0) + "°C" }
                    Item { Layout.fillHeight: true }
                    Meter { label: "GPU"; value: gpu.value || 0; detail: Math.round(gpuTemp.value || 0) + "°C" }
                    Item { Layout.fillHeight: true }
                    Meter { label: "RAM"; value: ram.value || 0; detail: ramUsed.formattedValue }
                    Item { Layout.fillHeight: true }
                    RowLayout {
                        spacing: 12
                        Caption { text: "Net"; Layout.preferredWidth: 36 }
                        Label { text: "↓ " + down.formattedValue; Layout.fillWidth: true }
                        Label { text: "↑ " + up.formattedValue; color: root.muted }
                    }
                }
            }
        }
    }
}
