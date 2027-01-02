## Platform-independent input: the events a driver delivers (keys, typed
## text, the mouse, touches, pens, gestures, dropped files, window changes)
## and the relays that deliver them, the clipboard and the clock. A driver
## fills `inputRelays` and `clipboardRelays`; an app calls `pollEvent`,
## `waitEvent`, `getClipboardText`...
##
## ```nim
## var e: Event
## while pollEvent(e):
##   if e.kind == KeyDownEvent and e.key == KeyEsc: quit()
## ```

when defined(nimony):
  {.feature: "assumeSync".}
import std/math

type
  KeyCode* = enum
    ## A key, the same on every keyboard layout (Ctrl+C is `KeyC` with
    ## `CtrlPressed`, whatever the layout types).
    KeyNone,
    KeyA, KeyB, KeyC, KeyD, KeyE, KeyF, KeyG, KeyH, KeyI, KeyJ,
    KeyK, KeyL, KeyM, KeyN, KeyO, KeyP, KeyQ, KeyR, KeyS, KeyT,
    KeyU, KeyV, KeyW, KeyX, KeyY, KeyZ,
    Key0, Key1, Key2, Key3, Key4, Key5, Key6, Key7, Key8, Key9,
    KeyF1, KeyF2, KeyF3, KeyF4, KeyF5, KeyF6,
    KeyF7, KeyF8, KeyF9, KeyF10, KeyF11, KeyF12,
    KeyEnter, KeySpace, KeyEsc, KeyTab,
    KeyBackspace, KeyDelete, KeyInsert,
    KeyLeft, KeyRight, KeyUp, KeyDown,
    KeyPageUp, KeyPageDown, KeyHome, KeyEnd,
    KeyCapslock, KeyComma, KeyPeriod, KeySlash,
    KeyMinus, KeyEqual, KeyPlus,
    KeyLeftBracket, KeyRightBracket, KeySemicolon, KeyQuote,
    KeyBackslash, KeyBackquote, KeyMenu

  EventKind* = enum
    NoEvent,
    KeyDownEvent, KeyUpEvent, TextInputEvent,
    MouseDownEvent, MouseUpEvent, MouseMoveEvent, MouseWheelEvent,
    WindowResizeEvent, WindowMetricsEvent, WindowCloseEvent,
    WindowFocusGainedEvent, WindowFocusLostEvent,
    QuitEvent,
    AppPauseEvent,   ## mobile: the app goes to the background; stop drawing
    AppResumeEvent,  ## mobile: the app is back; redraw everything
    GestureEvent,    ## touch: two fingers pinched (`scale`) or moved (`dx`,
                     ## `dy`) round their middle (`x`, `y`)
    FileDropEvent    ## files dragged from the system's file manager were
                     ## dropped on the window: their paths (`files`) and
                     ## where (`x`, `y`). A desktop driver takes drops
                     ## always; there is nothing to ask for.
    TextEditingEvent ## the system's input method is composing (Chinese,
                     ## Japanese, Korean, a phone keyboard's word): the text
                     ## so far (`composing`, UTF-8; empty: done or given up)
                     ## and its caret (`x`, in bytes). What it settles on comes
                     ## as TextInputEvents.
    WindowHiddenEvent ## the desktop window was minimized, or other windows
                      ## cover all of it (macOS, Wayland, X11 without a
                      ## compositor): nothing of it is seen, so the app may
                      ## leave out drawing; its timers go on (a mobile app
                      ## sent to the background gets AppPauseEvent instead)
    WindowShownEvent  ## it is seen again: redraw everything
    GlobalKeyEvent    ## a shortcut `registerGlobalKey` asked for was pressed --
                      ## whichever program was in front: its number (`x`)

  GesturePhase* = enum
    gsBegin,         ## a second finger came down; the first one's press is
                     ## released far outside the window, so nothing is clicked
    gsChange,        ## the fingers moved
    gsEnd            ## a finger was lifted

  Modifier* = enum
    ShiftPressed,
    CtrlPressed,    ## Ctrl -- on macOS and iOS Command, the key shortcuts are
                    ## made with there, so an app's Ctrl+C is Cmd+C there
    AltPressed,     ## Alt (Option on macOS; AltGr is not Alt and not Ctrl)
    GuiPressed      ## the Windows or Super key -- on macOS Control

  ModKey* = enum
    ## (0.99.62) A modifier's own key: which one went down or came up (`Event.modKey`; its `key` is
    ## `KeyNone` and `mods` what is held after it).
    modNone, modShift, modShiftRight, modCtrl, modCtrlRight, modAlt,
    modAltRight      ## the right Alt: AltGr on the layouts that have one
    modGui, modGuiRight   ## the Windows or Super key -- on macOS Control, as `GuiPressed` is

  MouseButton* = enum
    LeftButton, RightButton, MiddleButton,
    BackButton,     ## side button X1 (back)
    ForwardButton   ## side button X2 (forward)

  InputFlag* = enum
    WantTextInput   ## show on-screen keyboard / enable IME
    # (the keyboard it is, with WantTextInput: the drivers of phones show it so)
    WantNumbers     ## digits only
    WantDecimal     ## digits, a sign and the decimal point
    WantPhone       ## a phone number's
    WantEmail       ## with @ and .
    WantUrl         ## with / and .com
    WantSecret      ## a password's: no suggestions, nothing learned
    EnterNext       ## its Enter key says Next (it comes as Tab)
    EnterDone       ## ... Done
    EnterSearch     ## ... Search
    EnterGo         ## ... Go
    EnterSend       ## ... Send (a message's)
    WantLetters     ## letters as typed: no suggestions, no corrections (code, a terminal)
    CapSentences    ## the keyboard's shift comes on by itself at a sentence's start
    CapWords        ## ... at each word's (a name's)
    CapAll          ## ... for every letter (a code's)

  Event* = object
    kind*: EventKind
    key*: KeyCode
    modKey*: ModKey        ## KeyDownEvent, KeyUpEvent: the modifier's key it was, with `key` `KeyNone`
    mods*: set[Modifier]
    hasMods*: bool         ## `mods` is set for this event (some drivers set
                           ## it for keys only)
    text*: array[4, char]  ## TextInputEvent: one UTF-8 codepoint, no alloc
    x*, y*: int            ## mouse position, scroll delta, or new window size.
                           ## MouseWheelEvent: whole notches, `y` > 0 away from
                           ## the user (up), `x` > 0 to the right (a tilted
                           ## wheel, a touchpad; Shift + the wheel stays `y`
                           ## where the system leaves it so). A move to
                           ## `OutsideWindow`, `OutsideWindow`: the pointer left
                           ## the window (no button down)
    scaleX*, scaleY*: int  ## WindowMetricsEvent: device pixels per coordinate
                           ## unit, as in `ScreenLayout`
    uiScale*: int          ## WindowMetricsEvent: percent to enlarge the UI by,
                           ## as in `ScreenLayout`. A change here means the
                           ## window moved to a display of another density.
    button*: MouseButton   ## MouseDownEvent/MouseUpEvent: which button
    clicks*: int           ## number of consecutive clicks of this button
                           ## (double-click = 2), as near in time and place as
                           ## the system's double click wants them
    fromMouse*: bool       ## touch screens: the pointer is a mouse or a pen,
                           ## not a finger
    fromFinger*: bool      ## a finger on a touch screen, whatever the system:
                           ## a desktop's too (Windows' touch, X11's XInput 2
                           ## touches, Wayland's wl_touch) -- the press is a
                           ## finger's though the window is a desktop's
    pen*: bool             ## the pointer is a pen (a stylus)
    pressure*: float32     ## pen: how hard it presses, 0..1
    tilt*: float32         ## pen: how far it leans from upright, radians
                           ## (0..pi/2)
    azimuth*: float32      ## pen: which way it leans, radians (0 = right,
                           ## clockwise)
    twist*: float32        ## pen: turn about its own axis, degrees (-1: the
                           ## eraser end is in use)
    penButton*: int8       ## (0.99.54) pen: the button on its side held: 1 the first,
                           ## 2 the other; 0 none
    scale*: float32        ## GestureEvent: finger distance over that of the
                           ## last event (1 = unchanged)
    dx*, dy*: float32      ## GestureEvent: how far their middle moved.
                           ## MouseWheelEvent: how far two fingers on a touch
                           ## pad went, in the units of a pointer's `x`, `y` --
                           ## `dy` > 0 up, `dx` > 0 to the right, as the
                           ## notches; both 0 for a wheel, which tells notches
                           ## only. The notches they make are in `x`, `y` too,
                           ## as they come full, for what counts in them (a
                           ## zoom, a number box): a view scrolls by one or the
                           ## other, never both
    phase*: GesturePhase   ## GestureEvent: begun, changed or ended.
                           ## MouseWheelEvent: `gsEnd` when the fingers left
                           ## the touch pad and the system does not go on by
                           ## itself (Wayland, X11): a flick is the program's
    fingers*: array[4, float32]   ## GestureEvent: where the two fingers are: x, y of the one that came down first,
                           ## x, y of the other (`x`, `y` is their middle). A touch pad says how far they spread and
                           ## turned, not where they are: two made round the pointer then (`PadPinch`)
    files*: seq[string]    ## FileDropEvent: the files' paths (UTF-8); empty,
                           ## and nothing allocated, for every other kind
    composing*: string     ## TextEditingEvent: the text being composed (UTF-8);
                           ## empty, and nothing allocated, for every other kind
    preciseLines*: int     ## MouseWheelEvent: lines to scroll, from a driver
                           ## that tracks fine-grained (touchpad) scrolling;
                           ## 0 = derive from `y` notches (see `wheelLines`)
    window*: int           ## which window it is for: 0 the program's own,
                           ## else one `windowsRelays.openWindow` made
    time*: int64           ## when the system says it happened, in milliseconds
                           ## of the monotonic clock (CLOCK_MONOTONIC: Nim's
                           ## `getMonoTime`); 0 where it does not say (keys,
                           ## presses and moves on X11, Wayland, Android)
    moveUs*: int64         ## MouseMoveEvent: when the system says the pointer
                           ## was at `x`, `y`, in microseconds of the same
                           ## clock -- the latest of the moves joined into one
                           ## (`time` is the first's); 0 where it does not say

  ClipboardRelays* = object
    ## The system clipboard's text (UTF-8) and pictures, filled by the driver.
    getText*: proc (): string {.nimcall.}       ## the text on the clipboard ("" none)
    putText*: proc (text: string) {.nimcall.}   ## puts `text` on the clipboard
    getImage*: proc (): ClipImage {.nimcall.}
      ## the picture on the clipboard, as the system keeps it: a PNG file's
      ## bytes, or its pixels (none: both empty)
    putImage*: proc (png: string; w, h: int; px: seq[uint32]): bool {.nimcall.}
      ## puts a picture on the clipboard -- given both as a PNG file's bytes
      ## and as `w` x `h` pixels (ARGB, rows from the top), for the driver to
      ## take the one its system wants; false where it takes none
    getHtml*: proc (): string {.nimcall.}
      ## (0.99.62) the HTML on the clipboard ("" none)
    putHtml*: proc (html, text: string): bool {.nimcall.}
      ## (0.99.62) puts HTML on the clipboard, and `text` beside it for what takes no HTML; false where it cannot

  ClipImage* = object
    ## A picture from the clipboard (`getClipboardImage`).
    png*: string                ## a PNG file's bytes ("" when it came as pixels)
    w*, h*: int
    px*: seq[uint32]            ## its pixels, ARGB, rows from the top (when not `png`)

  InputRelays* = object
    ## Where events and time come from, filled by the driver.
    pollEvent*: proc (e: var Event; flags: set[InputFlag]): bool {.nimcall.}
      ## the next waiting event, if there is one (false: none)
    waitEvent*: proc (e: var Event; timeoutMs: int;
                      flags: set[InputFlag]): bool {.nimcall.}
      ## the next event, waiting up to `timeoutMs` (-1: as long as it takes)
    interruptWaitEvent*: proc () {.nimcall, gcsafe.}
      ## makes a blocked `waitEvent` return false soon (from any thread)
    getTicks*: proc (): int {.nimcall.}          ## milliseconds since some start (monotonic)
    sleep*: proc (ms: int) {.nimcall.}           ## waits `ms` milliseconds
    shutdown*: proc () {.nimcall.}               ## closes the window and the driver

