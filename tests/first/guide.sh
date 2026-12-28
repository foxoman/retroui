#!/bin/sh
# The page a newcomer starts at -- tutorials/00-start-here -- done as it is written (0.99.54): its marked commands run
# in their order in an empty home, its program written where it says, built, used in its window. A page that says
# something no longer true fails here.
#
#   sh tests/first/guide.sh                    this machine's Nim (Linux without a screen: xvfb-run -a sh ...)
#   GUIDE_FROM_NOTHING=1 sh tests/first/guide.sh    the page's Linux commands first: a machine with no Nim
#
# `nimble install -y retroui` installs this tree, not the last release's.
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
set -eu
root=$(cd "$(dirname "$0")/../.." && pwd)
page=$root/tutorials/00-start-here/README.md
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/home/.nimble" "$work/desk"
# (nimble's list of packages, when this machine has it: not fetched again)
if [ -z "${GUIDE_FROM_NOTHING:-}" ] && [ -f "$HOME/.nimble/packages_official.json" ]; then
  cp "$HOME/.nimble/packages_official.json" "$work/home/.nimble/"
fi

# the page's marked blocks: 1, 2, 3... each a file, its mark in N.mark
awk -v to="$work" '
  /^<!-- guide: .* -->$/ { mark = $0; sub(/^<!-- guide: /, "", mark); sub(/ -->$/, "", mark); next }
  /^```/ { if (inside) { inside = 0; close(f) }
           else if (mark != "") { n++; f = to "/" n ".block"; print mark > (to "/" n ".mark"); close(to "/" n ".mark"); inside = 1; mark = "" }
           next }
  inside { print > f }' "$page"
[ -s "$work/1.mark" ] || { echo "guide: no marked commands in $page"; exit 1; }

# all in one shell, as one types them: `cd` and `export` stay
{
  echo 'set -eu'
  # (0.99.55: no NIMBLE_DIR -- a newcomer has none, and with one choosenim's own script takes the line that
  # says so for a file's name)
  echo "unset NIMBLE_DIR; export HOME='$work/home'"
  echo 'export PATH="$HOME/.nimble/bin:$PATH"'
  echo "cd '$work/desk'"
  [ "$(id -u)" = 0 ] && ! command -v sudo > /dev/null && echo 'sudo() { "$@"; }'
  n=1
  while [ -s "$work/$n.mark" ]; do
    mark=$(cat "$work/$n.mark")
    echo "echo '--- $mark'"
    case $mark in
      linux) [ -z "${GUIDE_FROM_NOTHING:-}" ] || cat "$work/$n.block" ;;
      run) sed "s|^nimble install -y retroui.*|(cd '$root' \&\& nimble install -y)|" "$work/$n.block" ;;
      *.nim)
        echo "cp '$work/$n.block' $mark"
        echo 'nimble build'
        app=$(basename "$mark" .nim)
        # (used as one would: something added, one ticked off)
        echo "RETRO_SCRIPT='focus:What else?;type:Milk;click:Add;wait:0 of 4 bought;click:Coffee;wait:1 of 4 bought;nodialog;quit' timeout 60 ./$app" ;;
      *) echo "echo 'guide: what is $mark?'; exit 1" ;;
    esac
    n=$((n + 1))
  done
} > "$work/all.sh"
if sh "$work/all.sh" > "$work/said.txt" 2>&1; then
  grep -E '^---|bytes|KB|MB' "$work/said.txt" || true
  echo "guide: every command of tutorials/00-start-here works as it is written"
else
  tail -40 "$work/said.txt"
  echo "guide: the page's commands stop at the last line above"
  exit 1
fi
