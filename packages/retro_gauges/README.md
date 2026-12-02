# retro_gauges

A Retro package of Nim only: `dial`, a dial for [Retro Nim UI](../../README.md) apps -- a
speed, a level, a load -- drawn by the kit, the same on every system, in Retro Designer too.

```nim
import retroui, retro_gauges

var speed = 72.0
app "Car", 360, 240:
  row:
    dial(speed, hi = 180, label = "Speed", unit = "km/h", w = 160, h = 130)
    dial(0.4, hi = 1, label = "Fuel", digits = 2,
         zones = [(0.15, dialBad), (1.0, dialGood)], w = 160, h = 130)
  slider(speed, 0, 180)
```

`dial(value, lo, hi, label, unit, w, h, zones, digits, ticks)`: the needle over a scale of
`ticks` steps, the number with its `unit`, `label` at its foot; `zones` colors the scale up to
each value (`dialGood`, `dialWarn`, `dialBad`, or any color). Screen readers read it as a
progress bar with its value.

- Install: `nimble install` here (or `--path:` this folder's `src`).
- Retro Designer: `retrokit designer app.nim` finds it in the app's imports and offers `dial`
  in the Widget Box (`src/retro_gauges/designer.nim`).

How a Retro package is made: [docs/packages.md](../../docs/packages.md).
