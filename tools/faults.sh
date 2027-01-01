#!/bin/sh
# The apps with the system failing under them (0.99.59): disk full, a file refused, a folder that will not open, a rename
# that fails, a network cut, no thread to be had, a program that does not start -- now and then, at random, while the kit's
# random input drives them (tests/faults/faults.c has what fails and how). An app of the kit's goes on or says so: one that
# ends with an exception, a signal, or not at all, fails the run.
#
#   sh tools/faults.sh [APP...]           examples/APP.nim (all when none is said)
#   FAULT_SEEDS="1 2 3" FAULT_RATE=20 FAULT_KINDS=open,write sh tools/faults.sh notepad
#   FAULT_SECONDS=12                      how long each run is
#
# Needs an X server (xvfb-run -a sh tools/faults.sh). What an app said and the last faults before it are in
# build/faults/APP-SEED.txt and .log.
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root" || exit 1
out=build/faults
mkdir -p "$out"
# (those with a window: the book and the magazine are programs that write files, and the smoke run's input says
#  nothing to them)
apps=${*:-$(ls examples/*.nim | sed 's|.*/||; s|\.nim$||' | grep -vE '^(book|magazine)$')}
${CC:-cc} -shared -fPIC -O2 -Wno-nonnull-compare -o "$out/faults.so" tests/faults/faults.c -ldl || exit 1
failed=""
n=0
for app in $apps; do
  if [ -n "${FAULT_BUILT:-}" ] && [ -x "$out/$app" ]; then :
  elif ! [ -x "$out/$app" ] || [ -n "$(find src examples -newer "$out/$app" -name "*.nim" | head -1)" ]; then
    nim c -d:release --opt:none --passC:-O1 --stackTrace:on --lineTrace:on --hints:off --warnings:off --nimcache:"$out/nc-$app" \
      -o:"$out/$app" "examples/$app.nim" > "$out/$app.build" 2>&1 || { echo "FAIL $app: it does not build"; failed="$failed $app"; continue; }
    [ -n "${FAULT_KEEP:-}" ] || rm -rf "$out/nc-$app"
  fi
  for seed in ${FAULT_SEEDS:-1 2 3}; do
    n=$((n + 1))
    home=$(mktemp -d)
    mkdir -p "$home/Documents" "$home/Pictures"
    printf 'one\ntwo\nthree\n' > "$home/Documents/words.txt"
    cp examples/data/*.png "$home/Pictures/" 2> /dev/null
    : > "$out/$app-$seed.log"
    # (the X server's own shared memory and OpenGL are the drivers' tests'; here the processor draws)
    timeout -k 5 "$(( ${FAULT_SECONDS:-12} * 4 + 40 ))" \
      env -u XDG_CONFIG_HOME -u XDG_DATA_HOME -u XDG_CACHE_HOME HOME="$home" XDG_RUNTIME_DIR="$home" \
        RETRO_SMOKE="${FAULT_SECONDS:-12}" RETRO_SMOKE_SEED="$seed" RETRO_GPU="${RETRO_GPU:-cpu}" \
        FAULT_LOG="$root/$out/$app-$seed.log" FAULT_SEED="$seed" FAULT_RATE="${FAULT_RATE:-20}" \
        FAULT_KINDS="${FAULT_KINDS:-}" FAULT_AFTER="${FAULT_AFTER:-0}" LD_PRELOAD="$root/$out/faults.so" \
        "$out/$app" > "$out/$app-$seed.txt" 2>&1
    code=$?
    rm -rf "$home"
    said=$(grep -cE "Error: unhandled exception|SIGSEGV|SIGABRT|Traceback|AddressSanitizer" "$out/$app-$seed.txt")
    # ("busy while untouched" is the smoke run's own word, not an end: with no threads what they would have waited for is
    #  looked at between frames, some four a second)
    [ $code -eq 2 ] && grep -q "BUSY while untouched" "$out/$app-$seed.txt" && code=0
    if [ $code -ne 0 ] || [ "$said" -gt 0 ]; then
      echo "FAIL $app (seed $seed, exit $code): $(grep -E "Error: unhandled|SIG|FAULT: |Cannot open" "$out/$app-$seed.txt" | tail -1 | cut -c1-300)"
      failed="$failed $app-$seed"
    else
      echo "ok   $app (seed $seed, $(wc -l < "$out/$app-$seed.log") faults)"
    fi
  done
done
[ -z "$failed" ] && { echo "faults: $n runs, none ended an app"; exit 0; }
echo "faults: failed:$failed"
exit 1
