import QtQuick
import QtTest
import Quickshell.Io as QsIo
import "../.."

TestCase {
  name: "AgentHandoff"

  Component { id: panelComponent; Panel {} }

  function loadPanel() {
    var panel = createTemporaryObject(panelComponent, null)
    verify(panel !== null)
    panel.bar = {foreground: "#ffffff", urgent: "#ff0000", fontFamily: "sans-serif"}
    panel.settings = {}
    wait(0)
    return panel
  }

  function fetchProcess() {
    return QsIo.ProcessRegistry.processes.find(function(process) { return process.command.indexOf("--repository-scope") !== -1 })
  }

  function handoffProcess() {
    return QsIo.ProcessRegistry.processes.find(function(process) {
      return String(process.command[0] || "").endsWith("/omarchy-github-ask-agent")
    })
  }

  function test_click_hands_off_only_the_unresolved_snapshot_on_stdin() {
    var panel = loadPanel()
    var button = findChild(panel, "githubAskAgent")
    var status = findChild(panel, "githubAgentStatus")
    verify(button !== null && status !== null)
    verify(!button.enabled)

    findChild(panel, "failureDismissalFile").storedFiles = {
      "/test-state/omarchy-github/dismissed-123.json": JSON.stringify({accountId: "123", keys: ["run:11:1", "pr:muted:sha"]})
    }
    var title = "Review\n```\u202e Untrusted"
    var fetch = fetchProcess()
    fetch.complete(0, JSON.stringify({state: "ready", login: "octocat", accountId: "123", fetchedAt: "2026-01-01T00:00:00Z",
      notifications: [{id: "101", title: title, url: "https://github.com/notifications", comments: "not requested"}],
      myPullRequests: [
        {id: "keep", title: "Red check", checks: "FAILURE", url: "https://github.com/octocat/hello/pull/7"},
        {id: "draft", title: "Draft", checks: "FAILURE", draft: true, url: "https://github.com/octocat/hello/pull/8"},
        {id: "muted", title: "Muted", checks: "FAILURE", dismissalKey: "pr:muted:sha", url: "https://github.com/octocat/hello/pull/9"}
      ],
      failedActions: [
        {id: 12, name: "Workflow", conclusion: "failure", url: "https://github.com/octocat/hello/actions/runs/12", log: "not requested"},
        {id: 11, name: "Dismissed", conclusion: "failure", dismissalKey: "run:11:1", url: "https://github.com/octocat/hello/actions/runs/11"}
      ], hiddenFailedActionsCount: 3}), "")
    verify(button.enabled)
    verify(!handoffProcess())
    button.clicked()
    var writer = handoffProcess()
    verify(writer && writer.running && writer.stdinEnabled)
    compare(writer.command.length, 1)
    verify(!button.enabled)
    verify(!fetch.running)
    writer.started()
    verify(!writer.stdinEnabled)
    var data = JSON.parse(writer.inputWritten)
    compare(data.notifications.total, 1)
    compare(data.notifications.items[0].title, title) // the report helper owns sanitization
    compare(data.notifications.items[0].comments, undefined)
    compare(data.pullRequests.items.map(function(row) { return row.id }), ["keep"])
    compare(data.workflowFailures.items.map(function(row) { return row.id }), ["12"])
    compare(data.workflowFailures.items[0].log, undefined)
    writer.complete(0, "", "")
    verify(button.enabled)
    verify(status.text.indexOf("Prompt copied") === 0)
    verify(!fetch.running)

    button.clicked()
    writer.started()
    writer.complete(1, "", "")
    verify(button.enabled)
    verify(status.text.indexOf("Could not") === 0)
  }

  function test_no_tracked_items_means_no_handoff() {
    var panel = loadPanel()
    fetchProcess().complete(0, '{"state":"ready","login":"octocat","fetchedAt":"2026-01-01T00:00:00Z"}', "")
    var button = findChild(panel, "githubAskAgent")
    verify(!button.enabled)
    button.clicked()
    verify(!handoffProcess())
  }
}
