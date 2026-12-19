## The kit's shaders for Direct3D compiled to DXBC once, when the kit is made (0.99.37): writes
## src/retroui/d3dbuilt.nim, which a Windows app carries -- its first start compiles nothing, and
## Windows' compiler (d3dcompiler_47) is not loaded at all. A Windows program: run on Windows, or
## under Wine, by `python3 tools/shaders.py --dxbc` (Wine's compiler is vkd3d-shader's). Each
## entry is used only for the very HLSL it was made from (`d3dshaders`); any other is compiled as
## before, on the device.
##
##     nim c --os:windows --cpu:amd64 -d:release -o:dxbc.exe tools/dxbc.nim
##     wine dxbc.exe src/retroui/d3dbuilt.nim
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils]
import ../src/retroui/gpushaders

proc D3DCompile(src: pointer; len: csize_t; name: cstring; defines, incl: pointer; entry, target: cstring;
                flags1, flags2: uint32; code, errors: ptr pointer): int32
  {.stdcall, dynlib: "d3dcompiler_47.dll", importc.}

type BlobVt = object
  queryInterface, addRef: pointer
  release: proc (b: pointer): uint32 {.stdcall.}
  getBufferPointer: proc (b: pointer): pointer {.stdcall.}
  getBufferSize: proc (b: pointer): csize_t {.stdcall.}

proc blobBytes(b: pointer): string =
  if b == nil: return ""
  let vt = cast[ptr ptr BlobVt](b)[]
  let n = int(vt.getBufferSize(b))
  result = newString(n)
  if n > 0: copyMem(addr result[0], vt.getBufferPointer(b), n)
  discard vt.release(b)

proc fnv64(s: string): uint64 =
  result = 0xcbf29ce484222325'u64
  for c in s: result = (result xor uint64(ord(c))) * 0x100000001b3'u64

# (the kit's programs' shaders, as `d3dshaders` gives them to the device: each once)
const shaders = [(mainVertInfo, mainVertHlsl, "vs"), (blitVertInfo, blitVertHlsl, "vs"),
                 (fxVertInfo, fxVertHlsl, "vs"), (mainFragInfo, mainFragHlsl, "ps"),
                 (blitFragInfo, blitFragHlsl, "ps"), (downFragInfo, downFragHlsl, "ps"),
                 (boxFragInfo, boxFragHlsl, "ps"), (glassFragInfo, glassFragHlsl, "ps"),
                 (copyFragInfo, copyFragHlsl, "ps"), (cutFragInfo, cutFragHlsl, "ps"),
                 (lensFragInfo, lensFragHlsl, "ps"), (materialFragInfo, materialFragHlsl, "ps")]
const Model = "5_0"     # (feature level 11 and 12; a level 10 device compiles its 4_0 on the device)

proc bytesLit(s: string): string =
  ## (bytes as Nim string literals of 32 each, joined when the kit is compiled -- 0.99.38: not chained
  ## with `&`: two hundred of those nest deeper than the Windows compiler's stack, which then quits
  ## with no word)
  result = " joined([\n    \""
  for i, c in s:
    if i > 0 and i mod 32 == 0: result.add "\",\n    \""
    result.add "\\x" & toHex(ord(c), 2)
  result.add "\"])"

let outPath = if paramCount() >= 1: paramStr(1) else: "src/retroui/d3dbuilt.nim"
var o = "## The kit's shaders for Direct3D as DXBC, compiled when the kit was made (0.99.37, `d3dshaders`):\n" &
        "## each used only for the HLSL it was made from -- `key`, that HLSL's and its target's FNV-1a --;\n" &
        "## `hash`, its source's (`tools/shaders.py --check`).\n" &
        "##\n## MADE BY tools/dxbc.nim (python3 tools/shaders.py --dxbc) -- DO NOT EDIT\n\n" &
        "proc joined(parts: openArray[string]): string {.compileTime.} =\n" &
        "  for p in parts: result.add p\n\n" &
        "const builtDxbc* = [\n"
var total = 0
for (info, hlsl, kind) in shaders:
  let target = kind & "_" & Model
  var code, errs: pointer = nil
  let hr = D3DCompile(unsafeAddr hlsl[0], csize_t(hlsl.len), "retro", nil, nil, "main", cstring(target),
                      1'u32 shl 15, 0, addr code, addr errs)
  let msg = blobBytes(errs)
  let b = blobBytes(code)
  if hr < 0 or b.len < 32 or not b.startsWith("DXBC"):
    quit("dxbc: " & info.name & " " & target & ": " & (if msg.len > 0: msg.strip else: "0x" & toHex(uint32(hr))))
  total += b.len
  o.add "  (name: \"" & info.name & "\", hash: 0x" & toHex(info.hash).toLowerAscii & "'u64, target: \"" & target &
        "\", key: 0x" & toHex(fnv64(target & "\0" & hlsl)).toLowerAscii & "'u64, code:" & bytesLit(b) & "),\n"
o.add "]\n"
writeFile(outPath, o)
echo "dxbc: ", shaders.len, " shaders, ", total, " bytes of DXBC -> ", outPath
