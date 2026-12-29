import QtQuick
import Quickshell
import Quickshell.Io
import "GitHubHost.js" as GitHubHost

// GitHub dashboard data service. The helper owns API pagination and aggregation;
// this item schedules it and exposes one stable, defensive model to the panel.
Item {
    id: root

    property var settings: ({
    })
    property bool loading: false
    property string state: "loading"
    property string message: "Loading GitHub…"
    property string login: ""
    property string accountId: ""
    property string fetchedRepositoryScope: "owned"
    property string fetchedAt: ""
    property var notifications: []
    property int notificationsRevision: 0
    property var reviewRequests: []
    property var assignedIssues: []
    property var myPullRequests: []
    property int myPullRequestsTotal: 0
    property var actions: []
    property var failedActions: []
    property int hiddenFailedActionsCount: 0
    readonly property var visibleFailedActions: failedActions.filter(function(item) { return !root.isFailureDismissed(item.dismissalKey); })
    readonly property int manuallyDismissedRunCount: failedActions.length - visibleFailedActions.length
    readonly property bool dismissalBusy: failureDismissals.saving
    readonly property string dismissalStatus: failureDismissals.status
    property var repositories: []
    property var warnings: []
    property var rateLimit: null
    // Year-long contribution calendar for the top-of-panel heatmap. Bucketed
    // by the helper into 5 levels (0..4) so the panel never re-counts.
    property var contributions: ({total: 0, days: []})
    property bool settingsReady: false
    property int hostGeneration: 0
    readonly property string githubUrl: GitHubHost.normalize(setting("githubUrl", GitHubHost.defaultUrl))
    onGithubUrlChanged: {
        if (!settingsReady) return;
        // Never carry an inbox, dismissal, or queued mutation to another
        // host. Results from processes already in flight are ignored.
        hostGeneration++;
        markQueue = [];
        hiddenNotifications = {};
        pendingNotificationReconciliationIds = [];
        markingNotificationId = "";
        markingAllNotifications = false;
        markingAllNotificationIds = [];
        notificationActionStatus = "";
        runUpdates = {};
        apply('{"state":"loading","message":"Loading GitHub…"}');
        Qt.callLater(root.automaticRefresh);
    }
    readonly property bool includeContributions: boolSetting("includeContributions", true)
    onIncludeContributionsChanged: {
        if (settingsReady && includeContributions)
            refresh();
    }
    // Normalised the same way as linkBehavior: matched against the known
    // options rather than substring-matched, so an unknown value falls back
    // to the default position instead of silently snapping elsewhere.
    readonly property string contributionsPosition: {
        var value = String(setting("contributionsPosition", "Top")).toLowerCase()
        if (value === "middle (above repositories)") return "Middle (above repositories)"
        if (value === "bottom") return "Bottom"
        return "Top"
    }
    property string _stdout: ""
    property string _stderr: ""
    property bool refreshQueued: false
    property bool refreshQueuedAutomatic: false
    property string markingNotificationId: ""
    property bool markingAllNotifications: false
    property var markingAllNotificationIds: []
    property string notificationActionStatus: ""
    property string _markStdout: ""
    property string _markStderr: ""
    // Thread IDs waiting for PATCH after GitHub confirmed them locally. An
    // in-flight refresh must not restore these rows, or the bar stays lit until
    // the next poll even though the user already opened or marked the thread.
    property var hiddenNotifications: ({})
    // Successful marks stay hidden until any older in-flight fetch has applied.
    // The next authoritative refresh then releases them so genuinely new
    // activity on the same thread can become visible again.
    property var pendingNotificationReconciliationIds: []
    property var markQueue: []
    // Single-thread and bulk marking share one process, so the panel gates every
    // entry point on this rather than on whichever flag a given call happens to
    // set. A caller added later inherits the guard instead of having to know.
    readonly property bool marking: markProcess.running
    readonly property int refreshIntervalSec: intSetting("refreshIntervalSec", 900, 60, 3600)
    readonly property bool includeArchived: boolSetting("includeArchived", false)
    readonly property bool includeForks: boolSetting("includeForks", false)
    readonly property string repositoryPolicy: [repositoryMode(), repositoryLimit(), includeArchived, includeForks].join(":")
    onRepositoryPolicyChanged: {
        // The helper invalidates a cache from a different policy. Coalesce a
        // settings update's binding changes before starting the refresh.
        if (settingsReady)
            Qt.callLater(root.automaticRefresh);
    }
    readonly property int unreadCount: notifications.length
    readonly property int actionCount: actions.length
    // A broken check on your own pull request is the kind of thing the bar icon
    // exists to surface, so it counts toward the alarming state. Drafts are
    // excluded: a red check on work you have not offered up yet is expected,
    // and it would leave the icon permanently lit.
    readonly property var failingPullRequests: myPullRequests.filter(function(item) {
        return !item.draft && root.isBrokenCheck(item.checks) && !root.isFailureDismissed(item.dismissalKey);
    })
    readonly property int failingPullRequestCount: failingPullRequests.length
    readonly property bool iconAlwaysUnlit: boolSetting("iconAlwaysUnlit", false)
    // An unrecognised value falls back to the web app window rather than the
    // browser, so a stale entry cannot silently revert the default behaviour.
    readonly property string linkBehavior: String(setting("linkBehavior", "Web app window")).toLowerCase() === "browser tab" ? "Browser tab" : "Web app window"
    // Matched exactly, so an unrecognised value keeps the original behaviour.
    readonly property string iconAlertLevel: String(setting("iconAlertLevel", "Anything new")).toLowerCase() === "only failures" ? "Only failures" : "Anything new"
    readonly property string runningAnimation: {
        var value = String(setting("runningAnimation", "Off")).toLowerCase();
        if (value === "runs i started") return "Runs I started";
        if (value === "any run") return "Any run";
        return "Off";
    }
    readonly property string failedRunAlerts: String(setting("failedRunAlerts", "Any run")).toLowerCase() === "runs i started" ? "Runs I started" : "Any run"
    // A run held for approval is listed with the failures, but it is waiting on
    // someone rather than broken.
    readonly property int approvalRunCount: visibleFailedActions.filter(function(item) { return item.conclusion === "action_required"; }).length
    readonly property int brokenCount: failingPullRequestCount + visibleFailedActions.filter(function(item) {
        return item.conclusion !== "action_required" && (failedRunAlerts === "Any run" || root.startedByMe(item));
    }).length
    readonly property bool alarming: !iconAlwaysUnlit && (iconAlertLevel === "Only failures" ? brokenCount > 0
        : unreadCount > 0 || actionCount > 0 || reviewRequests.length > 0 || failingPullRequestCount > 0)
    // The quieter second level, for things that need a person but are not broken.
    readonly property bool waiting: !iconAlwaysUnlit && iconAlertLevel === "Only failures" && !alarming
        && (unreadCount > 0 || reviewRequests.length > 0 || approvalRunCount > 0)

    readonly property bool tracksRuns: !iconAlwaysUnlit && runningAnimation !== "Off" && state === "ready" && !runChecksPaused
    readonly property var trackedRuns: !tracksRuns ? [] : actions.filter(function(item) {
        // Pending and waiting runs can sit for days behind an approval.
        return (item.status === "in_progress" || item.status === "queued")
            && (runningAnimation === "Any run" || root.startedByMe(item));
    })
    readonly property bool running: trackedRuns.some(function(item) { return item.status === "in_progress"; })
    // Latest individually checked state by run ID. Kept across refreshes because
    // an automatic refresh may replay a cached dashboard older than the check.
    property var runUpdates: ({})
    property bool runChecksPaused: false
    readonly property int runCheckLimit: 10

    // StatusCheckRollup groupings live here so the alarming count, the row label
    // and the row glyph cannot drift apart when a state is reclassified.
    function startedByMe(run) {
        return login !== "" && run.actor === login;
    }

    function isBrokenCheck(checks) {
        var value = String(checks || "");
        return value === "FAILURE" || value === "ERROR";
    }

    FailureDismissals {
        id: failureDismissals
        accountId: root.accountId
        githubUrl: root.githubUrl
        helperPath: root.helperPath()
    }

    function isFailureDismissed(key) { return failureDismissals.contains(key); }
    function canDismissFailure(key) { return failureDismissals.canDismiss(key); }
    function dismissFailure(key) { return failureDismissals.dismiss(key); }

    // Replaces rows with newer individually checked states. A finished run
    // leaves the active list. A failure joins the failed list, and a success
    // clears earlier failures of the same workflow, as a full refresh would.
    function mergeRunUpdates() {
        var active = [];
        var failed = failedActions.slice();
        var passed = [];
        var changed = false;
        for (var i = 0; i < actions.length; i++) {
            var run = actions[i];
            var update = runUpdates[String(run.id)];
            if (!update || String(update.updatedAt) < String(run.updatedAt)) {
                active.push(run);
                continue;
            }
            // Leave the lists alone when nothing moved, so an open panel does
            // not rebuild its rows every minute.
            if (update.status !== run.status)
                changed = true;
            if (update.status !== "completed")
                active.push(update);
            else if (update.conclusion === "success" && update.comparisonKey)
                passed.push(update);
            else if (update.failed === true && !failed.some(function(item) { return item.id === update.id; }))
                failed.unshift(update);
        }
        if (!changed)
            return ;

        actions = active;
        failedActions = failed.filter(function(item) {
            return !passed.some(function(run) { return run.comparisonKey === item.comparisonKey && run.runNumber > item.runNumber; });
        });
    }

    function checkRuns() {
        if (runCheckProcess.running || fetchProcess.running || trackedRuns.length === 0)
            return ;

        // Runs in progress first: a long queue must not leave the arc turning
        // for a run that has already finished.
        var runs = trackedRuns.filter(function(item) { return item.status === "in_progress"; })
            .concat(trackedRuns.filter(function(item) { return item.status !== "in_progress"; })).slice(0, runCheckLimit);
        var argv = helperCommand();
        for (var i = 0; i < runs.length; i++)
            argv = argv.concat(["--check-run", String(runs[i].repository), String(runs[i].id)]);
        runCheckProcess.command = argv;
        runCheckProcess.generation = hostGeneration;
        runCheckProcess.running = true;
    }

    function applyRunChecks(raw) {
        var data = null;
        try {
            data = JSON.parse(String(raw || ""));
        } catch (error) {
        }
        if (!data || !Array.isArray(data.runs))
            return ;

        // Leave a limited API alone until the next full refresh succeeds.
        runChecksPaused = data.rateLimited === true;
        var updates = copyMap(runUpdates);
        for (var i = 0; i < data.runs.length; i++)
            updates[String(data.runs[i].id)] = data.runs[i];
        runUpdates = updates;
        mergeRunUpdates();
    }

    function isRunningCheck(checks) {
        var value = String(checks || "");
        return value === "PENDING" || value === "EXPECTED";
    }

    function setting(name, fallback) {
        var value = settings ? settings[name] : undefined;
        return value === undefined || value === null ? fallback : value;
    }

    function intSetting(name, fallback, minimum, maximum) {
        var value = parseInt(String(setting(name, fallback)), 10);
        if (!isFinite(value))
            value = fallback;

        return Math.max(minimum, Math.min(maximum, value));
    }

    function boolSetting(name, fallback) {
        var value = setting(name, fallback);
        if (value === true || value === false)
            return value;

        var text = String(value).toLowerCase();
        return text === "true" || text === "yes" || text === "on" || text === "1";
    }

    // Matched against the known options rather than by substring, so an option
    // added later falls back to the narrower scope instead of silently widening
    // it. `fetchedRepositoryScope` reports what the last payload contained.
    function repositoryMode() {
        return String(setting("repositoryScope", "Owned")).toLowerCase() === "owned and organizations" ? "organizations" : "owned";
    }

    // Any whole number works from the command line, not only the listed choices.
    function repositoryLimit() {
        if (String(setting("repositoryLimit", "100")).toLowerCase() === "all")
            return "all";

        return String(intSetting("repositoryLimit", 100, 1, 5000));
    }

    function actionMode() {
        var value = String(setting("actionScanBehavior", "Recent repositories")).toLowerCase();
        if (value === "off")
            return "off";

        if (value === "all repositories")
            return "all";

        return "recent";
    }

    function helperPath() {
        return decodeURIComponent(Qt.resolvedUrl("omarchy-github-fetch").toString().replace(/^file:\/\//, ""));
    }

    function helperCommand() {
        return githubUrl === GitHubHost.defaultUrl ? [helperPath()] : [helperPath(), "--github-url", githubUrl];
    }

    function command(automatic) {
        var argv = helperCommand().concat(["--include-archived", includeArchived ? "true" : "false", "--include-forks", includeForks ? "true" : "false", "--repository-scope", repositoryMode(), "--repository-limit", repositoryLimit(), "--include-archived-reviews", boolSetting("includeArchivedReviewRequests", false) ? "true" : "false", "--include-draft-reviews", boolSetting("includeDraftReviewRequests", false) ? "true" : "false", "--include-contributions", includeContributions ? "true" : "false", "--action-scan", actionMode(), "--action-repo-limit", String(intSetting("actionScanRepoLimit", 15, 5, 200)), "--concurrency", String(intSetting("actionScanConcurrency", 6, 1, 12)), "--failed-days", String(intSetting("failedActionDays", 7, 1, 30)), "--failed-limit", String(intSetting("failedActionLimit", 20, 1, 100))]);
        if (automatic)
            argv = argv.concat(["--automatic", "--refresh-interval", String(refreshIntervalSec)]);
        return argv;
    }

    function copyMap(value) {
        var copy = {};
        var source = value || {};
        for (var key in source)
            copy[key] = source[key];
        return copy;
    }

    function hideNotification(id) {
        var value = String(id || "");
        if (value === "")
            return ;

        var hidden = copyMap(hiddenNotifications);
        var next = [];
        var found = false;
        for (var i = 0; i < notifications.length; i++) {
            var item = notifications[i];
            if (String(item.id || "") === value) {
                hidden[value] = item;
                found = true;
            } else {
                next.push(item);
            }
        }
        if (!found && hidden[value] === undefined)
            hidden[value] = {id: value};

        hiddenNotifications = hidden;
        if (found) {
            notifications = next;
            notificationsRevision++;
        }
    }

    function restoreHiddenNotification(id) {
        var value = String(id || "");
        var item = hiddenNotifications[value];
        var hidden = copyMap(hiddenNotifications);
        delete hidden[value];
        hiddenNotifications = hidden;
        if (!item)
            return ;

        for (var i = 0; i < notifications.length; i++) {
            if (String(notifications[i].id || "") === value)
                return ;
        }
        notifications = [item].concat(notifications);
        notificationsRevision++;
    }

    function hideAllNotifications() {
        var ids = [];
        var hidden = copyMap(hiddenNotifications);
        var remaining = [];
        for (var i = 0; i < notifications.length; i++) {
            var item = notifications[i];
            var id = String(item.id || "");
            if (id !== "") {
                ids.push(id);
                hidden[id] = item;
            } else {
                remaining.push(item);
            }
        }
        if (ids.length > 0) {
            hiddenNotifications = hidden;
            notifications = remaining;
            notificationsRevision++;
        }
        return ids;
    }

    function restoreHiddenNotifications(ids) {
        var values = Array.isArray(ids) ? ids : [];
        for (var i = values.length - 1; i >= 0; i--)
            restoreHiddenNotification(values[i]);
    }

    function queueNotificationReconciliation(ids) {
        var values = Array.isArray(ids) ? ids : [];
        var pending = pendingNotificationReconciliationIds.slice();
        for (var i = 0; i < values.length; i++) {
            var id = String(values[i] || "");
            if (id !== "" && pending.indexOf(id) === -1)
                pending.push(id);
        }
        pendingNotificationReconciliationIds = pending;
    }

    function releasePendingNotificationReconciliation() {
        if (pendingNotificationReconciliationIds.length === 0)
            return ;

        var hidden = copyMap(hiddenNotifications);
        for (var i = 0; i < pendingNotificationReconciliationIds.length; i++)
            delete hidden[pendingNotificationReconciliationIds[i]];
        hiddenNotifications = hidden;
        pendingNotificationReconciliationIds = [];
    }

    function visibleNotifications(rows) {
        var incoming = Array.isArray(rows) ? rows : [];
        var hidden = hiddenNotifications || {};
        var nextHidden = {};
        var visible = [];
        for (var i = 0; i < incoming.length; i++) {
            var item = incoming[i];
            var id = String(item.id || "");
            if (hidden[id])
                nextHidden[id] = item;
            else
                visible.push(item);
        }
        hiddenNotifications = nextHidden;
        return visible;
    }

    function enqueueMark(id) {
        var value = String(id || "");
        if (value === "" || markingNotificationId === value)
            return ;

        for (var i = 0; i < markQueue.length; i++) {
            if (markQueue[i] === value)
                return ;
        }
        markQueue = markQueue.concat([value]);
    }

    function startQueuedMark() {
        if (fetchProcess.running || markProcess.running || markQueue.length === 0)
            return false;

        var value = String(markQueue[0] || "");
        markQueue = markQueue.slice(1);
        if (value === "")
            return startQueuedMark();

        actionStatusTimer.stop();
        markingNotificationId = value;
        notificationActionStatus = "Marking notification read…";
        _markStdout = "";
        _markStderr = "";
        markProcess.command = helperCommand().concat(["--mark-notification-read", value]);
        markProcess.generation = hostGeneration;
        markProcess.running = true;
        return true;
    }

    function initialize(initialSettings) {
        if (settingsReady)
            return ;
        settings = initialSettings || {};
        settingsReady = true;
        automaticRefresh();
    }

    function startRefresh(automatic) {
        if (!settingsReady)
            return ;
        if (githubUrl === "") {
            loading = false;
            state = "error";
            message = "GitHub URL must be an HTTPS origin without a port or path.";
            return;
        }
        if (fetchProcess.running || markProcess.running || markQueue.length > 0) {
            if (!refreshQueued)
                refreshQueuedAutomatic = automatic;
            else if (!automatic)
                refreshQueuedAutomatic = false;
            refreshQueued = true;
            return ;
        }
        refreshQueued = false;
        refreshQueuedAutomatic = false;
        releasePendingNotificationReconciliation();
        loading = true;
        _stdout = "";
        _stderr = "";
        fetchProcess.command = command(automatic);
        fetchProcess.generation = hostGeneration;
        fetchProcess.running = true;
    }

    function refresh() {
        startRefresh(false);
    }

    function automaticRefresh() {
        startRefresh(true);
    }

    function apply(raw) {
        try {
            var data = JSON.parse(String(raw || ""));
            var incomingState = String(data.state || "error");
            var preserveReadyDashboard = incomingState === "rate-limited" && data.preserveDashboard === true && fetchedAt !== "";
            state = incomingState;
            message = String(data.message || "");
            if (!preserveReadyDashboard) {
                var previousAccount = accountId;
                login = String(data.login || "");
                accountId = String(data.accountId || "");
                // Also pick up a file first created by another panel since
                // this one tried to watch the previously missing directory.
                if (previousAccount === accountId)
                    failureDismissals.reload();
                fetchedRepositoryScope = String(data.repositoryScope || "owned");
                if (fetchedAt !== String(data.fetchedAt || ""))
                    runChecksPaused = false;
                fetchedAt = String(data.fetchedAt || "");
                notifications = visibleNotifications(data.notifications);
                notificationsRevision++;
                reviewRequests = Array.isArray(data.reviewRequests) ? data.reviewRequests : [];
                assignedIssues = Array.isArray(data.assignedIssues) ? data.assignedIssues : [];
                myPullRequests = Array.isArray(data.myPullRequests) ? data.myPullRequests : [];
                myPullRequestsTotal = Number(data.myPullRequestsTotal) || myPullRequests.length;
                actions = Array.isArray(data.actions) ? data.actions : [];
                failedActions = Array.isArray(data.failedActions) ? data.failedActions : [];
                var updates = {};
                for (var i = 0; i < actions.length; i++) {
                    var runId = String(actions[i].id);
                    if (runUpdates[runId]) updates[runId] = runUpdates[runId];
                }
                runUpdates = updates;
                mergeRunUpdates();
                hiddenFailedActionsCount = Number.isInteger(data.hiddenFailedActionsCount) && data.hiddenFailedActionsCount > 0 ? data.hiddenFailedActionsCount : 0;
                repositories = Array.isArray(data.repositories) ? data.repositories : [];
                contributions = data.contributions && Array.isArray(data.contributions.days) ? data.contributions : {total: 0, days: []};
                warnings = Array.isArray(data.warnings) ? data.warnings : [];
            }
            rateLimit = data.rateLimit || null;
        } catch (error) {
            state = "error";
            message = "GitHub returned an unreadable response.";
            warnings = [String(error)];
        }
    }

    function markNotificationRead(id) {
        var value = String(id || "");
        if (value === "" || githubUrl === "" || (hostGeneration > 0 && state === "loading"))
            return ;

        // Drop the row before GitHub round-trips. Opening a thread while a
        // refresh is already running used to no-op, so the icon stayed alarming
        // until the next poll even after the user had seen the notification.
        hideNotification(value);
        enqueueMark(value);
        startQueuedMark();
    }

    function canonicalNotificationTimestamp(value) {
        var text = String(value || "");
        if (!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$/.test(text))
            return "";

        var milliseconds = Date.parse(text);
        if (!isFinite(milliseconds) || new Date(milliseconds).toISOString().replace(".000Z", "Z") !== text)
            return "";

        return milliseconds <= Date.now() ? text : "";
    }

    // Capture the exact displayed boundary on the first click. A refresh must
    // finish before confirmation is prepared so unseen activity cannot be
    // marked read from the older displayed snapshot.
    function prepareMarkAllNotificationsRead() {
        if (notifications.length === 0 || loading || fetchProcess.running || markProcess.running)
            return "";

        var boundary = "";
        for (var i = 0; i < notifications.length; i++) {
            var updated = canonicalNotificationTimestamp(notifications[i].updatedAt);
            if (updated === "") {
                notificationActionStatus = "Refresh before marking everything read.";
                actionStatusTimer.restart();
                return "";
            }
            if (updated > boundary)
                boundary = updated;
        }

        var boundaryIds = [];
        for (var j = 0; j < notifications.length; j++) {
            if (String(notifications[j].updatedAt || "") !== boundary)
                continue;
            var id = String(notifications[j].id || "");
            if (!/^\d+$/.test(id)) {
                notificationActionStatus = "Refresh before marking everything read.";
                actionStatusTimer.restart();
                return "";
            }
            boundaryIds.push(id);
        }
        return JSON.stringify({boundary: boundary, boundaryIds: boundaryIds, revision: notificationsRevision});
    }

    function markAllNotificationsRead(prepared) {
        var confirmed = String(prepared || "");
        if (confirmed === "" || loading || fetchProcess.running || markProcess.running)
            return ;

        // Recompute immediately before starting. This protects non-panel callers
        // as well as the panel's revision-bound confirmation.
        if (confirmed !== prepareMarkAllNotificationsRead()) {
            notificationActionStatus = "Notifications changed. Confirm again.";
            actionStatusTimer.restart();
            return ;
        }

        var snapshot;
        try {
            snapshot = JSON.parse(confirmed);
        } catch (error) {
            notificationActionStatus = "Refresh before marking everything read.";
            actionStatusTimer.restart();
            return ;
        }

        actionStatusTimer.stop();
        markingAllNotifications = true;
        markingAllNotificationIds = hideAllNotifications();
        notificationActionStatus = "Marking all notifications read…";
        _markStdout = "";
        _markStderr = "";
        var commandLine = helperCommand().concat(["--mark-all-read-before", String(snapshot.boundary || "")]);
        for (var i = 0; i < snapshot.boundaryIds.length; i++)
            commandLine.push("--mark-boundary-notification", String(snapshot.boundaryIds[i]));
        markProcess.command = commandLine;
        markProcess.generation = hostGeneration;
        markProcess.running = true;
    }

    visible: false

    Timer {
        interval: root.refreshIntervalSec * 1000
        repeat: true
        running: root.settingsReady
        onTriggered: root.automaticRefresh()
    }

    // A full refresh costs six requests per repository, too many to repeat every
    // minute. Following a known run to its end costs one.
    Timer {
        objectName: "githubRunCheckTimer"
        interval: 60000
        repeat: true
        running: root.trackedRuns.length > 0
        onTriggered: root.checkRuns()
    }

    Process {
        id: runCheckProcess
        property int generation: 0

        running: false
        command: []
        onExited: function(exitCode) {
            if (generation === root.hostGeneration)
                root.applyRunChecks(runCheckOutput.text);
        }

        stdout: StdioCollector {
            id: runCheckOutput

            waitForEnd: true
        }

    }

    Timer {
        id: actionStatusTimer

        interval: 3000
        repeat: false
        onTriggered: root.notificationActionStatus = ""
    }

    Process {
        id: fetchProcess
        property int generation: 0

        running: false
        command: []
        onExited: function(exitCode) {
            root.loading = false;
            var stdout = String(output.text || root._stdout || "");
            var stderr = String(errors.text || root._stderr || "").trim();
            if (generation === root.hostGeneration) {
                if (stdout.trim() !== "") {
                    root.apply(stdout);
                } else {
                    root.state = "error";
                    root.message = stderr !== "" ? stderr : "GitHub data refresh failed.";
                }
            }
            if (root.startQueuedMark())
                return ;

            if (root.refreshQueued) {
                var automatic = root.refreshQueuedAutomatic;
                root.refreshQueued = false;
                root.refreshQueuedAutomatic = false;
                Qt.callLater(function() { root.startRefresh(automatic); });
            }
        }

        stdout: StdioCollector {
            id: output

            waitForEnd: true
            onStreamFinished: root._stdout = text
        }

        stderr: StdioCollector {
            id: errors

            waitForEnd: true
            onStreamFinished: root._stderr = text
        }

    }

    Process {
        id: markProcess
        property int generation: 0

        running: false
        command: []
        onExited: function(exitCode) {
            if (generation !== root.hostGeneration) {
                root.refreshQueued = false;
                Qt.callLater(root.automaticRefresh);
                return;
            }
            var response = null;
            try {
                response = JSON.parse(String(markOutput.text || root._markStdout || ""));
            } catch (error) {
            }
            var all = root.markingAllNotifications;
            var markedId = root.markingNotificationId;
            if (exitCode === 0 && response && response.state === "ready") {
                root.queueNotificationReconciliation(all ? root.markingAllNotificationIds : [markedId]);
                root.notificationActionStatus = all ? "Notifications marked read. Refreshing…" : "Notification marked read. Refreshing…";
            } else {
                var fallback = all ? "Could not mark all notifications read." : "Could not mark notification read.";
                root.notificationActionStatus = response && response.message ? String(response.message) : String(markErrors.text || root._markStderr || fallback).trim();
                if (all)
                    root.restoreHiddenNotifications(root.markingAllNotificationIds);
                else if (markedId !== "")
                    root.restoreHiddenNotification(markedId);
            }
            root.markingNotificationId = "";
            root.markingAllNotifications = false;
            root.markingAllNotificationIds = [];
            actionStatusTimer.restart();
            if (root.startQueuedMark())
                return ;

            // GitHub is authoritative after every attempt. This reconciles
            // successful, failed, and partially completed bulk operations.
            root.refreshQueued = false;
            Qt.callLater(root.refresh);
        }

        stdout: StdioCollector {
            id: markOutput

            waitForEnd: true
            onStreamFinished: root._markStdout = text
        }

        stderr: StdioCollector {
            id: markErrors

            waitForEnd: true
            onStreamFinished: root._markStderr = text
        }

    }

}
