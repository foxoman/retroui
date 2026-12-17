## retroui/lottie (0.97): a Lottie file read and its frames drawn -- a square moving along its
## keyframes (linear, eased, held), a group's transform and opacity, an ellipse's stroke, a
## layer moved by its parent, a precomposition's own layers, a solid layer, a gradient --, and
## played in the layout: frames asked only while it plays, one still frame with less movement;
## masks that add and take away, track mattes and inverted ones, a trim path (0.98); repeaters,
## text and image layers, the Fill, Tint, Drop Shadow and Gaussian Blur effects, the expressions
## files carry most, masks' opacity and feather, luma mattes (0.99.34).

import std/[math, strutils, base64]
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

# ---- 0.99.34: repeaters, text and image layers, effects, expressions, soft masks, luma mattes ---------

const KS = """"ks":{"p":{"a":0,"k":[0,0]},"a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},"r":{"a":0,"k":0},"o":{"a":0,"k":100}}"""

proc docOf(layers: string; assets = ""): Lottie =
  loadLottie("""{"v":"5.7.0","fr":30,"ip":0,"op":60,"w":100,"h":100,"assets":[""" & assets & """],"layers":[""" &
             layers & "]}")

proc shot(a: Lottie; f = 0.0): Bitmap =
  let c = newCanvas2D(100, 100)
  drawLottie(c, a, f, 0, 0, 100, 100)
  c.toBitmap

proc pix(b: Bitmap; x, y: int): (int, int, int, int) =
  let q = b.px[y * b.w + x]
  (int((q shr 16) and 255), int((q shr 8) and 255), int(q and 255), int(q shr 24))

block repeater:
  let a = docOf("""{"ty":4,"ind":1,"ip":0,"op":60,"st":0,"sr":1,""" & KS & """,
    "shapes":[{"ty":"rc","p":{"a":0,"k":[10,50]},"s":{"a":0,"k":[10,10]},"r":{"a":0,"k":0}},
              {"ty":"fl","c":{"a":0,"k":[1,0,0,1]},"o":{"a":0,"k":100}},
              {"ty":"rp","c":{"a":0,"k":3},"o":{"a":0,"k":0},"m":1,
               "tr":{"p":{"a":0,"k":[30,0]},"a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},"r":{"a":0,"k":0},
                     "so":{"a":0,"k":100},"eo":{"a":0,"k":40}}}]}""")
  let b = shot(a)
  check b.pix(10, 50)[0] > 200 and b.pix(40, 50)[0] > 100 and b.pix(70, 50)[0] > 50 and b.pix(100 - 1, 50)[3] == 0,
        "a repeater: three copies 30 apart (" & $b.pix(40, 50) & ", " & $b.pix(70, 50) & ")"
  check b.pix(70, 50)[3] < b.pix(10, 50)[3], "...the last at its end opacity (" & $b.pix(70, 50)[3] & ")"

block text:
  let a = docOf("""{"ty":5,"ind":1,"ip":0,"op":60,"st":0,"sr":1,""" & KS.replace("[0,0]},\"a\"", "[10,60]},\"a\"") & """,
    "t":{"d":{"k":[{"t":0,"s":{"t":"Hi","s":40,"f":"sans-serif","fc":[0,0,1],"j":0,"lh":48}}]}}}""")
  let b = shot(a)
  var blue = 0
  for y in 20 ..< 64:
    for x in 10 ..< 70:
      let c = b.pix(x, y)
      if c[2] > 150 and c[0] < 80 and c[3] > 200: inc blue
  check blue > 40, "a text layer: its words drawn in its color (" & $blue & " blue pixels)"

