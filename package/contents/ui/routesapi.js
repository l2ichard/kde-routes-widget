.pragma library

// Minimal client for the Google Maps Routes API (computeRoutes).
// https://developers.google.com/maps/documentation/routes/reference/rest/v2/TopLevel/computeRoutes

var ENDPOINT = "https://routes.googleapis.com/directions/v2:computeRoutes";
var REQUEST_TIMEOUT_MS = 15000;

// Field mask: duration, static duration, distance, polyline, traffic intervals, fallback info, and geocoding status.
var FIELD_MASK = "routes.duration,routes.staticDuration,routes.distanceMeters,routes.polyline.encodedPolyline,routes.travelAdvisory.speedReadingIntervals,fallbackInfo,geocodingResults";

// Travel modes that support traffic-aware routing and traffic-on-polyline.
var TRAFFIC_AWARE_MODES = ["DRIVE", "TWO_WHEELER"];

var STATIC_MAP_ENDPOINT = "https://maps.googleapis.com/maps/api/staticmap";
var STATIC_MAP_URL_MAX_LENGTH = 16384;
var GOOGLE_MAPS_DIR_ENDPOINT = "https://www.google.com/maps/dir/";

var MAPS_URL_TRAVEL_MODES = {
    DRIVE: "driving",
    TWO_WHEELER: "driving",
    WALK: "walking",
    BICYCLE: "bicycling",
    TRANSIT: "transit"
};

// Google Maps-style traffic colors (ARGB hex for Static Maps path=color).
var TRAFFIC_COLORS = {
    NORMAL: "0x34A853ff",
    SLOW: "0xFBBC04ff",
    TRAFFIC_JAM: "0xEA4335ff"
};
var DEFAULT_PATH_COLOR = "0x4285F4ff";
var PATH_WEIGHT = 5;

/**
 * Computes the current route duration/distance between two addresses.
 *
 * @param {Object} opts
 * @param {string} opts.apiKey
 * @param {string} opts.origin - free-text address
 * @param {string} opts.destination - free-text address
 * @param {string} opts.travelMode - one of DRIVE, WALK, BICYCLE, TWO_WHEELER, TRANSIT
 * @param {boolean} [opts.avoidTolls]
 * @param {boolean} [opts.avoidHighways]
 * @param {boolean} [opts.avoidFerries]
 * @param {string} [opts.regionCode] - two-letter ccTLD region bias for address geocoding
 * @param {function(Object)} onSuccess - called with
 *   { durationSeconds, staticDurationSeconds, distanceMeters, encodedPolyline,
 *     speedReadingIntervals, trafficFallback, fallbackReason,
 *     partialGeocodeOrigin, partialGeocodeDestination }
 * @param {function(Object)} onError - called with { message, status, isNetworkError }
 */
