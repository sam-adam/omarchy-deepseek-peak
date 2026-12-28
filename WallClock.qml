import QtQuick
import "Model.js" as Model

// Epoch-ms aligned timer (DST-safe). Mirrors omarchy.clock/WallClock.qml.
Timer {
  id: root

  property int step: 60000
  property real nowMs: Date.now()

  function arm() {
    interval = Model.msUntilNextTick(Date.now(), step)
    restart()
  }

  function refresh() {
    nowMs = Date.now()
    arm()
  }

  onStepChanged: arm()
  onTriggered: {
    nowMs = Date.now()
    arm()
  }
  Component.onCompleted: arm()
}
