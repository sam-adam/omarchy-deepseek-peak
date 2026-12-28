import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Bar button displaying whether the current UTC time is inside DeepSeek API
// peak pricing hours (red button) or discounted off-peak hours (green button).
//
// Left click opens the schedule & countdown popup; right click refreshes now.
BarWidget {
  id: root
  moduleName: "samsuh.deepseek-peak"

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  readonly property string displayMode: String(setting("displayMode", "Status"))
  readonly property string peakColorHex: Model.sanitizeHexColor(setting("peakColor", "#d93f3f"), "#d93f3f")
  readonly property string offPeakColorHex: Model.sanitizeHexColor(setting("offPeakColor", "#2da44e"), "#2da44e")
  readonly property string holidayDatesRaw: String(setting("holidayDates", "") || "")
  readonly property var holidaySet: Model.parseHolidaySet(holidayDatesRaw)
  readonly property bool notificationsEnabled: setting("notifications", true) !== false

  property real nowMs: clock.nowMs
  property var lastKnownIsPeak: null
  readonly property var status: Model.getStatus(nowMs, holidaySet)
  readonly property bool isPeak: status.isPeak === true

  readonly property color buttonColor: isPeak ? peakColorHex : offPeakColorHex
  readonly property color buttonTextColor: Model.contrastTextColor(isPeak ? peakColorHex : offPeakColorHex)

  readonly property string labelText: {
    if (displayMode === "Dot") return ""
    if (displayMode === "Brand") return strings.t("button.brand")
    if (vertical) return isPeak ? strings.t("button.peakShort") : strings.t("button.offShort")
    return isPeak ? strings.t("button.peak") : strings.t("button.off")
  }

  readonly property string tooltipText: Model.buildTooltip(
    status,
    nowMs,
    holidayDatesRaw.length > 0 ? "" : "Excludes Chinese public holidays unless configured"
  )

  function isPrimaryNotificationHost() {
    var items = root.bar && typeof root.bar.moduleWidgets === "function"
      ? root.bar.moduleWidgets(root.moduleName) : [root]
    return items.length === 0 || items[0] === root
  }

  function notificationPayload(currentStatus) {
    var dur = currentStatus.msUntilNext >= 0 ? Model.formatDuration(currentStatus.msUntilNext) : "—"
    if (currentStatus.isPeak) {
      return Model.buildNotification(
        currentStatus,
        strings.t("notify.summaryPeak"),
        strings.t("notify.bodyPeak").arg(dur).arg(currentStatus.utcTimeText).arg(currentStatus.localTimeText)
      )
    }
    var bodyKey = currentStatus.reason === "weekend"
      ? "notify.bodyWeekend"
      : (currentStatus.reason === "holiday" ? "notify.bodyHoliday" : "notify.bodyOff")
    var body = bodyKey === "notify.bodyOff"
      ? strings.t(bodyKey).arg(dur).arg(currentStatus.utcTimeText).arg(currentStatus.localTimeText)
      : strings.t(bodyKey).arg(dur)
    return Model.buildNotification(currentStatus, strings.t("notify.summaryOff"), body)
  }

  function sendNotification(summary, body) {
    if (notifyProc.running) return
    notifyProc.command = [
      "notify-send",
      "-a", "DeepSeek Peak",
      "-u", "normal",
      "-t", "6000",
      "-h", "string:x-canonical-private-synchronous:samsuh-deepseek-peak",
      "--",
      Model.neutralizeMarkup(summary),
      Model.neutralizeMarkup(body)
    ]
    notifyProc.running = true
  }

  function notifyCurrentStatus() {
    if (!isPrimaryNotificationHost()) return
    var payload = notificationPayload(root.status)
    sendNotification(payload.summary, payload.body)
  }

  function checkTransition() {
    var currentIsPeak = root.isPeak
    if (root.lastKnownIsPeak === null) {
      root.lastKnownIsPeak = currentIsPeak
      return
    }
    var shouldNotify = Model.shouldNotifyTransition(root.lastKnownIsPeak, currentIsPeak, root.notificationsEnabled)
    root.lastKnownIsPeak = currentIsPeak
    if (shouldNotify) notifyCurrentStatus()
  }

  function refresh() {
    clock.refresh()
    nowMs = clock.nowMs
    checkTransition()
  }

  Component.onCompleted: root.lastKnownIsPeak = root.isPeak

  // ---- Popup contract for Bar.findPanelWidget / shell.summon routing.
  readonly property bool opened: panelLoader.item ? panelLoader.item.opened === true : false
  readonly property bool popoutSwitchClosing: panelLoader.item ? panelLoader.item.popoutSwitchClosing === true : false

  function open() {
    refresh()
    if (panelLoader.item) panelLoader.item.open()
  }

  function close() {
    if (panelLoader.item) panelLoader.item.close()
  }

  function togglePanel() {
    if (!opened) refresh()
    if (panelLoader.item) panelLoader.item.toggle()
  }

  function closeForPopoutSwitch() {
    if (panelLoader.item) panelLoader.item.closeForPopoutSwitch()
  }

  readonly property real openPanelIndicatorWidth: pill.width
  readonly property real openPanelIndicatorHeight: pill.height

  function injectPanel() {
    var target = panelLoader.item
    if (!target) return
    if ("bar" in target) target.bar = root.bar
    if ("settings" in target) target.settings = root.settings
    if ("anchorItem" in target) target.anchorItem = button
    if ("hostWidget" in target) target.hostWidget = root
    if ("nowMs" in target) target.nowMs = root.nowMs
    if ("peakColor" in target) target.peakColor = root.peakColorHex
    if ("offPeakColor" in target) target.offPeakColor = root.offPeakColorHex
    if ("holidaySet" in target) target.holidaySet = root.holidaySet
    if ("status" in target) target.status = root.status
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onBarChanged: injectPanel()
  onSettingsChanged: injectPanel()
  onNowMsChanged: injectPanel()
  onPeakColorHexChanged: injectPanel()
  onOffPeakColorHexChanged: injectPanel()
  onHolidaySetChanged: injectPanel()
  onStatusChanged: injectPanel()

  WallClock {
    id: clock
    step: 60000
    onNowMsChanged: {
      root.nowMs = nowMs
      root.checkTransition()
    }
  }

  Process {
    id: notifyProc
    running: false
  }

  Loader {
    id: panelLoader
    active: true
    source: Qt.resolvedUrl("Panel.qml")
    visible: false
    onLoaded: {
      root.injectPanel()
      Qt.callLater(root.injectPanel)
    }
  }

  ShellIpc {
    target: "samsuh.deepseek-peak"

    function refresh(): void { root.broadcast("refresh") }
    function testNotification(): void { root.notifyCurrentStatus() }
    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.togglePanel() }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    labelVisible: false
    hasVisualContent: true
    tooltipText: root.tooltipText
    fixedWidth: root.vertical ? root.barSize : (pill.implicitWidth + Style.space(8))
    fixedHeight: root.vertical ? (pill.implicitHeight + Style.space(8)) : root.barSize

    onPressed: function(b) {
      if (b === Qt.RightButton) root.refresh()
      else root.togglePanel()
    }

    Rectangle {
      id: pill
      anchors.centerIn: parent
      scale: button.pressScale
      color: root.buttonColor
      radius: root.displayMode === "Dot" ? height / 2 : Math.min(height / 2, Math.max(Style.space(4), Style.cornerRadius))
      border.width: 1
      border.color: Qt.rgba(1, 1, 1, button.tooltipHovered ? 0.32 : 0.16)

      readonly property real padX: root.displayMode === "Dot" ? 0 : Style.space(6)
      readonly property real pillHeight: root.displayMode === "Dot"
        ? Style.space(12)
        : Math.max(Style.space(16), Math.min(root.barSize - Style.space(8), Style.space(18)))

      implicitWidth: root.displayMode === "Dot"
        ? Style.space(12)
        : (root.vertical
            ? Math.max(Style.space(18), root.barSize - Style.space(8))
            : Math.max(Style.space(32), pillLabel.implicitWidth + padX * 2))
      implicitHeight: root.displayMode === "Dot"
        ? Style.space(12)
        : (root.vertical ? Style.space(18) : pillHeight)

      width: implicitWidth
      height: implicitHeight

      Behavior on color {
        ColorAnimation {
          duration: Style.duration(200)
          easing.type: Easing.OutCubic
        }
      }

      Behavior on border.color {
        ColorAnimation {
          duration: Style.duration(140)
          easing.type: Easing.OutCubic
        }
      }

      PlainText {
        id: pillLabel
        visible: root.displayMode !== "Dot"
        anchors.centerIn: parent
        text: root.labelText
        color: root.buttonTextColor
        font.family: button.fontFamily
        font.pixelSize: Math.max(9, Math.round(Style.font.bodySmall * 0.85))
        font.bold: true
        renderType: Text.NativeRendering
      }
    }
  }
}
