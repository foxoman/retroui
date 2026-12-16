#!/usr/bin/env sh
# Now Playing builds, for Termux or any Linux/macOS with Nim and retroui
# (nimble install retroui).
#
#   sh build.sh apk       build/NowPlaying.apk (signed with the key in ~/.retro/android)
#   sh build.sh install   the same, then opens Android's installer
#   sh build.sh desktop   runs it in a window, with a made-up player
#   sh build.sh test      the player's tests
set -e
cd "$(dirname "$0")"

NAME="Now Playing"
ID="net.foxoman.nowplaying"
VERSION="2.10.1"
CODE="38"
ABIS="${ABIS:-arm64-v8a}"

case "${1:-apk}" in
  desktop) nim c -r -d:release -d:useMalloc --hints:off nowplaying.nim ;;   # (NOWPLAYING_DEMO=1: a made-up player)
  test) nim c -r -d:useMalloc --hints:off --warnings:off tests/test_player.nim ;;
  apk|install)
    mkdir -p build
    extra=""
    [ "$1" = install ] && extra="--install"
    retroapk nowplaying.nim --name:"$NAME" --id:"$ID" --version:"$VERSION" --code:"$CODE" \
      --icon:icon.png --abi:"$ABIS" --nim:-d:useMalloc $RETROAPK_FLAGS \
      -o:build/NowPlaying.apk $extra
    ;;
  *) echo "usage: sh build.sh apk|install|desktop|test"; exit 1 ;;
esac
