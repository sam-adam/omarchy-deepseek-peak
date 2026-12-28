// Pure DeepSeek API peak/off-peak schedule helpers (Qt-free, locale-free,
// zero network). Tested directly under Node in tests/model-test.mjs.
//
// Official DeepSeek API schedule (UTC):
//   Peak hours: Mon-Fri, 01:00-04:00 UTC and 06:00-10:00 UTC
//               (excluding Chinese public holidays).
//   Off-peak:   50% discount all other hours, weekends in full, and
//               Chinese public holidays in full.
//
// Note: 01:00-10:00 UTC equals 09:00-18:00 CST (UTC+8), so the UTC date and
// Beijing calendar date are identical during every peak window.

var MS_PER_MINUTE = 60000
var MS_PER_HOUR = 3600000
var MS_PER_DAY = 86400000
var MINUTES_PER_DAY = 1440
var MAX_HOLIDAY_ENTRIES = 128
var MAX_SEARCH_DAYS = 400
var MAX_COLOR_LEN = 16

var PEAK_WINDOWS = [
  { id: "morning", startMin: 60, endMin: 240, startLabel: "01:00", endLabel: "04:00" },
  { id: "afternoon", startMin: 360, endMin: 600, startLabel: "06:00", endLabel: "10:00" }
]

function pad2(value) {
  var n = Math.floor(Math.abs(Number(value) || 0))
  return (n < 10 ? "0" : "") + n
}

function dateKeyUtc(date) {
  return date.getUTCFullYear() + "-" + pad2(date.getUTCMonth() + 1) + "-" + pad2(date.getUTCDate())
}

function timeTextUtc(date) {
  return pad2(date.getUTCHours()) + ":" + pad2(date.getUTCMinutes())
}

function timeTextLocal(date) {
  return pad2(date.getHours()) + ":" + pad2(date.getMinutes())
}

// Parse comma-separated YYYY-MM-DD holiday overrides into a bounded map.
// Invalid entries are ignored so untrusted settings can never bloat state.
function parseHolidaySet(raw) {
  var set = Object.create(null)
  if (raw === undefined || raw === null) return set

  var parts = []
  if (Array.isArray(raw)) {
    parts = raw
  } else {
    var text = String(raw)
    if (text.length > 4096) text = text.slice(0, 4096)
    parts = text.split(/[,\s;]+/)
  }

  var count = 0
  for (var i = 0; i < parts.length && count < MAX_HOLIDAY_ENTRIES; i++) {
    var token = String(parts[i] || "").replace(/^\s+|\s+$/g, "")
    if (!/^\d{4}-\d{2}-\d{2}$/.test(token)) continue
    var y = parseInt(token.slice(0, 4), 10)
    var m = parseInt(token.slice(5, 7), 10)
    var d = parseInt(token.slice(8, 10), 10)
    var check = new Date(Date.UTC(y, m - 1, d))
    if (check.getUTCFullYear() !== y || check.getUTCMonth() !== m - 1 || check.getUTCDate() !== d) continue
    if (!set[token]) {
      set[token] = true
      count += 1
    }
  }
  return set
}

