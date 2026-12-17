#!/bin/sh
# The readers of what comes from outside under libFuzzer (tests/fuzz/libfuzz.nim), built once
# with clang's AddressSanitizer and UBSan, each target run SECONDS seconds (60 if not said)
# from its seeds -- tests/fuzz/seeds and those tests/fuzz/makeseeds.nim makes -- and its own
# corpus, kept in build/fuzz/corpus/TARGET for the next run. What it finds is kept in
# build/fuzz/crashes/TARGET: a crash, memory kept (leak-...), an input that took seconds
# (slow-unit-...); the run fails when it finds anything new.
#
#   sh tests/fuzz/libfuzz.sh                    every target, a minute each
#   sh tests/fuzz/libfuzz.sh -t 300 psd svg     these, five minutes each
#   sh tests/fuzz/libfuzz.sh -32 [TARGET...]    the corpus a run kept, read again by the readers
#                                               built as a 32-bit program -- where an int is as
#                                               small as WebAssembly's, a sum of two damaged
#                                               sizes overflows (needs gcc-multilib)
#
# Needs clang with its libFuzzer (on Debian and Ubuntu: clang).
set -u
secs=60
bits=64
while [ $# -gt 0 ]; do
  case "$1" in
    -t) secs=$2; shift 2 ;;
    -32) bits=32; shift ;;
    *) break ;;
  esac
done
out=build/fuzz
mkdir -p "$out"
targets="$*"
if [ -z "$targets" ]; then
  targets=$(sed -n '/^const fuzzTargets/,/]/p' tests/fuzz/targets.nim | grep -o '"[a-z0-9]*"' | tr -d '"')
fi
failed=""

# (0.99.34: an input found printed in the log too, as base64 -- a CI's own files cannot always be
# fetched, and a crash not kept is a crash not fixed. tests/fuzz/fromlog.sh takes them out of a
# log -- a GitHub job's too -- into build/fuzz/fromlog, to be replayed:
#   FUZZ_TARGET=T ./lfr build/fuzz/fromlog/T-NAME     (lfr: the -d:fuzzStandalone build, libfuzz.nim))
showInput() {
  [ -f "$2" ] || return 0
  n=$(wc -c < "$2")
  if [ "$n" -gt 131072 ]; then
    echo "    $(basename "$2"): $n bytes, too big for the log (sha256 $(sha256sum < "$2" | cut -c1-16))"
    return 0
  fi
  echo "-----BEGIN $1 $(basename "$2") ($n bytes)-----"
  base64 -w 76 "$2"
  echo "-----END $1-----"
}

if [ $bits = 32 ]; then
  nim c -d:fuzzStandalone -d:release --stackTrace:on --lineTrace:on --hints:off --cpu:i386 \
    --passC:"-m32 -msse2 -mfpmath=sse" --passL:"-m32" -o:"$out/lf32" tests/fuzz/libfuzz.nim || exit 1
  for t in $targets; do
    files=$(ls "$out/corpus/$t"/* "$out/seeds/$t"/* tests/data/fuzz/"$t"-*.bin 2>/dev/null)
    if [ -z "$files" ]; then continue; fi
    printf '%s: ' "$t"
    # shellcheck disable=SC2086
    if FUZZ_TARGET=$t "$out/lf32" $files > "$out/$t.32.log" 2>&1; then
      echo "ok ($(echo "$files" | wc -l) inputs, 32 bits)"
    else
      echo "FOUND -- $out/$t.32.log (its end: the input and where)"
      # (the input and where, here too: a CI's own files are not always reachable)
      grep -v "^  refused:" "$out/$t.32.log" | tail -8 | sed 's/^/    /'
      showInput "$t" "$(grep "^$t: " "$out/$t.32.log" | tail -1 | sed "s/^$t: //")"
      failed="$failed $t"
    fi
  done
  if [ -n "$failed" ]; then
    echo "32 bits, crashes in:$failed"
    exit 1
  fi
  exit 0
fi

nim c --cc:clang --noMain -d:useMalloc -d:release -d:noSignalHandler --debugger:native --hints:off \
  --passC:"-fsanitize=fuzzer,address,undefined -fno-sanitize=function" \
  --passL:"-fsanitize=fuzzer,address,undefined" -o:"$out/lf" tests/fuzz/libfuzz.nim || exit 1
nim c -r --hints:off -o:"$out/makeseeds" tests/fuzz/makeseeds.nim "$out/seeds" > /dev/null || exit 1
for t in $targets; do
  mkdir -p "$out/corpus/$t" "$out/crashes/$t" "$out/seeds/$t"
  ls "$out/crashes/$t" > "$out/$t.before"
  before=$(wc -l < "$out/$t.before")
  printf '%s: ' "$t"
  (cd "$out/crashes/$t" && FUZZ_TARGET=$t ../../lf -max_total_time="$secs" -rss_limit_mb=4096 \
     -timeout=20 "../../corpus/$t" ../../seeds/"$t" ../../../../tests/fuzz/seeds > ../../"$t.log" 2>&1)
  r=$?
  after=$(ls "$out/crashes/$t" | wc -l)
  if [ $r -eq 0 ] && [ "$after" -eq "$before" ]; then
    echo "ok ($(ls "$out/corpus/$t" | wc -l) inputs)"
  else
    echo "FOUND -- $out/$t.log, $out/crashes/$t"
    # (what it was -- a Defect, a sanitizer's report, an input too slow or too big --, here too)
    grep -E "^Defect:|ERROR: |SUMMARY: |Slowest unit|out-of-memory|timeout after|^ *#[0-9]+ .* in [a-zA-Z]" "$out/$t.log" |
      grep -v "in __\|in fuzzer::\|in main " | head -12 | sed 's/^/    /'
    ls "$out/crashes/$t" | grep -vxF -f "$out/$t.before" | head -3 | while read -r f; do
      showInput "$t" "$out/crashes/$t/$f"
    done
    failed="$failed $t"
  fi
done
if [ -n "$failed" ]; then
  echo "found in:$failed"
  exit 1
fi
