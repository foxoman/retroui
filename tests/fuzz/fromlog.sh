#!/bin/sh
# The inputs a fuzz run printed in its log (tests/fuzz/libfuzz.sh: "-----BEGIN TARGET NAME
# (N bytes)-----", base64, "-----END TARGET-----") written back as files, in
# build/fuzz/fromlog/TARGET-NAME -- a GitHub job's log too (`gh api
# repos/OWNER/REPO/actions/jobs/ID/logs`: each line's time is taken off).
#
#   sh tests/fuzz/fromlog.sh job.log
#
# Then: FUZZ_TARGET=TARGET ./lfr build/fuzz/fromlog/TARGET-NAME (the -d:fuzzStandalone build,
# tests/fuzz/libfuzz.nim), and a fixed one kept as tests/data/fuzz/TARGET-N.bin.
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
set -eu
[ $# -eq 1 ] || { echo "usage: $0 LOG"; exit 2; }
out=build/fuzz/fromlog
mkdir -p "$out"
sed 's/^[0-9]\{4\}-[0-9][0-9]-[0-9][0-9]T[0-9:.]*Z //' "$1" | awk -v out="$out" '
  /^-----BEGIN [a-z0-9]+ [^ ]+ \([0-9]+ bytes\)-----$/ { t = $2; n = $3; f = out "/" t "-" n; b = ""; on = 1; next }
  /^-----END / && on { print b > (f ".b64"); close(f ".b64"); print f; on = 0; next }
  on { b = b $0 }
' | while read -r f; do
  base64 -d < "$f.b64" > "$f" && rm "$f.b64"
  echo "$f ($(wc -c < "$f") bytes)"
done
