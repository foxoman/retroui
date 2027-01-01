# The inspector and the driver

F12 in a running app, and an app driven from a test, a script or an assistant.

[The manual](README.md) · before: [Jobs, undo, pages and words](jobs-undo-pages.md) · next: [Business apps](business.md)

**The inspector.** F12 over any app built without `-d:release` (in any
build with `RETRO_INSPECT=1`, which shows it from the start) puts a panel
at the side of the window:

- the frame: how long it took to build, how many ran in the last second;
- where the last frames' time went (the frame profiler, on while the
  panel is shown): the app's code, finishing, putting it on the screen,
  the CPU's and the GPU's drawing -- each one's average and longest --
  and the counters (glyphs drawn, draw calls, bytes sent);
- why it ran -- the input it took, or the line of your program that asked
  for it (`ui.redraw = true`, `wakeIn`) -- and what the next one waits
  for: an app at rest waits for input;
- the control under the mouse, outlined, with its kind, name, value, id,
  place and states, and the one with the focus;
- the frame's controls as a tree, as a screen reader reads them;
- the frame tree's containers under the mouse -- panel, row, group, bar,
  sheet, dialog -- each with the time its code took, and the slowest of
  the frame;
- the line of your code that made the control under the mouse
  ("Made at app.nim:42"), and Ctrl+F12 opens it in your editor
  (`openInEditor`): `RETRO_EDITOR` -- a command with `{file}` and
  `{line}` in it, `code -g {file}:{line}` --, else `VISUAL` or `EDITOR` in
  the form that editor takes, else VS Code when it is there.

On a device, without the panel: `showFrameTimes()` or `RETRO_FPS=1` (an
Android app: `adb shell am start --es RETRO_FPS 1 ...`, in any APK) puts a
small box at the window's top right -- frames in the last second, the app's
code and putting the frame on the screen (the last, the slowest of 60), GPU
or CPU, and the containers that took longest (`slowestNodes`).

Shift+F12 moves it to the other side. It takes no click: what is under it
gets them.

**A frame as text**: `frameText()` writes the last frame as a person
reads it -- a line a control, indented under what holds it, its kind, name,
value and states (`places = true`: where it is) --, and
`matchesFrameText("tests/frames/form.txt")` checks a frame against the text
kept there: written the first time (or with `RETRO_TEXT_WRITE=1`), the new
one beside it and the lines that differ when it changed. A test that says
what changed in words, not in pixels (`accessKeep = true` first).

```text
Window "Text"
  Label "Name:"
  Text field "Name:" = World [focused]
  Label "Password:"
  Password field "Password:" [protected]
  Check box "Agree" [checked]
  Button "Send" [default]
```

The inspector's first find was in the kit itself: on X11 every frame shown
woke the program for a second frame (the server's answer to the copy of
the picture), so each caret blink and each timer cost two frames. Now one.

**Knobs** (`retroui/knobs`): `knob("corner", 14.0, 0, 40)` is
14 in the app's code and a slider in a panel F11 shows over the window
(`knobInt` for a whole number): a size, a speed, a colour's part tried
while the app runs, kept in the app's knobs.txt between runs, the panel's
Copy putting the values as code on the clipboard. A value changed in the
code wins over the one kept. A release build has no panel and no file:
each knob is its value (`setKnobs()` or `RETRO_KNOBS=1` to try them on a
phone).

**The driver.** An app started with `RETRO_DRIVE=PORT` takes commands on
127.0.0.1:PORT -- a JSON object a line, an answer a line -- and does them
as a person would: it finds a control by its name (as the inspector shows
it), clicks it, types, presses keys, waits for a window to come. From a
shell:

```sh
RETRO_DRIVE=7000 ./notepad &
retrokit drive 7000 click File --role menu
retrokit drive 7000 key Escape
retrokit drive 7000 type "Shopping list"
retrokit drive 7000 key ctrl+s
retrokit drive 7000 wait "Save As" --timeout 3000
retrokit drive 7000 tree
```

From Nim (`retroui/driveclient`, which needs no window) or any language
that opens a socket:

```nim
import std/json, retroui/driveclient
let app = driveConnect(7000)
discard app.ask(request(["click", "Greet"]))
echo app.ask(%*{"cmd": "find", "name": "Name:"})["node"]["value"]
```

