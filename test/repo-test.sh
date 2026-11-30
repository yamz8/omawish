#!/bin/bash

# The wishlist repo is optional. Wish text stays file content, and a sync
# unions wishes by id instead of dropping one side.

set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
script="$root/omawish"
tmp=$(mktemp -d)
export XDG_STATE_HOME="$tmp/state"
export OMAWISH_NO_TIMER=1
export OMAWISH_NO_GH=1
trap 'rm -rf "$tmp"' EXIT

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

payload='$(touch '"$tmp"'/pwned) <img src="https://example.invalid/tracker">'
status=$("$script" repo status)
[[ $(jq -r .enabled <<<"$status") == false ]] || fail "repo started enabled"

"$script" repo on
status=$("$script" repo status)
[[ $(jq -r .enabled <<<"$status") == true ]] || fail "repo on did not stick"
[[ -d $tmp/state/omarchy/omawish/.git ]] || fail "no git repo"

id=$("$script" add "$payload")
[[ ! -e $tmp/pwned ]] || fail "repo commit executed the title"
stored=$(git -C "$tmp/state/omarchy/omawish" show HEAD:wishes.json | jq -r --arg id "$id" '.wishes[] | select(.id == $id) | .title')
[[ $stored == "$payload" ]] || fail "committed title changed: $stored"

"$script" repo off
before=$(git -C "$tmp/state/omarchy/omawish" rev-parse HEAD)
"$script" add "after off"
after=$(git -C "$tmp/state/omarchy/omawish" rev-parse HEAD)
[[ $before == "$after" ]] || fail "repo off still committed"
[[ -d $tmp/state/omarchy/omawish/.git ]] || fail "repo off deleted history"

# Two copies and a bare remote. The other side adds a wish, then sync unions them.
git clone --bare --quiet "$tmp/state/omarchy/omawish" "$tmp/origin.git"
git -C "$tmp/state/omarchy/omawish" remote add origin "$tmp/origin.git"
git -C "$tmp/state/omarchy/omawish" push -q -u origin HEAD
git clone --quiet "$tmp/origin.git" "$tmp/other"
printf '%s\n' '{"wishes":[{"id":"wother1","title":"from other","status":"open","url":"","sendAt":"","createdAt":"2099-01-01T00:00:00Z","sentAt":"","filedAt":""}]}' \
  >"$tmp/other/wishes.json"
git -C "$tmp/other" add -- wishes.json
git -C "$tmp/other" commit -q -m "Update wishlist"
git -C "$tmp/other" push -q origin HEAD

touch "$tmp/state/omarchy/omawish/repo.on"
"$script" repo sync
have_other=$(jq -r '.wishes[] | select(.id == "wother1") | .title' "$tmp/state/omarchy/omawish/wishes.json")
have_local=$(jq -r --arg id "$id" '.wishes[] | select(.id == $id) | .title' "$tmp/state/omarchy/omawish/wishes.json")
[[ $have_other == "from other" ]] || fail "sync dropped the other wish"
[[ $have_local == "$payload" ]] || fail "sync dropped the local wish"
[[ ! -e $tmp/pwned ]] || fail "sync executed the title"

if "$script" repo github; then
  fail "github ran with OMAWISH_NO_GH"
fi

echo "ok"
