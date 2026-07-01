.pragma library

// Determines whether "now" falls inside the user-configured polling
// window (a daily HH:mm-HH:mm range plus a set of active weekdays).

/**
 * @param {Object} cfg
 * @param {string} cfg.windowStart - "HH:mm"
 * @param {string} cfg.windowEnd - "HH:mm"
 * @param {boolean} cfg.activeMonday
 * @param {boolean} cfg.activeTuesday
 * @param {boolean} cfg.activeWednesday
 * @param {boolean} cfg.activeThursday
 * @param {boolean} cfg.activeFriday
 * @param {boolean} cfg.activeSaturday
 * @param {boolean} cfg.activeSunday
 * @param {Date} [now]
 * @returns {boolean}
 */
function isWithinWindow(cfg, now) {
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
        return false;
    }

    var startMinutes = parseHHMM(cfg.windowStart);
    var endMinutes = parseHHMM(cfg.windowEnd);
    if (startMinutes === null || endMinutes === null) {
        return false;
    }

    var nowMinutes = now.getHours() * 60 + now.getMinutes();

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
