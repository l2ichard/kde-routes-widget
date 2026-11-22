.pragma library

// Determines whether "now" falls inside the user-configured polling
// window(s) (outbound From->To and optional return To->From daily HH:mm
// ranges plus a set of active weekdays).

/**
 * Returns the active commute direction for the given time:
 * - "outbound" when inside windowStart..windowEnd
 * - "return"   when returnWindowEnabled and inside returnWindowStart..returnWindowEnd
 * - ""         when outside active windows or on an inactive weekday
 *
 * @param {Object} cfg
 * @param {string} cfg.windowStart - "HH:mm"
 * @param {string} cfg.windowEnd - "HH:mm"
 * @param {boolean} [cfg.returnWindowEnabled]
 * @param {string} [cfg.returnWindowStart] - "HH:mm"
 * @param {string} [cfg.returnWindowEnd] - "HH:mm"
 * @param {boolean} cfg.activeMonday
 * @param {boolean} cfg.activeTuesday
 * @param {boolean} cfg.activeWednesday
 * @param {boolean} cfg.activeThursday
 * @param {boolean} cfg.activeFriday
 * @param {boolean} cfg.activeSaturday
 * @param {boolean} cfg.activeSunday
 * @param {Date} [now]
 * @returns {string}
 */
function activeDirection(cfg, now) {
    now = now || new Date();

    var dayFlags = [
        cfg.activeSunday,
        cfg.activeMonday,
        cfg.activeTuesday,
        cfg.activeWednesday,
        cfg.activeThursday,
        cfg.activeFriday,
        cfg.activeSaturday
    ];

    if (!dayFlags[now.getDay()]) {
        return "";
    }

    var nowMinutes = now.getHours() * 60 + now.getMinutes();

    if (matchesRange(cfg.windowStart, cfg.windowEnd, nowMinutes)) {
        return "outbound";
    }

    if (cfg.returnWindowEnabled
        && matchesRange(cfg.returnWindowStart, cfg.returnWindowEnd, nowMinutes)) {
        return "return";
    }

    return "";
}

function isWithinWindow(cfg, now) {
    return activeDirection(cfg, now) !== "";
}

function matchesRange(startText, endText, nowMinutes) {
    var startMinutes = parseHHMM(startText);
    var endMinutes = parseHHMM(endText);
    if (startMinutes === null || endMinutes === null) {
        return false;
    }

    if (startMinutes <= endMinutes) {
        // Normal same-day window, e.g. 07:00-19:00
        return nowMinutes >= startMinutes && nowMinutes < endMinutes;
    } else {
        // Window wraps past midnight, e.g. 22:00-06:00
        return nowMinutes >= startMinutes || nowMinutes < endMinutes;
    }
}

function parseHHMM(text) {
    if (!text || typeof text !== "string") {
        return null;
    }
    var match = text.match(/^(\d{1,2}):(\d{2})$/);
    if (!match) {
        return null;
    }
    var hours = parseInt(match[1], 10);
    var minutes = parseInt(match[2], 10);
    if (hours < 0 || hours > 23 || minutes < 0 || minutes > 59) {
        return null;
    }
    return hours * 60 + minutes;
}
