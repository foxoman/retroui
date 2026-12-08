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
## Windows, macOS, GNOME and KDE (0.99.11): the desktop's picture file, read here; iOS and the
## web: nil. `retroapk` puts the kit's reader and its permission (to Android 12) in the APK
## of an app that imports this module.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import gfx, glue
import std/[strutils, uri]
when not (defined(ios) or defined(js) or defined(wasm)): import std/os
when not defined(android) and not defined(ios) and not defined(js) and not defined(wasm):
  import imaging, floating
when defined(windows):
  import std/widestrs
  import uirelays/drivers/winimport
  proc SystemParametersInfoW(what, n: uint32; p: pointer; ini: uint32): int32
    {.stdcall, winapi: "user32", importc.}
elif defined(macosx):
  import native
elif not (defined(android) or defined(ios) or defined(js) or defined(wasm)):
  import std/osproc

retroGlue(android = "android/wallpaper")

proc fileOfUri(s: string): string =
  ## (a desktop's setting -- 'file:///home/me/a%20b.jpg', quoted or not -- as a file's path)
  result = s.strip(chars = Whitespace + {'\'', '"'})
  if result.startsWith("file://"): result = decodeUrl(result[7 .. ^1], decodePlus = false)

proc plasmaWallpaper(conf: string): string =
  ## (KDE Plasma's desktop file, plasma-org.kde.plasma.desktop-appletsrc: the first desktop's
  ## picture -- a file, or a wallpaper's folder)
  var section = ""
  for line in conf.splitLines:
    if line.startsWith("["): section = line
    elif line.startsWith("Image=") and section.endsWith("[Wallpaper][org.kde.image][General]"):
      return fileOfUri(line[6 .. ^1])

proc wallpaperFile(): string =
  ## (a desktop: the wallpaper's file; "" where it is not told)
  when defined(windows):
    var buf: array[1040, uint16]
    if SystemParametersInfoW(0x73, 520, addr buf, 0) != 0:     # (SPI_GETDESKWALLPAPER)
      result = $cast[WideCString](addr buf)
  elif defined(macosx):
    let ws = objcSend(ObjcId, objcClass("NSWorkspace"), "sharedWorkspace")
    let scr = objcSend(ObjcId, objcClass("NSScreen"), "mainScreen")
    if ws != nil and scr != nil:
      let url = objcSend(ObjcId, ws, "desktopImageURLForScreen:", scr)
      if url != nil: result = toNim(objcSend(ObjcId, url, "path"))
  elif not (defined(android) or defined(ios) or defined(js) or defined(wasm)):
    proc ask(cmd: string): string =
      try: execCmdEx(cmd).output except OSError, IOError: ""
    if "kde" in getEnv("XDG_CURRENT_DESKTOP").toLowerAscii:
      let found = plasmaWallpaper(try: readFile(getConfigDir() / "plasma-org.kde.plasma.desktop-appletsrc")
                                  except IOError, OSError: "")
      if dirExists(found):
        # (a wallpaper's folder: its largest picture)
        var most = -1'i64
        var best = ""
        for kind, f in walkDir(found / "contents" / "images"):
          if kind != pcFile: continue
          let n = try: getFileSize(f) except OSError: 0'i64
          if n > most: (most, best) = (n, f)
        result = best
      else: result = found
    elif findExe("gsettings").len > 0:
      let dark = "dark" in ask("gsettings get org.gnome.desktop.interface color-scheme")
      let darkFile = if dark: fileOfUri(ask("gsettings get org.gnome.desktop.background picture-uri-dark"))
                     else: ""
      result = if darkFile.len > 0: darkFile
               else: fileOfUri(ask("gsettings get org.gnome.desktop.background picture-uri"))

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

type WallpaperState* = enum
  ## (0.99.15) Why `wallpaperPicture` gives a picture or nil (`wallpaperState`).
  wsReady     ## it gives the wallpaper now -- or, the first time on Android 12 and before, asks
  wsAsking    ## the user is asked to allow it (the system's dialog is over the app)
  wsRefused   ## the user said no
  wsNone      ## this system gives none: Android 13 and on to most apps, iOS, the web, a desktop
              ## without a picture file

when defined(android):
  from uirelays/input import getTicks
  var stateKnown: tuple[at: int; s: WallpaperState] = (-1_000_000, wsReady)

proc wallpaperState*(): WallpaperState =
  ## (0.99.15) What `wallpaperPicture` gives here now: `wsReady`, `wsAsking`, `wsRefused`,
  ## `wsNone` -- nil was all of them alike, and an app asked again every few seconds. The answer
  ## to the system's dialog brings the app a frame by itself (it comes back to the front):
  ## nothing to poll. Asked of the system once a second at most (four times while it asks).
  when defined(android):
    let now = getTicks()
    let every = if stateKnown.s == wsAsking: 250 else: 1000
    if now - stateKnown.at < every: return stateKnown.s
    let s = glueCall("org.retro.RetroWallpaper", "state")
    stateKnown = (now, case s
                       of "asking": wsAsking
                       of "refused": wsRefused
                       of "none": wsNone
                       else: wsReady)
    stateKnown.s
  elif defined(ios) or defined(js) or defined(wasm): wsNone
  else:
    let path = wallpaperFile()
    if path.len > 0 and fileExists(path): wsReady else: wsNone

proc wallpaperPicture*(blur = 0; most = 1024): Bitmap =
  ## The home screen's wallpaper as the home screen shows it -- covering the screen, the
  ## screen's shape, its longer side `most` pixels at most (0: the screen's) --, blurred about
  ## `blur` of its pixels (`blurredPicture`: then smaller still, drawn stretched). nil
  ## where the system gives none: Android 13 and on to most apps, Android 12 and before until
  ## the user allows it (the kit asks the first time), iOS and the web. Windows, macOS, GNOME and
  ## KDE (0.99.11): the desktop's picture, the shape of the window's screen (`floatingPlace`);
  ## nil when it is of a kind not read here (macOS's moving HEIC ones). It reads and draws the
  ## whole wallpaper: once, not every frame.
  when defined(android):
    let path = glueCall("org.retro.RetroWallpaper", "read", $most)
    stateKnown.at = -1_000_000                  # (0.99.15: asked again with the next `wallpaperState`)
    if not path.startsWith("/"): return nil
    let data = try: readFile(path) except IOError, OSError: ""
    try: removeFile(path) except OSError: discard
    result = blurredPicture(wallpaperFrom(data), blur)
  elif defined(ios) or defined(js) or defined(wasm):
    discard (blur, most)
  else:
    let path = wallpaperFile()
    if path.len > 0 and fileExists(path):
      let p = floatingPlace()
      var (w, h) = if p.screenW > 0 and p.screenH > 0: (p.screenW, p.screenH) else: pictureSize(path)
      if w > 0 and h > 0:
        if most > 0 and max(w, h) > most:
          let k = most / max(w, h)
          (w, h) = (max(1, int(w.float * k)), max(1, int(h.float * k)))
        result = blurredPicture(coverPicture(path, w, h), blur)
