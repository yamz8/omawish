// List records for the panel. Display only: the omawish script is what writes
// the file. Markup in a title is kept as text. The panel draws it with
// Text.PlainText, and a link is offered only when it is exactly an issue,
// pull request or discussion on omacom/omarchy.

var maxShown = 100
var maxShownTitle = 500
var maxLinks = 10
var linkKinds = { issue: true, pr: true, discussion: true, existing: true }

function parse(raw) {
  var empty = { ok: true, wishes: [] }
  var text = String(raw || "").trim()
  if (!text) return empty
  var data
  try {
    data = JSON.parse(text)
  } catch (e) {
    return { ok: false, wishes: [] }
  }
  if (!data || typeof data !== "object" || !Array.isArray(data.wishes))
    return { ok: false, wishes: [] }

  var wishes = []
  for (var i = 0; i < data.wishes.length && wishes.length < maxShown; i++) {
    var wish = normalize(data.wishes[i])
    if (wish) wishes.push(wish)
  }
  wishes.sort(byStatus)
  return { ok: true, wishes: wishes }
}

function normalize(value) {
  if (!value || typeof value !== "object") return null
  var id = String(value.id || "")
  if (!/^w[a-z0-9]+$/.test(id)) return null
  var title = clip(value.title, maxShownTitle)
  if (!title) return null
  // A 1.2 item may still say "scheduled": it is simply on the list.
  var status = String(value.status || "open")
  if (status !== "sent" && status !== "filed") status = "open"
  var links = normalizeLinks(value.links, value.url, value.filedAt)
  if (status === "filed" && links.length === 0) status = "open"
  return {
    id: id,
    title: title,
    status: status,
    links: links,
    createdAt: clip(value.createdAt, 40),
    sentAt: clip(value.sentAt, 40),
    filedAt: clip(value.filedAt, 40)
  }
}

// Links on an item, oldest first. A 1.2 item kept one discussion in .url.
function normalizeLinks(list, legacyUrl, legacyAt) {
  var links = []
  var seen = ({})
  var raw = Array.isArray(list) ? list.slice() : []
  if (legacyUrl) raw.unshift({ kind: "discussion", url: legacyUrl, at: legacyAt })
  for (var i = 0; i < raw.length; i++) {
    var item = raw[i]
    if (!item || typeof item !== "object") continue
    var kind = String(item.kind || "")
    if (!linkKinds[kind]) continue
    var url = safeUrl(item.url)
    if (!url || seen[url]) continue
    if (kind !== "existing" && urlKind(url) !== kind) continue
    seen[url] = true
    links.push({ kind: kind, url: url, number: url.split("/").pop(), at: clip(item.at, 40) })
  }
  return links.slice(-maxLinks)
}

function urlKind(url) {
  var match = /^https:\/\/github\.com\/omacom\/omarchy\/(issues|pull|discussions)\/[0-9]+$/.exec(url)
  if (!match) return ""
  return match[1] === "issues" ? "issue" : match[1] === "pull" ? "pr" : "discussion"
}

function latestLink(wish) {
  return wish && wish.links && wish.links.length > 0 ? wish.links[wish.links.length - 1] : null
}

// The panel's three sections.
function group(wish) {
  if (!wish) return "open"
  if (wish.status === "sent") return "agent"
  if (wish.status === "filed") return "filed"
  return "open"
}

function clip(value, max) {
  var text = String(value == null ? "" : value).replace(/[\u0000-\u001F\u007F]/g, " ").replace(/ +/g, " ").trim()
  if (text.length > max) text = text.slice(0, max).trim()
  return text
}

function safeUrl(value) {
  var url = String(value || "")
  if (!/^https:\/\/github\.com\/omacom\/omarchy\/(issues|pull|discussions)\/[0-9]+\/?$/.test(url)) return ""
  return url.replace(/\/$/, "")
}

function byStatus(a, b) {
  var rank = { open: 0, sent: 1, filed: 2 }
  var diff = (rank[a.status] || 0) - (rank[b.status] || 0)
  if (diff !== 0) return diff
  return String(b.createdAt).localeCompare(String(a.createdAt))
}

function openCount(wishes) {
  var count = 0
  var list = wishes || []
  for (var i = 0; i < list.length; i++)
    if (list[i] && list[i].status !== "filed") count++
  return count
}
