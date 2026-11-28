#!/bin/sh
# The kit's site, as GitHub Pages has it (.github/workflows/pages.yml): the site's app
# (examples/site.nim) at the top with its pages -- the read-me, the docs, the tutorials, the
# examples' read-me and their pictures -- as its files, read as they are opened; Retro Atelier
# and the Control Gallery beside it, in atelier/ and gallery/.
#
#   sh tools/site.sh                  all three, in build/site
#   sh tools/site.sh site             the site's app alone (quick to try: retrokit serves it)
#   RETROWEB=build/retroweb sh ...    with a retroweb built already
#   RETRO_SITE_OUT=DIR sh ...         into DIR (its pages gathered in DIR.files)
#
# Needs what retroweb needs (clang and wasm-ld).
set -eu
cd "$(dirname "$0")/.."
out=${RETRO_SITE_OUT:-build/site}
web=${RETROWEB:-}
if [ -z "$web" ]; then
  nim c -d:release --hints:off -o:build/retroweb src/retroweb.nim
  web=build/retroweb
fi
what=${*:-site atelier gallery}
mkdir -p "$out"
for w in $what; do
  case $w in
    site)
      # (the pages and their pictures: no code, nothing of the docs' own HTML)
      files="$out.files"
      rm -rf "$files"
      mkdir -p "$files/examples"
      cp README.md CHANGELOG.md BUILDING.md "$files/"
      cp examples/README.md "$files/examples/"
      find docs tutorials -type f \( -name '*.md' -o -name '*.png' -o -name '*.jpg' -o -name '*.gif' \) \
           ! -path 'docs/pages/*' ! -path 'docs/api/*' | while read -r f; do
        mkdir -p "$files/$(dirname "$f")"
        cp "$f" "$files/$f"
      done
      "$web" examples/site.nim --out:"$out" --files:"$files" --lazy-files --no-threads --lto:thin \
        --name:"Retro Nim UI" --icon:examples/assets/site-icon-512.png \
        --html:docs/pages/site.html --head:docs/pages/site-head.html
      cp examples/assets/photo-icon-512.png "$out/atelier.png"
      cp examples/assets/gallery-icon.png "$out/gallery.png"
      touch "$out/.nojekyll"
      ;;
    atelier)
      "$web" examples/photo.nim --out:"$out/atelier" --threads --memory:2048 --lto:thin \
        --name:"Retro Atelier" --icon:examples/assets/photo-icon-512.png
      ;;
    gallery)
      "$web" examples/gallery.nim --out:"$out/gallery" --threads --lto:thin \
        --name:"Control Gallery" --icon:examples/assets/gallery-icon.png
      ;;
    *) echo "site.sh: site, atelier or gallery (not $w)"; exit 1 ;;
  esac
done
du -sh "$out"
