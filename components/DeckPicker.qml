import QtQuick
import qs.Commons
import qs.Ui
import "Glyphs.js" as G
import "../Model.js" as Model

// Choose what to study. Three groups:
//   in progress   decks that follow the intra projects (when auto is on)
//   common core   one deck per project, by circle
//   fundamentals  off-project decks to consolidate or learn
// Each row shows how much of the deck is mastered.
Column {
  id: picker
  required property var panel
  required property var service
  required property var allDecks
  required property var activeDecks
  required property var slugs
  spacing: Style.spacing.md

  readonly property var strings: panel.strings
  readonly property var study: service ? service.study : Model.emptyStudy()
  readonly property bool auto: study.auto !== false
  readonly property var autoDecks: Model.matchingDecks(allDecks, slugs)

  property bool showProjects: false
  property bool showFundamentals: true

  function isOn(deck) {
    for (var i = 0; i < activeDecks.length; i++) if (activeDecks[i].id === deck.id) return true
    return false
  }
  function isAuto(deck) {
    for (var i = 0; i < autoDecks.length; i++) if (autoDecks[i].id === deck.id) return true
    return false
  }
  function group(category) {
    var out = []
    for (var i = 0; i < allDecks.length; i++) {
      var d = allDecks[i]
      if (d.category !== category) continue
      if (auto && category === "project" && isAuto(d)) continue
      out.push(d)
    }
    out.sort(function(a, b) { return a.circle !== b.circle ? a.circle - b.circle : a.title.localeCompare(b.title) })
    return out
  }

  // ---- auto switch
  Item {
    width: parent.width
    height: Math.max(autoSwitch.height, autoText.implicitHeight)
    Column {
      id: autoText
      anchors.left: parent.left
      anchors.right: autoSwitch.left
      anchors.rightMargin: Style.spacing.md
      anchors.verticalCenter: parent.verticalCenter
      PlainLabel { width: parent.width; text: picker.strings.t("decks.auto") }
      PlainLabel {
        width: parent.width
        color: picker.panel.muted
        font.pixelSize: Style.font.caption
        text: picker.strings.t("decks.autoHint")
      }
    }
    ToggleSwitch {
      id: autoSwitch
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      checked: picker.auto
      onToggled: picker.service.setAutoDecks(!picker.auto)
    }
  }

  // ---- in progress
  Column {
    width: parent.width
    spacing: Style.spacing.xxs
    visible: picker.auto && picker.autoDecks.length > 0
    PanelSectionHeader { text: picker.strings.t("decks.inProgress") }
    Repeater {
      model: picker.auto ? picker.autoDecks : []
      delegate: deckRow
    }
  }

  // ---- common core
  Column {
    width: parent.width
    spacing: Style.spacing.xxs
    GroupHeader {
      label: picker.strings.t("decks.projects")
      open: picker.showProjects
      count: picker.group("project").length
      onToggled: picker.showProjects = !picker.showProjects
    }
    Repeater {
      model: picker.showProjects ? picker.group("project") : []
      delegate: deckRow
    }
  }

  // ---- fundamentals
  Column {
    width: parent.width
    spacing: Style.spacing.xxs
    GroupHeader {
      label: picker.strings.t("decks.fundamentals")
      open: picker.showFundamentals
      count: picker.group("fundamentals").length
      onToggled: picker.showFundamentals = !picker.showFundamentals
    }
    Repeater {
      model: picker.showFundamentals ? picker.group("fundamentals") : []
      delegate: deckRow
    }
  }

  component GroupHeader: Item {
    id: gh
    property string label: ""
    property bool open: false
    property int count: 0
    signal toggled()
    width: parent ? parent.width : 0
    height: ghText.implicitHeight + Style.spacing.sm
    PlainLabel {
      id: ghText
      anchors.verticalCenter: parent.verticalCenter
      text: (gh.open ? "▾  " : "▸  ") + gh.label + "  ·  " + gh.count
      color: picker.panel.muted
      font.pixelSize: Style.font.caption
      font.bold: true
      font.letterSpacing: 1
      wrapMode: Text.NoWrap
    }
    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: gh.toggled()
    }
  }

  Component {
    id: deckRow
    Rectangle {
      id: row
      required property var modelData
      readonly property bool on: picker.isOn(modelData)
      readonly property var stats: Model.deckStats(modelData, picker.study.cards)
      width: picker.width
      height: Math.max(rowTitle.implicitHeight, progress.implicitHeight) + Style.spacing.sm * 2
      radius: Style.cornerRadius
      color: hover.containsMouse ? Qt.rgba(picker.panel.fg.r, picker.panel.fg.g, picker.panel.fg.b, 0.06) : "transparent"

      Rectangle {
        id: box
        anchors.left: parent.left
        anchors.leftMargin: Style.spacing.sm
        anchors.verticalCenter: parent.verticalCenter
        width: Style.space(14)
        height: width
        radius: Math.min(Style.cornerRadius, Style.space(3))
        color: row.on ? picker.panel.good : "transparent"
        border.width: 1
        border.color: row.on ? picker.panel.good : picker.panel.muted
        PlainLabel {
          anchors.centerIn: parent
          visible: row.on
          text: G.check
          color: picker.panel.bg
          font.pixelSize: Style.font.caption
          wrapMode: Text.NoWrap
        }
      }

      PlainLabel {
        id: rowTitle
        anchors.left: box.right
        anchors.leftMargin: Style.spacing.md
        anchors.right: progress.left
        anchors.rightMargin: Style.spacing.md
        anchors.verticalCenter: parent.verticalCenter
        text: row.modelData.title
        color: row.on ? picker.panel.fg : picker.panel.muted
        wrapMode: Text.NoWrap
        elide: Text.ElideRight
      }

      Column {
        id: progress
        anchors.right: parent.right
        anchors.rightMargin: Style.spacing.sm
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(2)
        PlainLabel {
          anchors.right: parent.right
          text: row.stats.mastered + " / " + row.stats.total
          color: picker.panel.muted
          font.pixelSize: Style.font.caption
          wrapMode: Text.NoWrap
        }
        Rectangle {
          width: Style.space(48)
          height: Style.space(3)
          radius: height / 2
          color: Qt.rgba(picker.panel.fg.r, picker.panel.fg.g, picker.panel.fg.b, 0.1)
          Rectangle {
            width: parent.width * (row.stats.total ? row.stats.mastered / row.stats.total : 0)
            height: parent.height
            radius: parent.radius
            color: picker.panel.good
          }
        }
      }

      MouseArea {
        id: hover
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: picker.service.toggleDeck(row.modelData.id, !row.on)
      }
    }
  }
}
