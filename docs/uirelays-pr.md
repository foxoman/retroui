Android and iOS drivers, pen input, optional OpenGL and platform-service relays, WinAPI and X11 fixes

This adds two phone drivers (Android and iOS), pen input for the desktop drivers, two optional relay groups (`gpuRelays` for OpenGL and `systemRelays` for platform services), and some smaller additions and fixes. Each commit does one thing and builds on its own, so the PR can be reviewed commit by commit, or split if you would rather merge it in parts.

## Commits

1. **input: keys for `[ ] ; ' \ `` ` and the context menu key.** Adds these keys in WinAPI, X11, GTK4, SDL2 and SDL3. X11 also gets the slash key.
2. **input: `Event.hasMods`.** WinAPI, X11 and Cocoa now set `mods` on mouse events too, and `hasMods` says when they did. In X11, a modifier key's own press and release now report the state after the key.
3. **WinAPI fixes:**
   - Alt+key and F10 reach the app as key events; Alt+F4 still closes the window.
   - The mouse is captured during a drag, and its coordinates are read as signed numbers.
   - An emoji (a UTF-16 surrogate pair) arrives as one character.
   - The window's client area is now the size the app asked for.
4. **input: `BackButton` and `ForwardButton`** (the mouse's side buttons) from WinAPI, X11 and Cocoa.
5. **screen: `curSizeNWSE`, `curSizeNESW` and `curMove`** cursors in every driver.
6. **X11: the scale without `Xft.dpi`.** X11 now reads `GDK_SCALE`, then `QT_SCALE_FACTOR`, then the monitor's physical size (XRandR, loaded at run time). It rounds to steps of 25% and never goes below 100%.
7. **X11: `drawRGBA` no longer hashes every pixel.** Each picture counts as a change. When a frame only put pictures, the refresh copies just the area they covered.
8. **screen: `pointerHeight` relay.** It reports the drawn mouse-pointer size so tooltips can sit below the pointer. Implemented for WinAPI.
9. **screen, input: phones.**
   - `ScreenLayout` gets the safe-area margins (`safeTop`, `safeBottom`, `safeLeft`, `safeRight`) and `touch`.
   - New events: `AppPauseEvent`, `AppResumeEvent`, and `GestureEvent` (`scale`, `dx`, `dy`, `phase`). Events also get `fromMouse`.
   - `WindowHiddenEvent` and `WindowShownEvent`: a desktop window minimized or covered all over, and back (X11: unmapped, `_NET_WM_STATE_HIDDEN` or fully obscured; WinAPI: `SIZE_MINIMIZED`; macOS: into the Dock, or its occlusion state; Wayland: xdg-shell 6's suspended state), so an app can leave out drawing nobody sees while its timers go on.
   - SDL3 fills these in, maps Android's back key to Escape, and turns text input on only while `WantTextInput` is set.
10. **SDL3: `TTF_SetFontStyle` loads from SDL_ttf.** `-d:sdl3` no longer needs `-lSDL3_ttf` passed by hand.
11. **screen: `GpuRelays`** (optional): an OpenGL context on the window.
    - WinAPI uses WGL.
    - X11 uses OpenGL ES 2 through EGL, loaded at run time by `eglload.nim`, so nothing new is linked.
    - A driver without it draws as before.
12. **input: pen pressure, tilt, azimuth and twist**, plus the eraser end. Supported in WinAPI (WM_POINTER), X11 (XInput 2, libXi loaded at run time), macOS, GTK4 and SDL3. The mouse path is unchanged. `drivers/penaxes.nim` does the conversions, and `tests/penaxestest.nim` tests them.
13. **services: `SystemRelays`** (optional): the app's data folder, opening links and files, the standard folders, storage permission, decoding photos, minimize, the window brought to the front with a token where the system wants one (`activate`: Wayland's xdg_activation_v1), and `systemCall`. The defaults cover the desktop systems. The window's place kept for the next run (`RETRO_WINDOW_STATE`: X11, WinAPI, macOS, SDL) is written at most twice a second while it is dragged, and as the program ends.
14. **Android driver (NativeActivity).**
    - Touch, mouse, pen and two-finger gestures; keys with the keyboard's own characters.
    - Rectangles, lines, points and RGBA pictures; text in the system font, which shapes Arabic.
    - The clipboard, links, and OpenGL ES through EGL.
    - It runs with a plain `NativeActivity`. `drivers/android/UiRelaysActivity.java` is an optional subclass that adds text without key codes, the on-screen keyboard, insets and system-bar colors.
    - `NimMain` runs once at a time in a process: a running app goes on in an activity made while it runs (the old one gives up its window and input, then finishes), the callbacks of an activity that is no longer the app's are ignored, and when `NimMain` returns the cycle collector's roots of its thread are collected (`uirelays_main_ended`), so an app started again in the same process never reads the first thread's root list. The manifest should make the activity `singleTask`.
15. **iOS driver (UIKit).** Touch, the keyboard, hardware keys, the clipboard and CoreText text. It shares `surface_driver.nim` with Android.
16. **README and doc/drivers.md:** the new relays, events and layout fields, and how to build for Android and iOS.

## Later commits

The branch went on after these, each commit again on its own (the merges of nim-lang/uirelays master left out):

17. Frames an app draws itself, and files dropped on the window
18. Files dragged out of the window, and Android's start for a background job
19. KeySlash for x11 backend (#68)
20. Figdraw driver: open one mask per clip change, not one per draw op (#69)
21. Add precise wheel lines; figdraw driver: fix touchpad scrolling (#70)
22. Partial frames, window frames, input and services fixes in the drivers
23. Android: an app or a program run from a shell (Termux)
24. X11 on Android (Termux:X11): the device's density
25. X11 on Android (Termux:X11): the server started, the screen filled
26. X11: x11EventHook, x11Display, x11Window, x11Wake for programs that share the connection; _NET_WM_PID and WM_CLIENT_MACHINE; Termux:X11 brought forward only without a window manager
27. X11: cursors drawn in the classic shapes at the screen's scale (x11DrawnCursors, x11ClassicCursor, classicCursorArt), one of each kept
28. Screen readers, input methods, the window's own pixels, X11 per-monitor scale
29. Cocoa: weak stand-ins for the program's VoiceOver calls, so the backend builds on its own (tests/cocoargbatest.m)
30. X11, winapi: the keyboard comes back when the window is clicked while a window put inside it (a web view) has it; winWindow
31. UIKit: a view put inside the app's view (a web view) keeps the keys it was given until the app's view is touched
32. Screen, input: more windows than the program's own
33. Wayland: a driver that speaks the protocol itself
34. Wayland: builds on the BSDs (their socket types)
35. A browser page (web_driver, -d:wasm) and a screen with no windowing system (fb_driver: DRM/KMS or the framebuffer, evdev input; -d:kiosk, or taken on a console); no return after result in atspi, dbus and layout
36. The system's calls in drivers: a window that asks for attention (X11's urgency, FlashWindowEx), a browser page's calls (rw_call), its places, the accessibility tree as ARIA in the page
37. Web: the app's data folder made on demand, as on every system
38. Drivers: no import left unused (Android, UIKit)
39. Minimized windows: WindowHiddenEvent and WindowShownEvent (X11, WinAPI, macOS)
40. MacOS: an event goes to the app again (sendOne called itself)
41. Covered windows: hidden too (X11, macOS, Wayland)
42. Android: NimMain runs once at a time in a process
43. Android: a running app goes on in an activity made beside it
44. X11: one frame where there were two
45. SDL 2 and SDL 3: input methods drawn in the box, whole words typed; SDL 2 and GTK 4 wait without waking; std/unicode's strip left out
46. IOS: UITextInput, the input method composing in the view; a node's underlined letter
47. A value for result at once where a loop fills it (Nim 2.2 frees it otherwise not)
48. Snap layouts over the maximize button of a frame the app draws
49. Full screen, pictures on the clipboard, shortcuts of the whole desktop
50. The Cocoa test links Carbon (the hot keys)
51. Android: a folder for temporary files
52. Wait sources: other sockets the X11 and Wayland drivers wait on
53. Android: go on when the activity is made again
54. EGL: OpenGL ES 3 off screen, a display others share, contextCurrentHere
55. Web: OpenGL ES 2 on the canvas's WebGL 2, for a program that draws with the GPU
56. GTK 4: the input method's preedit typed as GTK's header has it
57. InterruptWaitEvent relay: wake a blocked waitEvent from any thread (#71)
58. Android: dark status bar icons on light windows again
59. Keyboards that fit each text field
60. Android: touches and insets follow where the picture is in its window
61. Android: a touch beside the picture is the window's frame's
62. IOS: the links the app is opened with
63. Wayland: a window brought to the front with a token; the window's place written at most twice a second
64. Windows you see through, and windows kept above the others
65. Android: the GPU kept when the picture moves; the web: a touch screen said
66. A temporary folder of the user's own; the window's place written safely at the end
67. Android: Back as Android 16 sends it, a camera's cutout, the mouse's pointer
68. The web: a frame's colors put in the page's order by the WebAssembly
69. Windows: its functions in the program's import table (winapi), not looked up by name
70. Frames with the display (Android's Choreographer and frame rate, Windows' DWM, Wayland's frame callback), the device's heat, the system's memory warning, game controllers on Android
71. Frames in step and without a copy: X11's Present, macOS' CVDisplayLink and bitmap, Android's window buffer lent; another thread may put the frame; the window's native handle; two fingers and the keys for a view under the app on Android
72. Android's window for Vulkan; X11's refresh waited for asleep, not by polling every millisecond; ANGLE's EGL opened on any system's window (eglload's openAngle)
73. `gpuRelays` for every driver with a GPU: Cocoa (OpenGL 2.1 on the window), UIKit (OpenGL ES in a view of its own), SDL 2 and SDL 3 (a window made for OpenGL, the SDL renderer let go of while it draws), the Wayland and screen drivers and GTK 4 through `drivers/gpuread.nim` (EGL with no window, a framebuffer of its own, the changed parts read into the driver's buffer or GTK's surface; `eglload.makeCurrentHere`); `eglload.openOffscreen(..., alpha = true)`: an off-screen surface that keeps its alpha
74. Android: the loop woken from Java, any thread (nativeWake); the system bars' rows and colors for a GPU API that shows its frames itself (Vulkan)
75. UIKit's view as its native window (Metal draws on it); X11's Present events counted where the count lasts, not on a stack long gone
76. `gpuPixels` and `gpuPixelsSize` (`GpuPixelReader`): a GPU API that draws off the screen reads its frame into the Wayland driver's and the screen driver's buffers, the parts that changed, and they show it -- Vulkan draws there so

## Compatibility

- **New enum values** in `KeyCode`, `EventKind`, `MouseButton` and `CursorKind`. A `case` over these enums with no `else` branch needs the new values.
- **New fields** in `Event` and `ScreenLayout` default to zero or false. Drivers that do not set them behave as before.
- **WinAPI:** Alt+key and F10 now come to the app as key events (Alt+F4 still closes the window). The window's client area is the size asked for; before, the title bar and borders were taken out of it.
- **X11:** `drawRGBA` no longer hashes pixels (see commit 7).
- `gpuRelays` and `systemRelays` are optional, and so is every relay added later (`interruptWaitEvent`, `waitVblank`, `nativeWindow`, `setBlurBehind`, the surface's): a driver without one behaves as before.

## Testing

On Linux, for every commit:
- **X11:** the examples build, and `tinyniftest`, `layouttest`, `rgbatest`, `penaxestest` and `nativealphatest` (under xvfb) pass.
- **Windows:** the examples cross-build with MinGW.
- **SDL3, SDL2, GTK4 and macOS:** `nim check` of `examples/paint.nim` passes.
- **Android** (from commit 14 on): `examples/hello.nim` compiles and links as `libmain.so` (arm64, API 24).
- **iOS** (from commit 15 on): `nim check --os:macosx -d:ios` passes.

Not built here: the Cocoa and UIKit Objective-C code (no Mac), and the siwin and FigDraw drivers (only their cursor mapping changed). `tests/inputtest.nim` already fails to compile on master (`isCommandChord`); this PR does not touch it.
