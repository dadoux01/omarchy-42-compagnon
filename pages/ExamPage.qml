import QtQuick
import qs.Commons
import qs.Ui
import "../components"
import "../components/Glyphs.js" as G
import "../Model.js" as Model

// Exam simulator. One exercise at a time, by level, against the clock.
// The student writes in ~/42-exam/rendu/<exercise>/ with their own editor
// and terminal, then asks for grading here. A fail shows the first failing
// test (unlike the real exam): this is practice.
Column {
  id: page
  required property var panel
  spacing: Style.spacing.xxl

  readonly property var service: panel.service
  readonly property var strings: panel.strings
  readonly property var exam: service ? service.exam : null
  readonly property bool active: exam !== null && exam.active === true
  readonly property bool finished: exam !== null && exam.finished === true
  property bool grading: false
  property string error: ""
  property bool confirmStop: false

  Component.onCompleted: service.examCall("examState", {}, null)

  // The service ticks once a minute when idle; the exam clock needs seconds.
  property double tick: Date.now()
  Timer { interval: 1000; repeat: true; running: page.active; onTriggered: page.tick = Date.now() }
  readonly property double remaining: active ? Math.max(0, exam.endsAt - tick) : 0

  function call(op, params) {
    error = ""
    service.examCall(op, params || {}, function(msg) {
      page.grading = false
      if (!msg.ok) page.error = strings.t("exam.error." + msg.error.code, strings.t("exam.error.generic"))
    })
  }

  function argsText(args) {
    if (!args || !args.length) return strings.t("exam.noArgs")
    return args.map(function(a) { return "\"" + a.replace(/\t/g, "\\t").replace(/\n/g, "\\n") + "\"" }).join(" ")
  }
  function visible_(s) { return String(s).replace(/\n/g, "↵\n").replace(/\t/g, "→") }

  Item {
    width: parent.width
    height: backButton.height
    Button {
      id: backButton
      iconText: G.chevronLeft
      text: page.strings.t("exam.back")
      onClicked: panel.tab = "study"
    }
  }

  // ==================================================== not started
  Column {
    width: parent.width
    spacing: Style.spacing.lg
    visible: !page.active && !page.finished

    PlainLabel { text: page.strings.t("exam.title"); font.pixelSize: Style.font.heading; font.bold: true }
    PlainLabel { width: parent.width; color: panel.muted; text: page.strings.t("exam.rules") }
    Repeater {
      model: page.exam && page.exam.banks ? page.exam.banks : []
      delegate: Card {
        required property var modelData
        width: page.width
        Item {
          width: parent.width
          height: Math.max(bankText.implicitHeight, startButton.height)
          Column {
            id: bankText
            anchors.left: parent.left
            anchors.right: startButton.left
            anchors.verticalCenter: parent.verticalCenter
            PlainLabel { text: modelData.title; font.bold: true }
            PlainLabel {
              color: panel.muted
              font.pixelSize: Style.font.caption
              text: page.strings.t("exam.bankInfo").arg(modelData.levels).arg(Math.round(modelData.duration / 60))
            }
          }
          Button {
            id: startButton
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            bordered: true
            selected: true
            iconText: G.play
            text: page.strings.t("exam.start")
            onClicked: page.call("examStart", { bank: modelData.id })
          }
        }
      }
    }
    PlainLabel {
      width: parent.width
      color: panel.muted
      font.pixelSize: Style.font.caption
      text: page.strings.t("exam.honest")
    }
  }

  // ==================================================== running
  Column {
    width: parent.width
    spacing: Style.spacing.lg
    visible: page.active

    // clock and levels
    Item {
      width: parent.width
      height: clock.implicitHeight
      PlainLabel {
        id: clock
        text: Model.clock(page.remaining)
        font.pixelSize: Style.font.displayLarge
        font.bold: true
        color: page.remaining < 15 * 60000 ? panel.warn : panel.fg
        wrapMode: Text.NoWrap
      }
      Column {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.spacing.xs
        PlainLabel {
          anchors.right: parent.right
          text: page.active ? page.strings.t("exam.level").arg(page.exam.level).arg(page.exam.levels) : ""
          color: panel.muted
          font.pixelSize: Style.font.caption
        }
        Row {
          anchors.right: parent.right
          spacing: Style.space(4)
          Repeater {
            model: page.active ? page.exam.levels : 0
            delegate: Rectangle {
              required property int index
              width: Style.space(16)
              height: Style.space(4)
              radius: height / 2
              color: index + 1 < page.exam.level ? panel.good : (index + 1 === page.exam.level ? panel.accent : Qt.rgba(panel.fg.r, panel.fg.g, panel.fg.b, 0.2))
            }
          }
        }
      }
    }

    // the exercise
    Card {
      width: parent.width
      Item {
        width: parent.width
        height: Math.max(exName.implicitHeight, exActions.height)
        PlainLabel {
          id: exName
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          text: page.active && page.exam.exercise ? page.exam.exercise.name : ""
          font.pixelSize: Style.font.title
          font.bold: true
        }
        Row {
          id: exActions
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          PanelActionButton {
            iconText: G.openNew
            tooltipText: page.strings.t("exam.openSubject")
            onClicked: page.service.request("examOpen", { what: "subject" }, null)
          }
          PanelActionButton {
            iconText: "\u{F018D}"
            tooltipText: page.strings.t("exam.openTerminal")
            onClicked: page.service.request("examOpen", { what: "terminal" }, null)
          }
        }
      }
      PlainLabel {
        width: parent.width
        text: page.active && page.exam.exercise ? page.exam.exercise.subject : ""
      }
      PlainLabel {
        width: parent.width
        color: panel.muted
        font.pixelSize: Style.font.caption
        text: page.active && page.exam.exercise
          ? page.strings.t("exam.files").arg(page.exam.rendu + "/" + page.exam.exercise.file)
              .arg(page.exam.exercise.allowed.length ? page.exam.exercise.allowed.join(", ") : page.strings.t("exam.none"))
          : ""
      }
    }

    // grading
    Row {
      spacing: Style.spacing.md
      Button {
        bordered: true
        selected: !page.grading
        enabled: !page.grading
        iconText: page.grading ? G.clock : G.check
        text: page.grading ? page.strings.t("exam.grading") : page.strings.t("exam.grade")
        onClicked: { page.grading = true; page.call("examGrade") }
      }
      Button {
        text: page.confirmStop ? page.strings.t("exam.confirmStop") : page.strings.t("exam.stop")
        foreground: page.confirmStop ? panel.bad : panel.fg
        onClicked: {
          if (!page.confirmStop) { page.confirmStop = true; stopTimer.restart(); return }
          page.confirmStop = false
          page.call("examStop")
        }
      }
      Timer { id: stopTimer; interval: 4000; onTriggered: page.confirmStop = false }
    }

    // last result
    Card {
      width: parent.width
      visible: !!(page.active && page.exam.last)
      accentEdge: true
      edgeColor: page.exam && page.exam.last && page.exam.last.ok ? panel.good : panel.bad

      PlainLabel {
        width: parent.width
        font.bold: true
        color: page.exam && page.exam.last && page.exam.last.ok ? panel.good : panel.bad
        text: !page.exam || !page.exam.last ? ""
          : (page.exam.last.ok ? G.check + "  " + page.strings.t("exam.passed")
                               : G.close + "  " + page.strings.t("exam.step." + page.exam.last.step))
      }
      PlainLabel {
        width: parent.width
        visible: !!(page.exam && page.exam.last && !page.exam.last.ok && page.exam.last.step !== "test")
        color: panel.muted
        font.pixelSize: Style.font.caption
        text: page.exam && page.exam.last ? String(page.exam.last.detail || "").split("\n").slice(0, 10).join("\n") : ""
      }
      Column {
        width: parent.width
        spacing: Style.spacing.xs
        visible: !!(page.exam && page.exam.last && page.exam.last.step === "test")
        readonly property var t: page.exam && page.exam.last ? page.exam.last.test : null
        PlainLabel { width: parent.width; font.pixelSize: Style.font.caption; text: parent.t ? page.strings.t("exam.args").arg(page.argsText(parent.t.args)) : "" }
        PlainLabel { width: parent.width; font.pixelSize: Style.font.caption; color: panel.good; text: parent.t ? page.strings.t("exam.expected").arg(page.visible_(parent.t.expected)) : "" }
        PlainLabel {
          width: parent.width
          font.pixelSize: Style.font.caption
          color: panel.bad
          text: parent.t ? page.strings.t("exam.got").arg(parent.t.error ? parent.t.error : page.visible_(parent.t.got)) : ""
        }
      }
    }
  }

  // ==================================================== finished
  Column {
    width: parent.width
    spacing: Style.spacing.lg
    visible: page.finished

    PlainLabel {
      text: page.exam && page.exam.level >= page.exam.levels && page.exam.exercise === null
        ? page.strings.t("exam.allPassed") : page.strings.t("exam.over")
      font.pixelSize: Style.font.heading
      font.bold: true
    }
    Repeater {
      model: page.exam && page.exam.history ? page.exam.history : []
      delegate: PlainLabel {
        required property var modelData
        width: page.width
        color: modelData.ok ? panel.good : panel.muted
        text: (modelData.ok ? G.check : G.close) + "  " + page.strings.t("exam.historyRow").arg(modelData.level).arg(modelData.name)
      }
    }
    PlainLabel { width: parent.width; color: panel.muted; text: page.strings.t("exam.debrief") }
    Row {
      spacing: Style.spacing.md
      Button {
        bordered: true
        iconText: G.robot
        text: page.strings.t("exam.askAi")
        onClicked: page.service.askAi("tuteur-concepts", page.strings.t("exam.aiPrompt"), null)
      }
      Button {
        text: page.strings.t("exam.again")
        onClicked: page.call("examReset")
      }
    }
  }

  PlainLabel {
    width: parent.width
    visible: page.error !== ""
    color: panel.bad
    text: page.error
  }
}
