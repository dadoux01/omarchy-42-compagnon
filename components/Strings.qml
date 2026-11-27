import QtQuick
import Quickshell.Io
import qs.Commons as Commons

// The plugin's strings: Omarchy's language by default (Commons.Translations),
// or English when `forceEnglish` is on (the demo, for screenshots).
Item {
  id: root
  property var directory: ""
  property bool forceEnglish: false
  visible: false

  Commons.Translations { id: tr; directory: root.directory }

  readonly property string directoryPath: String(directory).replace(/^file:\/\//, "").replace(/\/+$/, "")
  property var english: ({})
  FileView {
    path: root.directoryPath ? root.directoryPath + "/en.json" : ""
    printErrors: false
    watchChanges: true
    onFileChanged: reload()
    onLoaded: {
      try { root.english = JSON.parse(text()) } catch (e) { root.english = ({}) }
    }
  }

  readonly property var strings: forceEnglish ? english : tr.strings
  readonly property string language: forceEnglish ? "en" : tr.language

  function t(key, fallback) {
    if (!forceEnglish) return tr.t(key, fallback)
    var v = english[key]
    if (typeof v === "string") return v
    return fallback !== undefined ? fallback : key
  }

  function tn(key, count, fallback) {
    if (!forceEnglish) return tr.tn(key, count, fallback)
    var v = english[key]
    if (v && typeof v === "object") return Number(count) === 1 ? (v.one || v.other || key) : (v.other || key)
    if (typeof v === "string") return v
    return fallback !== undefined ? fallback : key
  }
}
