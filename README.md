# Commute Time

A KDE Plasma 6 widget that shows the current travel time between Home and Work
using the Google Maps [Routes API](https://developers.google.com/maps/documentation/routes).

Polling only happens during configurable daily time windows and weekdays (e.g.
your morning and evening commute), so it doesn't burn API quota outside the
hours you actually care about.

## Preview

| Panel widget | Expanded popup |
| :-: | :-: |
| ![Panel widget showing travel time](docs/images/panel.png) | ![Expanded widget popup with traffic delay and route map](docs/images/popup.png) |

<details>
<summary>Configuration dialog</summary>

![Configuration dialog](docs/images/settings.png)

</details>

## Features

- **Panel summary** — shows a travel-mode icon and current travel duration in
  the panel, with moderate and heavy live-traffic delays highlighted by color.
- **Expanded details popup** — click the widget to view:
  - Active direction (`Home → Work` or `Work → Home`), keeping raw street
    addresses off screen.
  - Current travel duration and live traffic delay (`+X min traffic`),
    locale-formatted distance, last updated time, and status/warnings (e.g.
    historical traffic fallback or partial address matches).
  - A static route map color-coded by live traffic (green / amber / red for
    driving and motorcycle modes). Click the map to open the route directly in
    Google Maps in your browser.
  - Quick **Reverse** and **Refresh** buttons.
- **Automatic return window** — optionally configure a second daily time window
  (`Work → Home`) so the widget automatically swaps direction between your
  morning and evening commutes.
- **Quota-friendly polling** — configure the refresh interval, active time
  window(s), and active weekdays. Outside those windows the widget clears stale
  data, displays `—`, and makes no API calls.
- **Travel modes & route modifiers** — supports Driving, Walking, Bicycling,
  Motorcycle/scooter, and Public transit, with optional **Avoid tolls /
  highways / ferries** toggles for driving and motorcycle modes. Automatically
  selects the fastest route for non-transit modes and Google's recommended
  route for public transit.
- **Separate credentials file** — your API key and addresses are stored in a
  plain-text file outside Plasma's applet config store, and changes take effect
  immediately.

## Requirements

- **KDE Plasma 6** (developed and tested on Plasma 6.8).
- **Kirigami Addons** (`kirigami-addons`, for the time picker in the
  configuration dialog).
- A Google Cloud project with the **Routes API** and **Maps Static API**
  enabled, and a **billing account** attached (required by Google even within
  the free tier).
- A Google Maps API key, ideally restricted by API in the Google Cloud Console.

### Getting a Google Maps API key

1. Go to the [Google Cloud Console](https://console.cloud.google.com/).
2. Create (or select) a project and enable billing for it.
3. Enable the **Routes API** and the **Maps Static API** for that project.
4. Create an API key under **APIs & Services → Credentials**.
5. Restrict the key to the **Routes API** and **Maps Static API** (recommended)
   to limit the blast radius if it ever leaks.

> **Cost note:** For driving and motorcycle modes this widget requests
> `TRAFFIC_AWARE_OPTIMAL` routing with `TRAFFIC_ON_POLYLINE`, which are billed
> at the Routes Preferred rate. Expanding the widget also loads a Static Maps
> image of the route with traffic-colored segments (one request per expand when
> the route changes). Combined with your refresh interval and polling windows,
> this determines your monthly API usage. Check
> [current Maps Platform pricing](https://developers.google.com/maps/billing-and-pricing/pricing)
> before enabling billing.

## Installation

Clone this repository, then install the plasmoid package with `kpackagetool6`:

```sh
git clone https://github.com/l2ichard/kde-routes-widget.git
cd kde-routes-widget
kpackagetool6 --type Plasma/Applet --install package
```

To upgrade after pulling or making local changes:

```sh
kpackagetool6 --type Plasma/Applet --upgrade package
```

After installing, add the widget the usual way: right-click your desktop or
panel → **Add Widgets…** → search for **"Commute Time"**.

### Testing without adding it to a panel

You can preview the widget in a standalone window without changing your panel
layout:

```sh
plasmawindowed com.github.l2ichard.commutetime
```

## Configuration

Right-click the widget → **Configure Commute Time…**

- **Home / Work** — free-text addresses (e.g. `221B Baker Street, London`),
  resolved server-side by the Routes API using your system locale for region
  biasing. Use the swap button next to **Work** to quickly exchange addresses.
- **Google Maps API key** — masked by default; click the eye icon to reveal.
- **Travel mode** — Driving, Walking, Bicycling, Motorcycle / scooter, or
  Public transit.
- **Avoid** *(Driving & Motorcycle / scooter)* — optionally avoid Tolls,
  Highways, or Ferries.
- **Refresh every (minutes)** — how often to poll while inside an active window
  (default: `10` minutes).
- **Active time window / Home → Work** — daily `HH:mm`–`HH:mm` range during
  which the widget polls (default: `07:00`–`19:00`). Supports overnight windows
  that wrap past midnight.
- **Work → Home** — optional return window (default: `16:30`–`18:30`) that
  automatically reverses the commute direction during those hours.
- **Active days** — which weekdays polling applies to (default: Mon–Fri).

Outside the configured window/days, the widget clears stale route data, shows
`—`, and makes no background API calls. Clicking **Refresh** manually outside a
window fetches once without starting background polling.

### Where settings are stored

- Your API key, Home address, and Work address are stored in a plain-text INI
  file at:

  ```
  ~/.config/kde-routes-widget/commutetime.conf
  ```

  This is intentionally kept separate from Plasma's own applet config store
  (`~/.config/plasma-org.kde.plasma.desktop-appletsrc`) so it can be managed or
  hand-edited independently.

- All other preferences (travel mode, route modifiers, refresh interval,
  polling windows, active days) are stored in Plasma's standard applet config
  (`~/.config/plasma-org.kde.plasma.desktop-appletsrc`).

## Uninstalling

```sh
kpackagetool6 --type Plasma/Applet --remove com.github.l2ichard.commutetime
```

This does not delete `~/.config/kde-routes-widget/commutetime.conf`; remove it
manually if you want to remove your API key and addresses from disk.

## License

MIT — see [LICENSE](LICENSE).
