## A language server of the tests' own (0.99.35, `tests/test_lspclient.nim`): the protocol's
## messages on its standard input and output, as `nimlangserver` speaks it -- it says hello, finds
## each "bad" in the text wrong, offers echo, else and len, and explains echo.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net

import std/[json, strutils]

var text = ""
var uri = ""

proc say(j: JsonNode) =
  let body = $j
  stdout.write("Content-Length: " & $body.len & "\r\n\r\n" & body)
  stdout.flushFile()

proc answer(id: JsonNode; res: JsonNode) = say(%*{"jsonrpc": "2.0", "id": id, "result": res})

proc diagnose() =
  var ds = newJArray()
  var line = 0
  for ln in text.splitLines:
    var p = ln.find("bad")
    while p >= 0:
      ds.add %*{"range": {"start": {"line": line, "character": p},
                          "end": {"line": line, "character": p + 3}},
                "severity": 1, "message": "undeclared identifier: 'bad'"}
      p = ln.find("bad", p + 3)
    inc line
  say(%*{"jsonrpc": "2.0", "method": "textDocument/publishDiagnostics",
         "params": {"uri": uri, "diagnostics": ds}})

proc wordAt(line, col: int): string =
  let lines = text.splitLines
  if line >= lines.len: return ""
  let ln = lines[line]
  var a = min(col, ln.len)
  var b = a
  while a > 0 and ln[a - 1] in IdentChars: dec a
  while b < ln.len and ln[b] in IdentChars: inc b
  ln[a ..< b]

stderr.writeLine "fakelsp: started"
while true:
  var n = -1
  var line: string
  while true:
    if not stdin.readLine(line): quit 0
    if line.len == 0 or line == "\r": break
    if line.toLowerAscii.startsWith("content-length:"): n = parseInt(line[15 .. ^1].strip)
  if n < 0: continue
  var body = newString(n)
  if n > 0 and stdin.readBuffer(body[0].addr, n) != n: quit 0
  let j = parseJson(body)
  let meth = j{"method"}.getStr
  case meth
  of "initialize":
    answer(j["id"], %*{"capabilities": {"textDocumentSync": 1, "hoverProvider": true,
                                         "completionProvider": {"triggerCharacters": ["."]}}})
    # (a question of its own, as servers ask: answered with nothing)
    say(%*{"jsonrpc": "2.0", "id": "p1", "method": "window/workDoneProgress/create",
           "params": {"token": "t"}})
  of "textDocument/didOpen":
    uri = j{"params", "textDocument", "uri"}.getStr
    text = j{"params", "textDocument", "text"}.getStr
    diagnose()
  of "textDocument/didChange":
    text = j{"params", "contentChanges"}[0]{"text"}.getStr
    diagnose()
  of "textDocument/completion":
    answer(j["id"], %*{"isIncomplete": false, "items": [
      {"label": "echo", "detail": "proc"}, {"label": "else"},
      {"label": "len", "insertText": "len", "detail": "proc"}]})
  of "textDocument/hover":
    let w = wordAt(j{"params", "position", "line"}.getInt, j{"params", "position", "character"}.getInt)
    if w == "echo":
      answer(j["id"], %*{"contents": {"kind": "markdown", "value": "proc echo(x: varargs[typed])"}})
    else: answer(j["id"], newJNull())
  of "shutdown": answer(j["id"], newJNull())
  of "exit": quit 0
  else: discard
