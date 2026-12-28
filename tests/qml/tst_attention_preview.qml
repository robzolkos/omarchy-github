import QtQuick
import QtTest
import Quickshell.Io as QsIo
import "../.."

TestCase {
  name: "AttentionPreview"

  Component { id: panelComponent; Panel {} }

  function loadPanel() {
    var panel = createTemporaryObject(panelComponent, null)
    verify(panel !== null)
    var tooltipEvents = []
    panel.bar = {foreground: "#ffffff", urgent: "#ff0000", fontFamily: "sans-serif", events: tooltipEvents,
      showTooltip: function(target, text) { tooltipEvents.push(text) },
      hideTooltip: function(target) { tooltipEvents.push("") }}
    panel.settings = {}
    wait(0)
    return panel
  }

  function fetchProcess() {
    return QsIo.ProcessRegistry.processes.find(function(process) {
      return process.command.indexOf("--repository-scope") !== -1
    })
  }

  function test_preview_uses_the_snapshot_and_keeps_hover_passive() {
    var panel = loadPanel()
    var preview = findChild(panel, "githubAttentionPreview")
    var icon = findChild(panel, "githubBarButton")
    verify(preview !== null && icon !== null)
    verify(!preview.available)

    var disk = findChild(panel, "failureDismissalFile")
    disk.storedFiles = {
      "/test-state/omarchy-github/dismissed-123.json": JSON.stringify({accountId: "123", keys: ["run:11:1", "pr:muted:sha"]})
    }
    var snapshot = JSON.stringify({state: "ready", login: "octocat", accountId: "123", fetchedAt: "2026-01-01T00:00:00Z",
      notifications: Array.from({length: 6}, function(_, i) {
        return {id: String(i), title: "Notification " + i, url: "https://github.com/notifications"}
      }),
      myPullRequests: [
        {id: "keep", title: "Needs work", checks: "FAILURE", url: "https://github.com/octocat/hello/pull/7"},
        {id: "draft", title: "Draft", draft: true, checks: "FAILURE", url: "https://github.com/octocat/hello/pull/8"},
        {id: "passed", title: "Passing", checks: "SUCCESS", url: "https://github.com/octocat/hello/pull/9"},
        {id: "muted", title: "Muted", checks: "ERROR", dismissalKey: "pr:muted:sha", url: "https://github.com/octocat/hello/pull/10"}
      ],
      failedActions: [
        {id: 12, name: "Unresolved workflow", repository: "octocat/hello", dismissalKey: "run:12:1", url: "https://github.com/octocat/hello/actions/runs/12"},
        {id: 11, name: "Dismissed workflow", repository: "octocat/hello", dismissalKey: "run:11:1", url: "https://github.com/octocat/hello/actions/runs/11"}
      ], hiddenFailedActionsCount: 3})
    var process = fetchProcess()
    process.complete(0, snapshot, "")

    compare(preview.count, 8)
    compare(preview.rows.map(function(row) { return row.title }),
            ["Notification 0", "Needs work", "Unresolved workflow", "Notification 1", "Notification 2"])
    verify(icon.tooltipText.indexOf("+3 more") !== -1)
    verify(icon.tooltipText.indexOf("Unread: 6 · Reviews: 0\nRed PRs: 1 · Failed runs: 1") !== -1)
    icon.tooltipHovered = true
    wait(0)
    verify(!process.running, "hover should not refresh GitHub")
    verify(!panel.opened)

    icon.pressed(Qt.LeftButton)
    verify(panel.opened)
    compare(icon.tooltipText, "")
    compare(panel.bar.events, [""])
    verify(process.running, "click should still open the dashboard on the cache-aware path")
    verify(process.command.indexOf("--automatic") !== -1)
    process.complete(0, '{"state":"rate-limited","preserveDashboard":true}', "")
    verify(preview.stale)
    panel.close()
    verify(icon.tooltipText.indexOf("Cached") === 0)
    compare(panel.bar.events[1], icon.tooltipText)
    compare(preview.count, 8)
    verify(!process.running)
  }

  function test_untrusted_titles_are_bounded_and_cannot_create_rows_or_markup() {
    var panel = loadPanel()
    var preview = findChild(panel, "githubAttentionPreview")
    var process = fetchProcess()
    process.complete(0, JSON.stringify({state: "ready", login: "octocat", fetchedAt: "2026-01-01T00:00:00Z",
      notifications: [
        {id: "1", title: "One\nTwo\u202e <img src='https://example.invalid/'>", repository: "owner/%2", url: "https://github.com/notifications"},
        {id: "2", title: "x".repeat(500), url: "https://github.com/notifications"}
      ]}), "")
    compare(preview.rows.length, 2)
    compare(preview.rows[0].title, "One Two ‹img src='https://example.invalid/'›")
    compare(preview.rows[1].title.length, 180)
    verify(preview.rowText(preview.rows[0]).indexOf("owner/%2 — One Two") !== -1)
    verify(preview.text.indexOf("<img") === -1)
    verify(preview.text.indexOf("\u202e") === -1)
    compare(preview.text.split("\n").length, 6)
  }

  function test_a_review_request_alone_is_explained() {
    var panel = loadPanel()
    fetchProcess().complete(0, JSON.stringify({state: "ready", login: "octocat", fetchedAt: "2026-01-01T00:00:00Z",
      reviewRequests: [{id: 1, title: "Please look", repository: "octocat/hello"}]}), "")
    var preview = findChild(panel, "githubAttentionPreview")
    compare(preview.text.split("\n").slice(0, 2), ["1 item needs attention", "Review request · octocat/hello — Please look"])
  }

  function test_no_snapshot_doesnt_claim_to_be_caught_up() {
    var panel = loadPanel()
    var preview = findChild(panel, "githubAttentionPreview")
    var process = fetchProcess()
    process.complete(0, '{"state":"logged-out","fetchedAt":"2026-01-01T00:00:00Z"}', "")
    verify(!preview.available)
    compare(preview.rows.length, 0)
    verify(preview.text.indexOf("Open GitHub") === 0)
    panel.open()
    process.complete(0, '{"state":"ready","login":"octocat","fetchedAt":"2026-01-01T00:00:00Z"}', "")
    verify(preview.available)
    compare(preview.count, 0)
    verify(preview.text.indexOf("No unread notifications") === 0)
  }
}
