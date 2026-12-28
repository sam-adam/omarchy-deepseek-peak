import assert from "node:assert/strict"
import fs from "node:fs"
import path from "node:path"
import vm from "node:vm"
import { fileURLToPath } from "node:url"

const __dirname = path.dirname(fileURLToPath(import.meta.url))
const modelPath = path.join(__dirname, "..", "Model.js")
const code = fs.readFileSync(modelPath, "utf8")
const Model = vm.createContext({ Date, Math, Number, String, Array, Object, RegExp, isFinite, parseInt })
vm.runInContext(code, Model, { filename: "Model.js" })

function utc(y, m, d, hh, mm = 0, ss = 0) {
  return Date.UTC(y, m - 1, d, hh, mm, ss)
}

// 2026-12-28 is a Monday.
{
  const s = Model.getStatus(utc(2026, 12, 28, 0, 59))
  assert.equal(s.isPeak, false)
  assert.equal(s.reason, "off_peak")
  assert.equal(s.nextIsPeak, true)
  assert.equal(s.msUntilNext, 60000)
}
{
  const s = Model.getStatus(utc(2026, 12, 28, 1, 0))
  assert.equal(s.isPeak, true)
  assert.equal(s.reason, "peak_morning")
  assert.equal(s.activeWindowIndex, 0)
  assert.equal(s.nextIsPeak, false)
  assert.equal(s.msUntilNext, 3 * 3600000)
}
{
  const s = Model.getStatus(utc(2026, 12, 28, 3, 59))
  assert.equal(s.isPeak, true)
  assert.equal(s.activeWindowIndex, 0)
  assert.equal(s.msUntilNext, 60000)
}
{
  const s = Model.getStatus(utc(2026, 12, 28, 4, 0))
  assert.equal(s.isPeak, false)
  assert.equal(s.reason, "gap")
  assert.equal(s.activeWindowIndex, -1)
  assert.equal(s.nextIsPeak, true)
  assert.equal(s.msUntilNext, 2 * 3600000)
}
{
  const s = Model.getStatus(utc(2026, 12, 28, 5, 59))
  assert.equal(s.isPeak, false)
  assert.equal(s.reason, "gap")
  assert.equal(s.msUntilNext, 60000)
}
{
  const s = Model.getStatus(utc(2026, 12, 28, 6, 0))
  assert.equal(s.isPeak, true)
  assert.equal(s.reason, "peak_afternoon")
  assert.equal(s.activeWindowIndex, 1)
  assert.equal(s.nextIsPeak, false)
  assert.equal(s.msUntilNext, 4 * 3600000)
}
{
  const s = Model.getStatus(utc(2026, 12, 28, 9, 59))
  assert.equal(s.isPeak, true)
  assert.equal(s.activeWindowIndex, 1)
  assert.equal(s.msUntilNext, 60000)
}
{
  const s = Model.getStatus(utc(2026, 12, 28, 10, 0))
  assert.equal(s.isPeak, false)
  assert.equal(s.reason, "off_peak")
  assert.equal(s.nextIsPeak, true)
  assert.equal(s.msUntilNext, 15 * 3600000)
}

// Friday after 10:00 UTC wraps to Monday 01:00 UTC.
{
  const fri = utc(2026, 12, 25, 10, 0) // Friday
  const s = Model.getStatus(fri)
  assert.equal(s.isPeak, false)
  assert.equal(s.nextTransitionMs, utc(2026, 12, 28, 1, 0))
  assert.equal(s.msUntilNext, (14 + 24 + 24 + 1) * 3600000)
}

// Weekends are off-peak all day, even inside weekday peak hours.
{
  const sat = Model.getStatus(utc(2026, 12, 26, 2, 0))
  assert.equal(sat.isPeak, false)
  assert.equal(sat.reason, "weekend")
  assert.equal(sat.nextTransitionMs, utc(2026, 12, 28, 1, 0))

  const sun = Model.getStatus(utc(2026, 12, 27, 8, 0))
  assert.equal(sun.isPeak, false)
  assert.equal(sun.reason, "weekend")
  assert.equal(sun.nextTransitionMs, utc(2026, 12, 28, 1, 0))
}

// Holiday override skips configured weekday cleanly.
{
  const s = Model.getStatus(utc(2026, 12, 28, 2, 0), "2026-12-28, invalid, 2026-02-30")
  assert.equal(s.isPeak, false)
  assert.equal(s.reason, "holiday")
  assert.equal(s.nextTransitionMs, utc(2026, 12, 29, 1, 0))
}

// Oversized holiday list is bounded.
{
  const many = Array.from({ length: 200 }, (_, i) => `2026-01-${String((i % 28) + 1).padStart(2, "0")}`).join(",")
  const set = Model.parseHolidaySet(many)
  assert.ok(Object.keys(set).length <= 128)
}

// Hex sanitization and contrast selection.
assert.equal(Model.sanitizeHexColor("#d93f3f", "#000000"), "#d93f3f")
assert.equal(Model.sanitizeHexColor("red", "#000000"), "#000000")
assert.equal(Model.sanitizeHexColor("<script>", "#000000"), "#000000")
assert.equal(Model.contrastTextColor("#d93f3f"), "#ffffff")
assert.equal(Model.contrastTextColor("#2da44e"), "#ffffff")
assert.equal(Model.contrastTextColor("#ffffff"), "#111111")

// Markup neutralization for shared tooltip sink.
{
  const s = Model.getStatus(utc(2026, 12, 28, 2, 0))
  const tip = Model.buildTooltip(s, utc(2026, 12, 28, 2, 0), '<img src="https://example.invalid/x"> & <b>test</b>')
  assert.ok(!tip.includes("<img"))
  assert.ok(!tip.includes("<b>"))
  assert.ok(tip.includes("&lt;img"))
  assert.ok(tip.includes("&amp;"))
}

// Duration formatting.
assert.equal(Model.formatDuration(0), "<1m")
assert.equal(Model.formatDuration(1000), "1m")
assert.equal(Model.formatDuration(45 * 60000), "45m")
assert.equal(Model.formatDuration(135 * 60000), "2h 15m")
assert.equal(Model.formatDuration(2 * 3600000), "2h")
assert.equal(Model.formatDuration((24 + 5) * 3600000), "1d 5h")

// Transition notification gating.
assert.equal(Model.shouldNotifyTransition(null, true, true), false)
assert.equal(Model.shouldNotifyTransition(null, false, true), false)
assert.equal(Model.shouldNotifyTransition(true, true, true), false)
assert.equal(Model.shouldNotifyTransition(false, false, true), false)
assert.equal(Model.shouldNotifyTransition(false, true, true), true)
assert.equal(Model.shouldNotifyTransition(true, false, true), true)
assert.equal(Model.shouldNotifyTransition(false, true, false), false)
assert.equal(Model.shouldNotifyTransition(true, false, false), false)

// Notification payload markup neutralization.
{
  const s = Model.getStatus(utc(2026, 12, 28, 6, 0))
  const n = Model.buildNotification(s, "Peak <script>", '<img src="x"> & ok')
  assert.equal(n.isPeak, true)
  assert.ok(!n.summary.includes("<script>"))
  assert.ok(n.summary.includes("&lt;script&gt;"))
  assert.ok(!n.body.includes("<img"))
  assert.ok(n.body.includes("&amp;"))
}

// msUntilNextTick stays within (0, step].
for (const ms of [0, 1, 59999, 60000, 1234567890]) {
  const d = Model.msUntilNextTick(ms, 60000)
  assert.ok(d > 0 && d <= 60000)
}

console.log("All Model.js tests passed!")