const OutsideWindow* = -100_000
  ## Where a MouseMoveEvent puts the pointer that left the window, so that
  ## nothing in it is under the pointer any more (hover and tool tips end).

type
  GlobalKeyRelays* = object
    ## Shortcuts the app takes from the whole desktop, filled by the driver
    ## (Windows, X11, macOS; nil elsewhere: Wayland leaves that to the
    ## desktop's own settings).
    register*: proc (id: int; key: KeyCode; mods: set[Modifier]): bool {.nimcall.}
      ## `key` with `mods` pressed anywhere comes as a GlobalKeyEvent with
      ## `x` = `id`; false when the system refuses it (another program
      ## has it)
    unregister*: proc (id: int) {.nimcall.}   ## gives the shortcut `id` back

type PadPinch* = object
  ## (drivers) Two fingers on a touch pad, as the system tells of them -- how much further apart, how far they turned,
  ## how far they moved --, made a GestureEvent's: two places round the pointer that spread, turn and move so.
  on*: bool                ## a pinch goes on
  x, y, spread, angle: float

proc padPinch*(p: var PadPinch; phase: GesturePhase; x, y: int; scale = 1.0; turn = 0.0; dx = 0.0; dy = 0.0): Event =
  ## The event: `scale` against the last one, `turn` since it in radians, clockwise; `x`, `y`: the pointer, as it began.
  if phase == gsBegin or not p.on:
    p = PadPinch(on: true, x: float(x), y: float(y), spread: 100)
  let s = if scale > 0.01 and scale < 100: scale else: 1.0
  p.spread = clamp(p.spread * s, 4.0, 20_000.0)
  p.angle += turn
  p.x += dx
  p.y += dy
  if phase == gsEnd: p.on = false
  let ax = cos(p.angle) * p.spread
  let ay = sin(p.angle) * p.spread
  result = Event(kind: GestureEvent, phase: phase, x: int(p.x), y: int(p.y), scale: float32(s), dx: float32(dx), dy: float32(dy),
                 fingers: [float32(p.x - ax), float32(p.y - ay), float32(p.x + ax), float32(p.y + ay)])

