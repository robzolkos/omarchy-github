import QtQuick
import QtQuick.Shapes
import qs.Commons

// Marks drawn over the bar's Octocat: a dot for things that are waiting, and a
// turning arc while a workflow runs. Neither changes the button's size.
Item {
  id: root

  property bool waiting: false
  property bool running: false
  property color dotColor: "white"
  property color arcColor: "white"

  // Even, so the arc's center lands on the same pixel edge as the icon's.
  readonly property real arcSize: 2 * Math.floor(Math.min(width, height, Style.space(21)) / 2)

  Shape {
    id: arc
    objectName: "githubRunningArc"
    anchors.centerIn: parent
    width: root.arcSize
    height: width
    visible: root.running
    preferredRendererType: Shape.CurveRenderer

    readonly property real stroke: Math.max(1.25, width / 14)

    // Ignores the shell's reduced motion: this is off until someone asks for it
    // by name, and a still arc would not say that anything is running.
    RotationAnimation on rotation {
      from: 0
      to: 360
      duration: 1600
      loops: Animation.Infinite
      running: root.running && root.visible
    }

    ShapePath {
      strokeColor: root.arcColor
      strokeWidth: arc.stroke
      fillColor: "transparent"
      capStyle: ShapePath.RoundCap

      PathAngleArc {
        centerX: arc.width / 2
        centerY: arc.height / 2
        radiusX: (arc.width - arc.stroke) / 2
        radiusY: radiusX
        startAngle: 0
        sweepAngle: 100
      }
    }
  }

  Rectangle {
    objectName: "githubWaitingDot"
    visible: root.waiting
    width: Math.max(5, Style.space(5))
    height: width
    radius: width / 2
    color: root.dotColor
    x: Math.round(root.width / 2 + Style.space(4))
    y: Math.round(root.height / 2 - Style.space(4) - height)
  }
}
