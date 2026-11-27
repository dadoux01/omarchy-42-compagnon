import QtQuick
import Quickshell
import qs.Commons
import qs.Ui
import "../components"
import "../components/Glyphs.js" as G
import "../Model.js" as Model

// The Agenda 42 tab: the account connection steps until an account is
// connected, then a month calendar of intra events, evaluations and exams,
// each one exportable to Google Calendar or as an .ics file (Apple Calendar,
// Outlook, anything else).
Column {
  id: page
  required property var panel
  spacing: Style.spacing.xxl

  readonly property var service: panel.service
  readonly property var strings: panel.strings
  readonly property var intra: panel.intra
  readonly property bool connected: service ? service.intraConnected : false
  readonly property bool connecting: service ? service.intraConnecting : false
  readonly property bool syncing: service ? service.intraSyncing : false
  readonly property string error: service ? service.intraError : ""
  readonly property var items: intra && intra.items ? intra.items : []

  property int monthOffset: 0
  property double selectedDay: Model.startOfDay(panel.now)
  property string flash: ""
  property string formError: ""
  property bool confirmDisconnect: false

  readonly property var grid: Model.monthGrid(panel.now, monthOffset)
  readonly property var dayItems: Model.itemsOn(items, selectedDay)
  readonly property double registrationOnDay: Model.examRegistrationAt(selectedDay)
  readonly property var nextItems: {
    var out = []
    var list = Model.upcoming(items, panel.now, 12)
    for (var i = 0; i < list.length && out.length < 5; i++)
      if (dayItems.indexOf(list[i]) < 0) out.push(list[i])
    return out
  }

  function errorText(code) {
    if (!code) return ""
    var t = strings.t("error." + code, "")
    return t || strings.t("error.generic").arg(code)
  }

  function showFlash(t) { flash = t; flashTimer.restart() }
  Timer { id: flashTimer; interval: 6000; onTriggered: page.flash = "" }

  function goToday() {
    monthOffset = 0
    selectedDay = Model.startOfDay(panel.now)
  }

  function connect(uid, secret, clear) {
    formError = ""
    if (!uid.trim() || !secret.trim()) {
      formError = strings.t("error.missing_client")
      return
    }
    service.connectIntra(uid.trim(), secret.trim(), function(msg) {
      if (msg.ok) clear()
      else formError = errorText(msg.error ? msg.error.code : "")
        + (msg.error && msg.error.detail && !strings.t("error." + msg.error.code, "") ? " (" + msg.error.detail + ")" : "")
    })
  }

  // ======================================================== connection
  Column {
    width: parent.width
    spacing: Style.spacing.lg
    visible: !page.connected

    Column {
      width: parent.width
      spacing: Style.spacing.xs
      PlainLabel {
        text: page.strings.t("connect.heading")
        font.pixelSize: Style.font.heading
        font.bold: true
      }
      PlainLabel {
        width: parent.width
        color: panel.muted
        text: page.strings.t("connect.why")
      }
    }

    Repeater {
      model: 3
      delegate: Card {
        id: step
        required property int index
        width: page.width
        padding: Style.spacing.xl

        Row {
          width: parent.width
          spacing: Style.spacing.lg

          Rectangle {
            width: Style.space(22)
            height: width
            radius: width / 2
            color: "transparent"
            border.width: 1
            border.color: panel.accent
            PlainLabel {
              anchors.centerIn: parent
              text: step.index + 1
              color: panel.accent
              font.pixelSize: Style.font.caption
              font.bold: true
              wrapMode: Text.NoWrap
            }
          }

          Column {
            width: parent.width - Style.space(22) - parent.spacing
            spacing: Style.spacing.md

            PlainLabel {
              width: parent.width
              text: page.strings.t("connect.step" + (step.index + 1))
            }

            // step 1
            Button {
              visible: step.index === 0
              iconText: G.openNew
              text: page.strings.t("connect.openApps")
              bordered: true
              onClicked: Quickshell.execDetached(["xdg-open", "https://profile.intra.42.fr/oauth/applications/new"])
            }

            // step 2
            Rectangle {
              visible: step.index === 1
              width: parent.width
              height: uriRow.height + Style.spacing.md * 2
              color: Qt.rgba(panel.fg.r, panel.fg.g, panel.fg.b, 0.05)
              radius: Style.cornerRadius
              Row {
                id: uriRow
                x: Style.spacing.lg
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - Style.spacing.lg - Style.spacing.xs
                TextEdit {
                  anchors.verticalCenter: parent.verticalCenter
                  width: parent.width - copyButton.width
                  text: page.service ? page.service.redirectUri : ""
                  textFormat: TextEdit.PlainText
                  readOnly: true
                  selectByMouse: true
                  color: panel.accent
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }
                PanelActionButton {
                  id: copyButton
                  iconText: G.copy
                  tooltipText: page.strings.t("connect.copy")
                  onClicked: { panel.copyText(page.service.redirectUri); page.showFlash(page.strings.t("connect.copied")) }
                }
              }
            }

            // step 3
            TextField {
              id: uidField
              visible: step.index === 2
              width: parent.width
              placeholderText: "UID"
              maximumLength: 200
              enabled: !page.connecting
            }
            TextField {
              id: secretField
              visible: step.index === 2
              width: parent.width
              placeholderText: "SECRET"
              echoMode: TextInput.Password
              maximumLength: 200
              enabled: !page.connecting
              onAccepted: page.connect(uidField.text, secretField.text, function() { uidField.text = ""; secretField.text = "" })
            }
            Row {
              visible: step.index === 2
              spacing: Style.spacing.md
              Button {
                visible: !page.connecting
                iconText: G.check
                text: page.strings.t("connect.button")
                bordered: true
                selected: true
                onClicked: page.connect(uidField.text, secretField.text, function() { uidField.text = ""; secretField.text = "" })
              }
              Button {
                visible: page.connecting
                text: page.strings.t("connect.cancel")
                onClicked: page.service.cancelConnect()
              }
              PlainLabel {
                anchors.verticalCenter: parent.verticalCenter
                visible: page.connecting
                color: panel.muted
                text: page.strings.t("connect.waiting")
              }
            }
          }
        }
      }
    }

    PlainLabel {
      width: parent.width
      visible: page.formError !== ""
      color: panel.urgent
      text: page.formError
    }
    PlainLabel {
      width: parent.width
      visible: page.flash !== "" && !page.intra
      color: panel.accent
      text: page.flash
    }
    PlainLabel {
      width: parent.width
      color: panel.muted
      font.pixelSize: Style.font.caption
      text: page.strings.t("connect.privacy")
    }
  }

  // ======================================================== calendar
  Column {
    width: parent.width
    spacing: Style.spacing.xxl
    visible: page.intra !== null

    PlainLabel {
      width: parent.width
      visible: !page.connected
      color: panel.urgent
      text: page.strings.t("agenda.reconnect")
    }

    Card {
      width: parent.width
      padding: Style.spacing.lg

      // month header
      Item {
        width: parent.width
        height: Math.max(prevMonth.height, monthTitle.implicitHeight)

        PanelActionButton {
          id: prevMonth
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          iconText: G.chevronLeft
          onClicked: page.monthOffset--
        }
        PlainLabel {
          id: monthTitle
          anchors.centerIn: parent
          font.pixelSize: Style.font.title
          font.bold: true
          wrapMode: Text.NoWrap
          text: {
            var t = new Date(page.grid.month).toLocaleDateString(panel.locale, "MMMM yyyy")
            return t.charAt(0).toUpperCase() + t.slice(1)
          }
        }
        Button {
          anchors.right: nextMonth.left
          anchors.verticalCenter: parent.verticalCenter
          visible: page.monthOffset !== 0 || page.selectedDay !== Model.startOfDay(panel.now)
          text: page.strings.t("agenda.today")
          fontSize: Style.font.caption
          onClicked: page.goToday()
        }
        PanelActionButton {
          id: nextMonth
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          iconText: G.chevronRight
          onClicked: page.monthOffset++
        }
      }

      Grid {
        id: monthGrid
        width: parent.width
        columns: 7
        readonly property real cell: width / 7

        Repeater {
          model: 7
          delegate: PlainLabel {
            required property int index
            width: monthGrid.cell
            height: Style.space(22)
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            color: panel.muted
            font.pixelSize: Style.font.caption
            wrapMode: Text.NoWrap
            text: new Date(page.grid.days[index].start).toLocaleDateString(panel.locale, "ddd").slice(0, 2).toUpperCase()
          }
        }

        Repeater {
          model: page.grid.days
          delegate: Item {
            id: cell
            required property var modelData
            width: monthGrid.cell
            height: Style.space(38)
            readonly property var its: Model.itemsOn(page.items, modelData.start)
            readonly property bool selected: modelData.start === page.selectedDay
            readonly property real disc: Style.space(28)

            Rectangle {
              id: dayDisc
              anchors.horizontalCenter: parent.horizontalCenter
              y: Style.space(2)
              width: cell.disc
              height: cell.disc
              radius: width / 2
              color: cell.modelData.isToday ? panel.accent
                : (mouse.containsMouse ? Qt.rgba(panel.fg.r, panel.fg.g, panel.fg.b, 0.08) : "transparent")
              border.width: cell.selected && !cell.modelData.isToday ? 1 : 0
              border.color: panel.accent
            }
            PlainLabel {
              anchors.centerIn: dayDisc
              text: new Date(cell.modelData.start).getDate()
              wrapMode: Text.NoWrap
              font.bold: cell.modelData.isToday || cell.selected
              color: cell.modelData.isToday ? panel.bg : (cell.modelData.inMonth ? panel.fg : panel.muted)
              opacity: cell.modelData.inMonth ? 1 : 0.45
            }
            Row {
              anchors.horizontalCenter: parent.horizontalCenter
              anchors.bottom: parent.bottom
              anchors.bottomMargin: Style.space(1)
              spacing: Style.space(2)
              Repeater {
                model: Math.min(3, cell.its.length)
                delegate: Rectangle {
                  required property int index
                  width: Style.space(4)
                  height: width
                  radius: width / 2
                  readonly property string kind: cell.its[index].kind
                  color: kind === "exam" ? panel.urgent : (kind === "eval" ? panel.fg : panel.muted)
                }
              }
            }
            MouseArea {
              id: mouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: page.selectedDay = cell.modelData.start
            }
          }
        }
      }

      // legend
      Row {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Style.spacing.xl
        Repeater {
          model: [
            { kind: "exam", label: page.strings.t("kind.exam") },
            { kind: "eval", label: page.strings.t("legend.eval") },
            { kind: "event", label: page.strings.t("kind.event") }
          ]
          delegate: Row {
            required property var modelData
            spacing: Style.spacing.sm
            Rectangle {
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(6)
              height: width
              radius: width / 2
              color: modelData.kind === "exam" ? panel.urgent : (modelData.kind === "eval" ? panel.fg : panel.muted)
            }
            PlainLabel {
              text: modelData.label
              color: panel.muted
              font.pixelSize: Style.font.caption
              wrapMode: Text.NoWrap
            }
          }
        }
      }
    }

    // ---- selected day
    Column {
      width: parent.width
      spacing: Style.spacing.md

      PanelSectionHeader {
        text: new Date(page.selectedDay).toLocaleDateString(panel.locale, "dddd d MMMM").toUpperCase()
      }

      Card {
        width: parent.width
        visible: page.registrationOnDay > 0
        accentEdge: true
        edgeColor: panel.urgent
        padding: Style.spacing.xl
        PlainLabel {
          width: parent.width
          text: G.clock + "  " + page.strings.t("agenda.examRegistration").arg(panel.timeText(page.registrationOnDay))
        }
      }

      PlainLabel {
        width: parent.width
        visible: page.dayItems.length === 0 && page.registrationOnDay === 0
        color: panel.muted
        text: page.strings.t("agenda.emptyDay")
      }

      Repeater {
        model: page.dayItems
        delegate: ItemRow {
          required property var modelData
          width: page.width
          panel: page.panel
          item: modelData
          onExported: function(path) { page.showFlash(page.strings.t("agenda.saved").arg(path)) }
        }
      }
    }

    // ---- upcoming
    Column {
      width: parent.width
      spacing: Style.spacing.md
      visible: page.nextItems.length > 0

      PanelSectionHeader { text: page.strings.t("agenda.upcoming") }
      Repeater {
        model: page.nextItems
        delegate: ItemRow {
          required property var modelData
          width: page.width
          panel: page.panel
          item: modelData
          showDate: true
          onExported: function(path) { page.showFlash(page.strings.t("agenda.saved").arg(path)) }
        }
      }
    }

    PlainLabel {
      width: parent.width
      visible: page.nextItems.length === 0 && page.dayItems.length === 0
      color: panel.muted
      font.pixelSize: Style.font.caption
      text: page.strings.t("agenda.nothingAhead")
    }

    PlainLabel {
      width: parent.width
      color: panel.muted
      font.pixelSize: Style.font.caption
      text: G.clock + "  " + page.strings.t("agenda.nextRegistration").arg(panel.whenText(Model.nextExamRegistration(panel.now)))
    }

    // ---- footer
    PlainLabel {
      width: parent.width
      visible: page.flash !== ""
      color: panel.accent
      text: page.flash
    }

    Item {
      width: parent.width
      height: footerActions.height

      PlainLabel {
        anchors.left: parent.left
        anchors.right: footerActions.left
        anchors.rightMargin: Style.spacing.md
        anchors.verticalCenter: parent.verticalCenter
        color: page.error ? panel.urgent : panel.muted
        font.pixelSize: Style.font.caption
        elide: Text.ElideRight
        wrapMode: Text.NoWrap
        text: {
          if (page.syncing) return page.strings.t("agenda.syncing")
          if (page.error) return page.errorText(page.error)
          var parts = []
          if (page.intra && page.intra.syncedAt)
            parts.push(page.strings.t("agenda.synced").arg(page.intra.login).arg(panel.timeText(page.intra.syncedAt)))
          if (page.intra && page.intra.partial && page.intra.partial.length)
            parts.push(page.strings.t("agenda.partial").arg(page.intra.partial.join(", ")))
          return parts.join("  ·  ")
        }
      }

      Row {
        id: footerActions
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        PanelActionButton {
          iconText: G.download
          tooltipText: page.strings.t("agenda.exportAll")
          enabled: page.items.length > 0
          opacity: enabled ? 1 : 0.4
          onClicked: page.service.exportIcs("all", function(msg) {
            if (msg.ok) page.showFlash(page.strings.t("agenda.saved").arg(msg.result.path))
            else page.showFlash(page.errorText(msg.error ? msg.error.code : ""))
          })
        }
        PanelActionButton {
          iconText: G.refresh
          tooltipText: page.strings.t("agenda.sync")
          enabled: !page.syncing && page.connected
          opacity: enabled ? 1 : 0.4
          onClicked: page.service.syncIntra()
        }
        PanelActionButton {
          iconText: G.logout
          tooltipText: page.confirmDisconnect ? page.strings.t("agenda.confirmDisconnect") : page.strings.t("agenda.disconnect")
          foreground: page.confirmDisconnect ? panel.urgent : panel.fg
          onClicked: {
            if (!page.confirmDisconnect) {
              page.confirmDisconnect = true
              page.showFlash(page.strings.t("agenda.confirmDisconnectHint"))
              confirmTimer.restart()
              return
            }
            page.confirmDisconnect = false
            page.service.disconnectIntra()
          }
        }
      }
    }
    Timer { id: confirmTimer; interval: 4000; onTriggered: page.confirmDisconnect = false }
  }
}
