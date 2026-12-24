#!/bin/sh
# A newcomer's first five minutes, on this system (0.99.48): the package installed with nimble as the
# README has it, an app of each kind made by `retrokit new`, built, started in its own window and
# used -- a name typed, an order added --, checked (`retrokit check`), and the first one made tiny.
# What it takes, a line each, goes to build/first/results.txt, the windows' pictures beside it.
#
#   sh tests/first/run.sh             all of it (Linux without a screen: xvfb-run -a sh ...)
#   FIRST_HOME=1 sh tests/first/run.sh    in a home of its own (this machine's nimble left as it is)
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
set -u
root=$(pwd)
out=$root/build/first
rm -rf "$out"
mkdir -p "$out"
results=$out/results.txt
: > "$results"
failed=""
exe=""
kit=retrokit
tiny=1100000        # (a tiny Hello's most: 1.0 MB with GCC or Clang on Linux)
case "$(uname -s)" in
MINGW*|MSYS*|CYGWIN*) exe=".exe"; kit=retrokit.cmd; tiny=1300000 ;;     # (nimble's own shim there)
Darwin) tiny=2500000 ;;
esac
work=$(mktemp -d)
if [ -n "${FIRST_HOME:-}" ]; then
  mkdir -p "$work/home"
  export HOME="$work/home" USERPROFILE="$work/home" NIMBLE_DIR="$work/home/.nimble"
fi
export PATH="${NIMBLE_DIR:-$HOME/.nimble}/bin:$PATH"

# a step: its name, then what it runs; how long it took, its last lines when it fails
step() {
  what=$1
  shift
  t0=$(date +%s)
  if "$@" > "$out/log.txt" 2>&1; then
    echo "ok    $(( $(date +%s) - t0 )) s  $what" | tee -a "$results"
    return 0
  fi
  echo "FAIL  $(( $(date +%s) - t0 )) s  $what" | tee -a "$results"
  tail -30 "$out/log.txt"
  failed="$failed [$what]"
  return 1
}

quiet() {   # (nothing the newcomer did not do is warned of)
  # (the C compiler's and the linker's own aside: a Mac's `ld: warning: ...`)
  ! grep -i "warning:" "$out/log.txt" | grep -v "^ld: \|^clang: \|^gcc: "
}

used() {    # an app started in its window and used; then once more for its picture
  app=$1
  steps=$2
  RETRO_SCRIPT="$steps;quit" timeout 60 "./$app$exe" &&
    RETRO_SCRIPT="$steps" RETRO_SNAPSHOT="$out/$app.png" timeout 60 "./$app$exe" && [ -s "$out/$app.png" ]
}
shown() {   # one without the script's hand (a tiny build): its window up, still there three seconds on
  "./$1$exe" &
  pid=$!
  sleep 3
  kill -0 $pid 2>/dev/null || return 1
  kill $pid 2>/dev/null
  wait $pid 2>/dev/null
  return 0
}
small() {   # under so many bytes
  size=$(($(wc -c < "$1$exe")))
  echo "      $1: $size bytes" | tee -a "$results"
  [ $size -lt $2 ]
}
command -v timeout > /dev/null 2>&1 || timeout() { shift; "$@"; }     # (macOS has none)

step "nimble install" nimble install -y || { echo "failed:$failed"; exit 1; }
step "... with no warning" quiet
step "retrokit doctor" $kit doctor
cd "$work" || exit 1
for kind in hello form business files charts; do
  app=my$kind
  step "retrokit new $app --kind:$kind" $kit new $app --kind:$kind || continue
  cd $app || exit 1
  step "nimble build ($kind)" nimble build && step "... with no warning" quiet
  case $kind in
    hello) steps="focus:Name:;key:ctrl+a;type:Nim;click:Greet;wait:Hello, Nim!" ;;
    form) steps="focus:Name:;type:Sultan;click:Save;wait:Saved Sultan." ;;
    business) steps="click:New;wait:4 orders;focus:Customer:;type:Muscat Press" ;;
    *) steps="wait:1" ;;
  esac
  step "$kind: used" used $app "$steps;nodialog"
  step "retrokit check ($kind)" $kit check $app.nim
  if [ $kind = hello ]; then
    # (its words changed: how long the next build takes)
    sed -e 's/Hello, /Good day, /' $app.nim > again.nim && mv again.nim $app.nim
    step "nimble build, a word changed" nimble build
    step "nimble tiny" nimble tiny && step "tiny: shown" shown $app && step "tiny: small" small $app $tiny
  fi
  cd ..
done
cd "$root" || exit 1
rm -rf "$work"
rm -f "$out/log.txt"
[ -z "$failed" ] || { echo "failed:$failed"; exit 1; }
echo "first: ok"
