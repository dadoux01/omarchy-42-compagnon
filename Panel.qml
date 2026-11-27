import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "components"
import "pages"
import "components/Glyphs.js" as G
import "Model.js" as Model

// The 42 Compagnon popup, two tabs:
//   Focus      the timer, a word for the moment, your 42 landmark, the week
//              and the daily check-in (pages/FocusPage.qml)
//   Agenda 42  intra events, evaluations and exams as a calendar, or the
//              account connection form (pages/AgendaPage.qml)
//
// Tone rules, on purpose: no streaks to break, no red numbers, no "you
// failed". Time stopped early still counts. Help is always one click away,
// and shown unasked only when recent check-ins have been low.
Panel {
  id: root
  moduleName: "42-compagnon"
  ipcTarget: "42-compagnon-panel"
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null
  property var service: null
  readonly property var barIdentity: hostWidget || root

  Strings { id: translations; directory: Qt.resolvedUrl("i18n"); forceEnglish: root.service ? root.service.demo : false }
  readonly property alias strings: translations

  readonly property color fg: Commons.Color.foreground
  readonly property color accent: Commons.Color.accent
  readonly property color muted: Commons.Color.muted
  readonly property color urgent: Commons.Color.urgent
  readonly property color bg: Commons.Color.background

  // Status colours from the theme's palette (colors.toml), so "mastered" is
  // green and "fragile" red even when accent and urgent are the same red.
  property var palette: ({})
  readonly property color good: palette.green || "#6abb7d"
  readonly property color bad: palette.red || "#ec2957"
  readonly property color warn: palette.yellow || "#e9d297"

  FileView {
    path: Commons.Color.currentThemePath + "/colors.toml"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      var out = {}
      var lines = String(text()).split("\n")
      for (var i = 0; i < lines.length; i++) {
        var m = lines[i].match(/^\s*(red|green|yellow)\s*=\s*"(#[0-9a-fA-F]{6})"/)
        if (m) out[m[1]] = m[2]
      }
      root.palette = out
    }
  }
  readonly property var locale: service && service.demo ? Qt.locale("en_US") : Qt.locale(Commons.I18n.formatLocale)
  readonly property bool use24h: !/a/i.test(locale.timeFormat(Locale.ShortFormat))

  property string tab: "focus"
  // The welcome steps come first, until they are done once.
  readonly property bool onboarded: service && service.loaded ? service.store.onboarded === true : true

  // Where the card is on screen, for the screenshot script (see Service.panelRect).
  // One panel per monitor: only the open one reports, and only the one that
  // reported clears.
  function reportRect() {
    if (!service) return
    if (!root.opened) {
      if (service.panelOwner === root) { service.panelRect = ""; service.panelOwner = null }
      return
    }
    service.panelOwner = root
    var r = panel.cardTarget
    var sc = panel.screen
    service.panelRect = JSON.stringify({ x: Math.round((sc ? sc.x : 0) + r.x), y: Math.round((sc ? sc.y : 0) + r.y),
                                         w: Math.round(r.width), h: Math.round(r.height) })
  }
  readonly property string shownTab: onboarded ? tab : "welcome"
  property bool showHelp: false
  property bool showStuckTip: false
  onOpenedChanged: {
    if (!opened) { showHelp = false; showStuckTip = false }
    Qt.callLater(reportRect)
  }

  // ------------------------------------------------------------ shared helpers

  readonly property double now: service ? service.now : Date.now()
  readonly property var intra: service ? service.intra : null

  function duration(minutes) {
    var hm = Model.hoursMinutes(minutes)
    if (hm[0] === 0) return strings.t("time.minutes").arg(hm[1])
    if (hm[1] === 0) return strings.t("time.hours").arg(hm[0])
    return strings.t("time.hoursMinutes").arg(hm[0]).arg(hm[1] < 10 ? "0" + hm[1] : hm[1])
  }

  function timeText(ms) {
    return new Date(ms).toLocaleTimeString(locale, use24h ? "HH:mm" : "h:mm AP")
  }

  // "aujourd'hui 14:00", "demain 10:30", "lundi 1 déc. 9:00"
  function whenText(ms) {
    var day = Model.startOfDay(ms)
    var today = Model.startOfDay(now)
    var prefix
    if (day === today) prefix = strings.t("when.today")
    else if (day === Model.addDays(today, 1)) prefix = strings.t("when.tomorrow")
    else prefix = new Date(ms).toLocaleDateString(locale, "dddd d MMM")
    return prefix + " " + timeText(ms)
  }

  function copyText(t) { Quickshell.execDetached(["wl-copy", "--", String(t)]) }

  // ------------------------------------------------------------ the popup

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    centerOnBar: false
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(400))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)
    onCardTargetChanged: Qt.callLater(root.reportRect)

    content: PanelKeyCatcher {
      id: keys
      implicitHeight: Math.min(body.implicitHeight, Style.space(940))
      anchors.fill: parent

      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onActivateRequested: if (root.shownTab === "focus" && focusLoader.item) focusLoader.item.primaryAction()
      onTextKey: function(t) {
        if (t === "f") root.tab = "focus"
        else if (t === "a") root.tab = "agenda"
        else if (t === "e") root.tab = "study"
        else if (root.shownTab === "focus" && focusLoader.item) focusLoader.item.textKey(t)
      }

      Flickable {
        id: scroller
        anchors.fill: parent
        contentWidth: width
        contentHeight: body.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        Column {
          id: body
          width: scroller.width
          spacing: Style.spacing.xxxl

          // ---------------------------------------------------- header + tabs
          Item {
            width: parent.width
            height: tabs.height

            Row {
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.spacing.sm
              PlainLabel {
                anchors.verticalCenter: parent.verticalCenter
                text: "42"
                color: root.accent
                font.pixelSize: Style.font.heading
                font.bold: true
                wrapMode: Text.NoWrap
              }
              PlainLabel {
                anchors.verticalCenter: parent.verticalCenter
                text: root.strings.t("header.companion")
                color: root.muted
                font.pixelSize: Style.font.caption
                font.letterSpacing: 1
                wrapMode: Text.NoWrap
              }
            }

            PanelActionButton {
              id: gear
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              visible: root.shownTab !== "welcome"
              iconText: "\u{F0493}"
              tooltipText: root.strings.t("settings.title")
              foreground: root.shownTab === "settings" ? root.accent : root.fg
              onClicked: root.tab = root.tab === "settings" ? "focus" : "settings"
            }

            // Segmented tabs.
            Rectangle {
              id: tabs
              visible: root.shownTab !== "welcome"
              anchors.right: gear.left
              anchors.rightMargin: Style.spacing.xs
              width: tabRow.width + Style.space(4)
              height: tabRow.height + Style.space(4)
              radius: Style.cornerRadius
              color: Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.05)
              border.width: 1
              border.color: Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.07)
              Row {
                id: tabRow
                anchors.centerIn: parent
                Button {
                  iconText: G.timer
                  text: root.strings.t("tab.focus")
                  selected: root.shownTab === "focus"
                  onClicked: root.tab = "focus"
                }
                Button {
                  iconText: G.school
                  text: root.strings.t("tab.study")
                  selected: root.shownTab === "study" || root.shownTab === "exam"
                  onClicked: root.tab = "study"
                }
                Button {
                  iconText: G.calendar
                  text: root.strings.t("tab.agenda")
                  selected: root.shownTab === "agenda"
                  onClicked: root.tab = "agenda"
                }
              }
            }
          }

          Loader {
            id: focusLoader
            width: parent.width
            active: true
            visible: root.shownTab === "focus"
            sourceComponent: FocusPage { panel: root; width: focusLoader.width }
          }
          Loader {
            id: welcomeLoader
            width: parent.width
            active: root.shownTab === "welcome"
            visible: active
            sourceComponent: WelcomePage { panel: root; width: welcomeLoader.width }
          }
          Loader {
            id: settingsLoader
            width: parent.width
            active: root.shownTab === "settings"
            visible: active
            sourceComponent: SettingsPage { panel: root; width: settingsLoader.width }
          }
          Loader {
            id: examLoader
            width: parent.width
            active: root.shownTab === "exam"
            visible: active
            sourceComponent: ExamPage { panel: root; width: examLoader.width }
          }
          Loader {
            id: studyLoader
            width: parent.width
            active: root.shownTab === "study"
            visible: active
            sourceComponent: StudyPage { panel: root; width: studyLoader.width }
          }
          Loader {
            id: agendaLoader
            width: parent.width
            active: root.shownTab === "agenda"
            visible: active
            sourceComponent: AgendaPage { panel: root; width: agendaLoader.width }
          }

          // ---------------------------------------------------- help
          Card {
            width: parent.width
            visible: root.showHelp
            accentEdge: true
            edgeColor: root.accent

            Item {
              width: parent.width
              height: helpTitle.implicitHeight
              PanelSectionHeader {
                id: helpTitle
                text: G.lifebuoy + "  " + root.strings.t("help.title")
              }
              PanelActionButton {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                iconText: "\u{F0156}"
                tooltipText: root.strings.t("help.hide")
                onClicked: root.showHelp = false
              }
            }
            Repeater {
              model: 4
              delegate: PlainLabel {
                required property int index
                width: parent.width
                text: root.strings.t("help." + (index + 1), "")
                visible: text !== ""
              }
            }
          }

          Item {
            width: parent.width
            height: helpLink.height
            PlainLabel {
              anchors.left: parent.left
              anchors.right: helpLink.left
              anchors.verticalCenter: parent.verticalCenter
              text: root.strings.t("footer.private")
              color: root.muted
              font.pixelSize: Style.font.caption
              elide: Text.ElideRight
              wrapMode: Text.NoWrap
            }
            Button {
              id: helpLink
              anchors.right: parent.right
              visible: !root.showHelp
              iconText: G.lifebuoy
              text: root.strings.t("help.link")
              fontSize: Style.font.caption
              onClicked: root.showHelp = true
            }
          }
        }
      }
    }
  }
}
