## Linux's own sensors, read from the kernel's files (/sys/bus/iio/devices: a tablet's or a laptop's
## accelerometer, its light, pressure, temperature, nearness and compass) -- what `motion`,
## `shaken` (`retroui/device`) and `sensor` (`retroui/hardware`) stand on there (0.99.59). Reading
## needs no daemon and no permission; a machine without them has an empty folder.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, math]

var iioDir* = "/sys/bus/iio/devices"
  ## Where the kernel shows them (the tests' own folder of files, else left alone).

type
  IioAxes* = object
    ## Three numbers of one sensor -- how it is pulled, where north is --: its files, found once.
    path: string                      ## the device's folder ("": none)
    raw: array[3, string]
    scale, offset: array[3, float]
    turn: array[9, float]             ## how the sensor sits in the machine (its mount matrix)
  IioOne* = object
    ## One number: light, pressure...
    raw: string
    scale, offset: float
    input: bool                       ## (the file has the value itself, nothing to work out)

proc num(path: string; none: float): float =
  try: parseFloat(readFile(path).strip)
  except CatchableError: none

proc devices(): seq[string] =
  try:
    for _, d in walkDir(iioDir):
      if d.extractFilename.startsWith("iio:device"): result.add d
  except OSError: discard

proc findAxes*(kind: string): IioAxes =
  ## The first sensor of `kind` ("accel", "magn") that has x, y and z.
  for d in devices():
    let base = d / "in_" & kind
    if not (fileExists(base & "_x_raw") and fileExists(base & "_y_raw") and
            fileExists(base & "_z_raw")): continue
    result.path = d
    for i, a in ["x", "y", "z"]:
      result.raw[i] = base & "_" & a & "_raw"
      result.scale[i] = num(base & "_" & a & "_scale", num(base & "_scale", 1.0))
      result.offset[i] = num(base & "_" & a & "_offset", num(base & "_offset", 0.0))
    const still = [1.0, 0, 0, 0, 1, 0, 0, 0, 1]
    result.turn = still
    for f in [base & "_mount_matrix", d / "in_mount_matrix", d / "mount_matrix"]:
      let m = (try: readFile(f) except CatchableError: "").multiReplace((",", " "), (";", " ")).splitWhitespace
      if m.len != 9: continue
      try:
        for i in 0 .. 8: result.turn[i] = parseFloat(m[i])
      except ValueError: result.turn = still
      break
    return

proc there*(a: IioAxes): bool = a.path.len > 0
  ## There is such a sensor.

proc read*(a: IioAxes; into: var array[3, float]): bool =
  ## Its numbers now (m/s² for "accel", gauss for "magn") along the screen's x, y and out of it; false
  ## when it says nothing (just woken, or gone).
  if a.path.len == 0: return false
  var v: array[3, float]
  for i in 0 .. 2:
    let r = num(a.raw[i], NaN)
    if r.isNaN: return false
    v[i] = (r + a.offset[i]) * a.scale[i]
  for i in 0 .. 2:
    into[i] = a.turn[i * 3] * v[0] + a.turn[i * 3 + 1] * v[1] + a.turn[i * 3 + 2] * v[2]
  true

proc findOne*(names: openArray[string]): IioOne =
  ## The first sensor with a channel of `names` ("illuminance", "pressure").
  for d in devices():
    for n in names:
      let base = d / "in_" & n
      if fileExists(base & "_input"): return IioOne(raw: base & "_input", scale: 1, input: true)
      if fileExists(base & "_raw"):
        return IioOne(raw: base & "_raw", scale: num(base & "_scale", 1.0),
                      offset: num(base & "_offset", 0.0))

proc there*(o: IioOne): bool = o.raw.len > 0
  ## There is such a sensor.

proc read*(o: IioOne): float =
  ## Its value now, in the kernel's unit (lux, kilopascals, thousandths of a degree); NaN for none.
  if o.raw.len == 0: return NaN
  let r = num(o.raw, NaN)
  if o.input: r else: (r + o.offset) * o.scale
