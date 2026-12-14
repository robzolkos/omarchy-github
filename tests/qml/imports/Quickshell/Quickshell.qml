pragma Singleton
import QtQml

QtObject {
  property var execCalls: []

  function env(name) { return name === "XDG_STATE_HOME" ? "/test-state" : "" }
  function reset() { execCalls = [] }
  function execDetached(argv) { execCalls = execCalls.concat([argv]) }
}
