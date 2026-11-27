import QtQuick
import qs.Commons
import qs.Ui
import "../components"
import "../components/Glyphs.js" as G
import "../Model.js" as Model

// The Study tab:
//   pre-evaluation  the checks an evaluator runs first, on the project folder
//   notion du jour  five flashcards a day, spaced repetition (Leitner boxes)
//   your notions    fragile / learning / mastered, shared with AI agents
//   AI              a terminal with an agentic CLI (claude, codex, opencode,
//                   gemini) primed with a mentor agent from mentor/agents/;
//                   it guides, it doesn't do the project
Column {
  id: page
  required property var panel
  spacing: Style.spacing.xxl

  readonly property var service: panel.service
  readonly property var strings: panel.strings
  readonly property var study: service ? service.study : Model.emptyStudy()
  readonly property var report: service ? service.checkReport : null
  readonly property bool checking: service ? service.checking : false

  readonly property var slugs: service ? service.projectSlugs() : []
  readonly property var allDecks: service ? service.decks : []
  readonly property var decks: Model.activeDecks(allDecks, study, slugs)
  readonly property string deckIds: decks.map(function(d) { return d.id }).join(",")
  property bool picking: false
  // A new selection starts a new session once the picker is closed.
  onDeckIdsChanged: if (started && !picking) startSession()
  onPickingChanged: if (!picking && started) startSession()
  readonly property var notionList: Model.notions(decks, study.cards)
  readonly property string projectName: study.project ? study.project.split("/").pop() : ""

  // ---- flashcard session (kept while the panel lives)
  property var queue: []
  property int index: 0
  property bool revealed: false
  property bool started: false
  readonly property var card: index < queue.length ? queue[index] : null

  function startSession() {
    queue = Model.sessionCards(decks, study.cards, Date.now(), Model.SESSION_SIZE)
    index = 0
    revealed = false
    started = true
  }
  onDecksChanged: if (!started && decks.length && allDecks.length) startSession()
  Component.onCompleted: {
    if (decks.length && allDecks.length) startSession()
    if (service) service.examCall("examState", {}, null)
  }

  function answer(rating) {
    if (!card) return
    service.rateCard(card.key, rating)
    // "again" comes back at the end of today's session.
    if (rating === "again") queue = queue.concat([card])
    index++
    revealed = false
  }

  property string aiMessage: ""
  Timer { id: aiTimer; interval: 6000; onTriggered: page.aiMessage = "" }

  function ai(agent, prompt) {
    service.askAi(agent, prompt, function(msg) {
      page.aiMessage = msg.ok ? strings.t("ai.opened")
        : strings.t("ai.error." + (msg.error ? msg.error.code : ""), strings.t("ai.error.generic")).arg(service.aiCli)
      aiTimer.restart()
    })
  }

  function fragileNames() {
    var out = []
    for (var i = 0; i < notionList.length; i++) if (notionList[i].status === "fragile") out.push(notionList[i].notion)
    return out
  }

  function notionPrompt(notion) {
    var p = strings.t("ai.notionPrompt").arg(notion)
    var fragile = fragileNames()
    if (fragile.length) p += " " + strings.t("ai.fragileContext").arg(fragile.join(", "))
    return p
  }

  readonly property color okColor: panel.accent

  function statusGlyph(st) {
    if (st === "ok") return G.check
    if (st === "fail") return G.close
    if (st === "warn" || st === "missing") return G.alert
    if (st === "info") return G.info
    return G.minus
  }
  function statusColor(st) {
    if (st === "ok") return panel.good
    if (st === "fail") return panel.bad
    if (st === "warn" || st === "missing") return panel.warn
    return panel.muted
  }
  function notionColor(st) {
    if (st === "fragile") return panel.bad
    if (st === "learning") return panel.warn
    if (st === "mastered") return panel.good
    return panel.muted
  }

  // Turns the backend's compact summary ("missing_flags:-Werror") into words.
  function summaryText(r) {
    var s = r.summary || ""
    if (!s) return r.status === "ok" ? strings.t("check.ok." + r.key, "") : (r.status === "skip" ? strings.t("check.skipped") : "")
    var parts = s.split(";")
    var out = []
    for (var i = 0; i < parts.length; i++) {
      var kv = parts[i].split(":")
      var k = kv[0], v = kv.slice(1).join(":")
      var t = strings.t("check.code." + k, "")
      if (k === "source") t = v.indexOf("subject@") === 0 ? strings.t("check.source.subject").arg(v.slice(8))
                                                          : strings.t("check.source." + v, "")
      else if (t) t = t.arg(v.replace(/,/g, ", "))
      else t = parts[i]
      if (t) out.push(t)
    }
    return out.join(" · ")
  }

  property string expanded: ""

  // ---- subject
  readonly property var subject: service && study.project ? service.subjectFor(study.project) : null
  property var pdfs: null
  property string pdfDir: ""
  property bool findingPdfs: false
  property string subjectMessage: ""
  property bool subjectError: false
  onProjectNameChanged: { pdfs = null; subjectMessage = "" }

  function intraSlug() {
    var list = service && service.intra && service.intra.projects ? service.intra.projects : []
    var want = projectName.toLowerCase().replace(/[-_]/g, "")
    for (var i = 0; i < list.length; i++)
      if (String(list[i].slug).replace(/[-_]/g, "") === want) return list[i].slug
    return subject && subject.slug ? subject.slug : projectName.toLowerCase()
  }
  function openIntraProject() {
    Qt.openUrlExternally("https://projects.intra.42.fr/projects/" + encodeURIComponent(intraSlug()))
  }
  function lookForPdfs() {
    findingPdfs = true
    subjectMessage = ""
    service.findSubjects(projectName, function(msg) {
      findingPdfs = false
      if (!msg.ok) { subjectError = true; subjectMessage = strings.t("subject.error." + msg.error.code, strings.t("subject.error.generic")); return }
      pdfDir = msg.result.dir
      pdfs = msg.result.pdfs
    })
  }
  property string forcePath: ""
  function importPdf(path) {
    var force = forcePath === path
    service.importSubject(path, study.project, function(msg) {
      if (!msg.ok && msg.error.code === "wrong_project") {
        forcePath = path
        subjectError = true
        subjectMessage = strings.t("subject.error.wrong_project").arg(projectName)
        return
      }
      forcePath = ""
      pdfs = null
      subjectError = !msg.ok
      subjectMessage = msg.ok
        ? strings.t("subject.imported").arg(msg.result.version || "?")
            .arg(msg.result.allowed ? msg.result.allowed.length : 0)
        : strings.t("subject.error." + msg.error.code, strings.t("subject.error.generic"))
    }, force)
  }
  property bool editingRoot: false

  // ==================================================== pre-evaluation
  Card {
    width: parent.width

    Item {
      width: parent.width
      height: Math.max(checkTitle.implicitHeight, rootButton.height)
      PanelSectionHeader {
        id: checkTitle
        anchors.verticalCenter: parent.verticalCenter
        text: page.strings.t("check.title")
      }
      PanelActionButton {
        id: rootButton
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        iconText: G.folder
        tooltipText: page.strings.t("check.changeRoot")
        onClicked: { page.editingRoot = !page.editingRoot; if (page.editingRoot) rootField.text = page.service.projectsRoot }
      }
    }

    PlainLabel {
      width: parent.width
      visible: !page.editingRoot
      color: panel.muted
      font.pixelSize: Style.font.caption
      text: page.strings.t("check.root").arg(page.service ? page.service.projectsRoot : "")
    }
    TextField {
      id: rootField
      width: parent.width
      visible: page.editingRoot
      placeholderText: "~/42"
      maximumLength: 512
      onAccepted: { page.service.setRoot(text.trim()); page.editingRoot = false }
    }

    Flow {
      width: parent.width
      spacing: Style.spacing.xs
      Repeater {
        model: page.service ? page.service.projects : []
        delegate: Button {
          required property var modelData
          text: modelData.name
          fontSize: Style.font.caption
          bordered: true
          selected: page.study.project === modelData.path
          opacity: modelData.make ? 1 : 0.5
          onClicked: page.service.setProject(modelData.path)
        }
      }
    }
    PlainLabel {
      width: parent.width
      visible: page.service && page.service.projects.length === 0
      color: panel.muted
      text: page.strings.t("check.noProjects")
    }

    // ---- the subject
    Rectangle {
      id: subjectBox
      width: parent.width
      visible: page.study.project !== ""
      height: subjectCol.implicitHeight + Style.spacing.lg * 2
      radius: Style.cornerRadius
      color: Qt.rgba(panel.fg.r, panel.fg.g, panel.fg.b, 0.04)
      border.width: 1
      border.color: page.subject && page.subject.outdated ? panel.warn
        : (page.subject ? Qt.rgba(panel.fg.r, panel.fg.g, panel.fg.b, 0.08) : panel.bad)

      Column {
        id: subjectCol
        x: Style.spacing.lg
        y: Style.spacing.lg
        width: parent.width - Style.spacing.lg * 2
        spacing: Style.spacing.sm

        Item {
          width: parent.width
          height: Math.max(subjectTitle.implicitHeight, subjectActions.height)
          PlainLabel {
            id: subjectTitle
            anchors.left: parent.left
            anchors.right: subjectActions.left
            anchors.verticalCenter: parent.verticalCenter
            wrapMode: Text.NoWrap
            elide: Text.ElideRight
            color: page.subject ? (page.subject.outdated ? panel.warn : panel.fg) : panel.bad
            text: page.subject
              ? (page.subject.outdated ? G.alert : G.check) + "  " + page.strings.t("subject.version").arg(page.subject.version || "?")
                  .arg(new Date(page.subject.importedAt).toLocaleDateString(panel.locale, "d MMM yyyy"))
              : G.alert + "  " + page.strings.t("subject.missing")
          }
          Row {
            id: subjectActions
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            PanelActionButton {
              visible: page.subject !== null
              iconText: G.openNew
              tooltipText: page.strings.t("subject.open")
              onClicked: page.service.openSubject(page.service.subjectKey(page.study.project))
            }
            PanelActionButton {
              iconText: G.download
              tooltipText: page.strings.t("subject.intraPage")
              onClicked: page.openIntraProject()
            }
          }
        }

        PlainLabel {
          width: parent.width
          color: panel.muted
          font.pixelSize: Style.font.caption
          text: !page.subject ? page.strings.t("subject.why")
            : (page.subject.outdated ? page.strings.t("subject.outdated")
               : (page.subject.allowed ? page.strings.t("subject.allowed").arg(page.subject.allowed.length)
                                       : page.strings.t("subject.noTable")))
        }

        Button {
          visible: !page.findingPdfs && page.pdfs === null
          bordered: true
          iconText: G.folder
          text: page.subject ? page.strings.t("subject.replace") : page.strings.t("subject.import")
          fontSize: Style.font.caption
          onClicked: page.lookForPdfs()
        }
        PlainLabel {
          visible: page.findingPdfs
          color: panel.muted
          font.pixelSize: Style.font.caption
          text: page.strings.t("subject.searching")
        }

        // PDFs found in Downloads
        Column {
          width: parent.width
          spacing: Style.spacing.xxs
          visible: page.pdfs !== null
          PlainLabel {
            width: parent.width
            color: panel.muted
            font.pixelSize: Style.font.caption
            text: page.pdfs && page.pdfs.length ? page.strings.t("subject.pick").arg(page.pdfDir)
                                                 : page.strings.t("subject.noneFound").arg(page.pdfDir)
          }
          Repeater {
            model: page.pdfs || []
            delegate: Button {
              required property var modelData
              width: parent.width
              leftAlign: true
              bordered: modelData.match
              fontSize: Style.font.caption
              iconText: modelData.match ? G.check : ""
              text: modelData.name + (modelData.version ? "  ·  v" + modelData.version : "")
                + (modelData.match ? "  ·  " + page.strings.t("subject.matches").arg(page.projectName) : "")
              onClicked: page.importPdf(modelData.path)
            }
          }
          Button {
            text: page.strings.t("subject.cancel")
            fontSize: Style.font.caption
            onClicked: page.pdfs = null
          }
        }
        PlainLabel {
          width: parent.width
          visible: page.subjectMessage !== ""
          color: page.subjectError ? panel.bad : panel.good
          font.pixelSize: Style.font.caption
          text: page.subjectMessage
        }
      }
    }

    Item {
      width: parent.width
      height: runButton.height
      visible: page.study.project !== ""
      Button {
        id: runButton
        bordered: true
        selected: !page.checking
        iconText: page.checking ? G.clock : G.play
        text: page.checking ? page.strings.t("check.running") : page.strings.t("check.run").arg(page.projectName)
        enabled: !page.checking
        onClicked: page.service.runCheck()
      }
      PlainLabel {
        anchors.left: runButton.right
        anchors.leftMargin: Style.spacing.md
        anchors.right: parent.right
        anchors.verticalCenter: runButton.verticalCenter
        color: panel.muted
        font.pixelSize: Style.font.caption
        text: page.strings.t("check.runHint")
      }
    }

    // memory test: optional, with the program's arguments
    Column {
      width: parent.width
      spacing: Style.spacing.xs
      visible: page.study.project !== ""
      SettingSwitch {
        label: page.strings.t("check.leaks")
        hint: page.strings.t("check.leaksHint")
        checked: page.study.leaks === true
        onToggled: page.service.setLeaks(page.study.leaks !== true)
      }
      TextField {
        width: parent.width
        visible: page.study.leaks === true
        placeholderText: page.strings.t("check.argsPlaceholder")
        text: page.study.args || ""
        maximumLength: 400
        onEditingFinished: page.service.setRunArgs(text)
      }
    }

    // results
    Column {
      width: parent.width
      spacing: Style.spacing.xs
      visible: page.report !== null && page.report.dir === page.study.project

      Repeater {
        model: page.report ? page.report.results : []
        delegate: Column {
          id: resRow
          required property var modelData
          width: parent.width
          spacing: Style.spacing.xxs
          readonly property bool open: page.expanded === modelData.key && modelData.detail !== ""

          Item {
            width: parent.width
            height: Math.max(resGlyph.implicitHeight, resText.implicitHeight) + Style.spacing.sm
            PlainLabel {
              id: resGlyph
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(18)
              text: page.statusGlyph(modelData.status)
              color: page.statusColor(modelData.status)
              font.pixelSize: Style.font.title
              wrapMode: Text.NoWrap
            }
            Column {
              id: resText
              anchors.left: resGlyph.right
              anchors.leftMargin: Style.spacing.md
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              PlainLabel {
                width: parent.width
                text: page.strings.t("check.name." + modelData.key) + (modelData.detail ? (resRow.open ? "  ▾" : "  ▸") : "")
                font.bold: modelData.status === "fail"
              }
              PlainLabel {
                width: parent.width
                visible: text !== ""
                color: modelData.status === "fail" ? panel.bad : panel.muted
                font.pixelSize: Style.font.caption
                text: page.summaryText(modelData)
              }
            }
            MouseArea {
              anchors.fill: parent
              enabled: modelData.detail !== ""
              cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
              onClicked: page.expanded = resRow.open ? "" : modelData.key
            }
          }
          Rectangle {
            visible: resRow.open
            width: parent.width
            height: detailText.implicitHeight + Style.spacing.md * 2
            color: Qt.rgba(panel.fg.r, panel.fg.g, panel.fg.b, 0.05)
            radius: Style.cornerRadius
            TextEdit {
              id: detailText
              x: Style.spacing.md
              y: Style.spacing.md
              width: parent.width - Style.spacing.md * 2
              text: modelData.detail.split("\n").slice(0, 14).join("\n")
              textFormat: TextEdit.PlainText
              readOnly: true
              selectByMouse: true
              wrapMode: TextEdit.Wrap
              color: panel.muted
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
            }
          }
        }
      }
      PlainLabel {
        width: parent.width
        color: panel.muted
        font.pixelSize: Style.font.caption
        text: page.strings.t("check.subjectRules")
      }
    }
    PlainLabel {
      width: parent.width
      visible: page.service && page.service.studyError !== ""
      color: panel.urgent
      text: page.strings.t("check.failed").arg(page.service ? page.service.studyError : "")
    }
  }

  // ==================================================== notion of the day
  Card {
    width: parent.width

    Item {
      width: parent.width
      height: cardTitle.implicitHeight
      PanelSectionHeader {
        id: cardTitle
        text: page.strings.t("cards.title")
      }
      PlainLabel {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        visible: page.card !== null
        color: panel.muted
        font.pixelSize: Style.font.caption
        wrapMode: Text.NoWrap
        text: (Math.min(page.index + 1, page.queue.length)) + " / " + page.queue.length
      }
    }

    // which decks
    Item {
      width: parent.width
      height: Math.max(deckSummary.implicitHeight, pickButton.height)
      PlainLabel {
        id: deckSummary
        anchors.left: parent.left
        anchors.right: pickButton.left
        anchors.rightMargin: Style.spacing.md
        anchors.verticalCenter: parent.verticalCenter
        color: panel.muted
        font.pixelSize: Style.font.caption
        wrapMode: Text.NoWrap
        elide: Text.ElideRight
        text: page.decks.length === 0 ? page.strings.t("decks.none")
          : (page.study.auto !== false ? page.strings.t("decks.autoTag") + " · " : "")
            + page.decks.map(function(d) { return d.title }).join(", ")
      }
      Button {
        id: pickButton
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        iconText: page.picking ? G.check : G.cards
        text: page.picking ? page.strings.t("decks.done") : page.strings.t("decks.edit")
        fontSize: Style.font.caption
        bordered: true
        selected: page.picking
        onClicked: page.picking = !page.picking
      }
    }

    DeckPicker {
      width: parent.width
      visible: page.picking
      panel: page.panel
      service: page.service
      allDecks: page.allDecks
      activeDecks: page.decks
      slugs: page.slugs
    }

    // the card
    Column {
      width: parent.width
      spacing: Style.spacing.md
      visible: page.card !== null && !page.picking

      PlainLabel {
        width: parent.width
        color: panel.accent
        font.pixelSize: Style.font.caption
        font.letterSpacing: 1
        text: page.card ? (page.card.notion + "  ·  " + page.card.deckTitle).toUpperCase() : ""
      }
      PlainLabel {
        width: parent.width
        text: page.card ? page.card.q : ""
        font.pixelSize: Style.font.subtitle
      }
      Button {
        visible: !page.revealed
        bordered: true
        iconText: G.eye
        text: page.strings.t("cards.reveal")
        onClicked: page.revealed = true
      }
      Rectangle {
        visible: page.revealed
        width: parent.width
        height: answerText.implicitHeight + Style.spacing.lg * 2
        color: Qt.rgba(panel.fg.r, panel.fg.g, panel.fg.b, 0.05)
        radius: Style.cornerRadius
        PlainLabel {
          id: answerText
          x: Style.spacing.lg
          y: Style.spacing.lg
          width: parent.width - Style.spacing.lg * 2
          text: page.card ? page.card.a : ""
        }
      }
      Row {
        id: rateRow
        visible: page.revealed
        width: parent.width
        spacing: Style.spacing.sm
        readonly property real cell: (width - spacing * 2) / 3
        Repeater {
          model: ["again", "hard", "easy"]
          delegate: Button {
            required property string modelData
            width: rateRow.cell
            bordered: true
            text: page.strings.t("cards." + modelData)
            onClicked: page.answer(modelData)
          }
        }
      }
      Button {
        visible: page.revealed
        iconText: G.robot
        text: page.strings.t("ai.deepen")
        fontSize: Style.font.caption
        onClicked: page.ai("tuteur-concepts", page.notionPrompt(page.card.notion))
      }
    }

    // done
    Column {
      width: parent.width
      spacing: Style.spacing.md
      visible: page.card === null && !page.picking

      PlainLabel {
        width: parent.width
        text: page.decks.length === 0 ? page.strings.t("decks.noneHint")
          : (page.queue.length > 0 ? page.strings.t("cards.done") : page.strings.t("cards.upToDate"))
      }
      Button {
        bordered: true
        visible: page.decks.length > 0
        iconText: G.cards
        text: page.strings.t("cards.more")
        onClicked: page.startSession()
      }
      Button {
        bordered: true
        visible: page.decks.length === 0
        iconText: G.cards
        text: page.strings.t("decks.edit")
        onClicked: page.picking = true
      }
    }

  }

  // ==================================================== your notions
  Card {
    width: parent.width

    PanelSectionHeader { text: page.strings.t("notions.title") }

    Flow {
      width: parent.width
      spacing: Style.spacing.xs
      Repeater {
        model: page.notionList
        delegate: Button {
          required property var modelData
          text: "● " + modelData.notion
          foreground: page.notionColor(modelData.status)
          fontSize: Style.font.caption
          bordered: true
          tooltipText: page.strings.t("notions.status." + modelData.status) + " · " + page.strings.t("notions.askTip")
          onClicked: page.ai("tuteur-concepts", page.notionPrompt(modelData.notion))
        }
      }
    }
    Row {
      spacing: Style.spacing.xl
      Repeater {
        model: ["fragile", "learning", "mastered", "new"]
        delegate: PlainLabel {
          required property string modelData
          text: page.strings.t("notions.status." + modelData)
          color: page.notionColor(modelData)
          font.pixelSize: Style.font.caption
          wrapMode: Text.NoWrap
        }
      }
    }
  }

  // ==================================================== exam
  Card {
    width: parent.width

    Item {
      width: parent.width
      height: Math.max(examTitle.implicitHeight, examButton.height)
      Column {
        id: examTitle
        anchors.left: parent.left
        anchors.right: examButton.left
        anchors.rightMargin: Style.spacing.md
        anchors.verticalCenter: parent.verticalCenter
        PanelSectionHeader { text: page.strings.t("exam.cardTitle") }
        PlainLabel {
          width: parent.width
          color: panel.muted
          font.pixelSize: Style.font.caption
          text: page.service && page.service.exam && page.service.exam.active
            ? page.strings.t("exam.inProgress").arg(page.service.exam.level).arg(page.service.exam.levels)
            : page.strings.t("exam.cardHint")
        }
      }
      Button {
        id: examButton
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        bordered: true
        iconText: G.timer
        text: page.service && page.service.exam && page.service.exam.active ? page.strings.t("exam.resume") : page.strings.t("exam.open")
        onClicked: panel.tab = "exam"
      }
    }
  }

  // ==================================================== AI
  Card {
    width: parent.width
    accentEdge: true

    PanelSectionHeader { text: G.robot + "  " + page.strings.t("ai.title") }
    PlainLabel {
      width: parent.width
      color: panel.muted
      text: page.strings.t("ai.why").arg(page.service ? page.service.aiCli : "claude")
    }
    Flow {
      width: parent.width
      spacing: Style.spacing.sm
      Button {
        bordered: true
        enabled: page.study.project !== ""
        text: page.strings.t("ai.mockEval")
        onClicked: page.ai("evaluateur", page.strings.t("ai.mockEvalPrompt").arg(page.projectName))
      }
      Button {
        bordered: true
        enabled: page.study.project !== ""
        text: page.strings.t("ai.bug")
        onClicked: page.ai("chasseur-bugs", page.strings.t("ai.bugPrompt").arg(page.projectName))
      }
      Button {
        bordered: true
        text: page.strings.t("ai.fragile")
        enabled: page.fragileNames().length > 0
        onClicked: page.ai("tuteur-concepts", page.strings.t("ai.fragilePrompt").arg(page.fragileNames().join(", ")))
      }
    }
    PlainLabel {
      width: parent.width
      visible: page.aiMessage !== ""
      color: panel.accent
      text: page.aiMessage
    }
  }
}
