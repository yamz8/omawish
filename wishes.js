// Wishlist records for the panel. Display only: the omawish script is what
// writes the file. Markup in a title is kept as text. The panel draws it with
// Text.PlainText, and a discussion URL is offered only when it is exactly a
// GitHub discussion on omacom/omarchy.

var maxShown = 100
var maxShownTitle = 500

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
  var status = String(value.status || "open")
  if (status !== "open" && status !== "scheduled" && status !== "sent" && status !== "filed") status = "open"
  var sendAt = sendAtStamp(value.sendAt)
  if (status === "scheduled" && !sendAt) status = "open"
  if (status !== "scheduled") sendAt = ""
  return {
    id: id,
    title: title,
    status: status,
    url: safeUrl(value.url),
    sendAt: sendAt,
    createdAt: clip(value.createdAt, 40),
    sentAt: clip(value.sentAt, 40),
    filedAt: clip(value.filedAt, 40)
  }
}

function sendAtStamp(value) {
  var text = String(value || "")
  return /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$/.test(text) ? text : ""
}

function sendAtMs(iso) {
  if (!sendAtStamp(iso)) return NaN
  return Date.parse(iso)
}

function dueIds(wishes, now) {
  var ids = []
  var list = wishes || []
  for (var i = 0; i < list.length; i++) {
    var wish = list[i]
    if (!wish || wish.status !== "scheduled") continue
    var ms = sendAtMs(wish.sendAt)
    if (!isNaN(ms) && ms <= now) ids.push(wish.id)
  }
  return ids
}

function nextSendAt(wishes, now) {
  var best = ""
  var bestMs = Infinity
  var list = wishes || []
  for (var i = 0; i < list.length; i++) {
    var wish = list[i]
    if (!wish || wish.status !== "scheduled") continue
    var ms = sendAtMs(wish.sendAt)
    if (isNaN(ms) || ms <= now) continue
    if (ms < bestMs) {
      bestMs = ms
      best = wish.sendAt
    }
  }
  return best
}

function clip(value, max) {
  var text = String(value == null ? "" : value).replace(/[\u0000-\u001F\u007F]/g, " ").replace(/ +/g, " ").trim()
  if (text.length > max) text = text.slice(0, max).trim()
  return text
}

function safeUrl(value) {
  var url = String(value || "")
  return /^https:\/\/github\.com\/omacom\/omarchy\/discussions\/[0-9]+\/?$/.test(url) ? url : ""
}

function byStatus(a, b) {
  var rank = { open: 0, scheduled: 1, sent: 2, filed: 3 }
  var diff = (rank[a.status] || 0) - (rank[b.status] || 0)
  if (diff !== 0) return diff
  if (a.status === "scheduled") return String(a.sendAt).localeCompare(String(b.sendAt))
  return String(b.createdAt).localeCompare(String(a.createdAt))
}

function openCount(wishes) {
  var count = 0
  var list = wishes || []
  for (var i = 0; i < list.length; i++)
    if (list[i] && list[i].status !== "filed") count++
  return count
}
