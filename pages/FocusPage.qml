import QtQuick
import qs.Commons
import qs.Ui
import "../components"
import "../components/Glyphs.js" as G
import "../Model.js" as Model

// The Focus tab, top to bottom: a word for the moment, the timer ring and
// its controls, the post-session question, three numbers (today, week, 42),
// the week chart and the daily check-in.
Column {
  id: page
  required property var panel
  spacing: Style.spacing.xxl

  readonly property var service: panel.service
  readonly property var strings: panel.strings

  readonly property var store: service ? service.store : Model.emptyData()
  readonly property double now: panel.now
  readonly property string phase: service ? service.phase : "idle"
  readonly property bool paused: service ? service.paused : false
  readonly property double remaining: service ? service.remaining : 0
  readonly property int focusMinutes: service ? service.focusMinutes : 25
  readonly property int longEvery: service ? service.longEvery : 4
  readonly property double phaseTotal: {
    if (!service) return 1
    if (phase === "short") return service.shortMinutes * Model.MINUTE
    if (phase === "long") return service.longMinutes * Model.MINUTE
    return service.focusMinutes * Model.MINUTE
  }
  readonly property real progress: phase === "idle" ? 0 : 1 - remaining / phaseTotal

  readonly property var todayStats: Model.today(store.sessions, now)
  readonly property var weekDays: Model.week(store.sessions, now)
  readonly property int weekMinutes: Model.weekTotal(weekDays)
  readonly property int weekActive: Model.activeDays(weekDays)
  readonly property int weekMax: {
    var m = 60
    for (var i = 0; i < weekDays.length; i++) m = Math.max(m, weekDays[i].minutes)
    return m
  }
  readonly property int todayMood: store.moods[Model.dayKey(now)] || 0
  readonly property string note: {
    if (!service) return ""
    var n = Model.careNote(store, now, service.longDayMinutes)
    return n === "support" && !checkIn ? "" : n
  }
  readonly property bool reviewing: store.pendingReview >= 0 && phase !== "focus"

  readonly property string quote: {
    var list = []
    for (var i = 1; i <= 12; i++) {
      var q = strings.t("quote." + i, "")
      if (q) list.push(q)
    }
    return list.length ? list[Model.dailyIndex(now, list.length)] : ""
  }

  readonly property string noteText: {
    if (note === "late") return strings.t("note.late")
    if (note === "longDay") return strings.t("note.longDay").arg(panel.duration(todayStats.minutes))
    if (note === "stuckStreak") return strings.t("note.stuckStreak")
    if (note === "support") return strings.t("note.support")
    return quote
  }

  readonly property string phaseText: {
    if (phase === "idle") return strings.t("phase.idle")
    var name = strings.t("phase." + phase)
    return paused ? strings.t("phase.paused").arg(name) : name
  }

  readonly property string breakHint: phase === "short" || phase === "long"
    ? strings.t("break.hint." + (1 + Math.floor((store.timer.startedAt || 0) / Model.MINUTE) % 4))
    : ""

  readonly property color phaseColor: phase === "focus" ? panel.accent : panel.fg

  // ---- 42 landmark
  readonly property var intra: panel.intra
  readonly property var mainProject: intra && intra.projects && intra.projects.length ? intra.projects[0] : null
  readonly property var nextEval: intra ? Model.nextEval(intra.items, now) : null
  readonly property var deadline: service ? service.deadline : null
  readonly property bool checkIn: service ? service.settings.checkIn : true
  property bool showWeek: false

  property int hoveredDay: -1

  function startFocus() {
    if (!service) return
    service.start(intention.text)
    intention.text = ""
  }

  function primaryAction() {
    if (!service) return
    if (phase === "idle") startFocus()
    else service.togglePause()
  }

  function textKey(t) {
    if (t === " ") primaryAction()
    else if (t === "i") intention.forceActiveFocus()
  }

  // ==================================================== a word for the moment
  Card {
    width: parent.width
    visible: page.noteText !== ""
    accentEdge: true
    edgeColor: page.note === "support" || page.note === "late" ? panel.urgent : panel.accent
    fillAlpha: 0.03
    padding: Style.spacing.xl

    PlainLabel {
      width: parent.width
      text: page.noteText
      font.italic: page.note === ""
      color: page.note === "" ? panel.muted : panel.fg
    }
    Button {
      visible: page.note === "support"
      iconText: G.lifebuoy
      text: panel.showHelp ? page.strings.t("help.hide") : page.strings.t("help.show")
      bordered: true
      onClicked: panel.showHelp = !panel.showHelp
    }
  }

  // ==================================================== timer
  Item {
    width: parent.width
    height: ring.height

    TimerRing {
      id: ring
      anchors.horizontalCenter: parent.horizontalCenter
      width: Style.space(196)
      height: width
      progress: page.progress
      color: page.paused ? panel.muted : page.phaseColor
    }

    Column {
      anchors.centerIn: ring
      spacing: Style.spacing.xs

      PlainLabel {
        anchors.horizontalCenter: parent.horizontalCenter
        text: page.phase === "idle" ? page.strings.t("ring.ready") : page.phaseText
        color: panel.muted
        font.pixelSize: Style.font.caption
        font.letterSpacing: 1
        wrapMode: Text.NoWrap
      }
      PlainLabel {
        anchors.horizontalCenter: parent.horizontalCenter
        text: page.phase === "idle" ? Model.clock(page.focusMinutes * Model.MINUTE) : Model.clock(page.remaining)
        font.pixelSize: Math.round(Style.font.displayLarge * 1.45)
        font.bold: true
        color: page.phase === "idle" || page.paused ? panel.muted : panel.fg
        wrapMode: Text.NoWrap
      }
      // Sessions done in the current set.
      Row {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Style.space(5)
        Repeater {
          model: page.longEvery
          delegate: Rectangle {
            required property int index
            width: Style.space(6)
            height: width
            radius: width / 2
            color: index < page.store.timer.cycle ? panel.accent : "transparent"
            border.width: 1
            border.color: index < page.store.timer.cycle ? panel.accent : panel.muted
          }
        }
      }
    }
  }

  // intention or what's running
  PlainLabel {
    width: parent.width
    horizontalAlignment: Text.AlignHCenter
    visible: page.phase === "focus" && page.store.timer.intention !== ""
    text: page.store.timer.intention
    font.pixelSize: Style.font.subtitle
  }
  PlainLabel {
    width: parent.width
    horizontalAlignment: Text.AlignHCenter
    visible: page.breakHint !== ""
    text: G.coffee + "  " + page.breakHint
    color: panel.muted
  }
  TextField {
    id: intention
    width: parent.width
    visible: page.phase === "idle"
    placeholderText: page.strings.t("timer.intention")
    maximumLength: 120
    onAccepted: page.startFocus()
  }

  // controls
  Item {
    width: parent.width
    height: primary.height

    Button {
      id: primary
      anchors.horizontalCenter: parent.horizontalCenter
      bordered: true
      selected: page.phase === "idle"
      horizontalPadding: Style.space(18)
      verticalPadding: Style.space(8)
      iconText: page.phase === "idle" || page.paused ? G.play : G.pause
      text: page.phase === "idle" ? page.strings.t("timer.start").arg(page.focusMinutes)
        : (page.paused ? page.strings.t("timer.resume") : page.strings.t("timer.pause"))
      onClicked: page.primaryAction()
    }
    PanelActionButton {
      anchors.left: primary.right
      anchors.leftMargin: Style.spacing.lg
      anchors.verticalCenter: primary.verticalCenter
      visible: page.phase === "focus"
      iconText: G.stop
      tooltipText: page.strings.t("timer.stopTip")
      onClicked: page.service.stop()
    }
    PanelActionButton {
      anchors.left: primary.right
      anchors.leftMargin: Style.spacing.lg
      anchors.verticalCenter: primary.verticalCenter
      visible: page.phase === "short" || page.phase === "long"
      iconText: G.skip
      tooltipText: page.strings.t("timer.skipBreak")
      onClicked: page.service.skipBreak()
    }
  }

  // ==================================================== after a session
  Card {
    width: parent.width
    visible: page.reviewing

    PlainLabel { width: parent.width; text: page.strings.t("review.question") }
    Row {
      id: reviewRow
      width: parent.width
      spacing: Style.spacing.sm
      readonly property real cell: (width - spacing * 2) / 3
      Repeater {
        model: ["stuck", "some", "good"]
        delegate: Button {
          required property string modelData
          width: reviewRow.cell
          bordered: true
          text: page.strings.t("review." + modelData)
          onClicked: {
            page.service.review(modelData)
            if (modelData === "stuck") panel.showStuckTip = true
          }
        }
      }
    }
  }

  Card {
    width: parent.width
    visible: panel.showStuckTip
    accentEdge: true
    PlainLabel { width: parent.width; text: page.strings.t("review.stuckTip") }
  }

  // ==================================================== numbers
  Row {
    id: tiles
    width: parent.width
    spacing: Style.spacing.md
    readonly property real tileWidth: (width - spacing * 2) / 3

    StatTile {
      width: tiles.tileWidth
      glyph: G.timer
      value: panel.duration(page.todayStats.minutes)
      caption: page.strings.tn("tile.today", page.todayStats.count).arg(page.todayStats.count)
    }
    StatTile {
      width: tiles.tileWidth
      glyph: G.calendar
      value: panel.duration(page.weekMinutes)
      caption: (page.showWeek ? "▾ " : "▸ ") + page.strings.tn("week.activeDays", page.weekActive).arg(page.weekActive)
      clickable: true
      onClicked: page.showWeek = !page.showWeek
    }
    StatTile {
      width: tiles.tileWidth
      glyph: G.clock
      valueColor: page.deadline && page.deadline.days <= 7 ? panel.warn : panel.fg
      value: page.deadline ? page.strings.tn("tile.days", page.deadline.days).arg(page.deadline.days) : "—"
      caption: page.deadline ? (page.deadline.label || (page.deadline.source === "intra" ? "Blackhole" : page.strings.t("deadline.default")))
                             : page.strings.t("tile.setDeadline")
      clickable: !page.deadline
      onClicked: panel.tab = "settings"
    }
  }

  PlainLabel {
    width: parent.width
    visible: page.nextEval !== null
    color: panel.muted
    font.pixelSize: Style.font.caption
    text: page.nextEval
      ? G.clock + "  " + (page.nextEval.role === "corrector" ? page.strings.t("landmark.evalCorrector") : page.strings.t("landmark.evalCorrected"))
          .arg(panel.whenText(page.nextEval.begin)).arg(page.nextEval.title)
      : ""
  }

  // ==================================================== week chart
  Card {
    width: parent.width
    visible: page.showWeek

    Row {
      width: parent.width
      PanelSectionHeader {
        width: parent.width - weekDetail.width
        text: page.strings.t("week.title")
      }
      PlainLabel {
        id: weekDetail
        color: panel.muted
        font.pixelSize: Style.font.caption
        wrapMode: Text.NoWrap
        text: {
          var i = page.hoveredDay
          if (i < 0) return page.weekMinutes > 0 ? page.strings.t("week.summary").arg(panel.duration(page.weekMinutes)) : ""
          var d = page.weekDays[i]
          var name = new Date(d.start).toLocaleDateString(panel.locale, "dddd")
          return name + " · " + (d.minutes > 0 ? panel.duration(d.minutes) : "—")
        }
      }
    }

    Row {
      id: bars
      width: parent.width
      height: Style.space(72)
      spacing: Style.spacing.md
      readonly property real barWidth: (width - spacing * 6) / 7

      Repeater {
        model: page.weekDays
        delegate: Item {
          id: dayCol
          required property var modelData
          required property int index
          width: bars.barWidth
          height: bars.height

          Rectangle {
            id: bar
            anchors.bottom: dayLetter.top
            anchors.bottomMargin: Style.spacing.xs
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(parent.width, Style.space(26))
            radius: Math.min(Style.space(3), width / 2)
            readonly property real room: parent.height - dayLetter.height - Style.spacing.xs
            height: modelData.minutes > 0 ? Math.max(Style.space(4), room * modelData.minutes / page.weekMax) : Style.space(3)
            color: modelData.isToday ? panel.accent : panel.fg
            opacity: modelData.minutes > 0
              ? (modelData.isToday || page.hoveredDay === dayCol.index ? 1 : 0.45)
              : 0.12
            Behavior on height { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
          }
          PlainLabel {
            id: dayLetter
            anchors.bottom: parent.bottom
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: new Date(modelData.start).toLocaleDateString(panel.locale, "ddd").slice(0, 2)
            font.pixelSize: Style.font.caption
            font.bold: modelData.isToday
            color: modelData.isToday ? panel.fg : panel.muted
            wrapMode: Text.NoWrap
          }
          MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            onContainsMouseChanged: page.hoveredDay = containsMouse ? dayCol.index : (page.hoveredDay === dayCol.index ? -1 : page.hoveredDay)
          }
        }
      }
    }

    PlainLabel {
      width: parent.width
      visible: page.weekMinutes === 0
      color: panel.muted
      font.pixelSize: Style.font.caption
      text: page.strings.t("week.empty")
    }
  }

  // ==================================================== check-in
  // One line, once a day, and only if the student wants it.
  Column {
    width: parent.width
    spacing: Style.spacing.sm
    visible: page.checkIn

    PlainLabel {
      width: parent.width
      color: panel.muted
      font.pixelSize: Style.font.caption
      text: page.todayMood === 0 ? page.strings.t("mood.question")
        : page.strings.t("mood.noted").arg(page.strings.t("mood." + page.todayMood))
    }
    Row {
      id: moods
      width: parent.width
      spacing: Style.spacing.xs
      visible: page.todayMood === 0 || page.changingMood
      readonly property real cell: (width - spacing * 4) / 5
      Repeater {
        model: 5
        delegate: Button {
          required property int index
          width: moods.cell
          text: page.strings.t("mood." + (index + 1))
          fontSize: Style.font.caption
          bordered: true
          selected: page.todayMood === index + 1
          onClicked: { page.service.setMood(index + 1); page.changingMood = false }
        }
      }
    }
    Button {
      visible: page.todayMood !== 0 && !page.changingMood
      text: page.strings.t("mood.change")
      fontSize: Style.font.caption
      onClicked: page.changingMood = true
    }
  }
  property bool changingMood: false
}
