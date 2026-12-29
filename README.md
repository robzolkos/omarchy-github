# Omarchy GitHub

Your GitHub work, directly in the Omarchy bar.

**Omarchy GitHub** turns the Octocat in your bar into a fast, keyboard-friendly command center for everything that needs your attention—without keeping another browser tab open.

![Omarchy GitHub dashboard showing notifications, review requests, and assigned issues](preview.png)

## Everything waiting for you, in one panel

The dashboard is ordered by urgency so the most actionable work appears first:

- **Contribution calendar** — your year on GitHub at a glance. The heatmap shades from the theme foreground, with each cell showing the contribution count on hover. Turn it off in settings if you do not want it, and choose whether it sits at the top, between activity and repositories, or at the very bottom.
- **Unread notifications** — open the related thread, mark it read in place, or clear the whole list
- **Review requests** — see pull requests waiting on your review
- **My pull requests** — track the pull requests you opened and the state of their checks
- **Assigned issues** — keep track of open issues assigned to you
- **Active GitHub Actions** — monitor queued, pending, requested, waiting, and running workflows
- **Recent workflow failures** — jump directly to failed, timed-out, or action-required runs. A later success in the same workflow, source branch (including forks), and trigger hides older failures without extra API requests.
- **Repositories** — browse the repositories you own, and optionally those you reach through an organization, with activity counts and shortcuts to pull requests, the default branch, and its latest commit.

Repository search, metric filters, and sorting make even large GitHub accounts manageable. Filter to repositories with issues, PRs, stars, or active Actions, then sort by the metric that matters.

## Highlights

- Native Omarchy Quattro bar widget with an Octocat icon
- Optional failures-only icon with a dot for waiting items, and an arc while workflows run
- Compact previews that keep busy accounts readable
- Direct links to notifications, pull requests, issues, workflow runs, and repositories
- One-click notification mark-as-read, confirmed by GitHub before removal
- Bulk mark-as-read behind a confirmation step, bounded to the threads on screen
- Complete paginated repository and notification fetching
- Configurable Actions scanning with bounded concurrency
- Graceful partial results when an endpoint or repository is unavailable
- Explicit logged-out, rate-limited, missing CLI, loading, and error states
- Mouse and keyboard navigation throughout
- Uses the existing GitHub CLI credential store—no token configuration or secret files

## Requirements

