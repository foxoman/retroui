## retro_gauges in Retro Designer: `dial` with its parameters (the inspector edits them, the
## designer draws it as the app will) and an example in the Widget Box. `retrokit designer`
## builds the designer with it when the app imports retro_gauges (docs/packages.md).

import std/tables
import retrodesigner/[registry, values]
import ../retro_gauges

proc callDial(a: var Args): Value =
  dial(a.argFloat(0, 0.0), lo = a.argFloat(1, 0.0), hi = a.argFloat(2, 100.0),
        label = a.argStr(3, ""), unit = a.argStr(4, ""), w = a.argInt(5, 0), h = a.argInt(6, 0),
        digits = a.argInt(7, 0), ticks = a.argInt(8, 10))
  Value()

packageControls.add proc () =
  controls["dial"] = Control(name: "dial", module: "retro_gauges",
    doc: "A dial: value between lo and hi shown by a needle over a scale, the number with its unit, label at its foot.",
    overloads: @[Overload(params: @[
      Param(name: "value", typ: "float", default: "", kind: kFloat),
      Param(name: "lo", typ: "float", default: "0.0", kind: kFloat),
      Param(name: "hi", typ: "float", default: "100.0", kind: kFloat),
      Param(name: "label", typ: "string", default: "\"\"", kind: kStr),
      Param(name: "unit", typ: "string", default: "\"\"", kind: kStr),
      Param(name: "w", typ: "int", default: "0", kind: kInt),
      Param(name: "h", typ: "int", default: "0", kind: kInt),
      Param(name: "digits", typ: "int", default: "0", kind: kInt),
      Param(name: "ticks", typ: "int", default: "10", kind: kInt)], call: callDial)])
  widgetBox.add Example(name: "dial", title: "Dial (retro_gauges)",
    about: "A dial from the retro_gauges package: a needle over a scale, the number and its unit.",
    part: "Packages", w: 200, h: 150,
    code: "dial(72, hi = 180, label = \"Speed\", unit = \"km/h\", w = 170, h = 130)",
    decls: "", imports: @["retro_gauges"])
