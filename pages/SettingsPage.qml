import QtQuick
import qs.Commons
import qs.Ui
import "../components"
import "../components/Glyphs.js" as G
import "../Model.js" as Model

// Every setting of the plugin, grouped. Values are saved as soon as they
// change (service.setSetting) and validated by Model.sanitizeSettings.
Column {
  id: page
  required property var panel
  spacing: Style.spacing.xxl

  readonly property var service: panel.service
  readonly property var strings: panel.strings
  readonly property var s: service ? service.settings : Model.defaultSettings()

  function set(key, value) { service.setSetting(key, value) }

  readonly property var weekdays: {
    var out = []
    var monday = Model.startOfWeek(Date.now())
    for (var i = 0; i < 7; i++) {
      var d = new Date(Model.addDays(monday, i))
      out.push({ value: String(d.getDay()), label: d.toLocaleDateString(panel.locale, "ddd").slice(0, 2) })
    }
    return out
  }

  Item {
    width: parent.width
    height: back.height
    Button {
      id: back
      iconText: G.chevronLeft
      text: page.strings.t("settings.back")
      onClicked: panel.tab = "focus"
    }
  }

  // ---- deadline
  Card {
    width: parent.width
    PanelSectionHeader { text: page.strings.t("settings.deadline") }
    PlainLabel {
      width: parent.width
      color: panel.muted
      font.pixelSize: Style.font.caption
      text: page.strings.t("settings.deadlineHint")
    }
    Row {
      width: parent.width
      spacing: Style.spacing.md
      TextField {
        width: (parent.width - parent.spacing) * 0.45
        placeholderText: "2026-12-10"
        text: page.s.deadline
        maximumLength: 10
        onEditingFinished: page.set("deadline", text.trim())
      }
      TextField {
        width: (parent.width - parent.spacing) * 0.55
        placeholderText: "Milestone 3"
        text: page.s.deadlineLabel
        maximumLength: 40
        onEditingFinished: page.set("deadlineLabel", text.trim())
      }
    }
  }

  // ---- pomodoro
  Card {
    width: parent.width
    PanelSectionHeader { text: page.strings.t("settings.pomodoro") }
    NumberField { width: parent.width; label: page.strings.t("settings.focusMinutes"); from: 5; to: 120; stepSize: 5; value: page.s.focusMinutes; onModified: function(v) { page.set("focusMinutes", v) } }
    NumberField { width: parent.width; label: page.strings.t("settings.shortMinutes"); from: 1; to: 30; value: page.s.shortMinutes; onModified: function(v) { page.set("shortMinutes", v) } }
    NumberField { width: parent.width; label: page.strings.t("settings.longMinutes"); from: 5; to: 60; stepSize: 5; value: page.s.longMinutes; onModified: function(v) { page.set("longMinutes", v) } }
    NumberField { width: parent.width; label: page.strings.t("settings.longEvery"); from: 2; to: 8; value: page.s.longEvery; onModified: function(v) { page.set("longEvery", v) } }
  }

  // ---- exam registration
  Card {
    width: parent.width
    PanelSectionHeader { text: page.strings.t("settings.exams") }
    SettingSwitch {
      label: page.strings.t("settings.examReminders")
      hint: page.strings.t("settings.examHint")
      checked: page.s.examReminders
      onToggled: page.set("examReminders", !page.s.examReminders)
    }
    ButtonGroup {
      visible: page.s.examReminders
      options: page.weekdays
      value: String(page.s.examDay)
      fontSize: Style.font.caption
      onChanged: function(v) { page.set("examDay", Number(v)) }
    }
    Row {
      visible: page.s.examReminders
      width: parent.width
      spacing: Style.spacing.md
      Column {
        width: (parent.width - parent.spacing) / 2
        PlainLabel { text: page.strings.t("settings.winter"); color: panel.muted; font.pixelSize: Style.font.caption }
        TextField {
          width: parent.width
          text: page.s.examTimeWinter
          placeholderText: "18:42"
          maximumLength: 5
          onEditingFinished: page.set("examTimeWinter", text.trim())
        }
      }
      Column {
        width: (parent.width - parent.spacing) / 2
        PlainLabel { text: page.strings.t("settings.summer"); color: panel.muted; font.pixelSize: Style.font.caption }
        TextField {
          width: parent.width
          text: page.s.examTimeSummer
          placeholderText: "17:42"
          maximumLength: 5
          onEditingFinished: page.set("examTimeSummer", text.trim())
        }
      }
    }
  }

  // ---- notifications
  Card {
    width: parent.width
    PanelSectionHeader { text: page.strings.t("settings.notifications") }
    SettingSwitch {
      label: page.strings.t("settings.notifyItems")
      checked: page.s.notifyItems
      onToggled: page.set("notifyItems", !page.s.notifyItems)
    }
    NumberField {
      visible: page.s.notifyItems
      width: parent.width
      label: page.strings.t("settings.reminderMinutes")
      from: 0; to: 240; stepSize: 5
      value: page.s.reminderMinutes
      onModified: function(v) { page.set("reminderMinutes", v) }
    }
    SettingSwitch {
      label: page.strings.t("settings.notifyNew")
      checked: page.s.notifyNew
      onToggled: page.set("notifyNew", !page.s.notifyNew)
    }
    SettingSwitch {
      label: page.strings.t("settings.notifyDeadline")
      hint: page.strings.t("settings.notifyDeadlineHint")
      checked: page.s.notifyDeadline
      onToggled: page.set("notifyDeadline", !page.s.notifyDeadline)
    }
    SettingSwitch {
      label: page.strings.t("settings.dailyRecap")
      checked: page.s.dailyRecap
      onToggled: page.set("dailyRecap", !page.s.dailyRecap)
    }
    NumberField {
      visible: page.s.dailyRecap
      width: parent.width
      label: page.strings.t("settings.recapHour")
      from: 5; to: 20
      value: page.s.recapHour
      onModified: function(v) { page.set("recapHour", v) }
    }
  }

  // ---- well-being
  Card {
    width: parent.width
    PanelSectionHeader { text: page.strings.t("settings.wellbeing") }
    SettingSwitch {
      label: page.strings.t("settings.checkIn")
      hint: page.strings.t("settings.checkInHint")
      checked: page.s.checkIn
      onToggled: page.set("checkIn", !page.s.checkIn)
    }
    NumberField {
      width: parent.width
      label: page.strings.t("settings.longDayHours")
      from: 2; to: 14
      value: page.s.longDayHours
      onModified: function(v) { page.set("longDayHours", v) }
    }
  }

  // ---- AI
  Card {
    width: parent.width
    PanelSectionHeader { text: page.strings.t("settings.ai") }
    PlainLabel {
      width: parent.width
      color: panel.muted
      font.pixelSize: Style.font.caption
      text: page.strings.t("settings.aiHint")
    }
    ButtonGroup {
      options: ["claude", "codex", "opencode", "gemini"]
      value: page.s.aiCli
      fontSize: Style.font.caption
      onChanged: function(v) { page.set("aiCli", v) }
    }
  }

  // ---- data
  Card {
    width: parent.width
    PanelSectionHeader { text: page.strings.t("settings.data") }
    PlainLabel {
      width: parent.width
      color: panel.muted
      font.pixelSize: Style.font.caption
      text: page.strings.t("settings.dataHint").arg(page.service ? page.service.stateDir : "")
    }
    Button {
      bordered: true
      text: page.strings.t("settings.replayWelcome")
      fontSize: Style.font.caption
      onClicked: panel.tab = "welcome"
    }
  }
}
