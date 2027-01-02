#!/bin/sh
# The kit as a web page in a real browser: tests/web/webcheck.nim built with
# retroweb (clang and wasm-ld, no Emscripten), served on localhost, driven
# by headless Chromium (Playwright: npm install playwright@1.63.0; npx playwright
# install chromium). At 100 % and at 200 % (a dense screen); then built
# with threads (`--threads`: the page loaded once more through its service
# worker to be kept apart from other sites, its drawing on every core),
# and tests/web/threadcheck.nim: threads, locks, channels, files from a
# thread, the page's fallback without them; tests/web/bigcheck.nim: big
# files left in the browser's storage, working offline, WebGPU's numbers for
# a thread; tests/web/gpucheck.nim: the GPU renderer on the canvas's WebGL 2
# (?gpu=1), its frame the CPU's -- and on WebGPU first (tests/web/webgpu.js, 0.99.6), the kit's
# pictures drawn by it (test_golden in a page, tests/web/webgputest.js); tests/web/chatcheck.nim: XMPP over a
# WebSocket (tests/web/xmppws.py, Python's websockets); the kit's site (tools/site.sh,
# tests/web/site.js): a page's link, the browser's Back, a phone's tab bar; tests/web/touchcheck.nim
# (tests/web/touch.js, 0.99.43): a finger on a page whose browser says it has no touch screen;
# tests/web/pagecheck.nim (tests/web/page.js, 0.99.48): the page as pages are;
# tests/web/startcheck.nim (tests/web/start.js, 0.99.49): how a page starts;
# tests/web/syscheck.nim (tests/web/sys.js, 0.99.59): what a page asks of the browser;
# tests/web/handscheck.nim (tests/web/hands.js, 0.99.63): two fingers, the clipboard's HTML, the microphone as it comes.
#
#   sh tests/web/run.sh            (all of them)
#   sh tests/web/run.sh start      (how a page starts, alone)
#   sh tests/web/run.sh sys        (what a page asks of the browser, alone)
#   sh tests/web/run.sh hands      (two fingers, HTML pasted, the microphone, alone)
#
# Exit code: 0 when every check passed.

