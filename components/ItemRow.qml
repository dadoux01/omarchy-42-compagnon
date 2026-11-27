import QtQuick
import qs.Commons
import qs.Ui
import "Glyphs.js" as G

// One intra item (event, evaluation or exam) as a card, with its calendar
// actions on the right. Titles, places and logins come from the intra:
// PlainLabel only.
Card {
  id: row
  required property var panel
  required property var item
  property bool showDate: false
  signal exported(string path)

  readonly property var strings: panel.strings
  readonly property color kindColor: item.kind === "exam" ? panel.urgent : (item.kind === "eval" ? panel.fg : panel.muted)
  readonly property string kindText: {
    if (item.kind === "eval") return item.role === "corrector" ? strings.t("kind.evalCorrector") : strings.t("kind.evalCorrected")
    return strings.t("kind." + item.kind)
  }

  accentEdge: true
  edgeColor: kindColor
  padding: Style.spacing.xl
  spacing: Style.spacing.xxs

  Item {
    width: parent.width
    height: Math.max(meta.implicitHeight, actions.height)

    PlainLabel {
      id: meta
      anchors.left: parent.left
      anchors.right: actions.left
      anchors.rightMargin: Style.spacing.sm
      anchors.verticalCenter: parent.verticalCenter
      color: panel.muted
      font.pixelSize: Style.font.caption
      wrapMode: Text.NoWrap
      elide: Text.ElideRight
      text: (row.showDate ? panel.whenText(row.item.begin) : panel.timeText(row.item.begin) + " – " + panel.timeText(row.item.end))
        + "  ·  " + row.kindText
    }

    Row {
      id: actions
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      spacing: 0
      PanelActionButton {
        iconText: G.calendarPlus
        tooltipText: row.strings.t("item.googleTip")
        onClicked: panel.service.addToGoogle(row.item.key)
      }
      PanelActionButton {
        iconText: G.download
        tooltipText: row.strings.t("item.icsTip")
        onClicked: panel.service.exportIcs(row.item.key, function(msg) {
          if (msg.ok) row.exported(msg.result.path)
        })
      }
      PanelActionButton {
        iconText: G.openNew
        tooltipText: row.strings.t("item.intraTip")
        onClicked: panel.service.openOnIntra(row.item.key)
      }
    }
  }

  PlainLabel {
    width: parent.width
    text: row.item.title
    font.pixelSize: Style.font.subtitle
    font.bold: true
    maximumLineCount: 2
    elide: Text.ElideRight
  }
  PlainLabel {
    width: parent.width
    visible: text !== ""
    color: panel.muted
    wrapMode: Text.NoWrap
    elide: Text.ElideRight
    text: [row.item.with ? row.strings.t("item.with").arg(row.item.with) : "", row.item.location || ""]
      .filter(function(s) { return s !== "" }).join("  ·  ")
  }
}
