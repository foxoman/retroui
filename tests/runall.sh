#!/bin/sh
# The headless tests of `nimble test`, as many at once as the machine has
# cores, each with a temporary folder of its own (TMPDIR) and its own log
# in build/tests. A test that fails among the others is run again alone
# when they are done: passing then, it is named "flaky" (it fails with
# the machine busy: a timing, a port, a file another test reaches) and the
# run still passes; failing again, the run fails.
#
#   sh tests/runall.sh                      every test (retroui.nimble's list)
#   sh tests/runall.sh test_board test_lzma these
#   RETRO_JOBS=2                            at once (the cores' number)
#   RETRO_REPEAT=5                          every test 5 times: the flaky ones
#   RETRO_RETRY=0                           a failure stands (no run alone)
#   RETRO_FLAKY_FAILS=1                     a flaky test fails the run too
#   RETRO_TEST_FLAGS="--cc:clang ..."       for every build (the sanitizers)
#   RETRO_TEST_MINUTES=30                   a test that runs longer is stopped (one that says
#                                           "## runall: minutes N" in its file: N, when more)
#   RETRO_SHARD=2/4                         (0.99.38) the second fourth of them: every fourth from
#                                           the second (1/4 the first) -- a job split in four
#
# Exit code: 0 when every test passed (flaky ones too, unless
# RETRO_FLAKY_FAILS=1), else 1.
# build/tests/results.txt: a line a test -- ok, flaky or FAIL, its seconds.
set -u
cd "$(dirname "$0")/.."
OUT=${RETRO_TEST_OUT:-build/tests}
# (the windows open where they are asked to, not where an earlier run left them)
export RETRO_WINDOW_STATE=${RETRO_WINDOW_STATE:-/dev/null}

if [ "${1:-}" = "--one" ]; then
  # one test: built, then run (with a time limit, where `timeout` is)
  job=$2
  src=$job
  flags=""
  case $job in
    test_fontsoption-ui) src=test_fontsoption; flags="-d:retroFonts=ui" ;;
    test_fontfallback-none) src=test_fontfallback; flags="-d:retroFonts=none" ;;
    test_appfontonly) flags="-d:retroFonts=none -d:retroAppFontDastkhat" ;;
    test_noalloc|test_restall) flags="-d:nimAllocStats -d:nimOrcStats" ;;
    test_inks) flags="-d:retroInkCheck" ;;
  esac
  log="$OUT/$job.log"
  # (a short path, in the system's temporary folder: tests lay out paths
  # under it and check they fit a bar)
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/rt.XXXXXX")
  mkdir -p "$OUT/bin"
  limit=""
  # (0.99.34: a test that says it needs more -- "## runall: minutes N" in its file -- gets it: the
  # hand pass of every Retro Atelier tool under the sanitizers, three other tests beside it, ran
  # past 30 minutes)
  mins=${RETRO_TEST_MINUTES:-30}
  own=$(sed -n 's/^## runall: minutes \([0-9]*\).*/\1/p' "tests/$src.nim" | head -1)
  [ -n "$own" ] && [ "$own" -gt "$mins" ] && mins=$own
  command -v timeout > /dev/null && limit="timeout -k 10 $((mins * 60))"
  start=$(date +%s)
  # (a test of its own build folder: the variant of a test beside it)
  # shellcheck disable=SC2086
  # (0.99.47: built once more when it did not -- the compiler took a call for ambiguous in one build
  # of a hundred and built the same file a minute later --, and said)
  build() {
    nim c --hints:off $flags ${RETRO_TEST_FLAGS:-} --nimcache:"${XDG_CACHE_HOME:-$HOME/.cache}/nim/${job}_d" \
      -o:"$OUT/bin/$job" "tests/$src.nim" > "$log" 2>&1
  }
  if { build || { cp "$log" "$OUT/$job.build1.log"; echo "(did not build at first: $job)"; build; }; } &&
     TMPDIR="$tmp" TEMP="$tmp" TMP="$tmp" $limit "$OUT/bin/$job" >> "$log" 2>&1; then
    printf 'ok\t%s\t%s\n' "$job" $(( $(date +%s) - start )) >> "$OUT/round.txt"
    rm -rf "$tmp" "$OUT/bin/$job"
  else
    code=$?
    [ $code = 124 ] && echo "(stopped: ran over $mins minutes)" >> "$log"
    echo "(its temporary folder: $tmp)" >> "$log"
    # (the first failure's log kept: a later round that passes writes the test's log again)
    [ -f "$OUT/$job.failed.log" ] || cp "$log" "$OUT/$job.failed.log"
    printf 'FAIL\t%s\t%s\n' "$job" $(( $(date +%s) - start )) >> "$OUT/round.txt"
    echo "FAIL $job"
  fi
  exit 0
fi

if [ $# -gt 0 ]; then
  tests="$*"
else
  tests="$(tr '\n' ' ' < retroui.nimble | sed -n 's/.*task test,[^[]*\[\([^]]*\)\].*/\1/p' | tr -d '",') test_fontsoption-ui test_fontfallback-none"
  # (every test in the list: one left out was never run by CI -- 0.89's to 0.94's were not, until
  # 0.95; test_uia is Windows' own, run there)
  left=""
  for f in tests/test_*.nim; do
    t=$(basename "$f" .nim)
    case " $tests test_uia " in *" $t "*) ;; *) left="$left $t" ;; esac
  done
  if [ -n "$left" ]; then
    echo "not in retroui.nimble's test list (CI would never run them):$left"
    exit 1
  fi
