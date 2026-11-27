import QtQuick
import qs.Commons
import qs.Ui
import qs.Commons as Commons

// A setting that is on or off: label, optional hint, switch on the right.
Item {
  id: row
  property string label: ""
  property string hint: ""
  property bool checked: false
  signal toggled()

  width: parent ? parent.width : 0
  height: Math.max(sw.height, texts.implicitHeight) + Style.spacing.xs * 2

  Column {
    id: texts
    anchors.left: parent.left
    anchors.right: sw.left
    anchors.rightMargin: Style.spacing.md
    anchors.verticalCenter: parent.verticalCenter
    PlainLabel { width: parent.width; text: row.label }
    PlainLabel {
      width: parent.width
      visible: row.hint !== ""
      text: row.hint
      color: Commons.Color.muted
      font.pixelSize: Style.font.caption
    }
  }
  ToggleSwitch {
    id: sw
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    checked: row.checked
    onToggled: row.toggled()
  }
}
