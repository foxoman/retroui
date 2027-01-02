# uirelays in retro

`src/retroui/uirelays` is [uirelays](https://github.com/nim-lang/uirelays)
with my changes for phones, tablets, pens and the GPU, so retro needs no
other package. Import it as `retroui/uirelays`.

It is the same code as `src/uirelays` on the **`uirelays` branch** of this
repository: upstream's history with my commits on it, upstream merged in
up to the commit in `VERSION`, ready to go upstream as a pull request. Nothing in it
knows about retro -- it stays a library for any Nim program.

## Keeping the two the same

    tools/uirelays.sh push "X11: what changed"   # src/retroui/uirelays -> a commit on the branch
    tools/uirelays.sh pull                       # the branch -> src/retroui/uirelays
    tools/uirelays.sh diff                       # what differs between them
    tools/uirelays.sh merge                      # upstream's new commits into the branch, then pull

`merge` fetches nim-lang/uirelays master and merges it into the branch in
a worktree of its own; when the two changed the same lines it stops and
says where, to finish there by hand (`git add`, `git commit`), then
`tools/uirelays.sh pull`. Write the upstream commit merged into `VERSION`.

## Sending it upstream

    git push https://github.com/foxoman/uirelays.git uirelays:android-ios-pens-gpu

then open the pull request on nim-lang/uirelays from that branch; its text
is in `docs/uirelays-pr.md`.

## What it adds to upstream

- `drivers/android_driver.nim`, `drivers/android_glue.c` -- Android: a
  NativeActivity, the app on its own thread, input through the activity's
  input queue (touch, mouse, pens, two-finger gestures, keys with the
  keyboard's own characters), the frame put in the window with
  `ANativeWindow_lock`, clipboard, links, system-font text (Arabic shaped),
  OpenGL ES through EGL. `drivers/android/UiRelaysActivity.java` is an
  optional activity for text without key codes, the keyboard, insets (a
  camera's cutout's too) and the system bars, Back as Android 16 sends it to an
  app made for it (to its Back listener, not as a key: given to the app as the
  key) and the mouse's pointer (`windowRelays.setCursor`: an activity's
  `pointer(int)`, Android 7 on; a mouse's hover goes through the window's views
  too, which show it); retro's own is `tools/android/RetroActivity.java`, which also
  answers `uirelaysCall` (documents of other apps, media, printing...) and
  `uirelaysObject` (an object, not text: a video's HardwareBuffer for
  Vulkan, through `uirelays_hardware_buffer`).
  When the system makes the activity again for a change of the phone's
  look (`isChangingConfigurations`: a new theme, its resources), the app
  goes on and takes the new one over -- its thread, its state, the calls
  waiting for it -- instead of ending (`tests/android_mock`). When the
  window's surface goes from under a frame drawn with the GPU (the picture
  moved to another window's surface), the swap makes the EGL surface again
  on the window there is now instead of giving the GPU up; while the
  activity is not seen, its system bars' colors are not read back from the
  frame (no wait for the GPU each frame).
- `drivers/uikit_driver.nim`, `drivers/uikit_backend.m` -- iOS with UIKit.
- `drivers/surface_driver.nim` -- the relays both phone drivers share.
- `drivers/winimport.nim` -- `winapi: "user32"`, in place of `dynlib`: a
  Windows function in the program's import table, called through its slot
  there as a C program calls it, not looked up by name as the program
  starts (LoadLibrary and GetProcAddress: a loader's way, which virus
  scanners hold against a program); 64-bit Windows (32-bit: `dynlib`). The
  WinAPI driver and `services.nim` declare Windows' functions with it.
- `services.nim` -- `systemRelays`: data folder, links, files, places,
  storage access, photo decoding, `systemCall`.
- `target.nim` -- `androidApp` (an APK: the NativeActivity driver) and
  `androidShell` (a program run in Termux: the X11 driver, on
  Termux:X11), both built with `--os:android`.
- Files dropped on the window (`FileDropEvent`: WM_DROPFILES, XDND) and
  dragged out of it (`startFileDragOut`, `fileDragRelays`: OLE's DoDragDrop
  with CF_HDROP and the shell's IDList Array, XDND as the source with
  `text/uri-list`, a Cocoa dragging session with file URLs);
  `filesOfUriList`, `uriListOfFiles`, `hdropOfFiles`.
- A window without the system's frame, for an app that draws its own
  (`frameRelays`, `windowPartAt`, `canDrawFrame`, `setSystemFrame`,
  `startWindowMove`, `startWindowResize`, `maximizeWindow`,
  `windowActive`, `setFrameMenuItem`): WinAPI (the system menu's item),
  Cocoa (the menu bar's Window menu), X11 (EWMH, or the driver's own
  moving, sizing and maximizing without a window manager), GTK 4 (Wayland
  too), SDL 3 and SDL 2 (the hit test), Siwin; minimize for SDL and GTK.
- `eglload.nim` -- EGL loaded at run time (OpenGL ES 2 or 3 off screen, on a display
  others share; `contextCurrentHere`; `openOffscreen(alpha = true)`: a surface that keeps its
  alpha); `gpuRelays` in `screen.nim` -- the program's GPU drawing on the window: X11, WinAPI
  and Android, and Cocoa (OpenGL 2.1 on the view), UIKit (OpenGL ES in a view of its own),
  SDL 2 and 3 (a context on the window), the Wayland and screen drivers and GTK 4 through
  `drivers/gpuread.nim` (EGL with no window, a framebuffer of its own, the parts that changed
  read into the buffer shown, or the surface GTK paints; `makeCurrentHere`).
- Screen readers: `access.nim` (a tree of nodes -- role, name, value,
  states, place, range, caret -- and `accessRelays` to hand it on, with the
  requests that come back: press, focus, set a value, a step), `dbus.nim`
  (a D-Bus client in Nim: the wire format, EXTERNAL sign-in, calls and
  signals) and `atspi.nim` (AT-SPI 2 over it: Accessible, Component,
  Action, Text, EditableText, Value, the events Orca follows); the X11
  driver serves it, the WinAPI driver UI Automation (`drivers/winuia.nim`:
  the provider's COM tables in Nim, WM_GETOBJECT), Cocoa NSAccessibility,
  UIKit UIAccessibilityElement, Android an AccessibilityNodeProvider
  through `systemRelays`.
- Input methods: `TextEditingEvent` (what is being composed, its caret) and
  `textCaretRelay`: X11 XIM (preedit callbacks, else the spot, else none),
  WinAPI IMM (the composition string and its caret), Cocoa marked text,
  GTK 4 preedit, Android an InputConnection.
- `SurfaceRelays` in `screen.nim` (`lockSurface`, `presentSurface`): the
  window's own pixels lent to draw into -- X11 MIT-SHM (libXext loaded at
  run time; libandroid-shmem in Termux), a WinAPI DIB section with only
  the changed rectangles painted, Cocoa redrawing only those; a program
  that does not lock it draws through `putRGBA` as before. X11 also takes the scale of the monitor
  the window is on (RandR).
- Frames in step with the screen and without a copy: `waitVblank` on X11 through the Present
  extension (its events from XCB's special event queue: Xlib drops them), on Cocoa through
  CVDisplayLink, on WinAPI through DwmFlush; `SurfaceRelays` on Android (the window's buffer
  locked: the frame drawn straight into it) and Cocoa (the view's own bitmap);
  `presentAnyThread` says a driver lets another thread put the frame (the screen driver);
  `nativeWindow` gives what a window is to its system -- X11's Display and Window, WinAPI's
  HINSTANCE and HWND, Cocoa's NSView -- for Vulkan, Direct3D or Metal to show frames on it.
- Android: two fingers' places for a view under the app (`fingers`), and the keys handed to
  that view while it has the focus (`keysAway`), Back kept the app's.
- Windows of another program's put inside the app's (a web view): a click
  in the app's window takes the keyboard back from them (X11, WinAPI;
  UIKit lets such a view keep it until its own view is touched);
  `winWindow` gives the WinAPI driver's window, as `x11Window` the X11
  driver's.
- `drivers/wayland_driver.nim` -- Wayland spoken directly over its socket
  (`drivers/wlwire.nim`: the wire protocol, no libwayland): windows in
  shared memory (`drivers/pixbuf.nim`), fractional scaling, the system's
  frame where the compositor draws one, the clipboard and drops, the
  keyboard's layout through libxkbcommon loaded at run time
  (`drivers/xkbload.nim`; `drivers/keysyms.nim`, shared with X11), input
  methods, touch, cursors (the compositor's shapes, else
  `drivers/cursorart.nim`, shared with X11), text through fontconfig and
  FreeType loaded at run time (`drivers/ftfonts.nim`), screen readers, the
  blur behind a clear window (`windowRelays.setBlurBehind`:
  ext-background-effect-v1, else KWin's org_kde_kwin_blur).
  `-d:wayland` builds it alone; a Linux build has it with X11 and picks
  one as it starts (`backend.useWayland`: `RETRO_DRIVER`, else a Wayland
  session without an X display). (0.99.44) `-d:x11` builds the X11 driver
  alone -- no Wayland, terminal or screen driver: a smaller program
  (`retrokit small --lean`).
- `drivers/fb_driver.nim` -- a screen with no windowing system: DRM/KMS (a
  dumb buffer in the connector's mode) or the framebuffer device, drawn
  from a shadow buffer (`pixbuf.nim`) with a software cursor; input read
  from evdev itself (keyboards with the system's layout through
  `xkbload.nim`, mice, touch screens and pads, pens), devices plugged in
  while it runs, the console switched with Ctrl+Alt+F1..F12 (VT_PROCESS).
  `-d:kiosk` builds it alone; a Linux build has it and takes it on a text
  console (`backend.useScreen`: `RETRO_DRIVER=kms|fb`, else no X11 or
  Wayland and a screen there). `RETRO_FB_FILE` and `RETRO_FB_INPUT` give
  it a file as the screen and pipes as the devices, for tests.
- `drivers/term_driver.nim` -- a terminal (0.99.34): the program's window is the terminal's
  screen, drawn from a shadow buffer (`pixbuf.nim`, fonts through `ftfonts.nim`) as kitty's
  pictures (kitty, WezTerm, Ghostty, Konsole: in the stream, or through a file of its own to kitty
  itself on this computer) or as half-block cells in 24-bit colour, only the
  changed cells written; xterm's keys (CSI and SS3, modifiers, Alt as Esc first, Esc alone after
  a moment), UTF-8 text and bracketed pastes, SGR mouse reports (1006; pixels by 1016), focus
  (1004), SIGWINCH, the clipboard through OSC 52; raw mode, the screen and modes put back on the
  way out. A Linux or BSD build has it (`backend.useTerminal`: `RETRO_DRIVER=term`;
  `RETRO_TERM=kitty|cells`, `RETRO_TERM_SCALE`). Its `parse` takes bytes, for tests.
- `drivers/web_driver.nim` -- a page in the browser (`-d:wasm`, WebAssembly):
  the frame put on a canvas, input, the clipboard, fonts and sound through
  functions the page gives the program (its imports), a frame at a time;
  the page's screen taking fingers (the layout's `touch`: a finger's drag
  scrolls). `drivers/webgles.nim` gives its `gpuProc`: OpenGL ES 2 by name on the
  canvas's WebGL 2 (`rw_glu`), when the page asks for it.
- More windows than the program's own: `WindowsRelays` in `screen.nim`
  (`openWindow`, `closeWindow`, `setTitle`, `layout`, `target`, `toFront`)
  and `Event.window`, the window an event came to (0 the program's). Each
  window has its own back buffer; `target` says which one drawing goes to.
  X11 (transient for the program's window), WinAPI (owned windows of the
  same class), Cocoa and Wayland (`framed`: whether the system draws their
  frame); the other drivers have one window.
- `drivers/penaxes.nim` -- a pen's pressure, lean and turn from what each
  system reports.
- `input.nim`, `screen.nim`: more keys, the mouse's side buttons,
  `hasMods`, pens, `AppPauseEvent` / `AppResumeEvent`, `GestureEvent`, the
  safe area and `touch`, diagonal and move cursors, `pointerHeight`,
  `OutsideWindow` (the pointer left the window), (0.99.45) `fromFinger`: a
  finger on a desktop's touch screen -- Windows' mouse messages it made
  (`GetMessageExtraInfo`'s signature), X11's core events of a touch screen
  that XInput 2.2 says it made, Wayland's `wl_touch`.
- The same input on every system: Cmd reported as Ctrl on macOS and iOS
  (Control as the Gui key, Control + click a right click); AltGr neither
  Ctrl nor Alt on Windows; X11's keys of a non-Latin layout (Ctrl+C with a
  Cyrillic, Greek or Hebrew one, Ctrl+1 on AZERTY) by the Latin layout's;
  the keypad's keys everywhere; the sideways wheel (`x`) everywhere, the
  wheel's and touch pads' fractions of a notch kept; clicks counted for
  each button, with the system's double-click time and distance; the
  modifiers on every event of the phones; `setTextCaret` for the input
  methods of Windows and macOS.
- `services.nim`: `standardFolder` (XDG's user-dirs, Windows' Known
  Folders), `folderName`, the BSDs' names in `platformName`.
- `services.nim`, WinAPI, Cocoa (0.99.47): `FrameRelays.setUnified` -- the app's drawing in the
  title bar's place, the system's borders, shadow and snapping kept (WM_NCCALCSIZE keeps the top;
  a full-size content view, the title bar clear, the window not movable by it) -- and
  `titleRoom`, the room of the system's own buttons on the app's bar (Cocoa puts them in its
  middle); `canUnifyTitle`, `unifyTitle`, `appDrawsButtons`, `systemKeepsBorders`; `TitleButton`,
  `titleButtonsOf` (a desktop's button order as GTK writes it).
- UIKit (0.99.56): the window from a scene (`UrSceneDelegate`; iOS 27's SDK stops an app without one), its own
  screen and scale, not the main screen's; the fold, the hinge and what a camera covers, asked by name as it runs, so
  an older SDK builds it (`uirelays_fold_info`, `uirelays_hinge_angle`, `uirelays_camera_holes`).
- Android (0.99.56): one Back for a press of the key (Android 16 tells of it twice: the key pressed, the listener as it is let go);
  `services.nim`: `SystemRelays.configured`, how often the system said that something of its configuration changed, and the
  night mode it told.
- Android (0.99.57): a Back left to Android is not the app's as well (`nativeBackLeft`); a finger's hover -- a screen reader's
  exploring -- goes on to the window's views.
- Android (0.99.58): a keyboard's service is told what a screen reader does with its keys too (`nativeAccess`).
- Android (0.99.61): the tree given to a screen reader carries a text box's caret and what is chosen in it.
- `exits.nim` (0.99.61): a program that ends by an exception runs all of its exit procs, whole: Nim runs them in its error mode
  (docs/nim-bugs.md, 16), and a terminal was left as the app had it. `services.nim`: `ownDataDir`, this program's folder with no name given.
- X11 (0.99.59): the input method is opened by the first key, or in the first quiet moment after a frame with a text box -- not as the
  window is made: it reads the locale's whole Compose table (`needInputMethod`).
- iOS (0.99.59): a file another app opened or shared with this one is taken over into the app's own folder as it comes
  (`uirelays_take_file`), and given from there.
- `dbus.nim` (0.99.60): a length longer than what is left of a message is none (`length`): on a computer of 32 bits one past
  2 GB ended the program as it was read.
- `there.nim` (0.99.59): `isThere`, a file, a socket or a device at a path: the message bus's socket (`dbus.nim`) and the screen's card
  (`fb_driver.nim`) were asked for with `fileExists`, which is false for both.
- Android (0.99.59): a file of the package's assets/ mapped where it lies, one that is deflated copied out once for each
  version installed (`uirelays_asset_map`).
- **0.99.62**: two fingers say where each is (`Event.fingers`: Android, iOS); Shift, Ctrl, Alt and the Windows key pressed alone, left and
  right (`Event.modKey`, `ModKey`, every driver; `modOfSym` in `keysyms.nim` for X11, Wayland, GTK and the console); the clipboard's HTML
  (`getHtml`, `putHtml`; `drivers/cliphtml.nim` makes and reads Windows' header: X11, Wayland, Windows, macOS, iOS, Android); `setWindowSize`
  (X11, Windows, macOS); the system's own bold and italic in the text the system draws (Android, iOS, FreeType, a page).
- **0.99.63**: the refresh rate of the screen the window is on (`WindowRelays.refreshRate`: X11 by RandR, Wayland, Windows, macOS; 0 where it is not
  known or there is no window yet); a touch pad's pinch and turn as two fingers (`padPinch`, `PadPinch`: macOS, Wayland's pointer gestures, X11's XInput
  2.4; a page's two fingers and Safari's gestures too); the clipboard's HTML in a page; Android: the window a Surface draws in
  (`uirelays_surface_window`); a window the processor has drawn on asked for anew (`WindowRelays.freshWindow`), as Android gives it to no graphics
  API any more; OpenGL is not started with no window there, and a surface the window refused at first is asked for again;
  `exits.nim`: `letGoOfCaught` takes apart the exceptions Nim kept, after each frame, each job and at the end.
- Driver fixes: WinAPI (Alt shortcuts, mouse capture, signed coordinates,
  surrogate pairs, the client size, the size Windows suggests at a change
  of density, CR LF in the clipboard, 64-bit ticks), X11 (the scale
  without `Xft.dpi`, the first window's size at the scale, only the
  pictures' part copied, `_NET_WM_NAME`, large pastes (INCR) and Latin-1,
  the monotonic clock, the BSDs' library names), Cocoa (the app's name in
  the title and the menus, Hide, Minimize, Close, files dropped from the
  Finder, the system's cursors), SDL3 (safe area, text input on demand,
  TTF_SetFontStyle linked).
