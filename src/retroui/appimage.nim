## (0.99.62, before it tools/appimage.nim alone) A Linux program as an AppImage -- one file that runs on most Linux systems,
## with its name, version, icon and menu entry: `retrokit linux PROGRAM --appimage`, from any folder, with no clone of the kit.
##
## It is an AppDir (usr/bin/<program>, AppRun, <program>.desktop, the icon at 256 pixels as <program>.png, .DirIcon and
## usr/share/icons/hicolor/256x256/apps/<program>.png) packed with appimagetool.
##
## appimagetool (the one on the PATH, else the AppImage project's own) and the AppImage runtime are downloaded once, with curl
## or wget, into ~/.cache/retro-appimage ($XDG_CACHE_HOME, or $RETRO_APPIMAGE_DIR), so nothing is fetched while packing;
## appimagetool, itself an AppImage, is unpacked there, so no FUSE is needed to run it. Without them -- no network -- the AppDir
## is packed as <out>.AppDir.tar.gz instead.
##
## Libraries are not bundled: the program loads X11 (and EGL) at run time and every desktop has them; fonts and pictures are
## compiled into it. What it does need is a glibc as new as the one it was linked with and the processor it was compiled for
## (`retroui/elfneeds`): `retrokit linux APP.nim` builds for older ones.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, osproc, strutils]
import imaging, linuxpkg, elfneeds, opentypes
from gfx import Bitmap, newBitmap, changed

const
  ToolUrl = "https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-$1.AppImage"
  RuntimeUrl = "https://github.com/AppImage/type2-runtime/releases/download/continuous/runtime-$1"
  IconSize = 256

proc cacheDir(): string =
  getEnv("RETRO_APPIMAGE_DIR", getCacheDir("retro-appimage"))

proc hostArch(): string =
  case hostCPU
  of "amd64": "x86_64"
  of "arm64": "aarch64"
  of "i386": "i686"
  of "arm": "armhf"
  else: hostCPU

proc download(url, file: string): bool =
  ## (`file` from `url` once: kept in the cache when it is a program)
  if fileExists(file): return true
  createDir(file.parentDir)
  let part = file & ".part"
  var cmd = ""
  if findExe("curl").len > 0:
    cmd = quoteShellCommand(["curl", "-fL", "--retry", "3", "-o", part, url])
  elif findExe("wget").len > 0:
    cmd = quoteShellCommand(["wget", "-O", part, url])
  else:
    echo "appimage: no curl or wget to download ", url
    return false
  echo "downloading ", url
  if execCmd(cmd) != 0 or not elfNeeds(readFile(part)).ok:
    removeFile(part)
    echo "appimage: cannot download ", url
    return false
  moveFile(part, file)
  setFilePermissions(file, getFilePermissions(file) + {fpUserExec, fpGroupExec, fpOthersExec})
  true

proc unpackedTool(cache: string): string =
  ## (appimagetool from the cache, unpacked there once -- an AppImage run
  ## that way needs no FUSE and leaves nothing behind in /tmp: its AppRun)
  let dir = cache / ("appimagetool-" & hostArch())
  if fileExists(dir / "AppRun"): return dir / "AppRun"
  let image = dir & ".AppImage"
  if not download(ToolUrl % hostArch(), image): return ""
  removeDir(cache / "squashfs-root")
  if execCmd("cd " & quoteShell(cache) & " && " & quoteShell(image) &
             " --appimage-extract > /dev/null") != 0 or
     not fileExists(cache / "squashfs-root" / "AppRun"):
    echo "appimage: cannot unpack ", image
    return ""
  moveDir(cache / "squashfs-root", dir)
  removeFile(image)
  dir / "AppRun"

proc channel(v, a: float): uint32 = uint32(clamp(v / a + 0.5, 0.0, 255.0))

proc enlarged(b: Bitmap; size: int): Bitmap =
  ## (`b` made `size` pixels on its longer side, each new pixel blended from
  ## the four around it -- weighed by their alpha, so the transparent edge
  ## does not darken the picture)
  let k = size / max(b.w, b.h)
  let w = max(1, int(b.w.float * k + 0.5))
  let h = max(1, int(b.h.float * k + 0.5))
  result = newBitmap(w, h)
  for y in 0 ..< h:
    let fy = clamp((y.float + 0.5) / k - 0.5, 0.0, float(b.h - 1))
    let y0 = int(fy)
    let y1 = min(y0 + 1, b.h - 1)
    let ty = fy - y0.float
    for x in 0 ..< w:
      let fx = clamp((x.float + 0.5) / k - 0.5, 0.0, float(b.w - 1))
      let x0 = int(fx)
      let x1 = min(x0 + 1, b.w - 1)
      let tx = fx - x0.float
      var a, r, g, bl = 0.0
      for (sx, sy, wt) in [(x0, y0, (1 - tx) * (1 - ty)), (x1, y0, tx * (1 - ty)),
                           (x0, y1, (1 - tx) * ty), (x1, y1, tx * ty)]:
        let p = b.px[sy * b.w + sx]
        let pa = float(p shr 24) * wt
        a += pa
        r += float((p shr 16) and 255) * pa
        g += float((p shr 8) and 255) * pa
        bl += float(p and 255) * pa
      if a > 0:
        result.px[y * w + x] = (uint32(min(a + 0.5, 255.0)) shl 24) or (channel(r, a) shl 16) or
                               (channel(g, a) shl 8) or channel(bl, a)
  result.changed()

