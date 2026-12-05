## Where a system keeps its fonts (`fontFolders`): the folders the text engine looks through for
## the fonts installed (`retroui/textengine`'s `systemFontDirs`) and the appearance settings list
## for the UI's font (`retroui/platform`'s `installedFonts`).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

when defined(android) or defined(ios): discard
elif defined(windows) or defined(macosx): import std/os
else: import std/[os, strutils]

proc fontFolders*(): seq[string] =
  ## Where this system keeps its fonts: the system's first, then the user's.
  when defined(android):
    @["/system/fonts", "/product/fonts", "/system/product/fonts"]
  elif defined(windows):
    @[getEnv("WINDIR", "C:\\Windows") / "Fonts", getEnv("LOCALAPPDATA") / "Microsoft" / "Windows" / "Fonts"]
  elif defined(ios):
    @["/System/Library/Fonts"]
  elif defined(macosx):
    @["/System/Library/Fonts", "/System/Library/Fonts/Supplemental", "/Library/Fonts",
      getHomeDir() / "Library" / "Fonts"]
  else:
    # Linux and the BSDs: the system's first (a family found twice is the
    # first one's), XDG's data folders, the X11 fonts of OpenBSD (X11R6),
    # NetBSD (X11R7) and FreeBSD, Termux's own ($PREFIX); then the user's
    # ($XDG_DATA_HOME, ~/.fonts)
    var dirs = @["/usr/share/fonts", "/usr/local/share/fonts"]
    for d in getEnv("XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(':'):
      if d.len > 0: dirs.add d / "fonts"
    dirs.add ["/usr/X11R6/lib/X11/fonts", "/usr/X11R7/lib/X11/fonts", "/usr/local/lib/X11/fonts"]
    let prefix = getEnv("PREFIX")
    if prefix.len > 0: dirs.add prefix / "share" / "fonts"
    dirs.add getEnv("XDG_DATA_HOME", getHomeDir() / ".local" / "share") / "fonts"
    dirs.add [getHomeDir() / ".local" / "share" / "fonts", getHomeDir() / ".fonts"]
    for d in dirs:
      let n = d.normalizedPath
      if n notin result: result.add n
