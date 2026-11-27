import QtQuick
import qs.Commons
import qs.Commons as Commons

// Every piece of text in the panel goes through this: intentions are typed
// by the user and must never be read as markup.
Text {
  textFormat: Text.PlainText
  color: Commons.Color.foreground
  font.family: Style.font.family
  font.pixelSize: Style.font.body
  wrapMode: Text.WordWrap
}
