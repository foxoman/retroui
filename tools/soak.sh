#!/bin/sh
# Soak: each app worked by the kit's smoke run for a long while -- clicks,
# keys, the wheel, typing, for an hour by default (RETRO_SMOKE with
# RETRO_SMOKE_STAY: a click on Exit does not end it) -- its memory sampled
# every 20 seconds. Memory that keeps growing once the app has warmed up is
# a leak's sign: an app fails when it holds more than SOAK_LIMIT_MB (16) at
# the end than half way in -- or a twentieth more, for an app holding more
# than 320 MB then (File Manager's random clicks open the system's folders
# and their pictures: what it holds goes up and down by tens of MB) -- the
# middle sample of the run's last sixth against that of the sixth after the
# half (a cache filled once, a page's pictures, do not count; a spike does
# not either); for an app that says what it holds, the least of the last quarter against
# the least of the one before (0.99.54) -- or ends with a fault. A line an app in build/soak/results.txt (and table.md); its
# samples in build/soak/APP.mem. What an app holds on purpose is taken off: its open documents
# (`heldAccounted`: Retro Atelier's images, Retro Files' viewer) and the UI's font from a file
# (the Control Gallery's clicks reach Appearance and pick one of the system's fonts -- tens of
# MB on a runner with CJK fonts --, held until another is picked). The apps run as on a phone of 2 GB
# (RETRO_DEVICE_MB, SOAK_DEVICE_MB=0 for this machine's own): their caches'
# budgets follow the device's memory, and filled up to a big machine's
# they would look like growth for a long while. RETRO_MEMLOG=1: an app that
# keeps a log of what holds its memory writes it in APP-run.txt (Retro
# Atelier: each open image, its undo steps, the last commands, what is held
# beside them; the Control Gallery: the tabs shown, the memory's parts; Retro
# Files, 0.99.43: what the viewer holds and shows, the folder, the parts).
#
#   sh tools/soak.sh                          60 minutes, the apps below
#   sh tools/soak.sh 10 filemanager mail      10 minutes, these
#
# Linux without a screen: xvfb-run -a sh tools/soak.sh. The clicks can
# delete what they reach: each app runs in a home of its own, and the
# script is best run as a user of its own (SOAK_PREBUILT=1: the programs
# are in build/soak already, built by another) -- one that may write in no folder you care for: Retro Files
# goes wherever that user may, mounted disks too.
set -u
mins=${1:-60}
[ $# -gt 0 ] && shift
# (Retro Board starts a new board past 400 shapes, Retro Navigator keeps
# 8 tabs at most and Retro Atelier 4 images of 40 layers, 256 MB of layers, at most under the
# random input: what they hold does not grow without end -- `smokeOn`; Retro Atelier's Browse
# Assets offers only the library it carries then, no downloads: clicks fetching 4K textures and
# placing them measured the files, not a leak. Navigator shows its pages with the kit's engine
# here, RETRO_WEB=kit: under random input WebKitGTK's own memory grows,
# 20 MB a minute in the app's process, with or without the kit)
apps=${*:-gallery filemanager photo retroboard mail navigator retrodns podcast grow taskman}
limit=${SOAK_LIMIT_MB:-16}
out=build/soak
mkdir -p "$out"
: > "$out/results.txt"
failed=""
secs=$((mins * 60))
for app in $apps; do
  echo "== $app ($mins minutes, RETRO_SMOKE_SEED=$$)"
  if [ -z "${SOAK_PREBUILT:-}" ] && ! nim c -d:release --hints:off -o:"$out/$app" "examples/$app.nim" \
       > "$out/$app-build.txt" 2>&1; then
    echo "$app: did not build" | tee -a "$out/results.txt"
    failed="$failed $app"
    continue
  fi
  home=$(mktemp -d)
  root=$(pwd)
  : > "$out/$app.held"
  web=""
  [ "$app" = navigator ] && web="RETRO_WEB=kit"
  ( cd "$home" && exec env HOME="$home" XDG_CONFIG_HOME="$home/.config" \
      XDG_DATA_HOME="$home/.local/share" XDG_CACHE_HOME="$home/.cache" \
      RETRO_SMOKE=$secs RETRO_SMOKE_STAY=1 RETRO_SMOKE_SEED=$$ RETRO_DEVICE_MB=${SOAK_DEVICE_MB:-2048} RETRO_MEMLOG=1 \
      RETRO_HELD_LOG="$root/$out/$app.held" $web "$root/$out/$app" > "$root/$out/$app-run.txt" 2>&1 ) &
  pid=$!
  : > "$out/$app.mem"
  t=0
  while kill -0 $pid 2>/dev/null; do
    kb=$(awk '/^VmRSS:/ {print $2}' /proc/$pid/status 2>/dev/null || true)
    [ -n "$kb" ] && echo "$t $kb" >> "$out/$app.mem"
    sleep 20
    t=$((t + 20))
    [ $t -gt $((secs + 120)) ] && { kill $pid 2>/dev/null; echo "$app: did not end" >> "$out/$app-run.txt"; }
  done
  wait $pid
  code=$?
  rm -rf "$home"
  # what it holds (RETRO_HELD_LOG: its memory allocator's count once the caches let go of what
  # can be made again, less what it says it holds on purpose -- its open documents --; else what
  # the system says it uses, resident): half way in, at the end (the middle of a sixth of the
  # samples each); the most it used
  src="$out/$app.mem"
  by=resident
  if [ "$(wc -l < "$out/$app.held")" -ge 6 ]; then
    most=$(awk '$2 > m { m = $2 } END { print m + 0 }' "$out/$app.mem")
    awk -v most="$most" '{ print $1, $2 - $4 } END { print -1, most }' "$out/$app.held" > "$out/$app.judged"
    src="$out/$app.judged"
    by=held
  fi
  line=$(awk -v warm=$(( secs / 2 > 60 ? secs / 2 : 60 )) -v limit=$limit -v app=$app -v code=$code -v by=$by '
    function mid(a, b,   n, i, j, v, x) {
      n = 0; for (i = a; i <= b; i++) x[++n] = m[i]
      for (i = 2; i <= n; i++) { v = x[i]; for (j = i - 1; j >= 1 && x[j] > v; j--) x[j + 1] = x[j]; x[j + 1] = v }
      return x[int((n + 1) / 2)]
    }
    # (0.99.58: below nothing is no measure: a layer never painted on is counted, its memory not there yet --
    # 31 empty layers were "-11 MB", and the usual 13 after them "24 MB more")
    function low(a, b,   i, v, some) {
      for (i = a; i <= b; i++) if (m[i] >= 0 && (!some || m[i] < v)) { v = m[i]; some = 1 }
      if (!some) { v = m[a]; for (i = a; i <= b; i++) if (m[i] < v) v = m[i] }
      return v
    }
    $1 == -1 { most = $2; next }
    { N++; t[N] = $1; m[N] = $2; if ($2 > most) most = $2 }
    END {
      if (N < 6) { printf "%s: too few samples (exit %d)\n", app, code; exit }
      w = 1; while (w < N && t[w] < warm) w++
      k = int((N - w + 1) / 6); if (k < 2) k = 2
      if (w + k - 1 > N - k) w = N - 2 * k + 1
      if (w < 1) w = 1
      early = mid(w, w + k - 1); late = mid(N - k + 1, N)
      if (by == "held") {
        # (0.99.54: the least it held in the third quarter against the least in the last: a leak raises
        # the least too, a document of forty layers open at the end -- its small pictures, its brush, what a
        # dialog worked out -- does not. By their middles Retro Atelier failed one night in three, 26 MB
        # more, 12 MB less the night before)
        h = int((w + N) / 2)
        early = low(w, h); late = low(h + 1, N)
      }
      grew = (late - early) / 1024
      room = limit; if (early / 1024 / 20 > room) room = early / 1024 / 20
      verdict = (grew > room || code != 0) ? "FAIL" : "ok"
      printf "%s\t%.1f\t%.1f\t%.1f\t%+.1f\t%d\t%s\t%s\n", app, early / 1024, late / 1024, most / 1024, grew, code, verdict, by
    }' "$src")
  echo "$line" | tee -a "$out/results.txt"
  case "$line" in
    *FAIL*|*"too few"*)
      failed="$failed $app"
      # (what it said last -- a fault's trace, the memory log's last lines --
      # in this log too: a CI's own files are not always reachable)
      echo "-- the end of $out/$app-run.txt:"
      tail -n 60 "$out/$app-run.txt" | cut -c1-300 ;;
  esac
done
{
  echo "| App | Half way in | At the end | Grew | Most used | Exit | | Measured |"
  echo "|---|---|---|---|---|---|---|---|"
  awk -F'\t' 'NF >= 7 { printf "| %s | %s MB | %s MB | %s MB | %s MB | %s | %s | %s |\n", $1, $2, $3, $5, $4, $6, $7, $8 }' "$out/results.txt"
} > "$out/table.md"
cat "$out/table.md"
[ -z "$failed" ] || { echo "soak: failed:$failed"; exit 1; }
