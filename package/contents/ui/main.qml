import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2

import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import org.kde.coreaddons as KCoreAddons

import "routesapi.js" as RoutesApi
import "pollingwindow.js" as PollingWindow

PlasmoidItem {
    id: root

    // ---- Widget state -----------------------------------------------
    // "idle"    -> not configured yet, or outside polling window
    // "loading" -> a request is in flight
    // "ok"      -> we have a successful, current result
    // "error"   -> last request failed
    property string state: "idle"
    property int lastDurationSeconds: 0
    property int lastStaticDurationSeconds: 0
    property int lastDistanceMeters: 0
    property var lastUpdated: null
    property string lastErrorMessage: ""
    property bool lastTrafficFallback: false
    property string lastWarningMessage: ""
    property string lastEncodedPolyline: ""
    property var lastSpeedReadingIntervals: []
    property string mapImageUrl: ""
    property var activeRequest: null
    property int requestSeq: 0
    property bool manualRefreshOutsideWindow: false
    property string activeWindowDirection: ""
    property string manualDirectionOverride: ""

    readonly property bool isConfigured: credentials.apiKey.length > 0
        && credentials.origin.length > 0
        && credentials.destination.length > 0

    readonly property string effectiveDirection: {
        if (manualDirectionOverride.length > 0) {
            return manualDirectionOverride;
        }
        return activeWindowDirection.length > 0 ? activeWindowDirection : "outbound";
    }

    readonly property string effectiveOrigin: effectiveDirection === "return"
        ? credentials.destination
        : credentials.origin

    readonly property string effectiveDestination: effectiveDirection === "return"
        ? credentials.origin
        : credentials.destination

    readonly property string routeDirectionLabel: effectiveDirection === "return"
        ? i18n("Work → Home")
        : i18n("Home → Work")

    readonly property bool isTrafficAwareMode: plasmoid.configuration.travelMode === "DRIVE"
        || plasmoid.configuration.travelMode === "TWO_WHEELER"

    readonly property int trafficDelaySeconds: {
        if (!isTrafficAwareMode || lastTrafficFallback || lastUpdated === null || lastStaticDurationSeconds <= 0) {
            return 0;
        }
        return Math.max(0, lastDurationSeconds - lastStaticDurationSeconds);
    }

    readonly property int trafficDelayMinutes: Math.round(trafficDelaySeconds / 60)

    // "normal" | "moderate" | "heavy"
    readonly property string trafficSeverity: {
        if (trafficDelaySeconds <= 0 || lastStaticDurationSeconds <= 0) {
            return "normal";
        }
        var ratio = trafficDelaySeconds / lastStaticDurationSeconds;
        if (trafficDelaySeconds >= 600 || (trafficDelaySeconds >= 180 && ratio >= 0.35)) {
            return "heavy";
        }
        if (trafficDelaySeconds >= 300 || (trafficDelaySeconds >= 120 && ratio >= 0.15)) {
            return "moderate";
        }
        return "normal";
    }

    readonly property color trafficTextColor: {
        if (root.state !== "ok") {
            return Kirigami.Theme.textColor;
        }
        if (trafficSeverity === "heavy") {
            return Kirigami.Theme.negativeTextColor;
        }
        if (trafficSeverity === "moderate") {
            return Kirigami.Theme.neutralTextColor;
        }
        return Kirigami.Theme.textColor;
    }

    readonly property bool hasMapImage: mapImageUrl.length > 0

    readonly property string travelModeIcon: {
        switch (plasmoid.configuration.travelMode) {
            case "DRIVE":       return "car";
            case "WALK":        return "user";
            case "BICYCLE":     return "roll";
            case "TWO_WHEELER": return "speedometer";
            case "TRANSIT":     return "gps";
            default:            return "routeplanning";
        }
    }

    Plasmoid.icon: travelModeIcon
    Plasmoid.title: i18n("Commute Time")
    toolTipMainText: i18n("Commute Time")
    toolTipSubText: toolTipText()

    RoutesSettings {
        id: credentials
    }

    // ---- Fetch logic ---------------------------------------------------

    function clearRouteData() {
        root.lastDurationSeconds = 0;
        root.lastStaticDurationSeconds = 0;
        root.lastDistanceMeters = 0;
        root.lastUpdated = null;
        root.lastErrorMessage = "";
        root.lastTrafficFallback = false;
        root.lastWarningMessage = "";
        root.lastEncodedPolyline = "";
        root.lastSpeedReadingIntervals = [];
        root.mapImageUrl = "";
    }

    function localeRegionCode() {
        var name = Qt.locale().name || "";
        var match = name.match(/_([A-Za-z]{2})(?:$|@|\.)/);
        return match ? match[1].toLowerCase() : "";
    }

    function abortActiveRequest() {
        if (root.activeRequest) {
            root.activeRequest.abort();
            root.activeRequest = null;
        }
    }

    function fetchNow() {
        root.abortActiveRequest();

        if (!root.isConfigured) {
            root.state = "idle";
            return;
        }

        root.requestSeq += 1;
        var seq = root.requestSeq;
        root.state = "loading";

        root.activeRequest = RoutesApi.computeRoute({
            apiKey: credentials.apiKey,
            origin: root.effectiveOrigin,
            destination: root.effectiveDestination,
            travelMode: plasmoid.configuration.travelMode,
            avoidTolls: plasmoid.configuration.avoidTolls,
            avoidHighways: plasmoid.configuration.avoidHighways,
            avoidFerries: plasmoid.configuration.avoidFerries,
            regionCode: root.localeRegionCode()
        }, function (result) {
            if (seq !== root.requestSeq) {
                return;
            }
            root.activeRequest = null;
            root.lastDurationSeconds = result.durationSeconds;
            root.lastStaticDurationSeconds = result.staticDurationSeconds !== null ? result.staticDurationSeconds : 0;
            root.lastDistanceMeters = result.distanceMeters;
            root.lastEncodedPolyline = result.encodedPolyline || "";
            root.lastSpeedReadingIntervals = result.speedReadingIntervals || [];
            root.lastTrafficFallback = !!result.trafficFallback;

            var warnings = [];
            if (result.trafficFallback) {
                warnings.push(i18n("Live traffic unavailable; showing historical estimate."));
            }
            if (result.partialGeocodeOrigin && result.partialGeocodeDestination) {
                warnings.push(i18n("Origin and destination addresses were only partially matched."));
            } else if (result.partialGeocodeOrigin) {
                warnings.push(i18n("Origin address was only partially matched."));
            } else if (result.partialGeocodeDestination) {
                warnings.push(i18n("Destination address was only partially matched."));
            }
            root.lastWarningMessage = warnings.join(" ");

            root.lastUpdated = new Date();
            root.state = "ok";
            if (root.expanded) {
                root.updateMapImageUrl();
            }
        }, function (error) {
            if (seq !== root.requestSeq) {
                return;
            }
            root.activeRequest = null;
            root.lastErrorMessage = error.message;
            root.state = "error";
        });
    }

    function openRouteInBrowser() {
        var url = RoutesApi.googleMapsDirectionsUrl({
            origin: root.effectiveOrigin,
            destination: root.effectiveDestination,
            travelMode: plasmoid.configuration.travelMode
        });
        if (url.length > 0) {
            Qt.openUrlExternally(url);
        }
    }

    function updateMapImageUrl() {
        if (!root.isConfigured || root.lastEncodedPolyline.length === 0) {
            root.mapImageUrl = "";
            return;
        }
        root.mapImageUrl = RoutesApi.staticMapUrl({
            apiKey: credentials.apiKey,
            origin: root.effectiveOrigin,
            destination: root.effectiveDestination,
            encodedPolyline: root.lastEncodedPolyline,
            speedReadingIntervals: root.lastSpeedReadingIntervals,
            width: 360,
            height: 200
        });
    }

    onExpandedChanged: {
        if (root.expanded) {
            root.updateMapImageUrl();
        }
    }

    function refreshAndResetTimer(isManual) {
        refreshTimer.stop();
        var inWindow = root.currentlyInWindow();
        if (isManual && !inWindow) {
            root.manualRefreshOutsideWindow = true;
        } else if (inWindow) {
            root.manualRefreshOutsideWindow = false;
        }
        fetchNow();
        if (inWindow && root.isConfigured) {
            refreshTimer.start();
        }
    }

    function compactLabelText() {
        if (!root.isConfigured) {
            return i18n("Not configured");
        }
        if (root.state === "loading" && root.lastUpdated === null) {
            return i18n("Loading…");
        }
        if (root.state === "error" && root.lastUpdated === null) {
            return i18n("Error");
        }
        if (root.state === "idle") {
            return "—";
        }
        return formatDuration(root.lastDurationSeconds);
    }

    function formattedLastUpdated() {
        if (root.lastUpdated === null) {
            return "—";
        }
        return Qt.formatTime(root.lastUpdated, Qt.locale().timeFormat(Locale.ShortFormat));
    }

    function toolTipText() {
        var label = compactLabelText();
        var routePrefix = "";
        if (root.isConfigured && (plasmoid.configuration.returnWindowEnabled || root.effectiveDirection === "return")) {
            routePrefix = i18n("%1: ", root.routeDirectionLabel);
        }
        if (root.lastUpdated !== null && root.state !== "idle") {
            var delayText = root.trafficDelayMinutes >= 1
                ? i18n("+%1 min traffic", root.trafficDelayMinutes)
                : "";
            if (root.state === "error") {
                return routePrefix + i18n("%1 (last updated %2 — refresh failed)", label, formattedLastUpdated());
            }
            if (delayText.length > 0) {
                return routePrefix + i18n("%1 (%2, updated %3)", label, delayText, formattedLastUpdated());
            }
            return routePrefix + i18n("%1 (updated %2)", label, formattedLastUpdated());
        }
        return label;
    }

    function formatDuration(totalSeconds) {
        if (totalSeconds > 0 && totalSeconds < 60) {
            return i18n("< 1 min");
        }
        var totalMinutes = Math.round(totalSeconds / 60);
        var hours = Math.floor(totalMinutes / 60);
        var minutes = totalMinutes % 60;
        if (hours > 0) {
            return i18n("%1 h %2 min", hours, minutes);
        }
        return i18n("%1 min", minutes);
    }

    function formatDistance(meters) {
        return KCoreAddons.Format.formatDistance(meters, KCoreAddons.FormatTypes.LocaleDistanceUnits);
    }

    // ---- Polling window gating ------------------------------------------

    function currentWindowDirection() {
        return PollingWindow.activeDirection({
            windowStart: plasmoid.configuration.windowStart || "07:00",
            windowEnd: plasmoid.configuration.windowEnd || "19:00",
            returnWindowEnabled: !!plasmoid.configuration.returnWindowEnabled,
            returnWindowStart: plasmoid.configuration.returnWindowStart || "16:30",
            returnWindowEnd: plasmoid.configuration.returnWindowEnd || "18:30",
            activeMonday: plasmoid.configuration.activeMonday,
            activeTuesday: plasmoid.configuration.activeTuesday,
            activeWednesday: plasmoid.configuration.activeWednesday,
            activeThursday: plasmoid.configuration.activeThursday,
            activeFriday: plasmoid.configuration.activeFriday,
            activeSaturday: plasmoid.configuration.activeSaturday,
            activeSunday: plasmoid.configuration.activeSunday
        });
    }

    function currentlyInWindow() {
        return root.currentWindowDirection() !== "";
    }

    function checkWindowTransition() {
        var nowDirection = root.currentWindowDirection();
        var prevDirection = root.activeWindowDirection;

        if (nowDirection !== "" && prevDirection === "") {
            // Window just opened: fetch immediately and (re)start the interval timer.
            root.activeWindowDirection = nowDirection;
            root.manualDirectionOverride = "";
            root.manualRefreshOutsideWindow = false;
            if (root.isConfigured) {
                refreshTimer.stop();
                fetchNow();
                refreshTimer.start();
            }
        } else if (nowDirection !== "" && nowDirection !== prevDirection) {
            // Direction switched automatically (outbound <-> return).
            root.activeWindowDirection = nowDirection;
            root.manualDirectionOverride = "";
            root.manualRefreshOutsideWindow = false;
            root.abortActiveRequest();
            root.clearRouteData();
            if (root.isConfigured) {
                refreshTimer.stop();
                fetchNow();
                refreshTimer.start();
            }
        } else if (nowDirection === "" && prevDirection !== "") {
            // Window just closed: go idle, stop polling, clear stale data.
            root.activeWindowDirection = "";
            root.manualDirectionOverride = "";
            root.manualRefreshOutsideWindow = false;
            root.abortActiveRequest();
            refreshTimer.stop();
            root.clearRouteData();
            root.state = "idle";
        } else if (nowDirection === "" && !root.manualRefreshOutsideWindow) {
            root.state = "idle";
        }
    }

    function toggleDirection() {
        var nextDirection = root.effectiveDirection === "return" ? "outbound" : "return";
        root.manualDirectionOverride = (nextDirection === root.activeWindowDirection)
            ? ""
            : nextDirection;
        root.abortActiveRequest();
        root.clearRouteData();
        root.refreshAndResetTimer(true);
    }

    function handleRouteConfigChanged() {
        credentials.sync();
        root.abortActiveRequest();
        root.clearRouteData();
        root.manualRefreshOutsideWindow = false;
        root.manualDirectionOverride = "";
        root.activeWindowDirection = root.currentWindowDirection();
        if (!root.isConfigured) {
            refreshTimer.stop();
            root.state = "idle";
            return;
        }
        if (root.activeWindowDirection !== "") {
            root.refreshAndResetTimer(false);
        } else {
            refreshTimer.stop();
            root.state = "idle";
        }
    }

    Connections {
        target: plasmoid.configuration
        function onTravelModeChanged() { root.handleRouteConfigChanged(); }
        function onAvoidTollsChanged() { root.handleRouteConfigChanged(); }
        function onAvoidHighwaysChanged() { root.handleRouteConfigChanged(); }
        function onAvoidFerriesChanged() { root.handleRouteConfigChanged(); }
        function onCredentialsRevisionChanged() { root.handleRouteConfigChanged(); }
        function onRefreshIntervalMinutesChanged() {
            if (refreshTimer.running) {
                refreshTimer.restart();
            }
        }
        function onWindowStartChanged() { root.checkWindowTransition(); }
        function onWindowEndChanged() { root.checkWindowTransition(); }
        function onReturnWindowEnabledChanged() { root.checkWindowTransition(); }
        function onReturnWindowStartChanged() { root.checkWindowTransition(); }
        function onReturnWindowEndChanged() { root.checkWindowTransition(); }
        function onActiveMondayChanged() { root.checkWindowTransition(); }
        function onActiveTuesdayChanged() { root.checkWindowTransition(); }
        function onActiveWednesdayChanged() { root.checkWindowTransition(); }
        function onActiveThursdayChanged() { root.checkWindowTransition(); }
        function onActiveFridayChanged() { root.checkWindowTransition(); }
        function onActiveSaturdayChanged() { root.checkWindowTransition(); }
        function onActiveSundayChanged() { root.checkWindowTransition(); }
    }

    // Minute-granularity check for window open/close transitions.
    Timer {
        id: windowCheckTimer
        interval: 60000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.checkWindowTransition()
    }

    // Regular polling interval, only active while inside the window.
    Timer {
        id: refreshTimer
        interval: Math.max(1, plasmoid.configuration.refreshIntervalMinutes) * 60000
        running: false
        repeat: true
        onTriggered: root.fetchNow()
    }

    Component.onCompleted: {
        root.activeWindowDirection = root.currentWindowDirection();
        if (root.activeWindowDirection !== "" && root.isConfigured) {
            fetchNow();
            refreshTimer.start();
        }
    }

    Component.onDestruction: {
        root.abortActiveRequest();
    }

    // ---- Compact representation -----------------------------------------

    compactRepresentation: RowLayout {
        spacing: Kirigami.Units.smallSpacing

        Kirigami.Icon {
            source: root.Plasmoid.icon
            Layout.preferredWidth: Kirigami.Units.iconSizes.small
            Layout.preferredHeight: Kirigami.Units.iconSizes.small
        }

        Kirigami.Icon {
            source: "state-warning-symbolic"
            visible: root.state === "error"
            Layout.preferredWidth: Kirigami.Units.iconSizes.small
            Layout.preferredHeight: Kirigami.Units.iconSizes.small
        }

        PlasmaComponents3.Label {
            text: root.compactLabelText()
            color: root.trafficTextColor
            visible: root.Plasmoid.formFactor !== PlasmaCore.Types.Vertical
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.expanded = !root.expanded
        }
    }

    // ---- Full representation --------------------------------------------

    fullRepresentation: ColumnLayout {
        Layout.minimumWidth: Kirigami.Units.gridUnit * 18
        Layout.minimumHeight: implicitHeight
        spacing: Kirigami.Units.smallSpacing

        // Not configured yet.
        ColumnLayout {
            visible: !root.isConfigured
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.largeSpacing

            Kirigami.Icon {
                source: "configure"
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: Kirigami.Units.iconSizes.large
                Layout.preferredHeight: Kirigami.Units.iconSizes.large
            }

            PlasmaComponents3.Label {
                text: i18n("This widget is not configured yet.")
                Layout.alignment: Qt.AlignHCenter
                horizontalAlignment: Text.AlignHCenter
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
            }

            PlasmaComponents3.Button {
                text: i18n("Configure…")
                icon.name: "configure"
                Layout.alignment: Qt.AlignHCenter
                onClicked: plasmoid.internalAction("configure").trigger()
            }
        }

        // Configured: show details.
        ColumnLayout {
            visible: root.isConfigured
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            Kirigami.FormLayout {
                Layout.fillWidth: true
                Layout.margins: Kirigami.Units.largeSpacing

                PlasmaComponents3.Label {
                    Kirigami.FormData.label: i18n("Route:")
                    text: root.routeDirectionLabel
                }

                RowLayout {
                    Kirigami.FormData.label: i18n("Duration:")

                    PlasmaComponents3.Label {
                        text: (root.state === "idle" || root.lastUpdated === null)
                            ? "—"
                            : root.formatDuration(root.lastDurationSeconds)
                        font.bold: true
                    }

                    PlasmaComponents3.Label {
                        visible: root.state !== "idle" && root.trafficDelayMinutes >= 1
                        text: i18n("(+%1 min traffic)", root.trafficDelayMinutes)
                        color: root.trafficTextColor
                    }

                    PlasmaComponents3.BusyIndicator {
                        running: root.state === "loading"
                        visible: running
                        Layout.preferredWidth: Kirigami.Units.iconSizes.small
                        Layout.preferredHeight: Kirigami.Units.iconSizes.small
                    }
                }

                PlasmaComponents3.Label {
                    Kirigami.FormData.label: i18n("Distance:")
                    text: root.lastUpdated === null ? "—" : root.formatDistance(root.lastDistanceMeters)
                }

                PlasmaComponents3.Label {
                    Kirigami.FormData.label: i18n("Updated:")
                    text: root.formattedLastUpdated()
                }

                PlasmaComponents3.Label {
                    Kirigami.FormData.label: i18n("Status:")
                    text: {
                        if (root.state === "idle") return i18n("Outside polling window");
                        if (root.state === "error") return i18n("Error");
                        if (root.state === "loading" && root.lastUpdated === null) return i18n("Loading…");
                        if (root.lastTrafficFallback) return i18n("OK (no live traffic)");
                        return i18n("OK");
                    }
                    color: {
                        if (root.state === "error") return Kirigami.Theme.negativeTextColor;
                        if (root.state === "ok" && root.lastWarningMessage.length > 0) return Kirigami.Theme.neutralTextColor;
                        return Kirigami.Theme.textColor;
                    }
                }

                PlasmaComponents3.Label {
                    visible: root.state === "ok" && root.lastWarningMessage.length > 0
                    Kirigami.FormData.label: i18n("Note:")
                    text: root.lastWarningMessage
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                    color: Kirigami.Theme.neutralTextColor
                }

                PlasmaComponents3.Label {
                    visible: root.state === "error"
                    Kirigami.FormData.label: i18n("Error details:")
                    text: root.lastErrorMessage
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                    color: Kirigami.Theme.negativeTextColor
                }
            }

            Image {
                id: routeMapImage
                visible: root.hasMapImage
                source: root.mapImageUrl
                asynchronous: true
                cache: true
                fillMode: Image.PreserveAspectFit
                Layout.fillWidth: true
                Layout.preferredHeight: Math.round(width * 200 / 360)
                Layout.leftMargin: Kirigami.Units.largeSpacing
                Layout.rightMargin: Kirigami.Units.largeSpacing
                Layout.bottomMargin: Kirigami.Units.smallSpacing

                MouseArea {
                    id: mapClickArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.openRouteInBrowser()
                }

                QQC2.ToolTip.visible: mapClickArea.containsMouse
                QQC2.ToolTip.text: i18n("Open route in Google Maps")
            }

            PlasmaComponents3.BusyIndicator {
                visible: root.hasMapImage && routeMapImage.status === Image.Loading
                running: visible
                Layout.alignment: Qt.AlignHCenter
            }

            PlasmaComponents3.Label {
                visible: root.hasMapImage && routeMapImage.status === Image.Error
                text: i18n("Could not load route map. Enable the Maps Static API for your key.")
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignHCenter
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.largeSpacing
                Layout.rightMargin: Kirigami.Units.largeSpacing
                color: Kirigami.Theme.negativeTextColor
            }

            RowLayout {
                Layout.alignment: Qt.AlignRight
                Layout.margins: Kirigami.Units.smallSpacing

                PlasmaComponents3.ToolButton {
                    icon.name: "exchange-positions"
                    text: i18n("Reverse")
                    enabled: root.isConfigured && root.state !== "loading"
                    onClicked: root.toggleDirection()
                }

                PlasmaComponents3.ToolButton {
                    icon.name: "view-refresh"
                    text: i18n("Refresh")
                    enabled: root.isConfigured && root.state !== "loading"
                    onClicked: root.refreshAndResetTimer(true)
                }
            }
        }
    }
}
