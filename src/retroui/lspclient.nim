## A language server's client (0.99.35): a program that knows a language -- `nimlangserver` for
## Nim, `pylsp` or `pyright-langserver --stdio` for Python, `clangd` for C -- started beside the
## app and asked, in the Language Server Protocol (JSON-RPC over its standard input and output),
## what is wrong in a text (its diagnostics), what can be typed at a place (completion) and what a
## word is (hover). `codeEdit(src, server = ls)` shows them: wavy lines under what is wrong, the
## message under the mouse, Ctrl+Space's list (also after a "."), a word's help where the mouse
## rests.
##
## .. code-block:: nim
##   let ls = startLanguageServer("nimlangserver", file = "main.nim")
##   app "Code", 700, 500:
##     codeEdit(src, lines = -1, server = ls)
##
## Its answers are read by a thread of its own and taken in by the frames (`pollServer`, which
## `codeEdit` calls); a frame waits on nothing. Not in a web page, nor on Android and iOS (no
## programs to start there): `startLanguageServer` gives a server that is not running.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, tables]
import threadstart
when not (defined(wasm) or defined(android) or defined(ios)):
  import std/[json, os, osproc, streams, typedthreads]

type
  LspSeverity* = enum
    ## How bad a diagnostic is.
    lsError = 1, lsWarning, lsInfo, lsHint
  LspDiag* = object
    ## Something the server found in the text: from `line`, `col` to `endLine`, `endCol` (lines
    ## from 0, columns in bytes of the line from 0).
    line*, col*, endLine*, endCol*: int
    severity*: LspSeverity
    message*: string
  LspItem* = object
    ## One thing completion offers: what it shows, what it types, what it is.
    label*, insert*, detail*: string
  LanguageServer* = ref object
    ## A language server started beside the app (`startLanguageServer`).
    running*: bool              ## it answers (false: never started, or it ended)
    ready*: bool                ## it said hello back (initialize answered)
    error*: string              ## why it is not running, the last thing it wrote on its error output
    diags*: seq[LspDiag]        ## what is wrong in the text it was sent last
    items*: seq[LspItem]        ## the last completion's offers (`askCompletion`)
    itemsFor*: int              ## the place they are for (a byte in the text), -1: none
    hover*: string              ## the last hover's words (`askHover`)
    hoverFor*: int              ## the place they are for, -1: none
    version*: int               ## how many times the text was sent
    uri: string
    languageId: string
    nextId: int
    pending: Table[int, tuple[meth: string; at: int]]
    text: string                ## the text sent last
    waitingText: bool           ## a text to send once it said hello
    when not (defined(wasm) or defined(android) or defined(ios)):
      p: Process
      inbox: ptr Channel[string]
      readers: array[2, Thread[(FileHandle, ptr Channel[string], bool)]]

proc lineCol(s: string; at: int): (int, int) =
  ## (a byte of the text: its line and its column in UTF-16 units, as the protocol counts)
  var line, start = 0
  for i in 0 ..< min(at, s.len):
    if s[i] == '\n':
      inc line
      start = i + 1
  var col = 0
  var i = start
  while i < min(at, s.len):
    let b = s[i].uint8
    let n = if b < 0x80: 1 elif b < 0xE0: 2 elif b < 0xF0: 3 else: 4
    col += (if n == 4: 2 else: 1)
    i += n
  (line, col)

proc byteOf*(s: string; line, col: int): int =
  ## The byte of `s` at a line and a column in UTF-16 units (the protocol's): its end when past it.
  var l = 0
  var i = 0
  while l < line and i < s.len:
    if s[i] == '\n': inc l
    inc i
  var c = 0
  while i < s.len and s[i] != '\n' and c < col:
    let b = s[i].uint8
    let n = if b < 0x80: 1 elif b < 0xE0: 2 elif b < 0xF0: 3 else: 4
    c += (if n == 4: 2 else: 1)
    i += n
  min(i, s.len)

proc colBytes(s: string; line, col: int): int =
  ## (a column in UTF-16 units as bytes from its line's start)
  var start = 0
  var l = 0
  while l < line and start < s.len:
    let k = s.find('\n', start)
    if k < 0:
      start = s.len
      break
    start = k + 1
    inc l
  byteOf(s, line, col) - start

when defined(wasm) or defined(android) or defined(ios):
  proc startLanguageServer*(command: string; args: openArray[string] = []; file = "untitled.nim";
                            languageId = "nim"; root = ""): LanguageServer =
    ## No programs to start here: a server that is not running.
    LanguageServer(error: "no language servers here", itemsFor: -1, hoverFor: -1)
  proc pollServer*(ls: LanguageServer) = discard
  proc sendText*(ls: LanguageServer; text: string) = discard
  proc askCompletion*(ls: LanguageServer; at: int) = discard
  proc askHover*(ls: LanguageServer; at: int) = discard
  proc stopLanguageServer*(ls: LanguageServer) = discard
