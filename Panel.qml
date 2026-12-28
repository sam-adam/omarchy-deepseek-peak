import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Popup detail card for samsuh.deepseek-peak showing live DeepSeek API
// peak/off-peak status, next transition countdown, 24-hour UTC timeline, and
// local-time equivalents for both weekday peak windows.
Panel {
  id: root
  moduleName: "samsuh.deepseek-peak"
  ipcTarget: "samsuh.deepseek-peak"
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root

  property real nowMs: Date.now()
  property color peakColor: "#d93f3f"
  property color offPeakColor: "#2da44e"
  property var holidaySet: ({})
  property var status: Model.getStatus(nowMs, holidaySet)

  readonly property bool isPeak: status && status.isPeak === true
  readonly property color stateColor: isPeak ? peakColor : offPeakColor
  readonly property color fg: Commons.Color.popups.text
  readonly property color dimFg: Qt.rgba(fg.r, fg.g, fg.b, 0.65)
  readonly property bool isWorkdaySchedule: status && status.reason !== "weekend" && status.reason !== "holiday"

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  readonly property string countdownText: {
    if (!status || status.msUntilNext < 0) return ""
    var dur = Model.formatDuration(status.msUntilNext)
    return status.nextIsPeak
      ? strings.t("panel.nextPeak").arg(dur)
      : strings.t("panel.nextOff").arg(dur)
  }

  readonly property string reasonNote: {
    if (!status) return ""
    if (status.reason === "weekend") return strings.t("panel.reasonWeekend")
    if (status.reason === "holiday") return strings.t("panel.reasonHoliday")
    if (status.reason === "gap") return strings.t("panel.reasonGap")
    return ""
  }

  function refresh() {
    if (hostWidget && typeof hostWidget.refresh === "function") hostWidget.refresh()
    else nowMs = Date.now()
  }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    bar: root.bar
    owner: root.barIdentity
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: Style.space(348)
    contentHeight: contentColumn.implicitHeight + padding * 2 + Border.top(borderSpec) + Border.bottom(borderSpec)
    onOpenChanged: if (!open && root.opened) root.close()

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onCloseRequested: root.close()
      onTextKey: function(text) {
        if (text === "r" || text === "R") root.refresh()
      }

      Column {
        id: contentColumn
        width: parent.width
        spacing: Style.space(12)

        PanelHero {
          width: parent.width
          foreground: root.fg
          fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
          title: root.isPeak ? strings.t("panel.titlePeak") : strings.t("panel.titleOff")
          meta: root.countdownText
          detail: root.isPeak ? strings.t("panel.badgePeak") : strings.t("panel.badgeOff")

          iconComponent: Rectangle {
            implicitWidth: Style.space(28)
            implicitHeight: Style.space(28)
            width: implicitWidth
            height: implicitHeight
            radius: width / 2
            color: root.stateColor

            Rectangle {
              anchors.centerIn: parent
              width: Style.space(10)
              height: Style.space(10)
              radius: width / 2
              color: "#ffffff"
              opacity: 0.9
            }
          }
        }

        // Optional status subtitle for weekend, holiday, or midday gap.
        PlainText {
          visible: root.reasonNote !== ""
          width: parent.width
          text: root.reasonNote
          color: root.dimFg
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.bodySmall
          wrapMode: Text.WordWrap
        }

        PanelSeparator { foreground: root.fg }

        // 24-hour UTC timeline.
        Column {
          width: parent.width
          spacing: Style.space(6)

          Item {
            width: parent.width
            implicitHeight: Math.max(timelineLabel.implicitHeight, timelineNow.implicitHeight)
            height: implicitHeight

            PlainText {
              id: timelineLabel
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              text: strings.t("panel.sectionTimeline")
              color: root.dimFg
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.caption
              font.capitalization: Font.AllUppercase
            }

            PlainText {
              id: timelineNow
              anchors.left: timelineLabel.right
              anchors.leftMargin: Style.space(8)
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              horizontalAlignment: Text.AlignRight
              elide: Text.ElideLeft
              text: root.status
                ? (strings.t("panel.utcNow").arg(root.status.utcTimeText) + " · " + strings.t("panel.localNow").arg(root.status.localTimeText))
                : ""
              color: root.dimFg
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.caption
            }
          }

          Item {
            id: timeline
            width: parent.width
            height: Style.space(16)

            // Base off-peak strip (full 24h UTC).
            Rectangle {
              anchors.verticalCenter: parent.verticalCenter
              width: parent.width
              height: Style.space(8)
              radius: height / 2
              color: Qt.rgba(root.offPeakColor.r, root.offPeakColor.g, root.offPeakColor.b, 0.75)
            }

            // Peak window blocks (shown solid on Mon-Fri non-holidays, subtle muted on weekends/holidays).
            Repeater {
              model: Model.PEAK_WINDOWS

              Rectangle {
                required property var modelData
                anchors.verticalCenter: parent.verticalCenter
                x: (modelData.startMin / Model.MINUTES_PER_DAY) * parent.width
                width: Math.max(2, ((modelData.endMin - modelData.startMin) / Model.MINUTES_PER_DAY) * parent.width)
                height: Style.space(8)
                color: root.isWorkdaySchedule
                  ? root.peakColor
                  : Qt.rgba(root.peakColor.r, root.peakColor.g, root.peakColor.b, 0.22)
              }
            }

            // Current UTC time marker.
            Rectangle {
              anchors.verticalCenter: parent.verticalCenter
              x: Math.max(0, Math.min(parent.width - width, (root.status ? root.status.fractionOfDay : 0) * parent.width - width / 2))
              width: Math.max(2, Style.space(2))
              height: Style.space(16)
              radius: 1
              color: root.fg
            }
          }

          Row {
            width: parent.width

            PlainText { width: parent.width * 0.25; text: "00:00"; color: root.dimFg; font.family: root.bar ? root.bar.fontFamily : Style.font.family; font.pixelSize: Style.font.caption }
            PlainText { width: parent.width * 0.25; text: "06:00"; color: root.dimFg; font.family: root.bar ? root.bar.fontFamily : Style.font.family; font.pixelSize: Style.font.caption }
            PlainText { width: parent.width * 0.25; text: "12:00"; color: root.dimFg; font.family: root.bar ? root.bar.fontFamily : Style.font.family; font.pixelSize: Style.font.caption }
            PlainText { width: parent.width * 0.25; text: "18:00"; color: root.dimFg; font.family: root.bar ? root.bar.fontFamily : Style.font.family; font.pixelSize: Style.font.caption }
          }
        }

        PanelSeparator { foreground: root.fg }

        // Peak window breakdown with local-time conversion.
        Column {
          width: parent.width
          spacing: Style.space(6)

          PlainText {
            width: parent.width
            text: strings.t("panel.sectionWindows")
            color: root.dimFg
            font.family: root.bar ? root.bar.fontFamily : Style.font.family
            font.pixelSize: Style.font.caption
            font.capitalization: Font.AllUppercase
          }

          Repeater {
            model: Model.PEAK_WINDOWS

            Rectangle {
              required property var modelData
              required property int index
              readonly property bool windowActive: root.status && root.status.activeWindowIndex === index

              width: parent.width
              implicitHeight: rowContent.implicitHeight + Style.space(12)
              height: implicitHeight
              radius: Math.max(Style.space(4), Style.cornerRadius)
              color: windowActive
                ? Qt.rgba(root.peakColor.r, root.peakColor.g, root.peakColor.b, 0.16)
                : Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.04)
              border.width: windowActive ? 1 : 0
              border.color: Qt.rgba(root.peakColor.r, root.peakColor.g, root.peakColor.b, 0.5)

              Row {
                id: rowContent
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Style.space(10)
                anchors.rightMargin: Style.space(10)
                spacing: Style.space(8)

                Column {
                  width: parent.width - (activeBadge.visible ? activeBadge.width + Style.space(8) : 0)
                  spacing: Style.space(1)

                  PlainText {
                    text: index === 0 ? strings.t("panel.window1") : strings.t("panel.window2")
                    color: root.fg
                    font.family: root.bar ? root.bar.fontFamily : Style.font.family
                    font.pixelSize: Style.font.bodySmall
                    font.bold: windowActive
                  }

                  PlainText {
                    text: modelData.startLabel + "–" + modelData.endLabel + " UTC  ·  "
                      + strings.t("panel.localColumn").arg(Model.utcWindowToLocalRange(modelData, root.nowMs))
                    color: root.dimFg
                    font.family: root.bar ? root.bar.fontFamily : Style.font.family
                    font.pixelSize: Style.font.caption
                  }
                }

                Rectangle {
                  id: activeBadge
                  visible: windowActive
                  anchors.verticalCenter: parent.verticalCenter
                  width: activeBadgeText.implicitWidth + Style.space(10)
                  height: activeBadgeText.implicitHeight + Style.space(4)
                  radius: height / 2
                  color: root.peakColor

                  PlainText {
                    id: activeBadgeText
                    anchors.centerIn: parent
                    text: strings.t("panel.activeTag")
                    color: Model.contrastTextColor(root.peakColor.toString())
                    font.family: root.bar ? root.bar.fontFamily : Style.font.family
                    font.pixelSize: Math.max(8, Math.round(Style.font.caption * 0.85))
                    font.bold: true
                  }
                }
              }
            }
          }
        }

        PanelSeparator { foreground: root.fg }

        PlainText {
          width: parent.width
          text: strings.t("panel.footnote")
          color: root.dimFg
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
        }

        PlainText {
          width: parent.width
          horizontalAlignment: Text.AlignRight
          text: strings.t("panel.hintRefresh")
          color: Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.45)
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.caption
        }
      }
    }
  }
}
