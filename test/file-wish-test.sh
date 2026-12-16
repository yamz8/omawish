#!/bin/bash

# Item text must stay data. A title that looks like a command or like markup
# is stored and handed to the agent literally, the prompt points at Omarchy's
# omarchy-contribute skill, and a link that is not an omacom/omarchy issue,
# pull request or discussion is refused.

set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
script="$root/omawish"
tmp=$(mktemp -d)
export XDG_STATE_HOME="$tmp"
export OMAWISH_NO_NOTIFY=1
export OMARCHY_LANGUAGE_FILE=/nonexistent
export OMARCHY_PATH="$tmp/omarchy-root"
mkdir -p "$OMARCHY_PATH/default/agents/skills/omarchy-contribute"
touch "$OMARCHY_PATH/default/agents/skills/omarchy-contribute/SKILL.md"
trap 'rm -rf "$tmp"' EXIT

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

payload='$(touch '"$tmp"'/pwned) `touch '"$tmp"'/backtick` <img src="https://example.invalid/tracker">'
id=$("$script" add "$payload")
[[ $id =~ ^w[a-z0-9]+$ ]] || fail "bad id: $id"
[[ ! -e $tmp/pwned ]] || fail "title was executed"
[[ ! -e $tmp/backtick ]] || fail "backtick title was executed"

store="$tmp/omarchy/omawish/wishes.json"
stored=$(jq -r --arg id "$id" '.wishes[] | select(.id == $id) | .title' "$store")
[[ $stored == "$payload" ]] || fail "stored title changed: $stored"
has_detail=$(jq -r --arg id "$id" '.wishes[] | select(.id == $id) | has("detail")' "$store")
[[ $has_detail == false ]] || fail "note field was stored"

prompt=$("$script" contribute --print "$id")
grep -F "$payload" <<<"$prompt" >/dev/null || fail "prompt dropped the markup title"
grep -F 'note:' <<<"$prompt" >/dev/null && fail "prompt still has a note line"
grep -F 'Use the omarchy-contribute skill' <<<"$prompt" >/dev/null || fail "prompt did not name omarchy-contribute"
grep -F "$OMARCHY_PATH/default/agents/skills/omarchy-contribute/SKILL.md" <<<"$prompt" >/dev/null || fail "prompt did not give the skill path"
grep -F "record $id <issue|pr|discussion|existing> <url>" <<<"$prompt" >/dev/null || fail "prompt did not say how to report back"
grep -F 'gh discussion create' <<<"$prompt" >/dev/null && fail "prompt restates the skill's filing steps"
[[ ! -e $tmp/pwned ]] || fail "prompt executed the title"
"$script" contribute --print --agent 'claude;touch x' "$id" 2>/dev/null && fail "accepted an agent id with a command in it"
status=$(jq -r --arg id "$id" '.wishes[] | select(.id == $id) | .status' "$store")
[[ $status == open ]] || fail "--print marked the wish sent"

"$script" schedule "$id" 15 2>/dev/null && fail "schedule is still a command"
"$script" claim "$id"
status=$(jq -r --arg id "$id" '.wishes[] | select(.id == $id) | .status' "$store")
[[ $status == sent ]] || fail "claim did not stick"
"$script" claim "$id" || fail "a stranded item could not be sent again"
"$script" mark-open "$id"

# A 1.2 item may still be "scheduled", and its timer runs `file <id>` when it
# fires. That only puts the item back on the list.
schedule_by_hand() {
  jq --arg id "$1" '.wishes |= map(if .id == $id then .status = "scheduled" | .sendAt = "2026-01-01T00:00:00Z" else . end)' \
    "$store" >"$store.tmp" && mv "$store.tmp" "$store"
}
schedule_by_hand "$id"
"$script" file "$id"
status=$(jq -r --arg id "$id" '.wishes[] | select(.id == $id) | .status' "$store")
send_at=$(jq -r --arg id "$id" '.wishes[] | select(.id == $id) | .sendAt // "none"' "$store")
[[ $status == open && $send_at == none ]] || fail "an old timer's file left the item $status ($send_at)"
"$script" file "$id" || fail "a second old timer failed"
"$script" file wgone000 || fail "an old timer for a removed item failed"

"$script" mark-sent "$id"
[[ ! -e $tmp/pwned ]] || fail "mark-sent executed the title"
status=$(jq -r --arg id "$id" '.wishes[] | select(.id == $id) | .status' "$store")
[[ $status == sent ]] || fail "mark-sent did not stick"
"$script" mark-open "$id"
status=$(jq -r --arg id "$id" '.wishes[] | select(.id == $id) | .status' "$store")
[[ $status == open ]] || fail "mark-open did not stick"

if "$script" record "$id" issue 'https://evil.example/omacom/omarchy/issues/1' 2>/dev/null; then
  fail "accepted a non-Omarchy URL"
fi
if "$script" record "$id" issue 'https://github.com/omacom/omarchy/issues/42;touch '"$tmp"'/url-pwned' 2>/dev/null; then
  fail "accepted a URL with a command suffix"
fi
[[ ! -e $tmp/url-pwned ]] || fail "rejected URL was executed"
if "$script" record "$id" issue 'https://github.com/omacom/omarchy/pull/42' 2>/dev/null; then
  fail "accepted a pull request recorded as an issue"
fi
if "$script" record "$id" bogus 'https://github.com/omacom/omarchy/issues/42' 2>/dev/null; then
  fail "accepted an unknown kind"
