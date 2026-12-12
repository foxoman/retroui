#!/bin/sh
# A live HLS stream (ffmpeg: 720p, 25 frames a second, a tone) served on 127.0.0.1 and watched by
# tests/streamsoak/streamsoak.nim for SOAK_SECS (240), its memory sampled; it fails when the
# memory grew more than SOAK_MB_MIN (8) MB a minute from its first minute on, or the stream did not
# play for half the time -- issue #12 grew to gigabytes: GStreamer's playbin grew some 10 MB a
# minute, playbin3 (the kit's for a stream since 0.99.20) some 1. RETRO_GPU as you like.
# Needs ffmpeg, GStreamer's good, bad and libav plugins, python3 and an X server (xvfb-run).
#
#   xvfb-run -a sh tests/streamsoak/run.sh
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
set -u
cd "$(dirname "$0")/../.."
OUT=${SOAK_OUT:-$(mktemp -d)}
SECS=${SOAK_SECS:-240}
LIMIT=${SOAK_MB_MIN:-8}
mkdir -p "$OUT/hls"
nim c -d:release -d:useMalloc --hints:off --warnings:off --path:src -o:"$OUT/streamsoak" tests/streamsoak/streamsoak.nim || exit 1
ffmpeg -hide_banner -loglevel error -re -f lavfi -i testsrc2=size=1280x720:rate=25 \
  -f lavfi -i sine=frequency=440:sample_rate=48000 -c:v libx264 -preset ultrafast -tune zerolatency \
  -g 50 -c:a aac -b:a 96k -f hls -hls_time 2 -hls_list_size 5 -hls_flags delete_segments \
  "$OUT/hls/live.m3u8" > "$OUT/ffmpeg.log" 2>&1 &
ff=$!
python3 -m http.server 8793 --bind 127.0.0.1 --directory "$OUT/hls" > "$OUT/http.log" 2>&1 &
srv=$!
for i in $(seq 1 30); do [ -f "$OUT/hls/live.m3u8" ] && break; sleep 1; done
sleep 4
"$OUT/streamsoak" http://127.0.0.1:8793/live.m3u8 "$SECS" > "$OUT/soak.txt" 2>&1
code=$?
kill $ff $srv 2> /dev/null
cat "$OUT/soak.txt"
[ $code -eq 0 ] || { echo "streamsoak: the app ended with $code"; exit 1; }
python3 - "$OUT/soak.txt" "$LIMIT" <<'PY'
import sys, re
pts = [(int(m.group(1)), float(m.group(2))) for m in
       (re.match(r"(\d+) s: ([\d.]+) MB", l) for l in open(sys.argv[1])) if m]
pts = [p for p in pts if p[0] >= 60]
if len(pts) < 2:
    sys.exit("streamsoak: too few samples")
rate = (pts[-1][1] - pts[0][1]) / ((pts[-1][0] - pts[0][0]) / 60)
print("streamsoak: %.1f MB a minute after the first minute (at most %s)" % (rate, sys.argv[2]))
sys.exit(1 if rate > float(sys.argv[2]) else 0)
PY
