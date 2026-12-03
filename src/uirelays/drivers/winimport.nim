# Windows' own functions linked as every Windows program links them: in the
# program's import table, called through its slot there (`__imp_Name`, what
# a C program's `__declspec(dllimport)` calls) -- not looked up by name as the
# program starts (Nim's `dynlib`: LoadLibrary and GetProcAddress, the way
# a program that hides what it calls does it, which virus scanners hold
# against it).
#
#   proc GetKeyState(key: int32): int16 {.stdcall, winapi: "user32", importc.}
#   proc setCursor(c: HCURSOR): HCURSOR {.stdcall, winapi: "user32", importc: "SetCursor".}
#
# The DLL's import library is linked (MinGW's and zig's `-luser32`, VC++'s
# user32.lib). On 64-bit Windows; elsewhere -- 32-bit Windows, whose names
# in an import library carry their arguments' size -- it is `dynlib` as
# before. As with `dynlib`, a function the system does not have stops the
# program as it starts: one that only newer Windows has is looked up by
# hand (LoadLibrary, GetProcAddress) where it is used.

{.used.}                     # (imported everywhere a Windows function is declared; used on Windows)

import std/[macros, strutils]

var linked {.compileTime.}: seq[string]   # (the import libraries named once)

macro winapi*(lib: static[string]; def: untyped): untyped =
  ## On a proc declared from a DLL of Windows, in place of `dynlib: "lib"`.
  def.expectKind nnkProcDef
  var cname = ""
  var keep = newNimNode(nnkPragma)
  for p in def.pragma:
    if p.kind == nnkIdent and (p.eqIdent("importc") or p.eqIdent("stdcall")): discard
    elif p.kind == nnkExprColonExpr and p[0].eqIdent("importc"): cname = p[1].strVal
    elif p.kind == nnkExprColonExpr and p[0].eqIdent("dynlib"): discard
    else: keep.add p
  let nameNode = if def[0].kind == nnkPostfix: def[0][1] else: def[0]
  if cname.len == 0: cname = $nameNode
  let dll = if lib.toLowerAscii.endsWith(".dll"): lib[0 ..< lib.len - 4] else: lib
  when defined(windows) and defined(amd64):
    result = newStmtList()
    if dll.toLowerAscii notin linked:
      linked.add dll.toLowerAscii
      let lnk = when defined(vcc): dll & ".lib" else: "-l" & dll
      result.add nnkPragma.newTree(newColonExpr(ident"passL", newLit(lnk)))
    # (the import table's slot: the function's address, put there by Windows as it loads the
    # program)
    let slot = genSym(nskVar, "imp" & cname)
    let slotType = nnkProcTy.newTree(def.params.copyNimTree,
                                     nnkPragma.newTree(ident"stdcall", ident"gcsafe",
                                       newColonExpr(ident"raises", nnkBracket.newTree())))
    result.add nnkVarSection.newTree(nnkIdentDefs.newTree(
      nnkPragmaExpr.newTree(slot, nnkPragma.newTree(ident"global",
        newColonExpr(ident"importc", newLit("__imp_" & cname)))),
      slotType, newEmptyNode()))
    var call = newCall(slot)
    for i in 1 ..< def.params.len:
      for j in 0 ..< def.params[i].len - 2: call.add def.params[i][j]
    var wrapper = def.copyNimTree
    wrapper.pragma = keep
    wrapper.pragma.add ident"stdcall"
    wrapper.pragma.add ident"inline"
    wrapper.body = newStmtList(call)
    result.add wrapper
  else:
    var d = def.copyNimTree
    d.pragma = keep
    d.pragma.add ident"stdcall"
    d.pragma.add newColonExpr(ident"dynlib", newLit(lib))
    d.pragma.add newColonExpr(ident"importc", newLit(cname))
    result = d
