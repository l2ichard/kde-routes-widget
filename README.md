# Commute Time

A KDE Plasma 6 widget that shows the current travel time between two
locations, using the Google Maps [Routes API](https://developers.google.com/maps/documentation/routes).

Polling only happens during a configurable daily time window and set of
weekdays (e.g. your morning commute), so it doesn't burn API quota outside
the hours you actually care about.

## Features

- Shows current traffic-aware travel duration in the panel (icon + duration).
- Click to expand for full details: duration, distance, status, a static map
  of the route path (color-coded by traffic for driving/motorcycle modes),
  and a manual refresh button.
- Configurable travel mode (driving, walking, bicycling, motorcycle/scooter,
  public transit).
- Configurable refresh interval.
- Configurable daily polling window and active weekdays — the widget goes
  idle outside this window and makes no API calls.
- API key and addresses are stored in a separate, human-editable config file
  outside Plasma's own applet config store.

## Requirements

- KDE Plasma 6 (developed/tested against Plasma 6.7.1).
- A Google Cloud project with the **Routes API** and **Maps Static API**
  enabled, and a **billing account** attached (required by Google even
  within the free tier).
- A Google Maps API key, ideally restricted (by API and by
  application/referrer) in the Google Cloud Console.

### Getting a Google Maps API key

1. Go to the [Google Cloud Console](https://console.cloud.google.com/).
2. Create (or select) a project, and enable billing for it.
3. Enable the **Routes API** and the **Maps Static API** for that project.
4. Create an API key under **APIs & Services → Credentials**.
5. Restrict the key to the Routes API and Maps Static API (recommended) to
   limit the blast radius if it ever leaks.

> **Cost note:** for driving/motorcycle modes this widget requests
> `TRAFFIC_AWARE_OPTIMAL` routing plus traffic-aware polylines
> (`TRAFFIC_ON_POLYLINE`), which are billed at the Routes Preferred rate.
> Opening the widget also loads a Static Maps image of the route with
> green/orange/red traffic segments (one request per expand when the URL
> changes). Combined with your configured refresh interval and polling
> window, this determines your monthly API cost. Check
> [current Maps Platform pricing](https://developers.google.com/maps/billing-and-pricing/pricing)
> before enabling billing.

## Installation

Clone this repository, then install the plasmoid package with
`kpackagetool6`:

```sh
git clone <this-repo-url>
cd kde-routes-widget
kpackagetool6 --type Plasma/Applet --install package
```

To reinstall after making local changes:

```sh
kpackagetool6 --type Plasma/Applet --upgrade package
```

To uninstall:

```sh
kpackagetool6 --type Plasma/Applet --remove com.github.l2ichard.commutetime
```

After installing, add the widget the usual way: right-click your desktop or
panel → **Add Widgets…** → search for **"Commute Time"**.

### Testing without adding it to a panel

You can preview the widget in a standalone window without touching your
panel layout:

```sh
plasmawindowed com.github.l2ichard.commutetime
```

## Configuration

Right-click the widget → **Configure Commute Time…**

- **From / To** — free-text addresses (e.g. `221B Baker Street, London`),
  resolved server-side by the Routes API.
- **Google Maps API key** — masked by default; click the eye icon to reveal.
- **Travel mode** — Driving, Walking, Bicycling, Motorcycle/scooter, or
  Public transit.
- **Refresh every (minutes)** — how often to poll while inside the active
  window.
- **Active time window** — the daily `HH:mm`–`HH:mm` range during which the
  widget polls at all (e.g. `07:00` to `09:00` for a morning commute).
- **Active days** — which weekdays the window applies to (defaults to
  Mon–Fri).

Outside the configured window/days, the widget shows an idle placeholder
(`—`) instead of a stale duration, and makes no API calls.

### Where settings are stored

- Your API key, origin, and destination are stored in a plain-text file at:

  ```
  ~/.config/kde-routes-widget/commutetime.conf
  ```

  This is intentionally kept separate from Plasma's own applet config store
  (`~/.config/plasma-org.kde.plasma.desktop-appletsrc`), and can be
  hand-edited if you prefer scripting the setup.

- All other preferences (travel mode, refresh interval, polling window,
  active days) are stored the standard Plasma way, inside
  `~/.config/plasma-org.kde.plasma.desktop-appletsrc`.

## Uninstalling

```sh
kpackagetool6 --type Plasma/Applet --remove com.github.l2ichard.commutetime
```

This does not delete `~/.config/kde-routes-widget/commutetime.conf`; remove
it manually if you want to fully clean up your API key from disk.

## License

MIT — see [LICENSE](LICENSE).
