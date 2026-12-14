import QtQml
import "GitHubHost.js" as GitHubHost

QtObject {
  property string linkBehavior: "Web app window"
  property string githubUrl: GitHubHost.defaultUrl

  signal browserLaunchRequested(var argv)
  signal webAppLaunchRequested(var argv)

  function isAllowedUrl(url) {
    // API data cannot select another origin or opt the launcher out of HTTPS.
    return GitHubHost.ownsUrl(githubUrl, String(url || ""))
  }

  function openUrl(url) {
    var value = String(url || "")
    if (!isAllowedUrl(value)) return false

    if (linkBehavior === "Browser tab")
      browserLaunchRequested(["xdg-open", value])
    else
      webAppLaunchRequested(["omarchy-launch-webapp", value])
    return true
  }
}