// Validate a #RRGGBB or #RGB hex color string from widget settings.
function sanitizeHexColor(value, fallback) {
  var s = String(value === undefined || value === null ? "" : value)
    .replace(/^\s+|\s+$/g, "")
  if (s.length > MAX_COLOR_LEN) return fallback
  if (/^#[0-9A-Fa-f]{6}$/.test(s) || /^#[0-9A-Fa-f]{3}$/.test(s)) return s
  return fallback
}

// Neutralize markup-like characters before handing any string to a shared
// host sink (e.g. bar.showTooltip) whose Text format this plugin cannot set.
function neutralizeMarkup(value) {
  var s = String(value === undefined || value === null ? "" : value)
  return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
}

// Pick readable foreground text (#111111 or #ffffff) for a hex background.
function contrastTextColor(hexColor) {
  var s = sanitizeHexColor(hexColor, "#000000").slice(1)
  if (s.length === 3) {
    s = s.charAt(0) + s.charAt(0) + s.charAt(1) + s.charAt(1) + s.charAt(2) + s.charAt(2)
  }
  var r = parseInt(s.slice(0, 2), 16)
  var g = parseInt(s.slice(2, 4), 16)
  var b = parseInt(s.slice(4, 6), 16)
  // Perceived luminance (ITU-R BT.709 / sRGB approximation).
  var luminance = (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255
  return luminance > 0.62 ? "#111111" : "#ffffff"
}

function isPeakDay(date, holidaySet) {
  var day = date.getUTCDay()
  if (day === 0 || day === 6) return false
  if (holidaySet && holidaySet[dateKeyUtc(date)]) return false
  return true
}

function findNextPeakStartMs(year, month, day, holidaySet) {
  var firstWindow = PEAK_WINDOWS[0]
  for (var offset = 1; offset <= MAX_SEARCH_DAYS; offset++) {
    var candidate = new Date(Date.UTC(year, month, day + offset, 0, firstWindow.startMin, 0, 0))
    if (isPeakDay(candidate, holidaySet)) return candidate.getTime()
  }
  return null
}

function getStatus(nowMs, holidayRaw) {
  var ms = Number(nowMs)
  if (!isFinite(ms)) ms = Date.now()
  var now = new Date(ms)
  var holidaySet = (holidayRaw && typeof holidayRaw === "object" && !Array.isArray(holidayRaw))
    ? holidayRaw
    : parseHolidaySet(holidayRaw)

  var year = now.getUTCFullYear()
  var month = now.getUTCMonth()
  var day = now.getUTCDate()
  var utcDay = now.getUTCDay()
  var minuteOfDay = now.getUTCHours() * 60 + now.getUTCMinutes()
  var dayKey = dateKeyUtc(now)

  var isWeekend = (utcDay === 0 || utcDay === 6)
  var isHoliday = !isWeekend && !!holidaySet[dayKey]

  var isPeak = false
  var reason = "off_peak"
  var activeWindowIndex = -1
  var nextTransitionMs = null
  var nextIsPeak = true

  if (isWeekend) {
    reason = "weekend"
    nextTransitionMs = findNextPeakStartMs(year, month, day, holidaySet)
  } else if (isHoliday) {
    reason = "holiday"
    nextTransitionMs = findNextPeakStartMs(year, month, day, holidaySet)
  } else {
    var w0 = PEAK_WINDOWS[0]
    var w1 = PEAK_WINDOWS[1]
    if (minuteOfDay >= w0.startMin && minuteOfDay < w0.endMin) {
      isPeak = true
      reason = "peak_morning"
      activeWindowIndex = 0
      nextIsPeak = false
      nextTransitionMs = Date.UTC(year, month, day, 0, w0.endMin, 0, 0)
    } else if (minuteOfDay >= w1.startMin && minuteOfDay < w1.endMin) {
      isPeak = true
      reason = "peak_afternoon"
      activeWindowIndex = 1
      nextIsPeak = false
      nextTransitionMs = Date.UTC(year, month, day, 0, w1.endMin, 0, 0)
    } else if (minuteOfDay < w0.startMin) {
      reason = "off_peak"
      nextIsPeak = true
      nextTransitionMs = Date.UTC(year, month, day, 0, w0.startMin, 0, 0)
    } else if (minuteOfDay >= w0.endMin && minuteOfDay < w1.startMin) {
      reason = "gap"
      nextIsPeak = true
      nextTransitionMs = Date.UTC(year, month, day, 0, w1.startMin, 0, 0)
    } else {
      reason = "off_peak"
      nextIsPeak = true
      nextTransitionMs = findNextPeakStartMs(year, month, day, holidaySet)
    }
  }

  var msUntilNext = nextTransitionMs === null ? -1 : Math.max(0, nextTransitionMs - ms)

  return {
    isPeak: isPeak,
    reason: reason,
    activeWindowIndex: activeWindowIndex,
    utcDay: utcDay,
    utcMinuteOfDay: minuteOfDay,
    utcDateKey: dayKey,
    utcTimeText: timeTextUtc(now),
    localTimeText: timeTextLocal(now),
    nextTransitionMs: nextTransitionMs,
    msUntilNext: msUntilNext,
    nextIsPeak: nextIsPeak,
    fractionOfDay: Math.max(0, Math.min(1, (minuteOfDay + now.getUTCSeconds() / 60) / MINUTES_PER_DAY))
  }
}

// Convert a UTC window [startMin, endMin] on the date of refMs to local HH:MM-HH:MM.
function utcWindowToLocalRange(windowObj, refMs) {
  var ref = new Date(isFinite(Number(refMs)) ? Number(refMs) : Date.now())
  var startDate = new Date(Date.UTC(ref.getUTCFullYear(), ref.getUTCMonth(), ref.getUTCDate(), 0, windowObj.startMin, 0, 0))
  var endDate = new Date(Date.UTC(ref.getUTCFullYear(), ref.getUTCMonth(), ref.getUTCDate(), 0, windowObj.endMin, 0, 0))
  return timeTextLocal(startDate) + "–" + timeTextLocal(endDate)
}

function formatDuration(ms) {
  var n = Number(ms)
  if (!isFinite(n) || n < 0) return ""
  var totalMinutes = Math.ceil(n / MS_PER_MINUTE)
  if (totalMinutes < 1) return "<1m"
  var days = Math.floor(totalMinutes / MINUTES_PER_DAY)
  var remMinutes = totalMinutes % MINUTES_PER_DAY
  var hours = Math.floor(remMinutes / 60)
  var minutes = remMinutes % 60
  if (days > 0) return hours > 0 ? (days + "d " + hours + "h") : (days + "d")
  if (hours > 0) return minutes > 0 ? (hours + "h " + minutes + "m") : (hours + "h")
  return minutes + "m"
}

// Epoch-aligned delay so timers never stall or spin on DST fall-back.
function msUntilNextTick(nowMs, step) {
  var s = Math.max(1000, Math.floor(Number(step) || MS_PER_MINUTE))
  var ms = isFinite(Number(nowMs)) ? Number(nowMs) : Date.now()
  var rem = ((ms % s) + s) % s
  var delay = s - rem
  return delay > 0 ? delay : s
}

// Return true only when peak state actually flips after initial observation.
function shouldNotifyTransition(previousIsPeak, currentIsPeak, enabled) {
  if (enabled !== true) return false
  if (typeof previousIsPeak !== "boolean" || typeof currentIsPeak !== "boolean") return false
  return previousIsPeak !== currentIsPeak
}

// Build markup-neutralized arguments for desktop notifications.
function buildNotification(status, summaryText, bodyText) {
  return {
    summary: neutralizeMarkup(summaryText),
    body: neutralizeMarkup(bodyText),
    isPeak: !!(status && status.isPeak)
  }
}

function buildTooltip(status, refMs, holidayNote) {
  var header = status.isPeak
    ? "DeepSeek API · Peak (standard rate)"
    : "DeepSeek API · Off-Peak (50% off)"
  var lines = [header]
  if (status.msUntilNext >= 0) {
    lines.push((status.nextIsPeak ? "Peak starts in " : "Off-peak starts in ") + formatDuration(status.msUntilNext))
  }
  lines.push("UTC: " + status.utcTimeText + "  ·  Local: " + status.localTimeText)
  if (status.reason === "weekend") lines.push("Weekend — off-peak all day")
  else if (status.reason === "holiday") lines.push("Configured holiday — off-peak all day")
  else if (holidayNote) lines.push(holidayNote)
  lines.push(
    "Peak (Mon–Fri UTC): "
    + PEAK_WINDOWS[0].startLabel + "–" + PEAK_WINDOWS[0].endLabel + ", "
    + PEAK_WINDOWS[1].startLabel + "–" + PEAK_WINDOWS[1].endLabel
  )
  lines.push(
    "Local: "
    + utcWindowToLocalRange(PEAK_WINDOWS[0], refMs) + ", "
    + utcWindowToLocalRange(PEAK_WINDOWS[1], refMs)
  )
  return neutralizeMarkup(lines.join("\n"))
}
