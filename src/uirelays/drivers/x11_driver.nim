# X11 + Xft backend driver. Sets all hooks from core/input and core/screen.
# Uses Xlib for windowing/events, Xft for antialiased font rendering.
# Double-buffered via X Pixmap.

import ../coords, ../input, ../screen, ../eglload, ../services, ../target, ../access, ../atspi,
       ../waitinterrupt
import penaxes, cursorart, keysyms, cliphtml
export cursorart.classicCursorArt
from ../pixelutils import resizedRGBA
import std/[strutils, os, dynlib, unicode, monotimes]
from std/math import degToRad
when defined(nimony):
  {.feature: "lenientnils".}
  {.feature: "assumeSync".}
  import std/syncio  # for `quit`

# Nothing is linked: libX11's entry points are loaded at runtime via the
# `dynlib` pragma (dlopen of libX11.so: the one library a program needs to
# start), Xft and XRender -- the system's fonts, translucent fills -- and
# the extensions (Xi, Xrandr, Xcursor, EGL) when they are there, with
# std/dynlib. No `-lX11` at link time, no dev packages to build.

# Nim 2 / Nimony shims: `cstr`, `relayFailure`, `HostIsLittleEndian`.
include ../private/compat

# ---- POSIX timing (libc; works under Nim and Nimony) ----

type
  ClockId {.importc: "clockid_t", header: "<time.h>".} = distinct cint
  Timespec {.importc: "struct timespec", header: "<time.h>".} = object
    tv_sec: clong
    tv_nsec: clong

proc c_setlocale(category: cint; locale: cstring): cstring
  {.importc: "setlocale", header: "<locale.h>".}
var LC_CTYPE {.importc: "LC_CTYPE", header: "<locale.h>".}: cint

proc clock_gettime(clk: ClockId; tp: var Timespec): cint
  {.importc, header: "<time.h>".}
var CLOCK_MONOTONIC {.importc: "CLOCK_MONOTONIC", header: "<time.h>".}: ClockId
proc nanosleep(req: var Timespec; rem: var Timespec): cint
  {.importc, header: "<time.h>".}

# ---- POSIX environment (libc) ----
# Read and unread directly rather than through `std/os`, which the second
# compiler this file is built with does not have all of.

proc c_getenv(name: cstring): cstring
  {.importc: "getenv", header: "<stdlib.h>".}
proc c_unsetenv(name: cstring): cint
  {.importc: "unsetenv", header: "<stdlib.h>".}

proc sleepMs(ms: int) =
  var req = Timespec(tv_sec: clong(ms div 1000),
                     tv_nsec: clong((ms mod 1000) * 1_000_000))
  var rem = Timespec(tv_sec: 0, tv_nsec: 0)
  discard nanosleep(req, rem)

proc loadOptional(name, other: string): LibHandle =
  ## A library that may be missing, by Linux's name or else by its bare one,
  ## which is how the BSDs find theirs (libXi.so.13.0 on OpenBSD).
  result = loadLib(name)
  if result == nil: result = loadLib(other)

# ---- X11 type definitions ----

const
  libX11 = "libX11.so(|.6)"

type
  XID = culong
  Atom = culong
  XTime = culong
  XKeySym = culong
  XBool = cint
  XStatus = cint

  XRectangle {.pure.} = object
    x, y: cshort
    width, height: cushort

  XClassHint {.pure.} = object
    res_name: cstring
    res_class: cstring

  XColor {.pure, used.} = object
    pixel: culong
    red, green, blue: cushort
    flags: uint8
    pad: uint8

  # ---- Event types ----

  XAnyEvent {.pure.} = object
    theType: cint
    serial: culong
    send_event: XBool
    display: pointer
    window: XID

  XKeyEvent {.pure.} = object
    theType: cint
    serial: culong
    send_event: XBool
    display: pointer
    window: XID
    root: XID
    subwindow: XID
    time: XTime
    x, y: cint
    x_root, y_root: cint
    state: cuint
    keycode: cuint
    same_screen: XBool

  XButtonEvent {.pure.} = object
    theType: cint
    serial: culong
    send_event: XBool
    display: pointer
    window: XID
    root: XID
    subwindow: XID
    time: XTime
    x, y: cint
    x_root, y_root: cint
    state: cuint
    button: cuint
    same_screen: XBool

  XMotionEvent {.pure.} = object
    theType: cint
    serial: culong
    send_event: XBool
    display: pointer
    window: XID
    root: XID
    subwindow: XID
    time: XTime
    x, y: cint
    x_root, y_root: cint
    state: cuint
    is_hint: uint8
    same_screen: XBool

  XConfigureEvent {.pure.} = object
    theType: cint
    serial: culong
    send_event: XBool
    display: pointer
    event: XID
    window: XID
    x, y: cint
    width, height: cint
    border_width: cint
    above: XID
    override_redirect: XBool

  XCrossingEvent {.pure.} = object
    ## The pointer came into the window or left it (EnterNotify, LeaveNotify).
    theType: cint
    serial: culong
    send_event: XBool
    display: pointer
    window: XID
    root: XID
    subwindow: XID
    time: XTime
    x, y: cint
    x_root, y_root: cint
    mode: cint
    detail: cint
    same_screen: XBool
    focus: XBool
    state: cuint

  XExposeEvent {.pure.} = object
    theType: cint
    serial: culong
    send_event: XBool
    display: pointer
    window: XID
    x, y: cint
    width, height: cint
    count: cint

  XClientMessageEvent {.pure.} = object
    theType: cint
    serial: culong
    send_event: XBool
    display: pointer
    window: XID
    message_type: Atom
    format: cint
    data: array[5, clong]

  XFocusChangeEvent {.pure.} = object
    theType: cint
    serial: culong
    send_event: XBool
    display: pointer
    window: XID
    mode: cint
    detail: cint

  XVisibilityEvent {.pure.} = object
    theType: cint
    serial: culong
    send_event: XBool
    display: pointer
    window: XID
    state: cint            ## 0 unobscured, 1 partly, 2 fully

  XPropertyEvent {.pure.} = object
    theType: cint
    serial: culong
    send_event: XBool
    display: pointer
    window: XID
    atom: Atom
    time: XTime
    state: cint

  XSelectionRequestEvent {.pure.} = object
    theType: cint
    serial: culong
    send_event: XBool
    display: pointer
    owner: XID
    requestor: XID
    selection: Atom
    target: Atom
    property: Atom
    time: XTime

  XSelectionEvent {.pure.} = object
    theType: cint
    serial: culong
    send_event: XBool
    display: pointer
    requestor: XID
    selection: Atom
    target: Atom
    property: Atom
    time: XTime

  XGenericEventCookie {.pure.} = object
    ## An extension's event (XInput 2's), its data fetched by `XGetEventData`.
    theType: cint
    serial: culong
    send_event: XBool
    display: pointer
    extension: cint
    evtype: cint
    cookie: cuint
    data: pointer

  XEvent {.union.} = object
    theType: cint
    xany: XAnyEvent
    xkey: XKeyEvent
    xbutton: XButtonEvent
    xmotion: XMotionEvent
    xcrossing: XCrossingEvent
    xconfigure: XConfigureEvent
    xexpose: XExposeEvent
    xclient: XClientMessageEvent
    xfocus: XFocusChangeEvent
    xvisibility: XVisibilityEvent
    xselection: XSelectionEvent
    xselectionrequest: XSelectionRequestEvent
    xproperty: XPropertyEvent
    xcookie: XGenericEventCookie
    pad: array[24, clong]  # XEvent is 192 bytes on 64-bit

  # ---- Xft types ----

  XRenderColor {.pure.} = object
    red, green, blue, alpha: cushort

  XftColor {.pure.} = object
    pixel: culong
    color: XRenderColor

  XftFont {.pure.} = object
    ascent: cint
    descent: cint
    height: cint
    max_advance_width: cint
    charset: pointer
    pattern: pointer

  XGlyphInfo {.pure.} = object
    width, height: cushort
    x, y: cshort
    xOff, yOff: cshort

# ---- X11 constants ----

const
  None = 0.XID
  CurrentTime = 0.XTime
  XA_ATOM = 4.Atom
  XA_STRING = 31.Atom
  XA_CARDINAL = 6.Atom
  PropModeReplace = 0.cint

  # Event types
  KeyPress = 2.cint
  KeyRelease = 3.cint
  ButtonPress = 4.cint
  ButtonRelease = 5.cint
  MotionNotify = 6.cint
  EnterNotify {.used.} = 7.cint
  LeaveNotify = 8.cint
  FocusIn = 9.cint
  FocusOut = 10.cint
  Expose = 12.cint
  VisibilityNotify = 15.cint
  UnmapNotify = 18.cint
  MapNotify = 19.cint
  ConfigureNotify = 22.cint
  PropertyNotify = 28.cint
  SelectionNotify = 31.cint
  SelectionRequest = 30.cint
  ClientMessage = 33.cint
  GenericEvent = 35.cint

  # Event masks
  ExposureMask = 1 shl 15
  KeyPressMask = 1 shl 0
  KeyReleaseMask = 1 shl 1
  ButtonPressMask = 1 shl 2
  ButtonReleaseMask = 1 shl 3
  PointerMotionMask = 1 shl 6
  LeaveWindowMask = 1 shl 5
  StructureNotifyMask = 1 shl 17
  SubstructureNotifyMask = 1 shl 19
  SubstructureRedirectMask = 1 shl 20
  VisibilityChangeMask = 1 shl 16
  FocusChangeMask = 1 shl 21
  PropertyChangeMask = 1 shl 22

  # Focus changes that only a grab made (a window manager moving the window)
  NotifyGrab = 1.cint
  NotifyUngrab = 2.cint
  # ... and one that stays inside the window (to a window within it)
  NotifyInferior = 2.cint
  # (the pointer itself moved, no grab began or ended)
  NotifyNormal = 0.cint

  GrabModeAsync = 1.cint
  GrabSuccess = 0.cint

  # Modifier masks
  ShiftMask = 1'u32
  ControlMask = 4'u32
  Mod1Mask = 8'u32   # Alt
  Mod4Mask = 64'u32  # Super/GUI

  # Mouse buttons
  Button1 = 1'u32
  Button2 = 2'u32
  Button3 = 3'u32
  Button4 = 4'u32  # scroll up
  Button5 = 5'u32  # scroll down
  Button1Mask {.used.} = 1'u32 shl 8
  Button2Mask {.used.} = 1'u32 shl 9
  Button3Mask {.used.} = 1'u32 shl 10
  AnyButtonMask = 0x1F'u32 shl 8    # Button1Mask .. Button5Mask

  # Cursor shapes
  XC_left_ptr = 68'u32
  XC_xterm = 152'u32
  XC_watch = 150'u32
  XC_crosshair = 34'u32
  XC_hand2 = 60'u32
  XC_sb_v_double_arrow = 116'u32
  XC_sb_h_double_arrow = 108'u32
  XC_bottom_right_corner = 14'u32   # top left to bottom right
  XC_bottom_left_corner = 12'u32    # top right to bottom left
  XC_fleur = 52'u32                 # four arrows: move

  # KeySyms
  XK_Return = 0xff0d'u
  XK_Escape = 0xff1b'u
  XK_Left = 0xff51'u
  XK_Up = 0xff52'u
  XK_Right = 0xff53'u
  XK_Down = 0xff54'u
  XK_KP_Enter = 0xff8d'u

  # Input method
  XIMPreeditCallbacks = 0x0002
  XIMPreeditPosition = 0x0004
  XIMPreeditNothing = 0x0008
  XIMStatusNothing = 0x0400
  XBufferOverflow = -1.cint
  XLookupChars = 2.cint
  XLookupKeySymVal = 3.cint
  XLookupBoth = 4.cint

# ---- POSIX select for timeout waiting ----

proc ConnectionNumber(dpy: pointer): cint
  {.cdecl, dynlib: libX11, importc: "XConnectionNumber".}

type
  XFdSet {.importc: "fd_set", header: "<sys/select.h>".} = object
  XTimeval {.importc: "struct timeval", header: "<sys/time.h>".} = object
    tv_sec {.importc.}: clong
    tv_usec {.importc.}: clong

proc xFdZero(s: ptr XFdSet)
  {.importc: "FD_ZERO", header: "<sys/select.h>".}
proc xFdSet(fd: cint; s: ptr XFdSet)
  {.importc: "FD_SET", header: "<sys/select.h>".}
proc xSelect(nfds: cint; readfds, writefds, exceptfds: ptr XFdSet;
             timeout: ptr XTimeval): cint
  {.importc: "select", header: "<sys/select.h>".}

# ---- Self-pipe for interruptWaitEvent ----
# Its read end sits in the select() set next to the X connection, so a byte
# written from any thread ends the wait. Xlib itself is never touched off the
# UI thread. The pipe is never closed: a late writer must not hit a reused fd.

proc c_pipe(fds: ptr cint): cint {.importc: "pipe", header: "<unistd.h>".}
proc c_read(fd: cint; buf: pointer; n: csize_t): int
  {.importc: "read", header: "<unistd.h>".}
proc c_write(fd: cint; buf: pointer; n: csize_t): int
  {.importc: "write", header: "<unistd.h>".}
proc c_fcntl(fd, cmd, arg: cint): cint
  {.importc: "fcntl", header: "<fcntl.h>".}
var F_SETFL {.importc: "F_SETFL", header: "<fcntl.h>".}: cint
var F_SETFD {.importc: "F_SETFD", header: "<fcntl.h>".}: cint
var O_NONBLOCK {.importc: "O_NONBLOCK", header: "<fcntl.h>".}: cint
var FD_CLOEXEC {.importc: "FD_CLOEXEC", header: "<fcntl.h>".}: cint

var gWakeRead: cint = -1
var gWakeWrite: cint = -1

proc openWakePipe() =
  if gWakeRead >= 0: return
  var fds = [cint(-1), cint(-1)]
  if c_pipe(addr fds[0]) != 0: return
  for fd in fds:
    discard c_fcntl(fd, F_SETFL, O_NONBLOCK)
    discard c_fcntl(fd, F_SETFD, FD_CLOEXEC)
  gWakeRead = fds[0]
  gWakeWrite = fds[1]

proc drainWakePipe() =
  if gWakeRead < 0: return
  var buf {.noinit.}: array[64, char]
  while c_read(gWakeRead, addr buf[0], csize_t(buf.len)) > 0: discard

# ---- X11 function imports ----

proc XOpenDisplay(name: cstring): pointer
  {.cdecl, dynlib: libX11, importc.}
proc XResourceManagerString(dpy: pointer): cstring
  {.cdecl, dynlib: libX11, importc.}
proc XDefaultScreen(dpy: pointer): cint
  {.cdecl, dynlib: libX11, importc.}
proc XDisplayWidth(dpy: pointer; screen: cint): cint
  {.cdecl, dynlib: libX11, importc.}
proc XDisplayHeight(dpy: pointer; screen: cint): cint
  {.cdecl, dynlib: libX11, importc.}
proc XRootWindow(dpy: pointer; screen: cint): XID
  {.cdecl, dynlib: libX11, importc.}
proc XDefaultVisual(dpy: pointer; screen: cint): pointer
  {.cdecl, dynlib: libX11, importc.}
proc XDefaultColormap(dpy: pointer; screen: cint): XID
  {.cdecl, dynlib: libX11, importc.}
proc XDefaultDepth(dpy: pointer; screen: cint): cint
  {.cdecl, dynlib: libX11, importc.}
proc XBlackPixel(dpy: pointer; screen: cint): culong
  {.cdecl, dynlib: libX11, importc.}
proc XWhitePixel(dpy: pointer; screen: cint): culong
  {.cdecl, dynlib: libX11, importc, used.}
proc XCreateSimpleWindow(dpy: pointer; parent: XID;
  x, y: cint; w, h, border: cuint; borderColor, bgColor: culong): XID
  {.cdecl, dynlib: libX11, importc.}
proc XMapWindow(dpy: pointer; w: XID): cint
  {.cdecl, dynlib: libX11, importc.}

type
  XVisualInfo {.pure.} = object
    visual: pointer
    visualid: culong
    screen, depth, class: cint
    redMask, greenMask, blueMask: culong
    colormapSize, bitsPerRgb: cint
  XSetWindowAttributes {.pure.} = object
    backgroundPixmap: XID
    backgroundPixel: culong
    borderPixmap: XID
    borderPixel: culong
    bitGravity, winGravity, backingStore: cint
    backingPlanes, backingPixel: culong
    saveUnder: cint
    eventMask, doNotPropagateMask: clong
    overrideRedirect: cint
    colormap, cursor: XID

proc XMatchVisualInfo(dpy: pointer; screen, depth, class: cint; info: var XVisualInfo): cint
  {.cdecl, dynlib: libX11, importc.}
proc XCreateColormap(dpy: pointer; w: XID; visual: pointer; alloc: cint): XID
  {.cdecl, dynlib: libX11, importc.}
proc XCreateWindow(dpy: pointer; parent: XID; x, y: cint; w, h, border: cuint; depth: cint;
                   class: cuint; visual: pointer; mask: culong;
                   attrs: ptr XSetWindowAttributes): XID
  {.cdecl, dynlib: libX11, importc.}

proc XSetInputFocus(dpy: pointer; w: XID; revertTo: cint; time: XTime): cint
  {.cdecl, dynlib: libX11, importc.}

const RevertToParent = 2.cint

proc XGetInputFocus(dpy: pointer; w: var XID; revertTo: var cint): cint
  {.cdecl, dynlib: libX11, importc.}
proc XQueryTree(dpy: pointer; w: XID; root, parent: var XID; children: var pointer;
                count: var cuint): cint
  {.cdecl, dynlib: libX11, importc.}

type XSizeHints {.pure.} = object
  ## (Xutil's: the sizes a window may take, WM_NORMAL_HINTS)
  flags: clong
  x, y, width, height: cint
  minWidth, minHeight, maxWidth, maxHeight: cint
  widthInc, heightInc: cint
  minAspectX, minAspectY, maxAspectX, maxAspectY: cint
  baseWidth, baseHeight, winGravity: cint

proc XSetWMNormalHints(dpy: pointer; w: XID; hints: ptr XSizeHints)
  {.cdecl, dynlib: libX11, importc.}
proc XDestroyWindow(dpy: pointer; w: XID): cint
  {.cdecl, dynlib: libX11, importc.}
proc XSelectInput(dpy: pointer; w: XID; mask: clong): cint
  {.cdecl, dynlib: libX11, importc.}
proc XCreatePixmap(dpy: pointer; d: XID; w, h, depth: cuint): XID
  {.cdecl, dynlib: libX11, importc.}
proc XFreePixmap(dpy: pointer; p: XID): cint
  {.cdecl, dynlib: libX11, importc.}
proc XCreateGC(dpy: pointer; d: XID; mask: culong; values: pointer): pointer
  {.cdecl, dynlib: libX11, importc.}
proc XFreeGC(dpy: pointer; gc: pointer): cint
  {.cdecl, dynlib: libX11, importc, used.}
proc XSetGraphicsExposures(dpy: pointer; gc: pointer; on: cint): cint
  {.cdecl, dynlib: libX11, importc.}

proc copyGC(dpy: pointer; d: XID): pointer =
  ## A GC for copying pictures: without the NoExpose event the server sends
  ## after each copy -- an event of no use here that woke the program for a
  ## frame (two frames for every one: every caret blink, every timer).
  result = XCreateGC(dpy, d, 0, nil)
  if result != nil: discard XSetGraphicsExposures(dpy, result, 0)
proc XSetForeground(dpy: pointer; gc: pointer; pixel: culong): cint
  {.cdecl, dynlib: libX11, importc.}
proc XFillRectangle(dpy: pointer; d: XID; gc: pointer;
  x, y: cint; w, h: cuint): cint
  {.cdecl, dynlib: libX11, importc.}
proc XDrawLine(dpy: pointer; d: XID; gc: pointer;
  x1, y1, x2, y2: cint): cint
  {.cdecl, dynlib: libX11, importc.}
proc XDrawPoint(dpy: pointer; d: XID; gc: pointer; x, y: cint): cint
  {.cdecl, dynlib: libX11, importc.}
proc XCopyArea(dpy: pointer; src, dst: XID; gc: pointer;
  srcX, srcY: cint; w, h: cuint; dstX, dstY: cint): cint
  {.cdecl, dynlib: libX11, importc.}

type
  XImageObj = object
    ## The front of Xlib's `XImage`, which is longer than this. Only a prefix
    ## is declared because only a prefix is touched, and a prefix of a C
    ## struct is at the same offsets as the whole of it. Nothing here is ever
    ## allocated on this side -- `XCreateImage` makes it and the fields are
    ## read back through the pointer it returns.
    width, height: cint
    xoffset: cint
    format: cint
    data: pointer
    byteOrder: cint         ## LSBFirst / MSBFirst, the *server's*
    bitmapUnit: cint
    bitmapBitOrder: cint
    bitmapPad: cint
    depth: cint
    bytesPerLine: cint
    bitsPerPixel: cint      ## 32 for the depth-24 visual nearly everything
                            ## has; the one field worth asking about
    redMask, greenMask, blueMask: culong

const
  ZPixmap = 2
  LSBFirst = 0
  MSBFirst = 1

proc XCreateImage(dpy: pointer; visual: pointer; depth: cuint; format: cint;
  offset: cint; data: pointer; w, h: cuint;
  bitmapPad, bytesPerLine: cint): ptr XImageObj
  {.cdecl, dynlib: libX11, importc.}
proc XGetImage(dpy: pointer; d: XID; x, y: cint; w, h: cuint;
  planeMask: culong; format: cint): ptr XImageObj
  {.cdecl, dynlib: libX11, importc.}
proc XPutImage(dpy: pointer; d: XID; gc: pointer; image: ptr XImageObj;
  srcX, srcY: cint; dstX, dstY: cint; w, h: cuint): cint
  {.cdecl, dynlib: libX11, importc.}
proc XSetClipRectangles(dpy: pointer; gc: pointer;
  x, y: cint; rects: ptr XRectangle; n, ordering: cint): cint
  {.cdecl, dynlib: libX11, importc.}
proc XSetClipMask(dpy: pointer; gc: pointer; pixmap: XID): cint
  {.cdecl, dynlib: libX11, importc.}
proc XNextEvent(dpy: pointer; ev: ptr XEvent): cint
  {.cdecl, dynlib: libX11, importc.}
proc XPeekEvent(dpy: pointer; ev: ptr XEvent): cint
  {.cdecl, dynlib: libX11, importc.}
proc XkbSetDetectableAutoRepeat(dpy: pointer; detectable: XBool;
                                supported: ptr XBool): XBool
  {.cdecl, dynlib: libX11, importc.}
proc XPending(dpy: pointer): cint
  {.cdecl, dynlib: libX11, importc.}
proc XFlush(dpy: pointer): cint
  {.cdecl, dynlib: libX11, importc.}
proc XStoreName(dpy: pointer; w: XID; name: cstring): cint
  {.cdecl, dynlib: libX11, importc.}
proc XSetClassHint(dpy: pointer; w: XID; class_hints: ptr XClassHint): cint
  {.cdecl, dynlib: libX11, importc.}
proc XInternAtom(dpy: pointer; name: cstring; onlyIfExists: XBool): Atom
  {.cdecl, dynlib: libX11, importc.}
proc XSetWMProtocols(dpy: pointer; w: XID; protocols: ptr Atom; count: cint): XStatus
  {.cdecl, dynlib: libX11, importc.}
proc XCreateFontCursor(dpy: pointer; shape: cuint): XID
  {.cdecl, dynlib: libX11, importc.}
proc XDefineCursor(dpy: pointer; w: XID; cursor: XID): cint
  {.cdecl, dynlib: libX11, importc.}
proc XLookupString(ev: ptr XKeyEvent; buf: cstring; bufSize: cint;
  keysym: ptr XKeySym; compose: pointer): cint
  {.cdecl, dynlib: libX11, importc.}
proc XSetLocaleModifiers(modifiers: cstring): cstring
  {.cdecl, dynlib: libX11, importc.}
proc XOpenIM(dpy: pointer; rdb: pointer; resName, resClass: cstring): pointer
  {.cdecl, dynlib: libX11, importc.}
proc XCloseIM(im: pointer): XStatus
  {.cdecl, dynlib: libX11, importc.}
# The two varargs calls take a NULL-terminated list of name/value pairs. Every
# argument is passed as a pointer, so the list is of one type.
proc XCreateIC(im: pointer): pointer
  {.cdecl, dynlib: libX11, importc, varargs.}
proc XGetICValues(ic: pointer): cstring
  {.cdecl, dynlib: libX11, importc, varargs.}
proc XDestroyIC(ic: pointer)
  {.cdecl, dynlib: libX11, importc.}
proc XGetIMValues(im: pointer): cstring
  {.cdecl, dynlib: libX11, importc, varargs.}
proc XSetICValues(ic: pointer): cstring
  {.cdecl, dynlib: libX11, importc, varargs.}
proc XVaCreateNestedList(unused: cint): pointer
  {.cdecl, dynlib: libX11, importc, varargs.}

type
  XIMCallback = object
    clientData: pointer
    callback: pointer
  XIMText = object
    length: cushort
    feedback: pointer
    encodingIsWchar: XBool
    str: cstring                ## (the locale's multibyte text: UTF-8 here)
  XIMPreeditDraw = object
    caret, chgFirst, chgLength: cint
    text: ptr XIMText
  XIMPreeditCaret = object
    position, direction, style: cint
  XIMStyles = object
    count: cushort
    styles: ptr UncheckedArray[culong]
  XPointShort = object
    x, y: cshort
proc XSetICFocus(ic: pointer)
  {.cdecl, dynlib: libX11, importc.}
proc XUnsetICFocus(ic: pointer)
  {.cdecl, dynlib: libX11, importc.}
proc Xutf8LookupString(ic: pointer; ev: ptr XKeyEvent; buf: cstring;
  bufSize: cint; keysym: ptr XKeySym; status: ptr cint): cint
  {.cdecl, dynlib: libX11, importc.}
proc XFilterEvent(ev: ptr XEvent; w: XID): XBool
  {.cdecl, dynlib: libX11, importc.}
proc XSetSelectionOwner(dpy: pointer; selection: Atom; owner: XID; time: XTime): cint
  {.cdecl, dynlib: libX11, importc.}
proc XConvertSelection(dpy: pointer; selection, target, property: Atom;
  requestor: XID; time: XTime): cint
  {.cdecl, dynlib: libX11, importc.}
proc XChangeProperty(dpy: pointer; w: XID; property, propType: Atom;
  format, mode: cint; data: pointer; nelements: cint): cint
  {.cdecl, dynlib: libX11, importc.}
proc XGetWindowProperty(dpy: pointer; w: XID; property: Atom;
  offset, length: clong; delete: XBool; reqType: Atom;
  actualType: ptr Atom; actualFormat: ptr cint;
  nitems, bytesAfter: ptr culong; prop: ptr pointer): cint
  {.cdecl, dynlib: libX11, importc.}
proc XSendEvent(dpy: pointer; w: XID; propagate: XBool;
  mask: clong; ev: ptr XEvent): XStatus
  {.cdecl, dynlib: libX11, importc.}
proc XDeleteProperty(dpy: pointer; w: XID; property: Atom): cint
  {.cdecl, dynlib: libX11, importc.}
proc XQueryPointer(dpy: pointer; w: XID; root, child: ptr XID;
  rootX, rootY, winX, winY: ptr cint; mask: ptr cuint): XBool
  {.cdecl, dynlib: libX11, importc.}
proc XUngrabPointer(dpy: pointer; time: XTime): cint
  {.cdecl, dynlib: libX11, importc.}
proc XIconifyWindow(dpy: pointer; w: XID; screen: cint): XStatus
  {.cdecl, dynlib: libX11, importc.}
proc XTranslateCoordinates(dpy: pointer; src, dst: XID; srcX, srcY: cint;
  dstX, dstY: ptr cint; child: ptr XID): XBool
  {.cdecl, dynlib: libX11, importc.}
proc XMoveResizeWindow(dpy: pointer; w: XID; x, y: cint; width, height: cuint): cint
  {.cdecl, dynlib: libX11, importc.}
proc XGrabPointer(dpy: pointer; w: XID; ownerEvents: XBool; mask: cuint;
  pointerMode, keyboardMode: cint; confineTo, cursor: XID; time: XTime): cint
  {.cdecl, dynlib: libX11, importc.}
