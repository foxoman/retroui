## retroui/lottie (0.97): a Lottie file read and its frames drawn -- a square moving along its
## keyframes (linear, eased, held), a group's transform and opacity, an ellipse's stroke, a
## layer moved by its parent, a precomposition's own layers, a solid layer, a gradient --, and
## played in the layout: frames asked only while it plays, one still frame with less movement;
## masks that add and take away, track mattes and inverted ones, a trim path (0.98).

import std/[math, strutils]
import retroui
import retroui/[lottie, canvas2d]
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

const Doc = """
{"v":"5.7.0","fr":30,"ip":0,"op":60,"w":100,"h":100,"nm":"test",
 "assets":[{"id":"comp1","layers":[
   {"ty":4,"ind":1,"ip":0,"op":60,"st":0,"sr":1,
    "ks":{"p":{"a":0,"k":[75,75]},"a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},"r":{"a":0,"k":0},"o":{"a":0,"k":100}},
    "shapes":[{"ty":"rc","p":{"a":0,"k":[0,0]},"s":{"a":0,"k":[10,10]},"r":{"a":0,"k":0}},
              {"ty":"fl","c":{"a":0,"k":[1,1,0,1]},"o":{"a":0,"k":100}}]}]}],
 "layers":[
  {"ty":4,"ind":1,"nm":"mover","ip":0,"op":60,"st":0,"sr":1,
   "ks":{"p":{"a":1,"k":[{"t":0,"s":[20,20],"o":{"x":0,"y":0},"i":{"x":1,"y":1}},{"t":30,"s":[80,20]}]},
         "a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},"r":{"a":0,"k":0},"o":{"a":0,"k":100}},
   "shapes":[{"ty":"gr","it":[
       {"ty":"rc","p":{"a":0,"k":[0,0]},"s":{"a":0,"k":[10,10]},"r":{"a":0,"k":0}},
       {"ty":"fl","c":{"a":0,"k":[1,0,0,1]},"o":{"a":0,"k":100}},
       {"ty":"tr","p":{"a":0,"k":[0,0]},"a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},"r":{"a":0,"k":0},"o":{"a":0,"k":100}}]}]},
  {"ty":3,"ind":2,"nm":"parent","ip":0,"op":60,"st":0,"sr":1,
   "ks":{"p":{"a":0,"k":[0,40]},"a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},"r":{"a":0,"k":0},"o":{"a":0,"k":100}}},
  {"ty":4,"ind":3,"nm":"child","parent":2,"ip":0,"op":60,"st":0,"sr":1,
   "ks":{"p":{"a":0,"k":[20,10]},"a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},"r":{"a":0,"k":0},"o":{"a":0,"k":100}},
   "shapes":[{"ty":"el","p":{"a":0,"k":[0,0]},"s":{"a":0,"k":[16,16]}},
             {"ty":"st","c":{"a":0,"k":[0,0,1,1]},"o":{"a":0,"k":100},"w":{"a":0,"k":2},"lc":2,"lj":2},
             {"ty":"fl","c":{"a":0,"k":[0,1,0,1]},"o":{"a":1,"k":[{"t":0,"s":[100],"h":1},{"t":20,"s":[0]}]}}]},
  {"ty":0,"ind":4,"refId":"comp1","ip":0,"op":60,"st":0,"sr":1,"w":100,"h":100,
   "ks":{"p":{"a":0,"k":[0,0]},"a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},"r":{"a":0,"k":0},"o":{"a":0,"k":100}}},
  {"ty":4,"ind":5,"nm":"gradient","ip":0,"op":60,"st":0,"sr":1,
   "ks":{"p":{"a":0,"k":[20,80]},"a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},"r":{"a":0,"k":0},"o":{"a":0,"k":100}},
   "shapes":[{"ty":"rc","p":{"a":0,"k":[0,0]},"s":{"a":0,"k":[20,10]},"r":{"a":0,"k":0}},
             {"ty":"gf","o":{"a":0,"k":100},"r":1,"t":1,"s":{"a":0,"k":[-10,0]},"e":{"a":0,"k":[10,0]},
              "g":{"p":2,"k":{"a":0,"k":[0,1,0,0,1,0,0,1]}}}]},
  {"ty":1,"ind":6,"nm":"backdrop","ip":0,"op":60,"st":0,"sr":1,"sc":"#202020","sw":100,"sh":100,
   "ks":{"p":{"a":0,"k":[0,0]},"a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},"r":{"a":0,"k":0},"o":{"a":0,"k":100}}}
 ]}
"""

let anim = loadLottie(Doc)
check anim != nil and anim.w == 100 and anim.fr == 30 and abs(anim.durationMs - 2000) < 0.01,
      "a Lottie file read: 100 x 100, 30 frames a second, two seconds"
check loadLottie("{\"not\": 1}") == nil and loadLottie("nonsense") == nil, "...and what is not one: nil"

proc frame(f: float; size = 100): Bitmap =
  let c = newCanvas2D(size, size)
  drawLottie(c, anim, f, 0, 0, float(size), float(size))
  c.toBitmap

proc rgb(b: Bitmap; x, y: int): uint32 = b.px[y * b.w + x] and 0xFFFFFF'u32

let f0 = frame(0)
check rgb(f0, 20, 20) == 0xFF0000'u32 and rgb(f0, 80, 20) == 0x202020'u32,
      "frame 0: the square where its first keyframe puts it, the solid layer under all"
let f15 = frame(15)
check rgb(f15, 50, 20) == 0xFF0000'u32 and rgb(f15, 20, 20) == 0x202020'u32,
      "frame 15: halfway along, as its curve has it"
