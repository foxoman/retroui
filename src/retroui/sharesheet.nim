## The kit's own share sheet, where the system has none (0.99.59: Linux's desktops, a browser without
## Web Share -- Firefox --, Windows before 10): what `share` (`retroui/system`) shows there. The text or
## the link copied, or sent by the mail app the user has; files sent by it with them, opened in another
## app, shown in their folder.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils]
when not defined(wasm): import std/osproc
from std/uri import encodeUrl
import core, extras, mobile
import uirelays/[services, input]

type
  ShareDeed* = enum
    ## What the sheet can do with what is shared.
    sdCopy = "Copy"
    sdMail = "Send by Email..."
    sdOpen = "Open With Another App"
    sdShow = "Show in Folder"
    sdSave = "Download"

var
  shareOpen = false
  hooked = false
  what: tuple[title, text, url: string; files: seq[string]]
  revealWith: proc (path: string): bool {.nimcall.}

proc words(text, url: string): string =
  if text.len > 0 and url.len > 0: text & "\n" & url else: text & url

proc shareDeeds*(text, url: string; files: openArray[string]): seq[ShareDeed] =
  ## What can be done with them here, in the sheet's order.
  if text.len + url.len > 0: result.add sdCopy
  when defined(wasm):
    if files.len == 0: result.add sdMail       # (a page hands no file to the mail app)
    else: result.add sdSave
  else:
    if files.len == 0 or findExe("xdg-email").len > 0: result.add sdMail
    if files.len == 1: result.add sdOpen
    if files.len > 0: result.add sdShow

proc mailAddress*(title, text, url: string): string =
  ## A new letter with those words, as a link ("mailto:?subject=...&body=...").
  "mailto:?subject=" & encodeUrl(title, usePlus = false) & "&body=" &
    encodeUrl(words(text, url).replace("\n", "\r\n"), usePlus = false)

proc deed(d: ShareDeed) =
  case d
  of sdCopy: putClipboardText(words(what.text, what.url))
  of sdMail:
    when not defined(wasm):
      if what.files.len > 0:
        var args = @["--utf8", "--subject", what.title]
        if what.text.len + what.url.len > 0: args.add ["--body", words(what.text, what.url)]
        for f in what.files: args.add ["--attach", f]
        try: discard startProcess("xdg-email", args = args, options = {poUsePath, poDaemon})
        except OSError: toast("The mail app did not open.")
        return
    if not openUrl(mailAddress(what.title, what.text, what.url)): toast("The mail app did not open.")
  of sdOpen, sdSave:
    for f in what.files: discard openFile(f)
  of sdShow:
    if revealWith != nil: discard revealWith(what.files[0])

proc shareFrame() {.nimcall.} =
  ## (each frame while it is open: over the app's own page)
  if not shareOpen: return
  let deeds = shareDeeds(what.text, what.url, what.files)
  var names: seq[string]
  for d in deeds: names.add $d
  let about = if what.files.len == 1: what.files[0].extractFilename
              elif what.files.len > 1: $what.files.len & " files"
              else: words(what.text, what.url).splitLines[0]
  let k = actionSheet(shareOpen, if what.title.len > 0: what.title else: "Share", names, message = about)
  if k >= 0: deed(deeds[k])

proc openShareSheet*(title, text, url: string; files: openArray[string];
                     reveal: proc (path: string): bool {.nimcall.}): bool =
  ## Opens the sheet over the app's window for them; false for files that are not there. `reveal`: the
  ## call that shows a file in its folder.
  for f in files:
    if not fileExists(f) and not dirExists(f): return false
  what = (title, text, url, @files)
  for f in what.files.mitems: f = absolutePath(f)
  revealWith = reveal
  if not hooked:
    hooked = true
    endFrameHooks.add shareFrame
  shareOpen = true
  ui.redraw = true
  true
