import QtQml

QtObject {
  property string path: ""
  property bool blockLoading: false
  property bool blockAllReads: false
  property bool watchChanges: false
  property bool printErrors: true
  property var storedFiles: ({})
  property string loadedText: ""
  signal fileChanged()

  onPathChanged: reload()
  function text() { return loadedText }
  function reload() { loadedText = storedFiles[path] || "" }
}
