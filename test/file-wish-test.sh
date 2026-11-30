#!/bin/bash

# Wish text must stay data. A title that looks like a command or like markup
# is stored and handed to the agent literally, and a discussion URL that is
# not an omacom/omarchy discussion is refused.

set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
script="$root/omawish"
tmp=$(mktemp -d)
export XDG_STATE_HOME="$tmp"
export OMAWISH_NO_TIMER=1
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

prompt=$("$script" file --print "$id")
grep -F "$payload" <<<"$prompt" >/dev/null || fail "prompt dropped the markup title"
grep -F 'note:' <<<"$prompt" >/dev/null && fail "prompt still has a note line"
grep -F "$root/SKILL.md" <<<"$prompt" >/dev/null || fail "prompt did not point at the skill"
status=$(jq -r --arg id "$id" '.wishes[] | select(.id == $id) | .status' "$store")
[[ $status == open ]] || fail "--print marked the wish sent"

if "$script" schedule "$id" '15;touch '"$tmp"'/scheduled-pwned'; then
  fail "accepted minutes with a command suffix"
fi
[[ ! -e $tmp/scheduled-pwned ]] || fail "scheduled minutes were executed"
when=$("$script" schedule "$id" 15)
[[ $when =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]] || fail "bad send time: $when"
[[ $(date -d "$when" +%s) -gt $(date +%s) ]] || fail "send time is not in the future"
status=$(jq -r --arg id "$id" '.wishes[] | select(.id == $id) | .status' "$store")
[[ $status == scheduled ]] || fail "schedule did not stick"
[[ ! -e $tmp/pwned ]] || fail "schedule executed the title"
"$script" unschedule "$id"
status=$(jq -r --arg id "$id" '.wishes[] | select(.id == $id) | .status' "$store")
send_at=$(jq -r --arg id "$id" '.wishes[] | select(.id == $id) | .sendAt' "$store")
[[ $status == open && -z $send_at ]] || fail "unschedule left a schedule"
"$script" claim "$id"
status=$(jq -r --arg id "$id" '.wishes[] | select(.id == $id) | .status' "$store")
[[ $status == sent ]] || fail "claim did not stick"
if "$script" claim "$id"; then fail "second claim succeeded"; fi
"$script" mark-open "$id"

"$script" mark-sent "$id"
[[ ! -e $tmp/pwned ]] || fail "mark-sent executed the title"
status=$(jq -r --arg id "$id" '.wishes[] | select(.id == $id) | .status' "$store")
[[ $status == sent ]] || fail "mark-sent did not stick"
"$script" mark-open "$id"
status=$(jq -r --arg id "$id" '.wishes[] | select(.id == $id) | .status' "$store")
[[ $status == open ]] || fail "mark-open did not stick"

if "$script" mark-filed "$id" 'https://evil.example/discussions/1'; then
  fail "accepted a non-Omarchy URL"
fi
if "$script" mark-filed "$id" 'https://github.com/omacom/omarchy/discussions/42;touch /tmp/omawish-pwned'; then
  fail "accepted a URL with a command suffix"
fi
[[ ! -e /tmp/omawish-pwned ]] || fail "rejected URL was executed"
"$script" mark-filed "$id" 'https://github.com/omacom/omarchy/discussions/42'
url=$(jq -r --arg id "$id" '.wishes[] | select(.id == $id) | .url' "$store")
[[ $url == 'https://github.com/omacom/omarchy/discussions/42' ]] || fail "filed URL not stored"

if "$script" add '   '; then fail "accepted an empty title"; fi
long=$(python3 -c 'print("a"*201)')
if "$script" add "$long"; then fail "accepted an over-long title"; fi
"$script" remove "$id"
left=$(jq '.wishes | length' "$store")
[[ $left == 0 ]] || fail "remove left $left wishes"

node "$root/test/wishes-test.js"

echo "ok"
