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

# A second machine clones, adds a wish, and syncs it back.
machine_b=$tmp/machine-b
mkdir -p "$machine_b/omarchy"
git clone --quiet "$tmp/origin.git" "$machine_b/omarchy/omawish"
touch "$machine_b/omarchy/omawish/repo.on"
b_id=$(XDG_STATE_HOME="$machine_b" "$script" add "from machine b")
XDG_STATE_HOME="$machine_b" "$script" repo sync
"$script" repo sync
have_b=$(jq -r --arg id "$b_id" '.wishes[] | select(.id == $id) | .title' "$tmp/state/omarchy/omawish/wishes.json")
[[ $have_b == "from machine b" ]] || fail "machine A did not receive machine B"
XDG_STATE_HOME="$machine_b" "$script" repo sync
have_a_on_b=$(XDG_STATE_HOME="$machine_b" jq -r --arg id "$id" '.wishes[] | select(.id == $id) | .title' "$machine_b/omarchy/omawish/wishes.json")
[[ $have_a_on_b == "$payload" ]] || fail "machine B lost machine A's wish"

# A filed copy of the same wish wins over an older open copy.
jq --arg id "$id" '.wishes |= map(if .id == $id then .status = "filed" | .url = "https://github.com/omacom/omarchy/discussions/7" | .filedAt = "2099-06-01T00:00:00Z" else . end)' \
  "$machine_b/omarchy/omawish/wishes.json" >"$machine_b/omarchy/omawish/wishes.json.new"
mv "$machine_b/omarchy/omawish/wishes.json.new" "$machine_b/omarchy/omawish/wishes.json"
git -C "$machine_b/omarchy/omawish" add -- wishes.json
git -C "$machine_b/omarchy/omawish" commit -q -m "Update wishlist"
git -C "$machine_b/omarchy/omawish" push -q origin HEAD
"$script" repo sync
filed=$(jq -r --arg id "$id" '.wishes[] | select(.id == $id) | .status' "$tmp/state/omarchy/omawish/wishes.json")
[[ $filed == filed ]] || fail "filed status did not win"

# A wish removed on one machine while the other changed the list stays removed
# after the conflicting merge, and a README edited on both sides keeps ours.
XDG_STATE_HOME="$machine_b" "$script" repo sync
gone_id=$("$script" add "remove me")
"$script" repo sync
XDG_STATE_HOME="$machine_b" "$script" repo sync
"$script" remove "$gone_id"
printf 'local readme\n' >"$tmp/state/omarchy/omawish/README.md"
"$script" add "local change" >/dev/null
b_new=$(XDG_STATE_HOME="$machine_b" "$script" add "b change while a removes")
printf 'other readme\n' >"$machine_b/omarchy/omawish/README.md"
XDG_STATE_HOME="$machine_b" "$script" add "touch readme commit" >/dev/null
XDG_STATE_HOME="$machine_b" "$script" repo sync
"$script" repo sync
list=$tmp/state/omarchy/omawish/wishes.json
[[ -z $(jq -r --arg id "$gone_id" '.wishes[] | select(.id == $id) | .id' "$list") ]] || fail "removed wish came back"
[[ -n $(jq -r --arg id "$b_new" '.wishes[] | select(.id == $id) | .id' "$list") ]] || fail "conflicting merge dropped B's wish"
[[ $(cat "$tmp/state/omarchy/omawish/README.md") == "local readme" ]] || fail "README conflict did not keep ours"
[[ -z $(git -C "$tmp/state/omarchy/omawish" diff --name-only --diff-filter=U) ]] || fail "merge left conflicts"
XDG_STATE_HOME="$machine_b" "$script" repo sync
[[ -z $(jq -r --arg id "$gone_id" '.wishes[] | select(.id == $id) | .id' "$machine_b/omarchy/omawish/wishes.json") ]] \
  || fail "machine B kept the removed wish"

# A machine with no git identity still commits.
(
  export XDG_STATE_HOME="$tmp/noident" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  unset GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL EMAIL
  "$script" repo on
  "$script" add "no identity" >/dev/null
  [[ $(git -C "$tmp/noident/omarchy/omawish" log --format=%an -1) == Omawish ]] || fail "no-identity commit missing"
)

if "$script" repo github; then
  fail "github ran with OMAWISH_NO_GH"
fi

echo "ok"