fi
"$script" mark-filed "$id" 'https://github.com/omacom/omarchy/discussions/42'
"$script" record "$id" issue 'https://github.com/omacom/omarchy/issues/77/'
"$script" record "$id" pr 'https://github.com/omacom/omarchy/pull/78'
"$script" record "$id" pr 'https://github.com/omacom/omarchy/pull/78'
links=$(jq -c --arg id "$id" '[.wishes[] | select(.id == $id) | .links[] | [.kind, .url]]' "$store")
[[ $links == '[["discussion","https://github.com/omacom/omarchy/discussions/42"],["issue","https://github.com/omacom/omarchy/issues/77"],["pr","https://github.com/omacom/omarchy/pull/78"]]' ]] \
  || fail "links not kept in order without duplicates: $links"
status=$(jq -r --arg id "$id" '.wishes[] | select(.id == $id) | .status' "$store")
[[ $status == filed ]] || fail "record did not mark it filed"
"$script" claim "$id"
"$script" mark-open "$id"
status=$(jq -r --arg id "$id" '.wishes[] | select(.id == $id) | .status' "$store")
[[ $status == filed ]] || fail "putting back an item with links lost its filed state"

# A 1.2 item kept its discussion in .url; recording a new link keeps it.
legacy=$("$script" add "Legacy")
tmpstore=$(mktemp)
jq --arg id "$legacy" '.wishes |= map(if .id == $id then .status = "filed" | .url = "https://github.com/omacom/omarchy/discussions/5" | del(.links) else . end)' "$store" >"$tmpstore"
mv "$tmpstore" "$store"
"$script" record "$legacy" pr 'https://github.com/omacom/omarchy/pull/6'
links=$(jq -c --arg id "$legacy" '[.wishes[] | select(.id == $id) | .links[] | .kind]' "$store")
[[ $links == '["discussion","pr"]' ]] || fail "legacy discussion was dropped: $links"
has_url=$(jq -r --arg id "$legacy" '.wishes[] | select(.id == $id) | has("url")' "$store")
[[ $has_url == false ]] || fail "legacy url field was kept"
"$script" remove "$legacy"

# The handoff, with stand-ins for omarchy-agent and omarchy-default-agent.
# With no default agent the prompt goes to the clipboard and the agents
# panel, so the item stays where it was; with one, it is with your agent.
bin="$tmp/bin"
mkdir -p "$bin"
cat >"$bin/omarchy-agent" <<'EOF'
#!/bin/bash
printf '%s\n' "$@" >"$OMAWISH_TEST_ARGS"
EOF
cat >"$bin/omarchy-default-agent" <<'EOF'
#!/bin/bash
[[ -n ${OMAWISH_TEST_AGENT:-} ]] && echo "$OMAWISH_TEST_AGENT"
exit 0
EOF
chmod +x "$bin/omarchy-agent" "$bin/omarchy-default-agent"
export OMAWISH_TEST_ARGS="$tmp/agent-args"
hand=$("$script" add "Hand me over")
PATH="$bin:$PATH" "$script" contribute "$hand"
status=$(jq -r --arg id "$hand" '.wishes[] | select(.id == $id) | .status' "$store")
[[ $status == open ]] || fail "marked with your agent when there was no agent: $status"
grep -qx -- --pick "$OMAWISH_TEST_ARGS" || fail "handoff did not use --pick"
PATH="$bin:$PATH" OMAWISH_TEST_AGENT=claude "$script" contribute "$hand"
status=$(jq -r --arg id "$hand" '.wishes[] | select(.id == $id) | .status' "$store")
[[ $status == sent ]] || fail "not with your agent after a handoff: $status"
PATH="$bin:$PATH" "$script" contribute --agent codex "$hand"
[[ $(head -2 "$OMAWISH_TEST_ARGS" | tr '\n' ' ') == "--agent codex " ]] || fail "--agent was not passed through"
"$script" remove "$hand"

# Item text reaches a notification only as its plain-text headline, behind a
# fixed prefix, never as the markup description or as an option.
cat >"$bin/omarchy-notification-send" <<'EOF'
#!/bin/bash
printf '%s\n' "$@" >"$OMAWISH_TEST_NOTE"
EOF
chmod +x "$bin/omarchy-notification-send"
export OMAWISH_TEST_NOTE="$tmp/note-args"
for title in '--sticky' '<b>x</b><img src="https://example.invalid/t">'; do
  noted=$("$script" add "$title")
  rm -f -- "$OMAWISH_TEST_NOTE"
  schedule_by_hand "$noted"
  PATH="$bin:$PATH" OMAWISH_NO_NOTIFY='' "$script" file "$noted"
  [[ ! -e $OMAWISH_TEST_NOTE ]] || fail "an old timer posted a notification"
  PATH="$bin:$PATH" OMAWISH_NO_NOTIFY='' "$script" record "$noted" issue 'https://github.com/omacom/omarchy/issues/9'
  mapfile -t note <"$OMAWISH_TEST_NOTE"
  [[ ${note[2]} == "Filed: $title" ]] || fail "record headline not prefixed: ${note[2]}"
  [[ ${note[3]} == "Issue #9 on Omarchy" ]] || fail "record description is not the fixed string: ${note[3]}"
  "$script" remove "$noted"
done

if "$script" add '   '; then fail "accepted an empty title"; fi
long=$(python3 -c 'print("a"*201)')
if "$script" add "$long"; then fail "accepted an over-long title"; fi
"$script" remove "$id"
left=$(jq '.wishes | length' "$store")
[[ $left == 0 ]] || fail "remove left $left wishes"

node "$root/test/wishes-test.js"

echo "ok"