block image:
  let pic = newBitmap(4, 4, 0xFF00C000'u32)
  let uri = "data:image/png;base64," & encode(encodePng(pic))
  let a = docOf("""{"ty":2,"ind":1,"refId":"img","ip":0,"op":60,"st":0,"sr":1,""" & KS & "}",
                """{"id":"img","w":50,"h":50,"u":"","p":"""" & uri & """","e":1}""")
  let b = shot(a)
  check b.pix(25, 25)[1] > 150 and b.pix(25, 25)[0] < 50 and b.pix(75, 75)[3] == 0,
        "an image layer: its picture at its size (" & $b.pix(25, 25) & ")"

const Box = """"shapes":[{"ty":"rc","p":{"a":0,"k":[50,50]},"s":{"a":0,"k":[40,40]},"r":{"a":0,"k":0}},
                         {"ty":"fl","c":{"a":0,"k":[1,0,0,1]},"o":{"a":0,"k":100}}]"""

block effects:
  let fill = docOf("""{"ty":4,"ind":1,"ip":0,"op":60,"st":0,"sr":1,""" & KS & "," & Box & """,
    "ef":[{"ty":21,"mn":"ADBE Fill","en":1,"ef":[{"v":{"k":0}},{"v":{"k":0}},{"v":{"k":[0,1,0,1]}},{"v":{"k":0}},
          {"v":{"k":0}},{"v":{"k":0}},{"v":{"k":1}}]}]}""")
  let b = shot(fill)
  check b.pix(50, 50)[1] > 200 and b.pix(50, 50)[0] < 40, "the Fill effect: the box green (" & $b.pix(50, 50) & ")"
  let blur = docOf("""{"ty":4,"ind":1,"ip":0,"op":60,"st":0,"sr":1,""" & KS & "," & Box & """,
    "ef":[{"ty":29,"mn":"ADBE Gaussian Blur 2","en":1,"ef":[{"v":{"k":20}},{"v":{"k":1}},{"v":{"k":0}}]}]}""")
  let bb = shot(blur)
  let edge = bb.pix(31, 50)[3]
  check edge > 20 and edge < 230 and bb.pix(50, 50)[3] > 200,
        "Gaussian Blur: the box's edge soft (" & $edge & "), its middle whole"
  let shadow = docOf("""{"ty":4,"ind":1,"ip":0,"op":60,"st":0,"sr":1,""" & KS & "," & Box & """,
    "ef":[{"ty":25,"mn":"ADBE Drop Shadow","en":1,"ef":[{"v":{"k":[0,0,0,1]}},{"v":{"k":255}},{"v":{"k":180}},
          {"v":{"k":10}},{"v":{"k":0}}]}]}""")
  let sb = shot(shadow)
  check sb.pix(50, 75)[3] > 200 and sb.pix(50, 75)[0] < 40 and sb.pix(50, 50)[0] > 200,
        "Drop Shadow: a dark copy 10 down, the box over it (" & $sb.pix(50, 75) & ")"
  let tint = docOf("""{"ty":4,"ind":1,"ip":0,"op":60,"st":0,"sr":1,""" & KS & "," & Box & """,
    "ef":[{"ty":20,"mn":"ADBE Tint","en":1,"ef":[{"v":{"k":[0,0,0,1]}},{"v":{"k":[1,1,1,1]}},{"v":{"k":100}}]}]}""")
  let tb = shot(tint)
  let tc = tb.pix(50, 50)
  check abs(tc[0] - tc[1]) < 8 and abs(tc[1] - tc[2]) < 8, "Tint: the box gray, by how light it was (" & $tc & ")"

block expressions:
  let a = docOf("""{"ty":4,"ind":1,"ip":0,"op":60,"st":0,"sr":1,
    "ks":{"p":{"a":1,"k":[{"t":0,"s":[10,50],"o":{"x":0,"y":0},"i":{"x":1,"y":1}},{"t":10,"s":[90,50]}],"x":"loopOut('cycle')"},
          "a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},"r":{"a":0,"k":0},"o":{"a":0,"k":100}},
    "shapes":[{"ty":"rc","p":{"a":0,"k":[0,0]},"s":{"a":0,"k":[6,6]},"r":{"a":0,"k":0}},
              {"ty":"fl","c":{"a":0,"k":[1,0,0,1]},"o":{"a":0,"k":100}}]}""")
  let b = shot(a, 15)
  check b.pix(50, 50)[0] > 200 and b.pix(90, 50)[3] == 0,
        "loopOut('cycle'): at frame 15 the box is back half way (50), not stopped at 90"
  let p = docOf("""{"ty":4,"ind":1,"ip":0,"op":60,"st":0,"sr":1,
    "ks":{"p":{"a":1,"k":[{"t":0,"s":[10,50],"o":{"x":0,"y":0},"i":{"x":1,"y":1}},{"t":10,"s":[90,50]}],"x":"loopOut('pingpong')"},
          "a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},"r":{"a":0,"k":0},"o":{"a":0,"k":100}},
    "shapes":[{"ty":"rc","p":{"a":0,"k":[0,0]},"s":{"a":0,"k":[6,6]},"r":{"a":0,"k":0}},
              {"ty":"fl","c":{"a":0,"k":[1,0,0,1]},"o":{"a":0,"k":100}}]}""")
  let pb = shot(p, 12)
  check pb.pix(74, 50)[0] > 200, "loopOut('pingpong'): at frame 12 on its way back (74)"
  let spin = docOf("""{"ty":4,"ind":1,"ip":0,"op":60,"st":0,"sr":1,
    "ks":{"p":{"a":0,"k":[50,50]},"a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},
          "r":{"a":0,"k":0,"x":"time * 90"},"o":{"a":0,"k":100}},
    "shapes":[{"ty":"rc","p":{"a":0,"k":[20,0]},"s":{"a":0,"k":[8,8]},"r":{"a":0,"k":0}},
              {"ty":"fl","c":{"a":0,"k":[1,0,0,1]},"o":{"a":0,"k":100}}]}""")
  let s0 = shot(spin, 0)
  let s1 = shot(spin, 30)
  check s0.pix(70, 50)[0] > 200 and s1.pix(50, 70)[0] > 200 and s1.pix(70, 50)[3] == 0,
        "time * 90: a second later turned a quarter, to below the middle"
  let wig = docOf("""{"ty":4,"ind":1,"ip":0,"op":60,"st":0,"sr":1,
    "ks":{"p":{"a":0,"k":[50,50],"x":"wiggle(2, 20)"},"a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},
          "r":{"a":0,"k":0},"o":{"a":0,"k":100}},
    "shapes":[{"ty":"rc","p":{"a":0,"k":[0,0]},"s":{"a":0,"k":[4,4]},"r":{"a":0,"k":0}},
              {"ty":"fl","c":{"a":0,"k":[1,0,0,1]},"o":{"a":0,"k":100}}]}""")
  var moved = 0
  let w0 = shot(wig, 0)
  for f in [7.0, 13.0, 21.0]:
    if shot(wig, f).px != w0.px: inc moved
  check moved == 3 and shot(wig, 7).px == shot(wig, 7).px, "wiggle(2, 20): it wanders, the same each time"

block softMasks:
  let half = docOf("""{"ty":4,"ind":1,"ip":0,"op":60,"st":0,"sr":1,""" & KS & "," & Box & """,
    "masksProperties":[{"mode":"a","inv":false,"o":{"a":0,"k":50},"f":{"a":0,"k":[0,0]},
      "pt":{"a":0,"k":{"c":true,"v":[[0,0],[100,0],[100,100],[0,100]],"i":[[0,0],[0,0],[0,0],[0,0]],"o":[[0,0],[0,0],[0,0],[0,0]]}}}]}""")
  let hb = shot(half)
  check hb.pix(50, 50)[3] in 110 .. 145, "a mask at 50 %: the box half seen (" & $hb.pix(50, 50)[3] & ")"
  let soft = docOf("""{"ty":4,"ind":1,"ip":0,"op":60,"st":0,"sr":1,""" & KS & "," & Box & """,
    "masksProperties":[{"mode":"a","inv":false,"o":{"a":0,"k":100},"f":{"a":0,"k":[16,16]},
      "pt":{"a":0,"k":{"c":true,"v":[[30,30],[70,30],[70,70],[30,70]],"i":[[0,0],[0,0],[0,0],[0,0]],"o":[[0,0],[0,0],[0,0],[0,0]]}}}]}""")
  let sb = shot(soft)
  check sb.pix(50, 50)[3] > 200 and sb.pix(31, 50)[3] < 200 and sb.pix(31, 50)[3] > 10,
        "a feathered mask: whole in the middle, fading at its edge (" & $sb.pix(31, 50)[3] & ")"

block lumaMatte:
  # (a matte light on the left, dark on the right: the box kept where it is light)
  let a = docOf("""{"ty":4,"ind":1,"td":1,"ip":0,"op":60,"st":0,"sr":1,""" & KS & """,
      "shapes":[{"ty":"rc","p":{"a":0,"k":[25,50]},"s":{"a":0,"k":[50,100]},"r":{"a":0,"k":0}},
                {"ty":"fl","c":{"a":0,"k":[1,1,1,1]},"o":{"a":0,"k":100}},
                {"ty":"rc","p":{"a":0,"k":[75,50]},"s":{"a":0,"k":[50,100]},"r":{"a":0,"k":0}},
                {"ty":"fl","c":{"a":0,"k":[0,0,0,1]},"o":{"a":0,"k":100}}]},
    {"ty":4,"ind":2,"tt":3,"ip":0,"op":60,"st":0,"sr":1,""" & KS & """,
      "shapes":[{"ty":"rc","p":{"a":0,"k":[50,50]},"s":{"a":0,"k":[100,100]},"r":{"a":0,"k":0}},
                {"ty":"fl","c":{"a":0,"k":[1,0,0,1]},"o":{"a":0,"k":100}}]}""")
  let b = shot(a)
  check b.pix(20, 50)[3] > 200 and b.pix(80, 50)[3] < 20,
        "a luma matte: kept where the matte is light, not where it is dark (" & $b.pix(20, 50)[3] & ", " &
        $b.pix(80, 50)[3] & ")"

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
