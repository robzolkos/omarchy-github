import QtQuick
import qs.Commons
import qs.Commons as Commons

// Read-only presentation for the bar's native tooltip. This component never
// launches anything or fetches data; rows come from the dashboard snapshot.
Item {
  id: root
  visible: false

  property bool available: false
  property bool stale: false
  property string fontFamily: Style.font.family
  property var notifications: []
  property var failingPullRequests: []
  property var failedRuns: []
  property var reviewRequests: []
  readonly property int rowLimit: 5
  readonly property int count: notifications.length + failingPullRequests.length + failedRuns.length + reviewRequests.length
  readonly property var rows: previewRows()
  readonly property string text: previewText()
  readonly property real lineWidth: Screen.width > 0
    ? Math.max(1, Math.min(Style.space(340), Screen.width - Style.space(28))) : Style.space(340)

  // Quattro's earlier releases have the native tooltip but no Translations
  // type. Load the catalog only where supported, with English as a fallback.
  Loader {
    id: catalog
    source: typeof Commons.Translations !== "undefined" ? Qt.resolvedUrl("HoverPreviewCatalog.qml") : ""
  }
  FontMetrics { id: metrics; font.family: root.fontFamily; font.pixelSize: Style.font.body }

  function singleLine(value) {
    if (typeof value !== "string") return ""
    // Keep titles on one line and strip display controls. The shell tooltip
    // uses PlainText; neutralize angle brackets too, for older tooltip hosts.
    return value.slice(0, 180).replace(/[\uD800-\uDBFF]$/, "")
      .replace(/[\u0000-\u001f\u007f-\u009f\u061c\u200e\u200f\u2028-\u202e\u2066-\u2069]/g, " ")
      .replace(/</g, "‹").replace(/>/g, "›").replace(/\s+/g, " ").trim()
  }

  function previewRows() {
    if (!available) return []
    var groups = [
      { kind: "notification", items: notifications },
      { kind: "pull", items: failingPullRequests },
      { kind: "workflow", items: failedRuns },
      { kind: "review", items: reviewRequests }
    ]
    var result = []
    // Give each kind a turn so a full inbox can't crowd failures out of sight.
    for (var index = 0; index < rowLimit && result.length < rowLimit; index++) {
      for (var group = 0; group < groups.length && result.length < rowLimit; group++) {
        var item = groups[group].items[index]
        if (!item) continue
        result.push({kind: groups[group].kind,
          title: singleLine(item.name || item.title), repository: singleLine(item.repository)})
      }
    }
    return result
  }

  function elide(value) { return metrics.elidedText(value, Qt.ElideRight, lineWidth) }
  function number(value) {
    return typeof Commons.I18n !== "undefined" ? Commons.I18n.formatNumber(value) : String(value)
  }
  function translate(key, fallback) { return catalog.item ? catalog.item.t(key, fallback) : fallback }
  function headingFor(count) {
    var fallback = count === 1 ? "%1 item needs attention" : "%1 items need attention"
    return (catalog.item ? catalog.item.tn("hover.heading", count, fallback) : fallback).arg(number(count))
  }

  function rowText(row) {
    var label = row.title || translate("hover.untitled", "Untitled")
    if (row.repository !== "") {
      // Substitute both fields at once: a literal %1 or %2 in GitHub data
      // must not be interpreted as another placeholder.
      label = translate("hover.repositoryItem", "%1 — %2").replace(/%[12]/g, function(field) {
        return field === "%1" ? row.repository : label
      })
    }
    if (row.kind === "notification") return translate("hover.notification", "Notification · %1").arg(label)
    if (row.kind === "pull") return translate("hover.pull", "PR check · %1").arg(label)
    if (row.kind === "review") return translate("hover.review", "Review request · %1").arg(label)
    return translate("hover.workflow", "Workflow · %1").arg(label)
  }

  function previewText() {
    if (!available) return elide(translate("hover.unavailable", "Open GitHub to check dashboard status"))
    var heading = count > 0 ? headingFor(count) : translate("hover.empty", "No unread notifications, review requests, or tracked failures")
    if (stale) heading = translate("hover.cached", "Cached · %1").arg(heading)
    if (count === 0) return elide(heading)
    var lines = [elide(heading)]
    for (var i = 0; i < rows.length; i++) lines.push(elide(rowText(rows[i])))
    if (count > rows.length) lines.push(elide(translate("hover.more", "+%1 more").arg(number(count - rows.length))))
    // Two lines, because all four totals do not fit the tooltip's width.
    lines.push("", elide(translate("hover.waitingTotals", "Unread: %1 · Reviews: %2")
      .arg(number(notifications.length)).arg(number(reviewRequests.length))))
    lines.push(elide(translate("hover.failureTotals", "Red PRs: %1 · Failed runs: %2")
      .arg(number(failingPullRequests.length)).arg(number(failedRuns.length))))
    return lines.join("\n")
  }
}
