## Draws icon.png (512 x 512): a record on a warm tile.   nim c -r mkicon.nim
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
import std/math
import retroui, retroui/canvas2d
let c = newCanvas2D(512, 512)
var g = c.createLinearGradient(0, 0, 0, 512)
g.addColorStop(0, "#fdfcf9"); g.addColorStop(1, "#e7e4dc")
c.fillStyle = g
c.beginPath(); c.roundRect(0, 0, 512, 512, 112.0); c.fill()
c.shadowColor = "rgba(40,36,28,0.35)"; c.shadowBlur = 24; c.shadowOffsetY = 12
c.fillStyle = "#101013"
c.beginPath(); c.arc(256, 256, 184, 0, 2 * PI); c.fill()
c.shadowColor = "rgba(0,0,0,0)"; c.shadowBlur = 0; c.shadowOffsetY = 0
c.lineWidth = 2
for i in 0 .. 6:
  c.strokeStyle = if i mod 2 == 0: "rgba(255,255,255,0.09)" else: "rgba(255,255,255,0.045)"
  c.beginPath(); c.arc(256, 256, 92 + float(i) * 14, 0, 2 * PI); c.stroke()
c.save()
c.beginPath(); c.arc(256, 256, 180, 0, 2 * PI); c.clip()
for a in [-0.95, PI - 0.95]:
  c.fillStyle = "rgba(255,255,255,0.09)"
  c.beginPath(); c.moveTo(256, 256); c.arc(256, 256, 184, a - 0.21, a + 0.21); c.closePath(); c.fill()
c.restore()
var l = c.createLinearGradient(190, 190, 322, 322)
l.addColorStop(0, "#ffc45a"); l.addColorStop(1, "#e2761b")
c.fillStyle = l
c.beginPath(); c.arc(256, 256, 70, 0, 2 * PI); c.fill()
c.fillStyle = "#ffffff"
c.beginPath(); c.moveTo(238, 222); c.lineTo(292, 256); c.lineTo(238, 290); c.closePath(); c.fill()
discard c.savePng("icon.png")
echo "wrote icon.png"
