import QtQuick
import QtTest
import Quickshell.Io as QsIo
import "../.."

TestCase {
  name: "IconAlertLevel"

  Component { id: serviceComponent; Service {} }
  Component { id: panelComponent; Panel {} }

  function run(id, status, actor, updatedAt) {
    return {id: id, repository: "octocat/hello", name: "CI", status: status, conclusion: "", actor: actor || "octocat",
            updatedAt: updatedAt || "2026-01-01T00:00:00Z"}
  }
  function failure(conclusion) { return {id: 11, name: "CI", repository: "octocat/hello", conclusion: conclusion, dismissalKey: "run:11:1"} }
  function payload(values) {
    var data = {state: "ready", accountId: "123", login: "octocat", fetchedAt: "2026-01-01T00:00:00Z"}
    for (var key in values) data[key] = values[key]
    return JSON.stringify(data)
  }
  function make(settings) {
    var service = createTemporaryObject(serviceComponent, this)
    service.settings = settings
    return service
  }
  function runCheck() {
    return QsIo.ProcessRegistry.processes.find(function(process) { return process.command.indexOf("--check-run") !== -1 })
  }

  function test_levels_data() {
    var notifications = [{id: "1"}]
    var reviews = [{id: 1}]
    var brokenPr = {checks: "FAILURE", dismissalKey: "pr:a"}
    var draftPr = {checks: "FAILURE", draft: true, dismissalKey: "pr:b"}
    return [
      // oldLit is the default level, which must not change.
      {tag: "quiet", data: {}, oldLit: false, lit: false, dot: false},
      {tag: "notification", data: {notifications: notifications}, oldLit: true, lit: false, dot: true},
      {tag: "review", data: {reviewRequests: reviews}, oldLit: true, lit: false, dot: true},
      {tag: "running", data: {actions: [run(1, "in_progress")]}, oldLit: true, lit: false, dot: false},
      {tag: "failed run", data: {failedActions: [failure("failure")]}, oldLit: false, lit: true, dot: false},
      {tag: "approval", data: {failedActions: [failure("action_required")]}, oldLit: false, lit: false, dot: true},
      {tag: "failing PR", data: {myPullRequests: [brokenPr]}, oldLit: true, lit: true, dot: false},
      {tag: "failing draft", data: {myPullRequests: [draftPr]}, oldLit: false, lit: false, dot: false},
      {tag: "failure beats dot", data: {notifications: notifications, failedActions: [failure("timed_out")]}, oldLit: true, lit: true, dot: false}
    ]
  }

  function test_levels(row) {
    var service = make({})
    service.apply(payload(row.data))
    compare(service.alarming, row.oldLit)
    verify(!service.waiting)
    service.settings = {iconAlertLevel: "something else"}
    compare(service.alarming, row.oldLit)
    service.settings = {iconAlertLevel: "Only failures"}
    compare(service.alarming, row.lit)
    compare(service.waiting, row.dot)
    service.settings = {iconAlertLevel: "Only failures", runningAnimation: "Any run", iconAlwaysUnlit: true}
    verify(!service.alarming && !service.waiting && !service.running)
  }

  function test_failed_runs_can_alert_only_for_their_starter() {
    var service = make({iconAlertLevel: "Only failures"})
    var mine = failure("failure"), theirs = failure("failure"), approval = failure("action_required")
    mine.actor = "octocat"
    theirs.actor = approval.actor = "someone"
    service.apply(payload({failedActions: [theirs]}))
    verify(service.alarming)
    service.settings = {iconAlertLevel: "Only failures", failedRunAlerts: "Runs I started"}
    verify(!service.alarming && !service.waiting)
    compare(service.visibleFailedActions.length, 1) // still listed
    service.apply(payload({failedActions: [theirs, approval]}))
    verify(!service.alarming && service.waiting)
    service.apply(payload({failedActions: [theirs, mine]}))
    verify(service.alarming)
    compare(service.brokenCount, 1)
    service.apply(payload({failedActions: [failure("failure")]})) // cached before actors were recorded
    verify(!service.alarming)
    service.apply(payload({myPullRequests: [{checks: "FAILURE", dismissalKey: "pr:a"}]}))
    verify(service.alarming)
  }

  function test_dismissing_a_failed_run_unlights_the_icon() {
    var service = make({iconAlertLevel: "Only failures"})
    service.apply(payload({notifications: [{id: "1"}], failedActions: [failure("failure")]}))
    verify(service.alarming)
    service.dismissFailure("run:11:1")
    var files = {}
    files["/test-state/omarchy-github/dismissed-123.json"] = JSON.stringify({accountId: "123", keys: ["run:11:1"]})
    findChild(service, "failureDismissalFile").storedFiles = files
    QsIo.ProcessRegistry.processes.find(function(process) { return process.command.indexOf("--dismiss-failure") !== -1 }).complete(0, "", "")
    verify(!service.alarming)
    verify(service.waiting)
  }

  function test_animation_follows_only_the_chosen_in_progress_runs() {
    var service = make({})
    service.apply(payload({actions: [run(1, "in_progress", "someone")]}))
    verify(!service.running)
    service.settings = {runningAnimation: "Any run"}
    verify(service.running)
    service.settings = {runningAnimation: "Runs I started"}
    verify(!service.running)
    service.apply(payload({actions: [run(1, "in_progress"), run(2, "waiting")]}))
    verify(service.running)
    service.apply(payload({actions: [run(2, "waiting"), run(3, "queued")]}))
    verify(!service.running)
    compare(service.trackedRuns.length, 1) // queued runs are followed until they start
  }

  function test_checked_runs_finish_and_survive_a_cached_refresh() {
    var service = make({iconAlertLevel: "Only failures", runningAnimation: "Any run"})
    var stale = payload({actions: [run(1, "in_progress"), run(2, "in_progress")]})
    service.apply(stale)
    var timer = findChild(service, "githubRunCheckTimer")
    verify(timer.running)
    timer.triggered()
    var check = runCheck()
    compare(check.command.slice(1), ["--check-run", "octocat/hello", "1", "--check-run", "octocat/hello", "2"])

    var passed = run(1, "completed", "octocat", "2026-01-01T00:05:00Z")
    passed.conclusion = "success"
    var broke = run(2, "completed", "octocat", "2026-01-01T00:05:00Z")
    broke.conclusion = "failure"
    broke.failed = true
    broke.dismissalKey = "run:2:1"
    check.complete(0, JSON.stringify({runs: [passed, broke]}), "")
    compare(service.actions.length, 0)
    verify(!service.running && !timer.running)
    verify(service.alarming)
    compare(service.visibleFailedActions.length, 1)

    // Opening the panel replays the cache; the finished runs stay finished.
    service.apply(stale)
    verify(!service.running)
    compare(service.visibleFailedActions.length, 1)

    // A rerun is newer than the check, so it counts as running again.
    service.apply(payload({actions: [run(2, "in_progress", "octocat", "2026-01-01T00:09:00Z")]}))
    verify(service.running)
    verify(!service.alarming)
  }

  function test_a_checked_success_clears_only_earlier_failures_of_its_workflow() {
    var service = make({iconAlertLevel: "Only failures", runningAnimation: "Any run"})
    function numbered(id, number, key) { var row = run(id, "in_progress"); row.runNumber = number; row.comparisonKey = key; return row }
    var stale = payload({actions: [numbered(8, 8, "ci"), numbered(7, 7, "ci")],
      failedActions: [{id: 6, comparisonKey: "ci", runNumber: 6}, {id: 9, comparisonKey: "ci", runNumber: 9},
                      {id: 5, comparisonKey: "deploy", runNumber: 5}, {id: 4, comparisonKey: null, runNumber: 4}]})
    service.apply(stale)
    service.checkRuns()
    var passed = numbered(8, 8, "ci"), broke = numbered(7, 7, "ci")
    passed.status = broke.status = "completed"
    passed.conclusion = "success"
    broke.conclusion = "failure"
    broke.failed = true
    runCheck().complete(0, JSON.stringify({runs: [passed, broke]}), "")
    compare(service.failedActions.map(function(item) { return item.id }), [9, 5, 4])
    service.apply(stale)
    compare(service.failedActions.map(function(item) { return item.id }), [9, 5, 4])
  }

  function test_runs_in_progress_are_checked_before_a_long_queue() {
    var service = make({runningAnimation: "Any run"})
    var rows = []
    for (var i = 1; i <= 12; i++) rows.push(run(i, i === 12 ? "in_progress" : "queued"))
    service.apply(payload({actions: rows}))
    service.checkRuns()
    compare(runCheck().command[3], "12")
    compare(runCheck().command.length, 1 + 3 * service.runCheckLimit)
  }

  function test_header_only_changes_with_the_level() {
    var panel = createTemporaryObject(panelComponent, null)
    panel.bar = {foreground: "#ffffff", urgent: "#ff0000", fontFamily: "sans-serif"}
    panel.settings = {}
    wait(0)
    QsIo.ProcessRegistry.processes.find(function(process) { return process.command.indexOf("--repository-scope") !== -1 })
      .complete(0, payload({failedActions: [failure("failure"), failure("action_required")]}), "")
    compare(panel.alertSummary(), "")
    panel.settings = {iconAlertLevel: "Only failures"}
    compare(panel.alertSummary(), "1 failing · 1 awaiting approval · ")
  }

  function test_rate_limit_pauses_checks_until_a_new_refresh() {
    var service = make({runningAnimation: "Any run"})
    service.apply(payload({actions: [run(1, "in_progress")]}))
    var timer = findChild(service, "githubRunCheckTimer")
    timer.triggered()
    runCheck().complete(0, '{"runs":[],"rateLimited":true}', "")
    verify(!timer.running && !service.running)
    service.apply(payload({actions: [run(1, "in_progress")], fetchedAt: "2026-01-01T00:15:00Z"}))
    verify(timer.running)
  }

  function test_bar_draws_the_dot_and_arc() {
    var panel = createTemporaryObject(panelComponent, null)
    panel.bar = {foreground: "#ffffff", urgent: "#ff0000", fontFamily: "sans-serif"}
    panel.settings = {iconAlertLevel: "Only failures", runningAnimation: "Any run"}
    wait(0)
    var fetch = QsIo.ProcessRegistry.processes.find(function(process) { return process.command.indexOf("--repository-scope") !== -1 })
    var status = findChild(panel, "githubBarStatus")
    verify(!status.waiting && !status.running)
    fetch.complete(0, payload({notifications: [{id: "1"}], actions: [run(1, "in_progress")]}), "")
    verify(status.waiting && status.running)
    verify(!findChild(panel, "githubBarButton").active)
    var arc = findChild(panel, "githubRunningArc")
    var angle = arc.rotation
    tryVerify(function() { return arc.rotation !== angle })
  }
}
