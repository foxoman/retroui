## Environment variables read with nothing allocated (0.99.38): `envSet`, `envIs`. On Windows
## Nim's `getEnv` and `existsEnv` make a wide copy of the name each time; the kit reads a few
## each frame (Windows' two allocations a frame in every benchmark scene, `RETRO_THEME` and
## `RETRO_SYSTEM_CONTRAST`).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

when defined(windows):
  import uirelays/drivers/winimport   # (Windows' functions in the import table: winapi)
  proc getEnvironmentVariableW(name, buf: ptr uint16; size: uint32): uint32 {.
    stdcall, importc: "GetEnvironmentVariableW", winapi: "kernel32".}
  proc wideName(s: static string): auto =
    var a: array[s.len + 1, uint16]
    for i, c in s: a[i] = uint16(ord(c))
    a
else:
  proc envGet(name: cstring): cstring {.importc: "getenv", header: "<stdlib.h>".}
  proc envCmp(a, b: cstring): cint {.importc: "strcmp", header: "<string.h>".}

proc envSet*(name: static string): bool =
  ## (0.99.38) The environment variable `name` is set -- `existsEnv`, asked with nothing allocated:
  ## on Windows Nim's makes a wide copy of the name each time, and the kit asks some each frame
  ## (Windows' two allocations a frame in every benchmark scene).
  when defined(windows):
    const w = wideName(name)
    var buf: array[2, uint16]
    getEnvironmentVariableW(unsafeAddr w[0], addr buf[0], 2) > 0'u32
  else: envGet(name) != nil

proc envIs*(name: static string; values: openArray[string]): bool =
  ## (0.99.38) The environment variable `name` is one of `values` (each 15 characters at most),
  ## asked with nothing allocated (`envSet`).
  when defined(windows):
    const w = wideName(name)
    var buf: array[16, uint16]
    let n = int(getEnvironmentVariableW(unsafeAddr w[0], addr buf[0], 16))
    if n == 0 or n >= 16: return false
    for v in values:
      if v.len != n: continue
      var same = true
      for i in 0 ..< n:
        if buf[i] != uint16(ord(v[i])): (same = false; break)
      if same: return true
    false
  else:
    let p = envGet(name)
    if p == nil: return false
    for v in values:
      if envCmp(cstring(v), p) == 0: return true
    false
