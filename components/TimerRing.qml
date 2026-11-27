import QtQuick
import qs.Commons
import qs.Commons as Commons

// Circular progress for the focus timer. `progress` runs 0..1.
Item {
  id: ring
  property real progress: 0
  property color color: Commons.Color.accent
  property color track: Qt.rgba(Commons.Color.foreground.r, Commons.Color.foreground.g, Commons.Color.foreground.b, 0.08)
  property real thickness: Style.space(6)

  onProgressChanged: canvas.requestPaint()
  onColorChanged: canvas.requestPaint()
  onTrackChanged: canvas.requestPaint()

  Canvas {
    id: canvas
    anchors.fill: parent
    antialiasing: true
    onWidthChanged: requestPaint()
    onPaint: {
      var ctx = getContext("2d")
      ctx.reset()
      var r = Math.min(width, height) / 2 - ring.thickness / 2 - 1
      var cx = width / 2, cy = height / 2
      ctx.lineWidth = ring.thickness
      ctx.lineCap = "round"
      ctx.strokeStyle = ring.track
      ctx.beginPath()
      ctx.arc(cx, cy, r, 0, Math.PI * 2)
      ctx.stroke()
      var p = Math.max(0, Math.min(1, ring.progress))
      if (p <= 0) return
      ctx.strokeStyle = ring.color
      ctx.beginPath()
      ctx.arc(cx, cy, r, -Math.PI / 2, -Math.PI / 2 + p * Math.PI * 2)
      ctx.stroke()
    }
  }
}
