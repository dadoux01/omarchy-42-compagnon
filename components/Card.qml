import QtQuick
import qs.Commons
import qs.Commons as Commons

// A quiet surface that groups related content. Follows the theme's corner
// radius (Hyprland's rounding), so it is square on square themes.
Rectangle {
  id: card
  default property alias content: inner.data
  property real padding: Style.spacing.xxl
  property alias spacing: inner.spacing
  property color tint: Commons.Color.foreground
  property real fillAlpha: 0.045
  property bool accentEdge: false
  property color edgeColor: Commons.Color.accent
  // A whole card can be a button.
  property bool clickable: false
  signal clicked()

  implicitHeight: inner.implicitHeight + padding * 2
  radius: Style.cornerRadius
  color: Qt.rgba(tint.r, tint.g, tint.b, fillAlpha)
  border.width: 1
  border.color: Qt.rgba(tint.r, tint.g, tint.b, 0.07)

  Rectangle {
    visible: card.accentEdge
    anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
    width: Style.space(2)
    color: card.edgeColor
  }

  MouseArea {
    anchors.fill: parent
    enabled: card.clickable
    visible: card.clickable
    cursorShape: Qt.PointingHandCursor
    onClicked: card.clicked()
  }

  Column {
    id: inner
    x: card.padding + (card.accentEdge ? Style.space(2) : 0)
    y: card.padding
    width: card.width - card.padding * 2 - (card.accentEdge ? Style.space(2) : 0)
    spacing: Style.spacing.md
  }
}
