import QtQml

QtObject {
  id: root

  property bool running: false
  property var command: []
  property var stdout: null
  property var stderr: null
  property bool stdinEnabled: false
  property string inputWritten: ""

  signal started()
  signal exited(int exitCode)

  function write(text) { inputWritten += String(text) }

  function complete(exitCode, stdoutText, stderrText) {
    if (stdout) {
      stdout.text = String(stdoutText || "")
      stdout.streamFinished()
    }
    if (stderr) {
      stderr.text = String(stderrText || "")
      stderr.streamFinished()
    }
    running = false
    exited(exitCode)
  }

  Component.onCompleted: ProcessRegistry.add(root)
  Component.onDestruction: ProcessRegistry.remove(root)
}
