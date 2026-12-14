import QtQuick

UiItem {
  id: hero

  Loader {
    anchors.right: parent.right
    sourceComponent: hero.trailingControl
  }
}