function computeRoute(opts, onSuccess, onError) {
    var xhr = new XMLHttpRequest();
    var settled = false;
    var aborted = false;

    xhr.open("POST", ENDPOINT + "?fields=" + encodeURIComponent(FIELD_MASK));
    xhr.timeout = REQUEST_TIMEOUT_MS;
    xhr.setRequestHeader("Content-Type", "application/json");
    xhr.setRequestHeader("X-Goog-Api-Key", opts.apiKey);
    xhr.setRequestHeader("X-Goog-FieldMask", FIELD_MASK);

    xhr.ontimeout = function () {
        if (aborted || settled) {
            return;
        }
        settled = true;
        onError({
            message: "Request timed out while contacting routes.googleapis.com",
            status: 0,
            isNetworkError: true
        });
    };

    xhr.onreadystatechange = function () {
        if (xhr.readyState !== XMLHttpRequest.DONE || aborted || settled) {
            return;
        }
        settled = true;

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

        var route = opts.travelMode === "TRANSIT"
            ? (parseDuration(body.routes[0].duration) !== null ? body.routes[0] : null)
            : pickFastestRoute(body.routes);
        if (!route) {
            onError({
                message: "Unexpected response format (missing duration)",
                status: xhr.status,
                isNetworkError: false
            });
            return;
        }

        var durationSeconds = parseDuration(route.duration);
        var staticDurationSeconds = parseDuration(route.staticDuration);

        var encodedPolyline = "";
        if (route.polyline && route.polyline.encodedPolyline) {
            encodedPolyline = route.polyline.encodedPolyline;
        }

        var speedReadingIntervals = [];
        if (route.travelAdvisory && route.travelAdvisory.speedReadingIntervals) {
            speedReadingIntervals = normalizeSpeedIntervals(
                route.travelAdvisory.speedReadingIntervals
            );
        }

        var trafficFallback = !!(
            body.fallbackInfo
            && body.fallbackInfo.routingMode === "FALLBACK_TRAFFIC_UNAWARE"
        );
        var fallbackReason = (body.fallbackInfo && body.fallbackInfo.reason)
            ? body.fallbackInfo.reason
            : "";

        var partialGeocodeOrigin = !!(
            body.geocodingResults
            && body.geocodingResults.origin
            && body.geocodingResults.origin.partialMatch
        );
        var partialGeocodeDestination = !!(
            body.geocodingResults
            && body.geocodingResults.destination
            && body.geocodingResults.destination.partialMatch
        );

        onSuccess({
            durationSeconds: durationSeconds,
            staticDurationSeconds: staticDurationSeconds,
            distanceMeters: route.distanceMeters || 0,
            encodedPolyline: encodedPolyline,
            speedReadingIntervals: speedReadingIntervals,
            trafficFallback: trafficFallback,
            fallbackReason: fallbackReason,
            partialGeocodeOrigin: partialGeocodeOrigin,
            partialGeocodeDestination: partialGeocodeDestination
        });
    };

    var requestBody = {
        origin: { address: opts.origin },
        destination: { address: opts.destination },
        travelMode: opts.travelMode
    };

    if (opts.travelMode !== "TRANSIT") {
        requestBody.computeAlternativeRoutes = true;
    }

    if (opts.regionCode && /^[a-zA-Z]{2}$/.test(opts.regionCode)) {
        requestBody.regionCode = opts.regionCode.toLowerCase();
    }

    if (TRAFFIC_AWARE_MODES.indexOf(opts.travelMode) !== -1) {
        requestBody.routingPreference = "TRAFFIC_AWARE_OPTIMAL";
        requestBody.extraComputations = ["TRAFFIC_ON_POLYLINE"];
        if (opts.avoidTolls || opts.avoidHighways || opts.avoidFerries) {
            requestBody.routeModifiers = {
                avoidTolls: !!opts.avoidTolls,
                avoidHighways: !!opts.avoidHighways,
                avoidFerries: !!opts.avoidFerries
            };
        }
    }

    xhr.send(JSON.stringify(requestBody));

    return {
        abort: function () {
            if (settled) {
                return;
            }
            aborted = true;
            settled = true;
            xhr.abort();
        }
    };
}

/**
 * Builds a Google Maps web directions URL for opening the route in a browser.
 *
 * @param {Object} opts
 * @param {string} opts.origin
 * @param {string} opts.destination
 * @param {string} [opts.travelMode]
 * @returns {string}
 */
function googleMapsDirectionsUrl(opts) {
    if (!opts || !opts.origin || !opts.destination) {
        return "";
    }
    var params = [
        "api=1",
        "origin=" + encodeURIComponent(opts.origin),
        "destination=" + encodeURIComponent(opts.destination)
    ];
    var mode = MAPS_URL_TRAVEL_MODES[opts.travelMode];
    if (mode) {
        params.push("travelmode=" + mode);
    }
    return GOOGLE_MAPS_DIR_ENDPOINT + "?" + params.join("&");
}

/**
 * Builds a Google Static Maps URL for the given route polyline and endpoints.
 * When speedReadingIntervals are provided, the route is drawn as multiple
 * color-coded path segments (green/orange/red for traffic).
 *
 * @param {Object} opts
 * @param {string} opts.apiKey
 * @param {string} opts.origin - free-text address (marker A)
 * @param {string} opts.destination - free-text address (marker B)
 * @param {string} opts.encodedPolyline - encoded route path from Routes API
 * @param {Array} [opts.speedReadingIntervals] - traffic intervals from Routes API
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

    var pathParams = buildTrafficPathParams(
        opts.encodedPolyline,
        opts.speedReadingIntervals || []
    );

    var url = assembleStaticMapUrl(opts, width, height, pathParams);
    if (url.length <= STATIC_MAP_URL_MAX_LENGTH) {
        return url;
    }

    // Too many traffic segments for URL limit: fall back to a single blue path.
    return assembleStaticMapUrl(opts, width, height, [
        pathParam(DEFAULT_PATH_COLOR, opts.encodedPolyline)
    ]);
}

function assembleStaticMapUrl(opts, width, height, pathParams) {
    var params = [
        "size=" + width + "x" + height,
        "maptype=roadmap",
        "scale=2"
    ];

    for (var i = 0; i < pathParams.length; i++) {
        params.push(pathParams[i]);
    }

    if (opts.origin) {
        params.push("markers=color:green|label:A|" + encodeURIComponent(opts.origin));
    }
    if (opts.destination) {
        params.push("markers=color:red|label:B|" + encodeURIComponent(opts.destination));
    }

    params.push("key=" + encodeURIComponent(opts.apiKey));

    return STATIC_MAP_ENDPOINT + "?" + params.join("&");
}

function pathParam(color, encodedSegment) {
    return "path=color:" + color + "|weight:" + PATH_WEIGHT
        + "|enc:" + encodeURIComponent(encodedSegment);
}

/**
 * Builds Static Maps path parameters, one per traffic speed interval when available.
 */
