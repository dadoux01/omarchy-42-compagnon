import QtQuick
import qs.Commons
import qs.Commons as Commons

// A number that matters, with what it is underneath.
Card {
  id: tile
  property string value: ""
  property string caption: ""
  property string glyph: ""
  property color valueColor: Commons.Color.foreground
  padding: Style.spacing.xl
  spacing: Style.spacing.xxs

  Row {
    spacing: Style.spacing.sm
    PlainLabel {
      visible: tile.glyph !== ""
      anchors.verticalCenter: parent.verticalCenter
      text: tile.glyph
      color: Commons.Color.muted
      font.pixelSize: Style.font.body
      wrapMode: Text.NoWrap
    }
    PlainLabel {
      text: tile.value
      color: tile.valueColor
      font.pixelSize: Style.font.heading
      font.bold: true
      wrapMode: Text.NoWrap
    }
  }
  PlainLabel {
    width: parent.width
    text: tile.caption
    color: Commons.Color.muted
    font.pixelSize: Style.font.caption
    wrapMode: Text.NoWrap
    elide: Text.ElideRight
  }
}
