#!/bin/sh
# Nothing of more than 48 KB on the stack (0.99.49; Nim 2.4's --reportLargeStackObjects): a big object kept
# or passed by value is a copy each call, and a phone's thread has 1 MB for all of them. (A buffer to read
# into, 16 KB, is fine; a JPEG's decoder, 27 KB, the largest there is besides an SVG's noise, 37.)
#
#   sh tools/stackcheck.sh [app.nim ...]      # the biggest examples when none is named
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
set -u
apps=${*:-"examples/gallery.nim examples/filemanager.nim examples/photo.nim examples/navigator.nim"}
tmp=$(mktemp -d)
found=0
for a in $apps; do
  nim c --compileOnly --hints:off --reportLargeStackObjects:49152 -d:release -d:useMalloc --path:src \
    --nimcache:"$tmp/nc" -o:"$tmp/x" "$a" > "$tmp/log" 2>&1 || { tail -5 "$tmp/log"; found=1; }
  if grep "\[LargeStackObject\]" "$tmp/log"; then found=1; else echo "$a: none over 48 KB"; fi
  rm -rf "$tmp/nc"
done
rm -rf "$tmp"
exit $found
