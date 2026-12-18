#> frames(30)
#> clickMark(0)
#> frames(40)
#> shot("22-shader-motion--step2")
import std/math
import retroui, retroui/motion

# a route of points, and two shapes of a button: a triangle (play) and a square (pause)
var route: seq[(float, float)]
for i in 0 .. 40:
  let t = float(i) / 40 * 2 * PI
  route.add (180 + 130 * sin(t), 90 + 50 * sin(2 * t))   # a figure of eight
let play = @[(0.0, 0.0), (26.0, 15.0), (0.0, 30.0)]
let pause = @[(0.0, 0.0), (26.0, 0.0), (26.0, 30.0), (0.0, 30.0)]
var playing = false

app "Moves", 360, 300:
  let area = canvas(0, 180)
  fill(area, color(250, 248, 240))
  var line = route
  for p in line.mitems: p = (p[0] + float(area.x), p[1] + float(area.y))
  for i in 1 ..< line.len:
    thickLine(line[i - 1][0], line[i - 1][1], line[i][0], line[i][1], 2, color(200, 200, 210))
  let at = alongPath(line, ms = 4000, closed = true)     # where it is now, and its way
  disc(at.x, at.y, 9, color(230, 90, 40))
  let btn = canvas(60, 50)
  if control(idOf("toggle"), btn, arButton, if playing: "Pause" else: "Play").clicked:
    playing = not playing
  #> mark("button")
  disc(float(btn.x + 30), float(btn.y + 25), 25, color(225, 228, 236))
  var shape = morphed(play, pause, playing, closed = true)  # one shape becoming the other
  for p in shape.mitems: p = (p[0] + float(btn.x + 17), p[1] + float(btn.y + 10))
  polygon(shape, color(40, 40, 60))
