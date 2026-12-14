import QtQuick
import QtTest
import Quickshell as Qs
import Quickshell.Io as QsIo
import qs.Commons as Commons
import "../.."

TestCase {
  name: "RepositoryLinks"

  readonly property string repoUrl: "https://github.com/octocat/hello"
  readonly property string commit: "0123456789abcdef0123456789abcdef01234567"

  Component { id: panelComponent; Panel {} }

  function init() {
    Commons.Util.reset()
    Qs.Quickshell.reset()
  }

  function loadPanel() {
    var panel = createTemporaryObject(panelComponent, null)
    verify(panel !== null)
    panel.bar = {foreground: "#ffffff", urgent: "#ff0000", fontFamily: "sans-serif"}
    panel.settings = {linkBehavior: "Browser tab"}
    wait(0)
    var fetch = QsIo.ProcessRegistry.processes.find(function(process) {
      return process.command.indexOf("--repository-scope") !== -1
    })
    verify(fetch && fetch.running)
    fetch.complete(0, JSON.stringify({state: "ready",
      assignedIssues: [{id: "1", title: "Issue", repository: "octocat/hello", url: repoUrl + "/issues/1"}],
      repositories: [
        {nameWithOwner: "octocat/hello", url: repoUrl, defaultBranch: "release/preview#1%", latestCommit: commit, stars: 1},
        {nameWithOwner: "octocat/empty", url: "https://github.com/octocat/empty"},
        {nameWithOwner: "octocat/bad-oid", url: "https://github.com/octocat/bad-oid", latestCommit: "not-a-commit"}
      ]}), "")
    return panel
  }

  function rowFor(item, url) {
    if (item.objectName === "repositoryRow" && item.repo && item.repo.url === url) return item
    for (var i = 0; i < item.children.length; i++) {
      var match = rowFor(item.children[i], url)
      if (match) return match
    }
    return null
  }

  function test_buttons_use_encoded_urls_and_hide_missing_destinations() {
    var panel = loadPanel()
    var row = rowFor(panel, repoUrl)
    verify(row !== null)
    var branch = findChild(row, "repositoryLink-branch")
    var pulls = findChild(row, "repositoryLink-pulls")
    var sha = findChild(row, "repositoryLink-commit")
    verify(branch.visible && pulls.visible && sha.visible)
    verify(Qt.colorEqual(branch.hoverColor, Commons.Color.accent))
    branch.clicked()
    pulls.clicked()
    sha.clicked()
    compare(Commons.Util.execCalls, [
      ["xdg-open", repoUrl + "/tree/release/preview%231%25"],
      ["xdg-open", repoUrl + "/pulls"],
      ["xdg-open", repoUrl + "/commit/" + commit]
    ])

    var empty = rowFor(panel, "https://github.com/octocat/empty")
    verify(!findChild(empty, "repositoryLink-branch").visible)
    verify(findChild(empty, "repositoryLink-pulls").visible)
    verify(!findChild(empty, "repositoryLink-commit").visible)
    var invalid = rowFor(panel, "https://github.com/octocat/bad-oid")
    verify(!findChild(invalid, "repositoryLink-commit").visible)
  }

  function test_shortcuts_require_a_highlighted_repository_and_respect_blocked_keys() {
    var panel = loadPanel()
    var keys = findChild(panel, "dashboardKeys")
    panel.selectKey("issue:1")
    compare(panel.selectedTarget.kind, "issue")
    keys.textKey("b")
    keys.textKey("p")
    keys.textKey("c")
    compare(Commons.Util.execCalls.length, 0)

    var row = rowFor(panel, repoUrl)
    panel.selectKey(row.cursorKey)
    keys.blocked = true
    keys.textKey("b")
    compare(Commons.Util.execCalls.length, 0)
    keys.blocked = false
    keys.textKey("b")
    keys.textKey("P")
    keys.textKey("c")
    panel.activateCursor()
    compare(Commons.Util.execCalls, [
      ["xdg-open", repoUrl + "/tree/release/preview%231%25"],
      ["xdg-open", repoUrl + "/pulls"],
      ["xdg-open", repoUrl + "/commit/" + commit],
      ["xdg-open", repoUrl]
    ])
  }

  function test_untrusted_link_data_is_rejected_or_encoded() {
    var panel = loadPanel()
    var urls = ["https://example.test/octocat/hello", "https://github.com@elsewhere.test/octocat/hello",
                repoUrl + "?redirect=elsewhere", repoUrl + "#fragment", "https://github.com/octocat/.."]
    for (var i = 0; i < urls.length; i++)
      compare(panel.repoLink({url: urls[i]}, "pulls"), "")
    var branches = ["../settings", "release//preview", "release\\preview", "a\nb", String.fromCharCode(0xd800)]
    for (var j = 0; j < branches.length; j++)
      compare(panel.repoLink({url: repoUrl, defaultBranch: branches[j]}, "branch"), "")
    compare(panel.repoLink({url: repoUrl, latestCommit: commit + "/../../settings"}, "commit"), "")
    compare(Commons.Util.execCalls.length, 0)
  }
}
