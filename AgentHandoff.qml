import QtQuick
import Quickshell.Io

// Only the user's click starts this local write. Snapshot text goes to the
// helper on stdin, never in a command line, clipboard prompt, or agent call.
Item {
  id: root
  visible: false

  property bool available: false
  property bool stale: false
  property var notifications: []
  property var failingPullRequests: []
  property var failedRuns: []
  property var textFor: function(key, fallback) { return fallback }
  property string phase: "idle"
  property string payload: ""
  readonly property bool running: writer.running
  readonly property bool hasItems: available && notifications.length + failingPullRequests.length + failedRuns.length > 0
  readonly property bool canPrepare: hasItems && !running
  readonly property bool failed: phase === "error"
  readonly property int rowLimit: 20
  readonly property string tooltipText: hasItems ? textFor("agent.button", "Ask agent · copy a prompt")
    : textFor("agent.empty", "No tracked items to hand off")
  readonly property string status: {
    if (phase === "writing") return textFor("agent.writing", "Preparing the local attention report…")
    if (phase === "copied") return textFor("agent.copied", "Prompt copied. Paste it into your agent when ready.")
    if (phase === "error") return textFor("agent.error", "Could not prepare the report or copy its prompt. Check wl-copy and try again.")
    return ""
  }

  function bounded(value, limit) {
    return typeof value === "string" ? value.slice(0, limit).replace(/[\uD800-\uDBFF]$/, "") : ""
  }

  function group(items) {
    return {total: items.length, items: items.slice(0, rowLimit).filter(function(item) { return item && typeof item === "object" }).map(function(item) {
      return {
        id: bounded(String(item.id || ""), 100),
        title: bounded(item.name || item.title, 240),
        repository: bounded(item.repository, 120),
        status: bounded(item.checks || item.conclusion, 32),
        url: typeof item.url === "string" && item.url.length <= 320 ? item.url : ""
      }
    })}
  }

  function prepare() {
    if (!canPrepare) return false
    statusTimer.stop()
    payload = JSON.stringify({stale: stale, notifications: group(notifications),
      pullRequests: group(failingPullRequests), workflowFailures: group(failedRuns)})
    phase = "writing"
    writer.stdinEnabled = true
    writer.command = [decodeURIComponent(Qt.resolvedUrl("omarchy-github-ask-agent").toString().replace(/^file:\/\//, ""))]
    writer.running = true
    return true
  }

  Process {
    id: writer
    onStarted: {
      write(root.payload)
      stdinEnabled = false
      root.payload = ""
    }
    onExited: function(exitCode) {
      root.payload = ""
      root.phase = exitCode === 0 ? "copied" : "error"
      statusTimer.restart()
    }
  }

  Timer { id: statusTimer; interval: 6000; onTriggered: root.phase = "idle" }
}
