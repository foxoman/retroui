#!/bin/sh
# (0.99.54) What each control looks like in every look, light and dark, beside the last release: both trees'
# pictures made (tools/shots.nim, some 3,700 each, no window), a page of what changed (tools/lookdiff.nim).
#
#   sh tools/lookdiff.sh [REF] [OUT.html]      (REF: a tag, a commit; the last tag before this commit's when none
#                                               is said. OUT: build/looks/index.html)
#
# Says what changed; whether it was meant to is for whoever looks. In the CI: "Looks", the page kept with the run.
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
set -e
cd "$(dirname "$0")/.."
top=$PWD
ref=$1
out=${2:-build/looks/index.html}
now=$(sed -n 's/^version *= *"\(.*\)"/\1/p' retroui.nimble)
if [ -z "$ref" ]; then
  ref=$(git describe --tags --abbrev=0 --match 'v*' 2> /dev/null) || {
    echo "lookdiff: no release's tag before this commit (git fetch --tags)"; exit 1; }
  # (this tree is that release: the one before it)
  [ "v$now" = "$ref" ] && ref=$(git describe --tags --abbrev=0 --match 'v*' "$ref~1")
fi
work=$(mktemp -d)
trap 'git -C "$top" worktree remove --force "$work/tree" 2> /dev/null; rm -rf "$work"' EXIT
git worktree add -q --detach "$work/tree" "$ref"
[ "v$now" = "$ref" ] && now="this tree"

pictures() {   # (a tree, the folder its pictures go to)
  ( cd "$1"
    nim c -d:release --hints:off --warnings:off --nimcache:"$work/nc-$(basename "$2")" -o:"$work/shots-$(basename "$2")" tools/shots.nim
    SHOTS_AUDIT="$work/$(basename "$2").tsv" SHOTS_AUDIT_ALL="$2" "$work/shots-$(basename "$2")" > "$work/said" ||
      { [ -s "$work/$(basename "$2").tsv" ] || { cat "$work/said"; exit 1; }; }     # (findings are ci.yml's to fail)
    echo "lookdiff: $1: $(ls "$2" | wc -l) pictures" )
}
# (one after the other: the sample home is one folder)
pictures "$work/tree" "$work/before"
pictures "$top" "$work/after"
mkdir -p "$(dirname "$out")"
nim c -d:release --hints:off --warnings:off --nimcache:"$work/nc-diff" -o:"$work/lookdiff" tools/lookdiff.nim
"$work/lookdiff" "$work/before" "$work/after" "$out" "$ref" "$now" | tee "$work/said"
if [ -n "$GITHUB_STEP_SUMMARY" ]; then
  { echo "### Looks: $now beside $ref"; echo; echo '```'; cat "$work/said"; echo '```'; } >> "$GITHUB_STEP_SUMMARY"
fi
