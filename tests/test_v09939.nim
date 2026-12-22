## 0.99.39: Jamra 0.8.7's findings -- a label in a size that keeps its lines, a tool button
## switched on in the newer looks without 3.1's dithering --, Mermaid's state, class and entity
## diagrams, a Smart Object's picture shared, not copied, and what 0.99.38's CI found.
## (htmlBlock's space before a styled word at a font's size: test_htmlview; fifty sized labels
## making nothing a frame: test_noalloc)
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import retroui
import retroui/[mermaid, photo, photowarp]
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("v0.99.39", W, H)

# ---- a tool button switched on, out of a tool bar (Jamra 0.8.7's 2) -------------------------------

proc changes(r: Rect): int =
  ## (along a row near the top of a face, over its glyph: how often a pixel differs from the one
  ## before and is the one two before again -- 3.1's dithering every other pixel, a plain face a
  ## few times at its rounded ends; 0.99.44: Liquid Glass's round face, its rim's light and its
  ## smooth edge, not counted as a checker)
  let y = r.y + 4
  for x in r.x + 3 ..< r.x + r.w - 3:
    if px(x, y) != px(x - 1, y) and px(x, y) == px(x - 2, y): inc result

block:
  var r: Rect
  view = proc () =
    row:
      toolButton("F", "Find", down = true, size = 1.2)
      r = ui.lastRect
  for (look, theme, dithered) in [(lookClassic, Classic, true), (lookHarmony, HarmonyLight, false),
                                  (lookHarmony, HarmonyDark, false), (lookGlass, GlassLight, false)]:
    uiLook = look
    ui.theme = theme
    run(3)
    let n = changes(r)
    if dithered:
      check n > r.w div 2, $look & ": a tool button switched on, dithered as 3.1's (" & $n & " changes)"
    else:
      check n < r.w div 4, $look & (if theme == HarmonyDark: " dark" else: "") & ": a tool button switched " &
            "on in the look's pressed face, no dithering (" & $n & " changes along it)"
  uiLook = lookClassic
  ui.theme = Classic

# ---- a label in a size: the plain label's, its lines kept (Jamra 0.8.7's 1) ----------------------

block:
  # (the plain label in its own size: wrapped in the room it has, each line kept)
  var big, plain: Rect
  view = proc () =
    label("The reading list, kept for the night: the long line wraps in the room it has, in a size of its own", size = 1.4)
    big = ui.lastRect
    label("The reading list, kept for the night: the long line wraps in the room it has, in a size of its own")
    plain = ui.lastRect
  run(3)
  check plain.h < 20 and big.h > 2 * plain.h and big.x + big.w <= W, "a label in a size wrapped in its room " &
        "where the plain one is a line (" & $big.h & " / " & $plain.h & " high)"
  # (its '&' as it is, as before: a title "Q&A" is not a mnemonic)
  var qa: Rect
  view = proc () =
    label("Q&A night", size = 1.4)
    qa = ui.lastRect
  run(2)
  check qa.w == textWidth("Q&A night", style(size = 1.4)), "a label in a size keeps its '&' (" & $qa.w & " wide; " &
        $textWidth("Q&A night", style(size = 1.4)) & " with it)"

# ---- Mermaid's state, class and entity diagrams ------------------------------------------------------

block:
  check mermaidKind("stateDiagram-v2\n  [*] --> A") == mkState and mermaidKind("stateDiagram\n  A --> B") == mkState and
        mermaidKind("classDiagram\n  A <|-- B") == mkClass and mermaidKind("erDiagram\n  A ||--o{ B : has") == mkEr,
        "mermaidKind: a state diagram, a class diagram, an entity diagram"
  let st = layoutMermaid("stateDiagram-v2\n  [*] --> Still\n  Still --> Moving : push\n  Moving --> Still : stop\n" &
                         "  Moving --> [*]")
  let lr = layoutMermaid("stateDiagram-v2\n  direction LR\n  [*] --> A\n  state A {\n    [*] --> b\n    b --> [*]\n  }\n" &
                         "  A --> C\n  state C <<choice>>\n  C --> [*]")
  check st.kind == mkState and st.h > st.w and lr.kind == mkState and lr.w > lr.h,
        "a state diagram laid out top to bottom (" & $st.w & "x" & $st.h & "), one `direction LR` across (" &
        $lr.w & "x" & $lr.h & "), a state with states in it, a choice"
  let cl = layoutMermaid("classDiagram\n  Animal <|-- Duck\n  Animal \"1\" *-- \"many\" Leg : has\n" &
                         "  class Animal {\n    <<abstract>>\n    +int age\n    +mate()\n  }\n  Duck : +swim()")
  let er = layoutMermaid("erDiagram\n  CUSTOMER ||--o{ ORDER : places\n  CUSTOMER {\n    string name PK\n  }")
  check cl.kind == mkClass and cl.w > 150 and er.kind == mkEr and er.h > 100,
        "a class diagram (" & $cl.w & "x" & $cl.h & ") and an entity diagram (" & $er.w & "x" & $er.h & ") laid out"
  # (in Markdown: drawn as its picture -- taller than its five lines as code)
  let body = "classDiagram\n  Animal <|-- Duck\n  class Animal {\n    +int age\n  }\n"
  var md = "```mermaid\n" & body & "```\n"
  var r: Rect
  view = proc () =
    discard markdown(md)
    r = ui.lastRect
  run(2)
  let drawn = r.h
  md = "```text\n" & body & "```\n"
  run(2)
  check drawn > r.h + 30, "a ```mermaid class diagram drawn as its picture (" & $drawn & " high; as code " &
        $r.h & ")"
  view = proc () = discard
  run(2)

# ---- a Smart Object's picture shared by the ones made from it -----------------------------------------

block:
  # (moved, filtered, warped, copied for the Content Collector: the same pixels, not a copy -- a
  # Free Transform made a whole copy of the picture every frame, each undo step kept one)
  let pic = newSeq[uint32](400 * 300)
  let s0 = SmartData(src: smartPx(pic), w: 400, h: 300, quad: quadOf(rect(0, 0, 400, 300)), name: "photo")
  let moved = s0.withQuad(quadOf(rect(10, 20, 400, 300)))
  let filtered = moved.withFilters(@[SmartFilter(name: "Gaussian Blur", args: @[2.0])])
  let L = Layer(name: "photo", smart: s0)
  let copy = layerFor(L, 640, 480, 400, 300, -10, -20)
  check unsafeAddr(moved.src.px[0]) == unsafeAddr(s0.src.px[0]) and
        unsafeAddr(filtered.src.px[0]) == unsafeAddr(s0.src.px[0]) and
        unsafeAddr(copy.smart.src.px[0]) == unsafeAddr(s0.src.px[0]) and
        moved.src.len == 400 * 300 and moved.src == s0.src,
        "a Smart Object moved, filtered and copied: its picture's pixels shared, not copied"
  let other = s0.withSource(newSeq[uint32](20 * 10), 20, 10)
  check other.src.len == 200 and s0.src.len == 400 * 300, "its contents replaced: a picture of its own, the first kept"

echo "v0.99.39: ", passed, " checks passed"
