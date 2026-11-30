## Usability tasks: what a person comes to an app to do, done through its window as they would
## do it -- each app started for real, in a home of its own with a few files in it, driven by its
## controls' names (RETRO_DRIVE). A task is a few steps and what should be true after them: a
## file on the disk, a control there, a value in a box. A step that fails, a task left half
## done, or a step that keeps the person waiting more than two seconds is a finding.
##
## The tasks are written in tests/drive/tasks/APP.txt, one file an app:
##
##   app filemanager                    the app (examples/filemanager.nim)
##   home Documents/a.txt = hello       a file in its home, with that text
##   home Music/song.ogg < tests/data/music/t.ogg     a copy of one of the repository's
##   home Pictures/                     a folder
##   mock imap                          the stand-in mail server (tests/imapmock.py): $IMAP and
##                                      $SMTP are its ports in the steps
##   task Make a folder                 a task, then its steps, indented:
##     click "New Folder"                 the driver's words (`retrokit drive`): click, key,
##     type Reports                       type, set, focus, scroll, drag, move, wait; a name
##     key enter                          with spaces in quotes; --role, --nth as there
##     dblclick Documents                 (a double click)
##     expect Reports --role listItem     a control there (waited for, 5 s at most);
##     expect "Name:" --value Reports       and its value
##     gone "Rename" --timeout 20000      a control gone (waited for; 5 s if not said)
##     file Documents/Reports/            on the disk (a folder: with its slash; --timeout as gone)
##     nofile Documents/a.txt             not there
##     filehas notes.txt Hello            a file with that in it
##     sent Hello                         a message the stand-in SMTP server took, with it (30 s:
##                                          Undo Send holds one back 10)
##     shot after-folder                  the window's picture (in the output folder)
##     restart                            closed by its close box, started again: what it kept
##     tree                               the window's controls printed (to write the next steps)
##
##   nim c -d:release -o:build/tasks tests/drive/tasks.nim
##   xvfb-run -a build/tasks tests/drive/tasks/*.txt          (sh tests/drive/tasks.sh)
##   build/tasks --out DIR --slow MS FILE...                  pictures in DIR; slow after MS
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, osproc, json, net, strtabs, strutils, times, monotimes]
import retroui/driveclient

type
  Step = object
    line: int
    words: seq[string]
  Task = object
    title: string
    steps: seq[Step]
  Script = object
    file, app: string
    homes: seq[(string, string, string)]     # (path, "=" or "<" or "/", text or source)
    mocks: seq[string]
    tasks: seq[Task]

proc freePort(): int =
  let s = newSocket()
  s.bindAddr(Port(0), "127.0.0.1")
  result = int(s.getLocalAddr()[1])
  s.close()

proc splitWords(s: string): seq[string] =
  ## (words, those in double quotes kept whole)
  var cur = ""
  var quoted, any = false
  for c in s:
    if c == '"':
      quoted = not quoted
      any = true
    elif c in {' ', '\t'} and not quoted:
      if cur.len > 0 or any: result.add cur
      cur = ""
      any = false
    else: cur.add c
  if cur.len > 0 or any: result.add cur

proc readScript(path: string): Script =
  result.file = path
  var n = 0
  for raw in lines(path):
    inc n
    let line = raw.strip(leading = false)
    let t = line.strip
    if t.len == 0 or t.startsWith("#"): continue
    if line[0] in {' ', '\t'}:
      if result.tasks.len == 0: raise newException(ValueError, path & ":" & $n & ": a step before a task")
      result.tasks[^1].steps.add Step(line: n, words: splitWords(t))
      continue
    let w = t.split(' ', 1)
    let rest = if w.len > 1: w[1].strip else: ""
    case w[0]
    of "app": result.app = rest
    of "task": result.tasks.add Task(title: rest)
    of "mock": result.mocks.add rest
    of "home":
      if " = " in rest:
        let kv = rest.split(" = ", 1)
        result.homes.add (kv[0].strip, "=", kv[1])
      elif " < " in rest:
        let kv = rest.split(" < ", 1)
        result.homes.add (kv[0].strip, "<", kv[1].strip)
      else: result.homes.add (rest, "/", "")
    else: raise newException(ValueError, path & ":" & $n & ": no \"" & w[0] & "\"")

type Run = object
  app: DriveClient
  home, outDir, name: string
  vars: seq[(string, string)]
  imapPort: int
  slowMs: int
  findings: seq[string]
  alive: proc (): bool
  restart: proc (): string

proc subst(r: Run; s: string): string =
  result = s
  for (k, v) in r.vars: result = result.replace("$" & k, v)

proc ask(r: var Run; req: JsonNode; timeoutMs = 30000): JsonNode =
  if not r.alive(): raise newException(IOError, "the app is gone")
  try: result = r.app.ask(req, timeoutMs = timeoutMs)
  except DriveError as e:
    raise newException(IOError, (if r.alive(): "no answer: " else: "the app is gone: ") & e.msg)

