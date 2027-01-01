## The driver: an app started with RETRO_DRIVE=PORT takes commands on
## 127.0.0.1:PORT -- one JSON object a line, one answer a line -- and does
## them as a person would: it finds a control by its name (as a screen
## reader reads it, as the inspector shows it), clicks it, types, presses
## keys, waits for a window to come. For tests, smoke runs and the Android
## emulator job, from any language; `retrokit drive` speaks it from a shell:
##
## .. code-block:: sh
##   RETRO_DRIVE=7000 ./notes &
##   retrokit drive 7000 click "New"
##   retrokit drive 7000 type "Shopping list"
##   retrokit drive 7000 key ctrl+s
##   retrokit drive 7000 wait "Saved" --timeout 3000
##   retrokit drive 7000 tree
##
## The commands (`cmd`), and what else each takes:
##
## ==========  ===============================================================
## tree        every control of the last frame: `nodes`, each with its
##             `index`, `role`, `name`, `value`, `states`, `x y w h` (the
##             window's logical pixels) and `parent`
## find        a control: `name` (any case; failing that, a part of it; ""
##             any), `role` ("button", "textField", "menuItem"...; several
##             as "button|link"), `nth` (the n-th, from 0) -- or `index`, or
##             `node`: a node's `id` (the same while it is shown).
##             With no role, a control that is not a label comes first (the
##             label "Name:" names the box after it: the box is meant)
## click       the middle of a control (as `find`), or `x`, `y`; `button`
##             ("left", "right", "middle"), `clicks` (2: a double click),
##             `finger` (true: a finger, not a mouse), `hold` (ms the
##             button or the finger stays down: 600 with a finger is a long
##             press, a touch screen's right click)
## move        the pointer over a control or to `x`, `y` (hover, tips)
## scroll      the wheel over a control or at `x`, `y`: `lines` (up > 0)
## focused     the control with the keyboard's focus is this one (as
##             `find`): fails, saying which has it, when it is another
## nodialog    no dialog or sheet is open (0.99.23): fails, naming it,
##             when one is
## press       a control pressed as a screen reader presses it (no pointer)
## focus       the keyboard's focus to a control
## set         a control's value as a screen reader sets it: `value` (a
##             text box's text, a slider's number, a list's item)
## key         `key`: "Enter", "F12", "ctrl+s", "shift+Tab", "alt+f"
## type        `text`, as typed on a keyboard (any language)
## frames      `count` frames drawn anew with nothing changed (0.99.61; 60), then
##             what they were: `frames`, `ms` one took in the mean, `most` the
##             longest, `changed` how many showed something new, `allocs` what they
##             asked of the memory at rest (a build with `-d:nimAllocStats`)
## report      the frame report so far as `text` (`frameReportText`, with the app's
##             notes); `file`: written there (0.99.61)
## memory      the program's memory as `text` (`memoryReport`, `memoryFacts`);
##             `file`: written there (0.99.61)
## wait        `frames` frames, or `ms` milliseconds, or until a control
##             (as `find`) is there -- `gone`: true, until it is not --
##             at most `timeout` ms (5000)
## info        the window: `title`, `w`, `h`, `zoom`, `rtl`, `frames`, the
##             `focused` control, `dp` (logical pixels in a design pixel:
##             a size in dp is `w / dp`), `touch` (a touch screen),
##             `fingers` (finger-sized controls), `keyboard` (the focused
##             control asks for the on-screen keyboard), `below` (the
##             window's bottom the system covers: its bars, the keyboard)
## lowmemory   (0.99.62) the device short of memory, as Android tells an app: `level`
##             ("critical", "low"); it is well again once the app has drawn
## gpulost     (0.99.62) the GPU lost -- OpenGL's, Vulkan's, any -- and come back (nothing
##             where no GPU draws the window)
## background  (0.99.62) the app sent away for `secs` (1), then back
## size        (0.99.62) the window `w` x `h` logical pixels: sized, or a phone turned
##             (the window kept in memory, X11, Windows, macOS). Each of these four is
##             answered once the app has drawn again, or fails: it did not in five seconds
## quit        the window's close box, as a person clicks it (the app may
##             still ask "Save changes?")
## shot        the window's picture: `png` (base64), `w`, `h`; `max` the
##             longest side (smaller: scaled down); `file`: written there
## tools       the app's own tools (`retroui/aichat`'s `publishTools`):
##             `tools`, each `name`, `description`, `params` (a JSON Schema)
## tool        one of them run: `name`, `args` (its arguments as JSON text);
##             `text`, what it did
## ==========  ===============================================================
##
## Every answer has `ok` (and `error` when it is false) and the `id` the
## command had. An action (click, key, type...) is answered once the app has
## taken it and drawn the frames after it, with the control as it is then
## (`node`): the next command sees what it did.
##
## **A script from the command line**, no port: `RETRO_SCRIPT` -- steps split by ";" --
## runs them in the app as it starts; `RETRO_SNAPSHOT` keeps the window in memory (nothing
## shown, `RETRO_SIZE` its size), writes its picture as a PNG once the steps are done and the
## app is at rest, and ends the app (1: a step failed, said on stderr; 2: not a script);
## `RETRO_PLAY` plays the steps in the window at a person's pace, a dot where each click lands
## -- for a film or a GIF of a feature:
##
## .. code-block:: sh
##   RETRO_SCRIPT="click:New;type:Shopping list;key:ctrl+s;wait:Saved" RETRO_SNAPSHOT=new.png ./notes
##   RETRO_PLAY="click:Add;type:Milk;key:enter;wait:2" ./notes
##
## The steps: `click:NAME` (or `click:@X,Y`, a point in logical pixels: a canvas, a picture),
## `dblclick:NAME`, `rclick:NAME`, `drag:NAME>@X,Y` (or `drag:@X,Y>@X,Y`: pressed there, moved,
## let go at the second point; 0.99.31: a finger's on a touch screen, RETRO_TOUCH=1 -- past a few
## pixels it pans what is under it unless the control keeps it), `type:TEXT`, `key:ctrl+s`,
## `wait:SECONDS` (the seconds as they pass -- with RETRO_SNAPSHOT too, whose window keeps a
## faster clock of its own: a thread's or the network's answer has the time it takes) or
## `wait:NAME` (until it is there), `focus:NAME`, `set:NAME=VALUE`,
## `shot:FILE` (a picture then), `scroll:SECONDS` (or `scroll:SECONDS:NAME`: a finger's swipes up and
## down that long, in the control), `report:FILE` (the frame report so far, `frameReportText` with
## the app's notes: a script with one counts the frames from its start), `memory:FILE` (0.99.18:
## the program's memory, `memoryReport` and `memoryFacts`), `nodialog` (0.99.23: fails when a
## dialog or a sheet is open -- an app at rest at its start shows none), what Android does to an app
## (0.99.62; each fails when the app has not drawn again in five seconds): `lowmemory:critical` (or `low`), `gpulost`,
## `background:SECONDS` (sent away, then back), `size:WxH` (the window sized, or turned); `quit`; "\;" a semicolon
## in a step, "\ " a space at its end or its start, which are passed over else (0.99.61: `type:\ ` types one). The first step waits for the window's first frame on the screen; RETRO_SNAPSHOT
## with no steps is that frame. A self test of an app on a phone, in one line (0.99.9):
##
## .. code-block:: sh
##   RETRO_SCRIPT="click:Channels;scroll:10;click:BBC Arabic;wait:10;report:/sdcard/Download/self.txt;quit"
##
## **Inside the app**: `driveAsk(command, done)` runs a command as a client would and gives its
## answer to `done` -- an assistant's tools that click and type (`retroui/assistant`'s
## `uiTools`). `retrokit mcp PORT` speaks the driver to an AI agent as an MCP server.
##
## Only the machine itself can connect (127.0.0.1), one program at a time,
## and only an app started with RETRO_DRIVE opens a port; RETRO_DRIVE=0
## takes any free port and says which on stderr. While it waits for a
## command no frame is drawn (it looks every 50 ms). Not in web pages.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/strutils
import uirelays/[input, access]
when not defined(wasm):
  import std/[os, nativesockets, base64, tables, times]
  import std/unicode except strip   # (its strip cuts letters: docs/nim-bugs.md)
  import core, gfx, inspect, headless, appicon, imaging, frameprof

var drivePortNow = 0

proc drivePort*(): int = drivePortNow
  ## The port the driver listens on; 0 when it does not (no RETRO_DRIVE).