set -u
cd "$(dirname "$0")/../.."
# (0.99.39: each browser's check ten minutes at most -- 0.99.38's threads check hung three hours,
# until the job was cancelled, and said nothing of the checks after it)
drive() {
  timeout 600 node "$@"
  r=$?
  [ $r -eq 124 ] && echo "FAIL $1: still running after ten minutes, stopped"
  return $r
}
OUT=${RETRO_WEB_OUT:-$(mktemp -d)}
mkdir -p "$OUT/files"
cp tests/web/files/* "$OUT/files/"
cp tests/data/media/live.mp4 "$OUT/files/"
nim c -d:release --hints:off --warnings:off -o:"$OUT/retroweb" src/retroweb.nim || exit 1
PORT=${RETRO_WEB_PORT:-8766}
failed=0
# (0.99.49) how a page starts: its packed program, fonts when a letter wants them, a headline of its own
# until the first frame that stands, words an input method puts in (tests/web/startcheck)
startcheck() {
  "$OUT/retroweb" tests/web/startcheck.nim --no-threads --out:"$OUT/startcheck" --html:tests/web/start.html --path:src \
    > "$OUT/startcheck.log" 2>&1 || { echo "FAIL startcheck's build"; tail "$OUT/startcheck.log"; exit 1; }
  ( cd "$OUT/startcheck" && python3 -m http.server "$PORT" --bind 127.0.0.1 > "$OUT/http.log" 2>&1 ) &
  server=$!
  sleep 1
  echo "== how a page starts"
  drive tests/web/start.js "http://127.0.0.1:$PORT/" "$OUT/startcheck" || failed=$((failed + 1))
  kill $server 2> /dev/null
}
# (0.99.59) what a page asks of the browser: zones, motion, the device's lock, notifications' buttons, a
# camera's numbers (tests/web/syscheck; by the name localhost, a passkey wants one)
syscheck() {
  "$OUT/retroweb" tests/web/syscheck.nim --no-threads --out:"$OUT/syscheck" --path:src \
    "--opens:.rnote,image/png" "--share-target:image/*,text/plain,.rnote" \
    > "$OUT/syscheck.log" 2>&1 || { echo "FAIL syscheck's build"; tail "$OUT/syscheck.log"; exit 1; }
  ( cd "$OUT/syscheck" && python3 -m http.server "$PORT" --bind 127.0.0.1 > "$OUT/http.log" 2>&1 ) &
  server=$!
  sleep 1
  echo "== what a page asks of the browser"
  drive tests/web/sys.js "http://localhost:$PORT/" || failed=$((failed + 1))
  kill $server 2> /dev/null
}
# (0.99.63) two fingers, the clipboard's HTML, the microphone as it comes (tests/web/handscheck)
handscheck() {
  "$OUT/retroweb" tests/web/handscheck.nim --no-threads --out:"$OUT/handscheck" --path:src \
    > "$OUT/handscheck.log" 2>&1 || { echo "FAIL handscheck's build"; tail "$OUT/handscheck.log"; exit 1; }
  ( cd "$OUT/handscheck" && python3 -m http.server "$PORT" --bind 127.0.0.1 > "$OUT/http.log" 2>&1 ) &
  server=$!
  sleep 1
  echo "== two fingers, a paste's HTML, the microphone as it comes"
  drive tests/web/hands.js "http://127.0.0.1:$PORT/" || failed=$((failed + 1))
  kill $server 2> /dev/null
}
if [ "${1:-}" = start ]; then startcheck; exit $failed; fi
if [ "${1:-}" = hands ]; then handscheck; exit $failed; fi
if [ "${1:-}" = sys ]; then syscheck; exit $failed; fi
"$OUT/retroweb" tests/web/webcheck.nim --no-threads --out:"$OUT/page" --files:"$OUT/files" --path:src || exit 1
( cd "$OUT/page" && python3 -m http.server "$PORT" --bind 127.0.0.1 > "$OUT/http.log" 2>&1 ) &
server=$!
sleep 1
for scale in 1 2; do
  echo "== $scale x"
  drive tests/web/run.js "http://127.0.0.1:$PORT/" "$scale" || failed=$((failed + 1))
done
echo "== the frame put through WebGPU (?webgpu=1, 0.99.2)"
drive tests/web/run.js "http://127.0.0.1:$PORT/?webgpu=1" 1 || failed=$((failed + 1))
kill $server 2> /dev/null
# (0.99.48) the page as pages are: words chosen and copied, the browser's right click, links, a touch
# pad, one font at the start, a page in it under a list (tests/web/pagecheck)
"$OUT/retroweb" tests/web/pagecheck.nim --no-threads --out:"$OUT/pagecheck" --files:"$OUT/files" --path:src \
  > "$OUT/pagecheck.log" 2>&1 || { echo "FAIL pagecheck's build"; tail "$OUT/pagecheck.log"; exit 1; }
( cd "$OUT/pagecheck" && python3 -m http.server "$PORT" --bind 127.0.0.1 > "$OUT/http.log" 2>&1 ) &
server=$!
sleep 1
echo "== the page as pages are"
drive tests/web/page.js "http://127.0.0.1:$PORT/" || failed=$((failed + 1))
kill $server 2> /dev/null
startcheck
syscheck
handscheck
# with threads: through a server that says nothing of isolation (the
# service worker does)
"$OUT/retroweb" tests/web/webcheck.nim --threads --out:"$OUT/page-threads" --files:"$OUT/files" \
  --path:src > "$OUT/threads-build.log" 2>&1 || { echo "FAIL the build with threads"; tail "$OUT/threads-build.log"; exit 1; }
( cd "$OUT/page-threads" && python3 -m http.server "$PORT" --bind 127.0.0.1 > "$OUT/http.log" 2>&1 ) &
server=$!
sleep 1
echo "== with threads, the frame put by a worker (OffscreenCanvas: 0.99.2, by default)"
drive tests/web/run.js "http://127.0.0.1:$PORT/" 1 threads || failed=$((failed + 1))
echo "== with threads, the frame put on the page's thread (?offscreen=0)"
drive tests/web/run.js "http://127.0.0.1:$PORT/?offscreen=0" 1 threads || failed=$((failed + 1))
kill $server 2> /dev/null
"$OUT/retroweb" tests/web/threadcheck.nim --threads:4 --out:"$OUT/threadcheck" --path:src \
  > "$OUT/threadcheck.log" 2>&1 || { echo "FAIL threadcheck's build"; tail "$OUT/threadcheck.log"; exit 1; }
( cd "$OUT/threadcheck" && python3 -m http.server "$PORT" --bind 127.0.0.1 > "$OUT/http.log" 2>&1 ) &
server=$!
sleep 1
echo "== threads"
drive tests/web/threads.js "http://127.0.0.1:$PORT/" threads || failed=$((failed + 1))
drive tests/web/threads.js "http://127.0.0.1:$PORT/?threads=0" one || failed=$((failed + 1))
kill $server 2> /dev/null
# (0.99.43) a tablet's browser that says it has no touch screen (tests/web/touchcheck), driven by a
# finger: its drag scrolls, a text box brings up the keyboard
"$OUT/retroweb" tests/web/touchcheck.nim --no-threads --out:"$OUT/touchcheck" --path:src \
  > "$OUT/touchcheck.log" 2>&1 || { echo "FAIL touchcheck's build"; tail "$OUT/touchcheck.log"; exit 1; }
( cd "$OUT/touchcheck" && python3 -m http.server "$PORT" --bind 127.0.0.1 > "$OUT/http.log" 2>&1 ) &
server=$!
sleep 1
echo "== a finger on a page that says it has no touch screen"
drive tests/web/touch.js "http://127.0.0.1:$PORT/" || failed=$((failed + 1))
kill $server 2> /dev/null
# a big app's needs (tests/web/bigcheck): big files left in the browser's storage, working offline,
# WebGPU's numbers for a thread
"$OUT/retroweb" tests/web/bigcheck.nim --threads:4 --out:"$OUT/bigcheck" --path:src \
  > "$OUT/bigcheck.log" 2>&1 || { echo "FAIL bigcheck's build"; tail "$OUT/bigcheck.log"; exit 1; }
( cd "$OUT/bigcheck" && python3 -m http.server "$PORT" --bind 127.0.0.1 > "$OUT/http.log" 2>&1 ) &
server=$!
sleep 1
echo "== a big app"
drive tests/web/big.js "http://127.0.0.1:$PORT/" || failed=$((failed + 1))
kill $server 2> /dev/null
# the GPU renderer in a page (tests/web/gpucheck): asked for, the canvas's WebGL 2 as OpenGL ES 2,
# the frame the CPU's; without threads and with them (the program's memory shared)
for t in no-threads threads:2; do
  "$OUT/retroweb" tests/web/gpucheck.nim --$t --out:"$OUT/gpucheck-$t" --path:src \
    > "$OUT/gpucheck.log" 2>&1 || { echo "FAIL gpucheck's build ($t)"; tail "$OUT/gpucheck.log"; exit 1; }
  ( cd "$OUT/gpucheck-$t" && python3 -m http.server "$PORT" --bind 127.0.0.1 > "$OUT/http.log" 2>&1 ) &
  server=$!
  sleep 1
  echo "== the GPU ($t)"
  drive tests/web/gpu.js "http://127.0.0.1:$PORT/" || failed=$((failed + 1))
  # (0.99.6: WebGPU first, WebGL 2 without it, the CPU: each frame the CPU's -- in Playwright's Chromium,
  # whose WebGPU runs on SwiftShader here)
  echo "== WebGPU ($t)"
  drive tests/web/webgpu.js "http://127.0.0.1:$PORT/" || failed=$((failed + 1))
  kill $server 2> /dev/null
done
# the kit's pictures drawn by WebGPU in a page (tests/test_golden, ?testgpu=webgpu), the pictures kept
# carried with it
mkdir -p "$OUT/goldfiles" && cp -r tests/golden "$OUT/goldfiles/"
"$OUT/retroweb" tests/test_golden.nim --no-threads --out:"$OUT/goldweb" --path:src --path:tests \
  --files:"$OUT/goldfiles" --warnings:off > "$OUT/goldweb.log" 2>&1 || { echo "FAIL test_golden's build"; tail "$OUT/goldweb.log"; exit 1; }
( cd "$OUT/goldweb" && python3 -m http.server "$PORT" --bind 127.0.0.1 > "$OUT/http.log" 2>&1 ) &
server=$!
sleep 1
echo "== the kit's pictures, drawn by WebGPU"
drive tests/web/webgputest.js "http://127.0.0.1:$PORT/" || failed=$((failed + 1))
kill $server 2> /dev/null
# chat over a WebSocket (a small XMPP server of Python's websockets)
if python3 -c "import websockets" 2> /dev/null; then
  python3 tests/web/xmppws.py 8774 > "$OUT/xmppws.log" 2>&1 &
  xmppws=$!
  "$OUT/retroweb" tests/web/chatcheck.nim --threads:2 --out:"$OUT/chatcheck" --path:src \
    > "$OUT/chatcheck.log" 2>&1 || { echo "FAIL chatcheck's build"; tail "$OUT/chatcheck.log"; exit 1; }
  ( cd "$OUT/chatcheck" && python3 -m http.server "$PORT" --bind 127.0.0.1 > "$OUT/http.log" 2>&1 ) &
  server=$!
  sleep 1
  echo "== chat"
  drive tests/web/threads.js "http://127.0.0.1:$PORT/" chat || failed=$((failed + 1))
  kill $server $xmppws 2> /dev/null
else
  echo "(no chat check: pip install websockets)"
fi
# the kit's site (tools/site.sh site): its own words under the app, a page's link, Back, a phone
RETROWEB="$OUT/retroweb" RETRO_SITE_OUT="$OUT/site" sh tools/site.sh site > "$OUT/site.log" 2>&1 ||
  { echo "FAIL the site's build"; tail "$OUT/site.log"; exit 1; }
( cd "$OUT/site" && python3 -m http.server "$PORT" --bind 127.0.0.1 > "$OUT/http.log" 2>&1 ) &
server=$!
sleep 1
echo "== the site"
drive tests/web/site.js "http://127.0.0.1:$PORT/" || failed=$((failed + 1))
kill $server 2> /dev/null
# retroweb's own server (retrokit run --web): the page, a part of a video
# (seeking), the version the page polls to reload itself
DEV=$((PORT + 1))
"$OUT/retroweb" tests/web/webcheck.nim --serve --no-open --port:$DEV --out:"$OUT/dev" \
  --files:"$OUT/files" --path:src > "$OUT/dev.log" 2>&1 &
dev=$!
i=0
until curl -s -o /dev/null "http://127.0.0.1:$DEV/" || [ $i -ge 300 ]; do sleep 1; i=$((i + 1)); done
check() {
  if [ "$2" = "$3" ]; then echo "PASS $1"; else echo "FAIL $1: $2 (not $3)"; failed=$((failed + 1)); fi
}
check "the dev server: the page" "$(curl -s "http://127.0.0.1:$DEV/" | grep -c __retro_version)" 1
check "the dev server: a part of a video" \
  "$(curl -s -o /dev/null -w '%{http_code} %{size_download}' -H 'Range: bytes=100-199' "http://127.0.0.1:$DEV/app/live.mp4")" "206 100"
check "the dev server: the version" "$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$DEV/__retro_version")" 200
check "the dev server: nothing outside the page" "$(curl -s -o /dev/null -w '%{http_code}' --path-as-is "http://127.0.0.1:$DEV/../retroweb")" 403
check "the dev server: a page without threads stays open to other sites" \
  "$(curl -sI "http://127.0.0.1:$DEV/" | grep -ci cross-origin-embedder)" 0
kill $dev 2> /dev/null
[ $failed -eq 0 ] && echo "web: all ok" || echo "web: $failed failed"
exit $failed