else:
  proc reader(a: (FileHandle, ptr Channel[string], bool)) {.thread.} =
    ## (its output read, a message at a time -- "Content-Length: N", a blank line, N bytes --, each
    ## sent to the frames; its error output's lines sent as "\0err ..."; "\0end" when it ended)
    let (h, ch, errs) = a
    var f: File
    when defined(windows):
      # (a pipe's handle there, not a C file's number: made one)
      proc osfHandle(h: int; flags: cint): cint {.importc: "_open_osfhandle", header: "<io.h>".}
      let fd = FileHandle(osfHandle(int(h), 0))
    else:
      let fd = h
    if not open(f, fd, fmRead):
      ch[].send("\0end")
      return
    var line: string
    try:
      if errs:
        while f.readLine(line): ch[].send("\0err " & line)
      else:
        while true:
          var n = -1
          while true:
            if not f.readLine(line): raise newException(IOError, "ended")
            if line.len == 0 or line == "\r": break
            if line.toLowerAscii.startsWith("content-length:"):
              n = parseInt(line[15 .. ^1].strip)
          if n < 0: continue
          var body = newString(n)
          if n > 0 and f.readBuffer(body[0].addr, n) != n: break
          ch[].send(body)
    except CatchableError: discard
    ch[].send("\0end")

  proc post(ls: LanguageServer; j: JsonNode) =
    if not ls.running: return
    let body = $j
    try:
      ls.p.inputStream.write("Content-Length: " & $body.len & "\r\n\r\n" & body)
      ls.p.inputStream.flush()
    except CatchableError:
      ls.running = false
      ls.error = "it stopped taking messages"

  proc request(ls: LanguageServer; meth: string; params: JsonNode; at = -1) =
    inc ls.nextId
    ls.pending[ls.nextId] = (meth, at)
    ls.post(%*{"jsonrpc": "2.0", "id": ls.nextId, "method": meth, "params": params})

  proc notify(ls: LanguageServer; meth: string; params: JsonNode) =
    ls.post(%*{"jsonrpc": "2.0", "method": meth, "params": params})

  proc startLanguageServer*(command: string; args: openArray[string] = []; file = "untitled.nim";
                            languageId = "nim"; root = ""): LanguageServer =
    ## Starts `command` (found on the PATH) with `args` as the language server for `file` -- its
    ## path tells it which file the text is (it need not be on the disk) --, in `root` (its
    ## folder when ""). Check `running`; `error` says why not.
    result = LanguageServer(itemsFor: -1, hoverFor: -1, languageId: languageId)
    let path = absolutePath(file)
    let dir = if root.len > 0: absolutePath(root) else: path.parentDir
    result.uri = "file://" & (when defined(windows): "/" & path.replace('\\', '/') else: path)
    try:
      result.p = startProcess(command, workingDir = dir, args = args, options = {poUsePath})
    except CatchableError as e:
      result.error = "cannot start " & command & ": " & e.msg
      return
    result.running = true
    result.inbox = cast[ptr Channel[string]](allocShared0(sizeof(Channel[string])))
    result.inbox[].open()
    if not (startThread(result.readers[0], reader, (result.p.outputHandle, result.inbox, false)) and
            startThread(result.readers[1], reader, (result.p.errorHandle, result.inbox, true))):
      # (the first one, if it runs, ends with the program's output; its channel is left to it)
      result.running = false
      result.error = "cannot start " & command & ": the system gives no thread"
      result.p.terminate()
      result.p = nil
      return
    let rootUri = "file://" & (when defined(windows): "/" & dir.replace('\\', '/') else: dir)
    result.request("initialize", %*{
      "processId": getCurrentProcessId(), "rootUri": rootUri, "rootPath": dir,
      "capabilities": {"textDocument": {
        "synchronization": {"didSave": false},
        "publishDiagnostics": {"relatedInformation": false},
        "completion": {"completionItem": {"snippetSupport": false}},
        "hover": {"contentFormat": ["plaintext", "markdown"]}}},
      "workspaceFolders": [{"uri": rootUri, "name": dir.lastPathPart}]})

  proc sendText*(ls: LanguageServer; text: string) =
    ## The text, whole, to the server (opened the first time, changed after): its diagnostics come
    ## back as it finds them. Nothing when it is the text sent last.
    if ls == nil or not ls.running: return
    if ls.version > 0 and text == ls.text: return
    ls.text = text
    if not ls.ready:
      ls.waitingText = true
      return
    inc ls.version
    if ls.version == 1:
      ls.notify("textDocument/didOpen", %*{"textDocument": {"uri": ls.uri, "languageId": ls.languageId,
                                                           "version": 1, "text": text}})
    else:
      ls.notify("textDocument/didChange", %*{"textDocument": {"uri": ls.uri, "version": ls.version},
                                             "contentChanges": [{"text": text}]})

  proc where(ls: LanguageServer; at: int): JsonNode =
    let (l, c) = lineCol(ls.text, at)
    %*{"textDocument": {"uri": ls.uri}, "position": {"line": l, "character": c}}

  proc askCompletion*(ls: LanguageServer; at: int) =
    ## What can be typed at byte `at` of the text sent last: `items` when it answers (`itemsFor`
    ## then `at`).
    if ls == nil or not ls.running or not ls.ready or ls.version == 0: return
    ls.request("textDocument/completion", ls.where(at), at)

  proc askHover*(ls: LanguageServer; at: int) =
    ## What the word at byte `at` is: `hover` when it answers (`hoverFor` then `at`).
    if ls == nil or not ls.running or not ls.ready or ls.version == 0: return
    ls.request("textDocument/hover", ls.where(at), at)

  proc hoverText(c: JsonNode): string =
    ## (a hover's contents: a string, {kind, value}, {language, value}, or a list of them)
    case c.kind
    of JString: c.getStr
    of JObject: c{"value"}.getStr
    of JArray:
      var parts: seq[string]
      for x in c: parts.add hoverText(x)
      parts.join("\n")
    else: ""

  proc take(ls: LanguageServer; msg: string) =
    var j: JsonNode
    try: j = parseJson(msg)
    except CatchableError: return
    if j.kind != JObject: return
    let meth = j{"method"}.getStr
    let id = j{"id"}
    if meth.len > 0 and id != nil:
      # (a question of the server's: answered with nothing -- a configuration's, with a null each)
      var res = newJNull()
      if meth == "workspace/configuration":
        res = newJArray()
        for _ in j{"params", "items"}.getElems: res.add newJNull()
      ls.post(%*{"jsonrpc": "2.0", "id": id, "result": res})
      return
    if meth == "textDocument/publishDiagnostics":
      if j{"params", "uri"}.getStr != ls.uri: return
      ls.diags.setLen(0)
      for d in j{"params", "diagnostics"}.getElems:
        let a = d{"range", "start"}
        let b = d{"range", "end"}
        let l0 = a{"line"}.getInt
        let l1 = b{"line"}.getInt
        ls.diags.add LspDiag(line: l0, col: colBytes(ls.text, l0, a{"character"}.getInt),
                             endLine: l1, endCol: colBytes(ls.text, l1, b{"character"}.getInt),
                             severity: LspSeverity(clamp(d{"severity"}.getInt(1), 1, 4)),
                             message: d{"message"}.getStr)
      return
    if id == nil or id.kind != JInt: return
    let k = id.getInt
    if k notin ls.pending: return
    let (asked, at) = ls.pending[k]
    ls.pending.del k
    let res = j{"result"}
    case asked
    of "initialize":
      ls.ready = true
      ls.notify("initialized", newJObject())
      if ls.waitingText:
        ls.waitingText = false
        let t = ls.text
        ls.text = ""
        ls.sendText(t)
    of "textDocument/completion":
      ls.items.setLen(0)
      let list = if res != nil and res.kind == JObject: res{"items"} else: res
      if list != nil and list.kind == JArray:
        for it in list:
          let label = it{"label"}.getStr
          var ins = it{"insertText"}.getStr
          if ins.len == 0: ins = it{"textEdit", "newText"}.getStr
          if ins.len == 0: ins = label
          ls.items.add LspItem(label: label, insert: ins, detail: it{"detail"}.getStr)
      ls.itemsFor = at
    of "textDocument/hover":
      ls.hover = if res != nil and res.kind == JObject: hoverText(res{"contents"}).strip else: ""
      ls.hoverFor = at
    else: discard

  proc pollServer*(ls: LanguageServer) =
    ## Takes in what the server said since (`codeEdit` calls it each frame): nothing waited on.
    if ls == nil or ls.inbox == nil: return
    while true:
      let (got, msg) = ls.inbox[].tryRecv()
      if not got: break
      if msg == "\0end":
        if ls.running:
          ls.running = false
          if ls.error.len == 0: ls.error = "it ended"
      elif msg.startsWith("\0err "): ls.error = msg[5 .. ^1]
      else: ls.take(msg)

  proc stopLanguageServer*(ls: LanguageServer) =
    ## Asks it to end (shutdown, exit), then ends it if it does not.
    if ls == nil: return
    if ls.running:
      ls.request("shutdown", newJNull())
      ls.notify("exit", newJNull())
      ls.running = false
      try:
        ls.p.inputStream.close()
        if ls.p.waitForExit(1000) == -1 or ls.p.running: ls.p.terminate()
        discard ls.p.waitForExit(1000)
      except CatchableError: discard
      try: ls.p.kill()
      except CatchableError: discard
    if ls.inbox == nil: return
    # (its readers end as its pipes close; then their channel is freed -- the sanitizers' build
    # found it lost. shortcut: a child of the server still holding a pipe keeps it, a few bytes,
    # rather than wait on it)
    for _ in 0 ..< 100:
      if not ls.readers[0].running and not ls.readers[1].running: break
      sleep(10)
    if ls.readers[0].running or ls.readers[1].running: return
    joinThreads(ls.readers)
    while ls.inbox[].tryRecv().dataAvailable: discard
    ls.inbox[].close()
    deallocShared(ls.inbox)
    ls.inbox = nil