fi
if [ -n "${RETRO_SHARD:-}" ]; then
  # (0.99.38: the sanitizers' run of every test took more than its five hours on CI's runner,
  # cancelled each night -- split in parts, each a job of its own)
  tests=$(printf '%s\n' $tests | awk -v s="${RETRO_SHARD%/*}" -v n="${RETRO_SHARD#*/}" '(NR - 1) % n == s - 1' | tr '\n' ' ')
fi
jobs=${RETRO_JOBS:-$(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 2)}
repeat=${RETRO_REPEAT:-1}
mkdir -p "$OUT"
: > "$OUT/all.txt"
rm -f "$OUT"/*.failed.log
n=$(echo $tests | wc -w | tr -d ' ')
echo "tests: $n, $jobs at once$( [ "$repeat" -gt 1 ] && echo ", $repeat times")"
round=1
while [ $round -le "$repeat" ]; do
  : > "$OUT/round.txt"
  # shellcheck disable=SC2086
  printf '%s\n' $tests | xargs -P "$jobs" -I{} sh tests/runall.sh --one {}
  cat "$OUT/round.txt" >> "$OUT/all.txt"
  round=$((round + 1))
done

# what failed: alone, again (unless RETRO_RETRY=0)
failedOnce=$(awk -F'\t' '$1 == "FAIL" { print $2 }' "$OUT/all.txt" | sort -u)
: > "$OUT/results.txt"
bad=""
flaky=""
for t in $failedOnce; do
  if [ "${RETRO_RETRY:-1}" != 0 ]; then
    : > "$OUT/round.txt"
    if [ -f "$OUT/$t.failed.log" ]; then mv "$OUT/$t.failed.log" "$OUT/$t.first.log"
    else mv "$OUT/$t.log" "$OUT/$t.first.log"; fi
    sh tests/runall.sh --one "$t" > /dev/null
    if grep -q "^ok" "$OUT/round.txt"; then flaky="$flaky $t"; continue; fi
  fi
  bad="$bad $t"
done
for t in $tests; do
  secs=$(awk -F'\t' -v t="$t" '$2 == t { s += $3; n++ } END { if (n) printf "%d", s / n }' "$OUT/all.txt")
  v=ok
  case " $flaky " in *" $t "*) v=flaky ;; esac
  case " $bad " in *" $t "*) v=FAIL ;; esac
  printf '%s\t%s\t%s\n' "$v" "$t" "${secs:-0}" >> "$OUT/results.txt"
done

gh=${GITHUB_ACTIONS:-}
howFailed() {
  # howFailed LOG N: a sanitizer's report from its start -- what was read or written, where,
  # who let it go: its end alone is the shadow bytes' legend --; else the log's last N lines.
  # (0.99.34) The test's own failure first, when it has one -- a check that failed, an exception:
  # LeakSanitizer then reports the failure's own message as memory lost, and that alone was all
  # a CI's log showed of nine tests that failed under load.
  if grep -qE "Error: unhandled exception|FAILED|\[AssertionDefect\]|stopped: ran over" "$1" 2>/dev/null; then
    grep -v "^\s*$" "$1" | grep -m4 -B3 -E "Error: unhandled exception|FAILED|\[AssertionDefect\]|stopped: ran over"
    echo "  --"
  fi
  if grep -q "ERROR: AddressSanitizer\|ERROR: LeakSanitizer\|runtime error:" "$1" 2>/dev/null; then
    grep -v "^\s*$" "$1" | grep -m1 -A45 "ERROR: AddressSanitizer\|ERROR: LeakSanitizer\|runtime error:"
  else
    grep -v "^\s*$" "$1" 2>/dev/null | tail -"$2"
  fi
}
for t in $flaky; do
  echo "flaky: $t (failed with the others running, passed alone; $OUT/$t.first.log)"
  [ -n "$gh" ] && echo "::warning title=$t::failed with the other tests running, passed alone"
  # (how it failed the first time, here too: a CI's own files are not always reachable)
  [ -n "$gh" ] && echo "::group::$t, the first time"
  [ -n "$gh" ] && howFailed "$OUT/$t.first.log" 25
  [ -n "$gh" ] && echo "::endgroup::"
done
for t in $bad; do
  echo "FAIL: $t"
  [ -n "$gh" ] && echo "::error title=$t::failed"
  [ -n "$gh" ] && echo "::group::$t"
  howFailed "$OUT/$t.log" 40
  [ -n "$gh" ] && echo "::endgroup::"
done
echo "the slowest:"
sort -t "$(printf '\t')" -k3 -rn "$OUT/results.txt" | head -8 | awk -F'\t' '{ printf "  %4d s  %s\n", $3, $2 }'
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo "Tests: $n ($(echo $bad | wc -w | tr -d ' ') failed, $(echo $flaky | wc -w | tr -d ' ') flaky)"
    for t in $flaky; do echo "- flaky: \`$t\`"; done
    for t in $bad; do echo "- **failed: \`$t\`**"; done
  } >> "$GITHUB_STEP_SUMMARY"
fi
echo "tests: $(echo $bad | wc -w | tr -d ' ') failed, $(echo $flaky | wc -w | tr -d ' ') flaky, of $n"
[ -z "$bad" ] && { [ "${RETRO_FLAKY_FAILS:-0}" != 1 ] || [ -z "$flaky" ]; }