proc imapState(r: Run): JsonNode =
  ## (the stand-in server's state: what SMTP took)
  let s = newSocket()
  defer: s.close()
  s.connect("127.0.0.1", Port(r.imapPort), timeout = 5000)
  discard s.recvLine(timeout = 5000)
  s.send("a1 ADMIN STATE\r\n")
  var text = ""
  for _ in 0 ..< 200:
    let l = s.recvLine(timeout = 5000)
    if l.len == 0 or l.startsWith("a1 "): break
    text.add l & "\n"
  # (its JSON on the line after "* ADMIN {length}")
  for line in text.splitLines:
    if line.startsWith("{\""):
      try: return parseJson(line) except CatchableError: discard
  newJObject()

proc doStep(r: var Run; st: Step): string =
  ## "" done, else what went wrong
  var w: seq[string]
  for x in st.words: w.add r.subst(x)
  if w.len == 0: return ""
  let verb = w[0]
  case verb
  of "expect", "gone":
    if w.len < 2: return "a name, please"
    var req = request(@["wait", w[1], "--timeout", "5000"] & (if verb == "gone": @["--gone"] else: @[]))
    var value = ""
    var i = 2
    while i < w.len:
      if w[i] == "--value" and i + 1 < w.len:
        value = w[i + 1]
        inc i
      elif w[i] in ["--role", "--nth", "--timeout"] and i + 1 < w.len:
        req[w[i][2 .. ^1]] = (if w[i] == "--role": %w[i + 1] else: %parseInt(w[i + 1]))
        inc i
      inc i
    if value.len > 0:
      # (the value can take a moment: asked again until it is there)
      let t0 = getMonoTime()
      while true:
        let a = r.ask(req)
        if not a{"ok"}.getBool: return a{"error"}.getStr
        let have = a{"node"}{"value"}.getStr
        if value.toLowerAscii in have.toLowerAscii: return ""
        if (getMonoTime() - t0).inMilliseconds > 5000:
          return "\"" & w[1] & "\" holds \"" & have & "\", not \"" & value & "\""
        discard r.ask(%*{"cmd": "wait", "ms": 200})
    let a = r.ask(req)
    return if a{"ok"}.getBool: "" else: a{"error"}.getStr
  of "file", "nofile", "filehas":
    if w.len < 2: return "a path, please"
    var limit = 5000
    let at = w.find("--timeout")
    if at >= 2 and at + 1 < w.len:
      limit = parseInt(w[at + 1])
      w.setLen(at)
    let p = r.home / w[1]
    let want = verb != "nofile"
    let t0 = getMonoTime()
    while true:
      let there = if w[1].endsWith("/"): dirExists(p) else: fileExists(p)
      var ok = there == want
      if ok and verb == "filehas":
        let text = try: readFile(p) except IOError: ""
        ok = w[2 .. ^1].join(" ") in text
      if ok: return ""
      if (getMonoTime() - t0).inMilliseconds > limit:
        return (if verb == "nofile": w[1] & " is still there"
                elif verb == "filehas" and fileExists(p): w[1] & " does not have \"" & w[2 .. ^1].join(" ") & "\""
                else: w[1] & " is not there")
      sleep(100)
  of "sent":
    let want = w[1 .. ^1].join(" ")
    let t0 = getMonoTime()
    while true:
      let s = r.imapState()
      for m in s{"_sent"}.getElems:
        if want in m.getStr: return ""
      if (getMonoTime() - t0).inMilliseconds > 30000: return "the server took no message with \"" & want & "\""
      sleep(300)
  of "shot":
    createDir(r.outDir)
    let a = r.ask(%*{"cmd": "shot", "file": r.outDir / (r.name & "-" & w[1] & ".png")})
    return if a{"ok"}.getBool: "" else: a{"error"}.getStr
  of "tree":
    # (the window's controls, printed: for writing the next steps)
    let a = r.ask(%*{"cmd": "tree"})
    for n in a{"nodes"}.getElems: echo "      ", describe(n)
    return ""
  of "restart":
    # (closed by its close box and started again in the same home: what it kept)
    return r.restart()
  of "dblclick":
    let a = r.ask(request(@["click"] & w[1 .. ^1] & @["--double"]))
    return if a{"ok"}.getBool: "" else: a{"error"}.getStr
  else:
    var req: JsonNode
    try: req = request(w)
    except ValueError as e: return e.msg
    let a = r.ask(req, timeoutMs = 60000)
    return if a{"ok"}.getBool: "" else: a{"error"}.getStr