var globalKeyRelays* = GlobalKeyRelays()
  ## (nil until a driver that can fills them)

proc registerGlobalKey*(id: int; key: KeyCode; mods: set[Modifier]): bool =
  ## `key` with `mods` taken from the whole desktop: a GlobalKeyEvent with
  ## `x` = `id` when it is pressed. False where the system cannot.
  globalKeyRelays.register != nil and globalKeyRelays.register(id, key, mods)
proc unregisterGlobalKey*(id: int) =
  ## Gives back the shortcut `registerGlobalKey` took as `id`.
  if globalKeyRelays.unregister != nil: globalKeyRelays.unregister(id)

var clipboardRelays* = ClipboardRelays(
  ## The clipboard's relays (nothing until a driver fills them).
  getText: proc (): string = "",
  putText: proc (text: string) = discard,
  getImage: proc (): ClipImage = ClipImage(),
  putImage: proc (png: string; w, h: int; px: seq[uint32]): bool = false)

var inputRelays* = InputRelays(
  ## The input relays (no events until a driver fills them).
  pollEvent: proc (e: var Event; flags: set[InputFlag]): bool = false,
  waitEvent: proc (e: var Event; timeoutMs: int;
                   flags: set[InputFlag]): bool = false,
  interruptWaitEvent: proc () {.gcsafe.} = discard,
  getTicks: proc (): int = 0,
  sleep: proc (ms: int) = discard,
  shutdown: proc () = discard)

