import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kirigamiaddons.dateandtime as KirigamiDateTime

Kirigami.FormLayout {
    id: page

    // Credentials/route text are stored outside Plasma's own config store
    // in a separate Settings file (see RoutesSettings.qml), independent of
    // the plasmoid.configuration below.
    RoutesSettings {
        id: credentials
    }

    function parseTimeToDate(timeText, fallback) {
        var text = (typeof timeText === "string" && /^\d{1,2}:\d{2}$/.test(timeText))
            ? timeText
            : fallback;
        var parts = text.split(":");
        var d = new Date();
        d.setHours(parseInt(parts[0], 10), parseInt(parts[1], 10), 0, 0);
        return d;
    }

    function notifyCredentialsChanged() {
        credentialsSyncTimer.stop();
        credentials.sync();
        plasmoid.configuration.credentialsRevision = plasmoid.configuration.credentialsRevision + 1;
    }

    Timer {
        id: credentialsSyncTimer
        interval: 800
        repeat: false
        onTriggered: page.notifyCredentialsChanged()
    }

    Component.onDestruction: {
        if (credentialsSyncTimer.running) {
            page.notifyCredentialsChanged();
        }
    }

    Kirigami.Separator {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: i18n("Route")
    }

    QQC2.TextField {
        id: originField
        Kirigami.FormData.label: i18n("From:")
        placeholderText: i18n("e.g. 221B Baker Street, London")
        text: credentials.origin
        onTextChanged: {
            if (credentials.origin !== text) {
                credentials.origin = text;
                credentialsSyncTimer.restart();
            }
        }
        onEditingFinished: {
            if (credentialsSyncTimer.running) {
                page.notifyCredentialsChanged();
            }
        }
    }

    RowLayout {
        Kirigami.FormData.label: i18n("To:")

        QQC2.TextField {
            id: destinationField
            Layout.fillWidth: true
            placeholderText: i18n("e.g. 10 Downing Street, London")
            text: credentials.destination
            onTextChanged: {
                if (credentials.destination !== text) {
                    credentials.destination = text;
                    credentialsSyncTimer.restart();
                }
            }
            onEditingFinished: {
                if (credentialsSyncTimer.running) {
                    page.notifyCredentialsChanged();
                }
            }
        }

        QQC2.ToolButton {
            id: swapAddressesButton
            icon.name: "exchange-positions"
            enabled: credentials.origin.length > 0 || credentials.destination.length > 0
            QQC2.ToolTip.text: i18n("Swap From and To")
            QQC2.ToolTip.visible: hovered
            onClicked: {
                var oldOrigin = credentials.origin;
                credentials.origin = credentials.destination;
                credentials.destination = oldOrigin;
                originField.text = credentials.origin;
                destinationField.text = credentials.destination;
                page.notifyCredentialsChanged();
            }
        }
    }

    RowLayout {
        Kirigami.FormData.label: i18n("Google Maps API key:")

        QQC2.TextField {
            id: apiKeyField
            Layout.fillWidth: true
            echoMode: showApiKeyButton.checked ? TextInput.Normal : TextInput.Password
            text: credentials.apiKey
            onTextChanged: {
                if (credentials.apiKey !== text) {
                    credentials.apiKey = text;
                    credentialsSyncTimer.restart();
                }
            }
            onEditingFinished: {
                if (credentialsSyncTimer.running) {
                    page.notifyCredentialsChanged();
                }
            }
            placeholderText: i18n("Requires the Routes API to be enabled")
        }

        QQC2.ToolButton {
            id: showApiKeyButton
            checkable: true
            icon.name: checked ? "visibility" : "hint"
            QQC2.ToolTip.text: checked ? i18n("Hide API key") : i18n("Show API key")
            QQC2.ToolTip.visible: hovered
        }
    }

    QQC2.ComboBox {
        id: travelModeCombo
        Kirigami.FormData.label: i18n("Travel mode:")
        textRole: "text"
        model: [
            { value: "DRIVE", text: i18n("Driving") },
            { value: "WALK", text: i18n("Walking") },
            { value: "BICYCLE", text: i18n("Bicycling") },
            { value: "TWO_WHEELER", text: i18n("Motorcycle / scooter") },
            { value: "TRANSIT", text: i18n("Public transit") }
        ]
        Component.onCompleted: {
            for (var i = 0; i < model.length; i++) {
                if (model[i].value === plasmoid.configuration.travelMode) {
                    currentIndex = i;
                    break;
                }
            }
        }
        onActivated: {
            plasmoid.configuration.travelMode = model[currentIndex].value;
        }
    }

    RowLayout {
        Kirigami.FormData.label: i18n("Avoid:")
        visible: plasmoid.configuration.travelMode === "DRIVE"
            || plasmoid.configuration.travelMode === "TWO_WHEELER"

        QQC2.CheckBox {
            id: avoidTollsCheck
            text: i18n("Tolls")
            checked: plasmoid.configuration.avoidTolls
            onToggled: plasmoid.configuration.avoidTolls = checked
        }
        QQC2.CheckBox {
            id: avoidHighwaysCheck
            text: i18n("Highways")
            checked: plasmoid.configuration.avoidHighways
            onToggled: plasmoid.configuration.avoidHighways = checked
        }
        QQC2.CheckBox {
            id: avoidFerriesCheck
            text: i18n("Ferries")
            checked: plasmoid.configuration.avoidFerries
            onToggled: plasmoid.configuration.avoidFerries = checked
        }
    }

    Kirigami.Separator {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: i18n("Polling")
    }

    QQC2.SpinBox {
        id: refreshIntervalSpin
        Kirigami.FormData.label: i18n("Refresh every (minutes):")
        from: 1
        to: 180
        value: plasmoid.configuration.refreshIntervalMinutes
        onValueModified: plasmoid.configuration.refreshIntervalMinutes = value
    }

    RowLayout {
        Kirigami.FormData.label: plasmoid.configuration.returnWindowEnabled
            ? i18n("Outbound (From → To):")
            : i18n("Active time window:")

        QQC2.Button {
            id: windowStartButton
            text: plasmoid.configuration.windowStart || "07:00"
            onClicked: {
                windowStartPopup.value = page.parseTimeToDate(plasmoid.configuration.windowStart, "07:00");
                windowStartPopup.open();
            }
        }

        QQC2.Label {
            text: i18n("to")
        }

        QQC2.Button {
            id: windowEndButton
            text: plasmoid.configuration.windowEnd || "19:00"
            onClicked: {
                windowEndPopup.value = page.parseTimeToDate(plasmoid.configuration.windowEnd, "19:00");
                windowEndPopup.open();
            }
        }
    }

    RowLayout {
        Kirigami.FormData.label: i18n("Return (To → From):")

        QQC2.CheckBox {
            id: returnWindowCheck
            checked: !!plasmoid.configuration.returnWindowEnabled
            onToggled: {
                if (checked) {
                    if (!plasmoid.configuration.returnWindowStart) {
                        plasmoid.configuration.returnWindowStart = "16:30";
                    }
                    if (!plasmoid.configuration.returnWindowEnd) {
                        plasmoid.configuration.returnWindowEnd = "18:30";
                    }
                }
                plasmoid.configuration.returnWindowEnabled = checked;
            }
        }

        QQC2.Button {
            id: returnWindowStartButton
            text: plasmoid.configuration.returnWindowStart || "16:30"
            enabled: !!plasmoid.configuration.returnWindowEnabled
            onClicked: {
                returnWindowStartPopup.value = page.parseTimeToDate(plasmoid.configuration.returnWindowStart, "16:30");
                returnWindowStartPopup.open();
            }
        }

        QQC2.Label {
            text: i18n("to")
            enabled: !!plasmoid.configuration.returnWindowEnabled
        }

        QQC2.Button {
            id: returnWindowEndButton
            text: plasmoid.configuration.returnWindowEnd || "18:30"
            enabled: !!plasmoid.configuration.returnWindowEnabled
            onClicked: {
                returnWindowEndPopup.value = page.parseTimeToDate(plasmoid.configuration.returnWindowEnd, "18:30");
                returnWindowEndPopup.open();
            }
        }
    }

    KirigamiDateTime.TimePopup {
        id: windowStartPopup
        parent: page.Window.window?.contentItem ?? page
        onAccepted: {
            var h = String(value.getHours()).padStart(2, "0");
            var m = String(value.getMinutes()).padStart(2, "0");
            plasmoid.configuration.windowStart = h + ":" + m;
        }
    }

    KirigamiDateTime.TimePopup {
        id: windowEndPopup
        parent: page.Window.window?.contentItem ?? page
        onAccepted: {
            var h = String(value.getHours()).padStart(2, "0");
            var m = String(value.getMinutes()).padStart(2, "0");
            plasmoid.configuration.windowEnd = h + ":" + m;
        }
    }

    KirigamiDateTime.TimePopup {
        id: returnWindowStartPopup
        parent: page.Window.window?.contentItem ?? page
        onAccepted: {
            var h = String(value.getHours()).padStart(2, "0");
            var m = String(value.getMinutes()).padStart(2, "0");
            plasmoid.configuration.returnWindowStart = h + ":" + m;
        }
    }

    KirigamiDateTime.TimePopup {
        id: returnWindowEndPopup
        parent: page.Window.window?.contentItem ?? page
        onAccepted: {
            var h = String(value.getHours()).padStart(2, "0");
            var m = String(value.getMinutes()).padStart(2, "0");
            plasmoid.configuration.returnWindowEnd = h + ":" + m;
        }
    }

    RowLayout {
        Kirigami.FormData.label: i18n("Active days:")

        QQC2.CheckBox {
            id: mondayCheck
            text: i18n("Mon")
            checked: plasmoid.configuration.activeMonday
            onToggled: plasmoid.configuration.activeMonday = checked
        }
        QQC2.CheckBox {
            id: tuesdayCheck
            text: i18n("Tue")
            checked: plasmoid.configuration.activeTuesday
            onToggled: plasmoid.configuration.activeTuesday = checked
        }
        QQC2.CheckBox {
            id: wednesdayCheck
            text: i18n("Wed")
            checked: plasmoid.configuration.activeWednesday
            onToggled: plasmoid.configuration.activeWednesday = checked
        }
        QQC2.CheckBox {
            id: thursdayCheck
            text: i18n("Thu")
            checked: plasmoid.configuration.activeThursday
            onToggled: plasmoid.configuration.activeThursday = checked
        }
        QQC2.CheckBox {
            id: fridayCheck
            text: i18n("Fri")
            checked: plasmoid.configuration.activeFriday
            onToggled: plasmoid.configuration.activeFriday = checked
        }
        QQC2.CheckBox {
            id: saturdayCheck
            text: i18n("Sat")
            checked: plasmoid.configuration.activeSaturday
            onToggled: plasmoid.configuration.activeSaturday = checked
        }
        QQC2.CheckBox {
            id: sundayCheck
            text: i18n("Sun")
            checked: plasmoid.configuration.activeSunday
            onToggled: plasmoid.configuration.activeSunday = checked
        }
    }
}
