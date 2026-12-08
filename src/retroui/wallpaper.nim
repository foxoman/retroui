## The home screen's wallpaper (0.99.10): a picture of it as the home screen shows it, the
## screen's shape -- for frosted glass in a floating window where the system blurs nothing
## (`setFloatingBlur` false): the wallpaper blurred, drawn under the pane where the window is.
##
## .. code-block:: nim
##   import retroui, retroui/[floating, wallpaper]
##   var frost: Bitmap
##   app "Player", 360, 120:
##     if frost == nil and floatingWindow(): frost = wallpaperPicture(blur = 30)
##     let p = floatingPlace()                       # (the window on the screen, the screen's size)
##     let r = rect(0, 0, ui.w, ui.h)
##     if frost != nil and p.screenW > 0:
##       # (the screen's picture as big as the screen, from the window's top left: what is under it)
##       let (c, sq) = glassCorner(r)
##       beginMask(r, c, sq)
##       drawBitmap(rect(-p.x div pxScale, -p.y div pxScale, p.screenW div pxScale,
##                       p.screenH div pxScale), frost)
##       endMask()
##     glassMaterial(r, show = gsTint)
##
## Android: the system's wallpaper, drawn covering the screen as the home screen does; Android 12
## and before ask the storage permission for it the first time (nil until the user allows it:
## ask again later -- when the app comes back); Android 13 and on give it to few apps: nil.
## Elsewhere nil. `retroapk` puts the kit's reader and its permission (to Android 12) in the APK
## of an app that imports this module.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import gfx, glue
when defined(android): import std/[os, strutils]

retroGlue(android = "android/wallpaper")

proc wallpaperFrom*(data: string): Bitmap =
  ## (the reader's file: its width and height, two big-endian 32-bit ints, then RGBA rows -- a
  ## picture of them; nil when it is not one)
  if data.len < 8: return nil
  proc be32(i: int): int =
    (int(data[i].uint8) shl 24) or (int(data[i + 1].uint8) shl 16) or (int(data[i + 2].uint8) shl 8) or
      int(data[i + 3].uint8)
  let w = be32(0)
  let h = be32(4)
  if w <= 0 or h <= 0 or w > 16384 or h > 16384 or data.len < 8 + w * h * 4: return nil
  result = newBitmap(w, h)
  for i in 0 ..< w * h:
    let o = 8 + i * 4
    result.px[i] = (uint32(data[o + 3].uint8) shl 24) or (uint32(data[o].uint8) shl 16) or
                   (uint32(data[o + 1].uint8) shl 8) or uint32(data[o + 2].uint8)
  changed(result)

proc wallpaperPicture*(blur = 0; most = 1024): Bitmap =
  ## The home screen's wallpaper as the home screen shows it -- covering the screen, the
  ## screen's shape, its longer side `most` pixels at most (0: the screen's) --, blurred about
  ## `blur` of its pixels (`blurredPicture`: then smaller still, drawn stretched). nil
  ## where the system gives none: elsewhere than Android, Android 13 and on to most apps, and
  ## Android 12 and before until the user allows it (the kit asks the first time). It reads and
  ## draws the whole wallpaper: once, not every frame.
  when defined(android):
    let path = glueCall("org.retro.RetroWallpaper", "read", $most)
    if not path.startsWith("/"): return nil
    let data = try: readFile(path) except IOError, OSError: ""
    try: removeFile(path) except OSError: discard
    result = blurredPicture(wallpaperFrom(data), blur)
  else:
    discard (blur, most)