proc pollEvent*(e: var Event; flags: set[InputFlag] = {}): bool =
  ## The next waiting event into `e`; false when there is none.
  ## `WantTextInput` in `flags` shows the soft keyboard / turns on the IME.
  inputRelays.pollEvent(e, flags)
proc waitEvent*(e: var Event; timeoutMs: int = -1;
                flags: set[InputFlag] = {}): bool =
  ## Waits for the next event (at most `timeoutMs`, -1 for ever); false when
  ## none came in time.
  inputRelays.waitEvent(e, timeoutMs, flags)
var interrupts: int                # (atomic: any thread's)

proc waitInterrupts*(): int =
  ## How many times `interruptWaitEvent` was called so far: a loop that waits in short pieces tells a
  ## wake from a piece's end by it.
  when defined(nimony): interrupts
  else: atomicLoadN(addr interrupts, ATOMIC_ACQUIRE)

proc interruptWaitEvent*() =
  ## Makes a blocked `waitEvent` return `false` as soon as possible. Safe to
  ## call from any thread once the backend is initialized. Sticky: when no
  ## `waitEvent` is in progress, the next one returns `false` immediately.
  ## Repeated calls before that coalesce into one. `pollEvent` ignores it.
  ##
  ## Use it to wake the UI thread after handing it work from another thread
  ## (a finished job, a channel message): enqueue the work first, then call
  ## this. The woken loop drains its queue; like a timeout, the `false`
  ## carries no event.
  when defined(nimony):
    inc interrupts
    inputRelays.interruptWaitEvent()
  else:
    {.cast(gcsafe).}:
      discard atomicAddFetch(addr interrupts, 1, ATOMIC_RELEASE)
      inputRelays.interruptWaitEvent()
