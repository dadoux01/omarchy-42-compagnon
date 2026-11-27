import QtQuick
import qs.Commons
import qs.Ui
import "../components"
import "../components/Glyphs.js" as G
import "../Model.js" as Model

// First launch: five short steps, each one skippable. Everything set here
// can be changed later in the settings (gear icon).
Column {
  id: page
  required property var panel
  spacing: Style.spacing.xxl

  readonly property var service: panel.service
  readonly property var strings: panel.strings
  readonly property var s: service ? service.settings : Model.defaultSettings()
  readonly property int steps: 5
  property int step: 0
  property bool otherCampus: false

  function next() {
    if (step < steps - 1) step++
    else finish("focus")
  }
  function finish(tab) {
    service.finishOnboarding()
    panel.tab = tab
    step = 0
  }

  // progress
  Row {
    anchors.horizontalCenter: parent.horizontalCenter
    spacing: Style.space(6)
    Repeater {
      model: page.steps
      delegate: Rectangle {
        required property int index
        width: index === page.step ? Style.space(18) : Style.space(6)
        height: Style.space(6)
        radius: height / 2
        color: index <= page.step ? panel.accent : Qt.rgba(panel.fg.r, panel.fg.g, panel.fg.b, 0.2)
        Behavior on width { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
      }
    }
  }

  // ---- 0. welcome
  Column {
    width: parent.width
    spacing: Style.spacing.lg
    visible: page.step === 0
    PlainLabel {
      text: page.strings.t("welcome.title")
      font.pixelSize: Style.font.display
      font.bold: true
    }
    PlainLabel { width: parent.width; color: panel.muted; text: page.strings.t("welcome.intro") }
    Repeater {
      model: [[G.timer, "welcome.focus"], [G.school, "welcome.study"], [G.calendar, "welcome.agenda"]]
      delegate: Row {
        required property var modelData
        width: page.width
        spacing: Style.spacing.md
        PlainLabel { text: modelData[0]; color: panel.accent; font.pixelSize: Style.font.iconLarge; wrapMode: Text.NoWrap }
        PlainLabel { width: parent.width - Style.space(30); text: page.strings.t(modelData[1]) }
      }
    }
    PlainLabel { width: parent.width; color: panel.muted; font.pixelSize: Style.font.caption; text: page.strings.t("welcome.private") }
  }

  // ---- 1. deadline
  Column {
    width: parent.width
    spacing: Style.spacing.lg
    visible: page.step === 1
    PlainLabel { text: page.strings.t("welcome.deadlineTitle"); font.pixelSize: Style.font.heading; font.bold: true }
    PlainLabel { width: parent.width; color: panel.muted; text: page.strings.t("welcome.deadlineText") }
    Row {
      width: parent.width
      spacing: Style.spacing.md
      TextField {
        id: deadlineField
        width: (parent.width - parent.spacing) * 0.45
        placeholderText: "2026-12-10"
        text: page.s.deadline
        maximumLength: 10
        onEditingFinished: page.service.setSetting("deadline", text.trim())
      }
      TextField {
        width: (parent.width - parent.spacing) * 0.55
        placeholderText: "Milestone 3"
        text: page.s.deadlineLabel
        maximumLength: 40
        onEditingFinished: page.service.setSetting("deadlineLabel", text.trim())
      }
    }
    Button {
      iconText: G.openNew
      text: page.strings.t("welcome.openProfile")
      fontSize: Style.font.caption
      onClicked: Qt.openUrlExternally("https://profile.intra.42.fr/")
    }
  }

  // ---- 2. exams
  Column {
    width: parent.width
    spacing: Style.spacing.lg
    visible: page.step === 2
    PlainLabel { text: page.strings.t("welcome.examTitle"); font.pixelSize: Style.font.heading; font.bold: true }
    PlainLabel { width: parent.width; color: panel.muted; text: page.strings.t("welcome.examText") }
    Button {
      width: parent.width
      leftAlign: true
      bordered: true
      selected: page.s.examReminders && !page.otherCampus && page.s.examDay === 5 && page.s.examTimeWinter === "18:42"
      text: page.strings.t("welcome.examParis")
      onClicked: {
        page.otherCampus = false
        page.service.setSetting("examReminders", true)
        page.service.setSetting("examDay", 5)
        page.service.setSetting("examTimeWinter", "18:42")
        page.service.setSetting("examTimeSummer", "17:42")
      }
    }
    Button {
      width: parent.width
      leftAlign: true
      bordered: true
      selected: page.otherCampus
      text: page.strings.t("welcome.examOther")
      onClicked: { page.otherCampus = true; page.service.setSetting("examReminders", true) }
    }
    Button {
      width: parent.width
      leftAlign: true
      bordered: true
      selected: !page.s.examReminders
      text: page.strings.t("welcome.examOff")
      onClicked: { page.otherCampus = false; page.service.setSetting("examReminders", false) }
    }
    PlainLabel {
      width: parent.width
      visible: page.otherCampus
      color: panel.muted
      font.pixelSize: Style.font.caption
      text: page.strings.t("welcome.examOtherHint")
    }
  }

  // ---- 3. well-being and notifications
  Column {
    width: parent.width
    spacing: Style.spacing.md
    visible: page.step === 3
    PlainLabel { text: page.strings.t("welcome.careTitle"); font.pixelSize: Style.font.heading; font.bold: true }
    PlainLabel { width: parent.width; color: panel.muted; text: page.strings.t("welcome.careText") }
    SettingSwitch {
      label: page.strings.t("settings.checkIn")
      hint: page.strings.t("settings.checkInHint")
      checked: page.s.checkIn
      onToggled: page.service.setSetting("checkIn", !page.s.checkIn)
    }
    SettingSwitch {
      label: page.strings.t("settings.dailyRecap")
      hint: page.strings.t("welcome.recapHint").arg(page.s.recapHour)
      checked: page.s.dailyRecap
      onToggled: page.service.setSetting("dailyRecap", !page.s.dailyRecap)
    }
    SettingSwitch {
      label: page.strings.t("settings.notifyItems")
      checked: page.s.notifyItems
      onToggled: page.service.setSetting("notifyItems", !page.s.notifyItems)
    }
  }

  // ---- 4. intra
  Column {
    width: parent.width
    spacing: Style.spacing.lg
    visible: page.step === 4
    PlainLabel { text: page.strings.t("welcome.intraTitle"); font.pixelSize: Style.font.heading; font.bold: true }
    PlainLabel { width: parent.width; color: panel.muted; text: page.strings.t("welcome.intraText") }
    Button {
      visible: !page.service.intraConnected
      bordered: true
      selected: true
      iconText: G.calendar
      text: page.strings.t("welcome.intraConnect")
      onClicked: page.finish("agenda")
    }
    PlainLabel {
      visible: page.service.intraConnected
      color: panel.good
      text: G.check + "  " + page.strings.t("welcome.intraDone")
    }
  }

  // navigation
  Item {
    width: parent.width
    height: nextButton.height
    Button {
      visible: page.step > 0
      anchors.left: parent.left
      iconText: G.chevronLeft
      text: page.strings.t("welcome.back")
      onClicked: page.step--
    }
    Row {
      anchors.right: parent.right
      spacing: Style.spacing.sm
      Button {
        visible: page.step > 0 && page.step < page.steps - 1
        text: page.strings.t("welcome.skip")
        onClicked: page.next()
      }
      Button {
        id: nextButton
        bordered: true
        selected: true
        text: page.step === 0 ? page.strings.t("welcome.start")
          : (page.step === page.steps - 1 ? page.strings.t("welcome.finish") : page.strings.t("welcome.next"))
        onClicked: page.next()
      }
    }
  }
}