proc XGrabKeyboard(dpy: pointer; w: XID; ownerEvents: XBool;
  pointerMode, keyboardMode: cint; time: XTime): cint
  {.cdecl, dynlib: libX11, importc.}
proc XUngrabKeyboard(dpy: pointer; time: XTime): cint
  {.cdecl, dynlib: libX11, importc.}
proc XGrabKey(dpy: pointer; keycode: cint; modifiers: cuint; grabWindow: XID; ownerEvents: XBool;
  pointerMode, keyboardMode: cint): cint {.cdecl, dynlib: libX11, importc.}
proc XUngrabKey(dpy: pointer; keycode: cint; modifiers: cuint; grabWindow: XID): cint
  {.cdecl, dynlib: libX11, importc.}
proc XKeysymToKeycode(dpy: pointer; ks: culong): uint8 {.cdecl, dynlib: libX11, importc.}
proc XFreeCursor(dpy: pointer; cursor: XID): cint
  {.cdecl, dynlib: libX11, importc.}
proc XFree(data: pointer): cint
  {.cdecl, dynlib: libX11, importc.}
proc XCloseDisplay(dpy: pointer): cint
  {.cdecl, dynlib: libX11, importc.}

# ---- Xft and XRender, optional ----
#
# Only libX11 is needed to start. Xft (with fontconfig) draws the system's
# fonts and XRender blends translucent fills and pictures; XRender is found
# when the display is opened (`loadRender`), Xft with the first text the
# system's fonts draw (`loadXft`: with it come fontconfig, FreeType and three
# more libraries, 750 KB of memory for a program that draws its own text).
# Without them the window
# still opens and draws every picture it is given: system-font text is not
# drawn (an app's own fonts are pictures), an opaque fill is drawn by Xlib,
# a translucent one opaque, a picture with alpha is refused (`blitRGBA` false:
# the caller blends it itself).

type
  XftFontOpenNameProc = proc (dpy: pointer; screen: cint; name: cstring): ptr XftFont {.cdecl, gcsafe.}
  XftFontCloseProc = proc (dpy: pointer; font: ptr XftFont) {.cdecl, gcsafe.}
  XftDrawCreateProc = proc (dpy: pointer; d: XID; visual: pointer; cmap: XID): pointer {.cdecl, gcsafe.}
  XftDrawDestroyProc = proc (draw: pointer) {.cdecl, gcsafe.}
  XftDrawStringUtf8Proc = proc (draw: pointer; color: ptr XftColor; font: ptr XftFont;
                                x, y: cint; text: cstring; len: cint) {.cdecl, gcsafe.}
  XftTextExtentsUtf8Proc = proc (dpy: pointer; font: ptr XftFont; text: cstring; len: cint;
                                 extents: ptr XGlyphInfo) {.cdecl, gcsafe.}
  XftDrawCreateAlphaProc = proc (dpy: pointer; pixmap: XID; depth: cint): pointer {.cdecl, gcsafe.}
  XftDrawRectProc = proc (draw: pointer; color: ptr XftColor; x, y: cint; w, h: cuint) {.cdecl, gcsafe.}
  XftDrawSetClipRectanglesProc = proc (draw: pointer; x, y: cint; rects: ptr XRectangle;
                                       n: cint): XBool {.cdecl, gcsafe.}
  XftDrawSetClipProc = proc (draw: pointer; region: pointer): XBool {.cdecl, gcsafe.}

var
  XftFontOpenName: XftFontOpenNameProc
  XftFontClose: XftFontCloseProc
  XftDrawCreate: XftDrawCreateProc
  XftDrawDestroy: XftDrawDestroyProc
  XftDrawStringUtf8: XftDrawStringUtf8Proc
  XftTextExtentsUtf8: XftTextExtentsUtf8Proc
  XftDrawCreateAlpha: XftDrawCreateAlphaProc
  XftDrawRect: XftDrawRectProc
  XftDrawSetClipRectangles: XftDrawSetClipRectanglesProc
  XftDrawSetClip: XftDrawSetClipProc
  gXft = false                 ## libXft was found, with every call used here
  gRender = false              ## ... libXrender
  gXftTried, gRenderTried = false

# ---- Helpers ----

proc toXftColor(c: screen.Color): XftColor =
  result = XftColor(
    pixel: (c.r.culong shl 16) or (c.g.culong shl 8) or c.b.culong,
    color: XRenderColor(
      red: c.r.cushort * 257,
      green: c.g.cushort * 257,
      blue: c.b.cushort * 257,
      alpha: c.a.cushort * 257))

proc toPixel(c: screen.Color): culong {.inline.} =
  (c.r.culong shl 16) or (c.g.culong shl 8) or c.b.culong

# ---- Font handle management ----

type
  FontSlot = object
    xftFont: ptr XftFont
    metrics: FontMetrics

var fonts: seq[FontSlot]

proc getFontPtr(f: screen.Font): ptr XftFont {.inline.} =
  let idx = f.int - 1
  if idx >= 0 and idx < fonts.len: fonts[idx].xftFont
  else: nil

# ---- Driver state ----

var
  gDisplay: pointer
  gScreen: cint
  gVisual: pointer
  gColormap: XID
  gDepth: cint
  gWindow: XID
  gFillScreen = false   # the window fills the screen and follows it (Termux:X11, no window manager)
  gDesk: XID            # the desktop drawn behind the window ($RETRO_WINDOW, no window manager)
  gDeskScreen: tuple[w, h: int]  # the screen's size the window was placed for, on the desktop
  gWant: tuple[w, h: int]        # the window's size when the screen has room (the app's, the user's)
  gAsked: tuple[w, h: int]       # the size the app asked for, scaled
  gGC: pointer         # Xlib GC for primitives
  gBackPixmap: XID     # double buffer
  gXftDraw: pointer    # Xft draw context on back pixmap
  gWidth, gHeight: cint
  gWmDeleteWindow: Atom
  gClipboard: Atom
  gUtf8String: Atom
  gTargets: Atom
  gClipboardText: string
  gClipboardPng: string     ## a picture put on the clipboard ("" none: the text)
  gImagePng: Atom           ## "image/png"
  gTextHtml: Atom           ## "text/html"
  gClipboardHtml: string    ## (0.99.62) the HTML beside the text
  gClipProperty: Atom
  gIncr: Atom          # a selection that comes in parts
  gUiScale: int = 100
  gXim: pointer        # input method, nil if none could be opened
  gSystemFrame = true  # the window manager draws the frame (else the app does)
  gResizable = true    # the user may size and maximize the window
  gPlaced = false      # the window was put where the last run left it (StaticGravity)
  gFocused = true      # the window has the keyboard
  gMaximized = false   # _NET_WM_STATE says maximized, both ways
  gNetWmState: Atom
  gXic: pointer        # its input context for `gWindow`
  gImAsked = false     # it was opened, or tried (`needInputMethod`)
  gImWanted = false    # a text box has the caret: opened before the next events
  gImSpot: XPointShort # where that caret is
  gEventMask: clong    # what `gWindow` hears of without it

var eventQueue: seq[input.Event]

type
  XRenderPictFormat = ptr object
  XRenderFindStandardFormatProc = proc (display: pointer; format: cint): XRenderPictFormat {.cdecl, gcsafe.}
  XRenderFindVisualFormatProc = proc (display, visual: pointer): XRenderPictFormat {.cdecl, gcsafe.}
  XRenderCreatePictureProc = proc (display: pointer; drawable: XID; format: XRenderPictFormat;
                                   mask: culong; attributes: pointer): XID {.cdecl, gcsafe.}
  XRenderFreePictureProc = proc (display: pointer; picture: XID) {.cdecl, gcsafe.}
  XRenderCompositeProc = proc (display: pointer; operation: cint; source, mask, dest: XID;
                               sx, sy, mx, my, dx, dy: cint; width, height: cuint) {.cdecl, gcsafe.}
  XRenderFillRectangleProc = proc (display: pointer; operation: cint; dest: XID;
                                   color: ptr XRenderColor; x, y: cint;
                                   width, height: cuint) {.cdecl, gcsafe.}
  XRenderSetPictureClipRectanglesProc = proc (display: pointer; picture: XID; x, y: cint;
                                              rectangles: ptr XRectangle; count: cint) {.cdecl, gcsafe.}

var
  XRenderFindStandardFormat: XRenderFindStandardFormatProc
  XRenderFindVisualFormat: XRenderFindVisualFormatProc
  XRenderCreatePicture: XRenderCreatePictureProc
  XRenderFreePicture: XRenderFreePictureProc
  XRenderComposite: XRenderCompositeProc
  XRenderFillRectangle: XRenderFillRectangleProc
  XRenderSetPictureClipRectangles: XRenderSetPictureClipRectanglesProc

proc loadRender() =
  ## libXrender, when the system has it (once: see above).
  if gRenderTried: return
  gRenderTried = true
  let render = loadOptional("libXrender.so.1", "libXrender.so")
  if render != nil:
    template get(f: untyped; name: string) =
      f = cast[typeof(f)](render.symAddr(name))
    get(XRenderFindStandardFormat, "XRenderFindStandardFormat")
    get(XRenderFindVisualFormat, "XRenderFindVisualFormat")
    get(XRenderCreatePicture, "XRenderCreatePicture")
    get(XRenderFreePicture, "XRenderFreePicture")
    get(XRenderComposite, "XRenderComposite")
    get(XRenderFillRectangle, "XRenderFillRectangle")
    get(XRenderSetPictureClipRectangles, "XRenderSetPictureClipRectangles")
    gRender = XRenderFindStandardFormat != nil and XRenderFindVisualFormat != nil and
              XRenderCreatePicture != nil and XRenderFreePicture != nil and
              XRenderComposite != nil and XRenderFillRectangle != nil and
              XRenderSetPictureClipRectangles != nil

proc loadXft() =
  ## libXft, when the system has it (once: see above).
  if gXftTried: return
  gXftTried = true
  let xft = loadOptional("libXft.so.2", "libXft.so")
  if xft != nil:
    template get(f: untyped; name: string) =
      f = cast[typeof(f)](xft.symAddr(name))
    get(XftFontOpenName, "XftFontOpenName")
    get(XftFontClose, "XftFontClose")
    get(XftDrawCreate, "XftDrawCreate")
    get(XftDrawDestroy, "XftDrawDestroy")
    get(XftDrawStringUtf8, "XftDrawStringUtf8")
    get(XftTextExtentsUtf8, "XftTextExtentsUtf8")
    get(XftDrawCreateAlpha, "XftDrawCreateAlpha")
    get(XftDrawRect, "XftDrawRect")
    get(XftDrawSetClipRectangles, "XftDrawSetClipRectangles")
    get(XftDrawSetClip, "XftDrawSetClip")
    gXft = XftFontOpenName != nil and XftFontClose != nil and XftDrawCreate != nil and
           XftDrawDestroy != nil and XftDrawStringUtf8 != nil and XftTextExtentsUtf8 != nil and
           XftDrawCreateAlpha != nil and XftDrawRect != nil and XftDrawSetClipRectangles != nil and
           XftDrawSetClip != nil

var
  rgbaClipActive: bool
  rgbaClip: XRectangle

var gGpu = false    ## the window is drawn with OpenGL

var gEventWindow = 0   ## the window the X event being read is for (`Event.window`)
var gShmState = 0      ## MIT-SHM: 0 not tried, 1 working, -1 not to be had

var gEventTime: uint32     # (the X event being read: its server time, ms; 0 none)

