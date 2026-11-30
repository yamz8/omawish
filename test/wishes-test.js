const fs = require("fs")
const vm = require("vm")
const path = require("path")

const sandbox = {}
vm.createContext(sandbox)
vm.runInContext(
  fs.readFileSync(path.join(__dirname, "..", "wishes.js"), "utf8") +
    "\nthis.parse = parse; this.safeUrl = safeUrl; this.openCount = openCount; this.dueIds = dueIds; this.nextSendAt = nextSendAt;",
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
      id: "wbadtime",
      title: "Broken schedule",
      status: "scheduled",
      sendAt: "$(date)",
      createdAt: "2026-01-03T00:00:00Z"
    },
    {
      id: "wdue111",
      title: "Due",
      status: "scheduled",
      sendAt: "2026-01-01T00:00:00Z",
      createdAt: "2026-01-01T00:00:00Z"
    },
    {
      id: "wlater1",
      title: "Later",
      status: "scheduled",
      sendAt: "2099-01-01T00:00:00Z",
      createdAt: "2026-01-01T00:00:00Z"
    },
    { id: "../etc/passwd", title: "nope", status: "open" }
  ]
}))

if (!parsed.ok) throw new Error("valid file was rejected")
if (parsed.wishes.length !== 5) throw new Error("unexpected wish count: " + parsed.wishes.length)
const filed = parsed.wishes.find((wish) => wish.id === "wabc123")
if (!filed) throw new Error("markup wish missing")
if (filed.title !== markup) throw new Error("markup title was rewritten: " + filed.title)
if (filed.detail !== undefined) throw new Error("note was kept on the display record")
if (filed.url !== "") throw new Error("unsafe url was kept: " + filed.url)
const open = parsed.wishes.find((wish) => wish.id === "wdef456")
if (open.url !== "https://github.com/omacom/omarchy/discussions/9") throw new Error("safe url was dropped")
const broken = parsed.wishes.find((wish) => wish.id === "wbadtime")
if (!broken || broken.status !== "open" || broken.sendAt !== "") throw new Error("bad sendAt stayed scheduled")
const now = Date.parse("2026-06-01T00:00:00Z")
const due = sandbox.dueIds(parsed.wishes, now)
if (due.length !== 1 || due[0] !== "wdue111") throw new Error("due ids wrong: " + due.join(","))
if (sandbox.nextSendAt(parsed.wishes, now) !== "2099-01-01T00:00:00Z") throw new Error("next send was not the future one")
if (sandbox.openCount(parsed.wishes) !== 4) throw new Error("open count dropped a waiting wish")
if (sandbox.parse("{").ok) throw new Error("corrupt json was accepted")
if (sandbox.safeUrl("https://github.com/omacom/omarchy/discussions/9/extra") !== "")
  throw new Error("url with a suffix was accepted")
