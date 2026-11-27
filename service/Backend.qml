import QtQuick
import Quickshell.Io

// backend/compagnon42.py, spoken to as JSON lines over stdin/stdout. The
// client secret travels that way too, never on a command line. The helper
// is restarted with a growing delay if it dies.
Item {
  id: backend
  required property string pluginDir
  visible: false

  signal ready()

  property bool up: false
  property bool connected: false
  property bool connecting: false
  property bool syncing: false
  property string error: ""
  property var intra: null
  property var subjects: ({})

  property int nextId: 1
  property var callbacks: ({})

  function request(op, params, callback) {
    if (!helper.running) {
      if (callback) callback({ ok: false, error: { code: "backend_down", detail: "" } })
      return
    }
    var id = nextId++
    if (callback) callbacks[id] = callback
    helper.write(JSON.stringify({ id: id, op: op, params: params || {} }) + "\n")
  }

  function cancel() { if (helper.running) helper.write(JSON.stringify({ op: "cancel" }) + "\n") }

  function handleLine(line) {
    if (!line || line.length > 16 * 1024 * 1024) return
    var msg
    try { msg = JSON.parse(line) } catch (e) { return }
    if (!msg || typeof msg !== "object") return
    if (msg.event === "state" && msg.state && typeof msg.state === "object") {
      var st = msg.state
      backend.connected = st.connected === true
      backend.connecting = st.connecting === true
      backend.syncing = st.syncing === true
      backend.error = String(st.error || "")
      backend.intra = st.data && typeof st.data === "object" ? st.data : null
      backend.subjects = st.subjects && typeof st.subjects === "object" ? st.subjects : ({})
    } else if (msg.id !== undefined && callbacks[msg.id]) {
      var cb = callbacks[msg.id]
      delete callbacks[msg.id]
      try { cb(msg) } catch (e2) { console.warn("42-compagnon: callback failed", e2) }
    }
  }

  property int restartDelay: 1000
  property bool destroying: false

  Process {
    id: helper
    command: ["python3", "-I", "-B", backend.pluginDir + "/backend/compagnon42.py", "serve"]
    stdinEnabled: true
    running: false
    stdout: SplitParser {
      splitMarker: "\n"
      onRead: function(line) { backend.handleLine(line) }
    }
    stderr: SplitParser {
      splitMarker: "\n"
      onRead: function(line) { console.warn("42-compagnon helper:", String(line).slice(0, 500)) }
    }
    onRunningChanged: {
      backend.up = running
      if (running) { backend.restartDelay = 1000; Qt.callLater(backend.ready); return }
      var pending = backend.callbacks
      backend.callbacks = ({})
      for (var id in pending) {
        try { pending[id]({ ok: false, error: { code: "backend_down", detail: "" } }) } catch (e) {}
      }
      if (backend.destroying) return
      restart.interval = backend.restartDelay
      backend.restartDelay = Math.min(60000, backend.restartDelay * 2)
      restart.start()
    }
  }

  Timer {
    id: restart
    onTriggered: if (!backend.destroying) helper.running = true
  }

  Component.onCompleted: helper.running = true
  Component.onDestruction: {
    backend.destroying = true
    restart.stop()
    helper.running = false
  }
}