proc runScript(sc: Script; outDir: string; slowMs: int; findings: var seq[string]): (int, int) =
  ## (tasks done, tasks in all)
  let name = sc.app
  var exe = "build/drive" / name
  when defined(windows): exe.add ".exe"
  if not fileExists(exe):
    let b = execCmdEx("nim c -d:release --hints:off -o:" & exe & " examples/" & name & ".nim")
    if b.exitCode != 0:
      findings.add name & ": did not build"
      echo b.output
      return (0, sc.tasks.len)
  let home = getTempDir() / "retro-tasks-" & name & "-" & $getCurrentProcessId()
  removeDir(home)
  createDir(home)
  defer: removeDir(home)
  for (p, how, v) in sc.homes:
    let full = home / p
    case how
    of "/": createDir(full)
    of "=":
      createDir(full.parentDir)
      writeFile(full, v.replace("\\n", "\n"))
    else:
      createDir(full.parentDir)
      copyFile(v, full)
  var r = Run(home: home, outDir: outDir, name: name, slowMs: slowMs)
  r.vars.add ("HOME", home)
  var mocks: seq[Process]
  defer:
    for m in mocks:
      if m.running: m.kill()
      m.close()
  for m in sc.mocks:
    if m == "imap":
      let ip = freePort()
      let sp = freePort()
      mocks.add startProcess("python3", args = ["tests/imapmock.py", $ip, $sp],
                             options = {poParentStreams, poUsePath})
      r.imapPort = ip
      r.vars.add ("IMAP", $ip)
      r.vars.add ("SMTP", $sp)
      for _ in 0 ..< 50:
        try:
          let s = newSocket()
          s.connect("127.0.0.1", Port(ip), timeout = 200)
          s.close()
          break
        except OSError: sleep(100)
  var env = newStringTable()
  for k, v in envPairs(): env[k] = v
  for k in ["HOME", "USERPROFILE"]: env[k] = home
  env["APPDATA"] = home / "AppData" / "Roaming"
  env["LOCALAPPDATA"] = home / "AppData" / "Local"
  env["XDG_CONFIG_HOME"] = home / ".config"
  env["XDG_DATA_HOME"] = home / ".local" / "share"
  env["XDG_CACHE_HOME"] = home / ".cache"
  env["XDG_MUSIC_DIR"] = home / "Music"
  var p: Process
  r.alive = proc (): bool = p != nil and p.running
  proc stop() =
    ## (closed as a person closes it, by its close box; killed if it stays)
    if p == nil: return
    if p.running:
      try: discard r.app.ask(%*{"cmd": "quit"}, timeoutMs = 3000)
      except CatchableError: discard
      for _ in 0 ..< 50:
        if not p.running: break
        sleep(100)
      if p.running: p.kill()
    r.app.close()
    p.close()
    p = nil
  proc start(): string =
    let port = freePort()
    env["RETRO_DRIVE"] = $port
    let t0 = getMonoTime()
    p = startProcess(absolutePath(exe), workingDir = home, env = env, options = {poParentStreams})
    try: r.app = driveConnect(port, timeoutMs = 90000, probe = true)
    except DriveError as e: return "did not start: " & e.msg
    discard r.app.ask(%*{"cmd": "wait", "frames": 3})
    echo name, ": started in ", (getMonoTime() - t0).inMilliseconds, " ms"
    ""
  r.restart = proc (): string =
    stop()
    start()
  defer: stop()
  let why = start()
  if why.len > 0:
    findings.add name & ": " & why
    return (0, sc.tasks.len)
  for t in sc.tasks:
    let tt = getMonoTime()
    var why = ""
    var at = 0
    for st in t.steps:
      let s0 = getMonoTime()
      try: why = r.doStep(st)
      except IOError as e: why = e.msg
      let ms = (getMonoTime() - s0).inMilliseconds
      if why.len > 0:
        at = st.line
        break
      if st.words.len > 0 and st.words[0] notin ["wait", "expect", "gone", "file", "nofile",
                                                 "filehas", "sent", "shot", "restart"] and ms > slowMs:
        findings.add name & ": \"" & t.title & "\": " & st.words.join(" ") & " took " & $ms & " ms"
    let ms = (getMonoTime() - tt).inMilliseconds
    if why.len == 0:
      inc result[0]
      echo "  ok    ", t.title, "  (", ms, " ms)"
    else:
      echo "  FAIL  ", t.title, ": line ", at, ": ", why
      findings.add name & ": \"" & t.title & "\" (" & sc.file & ":" & $at & "): " & why
      if r.alive():
        createDir(outDir)
        try:
          discard r.app.ask(%*{"cmd": "shot", "file": outDir / (name & "-failed-" &
                                 t.title.replace(' ', '-').toLowerAscii & ".png")})
          # (back to a known place: what is open closed)
          for _ in 0 ..< 3: discard r.app.ask(%*{"cmd": "key", "key": "escape"})
        except CatchableError: discard
      else: break
  result[1] = sc.tasks.len

when isMainModule:
  var outDir = "build/tasks"
  var slowMs = 2000
  var files: seq[string]
  let args = commandLineParams()
  var i = 0
  while i < args.len:
    case args[i]
    of "--out":
      inc i
      outDir = args[i]
    of "--slow":
      inc i
      slowMs = parseInt(args[i])
    else: files.add args[i]
    inc i
  var findings: seq[string]
  var done, all = 0
  for f in files:
    let sc = readScript(f)
    echo "== ", sc.app, " (", f, ")"
    let (d, a) = runScript(sc, absolutePath(outDir), slowMs, findings)
    done += d
    all += a
  echo "\n", done, " of ", all, " tasks done"
  if findings.len > 0:
    echo findings.len, " findings:"
    for f in findings: echo "  ", f
  quit(if findings.len > 0: 1 else: 0)