proc iconPng(file: string): string =
  ## The icon at 256 x 256: made smaller or larger, centered on a
  ## transparent square.
  let src = decodePng(readFile(file))
  if src == nil or src.w <= 0: raise newException(ValueError, "no picture: " & file)
  let b = if src.w > IconSize or src.h > IconSize: thumbnail(src, IconSize, IconSize)
          elif max(src.w, src.h) < IconSize: enlarged(src, IconSize)
          else: src
  let sq = newBitmap(IconSize, IconSize)
  let ox = (IconSize - b.w) div 2
  let oy = (IconSize - b.h) div 2
  for y in 0 ..< b.h:
    for x in 0 ..< b.w: sq.px[(y + oy) * IconSize + x + ox] = b.px[y * b.w + x]
  encodePng(sq, level = 9)

proc categoriesFor*(name: string): string =
  ## The menu an app of this name belongs in: "Graphics;" for a photo's, "Utility;" else.
  let n = name.toLowerAscii
  if "photo" in n or "paint" in n or "image" in n or "draw" in n: "Graphics;"
  elif "file" in n: "Utility;FileManager;"
  else: "Utility;"

proc makeAppImage*(a: LinuxApp; outFile: string): string =
  ## The AppImage of `a` as `outFile`; what was made: it, or the AppDir packed as a .tar.gz where appimagetool or its runtime
  ## could not be had. Raises ValueError for a program that is not Linux's, or an icon that is no picture.
  let needs = elfNeeds(readFile(a.program))
  if needs.arch.len == 0: raise newException(ValueError, a.program & " is not a Linux program (ELF)")
  let outFile = absolutePath(outFile)
  let id = a.id
  # (the window's WM_CLASS: the program's name with a capital, see the X11 driver -- what a taskbar matches the menu entry by)
  var wmClass = id
  wmClass[0] = wmClass[0].toUpperAscii
  var categories = if a.categories.len > 0: a.categories else: categoriesFor(a.name)
  if not categories.endsWith(";"): categories.add ';'
  let appDir = outFile.changeFileExt("AppDir")
  removeDir(appDir)
  createDir(appDir / "usr" / "bin")
  let exe = appDir / "usr" / "bin" / id
  copyFile(a.program, exe)
  let runs = {fpUserRead, fpUserWrite, fpUserExec, fpGroupRead, fpGroupExec, fpOthersRead, fpOthersExec}
  setFilePermissions(exe, runs)
  writeFile(appDir / "AppRun",
    "#!/bin/sh\n" &
    "# (the AppImage's entry: the program in usr/bin, given what the AppImage was)\n" &
    "HERE=\"$(dirname \"$(readlink -f \"$0\")\")\"\n" &
    "exec \"$HERE/usr/bin/" & id & "\" \"$@\"\n")
  setFilePermissions(appDir / "AppRun", runs)
  writeFile(appDir / id & ".desktop",
    "[Desktop Entry]\n" &
    "Type=Application\n" &
    "Name=" & a.name & "\n" &
    (if a.summary.len > 0: "Comment=" & a.summary & "\n" else: "") &
    "Exec=" & id & " %F\n" &
    "Icon=" & id & "\n" &
    "Categories=" & categories & "\n" &
    "Terminal=false\n" &
    "StartupWMClass=" & wmClass & "\n" &
    a.opens.desktopMimes &
    "X-AppImage-Version=" & a.version & "\n")
  let png = iconPng(a.icon)
  writeFile(appDir / id & ".png", png)
  writeFile(appDir / ".DirIcon", png)
  let hicolor = appDir / "usr" / "share" / "icons" / "hicolor" / "256x256" / "apps"
  createDir(hicolor)
  writeFile(hicolor / id & ".png", png)
  for (path, data) in a.files:
    let to = appDir / "usr" / "share" / id / "files" / path
    createDir(to.parentDir)
    writeFile(to, data)

  let cache = cacheDir()
  var tool = findExe("appimagetool")
  if tool.len == 0: tool = unpackedTool(cache)
  let runtime = cache / ("runtime-" & needs.arch)
  if tool.len == 0 or not download(RuntimeUrl % needs.arch, runtime):
    let tarball = outFile.changeFileExt("AppDir.tar.gz")
    if execCmd(quoteShellCommand(["tar", "-C", appDir.parentDir, "-czf", tarball, appDir.extractFilename])) != 0:
      raise newException(OSError, "tar could not pack " & appDir)
    echo "appimage: NO AppImage made (appimagetool or its runtime could not be had);"
    echo "  its folder is packed as ", tarball, " (unpacked, appimagetool makes the AppImage of it)"
    removeDir(appDir)
    return tarball
  removeFile(outFile)
  putEnv("APPIMAGE_EXTRACT_AND_RUN", "1")   # (no FUSE needed to run appimagetool)
  putEnv("ARCH", needs.arch)
  putEnv("VERSION", a.version)
  if execCmd(quoteShellCommand([tool, "--no-appstream", "--runtime-file", runtime, appDir, outFile])) != 0 or
     not fileExists(outFile): raise newException(OSError, "appimagetool failed")
  removeDir(appDir)
  outFile
