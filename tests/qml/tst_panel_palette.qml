import QtQuick
import QtTest
import qs.Commons as Commons
import "../.."

TestCase {
  name: "PanelPalette"

  Component {
    id: panelComponent
    Panel {}
  }

  function findControl(item, predicate) {
    if (predicate(item)) return item
    for (var i = 0; i < item.children.length; i++) {
      var match = findControl(item.children[i], predicate)
      if (match) return match
    }
    return null
  }

  function test_settings_use_the_shell_palette() {
    failOnWarning(/Unable to assign \[undefined\] to QColor|Cannot read property 'background' of undefined/)
    var panel = createTemporaryObject(panelComponent, this)
    verify(panel !== null)
    verify(Qt.colorEqual(panel.foreground, Commons.Color.foreground))
    verify(Qt.colorEqual(panel.urgent, Commons.Color.urgent))

    var toggle = findControl(panel, function(item) { return item.label === "Show contribution calendar" })
    verify(toggle !== null)
    verify(Qt.colorEqual(toggle.accent, Commons.Color.accent))

    var dropdown = findControl(panel, function(item) { return item.options === panel.linkBehaviorOptions })
    verify(dropdown !== null)
    verify(Qt.colorEqual(dropdown.accent, Commons.Color.accent))
    verify(Qt.colorEqual(dropdown.background, Commons.Color.popups.background))
  }
}
