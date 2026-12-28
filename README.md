# DeepSeek Peak

An Omarchy shell bar widget that shows whether the current time falls inside **DeepSeek API peak pricing hours** (red `PEAK` button) or discounted **off-peak hours** (green `OFF-PEAK` button, 50% off).

![DeepSeek Peak preview](preview.png)

## Schedule (Official DeepSeek API Pricing)

- **Peak hours (Monday–Friday, UTC):**
  - `01:00 – 04:00 UTC`
  - `06:00 – 10:00 UTC`
- **Off-peak hours (50% discount):**
  - All other weekday hours (including the `04:00 – 06:00 UTC` midday gap)
  - Weekends (Saturday & Sunday UTC) in full
  - Chinese public holidays in full (configurable via `holidayDates`)

The popup panel converts both weekday peak windows to your local timezone automatically and displays a 24-hour UTC timeline with a live marker and countdown to the next transition.

## Features

- Red **`PEAK`** button during peak hours and green **`OFF-PEAK`** button during off-peak hours (supports horizontal and vertical bars)
- Hover tooltip with UTC/local time, next transition countdown, and both peak windows
- Left-click popup (`KeyboardPanel`) with status badge, countdown, 24-hour UTC timeline, and local-time window list (`Esc` to close, `r` to refresh)
- Right-click to refresh immediately
- Desktop push notifications (via `notify-send`) on `PEAK` ↔ `OFF-PEAK` transitions (enabled by default, no startup spam, deduplicated across multiple monitors)
- IPC target: `omarchy-shell samsuh.deepseek-peak <open|close|toggle|refresh|testNotification>`
- Zero network requests, zero shell command interpolation, no required external dependencies
- Omarchy 4.5+ compatible (`PluginBarApi`, `Text.PlainText`, `Style.duration()`, `Commons.Translations`)

## Requirements / Dependencies

- Omarchy `4.5+` (with `omarchy-shell`)
- Optional: `libnotify` (`notify-send`) for desktop transition notifications (no-op if not installed)
- Optional (development only): Node.js to run `tests/model-test.mjs`

## Installation

Install directly from GitHub:

```bash
omarchy plugin add https://github.com/sam-adam/omarchy-deepseek-peak --enable
```

Then optionally move it to your preferred bar section:

```bash
omarchy bar move samsuh.deepseek-peak --section centerEnd
```

## Configuration

Configure options in `~/.config/omarchy/shell.json` under the `samsuh.deepseek-peak` entry:

```json
{
  "id": "samsuh.deepseek-peak",
  "displayMode": "Status",
  "peakColor": "#d93f3f",
  "offPeakColor": "#2da44e",
  "holidayDates": "",
  "notifications": true
}
```

| Key | Type | Default | Description |
| --- | --- | --- | --- |
| `displayMode` | `Status` \| `Brand` \| `Dot` | `"Status"` | `Status` shows `PEAK`/`OFF-PEAK`, `Brand` shows `DS`, `Dot` shows a colored circle |
| `peakColor` | hex color | `"#d93f3f"` | Button color during peak hours |
| `offPeakColor` | hex color | `"#2da44e"` | Button color during off-peak hours |
| `holidayDates` | string | `""` | Comma-separated `YYYY-MM-DD` UTC dates treated as off-peak all day (e.g. Chinese public holidays) |
| `notifications` | boolean | `true` | Send a desktop notification (via `notify-send`) when switching between `PEAK` and `OFF-PEAK` |

## Validation & Tests

```bash
node tests/model-test.mjs
omarchy plugin validate .
```

## Removal

```bash
omarchy plugin remove samsuh.deepseek-peak
```

## Privacy & Security

This plugin runs strictly locally inside `omarchy-shell` using the system clock. It makes no network calls, reads or writes no user files, and invokes `notify-send` directly via an argv array (never through a shell) with markup-neutralized text only when transitions occur.

## License

[MIT](LICENSE)
