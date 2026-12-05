## The filters of G'MIC (the `gmic` program, free, of the GREYC lab), used when it is installed:
## a few hundred filters -- cartoon, pencil, watercolor, stained glass, cubism -- beside the kit's
## own. A picture is handed to `gmic` as a PNG and taken back (`runGmic`, `gmicFn`); `gmicFilters`
## lists a choice of them with their settings, any other command can be typed.
##
## .. code-block:: nim
##   if gmicPath().len > 0:
##     let f = gmicFilters()[0]
##     d.applyFilter(0, gmicFn(gmicCommand(f, @[])))
##
## Not on Android, iOS or the web: no program to run there.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, math]
when not (defined(android) or defined(ios) or defined(js) or defined(emscripten)):
  import std/[os, osproc, times, streams]
  import imaging
import gfx, photofx, photo

type
  GmicParam* = object
    ## A setting of a filter: a number `lo` .. `hi` (`dec` decimals), or one of `choices`.
    label*: string
    lo*, hi*, val*: float
    dec*: int
    choices*: seq[string]

  GmicFilter* = object
    ## A filter of `gmic`.
    name*, category*: string
    command*: string           ## its command, $1, $2... its settings
    params*: seq[GmicParam]

  GmicError* = object of CatchableError
    ## `gmic` is not there, or failed (its message).

proc n(label: string; lo, hi, val: float; dec = 0): GmicParam =
  GmicParam(label: label, lo: lo, hi: hi, val: val, dec: dec)

proc gmicPath*(): string =
  ## Where the `gmic` program is ("": not installed).
  when defined(android) or defined(ios) or defined(js) or defined(emscripten): ""
  else: findExe("gmic")

proc gmicFilters*(): seq[GmicFilter] =
  ## A choice of `gmic`'s filters, with their settings.
  @[
    GmicFilter(name: "Cartoon", category: "Artistic", command: "cartoon $1,$2,$3,$4,$5,$6",
               params: @[n("Smoothness:", 0, 10, 3, 1), n("Sharpen:", 0, 400, 200), n("Edges:", 0, 30, 20),
                         n("Line Thickness:", 0, 1, 0.25, 2), n("Color Strength:", 0, 3, 1.5, 1), n("Levels:", 2, 32, 8)]),
    GmicFilter(name: "Pencil", category: "Artistic", command: "pencilbw $1,$2",
               params: @[n("Size:", 0, 5, 0.3, 1), n("Amplitude:", 0, 200, 60)]),
    GmicFilter(name: "Sketch", category: "Artistic",
               command: "sketchbw 1,$1,180,$2,1,0.02,0.5,0.75,0.1,0.7,3,1",
               params: @[n("Angle:", 0, 180, 45), n("Length:", 0, 100, 30)]),
    GmicFilter(name: "Oil (Kuwahara)", category: "Artistic", command: "kuwahara $1",
               params: @[n("Size:", 1, 30, 5)]),
    GmicFilter(name: "Pop Art Grid", category: "Artistic", command: "warhol $1,$2,$3,$4",
               params: @[n("Across:", 1, 6, 3), n("Down:", 1, 6, 3), n("Smoothness:", 0, 10, 2, 1),
                         n("Color:", 0, 100, 40)]),
    GmicFilter(name: "Cubism", category: "Artistic", command: "cubism $1,$2,$3,$4,0",
               params: @[n("Iterations:", 10, 500, 160), n("Block Size:", 5, 100, 30), n("Angle:", 0, 90, 45),
                         n("Opacity:", 0, 1, 0.7, 2)]),
    GmicFilter(name: "Stained Glass", category: "Artistic", command: "stained_glass $1,$2,1",
               params: @[n("Edges:", 0, 50, 20), n("Shading:", 0, 1, 0.1, 2)]),
    GmicFilter(name: "Box Fitting", category: "Artistic", command: "boxfitting $1,0,$2,3,0",
               params: @[n("Smallest:", 1, 30, 3), n("Density:", 0, 1, 0.1, 2)]),
    GmicFilter(name: "Rodilius", category: "Artistic", command: "rodilius $1,$2,400,10,0,3,0.5",
               params: @[n("Amplitude:", 0, 30, 10), n("Thickness:", 0, 10, 4, 1)]),
    GmicFilter(name: "Stencil", category: "Black and White", command: "stencilbw $1,$2",
               params: @[n("Edges:", 0, 30, 10), n("Smoothness:", 0, 30, 20)]),
    GmicFilter(name: "Dithered", category: "Black and White", command: "ditheredbw"),
    GmicFilter(name: "Old Photo", category: "Photo", command: "old_photo"),
    GmicFilter(name: "Instant Photo", category: "Photo", command: "polaroid $1,$2",
               params: @[n("Border:", 0, 40, 10), n("Bottom:", 0, 80, 20)]),
    GmicFilter(name: "Soft Glow", category: "Photo", command: "glow $1%",
               params: @[n("Amount:", 0, 10, 1, 1)]),
    GmicFilter(name: "Light Rays", category: "Photo", command: "lightrays $1,$2,$3,0.5,0.5,0",
               params: @[n("Density:", 0, 300, 100), n("Across:", 0, 1, 0.5, 2), n("Down:", 0, 1, 0.5, 2)]),
    GmicFilter(name: "Water", category: "Distort", command: "water $1,$2",
               params: @[n("Amplitude:", 0, 100, 30), n("Smoothness:", 0, 5, 1.5, 1)]),
    GmicFilter(name: "Deform", category: "Distort", command: "deform $1", params: @[n("Amplitude:", 0, 50, 10)]),
    GmicFilter(name: "Fisheye", category: "Distort", command: "fisheye 50,50,$1,$2",
               params: @[n("Radius:", 0, 100, 50), n("Amplitude:", 0, 2, 0.5, 2)]),
    GmicFilter(name: "Flower", category: "Distort", command: "flower $1,$2,0,0,50,50,0",
               params: @[n("Amplitude:", 0, 100, 30), n("Petals:", 2, 20, 6)]),
    GmicFilter(name: "Mosaic", category: "Stylize", command: "mosaic $1,$2",
               params: @[n("Density:", 0.1, 2, 0.5, 2), n("Edges:", 0, 5, 2, 1)]),
    GmicFilter(name: "Fire Edges", category: "Stylize", command: "fire_edges $1,$2,1,0",
               params: @[n("Edges:", 0, 3, 0.7, 2), n("Attenuation:", 0, 1, 0.25, 2)]),
    GmicFilter(name: "Edges", category: "Stylize", command: "edges $1", params: @[n("Threshold:", 0, 100, 15)])]