proc systemTime(t: uint32): int64 =
  ## An X server's time -- milliseconds of its monotonic clock, 32 bits -- in this
  ## program's (CLOCK_MONOTONIC): on Linux the server keeps the same clock; one
  ## that is not within 2 s before now (another machine's server) is not known: 0
  if t == 0: return 0
  let now = getMonoTime().ticks div 1_000_000
  let ago = int64((uint32(now and 0xFFFFFFFF) - t) and 0xFFFFFFFF'u32)
  if ago < 2000: now - ago else: 0

proc pushEvent(e: input.Event) =
  var e = e
  e.window = gEventWindow
  if e.time == 0 and e.kind in {KeyDownEvent, KeyUpEvent, TextInputEvent, MouseDownEvent, MouseUpEvent,
                                MouseMoveEvent, MouseWheelEvent}:
    e.time = systemTime(gEventTime)
  # (0.99.26: a move's own place in time -- the newest's, where `time` keeps the first's)
  if e.kind == MouseMoveEvent and e.moveUs == 0: e.moveUs = e.time * 1000
  # Pointer motion is coalesced: X11 sends one event per hardware sample --
  # a thousand a second with the mice that report that fast -- and a host that
  # repaints per event would repaint a thousand times to follow one sweep of
  # the pointer. Only the newest position is of any use, so a motion that
  # arrives behind another that nobody has read yet replaces it. Anything
  # else in between (a click, a key) ends the run and is kept in order.
  if e.kind == MouseMoveEvent and eventQueue.len > 0 and
     eventQueue[^1].kind == MouseMoveEvent and eventQueue[^1].window == e.window:
    # (the first one's time kept: the move waited since then)
    if eventQueue[^1].time != 0 and e.time != 0: e.time = eventQueue[^1].time
    eventQueue[^1] = e
  else:
    eventQueue.add e

# ---- Frame de-duplication ----
#
# What puts a frame on screen is a copy of the whole back pixmap over the
# window, and that copy is the expensive half of drawing one: a maximized
# window on a large display is ten megapixels for the X server to read and
# write, and every one of them is damage the compositor then has to work
# through. An app written as a redraw-and-present loop asks for that copy
# once per turn of the loop whether or not the turn had anything new to show,
# and most turns do not -- a caret that did not blink, a progress line that
# still says what it said thirty milliseconds ago, a timeout that expired
# with nothing behind it.
#
# So the driver checksums the drawing. Everything that can change a pixel of
# the back pixmap folds its arguments into a running hash, and `x11Refresh`
# skips the copy when the hash matches the picture the window is already
# showing: the same calls with the same arguments in the same order cannot
# have produced a different picture, so the copy that is skipped is provably
# the window onto itself. Nothing else depends on it -- `Expose` repaints
# from the pixmap on its own, so a window that was covered still comes back,
# and a resize throws the pixmap away and forces the next copy.

const FrameHashSeed = 0xcbf29ce484222325'u64

var
  gFrameHash = FrameHashSeed  ## the frame being drawn now
  gShownHash = FrameHashSeed  ## the frame the window is showing
  gFrameForced = true         ## the window is showing nothing yet

var
  gDamage: coords.Rect        ## what pictures were put on the back buffer this frame
  gDamageAll = false          ## ... or something drawn that was not one
  gBlitSerial = 0'u64


proc takeFocusBack() =
  ## A press in the window while the keyboard is in a window of another
  ## program put inside it (a web view): the keyboard comes back.
  var focus: XID
  var revert: cint
  discard XGetInputFocus(gDisplay, focus, revert)
  if focus == gWindow or focus == None or focus <= 1: return     # (1: PointerRoot)
  var w = focus
  for _ in 0 ..< 8:
    var root, parent: XID
    var kids: pointer
    var n: cuint
    if XQueryTree(gDisplay, w, root, parent, kids, n) == 0: return
    if kids != nil: discard XFree(kids)
    if parent == gWindow:
      discard XSetInputFocus(gDisplay, gWindow, RevertToParent, CurrentTime)
      return
    if parent == None or parent == root: return
    w = parent

proc x11Wake*() = pushEvent(input.Event(kind: NoEvent))
  ## Wakes whoever waits for the driver's events (an empty event, `NoEvent`):
  ## an `x11EventHook` changed something the window should show.

proc damage(x, y, w, h: int) =
  ## A picture put at `x`, `y`: that part of the window is copied at the
  ## refresh (not all of it), and the frame is not the one shown.
  inc gBlitSerial
  if w <= 0 or h <= 0: return
  if gDamage.w <= 0 or gDamage.h <= 0:
    gDamage = coords.Rect(x: x, y: y, w: w, h: h)
  else:
    let x0 = min(gDamage.x, x)
    let y0 = min(gDamage.y, y)
    let x1 = max(gDamage.x + gDamage.w, x + w)
    let y1 = max(gDamage.y + gDamage.h, y + h)
    gDamage = coords.Rect(x: x0, y: y0, w: x1 - x0, h: y1 - y0)

proc mixFrame(x: uint64) {.inline.} =
  var h = (gFrameHash xor x) * 0x9E3779B97F4A7C15'u64
  gFrameHash = h xor (h shr 29)

proc mixFrame(x: int) {.inline.} =
  mixFrame(cast[uint64](x))

proc mixFrame(c: screen.Color) {.inline.} =
  mixFrame(c.r.uint64 or (c.g.uint64 shl 8) or
           (c.b.uint64 shl 16) or (c.a.uint64 shl 24))

proc mixFrameText(t: cstring; len: cint) =
  let bytes = cast[ptr UncheckedArray[char]](t)
  for i in 0 ..< len.int: mixFrame(bytes[i].uint64)

# ---- Back-buffer management ----

proc recreateBackBuffer() =
  loadRender()
  if gBackPixmap != None:
    if gXftDraw != nil: XftDrawDestroy(gXftDraw)
    gXftDraw = nil
    discard XFreePixmap(gDisplay, gBackPixmap)
  gBackPixmap = XCreatePixmap(gDisplay, gWindow,
    gWidth.cuint, gHeight.cuint, gDepth.cuint)
  # Clear to black
  discard XSetForeground(gDisplay, gGC, 0)
  discard XFillRectangle(gDisplay, gBackPixmap, gGC, 0, 0,
    gWidth.cuint, gHeight.cuint)
  # A new pixmap is a new window: whatever the next frame hashes to, it has
  # never been on screen.
  gFrameForced = true

# ---- Key translation ----

proc translateKeySym(ks: XKeySym): input.KeyCode {.inline.} = keyOfSym(ks.uint)

proc XLookupKeysym(ev: ptr XKeyEvent; index: cint): XKeySym
  {.cdecl, dynlib: libX11, importc.}
proc XkbKeycodeToKeysym(dpy: pointer; kc: uint8; group, level: cint): XKeySym
  {.cdecl, dynlib: libX11, importc.}

proc keyOf(ev: XKeyEvent; ks: XKeySym): input.KeyCode =
  ## The key of a press or a release: what the layout in use types on it
  ## (`ks`); else -- a letter of another script (Cyrillic, Greek, Arabic,
  ## Hebrew...), or a digit AZERTY types with Shift -- what it is in the
  ## first layout (Latin, as a rule), unshifted or shifted, so that Ctrl+C,
  ## Ctrl+Z and Ctrl+1 are the same keys whatever the layout. (The text it
  ## types is left as it is.)
  result = translateKeySym(ks)
  if result != KeyNone: return
  var e = ev
  result = translateKeySym(XLookupKeysym(addr e, 0))
  if result != KeyNone or ev.keycode > 255: return
  for group in 0 .. 3:
    for level in 0 .. 1:
      let other = XkbKeycodeToKeysym(gDisplay, uint8(ev.keycode), group.cint, level.cint)
      if other != 0:
        result = translateKeySym(other)
        if result != KeyNone: return
  # (a layout of another script alone, no Latin one with it: a letter's or
  # a digit's place on a US keyboard -- evdev's key codes, XWayland's and
  # Xorg's -- as Windows has them)
  const usRow = "qwertyuiop....asdfghjkl.....zxcvbnm"   # key codes 24 ..
  let kc = ev.keycode.int
  if kc in 10 .. 19:
    result = if kc == 19: Key0 else: input.KeyCode(ord(Key1) + kc - 10)
  elif kc >= 24 and kc < 24 + usRow.len and usRow[kc - 24] in 'a' .. 'z':
    result = input.KeyCode(ord(KeyA) + ord(usRow[kc - 24]) - ord('a'))

proc translateMods(state: cuint): set[Modifier] =
  result = {}
  if (state and ShiftMask) != 0: result.incl ShiftPressed
  if (state and ControlMask) != 0: result.incl CtrlPressed
  if (state and Mod1Mask) != 0: result.incl AltPressed
  if (state and Mod4Mask) != 0: result.incl GuiPressed

proc modsAfter(state: cuint; ks: XKeySym; down: bool): set[Modifier] =
  ## X reports the modifiers as they were before the event; for a modifier
  ## key itself this is what they are after it.
  result = translateMods(state)
  let m = case int(ks)
          of 0xffe1, 0xffe2: ShiftPressed
          of 0xffe3, 0xffe4: CtrlPressed
          of 0xffe7, 0xffe8, 0xffe9, 0xffea: AltPressed
          of 0xffeb, 0xffec: GuiPressed
          else: return
  if down: result.incl m else: result.excl m

proc translateButton(button: cuint): MouseButton =
  case button
  of Button1: LeftButton
  of Button3: RightButton
  of Button2: MiddleButton
  of 8: BackButton
  of 9: ForwardButton
  else: LeftButton

# ---- Clipboard handling ----

proc latin1Of(s: string): string =
  ## UTF-8 as ISO 8859-1 (`STRING`, what old programs ask for): a character
  ## beyond it as "?".
  var i = 0
  while i < s.len:
    let b = s[i].uint8
    var c: uint32
    var n = 1
    if b < 0x80: c = b
    elif b >= 0xC0 and b < 0xE0 and i + 1 < s.len:
      c = ((b.uint32 and 0x1F) shl 6) or (s[i + 1].uint32 and 0x3F)
      n = 2
    else:
      c = 0x100
      n = if b >= 0xF0: 4 elif b >= 0xE0: 3 else: 1
    result.add(if c <= 0xFF: char(c) else: '?')
    i += n

proc utf8OfLatin1(s: string): string =
  ## ISO 8859-1 (`STRING`) as UTF-8.
  for ch in s:
    let b = ch.uint8
    if b < 0x80:
      result.add ch
    else:
      result.add char(0xC0'u8 or (b shr 6))
      result.add char(0x80'u8 or (b and 0x3F))

proc handleSelectionRequest(req: XSelectionRequestEvent) =
  var ev {.noinit.}: XEvent
  zeroMem(addr ev, sizeof(XEvent))
  ev.xselection.theType = SelectionNotify
  ev.xselection.requestor = req.requestor
  ev.xselection.selection = req.selection
  ev.xselection.target = req.target
  ev.xselection.time = req.time

  if gClipboardPng.len > 0 and (req.target == gImagePng or req.target == gTargets):
    # (a picture: as PNG only)
    if req.target == gImagePng:
      discard XChangeProperty(gDisplay, req.requestor, req.property,
        gImagePng, 8, PropModeReplace, cast[pointer](cstr(gClipboardPng)), gClipboardPng.len.cint)
    else:
      var targets = [gImagePng, gTargets]
      discard XChangeProperty(gDisplay, req.requestor, req.property,
        XA_ATOM, 32, PropModeReplace, addr targets[0], 2)
    ev.xselection.property = req.property
  elif gClipboardPng.len > 0:
    ev.xselection.property = None
  elif req.target == gTextHtml and gClipboardHtml.len > 0:
    discard XChangeProperty(gDisplay, req.requestor, req.property,
      gTextHtml, 8, PropModeReplace, cast[pointer](cstr(gClipboardHtml)), gClipboardHtml.len.cint)
    ev.xselection.property = req.property
  elif req.target == gUtf8String:
    discard XChangeProperty(gDisplay, req.requestor, req.property,
      gUtf8String, 8, PropModeReplace,
      cast[pointer](cstr(gClipboardText)), gClipboardText.len.cint)
    ev.xselection.property = req.property
  elif req.target == XA_STRING:
    # (an old program's: Latin-1, as it says)
    var latin = latin1Of(gClipboardText)
    discard XChangeProperty(gDisplay, req.requestor, req.property,
      XA_STRING, 8, PropModeReplace, cast[pointer](cstr(latin)), latin.len.cint)
    ev.xselection.property = req.property
  elif req.target == gTargets:
    var targets = [gUtf8String, XA_STRING, gTargets, gTextHtml]
    discard XChangeProperty(gDisplay, req.requestor, req.property,
      XA_ATOM, 32, PropModeReplace,
      addr targets[0], if gClipboardHtml.len > 0: 4 else: 3)
    ev.xselection.property = req.property
  else:
    ev.xselection.property = None

  discard XSendEvent(gDisplay, req.requestor, 0, 0, addr ev)

# ---- shortcuts from the whole desktop (XGrabKey on the root window) ----

var gGlobalKeys: seq[tuple[id: int; keycode: cint; mods: cuint]]

const LockMasks = [0'u32, 2'u32, 16'u32, 18'u32]   # (none, Caps Lock, Num Lock, both)

proc x11RegisterGlobalKey(id: int; key: input.KeyCode; mods: set[Modifier]): bool =
  if gDisplay == nil or key == KeyNone: return false
  var ks = 0'u
  for k in 0x20'u .. 0x7e'u:
    if keyOfSym(k) == key:
      ks = k
      break
  if ks == 0:
    for k in 0xff00'u .. 0xffff'u:
      if keyOfSym(k) == key:
        ks = k
        break
  if ks == 0: return false
  let kc = XKeysymToKeycode(gDisplay, culong(ks)).cint
  if kc == 0: return false
  var m = 0'u32
  if ShiftPressed in mods: m = m or ShiftMask.uint32
  if CtrlPressed in mods: m = m or ControlMask.uint32
  if AltPressed in mods: m = m or Mod1Mask.uint32
  if GuiPressed in mods: m = m or Mod4Mask.uint32
  let root = XRootWindow(gDisplay, gScreen)
  for lock in LockMasks:
    discard XGrabKey(gDisplay, kc, cuint(m or lock), root, 1, GrabModeAsync, GrabModeAsync)
  discard XFlush(gDisplay)
  gGlobalKeys.add (id, kc, cuint(m))
  true

proc x11UnregisterGlobalKey(id: int) =
  if gDisplay == nil: return
  let root = XRootWindow(gDisplay, gScreen)
  for i in countdown(gGlobalKeys.high, 0):
    let g = gGlobalKeys[i]
    if g.id == id:
      for lock in LockMasks: discard XUngrabKey(gDisplay, g.keycode, cuint(g.mods.uint32 or lock), root)
      gGlobalKeys.delete(i)
  discard XFlush(gDisplay)

proc globalHit(k: XKeyEvent): bool =
  ## (a key on the root window, one of our shortcuts: told as such)
  if gGlobalKeys.len == 0 or k.window == gWindow: return false
  let m = k.state and cuint(ShiftMask or ControlMask or Mod1Mask or Mod4Mask)
  for g in gGlobalKeys:
    if g.keycode == k.keycode.cint and g.mods == m:
      pushEvent(input.Event(kind: GlobalKeyEvent, x: g.id))
      return true

# ---- Event processing ----

var gRepeatsPaired = true
  ## Whether the server still sends a held key's auto-repeat as release/press
  ## pairs -- set once, by asking for XKB's detectable auto-repeat.

proc isAutoRepeatRelease(xev: XEvent): bool =
  ## A release that auto-repeat made up: the very next event is a press of
  ## the same key with the same timestamp. Only asked where the server could
  ## not be told to leave those out, and only of an event straight off the
  ## queue: an input method that wants releases takes them in through
  ## `XFilterEvent` and hands them back later, by which time the press that
  ## came with a made-up one is no longer next to it.
  if not gRepeatsPaired or XPending(gDisplay) == 0: return false
  var next {.noinit.}: XEvent
  discard XPeekEvent(gDisplay, addr next)
  result = next.xkey.theType == KeyPress and
           next.xkey.keycode == xev.xkey.keycode and
           next.xkey.time == xev.xkey.time

var lastClickTime: XTime
var lastClickX, lastClickY: int
var clickCount: int
var lastClickButton: cuint      ## (clicks are counted for one button at a time)

# ---- Pen tablets (XInput 2) ----
#
# The mouse path is left as it is: clicks and motion still come as the core
# events above, from the master pointer, whatever moved it. What a pen adds
# -- pressure, lean, turn, its eraser end -- only XInput 2 carries, in the
# valuators of the tablet's own (slave) device. So the window asks for the
# XInput 2 motion and buttons of the tablet devices only; asking for a slave
# device's events does not take the core events away (those come from the
# master), and the server sends the slave's event first, then the master's
# core event made from it with the same timestamp. The newest pen state is
# kept, and a core event of that very time is the pen's.
#
# libXi is opened at run time, and only used if it is there: nothing new is
# needed to build or to start.

type
  XIEventMask {.pure.} = object
    deviceid: cint
    mask_len: cint
    mask: ptr uint8

  XIAnyClassInfo {.pure.} = object
    theType: cint
    sourceid: cint

  XIValuatorClassInfo {.pure.} = object
    theType: cint
    sourceid: cint
    number: cint
    label: Atom
    min, max, value: cdouble
    resolution: cint
    mode: cint

  XIDeviceInfo {.pure.} = object
    deviceid: cint
    name: cstring
    use: cint
    attachment: cint
    enabled: XBool
    num_classes: cint
    classes: ptr UncheckedArray[ptr XIAnyClassInfo]

  XIButtonState {.pure.} = object
    mask_len: cint
    mask: ptr uint8

  XIValuatorState {.pure.} = object
    mask_len: cint
    mask: ptr UncheckedArray[uint8]
    values: ptr UncheckedArray[float64]

  XIModifierState {.pure.} = object
    base, latched, locked, effective: cint

  XIDeviceEvent {.pure.} = object
    theType: cint
    serial: culong
    send_event: XBool
    display: pointer
    extension: cint
    evtype: cint
    time: XTime
    deviceid, sourceid, detail: cint
    root, event, child: XID
    root_x, root_y, event_x, event_y: cdouble
    flags: cint
    buttons: XIButtonState
    valuators: XIValuatorState
    mods: XIModifierState
    group: XIModifierState

  XIPinchEvent {.pure.} = object
    theType: cint
    serial: culong
    send_event: XBool
    display: pointer
    extension: cint
    evtype: cint
    time: XTime
    deviceid, sourceid, detail: cint
    root, event, child: XID
    root_x, root_y, event_x, event_y: cdouble
    delta_x, delta_y, plain_x, plain_y: cdouble
    scale, delta_angle: cdouble       # (against the beginning; degrees since the last, clockwise)
    flags: cint
    mods, group: XIModifierState

  XDeviceInfoXI1 {.pure.} = object
    ## XInput 1's `XDeviceInfo`: what is left of a device's type ("ERASER").
    id: XID
    devType: Atom
    name: cstring
    num_classes: cint
    use: cint
    inputclassinfo: pointer

  XErrorHandler = proc (d: pointer; e: pointer): cint {.cdecl.}
  XIQueryDeviceProc = proc (d: pointer; id: cint;
                            n: ptr cint): ptr UncheckedArray[XIDeviceInfo] {.cdecl.}
  XIFreeProc = proc (p: pointer) {.cdecl.}
  XISelectEventsProc = proc (d: pointer; w: XID; masks: ptr XIEventMask; n: cint): cint {.cdecl.}
  XListInputDevicesProc = proc (d: pointer;
                                n: ptr cint): ptr UncheckedArray[XDeviceInfoXI1] {.cdecl.}
  XGetEventDataProc = proc (d: pointer; c: ptr XGenericEventCookie): XBool {.cdecl.}
  XFreeEventDataProc = proc (d: pointer; c: ptr XGenericEventCookie) {.cdecl.}

const
  XIAllDevices = 0.cint
  XISlavePointer = 3.cint
  XIValuatorClass = 2.cint
  XI_ButtonPress = 4.cint
  XI_ButtonRelease = 5.cint
  XI_Motion = 6.cint
  XI_HierarchyChanged = 11.cint
  XI_PinchBegin = 27.cint       # (0.99.63, XInput 2.4: two fingers on a touch pad)
  XI_PinchUpdate = 28.cint
  XI_PinchEnd = 29.cint
  XITouchClass = 8.cint         # (a touch screen's or a touch pad's class, XInput 2.2)
  XIDirectTouch = 1.cint        # (... a screen's: the finger is where it touches)
  XIScrollClass = 3.cint        # (a device's valuator that scrolls, XInput 2.1)
  XIPointerEmulated = 0x10000.cint
    # (an event the server made from a finger, for the clients that did not ask for touches)

type
  XITouchClassInfo {.pure.} = object
    theType, sourceid, mode, num_touches: cint
  XIScrollClassInfo {.pure.} = object
    theType, sourceid, number, scroll_type: cint    # (`scroll_type` 1 up and down, 2 sideways)
    increment: cdouble                              # (what its valuator moves a notch)
    flags: cint

proc XQueryExtension(dpy: pointer; name: cstring;
                     major, firstEvent, firstError: ptr cint): XBool
  {.cdecl, dynlib: libX11, importc.}
proc XSync(dpy: pointer; discardEvents: XBool): cint
  {.cdecl, dynlib: libX11, importc.}
proc XSetErrorHandler(handler: XErrorHandler): XErrorHandler
  {.cdecl, dynlib: libX11, importc.}

var
  gXiOpcode: cint = 0   ## XInput's major opcode; 0: pens are not followed
  gXiQueryDevice: XIQueryDeviceProc
  gXiFreeDeviceInfo: XIFreeProc
  gXiSelectEvents: XISelectEventsProc
  gXListInputDevices: XListInputDevicesProc
  gXFreeDeviceList: XIFreeProc
  gXGetEventData: XGetEventDataProc
  gXFreeEventData: XFreeEventDataProc
  gTablets: seq[TabletDevice]
  gPenTablet = -1       ## the tablet the newest pen event came from
  gPenTime: XTime       ## ... and its time: the core event of that time is the pen's
  gTouchScreens: seq[cint]   ## (touch screens' devices: their pointer events made from a finger)
  gPinches = false      ## (0.99.63: the server tells of a touch pad's pinches)
  gPad: PadPinch
  gPadScale = 1.0
  gFingerTime: XTime    ## ... the newest of those: the core event of that time is a finger's
  gScrollers: seq[SmoothScroller]   ## (0.99.48) touch pads and fine wheels, which scroll in parts of a notch
  gSmoothTime: XTime    ## ... when one last did: the wheel buttons the server makes of it are not taken
  gSmoothAcc: array[2, float]       ## ... parts of a notch kept

proc ignoreXError(d: pointer; e: pointer): cint {.cdecl.} = 0

proc scanTablets() =
  ## Which input devices are pens (and which of those an eraser end), and
  ## asks for their XInput 2 events on the window. Again whenever devices
  ## come and go (xf86-input-libinput makes a pen's device the first time
  ## the pen comes near).
  gTablets.setLen(0)
  gTouchScreens.setLen(0)
  gScrollers.setLen(0)
  gPenTablet = -1
  var labels: array[PenAxisLabels.len, Atom]
  for i in 0 ..< PenAxisLabels.len:
    labels[i] = XInternAtom(gDisplay, cstring(PenAxisLabels[i]), 1)
  let eraserType = XInternAtom(gDisplay, "ERASER", 1)
  var n: cint = 0
  let infos = gXiQueryDevice(gDisplay, XIAllDevices, addr n)
  if infos != nil:
    for i in 0 ..< n.int:
      if infos[i].use != XISlavePointer or infos[i].name == nil: continue
      for c in 0 ..< infos[i].num_classes.int:
        # (a touch screen: its events made from a finger say so -- the core event after it of the
        # same time is a finger's, Jamra's)
        let cls = infos[i].classes[c]
        if cls != nil and cls.theType == XITouchClass and
           cast[ptr XITouchClassInfo](cls).mode == XIDirectTouch:
          gTouchScreens.add infos[i].deviceid
          break
      var sc = SmoothScroller(id: infos[i].deviceid.int)
      for c in 0 ..< infos[i].num_classes.int:
        let cls = infos[i].classes[c]
        if cls == nil or cls.theType != XIScrollClass: continue
        let s = cast[ptr XIScrollClassInfo](cls)
        if s.scroll_type in 1.cint .. 2.cint and s.increment != 0:
          sc.axes[s.scroll_type - 1] = ScrollAxis(number: s.number.int, notch: s.increment, on: true)
      if sc.axes[0].on or sc.axes[1].on: gScrollers.add sc
      var t = newTabletDevice(infos[i].deviceid.int, $infos[i].name)
      for c in 0 ..< infos[i].num_classes.int:
        let cls = infos[i].classes[c]
        if cls == nil or cls.theType != XIValuatorClass: continue
        let v = cast[ptr XIValuatorClassInfo](cls)
        if v.label == None: continue
        for k in 0 ..< labels.len:
          if labels[k] != None and v.label == labels[k]:
            t.addValuator(PenAxisLabels[k], v.number.int, v.min, v.max, v.value)
      if t.isTablet:
        t.eraser = isEraserName(t.name)
        gTablets.add t
    gXiFreeDeviceInfo(infos)
  if gTablets.len > 0 and eraserType != None and gXListInputDevices != nil:
    # XInput 1 still knows a device's type: the Wacom driver's "ERASER".
    var m: cint = 0
    let list = gXListInputDevices(gDisplay, addr m)
    if list != nil:
      for i in 0 ..< m.int:
        if list[i].devType != eraserType: continue
        for t in gTablets.mitems:
          if XID(t.id) == list[i].id: t.eraser = true
      gXFreeDeviceList(list)
  # Devices coming and going, and the motion and buttons of each pen.
  var devs: seq[cint]
  for t in gTablets: devs.add t.id.cint
  for d in gTouchScreens:
    if d notin devs: devs.add d
  for s in gScrollers:
    if s.id.cint notin devs: devs.add s.id.cint
  var bits = newSeq[uint8](4 * (devs.len + 1))
  var masks = newSeq[XIEventMask](devs.len + 1)
  bits[XI_HierarchyChanged shr 3] = uint8(1 shl (XI_HierarchyChanged and 7))
  masks[0] = XIEventMask(deviceid: XIAllDevices, mask_len: 4, mask: addr bits[0])
  for i in 0 ..< devs.len:
    let o = 4 * (i + 1)
    for ev in [XI_ButtonPress, XI_ButtonRelease, XI_Motion]:
      bits[o + (ev shr 3)] = bits[o + (ev shr 3)] or uint8(1 shl (ev and 7))
    var pad = false
    for s in gScrollers: pad = pad or s.id.cint == devs[i]
    if gPinches and pad:
      for ev in [XI_PinchBegin, XI_PinchUpdate, XI_PinchEnd]:
        bits[o + (ev shr 3)] = bits[o + (ev shr 3)] or uint8(1 shl (ev and 7))
    masks[i + 1] = XIEventMask(deviceid: devs[i], mask_len: 4, mask: addr bits[o])
  # A device that went away in the meantime is an X error, which by default
  # ends the program: not this one.
  discard XSync(gDisplay, 0)
  let previous = XSetErrorHandler(ignoreXError)
  discard gXiSelectEvents(gDisplay, gWindow, addr masks[0], masks.len.cint)
  discard XSync(gDisplay, 0)
  discard XSetErrorHandler(previous)

proc startPenInput() =
  ## Follows pen tablets when the X server and libXi can (XInput 2).
  let lib = loadOptional("libXi.so.6", "libXi.so")
  if lib == nil: return
  let x11 = loadOptional("libX11.so.6", "libX11.so")
  if x11 == nil: return
  type QueryVersion = proc (d: pointer; major, minor: ptr cint): XStatus {.cdecl.}
  let queryVersion = cast[QueryVersion](lib.symAddr("XIQueryVersion"))
  gXiQueryDevice = cast[XIQueryDeviceProc](lib.symAddr("XIQueryDevice"))
  gXiFreeDeviceInfo = cast[XIFreeProc](lib.symAddr("XIFreeDeviceInfo"))
  gXiSelectEvents = cast[XISelectEventsProc](lib.symAddr("XISelectEvents"))
  gXListInputDevices = cast[XListInputDevicesProc](lib.symAddr("XListInputDevices"))
  gXFreeDeviceList = cast[XIFreeProc](lib.symAddr("XFreeDeviceList"))
  gXGetEventData = cast[XGetEventDataProc](x11.symAddr("XGetEventData"))
  gXFreeEventData = cast[XFreeEventDataProc](x11.symAddr("XFreeEventData"))
  if queryVersion == nil or gXiQueryDevice == nil or gXiFreeDeviceInfo == nil or
     gXiSelectEvents == nil or gXGetEventData == nil or gXFreeEventData == nil or
     gXFreeDeviceList == nil:
    return
  var opcode, firstEvent, firstError: cint
  if XQueryExtension(gDisplay, "XInputExtension", addr opcode, addr firstEvent,
                     addr firstError) == 0:
    return
  var major: cint = 2
  var minor: cint = 4              # (2.2: touch screens say so, and what a finger made; 2.4: a touch pad's pinch)
  if queryVersion(gDisplay, addr major, addr minor) != 0 or major < 2: return
  gPinches = major > 2 or minor >= 4
  # libXi stays open: it decodes the events from now on.
  gXiOpcode = opcode
  scanTablets()

proc processXiEvent(xev: var XEvent) =
  ## An XInput 2 event: a pen moved, touched or lifted (its state kept for
  ## the core event that follows), or devices came or went.
  if gXGetEventData(gDisplay, addr xev.xcookie) == 0: return
  let evtype = xev.xcookie.evtype
  if evtype in XI_PinchBegin .. XI_PinchEnd:
    let d = cast[ptr XIPinchEvent](xev.xcookie.data)
    let phase = if evtype == XI_PinchBegin: gsBegin elif evtype == XI_PinchEnd: gsEnd else: gsChange
    if phase == gsBegin: gPadScale = 1
    if phase == gsBegin or gPad.on:
      var e = gPad.padPinch(phase, int(d.event_x), int(d.event_y), (if d.scale > 0: d.scale / gPadScale else: 1.0),
                            degToRad(d.delta_angle), d.delta_x, d.delta_y)
      if d.scale > 0: gPadScale = d.scale
      e.hasMods = true
      e.mods = translateMods(cuint(d.mods.effective))
      pushEvent(e)
  if evtype == XI_Motion or evtype == XI_ButtonPress or evtype == XI_ButtonRelease:
    let d = cast[ptr XIDeviceEvent](xev.xcookie.data)
    if (d.flags and XIPointerEmulated) != 0 and d.deviceid in gTouchScreens: gFingerTime = d.time
    if evtype == XI_Motion:
      for s in gScrollers.mitems:
        if s.id != d.deviceid.int: continue
        # (0.99.48: how far the fingers went on the pad, in pixels; they left it: the app glides on.
        # Whole notches are a wheel's, and come as its buttons)
        let r = s.scrolled(d.valuators.mask, d.valuators.mask_len.int, d.valuators.values)
        let lately = gSmoothTime != 0 and d.time - gSmoothTime < 400
        if r.fine or (lately and (r.stopped or r.x != 0 or r.y != 0)):
          gSmoothTime = d.time
          let notch = PadNotch * float(gUiScale) / 100
          var e = input.Event(kind: MouseWheelEvent, hasMods: true, mods: translateMods(cuint(d.mods.effective)))
          e.addPadScroll(gSmoothAcc, r.x * notch, -r.y * notch, notch)
          if r.stopped: e.phase = gsEnd
          pushEvent(e)
        break
    for i in 0 ..< gTablets.len:
      if gTablets[i].id == d.deviceid.int:
        gTablets[i].updateValuators(d.valuators.mask, d.valuators.mask_len.int,
                                    d.valuators.values)
        gPenTablet = i
        gPenTime = d.time
        break
  gXFreeEventData(gDisplay, addr xev.xcookie)
  if evtype == XI_HierarchyChanged: scanTablets()

proc withPen(e: var input.Event; time: XTime; state: cuint) =
  ## A core pointer event that a pen made: how the pen is held. (0.99.45) One a finger made on a
  ## touch screen: `fromFinger`.
  if time != 0 and time == gFingerTime: e.fromFinger = true
  if gPenTablet >= 0 and gPenTablet < gTablets.len and time == gPenTime:
    # (the buttons on a pen's side come as the pointer's second and third, `state`)
    penFromTablet(e, gTablets[gPenTablet],
                  if (state and Button2Mask) != 0: 1 elif (state and Button3Mask) != 0: 2 else: 0)

# ---- The window's frame ----
#
# An app that draws its own title bar and borders asks the window manager for
# a window without decorations (`_MOTIF_WM_HINTS`, which every window manager
# reads). Moving and sizing it stay the window manager's: the app hands it the
# press it got on its title bar or an edge (`_NET_WM_MOVERESIZE`), and the
# window manager drags the window from there -- snapping, edge tiling and all
# -- as from a frame of its own. Maximizing is `_NET_WM_STATE`, the same
# request a panel's button sends, so the panels stay in view. Wayland desktops
# run the window through XWayland, whose window manager (Mutter, KWin...) does
# the same.
#
# With no window manager that does these (none at all -- an X server that
# shows one app, a kiosk -- or one without EWMH), the driver does them: the
# window follows the pointer, which it holds until the button is let go, or
# the arrow keys; maximized, it takes the screen (`_NET_WORKAREA`, when a
# panel says what is left of it). The app's loop runs on meanwhile.

proc atomsOf(w: XID; prop: Atom): seq[Atom] =
  ## The atoms in a window's property of type ATOM (`_NET_WM_STATE`...).
  var actualType: Atom
  var actualFormat: cint
  var n, after: culong
  var data: pointer
  if XGetWindowProperty(gDisplay, w, prop, 0, 1024, 0, XA_ATOM,
                        addr actualType, addr actualFormat, addr n, addr after,
                        addr data) == 0 and data != nil:
    # (format 32 comes as C longs)
    let items = cast[ptr UncheckedArray[clong]](data)
    if actualFormat == 32:
      for i in 0 ..< n.int: result.add Atom(items[i])
    discard XFree(data)

proc readMaximized(): bool =
  if gDisplay == nil or gWindow == None or gNetWmState == 0: return false
  let st = atomsOf(gWindow, gNetWmState)
  XInternAtom(gDisplay, "_NET_WM_STATE_MAXIMIZED_HORZ", 0) in st and
    XInternAtom(gDisplay, "_NET_WM_STATE_MAXIMIZED_VERT", 0) in st

var
  gHidden = false       ## (minimized: told to the app once each way)
  gUnmapped = false     ## (taken off the screen: ICCCM's minimized)
  gCovered = false      ## (other windows over all of it: VisibilityFullyObscured;
                        ## a compositing window manager never says so)

proc readHidden(): bool =
  ## (the window manager says it is minimized: _NET_WM_STATE_HIDDEN)
  if gDisplay == nil or gWindow == None or gNetWmState == 0: return false
  XInternAtom(gDisplay, "_NET_WM_STATE_HIDDEN", 0) in atomsOf(gWindow, gNetWmState)

proc tellHidden() =
  let hidden = gUnmapped or gCovered or readHidden()
  if hidden != gHidden:
    gHidden = hidden
    pushEvent(input.Event(kind: (if hidden: WindowHiddenEvent else: WindowShownEvent)))

proc sendWmState(add: bool; a, b: Atom) =
  ## Ask the window manager to add or remove states (the EWMH message, to
  ## the root window; only once the window is mapped).
  var ev = XEvent()
  ev.xclient.theType = ClientMessage
  ev.xclient.window = gWindow
  ev.xclient.message_type = XInternAtom(gDisplay, "_NET_WM_STATE", 0)
  ev.xclient.format = 32
  ev.xclient.data[0] = (if add: 1 else: 0)    # _NET_WM_STATE_ADD / _REMOVE
  ev.xclient.data[1] = a.clong
  ev.xclient.data[2] = b.clong
  ev.xclient.data[3] = 1  # a normal application, per the spec's source field
  discard XSendEvent(gDisplay, XRootWindow(gDisplay, gScreen), 0,
                     (SubstructureNotifyMask or SubstructureRedirectMask).clong,
                     addr ev)
  discard XFlush(gDisplay)

proc putFrameHints() =
  ## `_MOTIF_WM_HINTS`: no decorations, or (deleted) what the window manager
  ## gives any window.
  let hints = XInternAtom(gDisplay, "_MOTIF_WM_HINTS", 0)
  if hints == 0: return
  if gSystemFrame:
    discard XDeleteProperty(gDisplay, gWindow, hints)
  else:
    # flags, functions, decorations, input mode, status: the decorations
    # (MWM_HINTS_DECORATIONS) are none
    var v = [clong(2), 0, 0, 0, 0]
    discard XChangeProperty(gDisplay, gWindow, hints, hints, 32,
                            PropModeReplace, addr v[0], 5)

proc putSizeHints(w, h: int; x = 0, y = 0) =
  ## WM_NORMAL_HINTS: a window that keeps its size has its least and its
  ## largest size the same, and window managers then neither size nor
  ## maximize it. A window put where the last run left it (`gPlaced`) says
  ## its place and size are the user's, its inside at that place
  ## (StaticGravity: the frame goes round it, not at it).
  var hints = XSizeHints()
  if not gResizable:
    hints.flags = hints.flags or clong((1 shl 4) or (1 shl 5))     # PMinSize, PMaxSize
    hints.minWidth = w.cint
    hints.maxWidth = w.cint
    hints.minHeight = h.cint
    hints.maxHeight = h.cint
  if gPlaced:
    hints.flags = hints.flags or clong(1 or 2 or 512)   # USPosition, USSize, PWinGravity
    hints.x = x.cint
    hints.y = y.cint
    hints.width = w.cint
    hints.height = h.cint
    hints.winGravity = 10                              # StaticGravity
  XSetWMNormalHints(gDisplay, gWindow, addr hints)

proc wmSupports(name: cstring): bool =
  ## The window manager does what the EWMH atom `name` stands for: it says
  ## so in the root window's `_NET_SUPPORTED`. (None: no window manager, or
  ## one of before EWMH.)
  let a = XInternAtom(gDisplay, name, 0)
  a != 0 and a in atomsOf(XRootWindow(gDisplay, gScreen),
                          XInternAtom(gDisplay, "_NET_SUPPORTED", 0))

proc screenRect(): tuple[x, y, w, h: int] =
  ## Where a window may be, all of it in view: `_NET_WORKAREA`'s first
  ## desktop (the screen without the panels), else the whole screen.
  result = (0, 0, XDisplayWidth(gDisplay, gScreen).int,
            XDisplayHeight(gDisplay, gScreen).int)
  var actualType: Atom
  var actualFormat: cint
  var n, after: culong
  var data: pointer
  let root = XRootWindow(gDisplay, gScreen)
  if XGetWindowProperty(gDisplay, root, XInternAtom(gDisplay, "_NET_WORKAREA", 0),
                        0, 4, 0, XA_CARDINAL, addr actualType, addr actualFormat,
                        addr n, addr after, addr data) == 0 and data != nil:
    let v = cast[ptr UncheckedArray[clong]](data)
    if actualFormat == 32 and n >= 4 and v[2] > 0 and v[3] > 0:
      result = (v[0].int, v[1].int, v[2].int, v[3].int)
    discard XFree(data)

proc windowRect(): tuple[x, y, w, h: int] =
  ## Where the window is on the screen, and its size.
  var child: XID
  var x, y: cint
  discard XTranslateCoordinates(gDisplay, gWindow, XRootWindow(gDisplay, gScreen),
                                0, 0, addr x, addr y, addr child)
  (x.int, y.int, gWidth.int, gHeight.int)

const DeskPixel = 0x008080   ## the desktop's color, Windows 3.1's teal

proc saveWindowState() =
  ## (see `keepWindowPlace`: where the window is and the size it wants, for
  ## the next run of the app; not while it fills the screen or is maximized)
  if not keepsWindowPlace() or gFillScreen or gMaximized: return
  let r = windowRect()
  let size = if gDesk != None: gWant else: (r.w, r.h)
  keepWindowPlace(r.x, r.y, size.w, size.h, gAsked.w, gAsked.h)

proc fitToScreen(sw, sh: int) =
  ## (the screen changed size -- the tablet turned, Termux:X11's window was
  ## made floating or sized: the window keeps its middle where it was, in
  ## proportion; it is made smaller when the screen is, and its size again
  ## once there is room; all of it stays in view. Maximized, it takes the
  ## new screen.)
  if gMaximized:
    discard XMoveResizeWindow(gDisplay, gWindow, 0, 0, sw.cuint, sh.cuint)
    gDeskScreen = (sw, sh)
    return
  let r = windowRect()
  var w = r.w
  var h = r.h
  if gResizable and gWant.w > 0:
    w = min(gWant.w, sw)
    h = min(gWant.h, sh)
  let (ow, oh) = gDeskScreen
  let cx = if ow > 0: (r.x + r.w div 2) * sw div ow else: sw div 2
  let cy = if oh > 0: (r.y + r.h div 2) * sh div oh else: sh div 2
  let x = clamp(cx - w div 2, 0, max(0, sw - w))
  let y = clamp(cy - h div 2, 0, max(0, sh - h))
  if x != r.x or y != r.y or w != r.w or h != r.h:
    discard XMoveResizeWindow(gDisplay, gWindow, x.cint, y.cint, w.cuint, h.cuint)
  gDeskScreen = (sw, sh)

var
  gHand: tuple[on, keyboard: bool; part: WindowPart; px, py, kx, ky: int;
               start: tuple[x, y, w, h: int]; cursor: XID]
    ## a move or a sizing the driver does (no window manager does it): the
    ## part held, where the pointer was, how far the keys went, where the
    ## window was
  gRestoreTo: tuple[x, y, w, h: int]
    ## where the window was before the driver maximized it

const
  HandStep = 8       ## pixels an arrow key moves or sizes the window by
  HandLeast = 48     ## the smallest a window is sized to

proc handPlace(dx, dy: int) =
  ## (the window moved, or its edges, by `dx`, `dy` from where it was)
  let s = gHand.start
  var (x, y, w, h) = s
  let p = gHand.part
  if p == wpCaption:
    x += dx
    y += dy
  else:
    if p in {wpRight, wpTopRight, wpBottomRight}: w = max(HandLeast, s.w + dx)
    if p in {wpLeft, wpTopLeft, wpBottomLeft}:
      w = max(HandLeast, s.w - dx)
      x = s.x + s.w - w
    if p in {wpBottom, wpBottomLeft, wpBottomRight}: h = max(HandLeast, s.h + dy)
    if p in {wpTop, wpTopLeft, wpTopRight}:
      h = max(HandLeast, s.h - dy)
      y = s.y + s.h - h
  discard XMoveResizeWindow(gDisplay, gWindow, x.cint, y.cint, w.cuint, h.cuint)
  discard XFlush(gDisplay)

proc handEnd(keep: bool) =
  ## (done: where it is now, or -- Esc -- back where it was)
  if not keep:
    let s = gHand.start
    discard XMoveResizeWindow(gDisplay, gWindow, s.x.cint, s.y.cint, s.w.cuint, s.h.cuint)
  discard XUngrabPointer(gDisplay, CurrentTime)
  if gHand.keyboard: discard XUngrabKeyboard(gDisplay, CurrentTime)
  # (the cursor is one of the kept ones: not freed)
  gHand.on = false
  gHand.cursor = None
  discard XFlush(gDisplay)

proc cursorFor(c: CursorKind): XID
  ## (below: the cursors, drawn at the screen's scale or the font's)

proc handStart(part: WindowPart; keyboard: bool): bool =
  ## The driver moves or sizes the window from here on: with the pointer,
  ## whose left button is down, until it is let go; or with the arrow keys
  ## until Enter or a click. Esc puts it back. False when it cannot.
  var root, child: XID
  var rx, ry, wx, wy: cint
  var mask: cuint
  discard XQueryPointer(gDisplay, gWindow, addr root, addr child,
                        addr rx, addr ry, addr wx, addr wy, addr mask)
  if not keyboard and (mask and Button1Mask) == 0: return false   # (let go already)
  if gMaximized: return false          # (maximized, it stays where it is)
  if gHand.on: handEnd(true)
  let cursor = cursorFor(case part
    of wpCaption: curMove
    of wpLeft, wpRight: curSizeWE
    of wpTop, wpBottom: curSizeNS
    of wpTopLeft, wpBottomRight: curSizeNWSE
    else: curSizeNESW)
  # (the press's own hold on the pointer becomes this one, with its cursor)
  if XGrabPointer(gDisplay, gWindow, 0,
                  cuint(ButtonPressMask or ButtonReleaseMask or PointerMotionMask),
                  GrabModeAsync, GrabModeAsync, None, cursor, CurrentTime) != GrabSuccess:
    return false
  if keyboard:
    discard XGrabKeyboard(gDisplay, gWindow, 0, GrabModeAsync, GrabModeAsync, CurrentTime)
  gHand = (on: true, keyboard: keyboard, part: part, px: rx.int, py: ry.int,
           kx: 0, ky: 0, start: windowRect(), cursor: cursor)
  discard XFlush(gDisplay)
  true

proc handTakes(xev: var XEvent): bool =
  ## An event of the move or sizing the driver does, taken by it (the
  ## pointer's and the keys' while it goes on; the rest are the app's).
  case xev.theType
  of MotionNotify:
    if not gHand.keyboard:
      handPlace(xev.xmotion.x_root - gHand.px, xev.xmotion.y_root - gHand.py)
    true
  of ButtonPress:
    if gHand.keyboard: handEnd(true)   # (a click ends the keys' move)
    true
  of ButtonRelease:
    if not gHand.keyboard and xev.xbutton.button == Button1: handEnd(true)
    true
  of KeyPress:
    var ks: XKeySym
    discard XLookupString(addr xev.xkey, nil, 0, addr ks, nil)
    case ks.uint
    of XK_Escape: handEnd(false)
    of XK_Return, XK_KP_Enter: handEnd(true)
    of XK_Left, XK_Right, XK_Up, XK_Down:
      if gHand.keyboard:
        if ks.uint == XK_Left: gHand.kx -= HandStep
        elif ks.uint == XK_Right: gHand.kx += HandStep
        elif ks.uint == XK_Up: gHand.ky -= HandStep
        else: gHand.ky += HandStep
        handPlace(gHand.kx, gHand.ky)
    else: discard
    true
  of KeyRelease:
    true
  else:
    false

# ---- Files dropped from a file manager (XDND) ----
#
# The window says it takes drops (`XdndAware`, version 5). A file manager
# dragging over it sends XdndEnter (what it offers), XdndPosition (where;
# answered with XdndStatus: taken as a copy when it offers `text/uri-list`)
# and XdndDrop; the list is then asked for (XdndSelection converted to
# `text/uri-list`), its files become a FileDropEvent, and XdndFinished
# tells the file manager it is done.

type XdndState = object
  source: XID          # the window dragging over this one (None: no drag)
  version: int
  uriList: bool        # it offers text/uri-list
  x, y: int            # where it is, in the window
  dropping: bool       # dropped: the list is being asked for

type XdndAtom = enum
  xaAware, xaEnter, xaPosition, xaStatus, xaLeave, xaDrop, xaFinished,
  xaSelection, xaActionCopy, xaTypeList, xaUriList, xaProperty,
  xaActionMove, xaActionList, xaProxy, xaDelete, xaNull

var
  gXdnd: XdndState
  gXdndAtoms: array[XdndAtom, Atom]   # (interned when the window is made)

proc xa(a: XdndAtom): Atom {.inline.} = gXdndAtoms[a]

proc internXdnd() =
  const names = [cstring"XdndAware", "XdndEnter", "XdndPosition", "XdndStatus",
                 "XdndLeave", "XdndDrop", "XdndFinished", "XdndSelection",
                 "XdndActionCopy", "XdndTypeList", "text/uri-list",
                 "UIRELAYS_DROP", "XdndActionMove", "XdndActionList",
                 "XdndProxy", "DELETE", "NULL"]
  for a in XdndAtom: gXdndAtoms[a] = XInternAtom(gDisplay, names[ord(a)], 0)
  # (version 5 of the protocol)
  var version = clong(5)
  discard XChangeProperty(gDisplay, gWindow, xa(xaAware), XA_ATOM, 32,
                          PropModeReplace, addr version, 1)

proc xdndSend(to: XID; kind: Atom; d1, d2, d3, d4: clong; via = None) =
  ## An XDND message about window `to`, sent to it -- or to `via`, its
  ## proxy.
  var ev = XEvent()
  ev.xclient.theType = ClientMessage
  ev.xclient.window = to
  ev.xclient.message_type = kind
  ev.xclient.format = 32
  ev.xclient.data = [gWindow.clong, d1, d2, d3, d4]
  discard XSendEvent(gDisplay, if via != None: via else: to, 0, 0, addr ev)
  discard XFlush(gDisplay)

proc xdndFinish(accepted: bool) =
  if gXdnd.source != None:
    xdndSend(gXdnd.source, xa(xaFinished), (if accepted: 1 else: 0),
             (if accepted: xa(xaActionCopy).clong else: 0), 0, 0)
  gXdnd = XdndState()

proc xdndMessage(m: XClientMessageEvent) =
  let kind = m.message_type
  let source = XID(m.data[0])
  if kind == xa(xaEnter):
    gXdnd = XdndState(source: source, version: int((m.data[1] shr 24) and 0xFF))
    var offered: seq[Atom]
    if (m.data[1] and 1) != 0:
      offered = atomsOf(source, xa(xaTypeList))      # (more than three)
    else:
      for i in 2 .. 4:
        if m.data[i] != 0: offered.add Atom(m.data[i])
    gXdnd.uriList = xa(xaUriList) in offered
  elif kind == xa(xaPosition):
    if gXdnd.source == None: gXdnd.source = source
    var wx, wy: cint
    var child: XID
    discard XTranslateCoordinates(gDisplay, XRootWindow(gDisplay, gScreen), gWindow,
      cint((m.data[2] shr 16) and 0xFFFF), cint(m.data[2] and 0xFFFF),
      addr wx, addr wy, addr child)
    gXdnd.x = wx.int
    gXdnd.y = wy.int
    # taken (as a copy) anywhere in the window when it offers files
    xdndSend(source, xa(xaStatus), (if gXdnd.uriList: 1 else: 0), 0, 0,
             (if gXdnd.uriList: xa(xaActionCopy).clong else: 0))
  elif kind == xa(xaLeave):
    gXdnd = XdndState()
  elif kind == xa(xaDrop):
    if gXdnd.source == None: gXdnd.source = source
    if gXdnd.uriList:
      gXdnd.dropping = true
      discard XConvertSelection(gDisplay, xa(xaSelection), xa(xaUriList),
        xa(xaProperty), gWindow, (if gXdnd.version >= 1: XTime(m.data[2]) else: CurrentTime))
      discard XFlush(gDisplay)
    else:
      xdndFinish(false)

proc xdndReceive(sel: XSelectionEvent) =
  ## (the dropped list has come: its files as an event)
  var files: seq[string]
  if sel.property != None:
    var actualType: Atom
    var actualFormat: cint
    var n, after: culong
    var data: pointer
    if XGetWindowProperty(gDisplay, gWindow, xa(xaProperty), 0, 1 shl 22, 1, 0,
                          addr actualType, addr actualFormat, addr n, addr after,
                          addr data) == 0 and data != nil:
      if actualFormat == 8:
        var text = newString(n.int)
        if n > 0: copyMem(addr text[0], data, n.int)
        files = filesOfUriList(text)
      discard XFree(data)
  if files.len > 0:
    var root, child: XID
    var rx, ry, wx, wy: cint
    var mask: cuint
    discard XQueryPointer(gDisplay, gWindow, addr root, addr child,
                          addr rx, addr ry, addr wx, addr wy, addr mask)
    pushEvent(input.Event(kind: FileDropEvent, x: gXdnd.x, y: gXdnd.y, files: files,
                          hasMods: true, mods: translateMods(mask)))
  xdndFinish(files.len > 0)

# ---- Files dragged out of the window (XDND, as the source) ----
#
# `dragOut` runs the drag here until the button is let go. The files are
# offered as `text/uri-list` on XdndSelection, and the pointer is grabbed: as
# it moves, the window under it that takes drops (`XdndAware`, or its
# `XdndProxy`) gets XdndEnter, then an XdndPosition at each move -- the next
# only once XdndStatus answered the last: does it take them, as a copy or a
# move -- and XdndLeave when the pointer leaves it. Let go over one that takes
# them, it gets XdndDrop, asks for the list (and for DELETE after a move:
# nothing is deleted here, the file manager moved them) and says
# XdndFinished, waited for a few seconds at most. This window is no target
# of its own drags.

type XdndOut = object
  list: string         # the files, as text/uri-list
  target: XID          # the window under the pointer that takes drops (None: none)
  proxy: XID           # ... where its messages go (None: to it)
  version: int         # ... the protocol's version both speak
  accepted: bool       # ... its last XdndStatus: it takes them
  action: Atom         # ... with this action
  waiting: bool        # an XdndPosition went, its XdndStatus has not come
  waitSince: int
  moved: bool          # ... and the pointer moved meanwhile
  x, y: int            # the pointer, on the screen
  time: XTime          # ... the time it was there
  wanted: Atom         # the action asked for (copy, or move)
  sent: bool           # the list was handed over
  deleted: bool        # ... and DELETE asked for: a move

var
  gOut: XdndOut
  gOutGrab = false     # the pointer is held for the button's release (Esc, back
                       # over the window: the drag ended with the button down)

proc answerDragList(req: XSelectionRequestEvent) =
  ## A program asks for the files of the drag: as text/uri-list, the
  ## targets there are, or DELETE (it moved them).
  var ev = XEvent()
  ev.xselection.theType = SelectionNotify
  ev.xselection.requestor = req.requestor
  ev.xselection.selection = req.selection
  ev.xselection.target = req.target
  ev.xselection.time = req.time
  # (a requestor of ICCCM's first days names no property: the target's name)
  let prop = if req.property != None: req.property else: req.target
  ev.xselection.property = prop
  if req.target == xa(xaUriList) and gOut.list.len > 0:
    discard XChangeProperty(gDisplay, req.requestor, prop, xa(xaUriList), 8,
                            PropModeReplace, addr gOut.list[0], gOut.list.len.cint)
    gOut.sent = true
  elif req.target == gTargets:
    var targets = [gTargets, xa(xaUriList)]
    discard XChangeProperty(gDisplay, req.requestor, prop, XA_ATOM, 32,
                            PropModeReplace, addr targets[0], targets.len.cint)
  elif req.target == xa(xaDelete):
    # (done: a property of type NULL, as ICCCM has it)
    discard XChangeProperty(gDisplay, req.requestor, prop, xa(xaNull), 32,
                            PropModeReplace, nil, 0)
    gOut.deleted = true
  else:
    ev.xselection.property = None
  discard XSendEvent(gDisplay, req.requestor, 0, 0, addr ev)
  discard XFlush(gDisplay)

proc followMonitor()
  ## (below: the window moved; on another monitor's density, the UI follows)

# ---- More windows ----
#
# A program may open windows besides its own (`windowsRelays`): each is a
# top-level X window of the same visual, kept above the program's own
# (WM_TRANSIENT_FOR), with a back pixmap of its own. `x11Target` makes the
# drawing go to one of them: the globals the drawing uses (the window, its
# pixmap, its size, what the frame hashes to) are swapped for its own. Their
# events carry their number; their pixels go up through `blitRGBA` (no
# shared memory, no GPU).

type
  X11Win = object
    id: int
    win, pixmap: XID
    xft: pointer
    w, h: cint
    frameHash, shownHash: uint64
    forced: bool
    damage: coords.Rect
    damageAll: bool

proc XSetTransientForHint(dpy: pointer; w, owner: XID): cint
  {.cdecl, dynlib: libX11, importc.}
proc XRaiseWindow(dpy: pointer; w: XID): cint {.cdecl, dynlib: libX11, importc.}

var
  gWins: seq[X11Win]      ## the windows besides the program's own
  gMainWin: X11Win        ## the program's own, while another is the target
  gTargetId = 0
  gMainShm = 0
  gNextWinId = 1

proc winIndex(id: int): int =
  for i, w in gWins:
    if w.id == id: return i
  -1

proc winOfXid(x: XID): int =
  ## The number of the window `x` (0: the program's own, or none of these).
  for w in gWins:
    if w.win == x: return w.id
  0

proc saveTarget(w: var X11Win) =
  w.win = gWindow
  w.pixmap = gBackPixmap
  w.xft = gXftDraw
  w.w = gWidth
  w.h = gHeight
  w.frameHash = gFrameHash
  w.shownHash = gShownHash
  w.forced = gFrameForced
  w.damage = gDamage
  w.damageAll = gDamageAll

proc loadTarget(w: X11Win) =
  gWindow = w.win
  gBackPixmap = w.pixmap
  gXftDraw = w.xft
  gWidth = w.w
  gHeight = w.h
  gFrameHash = w.frameHash
  gShownHash = w.shownHash
  gFrameForced = w.forced
  gDamage = w.damage
  gDamageAll = w.damageAll

proc x11Target(id: int) =
  ## Drawing goes to window `id` from now on (0: the program's own).
  if id == gTargetId: return
  let to = if id == 0: 0 else: winIndex(id)
  if id != 0 and to < 0: return
  # what is the target now goes back to its place
  if gTargetId == 0:
    saveTarget(gMainWin)
    gMainShm = gShmState
  else:
    let at = winIndex(gTargetId)
    if at >= 0: saveTarget(gWins[at])
  if id == 0:
    loadTarget(gMainWin)
    gShmState = gMainShm
  else:
    loadTarget(gWins[to])
    gShmState = -1                      # (its pixels through XPutImage)
  gTargetId = id

proc newPixmapOf(w: var X11Win) =
  if w.pixmap != None:
    if w.xft != nil: XftDrawDestroy(w.xft)
    w.xft = nil
    discard XFreePixmap(gDisplay, w.pixmap)
  w.pixmap = XCreatePixmap(gDisplay, w.win, max(1, w.w).cuint, max(1, w.h).cuint, gDepth.cuint)
  discard XSetForeground(gDisplay, gGC, 0)
  discard XFillRectangle(gDisplay, w.pixmap, gGC, 0, 0, max(1, w.w).cuint, max(1, w.h).cuint)
  w.forced = true
  w.frameHash = FrameHashSeed
  w.shownHash = FrameHashSeed

var
  gWantArgb = false   ## a window with alpha asked for (`setTransparent` before it is made)
  gArgb = false       ## the windows have alpha: a 32-bit visual, what is behind them shows
  gClearNow = false   ## ... and the frame is clear now (its pixels' alpha is meant)

proc newWindow(dpy: pointer; parent: XID; x, y: cint; w, h: cuint; pixel: culong): XID =
  ## (a window of the app's: of the 32-bit visual when the windows have alpha)
  if not gArgb:
    return XCreateSimpleWindow(dpy, parent, x, y, w, h, 0, pixel, pixel)
  var a = XSetWindowAttributes(backgroundPixel: 0, borderPixel: 0, colormap: gColormap)
  # (CWBackPixel, CWBorderPixel, CWColormap; InputOutput)
  XCreateWindow(dpy, parent, x, y, w, h, 0, 32, 1, gVisual, culong((1 shl 1) or (1 shl 3) or (1 shl 13)),
                addr a)

proc x11OpenWindow(title: string; w, h: int): int =
  ## A window besides the program's own, `w` x `h` pixels; its number.
  if gDisplay == nil or gWindow == None: return 0
  let main = if gTargetId == 0: gWindow else: gMainWin.win
  var x: X11Win
  x.id = gNextWinId
  inc gNextWinId
  x.w = max(1, w).cint
  x.h = max(1, h).cint
  x.win = newWindow(gDisplay, XRootWindow(gDisplay, gScreen), 40, 40,
                    x.w.cuint, x.h.cuint, XBlackPixel(gDisplay, gScreen))
  if x.win == None: return 0
  discard XSelectInput(gDisplay, x.win,
    (ExposureMask or KeyPressMask or KeyReleaseMask or
     ButtonPressMask or ButtonReleaseMask or PointerMotionMask or LeaveWindowMask or
     StructureNotifyMask or FocusChangeMask).clong)
  discard XSetWMProtocols(gDisplay, x.win, addr gWmDeleteWindow, 1)
  discard XSetTransientForHint(gDisplay, x.win, main)
  var latin = latin1Of(title)
  discard XStoreName(gDisplay, x.win, cstr(latin))
  let netName = XInternAtom(gDisplay, "_NET_WM_NAME", 0)
  if netName != 0 and gUtf8String != 0:
    var t = title
    discard XChangeProperty(gDisplay, x.win, netName, gUtf8String, 8, PropModeReplace,
                            cast[pointer](cstr(t)), t.len.cint)
  x.newPixmapOf()
  discard XMapWindow(gDisplay, x.win)
  discard XFlush(gDisplay)
  gWins.add x
  x.id

proc x11CloseWindow(id: int) =
  let i = winIndex(id)
  if i < 0: return
  if gTargetId == id: x11Target(0)
  let w = gWins[i]
  if w.xft != nil: XftDrawDestroy(w.xft)
  if w.pixmap != None: discard XFreePixmap(gDisplay, w.pixmap)
  discard XDestroyWindow(gDisplay, w.win)
  discard XFlush(gDisplay)
  gWins.delete(i)

proc x11WindowTitle(id: int; title: string) =
  let i = winIndex(id)
  if i < 0: return
  var latin = latin1Of(title)
  discard XStoreName(gDisplay, gWins[i].win, cstr(latin))

proc x11WindowLayout(id: int): ScreenLayout =
  let i = winIndex(id)
  result = ScreenLayout(scaleX: 1, scaleY: 1, uiScale: gUiScale)
  if i >= 0:
    let w = if gTargetId == id: (gWidth, gHeight) else: (gWins[i].w, gWins[i].h)
    result.width = w[0].int
    result.height = w[1].int

proc x11RaiseWindow(id: int) =
  let i = winIndex(id)
  if i >= 0: discard XRaiseWindow(gDisplay, gWins[i].win)

proc extraEvent(xev: XEvent; id: int): bool =
  ## What only the windows besides the program's own handle here: their
  ## pictures shown again, their size, their close button. True: done.
  let i = winIndex(id)
  if i < 0: return true
  case xev.theType
  of Expose:
    if xev.xexpose.count == 0:
      let w = if gTargetId == id: (gBackPixmap, gWidth, gHeight)
              else: (gWins[i].pixmap, gWins[i].w, gWins[i].h)
      if w[0] != None:
        discard XCopyArea(gDisplay, w[0], gWins[i].win, gGC, 0, 0, w[1].cuint, w[2].cuint, 0, 0)
    true
  of ConfigureNotify:
    let nw = xev.xconfigure.width
    let nh = xev.xconfigure.height
    if nw > 0 and nh > 0 and (nw != gWins[i].w or nh != gWins[i].h):
      if gTargetId == id: x11Target(0)
      gWins[i].w = nw
      gWins[i].h = nh
      gWins[i].newPixmapOf()
      pushEvent(input.Event(kind: WindowResizeEvent, x: nw.int, y: nh.int))
    true
  of ClientMessage:
    if xev.xclient.data[0] == gWmDeleteWindow.clong:
      pushEvent(input.Event(kind: WindowCloseEvent))
    true
  else: false

proc processXEvent(xev: XEvent) =
  # (a window besides the program's own: its events carry its number)
  gEventWindow = if gWins.len > 0: winOfXid(xev.xany.window) else: 0
  # (a key's, a button's or a move's server time: the three keep it in the same place)
  gEventTime = case xev.theType
               of KeyPress, KeyRelease, ButtonPress, ButtonRelease, MotionNotify: uint32(xev.xkey.time)
               else: 0'u32
  if gEventWindow != 0 and extraEvent(xev, gEventWindow):
    gEventWindow = 0
    gEventTime = 0
    return
  defer:
    gEventWindow = 0
    gEventTime = 0                     # (0.99.25: none left for what comes after -- a key's repeat)
  case xev.theType
  of Expose:
    if xev.xexpose.count == 0 and gGpu:
      # Drawn with OpenGL: the app draws the window again.
      pushEvent(input.Event(kind: AppResumeEvent))
    elif xev.xexpose.count == 0 and gBackPixmap != None:
      discard XCopyArea(gDisplay, gBackPixmap, gWindow, gGC,
        0, 0, gWidth.cuint, gHeight.cuint, 0, 0)
      # This copy was of a pixmap the frame in progress is halfway through
      # drawing -- an app asks for events in the middle of a frame, and the
      # background it cleared to is all that is on the pixmap by then. So the
      # window is not showing any frame now, and the next `x11Refresh` has to
      # copy however little the frame it finishes turns out to have changed.
      gFrameForced = true

  of ConfigureNotify:
    if gDesk != None and xev.xconfigure.window == XRootWindow(gDisplay, gScreen):
      # the screen changed size: the desktop with it, the window in view
      discard XMoveResizeWindow(gDisplay, gDesk, 0, 0,
                                xev.xconfigure.width.cuint, xev.xconfigure.height.cuint)
      fitToScreen(xev.xconfigure.width.int, xev.xconfigure.height.int)
      return
    if gFillScreen and xev.xconfigure.window == XRootWindow(gDisplay, gScreen):
      # the screen changed size: the window with it (its own ConfigureNotify
      # follows and does the rest)
      discard XMoveResizeWindow(gDisplay, gWindow, 0, 0,
                                xev.xconfigure.width.cuint, xev.xconfigure.height.cuint)
      return
    let newW = xev.xconfigure.width
    let newH = xev.xconfigure.height
    if xev.xconfigure.window == gWindow and gDesk != None and gHand.on and
       gHand.part != wpCaption and newW > 0 and newH > 0:
      # (on the desktop: a size the user gave it is the one it wants from now on)
      gWant = (newW.int, newH.int)
    if newW > 0 and newH > 0 and (newW != gWidth or newH != gHeight):
      gWidth = newW
      gHeight = newH
      recreateBackBuffer()
      var e = input.Event(kind: WindowMetricsEvent)
      e.x = gWidth
      e.y = gHeight
      e.scaleX = 1
      e.scaleY = 1
      e.uiScale = gUiScale
      pushEvent(e)
    # (where it is and its size go to the next run, wherever it is)
    if xev.xconfigure.window == gWindow:
      saveWindowState()
      followMonitor()

  of ClientMessage:
    let kind = xev.xclient.message_type
    if kind != 0 and kind in [xa(xaEnter), xa(xaPosition), xa(xaLeave), xa(xaDrop)]:
      xdndMessage(xev.xclient)
    elif xev.xclient.data[0] == gWmDeleteWindow.clong:
      pushEvent(input.Event(kind: WindowCloseEvent))

  of SelectionNotify:
    # (a drop's list of files; the clipboard's is waited for where it is asked)
    if gXdnd.dropping and xev.xselection.selection == xa(xaSelection):
      xdndReceive(xev.xselection)

  of FocusIn:
    # (a grab's -- the window manager moving the window -- is no change)
    if xev.xfocus.mode notin [NotifyGrab, NotifyUngrab]:
      if gXic != nil: XSetICFocus(gXic)
      gFocused = true
      pushEvent(input.Event(kind: WindowFocusGainedEvent))

  of FocusOut:
    # (to a window inside this one: the keyboard is still this window's)
    if xev.xfocus.mode notin [NotifyGrab, NotifyUngrab] and
       xev.xfocus.detail != NotifyInferior:
      if gXic != nil: XUnsetICFocus(gXic)
      gFocused = false
      pushEvent(input.Event(kind: WindowFocusLostEvent))

  of PropertyNotify:
    # maximized or restored (by the app, a key, a double click in a panel):
    # the app lays its frame out again
    if xev.xproperty.atom == gNetWmState and gNetWmState != 0:
      let m = readMaximized()
      if m != gMaximized:
        gMaximized = m
        pushEvent(input.Event(kind: WindowResizeEvent, x: gWidth.int, y: gHeight.int))
      tellHidden()

  of UnmapNotify:
    # (minimized by a window manager without _NET_WM_STATE_HIDDEN: unmapped)
    if xev.xany.window == gWindow:
      gUnmapped = true
      tellHidden()

  of MapNotify:
    if xev.xany.window == gWindow:
      gUnmapped = false
      tellHidden()

  of VisibilityNotify:
    if xev.xvisibility.window == gWindow:
      gCovered = xev.xvisibility.state == 2
      tellHidden()

  of KeyPress:
    if globalHit(xev.xkey): return
    # The text a key types is UTF-8 from the input method, which is also what
    # composes dead keys and runs an IME. `XLookupString` is only the fallback
    # for a display without one: it speaks ISO 8859-1, so its byte for an 'ä'
    # is re-encoded here -- passed on as it is, it is not UTF-8.
    var buf {.noinit.}: array[64, char]
    var ks: XKeySym = 0
    var text = ""
    var hasKey = true
    # (the input method's context is the program's own window's: another
    #  window's keys are read without it)
    if gXic != nil and gEventWindow == 0:
      var status: cint = 0
      var n = Xutf8LookupString(gXic, unsafeAddr xev.xkey,
        cast[cstring](addr buf[0]), buf.len.cint, addr ks, addr status)
      if status == XBufferOverflow:
        text = newString(n)
        n = Xutf8LookupString(gXic, unsafeAddr xev.xkey, cstr(text),
          n.cint, addr ks, addr status)
        text.setLen(max(n, 0))
      elif status == XLookupChars or status == XLookupBoth:
        for i in 0 ..< n: text.add buf[i]
      # Text an IME commits arrives without a key to go with it.
      hasKey = status == XLookupKeySymVal or status == XLookupBoth
    else:
      let n = XLookupString(unsafeAddr xev.xkey, cast[cstring](addr buf[0]),
        buf.len.cint, addr ks, nil)
      for i in 0 ..< n:
        let b = buf[i].uint8
        if b < 0x80:
          text.add buf[i]
        else:
          text.add char(0xC0'u8 or (b shr 6))
          text.add char(0x80'u8 or (b and 0x3F))
    if hasKey:
      var e = input.Event(kind: KeyDownEvent, hasMods: true)
      e.key = keyOf(xev.xkey, ks)
      e.modKey = modOfSym(ks.uint)
      e.mods = modsAfter(xev.xkey.state, ks, true)
      pushEvent(e)
    # Text input (if printable), one event per codepoint
    if text.len > 0 and text[0].uint8 >= 32 and text[0].uint8 != 127:
      var i = 0
      while i < text.len:
        var te = input.Event(kind: TextInputEvent)
        var k = 0
        while true:
          if k < te.text.len: te.text[k] = text[i]
          inc k
          inc i
          if i >= text.len or (text[i].uint8 and 0xC0) != 0x80: break
        pushEvent(te)

  of KeyRelease:
    var ks {.noinit.}: XKeySym
    discard XLookupString(unsafeAddr xev.xkey, nil, 0, addr ks, nil)
    var e = input.Event(kind: KeyUpEvent, hasMods: true)
    e.key = keyOf(xev.xkey, ks)
    e.modKey = modOfSym(ks.uint)
    e.mods = modsAfter(xev.xkey.state, ks, false)
    pushEvent(e)

  of ButtonPress:
    let btn = xev.xbutton.button
    if btn >= Button4 and btn <= 7 and gSmoothTime != 0 and xev.xbutton.time - gSmoothTime < 400:
      discard   # (made by the server from what the pad told: taken already)
    elif btn >= Button4 and btn <= 7:
      # The wheel: 4 up, 5 down; 6 and 7 sideways, left and right (a tilted
      # wheel, a touch pad's two fingers)
      var e = input.Event(kind: MouseWheelEvent, hasMods: true)
      case btn
      of Button4: e.y = 1
      of Button5: e.y = -1
      of 6: e.x = -1
      else: e.x = 1
      e.mods = translateMods(xev.xbutton.state)
      pushEvent(e)
    elif btn <= Button3 or btn == 8 or btn == 9:
      # (8 and 9 the side buttons, back and forward; the buttons past them
      # are nothing X names)
      var e = input.Event(kind: MouseDownEvent, hasMods: true)
      e.x = xev.xbutton.x
      e.y = xev.xbutton.y
      e.button = translateButton(btn)
      e.mods = translateMods(xev.xbutton.state)
      takeFocusBack()
      # Clicks counted, of one button: within half a second, and as near as
      # 4 pixels of a 100% screen
      let now = xev.xbutton.time
      let near = max(4, 4 * gUiScale div 100)
      if btn == lastClickButton and now - lastClickTime < 500 and
         abs(e.x - lastClickX) < near and abs(e.y - lastClickY) < near:
        inc clickCount
      else:
        clickCount = 1
      lastClickButton = btn
      lastClickTime = now
      lastClickX = e.x
      lastClickY = e.y
      e.clicks = clickCount
      withPen(e, now, xev.xbutton.state)
      pushEvent(e)

  of ButtonRelease:
    let btn = xev.xbutton.button
    if gOutGrab and btn == Button1:
      # (the release a drag of files out ended without: the pointer is free)
      gOutGrab = false
      discard XUngrabPointer(gDisplay, CurrentTime)
    if btn <= Button3 or btn == 8 or btn == 9:
      var e = input.Event(kind: MouseUpEvent, hasMods: true)
      e.x = xev.xbutton.x
      e.y = xev.xbutton.y
      e.button = translateButton(btn)
      e.mods = translateMods(xev.xbutton.state)
      withPen(e, xev.xbutton.time, xev.xbutton.state)
      pushEvent(e)
      # Let go outside the window, no other button down: the pointer is not
      # over it any more (the LeaveNotify came while the button was held)
      let others = xev.xbutton.state and AnyButtonMask and
                   not (if btn <= 5: 1'u32 shl (7 + btn) else: 0'u32)
      if others == 0 and (e.x < 0 or e.y < 0 or e.x >= gWidth or e.y >= gHeight):
        pushEvent(input.Event(kind: MouseMoveEvent, hasMods: true, mods: e.mods,
                              x: OutsideWindow, y: OutsideWindow))

  of LeaveNotify:
    # The pointer left the window -- not for a grab, nor with a button down
    # (a drag goes on outside): nothing in it is under the pointer now
    let c = xev.xcrossing
    if c.mode == NotifyNormal and c.detail != NotifyInferior and
       (c.state and AnyButtonMask) == 0:
      for s in gScrollers.mitems: s.forgetPlace()
      pushEvent(input.Event(kind: MouseMoveEvent, hasMods: true, mods: translateMods(c.state),
                            x: OutsideWindow, y: OutsideWindow))

  of MotionNotify:
    var e = input.Event(kind: MouseMoveEvent, hasMods: true)
    e.x = xev.xmotion.x
    e.y = xev.xmotion.y
    e.mods = translateMods(xev.xmotion.state)
    withPen(e, xev.xmotion.time, xev.xmotion.state)
    pushEvent(e)

  of SelectionRequest:
    if xev.xselectionrequest.selection == xa(xaSelection):
      answerDragList(xev.xselectionrequest)     # (a drag of files out's)
    else:
      handleSelectionRequest(xev.xselectionrequest)

  else:
    discard

# ---- Sharing the connection ----
#
# A program that does more with the X server than its own window -- a
# window manager, a panel, a tray -- works on the same connection: its
# events come in with the window's, and `x11EventHook` sees each of them
# first.

var x11EventHook*: proc (ev: pointer): bool {.nimcall.}
  ## Called with every event taken off the queue (an `XEvent*`) before this
  ## driver looks at it; true: it was the hook's, and the driver leaves it.
  ## Events of the driver's own window must be left to it (false).

proc x11Display*(): pointer = gDisplay
  ## The connection to the X server (an Xlib `Display*`), nil before the
  ## window is made.

proc x11Window*(): uint = uint(gWindow)
  ## The driver's window (an X window id), 0 before it is made.

proc needInputMethod()

proc dispatchXEvent(xev: var XEvent) =
  ## One event just taken off the queue: a release that auto-repeat made up
  ## goes nowhere, the input method gets the first look at the rest, and
  ## what it leaves is ours.
  if x11EventHook != nil and x11EventHook(addr xev): return
  if gDesk != None and xev.xany.window == gDesk:
    # (a press on the desktop: the keys go back to the window)
    if xev.theType == ButtonPress:
      discard XSetInputFocus(gDisplay, gWindow, RevertToParent, CurrentTime)
    return
  if xev.xkey.theType == KeyRelease and isAutoRepeatRelease(xev): return
  if xev.theType == GenericEvent:
    if gXiOpcode != 0 and xev.xcookie.extension == gXiOpcode: processXiEvent(xev)
    return
  # (a move or a sizing the driver does takes the pointer's and the keys')
  if gHand.on and handTakes(xev): return
  if xev.theType == KeyPress and not gImAsked: needInputMethod()
  if XFilterEvent(addr xev, None) == 0:
    processXEvent(xev)

proc drainXEvents() =
  while XPending(gDisplay) > 0:
    var xev {.noinit.}: XEvent
    discard XNextEvent(gDisplay, addr xev)
    dispatchXEvent(xev)

# ---- Display density ----

proc matchesAt(s: string; i: int; prefix: string): bool =
  if i + prefix.len > s.len: return false
  for k in 0 ..< prefix.len:
    if s[i + k] != prefix[k]: return false
  result = true

proc dpiFromResources(): int =
  ## `Xft.dpi` from the root window's resource manager string, 0 if unset.
  ## The server's own idea of the physical size is no use here -- Xwayland
  ## reports a flat 96 dpi no matter the monitor -- so this resource, which is
  ## what the desktop environment writes, is the only honest source.
  result = 0
  let rm = XResourceManagerString(gDisplay)
  if rm == nil: return
  let db = $rm
  const key = "Xft.dpi:"
  var i = 0
  while i < db.len:
    var lineEnd = i
    while lineEnd < db.len and db[lineEnd] != '\n': inc lineEnd
    if db.matchesAt(i, key):
      var j = i + key.len
      while j < lineEnd and (db[j] == ' ' or db[j] == '\t'): inc j
      var dpi = 0
      while j < lineEnd and db[j] in {'0'..'9'}:
        dpi = dpi * 10 + (ord(db[j]) - ord('0'))
        inc j
      if dpi > 0: return dpi
    i = lineEnd + 1

# ---- the monitor's real size (XRandR), when no desktop said how to scale ----
#
# libXrandr is opened when needed and only if it is there: a missing library
# must not keep the app from starting.

type
  XRRModeInfo = object
    id: culong
    width, height: cuint
    dotClock: culong
    hSyncStart, hSyncEnd, hTotal, hSkew, vSyncStart, vSyncEnd, vTotal: cuint
    name: cstring
    nameLength: cuint
    modeFlags: culong                       # (0x10 interlaced, 0x20 each line twice)
  XRRScreenResources = object
    timestamp, configTimestamp: culong
    ncrtc: cint
    crtcs: ptr UncheckedArray[culong]
    noutput: cint
    outputs: ptr UncheckedArray[culong]
    nmode: cint
    modes: ptr UncheckedArray[XRRModeInfo]
  XRROutputInfo = object
    timestamp: culong
    crtc: culong
    name: cstring
    nameLen: cint
    mmWidth, mmHeight: culong
    connection, subpixelOrder: cushort
  XRRCrtcInfo = object
    timestamp: culong
    x, y: cint
    width, height: cuint
    mode: culong

var gWindowAt = (x: -1, y: -1)  ## the window's middle on the screen, when known

var gMonitors: seq[tuple[x, y, w, h, dpi: int; primary: bool; hz: int]]
  ## The connected monitors: where they are on the screen, their density, how often they refresh (0: not said).

proc rateOfMode(res: ptr XRRScreenResources; mode: culong): int =
  for i in 0 ..< int(res.nmode):
    let m = addr res.modes[i]
    if m.id == mode and m.hTotal > 0 and m.vTotal > 0:
      var hz = float(m.dotClock) / (float(m.hTotal) * float(m.vTotal))
      if (m.modeFlags and 0x10) != 0: hz *= 2
      if (m.modeFlags and 0x20) != 0: hz /= 2
      return int(hz + 0.5)

proc readMonitors() =
  ## The monitors from RandR (their sizes from EDID).
  gMonitors.setLen(0)
  let lib = loadOptional("libXrandr.so.2", "libXrandr.so")
  if lib == nil: return
  # (never unloaded: its first call hooks RandR -- through libXext -- into
  # the display, and XCloseDisplay calls those hooks; with the libraries
  # gone it jumped into whatever was mapped there since and crashed)
  type
    GetRes = proc (d: pointer; w: XID): ptr XRRScreenResources {.cdecl.}
    GetPrimary = proc (d: pointer; w: XID): culong {.cdecl.}
    GetOutput = proc (d: pointer; r: ptr XRRScreenResources; o: culong): ptr XRROutputInfo {.cdecl.}
    GetCrtc = proc (d: pointer; r: ptr XRRScreenResources; c: culong): ptr XRRCrtcInfo {.cdecl.}
    Free = proc (p: pointer) {.cdecl.}
  let getRes = cast[GetRes](lib.symAddr("XRRGetScreenResourcesCurrent"))
  let getPrimary = cast[GetPrimary](lib.symAddr("XRRGetOutputPrimary"))
  let getOutput = cast[GetOutput](lib.symAddr("XRRGetOutputInfo"))
  let getCrtc = cast[GetCrtc](lib.symAddr("XRRGetCrtcInfo"))
  let freeRes = cast[Free](lib.symAddr("XRRFreeScreenResources"))
  let freeOut = cast[Free](lib.symAddr("XRRFreeOutputInfo"))
  let freeCrtc = cast[Free](lib.symAddr("XRRFreeCrtcInfo"))
  if getRes == nil or getOutput == nil or getCrtc == nil or freeRes == nil or
     freeOut == nil or freeCrtc == nil: return
  let root = XRootWindow(gDisplay, gScreen)
  let res = getRes(gDisplay, root)
  if res == nil: return
  defer: freeRes(res)
  let primary = if getPrimary != nil: getPrimary(gDisplay, root) else: 0
  for i in 0 ..< res.noutput:
    let o = res.outputs[i]
    let info = getOutput(gDisplay, res, o)
    if info == nil: continue
    if info.connection == 0 and info.crtc != 0:
      let crtc = getCrtc(gDisplay, res, info.crtc)
      if crtc != nil:
        # (projectors and some cables say 0 mm: no density of their own)
        let dpi = if info.mmWidth >= 100: int(float(crtc.width) * 25.4 / float(info.mmWidth)) else: 0
        gMonitors.add (int(crtc.x), int(crtc.y), int(crtc.width), int(crtc.height),
                       (if dpi in 60 .. 600: dpi else: 0), o == primary, rateOfMode(res, crtc.mode))
        freeCrtc(crtc)
    freeOut(info)

var gMonitorsAsked = false

proc x11RefreshRate(): int =
  ## (0.99.63) The refresh rate of the monitor the window's middle is on, else of the quickest
  if gDisplay == nil: return 0
  if gMonitors.len == 0 and not gMonitorsAsked:
    gMonitorsAsked = true
    readMonitors()
  for m in gMonitors:
    let p = gWindowAt
    if p.x >= m.x and p.y >= m.y and p.x < m.x + m.w and p.y < m.y + m.h and m.hz > 0: return m.hz
  for m in gMonitors: result = max(result, m.hz)

proc dpiFromMonitor(at = (x: -1, y: -1)): int =
  ## Pixels per inch of the monitor at `at` (a point of the screen), else of
  ## the main one, from the size it reports (EDID); 0 when that cannot be
  ## had or makes no sense (projectors say 0 mm).
  if gMonitors.len == 0: readMonitors()
  for m in gMonitors:
    if at.x >= m.x and at.y >= m.y and at.x < m.x + m.w and at.y < m.y + m.h and m.dpi > 0:
      return m.dpi
  for m in gMonitors:
    if m.primary and m.dpi > 0: return m.dpi
  for m in gMonitors:
    if m.dpi > 0: return m.dpi

when androidShell:
  proc systemPropertyGet(name, value: cstring): cint
    {.importc: "__system_property_get", header: "<sys/system_properties.h>".}

  proc androidDensity(): int =
    ## The screen's density as Android has it (`ro.sf.lcd_density`, 160 a
    ## plain screen's), 0 when unknown: an X server on Android (Termux:X11)
    ## draws on the device's own pixels and reports 96 dpi.
    var buf: array[96, char]                 # (PROP_VALUE_MAX: 92)
    if systemPropertyGet("ro.sf.lcd_density", cast[cstring](addr buf[0])) > 0:
      try: result = parseInt($cast[cstring](addr buf[0]))
      except ValueError: result = 0

var
  gScaleOfMonitor = false     ## the scale is the monitors' (nothing else set it)

proc computeUiScale(): int =
  ## X11 coordinates are raw device pixels and nothing on the way to the screen
  ## scales them, so the display's full density has to land in `uiScale`.
  ## In order: what the desktop set (`Xft.dpi`, GDK_SCALE, QT_SCALE_FACTOR),
  ## on Android (an X server in Termux) the device's density, else the
  ## monitor's own size (a 4K screen is not left at 100%), in steps of 25%.
  ## Never below 100: shrinking an app's hardcoded sizes is more likely to
  ## make it unusable than to be what the user meant.
  let dpi = dpiFromResources()
  if dpi > 0: return max(100, dpi * 100 div 96)
  let gdk = getEnv("GDK_SCALE")
  if gdk.len > 0:
    try: return clamp(parseInt(gdk) * 100, 100, 400) except ValueError: discard
  let qt = getEnv("QT_SCALE_FACTOR")
  if qt.len > 0:
    try: return clamp(int(parseFloat(qt) * 100), 100, 400) except ValueError: discard
  when androidShell:
    let d = androidDensity()
    if d >= 120:
      return clamp(((d * 100 div 160) + 12) div 25 * 25, 100, 400)
  let mon = dpiFromMonitor(gWindowAt)
  if mon > 0:
    # 25% steps; a little over (a 110 dpi laptop) stays at 100%
    gScaleOfMonitor = true
    return clamp(((mon * 100 div 96) + 8) div 25 * 25, 100, 400)
  100

proc followMonitor() =
  ## The window moved: on a monitor of another density (the scale coming
  ## from the monitors, two or more of them), the UI takes that one's.
  if not gScaleOfMonitor or gMonitors.len < 2 or gWindow == None: return
  var x, y: cint
  var child: XID
  discard XTranslateCoordinates(gDisplay, gWindow, XRootWindow(gDisplay, gScreen),
                                cint(gWidth div 2), cint(gHeight div 2), addr x, addr y, addr child)
  gWindowAt = (x.int, y.int)
  let s = computeUiScale()
  if s != gUiScale:
    gUiScale = s
    var e = input.Event(kind: WindowMetricsEvent)
    e.x = gWidth
    e.y = gHeight
    e.scaleX = 1
    e.scaleY = 1
    e.uiScale = gUiScale
    pushEvent(e)

# ---- Screen hook implementations ----

# ---- Startup notification ----
#
# A desktop that launches an application from a `.desktop` entry shows launch
# feedback while it comes up: the busy pointer, a bouncing icon, a greyed
# placeholder in the taskbar. It stops when the application says it is up --
# and an application that never says so is fed back until the window manager
# gives up on waiting for it, which is fifteen seconds under mutter and more
# elsewhere. The window is on screen for all but the first of those seconds,
# which is what makes it look like the desktop is stuck rather than the app.
#
# Saying so is `_NET_STARTUP_INFO`: the launcher puts an id in the
# environment, the window carries it as `_NET_STARTUP_ID` so the window
# manager can tell which launch this window is the answer to, and a `remove:`
# message on the root window ends the sequence for the desktops that watch
# for it instead. The id is taken back out of the environment on the way
# past, because it names this one launch: a program started from inside this
# one -- everything a built-in terminal ever runs -- would otherwise inherit
# it and end somebody else's launch feedback with a window of its own.

proc snQuote(s: string): string =
  ## `_NET_STARTUP_INFO` fields are separated by spaces, so a value holding
  ## one -- or a quote, or a backslash -- is quoted and escaped.
  var special = false
  for c in s:
    if c == ' ' or c == '"' or c == '\\': special = true
  if not special: return s
  result = "\""
  for c in s:
    if c == '"' or c == '\\': result.add '\\'
    result.add c
  result.add '"'

proc sendStartupInfo(msg: string) =
  let beginAtom = XInternAtom(gDisplay, "_NET_STARTUP_INFO_BEGIN", 0)
  let moreAtom = XInternAtom(gDisplay, "_NET_STARTUP_INFO", 0)
  if beginAtom == 0 or moreAtom == 0: return
  let root = XRootWindow(gDisplay, gScreen)
  var ev = XEvent()
  ev.xclient.theType = ClientMessage
  ev.xclient.window = gWindow
  ev.xclient.format = 8
  ev.xclient.message_type = beginAtom
  # Twenty bytes to a message, the terminating NUL among them -- so a message
  # whose length is a multiple of twenty still gets the chunk that ends it.
  var i = 0
  while true:
    let bytes = cast[ptr UncheckedArray[char]](addr ev.xclient.data[0])
    for k in 0 ..< 20:
      let j = i + k
      bytes[k] = if j < msg.len: msg[j] else: '\0'
    discard XSendEvent(gDisplay, root, 0, PropertyChangeMask.clong, addr ev)
    ev.xclient.message_type = moreAtom
    i += 20
    if i > msg.len: break
  discard XFlush(gDisplay)

# ---- what an input method composes ----
#
# With the "callbacks" style the input method hands us its text as it
# composes it, a piece at a time (what changed, where), and we pass the whole
# of it on as a TextEditingEvent: the app draws it in the text box. With the
# "position" style it draws it itself, at the caret we tell it of.

var
  gImStyle = 0
  gImCallbacks: array[4, XIMCallback]
  gPreedit: seq[Rune]
  gPreeditCaret = 0

proc pushPreedit() =
  var e = input.Event(kind: TextEditingEvent)
  e.composing = $gPreedit
  e.x = ($gPreedit[0 ..< clamp(gPreeditCaret, 0, gPreedit.len)]).len
  pushEvent(e)

proc preeditStart(ic, client, call: pointer): cint {.cdecl.} =
  gPreedit.setLen(0)
  gPreeditCaret = 0
  -1                                  # (as long as it likes)

proc preeditDone(ic, client, call: pointer) {.cdecl.} =
  gPreedit.setLen(0)
  gPreeditCaret = 0
  pushPreedit()

proc preeditDraw(ic, client: pointer; call: ptr XIMPreeditDraw) {.cdecl.} =
  if call == nil: return
  let first = clamp(int(call.chgFirst), 0, gPreedit.len)
  let last = clamp(first + int(call.chgLength), first, gPreedit.len)
  var put: seq[Rune]
  if call.text != nil and call.text.encodingIsWchar == 0 and call.text.str != nil:
    put = toRunes($call.text.str)
  gPreedit = gPreedit[0 ..< first] & put & gPreedit[last .. ^1]
  gPreeditCaret = int(call.caret)
  pushPreedit()

proc preeditCaret(ic, client: pointer; call: ptr XIMPreeditCaret) {.cdecl.} =
  if call == nil: return
  gPreeditCaret = clamp(int(call.position), 0, gPreedit.len)
  pushPreedit()

proc x11TextCaret(x, y, w, h: int) =
  ## The caret of the text box being typed in: the input method's window of
  ## candidates (and its own text, in the position style) goes there.
  # (one far out of sight -- a long line, a box scrolled away -- does not fit X's sixteen bits)
  gImSpot = XPointShort(x: cshort(clamp(x, -32000, 32000)), y: cshort(clamp(y + h, -32000, 32000)))
  gImWanted = true
  if gXic == nil or gImStyle == XIMPreeditNothing: return
  var spot = gImSpot
  let attrs = XVaCreateNestedList(0, cstring"spotLocation", addr spot, nil)
  if attrs != nil:
    discard XSetICValues(gXic, cstring"preeditAttributes", attrs, nil)
    discard XFree(attrs)

proc openInputMethod() =
  ## The input method the environment asks for (`XMODIFIERS`, an IBus or
  ## Fcitx say), else the one built into Xlib, which does dead keys and
  ## Compose. Either hands out UTF-8. The locale's character type is what
  ## picks the Compose table, so it is taken from the environment first.
  discard c_setlocale(LC_CTYPE, "")
  discard XSetLocaleModifiers("")
  gXim = XOpenIM(gDisplay, nil, nil, nil)
  if gXim == nil:
    discard XSetLocaleModifiers("@im=none")
    gXim = XOpenIM(gDisplay, nil, nil, nil)
  if gXim == nil: return
  # What it can do: show what it composes through us (we draw it in the text
  # box), or itself at the caret we tell it of, or in a window of its own.
  var styles: ptr XIMStyles
  var can: set[0 .. 2]
  if XGetIMValues(gXim, cstring"queryInputStyle", addr styles, nil) == nil and styles != nil:
    for i in 0 ..< int(styles.count):
      case styles.styles[i]
      of culong(XIMPreeditCallbacks or XIMStatusNothing): can.incl 0
      of culong(XIMPreeditPosition or XIMStatusNothing): can.incl 1
      else: discard
    discard XFree(styles)
  if 0 in can:
    gImCallbacks[0] = XIMCallback(callback: cast[pointer](preeditStart))
    gImCallbacks[1] = XIMCallback(callback: cast[pointer](preeditDone))
    gImCallbacks[2] = XIMCallback(callback: cast[pointer](preeditDraw))
    gImCallbacks[3] = XIMCallback(callback: cast[pointer](preeditCaret))
    let attrs = XVaCreateNestedList(0,
      cstring"preeditStartCallback", addr gImCallbacks[0],
      cstring"preeditDoneCallback", addr gImCallbacks[1],
      cstring"preeditDrawCallback", addr gImCallbacks[2],
      cstring"preeditCaretCallback", addr gImCallbacks[3], nil)
    gXic = XCreateIC(gXim,
      cstring"inputStyle", cast[pointer](XIMPreeditCallbacks or XIMStatusNothing),
      cstring"clientWindow", cast[pointer](gWindow),
      cstring"focusWindow", cast[pointer](gWindow),
      cstring"preeditAttributes", attrs, nil)
    if attrs != nil: discard XFree(attrs)
    if gXic != nil: gImStyle = XIMPreeditCallbacks
  if gXic == nil and 1 in can:
    var spot = XPointShort(x: 0, y: 0)
    let attrs = XVaCreateNestedList(0, cstring"spotLocation", addr spot, nil)
    gXic = XCreateIC(gXim,
      cstring"inputStyle", cast[pointer](XIMPreeditPosition or XIMStatusNothing),
      cstring"clientWindow", cast[pointer](gWindow),
      cstring"focusWindow", cast[pointer](gWindow),
      cstring"preeditAttributes", attrs, nil)
    if attrs != nil: discard XFree(attrs)
    if gXic != nil: gImStyle = XIMPreeditPosition
  if gXic == nil:
    gXic = XCreateIC(gXim,
      cstring"inputStyle", cast[pointer](XIMPreeditNothing or XIMStatusNothing),
      cstring"clientWindow", cast[pointer](gWindow),
      cstring"focusWindow", cast[pointer](gWindow),
      nil)
    gImStyle = XIMPreeditNothing
  if gXic == nil:
    discard XCloseIM(gXim)
    gXim = nil

proc needInputMethod() =
  ## The input method opened the first time it is needed: a key pressed, a text box with the caret (once the frame
  ## that shows it is on the screen). It reads the locale's whole Compose table -- half of a small program's
  ## own work before its first frame, and memory a program nobody types in never uses.
  if gImAsked or gDisplay == nil: return
  gImAsked = true
  openInputMethod()
  if gXic == nil: return
  # An input method may ask for events of its own (IBus wants the releases
  # too); it takes what it asked for out again in `XFilterEvent`, before any
  # of it becomes an event here.
  var imEvents: clong = 0
  discard XGetICValues(gXic, cstring"filterEvents", addr imEvents, nil)
  if (gEventMask or imEvents) != gEventMask: discard XSelectInput(gDisplay, gWindow, gEventMask or imEvents)
  if gFocused: XSetICFocus(gXic)
  if gImWanted and gImStyle != XIMPreeditNothing:
    let attrs = XVaCreateNestedList(0, cstring"spotLocation", addr gImSpot, nil)
    if attrs != nil:
      discard XSetICValues(gXic, cstring"preeditAttributes", attrs, nil)
      discard XFree(attrs)

proc putWindowName(title: string) =
  ## The window's title: `_NET_WM_NAME` in UTF-8, which the window managers
  ## of today show, and `WM_NAME` in Latin-1 for the old ones.
  var latin = latin1Of(title)
  discard XStoreName(gDisplay, gWindow, cstr(latin))
  let netName = XInternAtom(gDisplay, "_NET_WM_NAME", 0)
  if netName != 0 and gUtf8String != 0:
    var t = title
    discard XChangeProperty(gDisplay, gWindow, netName, gUtf8String, 8, PropModeReplace,
                            cast[pointer](cstr(t)), t.len.cint)

# ---- Termux:X11 ----
#
# A program run in Termux (`androidShell`) has its window on Termux:X11, the
# X server in an Android app. Two things a desktop has that it lacks are
# made up for here: the server is started when there is none (and its app
# brought to the front, as a desktop would show the window), and with no
# window manager to place and size windows the window fills the screen and
# follows it when the tablet turns, as an Android app does. With a window
# manager running there (openbox, xfce...), windows are ordinary ones.
#
# $RETRO_WINDOW=1 (`retrokit run --window`) asks for the other way, the one
# for working on an app: on a screen with no window manager -- Termux:X11, a
# bare X server -- the driver draws a desktop (the 3.1 teal) over the whole
# screen and puts the window on it at the app's own size, grown by the
# screen's scale, in the middle. The app draws its 3.1 frame (core asks for
# it with $RETRO_WINDOW), and the driver moves, sizes and maximizes the
# window when that frame asks, as it does with no window manager anyway. The
# desktop follows the screen when it changes size (the tablet turns,
# Termux:X11's window is made floating or sized): the window keeps its middle
# where it was in proportion, smaller while the screen is, its size again
# when there is room, all of it in view. $RETRO_WINDOW_STATE names a file
# where it keeps its place and the size the user gave it, for the next run:
# `retrokit run --watch` starts the app again on every save, where it was.

proc windowManagerRunning(): bool =
  ## A window manager says so on the root window (EWMH).
  let root = XRootWindow(gDisplay, XDefaultScreen(gDisplay))
  var actualType: Atom
  var actualFormat: cint
  var n, after: culong
  var data: pointer
  # (33: XA_WINDOW)
  if XGetWindowProperty(gDisplay, root, XInternAtom(gDisplay, "_NET_SUPPORTING_WM_CHECK", 0),
                        0, 1, 0, 33.Atom, addr actualType, addr actualFormat, addr n,
                        addr after, addr data) == 0 and data != nil:
    result = actualFormat == 32 and n >= 1
    discard XFree(data)

when androidShell:
  proc termuxX11(): pointer =
    ## A connection to Termux:X11 -- started when it is not running yet --
    ## with its app in front; nil when it is not installed.
    proc show() =
      discard execShellCmd("am start --user 0 -n com.termux.x11/com.termux.x11.MainActivity " &
                           ">/dev/null 2>&1")
    if getEnv("DISPLAY").len == 0: putEnv("DISPLAY", ":0")
    result = XOpenDisplay(nil)
    if result != nil:
      # (a desktop on the server -- a window manager -- is in front already:
      # its programs open without bringing the app forward again, which
      # takes Android a second each time)
      gDisplay = result
      if not windowManagerRunning(): show()
      return
    if findExe("termux-x11").len == 0: return nil
    discard execShellCmd("termux-x11 " & getEnv("DISPLAY") & " >/dev/null 2>&1 &")
    for i in 0 ..< 100:                    # (up to 10 s for the server to come up)
      os.sleep(100)
      result = XOpenDisplay(nil)
      if result != nil: break
    if result != nil: show()

proc x11CreateWindow(layout: var ScreenLayout; icon: pointer; iconLen: int) =
  # Fonts opened before the window already have the connection.
  when androidShell:
    if gDisplay == nil: gDisplay = termuxX11()
  if gDisplay == nil: gDisplay = XOpenDisplay(nil)
  if gDisplay == nil:
    when androidShell:
      quit("Cannot open X11 display: install Termux:X11 (the app, and pkg install termux-x11-nightly)")
    else:
      quit("Cannot open X11 display")
  gUiScale = computeUiScale()
  gScreen = XDefaultScreen(gDisplay)
  gVisual = XDefaultVisual(gDisplay, gScreen)
  gColormap = XDefaultColormap(gDisplay, gScreen)
  gDepth = XDefaultDepth(gDisplay, gScreen)
  if gWantArgb:
    # (a window that shows what is behind it: a 32-bit TrueColor visual, its own colormap)
    var vi: XVisualInfo
    if XMatchVisualInfo(gDisplay, gScreen, 32, 4, vi) != 0:
      gVisual = vi.visual
      gDepth = 32
      gColormap = XCreateColormap(gDisplay, XRootWindow(gDisplay, gScreen), vi.visual, 0)
      gArgb = true

  let windowed = getEnv("RETRO_WINDOW") == "1"
  if not windowManagerRunning():
    if windowed: gDesk = XID(1)       # (made below, once the size is known)
    else:
      when androidShell:
        gFillScreen = true
        layout.fullScreen = true

  if layout.fullScreen:
    layout.width = XDisplayWidth(gDisplay, gScreen)
    layout.height = XDisplayHeight(gDisplay, gScreen)

  # A negative dimension is MaxWindowWidth/MaxWindowHeight. The window is
  # created at the display size and then asked to maximize below: the window
  # manager is the one that knows where its panels are, and it answers with a
  # ConfigureNotify carrying the size that was actually granted.
  let maximized = layout.width < 0 or layout.height < 0
  if layout.width < 0: layout.width = XDisplayWidth(gDisplay, gScreen)
  elif not layout.fullScreen:
    # The size asked for is in pixels of a 100% screen: grown by the
    # display's scale, as on Windows, and no wider than the desktop without
    # its panels (nor taller, with the title bar the window manager adds)
    layout.width = min(layout.width * gUiScale div 100, screenRect().w)
  if layout.height < 0: layout.height = XDisplayHeight(gDisplay, gScreen)
  elif not layout.fullScreen:
    let bar = if gSystemFrame: 32 * gUiScale div 100 else: 0
    layout.height = min(layout.height * gUiScale div 100, max(100, screenRect().h - bar))

  var x0, y0: cint = 0
  gAsked = (layout.width, layout.height)
  gWant = gAsked
  # where the last run left it ($RETRO_WINDOW_STATE): the place, and the size
  # the user gave it unless the app asks for another one now (with a window
  # manager: said in WM_NORMAL_HINTS below, as the user's)
  let kept = if layout.fullScreen or maximized: KeptPlace() else: keptWindowPlace(gAsked.w, gAsked.h)
  if kept.found and gDesk == None:
    let r = screenRect()
    if kept.w > 0 and gResizable:
      layout.width = min(kept.w, r.w)
      layout.height = min(kept.h, r.h)
      gWant = (kept.w, kept.h)
    x0 = clamp(kept.x, r.x, max(r.x, r.x + r.w - layout.width)).cint
    y0 = clamp(kept.y, r.y, max(r.y, r.y + r.h - layout.height)).cint
    gPlaced = true
  if gDesk != None:
    # (see "Termux:X11": the desktop first, so the window is above it)
    let sw = XDisplayWidth(gDisplay, gScreen)
    let sh = XDisplayHeight(gDisplay, gScreen)
    gDesk = XCreateSimpleWindow(gDisplay, XRootWindow(gDisplay, gScreen), 0, 0,
                                sw.cuint, sh.cuint, 0, DeskPixel, DeskPixel)
    discard XSelectInput(gDisplay, gDesk, ButtonPressMask.clong)
    discard XMapWindow(gDisplay, gDesk)
    discard XSelectInput(gDisplay, XRootWindow(gDisplay, gScreen), StructureNotifyMask.clong)
    gDeskScreen = (sw.int, sh.int)
    if kept.found:
      if kept.w > 0 and gResizable:
        gWant = (kept.w, kept.h)
        layout.width = min(kept.w, sw)
        layout.height = min(kept.h, sh)
      x0 = clamp(kept.x, 0, max(0, sw - layout.width)).cint
      y0 = clamp(kept.y, 0, max(0, sh - layout.height)).cint
    else:
      x0 = max(0, (sw - layout.width.cint) div 2)
      y0 = max(0, (sh - layout.height.cint) div 2)
    # (what the window came to, and why: worth knowing while working on it)
    let appScale = getEnv("RETRO_SCALE")
    stderr.writeLine "RETRO_WINDOW: ", layout.width, " x ", layout.height,
                     " pixels on a ", sw, " x ", sh, " screen; the screen's scale ", gUiScale,
                     " %", (if appScale.len > 0: ", the app's " & appScale & " %" else: ""),
                     " (retrokit run --scale:N to change)"

  gWindow = newWindow(gDisplay, XRootWindow(gDisplay, gScreen),
    x0, y0, layout.width.cuint, layout.height.cuint, XBlackPixel(gDisplay, gScreen))

  gImAsked = false            # (`needInputMethod`)
  gImWanted = false
  # Key releases are reported, as every other backend reports them: a game
  # moves for as long as a key is *held*, and only the release says when that
  # ends. What they must not be is one release per auto-repeat. Plain X11
  # repeats a held key as release/press pairs, and a host that repaints per
  # event would pay a frame for every one of them -- the one place where the
  # keyboard produces events faster than a person types. XKB's "detectable
  # auto-repeat" makes the server send the presses alone, so a `KeyUpEvent`
  # means a finger came off the key. A server without XKB gets the pairs, and
  # `isAutoRepeatRelease` takes them apart on this side instead.
  gEventMask = (ExposureMask or KeyPressMask or KeyReleaseMask or
     ButtonPressMask or ButtonReleaseMask or PointerMotionMask or LeaveWindowMask or
     StructureNotifyMask or FocusChangeMask or PropertyChangeMask or VisibilityChangeMask).clong
  discard XSelectInput(gDisplay, gWindow, gEventMask)
  if gFillScreen:
    # (the screen's own size changes -- the tablet turned -- come to us too)
    discard XSelectInput(gDisplay, XRootWindow(gDisplay, gScreen), StructureNotifyMask.clong)
  var detectable: XBool = 0
  discard XkbSetDetectableAutoRepeat(gDisplay, 1, addr detectable)
  gRepeatsPaired = detectable == 0
  # A pen tablet's pressure and lean, when there is one (see "Pen tablets").
  startPenInput()

  # Register WM_DELETE_WINDOW
  gWmDeleteWindow = XInternAtom(gDisplay, "WM_DELETE_WINDOW", 0)
  discard XSetWMProtocols(gDisplay, gWindow, addr gWmDeleteWindow, 1)

  # Clipboard atoms
  gClipboard = XInternAtom(gDisplay, "CLIPBOARD", 0)
  gUtf8String = XInternAtom(gDisplay, "UTF8_STRING", 0)
  gTargets = XInternAtom(gDisplay, "TARGETS", 0)
  gClipProperty = XInternAtom(gDisplay, "NIMEDIT_CLIP", 0)
  gIncr = XInternAtom(gDisplay, "INCR", 0)
  gImagePng = XInternAtom(gDisplay, "image/png", 0)
  gTextHtml = XInternAtom(gDisplay, "text/html", 0)

  # Files dropped from a file manager (see "XDND")
  internXdnd()

  # See "Startup notification" above. Both names are cleared: X11 launches
  # set the first, Wayland ones the second, and this window is the answer to
  # whichever it was.
  var startupId = ""
  let rawId = c_getenv("DESKTOP_STARTUP_ID")
  if rawId != nil: startupId = $rawId
  discard c_unsetenv("DESKTOP_STARTUP_ID")
  discard c_unsetenv("XDG_ACTIVATION_TOKEN")

  # WM_CLASS: who this window belongs to, which is what groups the windows of
  # one application in a taskbar and what a `.desktop` file's StartupWMClass
  # has to match. It is the name of the executable -- the convention every X11
  # toolkit follows, and the one thing about the window that cannot change
  # while it runs, unlike its title. Nothing configures it: the file that is
  # running is a fact of the running program, so an installed entry that names
  # it cannot be pointing at the wrong thing.
  # Set before mapping: ICCCM has the window manager read it at that point.
  var instName = getAppFilename().extractFilename.changeFileExt("")
  var className = instName
  if className.len > 0: className[0] = className[0].toUpperAscii
  var classHint = XClassHint(res_name: cstr(instName),
                             res_class: cstr(className))
  discard XSetClassHint(gDisplay, gWindow, addr classHint)

  # `_NET_WM_PID`: the process the window belongs to, which a task list reads
  # to show how much memory the program holds and to end a program that no
  # longer answers (EWMH has it set before the map, with WM_CLIENT_MACHINE)
  block:
    proc c_getpid(): cint {.importc: "getpid", header: "<unistd.h>".}
    proc c_gethostname(name: cstring; len: csize_t): cint {.importc: "gethostname", header: "<unistd.h>".}
    let pidAtom = XInternAtom(gDisplay, "_NET_WM_PID", 0)
    if pidAtom != 0:
      var pid = clong(c_getpid())
      discard XChangeProperty(gDisplay, gWindow, pidAtom, XA_CARDINAL, 32,
                              PropModeReplace, addr pid, 1)
    if getEnv("RETRO_LOW_LATENCY") == "1":
      # (0.99.28: the compositor asked to leave the window to the screen when it fills it -- a
      # frame it does not compose shows a refresh sooner)
      let bypass = XInternAtom(gDisplay, "_NET_WM_BYPASS_COMPOSITOR", 0)
      if bypass != 0:
        var one = clong(1)
        discard XChangeProperty(gDisplay, gWindow, bypass, XA_CARDINAL, 32, PropModeReplace, addr one, 1)
    var host = newString(256)
    if c_gethostname(cstring(host), 255) == 0:
      host.setLen(host.cstring.len)
      if host.len > 0:
        discard XChangeProperty(gDisplay, gWindow, XInternAtom(gDisplay, "WM_CLIENT_MACHINE", 0),
                                XA_STRING, 8, PropModeReplace, addr host[0], host.len.cint)

  # `_NET_WM_ICON`: the taskbar bitmap, for a window whose application has no
  # installed entry to look one up in. Also before the map, so the window
  # manager has it the first time it draws the window rather than a frame or
  # two later. Xlib's format-32 `XChangeProperty` wants an array of `clong`
  # (8 bytes each on LP64) with the value in the low 32 bits, so the packed
  # `uint32` payload is expanded on the way in.
  if icon != nil and iconLen > 0:
    let iconAtom = XInternAtom(gDisplay, "_NET_WM_ICON", 0)
    if iconAtom != 0:
      let src = cast[ptr UncheckedArray[uint32]](icon)
      var longs = newSeq[clong](iconLen)
      for i in 0 ..< iconLen:
        longs[i] = clong(src[i])
      discard XChangeProperty(gDisplay, gWindow, iconAtom, XA_CARDINAL, 32,
                              PropModeReplace, addr longs[0], iconLen.cint)

  # Before the map, like `WM_CLASS` and for the same reason: this is what the
  # window manager reads the window's identity out of when it takes it over.
  if startupId.len > 0:
    let startupAtom = XInternAtom(gDisplay, "_NET_STARTUP_ID", 0)
    if startupAtom != 0:
      discard XChangeProperty(gDisplay, gWindow, startupAtom, gUtf8String, 8,
                              PropModeReplace,
                              cast[pointer](cstr(startupId)),
                              startupId.len.cint)

  # Without the window manager's frame (the app draws its own): said before
  # the map, so the window never shows with one. The same for a window that
  # keeps its size.
  gNetWmState = XInternAtom(gDisplay, "_NET_WM_STATE", 0)
  if not gSystemFrame: putFrameHints()
  if not gResizable or gPlaced: putSizeHints(layout.width, layout.height, x0, y0)

  putWindowName(instName)
  discard XMapWindow(gDisplay, gWindow)
  # (no window manager gives it the keys: the window takes them itself)
  if gDesk != None: discard XSetInputFocus(gDisplay, gWindow, RevertToParent, CurrentTime)

  if maximized:
    # _NET_WM_STATE_MAXIMIZED_{HORZ,VERT} is what a panel's maximize button
    # sends, so the window manager keeps its panels and docks visible --
    # unlike the _NET_WM_STATE_FULLSCREEN that `layout.fullScreen` asks for.
    # The message goes to the root window, as the EWMH spec requires, and only
    # after XMapWindow: a window manager ignores state changes for a window it
    # has not taken over yet.
    let maxHorz = XInternAtom(gDisplay, "_NET_WM_STATE_MAXIMIZED_HORZ", 0)
    let maxVert = XInternAtom(gDisplay, "_NET_WM_STATE_MAXIMIZED_VERT", 0)
    if gNetWmState != 0 and maxHorz != 0 and maxVert != 0:
      sendWmState(true, maxHorz, maxVert)

  # The window is up, so the launch is over. After the map: a desktop that
  # acts on this message drops the feedback the moment it arrives, and it
  # should not drop it before there is a window to drop it for.
  if startupId.len > 0:
    sendStartupInfo("remove: ID=" & snQuote(startupId))

  gGC = copyGC(gDisplay, gWindow)

  # Wait for the first Expose/ConfigureNotify to get actual size
  gWidth = layout.width.cint
  gHeight = layout.height.cint
  recreateBackBuffer()

  layout.scaleX = 1
  layout.scaleY = 1
  layout.uiScale = gUiScale

proc x11GetWindowLayout(): ScreenLayout =
  ## Re-reads `Xft.dpi`: X11 has no event for a density change, so an app that
  ## cares has to ask. `WindowMetricsEvent` carries the value cached at
  ## startup.
  if gDisplay != nil:
    gUiScale = computeUiScale()
  ScreenLayout(width: gWidth.int, height: gHeight.int,
               scaleX: 1, scaleY: 1, uiScale: gUiScale)

proc x11Refresh() =
  if gBackPixmap != None and (gFrameForced or gFrameHash != gShownHash):
    if gFrameForced or gDamageAll or gDamage.w <= 0 or gDamage.h <= 0:
      discard XCopyArea(gDisplay, gBackPixmap, gWindow, gGC,
        0, 0, gWidth.cuint, gHeight.cuint, 0, 0)
    else:
      # Only pictures were put: copy only where they went.
      discard XCopyArea(gDisplay, gBackPixmap, gWindow, gGC,
        gDamage.x.cint, gDamage.y.cint, gDamage.w.cuint, gDamage.h.cuint,
        gDamage.x.cint, gDamage.y.cint)
    gShownHash = gFrameHash
    gFrameForced = false
  gFrameHash = FrameHashSeed
  gDamage = coords.Rect()
  gDamageAll = false
  discard XFlush(gDisplay)

# ---- the display's refresh: X11's Present extension (0.99.1) -----------------------------------------
#
# `waitVblank`: Present asked to say when the screen's next refresh begins (NotifyMSC), through XCB
# -- libxcb-present, the connection Xlib shares (libX11-xcb) --; its CompleteNotify comes in a queue
# of its own (XCB's special events, as Mesa reads Present's), never in Xlib's. Without Present (or
# those libraries) there is none.

type XcbCookie = object
  sequence: cuint

proc cFree(p: pointer) {.importc: "free", header: "<stdlib.h>".}

var
  presentState = 0              # (0 not tried, 1 there, -1 none)
  presentSerial: uint32
  presentQueue: pointer         # (the special events' queue)
  presentStamp: uint32          # (xcb counts the queue's events here for as long as it is: not on a stack)
  xcbConnection: pointer
  xcbPresentNotify: proc (c: pointer; window, serial: uint32; target, divisor, remainder: uint64): XcbCookie
    {.cdecl, gcsafe.}
  xcbFlush: proc (c: pointer): cint {.cdecl, gcsafe.}
  xcbPollSpecial: proc (c, q: pointer): pointer {.cdecl, gcsafe.}
  presentLast = 0'i64           # (the last refresh's time, ns)
  presentPeriod = 0'i64         # (the screen's refreshes apart, lately, ns)

proc presentReady(): bool =
  if presentState != 0: return presentState > 0
  if gDisplay == nil or gWindow == None: return false
  presentState = -1
  var op, ev, er: cint
  if XQueryExtension(gDisplay, "Present", addr op, addr ev, addr er) == 0: return false
  let xx = loadOptional("libX11-xcb.so.1", "libX11-xcb.so")
  let xcb = loadOptional("libxcb.so.1", "libxcb.so")
  let pres = loadOptional("libxcb-present.so.0", "libxcb-present.so")
  if xx == nil or xcb == nil or pres == nil: return false
  let getConn = cast[proc (d: pointer): pointer {.cdecl, gcsafe.}](xx.symAddr("XGetXCBConnection"))
  let genId = cast[proc (c: pointer): uint32 {.cdecl, gcsafe.}](xcb.symAddr("xcb_generate_id"))
  let selectInput = cast[proc (c: pointer; eid, window, mask: uint32): XcbCookie {.cdecl, gcsafe.}](
    pres.symAddr("xcb_present_select_input"))
  xcbPresentNotify = cast[typeof(xcbPresentNotify)](pres.symAddr("xcb_present_notify_msc"))
  xcbFlush = cast[typeof(xcbFlush)](xcb.symAddr("xcb_flush"))
  xcbPollSpecial = cast[typeof(xcbPollSpecial)](xcb.symAddr("xcb_poll_for_special_event"))
  let register = cast[proc (c, ext: pointer; eid: uint32; stamp: ptr uint32): pointer {.cdecl, gcsafe.}](
    xcb.symAddr("xcb_register_for_special_xge"))
  let presentId = pres.symAddr("xcb_present_id")
  if getConn == nil or genId == nil or selectInput == nil or xcbPresentNotify == nil or xcbFlush == nil or
     xcbPollSpecial == nil or register == nil or presentId == nil:
    return false
  xcbConnection = getConn(gDisplay)
  if xcbConnection == nil: return false
  let eid = genId(xcbConnection)
  presentQueue = register(xcbConnection, presentId, eid, addr presentStamp)
  if presentQueue == nil: return false
  discard selectInput(xcbConnection, eid, uint32(gWindow), 2)   # (CompleteNotify)
  presentState = 1
  true

proc x11WaitVblank(): bool =
  ## (the screen's next refresh waited for -- 50 ms at most: a window not shown has none)
  if not presentReady(): return false
  inc presentSerial
  discard xcbPresentNotify(xcbConnection, uint32(gWindow), presentSerial, 0, 1, 0)
  discard xcbFlush(xcbConnection)
  let start = getMonoTime().ticks
  let until = start + 50_000_000
  # (0.99.2: asleep through most of the wait -- the refreshes come as far apart as they did --,
  # then looked for each millisecond: not woken sixteen times a frame to look)
  if presentPeriod > 4_000_000 and presentLast > 0:
    let near = presentLast + presentPeriod - 2_000_000 - start
    if near > 1_000_000 and near < 50_000_000: sleepMs(int(near div 1_000_000))
  while true:
    let e = xcbPollSpecial(xcbConnection, presentQueue)
    if e != nil:
      # (xcb_present_generic_event_t: its kind at byte 8 -- 1, CompleteNotify)
      let kind = cast[ptr uint16](cast[uint](e) + 8)[]
      cFree(e)
      if kind == 1:
        let now = getMonoTime().ticks
        if presentLast > 0:
          let d = now - presentLast
          if d > 4_000_000 and d < 60_000_000:
            presentPeriod = if presentPeriod == 0: d else: (presentPeriod * 7 + d) div 8
        presentLast = now
        return true
      continue
    if getMonoTime().ticks >= until: return false
    sleepMs(1)

proc x11SaveState() = discard
proc x11RestoreState() =
  rgbaClipActive = false
  # Reset clip on both GC and XftDraw
  mixFrame(1)
  discard XSetClipMask(gDisplay, gGC, None)
  if gXftDraw != nil: discard XftDrawSetClip(gXftDraw, nil)

proc x11SetClipRect(r: coords.Rect) =
  mixFrame(2); mixFrame(r.x); mixFrame(r.y); mixFrame(r.w); mixFrame(r.h)
  var xr = XRectangle(
    x: r.x.cshort, y: r.y.cshort,
    width: r.w.cushort, height: r.h.cushort)
  rgbaClipActive = true
  rgbaClip = xr
  discard XSetClipRectangles(gDisplay, gGC, 0, 0, addr xr, 1, 0)
  if gXftDraw != nil: discard XftDrawSetClipRectangles(gXftDraw, 0, 0, addr xr, 1)

proc ensureDisplay(): bool =
  ## Fonts are opened before the window, and without one by a renderer that
  ## draws in a window of its own; either way they need the connection.
  if gDisplay == nil:
    gDisplay = XOpenDisplay(nil)
    if gDisplay == nil: return false
    gScreen = XDefaultScreen(gDisplay)
  loadRender()
  true

proc x11OpenFont(path: string; size: int; style: FontStyles;
                 metrics: var FontMetrics): screen.Font =
  if not ensureDisplay(): return screen.Font(0)
  # Asked for outright, or -- for a path that names one face of a family --
  # detected from the filename.
  # Note: `substr in str` is avoided on purpose -- Nimony's system `in`
  # template early-binds `contains` and never sees strutils' string overload,
  # so we call `.contains` explicitly here.
  let lpath = path.toLowerAscii()
  let isBold = FontStyle.bold in style or lpath.contains("bold")
  let isItalic = FontStyle.italics in style or
                 lpath.contains("italic") or lpath.contains("oblique")

  # Map known font filenames to fontconfig names
  var faceName = "monospace"  # safe default
  let baseName = path.extractFilename.toLowerAscii
  if baseName.contains("dejavu") and baseName.contains("mono"):
    faceName = "DejaVu Sans Mono"
  elif baseName.contains("dejavu"):
    faceName = "DejaVu Sans"
  elif baseName.contains("consola"):
    faceName = "Consolas"
  elif baseName.contains("courier"):
    faceName = "Courier New"
  elif baseName.contains("arial"):
    faceName = "Arial"
  elif baseName.contains("cascadia"):
    if baseName.contains("mono"): faceName = "Cascadia Mono"
    else: faceName = "Cascadia Code"
  elif baseName.contains("hack"):
    faceName = "Hack"
  elif baseName.contains("fira") and baseName.contains("code"):
    faceName = "Fira Code"
  elif baseName.contains("roboto") and baseName.contains("mono"):
    faceName = "Roboto Mono"
  elif baseName.contains("source") and baseName.contains("code"):
    faceName = "Source Code Pro"
  elif baseName.contains("jetbrains"):
    faceName = "JetBrains Mono"

  # Build Xft/fontconfig pattern
  var pattern = faceName & ":pixelsize=" & $size
  if isBold: pattern &= ":weight=bold"
  if isItalic: pattern &= ":slant=italic"

  loadXft()
  if not gXft: return screen.Font(0)       # (no libXft: no system fonts)
  let f = XftFontOpenName(gDisplay, gScreen, cstr(pattern))
  if f == nil: return screen.Font(0)

  metrics.ascent = f.ascent
  metrics.descent = f.descent
  metrics.lineHeight = f.height
  fonts.add FontSlot(xftFont: f, metrics: metrics)
  result = screen.Font(fonts.len)

proc x11CloseFont(f: screen.Font) =
  let idx = f.int - 1
  if idx >= 0 and idx < fonts.len and fonts[idx].xftFont != nil:
    XftFontClose(gDisplay, fonts[idx].xftFont)
    fonts[idx].xftFont = nil

proc x11MeasureText(f: screen.Font; text: string): TextExtent =
  result = TextExtent(w: 0, h: 0)
  let fp = getFontPtr(f)
  if fp != nil and text.len > 0:
    var t = text
    var extents {.noinit.}: XGlyphInfo
    XftTextExtentsUtf8(gDisplay, fp, cstr(t), text.len.cint, addr extents)
    result = TextExtent(w: extents.xOff.int, h: fp.height.int)

proc paintText(fp: ptr XftFont; x, y: int; t: cstring; len: cint;
               w: cuint; fg, bg: screen.Color) =
  ## The drawing both entry points below share, once the width of the
  ## background is known -- by measuring, or because the caller said so.
  if gXftDraw == nil and gXft and gBackPixmap != None:
    # (the first text drawn on this pixmap: its Xft side, clipped as the rest is)
    gXftDraw = XftDrawCreate(gDisplay, gBackPixmap, gVisual, gColormap)
    if gXftDraw != nil and rgbaClipActive:
      discard XftDrawSetClipRectangles(gXftDraw, 0, 0, addr rgbaClip, 1)
  if gXftDraw == nil: return
  gDamageAll = true
  mixFrame(3); mixFrame(cast[int](fp)); mixFrame(x); mixFrame(y)
  mixFrame(w.int); mixFrame(fg); mixFrame(bg); mixFrameText(t, len)
  var bgColor = toXftColor(bg)
  XftDrawRect(gXftDraw, addr bgColor, x.cint, y.cint, w, fp.height.cuint)
  # `y` is the top of the line, Xft draws from the baseline.
  var fgColor = toXftColor(fg)
  XftDrawStringUtf8(gXftDraw, addr fgColor, fp,
    x.cint, (y + fp.ascent).cint, t, len)

proc x11DrawText(f: screen.Font; x, y: int; text: string;
                 fg, bg: screen.Color): TextExtent =
  result = TextExtent(w: 0, h: 0)
  let fp = getFontPtr(f)
  if fp == nil or text.len == 0: return
  var t = text
  # Measure first for background fill
  var extents {.noinit.}: XGlyphInfo
  XftTextExtentsUtf8(gDisplay, fp, cstr(t), text.len.cint, addr extents)
  result = TextExtent(w: extents.xOff.int, h: fp.height.int)
  paintText(fp, x, y, cstr(t), text.len.cint, extents.xOff.cuint, fg, bg)

proc x11DrawMeasuredText(f: screen.Font; x, y: int; text: string;
                         fg, bg: screen.Color; size: TextExtent) =
  ## `x11DrawText` without the measuring: an editor measures every run it
  ## draws anyway, to know where it ends, and walking the same glyphs again
  ## here was a second pass over every character on the screen per frame.
  let fp = getFontPtr(f)
  if fp == nil or text.len == 0: return
  var t = text
  paintText(fp, x, y, cstr(t), text.len.cint, size.w.cuint, fg, bg)

proc x11RenderText(f: screen.Font; text: string; fg: screen.Color;
                  pixels: var seq[uint32]): TextExtent =
  ## Xft draws the run into an 8-bit alpha pixmap of its own: what lands
  ## there is coverage, and coverage times `fg` is the premultiplied pixel.
  result = TextExtent()
  pixels.setLen 0
  let fp = getFontPtr(f)
  if fp == nil or text.len == 0: return
  var t = text
  var extents {.noinit.}: XGlyphInfo
  XftTextExtentsUtf8(gDisplay, fp, cstr(t), text.len.cint, addr extents)
  let w = extents.xOff.int
  let h = fp.height.int
  if w <= 0 or h <= 0: return
  let pixmap = XCreatePixmap(gDisplay, XRootWindow(gDisplay, gScreen),
    w.cuint, h.cuint, 8)
  let draw = XftDrawCreateAlpha(gDisplay, pixmap, 8)
  if draw == nil:
    discard XFreePixmap(gDisplay, pixmap)
    return
  # A new pixmap holds garbage; Xft fills rectangles with PictOpSrc.
  var clear = XftColor()
  XftDrawRect(draw, addr clear, 0, 0, w.cuint, h.cuint)
  var ink = XftColor(color: XRenderColor(red: 0xFFFF, green: 0xFFFF,
                                         blue: 0xFFFF, alpha: 0xFFFF))
  XftDrawStringUtf8(draw, addr ink, fp, 0, fp.ascent, cstr(t), text.len.cint)
  let image = XGetImage(gDisplay, pixmap, 0, 0, w.cuint, h.cuint,
    not 0.culong, ZPixmap.cint)
  XftDrawDestroy(draw)
  discard XFreePixmap(gDisplay, pixmap)
  if image == nil: return
  defer:
    # What `XDestroyImage` -- a macro -- does for an image Xlib allocated.
    discard XFree(image.data)
    discard XFree(cast[pointer](image))
  if image.depth != 8 or image.bitsPerPixel != 8: return
  let src = cast[ptr UncheckedArray[uint8]](image.data)
  pixels.setLen w * h
  for y in 0 ..< h:
    for x in 0 ..< w:
      let a = src[y * image.bytesPerLine.int + x].uint32 * fg.a.uint32 div 255
      pixels[y * w + x] = (a shl 24) or ((fg.r.uint32 * a div 255) shl 16) or
                          ((fg.g.uint32 * a div 255) shl 8) or
                          (fg.b.uint32 * a div 255)
  result = TextExtent(w: w, h: h)

proc x11GetFontMetrics(f: screen.Font): FontMetrics =
  let idx = f.int - 1
  if idx >= 0 and idx < fonts.len: fonts[idx].metrics
  else: screen.FontMetrics()

proc x11FillRect(r: coords.Rect; color: screen.Color) =
  if r.w <= 0 or r.h <= 0 or color.a == 0: return
  gDamageAll = true
  mixFrame(4); mixFrame(r.x); mixFrame(r.y); mixFrame(r.w); mixFrame(r.h)
  mixFrame(color)
  var c = toXftColor(color)
  # XRender's source channels are premultiplied, including solid Xft fills.
  let alpha = color.a.uint32
  c.color.red = ((c.color.red.uint32 * alpha + 127) div 255).cushort
  c.color.green = ((c.color.green.uint32 * alpha + 127) div 255).cushort
  c.color.blue = ((c.color.blue.uint32 * alpha + 127) div 255).cushort
  if color.a == 255 or not gRender:
    # (Xlib's own fill; without XRender a translucent color as it is)
    discard XSetForeground(gDisplay, gGC, toPixel(color))
    discard XFillRectangle(gDisplay, gBackPixmap, gGC, r.x.cint, r.y.cint, r.w.cuint, r.h.cuint)
  else:
    # Translucent fills need Over.
    let format = XRenderFindVisualFormat(gDisplay, gVisual)
    if format == nil:
      relayFailure "Cannot find the XRender destination format"
    let dest = XRenderCreatePicture(gDisplay, gBackPixmap, format, 0, nil)
    if dest == None:
      relayFailure "Cannot create the XRender destination"
    defer: XRenderFreePicture(gDisplay, dest)
    if rgbaClipActive:
      XRenderSetPictureClipRectangles(gDisplay, dest, 0, 0, addr rgbaClip, 1)
    XRenderFillRectangle(gDisplay, 3, dest, addr c.color,
      r.x.cint, r.y.cint, r.w.cuint, r.h.cuint)

proc x11DrawLine(x1, y1, x2, y2: int; color: screen.Color) =
  gDamageAll = true
  mixFrame(5); mixFrame(x1); mixFrame(y1); mixFrame(x2); mixFrame(y2)
  mixFrame(color)
  discard XSetForeground(gDisplay, gGC, toPixel(color))
  discard XDrawLine(gDisplay, gBackPixmap, gGC,
    x1.cint, y1.cint, x2.cint, y2.cint)

proc x11DrawPoint(x, y: int; color: screen.Color) =
  gDamageAll = true
  mixFrame(6); mixFrame(x); mixFrame(y); mixFrame(color)
  discard XSetForeground(gDisplay, gGC, toPixel(color))
  discard XDrawPoint(gDisplay, gBackPixmap, gGC, x.cint, y.cint)

# ---- Pixel blitting ----

var gBlitVerdict = 0
  ## 0 = nobody has asked yet, 1 = the surface takes pixels, -1 = it does not.
  ## Whether it does is a property of the visual, which does not change while
  ## the program runs, so the answer is worth keeping rather than building a
  ## throwaway XImage every frame to hear it again.

proc x11BlendRGBA(pixels: ptr UncheckedArray[uint32]; w, h: int;
                  dst: coords.Rect): bool =
  if gDisplay == nil or gBackPixmap == None or not gRender: return false
  if w > 65535 or h > 65535: return false # X11 pixmap dimensions are CARD16.
  let sourceFormat = XRenderFindStandardFormat(gDisplay, 0) # PictStandardARGB32
  let destFormat = XRenderFindVisualFormat(gDisplay, gVisual)
  if sourceFormat == nil or destFormat == nil: return false
  let pixmap = XCreatePixmap(gDisplay, gWindow, w.cuint, h.cuint, 32)
  if pixmap == None: return false
  defer: discard XFreePixmap(gDisplay, pixmap)
  let gc = copyGC(gDisplay, pixmap)
  if gc == nil: return false
  defer: discard XFreeGC(gDisplay, gc)
  let image = XCreateImage(gDisplay, gVisual, 32, ZPixmap.cint, 0,
    cast[pointer](pixels), w.cuint, h.cuint, 32, (w * 4).cint)
  if image == nil: return false
  defer:
    image.data = nil
    discard XFree(cast[pointer](image))
  when HostIsLittleEndian:
    let hostOrder = LSBFirst
  else:
    let hostOrder = MSBFirst
  if image.bitsPerPixel != 32 or image.byteOrder != hostOrder:
    return false
  discard XPutImage(gDisplay, pixmap, gc, image, 0, 0, 0, 0, w.cuint, h.cuint)
  let source = XRenderCreatePicture(gDisplay, pixmap, sourceFormat, 0, nil)
  if source == None: return false
  defer: XRenderFreePicture(gDisplay, source)
  let dest = XRenderCreatePicture(gDisplay, gBackPixmap, destFormat, 0, nil)
  if dest == None: return false
  defer: XRenderFreePicture(gDisplay, dest)
  if rgbaClipActive:
    XRenderSetPictureClipRectangles(gDisplay, dest, 0, 0, addr rgbaClip, 1)
  let cw = min(w, dst.w)
  let ch = min(h, dst.h)
  # Every picture put counts as a change; the window is copied where it went.
  damage(dst.x, dst.y, cw, ch)
  mixFrame(8); mixFrame(dst.x); mixFrame(dst.y)
  mixFrame(w); mixFrame(h); mixFrame(cw); mixFrame(ch); mixFrame(gBlitSerial)
  XRenderComposite(gDisplay, 3, source, None, dest, 0, 0, 0, 0,
    dst.x.cint, dst.y.cint, cw.cuint, ch.cuint) # PictOpOver
  true

var gOpaqueBuf: seq[uint32]       ## (pixels made opaque for a window with alpha)

proc x11BlitRGBA(pixels: ptr UncheckedArray[uint32]; w, h: int;
                 dst: coords.Rect; format: RGBAFormat): bool

proc x11BlitRGBA(pixels: ptr UncheckedArray[uint32]; w, h: int;
                 dst: coords.Rect; format: RGBAFormat): bool =
  if pixels == nil or w <= 0 or h <= 0 or dst.w <= 0 or dst.h <= 0: return false
  if gArgb and format == RGBAFormat.rgbOpaque:
    # (a window with alpha: the top byte is how solid each pixel is -- opaque ones made so)
    gOpaqueBuf.setLen(w * h)
    for i in 0 ..< w * h: gOpaqueBuf[i] = pixels[i] or 0xFF000000'u32
    return x11BlitRGBA(cast[ptr UncheckedArray[uint32]](addr gOpaqueBuf[0]), w, h, dst,
                       RGBAFormat.argbPremultiplied)
  if format == RGBAFormat.argbPremultiplied and not (gArgb and gClearNow):
    return x11BlendRGBA(pixels, w, h, dst)
  if gDisplay == nil or gBackPixmap == None or gBlitVerdict < 0: return false
  if pixels == nil or w <= 0 or h <= 0 or dst.w <= 0 or dst.h <= 0: return false

  var img = XCreateImage(gDisplay, gVisual, gDepth.cuint, ZPixmap.cint, 0,
                         cast[pointer](pixels), w.cuint, h.cuint, 32, 0)
  if img == nil:
    gBlitVerdict = -1
    return false

  # What came in is one `uint32` per pixel in this machine's byte order, so
  # the server has to want exactly that: 32 bits to a pixel, and the same end
  # of the word first. Both hold on every ordinary desktop -- the depth-24
  # TrueColor visual nearly everything has is padded to 32 bits a pixel, and
  # a client almost always talks to a server on its own machine. Where they
  # do not hold there is no fix worth having here, so the answer is no, once,
  # and the caller draws whatever it draws when there is no picture.
  let hostOrder = (if HostIsLittleEndian: LSBFirst else: MSBFirst).cint
  if img.bitsPerPixel != 32 or img.byteOrder != hostOrder:
    img.data = nil
    discard XFree(cast[pointer](img))
    gBlitVerdict = -1
    return false
  gBlitVerdict = 1

  let cw = min(w, dst.w)
  let ch = min(h, dst.h)

  # Every picture put changes the frame (the caller only sends what changed:
  # hashing its pixels would cost as much as sending them), and the refresh
  # copies to the window only the part the pictures covered.
  damage(dst.x, dst.y, cw, ch)
  mixFrame(7); mixFrame(dst.x); mixFrame(dst.y)
  mixFrame(w); mixFrame(h); mixFrame(cw); mixFrame(ch); mixFrame(gBlitSerial)

  discard XPutImage(gDisplay, gBackPixmap, gGC, img, 0, 0,
                    dst.x.cint, dst.y.cint, cw.cuint, ch.cuint)

  # `XDestroyImage` is a C macro, not a symbol to bind, and it frees the
  # pixels along with the struct -- but the pixels are the caller's and it
  # still wants them. Letting go of them first leaves `XFree` exactly what
  # `XCreateImage` allocated, which is the struct.
  img.data = nil
  discard XFree(cast[pointer](img))
  result = true

# ---- The window's pixels in shared memory (MIT-SHM) ----
#
# The frame is drawn straight into memory the X server reads too, and a
# frame's changed parts go up with XShmPutImage: nothing is copied through
# the connection (a whole 1920 x 1080 frame is 8 MB that way). libXext and
# the System V calls are loaded at run time -- in Termux from
# libandroid-shmem, which Termux's X servers share memory through -- and
# whatever does not work (no extension, a server on another machine, no
# shared memory) leaves `blitRGBA` doing it as before.

type
  XShmSegmentInfo = object
    shmseg: XID
    shmid: cint
    shmaddr: pointer
    readOnly: XBool
  ShmQueryProc = proc (dpy: pointer): XBool {.cdecl.}
  ShmCreateImageProc = proc (dpy, visual: pointer; depth: cuint; format: cint;
                             data: pointer; info: ptr XShmSegmentInfo;
                             w, h: cuint): ptr XImageObj {.cdecl.}
  ShmAttachProc = proc (dpy: pointer; info: ptr XShmSegmentInfo): XBool {.cdecl.}
  ShmPutImageProc = proc (dpy: pointer; d: XID; gc: pointer; img: ptr XImageObj;
                          srcX, srcY, dstX, dstY: cint; w, h: cuint;
                          sendEvent: XBool): XBool {.cdecl.}
  ShmGetProc = proc (key: cint; size: csize_t; flags: cint): cint {.cdecl.}
  ShmAtProc = proc (id: cint; at: pointer; flags: cint): pointer {.cdecl.}
  ShmDtProc = proc (at: pointer): cint {.cdecl.}
  ShmCtlProc = proc (id, cmd: cint; buf: pointer): cint {.cdecl.}

var
  gShmInfo: XShmSegmentInfo
  gShmBytes = 0               ## the segment's size
  gShmImg: ptr XImageObj      ## the frame's size, on the segment
  gShmW, gShmH = 0
  gShmPending = false         ## a put the server may still be reading
  gShmCreateImage: ShmCreateImageProc
  gShmAttach, gShmDetach: ShmAttachProc
  gShmPutImage: ShmPutImageProc
  gShmGet: ShmGetProc
  gShmAt: ShmAtProc
  gShmDt: ShmDtProc
  gShmCtl: ShmCtlProc

const
  IpcPrivate = 0.cint
  IpcCreat = 0o1000.cint
  IpcRmid = 0.cint

proc loadShm(): bool =
  ## libXext's shared-memory calls and the system's, once.
  if gDisplay == nil: return false
  let ext = loadOptional("libXext.so.6", "libXext.so")
  if ext == nil: return false
  let query = cast[ShmQueryProc](ext.symAddr("XShmQueryExtension"))
  gShmCreateImage = cast[ShmCreateImageProc](ext.symAddr("XShmCreateImage"))
  gShmAttach = cast[ShmAttachProc](ext.symAddr("XShmAttach"))
  gShmDetach = cast[ShmAttachProc](ext.symAddr("XShmDetach"))
  gShmPutImage = cast[ShmPutImageProc](ext.symAddr("XShmPutImage"))
  if query == nil or gShmCreateImage == nil or gShmAttach == nil or
     gShmDetach == nil or gShmPutImage == nil: return false
  if query(gDisplay) == 0: return false
  let sys = when androidShell: loadOptional("libandroid-shmem.so", "libandroid-shmem.so")
            else: loadOptional("libc.so.6", "libc.so")
  if sys == nil: return false
  gShmGet = cast[ShmGetProc](sys.symAddr("shmget"))
  gShmAt = cast[ShmAtProc](sys.symAddr("shmat"))
  gShmDt = cast[ShmDtProc](sys.symAddr("shmdt"))
  gShmCtl = cast[ShmCtlProc](sys.symAddr("shmctl"))
  gShmGet != nil and gShmAt != nil and gShmDt != nil and gShmCtl != nil

proc dropShmImage() =
  if gShmImg != nil:
    gShmImg.data = nil
    discard XFree(cast[pointer](gShmImg))
    gShmImg = nil
  gShmW = 0
  gShmH = 0

proc dropShm() =
  ## The segment given back (the server first lets go of it).
  dropShmImage()
  if gShmBytes > 0:
    if gDisplay != nil:
      discard gShmDetach(gDisplay, addr gShmInfo)
      discard XSync(gDisplay, 0)
    discard gShmDt(gShmInfo.shmaddr)
    gShmBytes = 0
  gShmPending = false

var gShmFailed = false
proc shmErrorHandler(d: pointer; e: pointer): cint {.cdecl.} =
  gShmFailed = true
  0

proc newShmSegment(bytes: int): bool =
  ## A segment of `bytes`, attached on both sides; false when that cannot be.
  let id = gShmGet(IpcPrivate, csize_t(bytes), IpcCreat or 0o600)
  if id < 0: return false
  let at = gShmAt(id, nil, 0)
  if at == nil or cast[int](at) == -1:
    discard gShmCtl(id, IpcRmid, nil)
    return false
  gShmInfo = XShmSegmentInfo(shmid: id, shmaddr: at, readOnly: 0)
  discard XSync(gDisplay, 0)
  gShmFailed = false
  let previous = XSetErrorHandler(shmErrorHandler)
  let attached = gShmAttach(gDisplay, addr gShmInfo) != 0
  discard XSync(gDisplay, 0)
  discard XSetErrorHandler(previous)
  # (gone with the last one to let go of it: this program and the server)
  discard gShmCtl(id, IpcRmid, nil)
  if not attached or gShmFailed:
    discard gShmDt(at)
    return false
  gShmBytes = bytes
  true

proc x11LockSurface(w, h: int): ptr UncheckedArray[uint32] =
  if gShmState < 0 or gDisplay == nil or gBackPixmap == None or gGpu or w <= 0 or h <= 0 or gArgb:
    return nil
  if gShmState == 0:
    gShmState = if loadShm(): 1 else: -1
    if gShmState < 0: return nil
  if gShmPending:
    # (the server reads the segment while it does the put: once it has
    # answered, it is done with it)
    discard XSync(gDisplay, 0)
    gShmPending = false
  if w != gShmW or h != gShmH:
    dropShmImage()
    let bytes = w * h * 4
    if bytes > gShmBytes:
      # (room for the window a quarter bigger: a resize by hand is not a
      # new segment every step)
      dropShm()
      if not newShmSegment(bytes + bytes div 4):
        gShmState = -1
        return nil
    let img = gShmCreateImage(gDisplay, gVisual, gDepth.cuint, ZPixmap.cint,
                              nil, addr gShmInfo, w.cuint, h.cuint)
    let hostOrder = (if cpuEndian == littleEndian: LSBFirst else: MSBFirst).cint
    if img == nil or img.bitsPerPixel != 32 or img.byteOrder != hostOrder or
       img.bytesPerLine != cint(w * 4):
      if img != nil: discard XFree(cast[pointer](img))
      dropShm()
      gShmState = -1
      return nil
    img.data = gShmInfo.shmaddr
    gShmImg = img
    gShmW = w
    gShmH = h
  cast[ptr UncheckedArray[uint32]](gShmInfo.shmaddr)

proc x11PresentSurface(r: coords.Rect) =
  if gShmImg == nil or gBackPixmap == None: return
  let x = max(0, r.x)
  let y = max(0, r.y)
  let w = min(r.x + r.w, gShmW) - x
  let h = min(r.y + r.h, gShmH) - y
  if w <= 0 or h <= 0: return
  damage(x, y, w, h)
  mixFrame(9); mixFrame(x); mixFrame(y); mixFrame(w); mixFrame(h); mixFrame(gBlitSerial)
  discard gShmPutImage(gDisplay, gBackPixmap, gGC, gShmImg, x.cint, y.cint,
                       x.cint, y.cint, w.cuint, h.cuint, 0)
  gShmPending = true

proc x11DrawRGBA(pixels: ptr UncheckedArray[uint32]; w, h: int;
                 dst: coords.Rect; format: RGBAFormat): bool =
  if pixels == nil or w <= 0 or h <= 0 or dst.w <= 0 or dst.h <= 0:
    return false
  if w == dst.w and h == dst.h:
    return x11BlitRGBA(pixels, w, h, dst, format)
  var resized: seq[uint32]
  try:
    resized = resizedRGBA(pixels, w, h, dst.w, dst.h,
      preserveAlpha = format == RGBAFormat.argbPremultiplied)
  except:
    return false # cannot happen: the sizes were checked above
  x11BlitRGBA(cast[ptr UncheckedArray[uint32]](unsafeAddr resized[0]),
              dst.w, dst.h, dst, format)

# ---- Cursors drawn at the screen's density ----
#
# The X cursor font has one size, 16 pixels: on a dense screen (a 2K tablet,
# a 4K monitor) its arrow is a speck. Without a cursor theme to scale (no
# libXcursor, no theme installed -- Termux as it comes) the driver draws the
# classic shapes itself, two colors and a mask as the core protocol takes
# them, each pixel of the drawing a square of the screen's scale.

proc XCreateBitmapFromData(dpy: pointer; d: XID; data: cstring; w, h: cuint): XID
  {.cdecl, dynlib: libX11, importc.}
proc XCreatePixmapCursor(dpy: pointer; source, mask: XID; fg, bg: ptr XColor;
                         x, y: cuint): XID
  {.cdecl, dynlib: libX11, importc.}

var
  x11DrawnCursors* = -1
    ## The cursors: 1 drawn by the driver in the classic shapes, at the
    ## screen's scale; 0 the X cursor font's (a cursor theme's, through
    ## libXcursor, when there is one); -1 drawn when the screen is at 150% or
    ## more.
  gCursorCache: seq[tuple[kind: CursorKind; scale: int; cursor: XID]]

proc x11ClassicCursor*(c: CursorKind; scale: int): uint =
  ## Cursor `c` drawn in the classic shape, each pixel `scale` x `scale`
  ## (made once, then kept).
  if gDisplay == nil: return 0
  let k = clamp(scale, 1, 8)
  for e in gCursorCache:
    if e.kind == c and e.scale == k: return uint(e.cursor)
  let art = classicCursorArt(c)
  var aw = 0
  for r in art.rows: aw = max(aw, r.len)
  let w = aw * k
  let h = art.rows.len * k
  let bpr = (w + 7) div 8
  var src = newSeq[uint8](bpr * h)
  var mask = newSeq[uint8](bpr * h)
  for y in 0 ..< h:
    let row = art.rows[y div k]
    for x in 0 ..< w:
      let col = x div k
      let ch = if col < row.len: row[col] else: ' '
      if ch == ' ': continue
      let i = y * bpr + x div 8
      let bit = uint8(1 shl (x mod 8))
      mask[i] = mask[i] or bit
      if ch == 'X': src[i] = src[i] or bit
  let root = XRootWindow(gDisplay, gScreen)
  let sp = XCreateBitmapFromData(gDisplay, root, cast[cstring](addr src[0]), w.cuint, h.cuint)
  let mp = XCreateBitmapFromData(gDisplay, root, cast[cstring](addr mask[0]), w.cuint, h.cuint)
  var fg = XColor(red: 0, green: 0, blue: 0)
  var bg = XColor(red: 65535, green: 65535, blue: 65535)
  let hx = art.hx * k + (if art.hx > 0: k div 2 else: 0)
  let hy = art.hy * k + (if art.hy > 0: k div 2 else: 0)
  let cur = XCreatePixmapCursor(gDisplay, sp, mp, addr fg, addr bg, hx.cuint, hy.cuint)
  discard XFreePixmap(gDisplay, sp)
  discard XFreePixmap(gDisplay, mp)
  gCursorCache.add (c, k, cur)
  uint(cur)

proc drawnCursors(): bool =
  if x11DrawnCursors >= 0: x11DrawnCursors == 1 else: gUiScale >= 150

proc cursorFor(c: CursorKind): XID =
  ## The cursor `c` this window shows: drawn at the screen's scale, or the
  ## cursor font's (kept: one of each).
  if drawnCursors(): return XID(x11ClassicCursor(c, max(1, (gUiScale + 50) div 100)))
  for e in gCursorCache:
    if e.kind == c and e.scale == 0: return e.cursor
  let shape = case c
    of curDefault, curArrow: XC_left_ptr
    of curIbeam: XC_xterm
    of curWait: XC_watch
    of curCrosshair: XC_crosshair
    of curHand: XC_hand2
    of curSizeNS: XC_sb_v_double_arrow
    of curSizeWE: XC_sb_h_double_arrow
    of curSizeNWSE: XC_bottom_right_corner
    of curSizeNESW: XC_bottom_left_corner
    of curMove: XC_fleur
  result = XCreateFontCursor(gDisplay, shape)
  gCursorCache.add (c, 0, result)

proc x11SetCursor(c: CursorKind) =
  discard XDefineCursor(gDisplay, gWindow, cursorFor(c))

proc x11SetWindowTitle(title: string) =
  if gDisplay == nil or gWindow == None: return
  putWindowName(title)

# ---- Frame hook implementations ----

proc x11SetSystemFrame(on: bool): bool =
  gSystemFrame = on
  if gDisplay != nil and gWindow != None:
    putFrameHints()           # (window managers follow the property's changes)
    discard XFlush(gDisplay)
  true

proc x11SetResizable(on: bool) =
  gResizable = on
  if gDisplay != nil and gWindow != None:
    let r = windowRect()
    putSizeHints(gWidth.int, gHeight.int, r.x, r.y)
    discard XFlush(gDisplay)

proc x11DragWindow(part: WindowPart; keyboard: bool): bool =
  if gDisplay == nil or gWindow == None or part == wpClient: return false
  var root, child: XID
  var rx, ry, wx, wy: cint
  var mask: cuint
  discard XQueryPointer(gDisplay, gWindow, addr root, addr child,
                        addr rx, addr ry, addr wx, addr wy, addr mask)
  # Let go already: nothing to drag.
  if not keyboard and (mask and Button1Mask) == 0: return false
  if wmSupports("_NET_WM_MOVERESIZE"):
    let direction = if keyboard: (if part == wpCaption: 10 else: 9)   # _KEYBOARD
                    else:
                      case part
                      of wpTopLeft: 0
                      of wpTop: 1
                      of wpTopRight: 2
                      of wpRight: 3
                      of wpBottomRight: 4
                      of wpBottom: 5
                      of wpBottomLeft: 6
                      of wpLeft: 7
                      else: 8                                      # _MOVE
    # The press's own grab of the pointer goes first: the window manager
    # takes the pointer from here, and the button's release with it.
    discard XUngrabPointer(gDisplay, CurrentTime)
    var ev = XEvent()
    ev.xclient.theType = ClientMessage
    ev.xclient.window = gWindow
    ev.xclient.message_type = XInternAtom(gDisplay, "_NET_WM_MOVERESIZE", 0)
    ev.xclient.format = 32
    ev.xclient.data[0] = rx.clong
    ev.xclient.data[1] = ry.clong
    ev.xclient.data[2] = direction.clong
    ev.xclient.data[3] = (if keyboard: 0 else: 1)                # the button
    ev.xclient.data[4] = 1                                       # an application
    discard XSendEvent(gDisplay, root, 0,
                       (SubstructureNotifyMask or SubstructureRedirectMask).clong,
                       addr ev)
    discard XFlush(gDisplay)
  elif not handStart(part, keyboard):
    # (no window manager that moves windows: the driver does it, unless it
    # cannot -- the window maximized)
    return false
  if not keyboard:
    # (the release is the window manager's, or the driver's, from here)
    pushEvent(input.Event(kind: MouseUpEvent, hasMods: true, x: wx.int, y: wy.int,
                          button: LeftButton,
                          mods: translateMods(mask)))
  true

var gFullFrom: tuple[x, y, w, h: int]   ## (with no window manager: where full screen came from)

proc x11SetFullScreen(on: bool) =
  if gDisplay == nil or gWindow == None: return
  if wmSupports("_NET_WM_STATE_FULLSCREEN"):
    sendWmState(on, XInternAtom(gDisplay, "_NET_WM_STATE_FULLSCREEN", 0), Atom(0))
    return
  # No window manager that does it: the driver makes the window as large as
  # the display, and puts it back.
  if on == (gFullFrom.w > 0): return
  if gHand.on: handEnd(true)
  if on:
    gFullFrom = windowRect()
    discard XMoveResizeWindow(gDisplay, gWindow, 0, 0,
      XDisplayWidth(gDisplay, gScreen).cuint, XDisplayHeight(gDisplay, gScreen).cuint)
  else:
    let r = gFullFrom
    discard XMoveResizeWindow(gDisplay, gWindow, r.x.cint, r.y.cint, r.w.cuint, r.h.cuint)
    gFullFrom.w = 0
  discard XFlush(gDisplay)
  pushEvent(input.Event(kind: WindowResizeEvent, x: gWidth.int, y: gHeight.int))

proc x11SetMaximized(on: bool) =
  if gDisplay == nil or gWindow == None: return
  if wmSupports("_NET_WM_STATE_MAXIMIZED_VERT"):
    sendWmState(on, XInternAtom(gDisplay, "_NET_WM_STATE_MAXIMIZED_HORZ", 0),
                XInternAtom(gDisplay, "_NET_WM_STATE_MAXIMIZED_VERT", 0))
    return
  # No window manager that maximizes: the driver makes the window as large
  # as the screen, and puts it back.
  if on == gMaximized: return
  if gHand.on: handEnd(true)
  if on:
    gRestoreTo = windowRect()
    let r = screenRect()
    discard XMoveResizeWindow(gDisplay, gWindow, r.x.cint, r.y.cint, r.w.cuint, r.h.cuint)
  elif gRestoreTo.w > 0:
    let r = gRestoreTo
    discard XMoveResizeWindow(gDisplay, gWindow, r.x.cint, r.y.cint, r.w.cuint, r.h.cuint)
  gMaximized = on
  discard XFlush(gDisplay)
  # (the app lays its frame out again, as when a window manager does it)
  pushEvent(input.Event(kind: WindowResizeEvent, x: gWidth.int, y: gHeight.int))

proc x11Minimize(): bool =
  if gDisplay == nil or gWindow == None: return false
  result = XIconifyWindow(gDisplay, gWindow, gScreen) != 0
  discard XFlush(gDisplay)

proc x11Call(name, arg: string): string =
  ## `SystemRelays.call`: "attention" (the taskbar's entry asks to be
  ## looked at: _NET_WM_STATE_DEMANDS_ATTENTION, cleared by the window
  ## manager when the window is focused).
  case name
  of "attention":
    if gDisplay == nil or gWindow == None: return "0"
    sendWmState(true, XInternAtom(gDisplay, "_NET_WM_STATE_DEMANDS_ATTENTION", 0), Atom(0))
    "1"
  else: "\0"

# ---- Input hook implementations ----

# ---- screen readers (AT-SPI) ----

var gAtspi = false            ## the session has AT-SPI: its sockets are waited on too

proc x11AccessStart(): bool =
  if gDisplay == nil or androidShell: return false
  atspiOrigin = proc (): tuple[x, y: int] =
    var x, y: cint
    var child: XID
    if gDisplay != nil and gWindow != None:
      discard XTranslateCoordinates(gDisplay, gWindow, XRootWindow(gDisplay, gScreen),
                                    0, 0, addr x, addr y, addr child)
    (x.int, y.int)
  atspiWake = proc () = pushEvent(input.Event(kind: NoEvent))
  gAtspi = atspiStart()
  gAtspi

proc x11PollEvent(e: var input.Event; flags: set[InputFlag]): bool =
  if gAtspi: atspiProcess()
  if waitSources.len > 0 and waitSourcesReady(): pushEvent(input.Event(kind: NoEvent))
  drainXEvents()
  if eventQueue.len > 0:
    e = eventQueue[0]
    eventQueue.delete(0)
    return true
  return false

proc x11GetTicks(): int

proc x11WaitEvent(e: var input.Event; timeoutMs: int;
                  flags: set[InputFlag]): bool =
  if eventQueue.len > 0:
    e = eventQueue[0]
    eventQueue.delete(0)
    return true
  if x11PollEvent(e, flags): return true
  if takeInterrupt():
    drainWakePipe()
    return false

  # (nothing to do, and the frame with its text box is shown: the first key finds the input method there)
  if gImWanted and not gImAsked and timeoutMs != 0:
    needInputMethod()
    if x11PollEvent(e, flags): return true
  # Block on the X11 connection fd using select() with timeout -- again
  # while what comes is the server's own traffic (a property, a selection
  # served) and no event of the program's, until the time is up: a wake-up
  # for nothing would cost the program a frame. (A screen reader's request
  # comes as an event: `atspiWake`; interruptWaitEvent's byte comes in the
  # wake pipe.)
  let t0 = x11GetTicks()
  while true:
    let xfd = ConnectionNumber(gDisplay)
    var fds {.noinit.}: XFdSet
    xFdZero(addr fds)
    xFdSet(xfd, addr fds)
    var top = xfd
    if gAtspi:
      # (and the accessibility buses: a screen reader asking wakes it)
      for fd in atspiFds():
        xFdSet(fd, addr fds)
        top = max(top, fd)
    # (and the program's own sockets: `addWaitSource`)
    for fd in eachWaitFd():
      xFdSet(fd, addr fds)
      top = max(top, fd)
    if gWakeRead >= 0:
      xFdSet(gWakeRead, addr fds)
      top = max(top, gWakeRead)

    if timeoutMs < 0:
      discard xSelect(top + 1, addr fds, nil, nil, nil)
    else:
      let left = max(0, timeoutMs - (x11GetTicks() - t0))
      var tv = XTimeval(tv_sec: (left div 1000).clong,
                        tv_usec: ((left mod 1000) * 1000).clong)
      discard xSelect(top + 1, addr fds, nil, nil, addr tv)

    # select() returned -- drain whatever arrived
    drainWakePipe()
    if gAtspi: atspiProcess()
    if waitSources.len > 0 and waitSourcesReady(): pushEvent(input.Event(kind: NoEvent))
    drainXEvents()
    if eventQueue.len > 0:
      e = eventQueue[0]
      eventQueue.delete(0)
      return true  # (a pending interrupt stays set for the next call)
    if takeInterrupt(): return false
    if timeoutMs >= 0 and x11GetTicks() - t0 >= timeoutMs: return false

proc takeClipProperty(kind: var Atom): string =
  ## What the clipboard's owner put on the window (`gClipProperty`), all of
  ## it -- read in parts when it is large -- and the property deleted, which
  ## tells an owner sending in parts (INCR) to send the next.
  kind = None
  var offset = 0
  while true:
    var actualType {.noinit.}: Atom
    var actualFormat {.noinit.}: cint
    var nitems {.noinit.}: culong
    var bytesAfter {.noinit.}: culong
    var data {.noinit.}: pointer
    if XGetWindowProperty(gDisplay, gWindow, gClipProperty, clong(offset div 4),
         1024 * 1024, 0, 0, # AnyPropertyType
         addr actualType, addr actualFormat, addr nitems, addr bytesAfter,
         addr data) != 0:
      break
    kind = actualType
    if data != nil:
      if actualFormat == 8 and nitems > 0:
        let at = result.len
        result.setLen(at + nitems.int)
        copyMem(addr result[at], data, nitems.int)
      discard XFree(data)
    offset += nitems.int
    if bytesAfter == 0 or actualFormat != 8: break
  discard XDeleteProperty(gDisplay, gWindow, gClipProperty)

proc fetchClip(targets: openArray[Atom]; kind: var Atom): string =
  ## What the clipboard's owner gives as the first of `targets` it has, and
  ## all of it -- a large one comes in parts (INCR), each when the last was
  ## read.
  result = ""
  kind = None
  if gDisplay == nil or gWindow == None: return
  for target in targets:
    discard XConvertSelection(gDisplay, gClipboard, target,
      gClipProperty, gWindow, CurrentTime)
    discard XFlush(gDisplay)
    # Wait for SelectionNotify, and in parts for each PropertyNotify (a half
    # second without anything from the owner: it is not answering)
    var deadline = getTicks() + 500
    var parts = false
    var kind: Atom = None
    var refused = false
    while getTicks() < deadline:
      if XPending(gDisplay) == 0:
        sleepMs(5)
        continue
      var xev {.noinit.}: XEvent
      discard XNextEvent(gDisplay, addr xev)
      if not parts and xev.theType == SelectionNotify and
         xev.xselection.selection == gClipboard:
        if xev.xselection.property == None:
          refused = true                         # (not as this type: the next)
          break
        result = takeClipProperty(kind)
        if kind != gIncr: break
        parts = true
        result = ""
        deadline = getTicks() + 500
      elif parts and xev.theType == PropertyNotify and xev.xproperty.window == gWindow and
           xev.xproperty.atom == gClipProperty and xev.xproperty.state == 0: # NewValue
        var partKind: Atom
        let part = takeClipProperty(partKind)
        if part.len == 0: break                  # (an empty part: the end)
        kind = partKind
        result.add part
        deadline = getTicks() + 500
      else:
        dispatchXEvent(xev)
    if not refused: return

proc x11GetClipboardText(): string =
  ## The clipboard's text: as UTF-8 (else as Latin-1, from an old program).
  var kind: Atom
  result = fetchClip([gUtf8String, XA_STRING], kind)
  if kind == XA_STRING: result = utf8OfLatin1(result)

proc x11PutClipboardText(text: string) =
  gClipboardText = text
  gClipboardPng = ""
  gClipboardHtml = ""
  discard XSetSelectionOwner(gDisplay, gClipboard, gWindow, CurrentTime)

proc x11GetClipboardImage(): ClipImage =
  ## (as PNG, as the programs of X give a picture)
  if gClipboardPng.len > 0: return ClipImage(png: gClipboardPng)   # (ours)
  var kind: Atom
  result.png = fetchClip([gImagePng], kind)

proc x11PutClipboardImage(png: string; w, h: int; px: seq[uint32]): bool =
  if gDisplay == nil or gWindow == None or png.len == 0: return false
  gClipboardPng = png
  gClipboardText = ""
  gClipboardHtml = ""
  discard XSetSelectionOwner(gDisplay, gClipboard, gWindow, CurrentTime)
  true

proc x11GetClipboardHtml(): string =
  var kind: Atom
  htmlText(fetchClip([gTextHtml], kind))

proc x11PutClipboardHtml(html, text: string): bool =
  if gDisplay == nil or gWindow == None: return false
  x11PutClipboardText(text)
  gClipboardHtml = html
  true

proc x11GetTicks(): int =
  # The monotonic clock: setting the time of day does not move it (its
  # number differs between Linux and the BSDs: from the header)
  var ts {.noinit.}: Timespec
  discard clock_gettime(CLOCK_MONOTONIC, ts)
  result = int(ts.tv_sec.int64 * 1000 + ts.tv_nsec.int64 div 1_000_000)

proc x11Delay(ms: int) =
  # Drain events during delay to stay responsive
  let deadline = x11GetTicks() + ms
  while true:
    let now = x11GetTicks()
    if now >= deadline: break
    drainXEvents()
    sleepMs(min(deadline - now, 10))

# ---- Files dragged out: the drag (see "XDND, as the source") ----

proc XChangeActivePointerGrab(dpy: pointer; mask: cuint; cursor: XID;
  time: XTime): cint
  {.cdecl, dynlib: libX11, importc.}
proc XGetSelectionOwner(dpy: pointer; selection: Atom): XID
  {.cdecl, dynlib: libX11, importc.}

const
  XA_WINDOW = 33.Atom
  XC_circle = 24'u32
  OutGrabMask = cuint(ButtonPressMask or ButtonReleaseMask or PointerMotionMask)

var gDndCursors: array[3, XID]   # (over nothing that takes it, a copy, a move)

proc dndCursor(kind: int): XID =
  ## The pointer of a drag over nothing that takes it (0), a copy (1), a
  ## move (2): the theme's where libXcursor finds them, else X's own.
  if gDndCursors[kind] == None:
    const names = [[cstring"dnd-no-drop", "no-drop"], [cstring"dnd-copy", "copy"],
                   [cstring"dnd-move", "move"]]
    let lib = loadOptional("libXcursor.so.1", "libXcursor.so")
    if lib != nil:
      let load = cast[proc (dpy: pointer; name: cstring): XID {.cdecl.}](
        lib.symAddr("XcursorLibraryLoadCursor"))
      if load != nil:
        for n in names[kind]:
          if gDndCursors[kind] == None: gDndCursors[kind] = load(gDisplay, n)
    if gDndCursors[kind] == None:
      gDndCursors[kind] = XCreateFontCursor(gDisplay, [XC_circle, XC_hand2, XC_fleur][kind])
  gDndCursors[kind]

proc windowProp(w: XID; prop: Atom): XID =
  ## A window's property of type WINDOW (`XdndProxy`); None: it has none.
  var actualType: Atom
  var actualFormat: cint
  var n, after: culong
  var data: pointer
  if XGetWindowProperty(gDisplay, w, prop, 0, 1, 0, XA_WINDOW, addr actualType,
                        addr actualFormat, addr n, addr after, addr data) == 0 and
     data != nil:
    if actualFormat == 32 and n >= 1: result = XID(cast[ptr clong](data)[])
    discard XFree(data)

proc xdndTargetAt(x, y: int): tuple[w, via: XID; version: int] =
  ## The window at `x`, `y` on the screen that takes drops (None: none),
  ## where its messages go (its proxy; None: to it) and its protocol's
  ## version: the first window down from the root that says `XdndAware`.
  let root = XRootWindow(gDisplay, gScreen)
  var w = root
  for depth in 0 .. 32:
    # (a proxy counts when it says it is its own)
    var via = windowProp(w, xa(xaProxy))
    if via != None and windowProp(via, xa(xaProxy)) != via: via = None
    let aware = atomsOf(if via != None: via else: w, xa(xaAware))
    if aware.len > 0 and (w != root or via != None):
      return (w, via, int(aware[0]))
    var cx, cy: cint
    var child: XID
    if XTranslateCoordinates(gDisplay, root, w, x.cint, y.cint, addr cx, addr cy,
                             addr child) == 0 or child == None:
      break
    w = child
  result = (None, None, 0)

proc outSend(kind: Atom; d1, d2, d3, d4: clong) =
  xdndSend(gOut.target, kind, d1, d2, d3, d4, gOut.proxy)

proc outPosition() =
  ## (where the pointer is, to the window under it -- once it answered the
  ## last one)
  if gOut.target == None: return
  if gOut.waiting:
    gOut.moved = true
    return
  outSend(xa(xaPosition), 0, clong((gOut.x shl 16) or (gOut.y and 0xFFFF)),
          clong(gOut.time), clong(gOut.wanted))
  gOut.waiting = true
  gOut.waitSince = x11GetTicks()
  gOut.moved = false

proc outCursor() =
  let kind = if gOut.target == None or not gOut.accepted: 0
             elif gOut.action == xa(xaActionMove): 2
             else: 1
  discard XChangeActivePointerGrab(gDisplay, OutGrabMask, dndCursor(kind), CurrentTime)

proc outLeave() =
  if gOut.target != None: outSend(xa(xaLeave), 0, 0, 0, 0)
  gOut.target = None
  gOut.accepted = false
  gOut.waiting = false

proc outMoveTo(x, y: int; back: bool): bool =
  ## The pointer at `x`, `y` on the screen: the window under it is told.
  ## False when it came back over this window, a little way in, and `back`
  ## ends the drag there.
  gOut.x = x
  gOut.y = y
  var t = xdndTargetAt(x, y)
  if t.w == gWindow:
    if back:
      var wx, wy: cint
      var child: XID
      discard XTranslateCoordinates(gDisplay, XRootWindow(gDisplay, gScreen), gWindow,
                                    x.cint, y.cint, addr wx, addr wy, addr child)
      const m = 4
      if wx >= m and wy >= m and wx < gWidth - m and wy < gHeight - m:
        outLeave()
        return false
    t = (None, None, 0)                  # (no target of its own drags)
  elif t.version < 3:
    t = (None, None, 0)                  # (older than this speaks)
  if t.w != gOut.target:
    outLeave()
    gOut.target = t.w
    gOut.proxy = t.via
    gOut.version = min(5, t.version)
    if t.w != None:
      outSend(xa(xaEnter), clong(gOut.version shl 24), clong(xa(xaUriList)), 0, 0)
  outPosition()
  outCursor()
  true

proc outStatus(m: XClientMessageEvent) =
  ## (the window under the pointer answered: it takes them or not, and how)
  if gOut.target == None or XID(m.data[0]) != gOut.target: return
  gOut.waiting = false
  gOut.accepted = (m.data[1] and 1) != 0
  gOut.action = Atom(m.data[4])
  if gOut.moved: outPosition()
  outCursor()

proc x11DragFilesOut(paths: seq[string]; move, backInside: bool): DragOutResult =
  if gDisplay == nil or gWindow == None or paths.len == 0 or xa(xaSelection) == 0:
    return drNone
  var root, child: XID
  var rx, ry, wx, wy: cint
  var mask: cuint
  discard XQueryPointer(gDisplay, gWindow, addr root, addr child,
                        addr rx, addr ry, addr wx, addr wy, addr mask)
  if (mask and Button1Mask) == 0: return drNone          # (let go already)
  # The files on XdndSelection, from the press's time on, and what may be
  # done with them: a copy, or a move too (asked for unless Ctrl is down).
  discard XSetSelectionOwner(gDisplay, xa(xaSelection), gWindow, lastClickTime)
  if XGetSelectionOwner(gDisplay, xa(xaSelection)) != gWindow: return drNone
  if move:
    var actions = [xa(xaActionCopy), xa(xaActionMove)]
    discard XChangeProperty(gDisplay, gWindow, xa(xaActionList), XA_ATOM, 32,
                            PropModeReplace, addr actions[0], 2)
  else:
    discard XDeleteProperty(gDisplay, gWindow, xa(xaActionList))
  gOut = XdndOut(list: uriListOfFiles(paths), time: lastClickTime,
                 wanted: if move and (mask and ControlMask) == 0: xa(xaActionMove)
                         else: xa(xaActionCopy))
  # (the windows asked about may go away meanwhile)
  let oldHandler = XSetErrorHandler(ignoreXError)
  if XGrabPointer(gDisplay, gWindow, 0, OutGrabMask, GrabModeAsync, GrabModeAsync,
                  None, dndCursor(0), CurrentTime) != GrabSuccess:
    discard XSetErrorHandler(oldHandler)
    return drNone
  discard XGrabKeyboard(gDisplay, gWindow, 0, GrabModeAsync, GrabModeAsync, CurrentTime)
  gOutGrab = false
  result = drCancelled
  var released = false       # the button was let go (its release came here)
  var relX, relY: cint
  var relState: cuint
  var dropAt = 0             # when XdndDrop went (0: not yet)
  let xfd = ConnectionNumber(gDisplay)
  block drag:
    if not outMoveTo(rx, ry, backInside):
      result = drBack
      break drag
    while true:
      while XPending(gDisplay) > 0:
        var xev {.noinit.}: XEvent
        discard XNextEvent(gDisplay, addr xev)
        case xev.theType
        of MotionNotify:
          if not released:
            gOut.time = xev.xmotion.time
            if not outMoveTo(xev.xmotion.x_root, xev.xmotion.y_root, backInside):
              result = drBack
              break drag
        of ButtonRelease:
          if xev.xbutton.button == Button1 and not released:
            released = true
            relX = xev.xbutton.x
            relY = xev.xbutton.y
            relState = xev.xbutton.state
            gOut.time = xev.xbutton.time
        of KeyPress:
          var ks: XKeySym
          discard XLookupString(addr xev.xkey, nil, 0, addr ks, nil)
          if ks == XK_Escape and dropAt == 0:
            outLeave()
            break drag
        of ClientMessage:
          let k = xev.xclient.message_type
          if k == xa(xaStatus):
            outStatus(xev.xclient)
          elif k == xa(xaFinished):
            if dropAt != 0 and XID(xev.xclient.data[0]) == gOut.target:
              # (version 5 says whether it went well, and what it did)
              let ok = gOut.version < 5 or (xev.xclient.data[1] and 1) != 0
              let did = if gOut.version >= 5: Atom(xev.xclient.data[2]) else: gOut.action
              result = if not ok: drCancelled
                       elif did == xa(xaActionMove) or gOut.deleted: drMoved
                       else: drCopied
              break drag
          elif k in [xa(xaEnter), xa(xaPosition), xa(xaLeave), xa(xaDrop)]:
            discard                       # (this window takes no drop now)
          else:
            processXEvent(xev)
        of ButtonPress, KeyRelease, GenericEvent:
          discard                         # (the drag's)
        else:
          processXEvent(xev)              # (painting, sizes, selections...)
      let now = x11GetTicks()
      # Let go: dropped where the last answer said they are taken (once it
      # came, or a second later).
      if released and dropAt == 0 and (not gOut.waiting or now - gOut.waitSince > 1000):
        if gOut.target != None and gOut.accepted:
          outSend(xa(xaDrop), 0, clong(gOut.time), 0, 0)
          dropAt = now
        else:
          outLeave()
          break drag
      if dropAt != 0 and now - dropAt > 5000:
        # (no word from it: taken if it took the list)
        result = if not gOut.sent: drCancelled elif gOut.deleted: drMoved else: drCopied
        break drag
      if gOut.waiting and not released and now - gOut.waitSince > 2000:
        gOut.waiting = false              # (it does not answer: asked again)
        if gOut.moved: outPosition()
      var fds {.noinit.}: XFdSet
      xFdZero(addr fds)
      xFdSet(xfd, addr fds)
      var tv = XTimeval(tv_sec: 0, tv_usec: 20_000)
      discard xSelect(xfd + 1, addr fds, nil, nil, addr tv)
  discard XUngrabKeyboard(gDisplay, CurrentTime)
  if released:
    discard XUngrabPointer(gDisplay, CurrentTime)
    pushEvent(input.Event(kind: MouseUpEvent, hasMods: true, x: relX.int, y: relY.int,
                          button: LeftButton, mods: translateMods(relState)))
  else:
    # The button is still down (Esc, or back over the window): the window
    # keeps the pointer until it is let go, as the press's own grab did.
    gOutGrab = true
    discard XChangeActivePointerGrab(gDisplay, OutGrabMask, None, CurrentTime)
    discard XQueryPointer(gDisplay, gWindow, addr root, addr child,
                          addr rx, addr ry, addr wx, addr wy, addr mask)
    pushEvent(input.Event(kind: MouseMoveEvent, hasMods: true, x: wx.int, y: wy.int,
                          mods: translateMods(mask)))
  discard XSync(gDisplay, 0)
  discard XSetErrorHandler(oldHandler)

proc x11InterruptWaitEvent() {.gcsafe.} =
  if raiseInterrupt() and gWakeWrite >= 0:
    var b = 'w'
    discard c_write(gWakeWrite, addr b, 1)  # EAGAIN: pipe full, already awake

proc x11QuitRequest() =
  if gDisplay != nil:
    # (the fonts still open closed first: the table that holds them is
    # let go of as the program ends, and they were lost -- leaks)
    for font in fonts.mitems:
      if font.xftFont != nil: XftFontClose(gDisplay, font.xftFont)
      font.xftFont = nil
    if gXic != nil: XDestroyIC(gXic)
    if gXim != nil: discard XCloseIM(gXim)
    discard XDestroyWindow(gDisplay, gWindow)
    discard XCloseDisplay(gDisplay)
    # (once: a second call finds nothing left to close)
    gXic = nil
    gXim = nil
    gDisplay = nil


# ---- Init ----

# ---- OpenGL (EGL) ----

proc XVisualIDFromVisual(v: pointer): culong
  {.cdecl, dynlib: libX11, importc.}

proc x11StartGpu(): bool =
  when defined(uirelaysNoGl): return false     # (a program without OpenGL: nothing of EGL in it)
  if gDisplay == nil or gWindow == None or gArgb: return false   # (a window with alpha: the CPU's)
  result = eglload.current.openOnWindow(gDisplay, uint(gWindow), int(XVisualIDFromVisual(gVisual)))
  gGpu = result
  if result and gShmBytes > 0: dropShm()     # (drawn with OpenGL from now on)

proc x11SetTransparent(on: bool): bool =
  ## (before the window is made: asked for -- a 32-bit visual; after: only a window made so)
  if gWindow == None:
    gWantArgb = on
    return true
  if not gArgb: return not on
  gClearNow = on
  true

proc x11SetAbove(on: bool): bool =
  if gDisplay == nil or gWindow == None: return false
  sendWmState(on, XInternAtom(gDisplay, "_NET_WM_STATE_ABOVE", 0), Atom(0))
  true

proc x11StopGpu() =
  when not defined(uirelaysNoGl): eglload.current.close()
  gGpu = false

proc initX11Driver*() =
  surfaceRelays = SurfaceRelays(lockSurface: x11LockSurface,
                                presentSurface: x11PresentSurface,
                                dropSurface: dropShm)
  accessRelays = AccessRelays(start: x11AccessStart, update: atspiUpdate)
  textCaretRelay = x11TextCaret
  gpuRelays = GpuRelays(
    startGpu: x11StartGpu, stopGpu: x11StopGpu,
    swapGpu: proc (): bool = (when defined(uirelaysNoGl): false else: eglload.current.swap()),
    gpuProc: proc (name: cstring): pointer =
      (when defined(uirelaysNoGl): nil else: eglload.current.glProc(name)),
    gpuIsEs: proc (): bool = true,
    gpuGeneration: proc (): int = 0,
    gpuReady: proc (): bool = gGpu,
    gpuBufferAge: proc (): int = (when defined(uirelaysNoGl): 0 else: eglload.current.bufferAge()),
    swapGpuDamage: proc (rects: openArray[coords.Rect]): bool =
      when defined(uirelaysNoGl): return false
      var r: array[64, tuple[x, y, w, h: int]]
      let n = if rects.len <= r.len: rects.len else: 0      # (more: all of it copied)
      for i in 0 ..< n: r[i] = (rects[i].x, rects[i].y, rects[i].w, rects[i].h)
      eglload.current.swapDamaged(r.toOpenArray(0, n - 1), gHeight.int))
  windowsRelays = WindowsRelays(openWindow: x11OpenWindow, closeWindow: x11CloseWindow,
                                setTitle: x11WindowTitle, layout: x11WindowLayout,
                                target: x11Target, toFront: x11RaiseWindow)
  windowRelays = WindowRelays(
    createWindow: x11CreateWindow, getWindowLayout: x11GetWindowLayout,
    refresh: x11Refresh,
    saveState: x11SaveState, restoreState: x11RestoreState,
    setClipRect: x11SetClipRect, setCursor: x11SetCursor,
    setWindowTitle: x11SetWindowTitle, setTransparent: x11SetTransparent,
    setWindowSize: proc (w, h: int): bool {.nimcall.} =
      if gDisplay == nil or gWindow == None or w < 1 or h < 1 or w > 32767 or h > 32767: return false
      if gMaximized: x11SetMaximized(false)
      let r = windowRect()
      discard XMoveResizeWindow(gDisplay, gWindow, r.x.cint, r.y.cint, w.cuint, h.cuint)
      discard XFlush(gDisplay)
      true,
    setAbove: x11SetAbove, waitVblank: x11WaitVblank, refreshRate: x11RefreshRate,
    nativeWindow: proc (): tuple[kind: string; a, b: pointer] =
      if gWindow == 0: ("", nil, nil) else: ("x11", gDisplay, cast[pointer](gWindow)))
  fontRelays = FontRelays(
    openFont: x11OpenFont, closeFont: x11CloseFont,
    getFontMetrics: x11GetFontMetrics, measureText: x11MeasureText,
    drawText: x11DrawText, drawMeasuredText: x11DrawMeasuredText,
    renderText: x11RenderText)
  drawRelays = DrawRelays(
    fillRect: x11FillRect, drawLine: x11DrawLine, drawPoint: x11DrawPoint,
    blitRGBA: x11BlitRGBA, drawRGBA: x11DrawRGBA)
    # No `loadImage` here, and so no `imageSize` either: this driver does not
    # decode pictures. `blitRGBA` is how one gets on the screen -- whoever
    # can turn a file into pixels hands them over and gets the clip rectangle
    # and the frame's dirty tracking of this driver for free.
  frameRelays = FrameRelays(
    setSystemFrame: x11SetSystemFrame, dragWindow: x11DragWindow,
    setMaximized: x11SetMaximized, setFullScreen: x11SetFullScreen,
    maximized: proc (): bool = gMaximized,
    active: proc (): bool = gFocused,
    setResizable: x11SetResizable)
  systemRelays.minimize = x11Minimize
  systemRelays.call = proc (name, arg: string): string {.gcsafe.} =
    {.cast(gcsafe).}: x11Call(name, arg)
  fileDragRelays = FileDragRelays(dragOut: x11DragFilesOut)
  inputRelays = InputRelays(
    pollEvent: x11PollEvent, waitEvent: x11WaitEvent,
    interruptWaitEvent: x11InterruptWaitEvent,
    getTicks: x11GetTicks, sleep: x11Delay,
    shutdown: x11QuitRequest)
  openWakePipe()
  clipboardRelays = ClipboardRelays(
    getText: x11GetClipboardText, putText: x11PutClipboardText,
    getImage: x11GetClipboardImage, putImage: x11PutClipboardImage,
    getHtml: x11GetClipboardHtml, putHtml: x11PutClipboardHtml)
  globalKeyRelays = GlobalKeyRelays(register: x11RegisterGlobalKey,
                                    unregister: x11UnregisterGlobalKey)

proc attachSiwinSurface*(display: pointer; window: uint64; width, height: int) =
  ## Borrow Siwin's X11 connection/window, retaining native Xft/XRender drawing.
  if gDisplay != display or gWindow != XID(window) or gGC == nil:
    gDisplay = display
    gWindow = XID(window)
    gScreen = XDefaultScreen(display)
    gVisual = XDefaultVisual(display, gScreen)
    gColormap = XDefaultColormap(display, gScreen)
    gDepth = XDefaultDepth(display, gScreen)
    gGC = copyGC(display, gWindow)
  if gWidth != width.cint or gHeight != height.cint or gBackPixmap == None:
    let previousPixmap = gBackPixmap
    let previousDraw = gXftDraw
    let previousWidth = gWidth
    let previousHeight = gHeight
    gBackPixmap = None
    gXftDraw = nil
    gWidth = width.cint
    gHeight = height.cint
    recreateBackBuffer()
    if previousPixmap != None:
      let pixGC = copyGC(gDisplay, gBackPixmap)
      discard XCopyArea(gDisplay, previousPixmap, gBackPixmap, pixGC, 0, 0,
        min(previousWidth, gWidth).cuint, min(previousHeight, gHeight).cuint, 0, 0)
      discard XFreeGC(gDisplay, pixGC)
      if previousDraw != nil: XftDrawDestroy(previousDraw)
      discard XFreePixmap(gDisplay, previousPixmap)

proc presentSiwinSurface*() =
  ## Repaint exposed areas even when the application's frame hash is unchanged.
  if gDisplay != nil and gBackPixmap != None:
    discard XCopyArea(gDisplay, gBackPixmap, gWindow, gGC, 0, 0,
      gWidth.cuint, gHeight.cuint, 0, 0)
    discard XFlush(gDisplay)

proc detachSiwinSurface*() =
  ## Release our drawing resources without closing Siwin's borrowed connection.
  if gDisplay != nil:
    if gShmBytes > 0: dropShm()
    for font in fonts.mitems:
      if font.xftFont != nil: XftFontClose(gDisplay, font.xftFont)
      font.xftFont = nil
    if gXftDraw != nil: XftDrawDestroy(gXftDraw)
    if gBackPixmap != None: discard XFreePixmap(gDisplay, gBackPixmap)
    if gGC != nil: discard XFreeGC(gDisplay, gGC)
  fonts.setLen(0)
  gXftDraw = nil
  gBackPixmap = None
  gGC = nil
  gDisplay = nil
  gWindow = None
  gWidth = 0
  gHeight = 0
