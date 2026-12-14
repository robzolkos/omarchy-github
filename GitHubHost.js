.pragma library

var defaultUrl = "https://github.com"
var originPattern = /^https:\/\/[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?)+$/

function normalize(setting) {
  var text = String(setting || "").trim()
  if (text === "") return defaultUrl
  var origin = text.toLowerCase().replace(/\/+$/, "")
  return origin.length <= 261 && originPattern.test(origin) ? origin : ""
}

function ownsUrl(origin, url) {
  if (origin.length > 261 || !originPattern.test(origin) || !url.startsWith(origin)) return false
  var suffix = url.slice(origin.length)
  return (suffix === "" || /^[/?#]/.test(suffix)) && !/[\\\u0000-\u0020\u007f]/.test(url)
}
