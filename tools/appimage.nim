## A Linux program as an AppImage, from the kit's own folder (the apps' releases; `retrokit linux PROGRAM --appimage` from
## anywhere else, with the same work in `retroui/appimage`):
##
##   nim c -r tools/appimage.nim build/linux/retrofiles "Retro Files" 3.3 icon.png build/RetroFiles-x86_64.AppImage
##
## A sixth argument gives the menu categories ("System;FileTools;FileManager;"); without it they come from the name (Photo,
## Paint, Image, Draw: Graphics; File: Utility and FileManager; else Utility).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/os
import retroui/[appimage, elfneeds, linuxpkg]

if paramCount() < 5:
  quit "usage: appimage program \"Name\" version icon.png out.AppImage [\"Categories;\"]"
let app = LinuxApp(id: paramStr(1).extractFilename, name: paramStr(2), version: paramStr(3), program: paramStr(1),
                   icon: paramStr(4), categories: if paramCount() >= 6: paramStr(6) else: "")
try: echo "wrote ", makeAppImage(app, paramStr(5))
except ValueError, OSError, IOError: quit "appimage: " & getCurrentExceptionMsg()
for line in hardToRun(elfNeeds(readFile(app.program))): echo "  ", line
