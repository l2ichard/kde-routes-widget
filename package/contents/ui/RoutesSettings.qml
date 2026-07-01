import QtCore

// Holds the credential/location fields (API key, origin, destination) in a
// plain-text settings file that lives outside Plasma's own applet config
// store (~/.config/plasma-org.kde.plasma.desktop-appletsrc). This keeps the
// key out of Plasma's config blob and lets it be hand-edited if desired.
//
// File location: ~/.config/kde-routes-widget/commutetime.conf
Settings {
    location: StandardPaths.writableLocation(StandardPaths.ConfigLocation) + "/kde-routes-widget/commutetime.conf"
    category: "Credentials"

    property string apiKey: ""
    property string origin: ""
    property string destination: ""
}