var
  agentAllow*: proc (what: string; answer: proc (allowed: bool) {.closure.}) {.closure.}
    ## How the app asks its user to allow what an agent wants to do with a control marked
    ## `agentConfirm` -- its own dialog, then `answer(true)` or `answer(false)`; the agent's
    ## command waits meanwhile (0.93). Not set: such a command is refused, the change left to
    ## the person.
  appToolsJson*: proc (): string {.closure.}
    ## (the app's own tools as a JSON array: `retroui/aichat`'s `publishTools` sets it)
  appToolCall*: proc (name, args: string; done: proc (text: string) {.closure.}) {.closure.}
    ## (one of them run, its arguments as JSON text: `publishTools` sets it)

proc roleWord*(r: AccessRole): string =
  ## A role as the driver names it: "button", "textField", "menuItem".
  result = ($r)[2 .. ^1]
  result[0] = result[0].toLowerAscii

proc parseRoles*(s: string): set[AccessRole] =
  ## "button", "text field", "menuItem|link": the roles named (any case,
  ## spaces or not); unknown names are left out.
  for part in s.split({'|', ','}):
    let want = part.toLowerAscii.replace(" ", "").replace("_", "")
    if want.len == 0: continue
    for r in AccessRole:
      if ($r)[2 .. ^1].toLowerAscii == want: result.incl r

proc parseKey*(s: string; key: var KeyCode; mods: var set[Modifier]): bool =
  ## "ctrl+shift+s", "Enter", "F12", "alt+f": the key and its modifiers.
  mods = {}
  let parts = s.split('+')
  for i, p in parts:
    let w = p.strip.toLowerAscii
    if i < parts.len - 1:
      case w
      of "ctrl", "control", "cmd", "command": mods.incl CtrlPressed
      of "shift": mods.incl ShiftPressed
      of "alt", "option": mods.incl AltPressed
      of "gui", "super", "win", "meta": mods.incl GuiPressed
      else: return false
      continue
    let name = case w
      of "escape": "esc"
      of "return": "enter"
      of "del": "delete"
      of "ins": "insert"
      of "pgup": "pageup"
      of "pgdn", "pgdown": "pagedown"
      of " ", "spacebar": "space"
      else: w
    for k in KeyCode:
      if k != KeyNone and ($k)[3 .. ^1].toLowerAscii == name:
        key = k
        return true
  false