- Omarchy Quattro with shell plugin support
- [`gh`](https://cli.github.com/) on `PATH`
- [`jq`](https://jqlang.github.io/jq/)
- `flock` from util-linux; Omarchy includes it by default
- `sha256sum` from GNU coreutils; Omarchy includes it by default
- [`curl`](https://curl.se/); Omarchy includes it by default
- `wl-copy` (from `wl-clipboard`) for **Ask agent**; Omarchy includes it by default
- A Nerd Font; Omarchy includes one by default

Authenticate GitHub CLI before installing:

```bash
gh auth login
gh auth status
```

The `notifications` scope is required to read notifications and mark threads read. The `repo` scope may be required for private repositories, review requests, assigned issues, and Actions:

```bash
gh auth refresh -h github.com -s notifications -s repo
```

Omarchy GitHub delegates authentication entirely to `gh`. It never logs or persists your GitHub token. The helper derives a one-way in-memory fingerprint from the active token so cached dashboard data and rate-limit state cannot cross accounts; only that fingerprint is stored.

## Install

Install directly from GitHub and enable the widget:

```bash
omarchy plugin add https://github.com/robzolkos/omarchy-github.git --enable
```

The widget defaults to the right side of the bar. To choose its position interactively:

```bash
omarchy bar move robzolkos.github
```

Confirm the installation:

```bash
omarchy plugin list | grep robzolkos.github
```

### Update

```bash
omarchy plugin update robzolkos.github
```

If your Omarchy version only supports updating all third-party plugins:

```bash
omarchy plugin update
```

### Remove

```bash
omarchy plugin remove robzolkos.github
```

## Controls

| Input | Action |
| --- | --- |
| Hover Octocat | Preview unread notifications, failing PR checks, and unresolved workflow failures from the last dashboard snapshot |
| Left click Octocat | Open or close the dashboard |
| Right or middle click Octocat | Refresh |
| Click a row | Open it on GitHub; notification rows are also marked read |
| Gear button in the panel header | Open the settings page |
| **Ask agent** next to the gear | Write a private attention report and copy a prompt for your agent |
| Branch, pull request, and commit buttons on a repository | Open that view on GitHub |
| Check button on a notification | Mark the thread read immediately, then confirm with GitHub |
| **Mark all read** in the notifications footer | Arm the bulk mark-as-read |
| **Confirm?** on the armed button | Mark every notification on screen read |
| `j` / `k` or arrow keys | Move through visible rows |
| `Enter` / `Space` | Open the highlighted row |
| `m` | Mark the highlighted notification read |
| Check button on a failed run or red PR check, or `d` on the highlighted row | Dismiss that failure locally |
| `b` / `p` / `c` | Open the highlighted repository's default branch, pull requests, or latest commit |
| `/` | Focus repository search |
| `r` | Refresh |
| `Escape` in search | Clear search and return to row navigation |
| `Escape` elsewhere | Close the panel |

Rows open through `omarchy-launch-webapp` by default, so GitHub gets a dedicated app window rather than a tab in an already-crowded browser. That helper targets Chromium-based default browsers and falls back to `chromium.desktop`; if you have no Chromium-based browser, switch **Open links** to **Browser tab** and rows open through `xdg-open` using your default URL handler instead. This also lets a workspace-aware browser launcher choose the destination without a separate focus command switching workspaces first.

Activity sections show five items initially and expand to a bounded list of 25. **Open in GitHub** takes you to the corresponding complete GitHub view where one is available.

Failure dismissals survive a restart and are private to the signed-in GitHub account on this machine. A new failed run attempt or a new PR head commit can alert again. Dismissing a PR's red check keeps the PR link visible and does not change anything on GitHub.

The notifications footer also carries **Mark all read**. The first click captures the displayed notification snapshot and changes the label to **Confirm?**; only the second click sends the request. The confirmation lapses after a few seconds, when the panel closes, when a refresh changes the notification list, and whenever another mark is running. Notifications before the newest displayed second are handled in bulk, while displayed threads from that boundary second are marked by ID so same-second arrivals stay unread. The dashboard refreshes from GitHub after every attempt; large inboxes processed asynchronously may briefly retain threads that are already on their way out.

### Ask agent

Click the robot next to the gear to write a private report in your Wayland session’s runtime directory and copy a short prompt pointing to it. Paste that prompt into the coding agent of your choice. The widget doesn’t launch an agent, upload the report, or change anything on GitHub.

The report includes up to 20 items per group from the current dashboard: unread notifications, your PRs with failing checks, and unresolved workflow failures. GitHub text is bounded, stripped of control and bidirectional formatting characters, and labeled as untrusted data in a fenced JSON block. The prompt asks the agent to summarize and suggest next steps without following links or taking action. Comments and logs are not fetched, and no extra GitHub requests are made.

## Repository dashboard

Every listed repository includes:

- Open issue count
- Open pull request count
- Star count
- Active Actions count, when present
- Last-updated time

Use the filter chips to show all repositories or only repositories with a non-zero issue, PR, star, or active Actions count. Sort by update time, name, or any metric. Search always runs against the complete fetched repository list, even when rendered rows are capped.

## Settings

The everyday options — **Open links**, **Repository scope**, **Repositories to load**, **Refresh interval**, **Light the bar icon for**, **Alert on failed runs**, **Animate while workflows run**, and the archived, forked, and unlit-icon toggles — are also editable in the panel itself through the gear button in the header. Changes are written to the widget's entry in `shell.json` and apply immediately. The remaining options stay in Omarchy's bar widget settings.

Configure the widget through Omarchy's bar widget settings. Existing installations retain the narrower repository scope and bounded Actions scan:

| Setting | Default |
| --- | --- |
| GitHub URL | `https://github.com` |
| Refresh interval | 900 seconds (15 minutes) |
| Open links | **Web app window** |
| Include archived repositories | Off |
| Include forks | Off |
| Include contribution calendar | **On** |
| Calendar position | **Top** |
| Repository scope | **Owned** |
| Repositories to load | 100 |
| Include review requests and issues from archived repositories | Off |
| Include review requests on drafts | Off |
| Maximum displayed repositories | 25 |
| Actions scan | **Recent repositories** |
| Recent repository scan limit | 15 |
| Actions request concurrency | 6 |
| Failed Actions window | 7 days |
| Maximum failed Actions | 20 |
| Light the bar icon for | **Anything new** |
| Alert on failed runs | **Any run** |
| Animate while workflows run | **Off** |
| Keep the bar icon unlit | Off |

**Light the bar icon for** decides what counts as an alert. **Anything new** lights the icon for unread notifications, review requests, active Actions, and failing checks on your non-draft pull requests. **Only failures** lights it only for things that are broken, namely failed workflow runs and failing checks on your non-draft pull requests, and adds a small accent dot for things that are waiting: unread notifications, review requests, and runs awaiting approval. Dismissing a failure, or a later passing run, clears it.

**Alert on failed runs** applies to **Only failures**. **Runs I started** stops other people's failed runs, and most bot runs, from lighting the icon, which helps in busy organizations. They stay listed in the panel and hover preview. Failing checks on your own pull requests still light it, and runs awaiting approval still show the dot whoever started them.

**Animate while workflows run** circles the icon while a scanned workflow is in progress, either for **Runs I started** or **Any run**. Up to 10 active runs are checked once a minute, one request each and separately for each monitor's bar, so the animation stops soon after they finish. New runs are found by the normal refresh, so a run shorter than the refresh interval may never appear. It moves even when desktop animations are turned off, so leave it **Off** if you prefer no motion. **Keep the bar icon unlit** turns off the light, the dot, and the animation.

**GitHub Enterprise support is experimental.** The default GitHub.com setup has been tested live; Enterprise has not yet been verified on a real instance. To opt in, set **GitHub URL** to the instance's HTTPS hostname, without a port or path, and sign in to that exact host through `gh`:

```bash
gh auth login --hostname github.example.com
omarchy bar set robzolkos.github githubUrl "https://github.example.com"
```

Non-default hosts use the login stored for that host rather than ambient token variables. Each host has separate dashboard cache and local dismissal state. If you try Enterprise, let us know your server type and version and whether sign-in, opening links, and switching back to GitHub.com work. Please don't share tokens or private logs.

**Repository scope** controls both the repository dashboard and the candidate repositories for Actions scanning. **Owned and organizations** is opt-in. With the default **Recent repositories** scan, Actions requests remain capped to the 15 most recently updated repositories in that wider scope.

**Repositories to load** keeps only the most recently updated repositories in that scope, after archived repositories and forks are filtered out. The default is 100. Choose **All** to load every repository, which can take minutes in an organization with thousands of them. Any whole number from 1 to 5000 also works from the command line:

```bash
omarchy bar set robzolkos.github repositoryLimit 300
```

Actions scanning only covers loaded repositories, including with **All repositories**.

**All repositories** is also opt-in and starts six paginated Actions request streams per repository on every refresh. Combining it with **Owned and organizations** can consume substantial GitHub API capacity in large organizations. Use **Recent repositories** or **Off** for a bounded scan, and increase the refresh interval when broader monitoring is required.

Set these options from the command line after installing the plugin:

```bash
omarchy bar set robzolkos.github repositoryScope "Owned and organizations"
omarchy bar set robzolkos.github actionScanBehavior "Recent repositories"
```

Restore the narrowest behavior with:

```bash
omarchy bar set robzolkos.github repositoryScope "Owned"
omarchy bar set robzolkos.github actionScanBehavior "Off"
```

Review requests and assigned issues from archived repositories are hidden by default because archived repositories are read-only. Review requests on draft pull requests are also hidden by default, while teams that use drafts for early feedback can include them. Each behavior has its own setting.

## Local development

From an existing checkout, validate and test the plugin:

```bash
omarchy plugin validate .
tests/helper-test.sh
tests/cache-test.sh
tests/panel-source-test.sh
tests/service-source-test.sh
```

Install that checkout for local iteration:

```bash
omarchy plugin add "$PWD" --enable
```

The shell watches local plugin files, making QML iteration fast.

## How it works

`Service.qml` schedules an executable helper, `omarchy-github-fetch`, which uses `gh api` for authenticated GitHub data, falls back to the public profile contribution graph with `curl` when needed, and processes responses with `jq`.

- The signed-in GraphQL contribution calendar supplies contribution totals, daily counts, and levels. It buckets days in the time zone set on your GitHub account, which is what your profile shows you; the public profile fragment is rendered in UTC for anonymous requests and shifts evening activity onto the next day. The fragment remains a fallback if GraphQL is unavailable.
- GraphQL retrieves every repository in the configured scope and exact aggregate counts.
- REST retrieves notifications and workflow runs.
- GitHub issue search retrieves review requests and assigned issues.
- GraphQL search retrieves your authored pull requests together with the head commit's `statusCheckRollup`, so check state costs no extra request.
- Status-specific, paginated Actions requests prevent busy repositories from hiding active runs.
- Completed runs are server-bounded to the configured failure window.
- Independent requests allow successful sections to remain available when one endpoint fails.
- A private cache is bound to the active credential fingerprint and the options that shape fetched data. Refresh timing is recomputed from the current interval, and successful notification mutations invalidate the cached snapshot.
- After its persisted refresh gates, one `gh api --include /rate_limit` preflight reads core REST quota and server retry headers. A confirmed throttle without a server deadline uses a brief local retry guard, which is not shown as a GitHub reset time.

Run the helper directly to inspect its JSON output:

```bash
./omarchy-github-fetch --action-scan recent --action-repo-limit 15 | jq
```

## License

MIT
