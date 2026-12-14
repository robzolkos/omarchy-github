import QtQml

QtObject {
  property var directory
  function t(key, fallback) { return fallback === undefined ? key : fallback }
  function tn(key, count, fallback) { return t(key, fallback) }
}