proc gmicCommand*(f: GmicFilter; vals: seq[float]): string =
  ## `f`'s command with its settings (`vals`; missing ones as they start).
  result = f.command
  for i in countdown(f.params.high, 0):
    let p = f.params[i]
    let v = if i < vals.len: clamp(vals[i], p.lo, p.hi) else: p.val
    let s = if p.choices.len > 0 or p.dec == 0: $int(round(v)) else: formatFloat(v, ffDecimal, p.dec)
    result = result.replace("$" & $(i + 1), s)

proc splitCommand(cmd: string): seq[string] =
  ## (a command's words: spaces part them, quotes keep them together)
  var cur = ""
  var q = '\0'
  for c in cmd:
    if q != '\0':
      if c == q: q = '\0' else: cur.add c
    elif c in {'"', '\''}: q = c
    elif c in Whitespace:
      if cur.len > 0:
        result.add cur
        cur = ""
    else: cur.add c
  if cur.len > 0: result.add cur

proc runGmic*(command: string; src: Img; inner: Rect): Img =
  ## `inner` of `src` through `gmic` and `command` (its words: "cartoon 3,200"), back into `src`
  ## (a picture it made bigger or smaller -- a frame -- fitted into `inner`). Raises `GmicError`.
  when defined(android) or defined(ios) or defined(js) or defined(emscripten):
    raise newException(GmicError, "no external filters here")
  else:
    let exe = gmicPath()
    if exe.len == 0: raise newException(GmicError, "the gmic program is not installed")
    let words = splitCommand(command)
    if words.len == 0: raise newException(GmicError, "no command")
    let dir = getTempDir() / ("retro-gmic-" & $getCurrentProcessId() & "-" & $(int(epochTime() * 1000) mod 1_000_000))
    createDir(dir)
    when defined(posix):
      try: setFilePermissions(dir, {fpUserRead, fpUserWrite, fpUserExec})    # (the user's alone)
      except OSError: discard
    defer: removeDir(dir)
    var b = newBitmap(inner.w, inner.h)
    for y in 0 ..< inner.h:
      for x in 0 ..< inner.w: b.px[y * inner.w + x] = src.px[(inner.y + y) * src.w + inner.x + x]
    writeFile(dir / "in.png", encodePng(b, level = 1))
    var args = @["-input", dir / "in.png"]
    args.add words
    args.add ["-output", dir / "out.png"]
    var output = ""
    var code = 1
    try:
      # (its words handed over as they are: no shell between)
      let p = startProcess(exe, args = args, options = {poStdErrToStdOut})
      output = p.outputStream.readAll()
      code = p.waitForExit()
      p.close()
    except OSError as e: output = e.msg
    if code != 0 or not fileExists(dir / "out.png"):
      var why = ""
      for line in output.splitLines:
        if "error" in line.toLowerAscii or "unknown" in line.toLowerAscii:
          # (its colors -- the terminal's escape codes -- taken out)
          why = ""
          var i = 0
          while i < line.len:
            if line[i] == '\e':
              while i < line.len and line[i] != 'm': inc i
            else: why.add line[i]
            inc i
          why = why.replace("***", "").strip
      raise newException(GmicError, if why.len > 0: why else: "gmic failed (" & $code & ")")
    let ob = decodePng(readFile(dir / "out.png"))
    var outPx = ob.px
    if ob.w != inner.w or ob.h != inner.h:
      outPx = resample(ob.px, ob.w, ob.h, inner.w, inner.h, rsBilinear)
    result = src
    for y in 0 ..< inner.h:
      for x in 0 ..< inner.w: result.px[(inner.y + y) * src.w + inner.x + x] = outPx[y * inner.w + x]

proc gmicFn*(command: string): FilterFn =
  ## `command` as a filter (`runGmic`).
  result = proc (src: Img; inner: Rect): Img = runGmic(command, src, inner)