proc getClipboardText*(): string = clipboardRelays.getText()
  ## The text on the system clipboard ("" when there is none).
proc putClipboardText*(text: string) = clipboardRelays.putText(text)
  ## Puts `text` on the system clipboard.
proc getClipboardImage*(): ClipImage =
  ## The picture on the system clipboard (both empty: none, or a driver
  ## without pictures).
  if clipboardRelays.getImage != nil: clipboardRelays.getImage() else: ClipImage()
proc putClipboardImage*(png: string; w, h: int; px: seq[uint32]): bool =
  ## Puts a picture on the system clipboard (a PNG file's bytes and the same
  ## picture's pixels, ARGB, rows from the top); false where it cannot.
  clipboardRelays.putImage != nil and clipboardRelays.putImage(png, w, h, px)
proc getClipboardHtml*(): string =
  ## (0.99.62) The HTML on the system clipboard, in UTF-8, as the program that copied it gave it: a piece of a page or a
  ## whole one ("": none, only text, or a driver without it). Another program's: cleaned before it is shown as a page.
  if clipboardRelays.getHtml != nil: clipboardRelays.getHtml() else: ""
proc putClipboardHtml*(html, text: string): bool {.discardable.} =
  ## (0.99.62) Puts `html` on the system clipboard -- a word processor, a mail, a page paste it with its looks -- and `text`,
  ## the same in plain letters, for what takes no HTML. False where the system's clipboard takes none: `text` is on it then.
  result = clipboardRelays.putHtml != nil and clipboardRelays.putHtml(html, text)
  if not result: clipboardRelays.putText(text)
