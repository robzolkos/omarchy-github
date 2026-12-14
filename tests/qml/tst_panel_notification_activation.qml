import QtQuick
import QtTest
import Quickshell as Qs
import Quickshell.Io as QsIo
import qs.Commons as Commons
import "../.."

TestCase {
  name: "PanelNotificationActivation"

  property var panel: null

  Component {
    id: panelComponent
    Panel {}
  }

  function markCalls() {
    var calls = []
    for (var i = 0; i < QsIo.ProcessRegistry.processes.length; i++) {
      var command = QsIo.ProcessRegistry.processes[i].command
      if (command.indexOf("--mark-notification-read") !== -1) calls.push(command)
    }
    return calls
  }

  function fetchProcess() {
    for (var i = 0; i < QsIo.ProcessRegistry.processes.length; i++) {
      var process = QsIo.ProcessRegistry.processes[i]
      if (process.command.indexOf("--repository-scope") !== -1) return process
    }
    return null
  }

  function injectHostSettings(value) {
    panel.bar = { foreground: "#ffffff", urgent: "#ff0000", fontFamily: "sans-serif" }
    panel.settings = value || {}
    wait(0)
  }

  function init() {
    Commons.Util.reset()
    Qs.Quickshell.reset()
  }

  function cleanup() {
    if (panel) panel.destroy()
    panel = null
    wait(0)
  }

  function test_initial_refresh_waits_for_host_settings() {
    panel = panelComponent.createObject(this)
    verify(panel !== null)
    wait(0)
    compare(fetchProcess(), null)

    // The real bar loader injects these properties in this order.
    injectHostSettings({
      repositoryScope: "Owned and organizations",
      includeForks: true,
      includeContributions: false,
      actionScanBehavior: "Off"
    })

    var process = fetchProcess()
    verify(process !== null)
    var command = process.command
    compare(command[command.indexOf("--repository-scope") + 1], "organizations")
    compare(command[command.indexOf("--include-forks") + 1], "true")
    compare(command[command.indexOf("--include-contributions") + 1], "false")
    compare(command[command.indexOf("--action-scan") + 1], "off")
  }

  function finishReady(process) {
    verify(process !== null && process.running)
    process.complete(0, '{"state":"ready","fetchedAt":"2026-01-01T00:00:00Z"}', "")
  }

  function test_reopening_panel_uses_configured_refresh_interval() {
    panel = panelComponent.createObject(this)
    verify(panel !== null)
    injectHostSettings({refreshIntervalSec: 900})
    var process = fetchProcess()
    finishReady(process)

    panel.open()
    finishReady(process)
    panel.close()
    panel.open()

    verify(process.running)
    verify(process.command.indexOf("--automatic") !== -1, "Reopening forced a refresh")
    var interval = process.command.indexOf("--refresh-interval")
    verify(interval !== -1)
    compare(process.command[interval + 1], "900")
  }

  function test_repository_filter_changes_refresh_open_panel() {
    panel = panelComponent.createObject(this)
    verify(panel !== null)
    injectHostSettings({})
    var process = fetchProcess()
    finishReady(process)
    panel.open()
    finishReady(process)

    panel.persistSettings({linkBehavior: "Browser tab"})
    wait(0)
    verify(!process.running, "Changing link behavior should not refresh GitHub data")

    panel.persistSettings({repositoryScope: "Owned and organizations", includeArchived: true, includeForks: true})
    tryCompare(process, "running", true)
    var command = process.command
    verify(command.indexOf("--automatic") !== -1)
    compare(command[command.indexOf("--repository-scope") + 1], "organizations")
    compare(command[command.indexOf("--include-archived") + 1], "true")
    compare(command[command.indexOf("--include-forks") + 1], "true")
    finishReady(process)
    wait(0)
    verify(!process.running, "One settings update should not queue a second refresh")
  }

  function test_failed_actions_explain_hidden_runs_when_no_rows_remain() {
    panel = panelComponent.createObject(null)
    verify(panel !== null)
    injectHostSettings({})
    var process = fetchProcess()
    finishReady(process)
    panel.open()
    var section = findChild(panel, "recentFailedActions")
    verify(section !== null)
    var note = findChild(section, "dashboardSectionNote")
    verify(note !== null)
    verify(!section.visible)

    process.complete(0, '{"state":"ready","failedActions":[],"hiddenFailedActionsCount":5}', "")
    compare(section.count, 0)
    verify(section.visible)
    verify(note.visible)
    compare(note.text, "5 hidden · a later run passed")

    var remaining = [{id: 17, name: "CI", repository: "octocat/hello", conclusion: "failure", url: "https://github.com/octocat/hello/actions/runs/17"}]
    panel.close()
    panel.open()
    process.complete(0, JSON.stringify({state: "ready", failedActions: remaining, hiddenFailedActionsCount: 5}), "")
    compare(section.count, 1)
    verify(note.visible)

    panel.close()
    panel.open()
    process.complete(0, JSON.stringify({state: "ready", failedActions: remaining}), "")
    compare(section.count, 1)
    verify(section.visible)
    verify(!note.visible) // older cached snapshots don't carry the hidden count
  }

  function test_notification_activation_obeys_url_policy_data() {
    return [
      { tag: "browser", behavior: "Browser tab", browserCount: 1, webAppCount: 0 },
      { tag: "web-app", behavior: "Web app window", browserCount: 0, webAppCount: 1 }
    ]
  }

  function test_notification_activation_obeys_url_policy(data) {
    panel = panelComponent.createObject(this)
    verify(panel !== null)
    injectHostSettings({ linkBehavior: data.behavior })
    var process = fetchProcess()
    if (process && process.running)
      process.complete(0, '{"state":"ready","notifications":[],"reviewRequests":[],"assignedIssues":[],"myPullRequests":[],"actions":[],"failedActions":[],"repositories":[],"warnings":[],"contributions":{"total":0,"days":[]}}', "")

    panel.openRow("notification", "123", "https://github.com@evil.example/octocat")
    compare(Commons.Util.execCalls.length, 0)
    compare(Qs.Quickshell.execCalls.length, 0)
    compare(markCalls().length, 0)
    compare(panel.closeCalls, 0)

    panel.openRow("notification", "123", "https://github.com/octocat/hello/issues/1")
    compare(Commons.Util.execCalls.length, data.browserCount)
    compare(Qs.Quickshell.execCalls.length, data.webAppCount)
    compare(markCalls().length, 1)
    compare(panel.closeCalls, 1)
  }

  function test_rate_limit_reset_is_visible_without_remaining_quota() {
    panel = panelComponent.createObject(null)
    verify(panel !== null)
    injectHostSettings({})
    panel.open()
    var process = fetchProcess()
    verify(process !== null)
    process.complete(0, '{"state":"rate-limited","message":"GitHub API rate limit reached.","notifications":[],"reviewRequests":[],"assignedIssues":[],"myPullRequests":[],"actions":[],"failedActions":[],"repositories":[],"warnings":[],"contributions":{"total":0,"days":[]},"rateLimit":{"resetAt":"2030-01-01T00:00:00Z"}}', "")

    var status = findChild(panel, "rateLimitStatusText")
    verify(status !== null)
    compare(status.visible, true)
    compare(status.text, "GitHub API rate limit reached. Reset: 2030-01-01T00:00:00Z")
  }
}
