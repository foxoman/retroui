## Dastkhat's font file, packed (0.99.40): the one copy a program carries, whether Dastkhat is
## offered in the font lists (`retroui/dastkhat`) or is the UI's own font
## (`-d:retroAppFontDastkhat`). 160 KB, unpacked where it is used.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

const packed = staticRead("fonts/dastkhat/Dastkhat-Variable.ttf.z")
let dastkhatPacked* = packed
  ## Dastkhat-Variable.ttf, packed (`unpackBytes`): nine weights on its `wght` axis. (A `let`: the
  ## bytes in the program once, whichever module reads them.)
