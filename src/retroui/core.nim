## The heart of the toolkit: the context `ui` (window, input of the frame,
## focus, the widget under the mouse), widget ids and their memory
## (`state`), the layout (`place`, `row`, `col`, `adaptive`, `group`),
## layers (dialogs, popups), drag and drop, the color schemes, and the main
## loop (`startApp`, `beginFrame`, `endFrame`).
##
## Widgets are made of: `place` (a cell of the layout), `interact` (mouse,
## finger and focus), `state(id)` (what the widget keeps between frames) and
## the drawing procs of `gfx`. An app usually only needs `app` (in `retroui`)
## and the widgets.

import std/[tables, sets, os, math, strutils, monotimes, times, hashes]
import threadstart
import uirelays/drivers/winimport   # (Windows' functions in the import table: winapi)
import std/unicode except strip   # (its strip cuts letters: docs/nim-bugs.md)
from rawsort import sort
from std/macros import newCall, bindSym, items   # (`joinText`, 0.99.37)
import uirelays/target   # (androidApp: an APK, not a program in Termux)
import uirelays
{.push warning[UnusedImport]: off.}      # (used where the screen driver is)
import uirelays/backend as relaysBackend   # (`useScreen`: the screen driver, 0.99.4)
{.pop.}
import uirelays/services
import uirelays/access
export access
when (defined(linux) or defined(bsd)) and not defined(android):
  import uirelays/atspi           # (screen readers told the toolkit's and the app's name)
import gfx, busy, hangwatch, frameprof
import predict                    # (0.99.26: where a finger will be)
import pacing                     # (0.99.47: when a frame begins, how many wait for the screen)
import pacewatch                  # (0.99.60: who draws faster here)
export pacing
import gpubackend
from thumbcache import cacheFolder
from typeset import nil           # (0.99.36: a font's first use, the kit's time -- `kitTimeOut`)
from parallel import deviceHot
export busy

const RetroVersion* = "0.99.63"
  ## The toolkit's version (shown in About boxes' Credits).
const
  RetroDeveloper* = "Sultan Al Isaiee"
    ## Who made Retro Nim UI (and its apps): every About box says so.
  RetroHandle* = "@foxoman"           ## the developer's handle
  RetroWebsite* = "www.foxoman.net"   ## the developer's website (About boxes link it)
  RetroEmail* = "sultan@foxoman.net"  ## the developer's e-mail address
  RetroCredit* = "Developed by " & RetroDeveloper & " " & RetroHandle
    ## "Developed by Sultan Al Isaiee @foxoman"
  RetroFontCredit* = "Fonts: GNU FreeFont -- FreeSans (its Arabic from RetroSans by Sultan Al Isaiee), " &
                     "FreeSerif, FreeMono (GNU GPL v3 or later, with the font exception)."
    ## What an About box says of the text fonts the app carries.
  ## The version of Retro Nim UI.

export gfx
export KeyCode, Modifier, ModKey, CursorKind
export DragOutResult, canDragFilesOut

type
  Id* = uint32
    ## A widget's identity (see `idOf`, `makeId`), stable from frame to frame.

  Theme* = object
    ## The colors everything is drawn in (`ui.theme`; see `builtinThemes`).
    window*, text*: Color        ## client area and its text
    face*, light*, shadow*: Color ## button face and its 3D edges
    frame*: Color                ## black outlines
    select*, selectText*: Color  ## highlight (menus, lists, title bars)
    gray*: Color                 ## disabled text
    field*, fieldText*: Color    ## edit and list background
    scroll*: Color               ## scroll bar track
    tip*, tipText*: Color        ## tooltips
    line*: Color                 ## group box and separator lines
    edge*: Color                 ## borders of fields, lists, tabs, menus
    link*: Color                 ## hyperlinks
    hover*: Color                ## rows under the mouse (alpha 0: derived)
    face2*: Color                ## the softer inner highlight of raised faces
                                 ## (alpha 0: between `face` and `light`)
    inactiveTitle*, inactiveTitleText*: Color
      ## title bars of windows that are not in front (alpha 0: `window`, `text`)
    accent*, accentText*: Color
      ## the face and the text of the button that matters most
      ## (`button(accent = true)`; alpha 0: `select`, `selectText`)
    good*, warn*, bad*, info*: Color
      ## what a state is said in: all is well, take care, something is
      ## wrong, for your information -- bands, pills, banners, meters
      ## (alpha 0: a green, an amber, a red and a blue that show on
      ## `window`; see `goodColor`...)
    goodBack*, warnBack*, badBack*, infoBack*: Color
      ## ... and their pale ones, behind text: a cell, a strip (alpha 0:
      ## `window` a fifth of the way to each)

  SwipeDir* = enum
    ## (0.99.40) Which way a press went, let go far and straight (`swiped`, `Hit.swiped`).
    sdNone, sdLeft, sdRight, sdUp, sdDown

  DragWay* = enum
    ## (0.99.52) Which way a control is dragged (`dragsAlong`).
    dwAcross     ## from side to side: a slider
    dwUpDown     ## up and down: a slider standing up

  Hit* = object
    ## What happened to a widget this frame (`interact`).
    hover*: bool           ## the pointer is over it (also a finger's, see `showsHover`)
    down*: bool            ## pressed and the pointer still over it
    clicked*: bool         ## released over it: a click or a tap
    focused*: bool         ## it has the keyboard focus
    dragging*: bool        ## pressed on it and still held, the pointer anywhere -- outside it too
                           ## (0.99.9: a dial turned, a knob dragged past its track)
    x*, y*: int            ## where the pointer is (while `dragging`: as it moves, outside it too)
    startX*, startY*: int  ## where the press that is `dragging` began
    held*: bool            ## (0.99.40) held: a long press on it -- a finger still half a second, or
                           ## a right click -- this frame: its menu, its drag wanted
    sideways*: bool        ## (0.99.40, `interact(..., sideways = true)`) dragged across now: the
                           ## press went more across than down, the page did not take it
    dx*: int               ## ... how far across since the press (to the left: below 0)
    swiped*: SwipeDir      ## ... let go this frame far across (sdLeft, sdRight): a row swiped away

  WState* = object
    ## Per-widget memory kept between frames (caret, scroll, ...).
    caret*, anchor*: int          ## text: the caret and the other end of the selection
    scrollX*, scrollY*: int       ## how far its content is scrolled
    aux*, aux2*: int              ## anything else the widget keeps
    buf*: string                  ## text being typed (number fields, editors)
    lines*: seq[int32]            ## measured line heights (rows that wrap): past 4 lines (0.99.22)
    lineN: int32                  ## (0.99.22) how many lines it measured ...
    lineIn: array[4, int32]       ## ... up to 4 here: a row scrolled into a list makes no seq
    seen: int                    ## last frame it was used
    held*: uint64                 ## (0.99.44) a text box with the keys: its text as it left it
                                  ## (hashed), to tell a text set from outside

  Metrics* = object
    ## Sizes in logical pixels. Touch screens get bigger targets.
    pad*, gap*: int        ## window/group padding, space between widgets
    ctrlH*, editH*: int    ## push button and edit/combo heights
    itemH*, menuH*: int    ## list and menu item height, menu bar height
    sbW*: int              ## scroll bar thickness

  LayoutKind = enum lkCol, lkRow, lkGroup
  LFrame = object
    kind: LayoutKind
    x, y, w: int
    cx, cy: int
    lineH, rowH, bottom: int
    natMax, prevH: int             ## rows: tallest content now / last frame
    lineNo: int                    ## rows: which line (rows wrap)
    lineNat: array[32, int32]      ## ... the tallest content of each line
    prevLines: array[32, int32]    ## ... last frame (a copy: a row's frame takes no memory)
    prevN: int                     ## ... how many
    limitY: int                    ## bottom of a pane, for `remainingH`
    dy: int                        ## how far the page is scrolled (root's kids)
    reserve: int                   ## room its box needs below the content
    fixed: bool                    ## a bar's row: not in the scrolling page
    oneLine: bool                  ## a row that never wraps (`keepOneLine`, 0.99.9)
    center: bool                   ## columns: cells narrower than it in its middle (`centered`)
    filled: bool                   ## columns: a choice's own width fills it (a table group's, 0.99.32)
    springX, tailPrev, tailNow: int ## rows: where `spring` jumped to; how
                                    ## wide what follows it is (last frame, now)
    natW: int                      ## rows: how wide what is in it is, springs left out
    springsPrev, springsNow: int   ## rows: how many springs (last frame, now) ...
    freePrev: int                  ## ... and the room they had last frame
    springOn: bool                 ## columns: a `spring` in it ...
    springY: int                   ## ... where it went down to
    springKey: Hash                ## ... which, to keep how tall what follows is
    restOn, restMany: bool         ## columns: one of its controls takes the height left (`fillH`); several do
    restY: int                     ## ... where that ends (-1: the one it is in still open)
    restKey: Hash                  ## ... which, to keep how tall what is under it is
    id: Id
    widths: array[16, int]
    nw, idx: int
    zeroNow: int                   ## rows: how wide its own-width (0) columns
                                   ## are on the first line (they come off the
                                   ## room the shares (-n) take, next frame)
    keepNext: bool                 ## rows: the next cell keeps with the one after
                                   ## it (`keepWithNext`: a label and its field)
    keepTo: int                    ## ... which cell that is (+1; 0 none): its
                                   ## width is kept for the next frame
    filledRow: bool                ## rows: a cell took the rest of the line (0.99.38: what comes
                                   ## after it is told of, in a debug build)
    title: string

const TurnSlack* = 0.12
  ## (0.99.63) Two fingers turned by less than this (radians: seven degrees) only pinch: `ui.turn` stays 0.

const
  Classic* = Theme(
    window: color(255, 255, 255), text: color(0, 0, 0),
    face: color(192, 192, 192), light: color(255, 255, 255),
    shadow: color(128, 128, 128), frame: color(0, 0, 0),
    select: color(0, 0, 128), selectText: color(255, 255, 255),
    gray: color(128, 128, 128), field: color(255, 255, 255),
    fieldText: color(0, 0, 0), scroll: color(192, 192, 192),
    tip: color(255, 255, 225), tipText: color(0, 0, 0),
    line: color(128, 128, 128), edge: color(0, 0, 0), link: color(0, 0, 128),
    face2: color(223, 223, 223))
    ## Windows 3.1 out of the box: white windows, gray buttons, navy title
    ## bars, white title bars for the windows behind.
  Gray* = Theme(
    window: color(192, 192, 192), text: color(0, 0, 0),
    face: color(192, 192, 192), light: color(255, 255, 255),
    shadow: color(128, 128, 128), frame: color(0, 0, 0),
    select: color(0, 0, 128), selectText: color(255, 255, 255),
    gray: color(128, 128, 128), field: color(255, 255, 255),
    fieldText: color(0, 0, 0), scroll: color(224, 224, 224),
    tip: color(255, 255, 225), tipText: color(0, 0, 0),
    line: color(128, 128, 128), edge: color(0, 0, 0), link: color(0, 0, 255))
    ## The gray "3D" dialogs late 3.1 applications used.
  Dark* = Theme(
    window: color(32, 32, 32), text: color(232, 232, 232),
    face: color(69, 69, 69), light: color(119, 119, 119),
    shadow: color(26, 26, 26), frame: color(0, 0, 0),
    select: color(0, 128, 128), selectText: color(255, 255, 255),
    gray: color(122, 122, 122), field: color(17, 17, 17),
    fieldText: color(232, 232, 232), scroll: color(51, 51, 51),
    tip: color(74, 70, 48), tipText: color(232, 232, 232),
    line: color(138, 138, 138), edge: color(138, 138, 138),
    link: color(110, 170, 255))
    ## A dark color scheme in the same style.
  Ocean* = Theme(
    window: color(255, 255, 255), text: color(0, 0, 0),
    face: color(160, 208, 208), light: color(224, 255, 255),
    shadow: color(0, 128, 128), frame: color(0, 0, 0),
    select: color(0, 128, 128), selectText: color(255, 255, 255),
    gray: color(64, 128, 128), field: color(240, 255, 255),
    fieldText: color(0, 0, 0), scroll: color(128, 192, 192),
    tip: color(255, 255, 225), tipText: color(0, 0, 0),
    line: color(0, 128, 128), edge: color(0, 0, 0), link: color(0, 0, 255))
    ## Teal and sea green, as the color schemes of the early 1990s had.
  Desert* = Theme(
    window: color(255, 255, 232), text: color(0, 0, 0),
    face: color(208, 192, 152), light: color(248, 240, 216),
    shadow: color(128, 96, 48), frame: color(0, 0, 0),
    select: color(128, 64, 0), selectText: color(255, 255, 255),
    gray: color(128, 112, 80), field: color(255, 255, 240),
    fieldText: color(0, 0, 0), scroll: color(224, 208, 168),
    tip: color(255, 255, 225), tipText: color(0, 0, 0),
    line: color(128, 96, 48), edge: color(0, 0, 0), link: color(0, 0, 192))
    ## Sand and terracotta.
  Plum* = Theme(
    window: color(255, 248, 255), text: color(0, 0, 0),
    face: color(200, 184, 208), light: color(248, 240, 255),
    shadow: color(104, 72, 120), frame: color(0, 0, 0),
    select: color(128, 0, 128), selectText: color(255, 255, 255),
    gray: color(120, 104, 128), field: color(255, 255, 255),
    fieldText: color(0, 0, 0), scroll: color(224, 208, 232),
    tip: color(255, 255, 225), tipText: color(0, 0, 0),
    line: color(104, 72, 120), edge: color(0, 0, 0), link: color(0, 0, 255))
    ## Purple and lilac.
  HotDog* = Theme(
    window: color(255, 255, 0), text: color(0, 0, 0),
    face: color(255, 0, 0), light: color(255, 160, 160),
    shadow: color(128, 0, 0), frame: color(0, 0, 0),
    select: color(0, 0, 0), selectText: color(255, 255, 0),
    gray: color(128, 64, 0), field: color(255, 255, 255),
    fieldText: color(0, 0, 0), scroll: color(255, 128, 0),
    tip: color(255, 255, 255), tipText: color(0, 0, 0),
    line: color(0, 0, 0), edge: color(0, 0, 0), link: color(0, 0, 255))
    ## Red and yellow, loud on purpose -- every color picker of the time had
    ## one of these.
  Paper* = Theme(
    window: color(255, 255, 255), text: color(0, 0, 0),
    face: color(255, 255, 255), light: color(255, 255, 255),
    shadow: color(0, 0, 0), frame: color(0, 0, 0),
    select: color(0, 0, 0), selectText: color(255, 255, 255),
    gray: color(96, 96, 96), field: color(255, 255, 255),
    fieldText: color(0, 0, 0), scroll: color(255, 255, 255),
    tip: color(255, 255, 255), tipText: color(0, 0, 0),
    line: color(0, 0, 0), edge: color(0, 0, 0), link: color(0, 0, 0))
    ## Black on white only, as a monochrome LCD showed it (and e-paper).
  Oled* = Theme(
    window: color(0, 0, 0), text: color(214, 214, 214),
    face: color(0, 0, 0), light: color(72, 72, 72),
    shadow: color(0, 0, 0), frame: color(96, 96, 96),
    select: color(0, 72, 144), selectText: color(255, 255, 255),
    gray: color(110, 110, 110), field: color(0, 0, 0),
    fieldText: color(214, 214, 214), scroll: color(18, 18, 18),
    tip: color(28, 28, 20), tipText: color(214, 214, 214),
    line: color(88, 88, 88), edge: color(120, 120, 120),
    link: color(100, 160, 240))
    ## True black for OLED screens: their pixels are off where it is black
    ## (no glow, less power, nothing to burn in), bevels kept as faint lines.
  HighContrast* = Theme(
    window: color(0, 0, 0), text: color(255, 255, 255),
    face: color(0, 0, 0), light: color(255, 255, 255),
    shadow: color(128, 128, 128), frame: color(255, 255, 255),
    select: color(0, 255, 255), selectText: color(0, 0, 0),
    gray: color(0, 255, 0), field: color(0, 0, 0),
    fieldText: color(255, 255, 255), scroll: color(0, 0, 0),
    tip: color(0, 0, 0), tipText: color(255, 255, 0),
    line: color(255, 255, 255), edge: color(255, 255, 255),
    link: color(255, 255, 0))
    ## White on black with yellow links and cyan selection, green for what
    ## is off: for people who need every edge clear.
  HighContrastWhite* = Theme(
    window: color(255, 255, 255), text: color(0, 0, 0),
    face: color(255, 255, 255), light: color(255, 255, 255),
    shadow: color(0, 0, 0), frame: color(0, 0, 0),
    select: color(55, 0, 110), selectText: color(255, 255, 255),
    gray: color(96, 0, 0), field: color(255, 255, 255),
    fieldText: color(0, 0, 0), scroll: color(255, 255, 255),
    tip: color(255, 255, 255), tipText: color(0, 0, 0),
    line: color(0, 0, 0), edge: color(0, 0, 0), link: color(0, 0, 159))
    ## Black on white with a purple selection: the same clear edges, light.
  Midnight* = Theme(
    window: color(16, 20, 40), text: color(220, 226, 240),
    face: color(36, 44, 78), light: color(78, 92, 140),
    shadow: color(10, 12, 26), frame: color(0, 0, 0),
    select: color(64, 96, 200), selectText: color(255, 255, 255),
    gray: color(120, 130, 160), field: color(10, 12, 26),
    fieldText: color(220, 226, 240), scroll: color(28, 34, 60),
    tip: color(44, 52, 88), tipText: color(220, 226, 240),
    line: color(96, 106, 146), edge: color(96, 106, 146),
    link: color(120, 170, 255))
    ## A dark scheme in night blues.
  Emerald* = Theme(
    window: color(240, 255, 244), text: color(0, 0, 0),
    face: color(150, 200, 160), light: color(215, 245, 220),
    shadow: color(40, 100, 56), frame: color(0, 0, 0),
    select: color(0, 100, 40), selectText: color(255, 255, 255),
    gray: color(64, 104, 74), field: color(255, 255, 255),
    fieldText: color(0, 0, 0), scroll: color(190, 225, 195),
    tip: color(255, 255, 225), tipText: color(0, 0, 0),
    line: color(40, 100, 56), edge: color(0, 0, 0), link: color(0, 0, 192))
    ## Greens, from leaf to bottle.
  Rose* = Theme(
    window: color(255, 245, 247), text: color(0, 0, 0),
    face: color(224, 176, 188), light: color(255, 232, 238),
    shadow: color(140, 60, 84), frame: color(0, 0, 0),
    select: color(160, 24, 72), selectText: color(255, 255, 255),
    gray: color(120, 80, 92), field: color(255, 255, 255),
    fieldText: color(0, 0, 0), scroll: color(240, 208, 216),
    tip: color(255, 255, 225), tipText: color(0, 0, 0),
    line: color(140, 60, 84), edge: color(0, 0, 0), link: color(0, 0, 192))
    ## Pink and wine.
  Slate* = Theme(
    window: color(244, 246, 250), text: color(0, 0, 0),
    face: color(168, 180, 196), light: color(228, 234, 242),
    shadow: color(72, 84, 104), frame: color(0, 0, 0),
    select: color(40, 64, 112), selectText: color(255, 255, 255),
    gray: color(88, 96, 112), field: color(255, 255, 255),
    fieldText: color(0, 0, 0), scroll: color(204, 212, 224),
    tip: color(255, 255, 225), tipText: color(0, 0, 0),
    line: color(72, 84, 104), edge: color(0, 0, 0), link: color(0, 0, 192))
    ## Blue grays, quiet for long days.
  Mahogany* = Theme(
    window: color(255, 250, 240), text: color(0, 0, 0),
    face: color(196, 148, 124), light: color(236, 204, 186),
    shadow: color(96, 48, 32), frame: color(0, 0, 0),
    select: color(128, 32, 16), selectText: color(255, 255, 255),
    gray: color(100, 70, 56), field: color(255, 255, 255),
    fieldText: color(0, 0, 0), scroll: color(220, 190, 172),
    tip: color(255, 255, 225), tipText: color(0, 0, 0),
    line: color(96, 48, 32), edge: color(0, 0, 0), link: color(0, 0, 192))
    ## Polished wood and cream.
  Amber* = Theme(
    window: color(0, 0, 0), text: color(255, 176, 0),
    face: color(28, 19, 0), light: color(110, 74, 0),
    shadow: color(0, 0, 0), frame: color(160, 110, 0),
    select: color(255, 176, 0), selectText: color(0, 0, 0),
    gray: color(192, 130, 0), field: color(0, 0, 0),
    fieldText: color(255, 176, 0), scroll: color(18, 12, 0),
    tip: color(36, 24, 0), tipText: color(255, 176, 0),
    line: color(128, 88, 0), edge: color(160, 110, 0),
    link: color(255, 220, 120))
    ## An amber terminal of the 1980s: amber on black.
  GreenScreen* = Theme(
    window: color(0, 0, 0), text: color(64, 255, 64),
    face: color(0, 26, 0), light: color(0, 104, 0),
    shadow: color(0, 0, 0), frame: color(0, 150, 0),
    select: color(64, 255, 64), selectText: color(0, 0, 0),
    gray: color(0, 190, 0), field: color(0, 0, 0),
    fieldText: color(64, 255, 64), scroll: color(0, 16, 0),
    tip: color(0, 34, 0), tipText: color(64, 255, 64),
    line: color(0, 120, 0), edge: color(0, 150, 0),
    link: color(170, 255, 170))
    ## A green phosphor terminal: green on black.
  Notes* = Theme(
    window: color(255, 251, 235), text: color(40, 34, 20),
    face: color(250, 236, 190), light: color(255, 250, 225),
    shadow: color(196, 170, 100), frame: color(120, 96, 40),
    select: color(240, 180, 20), selectText: color(40, 30, 0),
    gray: color(150, 134, 100), field: color(255, 255, 248),
    fieldText: color(40, 34, 20), scroll: color(245, 232, 196),
    tip: color(255, 244, 200), tipText: color(40, 34, 20),
    line: color(200, 180, 120), edge: color(150, 124, 60),
    link: color(170, 100, 0), face2: color(253, 244, 210),
    accent: color(166, 94, 0), accentText: color(255, 255, 255))
    ## A notepad's cream paper and amber marker: warm and light, for a phone.
  Snow* = Theme(
    window: color(255, 255, 255), text: color(28, 28, 30),
    face: color(240, 240, 245), light: color(255, 255, 255),
    shadow: color(174, 174, 184), frame: color(110, 110, 122),
    select: color(0, 112, 224), selectText: color(255, 255, 255),
    gray: color(142, 142, 150), field: color(255, 255, 255),
    fieldText: color(28, 28, 30), scroll: color(236, 236, 242),
    tip: color(245, 245, 250), tipText: color(28, 28, 30),
    line: color(200, 200, 208), edge: color(150, 150, 162),
    link: color(0, 100, 210), face2: color(248, 248, 252))
    ## White with soft gray edges and a clear blue: a clean light scheme.
  Mint* = Theme(
    window: color(245, 253, 249), text: color(16, 44, 34),
    face: color(214, 240, 228), light: color(244, 255, 250),
    shadow: color(120, 176, 152), frame: color(40, 96, 74),
    select: color(0, 128, 94), selectText: color(255, 255, 255),
    gray: color(112, 146, 132), field: color(252, 255, 253),
    fieldText: color(16, 44, 34), scroll: color(224, 244, 234),
    tip: color(232, 250, 240), tipText: color(16, 44, 34),
    line: color(150, 200, 178), edge: color(70, 130, 106),
    link: color(0, 120, 90), face2: color(230, 248, 238))
    ## Pale greens: fresh and light.
  Sky* = Theme(
    window: color(245, 250, 255), text: color(16, 36, 64),
    face: color(214, 230, 250), light: color(244, 250, 255),
    shadow: color(120, 150, 196), frame: color(44, 76, 130),
    select: color(30, 110, 225), selectText: color(255, 255, 255),
    gray: color(110, 130, 160), field: color(252, 254, 255),
    fieldText: color(16, 36, 64), scroll: color(224, 236, 250),
    tip: color(230, 242, 255), tipText: color(16, 36, 64),
    line: color(150, 178, 216), edge: color(74, 110, 170),
    link: color(20, 90, 200), face2: color(230, 240, 253))
    ## Pale blues: a clear day.
  Blossom* = Theme(
    window: color(255, 247, 250), text: color(64, 20, 36),
    face: color(252, 222, 232), light: color(255, 246, 250),
    shadow: color(206, 140, 164), frame: color(140, 60, 90),
    select: color(214, 56, 110), selectText: color(255, 255, 255),
    gray: color(160, 116, 132), field: color(255, 253, 254),
    fieldText: color(64, 20, 36), scroll: color(250, 230, 238),
    tip: color(255, 236, 243), tipText: color(64, 20, 36),
    line: color(224, 170, 190), edge: color(170, 90, 120),
    link: color(190, 40, 100), face2: color(254, 236, 242))
    ## Pale pinks with a deep rose highlight.
  Lavender* = Theme(
    window: color(250, 248, 255), text: color(36, 26, 70),
    face: color(230, 224, 250), light: color(248, 246, 255),
    shadow: color(150, 138, 204), frame: color(84, 64, 150),
    select: color(112, 84, 214), selectText: color(255, 255, 255),
    gray: color(128, 120, 160), field: color(254, 253, 255),
    fieldText: color(36, 26, 70), scroll: color(236, 232, 250),
    tip: color(240, 236, 255), tipText: color(36, 26, 70),
    line: color(180, 170, 224), edge: color(110, 92, 180),
    link: color(96, 66, 200), face2: color(240, 236, 253))
    ## Pale purples.
  Sunset* = Theme(
    window: color(255, 245, 236), text: color(70, 26, 16),
    face: color(255, 214, 178), light: color(255, 240, 222),
    shadow: color(214, 140, 96), frame: color(140, 60, 30),
    select: color(206, 62, 42), selectText: color(255, 255, 255),
    gray: color(166, 122, 104), field: color(255, 252, 247),
    fieldText: color(70, 26, 16), scroll: color(255, 226, 200),
    tip: color(255, 236, 214), tipText: color(70, 26, 16),
    line: color(230, 170, 130), edge: color(176, 90, 54),
    link: color(200, 60, 40), face2: color(255, 228, 200),
    accent: color(150, 56, 150), accentText: color(255, 255, 255))
    ## Peach faces, a coral highlight and a plum accent: the colourful one.
  Graphite* = Theme(
    window: color(54, 57, 63), text: color(236, 238, 242),
    face: color(78, 82, 90), light: color(118, 123, 134),
    shadow: color(34, 36, 40), frame: color(20, 21, 24),
    select: color(48, 110, 220), selectText: color(255, 255, 255),
    gray: color(150, 154, 164), field: color(40, 42, 47),
    fieldText: color(236, 238, 242), scroll: color(64, 67, 74),
    tip: color(86, 90, 100), tipText: color(236, 238, 242),
    line: color(120, 124, 134), edge: color(120, 124, 134),
    link: color(130, 180, 255), face2: color(96, 100, 110))
    ## Between the light schemes and the dark: mid grays, a blue highlight.
  Dusk* = Theme(
    window: color(30, 26, 48), text: color(232, 226, 248),
    face: color(54, 46, 84), light: color(98, 86, 146),
    shadow: color(16, 13, 28), frame: color(0, 0, 0),
    select: color(120, 86, 224), selectText: color(255, 255, 255),
    gray: color(140, 130, 172), field: color(20, 17, 34),
    fieldText: color(232, 226, 248), scroll: color(42, 36, 66),
    tip: color(64, 54, 100), tipText: color(232, 226, 248),
    line: color(112, 100, 160), edge: color(112, 100, 160),
    link: color(180, 160, 255), face2: color(72, 62, 110))
    ## A dark scheme in evening purples.
  NightNotes* = Theme(
    window: color(28, 28, 30), text: color(240, 238, 230),
    face: color(48, 48, 52), light: color(92, 92, 98),
    shadow: color(14, 14, 16), frame: color(0, 0, 0),
    select: color(255, 204, 0), selectText: color(30, 24, 0),
    gray: color(132, 132, 138), field: color(18, 18, 20),
    fieldText: color(240, 238, 230), scroll: color(38, 38, 42),
    tip: color(60, 56, 36), tipText: color(240, 238, 230),
    line: color(104, 104, 110), edge: color(104, 104, 110),
    link: color(255, 214, 80), face2: color(62, 62, 68))
    ## Notes at night: near black, with the marker's yellow.
  GlassLight* = Theme(
    window: color(242, 242, 247), text: color(0, 0, 0),
    face: color(255, 255, 255), light: color(255, 255, 255),
    shadow: color(199, 199, 204), frame: color(142, 142, 147),
    select: color(0, 136, 255), selectText: color(255, 255, 255),
    gray: color(138, 138, 142), field: color(255, 255, 255),
    fieldText: color(0, 0, 0), scroll: color(229, 229, 234),
    tip: color(255, 255, 255), tipText: color(0, 0, 0),
    line: color(198, 198, 200), edge: color(198, 198, 200), link: color(0, 104, 214),
    hover: color(226, 241, 255), face2: color(255, 255, 255),
    inactiveTitle: color(242, 242, 247), inactiveTitleText: color(138, 138, 142))
    ## For the Glass look (`uiLook`): iOS's own colors -- its gray page, white cards, its blue
    ## (0.99.46: a blue-white of the kit's before).
  GlassDark* = Theme(
    window: color(0, 0, 0), text: color(255, 255, 255),
    face: color(44, 44, 46), light: color(72, 72, 74),
    shadow: color(28, 28, 30), frame: color(0, 0, 0),
    select: color(0, 145, 255), selectText: color(255, 255, 255),
    gray: color(142, 142, 147), field: color(28, 28, 30),
    fieldText: color(255, 255, 255), scroll: color(28, 28, 30),
    tip: color(44, 44, 46), tipText: color(255, 255, 255),
    line: color(61, 61, 65), edge: color(72, 72, 74), link: color(86, 178, 255),
    hover: color(16, 48, 78), face2: color(58, 58, 60),
    inactiveTitle: color(0, 0, 0), inactiveTitleText: color(142, 142, 147))
    ## ... and its dark one: a black page, near-black cards, its blue a little brighter.
  HarmonyLight* = Theme(
    window: color(241, 243, 245), text: color(24, 36, 49),
    face: color(229, 232, 236), light: color(255, 255, 255),
    shadow: color(206, 211, 217), frame: color(140, 147, 156),
    select: color(10, 89, 247), selectText: color(255, 255, 255),
    gray: color(138, 145, 153), field: color(255, 255, 255),
    fieldText: color(24, 36, 49), scroll: color(241, 243, 245),
    tip: color(255, 255, 255), tipText: color(24, 36, 49),
    line: color(232, 234, 237), edge: color(218, 222, 227), link: color(10, 89, 247),
    hover: color(236, 242, 254), face2: color(255, 255, 255),
    inactiveTitle: color(241, 243, 245), inactiveTitleText: color(138, 145, 153))
    ## (0.90) For the Harmony look (`uiLook`): a light gray window, white cards on it, gray pills
    ## of buttons, a clear blue to choose with.
  HarmonyDark* = Theme(
    window: color(0, 0, 0), text: color(230, 231, 233),
    face: color(44, 46, 49), light: color(72, 75, 80),
    shadow: color(0, 0, 0), frame: color(110, 115, 122),
    select: color(36, 104, 230), selectText: color(255, 255, 255),
    gray: color(124, 129, 136), field: color(30, 31, 34),
    fieldText: color(230, 231, 233), scroll: color(12, 12, 13),
    tip: color(38, 40, 43), tipText: color(230, 231, 233),
    line: color(48, 50, 54), edge: color(58, 61, 66), link: color(92, 152, 255),
    hover: color(24, 38, 66), face2: color(30, 31, 34),
    inactiveTitle: color(0, 0, 0), inactiveTitleText: color(124, 129, 136))
    ## ... and its dark one: black, its cards a dark gray.
  GlossLight* = Theme(
    window: color(206, 212, 220), text: color(34, 36, 40),
    face: color(244, 245, 247), light: color(255, 255, 255),
    shadow: color(150, 157, 168), frame: color(84, 92, 106),
    select: color(30, 112, 228), selectText: color(255, 255, 255),
    gray: color(124, 131, 144), field: color(255, 255, 255),
    fieldText: color(34, 36, 40), scroll: color(214, 219, 226),
    tip: color(255, 255, 244), tipText: color(34, 36, 40),
    line: color(170, 177, 188), edge: color(126, 134, 148), link: color(56, 84, 135),
    hover: color(222, 232, 246), face2: color(250, 251, 252),
    inactiveTitle: color(186, 194, 205), inactiveTitleText: color(90, 98, 112))
    ## For the Gloss look (`uiLook`): a blue-gray window, white glossy faces, a deep blue to
    ## choose with (Gloss draws its bars, its blue parts in the hue of a scheme's highlight).
  GlossDark* = Theme(
    window: color(34, 36, 40), text: color(238, 240, 244),
    face: color(78, 82, 90), light: color(118, 123, 134),
    shadow: color(14, 15, 18), frame: color(0, 0, 0),
    select: color(36, 112, 226), selectText: color(255, 255, 255),
    gray: color(132, 138, 150), field: color(44, 46, 52),
    fieldText: color(238, 240, 244), scroll: color(44, 46, 51),
    tip: color(58, 61, 68), tipText: color(238, 240, 244),
    line: color(72, 76, 84), edge: color(96, 101, 112), link: color(120, 170, 255),
    hover: color(46, 62, 92), face2: color(90, 94, 103),
    inactiveTitle: color(34, 36, 40), inactiveTitleText: color(150, 156, 168))
    ## ... and its dark one: black gloss.
  GlossOnyx* = Theme(
    window: color(11, 11, 13), text: color(242, 242, 245),
    face: color(40, 40, 44), light: color(92, 92, 98),
    shadow: color(5, 5, 7), frame: color(0, 0, 0),
    select: color(214, 34, 54), selectText: color(255, 255, 255),
    gray: color(134, 134, 142), field: color(25, 25, 28),
    fieldText: color(242, 242, 245), scroll: color(30, 30, 34),
    tip: color(44, 44, 48), tipText: color(242, 242, 245),
    line: color(52, 52, 58), edge: color(72, 72, 80), link: color(255, 112, 124),
    hover: color(58, 28, 34), face2: color(52, 52, 58),
    inactiveTitle: color(11, 11, 13), inactiveTitleText: color(150, 150, 158))
    ## A third scheme for Gloss: black, its highlight crimson -- its tab bar a capsule of black
    ## gloss floating over the window, the chosen place lit in the highlight; its buttons pills
    ## of black gloss.
  Cheddar* = Theme(
    window: color(254, 241, 218), text: color(32, 66, 66),
    face: color(249, 201, 130), light: color(253, 228, 186),
    shadow: color(200, 146, 84), frame: color(32, 66, 66),
    select: color(175, 91, 70), selectText: color(255, 255, 255),
    gray: color(150, 112, 80), field: color(255, 250, 240),
    fieldText: color(32, 66, 66), scroll: color(252, 222, 170),
    tip: color(255, 240, 210), tipText: color(32, 66, 66),
    line: color(226, 180, 120), edge: color(175, 91, 70),
    link: color(150, 72, 54), face2: color(252, 214, 160),
    accent: color(32, 66, 66), accentText: color(249, 201, 130))
    ## (0.87) Cheddar faces on cream, an iron-ore red to choose with, a pine-green accent.
  Twilight* = Theme(
    window: color(83, 23, 69), text: color(248, 236, 244),
    face: color(106, 36, 90), light: color(150, 70, 128),
    shadow: color(50, 10, 40), frame: color(20, 2, 16),
    select: color(81, 165, 164), selectText: color(36, 6, 28),
    gray: color(186, 146, 176), field: color(60, 14, 50),
    fieldText: color(248, 236, 244), scroll: color(96, 30, 80),
    tip: color(120, 44, 100), tipText: color(248, 236, 244),
    line: color(140, 70, 120), edge: color(140, 70, 120),
    link: color(120, 206, 204), face2: color(120, 46, 102))
    ## (0.87) A dark scheme in violet carmine, a meadow teal to choose with.
  Tangerine* = Theme(
    window: color(255, 240, 230), text: color(15, 68, 92),
    face: color(255, 186, 146), light: color(255, 222, 200),
    shadow: color(214, 120, 70), frame: color(15, 68, 92),
    select: color(15, 68, 92), selectText: color(255, 255, 255),
    gray: color(150, 100, 80), field: color(255, 252, 248),
    fieldText: color(15, 68, 92), scroll: color(255, 214, 190),
    tip: color(255, 236, 220), tipText: color(15, 68, 92),
    line: color(240, 170, 130), edge: color(200, 100, 50),
    link: color(14, 96, 132), face2: color(255, 206, 176),
    accent: color(255, 132, 73), accentText: color(10, 32, 44))
    ## (0.87) Tangerine faces, sailor-blue text and highlight, a tangerine accent.
  Sage* = Theme(
    window: color(236, 238, 226), text: color(38, 42, 30),
    face: color(176, 184, 152), light: color(214, 220, 198),
    shadow: color(122, 128, 100), frame: color(70, 76, 56),
    select: color(190, 144, 82), selectText: color(28, 22, 10),
    gray: color(112, 118, 96), field: color(250, 251, 246),
    fieldText: color(38, 42, 30), scroll: color(220, 224, 206),
    tip: color(244, 236, 220), tipText: color(38, 42, 30),
    line: color(176, 184, 152), edge: color(122, 128, 100),
    link: color(130, 88, 30), face2: color(198, 204, 178),
    accent: color(98, 106, 78), accentText: color(255, 255, 255))
    ## (0.88) Sage faces on a pale sage window, honey oak to choose with, a deep sage accent.
  WebLight* = Theme(
    window: color(255, 255, 255), text: color(9, 9, 11),
    face: color(244, 244, 245), light: color(255, 255, 255),
    shadow: color(212, 212, 216), frame: color(228, 228, 231),
    select: color(24, 24, 27), selectText: color(250, 250, 250),
    gray: color(113, 113, 122), field: color(255, 255, 255),
    fieldText: color(9, 9, 11), scroll: color(255, 255, 255),
    tip: color(24, 24, 27), tipText: color(250, 250, 250),
    line: color(228, 228, 231), edge: color(228, 228, 231), link: color(24, 24, 27),
    hover: color(244, 244, 245), face2: color(255, 255, 255),
    inactiveTitle: color(255, 255, 255), inactiveTitleText: color(113, 113, 122),
    accent: color(24, 24, 27), accentText: color(250, 250, 250), bad: color(239, 68, 68))
    ## (0.99.44) For the Web look (`uiLook`): shadcn/ui's zinc -- a white page, near-black words and
    ## the button that matters most, zinc-100 for what is quiet, zinc-200 lines (`webTokens`).
  WebDark* = Theme(
    window: color(9, 9, 11), text: color(250, 250, 250),
    face: color(39, 39, 42), light: color(63, 63, 70),
    shadow: color(0, 0, 0), frame: color(39, 39, 42),
    select: color(250, 250, 250), selectText: color(24, 24, 27),
    gray: color(161, 161, 170), field: color(9, 9, 11),
    fieldText: color(250, 250, 250), scroll: color(9, 9, 11),
    tip: color(250, 250, 250), tipText: color(24, 24, 27),
    line: color(39, 39, 42), edge: color(39, 39, 42), link: color(250, 250, 250),
    hover: color(39, 39, 42), face2: color(9, 9, 11),
    inactiveTitle: color(9, 9, 11), inactiveTitleText: color(161, 161, 170),
    accent: color(250, 250, 250), accentText: color(24, 24, 27), bad: color(220, 38, 38))
    ## ... and its dark one: zinc-950, the words and the main button near white.
  LumenLight* = Theme(
    window: color(243, 243, 243), text: color(26, 26, 26),
    face: color(251, 251, 251), light: color(255, 255, 255),
    shadow: color(204, 204, 204), frame: color(204, 204, 204),
    select: color(0, 103, 192), selectText: color(255, 255, 255),
    gray: color(155, 155, 155), field: color(251, 251, 251),
    fieldText: color(26, 26, 26), scroll: color(243, 243, 243),
    tip: color(249, 249, 249), tipText: color(26, 26, 26),
    line: color(229, 229, 229), edge: color(229, 229, 229), link: color(0, 62, 146),
    hover: color(234, 234, 234), face2: color(251, 251, 251),
    inactiveTitle: color(243, 243, 243), inactiveTitleText: color(134, 134, 134),
    accent: color(0, 103, 192), accentText: color(255, 255, 255),
    good: color(15, 123, 15), warn: color(157, 93, 0), bad: color(196, 43, 28), info: color(0, 120, 212),
    goodBack: color(223, 246, 221), warnBack: color(255, 244, 206), badBack: color(253, 231, 233),
    infoBack: color(246, 246, 246))
    ## (0.99.46) For the Lumen look (`uiLook`): Windows 11's light colors as they lie on its page.
  LumenDark* = Theme(
    window: color(32, 32, 32), text: color(255, 255, 255),
    face: color(45, 45, 45), light: color(69, 69, 69),
    shadow: color(0, 0, 0), frame: color(69, 69, 69),
    select: color(76, 194, 255), selectText: color(1, 1, 1),   # (black itself: "a symbol's own ink", line icons')
    gray: color(113, 113, 113), field: color(43, 43, 43),
    fieldText: color(255, 255, 255), scroll: color(32, 32, 32),
    tip: color(44, 44, 44), tipText: color(255, 255, 255),
    line: color(50, 50, 50), edge: color(50, 50, 50), link: color(153, 235, 255),
    hover: color(45, 45, 45), face2: color(43, 43, 43),
    inactiveTitle: color(32, 32, 32), inactiveTitleText: color(150, 150, 150),
    accent: color(76, 194, 255), accentText: color(1, 1, 1),
    good: color(108, 203, 95), warn: color(252, 225, 0), bad: color(255, 153, 164), info: color(76, 194, 255),
    goodBack: color(57, 61, 27), warnBack: color(67, 53, 25), badBack: color(68, 39, 38),
    infoBack: color(39, 39, 39))
    ## ... and its dark ones.
  builtinThemes* = [(name: "Classic", theme: Classic), (name: "Gray", theme: Gray),
                    (name: "Dark", theme: Dark), (name: "OLED Black", theme: Oled),
                    (name: "Ocean", theme: Ocean),
                    (name: "Desert", theme: Desert), (name: "Plum", theme: Plum),
                    (name: "Hot Dog", theme: HotDog), (name: "Paper", theme: Paper),
                    (name: "High Contrast", theme: HighContrast),
                    (name: "High Contrast White", theme: HighContrastWhite),
                    (name: "Midnight", theme: Midnight), (name: "Emerald", theme: Emerald),
                    (name: "Rose", theme: Rose), (name: "Slate", theme: Slate),
                    (name: "Mahogany", theme: Mahogany), (name: "Amber", theme: Amber),
                    (name: "Green Screen", theme: GreenScreen),
                    (name: "Notes", theme: Notes), (name: "Snow", theme: Snow),
                    (name: "Mint", theme: Mint), (name: "Sky", theme: Sky),
                    (name: "Blossom", theme: Blossom), (name: "Lavender", theme: Lavender),
                    (name: "Sunset", theme: Sunset), (name: "Graphite", theme: Graphite),
                    (name: "Dusk", theme: Dusk), (name: "Night Notes", theme: NightNotes),
                    (name: "Glass Light", theme: GlassLight), (name: "Glass Dark", theme: GlassDark),
                    (name: "Gloss Light", theme: GlossLight), (name: "Gloss Dark", theme: GlossDark),
                    (name: "Gloss Onyx", theme: GlossOnyx), (name: "Cheddar", theme: Cheddar),
                    (name: "Twilight", theme: Twilight), (name: "Tangerine", theme: Tangerine),
                    (name: "Sage", theme: Sage),
                    (name: "Harmony Light", theme: HarmonyLight), (name: "Harmony Dark", theme: HarmonyDark),
                    (name: "Web Light", theme: WebLight), (name: "Web Dark", theme: WebDark),
                    (name: "Lumen Light", theme: LumenLight), (name: "Lumen Dark", theme: LumenDark)]
    ## The color schemes that come with the toolkit, by name (new ones go at
    ## the end: settings keep a scheme's number and its name, `keptScheme`).

  DesktopMetrics* = Metrics(pad: 8, gap: 6, ctrlH: 24, editH: 21,
                            itemH: 17, menuH: 21, sbW: 17)
    ## The sizes of Windows 3.1 dialogs (at the default text size: a
    ## 15-pixel line; `fitMetrics` makes them from the text in use).
  TouchMetrics* = Metrics(pad: 8, gap: 8, ctrlH: 34, editH: 32,
                          itemH: 30, menuH: 32, sbW: 22)
    ## The same look with targets a finger can hit (an 18-pixel line).
  LayerBase* = 0         ## the window's content and its bars
  LayerDialog* = 1       ## dialogs (over the content)
  LayerPopup* = 2        ## menus, drop-down lists, calendars (over dialogs)
  LayerTip* = 3          ## tooltips, balloons, the dragged label (over all)

type
  DragInfo* = object
    ## What is being dragged (see `startDrag`).
    active*: bool                ## a drag is going on
    kind*: string                ## what it is ("files"...): targets take kinds they know
    items*: seq[string]          ## the payload (paths, ids...)
    label*: string               ## shown at the pointer
    glyph*: string               ## an icon-font glyph before the label
    source*: Id                  ## the widget it came from
    files*: proc (): seq[string] ## the files it is for other programs, made when it
                                 ## leaves the window (nil: it stays in the window)
    moveFiles*: bool             ## ... and they may move them instead of copying
  DropState* = enum
    ## Where a drag stands for a drop target (`dropTarget`).
    dsNone                       ## no drag of that kind is over the target
    dsOver                       ## it is over the target (draw it highlighted)
    dsDropped                    ## it was dropped on the target this frame

type ControlSizes* = enum
  ## How big the controls are: for a mouse or for fingers.
  csAuto = "Automatic"     ## finger-sized on phones; desktop-sized on tablets and desktops
  csDesktop = "Desktop"    ## Windows 3.1's sizes, for a mouse or a pen (also on tablets)
  csTouch = "Touch"        ## targets a finger can hit, everywhere

type
  KeyboardKind* = enum
    ## The on-screen keyboard a text box asks for on a phone or a tablet (`textKeyboard`).
    kbText, kbNumber, kbDecimal, kbPhone, kbEmail, kbUrl, kbPassword,
    kbCode   ## (0.99.50) letters as they are typed: no suggestions, nothing put right -- code, a
             ## terminal, a serial number
  KeyboardEnter* = enum
    ## What the on-screen keyboard's Enter key says (`textKeyboard`).
    keReturn, keNext, keDone, keSearch, keGo,
    keSend   ## (0.99.43) a message's box: Send -- Android's send action, iOS's Send key
  KeyboardCaps* = enum
    ## (0.99.50) When a phone's keyboard puts its shift on by itself (`textKeyboard`).
    kcAuto,        ## as the box is: at a sentence's start where one writes (several lines, formatted
                   ## text), never elsewhere
    kcNone,
    kcSentences,   ## at a sentence's start
    kcWords,       ## at each word's: a name's
    kcAll          ## every letter: a plate's, a code's

type
  NodeKind* = enum
    ## (0.99.3) What a node of the frame tree is (`frameTree`).
    nkControl = "control", nkPanel = "panel", nkRow = "row", nkGroup = "group",
    nkBar = "bar", nkSheet = "sheet", nkDialog = "dialog", nkView = "view",
    nkWindow = "window"          ## (0.99.4: a window in the window, `openMdiWindow`)
  FrameNode* = object
    ## (0.99.3) A node of the frame tree, made as the frame's code runs: a container -- a panel,
    ## a row, a group, a bar over the page, a bottom sheet, a dialog --, a control in it, a
    ## system view (a video, a web page): where it is, what clips it, its layer, its container.
    id*: Id
    parent*: int32               ## its container's node (-1: the window's)
    kind*: NodeKind
    layer*: int8                 ## the layer it is drawn in (`LayerBase` ..)
    input*: bool                 ## a control that takes presses (`interact`, `takePressIn`)
    whole*: bool                 ## ... a control's whole place, asked after its own parts
    r*: Rect                     ## where it is (a control: what is seen of it)
    clip*: Rect                  ## what its drawing is clipped to
    scroll*: int32               ## a panel: how far its content is scrolled
    ms*: float32                 ## a container: how long its code took (while `frameTimesOn`)
    label*: string               ## a container's name (while `frameTimesOn`: the inspector's)

type Ctx* = object
  ## Everything the toolkit knows about the window and this frame: `ui`.
  ## Apps read a few fields (`w`, `h`, `touch`, `theme`, `mods`...);
  ## widgets use the rest.
  running*: bool                 ## false once the app is ending
  closeAsked, closeCancelled: bool
  frameNo*: int                  ## frames run so far
  w*, h*: int                    ## window size in logical pixels
  devW, devH, zoomWanted: int
  theme*: Theme                  ## the colors in use (set it to change them)
  m*: Metrics                    ## sizes; see `DesktopMetrics`
  metricsSet: bool
  mFitted: Metrics               ## (the sizes the kit gave last: one the app changed since stays)
  bare: bool                     ## (`setBareWindow`)
  captionLeft*: bool             ## the app's own frame loop draws no title bar (no `captionBar`):
                                 ## no room is kept for one
  touch*: bool                   ## a touch screen (phone, tablet): how input works
  sizes*: ControlSizes           ## how big controls are (see `setControlSizes`)
  roomy: bool                    ## a big screen: its shorter side 600 dp or more
  k*: float                      ## sizes are `k` times the 100% design
  density: float                 ## the screen's scale left after `zoom`
  uiScale: int                   ## the user's size, percent (100)
  textScale: int                 ## the user's text size, percent (100)
  baseEm: float                  ## text size at 100%
  paused*: bool                  ## mobile app in the background
  hidden*: bool                  ## desktop window minimized or covered all over:
                                 ## frames and timers go on, nothing is drawn
                                 ## (read less often, as nobody looks)
  safe*: tuple[top, left, bottom, right: int]
    ## margins a notch or system bars cover, in logical pixels (and the
    ## sizing border of the 3.1 frame, `setClassicFrame`)
  layoutSafe: tuple[top, left, bottom, right: int]   # ... the system's alone
  title*: string                 ## the window's title
  ownCaption*: bool              ## the app draws its own title bar (phones; the 3.1 frame)
  captionH*: int                 ## its height (0: none, the system's)
  ownFrame*: bool                ## desktops: the app draws the window's whole frame, as
                                 ## Windows 3.1 did (`setClassicFrame`)
  frameBorder*: int              ## ... its sizing border's width now (0 while maximized)
  unified*: bool                 ## (0.99.47) desktops: the app's own top bar is in the title bar's
                                 ## place (`wfUnified`)
  titleH*: int                   ## ... how high it is now
  titleL*, titleR*: int          ## ... and the room the window's buttons take at its start and its end
  pageY*: int                    ## how far the window's content is scrolled
  pageMax*: int                  ## ... at most
  pageOn*: bool                  ## the content is taller than the window
  pageView*: Rect                ## where the content shows (last frame)
  blockers*: seq[Rect]           ## parts covered by windows over what is drawn now
                                 ## (overlapping windows: `mdiWindow`)
  pageX*: int                    ## how far the content is scrolled sideways
  pageMaxX*: int                 ## ... at most (content wider than the window)
  contentRight: int              # the right end of the widest row this frame
  contentTop: int
  # input of this frame
  mx*, my*: int                  ## the mouse (or finger) in logical pixels
  mouseDown*: bool               ## the left button (or a finger) is down
  pressed*: bool                 ## ... went down this frame
  released*: bool                ## ... was let go this frame
  rpressed*: bool                ## a right click (or a long press, or the menu key) this frame
  rpressAgain: bool              ## (a right click that closed a menu: given again next frame)
  popupBefore: Id                ## (the popup open when the frame began)
  rmouseDown*: bool              ## the right button is held (a drag with it: Alt + right in Photoshop)
  pressUsed*: bool               ## a widget took this frame's press (`takePress`)
  mpressed*: bool                ## the middle button went down this frame
  navBack, navForward: bool      ## the mouse's side buttons this frame
  menuKey*: bool                 ## this frame's right click is the menu key's
  mouseMoved*: bool              ## the mouse moved this frame
  active31*: bool                ## the window has the keyboard focus
  clicks*: int                   ## 1 a click, 2 a double click... (this frame's press)
  wheel*: int                    ## wheel notches this frame (> 0: up / away);
                                 ## with Shift held, sideways (> 0: to the left)
  wheelX*: int                   ## sideways notches this frame (> 0: to the right)
                                 ## -- a tilted wheel, a touch pad, macOS's Shift +
                                 ## the wheel -- also in `wheel` as Shift + the
                                 ## wheel, the way Windows and X11 send that
  wheelPx*, wheelPxX*: float     ## (0.99.48) how far a touch pad's fingers went this frame, in
                                 ## pixels (> 0: up; > 0: to the right): a view follows them
                                 ## exactly. 0 for a wheel; `wheel` counts their notches too
  wheelEnd*: bool                ## (they left the pad: the view they moved glides on)
  wheelUsed*: bool               ## a widget scrolled with them already
  doubleClick*: bool             ## a list/edit/grid got a double click
  doubleClickId*: Id             ## ... namely this one
  # touch gestures
  pressAt, pressX, pressY: int
  longFired, panning, backPending: bool
  lift, lifted: bool           # a held finger moved: a touch drag starts
  longX, longY: int
  holdId: Id                     # (0.99.53: the control a finger has held half a second: `interact`'s `holdToo`)
  holdNew: bool                  # (... since this frame)
  byBack, byBackNow: bool        ## the close request came from Back
  hovering: bool                 ## a mouse (not a finger) is over the window
  fingerDown: bool               ## the press now is a finger's (drags scroll)
  dragsActive*: bool             ## the pressed widget wants drags itself
  dragBy: Id                     # (0.99.52: the control a finger is on, dragged one way only, till it is seen
  dragWay: DragWay               #  which way it goes: `dragsAlong`)
  panX*, panY*: int              ## pixels a finger dragged content this frame
  panFrom*: Point                ## where that drag began
  panUsed*: bool                 ## a widget scrolled with it already
  panOwner*: uint32              ## the scroller this gesture is with (0: none yet)
  panAlong*: int8                ## its axis, from its first move: 1 sideways, 2 up and down
  panHanded: bool                # the owner reached its end this frame: the rest to one around it
  panOwnerSeen: int              # the frame the owner was last drawn in
  rawMx, rawMy: int              # (the pointer where the system put it: before a finger's press
                                 # was moved onto the small control beside it)
  partX, partY: float            # (0.99.59: ... and how far into that unit, 0 .. 1: a finger's way is the
                                 # screen's own pixels, `panAxis`)
  pressPartX, pressPartY: float  # (where it was pressed)
  snapOn: bool                   # (this finger's gesture was moved so: by snapX, snapY)
  snapX, snapY: int
  targets, targetsNow: seq[tuple[r: Rect; small: bool]]
                                 # (the controls drawn last frame, clipped: where a finger may press)
  tree, treeNow: seq[FrameNode]  # (0.99.3: the frame tree -- the last frame's, this one's)
  treeOpen: seq[int32]           # (the containers open now: their nodes)
  treeAt: seq[MonoTime]          # (... when each began: `frameTimesOn`)
  treeGap: seq[tuple[last: MonoTime; prev: int32; most: float32; after, before: int32]]
                                 # (0.99.17: ... the longest stretch of its own code so far: from
                                 # its node `after` to `before`, -1 its start or end)
  stretches: seq[tuple[node: int32; ms: float32; after, before: int32]]
                                 # (... each closed container's, while the profiler is on)
  memoMarkN: int                 # (0.99.20: how many of `memoMarks` this frame -- their room kept)
  memoMarks: seq[string]         # (0.99.18: the memos drawn as kept, by key -- a stretch's ends
                                 # when no control was made between them: -2 - their place)
  treeHash, treeHashNow: Hash    # (the tree's shape and places: the same as the frame before?)
  treeSame: bool
  pressTarget: tuple[id: Id; r: Rect; on: bool]
                                 # (this frame's press is the control's drawn on top there last frame)
  pressTargetSeen: bool          # (... and it was drawn this frame too)
  pressAgain: tuple[on, released: bool]
                                 # (a press whose control was not drawn again: given next frame to
                                 # whichever takes it first, as before 0.99.3)
  key*: KeyCode                  ## the key pressed this frame (KeyNone: none)
  mods*: set[Modifier]           ## Ctrl, Alt, Shift held now
  keyUp*: KeyCode                ## the key let go this frame
  keysHeld*: set[KeyCode]        ## the keys down now, pressed and not yet let go (a game's:
                                 ## `retroui/game.held`); none once the window loses the focus
  modKey*: ModKey                ## (0.99.62) Shift, Ctrl, Alt or the Windows key itself pressed this frame,
                                 ## left or right (modNone: none): `key` says nothing of it
  modKeyUp*: ModKey              ## (0.99.62) ... let go this frame
  modKeysHeld*: set[ModKey]      ## (0.99.62) ... those down now; none once the window loses the focus
  keyUsed*: bool                 ## a widget handled `key` already
  typed*: string                 ## the text typed this frame (UTF-8)
  mnemonic*: char                ## Alt + this letter was pressed ('\0': none)
  textOff: bool                  # (a shortcut's key is down: the letter that comes with it is not text.
                                 # 0.99.49: text taken unless one is -- before, none was until a first
                                 # key: a phone's keyboard, an input method, an emoji panel type with none)
  composing*: string             ## what the system's input method composes now (a
                                 ## text box with the focus shows it at its caret)
  composeCaret*: int             ## ... and the caret in it (bytes)
  now*: int                      ## the time of this frame, in milliseconds
  nowFine*: float                ## (0.99.63) ... with parts of one, and even from frame to frame: for what moves a few pixels
                                 ## in each (at 144 Hz a frame is 6.94 ms, 6 or 7 by `now`)
  dt*: float                     ## seconds since the last frame (0 on the first; at most 0.25, so
                                 ## a pause doesn't make what moves jump): an animation of the app's
                                 ## own goes `speed * ui.dt` a frame (0.87)
  lastFrameAt: int               ## (the last frame's `now`, for `dt`)
  force: bool
  # interaction
  hot*: Id                       ## the widget under the mouse
  active*: Id                    ## the widget being pressed (or dragged)
  focus*: Id                     ## the widget with the keyboard focus
  prevHot: Id
  hoverSince: int
  lastId*: Id                    ## the widget drawn last (for `tooltip`, `contextMenu`...)
  lastRect*: Rect                ## ... and where it was
  focusRect*: Rect               ## where the focused widget was drawn
  seeRect: Rect                  # a screen reader asked to see this (its control's place)
  seeAt: int                     # ... in this frame
  focusMoved*: int               ## frame the keyboard last moved focus
  focusByKeys*: bool             ## the focus came from the keyboard (Tab, arrows), not a click
  focusCues*: bool               ## the keyboard is moving about (Tab, the arrows): the focused
                                 ## control wears the focus ring, until the mouse is pressed
  ringRect, ringClip: Rect       # (the focused control this frame, and what it was clipped to)
  ringLayer, ringAt: int         # (... its layer, and the frame it was drawn in)
  tabOrder: seq[Id]
  stopsBefore: seq[Id]           # the last frame's stops of Tab
  stopArea: seq[Id]              # each stop's area (F6), beside `tabOrder`
  stopIndex: seq[int16]          # each stop's `tabIndex` (0: none), beside `tabOrder`
  nextTabIndex: int              # the next stop's (`tabIndex`)
  anyTabIndex: bool              # ... some stop has one this frame
  notFirst: seq[Id]              # stops the focus does not start at (a tool bar's)
  areaNow: Id                    # the area being drawn (0: the window's own)
  areaStack: seq[Id]
  menuFirst: Id                  # the menu bar's first menu, this frame (F6 reaches it)
  areaWanted: int                # F6 from an open menu: the first (1) or last (-1) area next
  focusSeen: bool                ## the focused widget answered this frame (a stop of Tab
                                 ## or not: a list that takes keys but no Tab)
  focusGrayed: bool              # the focused widget drawn this frame, but grayed (0.94)
  takesEnter*, prevTakesEnter*: bool  ## the focused widget uses Enter itself (no default button)
  takesText*, prevTakesText: bool     ## the focused widget takes typing (keyboard on phones)
  keyboard*, prevKeyboard: KeyboardKind     ## ... the keyboard it asks for (`textKeyboard`)
  keyboardEnter*, prevKeyboardEnter: KeyboardEnter   ## ... and what its Enter key says
  keyboardCaps*, prevKeyboardCaps: KeyboardCaps     ## ... and when its shift goes on by itself
  nextKeyboard*: tuple[kind: KeyboardKind; enter: KeyboardEnter; set: bool; caps: KeyboardCaps]
                                 ## (`textKeyboard`: what the next text box asks for)
  editsText*, prevEditsText: bool     ## ... and is a text box: the arrows move its caret
  focusWanted: bool
  textFocusWanted*: bool         ## the next text box takes the focus (`focusFirstText`)
  textFocusInDialog*: bool       ## ... the next one in a dialog
  textFocusId*: Id               ## (0.99.63) ... the box that took it, while it may still lose it to the app's own first frames
  textFocusAt: int               # (... when it was asked for)
  turnAngle, turnSum: float      # (two fingers: the line between them as last seen, how far it turned in all)
  turnFrom: float                # (... the slack taken off it, once it turned on purpose: 0 not yet)
  textFocusAgain: bool           # (... asked for once more by the kit)
  wakeAt*: int                   ## when to run a frame without input (see `wakeIn`)
  redrawNow*: bool               ## run another frame right away: read and set it as `ui.redraw`
  redrawCount, lastPresent: int
  inputOnly: bool                # this frame's redraw is only the one after an input
  spaceDown*: bool               ## Space is holding a button down
  # ids
  idStack: seq[uint32]
  occ: seq[tuple[k, gen: uint32; n: uint16]]     # (0.99.53: as many places as a frame's ids need, a power of two)
  occN: int                      # (... taken this frame)
  gen: uint32
  # layout
  frames: seq[LFrame]
  lastFault*: string             ## the last fault `guarded` caught ("": none since it was shown)
  rtl*: bool                     ## the interface mirrored, right to left (an Arabic one: `setUiLanguage`)
  pen*: bool                     ## the pointer is a pen (a stylus), and these say how it is held:
  pressure*: float               ## ... how hard it presses (0 .. 1; 1 for a mouse or a finger)
  pinch*: float                  ## two fingers this frame: how much nearer or further apart
                                 ## (1: not at all; 2: twice as far) -- zoom by it, round
  pinchX*, pinchY*: int          ## ... their middle
  panDX*, panDY*: float          ## ... how far their middle moved (logical pixels)
  turn*: float                   ## (0.99.63) ... how far they have turned since they came down, in radians, clockwise: 0 until
                                 ## they turned on purpose (`TurnSlack` taken off, so nothing jumps), for a picture or a map
                                 ## turned with two fingers -- its angle when the pinch began, and this added to it
  pinchFrom*: Point              ## (0.99.62) ... where their middle was as they came down (`pinchIn`)
  gesturing*: bool               ## two fingers are down (a pinch or a two-finger drag)
  fingers*: array[2, tuple[x, y: float]]   ## (0.99.62) ... and where each is, the one that came down first before the
                                 ## other (logical pixels; while `gesturing`, and in the frame they are lifted): for
                                 ## what follows the fingers themselves -- a page's touches, two things dragged at once
  tilt*: float                   ## ... how far it leans (0 upright .. 1 lying flat)
  azimuth*: float                ## ... which way it leans (radians, 0 to the right, clockwise)
  twist*: float                  ## ... turned on its own axis (degrees, where the pen says)
  eraser*: bool                  ## ... its eraser end is down
  penButton*: int                ## (0.99.54) ... the button on its side held: 1 the first, 2 the other, 0 none
  barY*: int                     ## where the content starts under the bars at the top
  bottom*: int                   ## where it ends above the bars at the bottom
  floatInset*: int               ## the room at its foot that glass floating over the content
                                 ## covers (Glass's floating tab bar, `glassEffect`): the page and
                                 ## the panels that reach it scroll that much further
  floatTaken*: bool              ## ... a panel down to the foot took it this frame (the page,
                                 ## then as tall as the window, doesn't scroll for it)
  prevBottom*: int               ## ... last frame
  winX*, winY*: int              ## the window's top left: 0, 0, but a `windowBox`
                                 ## moves it to its box (its bars, dialogs, menus)
  inertDepth*: int               ## > 0 inside `inert`: what is drawn takes no input
  measuring*: bool               ## `placed` is kept (a designer asks where widgets went)
  placed*: Rect                  ## ... the cells laid out since it was cleared
  # layers
  inputLayer*: int               ## the layer that gets the input (the top one open)
  popup*: Id                     ## the open menu or drop-down (0: none)
  popupRect*, popupRectNow*, popupOwner*: Rect  ## where it is (last frame, now) and what opened it
  popupHi*: int                  ## its highlighted item
  menuOpen*: bool                ## the open popup belongs to the menu bar
  dialogTop*: Id                 ## the dialog on top (last frame; 0: none)
  dialogTopNow*: Id              ## ... this frame
  curDialog*: Id                 ## the dialog being drawn now
  focusBefore: seq[tuple[dialog, focus: Id]]  # (what had the keys in the window (0) and in each dialog under the top one)
  tip*: string                   ## the tooltip of the widget under the mouse
  keyTip*: string                ## ... of the widget the keys brought the focus to (0.94)
  keyTipRect*: Rect              ## ... and where that widget is
  tipKey, prevTipKey: uint32
  cursor*: CursorKind            ## mouse pointer wanted this frame
  shownCursor: CursorKind
  popupRect2Now*: Rect           ## an open submenu
  popupOpened*: bool             ## a menu opened this frame after it was drawn (F10, Alt): kept
  altTapped*: bool               ## Alt pressed and let go alone: the menu bar, as on Windows
  altArmed: bool                 # (Alt is down, nothing else pressed since)
  overlay*, overlayNow*: Rect    ## a drop-down drawn by a widget itself
  overlayLayer*, overlayLayerNow*: int  ## ... the layer that widget is on
  overlayOwner*: bool            ## that widget is handling its drop-down
  drag*: DragInfo                ## what is being dragged
  dragDropping: bool             ## ... and it was let go this frame
  dragClaimed: bool              ## ... and a target took it
  dragOver: bool                 ## ... a target is under it this frame
  states: Table[Id, WState]

var ui*: Ctx
  ## The UI's state for this frame: the window's size (`ui.w`, `ui.h`), the
  ## pointer and keys (`ui.mx`, `ui.my`, `ui.key`, `ui.mods`), the theme,
  ## the time (`ui.now`)... Read it in an app; the kit writes it.

# ---- why a frame runs ---------------------------------------------------------------------------
#
# An app at rest runs no frames; one that does, the inspector (F12,
# RETRO_INSPECT) says why: the input it took, or where the frame before
# asked for it -- the line of its `ui.redraw = true` or of its `wakeIn`.
# Nothing is noted unless `whyFrames` (the inspector) is on.

type FrameSite* = tuple[file: string; line: int]
  ## A line of the program: where a frame was asked for.

var
  whyFrames*: bool
    ## Note who asks for frames (the inspector does): `frameCause`.
  redrawSite*: FrameSite             ## the last `ui.redraw = true` (while `whyFrames`)
  wakeSite*: FrameSite               ## the `wakeIn` that set the next timer (while `whyFrames`)
  wakeWhat*: string                  ## ... what asked, when a control said (`wakeInShown`'s `what`)
  wakeRect*: Rect                    ## ... where it is drawn
  frameEvents*: int                  ## the input events this frame took
  frameCause*: string                ## why this frame ran (while `whyFrames`)

template redraw*(u: Ctx): bool = u.redrawNow
  ## Another frame is wanted right away (something changed).

template `redraw=`*(u: var Ctx; v: bool) =
  ## Ask for another frame right away (`ui.redraw = true`), or not; while
  ## the inspector looks, where it was asked is noted (`redrawSite`).
  u.redrawNow = v
  if whyFrames and u.redrawNow:
    const at = instantiationInfo(-1)
    redrawSite = (at.filename, at.line)

ui.theme = when defined(android) or defined(ios): GlassLight else: Classic
  # (a phone's or a tablet's app in Gloss's own colors, a computer's in 3.1's: `uiLook`)
ui.m = DesktopMetrics
ui.k = 1
ui.density = 1
ui.uiScale = 100
ui.textScale = 100

template Pad*: int = ui.m.pad
  ## Window and group padding (`Metrics.pad`).
template CardPad*: int = (if ui.bare: dp(8) else: ui.m.pad)
  ## (0.99.9) The room inside a sheet, a dialog or an alert: `Pad`, but in a bare window too
  ## (`setBareWindow` makes `Pad` 0 for the window's content, not for the kit's own cards).
template Gap*: int = ui.m.gap
  ## Space between widgets (`Metrics.gap`).
template CtrlH*: int = ui.m.ctrlH
  ## A push button's height (`Metrics.ctrlH`).
template EditH*: int = ui.m.editH
  ## An edit or combo box's height (`Metrics.editH`).
template ItemH*: int = ui.m.itemH
  ## A list or menu item's height (`Metrics.itemH`).
template MenuH*: int = ui.m.menuH
  ## The menu bar's height (`Metrics.menuH`).
template SbW*: int = ui.m.sbW
  ## A scroll bar's thickness (`Metrics.sbW`).

proc setMetrics*(m: Metrics) =
  ## Use your own sizes (bigger items, wider scroll bars...).
  ui.m = m
  ui.metricsSet = true

proc fitMetrics()

proc setBareWindow*(on = true) =
  ## A bare window (true) or the usual one (false), at any time: no title bar of the kit's --
  ## a phone's, the 3.1 frame's, none kept for one --, no padding round the content (`Pad` 0),
  ## and `remainingH` the height that is truly left, however little: for a widget-like app, a
  ## floating window, a picture or a canvas that fills the window. The system's own title bar,
  ## where it draws one, stays (`setClassicFrame`). `bareWindow` says which.
  if ui.bare == on: return
  let was = ui.m.pad
  ui.bare = on
  fitMetrics()
  if ui.frames.len == 1:
    # (0.99.49: first in the app's block, nothing drawn in this frame yet: laid with the new edges, not
    # drawn once with the old ones -- the website's words stood 7 points off for a moment)
    let f = addr ui.frames[0]
    let x = ui.safe.left - ui.pageX
    let y = ui.safe.top + ui.captionH - ui.pageY
    if f.cx == x + was and f.cy == y + was and f.bottom == y + was and f.x == x + was:
      let pad = ui.m.pad
      f.x = x + pad
      f.cx = f.x
      f.y = y + pad
      f.cy = f.y
      f.bottom = f.y
      f.w = max(10, f.w + 2 * was - 2 * pad)
      ui.contentTop += pad - was
  ui.redraw = true

proc bareWindow*(): bool = ui.bare
  ## The window is bare now (`setBareWindow`).

proc dp*(v: int): int =
  ## `v` design pixels in logical pixels: sizes follow the screen's density
  ## and the user's UI size (`setUiScale`). 1 stays 1.
  if v <= 1 and v >= -1: v
  else: int(round(float(v) * ui.k))

proc dpf*(v: float): float = v * ui.k
  ## `dp` for fractions: `v` design pixels in logical pixels, not rounded.

proc glossLook*(): bool {.inline.}
proc phoneLook*(): bool {.inline.}
proc fingerLook(): bool {.inline.}

proc smallTargets*(): seq[Rect] =
  ## On a touch screen, the controls in view last frame smaller than a finger (44 points across)
  ## -- what a phone's layout is checked for (0.97); a press just beside one is still its.
  for t in ui.targets:
    if t.small: result.add t.r

proc fingers*(): bool {.inline.} =
  ## Controls are finger-sized: on a phone (automatic sizes), or always
  ## (`csTouch`). An Android or iOS tablet has them in every look but
  ## Classic (0.99.47: the Web and Lumen looks too), which keeps Windows
  ## 3.1's sizes there unless the user asks: the screen holds a desktop
  ## app's layout. A desktop's touch screen has a desktop's sizes.
  case ui.sizes
  of csTouch: true
  of csDesktop: false
  of csAuto: ui.touch and (not ui.roomy or (defined(android) or defined(ios)) and fingerLook())

const
  DesktopTextEm* = 12.0
    ## The UI's text size at 100 % on desktops and tablets, logical pixels
    ## per em (a 15-pixel line).
  TouchTextEm* = 15.0
    ## The UI's text size at 100 % with finger-sized controls (phones).
  TouchTarget* = 44
    ## The least a finger hits, in design pixels (iOS's 44 points; Android asks 48 dp): a press
    ## this near a smaller control is its.
  TouchSlop* = 8
    ## How far a finger moves, in design pixels, before its press is a drag (Android's touch slop).

var glassRoomy = false ## (0.99.46: the Glass look on: Apple's sizes, with a finger)

proc smallText*(k: float): float32 =
  ## A size for small words -- a badge, a tab bar's labels, a chart's axis --: `k` times the
  ## text's, but never under the least that reads: 10 points on a desktop, 11 with a finger
  ## (Apple's least, the kit's text at 12 and 15), 0.95. For `style(size = ...)`.
  float32(max(k, if fingers(): 11.0 / (if glassRoomy: 17.0 else: TouchTextEm) else: 10.0 / DesktopTextEm))

var webRoomy = false   ## (the Web look on: its controls' sizes in `fitMetrics`)
var lumenRoomy = false ## (0.99.46: the Lumen look on: Windows 11's sizes)
const LumenTextEm = 14.0   ## (its text at 100 %: WinUI's Body)
const
  GlassTextEm* = 17.0    ## (0.99.46) The Glass look's text at 100 % with a finger: iOS's Body.
  GlassMargin* = 16      ## (0.99.46) ... and what it keeps either side of the page, iOS's.

proc fitMetrics() =
  ## Every size from the text size: a bigger font makes bigger controls.
  let em = (if ui.baseEm > 0: ui.baseEm
            elif fingers(): (if glassRoomy: GlassTextEm else: TouchTextEm)
            elif lumenRoomy: LumenTextEm else: DesktopTextEm) * ui.k * float(ui.textScale) / 100
  setTextSize(em)
  if ui.metricsSet:
    if ui.bare: ui.m.pad = 0
    return
  let L = FontH
  var m =
    if fingers() and glassRoomy:
      # (0.99.46, iOS's: 16 either side of the page, a button 34 high, a field 42, a list's row 44,
      # a menu's 42 -- higher only where the text is)
      Metrics(pad: dp(GlassMargin), gap: dp(8), ctrlH: max(dp(34), L + dp(12)), editH: max(dp(42), L + dp(14)),
              itemH: max(dp(44), L + dp(16)), menuH: max(dp(42), L + dp(16)), sbW: dp(22))
    elif fingers():
      Metrics(pad: dp(8), gap: dp(8), ctrlH: L + dp(16), editH: L + dp(14),
              itemH: L + dp(12), menuH: L + dp(14), sbW: dp(22))
    elif lumenRoomy:
      # (0.99.46, WinUI's: a button and a text box 32 high, a list's row 40, a menu bar 40, 16
      # round the page and 8 between -- higher only where the text is)
      Metrics(pad: dp(16), gap: dp(8), ctrlH: max(dp(32), L + dp(11)), editH: max(dp(32), L + dp(11)),
              itemH: max(dp(40), L + dp(16)), menuH: max(dp(40), L + dp(16)), sbW: dp(12))
    elif webRoomy:
      # (0.99.44: the Web look roomier, as a web page's controls are -- a button 36 high at 14
      # points, a field 34, a row 28)
      Metrics(pad: dp(12), gap: dp(8), ctrlH: L + dp(14), editH: L + dp(12),
              itemH: max(L + dp(8), dp(26)), menuH: L + dp(10), sbW: dp(14))
    else:
      # (a list's row 20 at 100 % at the least, whatever the font's line: the least a pointer's
      # target is on a desktop, Apple's -- 18 before 0.95)
      Metrics(pad: dp(8), gap: dp(6), ctrlH: L + dp(9), editH: L + dp(6),
              itemH: max(L + dp(4), dp(20)), menuH: L + dp(6), sbW: dp(17))
  if ui.bare: m.pad = 0
  # (a size the app changed itself -- `ui.m.pad = 0` -- stays as it set it: a new window
  # size, a new text size give the others anew)
  let was = ui.mFitted
  ui.mFitted = m
  template keep(field: untyped) =
    if ui.m.field != was.field and was != Metrics(): m.field = ui.m.field
  keep(pad)
  keep(gap)
  keep(ctrlH)
  keep(editH)
  keep(itemH)
  keep(menuH)
  keep(sbW)
  if ui.bare: m.pad = 0
  ui.m = m

# ---- ids --------------------------------------------------------------------

proc fnv*(s: string; h = 2166136261'u32): uint32 =
  ## A 32-bit FNV-1a hash of `s` (widget ids are made from them).
  result = h
  for c in s:
    result = (result xor ord(c).uint32) * 16777619'u32

proc fnv*(n: int; h = 2166136261'u32): uint32 =
  ## (0.99.5) `fnv($n, h)` -- the same hash -- without making the number a string: an id made
  ## of a number allocates nothing a frame.
  var d: array[20, char]
  var i = d.len
  var u = if n < 0: uint64(not n) + 1 else: uint64(n)
  while true:
    dec i
    d[i] = char(ord('0') + int(u mod 10))
    u = u div 10
    if u == 0: break
  result = h
  if n < 0: result = (result xor uint32(ord('-'))) * 16777619'u32
  for k in i ..< d.len: result = (result xor uint32(ord(d[k]))) * 16777619'u32

static:
  doAssert fnv(-305, 7) == fnv("-305", 7) and fnv(0) == fnv("0") and fnv(int.low) == fnv($int.low) and
           fnv(12345678) == fnv("12345678")

proc mixId*(a, b: uint32): uint32 {.inline.} =
  ## Two ids (or hashes) mixed into one.
  var h = (a xor (b + 0x9e3779b9'u32 + (a shl 6) + (a shr 2)))
  h = h xor (h shr 15)
  h * 0x2c1b3c6d'u32

proc idScope*(): uint32 {.inline.} =
  ## (0.99.27) The id scope the code is in now (`withId`, a panel's...): 0 at the top -- for a
  ## control's own cache kept apart per place, as its id would be.
  if ui.idStack.len > 0: ui.idStack[^1] else: 0

var memoKeys: seq[uint32]      # (the ids' keys made while a `memo` records: made again when it replays)
var memoIds: seq[Id]           # (... and the ids they gave)
var memoRecording = 0

proc idFromKey(h0: uint32): Id

proc makeId*(seed: uint32): Id =
  ## A widget id: `seed` within the current id scope, plus how many times
  ## the same seed was already used this frame (two "OK" buttons differ).
  let h0 = mixId(seed, if ui.idStack.len > 0: ui.idStack[^1] else: 0)
  result = idFromKey(h0)
  if memoRecording > 0:
    memoKeys.add h0
    memoIds.add result

proc moreIds() =
  ## (the frame's ids in twice as many places. They were 512 for good: past them two controls of one name had one id,
  ## and each id of a page of 3,000 rows was looked for in all 512 -- a sixth of the frame)
  let was = move ui.occ
  ui.occ = newSeq[tuple[k, gen: uint32; n: uint16]](max(512, 2 * was.len))
  let last = ui.occ.high
  for e in was:
    if e.gen != ui.gen or e.n == 0: continue
    var slot = int(e.k and uint32(last))
    while ui.occ[slot].n != 0: slot = (slot + 1) and last
    ui.occ[slot] = e

proc idFromKey(h0: uint32): Id =
  var h = h0
  if ui.occN * 4 >= ui.occ.len * 3: moreIds()
  let last = ui.occ.high
  var slot = int(h and uint32(last))
  while true:
    let e = addr ui.occ[slot]
    if e.gen != ui.gen or e.n == 0:
      e[] = (h, ui.gen, 1'u16)
      inc ui.occN
      break
    if e.k == h:
      inc e.n
      h = mixId(h, e.n.uint32)
      break
    slot = (slot + 1) and last
  result = if h == 0: 1 else: h

proc peekId*(seed: uint32): Id =
  ## The id `makeId(seed)` would give now, without taking it (the widget
  ## drawn next with this seed gets it).
  var h = mixId(seed, if ui.idStack.len > 0: ui.idStack[^1] else: 0)
  if ui.occ.len == 0: moreIds()
  let last = ui.occ.high
  var slot = int(h and uint32(last))
  while slot <= last:
    if ui.occ[slot].gen != ui.gen or ui.occ[slot].n == 0: break
    if ui.occ[slot].k == h:
      h = mixId(h, uint32(ui.occ[slot].n + 1))
      break
    slot = (slot + 1) and last
  if h == 0: 1 else: h

proc firstId*(seed: uint32): Id =
  ## The id the first widget of `seed` gets in the current id scope, every frame -- before it is
  ## drawn or after (0.99: a panel's scroll read from outside it, `panelScrollOf`).
  let h = mixId(seed, if ui.idStack.len > 0: ui.idStack[^1] else: 0)
  if h == 0: 1 else: h

proc idOf*(label: string): Id = makeId(fnv(label))
  ## Id of a widget by its label (the same label twice in a frame: two ids).
proc idOfLabel*(kind, label: string; more = ""): Id = makeId(fnv(more, fnv(label, fnv(kind))))
  ## `idOf(kind & label & more)` -- the same id -- without making that
  ## string: a widget whose id is its kind and label ("tool:", a tip) takes
  ## no memory for it every frame.

var
  keptTexts: Table[Hash, ref string]
    # (0.99.33: each text in a place of its own -- the table grown by a second `keptText` of one
    # call moved the first's, still given: a use after free, AddressSanitizer's on RetroBoard)
  keptWaiting: seq[Hash]      # (the keys whose text is being made: one in another's, a stack)
  keptLast: ptr string        # (the text just found or made: `keptAt` gives it)

proc keptSite(file: string; line, column: int): Hash =
  ## (`keptText`'s: its place in the code, at compile time)
  hash(file) !& hash(line) !& hash(column)

proc keptHas(key: Hash): bool =
  ## (`keptText`'s: whether the text of `key` is kept -- then it is the one `keptAt` gives; if not,
  ## `keptPut` keeps what is made for it)
  keptTexts.withValue(key, v):
    keptLast = addr v[][]
    return true
  keptWaiting.add key

proc keptPut(s: sink string): bool =
  ## (`keptText`'s: the text made, kept for the last key that waits for one)
  let k = keptWaiting.pop()
  let r = new string
  r[] = s
  keptTexts[k] = r
  keptLast = addr r[]
  true

proc keptAt(found: bool): lent string =
  ## (`keptText`'s: the text found or made -- given as it is kept, not a copy of it)
  keptLast[]

template keptText*(key: typed; body: untyped): untyped =
  ## (0.99.20) Text made once for `key` at this place in the code, then kept: `body` is made the
  ## first time this place asks with this `key` -- any value `hash` takes: an enum, a number, a
  ## string; several as `hashOf(a) !& hashOf(b)` (a tuple of texts would copy them) -- and never again. A label, a tooltip or a key built from a value
  ## each frame makes a new string each frame; given this way, a frame at rest makes none:
  ##
  ## .. code-block:: nim
  ##   for c in Colors:
  ##     if swatch(keptText(c, "col" & $c), tip = keptText(c, "Color: " & $c)): ...
  ##
  ## Give it as an argument (a `let` of it, or a branch of an `if` that gives a text, copies it).
  ## The texts stay for the program's life: key it by what the text is made of, not by what
  ## changes without end (a clock's seconds).
  # (one expression, no block or names of its own: a block's value is a copy of the text -- an
  # allocation each call --, and names of two in one call met in the C code)
  keptAt(keptHas(!$(static(keptSite(instantiationInfo(-1, true).filename,
                                    instantiationInfo(-1, true).line,
                                    instantiationInfo(-1, true).column)) !& hashOf(key))) or
         keptPut(body))

type Decimal* = object
  ## (0.99.37) A number `joinText` writes with `places` digits after the point: `decimal(v, 1)`.
  v: float
  places: int

proc decimal*(v: float; places = 1): Decimal =
  ## (0.99.37) `v` written by `joinText` with `places` digits after the point (0 to 9), rounded:
  ## `joinText("Speed ", decimal(kmh, 1), " km/h")` -- "Speed 42.5 km/h".
  Decimal(v: v, places: clamp(places, 0, 9))

type Padded* = object
  ## (0.99.38) A whole number `joinText` writes with zeros before it to `width` digits: `padded(m, 2)`.
  v: int
  width: int

proc padded*(v: int; width = 2): Padded =
  ## (0.99.38) `v` written by `joinText` at least `width` digits wide, zeros before it (a clock's
  ## minutes, a stopwatch's hundredths): `joinText(padded(m), ":", padded(s))` -- "07:05".
  Padded(v: v, width: clamp(width, 1, 20))

var
  joinTexts {.threadvar.}: array[32, string]
  joinAt {.threadvar.}: int

proc joinStart(): var string =
  ## (`joinText`'s: the next of its texts, emptied -- the room it grew to kept)
  joinAt = (joinAt + 1) and 31
  joinTexts[joinAt].setLen(0)
  joinTexts[joinAt]

proc joinPart(s: var string; x: string): var string = (s.add x; s)
proc joinPart(s: var string; x: cstring): var string = (s.add x; s)
proc joinPart(s: var string; x: char): var string = (s.add x; s)
proc joinPart(s: var string; x: bool): var string = (s.add(if x: "true" else: "false"); s)
proc joinPart(s: var string; x: SomeInteger): var string =
  when x is SomeUnsignedInt: s.addInt uint64(x) else: s.addInt int64(x)
  s
proc joinPart(s: var string; x: SomeFloat): var string = (s.addFloat float(x); s)
proc joinPart[T](s: var string; x: T): var string = (s.add $x; s)

proc joinPart(s: var string; x: Decimal): var string =
  var m = 1'i64
  for _ in 0 ..< x.places: m *= 10
  if x.v != x.v or abs(x.v) * float(m) >= 9.0e18:
    s.addFloat x.v                      # (not a number, infinite, too big: as `$` writes it)
    return s
  let n = int64(round(abs(x.v) * float(m)))
  if x.v < 0 and n > 0: s.add '-'
  s.addInt n div m
  if x.places > 0:
    s.add '.'
    let f = n mod m
    var d = m div 10
    while d > 1 and f < d:
      s.add '0'
      d = d div 10
    s.addInt f
  s

proc joinPart(s: var string; x: Padded): var string =
  if x.v < 0: s.add '-'
  let a = if x.v < 0: -x.v else: x.v
  var d = 1
  var m = 10
  while m <= a and d < 20:
    inc d
    if m > high(int) div 10: break
    m *= 10
  for _ in d ..< x.width: s.add '0'
  s.addInt a
  s

proc joinDone(s: var string): lent string = s

macro joinText*(parts: varargs[untyped]): untyped =
  ## (0.99.37, CPUI's) A text joined from its parts -- texts, characters, numbers, `decimal(v, n)`,
  ## `padded(v, width)` (0.99.38), anything `$` takes -- into one of 32 the kit keeps and uses in
  ## turn: a label of a value that changes each frame without a new string each frame.
  ##
  ## .. code-block:: nim
  ##   label joinText("Frame ", n, " -- ", decimal(ms, 1), " ms")
  ##
  ## Give it as an argument; kept, it is a copy (`let s = joinText(...)`). The kit starts from the
  ## first of its 32 each frame, so a frame's calls reuse the room they grew to; the 33rd of a frame
  ## writes over the first. A text the same for a long time, or one an app keeps: `keptText`.
  result = newCall(bindSym"joinStart")
  for p in parts: result = newCall(bindSym"joinPart", result, p)
  result = newCall(bindSym"joinDone", result)

const idCheck = not defined(release) and not defined(danger) and not defined(js) and
                not defined(vcc) and not defined(retroNoIdCheck)
  ## (0.99.42) A debug build looks at where each bound widget's variable is.

const stackIds = not defined(js) and not defined(vcc) and not defined(wasm)
  ## (0.99.43) Where the frame's stack begins is known -- a widget bound to a variable made in the
  ## frame given an id by its place among the others, in every build.

when stackIds:
  var frameStackTop {.threadvar.}: uint   # (the frame's code's stack begins under it)

  template stackTopHere(): uint =
    ## (the frame of the proc it is written in -- beginFrame's: what the caller calls after it
    ## lies under it)
    var p {.noinit.}: pointer
    {.emit: [p, " = __builtin_frame_address(0);"].}
    cast[uint](p)

when idCheck:
  var
    localIdSites: HashSet[Hash]
    localIdCount = 0

  proc localId(extra: string) {.noinline.} =
    inc localIdCount
    # (said once for each place the widget is called from -- the last frames: this, idOf, the
    # widget, its call --, whatever called that; known from Nim's frames, nothing made: a frame
    # at rest that says one again allocates nothing, test_noalloc's Retro Tasks)
    var site = 0.Hash
    when compileOption("stacktrace"):
      var f = getFrame()
      var n = 0
      while f != nil and n < 4:
        site = site !& hash(cast[uint](f.procname)) !& hash(f.line)
        f = f.prev
        inc n
    if localIdSites.containsOrIncl(site): return
    # (the first five places said whole, then one line; $RETRO_IDCHECK: "all" says each, "0" none)
    let mode = getEnv("RETRO_IDCHECK")
    if mode == "0": return
    if localIdSites.len > 5 and mode != "all":
      if localIdSites.len == 6:
        stderr.writeLine "retroui (a debug build): more widgets bound to variables made in the " &
          "frame -- RETRO_IDCHECK=all says each, RETRO_IDCHECK=0 none"
      return
    let trace = getStackTrace()
    stderr.writeLine "retroui (a debug build): a widget bound to a variable made in this frame" &
      (if extra.len > 0: " (" & extra & ")" else: "") &
      " -- its id is its place among the others of its scope (0.99.43), not the variable's: bind " &
      "the widget to what it edits, or a field kept from frame to frame (`keptCopy`). Where:\n" & trace

proc localIds*(): int =
  ## (0.99.42) How many widgets this run took their ids from a variable made in the frame -- a
  ## local copy, its place on the stack -- in a debug build (0 in a release build: not looked at).
  ## Each place is said once on stderr, with where it was called from -- the first five, then
  ## one line ($RETRO_IDCHECK=all says each, =0 none).
  when idCheck: localIdCount else: 0

when defined(retroSanitized) and not defined(js):
  # (0.99.42: AddressSanitizer keeps a proc's variables in a frame of its own each call -- its
  # "fake stack" --: a variable made in the frame is somewhere else each frame)
  {.emit: """/*INCLUDESECTION*/
#if defined(__has_feature)
#  if __has_feature(address_sanitizer)
#    define RETRO_ASAN 1
#  endif
#endif
#if defined(__SANITIZE_ADDRESS__) && !defined(RETRO_ASAN)
#  define RETRO_ASAN 1
#endif
#ifdef RETRO_ASAN
#include <sanitizer/asan_interface.h>
static int retroInFakeStack(void *p) {
  void *fs = __asan_get_current_fake_stack();
  return fs != 0 && __asan_addr_is_in_fake_stack(fs, p, 0, 0) != 0;
}
#else
static int retroInFakeStack(void *p) { (void)p; return 0; }
#endif
""".}
  proc retroInFakeStack(p: pointer): cint {.importc, nodecl.}

when stackIds:
  template stackFootHere(here: var int): uint =
    ## (where the stack is now: below what the frame has made so far. Under AddressSanitizer `here` may lie
    ## in its fake stack, anywhere -- under the heap, once in a while, and all of it was taken for the
    ## frame's: the frame's own address then, 0.99.50)
    when defined(retroSanitized):
      (if retroInFakeStack(addr here) != 0: stackTopHere() else: cast[uint](addr here))
    else: cast[uint](addr here)

proc idOf*[T](v: var T; extra = ""): Id =
  ## Id of a widget bound to a variable: its address. (0.99.43) A variable made in the frame -- a
  ## copy on the stack of a proc the frame calls (`var n = int(x); intEdit(n)`) -- whose address is
  ## not the same from frame to frame (another call path, a loop's copies all in one place) gives
  ## an id by its place among the others of its id scope, as a label does: its clicks, drags and
  ## typing follow it. A debug build still says where (`localIds`): bound to what it edits, its
  ## state follows that. In a build under AddressSanitizer (`-d:retroSanitized`) the same.
  when defined(retroSanitized) and not defined(js):
    if retroInFakeStack(addr v) != 0: return makeId(fnv(extra, 0x5AFE_57AC'u32))
  let a = uint64(cast[uint](addr v))
  when stackIds:
    if frameStackTop != 0:
      var here = 0
      let h = stackFootHere(here)
      if cast[uint](addr v) > h and cast[uint](addr v) < frameStackTop:
        when idCheck: localId(extra)
        return makeId(fnv(extra, 0x5AFE_57AC'u32))
  makeId(fnv(extra, mixId(uint32(a and 0xFFFFFFFF'u64), uint32(a shr 32))))

proc idSeedOf[T](v: var T; extra: string): uint32 =
  ## (the seed `idOf(v, extra)` makes its id from)
  when defined(retroSanitized) and not defined(js):
    if retroInFakeStack(addr v) != 0: return fnv(extra, 0x5AFE_57AC'u32)
  let a = uint64(cast[uint](addr v))
  when stackIds:
    if frameStackTop != 0:
      var here = 0
      let h = stackFootHere(here)
      if cast[uint](addr v) > h and cast[uint](addr v) < frameStackTop:
        return fnv(extra, 0x5AFE_57AC'u32)
  fnv(extra, mixId(uint32(a and 0xFFFFFFFF'u64), uint32(a shr 32)))

proc peekIdOf*[T](v: var T; extra = ""): Id =
  ## (0.99.44) The id the next widget bound to `v` (with `extra`) gets, taking none: asked before
  ## it is drawn -- `idOf` asked again is another id.
  peekId(idSeedOf(v, extra))

proc firstIdOf*[T](v: var T; extra = ""): Id =
  ## (0.99.44) The id the first widget bound to `v` (with `extra`) gets in the current id scope,
  ## every frame, before it is drawn or after: `ui.focus == firstIdOf(words, "search")` -- the
  ## search box drawn for `words` has the keys (Ramsa TV's 8; `hasKeys()` right after it).
  firstId(idSeedOf(v, extra))

proc keptCopy*[T, O](owner: var O; value: T; extra = ""): var T =
  ## (0.99.42) `value` in a place kept for `owner` -- the variable it stands for -- from frame to
  ## frame: what a widget is bound to when what it edits is of another type. A copy made in the
  ## frame (`var n = int(x); intEdit(n)`) gives the widget its id from a place that is not the
  ## same each frame -- another call path, a sanitizer's build: its clicks and typing lost.
  ## `extra` tells apart several copies for one owner.
  ##
  ## .. code-block:: nim
  ##   let n = addr keptCopy(x, int(x))     # (x an int8)
  ##   if intEdit(n[]): x = int8(n[])
  var kept {.global.}: Table[Hash, ref T]
  let k = hash(cast[uint](addr owner)) !& hashOf(extra)
  var r = kept.getOrDefault(k)
  if r == nil:
    r = new T
    kept[k] = r
  r[] = value
  r[]

proc peekId*(label: string): Id =
  ## The id the first widget of `label` gets in the current id scope, with
  ## no use counted (each `idOf` counts one: the same label twice in a frame
  ## gives two ids). For code before or after the widget that asks about it:
  ## `if ui.focus == peekId("list"): ...`.
  let h = mixId(fnv(label), if ui.idStack.len > 0: ui.idStack[^1] else: 0)
  if h == 0: 1 else: h

proc peekId*[T](v: var T; extra = ""): Id =
  ## `peekId` of a widget bound to a variable (as `idOf(v, extra)` the first
  ## time in the frame).
  let a = uint64(cast[uint](addr v))
  let h = mixId(fnv(extra, mixId(uint32(a and 0xFFFFFFFF'u64), uint32(a shr 32))),
                if ui.idStack.len > 0: ui.idStack[^1] else: 0)
  if h == 0: 1 else: h

proc pushId*(key: string) =
  ## Widgets made until `popId` get ids of their own under `key` (rows of a
  ## list drawn with the same code; see `withId`).
  let id = mixId(fnv(key), if ui.idStack.len > 0: ui.idStack[^1] else: 0)   # (first: tools/addcheck.py)
  ui.idStack.add id
proc pushIdOf*(kind, key: string) =
  ## (0.99.15) `pushId(kind & key)` -- the same ids -- without making that string each frame.
  let id = mixId(fnv(key, fnv(kind)), if ui.idStack.len > 0: ui.idStack[^1] else: 0)
  ui.idStack.add id
proc pushId*(key: int) =
  ## `pushId` with a number (a row's index).
  # (the number's digits hashed where they are made: the same id as `pushId($key)`, nothing
  # allocated -- a feed's rows, every frame, 0.97)
  var buf: array[24, char]
  var n = 0
  var v = if key < 0: -(key + 1) else: key        # (low(int) too)
  var digits: array[24, char]
  var d = 0
  while true:
    digits[d] = char(ord('0') + v mod 10)
    inc d
    v = v div 10
    if v == 0: break
  if key < 0:
    buf[0] = '-'
    n = 1
    # (-(key + 1) is one less than |key|: its last digit put right)
    var i = 0
    var carry = 1
    while carry > 0 and i < d:
      let c = ord(digits[i]) - ord('0') + carry
      digits[i] = char(ord('0') + c mod 10)
      carry = c div 10
      inc i
    if carry > 0:
      digits[d] = '1'
      inc d
  for i in countdown(d - 1, 0):
    buf[n] = digits[i]
    inc n
  var h = 2166136261'u32
  for i in 0 ..< n: h = (h xor ord(buf[i]).uint32) * 16777619'u32
  let id = mixId(h, if ui.idStack.len > 0: ui.idStack[^1] else: 0)
  ui.idStack.add id
proc popId*() =
  ## Ends a `pushId`.
  if ui.idStack.len > 0: discard ui.idStack.pop()

template withId*(key: typed; body: untyped) =
  ## Give the widgets in `body` their own id scope (e.g. per list row).
  pushId(key)
  body
  popId()

proc state*(id: Id): var WState =
  ## The memory of widget `id`, created on first use. Memory of widgets
  ## that are gone is dropped after a while.
  ui.states.mgetOrPut(id, WState()).seen = ui.frameNo
  ui.states[id]

iterator widgetStates*(): (Id, WState) =
  ## (0.99.4) The memory of every widget now (`state`): what `retrokit run --live` keeps across
  ## its runs (retroui/keep).
  for id, st in ui.states: yield (id, st)

# ---- input routing -----------------------------------------------------------

var inputAs* = -1
  ## The layer the widgets drawn now take their input with when they are drawn on another (-1:
  ## their own): Glass's bars of glass float over the content on the dialogs' layer, their
  ## buttons taking input with the window's.

proc inputLayerNow(): int {.inline.} =
  if inputAs >= 0: inputAs else: layer()

var
  floatsLast, floatsNow: seq[Rect]  # (`beginFloating`'s places: the last frame's, this one's)
  floatCovered: seq[Rect]           # (the covered places put aside while a float is drawn)
  floatInputWas = -1

proc canInput*(): bool =
  ## Whether widgets drawn now receive mouse and keyboard input: only the
  ## topmost layer (an open menu, else the top dialog, else the window) does.
  ui.inertDepth == 0 and inputLayerNow() == ui.inputLayer and
    (ui.inputLayer != LayerDialog or ui.curDialog == ui.dialogTop)

proc blocked(p: Point): bool {.inline.} =
  for b in ui.blockers:
    if b.contains(p): return true

proc mouseIn*(r: Rect): bool =
  ## The mouse (or finger) is over `r`, inside the clip and not under a
  ## drop-down or another window. (`hover` also asks that the widget's
  ## layer takes input.)
  let p = point(ui.mx, ui.my)
  ui.inertDepth == 0 and r.contains(p) and clipRect().contains(p) and
    (ui.overlayOwner or inputLayerNow() > ui.overlayLayer or ui.overlay.w == 0 or
     not ui.overlay.contains(p)) and
    (ui.blockers.len == 0 or inputLayerNow() > 0 or not blocked(p))

proc freeAt*(r: Rect; p: Point): bool =
  ## (0.99.62) `p` is in `r`, the part of it that shows, and nothing lies over it there: no floating card, sheet, dialog,
  ## menu or drop-down. For a place kept from a frame before -- where a finger's pan or a pinch began (`panIn`, `pinchIn`).
  canInput() and r.contains(p) and clipRect().contains(p) and
    (ui.overlayOwner or inputLayerNow() > ui.overlayLayer or ui.overlay.w == 0 or not ui.overlay.contains(p)) and
    (ui.blockers.len == 0 or inputLayerNow() > 0 or not blocked(p))

proc panIn*(r: Rect): bool =
  ## (0.99.62) A finger drags what is in `r`: the pan began in it with nothing over it there, and no control has taken it.
  ## A control that pans by itself moves by `ui.panX` and `ui.panY` then, and sets `ui.panUsed`. (Scrollers:
  ## `scrollPan`, `panShare`.)
  (ui.panX != 0 or ui.panY != 0) and not ui.panUsed and freeAt(r, ui.panFrom)

proc pinchIn*(r: Rect): bool =
  ## (0.99.62) Two fingers pinch or drag what is in `r`: they came down in it with nothing over it there. A control that
  ## zooms goes by `ui.pinch`, `ui.panDX` and `ui.panDY` then, about `ui.pinchX`, `ui.pinchY`; one that turns, by `ui.turn`.
  (ui.gesturing or ui.pinch != 1 or ui.panDX != 0 or ui.panDY != 0 or ui.turn != 0) and freeAt(r, ui.pinchFrom)

proc hover*(r: Rect): bool = canInput() and mouseIn(r)
  ## The mouse is over `r` and its layer takes input (see `mouseIn`).

proc longPressed*(): bool = ui.longFired
  ## The press now (or the last one) was held long enough to become a right
  ## click (a menu): its release is not a click.

var keysKept = 0                      # (inside `keepsKeys`)
var keepers, keepersNow: seq[Rect]    # (... the controls there, last frame's and this one's)
var menuKeeps, menuKeepsNow: bool     # (... a menu one of them opened)
var keptPopup: Rect

proc beginKeepsKeys*() =
  ## `keepsKeys` in two halves.
  if keysKept == 0: keptPopup = ui.popupRectNow
  inc keysKept

proc endKeepsKeys*() =
  ## `keepsKeys` in two halves.
  keysKept = max(0, keysKept - 1)
  if keysKept == 0 and ui.popupRectNow != keptPopup: menuKeepsNow = true

template keepsKeys*(body: untyped) =
  ## (0.99.53) The controls in `body` leave the keyboard where it is as they are pressed: in a web page's box under
  ## the app, whose chosen words stay chosen (`underHasKeys`), or in the app's own text box. For a bar of buttons
  ## that does something with what is chosen -- Copy, Bold, Translate --; a menu opened in `body` too. Without it a
  ## press on any control of the app's takes the keyboard from the page.
  ##
  ## .. code-block:: nim
  ##   keepsKeys:
  ##     if button("Translate"): translate(chosenWords)
  beginKeepsKeys()
  body
  endKeepsKeys()

proc keepsKeysAt(x, y: int): bool =
  ## (a press at `x`, `y` leaves the keyboard with the page under the app)
  if menuKeeps and ui.popup != 0: return true
  for r in keepers:
    if r.contains(point(x, y)): return true

var pressedUnder: bool                # (a press went to a system view under the app's picture: `pressedBeside`)

proc pressedBeside*(r: Rect): bool =
  ## (0.99.53) A press this frame beside `r`, wherever it went: on the app's page, or on a web page, a map, a video of
  ## the system's, which take their presses themselves -- what a card that floats over them (`beginFloating`) is
  ## closed by. The press does what it does there as well. Not while a menu or a dialog is over the app: that press
  ## is theirs.
  ##
  ## .. code-block:: nim
  ##   floatCard(open, card): ...
  ##   if pressedBeside(card): open = false
  if ui.inertDepth != 0 or ui.popup != 0 or ui.popupBefore != 0 or ui.dialogTop != 0: return false
  pressedUnder or (ui.pressed and not r.contains(point(ui.mx, ui.my)))

proc takeHold*(r: Rect): bool =
  ## (0.99.46) A press held on `r` this frame -- a finger half a second still, a right click --,
  ## taken: true for the first that asks, and nobody under it gets it (a word chosen in a row's
  ## text, then not the row's menu). Ask it after what lies on `r` is drawn. `Hit.held` and
  ## `ui.rpressed` say the same without taking it.
  if ui.rpressed and canInput() and mouseIn(r):
    ui.rpressed = false
    result = true

proc keepPress*() =
  ## (0.99.46) The press held now belongs to the control asking, whichever way it moves: the page
  ## under it does not pan with it, and no long press comes of it -- a row going aside under a
  ## finger, a knob, from the moment it is told from a scroll.
  if not ui.mouseDown: return
  ui.dragsActive = true
  ui.dragBy = Id(0)
  ui.panning = false
  ui.panX = 0
  ui.panY = 0
  ui.panOwner = 0

var targetsWanted = false   # (0.99.48: a web page asks which words are a control's: `retroui/webpage`)

iterator controlPlaces*(): Rect =
  ## Where the controls that take a click or a tap were drawn last frame (logical pixels): a
  ## press anywhere else is beside them (a floating window's drag, `retroui/floating`).
  for t in ui.targets: yield t.r

proc finger*(): bool = ui.fingerDown
  ## The press now (or the last one) is a finger's on a touch screen, not a
  ## mouse's: taps open, drags scroll, a long press is a right click.

const tellsKeyboard = androidApp or defined(retroAndroidMock)     # (tests/android_mock's fake Android)
var keyboardSees* = tellsKeyboard
  ## The system's keyboard asks what is round the caret (Android's: it puts a capital at a sentence's
  ## start, corrects the word a tap went to). Else no box works it out.

var
  forgetIn = 0                   # (`keyboardForget`: frames' ends till the keyboard starts again on the box)
  keyboardStarts* = 0            ## (how often it was started again: tests)

proc keyboardForget*() =
  ## (0.99.44) What the system's keyboard is still composing dropped, not settled into the box
  ## after: its text was set from outside (Android's keyboard started again on the box). (0.99.59, Qaws': it starts again
  ## once it was told what is in the box now, a frame on. At once it read the old text, took its last word up again, and "da" typed
  ## into a box just emptied was "dada". Call it after setting a box's text yourself; the kit's boxes see it when they have
  ## the keys.)
  ui.composing.setLen(0)
  ui.composeCaret = 0
  if keyboardSees:
    when tellsKeyboard: discard systemCall("input.drop", "")
    forgetIn = 2
    ui.redraw = true

# ---- the text round the caret, for the system's keyboard (0.99.50, Naqra's 4) ----

type TextAround* = object
  ## What a keyboard sees of the box it types in (`textAround`): the letters chosen, those before
  ## them and those after, about a thousand each.
  start*: int                    ## how far into the text the chosen ones start (UTF-16's count, as
                                 ## Android has it: a letter one, an emoji two)
  before*, chosen*, after*: string

const AroundBytes = 1200         # (of each part: a few paragraphs)

proc letterStart(s: string; i: int): int =
  ## (the start of the character byte `i` is in)
  result = clamp(i, 0, s.len)
  while result > 0 and result < s.len and (ord(s[result]) and 0xC0) == 0x80: dec result

proc utf16Of(s: string; a, b: int): int =
  ## (how many UTF-16 units the bytes a ..< b of `s` are)
  for i in a ..< b:
    let c = ord(s[i])
    if (c and 0xC0) != 0x80: inc result, (if c >= 0xF0: 2 else: 1)

proc textAround*(s: string; caret, anchor: int; start = 0): TextAround =
  ## What the keyboard is told of `s`, its caret and the other end of what is chosen at those bytes;
  ## `start`: the letters of the text before `s`, when `s` is a part of it.
  let a = clamp(min(caret, anchor), 0, s.len)
  let b = clamp(max(caret, anchor), 0, s.len)
  let lo = letterStart(s, a - AroundBytes)
  let mid = if b - a > AroundBytes: letterStart(s, a + AroundBytes) else: b
  let hi = letterStart(s, b + AroundBytes)
  TextAround(start: start + utf16Of(s, 0, a), before: s[lo ..< a], chosen: s[a ..< mid],
             after: s[b ..< hi])

var aroundTold*: TextAround      ## ... what it was told last (tests)
var keyboardSaid* = 0            ## ... and how many times it said something, -1 while more waits (tests)
var
  aroundNow: tuple[key: Hash; start, len, caret, anchor: int]    # (this frame's box's, 0 none)
  aroundLast: tuple[key: Hash; start, len, caret, anchor: int]
  aroundSaid = low(int)
  aroundText: TextAround
  aroundOf: tuple[key: Hash; start, len, caret, anchor: int]     # (what `aroundText` was made of)

proc noteTextAround*(s: string; caret, anchor: int; start = 0) =
  ## The text box that has the keyboard: its text (or the part round the caret, `start` letters into
  ## it), its caret and the other end of what is chosen (bytes). A box of one's own calls it each
  ## frame it has the keys and `keyboardSees`; not for a password.
  if not keyboardSees: return
  let a = clamp(min(caret, anchor), 0, s.len)
  let b = clamp(max(caret, anchor), 0, s.len)
  let lo = max(0, a - AroundBytes)
  let hi = min(s.len, b + AroundBytes)
  # (nothing made, nothing counted in a frame that changed nothing)
  aroundNow = (hash(toOpenArray(s, lo, hi - 1)) !& 1, start, s.len, caret, anchor)
  # (0.99.59: made when it is not of this text -- not when this text is not what was told last: a telling put off while
  # more of the keyboard's words waited left its text here, and it went out for the next one. "da" typed, the box emptied:
  # told "da", and "da" typed again was "dada")
  if aroundNow != aroundOf:
    aroundText = textAround(s, caret, anchor, start)
    aroundOf = aroundNow

proc tellAround(): bool =
  ## (the end of a frame: the keyboard told what is round the caret, when that changed -- or when it
  ## said something meanwhile, to set right what it works out itself; true when it knows it now)
  let now = aroundNow
  aroundNow.key = 0
  if not ui.takesText: return true
  var said = keyboardSaid
  when tellsKeyboard:
    try: said = parseInt(systemCall("input.said", ""))
    except ValueError: return false
  if said < 0: return false      # (more of what it said waits: told after)
  if now == aroundLast and said == aroundSaid: return true
  if now.key == 0:                                  # (a box that shows nothing: a password's, a terminal)
    aroundText = TextAround()
    aroundOf = now
  aroundLast = now
  aroundSaid = said
  aroundTold = aroundText
  when tellsKeyboard:
    # (a tab in the text apart from the ones between the parts)
    var arg = $said & "\t" & $aroundText.start
    for part in [aroundText.before, aroundText.chosen, aroundText.after]:
      arg.add '\t'
      for c in part: arg.add(if c == '\t': '\x01' else: c)
    discard systemCall("input.around", arg)
  true

proc hasKeys*(): bool = ui.lastId != 0 and ui.focus == ui.lastId
  ## (0.99.44) The control drawn just before has the keys -- the keyboard's focus: a `searchBar`,
  ## a text box, a list. Ramsa TV's 8: `idOf(v, "search")` asked a second time in a frame is
  ## another id, and an app could not ask whether the search bar it drew had them.

var underOn = false
  ## (a system view was laid under the app's drawing, 0.99: see-through, and where the controls
  ## are kept -- a press on one is the app's, not the view's)

var underFocused = ""                      # (the view with the keyboard, 0.99.1: `underFocus`)

proc keyboardWanted*(): bool = ui.prevTakesText
  ## The focused control takes typing: the window asks for the on-screen
  ## keyboard (a phone, a tablet), and lets it go when this turns false.

var keyboardTryNow = -1        # (0.99.61: a keyboard tried on a computer, how high; 0 none, -1 not asked yet)
var layoutFoot = 0             # (what the system covers of the window's foot: `layoutSafe.bottom` without that keyboard)

proc keyboardTried(): int =
  if keyboardTryNow < 0: keyboardTryNow = try: max(0, parseInt(getEnv("RETRO_KEYBOARD").strip)) except ValueError: 0
  keyboardTryNow

proc simulateKeyboard*(height: int) =
  ## (0.99.61) An on-screen keyboard tried where there is none: while a text box has the focus the window's bottom
  ## `height` (logical pixels) is taken by one, as on a phone -- `keyboardUp`, `keyboardRect`, `popupFoot` say so, a
  ## page brings its box above it, a sheet moves up --, a plain grey one drawn there that takes the presses. 0: none.
  ## $RETRO_KEYBOARD=300 does it from outside: for a test, a preview (as $RETRO_FOLD for a fold).
  keyboardTryNow = max(0, height)
  ui.force = true
  ui.redraw = true

proc keyboardTryStep() =
  ## (each frame's start: up while the focus is in a text box, as a system's)
  when defined(retroTiny): return        # (tried in a full build)
  let high = keyboardTried()
  if high == 0 and ui.layoutSafe.bottom == layoutFoot: return
  let foot = if high > 0 and ui.prevTakesText: max(layoutFoot, min(high, ui.h * 3 div 4)) else: layoutFoot
  if foot > layoutFoot and ui.my >= ui.h - foot and (ui.pressed or ui.released):
    # (a press on it is the keyboard's: the app hears nothing of it, as a phone's)
    ui.pressed = false
    ui.released = false
  if foot == ui.layoutSafe.bottom: return
  if foot > ui.layoutSafe.bottom: ui.focusMoved = ui.frameNo       # (the box brought into sight, as in `applyLayout`)
  ui.layoutSafe.bottom = foot
  ui.redraw = true

proc keyboardUp*(): bool =
  ## The on-screen keyboard is up (a phone, a tablet): a text box has the focus and the bottom
  ## of the window is taken by it -- the bars along the bottom (`bottomNav`, `actionBar`) are
  ## left out meanwhile, as phone apps leave them. (0.99.53: a web page's keyboard counts too)
  (ui.touch or keyboardTryNow > 0) and (ui.prevTakesText or underFocused.len > 0) and ui.layoutSafe.bottom > dp(120)

proc keyboardRect*(): Rect =
  ## (0.99.9) The part of the window the on-screen keyboard covers now (with the system's bar under
  ## it); empty when it is not up -- what is drawn on its own (a sheet, a bar of your own) moved
  ## above it.
  if keyboardUp(): rect(0, ui.h - ui.layoutSafe.bottom, ui.w, ui.layoutSafe.bottom) else: Rect()

proc popupFoot*(): int = ui.h - keyboardRect().h
  ## (0.99.53) How far down a menu, a drop-down list, a card of your own may reach: the window's foot, or the
  ## top of the on-screen keyboard while it is up. (The kit's menus and lists stay over it. 0.99.56: where one that
  ## hangs from a control may be on a foldable too: `popupRoom`.)

proc upright*(): bool = ui.h > ui.w
  ## (0.99.9) The window is taller than it is wide: a phone or a tablet held upright.

proc sideways*(): bool = ui.w > ui.h
  ## (0.99.9) The window is wider than it is tall: a tablet on its side, a desktop's.

proc textKeyboard*(kind: KeyboardKind; enter = keReturn; caps = kcAuto) =
  ## The keyboard the text box drawn next asks for on a phone or a tablet: digits, a phone
  ## number's, an email's, a web address's, a password's -- and what its Enter key says (Next
  ## comes as Tab: the next box; Done, Search, Go and Send as Enter). The number boxes ask for digits
  ## by themselves, a password box for a password's, a search box's Enter says Search. `caps`
  ## (0.99.50): when its shift goes on by itself -- `kcWords` for a name, `kcNone` for a box of
  ## several lines that is not writing --; by itself at a sentence's start in a box of several lines.
  ui.nextKeyboard = (kind, enter, true, caps)

proc keyboardFlags(): set[InputFlag]

proc keyboardFlagsNow*(): set[InputFlag] = keyboardFlags()
  ## What the window asks of the system's keyboard now: shown (`WantTextInput`), which one, what
  ## its Enter key says (tests; a driver of one's own).

proc keyboardFlags(): set[InputFlag] =
  ## (what the window asks of the system's keyboard: shown, which, its Enter)
  if not ui.prevTakesText: return {}
  result = {WantTextInput}
  case ui.prevKeyboard
  of kbText: discard
  of kbNumber: result.incl WantNumbers
  of kbDecimal: result.incl WantDecimal
  of kbPhone: result.incl WantPhone
  of kbEmail: result.incl WantEmail
  of kbUrl: result.incl WantUrl
  of kbPassword: result.incl WantSecret
  of kbCode: result.incl WantLetters
  if ui.prevKeyboard == kbText:
    case ui.prevKeyboardCaps
    of kcAuto, kcNone: discard
    of kcSentences: result.incl CapSentences
    of kcWords: result.incl CapWords
    of kcAll: result.incl CapAll
  case ui.prevKeyboardEnter
  of keReturn: discard
  of keNext: result.incl EnterNext
  of keDone: result.incl EnterDone
  of keSearch: result.incl EnterSearch
  of keGo: result.incl EnterGo
  of keSend: result.incl EnterSend

var pointerIsFinger* = false
  ## (0.99.45) The last press or move was a finger's, on a phone's or a tablet's screen (0.99.53, Qaws': it was
  ## false there) or a desktop's touch screen: no hover until the mouse moves again.

proc canHover*(): bool = not pointerIsFinger and (ui.hovering or not ui.touch)
  ## A mouse is over the window (hover effects make sense); false on a
  ## touch screen between touches.

proc showsHover*(h: Hit): bool {.inline.} = h.hover and canHover()
  ## Draw `h`'s widget lit up as "under the mouse": only with a mouse, so
  ## nothing stays lit where a finger was lifted.

proc hovered*(r: Rect): bool =
  ## The mouse rests over `r` (no button down): for hover highlights.
  canHover() and not ui.mouseDown and hover(r)

proc color*(r, g, b: int; a = 255): Color {.inline.} =
  ## (0.99.31) A color from numbers a calculation made -- `color(base + k * 3, 40, 255 - k)` --:
  ## each kept to 0 .. 255 (the `uint8` one takes no `int` that is not a literal).
  # (0.99.53: written out, so a color of plain numbers is worked out as the program is compiled)
  template byteOf(v: int): uint8 = (if v < 0: 0'u8 elif v > 255: 255'u8 else: cast[uint8](v))
  Color(r: byteOf(r), g: byteOf(g), b: byteOf(b), a: byteOf(a))

proc markDouble*(id: Id) =
  ## Widget `id` got a double click (or Enter) this frame.
  ui.doubleClick = true
  ui.doubleClickId = id

proc takeAnyPress*(): bool =
  ## (0.99.31) The left button went down this frame, wherever it went down, and nobody took it yet:
  ## taken. For a press anywhere -- a sheet closed by a press beside it, a page that keeps every
  ## press. A control of your own takes its presses with `takePressIn(r)`: only where nothing drawn
  ## after it over the press takes them.
  if ui.pressed and not ui.pressUsed:
    ui.pressUsed = true
    true
  else: false

template takePress*(): bool {.error: "takePress() is gone (0.99.31; the old form since 0.99.4): " &
    "a control of your own takes its presses with takePressIn(r), a press anywhere with takeAnyPress()".} =
  ## (gone in 0.99.31: `hover(r) and takePress()` took a press under a control drawn after it)
  false

var
  frameTimesOn* = false
    ## (0.99.3) The frames' times are being measured: `showFrameTimes`' overlay, the inspector's
    ## time of each node of the frame tree.
  lastPresentMs* = 0.0
    ## (0.99.3) How long putting the last frame on the screen took (drawing it on the CPU or the
    ## GPU, sending it), ms -- measured while `frameTimesOn`.

# ---- the frame tree (0.99.3) -----------------------------------------------------------------------
# A node per container and control, made as the frame's code runs: a press goes to the control on
# top under it (the last frame's tree), the arrow keys walk it (`arrowFocus`), the inspector shows
# it with each container's time, a scrolled panel's node owns what it moved (`noteScrolled`).

var facesSeenUs: int64             # (0.99.36: `typeset.facesMadeUs` as the stretches last took it)

proc kitTimeOut() =
  ## (0.99.36) A font first used since the last mark -- unpacked and read, the kit's work: out of
  ## the open containers' stretches of the app's own code (Ramsa TV's 17 ms "between two buttons"
  ## was FreeSerif unpacked for a check mark). The frame's spans name it apart.
  if typeset.facesMadeUs != facesSeenUs:
    let d = initDuration(microseconds = typeset.facesMadeUs - facesSeenUs)
    facesSeenUs = typeset.facesMadeUs
    for g in ui.treeGap.mitems: g.last = g.last + d

proc gapMark(at: int32) =
  ## (0.99.17: the open container's own code from what came before `at` -- a node, or -2 - a memo
  ## drawn as kept -- to it: Ramsa TV's "panel tv:home 43.4" with every memo in it under 2 ms:
  ## where in it the 43 went)
  kitTimeOut()
  let now = getMonoTime()
  let g = max(0'f32, float32((now - ui.treeGap[^1].last).inMicroseconds) / 1000)
  if g > ui.treeGap[^1].most:
    ui.treeGap[^1].most = g
    ui.treeGap[^1].after = ui.treeGap[^1].prev
    ui.treeGap[^1].before = at
  ui.treeGap[^1].last = now
  ui.treeGap[^1].prev = at

proc markAdd(kind: string; key: string; r = Rect()) =
  ## (0.99.18, the profiler on: a stretch of the open container's own code ends and starts here too --
  ## a memo drawn as kept (`key`), or 0.99.29 a control that took no node (`r`); its name kept in
  ## `memoMarks`, written over next frame)
  if ui.memoMarks.len <= ui.memoMarkN: ui.memoMarks.setLen(ui.memoMarkN + 1)
  template m: untyped = ui.memoMarks[ui.memoMarkN]
  m.setLen(0)
  m.add kind
  if key.len > 0:
    m.add ' '
    m.add key
  else:
    m.add " at "
    m.addInt r.x
    m.add ','
    m.addInt r.y
  inc ui.memoMarkN
  gapMark(int32(-2 - (ui.memoMarkN - 1)))

proc nodeAdd(kind: NodeKind; id: Id; r: Rect; input = false; whole = false): int32 {.inline.} =
  result = int32(ui.treeNow.len)
  let parent = if ui.treeOpen.len > 0: ui.treeOpen[^1] else: -1'i32
  let cl = clipRect()
  ui.treeNow.add FrameNode(id: id, parent: parent, kind: kind, layer: int8(layer()), input: input,
                           whole: whole, r: r, clip: cl)
  ui.treeHashNow = ui.treeHashNow !& int(cast[int32](id)) !& ord(kind) !& int(parent) !& r.x !& r.y !& r.w !& r.h !&
                   cl.x !& cl.y !& cl.w !& cl.h
  if ui.treeGap.len > 0: gapMark(result)

var treeLabels: seq[string]      # (0.99.16: names' room for the frame tree's containers)

proc nodeBegin*(kind: NodeKind; id: Id; r: Rect; label = "") =
  ## (0.99.3) A container's node in the frame tree, open until `nodeEnd`: the controls and
  ## containers made until then are in it. The kit's containers make theirs (`beginPanel`, rows,
  ## groups, `barOver`, `bottomSheet`, dialogs); a container of the app's own -- a card of a few
  ## controls -- may too: the arrow keys move inside it before they leave it.
  let i = nodeAdd(kind, id, r)
  if frameTimesOn or profOn:        # (0.99.16: the profiler's report names the slowest)
    if label.len > 0:
      var l = if treeLabels.len > 0: treeLabels.pop() else: ""
      l.setLen(0)
      l.add label
      ui.treeNow[i].label = move l
    kitTimeOut()
    let now = getMonoTime()
    ui.treeAt.add now
    ui.treeGap.add (now, -1'i32, 0'f32, -1'i32, -1'i32)
  ui.treeOpen.add i

proc nodeEnd*(h = -1) =
  ## (0.99.3) Ends the container `nodeBegin` began; `h`: how tall it came out (when that was not
  ## known as it began: a row, a group).
  if ui.treeOpen.len == 0: return
  let i = ui.treeOpen.pop()
  if h >= 0: ui.treeNow[i].r.h = h
  if (frameTimesOn or profOn) and ui.treeAt.len > 0:
    kitTimeOut()
    let now = getMonoTime()
    ui.treeNow[i].ms = float32((now - ui.treeAt.pop()).inMicroseconds) / 1000
    if ui.treeGap.len > 0:
      var g = ui.treeGap.pop()
      let last = max(0'f32, float32((now - g.last).inMicroseconds) / 1000)
      if last > g.most: (g.most, g.after, g.before) = (last, g.prev, -1'i32)
      if g.most >= 1: ui.stretches.add (i, g.most, g.after, g.before)
      if ui.treeGap.len > 0:
        ui.treeGap[^1].last = now          # (a container in it: its time is not its container's own)

proc nodeScroll*(y: int) =
  ## (0.99.3) The open container -- a panel -- has its content scrolled `y` pixels.
  if ui.treeOpen.len > 0: ui.treeNow[ui.treeOpen[^1]].scroll = int32(y)

proc frameTree*(): lent seq[FrameNode] = ui.tree
  ## (0.99.3) The last frame's tree, its nodes in the order made (a container before what is in
  ## it): for tests, the inspector, an app's own walk.

proc frameTreeSame*(): bool = ui.treeSame
  ## (0.99.3) The last frame's tree was the one before's: the same containers and controls, in
  ## the same places (what was drawn in them may differ).

proc nodeName(tree: seq[FrameNode]; i: int): string =
  if i <= -2:
    # (0.99.18: a memo drawn as kept -- Ramsa TV's home page, its parts replayed, named nothing)
    let k = -i - 2
    return if k < ui.memoMarkN: ui.memoMarks[k] else: "a memo"
  let t = tree[i]
  if t.kind != nkControl: (if t.label.len > 0: $t.kind & " " & t.label else: $t.kind)
  else: "a control at " & $t.r.x & "," & $t.r.y

proc slowestIdx(tree: seq[FrameNode]; n: int): seq[tuple[node: int; ms: float]] =
  var own = newSeq[float32](tree.len)
  for i, t in tree:
    if t.kind == nkControl: continue
    own[i] += t.ms
    if t.parent >= 0: own[t.parent] -= t.ms
  for i, t in tree:
    if t.kind != nkControl and own[i] > 0: result.add (i, float(own[i]))
  result.sort(proc (a, b: tuple[node: int; ms: float]): int = cmp(b.ms, a.ms))
  if result.len > n: result.setLen(n)

proc slowestOf(tree: seq[FrameNode]; n: int): seq[tuple[name: string; ms: float]] =
  for (i, ms) in slowestIdx(tree, n): result.add (nodeName(tree, i), ms)

proc slowestNodes*(n: int): seq[tuple[name: string; ms: float]] =
  ## (0.99.3) The `n` containers of the last frame whose own code took longest -- their time less
  ## their containers' in them --, the slowest first: measured while `frameTimesOn`.
  slowestOf(ui.tree, n)

var
  pressWarnings* = not defined(release)
    ## (0.99.4) A control asked over controls asked before it in its layer -- each of them wholly
    ## inside it, so it takes their presses (the one drawn last takes the press, 0.99.3) -- is said
    ## on stderr, once, with the line of yours that asked it: true in a debug build. Ask such a
    ## control with `whole = true` to leave its parts theirs, or in `covering` when it is meant to
    ## cover them (a tap over a video, a scrim). A window, a dialog or a sheet over another's
    ## controls covers them as meant: not said.
  lastPress*: tuple[at: Point; id: Id; r: Rect; under: int; site: string; frame: int]
    ## (0.99.4) The last press: where it went down, the control that took it (`id`, its place `r`;
    ## 0: one of your own, `takePressIn`), how many others that take presses were under it there,
    ## the line of yours that asked it (a debug build) and the frame. `showPresses` draws it.
  coverSeen: seq[Id]
  coverSites: seq[string]
  coverPending: seq[tuple[i: int; covered: seq[int]; site: string]]
  pressSiteWanted = false
  coverMeant* = 0               ## (`covering`'s)

template covering*(body: untyped): untyped =
  ## (0.99.4) The controls asked in `body` cover those asked before them where they lie, as meant --
  ## a tap over a video's picture, a scrim --: they take their presses (as the one drawn last
  ## does) and `pressWarnings` says nothing of them. `let tap = covering(interact(id, r))`.
  inc coverMeant
  try: body
  finally: dec coverMeant

proc inContainerOf(t: seq[FrameNode]; k: int; anc: int32): bool =
  ## (node `k` is in the container `anc` -- -1: the window's -- or deeper)
  if anc < 0: return true
  var p = t[k].parent
  var n = 0
  while p >= 0 and p < t.len and n < 64:
    if p == anc: return true
    p = t[p].parent
    inc n
  false

proc surfaceOf(t: seq[FrameNode]; k: int): int32 =
  ## (the window, dialog or sheet node `k` is in; -1: none, the window's own)
  var p = t[k].parent
  var n = 0
  while p >= 0 and p < t.len and n < 64:
    if t[p].kind in {nkWindow, nkDialog, nkSheet}: return p
    p = t[p].parent
    inc n
  -1

proc partOf(t: seq[FrameNode]; k, big: int): bool =
  ## (0.99.4: the control `k`, asked before `big`, is a part of it -- its middle and most of it in
  ## `big`, half its size or less, in its container or deeper: a stepper's minus in its box, a
  ## button on a banner asked first, a grid's scroll bar in its body -- so the press there is
  ## its, whichever was asked first)
  template h: untyped = t[k]
  template b: untyped = t[big]
  if not h.input or h.layer != b.layer or h.id == b.id and h.id != 0: return false
  let i = intersect(h.r, b.r)
  i.w > 0 and i.h > 0 and i.w * i.h * 2 >= h.r.w * h.r.h and h.r.w * h.r.h * 2 <= b.r.w * b.r.h and
    b.r.contains(point(h.r.x + h.r.w div 2, h.r.y + h.r.h div 2)) and inContainerOf(t, k, b.parent)

proc callSite(): string =
  ## (a debug build: the line of the app -- the first outside the kit and Nim's library -- that
  ## asked what is being asked now, and the kit's line that asked it there when it was the kit's
  ## own control: "app.nim(42) (mobile.nim(2356))"; "" without stack traces)
  when compileOption("stacktrace"):
    # (0.99.6: both with '/' -- a program built for Windows elsewhere keeps its files' names as built)
    let kit = currentSourcePath().parentDir.replace('\\', '/')
    let es = getStackTraceEntries()
    var inKit = ""
    for k in countdown(es.high, 0):
      let f = ($es[k].filename).replace('\\', '/')
      let here = f.extractFilename & "(" & $es[k].line & ")"
      if f.startsWith(kit):
        if inKit.len == 0 and not f.endsWith("core.nim"): inKit = here
        continue
      let g = f.replace('\\', '/')
      if "/lib/system" in g or "/lib/pure/" in g or "/lib/std/" in g or "/lib/core/" in g: continue
      return here & (if inKit.len > 0: " (" & inKit & ")" else: "")
    if inKit.len > 0: return inKit
  ""

proc coverCheck(i: int) =
  ## (`pressWarnings`: the control just asked -- node `i` -- covering controls asked before it in
  ## its layer, wholly; a part of it (`partOf`) keeps its presses and is not counted. Said at the
  ## frame's end, once where it was asked, unless each of them was put on top again after it:
  ## `hitOnTop`)
  when defined(retroTiny): return
  template c: untyped = ui.treeNow[i]
  if c.whole or coverMeant > 0 or c.id in coverSeen: return
  let surface = surfaceOf(ui.treeNow, i)
  var covered: seq[int]
  for k in countdown(i - 1, max(0, i - 64)):
    template e: untyped = ui.treeNow[k]
    if not e.input or e.layer != c.layer or e.id == c.id: continue
    if e.r.x >= c.r.x and e.r.y >= c.r.y and e.r.x + e.r.w <= c.r.x + c.r.w and
       e.r.y + e.r.h <= c.r.y + c.r.h and not partOf(ui.treeNow, k, i) and
       surfaceOf(ui.treeNow, k) == surface:
      covered.add k
  if covered.len == 0: return
  coverSeen.add c.id
  coverPending.add (i, covered, callSite())

proc pressWarningsSaid*(): seq[string] = coverSites
  ## (0.99.4) Where the controls `pressWarnings` said were asked (a line each, "app.nim(42)").

proc coverReport() =
  ## (the frame's end: the controls `coverCheck` found, said -- but those each of whose covered
  ## controls was put on top again after them)
  when defined(retroTiny): return
  for p in coverPending:
    if p.i >= ui.treeNow.len: continue
    var n = 0
    var first = -1
    for k in p.covered:
      let e = ui.treeNow[k]
      var again = false
      for j in p.i + 1 .. ui.treeNow.high:
        let a = ui.treeNow[j]
        if a.input and a.layer == e.layer and a.id == e.id and (e.id != 0 or a.r == e.r):
          again = true
          break
      if not again:
        inc n
        if first < 0: first = k
    if n == 0 or p.site in coverSites: continue
    coverSites.add p.site
    # (0.99.17: where, the two places -- a kit's control asked by the app's code said only the
    # app's line, which held many)
    proc at(r: Rect): string = $r.x & "," & $r.y & " " & $r.w & "x" & $r.h
    stderr.writeLine "retroui: the control asked at " & (if p.site.len > 0: p.site else: "(no stack trace)") &
                     " (" & at(ui.treeNow[p.i].r) & ") covers " & $n & " asked before it in the same layer (" &
                     at(ui.treeNow[first].r) & (if n > 1: ", ..." else: "") &
                     "), and takes their presses (the control drawn last takes the press, 0.99.3) -- ask it " &
                     "with whole = true to leave them theirs, or in covering(...) if it is meant to cover them"
  coverPending.setLen(0)

proc recordHit(id: Id; r: Rect; whole = false; again = false) {.inline.} =
  ## (a control that takes presses, where it is seen, as a node of the frame tree: the last one
  ## under a press is on top -- `whole`: a control's whole place, asked after its own parts)
  if canInput():
    let seen = intersect(r, clipRect())
    if seen.w > 0 and seen.h > 0:
      let i = nodeAdd(nkControl, id, seen, input = true, whole = whole)
      if pressWarnings and not again: coverCheck(int(i))
      when not defined(release):
        if pressSiteWanted and id == lastPress.id and (id != 0 or seen == lastPress.r):
          pressSiteWanted = false
          lastPress.site = callSite()
      return
  # (0.99.29, the profiler on: a control that takes no press now -- out of sight, under a dialog, a
  # page coming in -- divides its container's stretches of the app's own code all the same: Ramsa
  # TV's title page said one stretch of 12 ms for a row of six buttons)
  if ui.treeGap.len > 0 and not again: markAdd("a control", "", r)

proc hitOnTop*(id: Id; r: Rect) =
  ## (0.99.3) The control `id`, asked this frame, put on top again at `r` for a press: a part a
  ## container draws over its content -- a window's size grip and edges -- is asked before the
  ## content the app draws in it, so the container says it again after it.
  if r.w > 0 and r.h > 0: recordHit(id, r, again = true)

proc pressIsFor(id: Id; r: Rect): bool {.inline.} =
  ## (this frame's press may go to the control `id` -- 0: the one at `r`: it was on top under it
  ## last frame, or nothing was known there)
  if not ui.pressTarget.on: return true
  result = if ui.pressTarget.id != 0: ui.pressTarget.id == id
           else: id == 0 and ui.pressTarget.r == intersect(r, clipRect())
  if result: ui.pressTargetSeen = true

proc takePressIn*(r: Rect): bool =
  ## (0.99.3) The press went down this frame in `r`, and `r` is on top there -- nothing drawn
  ## after it over the press takes presses. For a control of your own: `if takePressIn(r):
  ## dragFrom = ...`.
  recordHit(0, r)
  hover(r) and pressIsFor(0, r) and takeAnyPress()

proc panShare*(id: uint32; area: Rect; vx, hiX, vy, hiY: int): tuple[dx, dy: int] =
  ## The part of this frame's finger movement the scroller `id` takes: its
  ## `area`, at `vx` of 0 .. `hiX` and `vy` of 0 .. `hiY` (a `hi` of 0: it
  ## does not scroll that way). Scrollers inside one another share a swipe
  ## as Android's do -- the inner one is drawn, and asks, first:
  ##
  ## - a gesture goes along the axis of its first move; a scroller that
  ##   scrolls only the other way leaves it (a carousel, to the page);
  ## - a scroller at its end that way leaves it (a list at its top, swiped
  ##   down: the page around it moves);
  ## - the first one that takes a gesture keeps it until the finger lifts,
  ##   the way back too;
  ## - one that reaches its end in the middle of it hands the rest, and
  ##   the gesture from then on, to the nearest one around it that can move
  ##   that way -- never back inward.
  ##
  ## `scrollPan`, `scrollPanXY`, `takePan` and `takePanX` go by it; a
  ## scroller of your own calls it with its id and moves by what it gives.
  if id != 0 and ui.panOwner == id: ui.panOwnerSeen = ui.frameNo
  if (ui.panX == 0 and ui.panY == 0) or ui.panUsed or not canInput() or
     not area.contains(ui.panFrom) or
     (ui.blockers.len > 0 and inputLayerNow() == 0 and blocked(ui.panFrom)):  # (0.99.42: under a float, a bar)
    return
  let sideways = ui.panAlong == 1
  let d = if sideways: ui.panX else: ui.panY
  let v = if sideways: vx else: vy
  let hi = if sideways: hiX else: hiY
  if hi <= 0 or d == 0: return
  let mine = ui.panOwner == id
  if ui.panOwner != 0 and not mine and not ui.panHanded: return   # (another's)
  let take = if d > 0: min(d, max(0, hi - v)) else: max(d, min(0, -v))
  if take == 0:
    if mine: ui.panHanded = true             # at its end: on to one around it
    return
  ui.panOwner = id
  ui.panOwnerSeen = ui.frameNo
  ui.panHanded = false
  if sideways:
    result.dx = take
    ui.panX = d - take
    if hiY > 0:
      result.dy = ui.panY
      ui.panY = 0
  else:
    result.dy = take
    ui.panY = d - take
    if hiX > 0:
      result.dx = ui.panX
      ui.panX = 0
  if take != d: ui.panHanded = true          # its end reached: the rest on
  else: ui.panUsed = true

proc panIdOf(r: Rect): uint32 =
  ## (an id for a scroller that has none of its own: its place)
  0x9A000000'u32 xor uint32((r.x * 7919 + r.y * 31 + r.w * 3 + r.h) and 0xFFFFFF)

proc takePanX*(r: Rect; id = Id(0)): int =
  ## Touch: the pixels a finger dragged sideways over `r` this frame (tab
  ## strips, carousels); 0 when there is nothing to take -- a gesture up
  ## or down is the page's (`panShare`).
  let k = if id != 0: uint32(id) else: panIdOf(r)
  panShare(k, r, 1 shl 29, 1 shl 30, 0, 0).dx         # (its range unknown: room both ways)

proc middleClicked*(r: Rect): bool =
  ## The middle mouse button went down over `r` this frame (open in a new
  ## tab, close a tab); uses the press.
  if ui.mpressed and canInput() and mouseIn(r):
    ui.mpressed = false
    true
  else: false

proc mouseBack*(): bool =
  ## The mouse's back side button (X1) was pressed this frame; uses it.
  result = ui.navBack and canInput()
  if result: ui.navBack = false

proc mouseForward*(): bool =
  ## The mouse's forward side button (X2) was pressed this frame; uses it.
  result = ui.navForward and canInput()
  if result: ui.navForward = false

proc takePan*(r: Rect; id = Id(0)): int =
  ## Touch: the pixels a finger dragged vertically over `r` this frame, for
  ## scrolling content; 0 when there is nothing to take -- a sideways
  ## gesture is left to what is around it (`panShare`).
  let k = if id != 0: uint32(id) else: panIdOf(r)
  panShare(k, r, 0, 0, 1 shl 29, 1 shl 30).dy         # (its range unknown: room both ways)

var backAskedAt = -1         # (the last frame someone would have taken Back in: `setBackPreview`)

proc wayKey*(k: KeyCode): KeyCode =
  ## (0.99.60) The arrow key that goes the way `k` does left to right: `keyHit(wayKey(KeyRight))`, on to the next -- the
  ## Left key in a right-to-left window, where the next one is on the left. Any other key, and in what keeps its sides
  ## (`beginKeepSides`: a chart, a text), itself.
  if not mirrorsNow(): k
  elif k == KeyLeft: KeyRight
  elif k == KeyRight: KeyLeft
  else: k

proc wayKey*(): KeyCode =
  ## This frame's key (`ui.key`) as the window reads: KeyRight for the arrow that goes on, KeyLeft for the one back,
  ## whichever side that is. (`case wayKey()` in a control of your own.)
  wayKey(ui.key)

proc keyHit*(k: KeyCode): bool =
  ## `k` was pressed this frame and is not used yet; uses it.
  if k == KeyEsc: backAskedAt = ui.frameNo
  if ui.key == k and not ui.keyUsed and canInput():
    ui.keyUsed = true
    true
  else: false

var wakeFloorMs*: int
  ## The shortest wait for a frame by the clock (`wakeIn`): 0, or 33 while the device saves power
  ## (`retroui/powerwatch`): what moves by itself -- an animation, a fling, a spinner -- at 30
  ## frames a second then; input as quick as ever (0.98).

var wakesAsked: int
  ## (0.99.44: every `wakeIn` counted, the soonest or not -- a `memo` whose code asked for a frame
  ## is not kept, though something before it in the frame asked for one as soon)

var quickTurn: int
  ## (0.99.63) What moves asks for its next frame in 16 ms (`wakeIn(16)`), 60 a second. A phone's system gives such a
  ## frame the screen's next refresh, whatever its rate; a computer's went by the clock, and a list flung on a screen of
  ## 144 Hz moved 60 times a second. This is the screen's own turn then, in whole ms (6 at 144 Hz, 8 at 120, 4 at 240);
  ## 0 where the system paces the frames, on a screen of 75 Hz and less, and while a frame's work takes longer than that.

proc wakeInFrom*(ms: int; file: string; line: int): bool {.discardable.} =
  ## `wakeIn`, told where it was called (for the inspector); true when it is the soonest asked.
  inc wakesAsked
  let ms = if quickTurn > 0 and ms in 15 .. 17: quickTurn else: ms
  let t = ui.now + max(max(1, ms), wakeFloorMs)
  if ui.wakeAt == 0 or t <= ui.wakeAt:
    result = true
    ui.wakeAt = t
    if whyFrames:
      wakeSite = (file, line)
      wakeWhat = ""
      wakeRect = Rect()

template wakeIn*(ms: int) =
  ## Run another frame after `ms` milliseconds even without input. 16: what moves, its next step -- with the screen's next
  ## refresh, 60, 120 or 144 times a second as the screen goes (Android, iOS, a web page; 0.99.63 computers too): go by
  ## `ui.now`, not by how many frames there were.
  const at = instantiationInfo(-1)
  wakeInFrom(ms, at.filename, at.line)

template wakeInShown*(r: Rect; ms: int; what = "") =
  ## `wakeIn` for what changes by itself where it is drawn (an animation, a
  ## clock): only while `r` can be seen -- scrolled out of view or clipped
  ## away, it wakes nothing, and an app at rest takes no time. `what`: what
  ## it is ("a spinner"), for the inspector's "why a frame runs" (0.97).
  ## `r` is where it is drawn this frame, in the clip it is drawn in: ask it where it draws --
  ## inside the pane, before `popClip` --, not before it is placed (an empty `r` wakes nothing).
  ## A window hidden or on another desktop runs no frames at all; its next frame comes when it is
  ## shown again, and what moves picks up from the time then (0.99.9).
  let wr = r
  if intersects(wr, clipRect()) and intersects(wr, rect(0, 0, ui.w, ui.h)):
    const at = instantiationInfo(-1)
    if wakeInFrom(ms, at.filename, at.line) and whyFrames:
      wakeWhat = what
      wakeRect = wr

# ---- a box shown for the first time, a box of another size --------------------------------------

proc onScreen*(r: Rect): bool =
  ## `r` can be seen now: inside the window and the area it is drawn in -- what a scroll panel,
  ## a list or a split pane has scrolled or cut out of sight is not.
  r.w > 0 and r.h > 0 and intersects(r, clipRect()) and intersects(r, rect(0, 0, ui.w, ui.h))

var boxesSeen: Table[Id, tuple[frame: int; shown, appeared, resized: bool; w, h: int]]
  ## (each box asked about: the frame it was last laid out in, whether it showed, its size)

proc boxSeen(id: Id; r: Rect): tuple[appeared, resized: bool] =
  var s = boxesSeen.getOrDefault(id, (-10, false, false, false, -1, -1))
  if s.frame != ui.frameNo:
    # (laid out again the next frame, or after a while away: a box not laid out the frame before
    # did not show then)
    let shown = onScreen(r)
    let was = s.shown and s.frame == ui.frameNo - 1
    s.appeared = shown and not was
    s.resized = s.w >= 0 and (r.w != s.w or r.h != s.h)
    s.shown = shown
    s.w = r.w
    s.h = r.h
    s.frame = ui.frameNo
    boxesSeen[id] = s
    if boxesSeen.len > 4096:
      # (the boxes not laid out for a minute's worth of frames: a page gone)
      var old: seq[Id]
      for k, v in boxesSeen:
        if ui.frameNo - v.frame > 3600: old.add k
      for k in old: boxesSeen.del k
  (s.appeared, s.resized)

proc appearedAt*(id: Id; r: Rect): bool = boxSeen(id, r).appeared
  ## `appeared` for a box of your own id (`idOf`).

proc resizedAt*(id: Id; r: Rect): bool = boxSeen(mixId(id, 77), r).resized
  ## `resized` for a box of your own id (`idOf`).

template appeared*(r: Rect; key = ""): bool =
  ## True the frame the box at `r` comes into sight: the first time it is drawn where it can be
  ## seen, and again each time it is scrolled back into view (or drawn again after a while
  ## away). What to do only for what is seen -- a long list's pictures loaded, a page's
  ## rows counted as read, an animation started. A box in a loop takes a `key` of what it
  ## shows.
  ##
  ## .. code-block:: nim
  ##   for p in photos:
  ##     let r = place(dp(96), dp(96))
  ##     if appeared(r, key = p.path): thumbs.load(p.path)   # (only those scrolled to)
  ##     drawThumb(r, p)
  const at = instantiationInfo(-1, true)
  const site = at.filename & ":" & $at.line & ":" & $at.column & ":"
  appearedAt(makeId(fnv(key, static(fnv(site)))), r)

template resized*(r: Rect; key = ""): bool =
  ## True the frame the box at `r` is laid out at another size than the frame before (the
  ## window or a split pane sized, a panel opened beside it): what was worked out for its
  ## size -- a picture fitted, a chart's layout, text wrapped -- made again then, not each
  ## frame. Not the first time it is laid out.
  const at = instantiationInfo(-1, true)
  const site = at.filename & ":" & $at.line & ":" & $at.column & ":"
  resizedAt(makeId(fnv(key, static(fnv(site)))), r)

# ---- smooth scrolling ------------------------------------------------------------
#
# Every widget that scrolls keeps its position in pixels and hands it to these
# procs: the wheel, the keys and the scroll bars' arrows make it glide to where
# it goes (an ease-out, notches that keep coming add up), a finger moves it
# exactly and a flick keeps it going, slowing down; the scroll bar's thumb and
# anything else that sets the position directly just jumps there. Only the
# scrollers that move are kept (a table by widget id), and frames are asked
# for only while something moves.

var autoFocus* = true
  ## With no widget focused, the first one that can take the focus takes
  ## it, as in a 3.1 dialog. False for programs whose keys go to a canvas
  ## (an image editor, a game): a palette's box then takes the focus only
  ## when clicked. (Dialogs always focus their first control.)

var moreContrast* = false
  ## The look's own colors with stronger edges and words (0.95): secondary words at 7 to 1 and
  ## not 4.5, the hairlines round fields, cards and groups darker, the newer looks' faint rings
  ## always drawn. What a Mac's Increase Contrast and iOS's Darker Colors ask -- followed from
  ## them there, the look kept --; elsewhere a choice of the user's (`appearanceSettings`'s More
  ## contrast), the system's high contrast giving its own colors (`followSystemContrast`).

var smoothScrolling* = true
  ## The wheel, the keys and the scroll bars' arrows scroll with a short glide
  ## and a flicked finger keeps the content moving; false: every scroll jumps
  ## at once (`setSmoothScrolling`, "Smooth scrolling" in
  ## `appearanceSettings`).

proc setSmoothScrolling*(on: bool) =
  ## Turns gliding scrolls and flicks on or off (see `smoothScrolling`).
  smoothScrolling = on

proc easeOut*(t: float): float =
  ## 0 .. 1 eased as `animated` moves: fast at first, then slowing (`t`
  ## kept in 0 .. 1).
  let t = clamp(t, 0.0, 1.0)
  1 - (1 - t) * (1 - t) * (1 - t)

type AnimState = object
  frm, to, cur: float
  t0, ms, seen: int

var anims: Table[Id, AnimState]   # (the values `animated` moves, by where they are asked)
var motionAt = -1_000_000          # (0.99.7: the last frame something moved -- `pageMoving`)
var touchedNow = int.low          # (0.99.32: the frame the person was last at the app -- `restingMs`)

proc restingMs*(): int =
  ## (0.99.32) How long the person has left the app alone -- no press, pointer, key or wheel --,
  ## ms; 0 as they use it (and as it opens).
  if touchedNow == int.low: 0 else: ui.now - touchedNow

proc liveMs*(ms: int): int =
  ## (0.99.32) `ms` for a glide while the person is at the app; 0 -- there at once -- once they
  ## have left it alone two seconds: a live value (a monitor's, each second) then moves in one
  ## frame, not thirty. The dashboard's parts glide so (`countUp`, `ringProgress`, `drawMeter`,
  ## `trendChart`, `pulse`).
  if restingMs() >= 2000: 0 else: ms

proc animatedAt*(id: Id; target: float; ms: int; start = NaN): float =
  ## `animated` for a value of your own id (`idOf`).
  let now = ui.now
  if id notin anims:
    if start.isNaN or start == target or ms <= 0 or not smoothScrolling:
      anims[id] = AnimState(frm: target, to: target, cur: target, t0: now, ms: ms, seen: now)
      return target
    # (the first time, from `start`: a number counting up as a page opens)
    anims[id] = AnimState(frm: start, to: target, cur: start, t0: now, ms: max(1, ms), seen: now)
    wakeIn(16)
    return start
  var a = anims[id]
  if target != a.to:
    a.frm = a.cur
    a.to = target
    a.t0 = now
  a.ms = max(1, ms)
  a.seen = now
  let d = now - a.t0
  if d >= a.ms or ms <= 0 or not smoothScrolling:
    a.cur = a.to                 # (less movement asked, or no time: there at once)
  else:
    a.cur = a.frm + (a.to - a.frm) * easeOut(d / a.ms)     # (fast, then slowing)
    motionAt = now
    wakeIn(16)
  anims[id] = a
  if anims.len > 256:
    # (those not asked for a while are forgotten)
    var old: seq[Id]
    for k, v in anims:
      if now - v.seen > 10_000: old.add k
    for k in old: anims.del k
  a.cur

proc animatingAt*(id: Id): bool =
  ## The value `animatedAt(id, ...)` moves is still on its way (a frame more is coming).
  if id notin anims: return false
  let a = anims[id]
  a.cur != a.to

proc easedSince*(start: int; ms: int; delay = 0): float =
  ## How far a movement that began at `start` (a `ui.now`: when a page
  ## opened) is, 0 .. 1 eased (`easeOut`): 0 for `delay` milliseconds,
  ## then 1 after `ms` more -- frames asked for until then. Things that
  ## follow one another take delays of their own (a bar a year, each 140
  ## ms after the one before). 1 at once when the user asked for less
  ## movement (`smoothScrolling` off).
  if not smoothScrolling: return 1.0
  let el = ui.now - start - delay
  if el < max(1, ms): wakeIn(16)
  easeOut(el / max(1, ms))

var
  pageOpenedAt = -1      # (0.99.32: when the page shown opened -- `pageOpened`)
  pageLeaving* = false
    ## (0.99.32) A page that goes is drawn now (`navPages`): what rises as a page opens (`risen`)
    ## stands where it is.

proc notePageOpened*() =
  ## (0.99.32) A page opened now: `bottomNav`'s and `navRail`'s places through `navPages`, the
  ## pages of `retroui/pages` as they say `pagesChanged`; an app switching pages its own way
  ## says it -- what rises in as a page opens (`risen`) starts again.
  pageOpenedAt = ui.now
  ui.redraw = true

proc pageOpened*(): int =
  ## (0.99.32) When the page shown opened (a `ui.now`): the app's first frame, else the last
  ## `notePageOpened`. What comes in as the page opens is timed from it (`risen`, `easedSince`).
  if pageOpenedAt < 0: pageOpenedAt = ui.now
  pageOpenedAt

template animated*(target: float; ms = 200; key = ""; start = NaN): float =
  ## `target`, reached smoothly: when it changes, the value glides from
  ## where it was to it in `ms` milliseconds (fast at first, then slowing),
  ## a frame at a time; at once when the user asked for less movement
  ## (`smoothScrolling` off). The first time it is `target` at once -- or,
  ## with `start`, glides there from `start` (a score counting up as its
  ## page opens). Each call is its own value, by where it is in the code
  ## (and `key`, for one call in a loop):
  ##
  ## .. code-block:: nim
  ##   let x = animated(if panelOpen: 0.0 else: -260.0)   # a panel sliding in
  ##   let a = animated(if hovering: 1.0 else: 0.0, 120)  # a glow fading
  ##   let n = animated(score.float, 800, start = 0)      # counting up
  const at = instantiationInfo(-1, true)
  const site = at.filename & ":" & $at.line & ":" & $at.column & ":"
  animatedAt(makeId(fnv(key, static(fnv(site)))), target, ms, start)

type CaptionButtons* = enum
  ## The buttons at the right of the title bars the toolkit draws: the 3.1
  ## frame's (`setClassicFrame`), a dialog's, a window's in an `mdiArea`,
  ## the caption bar of a window besides the app's (`captionButtons`).
  cbWin95 = "win95"   ## minimize, maximize (restore) and close, _ □ X, as
                      ## Windows 95 has them (the default)
  cbWin31 = "win31"   ## Windows 3.1's: minimize and maximize as triangles,
                      ## no close button (the control-menu box closes)

type UiLook* = enum
  ## How the controls are drawn (`uiLook`), in whatever color scheme.
  lookClassic = "classic"  ## as Windows 3.1 drew them: black outlines, raised gray faces (the default)
  lookGlass = "glass"      ## as frosted glass: rounded, see-through faces, hairlines, soft
                           ## shadows, the scheme's highlight on what is on -- the same sizes, so
                           ## nothing moves (the high-contrast schemes stay Classic)
  lookGloss = "gloss"      ## glossy, as phones drew it in 2012: a shine on the top half of each
                           ## face, deep outlines, title and navigation bars lit from above, what
                           ## is on in the highlight's gloss, its menus as popover lists -- the
                           ## bars and the blue parts in the hue of the scheme's highlight
                           ## (`GlossLight`, `GlossDark`)
  lookHarmony = "harmony"  ## (0.90) flat: plain faces of one color each, no outline, light or
                           ## shadow -- gray pills of buttons with their labels in the
                           ## highlight, white cards on a light gray window, a switch, a radio
                           ## button, a check box in the highlight --, rounded as Glass is and
                           ## the same sizes; the quickest of the rounded looks to draw, and the
                           ## easiest to make one's own: its colors are the scheme's
                           ## (`HarmonyLight`, `HarmonyDark`)
  lookWeb = "web"          ## (0.99.44) as today's web apps draw theirs (shadcn/ui's way): flat faces with
                           ## a hairline round each, a dark capsule-cornered button that matters
                           ## most, white fields with a ring when the keys are in them, quiet gray
                           ## tracks with the chosen part white on them, cards with a soft shadow --
                           ## the look's colors and corners named by its tokens (`WebTokens`,
                           ## `useWebTokens`), its controls drawn by its styles, which an app's own
                           ## win (`buttonStyle`...). `WebLight`, `WebDark`
  lookLumen = "lumen"      ## (0.99.46) as Windows 11's apps draw theirs (WinUI 3): soft layers of
                           ## near white, corners of 4 and 8, a button's foot a shade darker, a
                           ## text box underlined in the accent while it has the keys, a short bar
                           ## of the accent beside what is chosen, knobs that grow under the
                           ## pointer -- from WinUI's own measures (`retroui/lumen`).
                           ## `LumenLight`, `LumenDark`, `useLumenAccent`

const retroLooks* {.strdefine.} = ""
  ## (0.99.47) `-d:retroLooks=classic` -- or `harmony`, `lumen,web`: only these looks are in the
  ## program (Classic always is), the drawing of the others left out: an app that shows one look is
  ## smaller by the rest. Empty: all of them.

const builtLooks*: set[UiLook] = block:
  ## (0.99.47) The looks this program was built with (`-d:retroLooks`).
  var s = {lookClassic}
  for l in UiLook:
    for w in retroLooks.split(','):
      if w.strip.toLowerAscii == $l: s.incl l
  if retroLooks.len == 0: {low(UiLook) .. high(UiLook)} else: s

var uiLook* = when defined(android) or defined(ios): lookGlass else: lookClassic
  ## The look of the controls (`UiLook`): Windows 3.1's (Classic) on a computer, Glass (in
  ## `GlassLight` or `GlassDark`, as the system is light or dark) on Android and iOS -- as phones
  ## draw their controls now; Gloss, iOS 6's, one choice away (0.95: Gloss before). Set it
  ## before `startApp` for the app's own default (with its own schemes: `lookSchemes`); the
  ## user's choice ("Look" in `appearanceSettings`) is kept with the look (`storeAppearance`)
  ## and wins.

var systemColors* = defined(android) or defined(ios) or defined(macosx)
  ## The colors light or dark as the system is (its dark theme, its Dark appearance): the look's
  ## own two (`lookSchemes`), changed over when the system's changes -- on Android and iOS, phones
  ## and tablets, and on a Mac (0.95: Mac apps follow its Light and Dark appearance), unless the
  ## user picked a scheme of their own ("Light or dark as the system" in
  ## `appearanceSettings`, kept with the look; picking a color scheme there turns it off). An
  ## app's own theme (not one of `builtinThemes`) is left as it is, and so is $RETRO_THEME.

var glassEffect* = true
  ## In the Glass look, the modern glass effect: the tab bar a capsule of glass floating over the
  ## content, which runs on under it and shows through it blurred, and the surfaces that float --
  ## menus, dialogs, sheets, alerts, the side menu, the bars' buttons -- glass with its edges lit
  ## and a sheen of light down from its top (`glassSurface`). False: Glass as before, the tab bar
  ## standing on a band of its own. The user's choice ("Glass effect" in `appearanceSettings`) is
  ## kept with the look and wins.

var glassTint* = 0.5
  ## The glass effect's glass from clear to tinted, 0.0 .. 1.0: clear lets what is under it show
  ## the most -- sharper, bent at its edges as through a lens --; tinted is frosted, the easiest
  ## to read over busy pictures. The user's "Glass" slider (`appearanceSettings`) wins.

var glassSolid* = false
  ## Reduce transparency: the glass effect's surfaces solid -- the bars, menus, sheets and
  ## buttons keep their shapes, edges and light, and nothing shows through them. Follows the
  ## system's setting ("Reduce transparency", "Transparency effects" off) when the app starts.

var frostedGlass* = true
  ## In the Glass look, menus, dialogs and the lists a combo box drops down show what is under
  ## them blurred through their faces, as frosted glass (`backdropBlur`); false: their faces
  ## plain -- less to draw, and easier to read for some. The user's choice ("See-through menus
  ## and dialogs" in `appearanceSettings`) is kept with the look and wins.

var fadeScrolling* = true
  ## In the Glass, Gloss and Harmony looks, what scrolls out of sight at a list's or a page's top
  ## and foot fades into what is under it (`scrollFade`) instead of being cut off in a line, as
  ## HarmonyOS's lists do (0.92); false: cut off, as before. The user's choice ("Fading edges"
  ## in `appearanceSettings`) is kept with the look.

proc glassLook*(): bool {.inline.} =
  ## The controls drawn in one of the newer looks now -- Glass or Gloss, which share their
  ## shapes (rounded faces and fields, a segmented track for a page's tabs, cards for groups)
  ## and differ in how a face is lit (`glossLook`): `uiLook` is not Classic
  ## and the scheme is not one of the high-contrast ones (their clear black and white edges kept).
  when builtLooks == {lookClassic}: false
  else:
    uiLook != lookClassic and ui.theme.select != HighContrast.select and
      ui.theme.select != HighContrastWhite.select

proc overlayBars*(): bool {.inline.} =
  ## A page's scroll bar is a thin line over its content, taking no room, shown while the page
  ## moves and fading a second after, as phones show it: the newer looks on a touch screen (the
  ## finger moves the page). The window's own page, panels and lists in the kit do it.
  glassLook() and ui.touch

proc barRoom*(): int {.inline.} =
  ## (0.99.49) What the scroll bar of a framed view (`viewBar`) takes of its room: a bar's width, its
  ## line on the frame's; none with a phone's thin line, which is over the content.
  if overlayBars(): 0 else: SbW - 1

proc pageBarW(): int {.inline.} =
  ## (the room the window's page bar takes beside the content)
  if ui.pageOn and not overlayBars(): SbW else: 0

var appNavBars* = false
  ## The app draws navigation bars of its own (`navBar`) on phones and tablets: in the Glass
  ## and Gloss looks the window's caption is left out there -- the status bar over the
  ## app in its bars' color --, as phone apps are. (Classic keeps the 3.1 caption.)

proc glossLook*(): bool {.inline.} =
  ## The controls drawn in the Gloss look now (`uiLook`; not with a high-contrast scheme).
  lookGloss in builtLooks and uiLook == lookGloss and glassLook()

proc lumenLook*(): bool {.inline.} =
  ## (0.99.46) The controls drawn in the Lumen look now (`uiLook`; not with a high-contrast
  ## scheme): Windows 11's, by `retroui/lumen`.
  lookLumen in builtLooks and uiLook == lookLumen and glassLook()

proc flatLook*(): bool {.inline.} =
  ## The controls drawn in the Harmony look now (`uiLook`; not with a high-contrast scheme): the
  ## newer looks' shapes (`glassLook`), each face one plain color -- no outline, light, shine or
  ## shadow, nothing blurred. (0.99.44) The Web look is flat too (`webLook`), its lines its styles'.
  uiLook in {lookHarmony, lookWeb, lookLumen} * builtLooks and glassLook()

proc webLook*(): bool {.inline.} =
  ## (0.99.44) The controls drawn in the Web look now (`uiLook`; not with a high-contrast scheme):
  ## flat (`flatLook`), each kind by the look's own style from the scheme's colors (`webStyles`).
  lookWeb in builtLooks and uiLook == lookWeb and glassLook()

proc phoneLook*(): bool {.inline.} =
  ## The controls drawn in a look made for phones and tablets now -- Glass, Gloss or Harmony
  ## (`uiLook`; not with a high-contrast scheme): on Android and iOS dialogs open as pages in them
  ## (`dialogPages`). (Touch sizes on a tablet are every look's but Classic's: `fingers`.)
  uiLook in {lookGlass, lookGloss, lookHarmony} and glassLook()

proc fingerLook(): bool {.inline.} = uiLook != lookClassic
  # (a look whose controls are a finger's on a tablet: with a high-contrast scheme too)

var glossPinstripes* = false
  ## In the Gloss look on a light window, the window's thin upright stripes, a shade lighter
  ## than its color, as iOS 6's settings had them (true); its color plain (false, the default).

proc pinstripes(w, h: int) =
  ## (Gloss: the window's stripes, `glossPinstripes`)
  let c = ui.theme.window
  if (int(c.r) * 3 + int(c.g) * 6 + int(c.b)) div 10 < 150: return
  template up(v: uint8; k: int): uint8 = uint8(min(255, int(v) + k))
  let lite = Color(r: up(c.r, 6), g: up(c.g, 6), b: up(c.b, 5), a: 255)
  let period = max(5, dp(7))
  let sw = max(2, period * 3 div 7)
  var x = 0
  while x < w:
    fill(rect(x, 0, sw, h), lite)
    x += period

proc toHsl*(c: Color): tuple[h, s, l: float] =
  ## Hue 0..360, saturation and luminosity 0..1. (Here from `extras` since 0.99.44: the Web look's
  ## schemes are made with them, `webAccent`.)
  let r = c.r.float / 255
  let g = c.g.float / 255
  let b = c.b.float / 255
  let mx = max(r, max(g, b))
  let mn = min(r, min(g, b))
  result.l = (mx + mn) / 2
  let d = mx - mn
  if d < 1e-9: return
  result.s = if result.l > 0.5: d / (2 - mx - mn) else: d / (mx + mn)
  var h = if mx == r: (g - b) / d + (if g < b: 6.0 else: 0.0)
          elif mx == g: (b - r) / d + 2
          else: (r - g) / d + 4
  result.h = h * 60

proc fromHsl*(h, s, l: float): Color =
  ## The color of hue `h` (0..360), saturation and luminosity `s`, `l` (0..1).
  proc hue(p, q, t0: float): float =
    var t = t0
    if t < 0: t += 1
    if t > 1: t -= 1
    if t < 1 / 6: p + (q - p) * 6 * t
    elif t < 1 / 2: q
    elif t < 2 / 3: p + (q - p) * (2 / 3 - t) * 6
    else: p
  let s = clamp(s, 0.0, 1.0)
  let l = clamp(l, 0.0, 1.0)
  if s <= 0:
    let v = uint8(round(l * 255))
    return color(v, v, v)
  let q = if l < 0.5: l * (1 + s) else: l + s - l * s
  let p = 2 * l - q
  let hh = (h mod 360) / 360
  color(uint8(round(hue(p, q, hh + 1 / 3) * 255)), uint8(round(hue(p, q, hh) * 255)),
        uint8(round(hue(p, q, hh - 1 / 3) * 255)))

type
  WebTokens* = object
    ## (0.99.44) The Web look's colors by the names shadcn/ui gives them (its CSS variables): a
    ## scheme of the look is made from them (`webScheme`, `useWebTokens`). `webTokens` has the
    ## presets; change any field after.
    background*, foreground*: Color          ## the page and its words
    card*, cardForeground*: Color            ## a card's face and words
    popover*, popoverForeground*: Color      ## menus', popovers' and tooltips' ...
    primary*, primaryForeground*: Color      ## what matters most: the default button, what is on
    secondary*, secondaryForeground*: Color  ## a quieter button's face, a badge's
    muted*, mutedForeground*: Color          ## tracks, quiet faces; quieter words
    accent*, accentForeground*: Color        ## a row or an item under the pointer, chosen
    destructive*: Color                      ## what deletes, what failed
    border*, input*, ring*: Color            ## lines, a field's line, the ring round what has the keys
  WebBase* = enum
    ## (0.99.44) shadcn/ui's base colors: the grays a Web scheme is made of.
    wbZinc = "zinc", wbSlate = "slate", wbStone = "stone", wbNeutral = "neutral", wbGray = "gray"
  WebColor* = enum
    ## (0.99.44) ... and the color of what matters most: the base's own (near black, near white in
    ## the dark), or one of shadcn/ui's.
    wcBase = "base", wcBlue = "blue", wcGreen = "green", wcOrange = "orange", wcRed = "red",
    wcRose = "rose", wcViolet = "violet", wcYellow = "yellow"

var
  webSchemes*: tuple[light, dark: Theme] = (WebLight, WebDark)
    ## (0.99.44) The Web look's two schemes (`lookSchemes(lookWeb)`), `useWebTokens`'.
  lumenSchemes*: tuple[light, dark: Theme] = (LumenLight, LumenDark)
    ## (0.99.46) The Lumen look's two schemes (`lookSchemes(lookLumen)`), `useLumenAccent`'s.
  webRadius* = 10.0
    ## (0.99.44) The Web look's corners, design pixels (shadcn/ui's --radius: 0.625rem): a button's,
    ## a field's, a menu's; a card's six more, a sheet's ten more; a badge, a switch, a slider round.

proc webTokens*(base = wbZinc; color = wcBase; dark = false): WebTokens =
  ## (0.99.44) shadcn/ui's tokens for a base gray and a color, light or dark: `webTokens(wbSlate,
  ## wcBlue)`. Change a field after (`t.primary = color(...)`), then `useWebTokens`.
  # (each base's 50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 950)
  let g = case base
    of wbZinc: [color(250, 250, 250), color(244, 244, 245), color(228, 228, 231), color(212, 212, 216),
                color(161, 161, 170), color(113, 113, 122), color(82, 82, 91), color(63, 63, 70),
                color(39, 39, 42), color(24, 24, 27), color(9, 9, 11)]
    of wbSlate: [color(248, 250, 252), color(241, 245, 249), color(226, 232, 240), color(203, 213, 225),
                 color(148, 163, 184), color(100, 116, 139), color(71, 85, 105), color(51, 65, 85),
                 color(30, 41, 59), color(15, 23, 42), color(2, 6, 23)]
    of wbStone: [color(250, 250, 249), color(245, 245, 244), color(231, 229, 228), color(214, 211, 209),
                 color(168, 162, 158), color(120, 113, 108), color(87, 83, 78), color(68, 64, 60),
                 color(41, 37, 36), color(28, 25, 23), color(12, 10, 9)]
    of wbNeutral: [color(250, 250, 250), color(245, 245, 245), color(229, 229, 229), color(212, 212, 212),
                   color(163, 163, 163), color(115, 115, 115), color(82, 82, 82), color(64, 64, 64),
                   color(38, 38, 38), color(23, 23, 23), color(10, 10, 10)]
    of wbGray: [color(249, 250, 251), color(243, 244, 246), color(229, 231, 235), color(209, 213, 219),
                color(156, 163, 175), color(107, 114, 128), color(75, 85, 99), color(55, 65, 81),
                color(31, 41, 55), color(17, 24, 39), color(3, 7, 18)]
  let white = color(255, 255, 255)
  if not dark:
    result = WebTokens(background: white, foreground: g[10], card: white, cardForeground: g[10],
      popover: white, popoverForeground: g[10], primary: g[9], primaryForeground: g[0],
      secondary: g[1], secondaryForeground: g[9], muted: g[1], mutedForeground: g[5],
      accent: g[1], accentForeground: g[9], destructive: color(239, 68, 68),
      border: g[2], input: g[2], ring: g[4])
  else:
    result = WebTokens(background: g[10], foreground: g[0], card: g[10], cardForeground: g[0],
      popover: g[10], popoverForeground: g[0], primary: g[0], primaryForeground: g[9],
      secondary: g[8], secondaryForeground: g[0], muted: g[8], mutedForeground: g[4],
      accent: g[8], accentForeground: g[0], destructive: color(220, 38, 38),
      border: g[8], input: g[8], ring: g[6])
  # (a color of shadcn/ui's for what matters most: its 600 light, its 500 dark -- yellow's 400)
  let c = case color
    of wcBase: Color()
    of wcBlue: (if dark: color(59, 130, 246) else: color(37, 99, 235))
    of wcGreen: (if dark: color(34, 197, 94) else: color(22, 163, 74))
    of wcOrange: (if dark: color(249, 115, 22) else: color(234, 88, 12))
    of wcRed: (if dark: color(239, 68, 68) else: color(220, 38, 38))
    of wcRose: (if dark: color(244, 63, 94) else: color(225, 29, 72))
    of wcViolet: (if dark: color(139, 92, 246) else: color(124, 58, 237))
    of wcYellow: color(250, 204, 21)
  if c.a != 0:
    result.primary = c
    result.primaryForeground = if color == wcYellow or (dark and color == wcGreen): g[9] else: g[0]
    result.ring = c

proc webAccent*(accent: Color; dark = false): WebTokens =
  ## (0.99.44) A whole Web scheme from one color, the only one an app need choose: it on what
  ## matters most -- the default button, what is on, a chosen row, the ring round what has the
  ## keys -- with words dark or light on it by how bright it is; the page, the cards, the lines and
  ## the words gray, warmed or cooled a little toward its hue (as much as it is vivid), so all of it
  ## belongs together. `useWebAccent` puts its light and dark on.
  ##
  ## .. code-block:: nim
  ##   useWebAccent(color(232, 155, 60))     # amber: warm grays, cream words in the dark
  let (h, vivid, _) = toHsl(accent)
  proc g(s, l: float): Color = fromHsl(h, s * vivid, l)
  proc mix(a, b: Color; t: float): Color =
    color(uint8(a.r.float + (b.r.float - a.r.float) * t), uint8(a.g.float + (b.g.float - a.g.float) * t),
          uint8(a.b.float + (b.b.float - a.b.float) * t))
  let bright = (int(accent.r) * 299 + int(accent.g) * 587 + int(accent.b) * 114) div 1000 > 150
  if dark:
    let bg = g(0.08, 0.045)
    let fg = g(0.45, 0.92)
    let raised = g(0.11, 0.105)
    result = WebTokens(background: bg, foreground: fg, card: g(0.10, 0.075), cardForeground: fg,
      popover: raised, popoverForeground: fg, primary: accent,
      primaryForeground: (if bright: bg else: g(0.3, 0.98)), secondary: raised, secondaryForeground: fg,
      muted: raised, mutedForeground: g(0.08, 0.58), accent: mix(raised, fg, 0.06), accentForeground: fg,
      destructive: color(224, 82, 82), border: mix(bg, fg, 0.12), input: mix(bg, fg, 0.15), ring: accent)
  else:
    let fg = g(0.20, 0.07)
    let muted = g(0.18, 0.94)
    result = WebTokens(background: g(0.25, 0.975), foreground: fg, card: color(255, 255, 255),
      cardForeground: fg, popover: color(255, 255, 255), popoverForeground: fg, primary: accent,
      primaryForeground: (if bright: fg else: color(255, 255, 255)), secondary: muted,
      secondaryForeground: fg, muted: muted, mutedForeground: g(0.07, 0.42), accent: muted,
      accentForeground: fg, destructive: color(220, 38, 38), border: g(0.14, 0.885),
      input: g(0.14, 0.85), ring: accent)

proc webScheme*(t: WebTokens): Theme =
  ## (0.99.44) A color scheme of the Web look made from its tokens -- a page, its words, its lines,
  ## what matters most -- for `ui.theme`, `schemePair` or `useWebTokens`.
  Theme(window: t.background, text: t.foreground, face: t.secondary, light: t.background,
        shadow: t.input, frame: t.border, select: t.primary, selectText: t.primaryForeground,
        gray: t.mutedForeground, field: t.background, fieldText: t.foreground, scroll: t.background,
        tip: t.primary, tipText: t.primaryForeground, line: t.border, edge: t.input, link: t.primary,
        hover: t.accent, face2: t.card, inactiveTitle: t.background,
        inactiveTitleText: t.mutedForeground, accent: t.primary, accentText: t.primaryForeground,
        bad: t.destructive)

proc lookSchemes*(look: UiLook): tuple[light, dark: Theme] =
  ## The color schemes made for `look` (Classic's: Classic and Dark).
  case look
  of lookClassic: (Classic, Dark)
  of lookGlass: (GlassLight, GlassDark)
  of lookGloss: (GlossLight, GlossDark)
  of lookHarmony: (HarmonyLight, HarmonyDark)
  of lookWeb: webSchemes
  of lookLumen: lumenSchemes

proc useWebTokens*(light, dark: WebTokens; radius = webRadius) =
  ## (0.99.44) The Web look's two schemes made from tokens -- `webTokens(wbSlate, wcBlue)` and its
  ## dark one, any field changed (`t.primary = color(...)`) -- and its corners: `lookSchemes(lookWeb)`
  ## from now on, the window in the new one at once when it shows one of the look's. Before `app`,
  ## or when the user picks a color.
  ##
  ## .. code-block:: nim
  ##   uiLook = lookWeb
  ##   useWebTokens(webTokens(wbZinc, wcViolet), webTokens(wbZinc, wcViolet, dark = true), radius = 8)
  let was = webSchemes
  webSchemes = (webScheme(light), webScheme(dark))
  webRadius = radius
  if ui.theme == was.light: ui.theme = webSchemes.light
  elif ui.theme == was.dark: ui.theme = webSchemes.dark
  ui.force = true

proc useWebAccent*(accent: Color; radius = webRadius) =
  ## (0.99.44) The Web look in one color: its light and dark schemes made from it (`webAccent`),
  ## and its corners -- `useWebTokens(webAccent(accent), webAccent(accent, dark = true), radius)`.
  useWebTokens(webAccent(accent), webAccent(accent, dark = true), radius)

proc useLumenAccent*(accent: Color) =
  ## (0.99.46) The Lumen look's accent, one color as a person picks it in Windows' settings: a
  ## shade deeper to fill with on the light scheme, a tint of it on the dark one, deeper and
  ## lighter again for links -- and white or black words on it as each reads. Before `app`, or
  ## when the user picks one. Its own is Windows' blue.
  ##
  ## .. code-block:: nim
  ##   uiLook = lookLumen
  ##   useLumenAccent(color(16, 137, 62))     # green
  let was = lumenSchemes
  let (h, s, l) = toHsl(accent)
  proc ink(c: Color): Color =
    if (int(c.r) * 299 + int(c.g) * 587 + int(c.b) * 114) div 1000 > 140: color(1, 1, 1) else: color(255, 255, 255)
  let fillL = fromHsl(h, s, min(l * 0.905, 0.46))
  let fillD = fromHsl(h, s, clamp(l + (1 - l) * 0.4, 0.55, 0.8))
  lumenSchemes = (LumenLight, LumenDark)
  template put(t: var Theme; c, words: Color) =
    t.select = c
    t.selectText = ink(c)
    t.accent = c
    t.accentText = ink(c)
    t.link = words
  put(lumenSchemes.light, fillL, fromHsl(h, s, min(l * 0.69, 0.3)))
  put(lumenSchemes.dark, fillD, fromHsl(h, s, clamp(l + (1 - l) * 0.66, 0.7, 0.9)))
  if ui.theme == was.light: ui.theme = lumenSchemes.light
  elif ui.theme == was.dark: ui.theme = lumenSchemes.dark
  ui.force = true

var captionButtons* = cbWin95
  ## The title bars' buttons (`CaptionButtons`). Set it before `startApp`
  ## for the app's own default; the user's choice ("Title bar buttons" in
  ## `appearanceSettings`) is kept with the look (`storeAppearance`) and
  ## wins. A title bar the system draws keeps the system's buttons, and a
  ## phone's caption bar has no close button in either (Back closes).

type
  ScrollMode = enum smIdle, smGlide, smFling, smFinger, smPad
  ScrollAnim = object
    mode: ScrollMode
    pos, fromPos, target: float   ## pixels
    t0, lastT: int                ## when the glide began; the fling's last step
    vel: float                    ## a fling's speed, pixels per millisecond
    lastF: float                  ## (0.99.63: `lastT` on the frames' even clock, `ui.nowFine`; 0 none yet)
    dur: int                      ## a glide's length (0: GlideMs; a snap's: `ScrollFeel.snapMs`)
    shown: int                    ## the position handed out last
    samples: array[8, tuple[t: int; d: float]]   ## a finger's last moves
    n: int

const
  GlideMs = 150                   ## how long a glide takes
  FlingMin = 0.05                 ## px/ms: slower than this, a flick stops
  StepMs = 16                     ## frames while something moves: ~60 a second, in
                                  ## step with most screens (13 ms beat against
                                  ## 60 Hz: every 4th shown frame moved twice)

type
  Overscroll* = enum
    ## (0.99.4) What a finger's pull, or a flick, past a scroller's end does (`ScrollFeel`).
    osNone = "none"               ## it stops at the end (Windows, Linux)
    osBounce = "bounce"           ## the content goes on past, held back, and springs back (iOS, macOS)
    osStretch = "stretch"         ## the content gives a little at that end, and comes back quickly
                                  ## (Android: its stretch, as the eye takes it)
  ScrollFeel* = object
    ## (0.99.4) How scrolling feels -- one standard per system, the same for every scroller of the
    ## kit's (panels, lists, shelves) and of the app's (`scrollPan`, `scrollTick`, `scrollSnap`).
    flingTau*: float              ## a flick slows down by e every this many ms (iOS's 0.998 a ms:
                                  ## 500; Android's 325)
    overscroll*: Overscroll       ## past an end (on a touch screen)
    pullResist*: float            ## how much of a finger's move past the end the content follows
    springMs*: float              ## how soon it comes back (its spring's time constant, ms)
    snapMs*: int                  ## a snap's glide to its stop (`scrollSnap`)

proc platformScrollFeel*(name = ""): ScrollFeel =
  ## (0.99.4) The scrolling of a system: `name` "ios" (and macOS), "android", "desktop"
  ## (Windows, Linux); "" this one's.
  let n = if name.len > 0: name
          elif defined(ios) or defined(macosx): "ios"
          elif androidApp or defined(android): "android"
          else: "desktop"
  case n
  of "ios": ScrollFeel(flingTau: 500, overscroll: osBounce, pullResist: 0.55, springMs: 75, snapMs: 300)
  of "android": ScrollFeel(flingTau: 325, overscroll: osStretch, pullResist: 0.3, springMs: 45, snapMs: 250)
  else: ScrollFeel(flingTau: 325, overscroll: osNone, pullResist: 0, springMs: 60, snapMs: 200)

var scrollFeel* = platformScrollFeel(getEnv("RETRO_SCROLL"))
  ## (0.99.4) How scrolling feels here (`platformScrollFeel`): the system's own, or another's to
  ## try -- $RETRO_SCROLL "ios", "android" or "desktop", or set it before `startApp`.

var
  scrollAnims: Table[uint32, ScrollAnim]
  scrollSnaps: Table[uint32, tuple[stops: seq[int]; every: int; paging: bool; frame: int]]
  flingCaught: bool               ## the press now stopped a moving list
  flingEnds: Table[uint32, (float, int)] ## a fling that ran into an end: its speed then (px/ms), the frame

proc flingHitEnd*(id: Id): float =
  ## How fast the scroller `id`'s flick was going (pixels a millisecond: less than 0 toward its
  ## top) when it ran into an end this frame -- 0 otherwise; asked once. A page on a touch screen
  ## goes on past the end by as much, and springs back.
  let k = uint32(id)
  if flingEnds.hasKey(k):
    let (v, f) = flingEnds[k]
    flingEnds.del(k)
    if f == ui.frameNo: result = v

proc scrollSnap*(id: Id; stops: openArray[int]; paging = false) =
  ## (0.99.4) The scroller `id` comes to rest on one of `stops` -- its positions, in order: a
  ## shelf's posters', a pager's pages' -- when a finger lets go of it: the one nearest to where
  ## its flick would have taken it, or with `paging` the next one along from where the finger
  ## took it, one at a time (as iOS's paging and Android's pagers). It glides there
  ## (`ScrollFeel.snapMs`). Call it each frame, before `scrollPan`.
  let k = uint32(id)
  if stops.len == 0:
    scrollSnaps.del(k)
    return
  var e = scrollSnaps.getOrDefault(k)
  e.frame = ui.frameNo
  e.paging = paging
  e.every = 0
  if e.stops != stops: e.stops = @stops
  scrollSnaps[k] = e

proc scrollSnap*(id: Id; every: int; paging = false) =
  ## (0.99.4) `scrollSnap` on a stop each `every` pixels (0, every, 2 * every...: a shelf's
  ## posters, a pager's pages of one width) -- however many there are, nothing kept of each.
  let k = uint32(id)
  if every <= 0:
    scrollSnaps.del(k)
    return
  scrollSnaps[k] = (@[], every, paging, ui.frameNo)

proc snapGoal(k: uint32; here, start, speed: float): int =
  ## (the stop a let-go scroller comes to rest on; -1: it has none)
  let sn = scrollSnaps.getOrDefault(k)
  if (sn.stops.len == 0 and sn.every <= 0) or sn.frame < ui.frameNo - 1: return -1
  let n = if sn.every > 0: high(int) div 2 else: sn.stops.len
  proc at(i: int): int = (if sn.every > 0: i * sn.every else: sn.stops[i])
  proc nearest(x: float): int =
    if sn.every > 0: return max(0, int(round(x / float(sn.every))))
    var best = 0
    for i, s in sn.stops:
      if abs(float(s) - x) < abs(float(sn.stops[best]) - x): best = i
    best
  if not sn.paging: return at(nearest(here + speed * scrollFeel.flingTau))
  let i0 = nearest(start)
  var dir = 0
  if abs(speed) > FlingMin: dir = (if speed > 0: 1 else: -1)
  else:
    # (slow: past half the way to the next one, it is that one)
    dir = clamp(nearest(here) - i0, -1, 1)
  at(clamp(i0 + dir, 0, n - 1))

proc scrollCaught*(): bool = flingCaught
  ## The finger that went down last stopped a list that was still moving
  ## (its tap only stops it: it does not pick an item).

proc dragsAlong*(hit: Hit; id: Id; way = dwAcross): bool =
  ## (0.99.52) For a control of your own that is dragged one way only -- a slider, a strip --, `hit` its
  ## `interact`'s: true while its value follows the pointer. The mouse's: from the press on. A finger's: once it
  ## has gone a few pixels `way`; one that goes the other way first moves the page, and the value stays as it
  ## was. Let go of where it went down, a tap, it is true that once: what a press there sets.
  ##
  ## .. code-block:: nim
  ##   let r = place(available(), dp(24))
  ##   let id = idOf("balance")
  ##   let hit = interact(id, r)
  ##   if hit.dragsAlong(id): balance = clamp((hit.x - r.x) / r.w, 0.0, 1.0)
  if ui.active == id and ui.mouseDown:
    if not ui.fingerDown: ui.dragsActive = true
    if ui.dragsActive: return true
    ui.dragBy = id
    ui.dragWay = way
  elif ui.released and ui.fingerDown and hit.clicked and (ui.dragBy == id or ui.pressed):
    # (one that stopped a page on its way only stops it: `scrollCaught`)
    ui.dragBy = Id(0)
    result = not scrollCaught() and abs(ui.mx - ui.panFrom.x) <= dp(TouchSlop) and
             abs(ui.my - ui.panFrom.y) <= dp(TouchSlop)

proc scrolling*(id: Id): bool = scrollAnims.hasKey(uint32(id))
  ## The scroller `id` is gliding, flying on after a flick or under a finger.

var pauseHooks*: seq[proc () {.nimcall.}]
  ## Called as the app goes to the background (a phone's Home, another app over it): what must be
  ## kept is written now -- the system may end it there without a word (`keepState`).

var shareTextHook*: proc (text: string): bool {.nimcall.}
  ## (0.99.43) `retroui/system`'s `share`, for the kit's own menus (Share for a page's selection):
  ## set when the app imports it. (A hook, not an import: Retro Mail's Windows build looked
  ## Windows' share up by name through it -- test_winimports.)

var backHooks*: seq[proc () {.nimcall.}]
  ## (0.99.43) Called as the app comes back to the front -- from the background, or its window
  ## given the focus again: what the system may have changed meanwhile asked anew (its light or
  ## dark look, Jamra's).

var holdFrameHooks*: seq[proc (): bool {.nimcall.}]
  ## (the kit's modules: true while nothing the app draws can be seen -- the screen off, the
  ## floating window hidden --: no frames by the clock then, only for input; 0.87)

proc framesHeld*(): bool =
  ## Nothing the app draws can be seen now -- the screen is off, its floating window hidden:
  ## the kit runs no frames for `wakeIn` meanwhile (input still comes), and an app's own work
  ## for the screen can wait too (0.87).
  for h in eachHook(holdFrameHooks):
    if h(): return true

var endHooks*: seq[proc () {.nimcall.}]
  ## Called once as the app ends (the frame loop's last `beginFrame`), while all its variables
  ## are still there -- what must be kept is written now (`keepState`).
var endHooksRan: bool

var
  helpModeOn: bool                                  # (What's This?: the next click asks)
  helpTips: seq[tuple[r: Rect; text: string; own: bool]]   # (this frame's helps, `helpText`)
  helpPress: tuple[on: bool; x, y: int]              # (... the click that asked)
  helpUp: bool                                      # (its release: taken too)
  helpCard: tuple[on: bool; text: string; at: Rect]  # (the help shown, under `at`)

var fineScroll* = getEnv("RETRO_FINE_SCROLL") != "0"
  ## (0.99.59) A view that glides, flies on or follows a finger moves by the screen's own pixels, not by the layout's
  ## units (two to four of them on a phone). `v` is the nearest unit; what is left is `scrollFine`'s. Off:
  ## by whole units, as before.

proc setFineScroll*(on: bool) =
  ## (0.99.59) Views moving by the screen's own pixels, or by whole units of the layout, from now on (`fineScroll`:
  ## read it).
  fineScroll = on

var finePlaces: Table[uint32, tuple[v: int32; f: float32]]
  ## (0.99.59: the scrollers that stand between two units: at `v`, and `f` of a unit on)

proc fineAt(k: uint32; v: int): float =
  ## (how much further than `v` scroller `k` is: -0.5 .. 0.5 of a unit; 0 once something else moved it)
  finePlaces.withValue(k, p):
    if p.v == int32(v): return float(p.f)

proc noteFine(k: uint32; v: int; exact: float) =
  let f = exact - float(v)
  if not fineScroll or pxScale <= 1 or abs(f) < 0.01 or abs(f) > 0.51:
    if finePlaces.len > 0: finePlaces.del(k)
    return
  if finePlaces.len > 64: finePlaces.clear()
  finePlaces[k] = (int32(v), float32(f))

proc scrollFine*(id: Id; v: int): int =
  ## (0.99.59) How many of the screen's own pixels further on the content of scroller `id` is drawn, at `v` now
  ## (`fineScroll`): 0 at rest on a whole unit. A view of your own that draws its content `v` units up in its clip:
  ##
  ## .. code-block:: nim
  ##   pushClip(area)
  ##   let fine = beginFine(0, scrollFine(id, v))
  ##   ...                        # the content, `v` up
  ##   if fine: endFine()
  ##   popClip()
  let f = fineAt(uint32(id), v)
  if f == 0: 0 else: -int(round(f * float(pxScale)))

proc scrollTarget*(id: Id; v: int): int =
  ## Where the scroller `id` is going (`v` itself when it is not gliding).
  let k = uint32(id)
  if scrollAnims.hasKey(k) and scrollAnims[k].mode == smGlide:
    int(round(scrollAnims[k].target))
  else: v

proc scrollStop*(id: Id) =
  ## Stops whatever moves the scroller `id` (it stays where it is).
  scrollAnims.del(uint32(id))

proc scrollShift*(id: Id; dy: int) =
  ## The scroller `id`'s glide, flick or finger moved `dy` pixels with its content, going on as
  ## it was (0.97): rows above what is in view grew or shrank, or came in, and what is in view
  ## keeps its place on the screen without stopping a flick (`feed`).
  let k = uint32(id)
  if dy == 0 or not scrollAnims.hasKey(k): return
  let a = addr scrollAnims[k]
  a.pos += float(dy)
  a.fromPos += float(dy)
  a.target += float(dy)
  a.shown += dy

proc scrollTo*(id: Id; v: var int; target, hi: int) =
  ## Moves the scroll position `v` (0 .. `hi` pixels) of the scroller `id` to
  ## `target`: a glide with `smoothScrolling` (`scrollTick` moves it on, each
  ## frame), else at once. For the keys, "show the selected row", the scroll
  ## bars' arrows.
  let t = clamp(target, 0, max(0, hi))
  let k = uint32(id)
  if not smoothScrolling:
    scrollAnims.del(k)
    v = t
    return
  var a = scrollAnims.getOrDefault(k)
  let moving = a.mode in {smGlide, smFling} and a.shown == v
  if not moving and t == v:
    scrollAnims.del(k)
    return
  a.fromPos = if moving: a.pos else: float(v) + fineAt(k, v)
  a.pos = a.fromPos
  a.target = float(t)
  # (a step into the glide at once: wheel notches that come every frame
  # would otherwise start it again at its beginning each time, and it would
  # not move until they stop)
  a.t0 = ui.now - StepMs
  a.mode = smGlide
  a.shown = v
  a.n = 0
  scrollAnims[k] = a
  wakeIn(StepMs)

proc scrollBy*(id: Id; v: var int; delta, hi: int) =
  ## `scrollTo` by `delta` pixels from where the scroller is going (glides
  ## that keep coming add up, as wheel notches do).
  scrollTo(id, v, scrollTarget(id, v) + delta, hi)

proc scrollShow*(id: Id; v: var int; a, b, viewLen, hi: int) =
  ## Glides the scroller `id` just far enough that the content from `a` to
  ## `b` (pixels) is in its view, `viewLen` long: the selected row, the
  ## caret.
  let goal = scrollTarget(id, v)
  if a < goal: scrollTo(id, v, a, hi)
  elif b > goal + viewLen: scrollTo(id, v, b - viewLen, hi)

const WheelLatchMs = 400          ## notches this close together stay with one scroller

proc noteFinger(a: var ScrollAnim; d: float) =
  if a.n == a.samples.len:
    for i in 1 ..< a.samples.len: a.samples[i - 1] = a.samples[i]
    a.n = a.samples.len - 1
  a.samples[a.n] = (ui.now, d)
  inc a.n

proc fingerSpeed(a: ScrollAnim): float =
  ## px/ms of the finger's last 100 ms (0 when it stopped before lifting).
  if a.n == 0 or ui.now - a.samples[a.n - 1].t > 60: return 0
  var sum = 0.0
  var first = ui.now
  for i in 0 ..< a.n:
    if ui.now - a.samples[i].t <= 100:
      sum += a.samples[i].d
      first = min(first, a.samples[i].t)
  sum / float(max(16, ui.now - first + 16))

template wheeled*(): bool =
  ## (0.99.48) The wheel turned this frame, or two fingers went over a touch pad -- which may be
  ## less than a notch (`ui.wheel` 0 then, `ui.wheelPx` how far): what takes the wheel for itself
  ## asks this, and says so with `ui.wheelUsed`.
  ui.wheel != 0 or ui.wheelPx != 0 or ui.wheelEnd

proc wheelTurns*(): float =
  ## (0.99.48) How many notches the wheel turned this frame, a touch pad's with their fractions: a
  ## zoom that follows the fingers (`zoom * pow(1.25, wheelTurns())`).
  if ui.wheelPx != 0: ui.wheelPx / float(dp(48)) else: float(ui.wheel)

proc wheelScroll*(id: Id; v: var int; step, hi: int) =
  ## (0.99.48) The scroller `id` moved by this frame's wheel: a wheel's notches `step` pixels each,
  ## gliding; a touch pad's fingers followed exactly, pixel for pixel, and a glide on when they
  ## leave it where the system makes none itself.
  if ui.wheelPx == 0 and not ui.wheelEnd:
    scrollBy(id, v, -ui.wheel * step, hi)
    return
  let k = uint32(id)
  var a = scrollAnims.getOrDefault(k)
  if a.mode != smPad or a.shown != v:
    a = ScrollAnim(mode: smPad, pos: float(v) + fineAt(k, v))
  if ui.wheelPx != 0:
    a.pos = clamp(a.pos - ui.wheelPx, 0, float(max(0, hi)))
    a.noteFinger(-ui.wheelPx)
    v = int(round(a.pos))
    noteFine(k, v, a.pos)
  a.shown = v
  a.lastT = ui.now
  wakeIn(WheelLatchMs + 50)              # (a last frame once they rest: nothing left moving)
  if ui.wheelEnd:
    let s = a.fingerSpeed()
    if smoothScrolling and abs(s) > FlingMin and hi > 0:
      a.mode = smFling
      a.vel = s
      wakeIn(StepMs)
    else:
      scrollAnims.del(k)
      return
  scrollAnims[k] = a

var
  wheelOwner: array[bool, uint32] ## the scroller the wheel scrolled last (sideways: [true])
  wheelAt: array[bool, int]       ## when
  wheelX, wheelY: int             ## where the pointer was

proc wheelHeld(sideways: bool): bool =
  ## (the last notch that way a moment ago, the pointer where it was)
  wheelOwner[sideways] != 0 and ui.now - wheelAt[sideways] < WheelLatchMs and
    abs(ui.mx - wheelX) <= 12 and abs(ui.my - wheelY) <= 12

proc wheelLatched*(id: Id; sideways = false): bool =
  ## Another scroller took the wheel's last notch that way a moment ago, the
  ## pointer not moved since: the notches that keep coming are its, not
  ## this one's (as a browser does).
  wheelHeld(sideways) and wheelOwner[sideways] != uint32(id)

proc noteWheel*(id: Id; sideways = false) =
  ## The scroller `id` took this notch of the wheel (see `wheelLatched`).
  wheelOwner[sideways] = uint32(id)
  wheelAt[sideways] = ui.now
  wheelX = ui.mx
  wheelY = ui.my

var scrollTopAt = -5   # (the frame a tap on the status bar or a bar's title asked for the top)

proc askScrollTop*() =
  ## Scroll the window's big views back to their top, gliding -- what a tap on a phone's status
  ## bar does, and the kit's `navBar` does for a tap on its title. The page and the views that
  ## start near the window's top and fill a good part of it go; lists inside them stay.
  scrollTopAt = ui.frameNo
  ui.redraw = true

var mainScroll*: tuple[frame, dir, y: int]
  ## (the window's big view scrolled this `frame`: `dir` 1 down the content, -1 back up; `y` where
  ## it is -- the floating tab bar shrinks and grows by it, `tabBarMinimizes`)

proc tapIn*(r: Rect): bool =
  ## A tap or a click let go of in `r` this frame that no widget took -- it went down in `r` too,
  ## and the finger didn't scroll: for a place that answers taps without being a control (a
  ## bar's title), never taking them from the controls over it.
  ui.released and ui.active == 0 and not ui.panning and canInput() and
    r.contains(point(ui.pressX, ui.pressY)) and r.contains(point(ui.mx, ui.my))

proc noteMainScroll*(area: Rect; was, now: int) =
  ## (a view scrolled from `was` to `now`: kept when it is a big one near the window's top)
  if now != was and area.y <= ui.barY + dp(160) and area.h >= ui.h div 3:
    mainScroll = (ui.frameNo, (if now > was: 1 else: -1), now)

proc scrollTopAsked(area: Rect): bool =
  ## (this scroller is to go to its top now: a big one near the window's top)
  scrollTopAt >= ui.frameNo - 1 and area.y <= ui.barY + dp(160) and area.h >= ui.h div 3

proc scrollWheel*(id: Id; v: var int; hi: int; area: Rect; step: int;
                  sideways = false): bool {.discardable.} =
  ## The wheel over `area` scrolls `v` (0 .. `hi`) by `step` pixels a notch,
  ## gliding. `sideways`: the horizontal scroller, which takes Shift + the
  ## wheel. Content that cannot scroll, or is at its end that way, leaves
  ## the wheel to what is around it -- a list at its bottom, the page goes
  ## on -- but notches that keep coming stay with the scroller they began
  ## in (`wheelLatched`). True when it took the wheel.
  ## While something is dragged (`startDrag`) over the band at its top or bottom edge it scrolls
  ## by itself that way, the faster the nearer the edge -- to drop it on what is out of view.
  ## `askScrollTop` (a tap on a phone's status bar) takes a big one near the window's top back
  ## to its top.
  if not sideways and v > 0 and scrollTopAsked(area): scrollTo(id, v, 0, hi)
  if ui.drag.active and hi > 0 and not sideways and ui.mx >= area.x and ui.mx < area.x + area.w and
     ui.my >= area.y and ui.my < area.y + area.h and clipRect().contains(point(ui.mx, ui.my)):
    let band = clamp(area.h div 6, dp(12), dp(32))
    var d = 0
    if ui.my < area.y + band: d = -(band - (ui.my - area.y))
    elif ui.my >= area.y + area.h - band: d = band - (area.y + area.h - 1 - ui.my)
    if d != 0:
      scrollStop(id)
      let nv = clamp(v + d div 2 + (if d > 0: 1 else: -1), 0, hi)
      if nv != v:
        v = nv
        ui.redraw = true
        wakeIn(16)
  if not wheeled() or ui.wheelUsed or hi <= 0 or not canInput() or not mouseIn(area):
    return false
  if sideways != (ShiftPressed in ui.mods): return false
  if wheelLatched(id, sideways): return false
  let goal = scrollTarget(id, v)
  let up = if ui.wheelPx != 0: ui.wheelPx else: float(ui.wheel)
  let atEnd = (up > 0 and goal <= 0) or (up < 0 and goal >= hi)
  if atEnd and not (wheelHeld(sideways) and wheelOwner[sideways] == uint32(id)):
    return false
  ui.wheelUsed = true
  noteWheel(id, sideways)
  wheelScroll(id, v, step, hi)
  true

const
  PageIdY = Id(0x9a6e5c90'u32)     # (the window's own scrollers)
  PageIdX = Id(0x9a6e5c91'u32)

const PredictMs = 8.0
  ## (how far ahead of the finger content dragged by it is drawn: what a frame takes to reach the
  ## screen hidden -- the finger's speed lately, this many milliseconds on, 0.97)

var
  fingerTrail: FingerTrail        # (0.99.26: a finger's last places, with the system's times)
  touchPredictOn = true           # (RETRO_TOUCH_PREDICT=0: where the system said, as before)
  fingerTimed = false             # (0.99.26: the finger's last place came with the system's time of it)
  fingerAheadPx*: tuple[x, y: int]
    ## (0.99.26) How far ahead of where the system last said it was a finger that scrolls is taken
    ## to be this frame (`retroui/predict`): 0, 0 when it is not.
  fingerAheadPart: tuple[x, y: float]     # (0.99.59: the same, with its fractions)

proc leadOf(a: ScrollAnim; along: float): float =
  ## (how far ahead of the finger content it drags is shown: where it will be as the frame is on the
  ## screen. 0.99.26: from the system's own times of the finger's places where it gives them --
  ## `fingerAhead`, the time the system held the touch counted too --, else the finger's speed as
  ## the frames took it, 8 ms on, as since 0.97; never more than 24 points)
  if not finger(): return 0.0
  let lead = if fingerTimed and touchPredictOn: along else: a.fingerSpeed() * PredictMs
  clamp(lead, -float(dp(24)), float(dp(24)))

proc panAxis(id: Id; v: var int; hi: int; area: Rect; d: int; along: float; part: float) =
  ## (`part`, 0.99.59: how much further than the units say the finger has moved it, -1 .. 1 of one)
  let k = uint32(id)
  let part = if fineScroll and pxScale > 1: part else: 0.0
  var a = scrollAnims.getOrDefault(k)
  if d != 0:
    if a.mode != smFinger:
      a = ScrollAnim(mode: smFinger)
      a.pos = float(v) + fineAt(k, v)
      a.fromPos = float(v)             # (where the finger took it: `scrollSnap`'s paging)
    # (`pos`: where the finger has it; shown a little ahead of that, where it will be when the
    # frame is on the screen -- never past an end, and not more than 24 points ahead)
    a.pos = clamp(a.pos + float(d), 0, float(max(0, hi)))
    a.noteFinger(float(d))
    let exact = clamp(a.pos + a.leadOf(along) + part, 0, float(max(0, hi)))
    v = int(round(exact))
    noteFine(k, v, exact)
    # (an end reached by the guess is reached: the rest of the drag goes on to the scroller round
    # it, and the content does not step back from its end when the finger slows)
    if v <= 0 or v >= hi: a.pos = float(v)
    a.shown = v
    scrollAnims[k] = a
  elif a.mode == smFinger and ui.mouseDown and not ui.released:
    # (held still: the guess ahead of it taken back as the finger's speed falls)
    let exact = clamp(a.pos + a.leadOf(along) + part, 0, float(max(0, hi)))
    let nv = int(round(exact))
    let was = scrollFine(id, v)
    noteFine(k, nv, exact)
    if nv != v:
      v = nv
      a.shown = v
      scrollAnims[k] = a
      ui.redraw = true
    elif scrollFine(id, v) != was: ui.redraw = true
  elif a.mode == smFinger and (ui.released or not ui.mouseDown):
    # lifted: a flick goes on, from where it is shown (the guess ahead was where it was going);
    # no flick: where it is shown -- a few pixels past the finger at most, no step back
    let s = a.fingerSpeed()
    let snap = snapGoal(k, float(v), a.fromPos, s)
    if snap >= 0 and hi > 0:
      # (0.99.4: it comes to rest on a stop of its own -- `scrollSnap`)
      let goal = clamp(snap, 0, hi)
      if smoothScrolling and goal != v:
        let at = float(v) + fineAt(k, v)
        a = ScrollAnim(mode: smGlide, pos: at, fromPos: at, target: float(goal), t0: ui.now,
                       dur: scrollFeel.snapMs, shown: v)
        scrollAnims[k] = a
        wakeIn(StepMs)
      else:
        v = goal
        scrollAnims.del(k)
    elif smoothScrolling and abs(s) > FlingMin and hi > 0:
      a.mode = smFling
      a.vel = s
      a.lastT = ui.now
      a.pos = float(v) + fineAt(k, v)
      a.shown = v
      scrollAnims[k] = a
      wakeIn(StepMs)
    else:
      v = clamp(if a.shown >= 0: a.shown else: int(round(a.pos)), 0, max(0, hi))
      scrollAnims.del(k)

proc scrollPanXY*(idY: Id; vy: var int; hiY: int; idX: Id; vx: var int; hiX: int;
                  area: Rect): bool {.discardable.} =
  ## `scrollPan` both ways: a finger dragging over `area` moves `vy` and `vx` (0.99.37:
  ## `scrollPan2` before).
  if canInput() and ui.pressed and mouseIn(area):
    # a finger that lands on content still flying stops it (and only that)
    var caught = false
    for k in [uint32(idY), uint32(idX)]:
      if scrollAnims.hasKey(k) and scrollAnims[k].mode == smFling:
        scrollAnims.del(k)
        caught = true
    if caught and finger(): flingCaught = true
  # (the share of the gesture this one takes: `panShare`)
  let owner = uint32(if idY != 0: idY else: idX)
  let (dx, dy) = panShare(owner, area, vx, hiX, vy, hiY)
  if hiY > 0 or scrolling(idY): panAxis(idY, vy, hiY, area, dy, -fingerAheadPart.y, ui.pressPartY - ui.partY)
  if hiX > 0 or scrolling(idX): panAxis(idX, vx, hiX, area, dx, -fingerAheadPart.x, ui.pressPartX - ui.partX)
  dy != 0 or dx != 0

proc scrollPan*(id: Id; v: var int; hi: int; area: Rect; sideways = false): bool {.discardable.} =
  ## A finger dragging over `area` moves `v` (0 .. `hi`) with it, pixel for
  ## pixel; let go while moving, it goes on and slows down (with
  ## `smoothScrolling`). A finger landing on it while it flies stops it.
  var none = 0
  if sideways: scrollPanXY(Id(0), none, 0, id, v, hi, area)
  else: scrollPanXY(id, v, hi, Id(0), none, 0, area)

proc scrollTick*(id: Id; v: var int; hi: int): bool {.discardable.} =
  ## Moves the glide or fling of scroller `id` on to this frame's place;
  ## call it once a frame, after the inputs (`scrollWheel`, `scrollPan`,
  ## `scrollTo`...). A `v` changed by something else meanwhile (the thumb,
  ## the app) stops the movement. True when `v` moved.
  let k = uint32(id)
  if not scrollAnims.hasKey(k): return false
  var a = scrollAnims[k]
  let top = float(max(0, hi))
  if a.mode == smFinger:
    if not ui.mouseDown and not ui.released: scrollAnims.del(k)
    return false
  if a.mode == smPad:
    # (a touch pad's fingers: moved as they move, forgotten once they rest)
    if ui.now - a.lastT > WheelLatchMs or v != a.shown: scrollAnims.del(k)
    return false
  if v != a.shown:                       # set from outside: that wins
    scrollAnims.del(k)
    return false
  var done = false
  case a.mode
  of smGlide:
    a.target = clamp(a.target, 0, top)
    let t = (ui.nowFine - float(a.t0)) / float(if a.dur > 0: a.dur else: GlideMs)
    if t >= 1:
      a.pos = a.target
      done = true
    else:
      let p = 1 - pow(1 - max(0.0, t), 3)
      a.pos = a.fromPos + (a.target - a.fromPos) * p
  of smFling:
    let dt = max(0.0, ui.nowFine - (if a.lastF > 0: a.lastF else: float(a.lastT)))
    a.lastT = ui.now
    a.lastF = ui.nowFine
    let decay = exp(-dt / scrollFeel.flingTau)
    a.pos += a.vel * scrollFeel.flingTau * (1 - decay)
    a.vel *= decay
    if a.pos <= 0 or a.pos >= top:
      a.pos = clamp(a.pos, 0, top)
      flingEnds[k] = (a.vel, ui.frameNo)   # (for the bounce past the end: `flingHitEnd`)
      if flingEnds.len > 64: flingEnds.clear()
      done = true
    elif abs(a.vel) < FlingMin * 0.4: done = true
  else: done = true
  let exact = clamp(a.pos, 0, top)
  let nv = int(round(exact))
  result = nv != v
  v = nv
  noteFine(k, v, exact)
  if done:
    scrollAnims.del(k)
    ui.redraw = true                     # (scroll bars drawn before it catch up)
  else:
    a.shown = v
    scrollAnims[k] = a
    wakeIn(StepMs)

proc toLowerAscii(c: char): char =
  if c in {'A'..'Z'}: char(ord(c) + 32) else: c

proc mnemonicOf*(label: string): char =
  ## The letter after '&' in `label`, lower case ('\0' when there is none):
  ## "&File" -> 'f'.
  var i = 0
  while i < label.len - 1:
    if label[i] == '&':
      if label[i+1] == ' ': discard     # (an & before a space is the word: "Hotels & resorts")
      elif label[i+1] != '&': return label[i+1].toLowerAscii
      else: inc i
    inc i
  '\0'

var focusRing* = true
  ## The focus ring, as today's Windows has it: an outline in the highlight
  ## colour round the control with the keyboard focus, while the keyboard
  ## moves about (Tab, the arrows) -- a click takes the focus without one,
  ## and takes the ring away.
  ## The dotted rectangle of 3.1 stays inside it. False: 3.1's alone.

const FocusRingW = 2             ## (the ring's thickness, logical pixels)

var ringDrawn* = -1
  ## (the frame the focused control drew its own ring in -- the phone looks' `focusHalo`: the
  ## window's is not drawn over it, 0.93)

proc focusAt*(r: Rect) =
  ## The control with the keyboard focus is drawn at `r` (a control that
  ## keeps the focus without `interact` says so: the ring goes round it).
  ui.focusRect = r
  ui.ringRect = r
  ui.ringClip = clipRect()
  ui.ringLayer = layer()
  ui.ringAt = ui.frameNo

proc focusNext*() =
  ## The next widget that can take the keyboard focus takes it.
  ui.focusWanted = true
  ui.redraw = true

proc focusFirstText*(inDialog = false) =
  ## The next text box drawn (that can take input) takes the keyboard
  ## focus: call it when opening a dialog that asks for a PIN, a name...
  ## so the user can type at once (on a phone the keyboard comes up).
  ## `inDialog`: the next one in a dialog -- for a dialog opened now, whose
  ## boxes come after the window's own (a palette's) in the next frame.
  ui.textFocusWanted = true
  ui.textFocusInDialog = inDialog
  ui.textFocusId = 0
  ui.textFocusAt = getTicks()
  ui.textFocusAgain = false
  ui.redraw = true

proc heldFor*(): int =
  ## How long the mouse button (or finger) has been down, in milliseconds
  ## (0 when it is up): repeat buttons, press-and-hold.
  if ui.mouseDown: ui.now - ui.pressAt else: 0

proc wantSeen*(): Rect =
  ## What a view that scrolls should bring into sight this frame (`w` 0:
  ## nothing): the control Tab moved the focus to, or one a screen reader
  ## or the driver asked to see. The kit's scroll views use it; a view of
  ## your own that scrolls its content does too.
  if ui.seeAt == ui.frameNo and ui.seeRect.w > 0: ui.seeRect
  elif ui.frameNo - ui.focusMoved == 1: ui.focusRect
  else: Rect()

proc bringIntoSight*(r: Rect) =
  ## Asks the view that scrolls round `r` (a page, a dialog) to bring it into sight this frame
  ## (`wantSeen`): the chosen row of a list as it opens.
  ui.seeRect = r
  ui.seeAt = ui.frameNo

proc tabStops*(): seq[Id] =
  ## The controls Tab stops at so far this frame, in the order it goes
  ## (Retro Designer numbers them on the window being designed).
  ui.tabOrder

proc focusInControls*(): bool =
  ## A control Tab stops at has the keyboard (a text box, a list, a check
  ## box): Tab goes on to the next. Else -- nothing focused, or a drawing
  ## of the app's that took the keys (a canvas clicked) -- an app may give
  ## Tab a meaning of its own: Retro Photo and Retro Board hide their
  ## panels with it.
  ui.focus != 0 and (ui.focus in ui.tabOrder or ui.focus in ui.stopsBefore)

var inBarNow* = false
  ## (in a tool bar: its controls are stops of Tab the focus does not start at)

var
  stopRects: seq[Rect]      ## (where each stop of Tab is this frame: the arrows' way between them)
  stopFull: seq[Rect]       ## (... all of it, seen or not: one a panel scrolls to)
  stopParent: seq[int32]    ## (... its container in the frame tree: the arrows walk it, 0.99.3)
  arrowFocus* = false
    ## The arrow keys -- a TV remote's -- move the focus to the control nearest that way when the
    ## one with it does not use them (0.99.1): down from a poster to the shelf under it. On by
    ## itself on a TV (`isTv`); an app for the keyboard alone turns it on too.
  arrowFocusAsked = false
  tvSafe* = false
    ## The window's controls kept off its edges -- 48 points at the sides, 27 above and below,
    ## where a TV set may cut the picture (0.99.1): on by itself on a TV, with `arrowFocus`.

proc tabStop*(id: Id; r: Rect; first = true): bool {.discardable.} =
  ## Makes `id` a stop of Tab: for a widget that takes the keyboard but
  ## handles its clicks itself (a tab strip, a chip row). True when it has
  ## the focus. `first` false: a stop the focus does not start at, nor
  ## `focusNext` lands on (a tool bar's buttons: Tab reaches them, but a
  ## window opens with its list or its first box focused).
  if canInput():
    ui.tabOrder.add id
    stopRects.add intersect(r, clipRect())
    stopFull.add r
    stopParent.add (if ui.treeOpen.len > 0: ui.treeOpen[^1] else: -1'i32)
    ui.stopArea.add ui.areaNow
    ui.stopIndex.add int16(ui.nextTabIndex)
    ui.nextTabIndex = 0
    if not first or inBarNow: ui.notFirst.add id
    elif ui.focusWanted:
      ui.focusWanted = false
      ui.focus = id
  result = ui.focus == id
  if result: focusAt(r)

proc tabIndex*(n: int) =
  ## The next control's place in the order Tab goes, as HTML's tabindex:
  ## the controls given one come first, 1 before 2, then the others in the
  ## order they are drawn. For a window laid out in one order and read in
  ## another (a form in two columns read down each); Retro Designer writes
  ## them when its Tab order's numbers are dragged.
  ##
  ## .. code-block:: nim
  ##   row:
  ##     tabIndex 1
  ##     edit first      # (Tab: first, then last, then the city)
  ##     tabIndex 3
  ##     edit city
  ##   tabIndex 2
  ##   edit last
  ui.nextTabIndex = clamp(n, 0, 30000)
  if n > 0: ui.anyTabIndex = true

proc orderStops() =
  ## (the stops given a `tabIndex` first, by it; the others after, as drawn)
  if not ui.anyTabIndex or ui.tabOrder.len < 2: return
  var keys = newSeq[(int, int)](ui.tabOrder.len)
  for i in 0 ..< ui.tabOrder.len:
    let t = if i < ui.stopIndex.len: int(ui.stopIndex[i]) else: 0
    keys[i] = ((if t > 0: t else: high(int16).int + 1), i)
  keys.sort()
  let (ids, areas, idx) = (ui.tabOrder, ui.stopArea, ui.stopIndex)
  let (seen, full, parent) = (stopRects, stopFull, stopParent)
  for k, (_, i) in keys:
    ui.tabOrder[k] = ids[i]
    if i < areas.len: ui.stopArea[k] = areas[i]
    if i < idx.len: ui.stopIndex[k] = idx[i]
    # (0.99.3: where they are with them -- the arrows went to another's place before)
    if i < seen.len: stopRects[k] = seen[i]
    if i < full.len: stopFull[k] = full[i]
    if i < parent.len: stopParent[k] = parent[i]

# ---- areas: F6 and Shift+F6 go from one to the next ---------------------------

var areaLast: Table[Id, Id]
  ## (each area's stop that had the focus last: F6 comes back to it)

proc beginArea*(key: string) =
  ## Starts an area of the window that F6 and Shift+F6 go to: its stops of
  ## Tab are one place for them (a pane, a panel, a tool bar). The kit's
  ## tool bars, split panes, docked panels and MDI windows are areas
  ## already; `area` is for a part of your own layout. F6 comes back to the
  ## control of the area that had the focus last.
  ui.areaStack.add ui.areaNow
  ui.areaNow = makeId(fnv(key, fnv("area")))

proc beginArea*(id: Id) =
  ## `beginArea` by the id of the widget it is.
  ui.areaStack.add ui.areaNow
  ui.areaNow = Id(uint32(id) xor 0x4152_4541'u32)

proc endArea*() =
  ## Ends the area `beginArea` started.
  if ui.areaStack.len > 0: ui.areaNow = ui.areaStack.pop()
  else: ui.areaNow = 0

template area*(key: string; body: untyped) =
  ## An area F6 and Shift+F6 go to (see `beginArea`).
  beginArea(key)
  body
  endArea()

proc noteMenuBar*(first: Id) =
  ## (the kit's menu bar: its first menu, which F6 opens after the last area)
  ui.menuFirst = first

# ---- accessibility: the frame as a tree for screen readers ---------------------
#
# While a screen reader listens (the driver says so: `accessListening`), every
# widget adds itself to a tree as it is drawn -- its role, its name, its value,
# where it is -- and after the frame the tree goes to the screen reader when it
# changed. What the screen reader asks (press, focus, put this text) comes
# back through `accessRequests` and is done by the next frame, as if the user
# had clicked or typed. With no screen reader nothing of this runs.

var
  accessOn*: bool
    ## The frame builds the tree: a screen reader listens, or $RETRO_ACCESS=1.
  accessWordToo* = androidApp or defined(ios)
    ## (0.99.63) A text box tells a screen reader of the word the keyboard still holds, underlined at the caret, with its text, as
    ## the phones' own boxes do: a phone's keyboard keeps each word until it is done, and nothing typed was heard before the
    ## space. Elsewhere an input method says its own.
  accessTree*: seq[AccessNode]
    ## This frame's tree so far (node 0 the window). See `accessNode`.
  accessFocusAt: int = -1          # the focused node's index
  accessSentHash: uint64           # the tree the screen reader has
  accessSentFocus: int = -1
  accessSentId: uint32             # (... and the focused control: its id, and what it says)
  accessSentOwn: uint64
  accessSentAt: int                # (when, ms)
  accessSeen: uint64               # the last frame's tree
  accessSeenAt: int                # (when it last changed, ms)
  accessSends*: int                ## (0.99.49: how many trees went to the screen reader: tests)
  accessOpen: seq[int32]           # the containers open (groups, menus, dialogs)
  accessLabelText: string          # a label's text: the name of the control after it
  accessLabelUsed = true
  accessNameNext: string           # a name the app gave the next control
  accessNameElse: string           # its name when no label names it (a placeholder)
  accessSee: Id                    # a control a screen reader asked to see (scrolled to)
  accessAtInteract = -1            # the tree's length when `interact` saw the last widget
  accessTipAt = -1                 # the node a tooltip made for it (its own takes its place)
  accessPress*: Id                 ## a press asked for: `interact` clicks it
  accessPressed*: Id               ## the widget a screen reader pressed this frame
  accessSet*: tuple[id: Id; text: string; num: float; on: bool]
    ## a value asked for: the widget `id` takes it (`accessValueFor`)
  accessCustom: tuple[id: Id; k: int; on: bool]   # (0.99.43: one of a control's own actions asked for)
  accessForced = getEnv("RETRO_ACCESS") == "1"
    ## (`setAccessTree`)
  accessStarted = false
  accessKeep*: bool
    ## Build the tree every frame and keep the last whole one in
    ## `accessLast` (the inspector, the driver), with or without a reader.
  accessLast*: seq[AccessNode]
    ## The last frame's whole tree, while `accessKeep`.
  accessHidden: seq[uint32]        # this frame's nodes scrolled out of their pane's view
  accessSpare: seq[AccessNode]     # (0.99.16: the last frame's nodes, their strings' room taken again)
  accessStops: HashSet[Id]         # (the controls Tab stops at: `accessFrameEnd`'s, kept)
  accessHiddenLast*: seq[uint32]
    ## The ids of `accessLast`'s nodes scrolled out of view (outside the pane that holds
    ## them): a click there would land on something else. The driver scrolls to them first.
  sourcePlacesOn*: bool
    ## (0.99.34) Each control under the mouse told where in the app's code it was made
    ## (`sourcePlaces`): the inspector's "Made at", Ctrl+F12 opens it. A debug build's (its stack
    ## traces); nothing in a release one.
  sourcePlaces*: seq[tuple[id: uint32; file: string; line: int]]
    ## (0.99.34) This frame's: each control under the mouse and the line of the app's code that
    ## made it (the first frame of the call's stack outside the kit and Nim's library).

# ---- what an AI agent driving the app may do (0.93) --------------------------------------------------
# (an agent works the app through the driver -- `retroui/drive`, `retrokit mcp` -- or an assistant
# inside it: by these marks, a control it must not use without a person's yes, a field it may
# fill and never read, a part it does not see)

type AgentMark* = object
  ## What a control is to an agent (`agentConfirm`, `agentSecret`, `agentHidden`).
  confirm*: string    ## what it does, said to the person who must allow it ("Deletes the message")
  secret*: bool       ## its value never read: filled, not seen
  hidden*: bool       ## not seen at all, nor anything in it

var
  agentMarks*: Table[uint32, AgentMark]
    ## This frame's marks, by node id (built with the tree: `accessOn`).
  agentMarksLast*: Table[uint32, AgentMark]
    ## ... the last frame's, as `accessLast`.
  agentNext: AgentMark               # (the next control's)
  agentRegions: seq[AgentMark]       # (the parts of the window marked, open now)
  agentActing*: bool
    ## (the driver's change on its way: the frames after an agent's click, key, value)

proc agentConfirm*(what: string) =
  ## The next control is one an agent must not use alone -- delete, pay, send: a click, a key,
  ## a value from it waits for the person to allow it (`agentAllow`), else is refused, the
  ## change left to them. `what`: what it does, as the person is asked ("Deletes 3 messages").
  agentNext.confirm = what

proc agentSecret*() =
  ## The next control's value is one an agent may fill and never read (a one-time code, a
  ## card's number): the driver gives no value for it. A password box is one already.
  agentNext.secret = true

proc agentRegionOpen*(m: AgentMark) = agentRegions.add m
  ## (`agentAsks`, `agentHidden`: a part of the window marked)
proc agentRegionClose*() =
  ## The part of the window marked last by `agentRegionOpen` ended.
  if agentRegions.len > 0: agentRegions.setLen(agentRegions.len - 1)

template agentAsks*(what: string; body: untyped) =
  ## Every control drawn in `body` is one an agent must not use alone (as `agentConfirm`).
  agentRegionOpen(AgentMark(confirm: what))
  try:
    body
  finally:
    agentRegionClose()

template agentHidden*(body: untyped) =
  ## What `body` draws is not shown to an agent at all -- recovery codes, a private note.
  agentRegionOpen(AgentMark(hidden: true))
  try:
    body
  finally:
    agentRegionClose()

proc byAgent*(): bool = agentActing
  ## The change this frame came from an agent -- through the driver -- not from the person: an
  ## app's own record of who did what, an undo's name.

proc agentMarkNode(id: uint32; role: AccessRole) =
  ## (a node made: its mark, of the regions open and the one asked for the next control)
  var m = agentNext
  for g in agentRegions:
    if g.confirm.len > 0 and m.confirm.len == 0: m.confirm = g.confirm
    if g.secret: m.secret = true
    if g.hidden: m.hidden = true
  if role != arLabel: agentNext = AgentMark()
  if m.confirm.len > 0 or m.secret or m.hidden: agentMarks[id] = m

proc plainNameInto(result: var string; s: string) =
  ## (`plainName` added to `result`, emptied first: a node's name made in its own room, 0.99.16)
  result.setLen(0)
  var i = 0
  while i < s.len:
    let c = s[i]
    if c == '&':
      if i + 1 < s.len and s[i + 1] == '&':
        result.add '&'
        inc i
      elif i + 1 >= s.len or s[i + 1] == ' ':
        result.add '&'          # (an & before a space is the word: "Dust & Scratches", 0.90)
    elif c in {'\t', '\n', '\r'}:
      if result.len > 0 and result[^1] != ' ': result.add ' '
    elif c == '\xEE' or c == '\xEF' or c == '\xF3' or c == '\xF4':
      # (U+E000..U+F8FF, and planes 15 and 16: the icons; other letters of
      # those first bytes kept)
      let r = int(s.runeAt(i))
      let n = max(1, s.runeLenAt(i))
      if r in 0xE000 .. 0xF8FF or r >= 0xF0000:
        i += n
        continue
      for k in i ..< min(s.len, i + n): result.add s[k]
      i += n
      continue
    else: result.add c
    inc i
  # (as `strip`: the blanks at its ends gone, in place)
  var e = result.len
  while e > 0 and result[e - 1] in Whitespace: dec e
  result.setLen(e)
  var b = 0
  while b < result.len and result[b] in Whitespace: inc b
  if b > 0: result.delete(0 .. b - 1)

proc plainName*(s: string): string =
  ## A label as it is read: no '&' of a mnemonic, no tab, one line, no
  ## icon (the kit's icons are private-use letters, which a screen reader
  ## cannot say: "Notify", not "🔔 Notify").
  result = ""         # (a value at once: see tools/writecheck.py)
  plainNameInto(result, s)

proc accessible*(): bool {.inline.} = accessOn
  ## A screen reader reads this frame (widgets of your own add themselves
  ## with `accessNode` then).

template accessName*(name: string) =
  ## The name the next control is read by -- for a button with only an icon,
  ## a box with no label before it. (Labels name the control after them on
  ## their own.) (0.99.17) `name` is made only while a screen reader is on (`accessOn`):
  ## "Line " & $i made for each row each frame was the app's allocations at rest.
  if accessOn: accessNameNext = name

proc accessNameOr*(name: string) =
  ## The name the next control is read by when no label before it names it
  ## (a search box by its placeholder).
  if accessOn: accessNameElse = name

proc accessLabelFor*(text: string) =
  ## A label was drawn: the next control without a name of its own is named
  ## by it (a text box after "Name:").
  if accessOn:
    var t {.global.}: string            # (0.99.16: made in its own room)
    plainNameInto(t, text)
    if t.len == 0: return               # (an icon alone, a space: no name -- stripped already)
    accessLabelText.setLen(0)
    accessLabelText.add t
    accessLabelUsed = false

proc accessLabelEnds*() =
  ## (0.99.42) The label drawn before names no control after this: what came between -- a
  ## message, a status -- is not a field's name (`messageBubble` ends it: a box after a
  ## conversation is named by its hint, not by the label over the conversation).
  accessLabelUsed = true

proc deviceRect(r: Rect): Rect =
  ## (a widget's place in the window's pixels, mirrored back in a
  ## right-to-left interface)
  # (0.99.60: where the drawing has it -- in a `windowBox`, whose `ui.w` is its own, and in what keeps its sides too)
  let x = onScreenRect(r).x
  rect(x * zoom, r.y * zoom, r.w * zoom, r.h * zoom)

var glyphName*: proc (glyph: string): string {.nimcall.}
  ## (an icon font's glyph -- a button's only label -- as words a screen reader says: the kit's
  ## icon font sets it, `nerdIconNames`, 0.94)

var unnamedSeen: seq[uint32]       # (the buttons with no name already told of, in a debug build)

proc freshNode(): AccessNode =
  ## (an empty node, with the room of a last frame's node's strings when there is one)
  if accessSpare.len > 0:
    var o = accessSpare.pop()
    result.name = move o.name
    result.value = move o.value
    result.help = move o.help
    result.key = move o.key
    result.testId = move o.testId
    result.testId.setLen(0)
    result.name.setLen(0)
    result.value.setLen(0)
    result.help.setLen(0)
    result.key.setLen(0)

when compileOption("stacktrace"):
  import std/compilesettings
  const
    kitDir = currentSourcePath().parentDir.parentDir          # (src: retroui and its packages')
    nimLib = querySetting(libPath)
  proc under(f, dir: string): bool =
    ## (`f` in `dir`: Windows' paths in any case, either slash)
    when defined(windows):
      f.replace('/', '\\').toLowerAscii.startsWith(dir.replace('/', '\\').toLowerAscii)
    else: f.startsWith(dir)
  proc appPlace(): tuple[file: string; line: int] =
    ## (the line of the app's code that made the control: the call's stack from its innermost,
    ## the first frame outside the kit and Nim's library)
    let st = getStackTraceEntries()
    for i in countdown(st.high, 0):
      let f = $st[i].filename
      if f.under(kitDir) or f.under(nimLib) or st[i].line <= 0: continue
      return (f, int(st[i].line))
    ("", 0)

proc translating*(): bool {.inline.}
proc tr*(s: sink string): string

const dataRoles = {arWindow, arLabel, arListItem, arTreeItem, arRow, arCell}
  ## (what names these is the app's data, or words already in the interface's language)

proc accessNode*(role: AccessRole; name = ""; value = ""; states: set[AccessState] = {};
                 id: Id = ui.lastId; r: Rect = ui.lastRect; help = ""): int {.discardable.} =
  ## Adds a node to this frame's tree under the container open now (the
  ## window, a group, a menu...), and returns its index; -1 when no screen
  ## reader listens. `id`, `r`: the widget's (the last one `interact` saw).
  ## A control without a `name` takes the label drawn just before it.
  if not accessOn: return -1
  # (0.99.16: a node of the last frame's taken again, its strings' room with it -- a tree made
  # every frame while a screen reader listens allocates nothing for its names. 0.99.43: the node a
  # `tooltip` made for this widget is the one taken -- its place and its strings --, not another
  # of the last frame's: one more taken than the tree kept, one was made anew each frame -- Dial's
  # Stopwatch allocated at rest wherever a screen reader's service is on)
  let tipAt = if id != 0 and accessTipAt >= 0 and accessTipAt < accessTree.len and
                 accessTree[accessTipAt].id == uint32(id): accessTipAt else: -1
  var n: AccessNode
  if tipAt >= 0:
    template t: untyped = accessTree[tipAt]
    n.name = move t.name
    n.value = move t.value
    n.key = move t.key
    n.testId = move t.testId
    n.name.setLen(0)
    n.value.setLen(0)
    n.key.setLen(0)
    n.testId.setLen(0)
    n.help = move t.help                         # (the tip's words: its help, unless it has its own)
    if help.len > 0:
      n.help.setLen(0)
      if translating(): n.help.add tr(help) else: n.help.add help
    n.parent = t.parent
  else:
    n = freshNode()
    if translating(): n.help.add tr(help) else: n.help.add help
  n.id = uint32(id)
  n.role = role
  n.states = states
  n.value.add value
  if '&' in name:
    let c = mnemonicOf(name)                     # (the letter underlined)
    if c in {'a'..'z', '0'..'9'}: n.letter = c
  if tipAt < 0: n.parent = if accessOpen.len > 0: accessOpen[^1] else: 0'i32
  if accessNameNext.len > 0: n.name.add accessNameNext
  elif name.len > 0:
    # (0.99.47: in another language a control is read in it, as it is drawn: "Save" was heard on an
    # Arabic button)
    if role notin dataRoles and translating(): plainNameInto(n.name, tr(plainName(name)))
    else: plainNameInto(n.name, name)
  elif role notin {arLabel, arGroup, arPane, arWindow, arMenuBar, arToolBar,
                   arStatusBar, arSeparator, arTabList, arMenu, arMenuItem, arTab,
                   arDialog, arHeading, arImage, arToolTip} and not accessLabelUsed and
       accessLabelText.len > 0: n.name.add accessLabelText
  elif role notin {arLabel, arGroup, arPane, arWindow}: n.name.add accessNameElse
  if n.name.len == 0 and name.len > 0 and glyphName != nil:
    # (a button that is an icon alone -- its label a glyph of the icon font: the icon's name)
    n.name = glyphName(name.strip)
  when not defined(release):
    # (a button no screen reader can name -- an icon and no tip: said once, where it is, 0.94)
    if n.name.len == 0 and role in {arButton, arToggleButton} and uint32(id) notin unnamedSeen:
      unnamedSeen.add uint32(id)
      stderr.writeLine "retroui: a button with no name at " & $r.x & "," & $r.y &
                       " -- give it a tip (toolButton(icon, \"Save\")) or accessName"
  accessNameNext.setLen(0)
  if role notin {arLabel, arGroup, arPane, arWindow}: accessNameElse.setLen(0)
  if role != arLabel: accessLabelUsed = true
  if n.id == 0:
    # (a node of no widget -- a label, a group: named by what it is and
    # where, which stays while the layout does)
    var h = 0x811C9DC5'u32
    template mixH(v: uint32) = h = (h xor v) * 0x01000193'u32
    mixH(uint32(ord(role)))
    for c in n.name: mixH(uint32(ord(c)))
    mixH(uint32(r.x and 0xFFFF)); mixH(uint32(r.y and 0xFFFF))
    n.id = h or 0x80000000'u32
  when compileOption("stacktrace"):
    if sourcePlacesOn and r.contains(point(ui.mx, ui.my)):
      let (f, l) = appPlace()
      if f.len > 0: sourcePlaces.add (n.id, f, l)
  if accessSee != 0 and n.id == uint32(accessSee):
    ui.seeRect = r                         # (the page scrolls to it: `endPage`)
    ui.seeAt = ui.frameNo
    accessSee = 0
  let d = deviceRect(r)
  n.x = d.x
  n.y = d.y
  n.w = d.w
  n.h = d.h
  # (the widget's own node after a `tooltip` named it already: in that node's place, the tip
  # kept as its help -- not a second node of the same id)
  let at = if tipAt >= 0: tipAt else: accessTree.len
  accessTipAt = -1
  if id != 0 and id == ui.focus and role notin {arGroup, arPane, arWindow}:
    n.states.incl asFocused
    accessFocusAt = at
  if r.w > 0 and r.h > 0 and not clipRect().contains(point(r.x + r.w div 2, r.y + r.h div 2)):
    accessHidden.add n.id
  # (which nodes take the focus is known at the frame's end: the ones Tab
  # stops at, `accessFrameEnd`; a menu's items and a strip's tabs, which
  # the arrows move through, by what they are)
  if asFocused in n.states or role in {arTab, arMenuItem}: n.states.incl asFocusable
  agentMarkNode(n.id, role)
  if at < accessTree.len:
    accessTree[at] = n
    return at
  accessTree.add n
  accessTree.high

proc accessDropLast*() =
  ## (0.99.16, the kit's) The last node of this frame's tree taken out -- a control that makes it
  ## again as a part of its own (a spin box's text box) --, its strings' room kept for the next.
  if accessTree.len > 1:
    accessSpare.add move(accessTree[^1])
    accessTree.setLen(accessTree.len - 1)

template accessStates*(enabled: bool): set[AccessState] =
  ## A node's states: `{asDisabled}` when not `enabled` (0.99.37: `accessOff` before).
  (if enabled: {} else: {asDisabled})

proc accessRange*(i: int; lo, hi, now: float; step = 1.0) =
  ## Node `i`'s range and value (a slider, a spin box, a progress bar).
  if i < 0 or i >= accessTree.len: return
  accessTree[i].lo = lo
  accessTree[i].hi = hi
  accessTree[i].now = now
  accessTree[i].step = step

proc accessText*(i: int; caret, selA, selB: int) =
  ## Node `i`'s caret and selection (in characters).
  if i < 0 or i >= accessTree.len: return
  accessTree[i].caret = caret
  accessTree[i].selA = selA
  accessTree[i].selB = selB

proc accessItem*(i: int; pos, count: int; level = 0) =
  ## Node `i` is item `pos` (1-based) of `count` (`level`: a tree item's depth).
  if i < 0 or i >= accessTree.len: return
  accessTree[i].pos = pos
  accessTree[i].count = count
  accessTree[i].level = level

proc accessTip*(text: string) =
  ## A tooltip given to the widget drawn last (`tooltip` calls it): what a screen reader reads
  ## as its help. A clickable part of the app's own that added no node of its own -- a tool's
  ## button drawn by hand -- is read by it: a button named by its first line (a key in
  ## brackets at its end, "Brush (B)", is its shortcut).
  if not accessOn or text.len == 0 or ui.lastId == 0 or accessAtInteract < 0: return
  let id = uint32(ui.lastId)
  for i in countdown(accessTree.high, max(accessAtInteract, 0)):
    if accessTree[i].id == id:
      # (0.99.43: written into its own room -- `=` from a label written in the code took the
      # literal's place, so the next frame's node made its room again: Dial's Stopwatch allocated
      # at rest wherever a screen reader's service is on)
      if accessTree[i].help.len == 0:
        if translating(): accessTree[i].help.add tr(text) else: accessTree[i].help.add text
      return
  if accessTree.len != accessAtInteract: return     # (drawn since: the tip is not that widget's)
  var name = text.split('\n', 1)[0].strip
  var key = ""
  if name.endsWith(")"):
    let o = name.rfind(" (")
    if o > 0 and name.len - o <= 16:
      key = name[o + 2 ..< name.high]
      name = name[0 ..< o].strip
  if name.len == 0: return
  # (a tip is words, not a label: its "&" is an "&", not the letter Alt takes)
  let at = accessNode(arButton, name.replace("&", "&&"), id = ui.lastId, r = ui.lastRect, help = text)
  if at >= 0 and key.len > 0: accessTree[at].key = key
  accessAtInteract = -1
  accessTipAt = at

proc accessBegin*(role: AccessRole; name = ""; r: Rect = ui.lastRect; id: Id = 0;
                  states: set[AccessState] = {}; takesLabel = false): int {.discardable.} =
  ## Opens a container node (a group, a menu, a dialog, a list...): the
  ## nodes added until `accessEnd` go inside it. `takesLabel`: named by the
  ## label before it, as a control is (a list after "Files:"). Its index.
  if not accessOn: return -1
  let saved = accessLabelUsed
  # (a group, a tool bar that takes the label: named by it as a control is)
  let nm = if name.len == 0 and takesLabel and not accessLabelUsed and accessNameNext.len == 0:
             accessLabelText
           else: name
  result = accessNode(role, nm, "", states, id, r)
  if takesLabel: accessLabelUsed = true
  else: accessLabelUsed = saved
  accessOpen.add int32(result)

proc accessFocus*(i: int) =
  ## Node `i` is the one with the keyboard focus (an item of a focused list).
  if not accessOn or i < 0 or i >= accessTree.len: return
  if accessFocusAt >= 0 and accessFocusAt < accessTree.len:
    accessTree[accessFocusAt].states.excl asFocused
  accessTree[i].states.incl {asFocused, asFocusable}
  accessFocusAt = i

proc accessSubId*(id: Id; i: int): Id =
  ## The id of part `i` of widget `id` (an item of a list, a tab, a row):
  ## the same from frame to frame.
  Id((uint32(id) xor (uint32(i + 1) * 0x9E3779B1'u32)) or 1'u32)

proc accessEnd*() =
  ## Closes the container `accessBegin` opened.
  if accessOn and accessOpen.len > 0: accessOpen.setLen(accessOpen.len - 1)

proc beginFloating*(r: Rect) =
  ## (0.99.42) What is drawn until `endFloating` floats over the window's content at `r` and is
  ## used with it: on the dialogs' layer, over all of the page -- drawn before it or after --,
  ## taking the pointer, the keys and a finger's drag as the page does, the page beside it in
  ## use as ever (no dimming, no dialog: Esc and Back stay the page's). The page under `r` takes
  ## no pointer, press or drag there. A menu or a dialog over it takes the input as over the
  ## page. One at a time (not one inside another); `floatCard` draws a card so.
  floatsNow.add r
  if (ui.touch or underOn) and ui.inertDepth == 0:
    ui.targetsNow.add (r, false)      # (0.99.53: its bare face too is no press of the page's under it)
  pushLayer(LayerDialog)
  floatInputWas = inputAs
  inputAs = LayerBase
  swap(floatCovered, ui.blockers)   # (its own controls: not covered by its own place)

proc endFloating*() =
  ## Ends a `beginFloating`.
  swap(floatCovered, ui.blockers)
  floatCovered.setLen(0)
  inputAs = floatInputWas
  floatInputWas = -1
  popLayer()

proc accessEnd*(r: Rect) =
  ## Closes the container `accessBegin` opened, now that its place `r` is
  ## known (a group's height is when its last control is drawn).
  if not accessOn or accessOpen.len == 0: return
  let i = accessOpen[^1]
  if i >= 0 and i < accessTree.len:
    let d = deviceRect(r)
    accessTree[i].x = d.x
    accessTree[i].y = d.y
    accessTree[i].w = d.w
    accessTree[i].h = d.h
  accessOpen.setLen(accessOpen.len - 1)

proc lastNodeAt(): int =
  ## (the node of the control drawn just before -- `ui.lastId`'s --, -1 none)
  if ui.lastId == 0: return -1
  for i in countdown(accessTree.high, max(0, accessTree.len - 12)):
    if accessTree[i].id == uint32(ui.lastId): return i
  -1

proc accessActions*(names: openArray[string]; more: openArray[string] = []): int =
  ## (0.99.43) After a control: what else it does, by name -- a row's Archive and Delete, Move up
  ## and Move down --, offered by the screen reader beside pressing it (TalkBack's actions menu,
  ## VoiceOver's Actions rotor on iOS and macOS, Orca's), the actions a swipe or a drag shows
  ## reachable without them. The one asked for this frame (its index: `names`' first, then
  ## `more`'s) is returned; -1 meanwhile. (Windows' UIA has no such list.) Makes nothing while no
  ## screen reader listens.
  ##
  ## .. code-block:: nim
  ##   if tableRow(mail.subject).clicked: open(mail)
  ##   case accessActions(["Archive", "Delete"])
  ##   of 0: archive(mail)
  ##   of 1: delete(mail)
  ##   else: discard
  result = -1
  if accessCustom.on and ui.lastId != 0 and accessCustom.id == ui.lastId:
    accessCustom.on = false
    if accessCustom.k in 0 ..< names.len + more.len: result = accessCustom.k
  if not accessOn: return
  let at = lastNodeAt()
  if at < 0: return
  accessTree[at].actions.setLen(0)
  for s in names: accessTree[at].actions.add s
  for s in more: accessTree[at].actions.add s

proc testId*(name: string) =
  ## (0.99.43) After a control: what tests find it by -- UI Automator's resource id (Android),
  ## XCUITest's and AppKit's identifier, AT-SPI's AccessibleId, UIA's AutomationId, the kit's own
  ## scripts (`RETRO_SCRIPT`'s `click:NAME`, `findNode`) --, the same whatever language its label
  ## is in. Makes nothing while no screen reader or test reads the tree.
  ##
  ## .. code-block:: nim
  ##   if button(tr"Send"): send()
  ##   testId("send")
  if not accessOn: return
  let at = lastNodeAt()
  if at >= 0:
    accessTree[at].testId.setLen(0)
    accessTree[at].testId.add name

proc accessValueFor*(id: Id): bool =
  ## A screen reader asked widget `id` to take a value (`accessSet`): true
  ## once, for the widget to take it.
  if accessSet.on and accessSet.id == id:
    accessSet.on = false
    return true

proc accessFrameStart() =
  ## (beginFrame: the screen reader's requests done, a new tree begun)
  if not accessStarted and ui.running:
    accessStarted = true
    discard accessStart()
  accessOn = accessListening or accessForced or accessKeep
  if not accessOn: return
  # (one press and one value a frame: the rest wait for the next. One that nobody took in the whole
  # frame before -- its control greyed, or gone by now -- is over: kept, it held up every later one)
  accessPress = 0
  accessSet.on = false
  accessCustom.on = false
  var later: seq[AccessRequest]
  for q in accessRequests:
    let id = Id(q.id)
    case q.action
    of aaPress, aaExpand, aaCollapse:
      if accessPress != 0:
        later.add q
        continue
      accessPress = id
      ui.redraw = true
    of aaFocus:
      # (as Tab moves it: the page scrolls to the control)
      ui.focus = id
      ui.focusMoved = ui.frameNo
      ui.focusByKeys = true
      ui.focusCues = true
      ui.redraw = true
    of aaSetValue:
      if accessSet.on:
        later.add q
        continue
      accessSet = (id, q.text, q.num, true)
      ui.redraw = true
    of aaIncrement, aaDecrement:
      ui.focus = id
      ui.key = if q.action == aaIncrement: KeyUp else: KeyDown
      ui.keyUsed = false
    of aaShowMenu:
      ui.focus = id
      ui.menuKey = true
      ui.rpressed = true
      ui.redraw = true
    of aaScrollIntoView:
      accessSee = id
      ui.redraw = true
    of aaSetCaret: discard
    of aaCustom:
      if accessCustom.on:
        later.add q
        continue
      accessCustom = (id, int(q.num), true)
      ui.redraw = true
  accessRequests = later
  if later.len > 0: ui.redraw = true
  accessPressed = 0
  # (the last frame's nodes kept aside, their strings' room taken again by this one's: 0.99.16)
  for i in countdown(accessTree.high, 0):
    if accessSpare.len >= 8192: break
    accessSpare.add move(accessTree[i])
  accessTree.setLen(0)
  accessHidden.setLen(0)
  sourcePlaces.setLen(0)
  agentMarks.clear()
  agentNext = AgentMark()
  agentRegions.setLen(0)
  accessOpen.setLen(0)
  accessFocusAt = -1
  accessAtInteract = -1
  accessTipAt = -1
  accessLabelUsed = true
  accessNameNext.setLen(0)
  accessNameElse.setLen(0)
  var root = freshNode()
  root.id = 1
  root.parent = -1
  root.role = arWindow
  root.name.add ui.title
  root.w = ui.w * zoom
  root.h = ui.h * zoom
  accessTree.add root

const
  AccessStillMs = 120              # a page that moves: its tree sent once it is still this long
  AccessMostMs = 1000              # ... and this often while it goes on moving

proc accessFrameEnd() =
  ## (endFrame: the tree to the screen reader when it changed. 0.99.49: a page that moves -- a list
  ## scrolled, a drag -- changes it every frame, and a reader of a moving page reads nothing: its
  ## first change at once, the others once it is still, or once a second. What the reader waits for
  ## is not held back: the focus moved, the focused control's own words or value, a page that
  ## changes and does not move)
  if not accessOn: return
  accessOpen.setLen(0)
  # the controls Tab stops at take the focus (a tool button, a chip row of
  # buttons, an app's drawing named for readers do not)
  if ui.tabOrder.len > 0:
    accessStops.clear()
    for t in ui.tabOrder: accessStops.incl t
    for n in accessTree.mitems:
      if Id(n.id) in accessStops: n.states.incl asFocusable
  var h = 0xcbf29ce484222325'u64
  var own = 0xcbf29ce484222325'u64       # (the focused control's: what it is and says, not where)
  template mixTo(h: var uint64; v: uint64) = h = (h xor v) * 0x100000001B3'u64
  template mix(v: uint64) = mixTo(h, v)
  template says(h: var uint64; n: AccessNode) =
    mixTo(h, cast[uint16](n.states).uint64)
    mixTo(h, cast[uint64](n.now)); mixTo(h, n.caret.uint64)
    mixTo(h, n.selA.uint64); mixTo(h, n.selB.uint64)
    for c in n.name: mixTo(h, ord(c).uint64)
    for c in n.value: mixTo(h, ord(c).uint64)
  for n in accessTree:
    mix(n.id.uint64); mix(n.parent.uint64); mix(ord(n.role).uint64)
    mix(n.x.uint64); mix(n.y.uint64); mix(n.w.uint64); mix(n.h.uint64)
    says(h, n)
  if accessKeep:
    accessLast = accessTree
    agentMarksLast = agentMarks
    accessHiddenLast = accessHidden
  if not (accessListening or accessForced): return
  var focusId = 0'u32
  if accessFocusAt >= 0 and accessFocusAt < accessTree.len:
    focusId = accessTree[accessFocusAt].id
    says(own, accessTree[accessFocusAt])
  let t = getTicks()
  # (it moves: a page scrolled or flung, a finger or a button of the mouse held -- and the tree was
  # another one less than 120 ms ago)
  let moves = (scrollAnims.len > 0 or ui.mouseDown) and t - accessSeenAt < AccessStillMs
  if h != accessSeen:
    accessSeen = h
    accessSeenAt = t
  if h == accessSentHash and accessFocusAt == accessSentFocus: return
  if not moves or accessSends == 0 or focusId != accessSentId or own != accessSentOwn or
     t - accessSentAt >= AccessMostMs:
    accessSentHash = h
    accessSentFocus = accessFocusAt
    accessSentId = focusId
    accessSentOwn = own
    accessSentAt = t
    inc accessSends
    accessUpdate(accessTree, accessFocusAt)
  else:
    wakeIn(AccessStillMs - (t - accessSeenAt))

proc focusFrame*(r: Rect) =
  ## The focus ring goes round `r`: the whole of a control whose part that
  ## takes the clicks is smaller (a list beside its scroll bar: round
  ## both). Called by the control that has the focus, after `interact`.
  if ui.ringAt == ui.frameNo: ui.ringRect = r

proc neighbourStop(): Id =
  ## (the focused control gone this frame: its neighbour among this frame's stops -- the one
  ## after the nearest stop before it that is still there, or, if it was the first, the one
  ## after it that still is; 0 when none of its neighbours is: another page, its own first
  ## control)
  let k = ui.stopsBefore.find(ui.focus)
  if k < 0: return
  for b in countdown(k - 1, 0):
    let j = ui.tabOrder.find(ui.stopsBefore[b])
    if j >= 0: return ui.tabOrder[min(j + 1, ui.tabOrder.high)]
  for a in k + 1 .. ui.stopsBefore.high:
    let j = ui.tabOrder.find(ui.stopsBefore[a])
    if j >= 0: return ui.tabOrder[j]

proc drawFocusRing() =
  ## (at the frame's end, over what was drawn after the control: outside
  ## it, or on its edge where a panel's clip would cut the ring off)
  if not focusRing or not ui.focusCues or ui.focus == 0 or ui.ringAt != ui.frameNo or
     ui.ringRect.w <= 0 or ui.ringRect.h <= 0 or not ui.active31 or ringDrawn == ui.frameNo: return
  let r = ui.ringRect
  let c = ui.ringClip
  var x0 = r.x - FocusRingW
  var y0 = r.y - FocusRingW
  var x1 = r.x + r.w + FocusRingW
  var y1 = r.y + r.h + FocusRingW
  if x0 < c.x and r.x >= c.x: x0 = r.x
  if y0 < c.y and r.y >= c.y: y0 = r.y
  if x1 > c.x + c.w and r.x + r.w <= c.x + c.w: x1 = r.x + r.w
  if y1 > c.y + c.h and r.y + r.h <= c.y + c.h: y1 = r.y + r.h
  pushLayer(ui.ringLayer)
  pushClip(c)
  if glassLook():
    # (the newer looks: rounded, as their controls are)
    let rr = rect(x0, y0, x1 - x0, y1 - y0)
    roundFrame(rr, float(min(dp(10), min(rr.w, rr.h) div 2)), float(FocusRingW), ui.theme.select)
  else: box(rect(x0, y0, x1 - x0, y1 - y0), ui.theme.select, FocusRingW)
  popClip()
  popLayer()

var sideNow: tuple[id: Id; x, y, mode: int]
  ## (the press that `interact(..., sideways = true)` follows: its control, where it began, and
  ## whether it went across (1) or down (2) -- 0 not yet)

var fingersSeen* = false
  ## (0.99.45) A finger has pressed on a desktop's touch screen (`Event.fromFinger`): the controls'
  ## places kept for a finger's press beside a small one, as a phone's.
var passedClick: tuple[frame: int; p: Point] = (-1, point(0, 0))
  # (0.99.45: a click a control let go of -- `passClick` -- for the backdrop under it)

proc passClick*() =
  ## (0.99.45) The control asked last had no use for the click let go now -- a selectable text
  ## that chose nothing, a page where no link was --: the backdrop under it (`interact(...,
  ## backdrop = true)`, a feed's row) takes it as its own.
  if ui.released: passedClick = (ui.frameNo, point(ui.mx, ui.my))

var scrollDepth = 0               # (views that can scroll round what is drawn now: `inScroller`)
var clippedDepth = 0
  ## Inside panes, panels and windows that clip their content: what they
  ## hold does not widen the window's page.

var
  pressShowMs* = 90
    ## (0.99.59) On what lies in a view that scrolls a finger's press shows after this long (ms), as Android's
    ## and iOS's do: a finger that comes down to scroll lights up nothing on its way. A tap shorter than that
    ## shows it a moment as the finger lifts. 0: at once, as a mouse's, and as one on a bar or a view that does
    ## not scroll.
  tapShown: tuple[id: Id; till: int]   # (a quick tap's face, a moment after it)
const TapShownMs = 70

proc hintShows*(id: Id; s: string): bool {.inline.} =
  ## (0.99.59) The hint of text box `id` is to be drawn: `s` is empty, and no word is being composed in it --
  ## a phone's keyboard shows what is typed before it is settled, `s` still empty.
  s.len == 0 and not (ui.focus == id and ui.composing.len > 0)

var wordAt: tuple[box: pointer; id: Id; a, b, frame: int]
  ## (the text box that has the keys: its text's place, and where a word being composed goes in)

proc noteWordAt*(s: var string; id: Id; a, b: int) {.inline.} =
  ## (a text box, each frame it has the keys: what is typed goes in place of the bytes a ..< b -- `withWord`)
  wordAt = (cast[pointer](addr s), id, a, b, ui.frameNo)

proc wordIn(s: string): string =
  let a = clamp(wordAt.a, 0, s.len)
  let b = clamp(wordAt.b, a, s.len)
  s[0 ..< a] & ui.composing & s[b .. ^1]

proc withWord*(s: var string): string =
  ## (0.99.59, Qaws') `s` as it reads in its text box now: with the word a phone's keyboard still holds, underlined at the
  ## caret, which goes into `s` itself at a space or Enter. For what an app looks up as one types:
  ##
  ## .. code-block:: nim
  ##   searchBox(query)
  ##   let words = withWord(query).toLowerAscii
  ##
  ## `s` the very variable given to the box; before the box or after it. Nothing held: `s`.
  if ui.composing.len > 0 and wordAt.box == cast[pointer](addr s) and ui.frameNo - wordAt.frame <= 1: wordIn(s)
  else: s

proc withWord*[I: Id](id: I; s: string): string =
  ## The same by the box's id (`peekId`), for a text that is no variable.
  # (generic, 0.99.60: an app's own of this name and shape -- Qaws had one first -- is taken before it, not "ambiguous")
  if ui.composing.len > 0 and wordAt.id == id and ui.focus == id and ui.frameNo - wordAt.frame <= 1: wordIn(s)
  else: s

proc inScroller*(open: bool) {.inline.} =
  ## (0.99.59) What is drawn from here on lies in a view of yours that can scroll now (`open` true), or no
  ## more: a finger's press on it is shown a little later (`pressShowMs`). The kit's panels, pages and
  ## shelves say it themselves.
  if open: inc scrollDepth
  elif scrollDepth > 0: dec scrollDepth

proc pressWaits(): bool {.inline.} =
  ## (a press here may be the start of a scroll)
  pressShowMs > 0 and ui.fingerDown and
    (scrollDepth > 0 or ((ui.pageOn or ui.pageMaxX > 0) and clippedDepth == 0 and layer() == LayerBase and
                         ui.frames.len > 0 and not ui.frames[^1].fixed))

proc interact*(id: Id; r: Rect; focusable = true; enabled = true; backdrop = false;
               whole = false; drags = false; sideways = false; holdToo = false): Hit =
  ## Mouse and focus handling shared by every clickable widget. `backdrop`: it lies under other
  ## controls and takes the presses they leave (a feed's row): a finger's press beside a small
  ## control on it is still the small control's (0.97). A press goes to the control drawn last
  ## where it went down -- the one on top (0.99.3); `whole`: this is a control's whole place,
  ## asked after its own parts (a stepper's - and + asked first): a press on a part is the part's.
  ## `drags` (0.99.31): the control is dragged by what pressed it -- a knob, a strip, a canvas.
  ## A finger that moves past a few pixels otherwise pans the page under it and the control's
  ## `dragging` goes false: with `drags` it keeps the finger, as a slider does, while it is held.
  ## `sideways` (0.99.40): a press on it that goes more across than down is its own -- `sideways`,
  ## `dx` while it is held, `swiped` when it is let go a third of an inch or more across -- and
  ## one that goes down moves the page: a row swiped away in a list that scrolls. (0.99.45) A
  ## backdrop is asked after what lies on it, as a `whole` is: a control on it of any size takes
  ## its own presses (a feed row's selectable text), and a click one lets go (`passClick`) is the
  ## backdrop's.
  ## `holdToo` (0.99.53): a finger that rested on it half a second and more still presses it as it is let go, as a
  ## phone's buttons are pressed -- unless something took the hold: a menu it opened, `takeHold`, a drag. The kit's
  ## buttons, check boxes and switches have it; without it a long press is no click (a row with a menu of its own).
  ui.lastId = id
  ui.lastRect = r
  if accessOn: accessAtInteract = accessTree.len
  recordHit(id, r, whole or backdrop)                 # (a grayed one too: a press on it is nobody's beneath)
  if not enabled:
    if ui.pressTarget.on and ui.pressTarget.id == id: ui.pressTargetSeen = true
    if ui.active == id: ui.active = 0
    if id == ui.focus: ui.focusGrayed = true
    return
  if accessPress != 0 and accessPress == id:
    # (a screen reader pressed it)
    accessPress = 0
    accessPressed = id
    if focusable: ui.focus = id
    result.focused = focusable
    result.clicked = true
    return
  if (ui.touch or underOn or fingersSeen or targetsWanted) and canInput() and not backdrop:
    # (where a finger may press next frame: a press just beside a small one is its)
    let seen = intersect(r, clipRect())
    if seen.w > 0 and seen.h > 0: ui.targetsNow.add (seen, min(r.w, r.h) < dp(TouchTarget))
  if focusable and canInput():
    ui.tabOrder.add id
    stopRects.add intersect(r, clipRect())
    stopFull.add r
    stopParent.add (if ui.treeOpen.len > 0: ui.treeOpen[^1] else: -1'i32)
    ui.stopArea.add ui.areaNow
    ui.stopIndex.add int16(ui.nextTabIndex)
    ui.nextTabIndex = 0
    if inBarNow: ui.notFirst.add id
    elif ui.focusWanted:
      ui.focusWanted = false
      ui.focus = id
  if id == ui.focus and canInput(): ui.focusSeen = true
  result.focused = ui.focus == id
  if result.focused: focusAt(r)
  let over = hover(r)
  if over:
    ui.hot = id
    if pressIsFor(id, r) and takeAnyPress():
      ui.active = id
      ui.spaceDown = false
      if focusable and keysKept == 0:
        ui.focus = id
        ui.focusByKeys = false
        ui.focusCues = false               # (a click: the focus without its ring)
        result.focused = true
  if ui.active == id and not ui.spaceDown:
    if ui.released:
      result.clicked = over
      ui.active = 0
    else:
      result.down = over and ui.mouseDown
      result.dragging = ui.mouseDown
      # (0.99.31: held, the finger is the control's -- set in the frame it went down, before the
      # next frame's touch code would start a pan past the slop)
      if drags and ui.mouseDown: ui.dragsActive = true
  elif holdToo and ui.holdId == id and ui.longFired and not ui.drag.active:
    if ui.released: result.clicked = over
    else: result.down = over and ui.mouseDown
  if ui.fingerDown and not drags and (result.down or result.clicked) and pressWaits():
    # (0.99.59, found with Qaws: rows lit up under every finger that came to scroll)
    let shown = ui.pressAt + pressShowMs - ui.now
    if shown > 0:
      if result.clicked: tapShown = (id, ui.now + TapShownMs)
      elif ui.pressed: ui.redraw = true          # (what acts on the press has it; this frame is not shown)
      else:
        result.down = false
        wakeIn(shown)
  if tapShown.id == id:
    if ui.now < tapShown.till and not ui.mouseDown:
      result.down = true
      wakeIn(tapShown.till - ui.now)
    else: tapShown.id = Id(0)
  if keysKept > 0:
    let k = intersect(r, clipRect())
    if k.w > 0 and k.h > 0: keepersNow.add k
  result.hover = over
  if backdrop and ui.released and passedClick.frame == ui.frameNo and r.contains(passedClick.p):
    passedClick.frame = -1                   # (0.99.45: a click a control on it let go of)
    result.clicked = true
  result.x = ui.mx
  result.y = ui.my
  if result.dragging:
    result.startX = ui.pressX
    result.startY = ui.pressY
  # (0.99.40, Kaff: a long press on it, without the app's own point-in-rect)
  result.held = over and ui.rpressed and canInput()
  if sideways:
    if ui.pressed and ui.active == id: sideNow = (id, ui.mx, ui.my, 0)
    if sideNow.id == id:
      let dx = ui.mx - sideNow.x
      let dy = ui.my - sideNow.y
      if ui.mouseDown:
        if sideNow.mode == 0 and max(abs(dx), abs(dy)) > dp(8):
          sideNow.mode = if abs(dx) > abs(dy): 1 else: 2
        if sideNow.mode == 1:
          ui.dragsActive = true          # (across: the control's, not the page's)
          result.sideways = true
          result.dx = dx
      else:
        if sideNow.mode == 1:
          result.dx = dx
          if abs(dx) >= dp(48): result.swiped = if dx < 0: sdLeft else: sdRight
        if sideNow.mode != 0: result.clicked = false   # (moved: no tap)
        sideNow.id = 0

proc swiped*(r = Rect(); far = 0): SwipeDir =
  ## (0.99.40) The press let go this frame went far and straight -- `far` pixels or more (a third
  ## of an inch, `dp(48)`, when 0), twice as far one way as the other, in under 600 ms --: which
  ## way; `sdNone` for any other. `r`: only a press that began in it. A page swiped to the next,
  ## a sheet down, without the app keeping where the press began.
  if not ui.released: return sdNone
  let p = ui.panFrom
  if r.w > 0 and not r.contains(p): return sdNone
  let dx = ui.mx - p.x
  let dy = ui.my - p.y
  let d = if far > 0: far else: dp(48)
  if ui.now - ui.pressAt > 600: return sdNone
  if abs(dx) >= d and abs(dx) >= 2 * abs(dy): (if dx < 0: sdLeft else: sdRight)
  elif abs(dy) >= d and abs(dy) >= 2 * abs(dx): (if dy < 0: sdUp else: sdDown)
  else: sdNone

var typedHeld: string       # (typed into a focused box drawn inert: given again next frame)
var typedHeldFrame = -1
var focusedInert*: bool
  ## (0.99.40) The text box with the focus was drawn in the `inert` block now open (`editAt` says
  ## so): what was typed this frame is kept for it (`holdTyped`) as the block ends.

proc holdTyped*() =
  ## (0.99.40) This frame's typed text kept for the next: a text box with the focus drawn inert --
  ## a page sliding in (`inert`), the search box focused already -- takes it then, not lost.
  ## `editAt` does it; a box of the app's own calls it.
  if ui.typed.len > 0 and typedHeldFrame != ui.frameNo:
    typedHeldFrame = ui.frameNo
    typedHeld.add ui.typed

# ---- drag and drop ------------------------------------------------------------

var
  outPaths: seq[string]        # the files of the drag in progress, for other programs
  outMade: bool                # ... made already (`DragInfo.files` asked)

proc startDrag*(kind: string; items: openArray[string]; label = ""; glyph = "";
                files: proc (): seq[string] = nil; moveFiles = false) =
  ## Starts dragging `items` (paths, ids...) of `kind`, while the mouse is
  ## down -- typically when a list reports `dragStarted`. Targets see it
  ## with `dropTarget`; letting go over none (or Esc) drops nothing.
  ##
  ## `files`: what it is for other programs, as files on disk -- messages as
  ## .eml files, pictures as PNGs, a file manager's own paths. Made only if
  ## the drag leaves the window, which then becomes the system's drag of
  ## them, to a file manager, a browser, a mail (`dragFilesOut`); brought
  ## back over the window, it is this drag again. `moveFiles`: they may be
  ## moved there instead of copied.
  ui.drag = DragInfo(active: true, kind: kind, items: @items,
                     label: if label.len > 0: label
                            elif items.len == 1: items[0] else: $items.len & " items",
                     glyph: glyph, source: ui.active, files: files,
                     moveFiles: moveFiles)
  outPaths.setLen(0)
  outMade = false
  ui.dragDropping = false
  ui.dragClaimed = false
  ui.active = 0
  ui.dragsActive = true
  ui.redraw = true

proc lifted*(): bool = ui.lift
  ## A finger held still on something, then moved, this frame: on a touch
  ## screen this starts a drag (the mouse just drags).

proc dragging*(kind = ""): bool =
  ## Something (of `kind`, "" any) is being dragged.
  ui.drag.active and (kind.len == 0 or ui.drag.kind == kind)

proc dragCopies*(): bool = CtrlPressed in ui.mods
  ## The drag copies instead of moving (Ctrl is held).

proc cancelDrag*() =
  ## Ends the drag in progress without dropping it anywhere.
  ui.drag = DragInfo()
  ui.redraw = true

# ---- files dropped from the system's file manager ----------------------------

var
  dropFiles: seq[string]       # the files dropped on the window this frame
  dropAt: Point                # ... where
  globalHits*: seq[int]        ## (the shortcuts from the whole desktop pressed
                               ## this frame: `globalHotkey`)

proc droppedFiles*(): seq[string] = dropFiles
  ## The files dropped on the window this frame from the system's file
  ## manager (Explorer, Finder, Nautilus...): their paths. Empty in every
  ## other frame.

proc dropPoint*(): Point = dropAt
  ## Where this frame's files were dropped (logical pixels, as `ui.mx`).

proc fileDropTarget*(r: Rect): seq[string] =
  ## The files dropped this frame inside `r` where nothing covers it (a
  ## dialog, a menu, another window): a place to drop attachments,
  ## pictures, documents. Empty in every other frame.
  if dropFiles.len == 0: return
  let p = dropAt
  if r.contains(p) and clipRect().contains(p) and canInput() and
     (ui.blockers.len == 0 or inputLayerNow() > 0 or not blocked(p)):
    result = dropFiles

proc dropTarget*(r: Rect; kind = ""; enabled = true): DropState =
  ## Whether a drag of `kind` is over `r` (draw `r` highlighted) or was
  ## dropped on it this frame (take `ui.drag.items`). Only the first target
  ## under the pointer takes a drop.
  if not enabled or not dragging(kind) or ui.dragClaimed or not canInput(): return dsNone
  if not (r.contains(point(ui.mx, ui.my)) and clipRect().contains(point(ui.mx, ui.my))):
    return dsNone
  ui.dragOver = true
  if ui.dragDropping:
    ui.dragClaimed = true
    ui.redraw = true
    return dsDropped
  wakeIn(50)
  dsOver

proc dropHighlight*(r: Rect) =
  ## The look of a target a drag is over: the 3.1 look's a frame of the highlight; the newer
  ## looks' a tint of it, a ring of it round its rounded corners (0.93).
  if glassLook():
    let rad = float(min(dp(12), min(r.w, r.h) div 2))
    roundRect(r, rad, Color(r: ui.theme.select.r, g: ui.theme.select.g, b: ui.theme.select.b, a: 34))
    roundFrame(r, rad, float(max(2, dp(2))), ui.theme.select)
    return
  box(r, ui.theme.select)
  box(inset(r, 1), ui.theme.select)

# ---- files dragged out of the window, to other programs ----------------------
#
# The system's drag runs while the button is down and returns when it is let
# go (the app's frame waits meanwhile; the window shows what it showed). Its
# release is reported afterwards, so the press clicks nothing.

var
  outArm: tuple[on: bool; r: Rect; x, y: int]   # a press in a `fileDragSource`
  outResult: DragOutResult     # how the last drag of files out ended

proc lastDragOut*(): DragOutResult = outResult
  ## How the last drag of files out of the window ended: `drCopied` or
  ## `drMoved` (another program took them), `drCancelled`, `drBack` (it came
  ## back into the window as the app's own drag), `drNone`.

proc systemDrag(paths: seq[string]; move, back: bool): DragOutResult =
  ## (the system's drag of `paths`, the press ended: what it began is no click)
  outArm.on = false
  ui.active = 0
  result = startFileDragOut(paths, move, back)
  outResult = result
  ui.redraw = true

var fingerDragOut* = false
  ## (a finger may drag files out to another app: Android's split screen -- retroui/device sets
  ## it, with the system's drag)

proc dragFilesOut*(paths: seq[string]; move = false): bool {.discardable.} =
  ## Drags the files `paths` out of the window now, while the left button is
  ## down: to the system's file manager, a browser's upload box, a mail being
  ## written... The system's drag goes on until the button is let go (or
  ## Esc), and this returns then: true when another program took them
  ## (`lastDragOut` says whether it copied or moved them). The press is over:
  ## what it began clicks nothing; a drag of the toolkit's in progress ends.
  ## False with no paths, the button up, a finger's press, or where the
  ## platform cannot (`canDragFilesOut`: Windows, X11 and macOS can).
  if paths.len == 0 or not ui.mouseDown or (ui.fingerDown and not fingerDragOut) or not canDragFilesOut():
    outResult = drNone
    return false
  if ui.drag.active: cancelDrag()
  systemDrag(paths, move, false) in {drCopied, drMoved}

proc fileDragSource*(r: Rect; paths: proc (): seq[string]; move = false): bool {.discardable.} =
  ## Makes `r` (an attachment, a file's icon) something to drag files out of
  ## the window from: a press inside it that moves a few pixels with the
  ## button down begins the system's drag of the files `paths` gives -- made
  ## only then (an attachment written to a temporary file). That press
  ## clicks nothing. True in the frame another program took them
  ## (`lastDragOut`: copied or moved). Nothing for a finger on a touch
  ## screen, or where the platform cannot (`canDragFilesOut`); call it every
  ## frame, after drawing what is in `r` (`ui.lastRect`).
  if not canDragFilesOut() or (ui.fingerDown and not fingerDragOut): return false
  if ui.pressed:
    if hover(r): outArm = (true, r, ui.mx, ui.my)
    return false
  if not outArm.on or outArm.r != r: return false
  if not ui.mouseDown or ui.released or ui.drag.active:
    outArm.on = false
    return false
  let d = max(3, dp(4))
  if ui.fingerDown:
    if not ui.lift: return false        # (a finger: held still, then moved -- as phones lift things)
  elif abs(ui.mx - outArm.x) < d and abs(ui.my - outArm.y) < d: return false
  outArm.on = false
  let ps = paths()
  if ps.len == 0: return false
  dragFilesOut(ps, move)

proc dragLeftWindow() =
  ## (a drag of the toolkit's left the window with files for other
  ## programs: the system's drag of them from here; back over the window,
  ## the toolkit's goes on)
  if not outMade:
    outMade = true
    outPaths = ui.drag.files()
  if outPaths.len == 0:
    ui.drag.files = nil               # (none to give: it stays in the window)
    return
  case systemDrag(outPaths, ui.drag.moveFiles, true)
  of drBack: discard
  of drNone: ui.drag.files = nil      # (cannot: not tried again)
  else: cancelDrag()                  # taken by another program, or not

# ---- layout -----------------------------------------------------------------

proc top(): ptr LFrame {.inline.} = addr ui.frames[^1]

proc newline(f: ptr LFrame) =
  f.filledRow = false
  f.cx = f.x
  f.cy += f.lineH + Gap
  f.lineH = 0
  inc f.lineNo

var keepStack: seq[tuple[area: Rect; mx: int]]     # (`beginKeepSides`)

type LayoutMark* = object
  ## Where the layout was (`layoutMark`): what `layoutRestore` goes back to
  ## when drawing stopped half way.
  frames, clipped, scrolls, keeps: int
  draw: DrawMark

proc layoutMark*(): LayoutMark =
  ## Where layout and drawing are now: `layoutRestore` goes back to it (a
  ## panel that failed half way leaves no open rows or clips behind).
  LayoutMark(frames: ui.frames.len, clipped: clippedDepth, scrolls: scrollDepth, keeps: keepStack.len, draw: drawMark())

proc layoutRestore*(m: LayoutMark) =
  ## The frames, clips and layers begun since `m` let go (after a fault in
  ## what drew them).
  if ui.frames.len > m.frames: ui.frames.setLen(m.frames)
  clippedDepth = m.clipped
  scrollDepth = m.scrolls
  if keepStack.len > m.keeps:
    ui.mx = keepStack[m.keeps].mx
    keepStack.setLen(m.keeps)
  drawRestore(m.draw)

# ---- faults --------------------------------------------------------------------------------------------

var faultPath = ""     ## (where faults are written: the app's data folder)
var faultFile: array[1024, char]
  ## (the same, where nothing frees it: a fault at the very end -- a signal
  ## while the program ends, its strings gone -- still finds the file,
  ## not a name made of what that memory holds by then)

proc setFaultPath(p: string) =
  faultPath = p
  faultFile[0] = '\0'
  if p.len < faultFile.len:
    for i in 0 ..< p.len: faultFile[i] = p[i]
    faultFile[p.len] = '\0'

when defined(posix) and not defined(wasm):
  # (what a signal handler may call: open, write, close)
  var
    oWrOnly {.importc: "O_WRONLY", header: "<fcntl.h>".}: cint
    oCreat {.importc: "O_CREAT", header: "<fcntl.h>".}: cint
    oAppend {.importc: "O_APPEND", header: "<fcntl.h>".}: cint
  proc cOpen(path: cstring; flags: cint): cint {.importc: "open", header: "<fcntl.h>", varargs.}
  proc cWrite(fd: cint; buf: pointer; n: csize_t): int {.importc: "write", header: "<unistd.h>".}
  proc cClose(fd: cint): cint {.importc: "close", header: "<unistd.h>".}

when androidApp:
  # (a crash of the native code written down too: Nim's own signal handler
  # is left out on Android, where the runtime uses the signals itself)
  {.compile: "crashlog.c".}
  proc retroCrashLog(path: cstring) {.importc: "retro_crash_log", cdecl.}
  # (0.99.29: the app's thread that does not answer -- what it was in, into the fault log)
  proc retroHangWatch(ms: cint) {.importc: "retro_hang_watch", cdecl.}
  proc retroHangUp() {.importc: "retro_hang_up", cdecl.}
  proc retroHangBusy(on: cint) {.importc: "retro_hang_busy", cdecl.}
  proc retroHangPaused(on: cint) {.importc: "retro_hang_paused", cdecl.}   # (0.99.38: away, not stuck)

when androidApp:
  # (0.99.25: the screen's rate as its vsyncs come -- Choreographer's times, the glue's -- for the
  # frame report and the speed log: an app with no speed log had only a guess from its frames'
  # pace, 72 Hz in one run and 100 in the next on a 120 Hz Huawei)
  proc uirelaysVsyncHz(): cint {.importc: "uirelays_vsync_hz", cdecl, gcsafe.}
  systemRefreshHz = proc (): int {.nimcall, gcsafe.} = int(uirelaysVsyncHz())
  proc uirelaysVsyncLastNs(): int64 {.importc: "uirelays_vsync_last_ns", cdecl, gcsafe.}
  proc uirelaysPacing(on: cint) {.importc: "uirelays_pacing", cdecl.}
  # (0.99.28: the screen's highest rate, performance hints, a frame begun late)
  proc uirelaysMaxHz(hz: cint) {.importc: "uirelays_max_hz", cdecl.}
  proc uirelaysPerfStart(on: cint): cint {.importc: "uirelays_perf_start", cdecl.}
  proc uirelaysPerfReport(workNs, targetNs: int64): cint {.importc: "uirelays_perf_report", cdecl.}
  proc uirelaysPerfReported(): cint {.importc: "uirelays_perf_reported", cdecl.}
  proc uirelaysLateStart(on: cint; leadNs: int64) {.importc: "uirelays_late_start", cdecl.}
  proc uirelaysLateTarget(): int64 {.importc: "uirelays_late_target", cdecl.}
  proc uirelaysGlFront(on: cint): cint {.importc: "uirelays_gl_front", cdecl.}
  # (0.99.29: Android 13's frame timelines -- when the frame begun now will be on the glass)
  proc uirelaysPresentExpected(): int64 {.importc: "uirelays_present_expected", cdecl.}
  proc uirelaysFrameTimelines(): cint {.importc: "uirelays_frame_timelines", cdecl.}

# ---- a stop right after the start ------------------------------------------------------------------
#
# A file in the app's data folder says it is starting ("start"; "again"
# after the "stopped" screen's Start); it goes once the app has run 20
# seconds or ended well. Found at the next start beside a fault: the app
# stopped within seconds -- "again": in a loop, what it brings back at its
# start the likely cause (desktop's "stopped" screen leaves it out then).

var
  startMark = ""               ## (the file)
  startMarkAt = -1             ## (when it was written, ui's time; -1: not counted yet)
  prevStartMark = ""           ## (what the last run's said, read at this start)

proc markStarting*(how = "start") =
  ## Writes that the app is starting (`how`: "start", or "again" after the
  ## "stopped" screen's Start); it goes after 20 seconds running.
  if startMark.len == 0: return
  try:
    createDir(startMark.parentDir)
    writeFile(startMark, how)
    startMarkAt = -1
  except IOError, OSError: discard

proc lastStartMark*(): string =
  ## What the last run's start left ("start", "again") when it stopped
  ## within 20 seconds of it; "" when it ran longer or ended well.
  prevStartMark

proc startMarkFrame() =
  ## (each frame: 20 seconds after the start, the mark goes)
  if startMark.len == 0: return
  if startMarkAt < 0: startMarkAt = ui.now
  elif ui.now - startMarkAt > 20_000:
    try: removeFile(startMark)
    except OSError: discard
    startMark = ""

proc writeFault(msg: string) {.tags: [WriteIOEffect], gcsafe, nimcall, raises: [].} =
  {.cast(gcsafe).}:
    try: stderr.write msg
    except CatchableError: discard
    if faultFile[0] != '\0':
      when defined(posix) and not defined(wasm):
        let fd = cOpen(cast[cstring](addr faultFile[0]), oWrOnly or oCreat or oAppend, cint(0o600))
        if fd >= 0:
          if msg.len > 0: discard cWrite(fd, unsafeAddr msg[0], csize_t(msg.len))
          discard cClose(fd)
      else:
        try:
          var f: File
          if open(f, $cast[cstring](addr faultFile[0]), fmAppend):
            f.write(msg)
            f.close()
        except CatchableError: discard

var lastNoted = ""

proc noteFault*(where, msg: string) =
  ## A fault written to the app's fault log (`takeFaults` reads it at the
  ## next start): `where` it came, what it said (the same one again, each
  ## frame: once).
  let m = "--- " & where & "\n" & msg & "\n"
  if m == lastNoted: return
  lastNoted = m
  writeFault(m)

proc peekFaults*(): string =
  ## What the fault log holds, left there ("" when nothing).
  if faultPath.len == 0 or not fileExists(faultPath): return ""
  try: result = readFile(faultPath)
  except CatchableError: discard

proc lastRunStopped*(): bool =
  ## The last run ended in a crash (an error nothing caught, a fault of the
  ## native code, Java's on Android): its report is in the fault log.
  let f = peekFaults()
  "unhandled exception" in f or "--- the app stopped" in f

proc takeFaults*(): string =
  ## What went wrong since the faults were last taken (the last run's end
  ## too, when the program stopped): "" when nothing. The log is emptied.
  result = ""         # (a value at once: see tools/writecheck.py)
  if faultPath.len == 0 or not fileExists(faultPath): return
  try:
    result = readFile(faultPath)
    removeFile(faultPath)
  except CatchableError: discard
  if result.len > 4000: result = "..." & result[^4000 .. ^1]

template guarded*(where: string; body: untyped) =
  ## `body`, and when it fails (an error, a fault of the program), the
  ## layout put back as it was, the fault logged -- the program goes on.
  ## True in `faulted` when it failed.
  let mark {.gensym.} = layoutMark()
  try:
    body
  except Exception as e:
    if e.name == "BusyCancelled": raise        # (Cancel in the busy box: not a fault)
    layoutRestore(mark)
    noteFault(where, e.msg & "\n" & e.getStackTrace())
    ui.lastFault = where & ": " & e.msg
    ui.redraw = true

proc beginClipped*() =
  ## Content from here to `endClipped` is clipped by its container (a
  ## split pane, a scroll panel, an MDI window): it never makes the window
  ## scroll sideways.
  inc clippedDepth

proc endClipped*() =
  ## Ends a `beginClipped`.
  if clippedDepth > 0: dec clippedDepth

var keepWidths, keepWidthsNow: Table[Hash, int]
  ## (rows: how wide the cell each `keepWithNext` keeps with was, last frame and now)

proc keepKey(id: Id; idx: int): Hash = !$(hash(id) !& hash(idx))

proc keepOneLine*() =
  ## (0.99.9) In a row that wraps (`row:` without widths): this one does not -- its widgets
  ## stay side by side, wider than the room if they are (the page scrolls sideways, as a row of
  ## widths does). Wheels that make one picker (`wheelGroup`) keep their row with it.
  if ui.frames.len == 0: return
  let f = top()
  if f.kind == lkRow: f.oneLine = true

proc keepWithNext*() =
  ## In a row that wraps (`row:` without widths): the next widget goes to
  ## the next line with the one after it when the two do not fit on this
  ## one together -- a label stays with its field. A `label` that ends in
  ## ':' does this of itself. (The second widget's width is last frame's:
  ## the first frame, one frame more.)
  if ui.frames.len == 0: return
  let f = top()
  if f.kind == lkRow and f.nw == 0: f.keepNext = true

var fillTold: seq[Id]        # (0.99.38: the rows told of a cell after one that filled them -- a debug build's)

var footGap*: tuple[depth, at, add: int; put: bool] = (0, -1, 0, false)
  ## (0.99.46, the Lumen look: in the frame `depth` deep, the room `add` put before the cell that
  ## begins `at` pixels down it -- the last row of a dialog's buttons, on its own strip --; `put`
  ## once it was)

proc setFootGap*(at, add: int) =
  ## `footGap` in the frame laid out in now (`at` below 0: none).
  footGap = (ui.frames.len, at, add, false)

proc beginCell*(w: int; fill = false): Rect =
  ## Reserve the next layout cell; its height is given later to `endCell`.
  let f = top()
  case f.kind
  of lkCol, lkGroup:
    if footGap.at >= 0 and ui.frames.len == footGap.depth and f.cy - f.y == footGap.at:
      f.cy += footGap.add
      footGap.at = -1
      footGap.put = true
    let ww = if fill or w <= 0 or w > f.w: f.w else: w
    result = rect(if f.center: f.x + (f.w - ww) div 2 else: f.x, f.cy, ww, 0)
  of lkRow:
    when not defined(release):
      # (0.99.38, Jamra's: a `col` with no width in a `row:` takes the rest of the line -- what comes
      # after it goes to the next line, or out of sight in a row kept to one: said once a row)
      if f.filledRow and f.nw == 0 and f.id notin fillTold and fillTold.len < 64:
        fillTold.add f.id
        stderr.writeLine "retroui: a control after a `col` (or a cell that fills) in a `row:` has no " &
                         "room left on its line -- the column took the rest: give it a width (`col(240):`) " &
                         "or put the control before it (this row told once; a debug build's word)"
    var ww = if w <= 0: 80 else: w
    if f.nw > 0:
      if f.idx > 0 and f.idx mod f.nw == 0: newline(f)
      let spec = f.widths[f.idx mod f.nw]
      if spec > 0: ww = spec
      elif f.idx < f.nw: f.zeroNow += ww
    elif fill:
      ww = max(20, f.x + f.w - f.cx)
      f.filledRow = true
    if f.keepTo > 0 and f.idx + 1 == f.keepTo:
      # (the cell a label keeps with: how wide it is, for the label next frame)
      let k = keepKey(f.id, f.idx)
      keepWidthsNow[k] = ww
      if keepWidths.getOrDefault(k, -1) != ww: ui.redraw = true
      f.keepTo = 0
    var after = 0                      # (a label: the room its field needs too)
    if f.keepNext:
      f.keepNext = false
      f.keepTo = f.idx + 2
      let next = keepWidths.getOrDefault(keepKey(f.id, f.idx + 1), 0)
      if next > 0 and ww + Gap + next <= f.w: after = Gap + next
    f.natW += ww + Gap
    if f.springX >= 0:
      f.tailNow += ww + Gap            # after a spring: measured, not wrapped
    elif f.nw == 0 and not f.oneLine and f.cx > f.x and f.cx + ww + after > f.x + f.w:
      newline(f)
      # (one that fills what is left of the line, wrapped: all of the new line -- a row in a
      # row after one that took the line, as `timeWheels` after `dateWheels`)
      if fill: ww = f.w
    result = rect(f.cx, f.cy, ww, 0)
    # a row of fixed widths wider than the window: the page scrolls sideways
    if layer() == 0 and not f.fixed and clippedDepth == 0 and
       f.cx + ww + ui.pageX > ui.contentRight:
      ui.contentRight = f.cx + ww + ui.pageX
    f.cx += ww + Gap
    inc f.idx

proc notePlaced*(r: Rect) =
  ## While `ui.measuring`: `r` added to `ui.placed` (what was drawn where:
  ## the cells, and the bars, menus and dialogs that are not cells).
  if not ui.measuring or r.w <= 0 or r.h <= 0: return
  if ui.placed.w == 0: ui.placed = r
  else:
    let x0 = min(ui.placed.x, r.x)
    let y0 = min(ui.placed.y, r.y)
    ui.placed = rect(x0, y0, max(ui.placed.x + ui.placed.w, r.x + r.w) - x0,
                     max(ui.placed.y + ui.placed.h, r.y + r.h) - y0)

type LinesLaid* = object
  ## (0.99.49) The first lines a column laid out, noted while `lineWatch` is its depth: a feed row's, for
  ## the dot beside one of them.
  depth*: int                         ## `ui.frames.len` of the column (0: none watched)
  n*: int
  at*: array[8, tuple[y, h: int; leaf: bool]]   ## (`leaf`: one control, not a row of them)

var lineWatch*: LinesLaid

proc watchLines*(on = true) =
  ## (0.99.49) The first lines of the column open now noted in `lineWatch` as they are laid, or no more.
  lineWatch.depth = if on: ui.frames.len else: 0
  if on: lineWatch.n = 0

proc endCell*(r: Rect; h: int; natural = -1) =
  ## Finish a cell `h` pixels high; `natural` is the height its content
  ## needs when that is less (groups grow to the height of their row).
  if ui.measuring: notePlaced(rect(r.x, r.y, max(1, r.w), max(1, h)))
  let f = top()
  case f.kind
  of lkCol, lkGroup:
    if lineWatch.depth == ui.frames.len and lineWatch.n < lineWatch.at.len and h > 0:
      lineWatch.at[lineWatch.n] = (r.y, h, r.h > 0)
      inc lineWatch.n
    f.cy = r.y + h + Gap
    f.bottom = max(f.bottom, r.y + h)
    if f.restOn and f.restY < 0: f.restY = r.y + h
  of lkRow:
    f.lineH = max(f.lineH, h)
    f.bottom = max(f.bottom, f.cy + f.lineH)
    f.natMax = max(f.natMax, if natural >= 0: natural else: h)
    let ln = min(f.lineNo, f.lineNat.high)
    f.lineNat[ln] = max(f.lineNat[ln], int32(if natural >= 0: natural else: h))

var placeGlide*: proc (r: Rect): Rect {.nimcall.}
  ## (where each box `place` gives is drawn instead, while it is set -- `motion.animateChanges`
  ## springs them from where they were: the layout goes on from where they are)

proc place*(w, h: int; fill = false): Rect =
  ## A cell for a leaf widget of natural size `w` x `h`. In a row, widgets
  ## lower than the row height are centered on it.
  result = beginCell(w, fill)
  result.h = h
  let f = top()
  if f.kind == lkRow and h < f.rowH:
    result.y += (f.rowH - h) div 2
    endCell(result, f.rowH)
  else:
    endCell(result, h)
  if placeGlide != nil: result = placeGlide(result)

proc cellRoom*(): int =
  ## The widest the next cell can be: a fixed width of the row it is in,
  ## else the whole width of the row or column (text wraps to it).
  if ui.frames.len == 0: return max(10, ui.w - ui.safe.left - ui.safe.right - 2 * Pad)
  let f = top()
  if f.kind == lkRow and f.nw > 0:
    let spec = f.widths[f.idx mod f.nw]
    if spec > 0: return spec
  f.w

proc available*(): int =
  ## Width left in the current line.
  if ui.frames.len == 0: return max(10, ui.w - ui.safe.left - ui.safe.right - 2 * Pad)
  let f = top()
  if f.kind == lkRow: f.x + f.w - f.cx else: f.w

proc remainingH*(): int =
  ## Height left in the current pane, or above the status bar (less the
  ## borders of the groups, tabs and cards around).
  var below = 0
  for i in countdown(ui.frames.high, 0):
    let f = addr ui.frames[i]
    if f.limitY > 0: return max(20, f.limitY - below - top().cy)
    below += f.reserve
  # (the status bar may come before the content or after it: then the
  # last frame's says where it is)
  let left = min(ui.prevBottom, ui.bottom) - Pad - below - top().cy - top().dy
  # (at least a few items' room -- a list at the foot of a long page, which scrolls -- but
  # never more than the window has; a bare window: what is left, as it is)
  if ui.bare: max(0, left)
  else: max(min(ItemH * 4 + 2, max(20, ui.bottom - ui.contentTop)), left)

var restTails: Table[Hash, int]      # (how tall what is under a `fillH` control was, by its column)

proc fillH*(): int =
  ## (0.99.48) The height a control with `height = -1` takes: what is left above the status bar or in
  ## the pane (`remainingH`), less what comes under it -- a row of buttons, a pager --, as tall as that
  ## was last frame (the first frame, a frame more). Call it once, right before the control is placed:
  ## `canvas(0, fillH())`. Two of them in one column, or more under it than half the room: all of
  ## what is left, and the page scrolls.
  let room = remainingH()
  var tail = 0
  var i = ui.frames.high
  while i >= 0:
    let f = addr ui.frames[i]
    if f.kind != lkRow:
      if not f.restOn:
        f.restOn = true
        f.restY = -1
        f.restKey = hash((i, f.x, f.y + f.dy))
        tail += restTails.getOrDefault(f.restKey, 0)
      elif f.restY >= 0:
        f.restMany = true              # (a second one under the first: each as it was)
      else:
        tail += restTails.getOrDefault(f.restKey, 0)
    if f.limitY > 0: break
    dec i
  result = room
  if tail > 0 and tail <= room div 2: result = max(min(room, ItemH * 4 + 2), room - tail)
  let f = top()
  if f.kind != lkRow and f.restY < 0: f.restY = f.cy + result

type SizeClass* = enum
  ## How much room the window has, in design pixels of width (the classes
  ## Android and the web use): phones, tablets and small windows, desktops.
  scCompact,      ## under 600: one column, stacked
  scMedium,       ## 600 to 1023: two columns, side panels may fold
  scExpanded      ## 1024 and more: everything side by side

proc sizeClass*(): SizeClass =
  ## How much room the window has: phone, tablet, desktop.
  let w = float(ui.w) / max(0.1, ui.k)
  if w < 600: scCompact elif w < 1024: scMedium else: scExpanded

proc isCompact*(): bool = sizeClass() == scCompact
  ## A phone in portrait, or a narrow window.

proc responsive*[T](compact, medium, expanded: T): T =
  ## The value for the window's size class.
  case sizeClass()
  of scCompact: compact
  of scMedium: medium
  of scExpanded: expanded

proc columnsFor*(minW: int; maxCols = 6): int =
  ## How many columns at least `minW` design pixels wide fit in the space
  ## the layout is at.
  clamp((available() + Gap) div max(1, dp(minW) + Gap), 1, maxCols)

proc space*(px = Gap; scaled = false) =
  ## Empty space: down in a column, right in a row -- `px` logical pixels, or with `scaled`
  ## design pixels (as `col`'s width and `beginRow`'s widths are: `space(16, scaled = true)`).
  ## After a row's `spring` it is kept at the row's end too. In a row of widths `space(0)` is
  ## an empty cell: `row([-1, 0]): space(0); button("OK")` puts OK at the row's end (as
  ## `row: spring(); button("OK")` does).
  let f = top()
  let px = if scaled: dp(px) else: px
  if f.kind == lkRow and px == 0 and f.nw > 0:
    # (0.99.32: in a row of widths `space(0)` is its cell, left empty -- `row([-1, 0]): space(0);
    # button(...)` puts the button at the row's end; before, it took no cell and the button the
    # wide one)
    if f.widths[f.idx mod f.nw] > 0: discard place(1, 0)
    return
  if f.kind == lkRow:
    f.cx += px
    f.natW += px
    if f.springX >= 0: f.tailNow += px
  else: f.cy += px

proc beginRowPx*(widths: openArray[int] = []; rowH = CtrlH; scaled = false) =
  ## `beginRow` with fixed widths in logical pixels (not scaled).
  let cell = beginCell(0, fill = true)
  var f = LFrame(kind: lkRow, x: cell.x, y: cell.y, w: cell.w, dy: top().dy,
                 cx: cell.x, cy: cell.y, rowH: rowH, bottom: cell.y,
                 id: makeId(0x526f77'u32), springX: -1)
  let st = addr state(f.id)
  f.prevH = st.aux
  f.prevN = min(int(st.lineN), f.prevLines.len)
  for i in 0 ..< f.prevN: f.prevLines[i] = (if st.lineN <= 4: st.lineIn[i] else: st.lines[i])
  f.tailPrev = st.aux2
  f.springsPrev = st.scrollY            # (a row's state: its springs and their room, last frame)
  f.freePrev = st.scrollX
  f.nw = min(widths.len, f.widths.len)
  var fixed = 0
  var shares = 0
  for i in 0 ..< f.nw:
    if widths[i] > 0: fixed += (if scaled: dp(widths[i]) else: widths[i])
    elif widths[i] < 0: shares += -widths[i]
  # (the widgets of their own width: as wide as last frame)
  let room = max(0, cell.w - fixed - Gap * (f.nw - 1) - st.caret)
  var given = 0
  var left = shares
  for i in 0 ..< f.nw:
    f.widths[i] =
      if widths[i] > 0: (if scaled: dp(widths[i]) else: widths[i])
      elif widths[i] < 0:
        # the last share takes what rounding left over
        let w = if left == -widths[i]: room - given
                else: room * -widths[i] div max(1, shares)
        given += w
        left -= -widths[i]
        max(20, w)
      else: 0
  ui.frames.add f
  nodeBegin(nkRow, f.id, rect(cell.x, cell.y, cell.w, max(0, f.prevH)))

proc beginRow*(widths: openArray[int] = []; rowH = CtrlH) =
  ## Widgets side by side. `widths`: > 0 a fixed width (in design pixels,
  ## scaled like everything else), 0 the widget's own width, -n a share of
  ## the room left (-1 and -2: one third and two thirds). More widgets
  ## than widths wrap to new lines.
  beginRowPx(widths, rowH, scaled = true)

var springTails, springTailsNow: Table[Hash, int]
  ## (columns: how tall what follows each `spring` was, last frame and now)

proc barSpring*(tail: int) =
  ## In a bar's row (`pushRow`): what is placed after this goes to the
  ## row's right end, `tail` pixels wide in all (0: where it is -- it is
  ## measured, `barTail`).
  let f = top()
  if f.kind != lkRow: return
  if tail > 0: f.cx = max(f.cx, f.x + f.w - tail)
  f.springX = f.cx
  f.tailNow = 0

proc barTail*(): int =
  ## How wide what was placed in a bar's row since `barSpring` is.
  let f = top()
  if f.kind == lkRow: max(0, f.tailNow - Gap) else: 0

proc spring*() =
  ## In a row: the widgets after it go to the row's right end. In a column
  ## (the window, a pane, a `col`, a group): those after it go to the
  ## bottom of the room it has -- a button at a page's foot -- as tall as
  ## they were last frame (the first frame, a frame more).
  let f = top()
  if f.kind == lkRow:
    if f.springsPrev >= 2:
      # (several springs in the row: the room left shared between them -- two round a label
      # put it in the middle; the last takes what rounding left over)
      let share = max(0, f.freePrev) div f.springsPrev
      let extra = if f.springsNow == f.springsPrev - 1: max(0, f.freePrev) - share * f.springsPrev else: 0
      f.cx += share + extra
    else:
      f.cx = max(f.cx, f.x + f.w - f.tailPrev)
    inc f.springsNow
    f.springX = f.cx
    f.tailNow = 0
    return
  # (which spring: the column's place and how many there are above it)
  let key = hash((ui.frames.len, f.x, f.y, f.springOn))   # (not its width: a scroll bar comes and goes)
  let room = remainingH()
  let tail = springTails.getOrDefault(key, 0)
  if room > tail: f.cy += room - tail
  f.bottom = max(f.bottom, f.cy)
  f.springOn = true
  f.springY = f.cy
  f.springKey = key

proc springEnd(f: LFrame) =
  ## (a column ends: how tall what followed its spring, or the control that took the height left, was
  ## for the next frame -- one more frame when it changed)
  if f.restOn:
    let tail = if f.restMany or f.restY < 0: 0 else: max(0, f.bottom - f.restY)
    if restTails.getOrDefault(f.restKey, 0) != tail:
      if restTails.len > 200: restTails.clear()
      restTails[f.restKey] = tail
      ui.redraw = true
  if not f.springOn: return
  let tail = max(0, f.bottom - f.springY)
  springTailsNow[f.springKey] = tail
  if springTails.getOrDefault(f.springKey, -1) != tail: ui.redraw = true

proc endRow*() =
  ## Ends a `beginRow`.
  let f = ui.frames.pop()
  if f.id != 0:
    if f.natMax != f.prevH:
      state(f.id).aux = f.natMax
      ui.redraw = true
    let n = min(f.lineNo + 1, f.lineNat.len)
    var same = f.prevN == n
    if same:
      for i in 0 ..< n:
        if f.prevLines[i] != f.lineNat[i]:
          same = false
          break
    if not same:
      let st = addr state(f.id)
      st.lineN = int32(n)
      if n <= 4:
        for i in 0 ..< n: st.lineIn[i] = f.lineNat[i]
      else:
        st.lines.setLen(n)
        for i in 0 ..< n: st.lines[i] = f.lineNat[i]
      ui.redraw = true
    let tail = if f.springX >= 0: max(0, f.tailNow - Gap) else: 0
    if tail != f.tailPrev:
      state(f.id).aux2 = tail
      ui.redraw = true
    let free = if f.lineNo == 0: f.w - max(0, f.natW - Gap) else: 0
    if f.springsNow != f.springsPrev or (f.springsNow >= 2 and free != f.freePrev):
      let st = addr state(f.id)
      st.scrollY = f.springsNow
      st.scrollX = free
      ui.redraw = true
    if f.zeroNow != state(f.id).caret:
      state(f.id).caret = f.zeroNow
      ui.redraw = true
  nodeEnd(max(f.bottom, f.cy + f.lineH) - f.y)
  endCell(rect(f.x, f.y, f.w, 0), max(f.bottom, f.cy + f.lineH) - f.y)

proc beginCol*(w = 0) =
  ## A column `w` design pixels wide (0: all the room there is).
  let cell = beginCell(dp(w), fill = w <= 0)
  ui.frames.add LFrame(kind: lkCol, x: cell.x, y: cell.y, w: cell.w, dy: top().dy,
                       cx: cell.x, cy: cell.y, bottom: cell.y)

proc endCol*() =
  ## Ends a `beginCol`.
  let f = ui.frames.pop()
  springEnd(f)
  endCell(rect(f.x, f.y, f.w, 0), f.bottom - f.y)

template row*(body: untyped) =
  ## Widgets side by side, each at its natural width (wrapping when full).
  beginRow()
  body
  endRow()

template row*(widths: openArray[int]; body: untyped) =
  ## Widgets side by side in columns: a width > 0 is fixed, -1 shares the
  ## rest, 0 is the widget's own width. More widgets than widths wrap.
  ## The widths are design pixels, scaled as everything is: write
  ## `row([80, -1])`, not `row([dp(80), -1])` (that scales twice: the
  ## columns too wide on a tablet or a phone); widths measured on the
  ## screen (a text's width) go to `rowPx`.
  beginRow(widths)
  body
  endRow()

template rowPx*(widths: openArray[int]; body: untyped) =
  ## `row` with widths in logical pixels, as they are (measured on the
  ## screen: `textWidth`, `dp`): not scaled again.
  beginRowPx(widths)
  body
  endRow()

template col*(body: untyped) =
  ## Widgets stacked top to bottom (a column inside a row).
  beginCol()
  body
  endCol()

template col*(width: int; body: untyped) =
  ## A column `width` design pixels wide.
  beginCol(width)
  body
  endCol()

template adaptive*(minW: int; body: untyped) =
  ## As many equal columns as fit, each at least `minW` design pixels
  ## wide; the widgets (groups, cards) of `body` flow through them and wrap.
  ## One column on a phone, three on a desktop -- with the same code.
  block:
    let n = columnsFor(minW)
    var ws: array[16, int]
    for i in 0 ..< n: ws[i] = -1
    beginRow(ws.toOpenArray(0, n - 1))
    body
    endRow()

var boxes: seq[tuple[cell: Rect; pad: int]]
  ## (the boxes begun and not ended: `beginBox`)

proc beginBox*(pad = 0; maxW = 0; center = false) =
  ## A column in the room there is (0.99.9): `pad` design pixels of room round what is in it, at
  ## most `maxW` design pixels wide (0: all the room) and then in the middle of the room, its
  ## cells narrower than it in its middle (`center`). `endBox` ends it.
  let cell = beginCell(0, fill = true)
  let p = dp(pad)
  var x = cell.x + p
  var w = max(0, cell.w - 2 * p)
  if maxW > 0 and dp(maxW) < w:
    x += (w - dp(maxW)) div 2
    w = dp(maxW)
  boxes.add (cell, p)
  ui.frames.add LFrame(kind: lkCol, x: x, y: cell.y + p, w: w, dy: top().dy, cx: x,
                       cy: cell.y + p, bottom: cell.y + p, center: center)

proc endBox*() =
  ## Ends `beginBox`.
  if boxes.len == 0: return
  let (cell, p) = boxes.pop()
  let f = ui.frames.pop()
  springEnd(f)
  endCell(rect(cell.x, cell.y, cell.w, 0), f.bottom - f.y + 2 * p)

template padded*(n: int; body: untyped) =
  ## What `body` lays out with `n` design pixels of room all round it (0.99.9).
  beginBox(pad = n)
  body
  endBox()

template centered*(body: untyped) =
  ## What `body` lays out each in the middle of the room, a label, a button, a dial's face: one
  ## under another (0.99.9; a cell as wide as the room fills it as before).
  beginBox(center = true)
  body
  endBox()

template column*(maxW: int; body: untyped) =
  ## What `body` lays out in a column at most `maxW` design pixels wide, in the middle of the room
  ## (0.99.9): `column(maxW = 430):` a phone's width of form on a tablet or a desktop.
  beginBox(0, maxW)
  body
  endBox()

proc layoutDepth*(): int = ui.frames.len
  ## How many rows, columns, groups and frames are open now (a control that
  ## opens one and ends it later knows its own by this).

proc rowHeight*(): int =
  ## In a row: the height the tallest cell of the current line needed last
  ## frame (for panels that grow to line up with their neighbours), else 0.
  ## Call it right after `beginCell`.
  if ui.frames.len == 0 or top().kind != lkRow: return 0
  let f = top()
  if f.lineNo < f.prevN: int(f.prevLines[f.lineNo]) else: f.prevH

proc groupHead*(): int {.inline.} =
  ## The room a group box keeps round its title, over what is in it: 3.1's 6 pixels -- its title
  ## stands in the frame's line --, in the newer looks, where the title is in the card, as much
  ## over it as beside it (0.99.49).
  if glassLook(): dp(7) + dp(4) else: 6

proc beginGroup*(title: string) =
  ## Starts a group box (see `group`).
  let cell = beginCell(0, fill = true)
  if accessOn: accessBegin(arGroup, title, rect(cell.x, cell.y, cell.w, FontH))
  let minH = rowHeight()
  ui.frames.add LFrame(kind: lkGroup, x: cell.x + 10, y: cell.y, dy: top().dy,
                       w: max(10, cell.w - 20), cx: cell.x + 10,
                       cy: cell.y + FontH + (if title.len > 0: groupHead() else: 6),
                       bottom: cell.y + FontH + (if title.len > 0: groupHead() - 4 else: 2),
                       title: title, prevH: minH, reserve: 9,
                       widths: [cell.x, cell.w, 0, 0, 0, 0,
                       0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
  nodeBegin(nkGroup, 0, rect(cell.x, cell.y, cell.w, minH), title)

proc groupCell*(): Rect =
  ## Where the group begun last (`beginGroup`) is: its height not known yet.
  let f = top()
  rect(f.widths[0], f.y, f.widths[1], 0)

proc pushRow*(r: Rect; rowH = CtrlH) =
  ## A row at an explicit rectangle (tool bars).
  ui.frames.add LFrame(kind: lkRow, x: r.x, y: r.y, w: r.w, cx: r.x,
                       cy: r.y, rowH: rowH, bottom: r.y, fixed: true)

proc barsBottom*(): int =
  ## Where the bars at the top of the window (caption, menu, tool bar) end:
  ## the window's content starts a margin under it.
  ui.contentTop - Pad

proc shiftContent*(dy: int) =
  ## Move the window's content down (a bar was added on top).
  ui.frames[0].cy += dy
  ui.frames[0].bottom += dy
  ui.contentTop += dy

proc pushFrame*(r: Rect; reserve = 0; inPage = false; filled = false) =
  ## A column at an explicit rectangle (dialogs, popups, panes). A height
  ## (`r.h` > 0) is what `remainingH` hands out inside it. Panels drawn in
  ## the window's content (tabs, cards) pass `inPage`, and `reserve`: the
  ## room their border needs below what is inside. `filled` (0.99.32): a choice of its own
  ## width -- `segmented` -- fills it, as a table group's rows do (`columnFilled`).
  let dy = if inPage and ui.frames.len > 0: top().dy else: 0
  ui.frames.add LFrame(kind: lkCol, x: r.x, y: r.y, w: r.w, cx: r.x,
                       cy: r.y, bottom: r.y, dy: dy, reserve: reserve,
                       limitY: if r.h > 0: r.y + r.h else: 0, filled: filled)

proc columnFilled*(): bool =
  ## (0.99.32) The cells go down a column whose choices fill it (`pushFrame(filled = true)`: a
  ## table group's): a `segmented` of no width given is as wide as the column.
  ui.frames.len > 0 and top().kind != lkRow and top().filled

proc popFrame*(): int =
  ## Pops a `pushFrame` column and returns the height its content used.
  let f = ui.frames.pop()
  springEnd(f)
  f.bottom - f.y

proc frameBottom*(): int = top().bottom
  ## The lowest point the current column or row has reached.

proc offscreenIn(w, h: int; body: proc ()): Bitmap =
  let r = rect(0, 0, w, h)
  let was = ui.redraw
  let occ = ui.occ                  # (the second time its controls get the same ids)
  let occN = ui.occN
  for pass in 0 .. 1:
    # (drawn again once when what it laid out changed: a card's height is known a frame later)
    if pass > 0: (ui.occ, ui.occN) = (occ, occN)
    ui.redraw = false
    result = pictureOf(r, proc () =
      pushFrame(r)
      body()
      discard popFrame())
    if not ui.redraw: break
  ui.redraw = ui.redraw or was

template offscreen*(w, h: int; body: untyped): Bitmap =
  ## (0.99.42) A picture `w` by `h` logical pixels of what `body` lays out from its top left, `w`
  ## wide -- off the screen, and as tall as you make it, taller than the window or not: a
  ## report, a card, a long list to save or share (`let pic = offscreen(dp(360), dp(1400)):
  ## report()`; `offscreen(r)` draws at `r` as it is). What settles a frame later -- a card's
  ## height -- is settled in it (drawn twice when it must be). Controls in it take the pointer at
  ## the window's top left: give one also on the screen a key of its own.
  offscreenIn(w, h, proc () = body)

proc layoutOrigin*(): (int, int) =
  ## The top left corner of the row or column being laid out (where it is
  ## now: scrolled with its page).
  if ui.frames.len == 0: (0, 0) else: (top().x, top().y)

proc layoutY*(): int = top().cy
  ## Where the current column's next cell starts (in a row: its line's top).

proc besideColumns*(): tuple[before, after: bool] =
  ## (0.99.46) The cells go down a column of a row -- a pane beside another --: whether another
  ## stands before it on its line, and room for one after it.
  let n = ui.frames.len
  if n < 2 or ui.frames[n - 1].kind != lkCol or ui.frames[n - 2].kind != lkRow: return
  template c: untyped = ui.frames[n - 1]
  template r: untyped = ui.frames[n - 2]
  (c.x > r.x + 1, c.x + c.w < r.x + r.w - 1)

proc barToTop*(gap: int; inPanes = false) =
  ## (0.99.46) What comes next is a bar at the page's top: its cell `gap` under the bars over it, the
  ## page's margin given back. Nothing where the column has begun, or is not the page's (`inPanes`:
  ## or a pane's that starts at the page's top, 0.99.47).
  if ui.frames.len > 0 and top().kind == lkCol and top().cy == top().y and
     top().cy + top().dy <= ui.barY + Pad + 1 and
     (inPanes or top().x <= ui.winX + ui.safe.left + Pad + 1):
    # (0.99.47: never over the bars' foot -- a pane of the app's own that starts there already)
    top().cy = min(top().cy, max(top().cy - max(0, Pad - gap), ui.barY - top().dy + gap))

proc narrowColumn*(left, right: int) =
  ## (0.99.47) The column being laid out `left` in at its start and `right` at its end from here on;
  ## the same, negative, gives it back: a bar's controls between the window's buttons.
  top().x += left
  top().cx += left
  top().w -= left + right

proc layoutX*(): int = top().cx
  ## Where the current row's next cell starts (in a column: its left).

proc layoutWidth*(): int = top().w
  ## The current column's (or row's) width.

proc inColumn*(): bool = ui.frames.len > 0 and top().kind != lkRow
  ## The cells go down (a column, a panel, a group), not across a row.

proc skipDown*(px: int) =
  ## The current column goes down `px` as if cells `px` high were there,
  ## the gap after the last one counted (its bottom too, so a panel's
  ## scroll bar counts them): the room of rows not drawn (`visibleRows`).
  if px <= 0 or ui.frames.len == 0: return
  let f = top()
  if f.kind == lkRow: return
  f.cy += px
  f.bottom = max(f.bottom, f.cy - Gap)

# ---- a window in the window, controls without input --------------------------------------------

type WindowBoxState* = object
  ## What `beginWindowBox` put aside (for `endWindowBox`).
  w, h, bottom, prevBottom, barY, contentTop, contentRight, winX, winY: int
  safe: tuple[top, left, bottom, right: int]
  frames: seq[LFrame]
  screen: Rect

var boxFrames: seq[LFrame]       # (the box's columns: kept, so a box takes no memory)

proc beginWindowBox*(r: Rect): WindowBoxState =
  ## Starts laying out a window of its own at `r` (see `windowBox`).
  result = WindowBoxState(w: ui.w, h: ui.h, bottom: ui.bottom, prevBottom: ui.prevBottom,
                          barY: ui.barY, contentTop: ui.contentTop,
                          contentRight: ui.contentRight, winX: ui.winX, winY: ui.winY,
                          safe: ui.safe,
                          screen: screenClip())
  swap(result.frames, ui.frames)
  swap(ui.frames, boxFrames)
  ui.frames.setLen(0)
  ui.winX = r.x
  ui.winY = r.y
  ui.w = r.w
  ui.h = r.y + r.h
  ui.bottom = r.y + r.h
  ui.prevBottom = ui.bottom
  ui.barY = r.y
  ui.safe = (0, 0, 0, 0)
  let topY = r.y + Pad
  ui.contentTop = topY
  ui.contentRight = 0
  ui.frames.add LFrame(kind: lkCol, x: r.x + Pad, y: topY, w: max(10, r.w - 2 * Pad),
                       cx: r.x + Pad, cy: topY, bottom: topY)
  pushClip(r)
  setScreenClip(clipRect())      # (its pop-ups and bars stay in the box)

proc endWindowBox*(s: var WindowBoxState) =
  ## Ends a `beginWindowBox`: the window's own layout back.
  setScreenClip(s.screen)
  popClip()
  swap(ui.frames, boxFrames)
  swap(ui.frames, s.frames)
  ui.w = s.w
  ui.h = s.h
  ui.bottom = s.bottom
  ui.prevBottom = s.prevBottom
  ui.barY = s.barY
  ui.contentTop = s.contentTop
  ui.contentRight = s.contentRight
  ui.winX = s.winX
  ui.winY = s.winY
  ui.safe = s.safe

template windowBox*(r: Rect; body: untyped) =
  ## `body` laid out as a window of its own at `r`, inside this one: its
  ## menu bar, tool bars and status bar along `r`'s edges, its content in
  ## between, and `isCompact` and the size classes asking `r`'s width -- a
  ## preview of a window (a designer's form, a guide's picture). Pair it with
  ## `inert` when its controls should not take input.
  block:
    var wbState = beginWindowBox(r)
    try:
      body
    finally:
      endWindowBox(wbState)

type InertState* = object
  ## What `beginInert` put aside (for `endInert`).
  key: KeyCode
  mnemonic: char
  altTapped, keyUsed, byBackNow: bool
  typed: string
  dialogTopNow: Id
  popupRectNow, popupRect2Now, overlayNow: Rect
  overlayLayerNow: int

proc beginInert*(): InertState =
  ## Starts drawing without input (see `inert`).
  result = InertState(key: ui.key, mnemonic: ui.mnemonic, altTapped: ui.altTapped,
                      keyUsed: ui.keyUsed, byBackNow: ui.byBackNow,
                      dialogTopNow: ui.dialogTopNow, popupRectNow: ui.popupRectNow,
                      popupRect2Now: ui.popupRect2Now, overlayNow: ui.overlayNow,
                      overlayLayerNow: ui.overlayLayerNow)
  inc ui.inertDepth
  ui.key = KeyNone
  ui.mnemonic = '\0'
  ui.altTapped = false
  ui.keyUsed = true
  swap(result.typed, ui.typed)         # (what was typed put aside, not copied)

proc endInert*(s: var InertState) =
  ## Ends a `beginInert`: the keys back; what was drawn claimed nothing (a
  ## dialog in it is not the window's dialog, a menu not its menu).
  dec ui.inertDepth
  ui.key = s.key
  ui.mnemonic = s.mnemonic
  ui.altTapped = s.altTapped
  ui.keyUsed = s.keyUsed
  swap(ui.typed, s.typed)
  if focusedInert and ui.inertDepth == 0:
    # (0.99.40, Kaff: the focused box was in it -- a page sliding in --: its letters wait for it)
    focusedInert = false
    holdTyped()
  ui.byBackNow = s.byBackNow
  ui.dialogTopNow = s.dialogTopNow
  ui.popupRectNow = s.popupRectNow
  ui.popupRect2Now = s.popupRect2Now
  ui.overlayNow = s.overlayNow
  ui.overlayLayerNow = s.overlayLayerNow

template inert*(body: untyped) =
  ## `body` drawn without input: its controls are shown as they are but the
  ## mouse, fingers and keys do not reach them, and a dialog or menu in it
  ## does not take the window's input (a preview, a designer's form).
  block:
    var inertState = beginInert()
    try:
      body
    finally:
      endInert(inertState)



proc groupEnd*(): tuple[cell: Rect, title: string] =
  ## Ends a `beginGroup`: where the group box goes and its title (for
  ## `endGroup`, which draws it).
  let f = ui.frames.pop()
  springEnd(f)
  let x = f.widths[0]
  let w = f.widths[1]
  let natural = f.bottom - f.y + 9
  let h = max(natural, f.prevH)
  result = (rect(x, f.y, w, h), f.title)
  nodeEnd(h)
  endCell(result.cell, h, natural)

# ---- drawing helpers shared by widgets ---------------------------------------

var
  uiStrings: Table[string, string]   # (the words on screen in another language: `setUiLanguage`)
  uiLeads, uiTails: Table[int, seq[string]]   # (its texts' fixed parts glued to a value: `tr`)
  uiMids: seq[string]                         # (... and between two values: " of ")
  uiLang = ""
  uiPseudo = false                   # (every text stretched and marked: "pseudo")
  uiLanguageGen = 0                  # (0.99.20: grows with each `setUiLanguage`)

const pseudoLetters = [
  "\u00e5", "b", "\u00e7", "\u00f0", "\u00e9", "f", "\u011d", "\u0125", "\u00ee",
  "\u0135", "\u0137", "\u013c", "m", "\u00f1", "\u00f6", "\u00fe", "q", "\u0155",
  "\u0161", "\u0163", "\u00fb", "v", "\u0175", "x", "\u00fd", "\u017e"]
  ## (a..z, most with a mark on them: Latin-1's and Latin Extended-A's,
  ## which the interface's fonts have)

proc pseudoText*(s: string): string =
  ## `s` as the pseudo language shows it: its letters marked, a third
  ## longer, in brackets ("Save" -> "[Šåvé ··]"): a
  ## translation longer than English, and words left out of `tr`, found by
  ## looking. The "&" of a mnemonic stays before its letter.
  when defined(retroTiny): return s
  if s.len == 0 or (s[0] == '[' and s.endsWith("\u00b7]")): return s   # (made so already)
  result = "["
  var letters = 0
  for c in s:
    case c
    of 'a'..'z':
      result.add pseudoLetters[ord(c) - ord('a')]
      inc letters
    of 'A'..'Z':
      result.add pseudoLetters[ord(c) - ord('A')].toUpper
      inc letters
    else: result.add c
  if letters > 0:
    result.add ' '
    for _ in 0 ..< max(1, (letters + 2) div 3): result.add "\u00b7"
  result.add ']'

proc twoOf(s: string; i: int): int {.inline.} =
  ## (the two bytes of `s` from `i`, as one number: a key of `uiLeads`, `uiTails`)
  (ord(s[i]) shl 8) or ord(s[i + 1])

proc setUiLanguage*(lang: string; tables: varargs[seq[(string, string)]]) =
  ## The interface in another language: each label, button, menu, tab,
  ## title shown is looked up in `tables` (the English text, "&" taken out,
  ## and what it is in that language); right to left -- mirrored -- for
  ## Arabic, Persian, Hebrew, Urdu. "" or "en": English again. "pseudo":
  ## every text stretched and marked (`pseudoText`), to try a layout for
  ## the longer words of other languages and find the words not translated
  ## ($RETRO_LANG=pseudo does it as the app starts).
  uiStrings.clear()
  inc uiLanguageGen
  uiLeads.clear()
  uiTails.clear()
  uiMids.setLen(0)
  uiLang = lang
  uiPseudo = lang == "pseudo"
  if lang notin ["", "en", "pseudo"]:
    for t in tables:
      for (k, v) in t:
        if k.len > 0 and v.len > 0: uiStrings[k] = v
    # (the fixed parts a text is glued from -- "Could not open " & name, $n & " pages left",
    # "Page " & $i & " of " & $n -- by their first or last two letters, the longest first)
    for k in uiStrings.keys:
      if k.len < 4: continue
      if k[0] != ' ' and k[^1] in {' ', '"', '('}: uiLeads.mgetOrPut(twoOf(k, 0), @[]).add k
      elif k[0] == ' ' and k[^1] != ' ': uiTails.mgetOrPut(twoOf(k, k.len - 2), @[]).add k
      elif k[0] == ' ' and k[^1] == ' ' and k.strip.len > 0: uiMids.add k
    for l in uiLeads.mvalues: l.sort(proc (a, b: string): int = cmp(b.len, a.len))
    for l in uiTails.mvalues: l.sort(proc (a, b: string): int = cmp(b.len, a.len))
    uiMids.sort(proc (a, b: string): int = cmp(b.len, a.len))
  ui.rtl = lang in ["ar", "fa", "he", "ur"]
  setRtlInterface(ui.rtl)     # (mixed lines read right to left, as the interface)
  ui.force = true

proc uiLanguageGeneration*(): int = uiLanguageGen
  ## (0.99.20) A number that grows each time the interface's language is set (`setUiLanguage`):
  ## a text kept translated is made again when it changed -- read without copying the language.
proc uiLanguage*(): string = uiLang
  ## The interface's language ("" English): the one `setUiLanguage` was given.
proc uiLanguageCode*(): string {.deprecated: "write `uiLanguage` (gone in 1.0)".} = uiLang
  ## `uiLanguage`'s name before 0.99.55.

proc setRightToLeft*(on: bool) =
  ## The interface mirrored, right to left, as an Arabic one is -- rows and forms laid out from
  ## the right (a caption on the right of its field, buttons in a row from the right), menus,
  ## scroll bars and arrows on the other side -- and its mixed lines read right to left
  ## (`setRtlInterface`), whatever its language. `setUiLanguage("ar")` (Persian, Hebrew,
  ## Urdu) does it with the translations; `setRtlInterface` alone changes the lines' direction,
  ## not the layout.
  ui.rtl = on
  setRtlInterface(on)
  ui.force = true

proc rightToLeft*(): bool = ui.rtl
  ## The interface is mirrored, right to left (`setRightToLeft`, `setUiLanguage`).

proc glued(s: string): string =
  ## (`s` made of fixed parts the tables have and values -- "Could not open " & name, $n & "
  ## pages left", "Page " & $i & " of " & $n: those parts translated, the values kept; "" when
  ## it starts with none of them and ends with none)
  var a = 0
  var lead = ""
  for k in uiLeads.getOrDefault(twoOf(s, 0)):
    if k.len < s.len and s.startsWith(k):
      lead = uiStrings[k]
      a = k.len
      break
  var b = s.len
  var tail = ""
  for k in uiTails.getOrDefault(twoOf(s, s.len - 2)):
    if k.len < s.len - a and s.endsWith(k):
      tail = uiStrings[k]
      b = s.len - k.len
      break
  if lead.len == 0 and tail.len == 0: return ""
  var mid = s[a ..< b]
  # (between two values: " of " -- only in a text known to be glued, not in a name)
  if mid.len >= 4:
    for k in uiMids:
      if k.len <= mid.len and k in mid: mid = mid.replace(k, uiStrings[k])
  lead & mid & tail

proc translating*(): bool {.inline.} =
  ## (0.99.16) A language other than English is set (`setUiLanguage`): `tr` gives other words.
  ## Without one a text drawn as it is -- `if translating(): text(x, y, tr(s)) else: text(x, y, s)`
  ## -- is not copied each frame.
  uiPseudo or uiStrings.len > 0

proc tr*(s: sink string): string =
  ## `s` in the interface's language (as it is when it has no translation).
  ## A text glued from fixed parts and values -- `"Could not open " & name`,
  ## `$n & " pages left"`, `"Page " & $i & " of " & $n` -- has those parts
  ## translated where the tables have them as the code glues them, their
  ## spaces with them ("Could not open ", " pages left", " of "), when it
  ## starts or ends with one; the values as they are.
  if uiPseudo: return pseudoText(s)
  if uiStrings.len == 0 or s.len == 0: return s     # (moved, not copied)
  uiStrings.withValue(s, v): return v[]
  if s.len >= 5 and (uiLeads.len > 0 or uiTails.len > 0):
    let g = glued(s)
    if g.len > 0: return g
  s

proc pluralForm*(lang: string; n: int): int =
  ## Which form of a word goes with the number `n` in `lang`, as the
  ## languages count them (CLDR's order): English and most of Europe 0 for
  ## one, 1 for others; French 0 for 0 and 1; Arabic zero, one, two, few,
  ## many, other (0 to 5); Russian, Ukrainian and Polish one, few, many;
  ## Chinese, Japanese, Korean, Turkish, Persian, Indonesian one form.
  let a = abs(n)
  case lang
  of "ar":
    let h = a mod 100
    if a == 0: 0 elif a == 1: 1 elif a == 2: 2
    elif h in 3 .. 10: 3 elif h in 11 .. 99: 4 else: 5
  of "fr":
    if a <= 1: 0 else: 1
  of "ru", "uk", "be":
    let t = a mod 10
    let h = a mod 100
    if t == 1 and h != 11: 0 elif t in 2 .. 4 and h notin 12 .. 14: 1 else: 2
  of "pl":
    let t = a mod 10
    let h = a mod 100
    if a == 1: 0 elif t in 2 .. 4 and h notin 12 .. 14: 1 else: 2
  of "zh", "ja", "ko", "tr", "fa", "id", "ms", "th", "vi":
    0
  else:
    if a == 1: 0 else: 1

proc trn*(n: int; one, many: string): string =
  ## A text with a number in it, the word in the form the number takes:
  ## `trn(n, "{n} file", "{n} files")` -- "1 file", "3 files" -- `{n}`
  ## standing for the number. In another language its forms come from the
  ## strings given to `setUiLanguage` under "one|many", between "|" in
  ## the language's order (`pluralForm`).
  var t = ""
  let forms = if uiStrings.len > 0: uiStrings.getOrDefault(one & "|" & many) else: ""
  if forms.len > 0:
    let f = forms.split('|')
    t = f[clamp(pluralForm(uiLang, n), 0, f.high)]
  else:
    t = if n == 1: one else: many
  t = t.replace("{n}", $n)
  if uiPseudo: pseudoText(t) else: t

proc mirroredX(x: int): int {.inline.} =
  ## (a point across the screen, right to left when the interface is)
  if ui.rtl: ui.w - 1 - x else: x

var caretTold: Rect      # (the caret the input method was told of last)

proc noteTextCaret*(r: Rect) =
  ## The caret of the text box that has the keyboard is at `r` (logical
  ## pixels; as high as its line): the system's input method (an IME:
  ## Chinese, Japanese, Korean...) shows what it composes, and its
  ## candidates, there. A text box calls it every frame it has the keyboard;
  ## the system is told when it moved.
  if r == caretTold: return
  caretTold = r
  let w = max(1, r.w)
  let x = if mirrorW > 0: mirrorW - r.x - w else: r.x      # (the window's, in a `windowBox` too: 0.99.60)
  setTextCaret(x * zoom, r.y * zoom, w * zoom, max(1, r.h) * zoom)

proc drawComposed*(x, y, h: int; area: Rect; ink, paper: Color; style = TextStyle()) =
  ## (0.99.50) What the system's keyboard composes now (`ui.composing`: a word being typed, a
  ## Japanese one being picked), drawn at the caret `x`, `y`, its line `h` high, underlined, over what
  ## is there -- for an editor of one's own; nothing when nothing is composed. A word that reads right
  ## to left goes to the caret's left; in `area` whatever its length.
  if ui.composing.len == 0: return
  let w = textWidth(ui.composing, style)
  let rtl = typeset.textIsRtl(ui.composing)
  let at = clamp(if rtl: x - w else: x, area.x, max(area.x, area.x + area.w - w - 2))
  let before = textWidth(ui.composing[0 ..< clamp(ui.composeCaret, 0, ui.composing.len)], style)
  pushClip(area)
  fill(rect(at - 1, y, w + 3, h), paper)
  text(at, y + (h - lineHeight(style)) div 2, ui.composing, ink, style)
  hline(at, y + h - 1, max(1, w), ink)
  vline(if rtl: at + w - before else: at + before, y, h - 1, ink)
  popClip()

const macKeys = defined(macosx)
  ## (macOS and iOS: Cmd is the Ctrl of shortcuts -- the drivers report it so)

var macTextKeys* = defined(macosx)
  ## The Mac's keys in text (0.95; on by itself on a Mac and an iPad's keyboard): Option with
  ## the arrows and Backspace a word, Command with Left and Right the line's start and end, with
  ## Up and Down the text's; Control+A and Control+E the line's start and end. Elsewhere Ctrl
  ## with the arrows a word, Home and End the line's ends. The tests turn it on to press a Mac's
  ## keys on any system.

var optionLetters* = false
  ## On a Mac, Option + a letter picks the underlined letter of a menu or a
  ## control, as Alt does elsewhere (false, the default: it types, as Mac
  ## users expect -- @, braces, the bar, € on many layouts). The tests turn it on, so
  ## they press the same keys on every system.

proc modifierName*(m: Modifier): string =
  ## A modifier key's name as this system's keyboards have it: Ctrl, Alt,
  ## Shift, Win; on a Mac Cmd, Option, Shift, Control (Cmd is reported as
  ## Ctrl there, and Control as the Gui key).
  case m
  of ShiftPressed: "Shift"
  of CtrlPressed: (if macKeys: "Cmd" else: "Ctrl")
  of AltPressed: (if macKeys: "Option" else: "Alt")
  of GuiPressed: (if macKeys: "Control" else: "Win")

proc shortcutText*(s: string): string =
  ## A shortcut as written for the user ("Ctrl+S", "Ctrl+Shift+Z", "Alt+F4")
  ## in this system's words: on a Mac "Cmd+S", "Cmd+Shift+Z", "Cmd+W" (where
  ## Cmd does what Ctrl does elsewhere); elsewhere as it is. Menus show
  ## their items' shortcuts so.
  when macKeys:
    if s == "Alt+F4": return "Cmd+W"
    var i = 0
    while i < s.len:
      let start = i == 0 or s[i - 1] in {'+', ' ', '/', ',', '('}
      if start and s.continuesWith("Ctrl+", i):
        result.add "Cmd+"
        i += 5
      elif start and s.continuesWith("Alt+", i):
        result.add "Option+"
        i += 4
      else:
        result.add s[i]
        inc i
  else:
    s

proc beginKeepSides*(area: Rect) =
  ## In a right-to-left interface, what is drawn from here to
  ## `endKeepSides` keeps its left and right -- a picture and what is drawn
  ## over it, a text being edited -- only moved to where `area` is; the
  ## mouse is read the same way meanwhile. (Nothing changes left to right.)
  beginNoMirror(area)
  keepStack.add (area, ui.mx)
  if ui.rtl: ui.mx = 2 * area.x + area.w - 1 - ui.mx

proc endKeepSides*() =
  ## Ends `beginKeepSides`.
  endNoMirror()
  if keepStack.len > 0: ui.mx = keepStack.pop().mx

proc globalX*(x: int): int =
  ## A point read inside `beginKeepSides` as the rest of the frame reads it
  ## (a menu opened where it was clicked).
  result = x
  if ui.rtl:
    for k in countdown(keepStack.high, 0):
      let a = keepStack[k].area
      result = 2 * a.x + a.w - 1 - result

proc literalLabel*(s: string): string =
  ## (0.99.29) `s` given to a control as it is: each '&' doubled, none taken for the mark of a
  ## shortcut's letter -- a name from outside (an app's, a song's, a file's) on a button or a
  ## segmented choice: "Rock & Roll" shown so, not "Rock  Roll" with its space underlined. `s`
  ## itself when it has none. (A label of the app's own writes "&&" for an "&".)
  if '&' notin s: return s
  result = newStringOfCap(s.len + 4)
  for c in s:
    if c == '&': result.add '&'
    result.add c

proc splitMnemonic*(label: string): tuple[text: string, at: int] =
  ## "&File" -> ("File", 0): the text to show and where to underline
  ## (another language's: its text, nothing underlined).
  result.at = -1
  if '&' notin label:
    result.text = label           # most labels: nothing to take out
  else:
    result.text = newStringOfCap(label.len)
    var i = 0
    while i < label.len:
      if label[i] == '&' and i + 1 < label.len and label[i+1] != ' ':   # ("& " is the word: 0.99.42)
        if label[i+1] != '&' and result.at < 0: result.at = result.text.len
        inc i
      result.text.add label[i]
      inc i
  if uiPseudo:
    result.text = pseudoText(result.text)
    result.at = -1
  elif uiStrings.len > 0:
    let t = uiStrings.getOrDefault(result.text, "")
    if t.len > 0:
      result.text = t
      result.at = -1

var
  mnText, mnPart: string
    ## (a label's text without its '&', and a piece of it, made in these:
    ## a label drawn every frame takes no memory)

proc stripMnemonic(label: string): int =
  ## `label` without its '&' into `mnText` (no translation looked up); the
  ## underlined letter's place (-1: none).
  result = -1
  mnText.setLen(0)
  var i = 0
  while i < label.len:
    if label[i] == '&' and i + 1 < label.len and label[i+1] != ' ':   # ("& " is the word: 0.99.42)
      if label[i+1] != '&' and result < 0: result = mnText.len
      inc i
    mnText.add label[i]
    inc i

proc labelWidth*(label: string; bold = false): int =
  ## The width of a label as `drawLabel` draws it (without its '&').
  if uiStrings.len == 0 and not uiPseudo:
    if '&' notin label: return textWidth(label, bold)   # (as it is: no copy)
    discard stripMnemonic(label)
    return textWidth(mnText, bold)
  textWidth(splitMnemonic(label).text, bold)

proc labelWidth*(label: string; st: TextStyle): int =
  ## The width of a label drawn in style `st` (without its '&').
  withTextStyle(st): result = labelWidth(label)

proc drawLabel*(x, y: int; label: string; c: Color; bold = false)
proc drawLabel*(x, y: int; label: string; c: Color; st: TextStyle) =
  ## A label in style `st`, its mnemonic letter underlined: a control of
  ## your own with a large or a serif label.
  withTextStyle(st): drawLabel(x, y, label, c)

type AccessLetters* = enum
  ## (0.99.49) When the letter Alt presses a control or a menu by is underlined (`accessLetters`).
  alAuto      ## as the look has it: always in Classic, as 3.1 did; in the newer looks while Alt is
              ## held and while a menu opened by the keys is open, as today's systems do
  alAlways    ## always, in every look
  alNever     ## never (the letters work all the same)

var accessLetters* = alAuto
  ## (0.99.49) When the underlined letters show. On Windows a user who asks for them always
  ## ("Underline access keys") has them so.
var
  lettersHeld: bool               # (Alt is down, or was as a menu was opened by the keys)
  lettersAsked: bool              # (the system's user wants them always: Windows' setting)

proc lettersShown*(): bool =
  ## (0.99.49) The letters are underlined now (see `accessLetters`).
  case accessLetters
  of alAlways: true
  of alNever: false
  of alAuto: not glassLook() or lettersHeld or lettersAsked

proc drawLabel*(x, y: int; label: string; c: Color; bold = false) =
  ## Text with its mnemonic letter underlined, the 3.1 way -- in the newer looks while Alt is held
  ## (`accessLetters`).
  if uiStrings.len == 0 and not uiPseudo and '&' notin label:
    text(x, y, label, c, bold)           # (nothing to take out or underline: no copy)
    return
  var at: int
  if uiStrings.len == 0 and not uiPseudo:
    at = stripMnemonic(label)
  else:
    let (s, a) = splitMnemonic(label)
    mnText.setLen(0)
    mnText.add s
    at = a
  text(x, y, mnText, c, bold)
  if at >= 0 and lettersShown():
    mnPart.setLen(0)
    for k in 0 ..< at: mnPart.add mnText[k]
    let ux = x + textWidth(mnPart, bold)
    var r: Rune
    var i = at
    fastRuneAt(mnText, i, r)
    mnPart.setLen(0)
    for k in at ..< i: mnPart.add mnText[k]
    hline(ux, y + FontAscent + 1, textWidth(mnPart, bold), c)

# ---- the loop ---------------------------------------------------------------

var
  pending: Event
  hasPending: bool

var deferred: seq[Event]      # events that came while work went on (handled after it)

proc nextEvent(e: var Event; timeout: int): bool =
  if deferred.len > 0:
    e = deferred[0]
    deferred.delete(0)
    return true
  if hasPending:
    e = pending
    hasPending = false
    return true
  let flags = keyboardFlags()
  if timeout == 0:
    when androidApp: retroHangBusy(1)   # (0.99.29: events taken -- the app answers --, the time from now)
    return pollEvent(e, flags)
  when androidApp: retroHangBusy(0)     # (0.99.29: waiting, not stuck)
  result = waitEvent(e, timeout, flags)
  when androidApp: retroHangBusy(1)

var layoutFont = uiFont()       # the font the metrics were made for
var layoutLook = uiLook         # ... and the look (Gloss on a phone's or a tablet's system: finger-sized)

var touchForced = 0   # `setTouchScreen`: 1 on, -1 off; 0: as $RETRO_TOUCH says when the layout is made

proc applyLayout(l: ScreenLayout) =
  unitPx = max(1, l.scaleX)
  # whole pixels only: 150% stays 1x on a desktop, a 1.5x tablet gets 2x
  # (the text is drawn at any size between, fitted to the pixels, so the
  # font does not change this)
  layoutFont = uiFont()
  zoom = if ui.zoomWanted > 0: ui.zoomWanted
         else: max(1, (l.uiScale + (if l.touch: 50 else: 49)) div 100)
  pxScale = zoom * unitPx
  ui.devW = l.width * unitPx
  ui.devH = l.height * unitPx
  ui.w = l.width div zoom
  ui.h = l.height div zoom
  template inset(v: int): int = (max(0, v) + zoom - 1) div zoom
  if inset(l.safeBottom) > ui.layoutSafe.bottom + dp(40) and ui.prevTakesText:
    # (the on-screen keyboard came up under a text box with the focus: the
    # views that scroll bring it into sight above the keyboard, as Tab does)
    ui.focusMoved = ui.frameNo
  layoutFoot = inset(l.safeBottom)
  ui.layoutSafe = (inset(l.safeTop), inset(l.safeLeft), layoutFoot, inset(l.safeRight))
  if tvSafe:
    # (a TV: what is near its edges may be cut by the set -- Android TV's margins, 0.99.1)
    ui.layoutSafe = (max(ui.layoutSafe.top, dp(27)), max(ui.layoutSafe.left, dp(48)),
                     max(ui.layoutSafe.bottom, dp(27)), max(ui.layoutSafe.right, dp(48)))
    layoutFoot = ui.layoutSafe.bottom
  # (and the 3.1 frame's border all round, worked out again by `beginFrame`)
  let fb = ui.frameBorder
  ui.safe = (ui.layoutSafe.top + fb, ui.layoutSafe.left + fb,
             ui.layoutSafe.bottom + fb, ui.layoutSafe.right + fb)
  ui.touch = l.touch or (if touchForced != 0: touchForced > 0 else: getEnv("RETRO_TOUCH") == "1")
  # (a tablet: its shorter side is 600 dp or more -- the size Android calls
  # sw600dp)
  ui.roomy = min(l.width, l.height) * 100 >= 600 * max(100, l.uiScale)
  # whole pixels keep lines sharp; what the rounding left out of the
  # screen's scale is made up by the sizes of text and controls
  ui.density = if ui.zoomWanted > 0: 1.0
               else: clamp(float(max(100, l.uiScale)) / float(zoom * 100), 0.75, 1.5)
  ui.k = ui.density * float(ui.uiScale) / 100
  fitMetrics()
  ui.force = true

proc setTouchScreen*(on = true) =
  ## (0.99.4) As on a touch screen -- finger-sized controls, no hover --, whatever the screen is:
  ## the code's way to $RETRO_TOUCH=1 (a test, a screenshot of the phone's layout).
  touchForced = if on: 1 else: -1
  if ui.running: applyLayout(getWindowLayout())

proc sizesFromEnv*(): string =
  ## The control sizes asked for in the environment: "touch", "desktop" or
  ## "auto" from $RETRO_CONTROLS, "touch" for $RETRO_TOUCH=1, else "" (they
  ## win over the sizes the user kept, as $RETRO_SCALE does).
  case getEnv("RETRO_CONTROLS").toLowerAscii
  of "touch", "finger", "fingers": "Touch"
  of "desktop", "mouse": "Desktop"
  of "auto", "automatic": "Automatic"
  else: (if getEnv("RETRO_TOUCH") == "1": "Touch" else: "")

proc setControlSizes*(c: ControlSizes) =
  ## How big controls are: `csAuto` (finger-sized on phones, desktop-sized
  ## on tablets and desktops), `csDesktop` or `csTouch`. `appearanceSettings`
  ## lets the user choose; `storeAppearance` keeps it.
  if ui.sizes == c: return
  ui.sizes = c
  fitMetrics()
  ui.force = true

proc controlSizes*(): ControlSizes = ui.sizes
  ## How big controls are (see `setControlSizes`).

proc setZoom*(n: int) =
  ## Magnify the whole UI by `n` whole pixels (1..4); 0 follows the screen.
  ui.zoomWanted = clamp(n, 0, 4)
  applyLayout(getWindowLayout())

proc zoomLevel*(): int = zoom
  ## The current magnification.

var lookDirty = false

proc noteLookChanged*() =
  ## The look was changed by the user's hand (`appearanceSettings`, the
  ## sizes): `app`'s `look` keeps it (see `lookChanged`).
  lookDirty = true

proc lookChanged*(): bool =
  ## The look changed since the last call (`noteLookChanged`).
  result = lookDirty
  lookDirty = false

proc setUiScale*(percent: int) =
  ## The size of everything (text, controls, spacing), 50..300 percent of
  ## the normal size for the screen. Ctrl and +, - or 0 change it too.
  ## Cheap to call every frame: only a change lays out and draws again.
  let p = clamp(percent, 50, 300)
  if p == ui.uiScale and ui.k == ui.density * float(p) / 100: return
  if p != ui.uiScale: lookDirty = true
  ui.uiScale = p
  ui.k = ui.density * float(ui.uiScale) / 100
  fitMetrics()
  ui.force = true

proc uiScale*(): int = ui.uiScale
  ## The user's UI size in percent (see `setUiScale`).

proc scaleStep*(dir: int): int =
  ## The next UI size up (`dir` > 0) or down from the current one.
  const steps = [50, 67, 75, 80, 90, 100, 110, 125, 150, 175, 200, 250, 300]
  if dir > 0:
    for v in steps:
      if v > ui.uiScale: return v
    steps[^1]
  else:
    for i in countdown(steps.high, 0):
      if steps[i] < ui.uiScale: return steps[i]
    steps[0]

proc setTextScale*(percent: int) =
  ## The size of the text alone (controls grow with it), 50..300 percent.
  if clamp(percent, 50, 300) == ui.textScale: return
  lookDirty = true
  ui.textScale = clamp(percent, 50, 300)
  fitMetrics()
  ui.force = true

proc textScale*(): int = ui.textScale
  ## The user's text size in percent (see `setTextScale`).

proc setBaseTextSize*(em: float) =
  ## The text size at 100%, logical pixels per em (default `DesktopTextEm`,
  ## 12, on desktops and tablets; `TouchTextEm`, 15, on phones; since 0.99.46 `GlassTextEm`, 17,
  ## with a finger in the Glass look and `LumenTextEm`, 14, in Lumen).
  if em == ui.baseEm: return
  ui.baseEm = em
  fitMetrics()
  ui.force = true

proc letterOf(k: KeyCode): char =
  if k in KeyA..KeyZ: char(ord('a') + ord(k) - ord(KeyA))
  elif k in Key0..Key9: char(ord('0') + ord(k) - ord(Key0))
  else: '\0'

type PointerPlace* = object
  ## A place of `pointerPath`: where, and how a pen was held there (a mouse, a finger: pressed all the way, upright).
  x*, y*: float
  pressure*, tilt*, azimuth*: float32
  us*: int64                     ## when, in microseconds of the system's clock (0: not told)

var pathNow: seq[PointerPlace]      # (this frame's: a stroke with every place the system told)

proc pathAdd(e: Event) =
  ## (after `penFrom`, the pointer pressed)
  if pathNow.len >= 4096: return
  pathNow.add PointerPlace(x: (if ui.rtl: ui.mx.float else: e.x.float / zoom.float), y: e.y.float / zoom.float, pressure: ui.pressure.float32, tilt: ui.tilt.float32,
                        azimuth: ui.azimuth.float32, us: e.moveUs)

proc pointerPath*(): lent seq[PointerPlace] =
  ## (0.99.54) Every place the pressed pointer was at since the last frame, the oldest first, where it is now the last:
  ## a pen says where it is two to four times a frame, a mouse up to eight, and a stroke drawn with `ui.mx` alone has
  ## corners in a quick curve. `for p in pointerPath(): stroke.add (p.x, p.y, p.pressure)`; never empty.
  if pathNow.len == 0:
    pathNow.add PointerPlace(x: ui.mx.float, y: ui.my.float, pressure: ui.pressure.float32, tilt: ui.tilt.float32,
                          azimuth: ui.azimuth.float32)
  pathNow

proc partsFrom(e: Event) {.inline.} =
  ## (how far into its unit the pointer is, as the units are drawn: right to left, from the other side)
  let x = float(e.x - (e.x div zoom) * zoom) / float(zoom)
  ui.partX = if ui.rtl: 1 - x else: x
  ui.partY = float(e.y - (e.y div zoom) * zoom) / float(zoom)

proc penFrom(e: Event) {.inline.} =
  ## (how a pen is held, from a pointer event; a mouse or a finger: pressed
  ## all the way, upright)
  if e.pen:
    ui.pen = true
    ui.pressure = clamp(e.pressure.float, 0.0, 1.0)
    ui.tilt = clamp(e.tilt.float / (PI / 2), 0.0, 1.0)
    ui.azimuth = e.azimuth.float
    ui.eraser = e.twist < 0
    ui.twist = if e.twist < 0: 0.0 else: e.twist.float
    ui.penButton = int(e.penButton)
  else:
    ui.pen = false
    ui.pressure = 1
    ui.tilt = 0
    ui.eraser = false
    ui.penButton = 0

var wheelShift = false
  ## (Shift is held for this frame's sideways wheel only: `beginFrame`)
var dropKeyText* = false
  ## The text of this frame's key is not typed when it comes (a menu took
  ## the letter): set by the menus.

var
  inputAt: MonoTime              # (when this frame's first input came in: 0 none)
  inputLatency = 0.0             # (input to the screen, lately: ms)
  inputLatencyLast = 0.0
  inputLags: array[128, float32] # (0.99.25: the last inputs' times to the screen, ms)
  inputLagN = 0
  inputLagSystem = 0             # (0.99.25: ... of them, those timed from the system's own time)

proc inputToScreenMs*(): tuple[last, lately: float] = (inputLatencyLast, inputLatency)
  ## How long the last input took from coming in to its frame on the screen, and lately (an
  ## average), in milliseconds -- the kit's part of what a person feels as lag; the system's
  ## part (the touch screen, the compositor, the display) comes on top (0.97). (0.99.25) From when
  ## the system says it happened, where it says (X11, Wayland, Android: `Event.time`) -- its wait
  ## in the system's queue and the kit's too --, else from when the kit took it.

var newestInputAt: MonoTime   # (0.99.28: when the frame's newest input came)
var newestLags: array[128, float32]   # (0.99.28: the newest input of each frame, to the screen: ms)
var newestLagN = 0

proc lagStats(ring: array[128, float32]; count: int): tuple[median, p95, most: float] =
  ## (the median, 95th percentile and longest of a ring's last 128: sorted in a copy, nothing allocated)
  let n = min(count, ring.len)
  if n == 0: return
  var a = ring
  for i in 1 ..< n:                      # (insertion: 128 at most)
    let v = a[i]
    var j = i - 1
    while j >= 0 and a[j] > v:
      a[j + 1] = a[j]
      dec j
    a[j + 1] = v
  (float(a[n div 2]), float(a[min(n - 1, n * 95 div 100)]), float(a[n - 1]))

proc inputToScreenStats*(): tuple[n, fromSystem: int; median, p95, most: float] =
  ## (0.99.25) The last 128 inputs' times to the screen (`inputToScreenMs`): how many, how many of
  ## them timed from the system's own time, their median, 95th percentile and longest, in ms.
  let st = lagStats(inputLags, inputLagN)
  (inputLagN, inputLagSystem, st.median, st.p95, st.most)

var
  glassLags: array[128, float32]   # (0.99.26: the last inputs' times to the glass, ms)
  glassLagN = 0
  glassInLags, glassOutLags: array[128, float32]   # (0.99.36: ... each split where its frame was
                                   # given to the system: before, after -- the same inputs)
  queueLags: array[128, float32]   # (0.99.26: the last frames' times from being given to the
  queueLagN = 0                    # system to the glass -- its queue, the compositor --, ms)
  glassWait: array[32, tuple[id: int64; input, given: MonoTime; driver, late, finger: bool; vsync: int64]]   # (frames shown, their
                                   # light not seen yet; the driver's numbers or the GPU backend's)
  glassWaitN = 0
  glassLastId: array[bool, int64]  # (0.99.29: the last frame noted, of each: the driver's, the GPU's)

proc inputToGlassStats*(): tuple[n: int; median, p95, most: float] =
  ## (0.99.26) The last 128 inputs' times to the glass -- when the frame that showed each was on the
  ## screen, as the system says (Vulkan's VK_GOOGLE_display_timing, Android's EGL frame timestamps,
  ## 0.99.29: Wayland's wp_presentation, 0.99.30: DXGI's frame statistics, Metal's presentedTime):
  ## the screen's queue, the compositor and the display included, where `inputToScreenStats` ends
  ## as the frame is given to the system --: how many, their median, 95th percentile and longest,
  ## in ms. n 0 where the system does not tell.
  let st = lagStats(glassLags, glassLagN)
  (glassLagN, st.median, st.p95, st.most)

proc toGlassStats*(): tuple[n: int; median, p95, most: float] =
  ## (0.99.26) The last 128 frames' times from being given to the system to the glass, ms: how long
  ## a frame waits at the screen. Where it is more than a refresh and a half, frames queue there.
  let st = lagStats(queueLags, queueLagN)
  (queueLagN, st.median, st.p95, st.most)

proc newestInputStats*(): tuple[n: int; median, p95, most: float] =
  ## (0.99.28) The last 128 frames' newest input, to the screen -- `inputToScreenStats` counts each
  ## frame's first --: how many, their median, 95th percentile and longest, ms. A frame begun just
  ## before the refresh (`setLateStart`) takes in newer input: this falls where the first's may rise.
  let st = lagStats(newestLags, newestLagN)
  (newestLagN, st.median, st.p95, st.most)

proc lagStatsReset*() =
  ## (0.99.27) The inputs' times to the screen and to the glass, and the frames' waits at the screen,
  ## counted again from now: a setting tried one way, then the other (the device check's A/B).
  inputLagN = 0
  inputLagSystem = 0
  newestLagN = 0
  glassLagN = 0
  queueLagN = 0

proc ms1(x: float): string = formatFloat(x, ffDecimal, 1)

var
  glassPaceOn* = false
    ## (0.99.45) The window's queue kept to one frame by the glass's times (`setGlassPace`, on with
    ## `setLowLatency`): where the system says when each frame was on the glass.
  glassPace* = GlassPace()
    ## (0.99.45) What it saw: `least`, `holds`; (0.99.47) `before`, `after`, `verdict`.
  lateStartOn* = false
    ## (0.99.28, Android) A finger's frames begun just before the next refresh (`setLateStart`).
  lateStart* = LateStart()
    ## (0.99.47) A finger's frames begun late (`lateStartOn`): how many, how many too late, `times`
    ## to the glass both ways, `verdict`.
  rateLags: array[4, tuple[hz, n: int; a: array[64, float32]]]   # (0.99.51: inputs' times to the glass, each of
                                  # the screen's rates apart: a median of 60 Hz and 120 mixed says nothing of either)
  frameLate = false               # (this frame was begun late)
  frameVsyncNs = 0'i64            # (the refresh before it began, 0 not known)

proc glassPaceFact() =
  # (0.99.47: what holding brought, by the glass)
  when defined(retroTiny): return
  template p: untyped = glassPace
  setReportFact("frames paced by the glass",
    (case p.verdict
     of pvTrying: (if p.holds == 0: "no frame waited at the window yet, none held: " else: "being tried: ")
     of pvKept: "on, sooner here: "
     of pvGivenUp: "off, no sooner here: ") & $p.holds & " held" &
    (if p.after >= 0: "; a frame to the glass " & ms1(p.before) & " ms before the last, " & ms1(p.after) &
                      " after (medians)" else: "") &
    (if p.least >= 0: "; none waiting takes " & ms1(p.least) & " ms" else: ""))

var lateWhyTold = lwNoGlass
proc paceHz(): int

# (0.99.51, Ramsa TV's 1: what a screen said of both ways was asked anew at every start, a dozen fingers of it a
# refresh late. Its verdicts are kept with the GPU's pipelines, for this GPU and this version of the kit, and
# asked again after two weeks: a system's update may have changed it)
const PacesDays = 14
var
  pacesDue = false                # (a verdict reached and not written down yet)
  pacesRead = false

proc pacesFile(): string = (if gpuCacheFolder.len > 0: gpuCacheFolder / "paces.txt" else: "")

proc pacesKeep() =
  if not pacesDue: return
  pacesDue = false
  let file = pacesFile()
  let text = verdictsText(lateStart, glassPace)
  if file.len == 0 or text.len == 0: return
  try:
    createDir(file.parentDir)
    writeFile(file, "paces " & $(getTime().toUnix div 86400) & " " & gpuKitVersion & " " & gpuDescription() & "\n" & text)
  except CatchableError: discard

proc pacesFromBefore() =
  ## (as the first finger comes down: the GPU is known by then)
  if pacesRead: return
  pacesRead = true
  let file = pacesFile()
  if file.len == 0 or not fileExists(file): return
  let text = try: readFile(file) except CatchableError: ""
  let head = text.split('\n', 1)
  let p = head[0].split(' ', 3)
  if head.len < 2 or p.len < 4 or p[0] != "paces" or p[2] != gpuKitVersion or p[3] != gpuDescription(): return
  let day = try: parseInt(p[1]) except ValueError: 0
  let today = int(getTime().toUnix div 86400)
  if today - day notin 0 .. PacesDays: return
  discard verdictsFrom(lateStart, glassPace, head[1])

proc lateStartFact() =
  # (0.99.47: what it brought, by the glass. 0.99.49: and why it is as it is -- "none yet" said nothing)
  when defined(retroTiny): return
  let (w, o) = lateStart.times
  let measured = if w >= 0 and o >= 0: "; an input " & ms1(w) & " ms to the glass with it, " & ms1(o) &
                                       " without (medians)" else: ""
  let lead = ms1(float(lateStart.leadUs) / 1000)
  lateWhyTold = lateStart.lateWhy
  setReportFact("frames begun late",
    (case lateWhyTold
     of lwNoGlass: (if lateStart.asked: "on, not measured" else: "off") &
                   ": the system does not say when a frame is on the glass, so nothing can prove it"
     of lwNoRoom: "off: no room: a finger's frame needs " & lead & " ms (its work and a margin), and " &
                  ms1(float(lateStart.roomUs) / 1000) & " of a refresh can be had"
     of lwMeasuring: "off: a finger measured without it first"
     of lwTrying: "being tried, on this finger's frames"
     of lwSooner: "on, sooner here"
     of lwNoSooner: "off, no sooner here") &
    (if lateStart.held > 0: "; " & $lateStart.held & " begun just before the refresh, " & $lateStart.missed &
                            " a refresh late, the lead " & lead & " ms" else: "") & measured &
    # (0.99.51: what was found at the screen's other rates)
    (block:
      var more = ""
      for r in lateStart.rates:
        if r.verdict != pvTrying and abs(1000 / r.hz * 1000 - 1000 * 1000 / max(1.0, float(paceHz()))) > 500:
          more.add "; at " & $int(r.hz + 0.5) & " Hz " & (if r.verdict == pvKept: "sooner" else: "no sooner") &
                   " (" & ms1(r.withIt) & " with it, " & ms1(r.without) & " without)"
      more))

proc rateLag(hz: int; ms: float) =
  if hz <= 0: return
  var at = -1
  for i in 0 ..< rateLags.len:
    if rateLags[i].hz == hz: at = i
  if at < 0:
    at = 0
    for i in 0 ..< rateLags.len:
      if rateLags[i].hz == 0 or (rateLags[at].hz != 0 and rateLags[i].n < rateLags[at].n): at = i
    rateLags[at].hz = hz
    rateLags[at].n = 0
  rateLags[at].a[rateLags[at].n mod rateLags[at].a.len] = float32(ms)
  inc rateLags[at].n

proc glassByRate*(): seq[tuple[hz, n: int; median: float]] =
  ## (0.99.51) A finger's inputs to the glass at each of the screen's rates: how many, their median (of the last
  ## 64), ms. A tablet at 60 Hz at rest and 120 under a finger has two answers.
  for r in rateLags:
    if r.hz > 0 and r.n >= 4:
      var b = r.a[0 ..< min(r.n, r.a.len)]
      b.sort(proc (x, y: float32): int = cmp(x, y))
      result.add (r.hz, r.n, float(b[b.len div 2]))

proc screenRefreshHz*(): int
proc paceHz(): int =
  ## (the screen's rate as the frames are paced by it: Android's own word, else the frames')
  when androidApp: result = int(uirelaysVsyncHz())
  if result <= 0: result = screenRefreshHz()

proc glassNoted(id: int64; input, given: MonoTime; driver: bool) =
  ## (0.99.26: a frame given to the system: its light asked after at the next frames)
  if id <= 0 or id == glassLastId[driver]: return    # (0.99.29: the same frame -- nothing new shown)
  glassLastId[driver] = id
  if glassWaitN == glassWait.len:
    for i in 1 ..< glassWait.len: glassWait[i - 1] = glassWait[i]
    dec glassWaitN
  glassWait[glassWaitN] = (id, input, given, driver, frameLate, ui.fingerDown and ui.mouseDown, frameVsyncNs)
  inc glassWaitN

proc glassPoll() =
  ## (0.99.26: the frames whose light the system now tells: their inputs' times to the glass, and
  ## how long each waited at the screen)
  when defined(retroTiny): return
  if glassWaitN == 0: return
  var keep = 0
  for i in 0 ..< glassWaitN:
    let w = glassWait[i]
    let ns = if w.driver: (if windowRelays.glassNs != nil: windowRelays.glassNs(w.id) else: -1'i64)
             else: (if gpuGlassNs != nil: gpuGlassNs(w.id) else: -1'i64)
    if ns == -2:
      glassWait[keep] = w
      inc keep
      continue
    if ns <= 0: continue
    let q = float(ns - w.given.ticks) / 1e6
    if q >= 0 and q < 2000:
      if glassPaceOn: glassPace.note(q, w.given)
      queueLags[queueLagN mod queueLags.len] = float32(q)
      inc queueLagN
      if queueLagN mod 16 == 0:
        let st = toGlassStats()
        setReportFact("a frame given to the system, to the glass", ms1(st.median) & " ms the median, " &
                      ms1(st.p95) & " for 95 in 100, " & ms1(st.most) & " the most (the last " &
                      $min(st.n, 128) & " frames)")
    if w.input != MonoTime():
      let g = float(ns - w.input.ticks) / 1e6
      if g >= 0 and g < 2000:
        glassLags[glassLagN mod glassLags.len] = float32(g)
        glassInLags[glassLagN mod glassLags.len] = float32(float((w.given - w.input).inMicroseconds) / 1000)
        glassOutLags[glassLagN mod glassLags.len] = float32(q)
        if lateStartOn and w.finger and w.vsync > 0:
          when androidApp:             # (the only one that begins a frame late)
            let hz = int(uirelaysVsyncHz())
            if hz > 0:
              let was = lateStart.verdict
              lateStart.onGlass(g, float(ns - w.vsync) / 1e6, 1000 / hz, w.late)
              if lateStart.verdict != was:
                lateStartFact()
                pacesDue = true
        inc glassLagN
        rateLag(paceHz(), g)
        if profOn: profCount("input to the glass (ms)", g)
        if glassLagN mod 16 == 0:
          let st = inputToGlassStats()
          # (0.99.36: split for the same inputs -- "input to the screen" counts every input, a frame
          # changed or not, and the frames' wait every frame: their medians do not add up to this)
          let a = lagStats(glassInLags, glassLagN)
          let b = lagStats(glassOutLags, glassLagN)
          var each = ""
          for r in glassByRate():
            each.add (if each.len > 0: ", " else: "; at each of the screen's rates: ") & ms1(r.median) & " at " & $r.hz & " Hz"
          setReportFact("input to the glass", ms1(st.median) & " ms the median, " & ms1(st.p95) &
                        " for 95 in 100, " & ms1(st.most) & " the most (the last " & $min(st.n, 128) &
                        " inputs, as the system says when each frame was on the screen; the same inputs " &
                        "to their frame given to the system " & ms1(a.median) & ", from there to the glass " &
                        ms1(b.median) & ", the medians" & each & ")")
  glassWaitN = keep

# ---- system views under the app's drawing (0.99) ---------------------------------------------------

type UnderSpot = tuple[key: string; r: Rect; after: int; dialog: Id; keys: bool]
const MostHoles = 64
var
  underNow, underLast: seq[UnderSpot]    # (this frame's, the last frame's: where, and the
                                         # targets placed before each -- those after are over it)
  underHeld = ""                         # (the view a press went to: its moves and its end too)
  underPinch = false                     # (... and a second finger came: the gesture is its too)
  # (0.99.52, Qaws': the places whose touches the system's side hands straight to the view, as last told: a page
  # scrolled a frame of the app's behind the finger, and the app drew every one of them for nothing)
  passKeys: seq[tuple[key: string; keys: bool]]
  passRects, passHoles, passRectsNow, passHolesNow: seq[Rect]
  passOn = false
  underForward*: proc (key: string; action, x, y: int) {.nimcall.}
    ## (the platform's: a pointer handed to the system view `key` under the app's drawing --
    ## action 0 down, 1 up, 2 move, 3 cancel; `x`, `y` the screen's device pixels. Android's.)
  underForward2*: proc (key: string; action: int; xy: array[4, int]) {.nimcall.}
    ## (0.99.1, the platform's: two fingers handed to the view -- action 5 the second came
    ## down, 2 they moved, 6 one was lifted; `xy` both fingers' x and y. Android's.)

var overNow: seq[tuple[layer: int; r: Rect]]
  ## (this frame's system views over the app's drawing: their places, cut clear as it ends)

proc viewsLaid*(): int = overNow.len + underNow.len
  ## (0.99.47) How many of the system's views -- web pages, videos, maps -- this frame has laid so far.

proc viewsInPicture*(): bool =
  ## (0.99.3) The system's views -- a video, a web page, a package's view -- are laid under the
  ## app's picture, over it or under it alike (Android): one place for each for its whole life.
  ## Over: the app leaves its place clear (`overView`) -- a menu, a dialog drawn over it still
  ## covers it. (0.99.31: always on Android -- RETRO_WINDOW_SURFACE=1, the window's own surface
  ## and the old ways of laying a view over the drawing, deprecated since 0.99.4, is gone.)
  androidApp

const droid = androidApp or defined(retroAndroidMock)     # (the mock: tests/android_mock)

# (0.99.51, Ramsa TV's 3: the first web page of a run made the window's images again -- 90 ms with nothing drawn.
# An app that laid a view under its picture in one of its last five runs has a window for it from the first image:
# RetroActivity.java looks for the same file as it makes the surface)
const ViewsRuns = 5
var
  viewsNoted = false              # (this run laid one: written down)
  viewsDue = false

  ownCache = ""                   # (the app's folder for caches, once it has started)

proc viewsFile(): string = (if ownCache.len > 0: ownCache / "views-under" else: "")

proc noteViews() =
  ## (written while nothing moves, or as the app goes to the background)
  if not viewsDue: return
  viewsDue = false
  let file = viewsFile()
  if file.len == 0: return
  try:
    createDir(file.parentDir)
    writeFile(file, $ViewsRuns)
  except CatchableError: discard

proc viewsBefore(): bool =
  ## (as the app starts, before its window: one of the last runs laid a view; one run fewer to go)
  viewsNoted = false                # (a program may start twice in one process)
  let file = viewsFile()
  if file.len == 0 or not fileExists(file): return false
  let left = try: parseInt(readFile(file).strip) except CatchableError: 0
  try:
    if left <= 1: removeFile(file) else: writeFile(file, $(left - 1))
  except CatchableError: discard
  left > 0

proc madeSeeThrough() =
  when droid:
    if transparentFrame or windowRelays.setTransparent == nil: return
    profiled("system: the window made see-through for a view under the picture"):
      if windowRelays.setTransparent(true):
        transparentFrame = true
        ui.force = true                  # (every pixel drawn again, with its alpha)
        ui.redraw = true

proc viewsSoon*() =
  ## (0.99.51, Android) A web page or a video will be shown soon: the window made ready for it now -- its images are
  ## made again for a view under the app's picture, a tenth of a second with nothing new on the screen --, as
  ## a page opens, say, not as its video starts. By itself from an app's second run on: it is remembered for five
  ## runs that an app shows them. Elsewhere nothing.
  madeSeeThrough()

proc seeThrough() =
  if not viewsNoted:
    viewsNoted = true
    viewsDue = droid
  if not underOn:
    # (the first: the app's picture see-through from now on, its alpha kept -- the system's
    # side puts the picture in front of its views as it lays the first one under it)
    underOn = true
    madeSeeThrough()

proc viewNode*(key: string; r: Rect) =
  ## (0.99.3) A system view -- a video, a web page, a package's view -- drawn at `r` this frame:
  ## its node in the frame tree. `underView`, `overView` and the kit's views give theirs; a part
  ## kept by `memo` with one in it is not kept (its view is shown by its code, run each frame).
  discard nodeAdd(nkView, Id(fnv(key) or 1), intersect(r, clipRect()))   # (never another's id)

proc underView*(key: string; r: Rect; keys = false) =
  ## A system view -- a video, a web page, a view of a package's own -- under the app's drawing at
  ## `r` (on Android: `videoView`, `glueView`, `webView(under = true)` call it): `r` made see-through (`hole`), and a press there that no control drawn after
  ## it this frame takes goes to the view, its moves and its end with it. What is drawn after it
  ## -- a play button, a caption, a card -- is drawn on it.
  ##
  ## (0.99.52) A touch, the wheel, a hover there go straight to the view, the app's frames not waited
  ## for. `keys`: a press in it gives it the keyboard (`underFocus`), as a web page's does.
  seeThrough()
  hole(r)
  viewNode(key, r)
  if ui.inertDepth == 0: underNow.add (key, r, ui.targetsNow.len, ui.curDialog, keys)

proc overView*(key: string; r: Rect; keys = false) =
  ## (0.99.3) A system view over the app's drawing at `r`, laid under the app's picture as
  ## `underView`'s is (`viewsInPicture`: Android): its place left clear over all the app draws
  ## in this layer -- a menu, a dialog, a bar of a layer above still drawn over it --, a press
  ## there that none of those takes going to the view. `webView` calls it when it is not `under`.
  seeThrough()
  let cl = intersect(r, clipRect())
  if cl.w > 0 and cl.h > 0: overNow.add (layer(), cl)
  viewNode(key, r)
  if ui.inertDepth == 0: underNow.add (key, r, high(int), ui.curDialog, keys)

when androidApp:
  underForward = proc (key: string; action, x, y: int) {.nimcall.} =
    discard systemCall("under.touch", key & "\t" & $action & "\t" & $x & "\t" & $y)
  underForward2 = proc (key: string; action: int; xy: array[4, int]) {.nimcall.} =
    discard systemCall("under.touch", key & "\t" & $action & "\t" & $xy[0] & "\t" & $xy[1] &
                                      "\t" & $xy[2] & "\t" & $xy[3])

proc underFocus*(key: string) =
  ## The keyboard to the system view `key` under the app's drawing (0.99.1) -- a web page's box
  ## takes the typing, a TV remote's arrows move in the page -- or back to the app (""). A press
  ## in a web page laid under (`webView(under = true)`) gives it the keyboard by itself; a press
  ## on the app's own controls, or Back (Esc), takes it back. Android's; elsewhere the system's
  ## views are windows of their own, which a press gives the keyboard (`webFocus`).
  if key == underFocused: return
  underFocused = key
  if key.len > 0: ui.focus = 0
  if windowRelays.keysAway != nil: windowRelays.keysAway(key.len > 0)
  when androidApp: discard systemCall("under.focus", key)

proc underHasKeys*(): string = underFocused
  ## The view under the app's drawing that has the keyboard ("": the app has it).

proc underTake(e: Event): bool =
  ## (a pointer event for a view under the app's drawing: handed to it, not the app's)
  let x = mirroredX(e.x div zoom)
  let y = e.y div zoom
  let s = max(1, pxScale)
  template send(key: string; action: int) =
    underForward(key, action, (e.x div zoom) * s, (e.y div zoom) * s)   # (the screen's, unmirrored)
  if underHeld.len > 0:
    case e.kind
    of MouseMoveEvent:
      if e.x <= -50000:
        underPinch = true                # (a second finger: the first one's press let go far away)
        return true
      if not underPinch: send(underHeld, 2)
      return true
    of MouseUpEvent:
      if e.button == LeftButton:
        if e.x <= -50000 or underPinch:
          underPinch = true
          return true
        send(underHeld, 1)
        underHeld = ""
        return true
    of GestureEvent:
      # (0.99.1: both fingers to the view, as they are -- its own pinch and pan)
      var f: array[4, float32]
      if underForward2 != nil and windowRelays.fingers != nil and windowRelays.fingers(f) == 2:
        let xy = [int(f[0]), int(f[1]), int(f[2]), int(f[3])]
        case e.phase
        of gsBegin: underForward2(underHeld, 5, xy)
        of gsChange: underForward2(underHeld, 2, xy)
        of gsEnd:
          underForward2(underHeld, 6, xy)
          # (the finger left is not a press of the app's: the view's gesture ends with it)
          underForward(underHeld, 1, xy[0], xy[1])
      if e.phase == gsEnd:
        underHeld = ""
        underPinch = false
      return true
    else: discard
    return false
  if e.kind != MouseDownEvent or e.button != LeftButton: return false
  # (0.99.52: the system's side gives the view its touches itself: this one is another's -- a control's)
  if passOn: return false
  for i in countdown(underLast.high, 0):
    let u = underLast[i]
    if not contains(u.r, point(x, y)): continue
    for t in u.after ..< ui.targets.len:
      if contains(ui.targets[t].r, point(x, y)): return false   # (a control drawn on it takes it)
    if ui.popup != 0 or (ui.dialogTop != 0 and u.dialog != ui.dialogTop): return false
    underHeld = u.key
    underPinch = false
    send(u.key, 0)
    pressedUnder = true
    if u.keys or u.key.startsWith("web:"): underFocus(u.key)   # (a page's box takes the typing)
    return true
  false

proc keepFirstText() =
  ## (0.99.63, from Ramsa TV: `focusFirstText`'s box, its first two seconds. An app's first frames come and go -- its
  ## dialog left out of one while a page loads, drawn by another branch once the window's size is known --, and the
  ## focus went with the frame that had no box. Asked for again then, until somebody presses or types something)
  if getTicks() - ui.textFocusAt > 2000 or ui.pressed or ui.key != KeyNone or ui.typed.len > 0:
    ui.textFocusId = 0
    if ui.textFocusAgain: ui.textFocusWanted = false
    return
  if ui.focus != 0 or ui.textFocusWanted: return
  # (a dialog over the box's: it has the focus again when that one closes)
  for b in ui.focusBefore:
    if b.focus == ui.textFocusId: return
  ui.textFocusWanted = true
  ui.textFocusAgain = true
  ui.redraw = true

proc passViews(dialogsMoved: bool) =
  ## (0.99.52, as a frame ends: the places of the system's views under the picture, less the app's controls on
  ## them, told to the system's side when they changed -- none while a menu or a dialog is over them. The same
  ## places `underTake` finds for itself where the system's side does not take them)
  if windowRelays.passZones == nil or (underNow.len == 0 and passRects.len == 0): return
  passRectsNow.setLen(0)
  passHolesNow.setLen(0)
  let s = max(1, pxScale)
  template shown(r: Rect): Rect =
    let o = onScreenRect(r)
    rect(o.x * s, o.y * s, o.w * s, o.h * s)
  var same = passKeys.len == underNow.len
  # (a frame a menu or a dialog closed in: what is under it takes presses from the next on)
  if ui.popup == 0 and ui.popupBefore == 0 and not dialogsMoved and underForward != nil:
    for i, u in underNow:
      if ui.dialogTop != 0 and u.dialog != ui.dialogTop: continue
      passRectsNow.add shown(u.r)
      let at = passRectsNow.high
      let takes = u.keys or u.key.startsWith("web:")
      if at < passKeys.len and passKeys[at].key == u.key: passKeys[at].keys = takes
      else:
        passKeys.setLen(at)
        passKeys.add (u.key, takes)
        same = false
      for t in u.after ..< ui.targetsNow.len:
        let hole = intersect(ui.targetsNow[t].r, u.r)
        if hole.w > 0 and hole.h > 0 and passHolesNow.len <= MostHoles:
          let h = shown(hole)
          if h notin passHolesNow: passHolesNow.add h
  if same and passRectsNow == passRects and passHolesNow == passHoles: return
  swap(passRects, passRectsNow)
  swap(passHoles, passHolesNow)
  passOn = windowRelays.passZones(passRects, passHoles) and passRects.len > 0

proc passedPress(): bool =
  ## (0.99.52: a press the system's side gave a view itself: the keyboard with it, the app told)
  if not passOn or windowRelays.passPressed == nil: return false
  let i = windowRelays.passPressed()
  if i notin 0 ..< passKeys.len: return
  if passKeys[i].keys: underFocus(passKeys[i].key)
  elif underFocused.len > 0: underFocus("")
  pressedUnder = true
  result = true

# (0.99.53, Qaws') After the window's size changed while it is open the app draws again a few times, at rest too.
# Android's compositor throws a frame away whose size is not its surface's at that moment ("rejecting buffer"),
# and as the user drags a window's edge the last one is as likely to go as any: an app at rest drew no other, and its
# window stayed as it had been, in a corner of the new one. And a letter no font was found for meanwhile is
# looked for once more.
const sizedAgain = [120, 450, 1300]              # (ms after the last change)
var sizedAt, sizedMisses: int
var sizedStep = sizedAgain.len

proc sizedLately() =
  if sizedStep >= sizedAgain.len: return
  let gone = getTicks() - sizedAt
  if gone < sizedAgain[sizedStep]:
    wakeIn(sizedAgain[sizedStep] - gone)
    return
  inc sizedStep
  when androidApp: ui.force = true
  if sizedStep < sizedAgain.len: wakeIn(max(1, sizedAgain[sizedStep] - gone))
  elif typeset.systemLetterMisses() != sizedMisses and typeset.askSystemAgain(): ui.force = true

var frameTookOther = false   # (0.99.28: this frame's input had something but moves -- a press, a key)

proc applyEvent(e: Event): bool =
  ## An event into `ui` (the window's whose frame runs); true when the frame
  ## starts with it -- a press, a key, a close -- and the events after it
  ## wait for the next.
  inc frameEvents
  if e.kind notin {MouseMoveEvent, MouseWheelEvent}: frameTookOther = true   # (0.99.28: the late start's)
  if underForward != nil and (underHeld.len > 0 or underLast.len > 0) and
     e.kind in {MouseDownEvent, MouseUpEvent, MouseMoveEvent, GestureEvent} and underTake(e):
    return false
  if underFocused.len > 0:
    # (the keyboard back to the app: a press on its own controls, or Back -- that Back is only
    # this, not the app's too)
    if e.kind == MouseDownEvent:
      if not keepsKeysAt(mirroredX(e.x div zoom), e.y div zoom): underFocus("")
    elif e.kind == KeyDownEvent and e.key == KeyEsc:
      underFocus("")
      # (0.99.52: with a dialog or a menu of the app's over the page it is theirs: a page's list, asked in
      # a dialog, took two)
      if ui.dialogTop == 0 and ui.popup == 0: return false
  if e.kind in {MouseDownEvent, MouseUpEvent, MouseMoveEvent, MouseWheelEvent, KeyDownEvent,
                TextInputEvent}:
    # (0.99.28: the newest input of the frame too -- what a frame begun late shows sooner)
    newestInputAt = getMonoTime()
    if e.time > 0:
      let ago = newestInputAt.ticks div 1_000_000 - e.time
      if ago in 0'i64 .. 2000'i64: newestInputAt = newestInputAt - initDuration(milliseconds = ago)
  if e.kind in {MouseDownEvent, MouseUpEvent, MouseMoveEvent, MouseWheelEvent, KeyDownEvent,
                TextInputEvent} and inputAt == MonoTime():
    inputAt = getMonoTime()
    if e.time > 0:
      # (0.99.25: from when the system says it happened -- its wait in the system's queue too)
      let ago = inputAt.ticks div 1_000_000 - e.time
      if ago in 0'i64 .. 2000'i64:
        inputAt = inputAt - initDuration(milliseconds = ago)
        inc inputLagSystem
  case e.kind
  of MouseMoveEvent:
    if e.hasMods: ui.mods = e.mods
    ui.mx = mirroredX(e.x div zoom)
    ui.my = e.y div zoom
    ui.rawMx = ui.mx
    ui.rawMy = ui.my
    partsFrom(e)
    penFrom(e)
    ui.mouseMoved = true
    if ui.mouseDown or ui.rmouseDown: pathAdd(e)
    if ui.fingerDown and ui.mouseDown:
      # (0.99.26: the finger's way, each place with the system's time of it -- else when it came)
      let nowUs = getMonoTime().ticks div 1000
      fingerTimed = e.moveUs > 0 and nowUs - e.moveUs in 0'i64 .. 2_000_000'i64
      let us = if fingerTimed: e.moveUs else: nowUs
      fingerTrail.add(us, float(ui.rawMx) + ui.partX, float(ui.rawMy) + ui.partY)
    pointerIsFinger = e.fromFinger or (ui.touch and not e.fromMouse)
    # moving with no button down: a mouse or a pen, not a finger
    if not ui.mouseDown and (e.fromMouse or not ui.touch) and not e.fromFinger: ui.hovering = true
  of WindowFocusGainedEvent, WindowFocusLostEvent:
    ui.active31 = e.kind == WindowFocusGainedEvent
    lettersHeld = false              # (Alt+Tab: Alt is let go of in another window)
    ui.modKeysHeld = {}
    ui.keysHeld = {}                 # (let go of elsewhere: no word of it comes here)
    ui.textOff = false
    if e.kind == WindowFocusGainedEvent:
      for hook in eachHook(backHooks): hook()
  of MouseWheelEvent:
    if e.hasMods: ui.mods = e.mods
    ui.wheel += e.y
    # (0.99.48: mirrored, right to left, what is right in the window is left in what is drawn)
    ui.wheelX += (if ui.rtl: -e.x else: e.x)
    ui.wheelPx += float(e.dy) / float(zoom)
    ui.wheelPxX += (if ui.rtl: -1.0 else: 1.0) * float(e.dx) / float(zoom)
    if e.phase == gsEnd: ui.wheelEnd = true
  of FileDropEvent:
    # (files from the system's file manager: this frame's drop)
    ui.mx = mirroredX(e.x div zoom)
    ui.my = e.y div zoom
    ui.mouseMoved = true
    dropFiles = e.files
    dropAt = point(ui.mx, ui.my)
    return true
  of GestureEvent:
    # (two fingers: pinched and moved -- the frame's changes together)
    ui.pinch *= max(0.01, e.scale.float)
    ui.panDX += e.dx.float / zoom.float
    ui.panDY += e.dy.float / zoom.float
    ui.pinchX = mirroredX(e.x div zoom)
    ui.pinchY = e.y div zoom
    # (the turn as it is seen on the screen: an interface mirrored right to left mirrors its places, not its pictures)
    let across = float(e.fingers[2] - e.fingers[0])
    let down = float(e.fingers[3] - e.fingers[1])
    let angle = if abs(across) + abs(down) < 1: ui.turnAngle else: arctan2(down, across)
    if e.phase == gsBegin or not ui.gesturing:
      ui.pinchFrom = point(ui.pinchX, ui.pinchY)
      ui.turn = 0
      ui.turnSum = 0
      ui.turnFrom = 0
    else:
      var step = angle - ui.turnAngle
      if step > PI: step -= 2 * PI
      elif step < -PI: step += 2 * PI
      ui.turnSum += step
      if ui.turnFrom == 0 and abs(ui.turnSum) > TurnSlack: ui.turnFrom = (if ui.turnSum > 0: TurnSlack else: -TurnSlack)
      if ui.turnFrom != 0: ui.turn = ui.turnSum - ui.turnFrom
    ui.turnAngle = angle
    ui.gesturing = e.phase != gsEnd
    for i in 0 .. 1:
      let (fx, fy) = (e.fingers[2 * i].float / zoom.float, e.fingers[2 * i + 1].float / zoom.float)
      ui.fingers[i] = ((if ui.rtl: float(ui.w) - fx else: fx), fy)
  of TextInputEvent:
    if dropKeyText: dropKeyText = false
    elif not ui.textOff:
      for c in e.text:
        if c == '\0': break
        ui.typed.add c
    if ui.composing.len > 0:
      ui.composing.setLen(0)          # (settled: it came as text)
      ui.redraw = true
  of TextEditingEvent:
    ui.composing = e.composing
    ui.composeCaret = clamp(e.x, 0, ui.composing.len)
    ui.redraw = true
  of WindowResizeEvent, WindowMetricsEvent:
    var l = getWindowLayout()
    l.width = e.x
    l.height = e.y
    if e.kind == WindowMetricsEvent:
      l.scaleX = e.scaleX
      l.uiScale = e.uiScale
    let was = (ui.devW, ui.devH, ui.density, pxScale)
    applyLayout(l)
    if was != (ui.devW, ui.devH, ui.density, pxScale):
      if sizedStep == sizedAgain.len: sizedMisses = typeset.systemLetterMisses()
      sizedAt = getTicks()
      sizedStep = 0
  of AppPauseEvent:
    ui.paused = true
    ui.modKeysHeld = {}
    ui.keysHeld = {}
    when androidApp: retroHangPaused(1)  # (0.99.38: not watched while away)
    guardAway()                          # (0.99.9: the GPU's start held, whatever comes next)
    for hook in eachHook(pauseHooks): hook()
  of AppResumeEvent:
    ui.paused = false
    ui.force = true
    when androidApp: retroHangPaused(0)
    for hook in eachHook(backHooks): hook()
  of WindowHiddenEvent:
    ui.hidden = true
    ui.modKeysHeld = {}
    ui.keysHeld = {}
  of WindowShownEvent:
    ui.hidden = false
    ui.force = true
  of GlobalKeyEvent:
    globalHits.add e.x
    ui.redraw = true
  of QuitEvent, WindowCloseEvent:
    ui.closeAsked = true
    return true
  of MouseDownEvent:
    ui.altArmed = false
    lettersHeld = false
    ui.focusCues = false           # (back to the mouse: the focus ring goes)
    if e.hasMods: ui.mods = e.mods
    ui.mx = mirroredX(e.x div zoom)
    ui.my = e.y div zoom
    ui.rawMx = ui.mx
    ui.rawMy = ui.my
    partsFrom(e)
    (ui.pressPartX, ui.pressPartY) = (ui.partX, ui.partY)
    penFrom(e)
    ui.mouseMoved = true
    ui.active31 = true
    # (0.99.45, Jamra: a finger by the press, not by the system -- a desktop's touch screen's
    # press pans, is held for a right click and has a finger's room, as a phone's)
    ui.fingerDown = (ui.touch and not e.fromMouse) or e.fromFinger
    pointerIsFinger = ui.fingerDown
    if e.fromFinger: fingersSeen = true
    fingerTrail.clear()                # (0.99.26: a new way)
    if ui.fingerDown and (lateStartOn or glassPaceOn): pacesFromBefore()
    if lateStartOn and ui.fingerDown:
      lateStart.pressed(glassLagN > 0, (let hz = paceHz(); if hz > 0: 1000 / hz else: 0.0))
      if lateStart.lateWhy != lateWhyTold: lateStartFact()
    fingerTimed = false
    if e.fromMouse and not e.fromFinger: ui.hovering = true
    elif e.fromFinger: ui.hovering = false
    if helpCard.on:
      helpCard.on = false
      ui.redraw = true
    if e.button == LeftButton and helpModeOn:
      # (What's This?: the click asks what is under it, and works nothing)
      helpPress = (true, ui.mx, ui.my)
      helpUp = true
      ui.redraw = true
      return true
    pathNow.setLen(0)                  # (0.99.54: a stroke begins here, not where the pointer came from)
    pathAdd(e)
    if e.button == LeftButton:
      ui.mouseDown = true
      ui.pressed = true
      ui.clicks = e.clicks
      ui.pressAt = getTicks()
      ui.pressX = ui.mx
      ui.pressY = ui.my
      ui.longFired = false
      ui.holdId = Id(0)
      ui.panning = false
      ui.dragsActive = false
      ui.dragBy = Id(0)
      ui.panFrom = point(ui.mx, ui.my)
    elif e.button == RightButton:
      ui.rpressed = true
      ui.rmouseDown = true
    elif e.button == MiddleButton:
      ui.mpressed = true
    elif e.button == BackButton:
      ui.navBack = true
    elif e.button == ForwardButton:
      ui.navForward = true
    return true
  of MouseUpEvent:
    if e.hasMods: ui.mods = e.mods
    ui.mx = mirroredX(e.x div zoom)
    ui.my = e.y div zoom
    ui.rawMx = ui.mx
    ui.rawMy = ui.my
    partsFrom(e)
    penFrom(e)
    fingerTrail.clear()
    if e.button == LeftButton and helpUp:
      helpUp = false
      return true
    if e.button == LeftButton:
      ui.mouseDown = false
      ui.released = true
      # a finger lifted is no longer over anything
      if (ui.touch and not e.fromMouse) or e.fromFinger: ui.hovering = false
      return true
    elif e.button == RightButton:
      ui.rmouseDown = false
      return true
  of KeyDownEvent:
    dropKeyText = false
    if e.modKey != modNone:
      if e.modKey notin ui.modKeysHeld: ui.modKey = e.modKey     # (not again while it is held: a keyboard repeats it)
      ui.modKeysHeld.incl e.modKey
    else: ui.keysHeld.incl e.key
    if helpCard.on:
      helpCard.on = false
      ui.redraw = true
    if e.key == KeyF1 and ShiftPressed in e.mods and CtrlPressed notin e.mods and AltPressed notin e.mods:
      # (Shift+F1: What's This? on, or off again)
      helpModeOn = not helpModeOn
      ui.redraw = true
      return true
    if e.key == KeyEsc and helpModeOn:
      helpModeOn = false
      ui.redraw = true
      return true
    ui.key = e.key
    ui.mods = e.mods
    # (the arrows on a control that is no text box -- a list clicked, then
    # walked with the keys: the keyboard moves about, the ring shows)
    if e.key in {KeyUp, KeyDown, KeyLeft, KeyRight, KeyHome, KeyEnd, KeyPageUp, KeyPageDown} and
       ui.focus != 0 and not ui.prevEditsText and ui.popup == 0:
      ui.focusCues = true                  # (not the arrows in an open menu)
    let ctrl = CtrlPressed in e.mods
    let alt = AltPressed in e.mods
    lettersHeld = (alt and not ctrl) or (lettersHeld and ui.popup != 0) or
                  (e.key == KeyF10 and ShiftPressed notin e.mods)
    if defined(macosx) and not optionLetters:
      # (a Mac types with Option -- @, {, [, |, € on many layouts -- and makes
      # no menu's letters with it: what Cmd, the Ctrl here, leaves is text)
      ui.textOff = ctrl or GuiPressed in e.mods
    else:
      # (Ctrl and Alt together are AltGr where a driver cannot tell them apart)
      ui.textOff = ctrl != alt or GuiPressed in e.mods
      if alt and not ctrl: ui.mnemonic = letterOf(e.key)
      # (Alt down alone -- the key itself, no other one -- arms the menu bar)
      ui.altArmed = e.key == KeyNone and e.mods == {AltPressed}
    return true
  of KeyUpEvent:
    dropKeyText = false
    if e.hasMods:
      ui.mods = e.mods
      # (0.99.49: the shortcut's keys let go: what comes now is text -- an emoji panel opened with
      # one, an input method after a Ctrl+C)
      if e.mods * {CtrlPressed, AltPressed, GuiPressed} == {}: ui.textOff = false
    ui.keyUp = e.key
    if e.modKey != modNone:
      ui.modKeyUp = e.modKey
      ui.modKeysHeld.excl e.modKey
    else: ui.keysHeld.excl e.key
    if ui.altArmed and e.key == KeyNone and AltPressed notin e.mods:
      ui.altTapped = true            # (let go with nothing between: the menu bar)
    # (a menu opened by the keys keeps its letters; so does the menu bar Alt alone is about to open)
    if AltPressed notin e.mods and ui.popup == 0 and not ui.altTapped and e.key != KeyF10: lettersHeld = false
    ui.altArmed = false
    return true
  else: discard
  false

proc routeToWindow(e: Event) {.nimcall.}

var idlePollers* = newSeqOfCap[proc (): bool {.nimcall.}](16)
  ## Asked every 50 ms while the app waits for input: true wakes it for a
  ## frame. For what comes from outside the system's input -- a line on a
  ## socket (the driver, `retroui/drive`) -- with no frame drawn for nothing
  ## while it waits.
var idleSliceMs* = 50
  ## (0.99.62) ... how often: less while something comes more often than twenty times a second (`cameraStream`'s pictures).
  ## Whoever makes it less makes it 50 again.
var polledAwake: bool             # (this frame was woken by a poller)
var frameByClock: bool            # (0.99.15: ... by the clock alone: `wakeIn`, no input)
var inputBefore, secondPassNow: bool  # (0.99.15: the frame before took input; this one runs again for it)
var hiddenAt = 0                  # (0.99.37: when the window was hidden -- getTicks --; 0: shown)
var frameChangedScreen* = false
  ## (0.99.31) The last frame changed something: shown with something new on the screen, brought by
  ## an input, or run again for one -- not a frame at rest. RETRO_SCRIPT's "frames:" counts the
  ## allocations of the others alone (`tools/restallocs.sh`), as RETRO_STRICT does: a clock that
  ## turns over, a marquee that moves are not at rest.
var frameAllocs* = -1
  ## (0.99.15) The allocations the last frame made, built with `-d:nimAllocStats` (-1 without):
  ## a frame that changed nothing on the screen should make none -- the profiler's counter
  ## "allocations", and RETRO_STRICT says each such frame that made some.
when defined(nimAllocStats):
  var allocsAtFrame: int
  proc allocsNow(): int {.inline.} = cast[array[2, int]](getAllocStats())[0]
when defined(nimOrcStats):
  var cyclesAtFrame: int   # (0.99.15: the cycle collector's freed objects, at the frame's start)

# ---- (0.99.7) heavy work held while a page moves -------------------------------------------------

const StillMs = 150                ## (after the last move: still)
var stillWork: seq[proc () {.closure.}]

proc noteMotion*() =
  ## (0.99.7) Something of the app's own moves now (a page it slides itself, a drag of its own):
  ## `pageMoving` is true this frame and a short while after.
  motionAt = ui.now

proc pageMoving*(): bool =
  ## (0.99.7) A page is moving, or about to: a finger (or the mouse's button) down, a list or a
  ## page gliding or flung, an `animated` value sliding, `noteMotion` -- and the 150 ms after.
  ## Heavy work on the drawing thread waits while it is (`runWhenStill`): a frame of 50 ms while a
  ## finger drags is a stutter; once all is still nobody sees it.
  if ui.mouseDown or scrollAnims.len > 0:
    motionAt = ui.now
    return true
  ui.now - motionAt < StillMs

proc stillPoll(): bool {.nimcall.} =
  ## (between frames, while the app waits for input: one piece of held work, when nothing moves)
  if stillWork.len == 0 or pageMoving(): return false
  let w = stillWork[0]
  stillWork.delete(0)
  w()
  true                              # (a frame: what it changed shown)

proc runWhenStill*(work: proc () {.closure.}) =
  ## (0.99.7) `work` run on the drawing thread between frames once no page is moving
  ## (`pageMoving`) -- at the app's next wait for input when none is. One piece at each wait, in
  ## the order given, a frame drawn after each. For what takes tens of milliseconds and need not
  ## happen this instant: a playlist of 86 000 channels taken in, the settings saved, an index
  ## made.
  ##
  ## .. code-block:: nim
  ##   onPlaylist = proc (text: string) =
  ##     runWhenStill(proc () = channels = parsePlaylist(text))
  ##
  ## `work` runs after the frame that gave it ended: what it uses of that frame is its own copy --
  ## the `app` block's `let`s and `var`s too (0.99.14: before it, at a module's top level they were
  ## the module's and were gone by then -- a SIGSEGV in the closure). A loop at a module's top
  ## level is still the module's: its variable is one, the last value read by all (give each its
  ## own through a proc: `proc ask(i: int) = runWhenStill(proc () = use(i))`).
  stillWork.add work
  ui.redraw = true                  # (a frame: its end puts the poller in -- `pollersNow`)

proc stillWaiting*(): int = stillWork.len
  ## (0.99.7) How many pieces `runWhenStill` holds now.

proc warmPoll(): bool {.nimcall.} =
  # (0.99.7: while nothing moves, the GPU's backend makes ahead what a frame may ask for)
  if not pageMoving(): discard gpuWarmStep()
  gpuPassesArrived()        # (0.99.37: a pass made apart came: a frame drawn with it)

proc lettersFact()

proc aheadPoll(): bool {.nimcall.} =
  # (0.99.7: while nothing moves, the glyphs of lines just out of view made, 3 ms at a time.
  # 0.99.18: a frame due soon -- an animation's next, Dial's Focus page of dots -- leaves them only
  # the time to it, less 2 ms: `warmText`'s 8 ms came before frames due in less)
  if pageMoving(): return false
  var most = 8.0
  if ui.wakeAt > 0 and not ui.paused: most = float(ui.wakeAt - getTicks()) - 2
  if most >= 0.5:
    if fontsAheadWaiting() > 0: prepareFontsAhead(min(3.0, most))      # (0.99.46: `warmFont`)
    if fontsAheadWaiting() == 0: discard prepareTextAhead(3.0, most)
    if fontsAheadWaiting() + textAheadWaiting() == 0 and lettersWaiting() > 0:
      discard prepareLetters(min(4.0, most), ui.theme.text)     # (0.99.49: what the last run made)
      if lettersWaiting() == 0: lettersFact()
  false

var
  lettersFile = ""                # (0.99.49: the glyphs learnt, kept there; "" not)
  lettersKept = 0                 # (... how many are)
  lettersHash: Hash               # (... what was written last)
  lettersAskedAt = 0

proc lettersFact() =
  when defined(retroTiny): return
  let l = lettersLearnt()
  setReportFact("letters learnt", $l.made & " made while nothing moved, of " & $l.known &
                " the last run left; " & $l.new & " new")

proc lettersSave(leaving = false) =
  ## (kept a while after the last new one, while nothing moves -- and, 0.99.51, as the app goes to the background
  ## or ends (`leaving`): Ramsa TV's were lost when the system ended it there, and which were drawn is known then)
  if lettersFile.len == 0: return
  let l = lettersLearnt()
  if l.known + l.new <= lettersKept and not leaving: return
  lettersKept = l.known + l.new
  let t0 = profBegin("letters: those learnt written")
  try:
    let text = lettersText()
    if hash(text) == lettersHash: return
    lettersHash = hash(text)
    createDir(lettersFile.parentDir)
    writeFile(lettersFile, text)
  except CatchableError: lettersFile = ""       # (no room, no folder: not tried again)
  profEnd("letters: those learnt written", t0)
  lettersFact()

proc lettersPoll(): bool {.nimcall.} =
  # (0.99.49: two seconds after a glyph was learnt, once nothing moves)
  if pageMoving() or lettersLearnt().new + lettersLearnt().known <= lettersKept: return false
  if lettersAskedAt == 0: lettersAskedAt = getTicks()
  elif getTicks() - lettersAskedAt > 2000:
    lettersAskedAt = 0
    lettersSave()
  false

proc leavingNow() {.nimcall.} =
  ## (0.99.51: the app goes to the background, or ends: what was learnt in this run written down -- the system may
  ## end it there without another word)
  lettersSave(leaving = true)
  pacesKeep()
  noteViews()
pauseHooks.add leavingNow

proc keepPoll(): bool {.nimcall.} =
  # (0.99.51: ... or while nothing moves)
  if not pageMoving():
    pacesKeep()
    noteViews()
  false

var
  lastWorkMs = 0.0                # (the last frame's own work, ms)

proc aheadWhileMoving() =
  ## (0.99.51, Ramsa TV's 5: a page that glides drew 34 letters a frame made nowhere before: its lines were noted a
  ## view ahead and made only once it was still. Between two of its frames now, in what the refresh leaves after
  ## the last one's work; a line is cut short, no frame begins late for it)
  if textAheadWaiting() == 0 or not pageMoving() or ui.paused or (lateStartOn and lateStart.now): return
  let hz = paceHz()
  var left = 1000 / float(if hz > 0: hz else: 60) - lastWorkMs - 2
  when androidApp:
    # (the time to the next vsync itself, where it is known)
    let v = uirelaysVsyncLastNs()
    if v > 0 and hz > 0:
      let since = float(getMonoTime().ticks - v) / 1e6
      if since < 100: left = min(left, 1000 / float(hz) - since mod (1000 / float(hz)) - 1)
  if left < 0.7: return
  profiled("text made ahead, between a moving page's frames"):
    discard prepareTextAhead(min(2.5, left), min(2.9, left), send = left > 1.2)

proc pollerOn(p: proc (): bool {.nimcall.}; on: bool) =
  ## (a poller in `idlePollers` only while it has work: with none there, the app's wait for input
  ## is one wait, not one every 50 ms)
  let i = idlePollers.find(p)
  if on and i < 0: idlePollers.add p
  elif not on and i >= 0: idlePollers.delete(i)

proc drawAllAnew*() =
  ## (0.99.62) The next frame drawn whole and shown, though nothing in it changed (the driver's, a test's).
  ui.force = true

proc feedEvent*(e: Event) =
  ## An event as if it came from the system: taken by the next frames, after
  ## those already waiting (the driver's clicks and keys, `retroui/drive`).
  deferred.add e

proc eventsWaiting*(): int = deferred.len + ord(hasPending)
  ## The events fed (`feedEvent`) and not taken yet.

var eventTap*: proc (e: Event): bool {.closure.}
  ## Sees each event of the app's window before the kit does: true, it took it and the kit
  ## leaves it (the Retro Player hands its program the clicks and keys, `retroui/player`).

proc waitsForText(e: Event): bool =
  ## (0.99.50) The frame has typed letters, and this press or key would come before them: a box takes
  ## its key first, then what is typed -- a letter and Enter that came together (a barcode reader's, a
  ## slow frame's) were an Enter without the letter, a letter and Backspace the letter kept.
  if ui.typed.len == 0: return false
  case e.kind
  of MouseDownEvent: true
  of KeyDownEvent:
    e.key in {KeyF1 .. KeyEnter, KeyEsc .. KeyEnd, KeyMenu} or
      e.mods * {CtrlPressed, GuiPressed, AltPressed} != {}
  of AppPauseEvent: true
    # (0.99.53, Qaws': the word the keyboard still composed, settled as the app went away: in the box before the
    # app's pause hooks keep its text)
  else: false

proc lettersNow()

proc takeEvent(e: Event): bool =
  if e.window != 0:
    # (another window's: kept for its frame, which runs in this one)
    routeToWindow(e)
    return false
  if ui.composing.len > 0 and keyboardSees and e.kind == KeyDownEvent and
     (e.key in {KeyF1 .. KeyEnter, KeyEsc .. KeyEnd} or e.mods * {CtrlPressed, GuiPressed, AltPressed} != {}):
    # (0.99.63: a key pressed while the phone's keyboard holds a word -- a tablet's keyboard, Gboard: an arrow moved the caret
    # with the word at it, "say hello" was "sayhello " --: the word goes into the box first, then the key does what it does)
    ui.typed.add ui.composing
    keyboardForget()
  if waitsForText(e):
    deferred.insert(e, 0)           # (the next frame's)
    return true
  if eventTap != nil and eventTap(e): return true
  result = applyEvent(e)
  if result and e.kind == KeyDownEvent: lettersNow()

proc lettersNow() =
  ## (0.99.62) The letters the key just taken makes, in its own frame: a driver sends them right after it, and they were
  ## the next frame's -- a letter two frames to the screen, and a program that took the key had its text a frame later.
  var e: Event
  while nextEvent(e, 0):
    if e.kind == TextInputEvent and e.window == 0 and not waitsForText(e):
      if eventTap == nil or not eventTap(e): discard applyEvent(e)
    elif deferred.len > 0 or hasPending:
      deferred.insert(e, 0)
      break
    else:
      # (put back as if it had not been read: work that begins in this frame sees it -- an Esc)
      pending = e
      hasPending = true
      break

proc pollersNow() =
  ## (the kit's own pollers in while they have work, out once they have none)
  pollerOn(stillPoll, stillWork.len > 0)
  pollerOn(warmPoll, gpuWarmWanted())
  pollerOn(aheadPoll, textAheadWaiting() > 0 or fontsAheadWaiting() > 0 or lettersWaiting() > 0)
  pollerOn(keepPoll, pacesDue or viewsDue)
  if learnLetters: pollerOn(lettersPoll, lettersFile.len > 0 and lettersLearnt().known + lettersLearnt().new > lettersKept)

when androidApp:
  proc uirelaysWakes(): cint {.importc: "uirelays_wakes", cdecl.}
  proc wakesNow(): int = int(uirelaysWakes())
else:
  proc wakesNow(): int = waitInterrupts()
var wakesSeen = 0
  ## (0.99.51, Qaws': the wait's wakes taken so far. In slices of 50 ms, for the pollers, a wake in a slice's second
  ## half looked like its end: a media key pressed with the app away did nothing)

proc pump(waitMs: int) =
  var e: Event
  var t = waitMs
  polledAwake = false
  defer: wakesSeen = wakesNow()
  if idlePollers.len > 0 and t != 0:
    # (the wait in slices, the pollers asked between them; a driver that
    # does not wait -- a test's, a headless one -- is asked once, and so is
    # the last slice of a few ms)
    let until = if t < 0: -1 else: getTicks() + t
    while true:
      let most = clamp(idleSliceMs, 4, 50)
      let slice = if until < 0: most else: min(most, until - getTicks())
      if slice <= 0: break
      let t0 = getMonoTime()
      if nextEvent(e, slice):
        if takeEvent(e): return
        break
      # (one may take itself out: by its place, not an iterator)
      var i = 0
      while i < idlePollers.len:
        let p = idlePollers[i]
        if p(): polledAwake = true
        if i < idlePollers.len and idlePollers[i] == p: inc i
      # (0.99.49: one whose work is done goes out now -- it stayed in until the next frame, and an
      # app at rest was woken every 50 ms until something moved)
      pollersNow()
      if idlePollers.len == 0 and not polledAwake:
        let left = if until < 0: -1 else: max(0, until - getTicks())
        if left != 0 and nextEvent(e, left):
          if takeEvent(e): return
        break
      if polledAwake or slice < 4 or wakesNow() != wakesSeen or
         (getMonoTime() - t0).inMilliseconds < slice div 2: break
    t = 0
  while nextEvent(e, t):
    t = 0
    if takeEvent(e): break

# ---- (0.99.28) a frame begun just before the screen's next refresh ---------------------------------
#
# Android: while a finger is on the screen, a frame is begun late, its lead before the refresh it is
# for -- what the app's frames that moved took lately (the 90th percentile of the last 32, their
# wait on the screen not counted) and a margin, grown by a millisecond each time a frame's work
# ended after its refresh, shrunk slowly as they make it --: its input is the newest there is when
# it begins, not the refresh's before. A press, a release, a key: at once. The glue's wait does it
# (Android's frames are always held to the refresh). Tried on the desktop and left out: on Xvfb,
# where nothing holds frames to a refresh, it only added lag (a drag's newest input 8 ms to the
# screen where 5.2, OpenGL and Vulkan). Off by default: `setLateStart`, `setLowLatency`.

var
  frameWorkAt: MonoTime           # (when the frame's work began: after its wait)
  lateTargetNs = 0'i64            # (the refresh this frame was begun for, ns: 0 none)

template lateHeld*: int = lateStart.held
  ## (0.99.28) Frames begun late so far.
template lateMissed*: int = lateStart.missed
  ## (0.99.28) ... of them, those too late for the refresh they were for.

proc frameCostUs*(pct: int): int = lateStart.costUs(pct)
  ## (0.99.28) What the app's frames that moved took lately, us: their `pct` percentile (of the last
  ## 32; 0 none yet).

proc lateLeadNs*(): int64 = int64(lateStart.leadUs) * 1000
  ## (0.99.28) How long before a refresh a frame begun late begins: its work lately and the margin.

var
  perfHintsOn = false             # (0.99.28: Android's performance hints asked for)
  perfNice = 99                   # (... the app's thread's priority got: 99 not changed)
  unbufferedTouch = false         # (... each touch handed over as it comes)
  displayTopHz = 0                # (... the screen's highest rate, the activity's word)

proc frameWorkDone(shown: bool) =
  ## (a frame that moved: its work counted -- the late start's lead --, the system told of it --
  ## Android's performance hints --, and whether it made the refresh it was begun for)
  if frameWorkAt == MonoTime(): return
  let now = getMonoTime()
  # (its own work: its wait for the screen -- the frame before done, a swap that blocks until the
  # refresh -- not counted, nor in when its work ended)
  let waited = int64(screenWaitMs() * 1e6)
  let workNs = max(0'i64, (now - frameWorkAt).inNanoseconds - waited)
  let workEnd = now.ticks - waited
  lastWorkMs = float(workNs) / 1e6
  frameWorkAt = MonoTime()
  when androidApp:
    lateTargetNs = uirelaysLateTarget()
  frameLate = lateTargetNs > 0
  let moved = frameEvents > 0 or (ui.wakeAt > 0 and ui.wakeAt - ui.now <= 34)
  if not shown or not moved:
    lateTargetNs = 0
    return
  lateStart.cost(workNs div 1000)
  when androidApp:
    if perfHintsOn:
      let hz = int(uirelaysVsyncHz())
      if hz > 0: discard uirelaysPerfReport(workNs, 1_000_000_000'i64 div hz)
  if lateTargetNs > 0:
    lateStart.workEnded(workEnd - lateTargetNs, glassLagN > 0)
    lateTargetNs = 0
    if lateStart.held mod 32 == 0: lateStartFact()

var
  gpuPaceWatch* = (defined(linux) or defined(bsd)) and not androidApp and not defined(wasm)
    ## (0.99.60) In the automatic mode (`gmAuto`), who draws faster is found out by the app's own frames: a graphics
    ## card that shows what moves late for a second and a half -- more than two refreshes a frame, the time in the
    ## showing, not in the app's code -- has the processor draw the next ones; the faster of the two stays, and the
    ## next starts of the app begin with it (`gpuDescription` says so). Linux and the BSDs by themselves, where a
    ## window takes either at any time; true elsewhere: there too. `RETRO_GPU_WATCH=0`, or false: the card stays.

proc lowLatencyStart() =
  ## (0.99.28, as the app starts: what `setLowLatency` and its parts ask)
  if getEnv("RETRO_GPU_WATCH") == "0" or getEnv("RETRO_GPU").len > 0: gpuPaceWatch = false     # (0.99.60)
  let all = getEnv("RETRO_LOW_LATENCY") == "1"
  lateStartOn = getEnv("RETRO_LATE_START") == "1" or (all and getEnv("RETRO_LATE_START") != "0")
  when androidApp:
    if getEnv("RETRO_UNBUFFERED_TOUCH") != "0":
      unbufferedTouch = systemCall("unbufferedTouch", "1") == "1"
    displayTopHz = try: parseInt(systemCall("displayMaxHz", "")) except ValueError: 0
    if displayTopHz > 0: uirelaysMaxHz(cint(displayTopHz))
    perfHintsOn = getEnv("RETRO_PERF_HINTS") != "0"
    if perfHintsOn: perfNice = int(uirelaysPerfStart(1))
    setReportFact("touch", if unbufferedTouch: "each touch handed over as it comes (unbuffered)"
                           else: "touches handed over once a refresh, as Android batches them")
    setReportFact("the app's thread", (if perfNice == 99: "its priority as Android gave it"
                                       else: "the display's priority (" & $perfNice & ")") &
                                      (if perfHintsOn: "; frames' times told to the system (performance hints)" else: ""))
  # (0.99.49: off until it proved itself, the two of them: `retroui/pacing`)
  lateStart.asked = getEnv("RETRO_LATE_START") == "1"
  if lateStartOn: setReportFact("frames begun late", "off: no finger measured yet")
  glassPaceOn = getEnv("RETRO_GLASS_PACE") == "1" or (all and getEnv("RETRO_GLASS_PACE") != "0")
  if glassPaceOn: setReportFact("frames paced by the glass", "no frame waited at the window yet, none held")

proc lateStartNow*(on: bool) =
  ## (0.99.28, Android) A finger's frames begun just before the next refresh, or not, from now on
  ## (`setLateStart` before the app starts). (0.99.47) Turned on, tried anew.
  if on and not lateStartOn: lateStart.again()
  lateStartOn = on

proc glassPaceNow*(on: bool) =
  ## (0.99.47) The window's queue kept to one frame by the glass's times, or not, from now on
  ## (`setGlassPace` before the app starts): apart from `lateStartNow`, so each can be tried alone.
  ## Turned on, tried anew.
  if on and not glassPaceOn: glassPace = GlassPace(holds: glassPace.holds)
  glassPaceOn = on

proc unbufferedTouchNow*(on: bool) =
  ## (0.99.28, Android 11 on) Each touch handed over as it comes -- not held to the next refresh and
  ## resampled -- or as Android batches them, from now on (`setUnbufferedTouch` before the start).
  when androidApp: unbufferedTouch = systemCall("unbufferedTouch", if on: "1" else: "0") == "1" and on

proc frontBufferInk*(on: bool): bool {.discardable.} =
  ## (0.99.28, Android) The window's frames drawn straight on the buffer the screen shows (`on`) -- a
  ## pen's stroke on the glass a refresh or two sooner, what changes seen as it is drawn (a big
  ## change may tear: turn it on while a drawing page shows, off as it goes) -- or as before. Only
  ## where the app started with `setFrontBufferInk(true)` (RETRO_FRONT_BUFFER=1) and the surface can:
  ## OpenGL ES's EGL_KHR_mutable_render_buffer, 0.99.29 Vulkan's VK_KHR_shared_presentable_image (the
  ## frame copied into the one image the screen shows). True when so, from the next frame shown.
  if gpuFrontBuffer != nil: return gpuFrontBuffer(on)
  when androidApp: uirelaysGlFront(cint(ord(on))) != 0
  else: false

proc lowLatencyFacts*(): tuple[unbuffered, perfHints: bool; nice, topHz, held, missed: int; leadMs: float] =
  ## (0.99.28) What the low-latency parts did here: touches unbuffered, performance hints told (how
  ## many frames), the app thread's priority (99: not changed), the screen's highest rate, frames
  ## begun late and those that missed their refresh, the late start's lead now.
  var told = false
  when androidApp: told = perfHintsOn and uirelaysPerfReported() > 0
  (unbufferedTouch, told, perfNice, displayTopHz, lateStart.held, lateStart.missed, float(lateLeadNs()) / 1e6)

proc frameTimelinesTold*(): int =
  ## (0.99.29, Android 13 on) How many vsyncs came with the system's frame timelines -- each frame's
  ## deadline and when it will be on the glass, what the late start and a finger's lead go by --;
  ## 0 elsewhere, on older Androids and with RETRO_FRAME_TIMELINES=0.
  when androidApp: int(uirelaysFrameTimelines())
  else: 0

# ---- long work: a box with an animation, the events kept read ---------------------------------------

var
  busyLastPump, busyLastDraw: int
  busyCancelRect: Rect

proc busyPump(boxShown: bool) =
  ## The system's events while work goes on: Esc or Cancel ask it to stop;
  ## the rest waits for the next frame -- a window sized, the app put away,
  ## and, until the box is up, keys, letters and clicks too (a page that
  ## reads a picture or two takes a moment: what is typed meanwhile is
  ## typed). Once the box shows, a key or a click is dropped (the window is
  ## busy, and says so).
  var e: Event
  when androidApp: retroHangBusy(1)     # (0.99.29: long work that takes its events answers)
  while true:
    if hasPending:
      e = pending
      hasPending = false
    elif not pollEvent(e, keyboardFlags()): break    # (the keyboard as it is: none asked, a phone's went)
    case e.kind
    of KeyDownEvent:
      if e.key == KeyEsc: busyCancelAsked = true
      elif not boxShown: deferred.add e
    of MouseDownEvent:
      if busyCancelRect.contains(point(e.x div zoom, e.y div zoom)): busyCancelAsked = true
      elif not boxShown: deferred.add e
    of TextInputEvent, MouseWheelEvent:
      if not boxShown: deferred.add e
    of MouseMoveEvent:
      # (only where the pointer is now matters: one move kept)
      if not boxShown:
        if deferred.len > 0 and deferred[^1].kind == MouseMoveEvent: deferred[^1] = e
        else: deferred.add e
    of AppPauseEvent:
      ui.paused = true
      when androidApp: retroHangPaused(1)
      for hook in eachHook(pauseHooks): hook()
      deferred.add e
    of AppResumeEvent:
      ui.paused = false
      when androidApp: retroHangPaused(0)
      deferred.add e
    of WindowHiddenEvent, WindowShownEvent:
      ui.hidden = e.kind == WindowHiddenEvent
      deferred.add e
    of QuitEvent, WindowCloseEvent:
      busyCancelAsked = true
      deferred.add e
    else: deferred.add e

var busyPicture*: Bitmap
  ## A picture the busy box shows above its bar while it is set (the file
  ## being opened, as it will look: seen while it loads); nil: none.

var busyBoxDraws*: proc (elapsed: int; cancel: var Rect): bool {.nimcall.}
  ## (0.99.59, `retroui/widgets`') The busy box as the look draws it; false: this look has none of its own.

proc drawBusyBox(elapsed: int) =
  ## The box: what is being done, an hourglass, a bar going along (or
  ## filling), Cancel; `busyPicture` above them.
  if busyBoxDraws != nil and busyBoxDraws(elapsed, busyCancelRect): return
  let th = ui.theme
  let pic = busyPicture
  let picH = if pic != nil and pic.w > 0 and pic.h > 0: min(dp(180), ui.h div 3) else: 0
  let bw = min(ui.w - 16, dp(330))
  let bh = dp(112) + (if picH > 0: picH + dp(8) else: 0)
  let r = rect((ui.w - bw) div 2, (ui.h - bh) div 2, bw, bh)
  overlayNow(rect(r.x - 2, r.y - 2, r.w + 4, r.h + 4), proc () =
    fill(r, th.face)
    box(r, th.frame)
    box(inset(r, 1), th.light)
    var tb = rect(r.x + 2, r.y + 2, r.w - 4, FontH + dp(5))
    fill(tb, th.select)
    text(tb.x + dp(5), tb.y + (tb.h - FontH) div 2, (if ui.title.len > 0: ui.title else: "Working"),
         th.selectText, true)
    if picH > 0:
      # (the picture, fitted, in a sunken frame; what follows goes below it)
      let pr = rect(r.x + dp(10), tb.y + tb.h + dp(6), r.w - dp(20), picH)
      fill(pr, th.shadow)
      let k = min((pr.w - 4) / pic.w, (pr.h - 4) / pic.h)
      let w = max(1, int(pic.w.float * k))
      let h = max(1, int(pic.h.float * k))
      drawBitmap(rect(pr.x + (pr.w - w) div 2, pr.y + (pr.h - h) div 2, w, h), pic)
      box(pr, th.shadow)
      tb.y += picH + dp(8)
    let glyph = if (elapsed div 600) mod 2 == 0: "\u{10F04C}" else: "\u{10F04D}"
    image(r.x + dp(12), tb.y + tb.h + dp(10), glyphIcon(glyph, th.text, dp(32)))
    let tx = r.x + dp(54)
    var what = if busyLabel.len > 0: busyLabel else: "Working"
    if not what.endsWith("..."): what.add "..."
    text(tx, tb.y + tb.h + dp(8), what, th.text)
    text(tx, tb.y + tb.h + dp(8) + FontH, $(elapsed div 1000) & " s", th.shadow)
    # the bar: filled to what is done, or blocks going along
    let bar = rect(tx, tb.y + tb.h + dp(12) + 2 * FontH, r.x + r.w - dp(12) - tx, dp(14))
    fill(bar, th.window)
    box(bar, th.shadow)
    let inner = inset(bar, 2)
    let blk = dp(8)
    if busyFraction >= 0:
      let n = int(float(inner.w) * clamp(busyFraction, 0.0, 1.0)) div (blk + 2)
      for k in 0 ..< n: fill(rect(inner.x + k * (blk + 2), inner.y, blk, inner.h), th.select)
    else:
      let span = 5
      let total = inner.w div (blk + 2)
      let at = (elapsed div 90) mod max(1, total + span)
      for k in at - span .. at:
        if k >= 0 and k < total: fill(rect(inner.x + k * (blk + 2), inner.y, blk, inner.h), th.select)
    # Cancel
    if busyCancelDepth > 0:
      let cw = dp(76)
      let cb = rect(r.x + r.w - cw - dp(12), r.y + r.h - CtrlH - dp(8), cw, CtrlH)
      fill(cb, th.face)
      box(cb, th.frame)
      hline(cb.x + 1, cb.y + 1, cb.w - 2, th.light)
      vline(cb.x + 1, cb.y + 1, cb.h - 2, th.light)
      hline(cb.x + 1, cb.y + cb.h - 2, cb.w - 2, th.shadow)
      vline(cb.x + cb.w - 2, cb.y + 1, cb.h - 2, th.shadow)
      text(cb.x + (cb.w - textWidth("Cancel")) div 2, cb.y + (cb.h - FontH) div 2, "Cancel", th.text)
      text(r.x + dp(12), cb.y + (cb.h - FontH) div 2, "Esc stops it", th.shadow)
      busyCancelRect = cb
    else:
      busyCancelRect = rect(0, 0, 0, 0))

proc smokeBusy()

proc busyTickNow() =
  ## (`busyTick`: the events read now and then; the box drawn once the
  ## work has gone on a moment)
  let t = getTicks()
  if t - busyLastPump < 25: return
  busyLastPump = t
  smokeBusy()
  # (the box is up once it was drawn in this frame's work)
  busyPump(boxShown = busyLastDraw > 0 and busyLastDraw >= ui.now)
  let since = t - ui.now
  if since < 250 or ui.paused or not ui.running: return
  if busyBoxShows == bbNever or (busyBoxShows == bbNamed and busyDepth == 0): return
  if t - busyLastDraw < 90: return
  busyLastDraw = t
  drawBusyBox(since)

proc themeFromEnv*()
  ## `RETRO_THEME` (a built-in theme's name, "OLED Black", or its number)
  ## overrides the colors chosen: for tests and screenshots.

var windowIcon*: seq[uint32]
  ## The window's picture on a desktop (its taskbar button, its title bar),
  ## set before `startApp`: `windowIconFromPng` makes it from an app icon.
  ## Empty: the desktop's own.

type CaptionAlign* = enum
  ## Where the title is in a title bar the app draws (`captionAlign`).
  caCenter     ## in the middle, as 3.1 has it
  caLeft       ## at the left, after the control-menu box (and the icon)

var
  windowIconLater*: tuple[png: string; read: proc (png: string; sizes: openArray[int]): seq[uint32] {.nimcall.}]
    ## (0.99.59) The app's icon where no window takes one from the program -- Windows' and a Mac's come with the
    ## program, a phone and a page have none --: made when a title bar shows it (`captionIcon`), not at each start.
  captionIcon* = false
    ## The title bar the app draws (the 3.1 frame's, a phone's) shows the
    ## app's icon (`windowIcon`, `app`'s `icon`) before the title.
  captionAlign* = caCenter
    ## Where its title is.
  captionStyle*: TextStyle
    ## The title's style (the default: the UI's bold). A larger one makes
    ## the bar taller.

proc captionTitleStyle*(): TextStyle =
  ## The style the title bar's title is drawn in.
  if captionStyle == TextStyle(): style(bold = true) else: captionStyle

const retroWithout* {.strdefine.} = ""
  ## (0.99.46) The parts of the kit a build leaves out, by module name with commas:
  ## `-d:retroWithout=markdown,mermaid` -- of `import retroui`, and where one part calls another (a
  ## web page's `.md` link, Markdown's diagrams). What an app never calls the linker leaves out by
  ## itself; `retrokit small app.nim --why` says what each part adds and which can go.

func leftOut*(part: string): bool =
  ## (0.99.46) True when `-d:retroWithout` names `part`: for `when leftOut("mermaid"): ...`.
  for p in retroWithout.split(','):
    if cmpIgnoreStyle(p.strip, part) == 0: return true

const retroFrame* {.strdefine.} = "system"
  ## The window's frame on desktops, chosen when the app is built:
  ## `-d:retroFrame=classic` draws Windows 3.1's (`setClassicFrame`),
  ## `unified` puts the app's own bar in the title bar's place (`wfUnified`),
  ## "system" (the default) keeps the system's own. RETRO_FRAME=classic,
  ## unified or system, when the app starts, wins over it.

type WindowFrame* = enum
  ## The frame a desktop app's window opens with (`app`'s `frame`).
  wfAsBuilt = "as built"   ## the one `-d:retroFrame` built in: the system's,
                           ## unless it says classic
  wfSystem = "system"      ## the system's own
  wfClassic = "classic"    ## Windows 3.1's, drawn by the app
  wfUnified = "unified"    ## (0.99.47) the app's own top bar in the title bar's place, the
                           ## window's buttons on it: a Mac's unified title bar (full-size
                           ## content view), Windows' extended title bar, Linux's client-side
                           ## decorations. `unifiedOn` says on which of the three

type DesktopSystem* = enum
  ## (0.99.47) The desktops `unifiedOn` tells apart.
  dsMacos = "macos", dsWindows = "windows", dsLinux = "linux"   ## (the BSDs with Linux)

var unifiedOn* = {dsMacos, dsWindows, dsLinux}
  ## (0.99.47) Where `wfUnified` is done: every desktop, unless the app says fewer
  ## (`app(..., frame = wfUnified, unifiedOn = {dsMacos, dsWindows})`); the others keep the
  ## system's title bar.

const FrameDesignBorder = 5
  ## The 3.1 frame's sizing border at 100%: a black line, the gray band, a
  ## black line.

var
  frameWanted = retroFrame == "classic"   # (asked for; drawn when it can be)
  captionEnv = false                       # RETRO_CAPTION=1: the phones' title bar
  unifiedWanted = retroFrame == "unified"  # (0.99.47)
  noSystemFrame = false                    # (a system whose windows have none: GNOME's Wayland)
  ownTitle = false                         # (unified, and no bar of the app's at the top: the kit's)
  titleBars: tuple[frame, h: int; atStart, atEnd: bool; ink: Color]   # (the bars at the window's top this frame)

var userFrameChoice* = true
  ## The user may choose the window's frame in every app -- the system's, or
  ## Windows 3.1's -- and the choice is kept for the app's next start
  ## (`appIdent`): with the 3.1 frame, in its control menu; with the
  ## system's, in its menu where it takes an item (Windows' system menu:
  ## the title bar's icon, Alt+Space; macOS: the menu bar's Window menu,
  ## checked while the 3.1 frame is on); and in `appearanceSettings` (on
  ## X11 and Wayland, whose window managers keep their menus to themselves,
  ## the way back to the 3.1 frame). False (set before `startApp`): the
  ## app's frame only.

var appIdent* = ""
  ## The app's name for what the toolkit keeps for it -- the frame the user
  ## chose, the log of faults, the GPU's start that failed -- set before
  ## `startApp` (the `app` template's `id`); "": the window's title without
  ## a version at its end.

var reportedVersion* = ""
  ## The app's version, for what is sent of a fault (the "stopped" screen,
  ## Report a Problem). Set it before `startApp`: `aboutBox` sets it too,
  ## but the "stopped" screen comes before any About box is drawn.

proc appArguments*(): seq[string] =
  ## The words after the program's name on its command line (a desktop's
  ## "open with", a file dropped on its icon, Termux): none in an Android or
  ## iOS app and in a web page, which have no command line -- there Nim's
  ## `paramCount` and `commandLineParams` raise. Use this in an app's code.
  when androidApp or defined(ios) or defined(wasm):
    result = @[]
  else:
    let words = try: commandLineParams() except OSError: @[]
    when defined(windows):
      # (0.99.12: started by Windows for a toast's button -- its COM activator --: not the app's words)
      for a in words:
        if a notin ["-ToastActivated", "-Embedding", "/Embedding"]: result.add a
    else: result = words

const frameMenuLabel = "Windows 3.1 &Frame"   ## (the item in the system's menu)

proc appBaseName(title: string): string =
  ## The app's name without its version ("Retro Mail 1.0.3": "Retro Mail").
  result = title
  let sp = result.rfind(' ')
  if sp > 0 and sp + 1 < result.len and result[sp + 1] in Digits: result = result[0 ..< sp]

proc keptFramePath(): string =
  if appIdent.len == 0: return ""
  try: dataDir(appIdent) / "window.ini" except CatchableError: ""

proc keptWindowLine(key: string): string =
  ## (a line of the app's window.ini: "frame", "maximized")
  let p = keptFramePath()
  if p.len == 0: return ""
  try:
    for line in readFile(p).splitLines:
      if line.startsWith(key & "="): return line[key.len + 1 .. ^1].strip
  except CatchableError: discard

proc keepWindowLine(key, value: string) =
  ## (a line of the app's window.ini changed, the others kept; "" takes it out)
  let p = keptFramePath()
  if p.len == 0: return
  try:
    var lines: seq[string]
    if fileExists(p):
      for line in readFile(p).splitLines:
        if line.len > 0 and not line.startsWith(key & "="): lines.add line
    elif value.len == 0: return
    if value.len > 0: lines.add key & "=" & value
    createDir(p.parentDir)
    writeFile(p, (if lines.len > 0: lines.join("\n") & "\n" else: ""))
  except CatchableError: discard

proc keptFrame*(): string =
  ## The frame the user chose for this app (`chooseClassicFrame`):
  ## "classic", "unified", "system", or "" (none chosen yet).
  keptWindowLine("frame")

var windowPlaceKept* = true
  ## The app's window opens where the user left it the last time, as big (unless the app asks
  ## for another size now: a change to its code wins), and maximized if it was: Windows, macOS,
  ## X11, SDL. (Wayland's compositor and GTK place windows themselves; a phone's app fills the
  ## screen.) False, set before `startApp`: where the system puts it, as big as the app asks.

var maxKept = false                 ## (the window was maximized, as window.ini says)

proc canClassicFrame*(): bool =
  ## The 3.1 frame can be drawn here: a desktop whose windows can do without
  ## the system's frame -- Windows, macOS, X11 (Linux, the BSDs, Wayland
  ## desktops through XWayland), and the GTK 4, SDL and Siwin drivers
  ## (Wayland's own windows too) -- not the phones.
  not (androidApp or defined(ios)) and canDrawFrame()

var unifiedButtonsRoom*: proc (): tuple[left, right: int] {.nimcall.}
  ## (0.99.47, `retroui/widgets`': the room of the window's buttons where the kit draws them)

proc showFrameMenuItem() =
  ## (the item in the system's menu, checked while the 3.1 frame is on)
  if userFrameChoice and canClassicFrame(): setFrameMenuItem(frameMenuLabel, ui.ownFrame)

proc inWindow*(): bool

proc desktopHere(): DesktopSystem =
  when defined(macosx): dsMacos elif defined(windows): dsWindows else: dsLinux

proc canUnifiedTitleBar*(): bool =
  ## (0.99.47) The app's own bar can be in the title bar's place here (`wfUnified`): a desktop
  ## `unifiedOn` names, its driver able to -- Windows, macOS, X11, Wayland, GTK 4.
  not (androidApp or defined(ios) or defined(wasm)) and desktopHere() in unifiedOn and canUnifyTitle()

proc windowFrame*(): WindowFrame =
  ## (0.99.47) The frame the window has now: `wfSystem`, `wfClassic` or `wfUnified`.
  if ui.unified: wfUnified elif ui.ownFrame: wfClassic else: wfSystem

proc frameWhereNone() =
  ## (a system whose windows have no frame of its own -- Wayland where the compositor draws none,
  ## GNOME's: one the app draws, else the window could not be moved, sized or closed -- 3.1's in
  ## its look, 0.99.47 a title bar of the look's in the newer ones; it follows the look)
  noSystemFrame = setSystemFrame(false)
  ui.unified = noSystemFrame and uiLook != lookClassic and canUnifiedTitleBar()
  ui.ownFrame = noSystemFrame and not ui.unified
  ui.ownCaption = androidApp or defined(ios) or captionEnv or ui.ownFrame

proc setWindowFrame*(f: WindowFrame) =
  ## (0.99.47) The window's frame: the system's own (`wfSystem`), Windows 3.1's (`wfClassic`), or
  ## the app's own top bar in the title bar's place (`wfUnified`). Before `startApp` it is how the
  ## window opens, after it the window changes. Where one cannot be, the system's stays.
  ## (`chooseWindowFrame`: as the user picks it, kept.)
  let f = if f == wfAsBuilt: (if retroFrame == "classic": wfClassic elif retroFrame == "unified": wfUnified
                              else: wfSystem) else: f
  frameWanted = f == wfClassic
  unifiedWanted = f == wfUnified
  if not ui.running: return
  let was = windowFrame()
  if f == was and not noSystemFrame and (f != wfUnified or canUnifiedTitleBar()): return
  noSystemFrame = false
  var (own, uni) = (false, false)
  if ui.unified and systemKeepsBorders(): unifyTitle(false)
  if f == wfUnified and canUnifiedTitleBar():
    if ui.ownFrame and systemKeepsBorders(): setSystemFrame(true)
    uni = unifyTitle(true)
  elif f == wfClassic and canClassicFrame(): own = setSystemFrame(false)
  let back = not uni and not own and (ui.ownFrame or ui.unified) and canClassicFrame()
  ui.unified = uni
  ui.ownFrame = own
  # (a window that cannot have the system's frame back keeps one the app draws)
  if back and not setSystemFrame(true): frameWhereNone()
  if windowFrame() != was:
    ownTitle = false
    ui.ownCaption = androidApp or defined(ios) or captionEnv or ui.ownFrame
    ui.force = true
    showFrameMenuItem()

proc chooseWindowFrame*(f: WindowFrame) =
  ## (0.99.47) The frame the user chose (`setWindowFrame`), kept for the app's next start.
  setWindowFrame(f)
  if userFrameChoice: keepWindowLine("frame", $(if f == wfAsBuilt: windowFrame() else: f))

proc setUnifiedTitleBar*(on: bool) =
  ## (0.99.47) The app's own top bar in the title bar's place, with the window's buttons on it
  ## (true), or the system's title bar (false): `setWindowFrame` with `wfUnified` or `wfSystem`.
  ## Off unless the app -- or its user, in the Appearance settings and the bar's own menu -- turns
  ## it on. Where the system cannot (`canUnifiedTitleBar`), the system's title bar stays.
  setWindowFrame(if on: wfUnified else: wfSystem)

proc unifiedTitleBar*(): bool = ui.unified
  ## (0.99.47) The app's own bar is in the title bar's place now (`wfUnified`).

proc inTitlePlace*(y: int): bool =
  ## (0.99.47) A bar that starts at `y` is in the title bar's place now (`wfUnified`): it is
  ## `titleStripLeast` high at least, and leaves the window's buttons their room (`titleBarRoom`).
  ui.unified and ui.captionH == 0 and y <= ui.safe.top and not inWindow()

proc titleBarRoom*(bar: Rect; ink = Color()): tuple[left, right: int] {.discardable.} =
  ## (0.99.47) `bar`, one of the app's at the window's top, is its title bar where the frame is
  ## `wfUnified`: how much of its start and its end the window's buttons take -- nothing else, else
  ## none. The kit's bars (`menubar`, `toolbar`, `navBar`, `appBar`) ask by themselves; one the app
  ## draws does it each frame. What is left empty on it moves the window; a double click there
  ## maximizes it. `ink`: the color of words on it, the window's buttons' too.
  if not ui.unified or inWindow() or bar.y > ui.safe.top + ui.captionH + 1: return
  if titleBars.frame != ui.frameNo: titleBars = (ui.frameNo, 0, false, false, Color())
  titleBars.h = max(titleBars.h, bar.y + bar.h - ui.safe.top - ui.captionH)
  if bar.x <= 1: titleBars.atStart = true
  let atEnd = bar.x + bar.w >= ui.w - 1
  if atEnd: titleBars.atEnd = true
  if ink.a != 0 and (atEnd or titleBars.ink.a == 0): titleBars.ink = ink
  if ui.captionH > 0: return                 # (under the kit's own, until the next frame)
  result.left = clamp(ui.titleL - bar.x, 0, bar.w)
  result.right = clamp(bar.x + bar.w - (ui.w - ui.titleR), 0, bar.w)

proc titleBarInk*(): Color =
  ## (0.99.47) The color of words on the bar in the title bar's place this frame, as it said it
  ## (`titleBarRoom`); none (alpha 0) where the kit draws the title bar.
  if titleBars.frame == ui.frameNo and ui.captionH == 0: titleBars.ink else: Color()

proc titleStripLeast*(): int =
  ## (0.99.47) The least height of a bar the window's buttons lie on: 3.1's look a menu bar's, the
  ## newer ones 32.
  if uiLook == lookClassic: MenuH else: max(dp(32), FontH + dp(14))

proc unifiedFrameEnds*() =
  ## (0.99.47, the kit's) A frame of a unified window ends: whether bars of the app's cover the
  ## buttons' places (else the kit draws a plain title bar from the next frame on).
  if not ui.unified: return
  let seen = titleBars.frame == ui.frameNo
  let covered = seen and (titleBars.atStart and titleBars.atEnd or
    (ui.titleL > 0 or ui.titleR > 0) and (ui.titleL == 0 or titleBars.atStart) and (ui.titleR == 0 or titleBars.atEnd))
  if covered == ownTitle:
    ownTitle = not covered
    ui.redraw = true
  if not ownTitle and seen and titleBars.h != ui.titleH and titleBars.h > 0:
    ui.titleH = titleBars.h
    ui.redraw = true

proc setClassicFrame*(on: bool) =
  ## The window's frame as Windows 3.1 drew it (true): the sizing border and
  ## the title bar with its control-menu box and its minimize, maximize and
  ## close buttons (or 3.1's two: `captionButtons`), drawn by the app in a
  ## window without the system's frame -- or
  ## the system's own frame (false). Before `startApp` it is how the window
  ## opens, after it the window changes. Where it cannot be
  ## (`canClassicFrame`), the system's frame stays. (`setWindowFrame` has the third.)
  setWindowFrame(if on: wfClassic else: wfSystem)

proc classicFrame*(): bool = ui.ownFrame
  ## The 3.1 frame is drawn now (`setClassicFrame`).

proc chooseClassicFrame*(on: bool) =
  ## The frame the user chose -- the 3.1 one (true) or the system's -- as
  ## `setClassicFrame` sets it, and kept for the app's next start (it then
  ## wins over the frame the app was built with). The control menu, the
  ## system's menu and `appearanceSettings` call it.
  chooseWindowFrame(if on: wfClassic else: wfSystem)

proc classicFrameWanted*(): bool = frameWanted
  ## The 3.1 frame was asked for (by the build, RETRO_FRAME or
  ## `setClassicFrame`), drawn or not.

var resizableWanted = true

proc setResizable*(on: bool) =
  ## The user may size and maximize the window (true, the default) or not:
  ## the frame then has no sizing border to drag, no maximize button and no
  ## size grip, and the window keeps the size the app gave it -- the 3.1
  ## frame and the system's alike. `app`'s `resizable` option sets it.
  if on == resizableWanted and ui.running: return
  resizableWanted = on
  setWindowResizable(on)
  ui.force = true

proc resizable*(): bool = resizableWanted
  ## The user may size the window (`setResizable`).

proc sizeGrip*(): Rect =
  ## Where the 3.1 frame's size grip is -- the square the size of a scroll
  ## bar's width in the bottom right corner inside the frame (the bottom
  ## left, right to left), a handle for a finger as much as for the mouse --
  ## and empty where there is none: the system's frame, a window that keeps
  ## its size, a maximized one. The status bar and the window's scroll bars
  ## leave it its corner.
  if not ui.ownFrame or not resizableWanted or ui.frameBorder <= 0: return
  rect(ui.w - ui.frameBorder - SbW, ui.h - ui.frameBorder - SbW, SbW, SbW)

var testModeOn = getEnv("RETRO_TEST") == "1"

proc setTestMode*(on = true) =
  ## (0.99.4) A test's run, or a screenshot's: nothing the user kept is read -- the look's
  ## settings (`restoreAppearance` brings back none of them), the window's place and whether it
  ## was maximized, the frame chosen -- and the window is exactly as big as asked, in the screen's
  ## pixels ($RETRO_SIZE, else `startApp`'s), the controls exactly at $RETRO_SCALE (else 100 %):
  ## its layout is the size times 100 over the scale. Call it before `startApp` (or `app`);
  ## `RETRO_TEST=1` does it from the start. 0.99.11: nothing is put in the system's own
  ## schedule either (`notifyAt` comes while the app runs, `scheduleBackgroundCheck` is false).
  testModeOn = on

proc testMode*(): bool = testModeOn
  ## (0.99.4) A test's run (`setTestMode`, `RETRO_TEST=1`).

proc kioskScreen*(): bool =
  ## (0.99.4) The app is on the screen itself, no windowing system (the screen driver: DRM/KMS or
  ## the framebuffer) -- a kiosk: the look's kept size never changes its layout there.
  when defined(kiosk): true
  elif declared(relaysBackend.useScreen): relaysBackend.useScreen()
  else: false

when androidApp:
  # (android_glue.c's; weak: a program without the Android driver has none)
  proc bgParkHere() {.importc: "uirelays_bg_registered", cdecl,
                      codegenDecl: "$1 $2$3 __attribute__((weak))".}

proc startApp*(title: string; w, h: int; theme = ui.theme; zoom = 0) =
  ## Open the window. `zoom` forces whole-pixel magnification (0 = the
  ## display's own scale).
  when androidApp:
    # (0.99.34: a process started with no window -- a background check, the boot, a tile, a service
    # started again -- waits here, its start run up to the window: what it registered is there)
    if cast[pointer](bgParkHere) != nil: bgParkHere()
  if appIdent.len == 0: appIdent = appBaseName(title)
  if getEnv("RETRO_LANG") == "pseudo": setUiLanguage("pseudo")
  # (the app's font: the system's, read now -- the app may have chosen another before it
  # started; RETRO_FONT says which: system, sans, serif, mono -- suhar, of before, is sans)
  appStarted = true
  case getEnv("RETRO_FONT")
  of "system": setUiFont(ufSystem)
  of "sans", "suhar": setUiFont(ufSans)
  of "serif": setUiFont(ufSerif)
  of "mono": setUiFont(ufMono)
  else:
    if uiFont() == ufSystem: setUiFont(ufSystem)
  ui.theme = theme
  ui.zoomWanted = zoom
  ui.active31 = true
  lettersAsked = lettersAlways()
  # (0.99.49: nothing is under the pointer until the system says where it is -- at 0, 0 the first
  # menu was lit in a window no mouse had been in)
  ui.mx = OutsideWindow
  ui.my = OutsideWindow
  ui.rawMx = OutsideWindow
  ui.rawMy = OutsideWindow
  if zoom == 0:
    let env = getEnv("RETRO_ZOOM")
    if env.len == 1 and env[0] in {'1'..'4'}: ui.zoomWanted = ord(env[0]) - ord('0')
  var w = w
  var h = h
  let size = getEnv("RETRO_SIZE")            # e.g. 400x800, to try layouts
  if 'x' in size:
    try:
      w = parseInt(size.split('x')[0])
      h = parseInt(size.split('x')[1])
    except ValueError: discard
  let sc = getEnv("RETRO_SCALE")
  if sc.len > 0:
    try: ui.uiScale = clamp(parseInt(sc), 50, 300) except ValueError: discard
  # how big controls are: RETRO_CONTROLS (touch, desktop, auto); RETRO_TOUCH=1
  # is a finger, so finger-sized controls too, on a tablet or a desktop
  let asked = sizesFromEnv()
  if asked.len > 0: ui.sizes = parseEnum[ControlSizes](asked, ui.sizes)
  # the window's frame: the 3.1 one the app draws, or the system's -- as
  # built, as the user chose it last time, as RETRO_FRAME says
  if userFrameChoice and not testModeOn:
    case keptFrame()
    of "classic": (frameWanted, unifiedWanted) = (true, false)
    of "unified": (frameWanted, unifiedWanted) = (false, true)
    of "system": (frameWanted, unifiedWanted) = (false, false)
    else: discard
  # (a window on a desktop the toolkit draws, `retrokit run --window`: the
  # 3.1 frame is what moves and sizes it there)
  if getEnv("RETRO_WINDOW") == "1": (frameWanted, unifiedWanted) = (true, false)
  case getEnv("RETRO_FRAME")
  of "classic": (frameWanted, unifiedWanted) = (true, false)
  of "unified": (frameWanted, unifiedWanted) = (false, true)
  of "system": (frameWanted, unifiedWanted) = (false, false)
  else: discard
  captionEnv = getEnv("RETRO_CAPTION") == "1"
  ui.ownFrame = frameWanted and canClassicFrame() and setSystemFrame(false)
  ui.unified = not ui.ownFrame and unifiedWanted and canUnifiedTitleBar() and unifyTitle(true)
  if not ui.ownFrame and not ui.unified and canClassicFrame() and not setSystemFrame(true):
    frameWhereNone()
  if ui.ownFrame and not testModeOn:
    # (the frame goes round the size asked for: the app's room stays as big)
    if w >= 0: w += 2 * FrameDesignBorder
    if h >= 0: h += 2 * FrameDesignBorder + MenuH + 1
  # (the system's menu offers the 3.1 frame where it takes an item)
  showFrameMenuItem()
  # (everything larger -- $RETRO_SCALE -- the window too, so it all still fits; a test's: the
  # window exactly as asked, its layout smaller)
  if ui.uiScale != 100 and not testModeOn:
    if w > 0: w = w * ui.uiScale div 100
    if h > 0: h = h * ui.uiScale div 100
  # (where the user left the window the last time: the drivers that can place one read the
  # file and write it as the window moves; $RETRO_WINDOW_STATE set by `retrokit run` -- and no
  # other app's -- wins)
  when not (androidApp or defined(ios) or defined(emscripten) or defined(wasm)):
    if windowPlaceKept and appIdent.len > 0 and not testModeOn:
      let forApp = getEnv("RETRO_WINDOW_STATE_FOR")
      if getEnv("RETRO_WINDOW_STATE").len == 0 or (forApp.len > 0 and forApp != appIdent):
        try:
          let dir = dataDir(appIdent)
          createDir(dir)
          putEnv("RETRO_WINDOW_STATE", dir / "place")
          putEnv("RETRO_WINDOW_STATE_FOR", appIdent)
        except CatchableError: discard
      maxKept = keptWindowLine("maximized") == "1"
  # (a file there while the GPU is started: a crash then is not repeated)
  # (the app's name without its version, as for the faults: an update does
  # not lose it)
  # (0.99.17: set before the window is made -- where the window brings the GPU up with it, as an
  # APK's can, Vulkan started with no folder for its pipelines: none read, none kept, every start
  # "none cached", Ramsa TV's)
  try: gpuGuardPath = dataDir(appIdent) / "gpu-starting"
  except CatchableError: discard
  # (0.99.5: the GPU's pipelines made on this device kept there -- thrown away by another version)
  try: gpuCacheFolder = cacheFolder(appIdent) / "gpu"
  except CatchableError: discard
  # (0.99.49: the glyphs the last run's pages had to make: `prepareLetters`)
  if learnLetters and getEnv("RETRO_LEARN_LETTERS") != "0":
    try:
      lettersFile = cacheFolder(appIdent) / "letters"
      if fileExists(lettersFile):
        lettersFrom(readFile(lettersFile))
        lettersKept = lettersLearnt().known
    except CatchableError: lettersFile = ""
  gpuKitVersion = RetroVersion
  if getEnv("RETRO_TOUCH_PREDICT") == "0": touchPredictOn = false
  when androidApp:
    # (0.99.26: frames paced to the display's beat while something moves -- the glue's)
    if getEnv("RETRO_FRAME_PACING") == "0": uirelaysPacing(0)
  lowLatencyStart()
  try: ownCache = cacheFolder(appIdent)
  except CatchableError: discard
  when droid: gpuSeeThroughFirst = viewsBefore()
  # (0.99.26: the GPU's device made on a thread of its own meanwhile -- the window, the fonts, the
  # first frame laid out --, where the frames will be drawn with an API that can: Vulkan)
  if gpuStartEarly != nil: gpuStartEarly()
  let l = createWindow(w * max(1, ui.zoomWanted), h * max(1, ui.zoomWanted), icon = windowIcon)
  if gpuSeeThroughFirst: madeSeeThrough()
  setWindowTitle(title)
  if maxKept and resizableWanted: maximizeWindow(true)
  # (what brings the program down written down, for the next start to tell)
  # (the app's name without its version: the log stays when it is updated)
  try: setFaultPath(dataDir(appIdent) / "faults.log")
  except CatchableError: discard
  # (the last run's start mark, then this one's)
  try:
    startMark = dataDir(appIdent) / "starting"
    prevStartMark = if fileExists(startMark): readFile(startMark).strip else: ""
  except CatchableError: startMark = ""
  markStarting()
  errorMessageWriter = writeFault
  # (a window that stops answering: what its thread is in goes to the fault log)
  startHangWatch(writeFault)
  when androidApp:
    if faultPath.len > 0: retroCrashLog(faultPath.cstring)
    # (0.99.29: a frame's work that goes on three seconds without the loop taking events -- Android
    # says "not responding" at five --: where the app's thread was, into the fault log)
    if faultPath.len > 0 and getEnv("RETRO_HANG_WATCH") != "0": retroHangWatch(0)
  case getEnv("RETRO_GPU").toLowerAscii
  of "0", "cpu": setGpuMode(gmCpu)
  of "1", "gpu": setGpuMode(gmGpu)
  of "auto": setGpuMode(gmAuto)
  else: discard
  themeFromEnv()
  ui.title = title
  when declared(atspiToolkit):
    atspiToolkit = "Retro Nim UI"
    atspiAppName = title
  ui.ownCaption = androidApp or defined(ios) or captionEnv or ui.ownFrame
  applyLayout(l)
  ui.running = true
  endHooksRan = false
  ui.prevBottom = ui.h
  markUiThread()
  busyHook = busyTickNow


var beginFrameHooks*: seq[proc () {.nimcall.}]
  ## Run in every `beginFrame` once the input is in (results of work done
  ## in the background are handed over here).

var frameHookNames: seq[tuple[hook: proc () {.nimcall.}; name: string]]

proc nameFrameHook*(hook: proc () {.nimcall.}; name: string) =
  ## (0.99.36) What a hook of `beginFrameHooks` is, for the frame report: one that takes a
  ## millisecond or more is a span of the frame's set-up by that name ("frame: set up: jobs ended,
  ## their onDone") -- Ramsa TV's "frame: set up 6.0" said nothing of what.
  for h in frameHookNames.mitems:
    if h.hook == hook:
      h.name = name
      return
  frameHookNames.add (hook, name)

proc frameHookName(hook: proc () {.nimcall.}): string =
  for h in frameHookNames:
    if h.hook == hook: return h.name
  "a part of the kit's or the app's, at the frame's start"

var endFrameHooks*: seq[proc () {.nimcall.}]
  ## Run at the start of every `endFrame` (toasts and other overlays).

endFrameHooks.add proc () =
  # (0.99.7: a finger down, a list moving -- `pageMoving` still for 150 ms after the last of it;
  # the pollers of held work and of the GPU's made-ahead in while they have some)
  if ui.mouseDown or scrollAnims.len > 0: motionAt = ui.now
  pollersNow()

var
  statT0: MonoTime
  statAvg: float                  # ms, smoothed
  statWork: float                 # (0.99.10: ... without the wait on the screen: `frameWork`)
  vblankWaited: float             # (... the screen's refresh waited for after it, ms)
  shownAt: MonoTime               # (0.99.9: the last frame shown, when)
  shownGaps: array[120, float32]  # (... the times between frames shown one after another, ms)
  shownGapN: int
  shownWanted: bool               # (... and whether it asked for the next frame at once)
  statSum, statMax: float
  statN, statPresented: int
  statAt: MonoTime
  statsOn = getEnv("RETRO_STATS") == "1"            # (`showStats`)
  statStart = getMonoTime()
  statFirst = false
  firstShownMs = -1               ## (when the first frame was shown, ms after the start)
  shownCount = 0                  ## (frames put on the screen so far)


proc showStats*(on = true) =
  ## (0.99.4) The frames' times and counts on stderr, every 2 seconds, and each frame of 250 ms
  ## or more: the code's way to $RETRO_STATS=1.
  statsOn = on

proc setPhoneCaption*(on = true) =
  ## (0.99.4) The phone's title bar on a desktop (before `startApp`): the code's way to
  ## $RETRO_CAPTION=1.
  captionEnv = on

proc setAccessTree*(on = true) =
  ## (0.99.4) The screen readers' tree made with no screen reader listening (a test of it): the
  ## code's way to $RETRO_ACCESS=1 (0.99.37: `forceAccessTree` before).
  accessForced = on

proc typing*(): bool =
  ## (0.99.38) A text box has the keys -- what is typed is its, not a shortcut's --, this frame or
  ## the one before (asked before the box is drawn): keep an app's one-letter keys (J, K, / ...)
  ## for when it is false (Jamra read `ui.takesText`).
  ui.takesText or ui.prevTakesText

proc windowDeviceSize*(): tuple[w, h: int] = (ui.devW, ui.devH)
  ## (0.99.37) The window's size in device pixels -- the screen's own, as its frames are drawn.

proc framesShown*(): int = shownCount
  ## How many frames were put on the screen so far. What the first frame
  ## can do without -- a picture of a splash box, a list read, a cache
  ## filled -- waits for `framesShown() > 0`: the window shows something
  ## sooner.

var appSpan: MonoTime                ## (the frame's span of the app's own code: the profiler)
var
  judder: array[128, float32]        # (0.99.37: the last moves' distance off the screen's pace, px)
  judderN = 0
  judderWas: tuple[area: Rect; offset: int; at: float]

proc judderStats*(): tuple[n: int; median, p95, most: float] =
  ## (0.99.37) While a page moves -- a scroll, a fling --, how far each frame's move of its biggest
  ## scrolled view was off the screen's even pace, in device pixels: its speed times how far the
  ## time between its frames was from a refresh (a frame dropped while it glides at 2 px a ms on a
  ## 60 Hz screen: 33 px). What people see as judder, where the count of late frames does not say
  ## how much. The last 128 moves: how many, their median, 95th percentile and most.
  if judderN == 0: return
  let n = min(judderN, judder.len)
  var a = newSeq[float32](n)
  for i in 0 ..< n: a[i] = judder[i]
  a.sort()
  (judderN, float(a[n div 2]), float(a[min(n - 1, n * 95 div 100)]), float(a[^1]))


proc noteJudder() =
  ## (the frame shown: its biggest scrolled view's move against the screen's pace)
  when defined(retroTiny): return
  let (area, offset) = biggestScroll()
  if area.w > 0 and area == judderWas.area and offset != judderWas.offset:
    let dt = ui.nowFine - judderWas.at
    let hz = if screenRefreshHz() > 0: screenRefreshHz() else: 60   # (not known yet: most screens')
    if dt > 0 and dt < 200:
      let v = float(abs(offset - judderWas.offset) * max(1, pxScale)) / dt
      let err = v * abs(dt - 1000 / float(hz))
      judder[judderN mod judder.len] = float32(err)
      inc judderN
      if profOn: profCount("judder (device px)", err)
      if profOn and judderN mod 16 == 0:     # (the report's line: made only while one is kept)
        let st = judderStats()
        setReportFact("judder while a page moved", formatFloat(st.median, ffDecimal, 1) & " px the median, " &
                      formatFloat(st.p95, ffDecimal, 1) & " for 95 in 100, " & formatFloat(st.most, ffDecimal, 1) &
                      " the most (each move of the scrolled page against the screen's pace: its speed times its " &
                      "frame's time off a refresh; the last " & $min(st.n, 128) & " moves)")
  judderWas = (area, offset, ui.nowFine)

var
  pace: PaceWatch
  lastShowMs = 0.0                   # (the last frame's drawing and showing)

proc watchPace(gapMs: float) {.used.} =
  if gpuMode() != gmAuto or not ui.active31: return
  if pace.phase == ppWatching and not drawnWithGpu(): return
  let hz = screenRefreshHz()
  case pace.note(gapMs, lastShowMs, 1000 / float(if hz >= 50: hz else: 60))
  of paNothing: discard
  of paTryCpu:
    cpuInstead("tried: the graphics card's frames come late, " & $int(pace.gpuMs + 0.5) & " ms each")
  of paKeepCpu:
    let both = $int(pace.cpuMs + 0.5) & " ms a frame, the graphics card's " &
               $int(pace.gpuMs + 0.5)
    cpuInstead("faster here: " & both, remember = true)
    setReportFact("who draws", "the processor, " & both & ": both tried")
  of paBackToGpu:
    gpuAgain()
    setReportFact("who draws", "the graphics card, " & $int(pace.gpuMs + 0.5) &
                  " ms a frame, the processor's " & $int(pace.cpuMs + 0.5) & ": both tried")

proc noteFrame(presented: bool) =
  when defined(nimAllocStats):
    frameAllocs = allocsNow() - allocsAtFrame
    if profOn: profCount("allocations", frameAllocs)
  when defined(nimOrcStats) and declared(GC_orcStats):   # (not under atomicArc: no cycle collector)
    # (0.99.15: what the cycle collector freed in it -- none in a frame at rest: no cycles made)
    if profOn: profCount("cyclic objects freed", GC_orcStats().freedCyclicObjects - cyclesAtFrame)
  if profOn:
    # (0.99.16: a frame late by its own work: its slowest containers named in its spans -- "page"
    # alone said nothing of which part of the page; containers timed while the profiler is on)
    let hz = screenRefreshHz()
    let turn = 1000 / float(if hz > 0: hz else: 60)     # (the report's own rate until known)
    let work = float((getMonoTime() - statT0).inMicroseconds) / 1000 -
               (if presented: screenWaitMs() + vblankWaited else: 0.0)
    if work > turn:
      for (i, ms) in slowestIdx(ui.treeNow, 3):
        if ms < 1: continue
        var name = "in the page: " & nodeName(ui.treeNow, i)
        # (0.99.17: where in its own code the time went -- between which of its parts)
        for s in ui.stretches:
          if s.node == i and s.ms >= 1:
            name.add " (its longest stretch of the app's own code " & formatFloat(s.ms, ffDecimal, 1) &
                     ", after " & (if s.after == -1: "its start" else: nodeName(ui.treeNow, s.after)) &
                     ", before " & (if s.before == -1: "its end" else: nodeName(ui.treeNow, s.before)) & ")"
        profAddSpan(name, ms)
  if typeset.facesMadeNow.len > 0:
    # (0.99.36: a font first used in it -- unpacked and read --, named as the kit's)
    # (0.99.59: taken out first: to name a font may read it again -- let go of meanwhile, a build with none of its own --,
    # which adds to the list; those are the next frame's)
    let made = move typeset.facesMadeNow
    if profOn:
      for (id, us) in made:
        if us >= 1000:
          if typeset.isSystemFallback(id):
            # (0.99.40: a letter no other font had, its font found among the system's and mapped)
            profAddSpan("text: the system's font " & typeset.fontName(id) &
                        " found for a letter, mapped and read, first used", us / 1000)
          else:
            profAddSpan("text: the font " & typeset.fontName(id) & (if typeset.isBold(id): " Bold" else: "") &
                        (if typeset.isItalic(id): " Italic" else: "") & " unpacked and read, first used", us / 1000)
  if profOn:
    # (0.99.7: what went on while it was drawn -- the report counts frames apart by it)
    profState = if ui.mouseDown: fdFinger elif pageMoving(): fdGlide
                elif frameByClock: fdAnimating else: fdRest
    # (0.99.14: its wait for the screen, apart from its own work; late by the screen's own rate)
    profScreen(if presented: screenWaitMs() + vblankWaited else: 0.0, screenRefreshHz())
    profInput(inputBefore, secondPassNow)
  profFrameEnd()
  let ms = float((getMonoTime() - statT0).inMicroseconds) / 1000
  statAvg = if statAvg == 0: ms else: statAvg * 0.9 + ms * 0.1
  let work = max(0.0, ms - (if presented: screenWaitMs() + vblankWaited else: 0.0))
  vblankWaited = 0
  statWork = if statWork == 0: work else: statWork * 0.9 + work * 0.1
  if presented:
    noteJudder()
    inc shownCount
    if firstShownMs < 0: firstShownMs = int((getMonoTime() - statStart).inMilliseconds)
    # (0.99.9: the time since the frame shown before it, when that one asked for the next at once
    # -- something moving --: `screenRefreshHz`, `frameVerdict`)
    let t = getMonoTime()
    let gap = float32((t - shownAt).inMicroseconds) / 1000
    if shownWanted and gap > 2 and gap < 1000:
      shownGaps[shownGapN mod shownGaps.len] = gap
      inc shownGapN
      when not defined(retroTiny):      # (a tiny program draws as it was built to)
        if gpuPaceWatch: watchPace(gap)
    shownAt = t
    shownWanted = ui.redraw or (ui.wakeAt > 0 and ui.wakeAt - ui.now <= 20)
  if not statsOn: return
  if ms >= 250:
    # (a frame long enough to feel: where the mouse was, the key, the
    # control with the focus when a reader's tree is kept -- RETRO_ACCESS=1)
    var foc = ""
    for n in accessTree:
      if asFocused in n.states: foc = ", the focus on " & ($n.role)[2 .. ^1] & " \"" & n.name & "\""
    stderr.writeLine "retroui: a frame of ", int(ms), " ms (the mouse at ", ui.mx, ",", ui.my,
      (if ui.key != KeyNone: ", key " & $ui.key else: ""), foc, ")"
  statSum += ms
  statMax = max(statMax, ms)
  inc statN
  if presented:
    inc statPresented
    if not statFirst:
      statFirst = true
      stderr.writeLine "retroui: first frame shown ",
        (getMonoTime() - statStart).inMilliseconds, " ms after start"
  let now = getMonoTime()
  if (now - statAt).inMilliseconds >= 2000:
    stderr.writeLine "retroui: ", statN, " frames, ", formatFloat(statSum / float(max(1, statN)),
      ffDecimal, 2), " ms average, ", formatFloat(statMax, ffDecimal, 2), " ms longest, ",
      statPresented, " shown"
    statSum = 0
    statMax = 0
    statN = 0
    statPresented = 0
    statAt = now

var
  restTrimMs* = 3000
    ## (0.99.11) Once the app has shown nothing new for this long, what is kept and not on the
    ## screen is let go of -- pictures' textures not shown, blurs, the glass material's pictures of
    ## other sizes, atlases grown past their start --, then the memory given back to the system
    ## (`onRest`). A widget at rest holds what it shows; 0: never.
  restDeepMs* = 60_000
    ## (0.99.16) What the very next frame needs before it can be shown -- the frame kept (a
    ## texture the screen's size), a scroll's rows, the atlases, the blurs' spare textures, the
    ## backend's own image -- is let go of only after this long with nothing new shown, not at
    ## `restTrimMs`: a tap three seconds after the last one made them all again in its first
    ## frame (a Maleoon's Vulkan: 10-18 ms in that frame, a tap's frames 16-25 ms apart, a page's
    ## glyphs drawn again). At or under `restTrimMs`: with it, as before 0.99.16.
  restTrimmed = true
  restDeep = true
  restHooks, restLastHooks: seq[proc () {.nimcall.}]

proc onRest*(p: proc () {.nimcall.}; last = false) =
  ## (0.99.11) `p` is called when the app rests (`restTrimMs`): a cache of the app's own lets go
  ## of what is not on the screen. `last`: after the others (the memory given back).
  if last: restLastHooks.add p else: restHooks.add p

proc trimAtRest() =
  # (0.99.25: named in the frame it runs in -- Ramsa TV's Home had a frame of 36.5 ms, 29 of them
  # in no part named)
  restDeep = restDeepMs <= restTrimMs
  profiled("rest: the kit's caches let go of"): trimDrawingAtRest(restDeep)
  if restHooks.len > 0 or restLastHooks.len > 0:
    profiled("rest: the app's own (onRest)"):
      for p in eachHook(restHooks): p()
      for p in eachHook(restLastHooks): p()

proc restAway() =
  ## (0.99.51, Qaws': the app paused, its window hidden: what it lets go of at rest let go of there too, each part
  ## once. It was left due, `restDueMs` said "in a millisecond" for as long as the app was away, and one that plays
  ## or serves meanwhile kept a core busy)
  if restTrimMs <= 0 or ui.lastPresent <= 0: return
  let since = getTicks() - ui.lastPresent
  if not restTrimmed:
    if since >= restTrimMs:
      restTrimmed = true
      trimAtRest()
  elif not restDeep and since >= restDeepMs:
    restDeep = true
    profiled("rest: the kit's caches let go of, deep"): trimDrawingAtRest(true)

proc restDueMs(): int =
  ## (how long until the rest's trim, -1 none: the loop wakes for it once -- not a frame the app
  ## asked for, `ui.wakeAt` left as it is)
  if restTrimMs <= 0 or ui.lastPresent <= 0: -1
  elif not restTrimmed: max(1, ui.lastPresent + restTrimMs + 20 - getTicks())
  elif not restDeep: max(1, ui.lastPresent + restDeepMs + 20 - getTicks())   # (0.99.16: the second stage)
  else: -1

proc soonest(a, b: int): int =
  ## (the sooner of two waits, -1 none)
  if a < 0: b elif b < 0: a else: min(a, b)

proc frameTime*(): float = statAvg
  ## How long the app's frames take from their start to the screen, in milliseconds (smoothed);
  ## RETRO_STATS=1 prints it every 2 seconds. It holds the wait on the screen: with the GPU
  ## (0.99.3 on) the swap waits for the screen's refresh, so a frame that moves reads near a
  ## refresh's time -- 16 ms at 60 Hz -- however little it did. The frame's own cost: `frameWork`.

proc frameWork*(): float = statWork
  ## (0.99.10) How long the app's frames take to build and draw, in milliseconds (smoothed): the
  ## app's code, the kit's layout and drawing (the CPU's time on the GPU's commands), without the
  ## wait on the screen (`screenWaitMs`) -- what `frameTime` read before the GPU drew. Against a
  ## frame's time at the screen's rate: `frameWork() * screenRefreshHz() / 1000` of it used. By
  ## its parts, the slowest frames with their spans: `startFrameReport`, `frameReportText`.

type FrameVerdict* = enum
  ## (0.99.9) How the frames shown one after another kept up with the screen lately.
  fvUnknown = "not known yet",   ## too few frames came one after another
  fvSmooth = "smooth",           ## one in fifty or fewer took two of the screen's turns
  fvDropping = "dropping frames",## up to one in four did
  fvSlow = "slow"                ## more did

const RefreshRates = [24, 30, 48, 50, 60, 72, 75, 90, 100, 120, 144, 165, 240]

var gapsBuf: seq[float32]   # (0.99.20: the gaps sorted into a kept list -- asked each frame)
var gapsSortedAt = 0        # (shownGapN when they were)

proc sortGaps() =
  ## (the frames' gaps sorted into `gapsBuf`, in place: no copy, no sort's room each frame. 0.99.59: with
  ## every eighth new one -- at each frame it was 35 microseconds, twice and more: 6 % of a busy window's
  ## work for a number that does not change)
  if gapsBuf.len >= 24 and shownGapN >= gapsSortedAt and shownGapN - gapsSortedAt < 8: return
  gapsSortedAt = shownGapN
  let n = min(shownGapN, shownGaps.len)
  gapsBuf.setLen(n)
  for i in 0 ..< n:
    let v = shownGaps[i]
    var j = i
    while j > 0 and gapsBuf[j - 1] > v:
      gapsBuf[j] = gapsBuf[j - 1]
      dec j
    gapsBuf[j] = v

proc screenRefreshHz*(): int =
  ## (0.99.9) The screen's refresh rate as the frames shown back to back say it -- where the system
  ## gives the screen's turns (the GPU's frames, most systems) its rate, else the pace the kit
  ## draws at --, snapped to a known rate (60, 90, 120, 144...); 0 until a few dozen frames came
  ## one after another (an animation, a scroll).
  if shownGapN < 24: return 0
  sortGaps()
  let hz = 1000 / float(gapsBuf[gapsBuf.len div 4])          # (the shorter quarter: the screen's own turn)
  var best = 1e9
  for r in RefreshRates:
    let d = abs(hz - float(r)) / float(r)
    if d <= 0.1 and d < best:
      best = d
      result = r

var
  rateSaid = 0                     # (the screen's rate as the system says it; 0 not known)
  rateAskedAt = low(int) div 2
  rateForced = -1                  # ($RETRO_SCREEN_HZ: tests, a system that says it wrong)

proc screenRateSaid(): int =
  ## (asked every two seconds at most, while something moves: the window may have gone to another screen)
  if rateForced < 0:
    rateForced = try: parseInt(getEnv("RETRO_SCREEN_HZ", "0")) except ValueError: 0
  if rateForced > 0: return rateForced
  if ui.now - rateAskedAt > 2000 or ui.now < rateAskedAt:
    rateAskedAt = ui.now
    rateSaid = if windowRelays.refreshRate != nil: windowRelays.refreshRate() else: 0
  rateSaid

proc quickTurnNow() =
  ## (as a frame begins: how long what moves waits for its next one, `quickTurn`)
  when androidApp or defined(ios) or defined(wasm) or defined(emscripten): discard
  else:
    let hz = screenRateSaid()
    let turn = 1000 / float(max(1, hz))
    # (a frame that takes most of a refresh to make would have the processor at it all the time and still miss every
    # second one: 60 a second then, evenly)
    let room = if quickTurn > 0: 0.8 else: 0.6
    quickTurn = if hz > 75 and wakeFloorMs == 0 and frameWork() < turn * room: max(1, int(turn)) else: 0

proc frameVerdict*(): FrameVerdict =
  ## (0.99.9) How the frames shown one after another lately kept up with the screen
  ## (`screenRefreshHz`): smooth, dropping some, slow.
  let hz = screenRefreshHz()
  if hz == 0: return fvUnknown
  let turn = 1000 / float(hz)
  var long = 0
  sortGaps()
  for g in gapsBuf:
    if g > turn * 1.5: inc long
  let n = gapsBuf.len
  if long * 50 <= n: fvSmooth elif long * 4 <= n: fvDropping else: fvSlow

proc firstFrameMs*(): int = firstShownMs
  ## How long after the program started its first frame was shown, in
  ## milliseconds (-1: not yet).

# ---- links from what the app shows -------------------------------------------------------------

var trustedSchemes*: seq[string] = @[]
  ## Schemes besides the web's, mail's, a phone's and a map's that `openLink` opens ("spotify",
  ## your app's own); `registerLinks` adds the app's (0.89).

const SafeSchemes = ["http", "https", "mailto", "tel", "sms", "geo", "maps"]

proc linkScheme(url: string): string =
  ## (the scheme of `url`, lower case: "" none or not one -- spaces and the controls left out)
  var clean = ""
  for c in url:
    if c > ' ' and c != '\x7F': clean.add c
  let at = clean.find(':')
  if at <= 0: return ""
  for i in 0 ..< at:
    if clean[i] notin {'a' .. 'z', 'A' .. 'Z', '0' .. '9', '+', '-', '.'}: return ""
  clean[0 ..< at].toLowerAscii

proc linkIsSafe*(url: string): bool =
  ## A link in a page, a mail, a document, a QR code -- written by someone else -- that may go to
  ## the system: the web, mail, a phone number, a message, a place on a map, or a scheme of
  ## `trustedSchemes` (0.89). Not one that runs something or reaches the computer's own: a
  ## script (javascript:, vbscript:), data:, a file or a network share (file:, smb:, \\\\server),
  ## a handler that starts a program (Windows' ms-*, search-ms:, Android's intent:...).
  let s = url.strip
  if s.startsWith("\\\\") or s.startsWith("//"): return false
  let sc = linkScheme(s)
  if sc.len == 0: return false
  sc in SafeSchemes or sc in trustedSchemes

proc openLink*(url: string): bool {.discardable.} =
  ## `openUrl` for a link the app did not write -- a page's, a mail's, a document's (0.89): only
  ## when `linkIsSafe`, else nothing (false). The kit's views follow links with it.
  if not linkIsSafe(url): return false
  openUrl(url.strip)

# ---- a smoke run: the app started for real, left alone, then driven --------------------------------
#
# RETRO_SMOKE=12: the app runs as people start it -- its own window, the
# system's driver -- and the kit measures it: the first frame's time, then
# 3 seconds untouched (the frames run and the processor's time: an app at
# rest should do next to nothing), then clicks, keys, the wheel and typing
# until 12 seconds have passed. Then it ends: exit code 0, 1 when a fault
# was caught or logged, 2 when it was busy while untouched. A line is
# written to stderr and added to $RETRO_SMOKE_OUT (also when a click closed
# the app before its time). Run it in a home of its
# own: the clicks can delete what they reach (tests/smoke/run.sh does so);
# (0.99.40) the app's data folder (`dataDir`) is one of its own beside the
# user's -- "Kaff (smoke run)" --, made anew as the run starts.
# RETRO_SMOKE_SEED=n drives it another way (other clicks, other keys);
# RETRO_SMOKE_STAY=1 keeps it running when a click asks it to end, until
# its time is up (tools/soak.sh: an hour, its memory watched). It opens no
# other program: `openUrl` and `openFile` say false.

const
  smokeSettleMs = 4000            ## (the start: a splash, the first loads)
  smokeIdleMs = 3000              ## (left alone)
  smokeIdleFrames = 10            ## (most frames while left alone: a caret blinks 6 times in
                                  ## 3 s, a monitor's graph moves once a second -- a driver
                                  ## that draws twice for each, X11's before 0.36, is caught)
  smokeIdleCpu = 1.0              ## (most processor seconds while left alone: a third of one core)

proc smokeSeed(): uint32 =
  ## ($RETRO_SMOKE_SEED, else the run of always)
  let n = (try: parseUInt(getEnv("RETRO_SMOKE_SEED", "0")) except ValueError: 0'u)
  if n == 0: 0x9E3779B9'u32 else: uint32(n and 0xFFFF_FFFF'u)

var smoke = (secs: (try: parseInt(getEnv("RETRO_SMOKE", "0")) except ValueError: 0),
             start: getMonoTime(), idleFrom: MonoTime(), idleCpu0: 0.0,
             idleFrames: 0, idleShown: 0, idleCpu: 0.0, phase: 0, events: 0,
             seed: smokeSeed(), frames: 0, shown: -1, pressed: false, causes: "")

proc smokeOn*(): bool = smoke.secs > 0
  ## A smoke run (RETRO_SMOKE) is going on.

let smokeStay = getEnv("RETRO_SMOKE_STAY") == "1"

if smoke.secs > 0:
  # (the clicks would open every file and link they reach in the system's
  # programs -- a word processor, a browser -- and those stay after the
  # app ends: a soak's hour left gigabytes of them. None is started.)
  systemRelays.openUrl = proc (url: string): bool {.nimcall.} = false
  systemRelays.openFile = proc (path: string; share: bool): bool {.nimcall.} = false
  # (0.99.40, Kaff: a data folder of its own, made anew at the run's start -- the clicks ticked and
  # deleted the notes in the user's own, and the app's settings with them)
  var smokeDataReal: proc (app: string): string {.nimcall.}
  var smokeDataMade: seq[string]
  smokeDataReal = systemRelays.dataDir
  systemRelays.dataDir = proc (app: string): string {.nimcall.} =
    let real = smokeDataReal(app)
    result = real.parentDir / (real.extractFilename & " (smoke run)")
    if result notin smokeDataMade:
      smokeDataMade.add result
      try: removeDir(result) except OSError: discard
    try: createDir(result) except OSError: discard
  ## (a long run -- tools/soak.sh: a click on Exit or the close box does
  ## not end it before its time)

when defined(windows):
  type SmokeFileTime = object
    lo, hi: uint32
  proc smokeProcessTimes(p: int; c, e, k, u: var SmokeFileTime): int32 {.
    importc: "GetProcessTimes", stdcall, winapi: "kernel32".}
  proc smokeThisProcess(): int {.importc: "GetCurrentProcess", stdcall, winapi: "kernel32".}

proc processSeconds(): float =
  ## (the processor's time this process has had, all its threads: on Windows
  ## from GetProcessTimes -- its C library's clock(), cpuTime's, is the time
  ## on the wall there)
  when defined(windows):
    var c, e, k, u: SmokeFileTime
    if smokeProcessTimes(smokeThisProcess(), c, e, k, u) == 0: return cpuTime()
    let ticks = (uint64(k.hi) shl 32 or uint64(k.lo)) + (uint64(u.hi) shl 32 or uint64(u.lo))
    float(ticks) / 1e7               # (100 ns each)
  else:
    cpuTime()

proc smokeRand(n: int): int =
  smoke.seed = smoke.seed xor (smoke.seed shl 13)
  smoke.seed = smoke.seed xor (smoke.seed shr 17)
  smoke.seed = smoke.seed xor (smoke.seed shl 5)
  int(smoke.seed mod uint32(max(1, n)))

proc smokeReport(closed = false): int =
  ## (the run's line, written; its exit code. `closed`: the app ended
  ## before the time was up -- a click reached its close box or Exit)
  when defined(retroTiny): return 0
  if smoke.phase > 2: return 0
  smoke.phase = 3
  let faults = (if faultPath.len > 0 and fileExists(faultPath):
                  (try: readFile(faultPath) except IOError: "") else: "") & ui.lastFault
  let busy = smoke.idleFrames > smokeIdleFrames or smoke.idleCpu > smokeIdleCpu
  var line = (if ui.title.len > 0: ui.title else: "the app") & ": first frame " & $firstShownMs &
             " ms; untouched 3 s: " & $smoke.idleFrames & " frames (" & $smoke.idleShown & " shown), " &
             $int(smoke.idleCpu * 1000) & " ms of processor; " & $smoke.events & " events; " &
             (if faults.len > 0: "FAULT: " & faults.strip.splitLines[0] elif busy: "BUSY while untouched"
              elif closed: "ok (it closed itself: a click on Exit or its close box)"
              else: "ok")
  if smoke.causes.len > 0: line.add "; untouched, a frame for: " & smoke.causes      # (0.99.62: who asked for it)
  if gpuTally.frames > 0:
    # (0.99.21: what the GPU was given a frame, the start's frames in it -- tools/appbench.sh)
    let n = float(gpuTally.frames)
    line.add "; GPU a frame: " & formatFloat(float(gpuTally.draws) / n, ffDecimal, 1) & " draw calls, " &
             $(gpuTally.vertices div gpuTally.frames) & " vertices, " &
             $(gpuTally.pixels div gpuTally.frames) & " pixels sent"
  stderr.writeLine "smoke: ", line
  let outFile = getEnv("RETRO_SMOKE_OUT")
  if outFile.len > 0:
    try:
      var f: File
      if open(f, outFile, fmAppend):
        f.writeLine line
        f.close()
    except IOError, OSError: discard
  result = if faults.len > 0: 1 elif busy: 2 else: 0

proc smokeFinish() =
  quit(smokeReport())

when compileOption("threads"):
  import std/atomics
  var smokeAlive: Atomic[int64]       # (ms into the run of the last frame or busy tick)
  proc smokeWatch() {.thread.} =
    ## (a run whose program stopped answering -- a call that never comes back: a pipe read, a
    ## lock -- ended past its time with a line that says so, not killed from outside unseen)
    {.cast(gcsafe).}:
      while true:
        os.sleep(5000)
        let now = int((getMonoTime() - smoke.start).inMilliseconds)
        let quiet = now - smokeAlive.load
        if now > smoke.secs * 1000 + 75_000 and quiet > 60_000:
          try: stderr.writeLine "smoke: no frame for " & $(quiet div 1000) & " s, past its time: stuck " &
                                "in a call that does not come back"
          except IOError: discard
          quit(4)
  var smokeWatcher: Thread[void]
  when not defined(retroTiny):       # (no test runs of a tiny program)
    if smoke.secs > 0: discard startThread(smokeWatcher, smokeWatch)

proc smokeAliveNow() {.inline.} =
  when compileOption("threads"):
    smokeAlive.store(int64((getMonoTime() - smoke.start).inMilliseconds))

var smokeBusyNoted = false

proc smokeBusy() =
  ## (a smoke run whose time is up while long work goes on -- a copy of a big folder, a search
  ## through the disk: the work told to stop, as Cancel does; still at it a minute on, the run
  ## ends here, its line saying so)
  when defined(retroTiny): return
  if smoke.secs <= 0: return
  smokeAliveNow()                     # (long work: the program is not stuck)
  let over = int((getMonoTime() - smoke.start).inMilliseconds) - smoke.secs * 1000
  if over < 0: return
  if busyCancelDepth > 0: busyCancelAsked = true
  if over > 60_000 and not smokeBusyNoted:
    smokeBusyNoted = true
    stderr.writeLine "smoke: still busy a minute after its time: ", (if busyLabel.len > 0: busyLabel else: "work"),
                     (if busyCancelDepth > 0: " (told to stop)" else: " (that cannot be stopped)")
    discard smokeReport()
    quit(2)

proc smokeEvent(): Event =
  ## (something a person does: a move, a press or a let-go, the wheel, a key, a letter)
  when defined(retroTiny): return Event()
  let x = smokeRand(max(1, ui.w))
  let y = smokeRand(max(1, ui.h))
  if smoke.pressed:
    smoke.pressed = false
    return Event(kind: MouseUpEvent, x: ui.mx, y: ui.my, button: LeftButton)
  case smokeRand(10)
  of 0, 1: Event(kind: MouseMoveEvent, x: x, y: y)
  of 2, 3, 4:
    smoke.pressed = true
    Event(kind: MouseDownEvent, x: x, y: y, button: LeftButton, clicks: 1 + smokeRand(4) div 3)
  of 5: Event(kind: MouseWheelEvent, x: 0, y: smokeRand(7) - 3)
  of 6, 7:
    const keys = [KeyTab, KeyDown, KeyUp, KeyLeft, KeyRight, KeyEsc, KeySpace, KeyPageDown, KeyHome,
                  KeyEnd, KeyEnter, KeyEsc]
    Event(kind: KeyDownEvent, key: keys[smokeRand(keys.len)])
  else:
    var e = Event(kind: TextInputEvent)
    e.text[0] = char(ord('a') + smokeRand(26))
    e

proc smokeFrame() =
  ## (each frame of a smoke run: where it is, what it does now)
  when defined(retroTiny): return
  if smoke.secs <= 0: return
  inc smoke.frames
  smokeAliveNow()
  let ms = int((getMonoTime() - smoke.start).inMilliseconds)
  case smoke.phase
  of 0:
    if ms >= smokeSettleMs and firstShownMs >= 0:
      smoke.phase = 1
      smoke.idleFrom = getMonoTime()
      smoke.idleCpu0 = processSeconds()
      smoke.idleFrames = 0
      smoke.shown = -1                # (counted from the next frame: this one is shown yet)
      whyFrames = true
      wakeIn(smokeIdleMs)             # (the measure's end: an app at rest wakes nothing itself)
    else:
      wakeIn(max(1, smokeSettleMs - ms))
  of 1:
    if smoke.shown < 0: smoke.shown = shownCount
    inc smoke.idleFrames
    let idle = int((getMonoTime() - smoke.idleFrom).inMilliseconds)
    if idle >= smokeIdleMs:
      smoke.idleCpu = processSeconds() - smoke.idleCpu0
      smoke.idleShown = shownCount - smoke.shown
      dec smoke.idleFrames            # (this frame is the measure's, not the app's)
      whyFrames = false
      smoke.phase = 2
      wakeIn(15)
    else:
      if smoke.idleFrames <= 3:
        if smoke.causes.len > 0: smoke.causes.add ", "
        smoke.causes.add frameCause
      wakeIn(smokeIdleMs - idle)
  else:
    if ms >= smoke.secs * 1000: smokeFinish()
    let e = smokeEvent()
    inc smoke.events
    if e.kind == KeyDownEvent:
      discard applyEvent(e)
      discard applyEvent(Event(kind: KeyUpEvent, key: e.key))
    else:
      discard applyEvent(e)
    wakeIn(15)

proc themeFromEnv*() =
  ## `RETRO_THEME` (a built-in theme's name, "OLED Black", or its number; "light" or "dark":
  ## the look's own, `lookSchemes`) overrides the colors chosen: for tests and screenshots.
  ## `RETRO_LOOK` (classic, glass, gloss, harmony, web, lumen) the look; (0.99.44) `RETRO_ACCENT` (a
  ## hex color) the Web look's one color (`useWebAccent`), (0.99.46) or Lumen's accent.
  when defined(retroTiny): return
  case getEnv("RETRO_LOOK").toLowerAscii
  of "classic": uiLook = lookClassic
  of "glass": uiLook = lookGlass
  of "gloss": uiLook = lookGloss
  of "harmony", "flat": uiLook = lookHarmony
  of "web", "shadcn": uiLook = lookWeb
  of "lumen": uiLook = lookLumen
  else: discard
  # (0.99.44: `RETRO_ACCENT` -- "e89b3c", "#e89b3c" -- the Web look in that one color, `useWebAccent`)
  let a = getEnv("RETRO_ACCENT").strip(chars = {'#', ' '})
  if a.len == 6:
    try:
      let c = color(uint8(parseHexInt(a[0 .. 1])), uint8(parseHexInt(a[2 .. 3])), uint8(parseHexInt(a[4 .. 5])))
      if uiLook == lookLumen: useLumenAccent(c) else: useWebAccent(c)
    except ValueError: discard
  let t = getEnv("RETRO_THEME")
  if t.len == 0: return
  if cmpIgnoreCase(t, "light") == 0 or cmpIgnoreCase(t, "dark") == 0:
    let (l, d) = lookSchemes(uiLook)
    ui.theme = if cmpIgnoreCase(t, "dark") == 0: d else: l
    ui.force = true
    return
  for i, b in builtinThemes:
    if cmpIgnoreCase(b.name, t) == 0 or $i == t:
      ui.theme = b.theme
      ui.force = true

type IconStyle* = enum
  ## How pixel icons are drawn: as they are (`isPixel`), as their line twins
  ## (`isLine`: Nerd Fonts symbols in the text's color), or line icons in a
  ## dark theme -- where black outlines would not show -- and in every newer look (Glass and
  ## Lumen since 0.99.46, Gloss, Harmony and Web since 0.99.62: their systems' symbols are lines of
  ## one color, and 3.1's sixteen colors beside them read as another app's), pixels in Classic
  ## (`isAuto`, the default).
  isAuto, isPixel, isLine

var iconStyleSel = isAuto

proc setIconStyle*(s: IconStyle) =
  ## See `IconStyle`. `appearanceSettings` offers it; `storeAppearance` keeps it.
  if s != iconStyleSel:
    iconStyleSel = s
    ui.force = true

proc iconStyle*(): IconStyle = iconStyleSel
  ## The icon style chosen (see `setIconStyle`).

proc themeIsDark*(t: Theme): bool =
  ## Its windows and buttons dark (light text): Dark, OLED black.
  let l = (int(t.face.r) * 3 + int(t.face.g) * 6 + int(t.face.b)) div 10
  let w = (int(t.window.r) * 3 + int(t.window.g) * 6 + int(t.window.b)) div 10
  l < 100 and w < 100

proc applyIconStyle() =
  let on = case iconStyleSel
           of isAuto: themeIsDark(ui.theme) or glassLook()
           of isPixel: false
           of isLine: true
  setLineIcons(on, ui.theme.text)

proc frameReset() =
  ## (the input of the frame before forgotten)
  pressedUnder = false
  joinAt = 31                     # (`joinText`'s from its first each frame: each call its own, warm at once)
  ui.pressed = false
  ui.released = false
  if ui.holdNew:
    # (held, and something took that: a menu, `takeHold`)
    ui.holdNew = false
    if not ui.rpressed or ui.popup != 0: ui.holdId = Id(0)
  ui.rpressed = false
  ui.mpressed = false
  ui.navBack = false
  ui.navForward = false
  ui.menuKey = false
  ui.pressUsed = false
  ui.pressTarget.on = false
  ui.pressTargetSeen = false
  ui.mouseMoved = false
  pathNow.setLen(0)
  ui.wheel = 0
  ui.wheelX = 0
  ui.wheelPx = 0
  ui.wheelPxX = 0
  ui.wheelEnd = false
  if wheelShift:
    ui.mods.excl ShiftPressed
    wheelShift = false
  ui.pinch = 1
  if not ui.gesturing: ui.turn = 0
  ui.panDX = 0
  ui.panDY = 0
  ui.wheelUsed = false
  ui.doubleClick = false
  ui.key = KeyNone
  ui.keyUp = KeyNone
  ui.modKey = modNone
  ui.modKeyUp = modNone
  ui.keyUsed = false
  ui.mnemonic = '\0'
  if ui.altTapped and ui.popup == 0 and lettersHeld:     # (no menu bar took it: the letters go)
    lettersHeld = false
    ui.redraw = true
  ui.altTapped = false
  ui.typed.setLen(0)
  if typedHeld.len > 0:
    # (0.99.40: what a box drawn inert last frame did not take, first)
    ui.typed.add typedHeld
    typedHeld.setLen(0)
  dropFiles.setLen(0)
  globalHits.setLen(0)
  ui.closeCancelled = false

var touchFeel*: proc (kind: int) {.nimcall, gcsafe.}
  ## (a tap the user feels -- retroui/system's `haptic`, set there: 0 a tap, 1 a firm one -- a
  ## long press --, 5 a selection)

proc fingerAhead() =
  ## (0.99.26) Where a finger that scrolls a view will be as the frame is shown: a refresh ahead
  ## (8 ms at most) of where the system last said, from its way so far and the system's own times
  ## of it (`fingerAheadPx`: 0, 0 once it stops, turns, lifts). The view a finger pans leads by it
  ## (`panAxis`, `leadOf`) -- a drag, a stroke on a canvas, a slider have the finger's own place
  ## (`ui.mx`, `ui.my`).
  fingerAheadPx = (0, 0)
  fingerAheadPart = (0.0, 0.0)
  if touchPredictOn and fingerTimed and ui.fingerDown and ui.mouseDown and not ui.pressed and not ui.released:
    var hz = 0
    when androidApp: hz = int(uirelaysVsyncHz())
    var aheadUs = if hz > 0: min(8000'i64, 1_000_000'i64 div hz) else: 8000'i64
    # (0.99.28: where the system says when frames reach the glass, as far ahead as this frame will
    # take to get there -- its work lately and its wait at the screen --, two refreshes at most)
    let q = toGlassStats()
    if q.n >= 16 and hz > 0:
      aheadUs = clamp(int64(frameCostUs(50)) + int64(q.median * 1000), 1000'i64, 2_000_000'i64 div hz)
    when androidApp:
      # (0.99.29: where the system plans when this frame will be on the glass -- Android 13's frame
      # timeline --, as far ahead as that, three refreshes at most)
      let present = uirelaysPresentExpected()
      let now = getMonoTime().ticks
      if present > now and hz > 0:
        aheadUs = clamp((present - now) div 1000, 1000'i64, 3_000_000'i64 div hz)
    let p = fingerTrail.predict(getMonoTime().ticks div 1000, aheadUs)
    if p.ok:
      fingerAheadPart = (p.x - float(ui.rawMx) - ui.partX, p.y - float(ui.rawMy) - ui.partY)
      fingerAheadPx = (int(round(fingerAheadPart.x)), int(round(fingerAheadPart.y)))

proc framePacingNow*(on: bool) =
  ## (0.99.27, Android) Frames paced to the display's beat while something moves, on or off from now
  ## on (`setFramePacing`, RETRO_FRAME_PACING=0: off from the start); elsewhere nothing.
  when androidApp: uirelaysPacing(cint(ord(on)))

proc setTouchPrediction*(on: bool) =
  ## (0.99.26) A view a finger scrolls drawn where the finger will be as the frame shows (on: the
  ## default); off, where the system last said it was. $RETRO_TOUCH_PREDICT=0 too.
  touchPredictOn = on
  if not on:
    fingerAheadPx = (0, 0)
    fingerAheadPart = (0.0, 0.0)

proc snapPress() =
  ## (a finger's press on none of last frame's controls, but within reach of a small one -- grown
  ## to `TouchTarget` across the side it is small in --: moved onto its nearest point)
  ui.snapOn = false
  let p = point(ui.rawMx, ui.rawMy)
  var best = high(int)
  var at = p
  for t in ui.targets:
    if t.r.contains(p): return            # (on one: its)
    if not t.small: continue
    let nx = clamp(p.x, t.r.x, t.r.x + t.r.w - 1)
    let ny = clamp(p.y, t.r.y, t.r.y + t.r.h - 1)
    let reach = dp(TouchTarget)
    if abs(p.x - nx) > max(0, (reach - t.r.w) div 2) or abs(p.y - ny) > max(0, (reach - t.r.h) div 2):
      continue
    let d = (p.x - nx) * (p.x - nx) + (p.y - ny) * (p.y - ny)
    if d < best:
      best = d
      at = point(nx, ny)
  if best < high(int):
    ui.snapOn = true
    ui.snapX = at.x - p.x
    ui.snapY = at.y - p.y

var
  tipEscaped: uint32       # (the tip Esc put away: not shown again until another is, 0.94)
  tipWasUp: bool           # (the last frame showed a tip)

proc backTaken()

var setUpSpan: MonoTime
var motionOnBeat* = true
  ## (0.99.37, Android) A frame begun by the screen's refresh takes that refresh's time as its
  ## `ui.now`: what moves -- an animation, a fling, a spinner -- moves on the screen's own beat,
  ## each frame a refresh on from the one before, not by whenever its code happened to begin (a
  ## frame begun 3 ms late drew its motion 3 ms on: judder on an even screen). False: the clock
  ## as the frame begins, as before.

proc setMotionOnBeat*(on: bool) =
  ## (0.99.37, Android) Motion on the screen's beat, or on the clock as each frame begins
  ## (`motionOnBeat`: read it).
  motionOnBeat = on

proc motionNow(): int =
  ## (`ui.now` for a frame: the refresh it was begun by, where the system tells it -- within a
  ## refresh and a half, never back before the frame before's)
  result = getTicks()
  when androidApp:
    if motionOnBeat:
      let v = int(uirelaysVsyncLastNs() div 1_000_000)   # (CLOCK_MONOTONIC: getTicks' clock there)
      let hz = int(uirelaysVsyncHz())
      if v > 0 and hz > 0 and v <= result and result - v <= 1500 div hz and v >= ui.now:
        result = v

var fine: tuple[base, last, gap: float]   # (getTicks' clock less the system's; the frame before; how far apart they come)

proc fineClock() =
  ## (0.99.63) `ui.nowFine`: this frame's time in milliseconds and parts of one, evened out. At 144 Hz a refresh is
  ## 6.94 ms: by whole ones a page flung at 3 pixels a ms moved 18, then 21; and a computer's frame begins a little after
  ## the refresh, now more, now less. Android: the refresh's own time. Elsewhere the clock, its frames taken to be as far
  ## apart as they have been lately -- a frame that is late by half of that or more is where the clock says.
  when androidApp:
    if motionOnBeat:
      let v = uirelaysVsyncLastNs()
      if int(v div 1_000_000) == ui.now:
        ui.nowFine = float(v) / 1e6
        return
    ui.nowFine = max(ui.nowFine, float(ui.now))
  else:
    let here = float(getMonoTime().ticks) / 1e6
    if abs(here + fine.base - float(ui.now)) > 1.5:
      # (the first frame; or a clock that is not the system's: a test's goes as it says)
      fine = (float(ui.now) - here, 0.0, 0.0)
      ui.nowFine = float(ui.now)
      return
    var t = here + fine.base
    let gap = t - fine.last
    if fine.gap > 0 and abs(gap - fine.gap) < fine.gap * 0.5:
      let off = gap - fine.gap
      t = fine.last + fine.gap + off * 0.2
      fine.gap += off * 0.05
    else: fine.gap = if gap > 1 and gap < 60: gap else: 0
    fine.last = t
    ui.nowFine = max(t, ui.nowFine)

var frameGround: Color      # (0.99.43: the window color the frame began with -- its ground)
var themeSettle: int        # (0.99.43: frames still drawn whole after a scheme changed)

when defined(wasm):
  include webpage

proc frameSetup(main: bool) =
  ## (the frame started, its input in: what the input means, the layout
  ## begun; `main`: the program's own window, else one besides it)
  # (0.99.44: a system's font found on its thread for a letter: in its place now, the window drawn
  # again with the letter; frames go on while one is looked for)
  if typeset.systemLookTake(): ui.force = true
  if typeset.pageFontsTake(): ui.force = true
  if main: sizedLately()
  if typeset.systemLookBusy(): wakeIn(16)
  # A sideways wheel (a tilted one, a touch pad's fingers, macOS's Shift +
  # the wheel) is Shift + the wheel, as Windows and X11 send that: what
  # scrolls sideways with Shift + the wheel scrolls with it, on every system
  # (0.99.48: a touch pad's fingers say it in pixels: the way they go most is the way it scrolls,
  # a little of the other left out)
  if (if ui.wheelPx != 0 or ui.wheelPxX != 0: abs(ui.wheelPxX) > abs(ui.wheelPx)
      else: ui.wheelX != 0 and abs(ui.wheelX) >= abs(ui.wheel)):
    ui.wheel = -ui.wheelX
    ui.wheelPx = -ui.wheelPxX
    if ShiftPressed notin ui.mods:
      ui.mods.incl ShiftPressed
      wheelShift = true
  # (a new press: see `scrollCaught`. 0.99.52: not the same one given again to what had moved under it, as what
  # flies has: the finger that stopped a page of controls pressed the one it landed on)
  if ui.pressed and not ui.pressAgain.on: flingCaught = false
  when defined(wasm):
    if main: pageFrameBegins()
  # (Alt+Space is the window's menu: the system's own with its frame -- a
  # title bar the app draws takes it in `captionBar`)
  if ui.key == KeySpace and AltPressed in ui.mods and not ui.ownCaption and
     not (ui.unified and not systemKeepsBorders()):
    ui.key = KeyNone
  # (the 3.1 frame picked in the menu of the system's -- which Alt+Space
  # opened, so that key is not the new frame's)
  if main and userFrameChoice and frameMenuItemChosen(): chooseClassicFrame(not ui.ownFrame)
  if uiFont() != layoutFont or uiLook != layoutLook:
    if uiLook != layoutLook: useSystemSemibold(uiLook in {lookGlass, lookLumen})     # (0.99.46)
    if noSystemFrame and uiLook != layoutLook: frameWhereNone()
    layoutFont = uiFont()                  # the font changed: sizes follow it
    layoutLook = uiLook                    # (the look too: Gloss is finger-sized on Android and iOS)
    webRoomy = uiLook == lookWeb
    lumenRoomy = uiLook == lookLumen
    glassRoomy = uiLook == lookGlass
    fitMetrics()
    ui.force = true
  if main:
    statT0 = getMonoTime()
    profFrameBegin()
    setUpSpan = profBegin("frame: set up")   # (after the frame's start: a span is inside its frame)
    gpuEarlyTick()                           # (0.99.26: the early GPU thread's guard)
  ui.now = motionNow()
  if main: fineClock()
  if main and ui.wakeAt > 0: quickTurnNow()
  # (0.99.43: a frame asked for by now is this one: let go of, so a `wakeIn` in it is not lost
  # behind it -- the soonest asked is kept, and a passed one was let go of as the next frame began)
  if main and ui.wakeAt > 0 and ui.wakeAt <= ui.now: ui.wakeAt = 0
  if main and (touchedNow == int.low or ui.pressed or ui.mouseDown or ui.mouseMoved or
               ui.key != KeyNone or ui.wheel != 0 or ui.wheelX != 0 or ui.wheelPx != 0):
    touchedNow = ui.now
  if main:
    ui.dt = if ui.lastFrameAt == 0: 0.0 else: clamp(float(ui.now - ui.lastFrameAt) / 1000, 0.0, 0.25)
    ui.lastFrameAt = ui.now
  if main:
    let ta = profBegin("frame: set up: the screen readers' tree")   # (0.99.36: set-up's parts named)
    accessFrameStart()
    profEnd("frame: set up: the screen readers' tree", ta)
  mirrorW = if ui.rtl: ui.w else: 0
  # (a tooltip up and Esc: the tip goes -- the key is its, nothing else closes --, until the
  # pointer rests on another, as WCAG asks of what shows on hover, 0.94)
  if main and ui.key == KeyEsc and tipWasUp and not ui.keyUsed:
    tipEscaped = ui.prevTipKey
    tipWasUp = false
    ui.key = KeyNone
    ui.redraw = true
  # The menu key, or Shift+F10: a right click on the focused widget, so its
  # context menu opens there (lists put it on their current row)
  if (ui.key == KeyMenu or (ui.key == KeyF10 and ShiftPressed in ui.mods)) and
     ui.focus != 0 and ui.focusRect.w > 0:
    ui.key = KeyNone
    ui.menuKey = true
    ui.rpressed = true
    ui.mx = ui.focusRect.x + min(ui.focusRect.w div 2, dp(40))
    ui.my = ui.focusRect.y + min(ui.focusRect.h div 2, FontH)
  if ui.backPending:
    ui.backPending = false
    ui.closeAsked = true
    ui.byBackNow = ui.byBack
    ui.byBack = false
  else:
    ui.byBackNow = false
  if main: backTaken()
  # Touch: a finger's press just beside a small control -- a button, a box's
  # cross, a round button -- is that control's, as if it were 44 points
  # across (phones make their targets so); the rest of the gesture with it
  swap(ui.targets, ui.targetsNow)
  ui.targetsNow.setLen(0)
  swap(ui.tree, ui.treeNow)
  # (0.99.16: the containers' names of the frame before last kept aside, their room taken again by
  # this frame's -- the profiler names them each frame, and a name copied is an allocation)
  for n in ui.treeNow.mitems:
    if n.label.len > 0 and treeLabels.len < 4096: treeLabels.add move(n.label)
  ui.treeNow.setLen(0)
  ui.treeOpen.setLen(0)
  ui.treeAt.setLen(0)
  ui.treeGap.setLen(0)
  ui.stretches.setLen(0)
  ui.memoMarkN = 0               # (the marks' texts kept: written over next frame, not made again)
  ui.treeSame = ui.treeHashNow == ui.treeHash
  ui.treeHash = ui.treeHashNow
  ui.treeHashNow = 0
  if underFocused.len > 0:
    # (0.99.36: a page drawn last frame and not this one gives the keyboard back -- it kept it, and
    # the next Back only took it back: Android 16's audit, "the dialog is still open")
    var was, still = false
    for u in underLast: was = was or u.key == underFocused
    for u in underNow: still = still or u.key == underFocused
    if was and not still: underFocus("")
  swap(underLast, underNow)
  underNow.setLen(0)
  if keepers.len + keepersNow.len > 0:
    swap(keepers, keepersNow)
    keepersNow.setLen(0)
  menuKeeps = menuKeepsNow
  menuKeepsNow = false
  overNow.setLen(0)
  if ui.pressed and ui.fingerDown: snapPress()
  elif not ui.mouseDown and not ui.released: ui.snapOn = false
  if ui.snapOn:
    ui.mx = ui.rawMx + ui.snapX
    ui.my = ui.rawMy + ui.snapY
    if ui.pressed:
      ui.pressX = ui.mx
      ui.pressY = ui.my
      ui.panFrom = point(ui.mx, ui.my)
  if main: fingerAhead()
  if ui.pressed and main and not ui.pressAgain.on:
    # (0.99.3: the press is the control's drawn last -- on top -- where it went down, last frame;
    # others under it there do not take it)
    # (the layers from the top: a bar over the page, a dialog, a menu over what is under them)
    let p = point(ui.mx, ui.my)
    var w = -1                            # (a control's whole place under it: its parts first)
    var at = -1
    block search:
      for L in countdown(MaxLayers - 1, 0):
        for i in countdown(ui.tree.high, 0):
          template h: untyped = ui.tree[i]
          if not h.input or h.layer != L or not h.r.contains(p): continue
          # (a part's middle is in its whole -- a part may reach a little past it: a finger's room)
          if w >= 0 and not ui.tree[w].r.contains(point(h.r.x + h.r.w div 2, h.r.y + h.r.h div 2)):
            break search
          if h.whole: w = i
          else:
            at = i
            break search
        if w >= 0: break search
    if at < 0: at = w
    # (a part asked before the control it lies in -- "before the box's own press", a button on a
    # banner asked first -- is that control's part: the press is its, the innermost one's)
    var big = at
    while big >= 0:
      var found = -1
      for i in countdown(big - 1, 0):
        if ui.tree[i].r.contains(p) and partOf(ui.tree, i, big):
          found = i
          break
      if found < 0: break
      at = found
      big = found
    if at >= 0:
      ui.pressTarget = (ui.tree[at].id, ui.tree[at].r, true)
      # (0.99.4: what took it, and how many others under it there: `lastPress`, `showPresses`)
      var under = 0
      for h in ui.tree:
        if h.input and h.layer == ui.tree[at].layer and h.r.contains(p): inc under
      lastPress = (p, ui.tree[at].id, ui.tree[at].r, max(0, under - 1), "", ui.frameNo)
      pressSiteWanted = true
  ui.pressAgain.on = false
  # Touch: a finger that moves drags content (lists, text, panels) unless
  # the widget it pressed drags by itself (slider, scroll thumb); a finger
  # that rests half a second is a right click.
  ui.panX = 0
  ui.panY = 0
  ui.panUsed = false
  ui.panHanded = false
  if ui.pressed or not ui.mouseDown:
    ui.panOwner = 0                       # (a new gesture, or none: nobody's)
    ui.panAlong = 0
  elif ui.panOwner != 0 and ui.frameNo - ui.panOwnerSeen > 2:
    ui.panOwner = 0                       # (its scroller is no longer drawn)
  ui.lift = false
  if ui.fingerDown and ui.mouseDown and not ui.pressed:
    if not ui.panning and not ui.longFired and not ui.dragsActive and
       (abs(ui.my - ui.pressY) > dp(TouchSlop) or abs(ui.mx - ui.pressX) > dp(TouchSlop)):
      # (0.99.52, Naqra's: on a control dragged one way, it is the control's when it goes that way, else the page's)
      if ui.dragBy != 0 and ui.active == ui.dragBy and
         (abs(ui.mx - ui.pressX) > abs(ui.my - ui.pressY)) == (ui.dragWay == dwAcross):
        ui.dragsActive = true
      ui.dragBy = Id(0)
    if not ui.panning and not ui.longFired and not ui.dragsActive and
       (abs(ui.my - ui.pressY) > dp(TouchSlop) or abs(ui.mx - ui.pressX) > dp(TouchSlop)):
      ui.panning = true
      ui.active = 0
      ui.pressY = ui.panFrom.y
      ui.pressX = ui.panFrom.x
    if ui.panning:
      ui.panY = ui.pressY - ui.my
      ui.panX = ui.pressX - ui.mx
      ui.pressY = ui.my
      ui.pressX = ui.mx
      if ui.panAlong == 0 and (ui.panX != 0 or ui.panY != 0):
        ui.panAlong = if abs(ui.panX) > abs(ui.panY): 1 else: 2
    elif not ui.longFired and not ui.dragsActive and ui.dragBy == 0:
      if ui.now - ui.pressAt >= 500:
        ui.longFired = true
        ui.rpressed = true
        if touchFeel != nil: touchFeel(1)     # (felt, as a phone's long press is)
        ui.holdId = ui.active
        ui.holdNew = true
        ui.active = 0
        ui.longX = ui.mx
        ui.longY = ui.my
        ui.lifted = false
    elif ui.longFired and not ui.lifted and not ui.drag.active and
         (abs(ui.my - ui.longY) > dp(12) or abs(ui.mx - ui.longX) > dp(12)):
      # held, then moved: what was held is lifted to be dragged (its menu
      # closes); widgets that drag look at `lifted`
      ui.lifted = true
      ui.lift = true
      ui.popup = 0
      ui.menuOpen = false
  if ui.released:
    ui.panning = false
    ui.dragsActive = false
  inc ui.frameNo
  if ui.frameNo == 3:
    hangUp()                            # (past its start: a window that stops answering is told)
    when androidApp: retroHangUp()
  inc ui.gen
  ui.occN = 0
  ui.popupOpened = false
  ui.inputLayer =
    if ui.popup != 0: LayerPopup
    elif ui.dialogTop != 0: LayerDialog
    else: LayerBase
  swap(ui.tabOrder, ui.stopsBefore)        # (last frame's stops kept: `focusInControls`)
  ui.tabOrder.setLen(0)
  stopRects.setLen(0)
  stopFull.setLen(0)
  stopParent.setLen(0)
  ui.stopArea.setLen(0)
  ui.stopIndex.setLen(0)
  ui.nextTabIndex = 0
  ui.anyTabIndex = false
  ui.notFirst.setLen(0)
  inBarNow = false
  ui.areaStack.setLen(0)
  ui.areaNow = 0
  ui.menuFirst = 0
  ui.focusSeen = false
  ui.focusGrayed = false
  ui.hot = 0
  ui.dialogTopNow = 0
  ui.curDialog = 0
  ui.popupRectNow = rect(0, 0, 0, 0)
  ui.popupRect2Now = rect(0, 0, 0, 0)
  ui.overlay = ui.overlayNow
  ui.overlayLayer = ui.overlayLayerNow
  ui.overlayNow = rect(0, 0, 0, 0)
  ui.cursor = curArrow
  # a frame asked for (`wakeIn`) still comes when frames ran in between
  if ui.wakeAt <= ui.now: ui.wakeAt = 0
  # the 3.1 frame: its border is a margin all round (none while maximized),
  # its title bar and the line under it are over the bars; full screen, none
  let full = windowFullScreen()
  ui.frameBorder = if ui.ownFrame and not full and not windowMaximized() and not ui.bare:
                     dp(FrameDesignBorder) else: 0
  let fb = ui.frameBorder
  keyboardTryStep()
  ui.safe = (ui.layoutSafe.top + fb, ui.layoutSafe.left + fb,
             ui.layoutSafe.bottom + fb, ui.layoutSafe.right + fb)
  ui.bottom = ui.h - ui.safe.bottom
  ui.floatInset = 0
  ui.floatTaken = false
  # (a title in a larger style: a taller bar)
  let titleH = if captionStyle == TextStyle(): 0 else: lineHeight(captionTitleStyle()) + dp(6)
  if ui.unified:
    # (0.99.47: the app's bar in the title bar's place: where the window's buttons are on it)
    if full: (ui.titleL, ui.titleR) = (0, 0)
    else:
      if ownTitle or ui.titleH == 0: ui.titleH = max(titleStripLeast(), titleH)
      if appDrawsButtons(): (if unifiedButtonsRoom != nil: (ui.titleL, ui.titleR) = unifiedButtonsRoom())
      else:
        let z = max(1, zoomLevel())
        let sys = titleButtonsRoom(ui.titleH * z)
        (ui.titleL, ui.titleR) = ((sys.left + z - 1) div z, (sys.right + z - 1) div z)
        # (the system's stay where they are when the app is mirrored)
        if ui.rtl: swap(ui.titleL, ui.titleR)
  ui.captionH = if ui.bare: 0
                elif ui.unified: (if ownTitle and not full: ui.titleH else: 0)
                elif ui.ownFrame: (if full: 0 else: max(MenuH, titleH) + 1)
                elif ui.ownCaption and (ui.captionLeft or appNavBars and glassLook()): 0
                elif ui.ownCaption: max(if fingers(): CtrlH else: MenuH, titleH)
                else: 0
  ui.barY = ui.safe.top + ui.captionH
  ui.takesEnter = false
  ui.takesText = false
  ui.keyboard = kbText
  ui.keyboardEnter = keReturn
  ui.keyboardCaps = kcNone
  ui.nextKeyboard.set = false
  ui.editsText = false
  ui.tip.setLen(0)
  ui.keyTip.setLen(0)
  ui.idStack.setLen(0)
  ui.blockers.setLen(0)
  # (0.99.42: what floated over the content last frame covers it: what is under it -- drawn
  # before it or after -- takes no pointer, press or drag there, `beginFloating`)
  swap(floatsLast, floatsNow)
  floatsNow.setLen(0)
  for r in floatsLast: ui.blockers.add r
  inputAs = -1
  # (after the frame's state is reset: what the hooks ask for -- a wake-up,
  # a redraw -- stays)
  if main:
    if profOn:
      # (0.99.36: each timed -- one of a millisecond or more named in the frame's set-up)
      for hook in eachHook(beginFrameHooks):
        let t0 = getMonoTime()
        hook()
        let ms = float((getMonoTime() - t0).inMicroseconds) / 1000
        if ms >= 1: profAddSpan("frame: set up: " & frameHookName(hook), ms, 2)
    else:
      for hook in eachHook(beginFrameHooks): hook()
  # a press for a `fileDragSource` is this frame's or none; a drag of the
  # toolkit's that left the window with files for other programs is the
  # system's from here (`startDrag`'s `files`)
  if ui.pressed or not ui.mouseDown: outArm.on = false
  if ui.drag.active and ui.drag.files != nil and ui.mouseDown and not ui.released and
     ui.mouseMoved and not ui.fingerDown and
     (ui.mx < 0 or ui.my < 0 or ui.mx >= ui.w or ui.my >= ui.h) and canDragFilesOut():
    dragLeftWindow()
  # a drag ends when the button is let go (the targets look this frame)
  ui.dragOver = false
  if ui.drag.active and (ui.released or not ui.mouseDown):
    ui.dragDropping = true
  let tb = profBegin("frame: set up: the drawing begun")
  beginDraw(ui.w, ui.h, ui.theme.window)
  frameGround = ui.theme.window
  profEnd("frame: set up: the drawing begun", tb)
  if glossPinstripes and glossLook(): pinstripes(ui.w, ui.h)
  ui.frames.setLen(0)
  let left = ui.safe.left + Pad
  let topY = ui.safe.top + ui.captionH + Pad
  ui.contentTop = topY
  # content taller than the window scrolls (`pageY`) under the fixed bars
  let barW = pageBarW()           # (the standard bar; a thin line over it on touch, `overlayBars`)
  let y0 = topY - ui.pageY
  ui.contentRight = 0
  clippedDepth = 0
  scrollDepth = 0
  ui.frames.add LFrame(kind: lkCol, x: left - ui.pageX, y: y0, dy: ui.pageY,
                       w: max(10, ui.w - ui.safe.left - ui.safe.right - 2*Pad - barW),
                       cx: left - ui.pageX, cy: y0, bottom: y0)
  if ui.pageOn or ui.pageMaxX > 0:
    pushClip(ui.pageView)
    # (0.99.59: between two units while it moves; ended with the page's clip, `resetClip`)
    discard beginFine(scrollFine(PageIdX, ui.pageX), scrollFine(PageIdY, ui.pageY))
  if ui.fingerDown and ui.mouseDown and not ui.longFired and not ui.panning and
     not ui.dragsActive and ui.dragBy == 0:
    wakeIn(ui.pressAt + 501 - ui.now)


# ---- the scheme changed: its colors cross-fade (0.93) ----------------------------------------------

var themeFade* = 220
  ## How long the colors take to change from one scheme to another set by `fadeToTheme` -- the
  ## user's pick in the Appearance settings, the system going light or dark --, in milliseconds:
  ## they cross-fade from the old to the new, as a phone's do. 0: at once -- so too when less
  ## movement is asked (`smoothScrolling` off) and in a headless window. (`ui.theme` set by
  ## itself changes at once, as always.)

var fadeTheme: tuple[on: bool; frm, to, mixed: Theme; start: int]

proc mixTheme*(a, b: Theme; t: float): Theme =
  ## The scheme `t` (0..1) of the way from `a` to `b`, each color mixed; one left to its
  ## default in either (alpha 0) is the nearer's.
  static: doAssert sizeof(Theme) mod sizeof(Color) == 0
  const n = sizeof(Theme) div sizeof(Color)
  let t = clamp(t, 0.0, 1.0)
  let pa = cast[ptr array[n, Color]](unsafeAddr a)
  let pb = cast[ptr array[n, Color]](unsafeAddr b)
  let pr = cast[ptr array[n, Color]](addr result)
  template m(x, y: uint8): uint8 = uint8(float(x) + (float(y) - float(x)) * t + 0.5)
  for i in 0 ..< n:
    let (x, y) = (pa[i], pb[i])
    if x.a == 0 or y.a == 0: pr[i] = (if t < 0.5: x else: y)
    else: pr[i] = Color(r: m(x.r, y.r), g: m(x.g, y.g), b: m(x.b, y.b), a: m(x.a, y.a))

proc themeFading*(): bool = fadeTheme.on
  ## The colors are on their way from one scheme to another (`themeFade`).

proc fadeToTheme*(t: Theme) =
  ## Sets the scheme `t` (`ui.theme`), its colors cross-fading from those shown now over
  ## `themeFade` milliseconds, as a phone's light and dark do (0.93) -- at once when that is 0,
  ## less movement is asked or the window is headless. The kit's Appearance settings and its
  ## following of the system's light or dark use it.
  # (0.99.42: already on its way there -- `schemePair` called each frame, which compared the
  # colors of the moment with its scheme, started it again every frame: it never ended, what was
  # drawn before the app's code -- the ground under the status bar -- stayed near the old colors)
  if fadeTheme.on and fadeTheme.to == t: return
  # (not before the window shows anything: an app starting dark is dark from its first frame)
  if themeFade > 0 and smoothScrolling and not headlessFrames and t != ui.theme and ui.frameNo > 2:
    let frm = if fadeTheme.on: fadeTheme.mixed else: ui.theme
    fadeTheme = (true, frm, t, frm, ui.now)
    wakeIn(16)
  else: fadeTheme.on = false
  if t != ui.theme: ui.force = true   # (0.99.42: the whole window drawn again -- the system's bars take their colors from it)
  ui.theme = t
  ui.redraw = true

proc fadeThemeStart() =
  ## (a frame begins: a fade on its way, the colors of this moment -- the app's scheme back at
  ## the frame's end; one the app set by itself meanwhile ends it)
  if not fadeTheme.on: return
  if ui.theme != fadeTheme.to:
    fadeTheme.on = false
    return
  # (0.99.43: this frame's time -- `ui.now` is still the frame before's until `frameSetup` --; the
  # fade's next frame asked once it is set: asked here, 16 ms after the frame before, it was
  # already past and let go of, and an app at rest stood in the fade's first colors)
  let now = motionNow()
  let x = clamp((now - fadeTheme.start) / max(1, themeFade), 0.0, 1.0)
  if x >= 1:
    fadeTheme.on = false
    themeSettle = 2
    return
  fadeTheme.mixed = mixTheme(fadeTheme.frm, fadeTheme.to, x * x * (3 - 2 * x))
  ui.theme = fadeTheme.mixed

proc fadeThemeEnd() =
  ## (a frame ends: the app's scheme back -- unless the app set another in it)
  # (0.99.43: a scheme set in the frame -- `schemePair` after a choice made further down, in a sheet
  # --: the ground under the page in its window color, not the one the frame began with, and the
  # frames after it drawn whole -- the page under an open sheet kept the old colors where tiles
  # were compared --, the first at once: no frame came at rest)
  if ui.theme.window != frameGround:
    setGround(ui.theme.window)
    themeSettle = 2
  if fadeTheme.on and ui.theme == fadeTheme.mixed: ui.theme = fadeTheme.to
  if themeSettle > 0:
    dec themeSettle
    ui.force = true
    if themeSettle > 0: ui.redraw = true

var strictFrameAt, strictAppEnd: MonoTime   # (RETRO_STRICT: `busy`'s `strictOn`, `strictIo`)

const TimedAppEvery = 250
  ## (0.99.36: while timed parts are drawn alone, the app's own frame this often at least -- ms)

proc beginFrame*(): bool =
  ## Wait for input (or a timer) and start a frame. False once the app ends.
  when stackIds: frameStackTop = stackTopHere()
  if not ui.running and smokeStay and smoke.secs > 0 and smoke.phase < 3:
    ui.running = true                   # (a long smoke run: ended by its time only)
  if not ui.running:
    if not endHooksRan:
      endHooksRan = true
      guardAway()                        # (the GPU's start held: the app ends as it should)
      for hook in eachHook(endHooks): hook()
    return false
  applyIconStyle()
  frameReset()
  if not arrowFocusAsked:
    # (a TV: the remote's arrows move the focus between controls, 0.99.1)
    arrowFocusAsked = true
    when androidApp:
      if systemCall("tv.is", "") == "1":
        arrowFocus = true
        tvSafe = true
        applyLayout(getWindowLayout())
  if strictOn:
    inFrameNow = true
    strictFrameAt = getMonoTime()
  # (the device hot -- severe or worse --: the kit's work on one thread until it cools, 0.97)
  if systemRelays.heatLevel != nil: deviceHot = systemRelays.heatLevel() >= 3
  when not (androidApp or defined(ios) or defined(emscripten) or defined(wasm)):
    # (maximized or not, kept for the next start: `windowPlaceKept`)
    if windowPlaceKept and resizableWanted and windowMaximized() != maxKept:
      maxKept = not maxKept
      keepWindowLine("maximized", if maxKept: "1" else: "")
  # (0.99.36: while only the frame's timed parts want frames -- a spinner, nothing else moving,
  # no input --, they are drawn again by themselves and shown, the app's code not run: GPUI's
  # timed transformations. A whole frame now and then all the same, for what they add each time)
  # The app's own frame still four times a second at least: an app that looks at a job, a file,
  # a value another thread sets, each frame while it shows a spinner sees it as before.
  var preEvents = 0
  let appDue = getTicks() + TimedAppEvery
  while ui.running and not ui.paused and not ui.hidden and not ui.redraw and not ui.force and
        not framesHeld():
    let due = timedDue()
    if due <= 0 or due >= appDue: break
    let now = getTicks()
    let rest = restDueMs()
    if (ui.wakeAt > 0 and ui.wakeAt <= due) or (rest >= 0 and now + rest <= due): break
    if due > now:
      frameEvents = 0
      pump(due - now)
      if frameEvents > 0 or ui.redraw or polledAwake or not ui.running:
        preEvents = frameEvents
        break
      # (back before its time -- a job's end, another thread's `interruptWaitEvent` --, or a driver
      # that does not wait, a test's: the app's frame)
      if getTicks() < due: break
    if not redrawTimed(getTicks()): break
    if profOn: profCount("frames drawn by the time alone", 1)
    discard present(ui.devW, ui.devH, false)
  if passedPress(): ui.redraw = true
  let held = framesHeld()
  let busy = (ui.redraw or ui.force) and not ui.paused and not held
  let td = if ui.paused: 0 else: timedDue()   # (0.99.36: timed parts not drawn alone: a frame for them)
  let waitMs =
    if busy: 0
    elif held: 1000                       # (nothing seen: looked at again in a second)
    elif ui.wakeAt > 0 and not ui.paused:
      soonest(soonest(max(1, ui.wakeAt - getTicks()), restDueMs()), (if td > 0: max(1, td - getTicks()) else: -1))
    elif td > 0: soonest(max(1, td - getTicks()), restDueMs())
    else: restDueMs()
  ui.redraw = false
  frameEvents = 0
  frameTookOther = false
  when androidApp: uirelaysLateStart(cint(ord(lateStartOn and lateStart.now)), lateLeadNs())
  if glassPaceOn and getTicks() - ui.lastPresent < 100:
    # (0.99.45: frames coming one after another -- an animation, a finger's --, more than one
    # waiting at the window by the glass's times: this one held a refresh, its input read after it
    # -- `GlassPace`)
    let hz = paceHz()
    if hz > 0:
      let was = glassPace.verdict
      if glassPace.due(1000 / hz):
        # (0.99.49: as many refreshes as frames wait: the glass has those to show meanwhile)
        profiled("screen: a frame held, fewer waiting"):
          os.sleep(max(1, int(1000 / hz * float(glassPace.toHold) + 0.5)))
        glassPace.held(getMonoTime())
        glassPaceFact()
      elif glassPace.verdict != was: glassPaceFact()
      if glassPace.verdict != was: pacesDue = true
  aheadWhileMoving()
  profWaitBegin()
  pump(if preEvents > 0: 0 else: waitMs)
  discard passedPress()
  frameEvents += preEvents
  profWaitEnd()
  frameWorkAt = getMonoTime()
  when androidApp: frameVsyncNs = uirelaysVsyncLastNs()
  # (0.99.15: a frame no input brought, the clock's -- a timer's, a spring's --: "animating" in
  # the report, not "at rest")
  frameByClock = not busy and frameEvents == 0 and not polledAwake and ui.wakeAt > 0 and
                 getTicks() >= ui.wakeAt
  secondPassNow = busy and inputBefore and frameEvents == 0
  inputBefore = frameEvents > 0
  when defined(nimAllocStats): allocsAtFrame = allocsNow()
  when defined(nimOrcStats) and declared(GC_orcStats): cyclesAtFrame = GC_orcStats().freedCyclicObjects
  if whyFrames:
    frameCause =
      if frameEvents > 0: $frameEvents & (if frameEvents == 1: " input event" else: " input events")
      elif busy and ui.force: "drawn anew (the window, the theme)"
      elif busy: "ui.redraw = true at " & redrawSite.file & ":" & $redrawSite.line
      elif polledAwake: "a poller (idlePollers): something came from outside"
      elif waitMs >= 0 and wakeWhat.len > 0:
        wakeWhat & " at " & $wakeRect.x & "," & $wakeRect.y & " (" & $wakeRect.w & " x " & $wakeRect.h &
          ", " & wakeSite.file & ":" & $wakeSite.line & ")"
      elif waitMs >= 0 and wakeSite.file.len > 0: "wakeIn at " & wakeSite.file & ":" & $wakeSite.line
      elif waitMs >= 0: "wakeIn (asked before the inspector was shown)"
      else: "the system (the window shown, sized or put back)"
    redrawSite = ("", 0)
  if ui.rpressAgain:
    # (a right click that closed an open menu: the next one opens where it was)
    ui.rpressAgain = false
    ui.rpressed = true
  if ui.pressAgain.on:
    # (a press whose control on top was not drawn again: whichever takes it first now)
    ui.pressed = true
    if ui.pressAgain.released: ui.released = true
  ui.popupBefore = ui.popup
  # (0.99.25: the frame's setting up named -- the page's layout; begun in frameSetup)
  fadeThemeStart()
  frameSetup(true)
  if fadeTheme.on: wakeIn(16)
  if startMark.len > 0: startMarkFrame()
  if smoke.secs > 0: smokeFrame()
  profEnd("frame: set up", setUpSpan)
  appSpan = profBegin("app")
  true

proc frameWaitMs*(): int =
  ## How long until the next frame is wanted (0: at once; -1: only when
  ## something happens) -- what `beginFrame` waits for, for a loop that
  ## is not this one's: a browser page's (`webFrames`).
  if not ui.running: -2
  elif (ui.redraw or ui.force) and not ui.paused: 0
  elif ui.wakeAt > 0 and not ui.paused: soonest(max(1, ui.wakeAt - getTicks()), restDueMs())
  else: restDueMs()

when defined(wasm):
  from uirelays/drivers/web_driver import webEventsWaiting
  var webFrame: proc () {.closure.}

  proc webFrames*(frame: proc () {.closure.}) =
    ## A browser page's loop: `frame` (`beginFrame` .. `endFrame`) is run
    ## by the page (`retro_frame`) when something happened or the last
    ## frame asked for another, not in a loop of the program's.
    webFrame = frame

  proc webFrameNow(): cint {.exportc: "retro_frame", cdecl.} =
    ## (the page's: one frame; when the next is wanted, `frameWaitMs`)
    ## -3: an error nobody caught ended it (as it ends a program anywhere:
    ## its message and where it came from on stderr, the page's console)
    if webFrame == nil: return -2
    try:
      webFrame()
    except CatchableError, Defect:
      let e = getCurrentException()
      stderr.writeLine e.getStackTrace() & "Error: unhandled exception: " & e.msg & " [" & $e.name & "]"
      webFrame = nil
      return -3
    result = cint(frameWaitMs())
    # (0.99.48: an input read and kept for the next frame counts too -- the second of two keys that
    # came together waited for whatever came after it)
    if result != -2 and (hasPending or webEventsWaiting()): result = 0

else:
  template noteLink*(r: Rect; url: string) = discard
    ## (0.99.48) Words drawn at `r` are a link to `url`: a real one in a web page
    ## (`retroui/webpage`); nothing here.
  template takePageRight*() = discard
    ## (0.99.48) A right click your own code took: in a web page, the browser's menu stays shut.
  template pageFieldMenu*(chosen: string; canEdit: bool): bool = false
  template pagePaste*(): bool = false

proc cancelClose*() =
  ## Keep running although the user asked to close the window.
  ui.closeCancelled = true

proc requestClose*() =
  ## Ask to close, as the window's close button does: the next frame's
  ## `closeRequested` is true, so the app can still ask "Save changes?".
  ui.backPending = true
  ui.redraw = true

proc setWindowSize*(w, h: int): bool {.discardable.} =
  ## (0.99.62) Makes the window `w` x `h` logical pixels (`ui.w`, `ui.h`): a player as large as its film, a tool folded to its
  ## bar. `ui.w` and `ui.h` are so a frame or two later -- or the window manager's, which has the last word. False where
  ## the size is the system's to give: a phone, Wayland, a web page, a full screen.
  w > 0 and h > 0 and windowRelays.setWindowSize != nil and windowRelays.setWindowSize(w * zoom, h * zoom)

proc setTitle*(title: string) =
  ## The window's title (the title bar on phones).
  if title != ui.title:
    ui.title = title
    setWindowTitle(title)
    ui.redraw = true

proc closeRequested*(): bool =
  ## The user asked to close the window this frame; call `cancelClose` to
  ## keep the app running (to ask "Save changes?", say).
  backAskedAt = ui.frameNo
  ui.closeAsked

var backSeen: tuple[frame: int; on: bool; far: float; right: bool]   # (0.99.43: asked once a frame)

proc backGesture*(): tuple[on: bool; progress: float; fromRight: bool] =
  ## (0.99.43) Android 14 and later: the Back gesture on its way -- `on` while the finger moves in
  ## from the screen's edge, `progress` how far (0..1, the system's own curve), `fromRight` from
  ## the right edge --: the page or the sheet Back would close follows it (the kit's sheets,
  ## drawers and side menus do), showing where Back goes; let go, Back comes as ever
  ## (`backPressed`), cancelled it is off again. Elsewhere never on.
  when androidApp:
    if backSeen.frame != ui.frameNo:
      backSeen.frame = ui.frameNo
      let s = systemCall("backNow", "").split('\t')
      backSeen.on = s.len >= 3 and s[0] == "1"
      backSeen.far = if backSeen.on: (try: clamp(parseFloat(s[1]), 0.0, 1.0) except ValueError: 0.0) else: 0.0
      backSeen.right = s.len >= 3 and s[2] == "1"
    (backSeen.on, backSeen.far, backSeen.right)
  else: (false, 0.0, false)

type
  FoldPosture* = enum
    ## (0.99.44) How a foldable is held (`foldState`).
    fpNone,       ## no fold across the window: a phone, a tablet, a foldable shut or flat with none
    fpFlat,       ## open flat, its fold across the window (a line, nothing between)
    fpTabletop,   ## half open, the fold across: a laptop's way -- the top half to look at
    fpBook        ## half open, the fold down the middle: a book's way
  FoldState* = object
    ## (0.99.44) The fold of a foldable across the app's window, as the system says it.
    posture*: FoldPosture
    hinge*: Rect          ## where it is, logical pixels in the window (a fold's line: 0 wide or high)
    separating*: bool     ## it parts the window in two -- half open, or a hinge with room between

var
  foldNow: FoldState
  foldSaid = ""                    # (what the system said of it, and the pixels a logical one had then)
  foldRatio = 0.0
  foldAsked, hingeAsked, foldableAsked, holesAsked: JavaAsked
  foldEnvSeen = false
  foldEnv = ""
  hingeNow = -1.0
  hingeAskedAt = -1                # (the frame `hingeAngle` was asked in last: the sensor on; -1 off)
  foldableNow = false
  holesNow: seq[Rect]

when defined(ios):
  proc uirelaysFoldInfo(): cstring {.importc: "uirelays_fold_info", cdecl.}      # (uikit_backend.m)
  proc uirelaysCameraHoles(): cstring {.importc: "uirelays_camera_holes", cdecl.}
  proc uirelaysHingeAngle(): cdouble {.importc: "uirelays_hinge_angle", cdecl.}
  proc uirelaysFoldable(): cint {.importc: "uirelays_foldable", cdecl.}

proc numberOf(s: string): int = (try: parseInt(s) except ValueError: 0)

proc readFold(s: string; devToLogical: float): FoldState =
  ## (the system's "state\ttype\tx\ty\tw\th" in device pixels, or RETRO_FOLD's "book:X[:W[:A]]" and
  ## "tabletop:Y[:H[:A]]" in logical ones -- 1 flat, 2 half open; 1 a fold, 2 a hinge)
  if s.len == 0: return
  if s.startsWith("book:") or s.startsWith("tabletop:") or s.startsWith("flat:"):
    let p = s.split(':')
    let at = numberOf(p[1])
    let wide = if p.len > 2: numberOf(p[2]) else: 0
    case p[0]
    of "book": return FoldState(posture: fpBook, hinge: rect(at - wide div 2, 0, wide, ui.h), separating: true)
    of "tabletop": return FoldState(posture: fpTabletop, hinge: rect(0, at - wide div 2, ui.w, wide), separating: true)
    else: return FoldState(posture: fpFlat, hinge: rect(at, 0, 0, ui.h))
  let f = s.split('\t')
  if f.len < 6: return
  let state = numberOf(f[0])
  template lg(i: int): int = int(round(float(numberOf(f[i])) / devToLogical))
  let r = rect(lg(2), lg(3), lg(4), lg(5))
  let across = r.w >= r.h
  result.hinge = r
  result.separating = state == 2 or (numberOf(f[1]) == 2 and (r.w > 0 and r.h > 0))
  result.posture = if state == 2: (if across: fpTabletop else: fpBook) else: fpFlat

proc foldTried(): string =
  ## ($RETRO_FOLD's, `simulateFold`'s: the fold's part of it, before a ",")
  if not foldEnvSeen:
    foldEnvSeen = true
    foldEnv = getEnv("RETRO_FOLD")
  let k = foldEnv.find(',')
  result = if k >= 0: foldEnv[0 ..< k] else: foldEnv
  if result.startsWith("hole:"): result = ""

proc devToLogical(): float = max(0.25, float(ui.devW) / float(max(1, ui.w)))

proc foldState*(): FoldState =
  ## (0.99.44) The fold of a foldable across the window now: Android's (its window extensions:
  ## a Galaxy Z Fold's, a Pixel Fold's, a Mate's), an iPhone Duo's (0.99.56: iOS 27.1 on), or
  ## $RETRO_FOLD's to try an app's layouts on any system: "book:600" (a fold down the window 600
  ## pixels in, half open), "tabletop:400", "flat:600"; ":20" after it a hinge's width. `fpNone` and
  ## an empty `hinge` elsewhere, and on a foldable's outer screen. The kit's split views put their
  ## divider on it, its dialogs, sheets, menus and lists keep to one side of it, a video plays above it.
  if not foldEnvSeen or foldEnv.len > 0:
    let tried = foldTried()
    if tried.len > 0: return readFold(tried, 1.0)
    if foldEnv.len > 0: return
  when androidApp or defined(ios):
    if ui.w <= 0: return
    let ratio = devToLogical()
    when defined(ios):
      let said = uirelaysFoldInfo()
      if said != foldSaid.cstring or ratio != foldRatio:
        foldSaid = $said
        foldRatio = ratio
        foldNow = readFold(foldSaid, ratio)
    else:
      let asked = askJava(foldAsked, 10_000)
      if asked:
        let s = systemCall("fold.info", "")
        foldSaid = if s == "\0": "" else: s
      if asked or ratio != foldRatio:
        foldRatio = ratio
        foldNow = readFold(foldSaid, ratio)
  foldNow

proc simulateFold*(spec: string) =
  ## (0.99.44) A fold as $RETRO_FOLD says one -- "book:600", "tabletop:400:20", 0.99.56: a third
  ## number how far it is open, "book:600:20:120", and ",hole:300:0:40:40" the place of a camera --,
  ## for a test or a preview of the app's layouts on a foldable; "" none (the system's again).
  (foldEnvSeen, foldEnv) = (true, spec)
  ui.force = true

proc isFoldable*(): bool =
  ## (0.99.56) The device folds: a Galaxy Z Fold or Flip, a Pixel Fold, a Mate X, an iPhone Duo --
  ## shut too, the app on its outer screen, where `foldState` has no fold.
  if foldTried().len > 0: return true
  when androidApp:
    if not foldableNow and askJava(foldableAsked, 600_000): foldableNow = systemCall("fold.has", "") == "1"
    foldableNow
  elif defined(ios): uirelaysFoldable() != 0
  else: false

proc hingeAngle*(): float =
  ## (0.99.56) How far a foldable is open, in degrees: 0 shut, 180 flat; -1 where nothing says it
  ## (Android 11 on, by the hinge's sensor; an iPhone Duo; $RETRO_FOLD's third number). For what
  ## follows the hand -- a light, a page that turns --, asked in each frame drawn so: the sensor is on
  ## while it is asked, and each degree draws a frame. A layout goes by `foldState`, not by this.
  let tried = foldTried()
  if tried.len > 0:
    let p = tried.split(':')
    return if p.len > 3: float(numberOf(p[3])) elif p[0] == "flat": 180.0 else: 110.0
  when androidApp:
    hingeAskedAt = ui.frameNo
    if askJava(hingeAsked, 1000):
      hingeNow = (try: parseFloat(systemCall("fold.angle", "")) except ValueError: -1.0)
    hingeNow
  elif defined(ios): float(uirelaysHingeAngle())
  else: -1.0

when androidApp:
  endFrameHooks.add proc () {.nimcall.} =
    # (the hinge's sensor off once nothing drawn asks for it)
    if hingeAskedAt >= 0 and ui.frameNo - hingeAskedAt > 30:
      hingeAskedAt = -1
      hingeNow = -1
      hingeAsked = JavaAsked()
      discard systemCall("fold.angleOff", "")

proc cameraHoles*(): seq[Rect] =
  ## (0.99.56) The places of the window a camera covers, logical pixels: a cutout's (Android 9 on), an
  ## iPhone Duo's (iOS 27.1); none elsewhere. The safe margins keep a page clear of them all the way
  ## across; a page of your own that fills the screen can go beside them.
  if foldTried().len > 0 or foldEnv.len > 0:
    for part in foldEnv.split(','):
      let p = part.split(':')
      if p.len == 5 and p[0] == "hole": result.add rect(numberOf(p[1]), numberOf(p[2]), numberOf(p[3]), numberOf(p[4]))
    return
  when androidApp or defined(ios):
    if askJava(holesAsked, 10_000):
      let s = when defined(ios): $uirelaysCameraHoles() else: systemCall("fold.holes", "")
      holesNow.setLen(0)
      let k = devToLogical()
      for line in s.splitLines:
        let f = line.split('\t')
        if f.len < 4: continue
        let (x, y) = (int(float(numberOf(f[0])) / k), int(float(numberOf(f[1])) / k))
        holesNow.add rect(x, y, int(ceil(float(numberOf(f[0]) + numberOf(f[2])) / k)) - x,
                          int(ceil(float(numberOf(f[1]) + numberOf(f[3])) / k)) - y)
  holesNow

proc foldHalves*(): tuple[a, b: Rect] =
  ## (0.99.44) The window parted at a fold that parts it (`foldState().separating`): the top and
  ## the bottom half held as a laptop (`fpTabletop` -- a video's picture above, its controls
  ## below), the left and the right as a book; else the whole window and an empty one.
  let f = foldState()
  let w = rect(0, 0, ui.w, ui.h)
  if not f.separating or f.posture == fpNone: return (w, Rect())
  if f.posture == fpTabletop or f.hinge.w >= f.hinge.h:
    (rect(0, 0, ui.w, max(0, f.hinge.y)), rect(0, f.hinge.y + f.hinge.h, ui.w, max(0, ui.h - f.hinge.y - f.hinge.h)))
  else:
    (rect(0, 0, max(0, f.hinge.x), ui.h), rect(f.hinge.x + f.hinge.w, 0, max(0, ui.w - f.hinge.x - f.hinge.w), ui.h))

proc foldCrosses*(r: Rect): bool =
  ## (0.99.44) A fold that parts the window crosses `r` (`foldState`).
  let f = foldState()
  if not f.separating or f.posture == fpNone: return false
  let h = f.hinge
  if h.w <= 1: h.x > r.x and h.x < r.x + r.w and h.y < r.y + r.h and h.y + h.h > r.y
  elif h.h <= 1: h.y > r.y and h.y < r.y + r.h and h.x < r.x + r.w and h.x + h.w > r.x
  else: intersects(r, h)

proc clearOfFold*(r: Rect): Rect =
  ## (0.99.44) `r` -- a dialog's, a sheet's, a popup's place -- moved off a fold that parts the
  ## window, into the half it is most in (centered in it as it was centered), smaller if it must
  ## be; as it is where nothing parts the window.
  result = r
  if not foldCrosses(r): return
  let (a, b) = foldHalves()
  let ia = intersect(r, a)
  let ib = intersect(r, b)
  let half = if ia.w * ia.h >= ib.w * ib.h: a else: b
  result.w = min(r.w, half.w - 16)
  result.h = min(r.h, half.h - 16)
  result.x = half.x + (half.w - result.w) div 2
  result.y = half.y + (half.h - result.h) div 2

proc foldHalf*(x, y: int): Rect =
  ## (0.99.56) The half of the window the point `x`, `y` is in, a fold parting it (`foldState`); the
  ## whole window where nothing does.
  let (a, b) = foldHalves()
  if b.w <= 0 or b.h <= 0: a
  elif b.y > a.y: (if y >= foldState().hinge.y: b else: a)
  else: (if x >= foldState().hinge.x: b else: a)

proc popupRoom*(by: Rect): Rect =
  ## (0.99.56) Where a menu, a list or a card of your own that hangs from `by` may be: the window over
  ## the on-screen keyboard (`popupFoot`) and, on a foldable half open, the half `by` is in -- unless the
  ## keyboard leaves too little of that one: then the window over it.
  result = foldHalf(by.x + by.w div 2, by.y + by.h div 2)
  result.h = max(0, min(result.y + result.h, popupFoot()) - result.y)
  if result.h < dp(140) and result.y > 0: result = rect(0, 0, ui.w, popupFoot())

proc aboveFold*(r: Rect): Rect =
  ## (0.99.56) What there is of `r` above the fold of a phone held as a laptop (`fpTabletop`): the
  ## place for a video's picture, its buttons under it in `belowFold(r)`. All of `r` where no such
  ## fold crosses it, where `r` is less than two thirds of the window high -- one picture of a page that
  ## scrolls --, or too little of it is above.
  result = r
  let f = foldState()
  if f.posture != fpTabletop or r.h * 3 < ui.h * 2 or not foldCrosses(r): return
  let h = f.hinge.y - r.y
  if h * 4 >= r.h: result.h = h

proc belowFold*(r: Rect): Rect =
  ## (0.99.56) The rest of `r`, under the fold `aboveFold(r)` ends at; empty where that is all of `r`.
  if aboveFold(r).h == r.h: return rect(r.x, r.y + r.h, r.w, 0)
  let f = foldState().hinge
  rect(r.x, f.y + f.h, r.w, max(0, r.y + r.h - f.y - f.h))

proc foldColumns*(first: int): tuple[first, hinge: int] =
  ## (0.99.56) Two columns that keep to the two pages of a foldable held as a book: how wide the first is
  ## for the second to start past the fold, and the hinge between them past the row's own gap (0: none, or
  ## within it) -- `beginRowPx([c.first, c.hinge, -1])`. `first` as it was given, and 0, where no fold goes
  ## down the line now. In logical pixels. (`listDetail` and the splits do it by themselves.)
  result = (first, 0)
  if ui.frames.len == 0: return
  let f = foldState()
  if not f.separating or f.posture == fpTabletop or f.hinge.h < f.hinge.w: return
  let (x0, x1) = (top().x, top().x + top().w)
  let (a, b) = (f.hinge.x, f.hinge.x + f.hinge.w)
  if a <= x0 + dp(80) or b >= x1 - dp(80): return
  # (in a right-to-left interface the first column is the right one)
  let (near, far) = if ui.rtl: (x1 - b, x1 - a) else: (a - x0, b - x0)
  let gap = Gap
  if far - near <= gap: result.first = near - (gap - (far - near)) div 2
  else: result = (near, max(0, far - near - 2 * gap))
  # (a hinge a little wider than the gap: the second column past it all the same)
  if result.hinge == 0 and far - near > gap: result.hinge = 1

proc backPressed*(): bool =
  ## The close request of this frame is the phone's Back button (not a
  ## close button or an Exit command): apps that go back through screens
  ## or folders take it with `cancelClose` and go back.
  backAskedAt = ui.frameNo
  ui.closeAsked and ui.byBackNow

var backAsked, backGot = -2        # (the frames `backFirst` was asked in, and answered in)
var backPreviewOn, systemHasBack = false

proc setBackPreview*(on = true) =
  ## (0.99.54) On Android 14 and later a swipe back from the app's first page shows the home screen behind the
  ## app as it shrinks away, before the finger is let go, and leaves the app as Android's own apps are left: opened
  ## from its icon, in the background, paused as the Home button leaves it -- nothing after `app`'s loop runs --;
  ## opened another way (a link, a share), ended.
  ##
  ## Android wants to know ahead that nothing here would take Back. It is told so after a frame with no dialog,
  ## menu or sheet open, no page to go back to (`PageStack`), in which the app asked for neither `backPressed`,
  ## `closeRequested`, `backFirst` nor `keyHit(KeyEsc)`. So ask only where you would take it --
  ## `if page > 0 and backPressed():`, not `if backPressed(): if page > 0:` --, and not of `ui.key` itself. Off
  ## until called: Back then ends the app, as it always did. Elsewhere it does nothing.
  backPreviewOn = on
  ui.redraw = true

proc backPreview*(): bool = systemHasBack
  ## (0.99.54) Nothing in the last frame would have taken Back, and Android was told (`setBackPreview`): it shows
  ## the home screen under the next swipe.

proc tellBack() =
  ## (a frame's end: who has Back)
  let now = backPreviewOn and backAskedAt != ui.frameNo and backAsked != ui.frameNo and ui.popup == 0 and
            ui.dialogTopNow == 0 and ui.dialogTop == 0 and not ui.menuOpen and not ui.drag.active
  if now == systemHasBack: return
  systemHasBack = now
  when androidApp: discard systemCall("backTakes", if now: "0" else: "1")

proc backFirst*(want = true): bool =
  ## (0.99.49) What closes on Back and Esc -- a `paneSheet`, a sheet, a dialog, the window -- left open for
  ## something in it that goes back first: called each frame with whether it can now (`want`), true in the
  ## frame Back or Esc comes, which nothing else then sees. What is under a dialog is not asked.
  ##
  ## .. code-block:: nim
  ##   paneSheet(webOpen, "web"): story()
  ##   do:
  ##     if backFirst(webCanGoBack("web")): webGoBack("web")     # the page before, then the card closes
  ##     if paneSheetAt() >= 1: discard webView(url, key = "web")
  if want and canInput(): backAsked = ui.frameNo
  backGot == ui.frameNo and canInput()

proc backTaken() =
  ## (as a frame begins: a Back or an Esc that `backFirst` asked for in the last one, its)
  if backAsked != ui.frameNo: return             # (the frame before's: this one is not counted yet)
  if ui.closeAsked and ui.byBackNow:
    ui.closeAsked = false
    ui.byBackNow = false
  elif ui.key == KeyEsc and not ui.keyUsed: ui.key = KeyNone
  else: return
  backGot = ui.frameNo + 1
  ui.redraw = true

proc quitApp*() = ui.running = false
  ## Ends the app: `beginFrame` is false from the next frame on.

proc appRunning*(): bool = ui.running
  ## The app has not ended (`quitApp`, its window closed).


proc themeIndex*(): int =
  ## Which of `builtinThemes` is in use (-1: a theme of the app's own).
  result = -1
  for i, t in builtinThemes:
    if t.theme == ui.theme: return i

proc keptScheme*(number: int; name = ""): int =
  ## The scheme of `builtinThemes` kept as `number` and `name` (`storeAppearance` keeps both;
  ## -1: none). By its name when there is one; a number kept before 0.87, which had Matte's two
  ## schemes after Glass's, as it was then (Matte's: Glass's).
  if name.len > 0:
    for i, t in builtinThemes:
      if cmpIgnoreCase(t.name, name) == 0: return i
  result = -1
  if number < 0: return
  let n = if name.len > 0: number
          elif number in 30 .. 31: number - 2       # (Matte Light, Matte Dark: Glass's)
          elif number >= 32: number - 2             # (Gloss's: two on)
          else: number
  if n in 0 .. builtinThemes.high: result = n

proc invalidate*() =
  ## Redraw the whole window on the next frame, and run that frame now.
  ui.force = true

proc helpMode*(): bool = helpModeOn
  ## What's This? is on: the pointer has a question mark, and the next click on a control shows
  ## what it is for instead of working it (Shift+F1, `startHelpMode`; Esc ends it).

proc startHelpMode*() =
  ## Turns What's This? on (a Help menu's item, a dialog's "?" button): the next click on a
  ## control shows its `helpText` -- or its tooltip -- in a pop-up and works nothing.
  helpModeOn = true
  helpCard.on = false
  ui.redraw = true

proc noteHelp(text: string; own: bool) =
  if helpModeOn or helpPress.on or ui.key == KeyF1:
    let r = intersect(ui.lastRect, clipRect())
    if r.w > 0 and r.h > 0: helpTips.add (r, text, own)

proc helpText*(text: string) =
  ## What the widget drawn last is for, a sentence or two ("Prints the document on the printer
  ## you chose"): shown in a pop-up by What's This? (`helpMode`) and by F1 while it has the
  ## focus -- the guide's context help. A widget with only a tooltip shows its tooltip there.
  noteHelp(text, true)

proc noteTipHelp*(text: string) = noteHelp(text, false)
  ## (a tooltip offered to What's This? -- `tooltip` calls it)

proc drawTriedKeyboard() =
  ## (`simulateKeyboard`'s: plain keys, over all the app draws)
  when defined(retroTiny): return
  if keyboardTryNow <= 0 or ui.layoutSafe.bottom <= layoutFoot: return
  let r = rect(0, ui.h - ui.layoutSafe.bottom, ui.w, ui.layoutSafe.bottom)
  pushLayer(LayerTip)
  fill(r, color(206, 209, 214))
  let gap = dp(4)
  let kh = max(1, (r.h - layoutFoot - gap * 5) div 4)
  for row, n in [10, 9, 9, 3]:
    let w = max(1, (r.w - gap * 11) div 10)
    let y = r.y + gap + row * (kh + gap)
    if n == 3:
      # (its foot: a key, the space, a key)
      let side = w * 2 + gap
      roundRect(rect(r.x + gap, y, side, kh), float(dp(4)), color(172, 178, 186))
      roundRect(rect(r.x + side + gap * 2, y, max(1, r.w - 2 * side - gap * 4), kh), float(dp(4)), color(252, 252, 253))
      roundRect(rect(r.x + r.w - side - gap, y, side, kh), float(dp(4)), color(172, 178, 186))
    else:
      let x0 = r.x + (r.w - n * w - (n - 1) * gap) div 2
      for i in 0 ..< n:
        let edge = row == 2 and i in [0, n - 1]
        roundRect(rect(x0 + i * (w + gap), y, w, kh), float(dp(4)), if edge: color(172, 178, 186) else: color(252, 252, 253))
  popLayer()

proc finishHelp() =
  ## (the click or F1 that asked for help: its card; the question mark by the pointer)
  proc pick(p: Point): int =
    result = -1
    for i, h in helpTips:
      if h.r.contains(p):
        if result < 0: result = i
        else:
          let b = helpTips[result]
          if h.r.w * h.r.h < b.r.w * b.r.h or (h.r == b.r and h.own and not b.own): result = i
  if helpPress.on:
    helpPress.on = false
    helpModeOn = false
    let i = pick(point(helpPress.x, helpPress.y))
    helpCard = if i >= 0: (true, helpTips[i].text, helpTips[i].r) else: (false, "", Rect())
    ui.redraw = true
  elif ui.key == KeyF1 and not ui.keyUsed and ui.mods == {} and ui.focus != 0 and
       ui.focusRect.w > 0:
    let i = pick(point(ui.focusRect.x + ui.focusRect.w div 2, ui.focusRect.y + ui.focusRect.h div 2))
    if i >= 0:
      ui.keyUsed = true
      helpCard = (true, helpTips[i].text, helpTips[i].r)
      ui.redraw = true
  helpTips.setLen(0)
  if helpModeOn:
    # (a question mark by the pointer)
    pushLayer(LayerTip)
    let k = max(FontH + 2, dp(16))
    let q = rect(ui.mx + dp(12), ui.my + dp(14), k, k)
    fill(q, ui.theme.tip)
    box(q, ui.theme.edge)
    text(q.x + (k - textWidth("?", true)) div 2, q.y + (k - FontH) div 2, "?", ui.theme.tipText, true)
    popLayer()
  if helpCard.on:
    pushLayer(LayerTip)
    let maxW = dp(300)
    var lines: seq[string]
    for para in tr(helpCard.text).split('\n'):
      var cur = ""
      for word in para.split(' '):
        let t = if cur.len == 0: word else: cur & " " & word
        if cur.len > 0 and textWidth(t) > maxW:
          lines.add cur
          cur = word
        else: cur = t
      lines.add cur
    var w = 0
    for l in lines: w = max(w, textWidth(l))
    w += dp(12)
    let h = lines.len * FontH + dp(10)
    var x = helpCard.at.x + min(dp(16), helpCard.at.w div 2)
    var y = helpCard.at.y + helpCard.at.h + dp(4)
    if y + h > ui.h: y = max(0, helpCard.at.y - h - dp(4))
    x = clamp(x, 0, max(0, ui.w - w))
    let r = rect(x, y, w, h)
    fill(rect(r.x + 3, r.y + 3, r.w, r.h), Color(r: 0, g: 0, b: 0, a: 60))
    fill(r, ui.theme.tip)
    box(r, ui.theme.edge)
    for i, l in lines: text(r.x + dp(6), r.y + dp(5) + i * FontH, l, ui.theme.tipText)
    popLayer()

var shownTip: string      # (the tooltip the last frame showed: `tipShown`)

var tipFace*: proc (r: Rect): Color {.nimcall.}
  ## (0.99.43) A tooltip's face drawn the app's way: its ink, or no color to leave it to the look
  ## (`retroui/widgets` sets it: `tipStyle`).

proc drawTip() =
  # (none under the mouse: the tip of the control the keys brought the focus to, under it --
  # a person on the keyboard reads it too, 0.94)
  let fromKeys = ui.tip.len == 0 and ui.keyTip.len > 0 and ui.focusCues and not ui.touch
  if fromKeys: ui.tip = ui.keyTip
  let at = if fromKeys: ui.keyTipRect else: ui.lastRect
  ui.tipKey = if ui.tip.len == 0: 0'u32
              else: fnv(ui.tip, uint32(at.x * 31 + at.y))
  if ui.tipKey != ui.prevTipKey:
    ui.prevTipKey = ui.tipKey
    ui.hoverSince = ui.now
    if ui.tipKey != tipEscaped: tipEscaped = 0
  shownTip.setLen(0)
  tipWasUp = false
  if ui.tip.len == 0 or ui.active != 0 or ui.mouseDown or
     (tipEscaped != 0 and ui.tipKey == tipEscaped): return
  if ui.now - ui.hoverSince < 600:
    wakeIn(600 - (ui.now - ui.hoverSince))
    return
  tipWasUp = true
  shownTip = ui.tip
  pushLayer(LayerTip)
  let tipText = tr(ui.tip)
  # (a tip of several lines -- "Title\nwhat it does\n..." -- is a card: its first line bold, the
  # others wrapped at a width that reads well)
  var lines: seq[(string, bool)]
  if '\n' in tipText:
    let maxW = dp(320)
    let paras = tipText.split('\n')
    for i, para in paras:
      if i == 0:
        lines.add (para, true)
        continue
      var cur = ""
      let words = para.split(' ')
      for word in words:
        let t = if cur.len == 0: word else: cur & " " & word
        if cur.len > 0 and textWidth(t) > maxW:
          lines.add (cur, false)
          cur = word
        else: cur = t
      lines.add (cur, false)
  else: lines.add (tipText, false)
  var w = 0
  for (l, b) in lines: w = max(w, textWidth(l, b))
  # (the newer looks: more room round the words, as their rounded surfaces have -- 0.94)
  let (padX, padY) = if glassLook(): (dp(8), dp(4)) else: (4, 2)
  w += 2 * padX
  let tipH = FontH * lines.len + 2 * padY
  var x, y: int
  if fromKeys:
    # (under the control, at its start -- over it when there is no room below)
    x = at.x
    y = at.y + at.h + dp(4)
    if y + tipH > ui.h: y = at.y - tipH - dp(4)
  elif (androidApp or defined(ios) or ui.touch) and ui.my - tipH - dp(12) >= 0:
    # a tablet's or a phone's pointer (drawn by the system, big; or a
    # finger): the tip above it, where nothing covers it
    x = ui.mx - w div 2
    y = ui.my - tipH - dp(12)
  else:
    # a desktop's: under its arrow, as Windows puts it -- as far down as the
    # pointer is drawn (a bigger pointer, a scaled display: further)
    let ph = if windowRelays.pointerHeight != nil: windowRelays.pointerHeight() else: 0
    let under = if ph > 0: ph * 3 div 4 + 4 else: max(20, dp(22))
    x = ui.mx
    y = ui.my + (if androidApp or defined(ios) or ui.touch: dp(40) else: max(under, dp(22)))
    if y + tipH > ui.h: y = ui.my - tipH - dp(10)
  x = clamp(x, 0, max(0, ui.w - w))
  y = clamp(y, 0, max(0, ui.h - tipH))
  let r = rect(x, y, w, tipH)
  let styledInk = if tipFace != nil: tipFace(r) else: Color()
  if styledInk.a != 0:
    for i, (l, b) in lines: text(x + padX, y + padY + i * FontH, l, styledInk, b)
    popLayer()
    return
  if glassLook():
    # (the newer looks: rounded as their surfaces are, a soft shadow under it, a hairline -- 0.94)
    let dark = (int(ui.theme.window.r) * 77 + int(ui.theme.window.g) * 151 + int(ui.theme.window.b) * 28) shr 8 < 128
    let rad = float(min(dp(6), tipH div 2))
    softRoundRect(rect(r.x, r.y + dp(2), r.w, r.h), rad, float(dp(8)),
                  Color(r: 0, g: 0, b: 0, a: if dark: 110 else: 40), hollow = true)
    roundRect(r, rad, ui.theme.tip)
    roundFrame(r, rad, 1, Color(r: ui.theme.tipText.r, g: ui.theme.tipText.g, b: ui.theme.tipText.b, a: 40))
  else:
    fill(r, ui.theme.tip)
    box(r, ui.theme.edge)
  for i, (l, b) in lines: text(x + padX, y + padY + i * FontH, l, ui.theme.tipText, b)
  popLayer()

proc tipShown*(): string =
  ## The tooltip on the screen now -- the last frame showed it -- ("" none): an app can act on
  ## a key pressed while it is up (F1 on a tool's card: its help).
  if ui.mouseDown: "" else: shownTip

var pageBar*, pageBarX*: proc (view: Rect; v: var int; hi: int): bool {.nimcall.}
  ## Draw the window's scroll bars (set by the widgets module).


var pageFlips: tuple[n, frame, w, bottom, over: int]
  ## (the page's scroll bar come and gone: how often in frames one after another, in what window; `n` -1: held)

proc pageBarSteady(was, want: bool; over: int): bool =
  ## (0.99.62) Whether the page's scroll bar is there. Content that is taller without the bar than beside it -- a row that
  ## breaks in the wider place, and shows less in the narrower -- had the bar come and go in every frame, for ever, at a
  ## whole core: after three turns in a row it stays, until the window or the content is of another size.
  result = want
  if was == want and pageFlips.n == 0: return
  if pageFlips.w != ui.w or pageFlips.bottom != ui.bottom: pageFlips = (0, 0, ui.w, ui.bottom, 0)
  if pageFlips.n < 0:
    if not want and was and over == pageFlips.over: return true
    pageFlips.n = 0
  if was != want:
    pageFlips.n = if ui.frameNo - pageFlips.frame <= 1: pageFlips.n + 1 else: 1
    pageFlips.frame = ui.frameNo
    if pageFlips.n >= 3 and not want:
      pageFlips.n = -1
      pageFlips.over = over
      result = true
  elif ui.frameNo - pageFlips.frame > 1: pageFlips.n = 0

proc endPage() =
  ## The window's content: taller than the window, it scrolls.
  if ui.frames.len == 0: return
  resetClip()
  let f = ui.frames[0]
  # wider than the window (rows of fixed widths): a scroll bar along the
  # bottom too
  let room = ui.w - ui.safe.right - Pad - pageBarW()
  let overX = ui.contentRight - room
  let wasX = ui.pageMaxX > 0
  ui.pageMaxX = if overX > 0 or (wasX and overX > -SbW and ui.pageX > 0): max(1, overX) else: 0
  let hbarH = if ui.pageMaxX > 0: SbW else: 0
  let view = rect(0, ui.barY, ui.w, max(0, ui.bottom - hbarH - ui.barY))
  # (glass floating over the page's foot: room to scroll its end out from under it -- unless a
  # panel down to the foot took it, the page then as tall as the window)
  let inset = if ui.floatTaken: 0 else: ui.floatInset
  let over = f.bottom + ui.pageY + Pad + inset - (ui.bottom - hbarH)
  let was = ui.pageOn
  ui.pageOn = pageBarSteady(was, over > 0 or (was and over > -SbW and ui.pageY > 0), over)
  ui.pageMax = max(0, over)
  ui.pageView = view
  var y = ui.pageY
  var x = ui.pageX
  const pageIdY = PageIdY
  const pageIdX = PageIdX
  let fineWas = (scrollFine(pageIdX, x), scrollFine(pageIdY, y))
  let hiY = if ui.pageOn: ui.pageMax else: 0
  if y > 0 and scrollTopAt >= ui.frameNo - 1: scrollTo(pageIdY, y, 0, hiY)   # (`askScrollTop`)
  if (ui.pageOn or ui.pageMaxX > 0) and ui.inputLayer == LayerBase and ui.popup == 0:
    let m = point(ui.mx, ui.my)
    if wheeled() and not ui.wheelUsed and view.contains(m):
      # (the page is around everything: it takes what was left, latched or not)
      if ShiftPressed in ui.mods or not ui.pageOn:      # Shift + the wheel: sideways
        wheelScroll(pageIdX, x, 3 * ItemH, ui.pageMaxX)
        noteWheel(pageIdX, true)
      else:
        wheelScroll(pageIdY, y, 3 * ItemH, hiY)
        noteWheel(pageIdY)
      ui.wheelUsed = true
    # a finger drags the page both ways (and a flick goes on)
    scrollPanXY(pageIdY, y, hiY, pageIdX, x, ui.pageMaxX, view)
    if not ui.keyUsed and not ui.prevTakesText:
      if ui.key == KeyPageDown: scrollBy(pageIdY, y, view.h - 2 * ItemH, hiY)
      elif ui.key == KeyPageUp: scrollBy(pageIdY, y, -(view.h - 2 * ItemH), hiY)
      elif ui.key == KeyHome and CtrlPressed in ui.mods: scrollTo(pageIdY, y, 0, hiY)
      elif ui.key == KeyEnd and CtrlPressed in ui.mods: scrollTo(pageIdY, y, ui.pageMax, hiY)
  scrollTick(pageIdY, y, hiY)
  scrollTick(pageIdX, x, ui.pageMaxX)
  if (ui.pageOn or ui.pageMaxX > 0) and ui.inputLayer == LayerBase and ui.popup == 0:
    let r = wantSeen()
    if r.w > 0:
      # (focused last frame, drawn now; or a screen reader asked to see it)
      if r.y < view.y: y -= view.y + Pad - r.y
      elif r.y + r.h > view.y + view.h: y += r.y + r.h + Pad - (view.y + view.h)
      if ui.pageMaxX > 0:                  # ... and sideways
        let right = ui.w - ui.safe.right - pageBarW()
        if r.x < ui.safe.left: x -= ui.safe.left + Pad - r.x
        elif r.x + r.w > right: x += r.x + r.w + Pad - right
  y = clamp(y, 0, ui.pageMax)
  x = clamp(x, 0, ui.pageMaxX)
  if ui.pageOn or ui.pageMaxX > 0:
    # the standard 3.1 scroll bars (on a touch screen in the newer looks a
    # thin line over the content instead, `overlayBars`: the finger drags it)
    pushLayer(LayerBase)
    # (the frame's size grip keeps its corner: a bar that would reach it
    # stops short, as the two bars stop at the corner between them)
    let grip = sizeGrip()
    if ui.pageOn and pageBar != nil:
      var bar = if overlayBars(): rect(ui.safe.left, view.y, ui.w - ui.safe.left - ui.safe.right, view.h)
                else: rect(ui.w - ui.safe.right - SbW, view.y, SbW, view.h)
      if grip.h > 0 and ui.pageMaxX == 0 and bar.y + bar.h > grip.y:
        bar.h = max(0, grip.y - bar.y)
      discard pageBar(bar, y, ui.pageMax)
    if ui.pageMaxX > 0 and pageBarX != nil:
      var bar = rect(ui.safe.left, view.y + view.h,
                     ui.w - ui.safe.left - ui.safe.right - (if pageBarW() > 0: SbW - 1 else: 0), SbW)
      if grip.w > 0 and not ui.pageOn and bar.y + bar.h > grip.y and bar.x + bar.w > grip.x:
        bar.w = max(0, grip.x - bar.x)
      discard pageBarX(bar, x, ui.pageMaxX)
      if pageBarW() > 0:                   # the corner between the two bars
        fill(rect(bar.x + bar.w, bar.y, SbW - 1, SbW), ui.theme.face)
    popLayer()
  if y != ui.pageY or ui.pageOn != was or x != ui.pageX or (ui.pageMaxX > 0) != wasX:
    noteMainScroll(view, ui.pageY, y)
    ui.pageY = y
    ui.pageX = x
    ui.redraw = true
  elif fineWas != (scrollFine(PageIdX, x), scrollFine(PageIdY, y)): ui.redraw = true

proc drawDragGhost() =
  ## What is dragged, at the pointer: a glyph, a label, "+" when it copies.
  if not ui.drag.active: return
  if ui.key == KeyEsc and not ui.keyUsed:
    ui.keyUsed = true
    ui.drag = DragInfo()
    ui.redraw = true
    return
  pushLayer(LayerTip)
  let copy = CtrlPressed in ui.mods
  var s = ui.drag.label
  if ui.drag.glyph.len > 0: s = ui.drag.glyph & "  " & s
  if copy and ui.dragOver: s = "+ " & s
  let phone = glassLook()
  let w = min(textWidth(s) + (if phone: dp(28) else: 16), max(40, ui.w div 2))
  let h = FontH + (if phone: dp(14) else: 8)
  var x = ui.mx + 14
  var y = ui.my + 16
  if ui.fingerDown: y = max(0, ui.my - h - dp(28))   # above the finger, not under it
  if x + w > ui.w: x = max(0, ui.mx - w - 4)
  if y + h > ui.h: y = max(0, ui.my - h - 4)
  let r = rect(x, y, w, h)
  if phone:
    # (the newer looks, 0.93: a card lifted off the page -- a soft shadow under it --, the
    # highlight's ring round it over a place that takes it)
    let dark = (int(ui.theme.window.r) * 77 + int(ui.theme.window.g) * 151 + int(ui.theme.window.b) * 28) shr 8 < 128
    let rad = float(min(dp(10), h div 2))
    softRoundRect(rect(r.x, r.y + dp(4), r.w, r.h), rad, float(dp(14)),
                  Color(r: 0, g: 0, b: 0, a: if dark: 130 else: 56))
    roundRect(r, rad, ui.theme.field)
    if ui.dragOver: roundFrame(r, rad, float(max(2, dp(2))), ui.theme.select)
    else: roundFrame(r, rad, 1, Color(r: ui.theme.fieldText.r, g: ui.theme.fieldText.g,
                                      b: ui.theme.fieldText.b, a: 30))
    pushClip(inset(r, 2))
    text(r.x + dp(14), r.y + (h - FontH) div 2, s, ui.theme.fieldText)
    popClip()
    popLayer()
    return
  fill(rect(r.x + 2, r.y + 2, r.w, r.h), ui.theme.shadow)
  fill(r, if ui.dragOver: ui.theme.select else: ui.theme.face)
  box(r, ui.theme.frame)
  pushClip(inset(r, 2))
  text(r.x + 8, r.y + 4, s, if ui.dragOver: ui.theme.selectText else: ui.theme.text)
  popClip()
  popLayer()

proc areaKeys(at: int) =
  ## (F6 and Shift+F6: the next area's control, or the previous one's --
  ## its tool bars, panes, panels; the drawing of an app whose keys are its
  ## own when nothing is focused (`autoFocus` off); the menu bar's first
  ## menu after the last area. `at`: the focused stop's place in Tab's order.)
  if ui.areaWanted == 0 and
     (ui.key != KeyF6 or ui.keyUsed or ui.mods * {CtrlPressed, AltPressed, GuiPressed} != {} or
      ui.dialogTopNow != 0 or ui.inputLayer != LayerBase and not ui.menuOpen):
    return
  let back = if ui.areaWanted != 0: ui.areaWanted < 0 else: ShiftPressed in ui.mods
  if ui.menuOpen and ui.popup != 0:
    ui.keyUsed = true
    # (an open menu of the bar: closed, and the area after it next frame --
    # the menu's frame has no stops of the window)
    ui.popup = 0
    ui.menuOpen = false
    ui.areaWanted = if back: -1 else: 1
    ui.redraw = true
    return
  # the areas in the order Tab meets them; 1: the drawing (focus 0); 2: the menu bar
  const Canvas = Id(1)
  const Bar = Id(2)
  var areas: seq[Id]
  if not autoFocus: areas.add Canvas
  for a in ui.stopArea:
    if a notin areas: areas.add a
  if ui.menuFirst != 0: areas.add Bar
  if areas.len == 0 or areas.len < 2 and ui.areaWanted == 0:
    ui.areaWanted = 0
    return
  if ui.areaWanted == 0: ui.keyUsed = true
  let here = if ui.areaWanted > 0: areas.len - 1     # (from the menu bar: the first)
             elif ui.areaWanted < 0: (if ui.menuFirst != 0: areas.len - 1 else: 0)
             elif at >= 0: areas.find(ui.stopArea[at])
             elif not autoFocus: 0
             else: -1
  ui.areaWanted = 0
  let n = areas.len
  let next = if here < 0: (if back: n - 1 else: 0)
             elif back: (here + n - 1) mod n
             else: (here + 1) mod n
  let a = areas[next]
  ui.redraw = true
  if a == Bar:
    ui.popup = ui.menuFirst
    ui.menuOpen = true
    ui.popupHi = 0
    ui.popupOpened = true
  elif a == Canvas:
    ui.focus = 0
  else:
    var to = areaLast.getOrDefault(a)
    var found = false
    for i, s in ui.tabOrder:
      if ui.stopArea[i] == a and s == to: found = true
    if not found:
      for i, s in ui.tabOrder:
        if ui.stopArea[i] == a and s notin ui.notFirst:
          to = s
          found = true
          break
    if not found:
      to = ui.tabOrder[ui.stopArea.find(a)]
    ui.focus = to
    ui.focusMoved = ui.frameNo
    ui.focusByKeys = true
    ui.focusCues = true
    ui.spaceDown = false

proc frameFinish(main: bool) =
  ## (the frame's end before it is shown: focus, popups, dialogs, the
  ## close asked; `main`: the program's own window)
  if main:
    if coverPending.len > 0: coverReport()
    for hook in eachHook(endFrameHooks): hook()
    # (0.99.3: each system view over the app's drawing -- its place cut clear at the end of its
    # layer, under what the layers above draw)
    for (l, r) in overNow: holeAtEnd(l, r)
    overNow.setLen(0)
    # (the window's own column, and any left open: their springs measured)
    for i in countdown(ui.frames.high, 0):
      if ui.frames[i].kind != lkRow: springEnd(ui.frames[i])
    swap(springTails, springTailsNow)
    springTailsNow.clear()
    swap(keepWidths, keepWidthsNow)
    keepWidthsNow.clear()
  # What a key or a click changed late in the frame (after the widgets that
  # show it were drawn) appears on one more frame. (When nothing asked for
  # it -- a letter typed into a box, which shows it at once -- this frame is
  # shown at once, and the next one only if it differs.)
  ui.inputOnly = false
  if ui.keyUsed or ui.pressed or ui.released or ui.wheelUsed or ui.typed.len > 0 or
     dropFiles.len > 0:
    ui.inputOnly = not ui.redraw and main
    ui.redraw = true
  if ui.released and ui.safe.top > 0 and ui.pressY < ui.safe.top and ui.my < ui.safe.top and
     abs(ui.mx - ui.pressX) < dp(12) and not ui.panning:
    askScrollTop()                         # (a tap on the status bar: the page back to its top)
  if ui.drag.active and ui.key == KeyEsc and not ui.keyUsed and not ui.dragDropping:
    # (Esc: the drag ends where it is, nothing dropped -- as the guide has it)
    ui.keyUsed = true
    ui.drag = DragInfo()
    ui.redraw = true
  if ui.drag.active:
    if ui.dragDropping:
      ui.drag = DragInfo()
      ui.dragDropping = false
      ui.dragClaimed = false
      ui.redraw = true
    else:
      drawDragGhost()
  endPage()
  orderStops()
  # the focus ring, round the control the keyboard brought the focus to
  # (before Tab moves it: the next frame draws it round the next one)
  drawFocusRing()
  # Tab and Shift+Tab move the focus through the widgets of the top layer.
  if ui.tabOrder.len > 0:
    var at = -1
    for i, id in ui.tabOrder:
      if id == ui.focus: at = i
    # (the control the keys had brought the focus to gone -- not grayed where it was: Tab goes on
    # from its place then, as before --, and the person on the keyboard: its neighbour. With the
    # mouse, the focus stays where it was: Space and Enter still the app's, not a button's)
    let lostTo = if at < 0 and not ui.focusSeen and not ui.focusGrayed and ui.focusCues and
                    not ui.touch and ui.focus != 0 and ui.areaWanted == 0: neighbourStop()
                 else: Id(0)
    if ui.key == KeyTab and not ui.keyUsed:
      let n = ui.tabOrder.len
      let next = if at < 0: 0
                 elif ShiftPressed in ui.mods: (at + n - 1) mod n
                 else: (at + 1) mod n
      ui.focus = ui.tabOrder[next]
      ui.focusMoved = ui.frameNo
      ui.focusByKeys = true
      ui.focusCues = true
      ui.spaceDown = false
      ui.redraw = true
    elif arrowFocus and at >= 0 and not ui.keyUsed and at < stopRects.len and
         ui.key in {KeyUp, KeyDown, KeyLeft, KeyRight} and ui.mods == {}:
      # (0.99.1: the arrows' way -- the nearest stop that way, its middle's distance along the
      # arrow counted once and across it three times, as a TV's remote goes; 0.99.3: the frame
      # tree walked -- the nearest in the focused one's container first, a shelf's next poster,
      # else in the container round that, out to the window's; one a panel holds out of sight
      # counts where it is: the panel scrolls to it)
      let a = if stopRects[at].w > 0 and stopRects[at].h > 0: stopRects[at]
              elif at < stopFull.len: stopFull[at] else: stopRects[at]
      let ax = a.x + a.w div 2
      let ay = a.y + a.h div 2
      var best = -1
      var bestCost = high(int)
      proc inside(i: int; scope: int32): bool =
        ## (the stop `i` is in the container `scope`; -1: the window's)
        if scope < 0: return true
        var p = if i < stopParent.len: stopParent[i] else: -1'i32
        while p >= 0 and p < int32(ui.treeNow.len):
          if p == scope: return true
          p = ui.treeNow[p].parent
        false
      proc inPanel(i: int): bool =
        var p = if i < stopParent.len: stopParent[i] else: -1'i32
        while p >= 0 and p < int32(ui.treeNow.len):
          if ui.treeNow[p].kind == nkPanel: return true
          p = ui.treeNow[p].parent
        false
      var scope = if at < stopParent.len: stopParent[at] else: -1'i32
      while true:
        for i in 0 ..< stopRects.len:
          if i == at or not inside(i, scope): continue
          let r = if stopRects[i].w > 0 and stopRects[i].h > 0: stopRects[i]
                  elif i < stopFull.len and inPanel(i): stopFull[i]
                  else: Rect()
          if r.w <= 0 or r.h <= 0: continue
          let bx = r.x + r.w div 2
          let by = r.y + r.h div 2
          # (that way: its middle past this one's edge)
          let that = case wayKey()
            of KeyDown: by >= a.y + a.h
            of KeyUp: by <= a.y
            of KeyRight: bx >= a.x + a.w
            else: bx <= a.x
          if not that: continue
          let (along, across) = case wayKey()
            of KeyDown: (r.y - (a.y + a.h), abs(bx - ax))
            of KeyUp: (a.y - (r.y + r.h), abs(bx - ax))
            of KeyRight: (r.x - (a.x + a.w), abs(by - ay))
            else: (a.x - (r.x + r.w), abs(by - ay))
          let cost = max(0, along) + 3 * across
          if cost < bestCost:
            bestCost = cost
            best = i
        if best >= 0 or scope < 0 or scope >= int32(ui.treeNow.len): break
        scope = ui.treeNow[scope].parent
      if best >= 0:
        ui.focus = ui.tabOrder[best]
        ui.focusMoved = ui.frameNo
        ui.focusByKeys = true
        ui.focusCues = true
        ui.keyUsed = true
        ui.redraw = true
    elif lostTo != 0:
      # (the control with the focus went -- a row deleted, a button taken away: the focus to
      # the one that took its place, else the one before it, where Tab would have been -- not
      # back to the window's first control, 0.94)
      ui.focus = lostTo
      ui.redraw = true
    elif at < 0 and not ui.focusSeen and not ui.touch and
         (autoFocus or ui.dialogTopNow != 0) and ui.areaWanted == 0 and
         not (ui.key == KeyF6 and not ui.keyUsed):
      # (a touch screen focuses nothing on its own: a text box with the
      # focus would bring up the on-screen keyboard; a widget that has the
      # focus and answered without being a stop of Tab keeps it; the first
      # that is not a tool bar's)
      for s in ui.tabOrder:
        if s notin ui.notFirst:
          ui.focus = s
          ui.redraw = true
          break
    if at >= 0 and ui.stopArea[at] != 0 and ui.focus == ui.tabOrder[at] and
       areaLast.getOrDefault(ui.stopArea[at]) != ui.focus:
      areaLast[ui.stopArea[at]] = ui.focus
    areaKeys(at)
  elif ui.areaWanted != 0 or ui.key == KeyF6:
    areaKeys(-1)
  # A press outside an open popup closes it; a right click outside, too --
  # and is given again on the next frame, so the menu of what it is on opens
  # (one right click to another place, as a desktop's menus do).
  if ui.popup != 0:
    let p = point(ui.mx, ui.my)
    let outside = not ui.popupRectNow.contains(p) and not ui.popupRect2Now.contains(p)
    if (ui.popupRectNow.w == 0 and not ui.popupOpened) or
       (ui.pressed and not ui.pressUsed and outside) or
       (ui.rpressed and outside and ui.popupBefore == ui.popup and not ui.touch):
      # (not the right click that opened it, this frame)
      if ui.rpressed and outside and ui.popupBefore == ui.popup: ui.rpressAgain = true
      ui.popup = 0
      ui.menuOpen = false
      ui.redraw = true
  ui.popupRect = ui.popupRectNow
  # Dialogs: the focus goes into a new one and comes back when it closes.
  let dialogsMoved = ui.dialogTopNow != ui.dialogTop
  if dialogsMoved:
    # (0.99.62: a dialog over a dialog too: closed, the one under it has the keys where they were -- on a touch screen
    # its text box had lost them, and the keyboard)
    var back = -1
    for i, b in ui.focusBefore:
      if b.dialog == ui.dialogTopNow: back = i
    if back >= 0:
      ui.focus = ui.focusBefore[back].focus
      ui.focusBefore.setLen(back)
    else:
      ui.focusBefore.add (ui.dialogTop, ui.focus)
      ui.focus = 0
    ui.dialogTop = ui.dialogTopNow
    ui.redraw = true
  if ui.textFocusId != 0: keepFirstText()
  if main: passViews(dialogsMoved)
  if ui.released or not ui.mouseDown and ui.active != 0 and not ui.spaceDown:
    ui.active = 0
  ui.prevHot = ui.hot
  # Ctrl with +, - and 0 (or the wheel) makes everything bigger or smaller
  # (0.99.48: in a web page that is the browser's own zoom, which the kit follows)
  if CtrlPressed in ui.mods and not ui.keyUsed and not (when defined(wasm): pageLike else: false):
    case ui.key
    of KeyEqual, KeyPlus: setUiScale(scaleStep(1))
    of KeyMinus: setUiScale(scaleStep(-1))
    of Key0: setUiScale(100)
    of KeyW:
      # (macOS: Cmd+W closes the window, as the menu bar's Close, when
      # nothing in it took the key -- a tab closes first)
      when defined(macosx) and not defined(ios):
        if ui.mods * {ShiftPressed, AltPressed, GuiPressed} == {}: requestClose()
    else: discard
  # (a touch screen's mouse too -- a tablet's, Android's desktop windows, DeX --: its pointer,
  # 0.95)
  if ui.cursor != ui.shownCursor and (not ui.touch or ui.hovering):
    ui.shownCursor = ui.cursor
    setCursor(ui.cursor)
  finishHelp()
  drawTriedKeyboard()
  drawTip()
  ui.prevTakesEnter = ui.takesEnter
  # (a finger that came down on nothing while a text box had the keys: the keyboard goes, as on
  # phones -- a widget it came down on took it: `active`)
  if ui.touch and ui.pressed and ui.takesText and ui.active == 0 and ui.popup == 0 and
     ui.fingerDown and ui.focus != 0:
    ui.focus = 0
    ui.takesText = false
    ui.redraw = true
  ui.prevTakesText = ui.takesText
  ui.prevKeyboard = ui.keyboard
  ui.prevKeyboardEnter = ui.keyboardEnter
  ui.prevKeyboardCaps = ui.keyboardCaps
  if keyboardSees:
    let told = tellAround()
    if forgetIn > 0:
      if forgetIn > 1 or told: dec forgetIn
      if forgetIn > 0: ui.redraw = true
      else:
        inc keyboardStarts
        when tellsKeyboard: discard systemCall("input.reset", "")
  ui.prevEditsText = ui.editsText
  ui.prevBottom = ui.bottom
  if (ui.frameNo and 1023) == 0:
    var gone {.global.}: seq[Id]        # (0.99.16: kept -- one made each 1,024th frame)
    gone.setLen(0)
    for id, st in ui.states.mpairs:     # (0.99.15: `mpairs` -- `pairs` copied each state)
      if ui.frameNo - st.seen > 1024: gone.add id
    for id in gone: ui.states.del id
  # The back button of a phone (Esc) that nothing used asks to close, in
  # the next frame, where the app can still say no (`closeRequested`).
  # iPhones have no back button, and their apps do not close themselves.
  if ui.touch and ui.key == KeyEsc and not ui.keyUsed and not defined(ios):
    ui.backPending = true
    ui.byBack = true
    ui.redraw = true
  if ui.closeAsked and not ui.closeCancelled: ui.running = false
  ui.closeAsked = false
  if main and (backPreviewOn or systemHasBack): tellBack()
  if main: accessFrameEnd()

var strictAllocSaid = -1_000_000

proc strictFrameEnd(presentAt: MonoTime; shown: bool) =
  ## (RETRO_STRICT: a frame longer than 8 ms said, its parts; 0.99.15, built with
  ## `-d:nimAllocStats`: a frame no input brought that changed nothing on the screen and made
  ## allocations -- once a second at most)
  when defined(retroTiny): return
  when defined(nimAllocStats):
    let made = allocsNow() - allocsAtFrame
    if made > 0 and not shown and not inputBefore and not secondPassNow and
       ui.now - strictAllocSaid >= 1000:
      strictAllocSaid = ui.now
      stderr.writeLine "RETRO_STRICT: a frame that changed nothing made " & $made & " allocations" &
                       (if frameCause.len > 0: " (why it ran: " & frameCause & ")" else: "")
  let total = (getMonoTime() - strictFrameAt).inMicroseconds
  if total > 8000:
    let app = (strictAppEnd - strictFrameAt).inMicroseconds
    let draw = (getMonoTime() - presentAt).inMicroseconds
    stderr.writeLine "RETRO_STRICT: a frame of " & formatFloat(total.float / 1000, ffDecimal, 1) &
                     " ms -- the app's code " & formatFloat(app.float / 1000, ffDecimal, 1) &
                     " ms, drawing it " & formatFloat(draw.float / 1000, ffDecimal, 1) & " ms" &
                     (if frameCause.len > 0: " (why it ran: " & frameCause & ")" else: "")

proc endFrame*() =
  ## Finish the frame: keyboard focus, popups, tooltips, then put it on
  ## screen (only if it changed).
  when defined(wasm): pageFrameEnds()
  if strictOn:
    strictAppEnd = getMonoTime()
  profEnd("app", appSpan)
  appSpan = MonoTime()
  if ui.pressed and not ui.pressUsed and ui.pressTarget.on and not ui.pressTargetSeen:
    # (0.99.3: the control on top there last frame is gone: the press given again next frame, to
    # whichever takes it first)
    ui.pressAgain = (true, ui.released)
    ui.redraw = true
  profiled("finish"): frameFinish(true)
  fadeThemeEnd()
  # Present -- unless another frame is due right away anyway (one that
  # shows what changed late in this one); the frame after an input that
  # nothing else asked to draw again is shown at once.
  if ui.redraw and ui.redrawCount < 3 and not ui.inputOnly and not framePictureWanted():
    inc ui.redrawCount
    noteFrame(false)
    return
  if ui.inputOnly: ui.redrawCount = 0     # (the next frame comes: `redraw` kept)
  else:
    ui.redraw = false
    ui.redrawCount = 0
  # (events waiting: shown with the next frame -- not the one after an input,
  # which is shown now, the next event left for the frame it brings)
  if not hasPending and not ui.inputOnly:
    hasPending = pollEvent(pending, keyboardFlags())
  if hasPending and not ui.inputOnly and ui.now - ui.lastPresent < 50 and not framePictureWanted():
    frameChangedScreen = true           # (an input waiting: shown with the next)
    noteFrame(false)
    return
  if ui.paused or ui.hidden:            # (nobody sees it: not drawn)
    frameChangedScreen = false
    # (0.99.37: a second on -- not a window passed over a moment --, the processor's frame let go
    # of: `dropFrame`)
    if hiddenAt == 0: hiddenAt = max(1, getTicks())
    elif getTicks() - hiddenAt >= 1000: dropFrame()
    if not ui.paused and getTicks() - hiddenAt < 1000: wakeIn(1000 - (getTicks() - hiddenAt))
    restAway()
    return
  hiddenAt = 0
  let tShow = profBegin("present")
  let presentAt = getMonoTime()
  let shown = present(ui.devW, ui.devH, ui.force)
  lastShowMs = float((getMonoTime() - presentAt).inMicroseconds) / 1000
  frameWorkDone(shown)
  profEnd("present", tShow)
  if gpuStartNext:
    # (0.99.27: the first frame shown by the processor: the GPU starts with the next, at once)
    gpuStartNext = false
    wakeIn(max(1, gpuStartIn))
    gpuStartIn = 1
  if gpuMoreToSend:
    # (0.99.7: the GPU held new pictures back for the next frame -- `gpuUploadBudget`)
    gpuMoreToSend = false
    wakeIn(1)
  guardCheck()
  if frameTimesOn: lastPresentMs = float((getMonoTime() - presentAt).inMicroseconds) / 1000
  frameChangedScreen = shown or inputBefore or secondPassNow
  if strictOn:
    inFrameNow = false
    strictFrameEnd(presentAt, shown)
  if shown:
    # (0.99.26: the frame numbered by the system: its light, and its input's, asked after -- 0.99.29:
    # the window's driver's numbers first, where it puts the frames on the screen itself: Wayland)
    let shownBy = if windowRelays.shownId != nil: windowRelays.shownId() else: 0'i64
    if shownBy > 0: glassNoted(shownBy, inputAt, getMonoTime(), true)
    elif gpuPresentId != nil: glassNoted(gpuPresentId(), inputAt, getMonoTime(), false)
  glassPoll()
  if inputAt != MonoTime() and (shown or not ui.redraw):
    # (the input came in, its frame is on the screen -- or nothing changed: then measured too)
    inputLatencyLast = float((getMonoTime() - inputAt).inMicroseconds) / 1000
    inputLatency = if inputLatency <= 0: inputLatencyLast else: inputLatency * 0.9 + inputLatencyLast * 0.1
    if profOn: profCount("input to screen (ms)", inputLatencyLast)
    inputAt = MonoTime()
    inputLags[inputLagN mod inputLags.len] = float32(inputLatencyLast)
    inc inputLagN
    if newestInputAt != MonoTime():
      newestLags[newestLagN mod newestLags.len] = float32((getMonoTime() - newestInputAt).inMicroseconds) / 1000
      inc newestLagN
      newestInputAt = MonoTime()
    if inputLagN mod 16 == 0:
      # (0.99.25: in the report, now and then -- the line made 16 inputs apart)
      let st = inputToScreenStats()
      setReportFact("input to the screen", formatFloat(st.median, ffDecimal, 1) & " ms the median, " &
                    formatFloat(st.p95, ffDecimal, 1) & " for 95 in 100, " & formatFloat(st.most, ffDecimal, 1) &
                    " the most (the last " & $min(st.n, 128) & " inputs" &
                    (if st.fromSystem > 0: "; from the system's time of each" else: "") & ")")
  if shown:
    ui.lastPresent = ui.now
    restTrimmed = false                          # (the rest's trim due again: `restDueMs`)
    # (something moving -- the next frame due within two beats --: the screen's next refresh
    # waited for, so frames come in step with it, 0.97; where the system can: Windows)
    if ui.wakeAt > 0 and ui.wakeAt - ui.now <= 34 and windowRelays.waitVblank != nil and
       not drawnWithGpu():
      let v0 = getMonoTime()
      discard windowRelays.waitVblank()
      vblankWaited = float((getMonoTime() - v0).inMicroseconds) / 1000
  elif not restTrimmed and restTrimMs > 0 and ui.now - ui.lastPresent >= restTrimMs:
    restTrimmed = true
    trimAtRest()
  elif restTrimmed and not restDeep and restTrimMs > 0 and ui.now - ui.lastPresent >= restDeepMs:
    restDeep = true                              # (0.99.16: long at rest -- what the next frame needs too)
    profiled("rest: the kit's caches let go of, deep"): trimDrawingAtRest(true)
  ui.force = false
  noteFrame(true)

# ---- a part of the window not run again while what it shows is the same (0.97) -------------------

type
  MemoEntry = object
    inputs, look: Hash
    at: Rect
    rec: Recording
    keys: seq[uint32]
    ids: seq[Id]
    targets: seq[tuple[r: Rect; small: bool]]
    nodes: seq[FrameNode]  # (its part of the frame tree: containers' parents counted from its first)
    over: bool             # (the pointer was over it: it runs again as it leaves)
    mx, my: int            # (0.99.40: where the pointer was as it was drawn -- while it rests
    hot: Id                # there it is drawn from what it kept, the control under it lit, its
    tip: string            # tip and the pointer's shape as they were)
    cursor: CursorKind
    focus: Id              # (the control in it that had the focus as it was drawn, 0 none)
    cues: bool             # (... its ring shown)
    frame: int
    slots: seq[MemoSlot]   # (0.99.16: what it asked for that had not come -- a picture --)
  MemoOpen = object
    key: string
    inputs, look: Hash
    cell: Rect
    mark: RecordMark
    keys0, targets0, nodes0, slots0: int
    wake0: int
    wakes0: int            # (0.99.44: `wakesAsked` as it began)
    redraw0: bool
    t0: MonoTime           # (0.99.16: its code's start, while the profiler is on: a span "memo: KEY")
  MemoSlot* = tuple[token: uint64; r: Rect; wait: bool]
    ## (0.99.16) A thing a memo's code asked for that had not come as it ran (`memoNote`).

var
  memos: Table[string, MemoEntry]
  memoStack: seq[MemoOpen]
  memoReplays, memoRuns: int
  memoSlotsNow: seq[MemoSlot]
  memoSlotHook*: proc (token: uint64; r: Rect; wait: bool): bool {.nimcall.}
    ## (0.99.16) The module whose things a memo waits for (`retroui/picture`): called as the memo
    ## is drawn again -- `wait`: true when what it waited for came (its code runs again); else its
    ## place `r` drawn now, as it is now (a picture shimmering, then the picture).

proc memoNote*(token: uint64; r: Rect; wait: bool): bool =
  ## (0.99.16) Inside a memo's code: something not come yet, `token` (a picture), noted with the
  ## memo -- true when there is a memo. `wait`: the code itself draws it (`pictureBitmap`): the
  ## memo's code runs again once it comes. Else (`pictureAt`): its place `r` is drawn by
  ## `memoSlotHook` each time the memo is drawn -- the picture comes into its place without the
  ## memo's code running again (a page of a hundred rows made again for each poster that came).
  if memoStack.len == 0: return false
  memoSlotsNow.add (token, r, wait)
  true

proc memosReplayed*(): tuple[replayed, ran: int] = (memoReplays, memoRuns)
  ## How many `memo` blocks were drawn from what they kept, and how many ran their code, since
  ## the program started (0.97).

proc lookHash(): Hash =
  ## (what every part is drawn by: the colors, the look, the scale, the text's size, the side)
  var h: Hash = 0
  h = h !& hash(cast[ptr array[sizeof(Theme), byte]](addr ui.theme)[])
  h = h !& ord(lettersShown())
  h = h !& ord(uiLook) !& pxScale !& FontH !& ord(ui.rtl) !& int(ui.k * 1000)
  # (0.99.52, Qaws': the font of a letter no other has comes a moment later, and the letter is another width: what
  # stood beside it, kept, lay on it)
  h = h !& hash(fontsSerial())
  !$h

proc memoReplayed*(key: string; inputs: Hash): bool =
  ## (`memo`'s first half: true when the part `key` was drawn as it was kept -- its code is not
  ## run; else its recording begun: run the code, then `memoEnd`)
  let cell = beginCell(0, fill = true)
  let look = lookHash()
  let over = cell.w > 0 and ui.mx >= cell.x and ui.mx < cell.x + cell.w and ui.my >= cell.y
  if ui.treeGap.len > 0:
    # (0.99.18: the profiler on -- a stretch of the page's own code ends and starts at a memo too)
    markAdd("memo", key)
  # (its entry where it is kept: `getOrDefault` copied all it recorded, every frame -- 0.99.20)
  var ep: ptr MemoEntry = nil
  memos.withValue(key, v): ep = addr v[]
  template e: untyped = ep[]
  block tryIt:
    if ep != nil and e.rec.ok and e.inputs == inputs and e.look == look and e.at.x == cell.x and
       e.at.y == cell.y and e.at.w == cell.w and not accessOn and not ui.measuring and
       not ui.focusWanted and ui.key == KeyNone and ui.typed.len == 0 and not ui.drag.active:
      let inside = over and ui.my < cell.y + e.at.h
      # (0.99.40: the pointer resting where it was as it was drawn, nothing pressed: drawn from
      # what it kept -- its code ran every frame the mouse lay on it, ten allocations a frame in
      # the benchmark on Windows, where the pointer rests over the window)
      let resting = inside and e.over and ui.mx == e.mx and ui.my == e.my and not ui.mouseDown and
                    not ui.pressed and not ui.released and not ui.rmouseDown
      if (inside or e.over) and not resting: break tryIt
      # (the focus in it: drawn from what it kept only with the same control focused, as it was)
      if ui.focus != e.focus and ((ui.focus != 0 and ui.focus in e.ids) or e.focus != 0): break tryIt
      if e.focus != 0 and e.cues != ui.focusCues: break tryIt
      if ui.active != 0 and ui.active in e.ids: break tryIt
      if ui.popup != 0 and ui.popup in e.ids: break tryIt
      # (0.99.44: a scroller in it still moving -- its glide, its fling, its snap: its code runs on)
      if scrollAnims.len > 0:
        for id in e.ids:
          if scrolling(id): break tryIt
      if memoSlotHook != nil:
        for s in e.slots:
          if s.wait and memoSlotHook(s.token, s.r, true): break tryIt
      if not replay(e.rec): break tryIt
      if e.slots.len > 0 and memoSlotHook != nil:
        # (0.99.16: its places waiting for a picture drawn as they are now; in a memo drawn
        # round it, noted with that one too)
        for s in e.slots:
          if not s.wait: discard memoSlotHook(s.token, s.r, false)
          if memoStack.len > 0: memoSlotsNow.add s
      for k in e.keys:
        let id = idFromKey(k)
        if memoRecording > 0:
          memoKeys.add k
          memoIds.add id
      for t in e.targets: ui.targetsNow.add t
      # (its nodes in the tree again, in the container open now)
      let base = int32(ui.treeNow.len)
      let open = if ui.treeOpen.len > 0: ui.treeOpen[^1] else: -1'i32
      for n in e.nodes:
        let i = nodeAdd(n.kind, n.id, n.r, n.input, n.whole)
        ui.treeNow[i].parent = if n.parent >= 0: base + n.parent else: open
        ui.treeNow[i].scroll = n.scroll
        ui.treeNow[i].layer = n.layer
        ui.treeNow[i].clip = n.clip
      endCell(cell, e.at.h)
      ui.lastId = 0
      ui.lastRect = e.at
      memos[key].frame = ui.frameNo
      if resting:
        if e.hot != 0: ui.hot = e.hot
        if e.tip.len > 0:
          ui.tip.setLen(0)
          ui.tip.add e.tip
        if e.cursor != curArrow: ui.cursor = e.cursor
      else: memos[key].over = false
      inc memoReplays
      return true
  inc memoRuns
  memoStack.add MemoOpen(key: key, inputs: inputs, look: look, cell: cell, mark: beginRecording(),
                         keys0: memoKeys.len, targets0: ui.targetsNow.len, nodes0: ui.treeNow.len,
                         slots0: memoSlotsNow.len, t0: profBegin("memo"),
                         wake0: ui.wakeAt, wakes0: wakesAsked,
                         redraw0: ui.redrawNow)
  inc memoRecording
  pushFrame(rect(cell.x, cell.y, cell.w, 0), inPage = true)
  false

proc memoEnd*() =
  ## (`memo`'s second half: the part's code ran; what it drew kept for the frames after, when it
  ## did not ask for another frame itself -- an animation is not kept)
  let o = memoStack.pop()
  if o.t0 != MonoTime(): profEnd("memo: " & o.key, o.t0)
  let h = popFrame()
  endCell(o.cell, h)
  dec memoRecording
  var e = MemoEntry(inputs: o.inputs, look: o.look, at: rect(o.cell.x, o.cell.y, o.cell.w, h),
                    frame: ui.frameNo)
  e.rec = endRecording(o.mark)
  # (0.99.44, Ramsa TV's 1: a scroller let go in it -- its glide or snap begun, a frame asked
  # for as soon as one asked before it -- was kept and drawn as kept: it stopped dead. Any frame
  # its code asked for, not only the soonest, keeps it from being kept)
  if ui.wakeAt != o.wake0 or wakesAsked != o.wakes0 or (ui.redrawNow and not o.redraw0):
    e.rec.ok = false
  # (0.99.16: what its code asked for that had not come: the places drawn now, outside what was
  # kept -- a memo round it notes them too)
  e.slots = memoSlotsNow[o.slots0 ..< memoSlotsNow.len]
  memoSlotsNow.setLen(o.slots0)
  if memoSlotHook != nil:
    for s in e.slots:
      if not s.wait: discard memoSlotHook(s.token, s.r, false)
  if memoStack.len > 0: memoSlotsNow.add e.slots
  e.keys = memoKeys[o.keys0 ..< memoKeys.len]
  e.ids = memoIds[o.keys0 ..< memoIds.len]
  # (drawn with a press on one of its controls: not kept -- drawn so again later, it would show it
  # there after it went; with the pointer on one, kept for the frames it rests there alone, 0.99.40)
  if (ui.active != 0 and ui.active in e.ids) or
     (ui.hot != 0 and ui.hot in e.ids and (ui.mouseDown or ui.rmouseDown)):
    e.rec.ok = false
  if ui.focus != 0 and ui.focus in e.ids:
    e.focus = ui.focus
    e.cues = ui.focusCues
  e.targets = ui.targetsNow[o.targets0 ..< ui.targetsNow.len]
  e.nodes = ui.treeNow[o.nodes0 ..< ui.treeNow.len]
  # (0.99.3: a system view in it -- a video, a web page -- is shown by its code each frame: the
  # part is not kept, its code runs every frame)
  for n in e.nodes:
    if n.kind == nkView: e.rec.ok = false
  for n in e.nodes.mitems:
    n.parent = if n.parent >= int32(o.nodes0): n.parent - int32(o.nodes0) else: -1
    n.ms = 0
    n.label = ""
  e.over = ui.mx >= e.at.x and ui.mx < e.at.x + e.at.w and ui.my >= e.at.y and ui.my < e.at.y + h
  if e.over:
    # (0.99.40: what the pointer at rest over it made of the frame, given again as it is replayed)
    (e.mx, e.my) = (ui.mx, ui.my)
    e.hot = if ui.hot in e.ids: ui.hot else: 0
    e.tip = ui.tip
    e.cursor = ui.cursor
  elif ui.hot != 0 and ui.hot in e.ids: e.rec.ok = false   # (lit, the pointer elsewhere: not kept)
  if memoRecording == 0:
    memoKeys.setLen(0)
    memoIds.setLen(0)
  memos[o.key] = e
  ui.lastId = 0
  ui.lastRect = e.at
  # (parts not drawn for a while are forgotten)
  if memos.len > 4096:
    var gone: seq[string]
    for k, v in memos:
      if v.frame < ui.frameNo - 600: gone.add k
    for k in gone: memos.del k

proc memoAgain*(key = "") =
  ## (0.99.45) The `memo` of `key` -- every one when "" -- runs its code again at its next frame:
  ## what it shows changed in a way its inputs do not say (a picture came, the language, a setting
  ## read inside it). No counter of the app's own in each memo's inputs.
  if key.len == 0: memos.clear()
  else: memos.del key

template memo*(key: string; inputs: typed; body: untyped) =
  ## A part of the window whose code runs again only when `inputs` changed (React's memo,
  ## Compose's skipping; 0.97): while they are the same, what it drew last is drawn again as it
  ## was -- its code is not run -- so an animation elsewhere in the window, a caret blinking, a
  ## video playing re-run their own parts, not this one. It runs as usual when the pointer moves
  ## over it, a button is down, a key is pressed, it has the focus, a screen reader reads the
  ## window, its place, its width, the colors or the look changed, or it asked for a frame itself
  ## (an animation). (0.99.40) While the pointer rests where it was when it ran, nothing pressed,
  ## it is drawn as kept: the control under it still lit, its tooltip and the pointer's shape kept.
  ## (0.99.3) A part with a system view in it -- a video, a web page, a package's view
  ## (`viewNode`) -- is not kept: the view is shown by its code, which runs every frame.
  ## `inputs`: everything it shows (a tuple of them, an object) -- what it reads that is not in
  ## them is not seen to change. `key`: tells this part from the others.
  ##
  ## .. code-block:: nim
  ##   memo("post:" & $p.id, (p.text, p.likes, p.liked)):
  ##     label p.author, bold = true
  ##     paragraph p.text
  if not memoReplayed(key, hashOf(inputs)):
    body
    memoEnd()

# ---- a slow frame said while developing (RETRO_STRICT=1, 0.97) ----------------------------------

var stopAppHooks*: seq[proc () {.nimcall.}]
  ## Run first in `stopApp`, while the window is still there: what a module
  ## must end before the app does (a thread of its own, windows of the
  ## system's inside the app's).
stopAppHooks.add leavingNow

# ---- windows besides the program's own ----------------------------------------------------------
#
# A window of the system's of its own (`window` in `widgets`): its frame
# runs in the middle of the program's, at the place the app draws it, with
# a `ui` and a drawing of its own swapped in (nothing copied), the events
# the driver gave it, and its pixels sent to it (`windowsRelays.target`).
# The settings everybody shares (the theme, sizes, the scale) are the
# program's window's.

type
  KitWindow = ref object
    id: int                    ## the driver's number for it
    ctx: Ctx                   ## its `ui` (the program's while its frame runs)
    draw: FrameState           ## its drawing (the program's while its frame runs)
    events: seq[Event]         ## what came for it, waiting for its frame
    title: string
    seen: int                  ## the program's frame it was drawn in

var
  kitWindows: Table[string, KitWindow]
  curWindow: KitWindow
  windowsFailed = false
  windowHooked = false

proc windowsAvailable*(): bool =
  ## The system shows windows besides the program's own (X11, Wayland,
  ## Windows, macOS); elsewhere `window` is a dialog over the app.
  windowsRelays.openWindow != nil and windowsRelays.target != nil and not windowsFailed and
    not androidApp and not defined(ios)

proc routeToWindow(e: Event) =
  for _, w in kitWindows:
    if w.id == e.window:
      if e.kind == MouseMoveEvent and w.events.len > 0 and w.events[^1].kind == MouseMoveEvent:
        w.events[^1] = e
      else: w.events.add e
      ui.redraw = true
      return

proc shareSettings(dst: var Ctx; src: Ctx) =
  ## (what the windows share: the program's window's)
  dst.theme = src.theme
  dst.m = src.m
  dst.metricsSet = src.metricsSet
  dst.mFitted = src.mFitted
  dst.bare = src.bare
  dst.touch = src.touch
  dst.sizes = src.sizes
  dst.roomy = src.roomy
  dst.k = src.k
  dst.density = src.density
  dst.uiScale = src.uiScale
  dst.textScale = src.textScale
  dst.baseEm = src.baseEm
  dst.rtl = src.rtl
  dst.paused = src.paused

proc closeKitWindow(key: string) =
  let w = kitWindows.getOrDefault(key)
  if w == nil: return
  if windowsRelays.closeWindow != nil: windowsRelays.closeWindow(w.id)
  kitWindows.del key

proc windowsFrame() {.nimcall.} =
  ## Windows not drawn in the program's frame before close (their `window`
  ## was not reached: the app closed them by not drawing them).
  var gone: seq[string]
  for k, w in kitWindows:
    if w.seen < ui.frameNo - 1: gone.add k
  for k in gone: closeKitWindow(k)

proc windowsEnd() {.nimcall.} =
  var all: seq[string]
  for k in kitWindows.keys: all.add k
  for k in all: closeKitWindow(k)

proc beginWindow*(open: var bool; title: string; w, h: int; key = ""): bool =
  ## Starts the frame of a window besides the program's own (see `window`
  ## in `widgets`), `w` x `h` design pixels when it opens; true while it is
  ## `open` and the system has it. Its `ui` is the window's until
  ## `endWindow`.
  let k = if key.len > 0: key else: title
  if not open:
    closeKitWindow(k)
    return false
  if curWindow != nil or not windowsAvailable(): return false
  if not windowHooked:
    windowHooked = true
    beginFrameHooks.add windowsFrame
    stopAppHooks.add windowsEnd
  var win = kitWindows.getOrDefault(k)
  if win == nil:
    let id = windowsRelays.openWindow(title, dp(w) * zoom, dp(h) * zoom)
    if id == 0:
      windowsFailed = true
      return false
    win = KitWindow(id: id, title: title)
    win.ctx.running = true
    win.ctx.title = title
    win.ctx.w = dp(w)
    win.ctx.h = dp(h)
    win.ctx.devW = dp(w) * pxScale
    win.ctx.devH = dp(h) * pxScale
    win.ctx.force = true
    win.ctx.mx = OutsideWindow
    win.ctx.my = OutsideWindow
    win.ctx.rawMx = OutsideWindow
    win.ctx.rawMy = OutsideWindow
    win.ctx.theme = ui.theme
    win.draw.extra = true
    kitWindows[k] = win
  elif title != win.title:
    win.title = title
    if windowsRelays.setTitle != nil: windowsRelays.setTitle(win.id, title)
  win.seen = ui.frameNo
  # its frame, in place of the program's
  windowsRelays.target(win.id)
  swap(ui, win.ctx)
  shareSettings(ui, win.ctx)
  swapFrameState(win.draw)
  curWindow = win
  # (a window the system draws no frame round: a title bar of its own)
  ui.ownCaption = windowsRelays.framed != nil and not windowsRelays.framed(win.id)
  frameReset()
  var used = 0
  for e in win.events:
    if waitsForText(e): break       # (the next frame's)
    inc used
    case e.kind
    of WindowResizeEvent, WindowMetricsEvent:
      # (its own size: the scale is the program's window's)
      ui.devW = e.x * unitPx
      ui.devH = e.y * unitPx
      ui.w = e.x div zoom
      ui.h = e.y div zoom
      ui.force = true
    else:
      if applyEvent(e): break
  if used > 0: win.events = win.events[used .. ^1]
  if win.events.len > 0: ui.redraw = true
  frameSetup(false)
  true

proc endWindow*(): bool {.discardable.} =
  ## Ends the frame `beginWindow` started and shows it; true when the user
  ## closed the window (its close button) in it.
  let win = curWindow
  if win == nil: return false
  frameFinish(false)
  if present(ui.devW, ui.devH, ui.force): ui.lastPresent = ui.now
  ui.force = false
  result = not ui.running
  ui.running = true
  let again = ui.redraw
  let wake = ui.wakeAt
  ui.redraw = false
  swapFrameState(win.draw)
  swap(ui, win.ctx)
  windowsRelays.target(0)
  curWindow = nil
  # (what the window asked for -- another frame, a wake-up -- is the
  #  program's, whose frames run its)
  if again: ui.redraw = true
  if wake > 0 and (ui.wakeAt == 0 or wake < ui.wakeAt): ui.wakeAt = wake
  if result: closeKitWindow(block:
    var key = ""
    for k, w in kitWindows:
      if w == win: key = k
    key)

proc inWindow*(): bool = curWindow != nil
  ## A window besides the program's own is being drawn (between
  ## `beginWindow` and `endWindow`).


proc stopApp*() =
  ## Closes the window and ends the app (`app` calls it when its loop ends).
  if startMark.len > 0:
    try: removeFile(startMark)          # (ended well: no stop at the start)
    except OSError: discard
  if smoke.secs > 0:
    # (a smoke run's app closed by a click: its line still written, and a
    # fault or a busy rest still its exit code)
    let code = smokeReport(closed = true)
    if code != 0:
      hangStopping(code)
      for h in eachHook(stopAppHooks): h()
      endGpu()
      shutdown()
      quit(code)
  hangStopping()
  for h in eachHook(stopAppHooks): h()
  endGpu()
  shutdown()
