#!/bin/sh
# retroui/pshost on Windows, tried under Wine: a .8bf plug-in of the kit's own (testplugin.c,
# its PiPL made here) built with MinGW, and a program that finds it, reads its name and runs
# it. Needs x86_64-w64-mingw32-gcc, windres and wine64 (or wine). From the repository's root:
#   sh tests/pshost/run.sh
set -e
OUT=${PSHOST_OUT:-/tmp/retro-pshost}
rm -rf "$OUT"; mkdir -p "$OUT/plugins"
python3 - "$OUT/pipl.bin" <<'PY'
import struct, sys
def prop(key, data):
    pad = (len(data) + 3) & ~3
    return struct.pack('<IIii', 0x3842494D, key, 0, len(data)) + data + b'\0' * (pad - len(data))
def pas(s): return bytes([len(s)]) + s.encode()
props = [prop(0x6B696E64, struct.pack('<I', 0x3842464D)), prop(0x6E616D65, pas("Test Invert")),
         prop(0x63617467, pas("Retro Tests")), prop(0x38363634, b"PluginMain\0")]
open(sys.argv[1], 'wb').write(struct.pack('<hii', 1, 0, len(props)) + b''.join(props))
PY
printf '16000 PIPL "%s"\n' "$OUT/pipl.bin" > "$OUT/res.rc"
x86_64-w64-mingw32-windres "$OUT/res.rc" -O coff -o "$OUT/res.o"
x86_64-w64-mingw32-gcc -shared -O2 -o "$OUT/plugins/TestInvert.8bf" tests/pshost/testplugin.c "$OUT/res.o"
nim c --hints:off --warnings:off -d:mingw --cpu:amd64 --threads:on -d:useMalloc --app:console \
  --nimcache:"$OUT/cache" -o:"$OUT/hosttest.exe" tests/pshost/hosttest.nim
WINE=$(command -v wine64 || command -v wine || echo /usr/lib/wine/wine64)
env -i HOME="$HOME" PATH=/usr/bin:/bin WINEPREFIX="$OUT/prefix" WINEDEBUG=-all \
  "$WINE" "$OUT/hosttest.exe" "$(winepath -w "$OUT/plugins" 2>/dev/null || echo "Z:$OUT/plugins" | tr / '\\')"