let f30 = frame(30)
check rgb(f30, 80, 20) == 0xFF0000'u32, "frame 30: at its last keyframe, and it stays"
check rgb(f0, 20, 50) == 0x00FF00'u32 and rgb(f0, 12, 50) == 0x0000FF'u32,
      "a layer moved by its parent: its ellipse filled, its stroke round it"
check rgb(frame(19), 20, 50) == 0x00FF00'u32 and rgb(frame(25), 20, 50) == 0x202020'u32,
      "a held keyframe: the fill shown until frame 20, then gone"
check rgb(f0, 75, 75) == 0xFFFF00'u32, "a precomposition's layer drawn in it"
let gl = f0.rgb(12, 80)
let gr = f0.rgb(28, 80)
check (gl shr 16) > 150'u32 and (gl and 255) < 100'u32 and (gr and 255) > 150'u32 and (gr shr 16) < 100'u32,
      "a gradient from red to blue across its rectangle"
let big = frame(0, 200)
check rgb(big, 40, 40) == 0xFF0000'u32 and rgb(big, 150, 150) == 0xFFFF00'u32, "drawn at twice its size, crisp"

# ---- masks, track mattes, trim paths (0.98) ---------------------------------------------------------

const Solid = """{"ty":1,"ind":IND,"ip":0,"op":60,"st":0,"sr":1,"sc":"COLOR","sw":100,"sh":100,TT
   "ks":{"p":{"a":0,"k":[0,0]},"a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},"r":{"a":0,"k":0},"o":{"a":0,"k":100}}MASKS}"""
const LeftHalf = """{"c":true,"v":[[0,0],[50,0],[50,100],[0,100]],"i":[[0,0],[0,0],[0,0],[0,0]],"o":[[0,0],[0,0],[0,0],[0,0]]}"""
proc solid(ind: int; color: string; tt = ""; masks = ""): string =
  Solid.replace("IND", $ind).replace("COLOR", color).replace("TT", tt).replace("MASKS", masks)
proc docOf(layers: varargs[string]): Lottie =
  loadLottie("""{"v":"5.7.0","fr":30,"ip":0,"op":60,"w":100,"h":100,"layers":[""" & layers.join(",") & "]}")
proc drawn(a: Lottie): Bitmap =
  let c = newCanvas2D(100, 100)
  drawLottie(c, a, 0, 0, 0, 100, 100)
  c.toBitmap
proc alphaAt(b: Bitmap; x, y: int): uint32 = b.px[y * b.w + x] shr 24

let added = drawn(docOf(solid(1, "#ff0000", masks = ""","masksProperties":[{"mode":"a","inv":false,"pt":{"a":0,"k":""" & LeftHalf & "}}]")))
check rgb(added, 25, 50) == 0xFF0000'u32 and alphaAt(added, 75, 50) == 0,
      "a mask that adds: the layer only inside it"
let taken = drawn(docOf(solid(1, "#ff0000", masks = ""","masksProperties":[{"mode":"s","inv":false,"pt":{"a":0,"k":""" & LeftHalf & "}}]")))
check alphaAt(taken, 25, 50) == 0 and rgb(taken, 75, 50) == 0xFF0000'u32,
      "a mask that takes away: the layer only outside it"
let matte = """{"ty":4,"ind":1,"td":1,"ip":0,"op":60,"st":0,"sr":1,
   "ks":{"p":{"a":0,"k":[0,0]},"a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},"r":{"a":0,"k":0},"o":{"a":0,"k":100}},
   "shapes":[{"ty":"sh","ks":{"a":0,"k":""" & LeftHalf & """}},{"ty":"fl","c":{"a":0,"k":[1,1,1,1]},"o":{"a":0,"k":100}}]}"""
let matted = drawn(docOf(matte, solid(2, "#0000ff", tt = "\"tt\":1,")))
check rgb(matted, 25, 50) == 0x0000FF'u32 and alphaAt(matted, 75, 50) == 0,
      "a track matte: the layer under it only where its matte is, the matte itself not drawn"
let inverted = drawn(docOf(matte, solid(2, "#0000ff", tt = "\"tt\":2,")))
check alphaAt(inverted, 25, 50) == 0 and rgb(inverted, 75, 50) == 0x0000FF'u32,
      "...inverted: only where it is not"
let trimmed = drawn(docOf("""{"ty":4,"ind":1,"ip":0,"op":60,"st":0,"sr":1,
   "ks":{"p":{"a":0,"k":[0,0]},"a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},"r":{"a":0,"k":0},"o":{"a":0,"k":100}},
   "shapes":[{"ty":"sh","ks":{"a":0,"k":{"c":false,"v":[[10,50],[90,50]],"i":[[0,0],[0,0]],"o":[[0,0],[0,0]]}}},
             {"ty":"tm","s":{"a":0,"k":0},"e":{"a":0,"k":50},"o":{"a":0,"k":0},"m":1},
             {"ty":"st","c":{"a":0,"k":[0,1,0,1]},"o":{"a":0,"k":100},"w":{"a":0,"k":6},"lc":1,"lj":1}]}"""))
check rgb(trimmed, 30, 50) == 0x00FF00'u32 and alphaAt(trimmed, 70, 50) == 0,
      "a trim path: the stroke from its start to half its length"

# ---- in the layout ---------------------------------------------------------------------------------

fakeDriver()
startApp("Lottie", W, H)
var where: Rect
var playing = true
view = proc () =
  where = lottie(anim, 100, 100, playing = playing)
run(3)
check where.w == 100 and ui.wakeAt > 0, "played in the layout: frames asked for while it plays"
playing = false
run(3)
check ui.wakeAt == 0, "stopped: none"
playing = true
setSmoothScrolling(false)
run(3)
check ui.wakeAt == 0, "less movement asked: one still frame, no frames asked"
setSmoothScrolling(true)

echo "lottie: ", passed, " checks passed"
