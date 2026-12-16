const fs = require("fs")
const vm = require("vm")
const path = require("path")

const sandbox = {}
vm.createContext(sandbox)
vm.runInContext(
  fs.readFileSync(path.join(__dirname, "..", "wishes.js"), "utf8") +
    "\nthis.parse = parse; this.safeUrl = safeUrl; this.openCount = openCount; this.group = group; this.latestLink = latestLink;",
  sandbox
)

const markup = '<img src="https://example.invalid/tracker">'
const parsed = sandbox.parse(JSON.stringify({
  wishes: [
    {
      id: "wabc123",
      title: markup,
      detail: "$(id)",
      status: "filed",
      url: "https://evil.example/discussions/1",
      createdAt: "2026-01-02T00:00:00Z"
    },
    {
      id: "wdef456",
      title: "A real wish",
      status: "open",
      url: "https://github.com/omacom/omarchy/discussions/9",
      createdAt: "2026-01-01T00:00:00Z"
    },
    {
      id: "wold121",
      title: "Scheduled in 1.2",
      status: "scheduled",
      sendAt: "2099-01-01T00:00:00Z",
      createdAt: "2026-01-03T00:00:00Z"
    },
    {
      id: "wweird1",
      title: "Unknown status",
      status: "$(date)",
      createdAt: "2026-01-01T00:00:00Z"
    },
    { id: "../etc/passwd", title: "nope", status: "open" }
  ]
}))

if (!parsed.ok) throw new Error("valid file was rejected")
if (parsed.wishes.length !== 4) throw new Error("unexpected wish count: " + parsed.wishes.length)
const marked = parsed.wishes.find((wish) => wish.id === "wabc123")
if (!marked) throw new Error("markup wish missing")
if (marked.title !== markup) throw new Error("markup title was rewritten: " + marked.title)
if (marked.detail !== undefined) throw new Error("note was kept on the display record")
if (marked.links.length !== 0) throw new Error("unsafe url was kept")
if (marked.status !== "open") throw new Error("filed with no safe link stayed filed")
const legacy = parsed.wishes.find((wish) => wish.id === "wdef456")
if (legacy.links.length !== 1 || legacy.links[0].kind !== "discussion" || legacy.links[0].number !== "9")
  throw new Error("1.2 discussion url was not carried into links")
const old = parsed.wishes.find((wish) => wish.id === "wold121")
if (!old || old.status !== "open" || old.sendAt !== undefined) throw new Error("a 1.2 scheduled item is not simply open")
if (parsed.wishes.find((wish) => wish.id === "wweird1").status !== "open") throw new Error("unknown status was kept")
if (sandbox.openCount(parsed.wishes) !== 4) throw new Error("open count wrong: " + sandbox.openCount(parsed.wishes))
if (sandbox.parse("{").ok) throw new Error("corrupt json was accepted")
if (sandbox.safeUrl("https://github.com/omacom/omarchy/discussions/9/extra") !== "")
  throw new Error("url with a suffix was accepted")

// Links: kinds must match their URL, duplicates collapse, order is kept.
const linked = sandbox.parse(JSON.stringify({
  wishes: [
    {
      id: "wlinks1",
      title: "Linked",
      status: "filed",
      createdAt: "2026-01-01T00:00:00Z",
      links: [
        { kind: "discussion", url: "https://github.com/omacom/omarchy/discussions/1" },
        { kind: "issue", url: "https://github.com/omacom/omarchy/pull/2" },
        { kind: "pr", url: "https://github.com/omacom/omarchy/pull/3" },
        { kind: "pr", url: "https://github.com/omacom/omarchy/pull/3" },
        { kind: "existing", url: "https://github.com/omacom/omarchy/issues/4/" },
        { kind: "script", url: "https://github.com/omacom/omarchy/issues/5" },
        { kind: "issue", url: "javascript:alert(1)" }
      ]
    },
    { id: "wsent11", title: "Sent", status: "sent", createdAt: "2026-01-01T00:00:00Z" },
    { id: "wopen11", title: "Open", status: "open", createdAt: "2026-01-01T00:00:00Z" }
  ]
})).wishes
const links = linked.find((wish) => wish.id === "wlinks1").links
const kinds = links.map((link) => link.kind + ":" + link.number).join(",")
if (kinds !== "discussion:1,pr:3,existing:4") throw new Error("links not filtered: " + kinds)
if (links[2].url !== "https://github.com/omacom/omarchy/issues/4") throw new Error("trailing slash kept")
if (sandbox.latestLink(linked.find((wish) => wish.id === "wlinks1")).number !== "4") throw new Error("latest link wrong")
const groups = linked.map((wish) => sandbox.group(wish)).join(",")
if (groups !== "open,agent,filed") throw new Error("sections out of order: " + groups)

console.log("ok")
