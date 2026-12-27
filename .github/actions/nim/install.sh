#!/usr/bin/env bash
# Nim $1 in ~/.retro-nim, on the PATH of the job's next steps: as it is when the cache had it, else
# nim-lang.org's archive -- looked at before it is unpacked: a page of words is no archive --, asked three times,
# else built from GitHub's copy of its sources (some six minutes).
#
#   bash .github/actions/nim/install.sh 2.4.4          (RETRO_NIM_FROM=source: the sources at once, to try it)
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
set -u
version=${1:-2.4.4}
home="$HOME/.retro-nim"
dir="$home/nim-$version"
system=$(uname -s)

works() { "$dir/bin/nim" --version 2>/dev/null | head -1 | grep -q "Version $version "; }

archive() {     # archive URL: fetched, a true archive, unpacked in $home
  local url=$1 file="$home/${1##*/}"
  for try in 1 2 3; do
    echo "nim: $url (try $try)"
    if curl -fsSL --connect-timeout 20 --max-time 300 -o "$file" "$url"; then
      case $file in
        *.zip) if unzip -tq "$file" > /dev/null 2>&1 && unzip -q -o "$file" -d "$home"; then rm -f "$file"; return 0; fi ;;
        *) if xz -t "$file" 2> /dev/null && tar -xJf "$file" -C "$home"; then rm -f "$file"; return 0; fi ;;
      esac
      echo "nim: that is no archive: $(head -c 80 "$file" | tr -d '\0\n')"
    fi
    rm -f "$file"
    sleep $((try * 5))
  done
  return 1
}

sources() {     # its sources from GitHub, built: the compiler, nimble
  echo "nim: built from its sources"
  rm -rf "$dir"
  for try in 1 2 3; do
    git clone -q --depth 1 --branch "v$version" https://github.com/nim-lang/Nim.git "$dir" && break
    rm -rf "$dir"
    sleep $((try * 10))
  done
  [ -d "$dir" ] || return 1
  (cd "$dir" && case $system in
     MINGW* | MSYS*) cmd //c build_all.bat ;;
     *) sh build_all.sh ;;
   esac) > "$home/build.log" 2>&1 || { tail -n 40 "$home/build.log"; return 1; }
  # (what the compiler was made with, and its history: half a gigabyte the cache need not hold)
  rm -rf "$dir/.git" "$dir"/csources* "$dir/nimcache" "$dir/bin"/nim_csources* "$home/build.log"
}

mkdir -p "$home"
if ! works; then
  case $system in
    Linux) [ "$(uname -m)" = x86_64 ] && from="https://nim-lang.org/download/nim-$version-linux_x64.tar.xz" ;;
    MINGW* | MSYS*) from="https://nim-lang.org/download/nim-${version}_x64.zip" ;;
  esac
  # (a Mac has no archive of a built one there: from its sources, once, then from the cache)
  if [ "${RETRO_NIM_FROM:-}" = source ] || [ -z "${from:-}" ] || ! archive "$from" || ! works; then sources; fi
  works || { echo "nim: no Nim $version"; exit 1; }
fi
"$dir/bin/nim" --version | head -1

# (0.99.53: the kit needs no package but Nim, and nimble fetched the list of all of them before each task: a 404 of
# that page kept two programs out of a release. An empty list is one it has)
mkdir -p "$HOME/.nimble"
[ -f "$HOME/.nimble/packages_official.json" ] || echo '[]' > "$HOME/.nimble/packages_official.json"

if [ -n "${GITHUB_PATH:-}" ]; then
  mkdir -p "$HOME/.nimble/bin"
  case $system in
    MINGW* | MSYS*) cygpath -w "$dir/bin" >> "$GITHUB_PATH"; cygpath -w "$HOME/.nimble/bin" >> "$GITHUB_PATH" ;;
    *) echo "$dir/bin" >> "$GITHUB_PATH"; echo "$HOME/.nimble/bin" >> "$GITHUB_PATH" ;;
  esac
fi
