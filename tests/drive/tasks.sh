#!/bin/sh
# What a person comes to each app to do, done through its window (tests/drive/tasks.nim): Retro
# Files, Retro DNS, Retro Music, Retro Mail (against the stand-in server, tests/imapmock.py) and
# Retro Atelier, each in a home of its own. A step that fails, or keeps the person waiting more
# than two seconds, is a finding; any finding fails it. The pictures of what failed are in
# build/tasks.
#
#   sh tests/drive/tasks.sh                     all of tests/drive/tasks/*.txt
#   sh tests/drive/tasks.sh mail photo          these
#
# Linux without a screen: xvfb-run -a sh tests/drive/tasks.sh
set -u
out=build/drive
mkdir -p "$out"
exe=""
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) exe=".exe" ;; esac
nim c -d:release --hints:off --path:src -o:"$out/tasks$exe" tests/drive/tasks.nim || exit 1
files=""
if [ $# -eq 0 ]; then
  files=$(ls tests/drive/tasks/*.txt)
else
  for a in "$@"; do files="$files tests/drive/tasks/$a.txt"; done
fi
for f in $files; do
  app=$(sed -n 's/^app //p' "$f" | head -1)
  # (built again when the kit or the app changed since)
  if [ ! -f "$out/$app$exe" ] ||
     [ -n "$(find src "examples/$app.nim" "examples/$app" -newer "$out/$app$exe" 2>/dev/null | head -1)" ]; then
    nim c --hints:off -o:"$out/$app$exe" "examples/$app.nim" > "$out/$app-build.txt" 2>&1 ||
      { tail -20 "$out/$app-build.txt"; echo "$app: did not build"; exit 1; }
  fi
done
# shellcheck disable=SC2086
"$out/tasks$exe" --out build/tasks $files
