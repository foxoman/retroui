#!/bin/sh
## zig's clang as the C compiler (src/retroui/zigcc.sh, which says how), by the name the builds here have always used.
##
##   nim c --cc:clang --clang.exe:tools/zigcc.sh --clang.linkerexe:tools/zigcc.sh app.nim
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

exec sh "$(dirname "$0")/../src/retroui/zigcc.sh" "$@"
