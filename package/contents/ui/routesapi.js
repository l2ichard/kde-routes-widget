.pragma library

// Minimal client for the Google Maps Routes API (computeRoutes).
// https://developers.google.com/maps/documentation/routes/reference/rest/v2/TopLevel/computeRoutes

var ENDPOINT = "https://routes.googleapis.com/directions/v2:computeRoutes";

// Field mask kept minimal: only what we actually use (duration + distance).
var FIELD_MASK = "routes.duration,routes.distanceMeters";

// Travel modes that support traffic-aware routing.
var TRAFFIC_AWARE_MODES = ["DRIVE", "TWO_WHEELER"];

/**
 * Computes the current route duration/distance between two addresses.
 *
 * @param {Object} opts
 * @param {string} opts.apiKey
 * @param {string} opts.origin - free-text address
 * @param {string} opts.destination - free-text address
 * @param {string} opts.travelMode - one of DRIVE, WALK, BICYCLE, TWO_WHEELER, TRANSIT
 * @param {function(Object)} onSuccess - called with { durationSeconds, distanceMeters }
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

        onSuccess({
            durationSeconds: durationSeconds,
            distanceMeters: route.distanceMeters || 0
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