proc getTicks*(): int = inputRelays.getTicks()
  ## Milliseconds from a fixed start; never goes back.
proc sleep*(ms: int) = inputRelays.sleep(ms)
  ## Waits `ms` milliseconds.
proc shutdown*() = inputRelays.shutdown()
  ## Closes the window and the driver.

type WaitSource* = object
  ## Something else a driver's wait watches with the window's events: a
  ## socket of the program's (a D-Bus connection, say).
  fds*: proc (): seq[cint] {.nimcall, gcsafe.}   ## its sockets, to wait on
  ready*: proc (): bool {.nimcall, gcsafe.}      ## what came, taken (also at
                                                 ## each poll); true: a frame
                                                 ## is wanted (a NoEvent comes)
  fd1*: cint   ## (0.99.20) its one socket + 1 (0: `fds` says): `addWaitSource(fd, ready)`

var waitSources*: seq[WaitSource]
  ## The waits' other sources (`addWaitSource`). The X11 and Wayland drivers
  ## watch them; with the others the program takes what they bring itself
  ## (each frame, say).

proc addWaitSource*(fds: proc (): seq[cint] {.nimcall, gcsafe.};
                    ready: proc (): bool {.nimcall, gcsafe.}) =
  ## Sockets the driver waits on too, and what takes what they bring.
  waitSources.add WaitSource(fds: fds, ready: ready)

proc addWaitSource*(fd: cint; ready: proc (): bool {.nimcall, gcsafe.}) =
  ## (0.99.20) One socket the driver waits on too, the same for the program's life: nothing made
  ## at each wait to say it (`fds` gives a new seq each time).
  waitSources.add WaitSource(fd1: fd + 1, ready: ready)

proc waitSourcesReady*(): bool =
  ## (the drivers: each source's `ready` run; true when one wants a frame)
  {.cast(gcsafe).}:
    for s in waitSources:
      if s.ready != nil and s.ready(): result = true

proc waitSourceFds*(): seq[cint] =
  ## (the drivers: the sources' sockets)
  {.cast(gcsafe).}:
    for s in waitSources:
      if s.fd1 > 0: result.add s.fd1 - 1
      elif s.fds != nil: result.add s.fds()

iterator eachWaitFd*(): cint =
  ## (0.99.20; the drivers) The sources' sockets one by one: nothing made at each wait for the
  ## ones of one socket (`waitSourceFds` made a seq each time -- a frame at rest's allocation).
  var i = 0
  while i < waitSources.len:
    {.cast(gcsafe).}:
      let fd1 = waitSources[i].fd1
      let fds = waitSources[i].fds
    if fd1 > 0: yield fd1 - 1
    elif fds != nil:
      for fd in fds(): yield fd
    inc i

proc wheelLines*(e: Event): int =
  ## How many lines a MouseWheelEvent scrolls (positive = up): the driver's
  ## precise count when it gives one, else 3 a wheel notch.
  if e.preciseLines != 0: e.preciseLines else: e.y * 3

const PadNotch* = 48.0
  ## How far a touch pad's fingers go for one notch of the wheel, at 100 %: three lines, what a
  ## notch scrolls.

proc addPadScroll*(e: var Event; acc: var array[2, float]; dx, dy, notch: float) =
  ## A touch pad's fingers went `dx`, `dy` (> 0 right and up; a pointer's units): put in the wheel
  ## event `e`, with the notches they make, `notch` of those units each -- what is short of one
  ## kept in `acc` for the next event, as long as the fingers go the same way.
  e.dx = float32(dx)
  e.dy = float32(dy)
  for k, d in [dx, dy]:
    if d * acc[k] < 0: acc[k] = 0
    acc[k] += d / notch
    let whole = int(acc[k])
    acc[k] -= float(whole)
    if k == 0: e.x = whole else: e.y = whole
