import QtQuick
import QtTest
import Quickshell as Qs
import Quickshell.Io as QsIo
import "../.."

TestCase {
  name: "FailureDismissals"

  readonly property string oldHead: "0123456789abcdef0123456789abcdef01234567"
  readonly property string newHead: "fedcba9876543210fedcba9876543210fedcba98"

  Component { id: serviceComponent; Service {} }
  Component { id: panelComponent; Panel {} }

  function processFor(flag) {
    return QsIo.ProcessRegistry.processes.find(function(process) { return process.command.indexOf(flag) !== -1 })
  }

  function snapshot(account, attempt, head) {
    return JSON.stringify({state: "ready", accountId: account, login: "octocat",
      failedActions: [{id: 11, name: "CI", repository: "octocat/hello", conclusion: "failure",
                       url: "https://github.com/octocat/hello/actions/runs/11", dismissalKey: "run:11:" + attempt}],
      myPullRequests: [{id: "octocat/hello#7", title: "Ship it", number: 7, repository: "octocat/hello", checks: "FAILURE",
                        url: "https://github.com/octocat/hello/pull/7", dismissalKey: "pr:PR_7:" + head}]})
  }

  function saved(account, keys) {
    var files = {}
    files["/test-state/omarchy-github/dismissed-" + account + ".json"] = JSON.stringify({accountId: account, keys: keys})
    return files
  }

  function test_dismissals_survive_refresh_and_restart_but_not_a_new_version_or_account() {
    var service = createTemporaryObject(serviceComponent, this)
    verify(service !== null)
    service.apply(snapshot("123", 1, oldHead))
    compare(service.visibleFailedActions.length, 1)
    compare(service.failingPullRequestCount, 1)
    verify(service.alarming)

    var disk = findChild(service, "failureDismissalFile")
    verify(service.dismissFailure("run:11:1"))
    var writer = processFor("--dismiss-failure")
    compare(writer.command.slice(1), ["--dismiss-failure", "123", "run:11:1"])
    compare(service.visibleFailedActions.length, 1) // don't hide until the write succeeds
    disk.storedFiles = saved("123", ["run:11:1"])
    writer.complete(0, "", "")
    compare(service.visibleFailedActions.length, 0)
    compare(service.manuallyDismissedRunCount, 1)
    verify(service.alarming) // the PR check has not been dismissed yet

    var pr = "pr:PR_7:" + oldHead
    verify(service.dismissFailure(pr))
    compare(writer.command[3], pr)
    disk.storedFiles = saved("123", ["run:11:1", pr])
    writer.complete(0, "", "")
    compare(service.failingPullRequestCount, 0)
    compare(service.myPullRequests.length, 1)
    verify(!service.alarming)
    service.apply(snapshot("123", 1, oldHead))
    verify(!service.alarming)
    compare(service.visibleFailedActions.length, 0)

    var restarted = createTemporaryObject(serviceComponent, this)
    findChild(restarted, "failureDismissalFile").storedFiles = disk.storedFiles
    restarted.apply(snapshot("123", 1, oldHead))
    verify(!restarted.alarming)
    compare(restarted.visibleFailedActions.length, 0)
    restarted.apply(snapshot("123", 2, newHead))
    verify(restarted.alarming)
    compare(restarted.visibleFailedActions.length, 1)
    compare(restarted.failingPullRequestCount, 1)
    restarted.apply(snapshot("456", 1, oldHead))
    verify(restarted.alarming)
    compare(restarted.visibleFailedActions.length, 1)
    compare(restarted.failingPullRequestCount, 1)
  }

  function findAction(item) {
    if (item.tooltipText === "Dismiss this failure (D)") return item
    for (var i = 0; i < item.children.length; i++) {
      var match = findAction(item.children[i])
      if (match) return match
    }
    return null
  }

  function test_panel_handles_local_actions_and_keeps_the_pr_link() {
    Qs.Quickshell.reset()
    var panel = createTemporaryObject(panelComponent, null)
    verify(panel !== null)
    panel.bar = {foreground: "#ffffff", urgent: "#ff0000", fontFamily: "sans-serif"}
    panel.settings = {}
    wait(0)
    processFor("--repository-scope").complete(0, snapshot("123", 1, oldHead), "")

    var failures = findChild(panel, "recentFailedActions")
    var prs = findChild(panel, "myPullRequestsSection")
    var button = findAction(failures)
    verify(button && button.visible)
    button.clicked()
    var writer = processFor("--dismiss-failure")
    compare(writer.command[3], "run:11:1")
    writer.complete(1, "", "write failed")
    compare(failures.count, 1)
    verify(button.enabled)
    button.clicked()
    var disk = findChild(panel, "failureDismissalFile")
    disk.storedFiles = saved("123", ["run:11:1"])
    writer.complete(0, "", "")
    compare(failures.count, 0)
    compare(findChild(failures, "dashboardSectionNote").text, "1 dismissed")

    panel.selectKey("mypull:octocat/hello#7")
    panel.dismissSelectedFailure()
    verify(writer.running)
    var pr = "pr:PR_7:" + oldHead
    compare(writer.command[3], pr)
    disk.storedFiles = saved("123", ["run:11:1", pr])
    writer.complete(0, "", "")
    compare(prs.count, 1)
    compare(prs.model[0].url, "https://github.com/octocat/hello/pull/7")
    verify(!findAction(prs) || !findAction(prs).visible)
    compare(Qs.Quickshell.execCalls.length, 0)
  }
}
