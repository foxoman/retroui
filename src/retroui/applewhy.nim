## What Apple's systems ask an app's package before the user is asked (0.99.48): a line of words for
## each thing of the user's the app may read -- the camera, the place, the contacts -- in its
## Info.plist (`NSCameraUsageDescription`...). Without its line the system never asks: the camera
## stays dark, `location()` is refused, Bluetooth ends the program. `retroios` and `retrokit mac` put
## all of them in, in the kit's words; an app says its own with `--usage`, and the App Store's
## reviewers want them to say why:
##
## .. code-block:: text
##   retroios scan.nim --usage:"camera=Reads the code on your ticket; place=Shows the gate nearest you"
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/strutils

const AppleAsks*: array[9, tuple[kind: string; keys: seq[string]; words: string]] = [
  ## The things asked for, by the name `--usage` takes, their Info.plist keys and the kit's words
  ## ("$1" the app's name).
  ("camera", @["NSCameraUsageDescription"], "$1 uses the camera when you ask it to."),
  ("microphone", @["NSMicrophoneUsageDescription"], "$1 records sound when you ask it to."),
  ("place", @["NSLocationWhenInUseUsageDescription", "NSLocationUsageDescription"],
   "$1 uses where you are when you ask it to."),
  ("contacts", @["NSContactsUsageDescription"], "$1 shows your contacts when you ask it to."),
  ("calendar", @["NSCalendarsUsageDescription", "NSCalendarsFullAccessUsageDescription"],
   "$1 shows and adds your events when you ask it to."),
  ("photos", @["NSPhotoLibraryUsageDescription"], "$1 shows your photos when you ask it to."),
  ("bluetooth", @["NSBluetoothAlwaysUsageDescription"], "$1 tells whether Bluetooth is on."),
  ("motion", @["NSMotionUsageDescription"], "$1 follows how the device is held."),
  ("face", @["NSFaceIDUsageDescription"], "$1 makes sure it is you.")]

proc appleWhy*(given: string): tuple[words: seq[(string, string)]; wrong: string] =
  ## `--usage`'s value -- "camera=Reads the code on your ticket; place=..." -- as pairs; `wrong` a
  ## name it does not know ("" when it knows them all).
  for part in given.split(';'):
    let p = part.strip
    if p.len == 0: continue
    let eq = p.find('=')
    let kind = (if eq < 0: p else: p[0 ..< eq]).strip.toLowerAscii
    var known = false
    for a in AppleAsks:
      if a.kind == kind: known = true
    if not known or eq < 0: return (result.words, kind)
    result.words.add (kind, p[eq + 1 .. ^1].strip)

proc appleWhyKeys*(name: string; own: openArray[(string, string)] = []): string =
  ## The lines for an Info.plist: every key of `AppleAsks` with the app's `own` words, else the
  ## kit's.
  proc esc(s: string): string = s.multiReplace(("&", "&amp;"), ("<", "&lt;"), (">", "&gt;"))
  for a in AppleAsks:
    var words = a.words.replace("$1", name)
    for (k, w) in own:
      if k == a.kind and w.len > 0: words = w
    for key in a.keys: result.add "  <key>" & key & "</key>\n  <string>" & esc(words) & "</string>\n"