when not defined(wasm):
  # ---- a command's fields: a flat JSON object read here (no JSON library:
  # an app carries the driver, so it stays small) ----

  type
    Field = tuple[key, val: string; text: bool]   # text: it came as a JSON string
    Req = seq[Field]

  proc has(q: Req; k: string): bool =
    for f in q:
      if f.key == k: return true

  proc str(q: Req; k: string; d = ""): string =
    for f in q:
      if f.key == k: return f.val
    d

  proc num(q: Req; k: string; d = 0): int =
    for f in q:
      if f.key == k:
        try: return int(parseFloat(f.val))
        except ValueError: return d
    d

  proc flag(q: Req; k: string): bool = q.str(k) in ["true", "1"]

  proc isNumber(q: Req; k: string): bool =
    for f in q:
      if f.key == k: return not f.text

  proc parseReq(s: string; q: var Req): bool =
    ## (one object of strings, numbers, true, false and null; false when it
    ## is not that)
    var i = 0
    template ws() =
      while i < s.len and s[i] in {' ', '\t', '\r', '\n'}: inc i
    proc quoted(s: string; i: var int; v: var string): bool =
      inc i                                  # (the opening ")
      while i < s.len:
        let c = s[i]
        if c == '"':
          inc i
          return true
        if c == '\\' and i + 1 < s.len:
          inc i
          case s[i]
          of 'n': v.add '\n'
          of 't': v.add '\t'
          of 'r': v.add '\r'
          of 'b': v.add '\b'
          of 'f': v.add '\f'
          of 'u':
            if i + 4 >= s.len: return false
            var cp = 0
            try: cp = parseHexInt(s[i + 1 .. i + 4]) except ValueError: return false
            i += 4
            # (a surrogate pair: the letter past U+FFFF)
            if cp in 0xD800 .. 0xDBFF and i + 6 < s.len and s[i + 1] == '\\' and s[i + 2] == 'u':
              var lo = 0
              try: lo = parseHexInt(s[i + 3 .. i + 6]) except ValueError: lo = 0
              if lo in 0xDC00 .. 0xDFFF:
                cp = 0x10000 + (cp - 0xD800) shl 10 + (lo - 0xDC00)
                i += 6
            v.add Rune(cp).toUTF8
          else: v.add s[i]                   # (\" \\ \/)
          inc i
        else:
          v.add c
          inc i
      false
    ws()
    if i >= s.len or s[i] != '{': return false
    inc i
    ws()
    if i < s.len and s[i] == '}': return true
    while i < s.len:
      ws()
      if i >= s.len or s[i] != '"': return false
      var k = ""
      if not quoted(s, i, k): return false
      ws()
      if i >= s.len or s[i] != ':': return false
      inc i
      ws()
      if i >= s.len: return false
      if s[i] == '"':
        var v = ""
        if not quoted(s, i, v): return false
        q.add (k, v, true)
      else:
        let a = i
        while i < s.len and s[i] notin {',', '}', ' ', '\t', '\r', '\n'}: inc i
        let v = s[a ..< i]
        if v.len == 0 or v[0] in {'[', '{'}: return false
        if v != "null": q.add (k, v, false)
      ws()
      if i < s.len and s[i] == ',':
        inc i
        continue
      if i < s.len and s[i] == '}': return true
      return false
    false

  proc jstr(s: string): string =
    ## (a string as JSON writes it)
    result = "\""
    for c in s:
      case c
      of '"': result.add "\\\""
      of '\\': result.add "\\\\"
      of '\n': result.add "\\n"
      of '\r': result.add "\\r"
      of '\t': result.add "\\t"
      of '\0' .. '\x08', '\x0B', '\x0C', '\x0E' .. '\x1F':
        result.add "\\u00" & toHex(ord(c), 2)
      else: result.add c
    result.add '"'

  type
    Waiting = enum wNone, wSettle, wFrames, wMs, wNode, wHold, wTool, wDrag, wSee, wAsk, wNoDialog, wDrawn
    Pending = object
      what: Waiting
      req: Req
      count: int                  # frames seen
      frames: int                 # frames asked for
      allocs: int                 # (0.99.16: what those frames allocated -- -d:nimAllocStats)
      workMs, workMost: float     # (0.99.61: what they took of the processor)
      moved, movedAllocs: int     # (0.99.31: of them, those that changed the screen, and what they made)
      untilMs: int                # (ui.now) when it is given up, or done
      target: uint32              # the control acted on: its id
      name: string
      roles: set[AccessRole]
      nth: int
      gone: bool
      x, y: int                   # (a held press: where it is let go; a drag: where it began)
      toX, toY: int               # (a drag: where it is let go)
      button: MouseButton
      mouse: bool
      wallUntil: float            # (a script's wait: the clock on the wall's time too, 0.99.9)
      step: int                   # (0.99.62: `wDrawn`: what has been done of it)

  var
    scrollUntil = 0.0             # (a script's "scroll": when its swipes end, 0.99.9)
    swipeUp = false               # (... which way the next goes)

  var
    listenFd = osInvalidSocket
    clientFd = osInvalidSocket
    inBuf = ""
    pending: Pending
    framesRun = 0

  proc readable(fd: SocketHandle): bool =
    var fds = @[fd]
    try: selectRead(fds, 0) > 0
    except OSError: false

  proc dropClient() =
    if clientFd != osInvalidSocket: clientFd.close()
    clientFd = osInvalidSocket
    inBuf.setLen(0)
    pending = Pending()

  var
    scripting = false             # (RETRO_SCRIPT, RETRO_SNAPSHOT, RETRO_PLAY: the steps given)
    playing = false               # (RETRO_PLAY: at a person's pace, a dot where each lands)
    steps: seq[Req]
    stepAt = 0
    scriptFailed = false
    snapshotPath = ""
    snapshotSeen*: proc (picture: Bitmap; nodes: openArray[AccessNode]) {.nimcall.}
      ## (0.99.48, `retrokit check`: told of the snapshot's last frame, before the app ends)
    nextStepAt = 0
    restFrom = 0                  # (the steps done: when it began to wait for the app to rest)
    dots: seq[tuple[x, y, at: int]]

  var
    asked: seq[tuple[req: Req; done: proc (answer: string) {.closure.}]]  # (driveAsk's, in turn)
    askedNow: proc (answer: string) {.closure.}  # (the one being done: its answer goes here)
    pendingOurs = false           # (what `pending` waits for is driveAsk's, not a client's)
    toolSaid: tuple[done: bool; text: string]

  proc answer(req: Req; res: string) =
    ## (`res`: the answer's fields, `"ok":true,...`; the command's id added)
    agentActing = false                   # (an agent's change: done with, 0.93)
    if askedNow != nil:
      let d = askedNow
      askedNow = nil
      pendingOurs = false
      d("{" & res & "}")
      return
    if scripting:
      # (a step of a script: a failure said, and the script ends there)
      if res.startsWith("\"ok\":false"):
        scriptFailed = true
        var why = res
        let e = res.find("\"error\":")
        if e >= 0: why = res[e + 8 .. ^1]
        stderr.writeLine "RETRO_SCRIPT: step " & $stepAt & " (" & req.str("step") & ") failed: " & why
      return
    if clientFd == osInvalidSocket: return
    var line = "{" & res
    for f in req:
      if f.key == "id": line.add ",\"id\":" & (if f.text: jstr(f.val) else: f.val)
    line.add "}\n"
    var sent = 0
    while sent < line.len:
      # (a client gone is no SIGPIPE: MSG_NOSIGNAL, or on Apple's systems the
      # socket's SO_NOSIGPIPE, set when it was taken)
      let n =
        when defined(nimdoc): line.len - sent    # (the docs' build: no sockets)
        elif defined(windows) or defined(macosx) or defined(ios):
          send(clientFd, addr line[sent], cint(line.len - sent), 0'i32)
        else: send(clientFd, addr line[sent], line.len - sent, MSG_NOSIGNAL)
      if n <= 0:
        dropClient()
        return
      sent += int(n)

  proc fail(req: Req; why: string) =
    answer(req, "\"ok\":false,\"error\":" & jstr(why))

  proc markOf(i: int): AgentMark =
    ## (what a control is to an agent: its own mark, and the parts round it -- a confirm, a
    ## hidden part -- 0.93)
    var p = i
    var guard = 0
    while p >= 0 and p < accessLast.len and guard < 64:
      let m = agentMarksLast.getOrDefault(accessLast[p].id)
      if p == i: result.secret = m.secret
      if m.confirm.len > 0 and result.confirm.len == 0: result.confirm = m.confirm
      if m.hidden: result.hidden = true
      if p == 0: break
      p = int(accessLast[p].parent)
      inc guard

  proc nodeJson(i: int; n: AccessNode): string =
    let r = nodeRect(n)
    let m = markOf(i)
    result = "{\"index\":" & $i & ",\"id\":" & $n.id & ",\"role\":" & jstr(roleWord(n.role)) & ",\"name\":" &
             jstr(n.name) & ",\"x\":" & $r.x & ",\"y\":" & $r.y & ",\"w\":" & $r.w &
             ",\"h\":" & $r.h & ",\"parent\":" & $n.parent
    if m.secret or n.role == arPasswordField: result.add ",\"secret\":true"
    elif n.value.len > 0: result.add ",\"value\":" & jstr(n.value)
    if m.confirm.len > 0: result.add ",\"confirm\":" & jstr(m.confirm)
    if n.help.len > 0: result.add ",\"help\":" & jstr(n.help)
    if n.key.len > 0: result.add ",\"key\":" & jstr(n.key)
    if n.letter != '\0': result.add ",\"letter\":" & jstr($n.letter)
    if n.states.len > 0:
      result.add ",\"states\":["
      var first = true
      for s in n.states:
        var w = ($s)[2 .. ^1]
        w[0] = w[0].toLowerAscii
        if not first: result.add ','
        result.add jstr(w)
        first = false
      result.add ']'
    result.add '}'

  proc byId(id: uint32): int =
    for i, n in accessLast:
      if n.id == id: return i
    -1

  proc findAll(name: string; roles: set[AccessRole]; nth: int): int =
    ## (with a modal dialog open, its controls first, then what came after it -- a list it
    ## dropped down, a menu: a person reaches those, not the same name behind it)
    var m = -1
    for i, n in accessLast:
      if asModal in n.states: m = i
    if m < 0:
      result = findNode(accessLast, name, roles, nth)
      if result >= 0 and markOf(result).hidden:
        # (a part hidden from agents: the next one of the name, if any is not)
        var k = nth + 1
        while result >= 0 and markOf(result).hidden and k < nth + 64:
          result = findNode(accessLast, name, roles, k)
          inc k
        if result >= 0 and markOf(result).hidden: result = -1
      return
    var order: seq[int]
    var inDialog = newSeq[bool](accessLast.len)
    for i in m ..< accessLast.len:
      let p = int(accessLast[i].parent)
      inDialog[i] = i == m or (p >= m and p < i and inDialog[p])
      if inDialog[i]: order.add i
    for i in m + 1 ..< accessLast.len:
      if not inDialog[i]: order.add i
    for i in 0 ..< m: order.add i
    let want = name.toLowerAscii
    for pass in 0 .. 1:
      var k = 0
      for i in order:
        let n = accessLast[i]
        if roles.len > 0 and n.role notin roles: continue
        if markOf(i).hidden: continue
        let have = n.name.toLowerAscii
        if (pass == 0 and (want.len == 0 or have == want)) or
           (pass == 1 and want.len > 0 and want in have):
          if k == nth: return i
          inc k
    -1

  proc findCtl(name: string; roles: set[AccessRole]; nth: int): int =
    ## (a control by its name: with no role asked, one that is acted on first -- not a label,
    ## which names the box after it, nor the window, a pane or a group, whose name is the app's
    ## or a page's: "click Dial" the tab, not the window called Dial, 0.99.9 --, then one that is
    ## not a label, then any)
    if roles.len > 0: return findAll(name, roles, nth)
    var acted, others: set[AccessRole]
    for r in AccessRole:
      if r != arLabel: others.incl r
      if r notin {arLabel, arWindow, arPane, arGroup}: acted.incl r
    result = findAll(name, acted, nth)
    if result < 0: result = findAll(name, others, nth)
    if result < 0: result = findAll(name, {}, nth)
    # (0.99.47: the name as the code has it, the app in another language)
    if result < 0 and name.len > 0 and translating():
      let said = plainName(tr(name))
      if said != name: return findCtl(said, roles, nth)
    # (0.99.49: by what it says it does -- a tool button's tip, its name before it had its word's)
    if result < 0 and name.len > 0 and nth == 0:
      let want = name.toLowerAscii
      for i, n in accessLast:
        if n.help.toLowerAscii == want and not markOf(i).hidden: return i

  proc lookup(req: Req): int =
    ## (the control a command is for, in the last frame's tree; -1 none)
    if req.has("index"):
      let i = req.num("index", -1)
      return if i in 0 ..< accessLast.len: i else: -1
    if req.has("node"):
      var id = 0'u32
      try: id = uint32(parseBiggestUInt(req.str("node"))) except ValueError: return -1
      return byId(id)
    findCtl(req.str("name"), parseRoles(req.str("role")), req.num("nth"))

  proc noControl(req: Req): string =
    "no control called \"" & req.str("name") & "\"" &
      (if req.has("role"): " (" & req.str("role") & ")" else: "")

  proc pointOf(req: Req; ex, ey: var int; at: var int): string =
    ## (where a command points, in the driver's units: a control's middle,
    ## or `x`, `y` in logical pixels; "" or why not)
    at = -1
    if req.has("x") and req.has("y") and not req.has("name"):
      let x = req.num("x")
      let y = req.num("y")
      if x < 0 or y < 0 or x >= ui.w or y >= ui.h:
        return "the point " & $x & "," & $y & " is outside the window (" & $ui.w & " x " &
               $ui.h & ")"
      let z = max(1, zoom)
      ex = x * z + z div 2             # (as the screen has it, and a shot of it: 0.99.60, right to left too)
      ey = y * z + z div 2
      return ""
    at = lookup(req)
    if at < 0: return noControl(req)
    let n = accessLast[at]
    if n.id in accessHiddenLast and not req.flag("seen"):
      return "\0see"          # (scrolled out of its pane's view: scrolled to first, then done)
    let r = nodeRect(n)
    if r.w <= 0 or r.h <= 0 or r.x + r.w div 2 < 0 or r.y + r.h div 2 < 0 or
       r.x + r.w div 2 >= ui.w or r.y + r.h div 2 >= ui.h:
      return "\"" & n.name & "\" is out of sight (at " & $r.x & "," & $r.y & ")"
    let keys = keyboardRect()
    if keys.h > 0 and r.y + r.h div 2 >= keys.y:
      # (0.99.61: under the on-screen keyboard: its page scrolled to it, as a person does; a press there is the keyboard's)
      if not req.flag("seen"): return "\0see"
      return "\"" & n.name & "\" is under the on-screen keyboard (at " & $r.x & "," & $r.y & ")"
    ex = n.x + n.w div 2
    ey = n.y + n.h div 2
    ""

  proc nextFrame() =
    ## (another frame soon: a wake-up, which stays -- a redraw asked for is
    ## dropped after a few in a row, to show the frame)
    wakeIn(1)

  proc seeFirst(req: Req; at: int) =
    ## (a control scrolled out of view: its pane scrolled to it, as a screen reader asks, and
    ## the command done again a few frames later -- once)
    accessRequests.add AccessRequest(action: aaScrollIntoView, id: accessLast[at].id)
    var again = req
    again.add ("seen", "true", false)
    pending = Pending(what: wSee, req: again)
    nextFrame()

  proc settle(req: Req; target: uint32) =
    ## (answered once the events are taken and two frames ran after them)
    pending = Pending(what: wSettle, req: req, target: target)
    nextFrame()

  proc needsPerson(req: Req; cmd: string): string =
    ## (what the person must allow first: a click, a press, a value, Enter or Space on a control
    ## marked `agentConfirm` -- or in a part marked so; "" none)
    if req.flag("allowed"): return ""
    var at = -1
    case cmd
    of "click", "press", "set", "drag":
      if req.has("x") and req.has("y") and not req.has("name"):
        at = nodeAt(accessLast, req.num("x"), req.num("y"))
      else: at = lookup(req)
    of "key":
      let k = req.str("key").toLowerAscii
      if k in ["enter", "return", "space", "kpenter"]:
        for i, n in accessLast:
          if asFocused in n.states: at = i
    else: discard
    if at < 0: return ""
    markOf(at).confirm

  var backAt = 0.0                # (`background`: when the app comes back; 0 it is here)

  proc backPoll(): bool {.nimcall.} =
    ## (while the app is away it draws nothing and no timer of it runs: its coming back, from the wait for input)
    if backAt > 0 and epochTime() >= backAt:
      backAt = 0
      feedEvent Event(kind: AppResumeEvent)
      result = true
    if backAt == 0:
      let i = idlePollers.find(backPoll)
      if i >= 0: idlePollers.delete(i)

  proc doCommand(req: Req) =
    let cmd = req.str("cmd").toLowerAscii
    if cmd in ["click", "press", "set", "drag", "key", "type", "focus", "scroll", "move"]:
      let ask = needsPerson(req, cmd)
      if ask.len > 0:
        if agentAllow == nil:
          fail(req, "this needs the person: " & ask & " -- ask them to do it")
          return
        # (the app asks its user; the command waits for the answer)
        pending = Pending(what: wAsk, req: req, name: ask, count: 0)
        let p = addr pending
        agentAllow(ask, proc (allowed: bool) =
          if p.what == wAsk: p.count = if allowed: 1 else: 2
          wakeIn(1))
        return
      agentActing = cmd notin ["focus", "scroll", "move"]
    case cmd
    of "tree":
      var nodes = ""
      for i, n in accessLast:
        if markOf(i).hidden: continue           # (a part hidden from agents, 0.93)
        if nodes.len > 0: nodes.add ','
        nodes.add nodeJson(i, n)
      answer(req, "\"ok\":true,\"nodes\":[" & nodes & "]")
    of "find":
      let i = lookup(req)
      if i < 0: fail(req, noControl(req))
      else: answer(req, "\"ok\":true,\"node\":" & nodeJson(i, accessLast[i]))
    of "nodialog":
      # (0.99.23: no dialog or sheet open -- an app at rest at its start shows none; Ramsa TV's
      # New Block dialog did, its sheet's "last item" matched an empty list's -1. Looked at in a
      # frame's whole tree made after it is asked: after `frames:N`, none is kept)
      accessKeep = true
      pending = Pending(what: wNoDialog, req: req)
      nextFrame()
    of "focused":
      var at = -1
      for i, n in accessLast:
        if asFocused in n.states: at = i
      let i = lookup(req)
      if at < 0: fail(req, "nothing has the focus")
      elif i == at or (i >= 0 and accessLast[i].id == accessLast[at].id):
        answer(req, "\"ok\":true,\"node\":" & nodeJson(at, accessLast[at]))
      else:
        let n = accessLast[at]
        fail(req, "the focus is on " & roleWord(n.role) & " \"" & n.name & "\", not " &
                  (if req.has("role"): req.str("role") & " " else: "") & "\"" & req.str("name") & "\"")
    of "info":
      var res = "\"ok\":true,\"title\":" &
                jstr(if accessLast.len > 0: accessLast[0].name else: "") &
                ",\"w\":" & $ui.w & ",\"h\":" & $ui.h & ",\"zoom\":" & $max(1, zoom) &
                ",\"rtl\":" & $ui.rtl & ",\"frames\":" & $framesRun &
                ",\"dp\":" & $dpf(1.0) & ",\"touch\":" & $ui.touch & ",\"fingers\":" & $fingers() &
                ",\"keyboard\":" & $keyboardWanted() & ",\"below\":" & $(ui.h - ui.bottom)
      for i, n in accessLast:
        if asFocused in n.states:
          res.add ",\"focused\":" & nodeJson(i, n)
          # (what it is in: a list's item reaches the list, scrolled or not)
          res.add ",\"within\":["
          var p = int(n.parent)
          var first = true
          var guard = 0
          while p > 0 and p < accessLast.len and guard < 64:
            if not first: res.add ','
            res.add $accessLast[p].id
            first = false
            p = int(accessLast[p].parent)
            inc guard
          res.add ']'
          break
      answer(req, res)
    of "click", "move", "scroll":
      var ex, ey, at: int
      let why = pointOf(req, ex, ey, at)
      if why == "\0see":
        seeFirst(req, at)
        return
      if why.len > 0:
        fail(req, why)
        return
      let mouse = not req.flag("finger")
      feedEvent Event(kind: MouseMoveEvent, x: ex, y: ey, fromMouse: mouse)
      if cmd == "click":
        let b = case req.str("button", "left").toLowerAscii
                of "right": RightButton
                of "middle": MiddleButton
                else: LeftButton
        let hold = req.num("hold")
        if hold > 0:
          # (held: let go after `hold` ms of frames -- a long press)
          feedEvent Event(kind: MouseDownEvent, x: ex, y: ey, button: b, clicks: 1,
                          fromMouse: mouse)
          pending = Pending(what: wHold, req: req, untilMs: ui.now + hold, x: ex, y: ey,
                            button: b, mouse: mouse,
                            target: if at >= 0: accessLast[at].id else: 0'u32)
          wakeIn(1)
          return
        for c in 1 .. clamp(req.num("clicks", 1), 1, 3):
          feedEvent Event(kind: MouseDownEvent, x: ex, y: ey, button: b, clicks: c,
                          fromMouse: mouse)
          feedEvent Event(kind: MouseUpEvent, x: ex, y: ey, button: b, fromMouse: mouse)
      elif cmd == "scroll":
        feedEvent Event(kind: MouseWheelEvent, y: req.num("lines", -3), fromMouse: mouse)
      settle(req, if at >= 0: accessLast[at].id else: 0'u32)
    of "drag":
      # (pressed where it points, moved a frame at a time to `toX`, `toY` -- logical pixels --
      # in `steps` moves, let go there: a stroke on a canvas, a slider's knob, a splitter)
      var ex, ey, at: int
      let why = pointOf(req, ex, ey, at)
      if why == "\0see":
        seeFirst(req, at)
        return
      if why.len > 0:
        fail(req, why)
        return
      let tx = req.num("toX", -1)
      let ty = req.num("toY", -1)
      if tx < 0 or ty < 0 or tx >= ui.w or ty >= ui.h:
        fail(req, "the point " & $tx & "," & $ty & " is outside the window (" & $ui.w & " x " &
                  $ui.h & ")")
        return
      let z = max(1, zoom)
      # (0.99.31: a script's drag on a touch screen -- RETRO_TOUCH=1 -- is a finger's: past a few
      # pixels it pans what is under it, as a phone does, unless the control it pressed keeps it;
      # as the mouse's, a control of its own that lost a real finger's drag moved fine here)
      let mouse = not req.flag("finger") and not (ui.touch and req.str("step").len > 0)
      let b = case req.str("button", "left").toLowerAscii
              of "right": RightButton
              of "middle": MiddleButton
              else: LeftButton
      feedEvent Event(kind: MouseMoveEvent, x: ex, y: ey, fromMouse: mouse)
      feedEvent Event(kind: MouseDownEvent, x: ex, y: ey, button: b, clicks: 1, fromMouse: mouse)
      pending = Pending(what: wDrag, req: req, x: ex, y: ey,
                        toX: tx * z + z div 2,
                        toY: ty * z + z div 2, frames: clamp(req.num("steps", 12), 1, 200),
                        button: b, mouse: mouse,
                        target: if at >= 0: accessLast[at].id else: 0'u32)
      nextFrame()
    of "press", "focus", "set":
      let i = lookup(req)
      if i < 0:
        fail(req, noControl(req))
        return
      let id = accessLast[i].id
      case cmd
      of "press": accessRequests.add AccessRequest(action: aaPress, id: id)
      of "focus": accessRequests.add AccessRequest(action: aaFocus, id: id)
      else:
        var q = AccessRequest(action: aaSetValue, id: id, text: req.str("value"))
        try: q.num = parseFloat(q.text) except ValueError: discard
        accessRequests.add q
      settle(req, id)
    of "key":
      var k: KeyCode
      var mods: set[Modifier]
      if not parseKey(req.str("key"), k, mods):
        fail(req, "no key called \"" & req.str("key") & "\"")
        return
      feedEvent Event(kind: KeyDownEvent, key: k, mods: mods, hasMods: true)
      feedEvent Event(kind: KeyUpEvent, key: k, mods: mods, hasMods: true)
      if mods != {}:
        # (then Ctrl, Shift, Alt let go too, as a hand does: a click after Ctrl+V is a click,
        # not a Ctrl+click)
        feedEvent Event(kind: KeyUpEvent, key: KeyNone, mods: {}, hasMods: true)
      settle(req, 0)
    of "type":
      for r in req.str("text").runes:
        # (as a keyboard: a key down before each letter, then the letter)
        feedEvent Event(kind: KeyDownEvent, key: KeyNone, hasMods: true)
        var e = Event(kind: TextInputEvent)
        let s = r.toUTF8
        for j in 0 ..< min(4, s.len): e.text[j] = s[j]
        feedEvent e
      settle(req, 0)
    of "report", "memory":
      # (0.99.61, from Daftar: what a script writes to a file, asked over the port too)
      let text = if cmd == "report": frameReportText()
                 elif memoryReportHook != nil: memoryReportHook()
                 else: ""
      if cmd == "memory" and memoryReportHook == nil:
        fail(req, "retroui/memwatch is not in this program")
        return
      if req.has("file"):
        try:
          writeFile(req.str("file"), text)
          answer(req, "\"ok\":true")
        except IOError, OSError: fail(req, "could not write " & req.str("file"))
      else: answer(req, "\"ok\":true,\"text\":" & jstr(text))
    of "wait", "frames":
      if cmd == "frames" or req.has("frames"):
        pending = Pending(what: wFrames, req: req, frames: max(1, req.num((if cmd == "frames": "count" else: "frames"),
                                                                          (if cmd == "frames": 60 else: 1))))
        # (0.99.17: the frames as the user has them -- the tree for screen readers not made unless
        # one is on, RETRO_ACCESS=1; the driver made it for itself each frame: an app's
        # allocations at rest counted with it were not the user's)
        accessKeep = false
        nextFrame()
      elif req.has("name") or req.has("role"):
        pending = Pending(what: wNode, req: req, name: req.str("name"),
                          roles: parseRoles(req.str("role")), nth: req.num("nth"),
                          gone: req.flag("gone"),
                          untilMs: ui.now + max(0, req.num("timeout", 5000)))
        nextFrame()
      else:
        let ms = max(0, req.num("ms"))
        pending = Pending(what: wMs, req: req, untilMs: ui.now + ms,
                          wallUntil: if req.flag("wall"): epochTime() + ms / 1000 else: 0.0)
        wakeIn(max(1, ms))
    of "lowmemory", "gpulost", "background", "size":
      # (0.99.62, from Daftar: what Android does to an app, tried on any system)
      var said = ""
      case cmd
      of "lowmemory":
        let level = req.str("level", "critical").toLowerAscii
        if level notin ["critical", "low"]: said = "no level \"" & level & "\" (critical, low)"
        elif pretendPressureHook == nil: said = "retroui/memwatch is not in this program"
        else: pretendPressureHook(if level == "low": 1 else: 2)
      of "gpulost":
        if not loseGpuNow() and not gpuComing():
          stderr.writeLine "gpulost: no GPU draws this window: nothing to lose"
          nextFrame()
          answer(req, "\"ok\":true,\"gpu\":false")
          return
      of "background":
        feedEvent Event(kind: AppPauseEvent)
        if backPoll notin idlePollers: idlePollers.add backPoll
      else:
        if req.num("w") < 1 or req.num("h") < 1: said = "a size is W x H, in logical pixels"
        elif not setWindowSize(req.num("w"), req.num("h")):
          said = "this window's size is the system's to give (RETRO_SNAPSHOT keeps the window in memory, of any size)"
      if said.len > 0:
        fail(req, said)
        return
      pending = Pending(what: wDrawn, req: req, name: cmd, count: framesShown(), x: req.num("w"), y: req.num("h"),
                        wallUntil: epochTime() + 5, gone: cmd == "gpulost" and not drawnWithGpu())
      if cmd == "background":
        backAt = epochTime() + max(0.05, (try: parseFloat(req.str("secs", "1")) except ValueError: 1.0))
        pending.wallUntil = backAt + 5
      drawAllAnew()
      nextFrame()
    of "quit":
      answer(req, "\"ok\":true")
      feedEvent Event(kind: WindowCloseEvent)
    of "shot":
      var b = framePicture()
      if b == nil: b = headlessShot()
      if b == nil or b.w <= 0:
        fail(req, "no picture of the window: the GPU draws it (RETRO_GPU=cpu: the processor does)")
        return
      let most = req.num("max")
      if most > 0 and max(b.w, b.h) > most: b = thumbnail(b, most, most)
      let data = png(b.w, b.h, b.px)
      var bytes = newString(data.len)
      if data.len > 0: copyMem(addr bytes[0], unsafeAddr data[0], data.len)
      if req.has("file"):
        try:
          writeFile(req.str("file"), bytes)
          answer(req, "\"ok\":true,\"w\":" & $b.w & ",\"h\":" & $b.h)
        except IOError, OSError: fail(req, "could not write " & req.str("file"))
      else:
        answer(req, "\"ok\":true,\"w\":" & $b.w & ",\"h\":" & $b.h & ",\"png\":" & jstr(base64.encode(bytes)))
    of "tools":
      answer(req, "\"ok\":true,\"tools\":" & (if appToolsJson != nil: appToolsJson() else: "[]"))
    of "tool":
      if appToolCall == nil:
        fail(req, "the app has no tools of its own")
        return
      toolSaid = (false, "")
      pending = Pending(what: wTool, req: req)
      try:
        appToolCall(req.str("name"), req.str("args", "{}"), proc (text: string) =
          toolSaid = (true, text)
          wakeIn(1))
      except CatchableError as e: toolSaid = (true, "failed: " & e.msg)
      nextFrame()
    else:
      fail(req, "no command \"" & cmd & "\" (tree, find, focused, nodialog, info, click, move, " &
                "scroll, drag, press, focus, set, key, type, wait, frames, report, memory, lowmemory, " &
                "gpulost, background, size, quit, shot, tools, tool)")

  proc drawnAgain(p: Pending): int =
    ## (`wDrawn`: 1 the app has drawn again after what was done to it, 0 not yet, -1 it did not)
    case p.name
    of "background":
      if backAt > 0 or ui.paused: return 0
    of "gpulost":
      # (one that was only about to start: lost once it draws; then the processor draws, then it is back)
      if p.step == 0:
        if p.gone: (if loseGpuNow(): pending.gone = false)
        elif not drawnWithGpu(): pending.step = 1
      if pending.step == 0 or not drawnWithGpu():
        return (if epochTime() > p.wallUntil: -1 else: 0)
    of "size":
      if (ui.w != p.x or ui.h != p.y): return (if epochTime() > p.wallUntil: -1 else: 0)
    else: discard
    if framesShown() >= p.count + 2 and not ui.paused: 1
    elif epochTime() > p.wallUntil: -1
    else: 0

  proc pendingDone(): bool =
    ## (the command waited for is done: answered)
    # (0.99.16: `p` the same as `pending`, not a copy of it each frame -- a request's strings and
    # table copied while a script waits; once done, `pending` moved out, what `p` holds with it)
    let p {.cursor.} = pending
    case p.what
    of wNone: return true
    of wAsk:
      # (the person asked to allow an agent's command: 1 yes, 2 no, 0 not yet)
      if p.count == 0: return false
      let done {.used.} = move(pending)
      if p.count == 1:
        var again = p.req
        again.add ("allowed", "true", false)
        doCommand(again)
        return pending.what == wNone
      fail(p.req, "the person did not allow it: " & p.name)
    of wSettle:
      if eventsWaiting() > 0 or accessRequests.len > 0:
        pending.count = 0
        nextFrame()
        return false
      inc pending.count
      if pending.count < 3:
        nextFrame()
        return false
      var res = "\"ok\":true"
      if p.target != 0:
        let i = byId(p.target)
        if i >= 0: res.add ",\"node\":" & nodeJson(i, accessLast[i])
      let done {.used.} = move(pending)
      answer(p.req, res)
    of wDrawn:
      let how = drawnAgain(pending)
      if how == 0:
        # (drawn anew: a picture that was lost shows in it)
        if not ui.paused: drawAllAnew()
        nextFrame()
        return false
      if p.name == "lowmemory" and pretendPressureHook != nil: pretendPressureHook(-1)
      let done {.used.} = move(pending)
      if how > 0: answer(p.req, "\"ok\":true,\"w\":" & $ui.w & ",\"h\":" & $ui.h)
      else:
        fail(p.req, case p.name
                    of "gpulost": "the GPU did not come back in 5 s: " & gpuDescription()
                    of "size": "the window stayed " & $ui.w & " x " & $ui.h & " (the window manager's word?)"
                    else: "the app has drawn nothing in the 5 s after it")
    of wNoDialog:
      inc pending.count
      if pending.count < 2:
        nextFrame()
        return false
      let done {.used.} = move(pending)
      var at = -1
      for i, n in accessLast:
        if at < 0 and (n.role == arDialog or asModal in n.states): at = i
      if at < 0: answer(p.req, "\"ok\":true")
      else: fail(p.req, "a dialog is open: \"" & accessLast[at].name & "\"")
    of wFrames:
      inc pending.count
      # (0.99.16: the frames' own allocations -- the one before, which took the step, aside;
      # 0.99.31: the frames at rest alone -- one that changed the screen, a clock turned over, a
      # marquee moved, counted apart: `frameChangedScreen`)
      if pending.count >= 2 and frameAllocs > 0:
        if frameChangedScreen: pending.movedAllocs += frameAllocs
        else: pending.allocs += frameAllocs
      if pending.count >= 2 and frameChangedScreen: inc pending.moved
      if pending.count >= 2:
        let took = frameWork()
        pending.workMs += took
        pending.workMost = max(pending.workMost, took)
      if pending.count <= p.frames:
        nextFrame()
        return false
      let done {.used.} = move(pending)
      accessKeep = true
      if done.req.str("cmd") == "frames":
        answer(done.req, "\"ok\":true,\"frames\":" & $done.frames & ",\"ms\":" &
               formatFloat(done.workMs / float(max(1, done.frames)), ffDecimal, 3) & ",\"most\":" &
               formatFloat(done.workMost, ffDecimal, 3) & ",\"changed\":" & $done.moved &
               (if frameAllocs >= 0: ",\"allocs\":" & $done.allocs else: ""))
        return true
      if frameAllocs >= 0:
        # (built with -d:nimAllocStats: said, for a test of frames at rest -- tools/restallocs.sh)
        # (0.99.31: `done`'s count -- `p`, copied as this call began, lacked the last frame's)
        stderr.writeLine "RETRO_SCRIPT: frames:" & $done.frames & " made " & $done.allocs & " allocations" &
                         (if done.moved > 0: " (" & $done.moved & " of them changed the screen: " &
                                             $done.movedAllocs & " more allocations there, not counted)"
                          else: "")
      answer(p.req, "\"ok\":true")
    of wHold:
      if ui.now < p.untilMs:
        wakeIn(max(1, min(50, p.untilMs - ui.now)))   # (frames while it is held)
        return false
      feedEvent Event(kind: MouseUpEvent, x: p.x, y: p.y, button: p.button, fromMouse: p.mouse)
      pending = Pending(what: wSettle, req: p.req, target: p.target)
      nextFrame()
      return false
    of wSee:
      inc pending.count
      if pending.count < 3 or accessRequests.len > 0:
        nextFrame()
        return false
      let done {.used.} = move(pending)
      doCommand(p.req)
      return pending.what == wNone
    of wDrag:
      if eventsWaiting() > 0:
        nextFrame()
        return false
      inc pending.count
      let k = pending.count
      if k > p.frames:
        # (let go a frame after the last move: that frame sees the button still down there)
        feedEvent Event(kind: MouseUpEvent, x: p.toX, y: p.toY, button: p.button,
                        fromMouse: p.mouse)
        pending = Pending(what: wSettle, req: p.req, target: p.target)
      else:
        let mx = p.x + (p.toX - p.x) * k div p.frames
        let my = p.y + (p.toY - p.y) * k div p.frames
        feedEvent Event(kind: MouseMoveEvent, x: mx, y: my, fromMouse: p.mouse)
      nextFrame()
      return false
    of wMs:
      if ui.now < p.untilMs:
        wakeIn(p.untilMs - ui.now)
        return false
      if epochTime() < p.wallUntil:
        # (a window in memory keeps a clock of its own, a frame each time it is asked: the
        # seconds a thread or the network takes waited for as they pass)
        os.sleep(10)
        nextFrame()
        return false
      let done {.used.} = move(pending)
      answer(p.req, "\"ok\":true")
    of wNode:
      let i = findCtl(p.name, p.roles, p.nth)
      if (i >= 0) != p.gone:
        let done {.used.} = move(pending)
        if i >= 0: answer(p.req, "\"ok\":true,\"node\":" & nodeJson(i, accessLast[i]))
        else: answer(p.req, "\"ok\":true")
        return true
      if ui.now >= p.untilMs:
        let done {.used.} = move(pending)
        fail(p.req, "\"" & p.name & "\" " & (if p.gone: "still there" else: "not there") &
                    " after " & p.req.str("timeout", "5000") & " ms")
        return true
      # (the app's own frames show it, or the time runs out)
      wakeIn(p.untilMs - ui.now)
      return false
    of wTool:
      if not toolSaid.done: return false
      let done {.used.} = move(pending)
      answer(p.req, "\"ok\":true,\"text\":" & jstr(toolSaid.text))
    true

  proc driveFrame() =
    ## (every frame's start: the last frame's tree is whole in `accessLast`)
    inc framesRun
    if clientFd == osInvalidSocket and listenFd.readable:
      try:
        let (c, _) = accept(listenFd)
        if c != osInvalidSocket:
          clientFd = c
          when defined(macosx) or defined(ios):
            setSockOptInt(c, SOL_SOCKET, 0x1022, 1)      # (SO_NOSIGPIPE)
          inBuf.setLen(0)
      except OSError: discard
    if clientFd == osInvalidSocket: return
    while clientFd.readable:
      var chunk = newString(65536)
      let n = recv(clientFd, addr chunk[0], cint(chunk.len), 0'i32)
      if n <= 0:
        dropClient()
        return
      chunk.setLen(int(n))
      inBuf.add chunk
      if inBuf.len > 1 shl 24:
        dropClient()                  # (no line in 16 MB: not a driver's client)
        return
    if pendingOurs: return            # (driveAsk's: `askFrame` sees to it)
    if pending.what != wNone and not pendingDone(): return
    if accessLast.len == 0:
      if inBuf.len > 0: nextFrame()     # (the first frame first)
      return
    while pending.what == wNone and clientFd != osInvalidSocket:
      let nl = inBuf.find('\n')
      if nl < 0: break
      let line = inBuf[0 ..< nl].strip
      inBuf = inBuf[nl + 1 .. ^1]
      if line.len == 0: continue
      var req: Req
      if not parseReq(line, req):
        fail(@[], "a command is a JSON object of strings and numbers, a line: " &
                  "{\"cmd\": \"click\", \"name\": \"OK\"} -- not " & line)
        continue
      doCommand(req)

  # ---- a script: RETRO_SCRIPT, RETRO_SNAPSHOT, RETRO_PLAY -----------------------------------------

  proc parseScript*(s: string; steps: var seq[string]): string =
    ## (a script's steps, split at ";" -- "\;" a semicolon in a step, "\ " a space that stays --; "" or why it is not one)
    const Kept = '\x01'
    var cur = ""
    var i = 0
    while i < s.len:
      if s[i] == '\\' and i + 1 < s.len and s[i + 1] == ';':
        cur.add ';'
        i += 2
        continue
      if s[i] == '\\' and i + 1 < s.len and s[i + 1] == ' ':
        cur.add Kept                          # (0.99.61, from Daftar: a space that stays, at an end too)
        i += 2
        continue
      if s[i] == ';':
        if cur.strip.len > 0: steps.add cur.strip.replace(Kept, ' ')
        cur = ""
      else: cur.add s[i]
      inc i
    if cur.strip.len > 0: steps.add cur.strip.replace(Kept, ' ')
    for st in steps:
      let verb = st.split(':', 1)[0].strip.toLowerAscii
      if verb notin ["click", "dblclick", "rclick", "drag", "type", "key", "wait", "shot", "quit", "focus",
                     "set", "scroll", "report", "frames", "memory", "nodialog", "lowmemory", "gpulost", "background", "size"]:
        return "no step \"" & verb & "\" (click, dblclick, rclick, drag, type, key, wait, shot, focus, " &
               "set, scroll, report, frames, memory, nodialog, lowmemory, gpulost, background, size, quit)"
    ""

  proc pointArg(a: string): seq[string] =
    ## (`@X,Y`, a point in logical pixels: its two numbers; @[] it is not one)
    let xy = if a.startsWith("@"): a[1 .. ^1].split(',') else: @[]
    if xy.len == 2 and xy[0].strip.len > 0 and xy[1].strip.len > 0 and
       allCharsInSet(xy[0].strip, Digits) and allCharsInSet(xy[1].strip, Digits):
      result = @[xy[0].strip, xy[1].strip]

  proc stepReq(st: string): Req =
    ## (a step as a driver's command: "click:Open", "drag:@10,10>@200,10", "type:Hi",
    ## "key:ctrl+s", "wait:2" seconds or "wait:Saved" a control, "shot:FILE", "set:Name=value",
    ## "focus:Name", "frames:60" frames with nothing changed, "quit")
    let parts = st.split(':', 1)
    let verb = parts[0].strip.toLowerAscii
    let arg = if parts.len > 1: parts[1] else: ""
    result.add ("step", st, true)
    case verb
    of "drag":
      # (0.99.9: "drag:FROM>@X,Y" -- FROM a control's name or a point --, pressed there, moved
      # in a dozen frames, let go there: a dial turned, a stroke drawn, a slider's knob)
      result.add ("cmd", "drag", true)
      let ends = arg.rsplit('>', 1)
      let a = ends[0].strip
      let p = pointArg(a)
      if p.len == 2: result.add [("x", p[0], false), ("y", p[1], false)]
      else: result.add ("name", a, true)
      let q = if ends.len > 1: pointArg(ends[1].strip) else: @[]
      if q.len == 2: result.add [("toX", q[0], false), ("toY", q[1], false)]
    of "click", "dblclick", "rclick":
      result.add ("cmd", "click", true)
      let a = arg.strip
      let p = pointArg(a)
      if p.len == 2:
        # (a point, logical pixels: "click:@120,48" -- a canvas has no names)
        result.add [("x", p[0], false), ("y", p[1], false)]
      else: result.add ("name", a, true)
      if verb == "dblclick": result.add ("clicks", "2", false)
      if verb == "rclick": result.add ("button", "right", true)
    of "scroll":
      # (0.99.9: "scroll:SECONDS" -- or "scroll:SECONDS:NAME", in that control --: a finger's swipes
      # up and down, one after another, that long: a page scrolled as a person scrolls it)
      let p = arg.split(':', 1)
      result.add [("cmd", "scrollfor", true), ("secs", p[0].strip, true)]
      if p.len > 1 and p[1].strip.len > 0: result.add ("name", p[1].strip, true)
    of "report": result.add [("cmd", "report", true), ("file", arg.strip, true)]
    of "memory": result.add [("cmd", "memory", true), ("file", arg.strip, true)]
    of "nodialog": result.add ("cmd", "nodialog", true)
    of "gpulost": result.add ("cmd", "gpulost", true)
    of "lowmemory":
      result.add ("cmd", "lowmemory", true)
      if arg.strip.len > 0: result.add ("level", arg.strip, true)
    of "background":
      result.add ("cmd", "background", true)
      if arg.strip.len > 0: result.add ("secs", arg.strip, true)
    of "size":
      let wh = arg.toLowerAscii.replace("\xC3\x97", "x").split('x')
      result.add ("cmd", "size", true)
      if wh.len >= 2: result.add [("w", wh[0].strip, false), ("h", wh[^1].strip, false)]
    of "frames":
      # (0.99.15: "frames:N" -- N frames with nothing changed, drawn anew: RETRO_STRICT's
      # allocations, a frame's cost at rest)
      result.add [("cmd", "wait", true), ("frames", arg.strip, false)]
    of "type": result.add [("cmd", "type", true), ("text", arg, true)]
    of "key": result.add [("cmd", "key", true), ("key", arg.strip, true)]
    of "wait":
      result.add ("cmd", "wait", true)
      try: result.add [("ms", $int(parseFloat(arg.strip) * 1000), false), ("wall", "true", false)]
      except ValueError: result.add ("name", arg.strip, true)
    of "shot": result.add [("cmd", "shot", true), ("file", arg.strip, true)]
    of "focus": result.add [("cmd", "focus", true), ("name", arg.strip, true)]
    of "set":
      let kv = arg.split('=', 1)
      result.add [("cmd", "set", true), ("name", kv[0].strip, true),
                  ("value", (if kv.len > 1: kv[1] else: ""), true)]
    else: result.add ("cmd", "quit", true)

  proc writeShot(path: string): bool =
    ## (the window's picture as a PNG: the window kept in memory, `headless`)
    if path.len == 0: return false
    let b = headlessShot()
    if b == nil or b.w <= 0: return false
    let data = png(b.w, b.h, b.px)
    var str = newString(data.len)
    if data.len > 0: copyMem(addr str[0], unsafeAddr data[0], data.len)
    try:
      if path.parentDir.len > 0: createDir(path.parentDir)
      writeFile(path, str)
      true
    except IOError, OSError: false

  const MovingMs = 40
  var movingOn = false
    ## (the last frame asked for another within `MovingMs`: something moves)

  proc seeMoving() = movingOn = ui.wakeAt != 0 and ui.wakeAt - ui.now < MovingMs

  proc finishScript() =
    ## (the steps done: the picture written once the app is at rest -- or two seconds -- and the
    ## app ended; a script alone leaves it running)
    if snapshotPath.len > 0:
      if restFrom == 0: restFrom = ui.now
      if not scriptFailed and (ui.wakeAt != 0 or movingOn) and ui.now - restFrom < 2000:
        # (an animation finishing first. 0.99.62: seen by the frame it asked for -- with no steps the picture was of its
        # first one, a tile's number at 0 on its way up --: this one's own is later than any of theirs)
        wakeIn(MovingMs)
        return
      var code = if scriptFailed: 1 else: 0
      if not scriptFailed and not writeShot(snapshotPath):
        stderr.writeLine "RETRO_SNAPSHOT: could not write " & snapshotPath
        code = 1
      if snapshotSeen != nil and not scriptFailed: snapshotSeen(headlessShot(), accessLast)
      quit(code)
    if scriptFailed and not playing: quit(1)
    scripting = false

  proc snapshotAtEnd() {.nimcall.} =
    ## (0.99.42: the app ended before its steps did -- its own Quit, a step that closed it --: the
    ## picture of its last frame is written still, as RETRO_SNAPSHOT asks)
    if snapshotPath.len > 0 and not scriptFailed:
      if not writeShot(snapshotPath): stderr.writeLine "RETRO_SNAPSHOT: could not write " & snapshotPath
      snapshotPath = ""

  proc dotsDraw() =
    ## (RETRO_PLAY: a dot where each click landed, fading)
    var i = 0
    while i < dots.len:
      let age = ui.now - dots[i].at
      if age > 700:
        dots.delete(i)
        continue
      let a = uint8(160 * (700 - age) div 700)
      disc(float(if ui.rtl: ui.w - 1 - dots[i].x else: dots[i].x), dots[i].y.float, float(dpf(14.0)), color(230, 40, 40, a))
      wakeIn(16)
      inc i

  proc scriptFrame() =
    ## (every frame's start while a script runs: its next step once the last one is done)
    inc framesRun
    if not scripting or pendingOurs: return
    if pending.what != wNone and not pendingDone(): return
    if accessLast.len == 0 or framesShown() == 0:
      # (the first frame shown first -- 0.99.9: the first frame drawn is not always shown, and a
      # picture of the window taken then was black)
      nextFrame()
      return
    if scriptFailed or stepAt >= steps.len:
      finishScript()
      return
    if playing and ui.now < nextStepAt:
      wakeIn(nextStepAt - ui.now)
      return
    let req = steps[stepAt]
    inc stepAt
    if req.str("cmd") in ["report", "memory"]:
      # (0.99.9: the frame report so far -- with the app's notes, `frameReportNotes` -- written;
      # 0.99.18: "memory", the program's memory as `memoryReport` says it)
      let text = if req.str("cmd") == "report": frameReportText()
                 elif memoryReportHook != nil: memoryReportHook()
                 else: "(retroui/memwatch is not in this program)\n"
      try: writeFile(req.str("file"), text)
      except IOError, OSError:
        stderr.writeLine "RETRO_SCRIPT: step " & $stepAt & " (" & req.str("step") & "): could not write " &
                         req.str("file")
      nextFrame()
      return
    if req.str("cmd") == "scrollfor":
      if scrollUntil == 0:
        scrollUntil = epochTime() + (try: parseFloat(req.str("secs")) except ValueError: 1.0)
      if epochTime() >= scrollUntil:
        scrollUntil = 0
        nextFrame()
        return
      dec stepAt                      # (this step again, after this swipe)
      var r = rect(0, 0, ui.w, ui.h)
      let i = if req.has("name"): lookup(req) else: -1
      if i >= 0: r = nodeRect(accessLast[i])
      swipeUp = not swipeUp
      let (y0, y1) = if swipeUp: (r.y + r.h * 3 div 4, r.y + r.h div 4) else: (r.y + r.h div 4, r.y + r.h * 3 div 4)
      var d: Req = @[("step", req.str("step"), true), ("cmd", "drag", true),
                     ("x", $(r.x + r.w div 2), false), ("y", $y0, false),
                     ("toX", $(r.x + r.w div 2), false), ("toY", $y1, false), ("steps", "6", false),
                     ("finger", "true", false)]
      if req.has("name") and i < 0:
        d = @[("step", req.str("step"), true), ("cmd", "drag", true), ("name", req.str("name"), true)]
      doCommand(d)
      return
    if req.str("cmd") == "shot":
      if not writeShot(req.str("file")):
        stderr.writeLine "RETRO_SCRIPT: step " & $stepAt & " (" & req.str("step") &
                         "): no picture (RETRO_SNAPSHOT keeps the window in memory; RETRO_PLAY shows it)"
      nextFrame()
      return
    if playing:
      if req.str("cmd") == "click":
        let i = lookup(req)
        if i >= 0:
          let r = nodeRect(accessLast[i])
          dots.add (r.x + r.w div 2, r.y + r.h div 2, ui.now)
      if req.str("cmd") == "type" and req.str("text").runeLen > 1:
        # (typed a letter at a time, as a person types)
        var rest: seq[Req]
        for r in req.str("text").runes:
          rest.add @[("step", req.str("step"), true), ("cmd", "type", true), ("text", r.toUTF8, true)]
        steps = steps[0 ..< stepAt - 1] & rest & steps[stepAt .. ^1]
        dec stepAt
        nextFrame()
        return
      nextStepAt = ui.now + (if req.str("cmd") == "type": 90 else: 700)
    doCommand(req)

  proc startScript*(script: string; play = false; snapshot = ""): string =
    ## Runs the steps of `script` in this app (as RETRO_SCRIPT does): each a control clicked,
    ## text typed, a key, a wait -- `play` at a person's pace with a dot where each click lands
    ## (RETRO_PLAY: for a film of the app); `snapshot`: the window kept in memory, its picture
    ## written there once the steps are done and the app ended (RETRO_SNAPSHOT). "" or why the
    ## script is not one.
    var texts: seq[string]
    let why = parseScript(script, texts)
    if why.len > 0: return why
    for t in texts: steps.add stepReq(t)
    scripting = true
    playing = play
    snapshotPath = snapshot
    for s in steps:
      if s.str("cmd") == "report":
        startFrameReport()            # (a report asked for: the frames counted from the start)
        break
    accessKeep = true
    endFrameHooks.add seeMoving
    beginFrameHooks.add scriptFrame
    if play: endFrameHooks.add dotsDraw
    if snapshot.len > 0: endHooks.add snapshotAtEnd
    ""

  proc askFrame() =
    ## (every frame's start: the next of `driveAsk`'s commands, once the last is done and no
    ## client's is waiting)
    if pending.what != wNone:
      if not pendingOurs or not pendingDone(): return
    if asked.len == 0: return
    if accessLast.len == 0:
      nextFrame()                     # (the first frame first)
      return
    let (req, done) = asked[0]
    asked.delete(0)
    askedNow = done
    pendingOurs = true
    doCommand(req)
    if pending.what == wNone and askedNow == nil: pendingOurs = false

  var askHooked = false

  proc driveAsk*(command: string; done: proc (answer: string) {.closure.}) =
    ## Runs a driver's command (its JSON object, as a client sends it) inside the app, in a
    ## later frame, as a client's would run; its answer (the JSON a client gets) goes to `done`
    ## once it is done -- a click answered once the app has drawn what it did.
    var req: Req
    if not parseReq(command, req):
      done("{\"ok\":false,\"error\":" & jstr("not a command: " & command) & "}")
      return
    asked.add (req, done)
    accessKeep = true
    if not askHooked:
      askHooked = true
      beginFrameHooks.add askFrame
    nextFrame()

  proc drivePoll(): bool =
    ## (while the app waits: something to accept or to read)
    if clientFd != osInvalidSocket: clientFd.readable
    else: listenFd.readable

  proc startDriver*(port: int): int =
    ## Listen for a driver on 127.0.0.1:`port` (0: any free port), as
    ## RETRO_DRIVE does; the port, or 0 when it could not.
    if drivePortNow != 0: return drivePortNow
    var why = ""
    let fd = createNativeSocket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
    if fd == osInvalidSocket: why = osErrorMsg(osLastError())
    else:
      try:
        setSockOptInt(fd, SOL_SOCKET, SO_REUSEADDR, 1)
        let ai = getAddrInfo("127.0.0.1", Port(port), AF_INET, SOCK_STREAM, IPPROTO_TCP)
        let bound = bindAddr(fd, ai.ai_addr, ai.ai_addrlen.SockLen) >= 0
        freeAddrInfo(ai)
        if not bound or fd.listen(1) < 0: why = osErrorMsg(osLastError())
        else: drivePortNow = int(getLocalAddr(fd, AF_INET)[1])
      except OSError as e: why = e.msg
      if why.len > 0: fd.close()
    if drivePortNow == 0:
      stderr.writeLine "RETRO_DRIVE: no port " & $port & " (" & why & ")"
      return 0
    listenFd = fd
    accessKeep = true
    beginFrameHooks.add driveFrame
    idlePollers.add drivePoll
    drivePortNow

  block:
    # (a script of steps from the command line: RETRO_SCRIPT, its picture RETRO_SNAPSHOT --
    # the window in memory, nothing shown --, RETRO_PLAY played in the window as a person would)
    let play = getEnv("RETRO_PLAY")
    let script = getEnv("RETRO_SCRIPT")
    let shot = getEnv("RETRO_SNAPSHOT")
    if play.len > 0 or script.len > 0 or shot.len > 0:
      if shot.len > 0 and play.len == 0:
        var (w, h) = (1280, 800)
        let size = getEnv("RETRO_SIZE").split('x')
        if size.len == 2:
          try: (w, h) = (parseInt(size[0]), parseInt(size[1])) except ValueError: discard
        useHeadless(w, h)
      let why = startScript(if play.len > 0: play else: script, play = play.len > 0,
                            snapshot = if play.len > 0: "" else: shot)
      if why.len > 0:
        stderr.writeLine "RETRO_SCRIPT: " & why
        quit(2)
  block:
    let v = getEnv("RETRO_DRIVE")
    if v.len > 0:
      let p = try: parseInt(v) except ValueError: -1
      if p in 0 .. 65535:
        let got = startDriver(p)
        if got > 0: stderr.writeLine "RETRO_DRIVE: listening on 127.0.0.1:" & $got
      else:
        stderr.writeLine "RETRO_DRIVE: not a port: " & v
else:
  proc startDriver*(port: int): int = 0
    ## (no sockets in a web page)
  proc driveAsk*(command: string; done: proc (answer: string) {.closure.}) =
    ## (not in a web page yet)
    done("{\"ok\":false,\"error\":\"not in a web page\"}")