The commands: `tree`, `find`, `info`, `click` (by name or at x, y; right,
double), `move`, `scroll`, `drag` (pressed on a control or at x, y, moved a
frame at a time to X2, Y2, let go: a stroke on a canvas, a slider's knob),
`press`, `focus` and `set` (as a screen reader does them), `key`, `type`,
`wait` (frames, milliseconds, or until a control is there or gone), `quit`
(the close box); and what the app costs (0.99.61): `frames 60` (that many drawn
anew with nothing changed: a frame's milliseconds in the mean, the longest one's, how many showed something
new), `report` (the frame report so far) and `memory` (where the program's memory
is), as text or into a file named after them; and what Android does to an app, tried on any
system (0.99.62): `lowmemory [low|critical]`, `gpulost` (OpenGL's, Vulkan's, any: the processor
draws until it is back), `background [SECONDS]` (sent away, then back), `size 892x412` (the
window sized, a phone turned) -- each answered once the app has drawn again, and failed with why
when it has not in five seconds. In a script: `RETRO_SCRIPT="lowmemory:critical;gpulost;background:5;size:892x412;wait:Saved"`,
with `RETRO_SNAPSHOT` in a CI that has no screen. A name with no `--role` finds the control, not the label
that names it (`set "Name:" Ada` is the box); with a modal dialog open, its
controls are found first (its "Next >", not the one behind it); a control
scrolled out of its pane's view is scrolled to before it is clicked, as a
screen reader asks, one under the on-screen keyboard is brought above it (0.99.61); a shortcut's Ctrl, Shift or Alt is let go after it, as
a hand does; `"node": ID` finds a node by the id `tree` gave it. `info` answers with
the window, the control with the focus and the ids of what it is in.
An action is answered once the app has taken it and drawn the frames
after it, with the control as it is then: the next command sees what it
did. Only the machine itself can connect, only an app started with
`RETRO_DRIVE` listens (`RETRO_DRIVE=0`: any free port, said on stderr),
and while it waits it draws nothing. On
Android: `adb shell am start -n PACKAGE/ACTIVITY --es RETRO_DRIVE 7000`,
then `adb forward tcp:7000 tcp:7000` (an APK built with
`--permission:INTERNET --debuggable`: any app may start another's activity,
so an APK made without `--debuggable` takes only the settings of its look
from its start -- 0.95). Not in web pages.

`sh tests/drive/run.sh` drives the examples so: every tab clicked, every
menu opened and closed (its "..." dialogs too, closed by Esc), every page
walked with Tab alone -- each control reached once, named, Shift+Tab
back, a drop-down opened by Enter and closed by Esc --, every letter
underlined (`&`) one of its kind where one Alt reaches it (the window, a
dialog; in a menu a letter two items share lights the next of them, as
in Windows), the app asked after each step that it is still there,
then closed by its close box (`--strict`, `TOUR_STRICT=1`: what it finds
fails it); the systems workflow runs it on Linux (strict), Windows and
macOS. `--touch` tours them as on a touch screen (`RETRO_TOUCH=1`,
fingers): a control too small for a finger (`--min-dp`, 28 by default;
the kit's own finger sizes are 31 to 35, Apple asks 44 and Google 48),
what shows only with the mouse over a control, a right click's menu a
long press does not open; `--keyboard` also taps a text box on a phone
and checks the on-screen keyboard comes, the box is above it, and it
goes with the focus (the emulator job). The driver's `click ... --hold
700 --finger` is a long press, `focused NAME` says the focus is there,
`info` has `dp`, `touch`, `keyboard` and `below` (what the system
covers), and each node its underlined `letter`. A test in the same program as its app runs the
frames while it waits for the answer (`ask(..., idle = proc () = run())`,
`tests/test_drive.nim`), and a headless test finds controls by name with
`findNode(accessLast, "OK", {arButton})` and `nodeRect` once `accessKeep`
is on (`tests/test_sevenguis.nim`).

`sh tests/drive/tasks.sh` does what a person comes to an app to do,
through its window, and checks it was done (`tests/drive/tasks.nim`): a
task is a few steps in `tests/drive/tasks/APP.txt` -- the driver's words,
`expect` a control there (and its `--value`), `gone`, `file` on the disk,
`sent` (a message the stand-in mail server took), `restart` (the app closed
by its close box and started again in the same home: what it kept) -- in a
home of its own with the files the script puts there. Retro Files makes a
folder, copies, renames, deletes and takes back a file, finds one; Retro
DNS finds, adds, keeps and tests servers; Retro Music finds songs, plays
them faster, opens Your Replay; Retro Mail adds an account against the
stand-in IMAP and SMTP server, reads a message, writes and sends one;
Retro Atelier makes a picture, paints a stroke, blurs it, undoes it and
saves it as PNG and as its own kind. A step that fails, or that keeps the
person waiting more than two seconds, is a finding; the Linux job runs it.