function buildTrafficPathParams(encodedPolyline, intervals) {
    if (!intervals || intervals.length === 0) {
        return [pathParam(DEFAULT_PATH_COLOR, encodedPolyline)];
    }

    var points = decodePolyline(encodedPolyline);
    if (points.length < 2) {
        return [pathParam(DEFAULT_PATH_COLOR, encodedPolyline)];
    }

    var pathParams = [];
    for (var i = 0; i < intervals.length; i++) {
        var interval = intervals[i];
        var start = typeof interval.startPolylinePointIndex === "number"
            ? interval.startPolylinePointIndex
            : 0;
        var end = typeof interval.endPolylinePointIndex === "number"
            ? interval.endPolylinePointIndex
            : points.length - 1;

        // end index is exclusive in the API; include it as the segment end point.
        var segment = points.slice(start, Math.min(end + 1, points.length));
        if (segment.length < 2) {
            continue;
        }

        pathParams.push(pathParam(colorForSpeed(interval.speed), encodePolyline(segment)));
    }

    if (pathParams.length === 0) {
        return [pathParam(DEFAULT_PATH_COLOR, encodedPolyline)];
    }
    return pathParams;
}

function colorForSpeed(speed) {
    if (speed && TRAFFIC_COLORS[speed]) {
        return TRAFFIC_COLORS[speed];
    }
    return DEFAULT_PATH_COLOR;
}

function normalizeSpeedIntervals(raw) {
    var out = [];
    for (var i = 0; i < raw.length; i++) {
        var item = raw[i] || {};
        out.push({
            startPolylinePointIndex: typeof item.startPolylinePointIndex === "number"
                ? item.startPolylinePointIndex
                : 0,
            endPolylinePointIndex: typeof item.endPolylinePointIndex === "number"
                ? item.endPolylinePointIndex
                : 0,
            speed: item.speed || "NORMAL"
        });
    }
    return out;
}

// Encoded Polyline Algorithm Format:
// https://developers.google.com/maps/documentation/utilities/polylinealgorithm

function decodePolyline(encoded) {
    var points = [];
    var index = 0;
    var lat = 0;
    var lng = 0;
    var len = encoded.length;

    while (index < len) {
        var result = 1;
        var shift = 0;
        var b;
        do {
            b = encoded.charCodeAt(index++) - 63 - 1;
            result += b << shift;
            shift += 5;
        } while (b >= 0x1f);
        lat += (result & 1) !== 0 ? ~(result >> 1) : (result >> 1);

        result = 1;
        shift = 0;
        do {
            b = encoded.charCodeAt(index++) - 63 - 1;
            result += b << shift;
            shift += 5;
        } while (b >= 0x1f);
        lng += (result & 1) !== 0 ? ~(result >> 1) : (result >> 1);

        points.push({ lat: lat / 1e5, lng: lng / 1e5 });
    }

    return points;
}

function encodePolyline(points) {
    var result = "";
    var prevLat = 0;
    var prevLng = 0;

    for (var i = 0; i < points.length; i++) {
        var lat = Math.round(points[i].lat * 1e5);
        var lng = Math.round(points[i].lng * 1e5);
        result += encodeSigned(lat - prevLat);
        result += encodeSigned(lng - prevLng);
        prevLat = lat;
        prevLng = lng;
    }

    return result;
}

function encodeSigned(value) {
    var s = value << 1;
    if (value < 0) {
        s = ~s;
    }
    return encodeUnsigned(s);
}

function encodeUnsigned(value) {
    var out = "";
    while (value >= 0x20) {
        out += String.fromCharCode((0x20 | (value & 0x1f)) + 63);
        value >>= 5;
    }
    out += String.fromCharCode(value + 63);
    return out;
}

// Picks the route with the shortest duration; returns null if none have a duration.
function pickFastestRoute(routes) {
    var fastest = null;
    var fastestSeconds = null;
    for (var i = 0; i < routes.length; i++) {
        var seconds = parseDuration(routes[i].duration);
        if (seconds === null) {
            continue;
        }
        if (fastestSeconds === null || seconds < fastestSeconds) {
            fastest = routes[i];
            fastestSeconds = seconds;
        }
    }
    return fastest;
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
