import QtQuick
import Quickshell
import Quickshell.Io

// The helper writes this file atomically. Reading it independently of the
// dashboard cache keeps a fresh, cached, or rate-limited refresh from undoing
// a click, and lets other panels see changes for the same account.
Item {
    id: root
    visible: false

    property string accountId: ""
    property string helperPath: ""
    property string status: ""
    readonly property bool saving: writer.running
    readonly property string stateHome: Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") || "/tmp") + "/.local/state"
    readonly property string statePath: /^[1-9][0-9]{0,17}$/.test(accountId)
        ? stateHome + "/omarchy-github/dismissed-" + accountId + ".json" : ""
    readonly property var keys: {
        if (statePath === "") return [];
        var text = file.text();
        if (text === "" || text.length > 131072) return [];
        try {
            var record = JSON.parse(text);
            return record && record.accountId === accountId && Array.isArray(record.keys) ? record.keys : [];
        } catch (error) {
            return [];
        }
    }

    onAccountIdChanged: status = ""

    function contains(key) {
        return typeof key === "string" && key !== "" && keys.indexOf(key) !== -1;
    }

    function canDismiss(key) {
        return statePath !== "" && typeof key === "string" && key !== "" && !contains(key);
    }

    function dismiss(key) {
        if (!canDismiss(key) || saving) return false;
        status = "";
        writer.command = [helperPath, "--dismiss-failure", accountId, key];
        writer.running = true;
        return true;
    }

    function reload() {
        if (statePath !== "") file.reload();
    }

    FileView {
        id: file
        objectName: "failureDismissalFile"
        path: root.statePath
        blockLoading: true
        blockAllReads: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }

    Process {
        id: writer
        onExited: function(exitCode) {
            if (writer.command[2] !== root.accountId) return;
            if (exitCode === 0)
                root.reload();
            else
                root.status = "Could not save the dismissal. Try again.";
        }
    }
}
