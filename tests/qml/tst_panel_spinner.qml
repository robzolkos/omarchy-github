import QtQuick
import QtTest
import Quickshell.Io as QsIo
import "../.."

TestCase {
  name: "PanelSpinner"

  Component {
    id: panelComponent
    Panel {}
  }

  function test_spinner_tracks_refresh_without_moving_the_gear() {
    var panel = createTemporaryObject(panelComponent, this)
    verify(panel !== null)
    var spinner = findChild(panel, "githubRefreshSpinner")
    var gear = findChild(panel, "githubSettingsGear")
    verify(spinner !== null)
    verify(gear !== null)
    compare(spinner.parent.opacity, 0)
    var idleAngle = spinner.rotation
    var gearX = gear.x

    panel.bar = { foreground: "#ffffff", urgent: "#ff0000", fontFamily: "sans-serif" }
    panel.settings = {}
    wait(0)
    var fetch = QsIo.ProcessRegistry.processes.find(function(process) {
      return process.command.indexOf("--repository-scope") !== -1
    })
    verify(fetch && fetch.running)
    compare(spinner.parent.opacity, 1)
    tryVerify(function() { return spinner.rotation !== idleAngle })
    compare(gear.x, gearX)

    fetch.complete(0, '{"state":"ready"}', "")
    compare(spinner.parent.opacity, 0)
    var stoppedAngle = spinner.rotation
    wait(50)
    compare(spinner.rotation, stoppedAngle)
    compare(gear.x, gearX)
  }
}
