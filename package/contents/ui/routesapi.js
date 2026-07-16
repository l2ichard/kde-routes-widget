.pragma library

// Minimal client for the Google Maps Routes API (computeRoutes).
// https://developers.google.com/maps/documentation/routes/reference/rest/v2/TopLevel/computeRoutes

var ENDPOINT = "https://routes.googleapis.com/directions/v2:computeRoutes";

// Field mask: duration, distance, and encoded polyline for the static map.
var FIELD_MASK = "routes.duration,routes.distanceMeters,routes.polyline.encodedPolyline";

// Travel modes that support traffic-aware routing.
var TRAFFIC_AWARE_MODES = ["DRIVE", "TWO_WHEELER"];

var STATIC_MAP_ENDPOINT = "https://maps.googleapis.com/maps/api/staticmap";

/**
 * Computes the current route duration/distance between two addresses.
 *
 * @param {Object} opts
 * @param {string} opts.apiKey
 * @param {string} opts.origin - free-text address
 * @param {string} opts.destination - free-text address
 * @param {string} opts.travelMode - one of DRIVE, WALK, BICYCLE, TWO_WHEELER, TRANSIT
 * @param {function(Object)} onSuccess - called with { durationSeconds, distanceMeters, encodedPolyline }
 * @param {function(Object)} onError - called with { message, status, isNetworkError }
 */
function computeRoute(opts, onSuccess, onError) {
    var xhr = new XMLHttpRequest();
    xhr.open("POST", ENDPOINT + "?fields=" + encodeURIComponent(FIELD_MASK));
    xhr.setRequestHeader("Content-Type", "application/json");
    xhr.setRequestHeader("X-Goog-Api-Key", opts.apiKey);
    xhr.setRequestHeader("X-Goog-FieldMask", FIELD_MASK);

    xhr.onreadystatechange = function () {
        if (xhr.readyState !== XMLHttpRequest.DONE) {
            return;
        }

        if (xhr.status === 0) {
            onError({
                message: "Network error: unable to reach routes.googleapis.com",
                status: 0,
                isNetworkError: true
            });
            return;
        }

        var body;
        try {
            body = JSON.parse(xhr.responseText);
        } catch (e) {
            body = null;
        }

        if (xhr.status < 200 || xhr.status >= 300) {
            var message = "Request failed (HTTP " + xhr.status + ")";
            if (body && body.error && body.error.message) {
                message = body.error.message;
            }
            onError({
                message: message,
                status: xhr.status,
                isNetworkError: false
            });
            return;
        }

        if (!body || !body.routes || body.routes.length === 0) {
            onError({
                message: "No route found between the configured origin and destination",
                status: xhr.status,
                isNetworkError: false
            });
            return;
        }

        var route = body.routes[0];
        var durationSeconds = parseDuration(route.duration);

        if (durationSeconds === null) {
            onError({
                message: "Unexpected response format (missing duration)",
                status: xhr.status,
                isNetworkError: false
            });
            return;
        }

        var encodedPolyline = "";
        if (route.polyline && route.polyline.encodedPolyline) {
            encodedPolyline = route.polyline.encodedPolyline;
        }

        onSuccess({
            durationSeconds: durationSeconds,
            distanceMeters: route.distanceMeters || 0,
            encodedPolyline: encodedPolyline
        });
    };

    var requestBody = {
        origin: { address: opts.origin },
        destination: { address: opts.destination },
        travelMode: opts.travelMode
    };

    if (TRAFFIC_AWARE_MODES.indexOf(opts.travelMode) !== -1) {
        requestBody.routingPreference = "TRAFFIC_AWARE_OPTIMAL";
    }

    xhr.send(JSON.stringify(requestBody));
}

/**
 * Builds a Google Static Maps URL for the given route polyline and endpoints.
 *
 * @param {Object} opts
 * @param {string} opts.apiKey
 * @param {string} opts.origin - free-text address (marker A)
 * @param {string} opts.destination - free-text address (marker B)
 * @param {string} opts.encodedPolyline - encoded route path from Routes API
 * @param {number} [opts.width=360]
 * @param {number} [opts.height=200]
 * @returns {string} absolute Static Maps URL, or empty string if inputs are incomplete
 */
function staticMapUrl(opts) {
    if (!opts || !opts.apiKey || !opts.encodedPolyline) {
        return "";
    }

    var width = opts.width || 360;
    var height = opts.height || 200;
    // Static Maps max size is 640px on free tier without scale=2.
    width = Math.min(Math.max(1, Math.round(width)), 640);
    height = Math.min(Math.max(1, Math.round(height)), 640);

    var params = [
        "size=" + width + "x" + height,
        "maptype=roadmap",
        "scale=2",
        // Polyline must be URI-encoded; it can contain |, &, and other reserved chars.
        "path=color:0x4285F4ff|weight:5|enc:" + encodeURIComponent(opts.encodedPolyline)
    ];

    if (opts.origin) {
        params.push("markers=color:green|label:A|" + encodeURIComponent(opts.origin));
    }
    if (opts.destination) {
        params.push("markers=color:red|label:B|" + encodeURIComponent(opts.destination));
    }

    params.push("key=" + encodeURIComponent(opts.apiKey));

    return STATIC_MAP_ENDPOINT + "?" + params.join("&");
}

// Parses a protobuf Duration string like "1234s" into an integer number of seconds.
function parseDuration(durationString) {
    if (!durationString || typeof durationString !== "string") {
        return null;
    }
    var match = durationString.match(/^(\d+(?:\.\d+)?)s$/);
    if (!match) {
        return null;
    }
    return Math.round(parseFloat(match[1]));
}
