## Windows programs that do not look like malware (0.96.1; BUILDING.md: "Windows: an antivirus
## says the program is a virus"): the kit's Windows functions declared with `winapi` -- in the
## program's import table, not looked up by name as it starts (Nim's `dynlib`, a loader's way)
## --, none on 32-bit Windows (where `winapi` is `dynlib`), the thread-taking calls of
## `hangwatch` only in a program built with -d:retroHangStacks, no GetAsyncKeyState. With MinGW
## on this computer, a program built for Windows and read by tools/winimports.py: its import
## table full, nothing held against it, nothing after its end.

import std/[os, osproc, strutils]

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

let root = currentSourcePath().parentDir.parentDir
let tmp = getTempDir() / "retro-winimports"
removeDir(tmp)
createDir(tmp)

# ---- the sources: no Windows DLL with an import library looked up by name ------------------------

const systemDlls = ["kernel32", "user32", "gdi32", "ole32", "oleaut32", "shell32", "advapi32",
                    "winhttp", "winmm", "imm32", "iphlpapi", "crypt32", "wininet", "shlwapi",
                    "secur32", "ntdll", "msimg32", "comdlg32", "comctl32", "dwmapi", "uxtheme",
                    "shcore", "ws2_32", "version", "psapi", "dnsapi", "bcrypt", "dbghelp",
                    "setupapi", "powrprof", "userenv", "netapi32", "winspool", "opengl32"]
var bad: seq[string]
var sources: seq[string]
for d in ["src", "examples", "packages", "tools"]:
  for f in walkDirRec(root / d): sources.add f
for f in sources:
  if not f.endsWith(".nim") or f.endsWith("winimport.nim"): continue
  var n = 0
  for line in readFile(f).splitLines:
    inc n
    let at = line.find("dynlib:")
    if at < 0: continue
    let q = line.find('"', at)
    if q < 0: continue                       # (a constant: libX11's, SDL's)
    let dll = line[q + 1 ..< line.find('"', q + 1)].toLowerAscii.replace(".dll", "")
    if dll in systemDlls: bad.add f.relativePath(root) & "(" & $n & "): " & line.strip
check bad.len == 0, "no Windows DLL with an import library looked up by name (`dynlib`; " &
                    "`winapi` for it)" & (if bad.len > 0: ":\n" & bad.join("\n") else: "")

# (0.99.8: a `winapi` function declared inside a proc -- the first of its DLL there links the DLL's
# import library with a `passL` there, which Nim 2.6 takes only at a module's level)
var inProc: seq[string]
for f in sources:
  if not f.endsWith(".nim") or f.endsWith("winimport.nim"): continue
  let lines = readFile(f).splitLines
  for i, line in lines:
    if "winapi: \"" notin line or line.len == 0 or line[0] != ' ': continue
    var j = i - 1
    while j >= 0 and (lines[j].strip.len == 0 or lines[j][0] in {' ', '#'}): dec j
    if j < 0: continue
    let top = lines[j]
    if not (top.startsWith("proc ") or top.startsWith("func ") or top.startsWith("method ") or
            top.startsWith("iterator ") or top.startsWith("template ")): continue
    var body = false                         # (a header on several lines is not a body)
    for k in j ..< i:
      let code = lines[k].split('#')[0].strip
      if code.endsWith("="): body = true
    if body: inProc.add f.relativePath(root) & "(" & $(i + 1) & "): " & line.strip
check inProc.len == 0, "no `winapi` function declared inside a proc (Nim 2.6: `passL` at a " &
                       "module's level)" & (if inProc.len > 0: ":\n" & inProc.join("\n") else: "")

# ---- an app's C for Windows -----------------------------------------------------------------------

proc cFor(name, flags: string; app = "hello"): string =
  ## (the C of an example for Windows, its kit's modules' alone, as one text)
  let cache = tmp / name
  let (o, code) = execCmdEx("nim c --compileOnly --hints:off --warnings:off --os:windows " &
                            "--app:gui --threads:on -d:release " & flags & " --nimcache:" &
                            quoteShell(cache) & " --path:" & quoteShell(root / "src") & " " &
                            quoteShell(root / "examples" / app & ".nim"))
  doAssert code == 0, o
  for f in walkFiles(cache / "@pretroui*.c"): result.add readFile(f)

let c64 = cFor("amd64", "--cpu:amd64")
check c64.count("nimGetProcAddr(") <= 4,
      "64-bit Windows: the kit's functions in the import table, called through it -- " &
      $c64.count("nimGetProcAddr(") & " looked up by name (WinRT's, from Windows 8 on: system.nim)"
check "__imp_CreateWindowExW" in c64 and "__imp_BitBlt" in c64,
      "...CreateWindowExW, BitBlt: through their slots in the import table"
check "SuspendThread" notin c64 and "GetThreadContext" notin c64 and "ReadProcessMemory" notin c64,
      "...no thread held still and read (hangwatch without -d:retroHangStacks)"
check "GetAsyncKeyState" notin c64, "...no GetAsyncKeyState"
let mail = cFor("mail", "--cpu:amd64", "mail")
check mail.count("nimGetProcAddr(") == 0 and "__imp_InitializeSecurityContextW" in mail,
      "Retro Mail's C for Windows (its own TLS, SChannel's secur32): nothing looked up by name"
let stacks = cFor("stacks", "--cpu:amd64 -d:retroHangStacks")
check "SuspendThread" in stacks and "GetThreadContext" in stacks,
      "-d:retroHangStacks: a window that stops answering tells what its thread was doing"
writeFile(tmp / "w32.nim", "import retroui/uirelays/drivers/winimport\n" &
          "proc GetKeyState(k: int32): int16 {.stdcall, winapi: \"user32\", importc.}\n" &
          "echo GetKeyState(16)\n")
let (o32, code32) = execCmdEx("nim c --compileOnly --hints:off --os:windows --cpu:i386 --nimcache:" &
                              quoteShell(tmp / "i386") & " --path:" & quoteShell(root / "src") & " " &
                              quoteShell(tmp / "w32.nim"))
var c32 = ""
for f in walkFiles(tmp / "i386" / "*w32*.c"): c32.add readFile(f)
check code32 == 0 and "nimGetProcAddr(" in c32 and "__imp_" notin c32,
      "32-bit Windows: `winapi` is `dynlib` there (its import libraries' names carry the " &
      "arguments' size)" & o32

# ---- a program: what tools/winimports.py reads in it ---------------------------------------------

if findExe("x86_64-w64-mingw32-gcc").len > 0 and findExe("python3").len > 0:
  let exe = tmp / "hello.exe"
  let (o, code) = execCmdEx("nim c --hints:off --warnings:off -d:mingw --cpu:amd64 --app:gui " &
                            "-d:release --threads:on --nimcache:" & quoteShell(tmp / "exe") &
                            " --path:" & quoteShell(root / "src") & " -o:" & quoteShell(exe) &
                            " " & quoteShell(root / "examples" / "hello.nim"))
  check code == 0, "examples/hello.nim built for Windows with MinGW" & (if code != 0: ": " & o else: "")
  let (w, wcode) = execCmdEx("python3 " & quoteShell(root / "tools" / "winimports.py") &
                             " --check " & quoteShell(exe))
  check wcode == 0, "...its import table full, nothing held against it: " & w.strip
else:
  echo "  --   no MinGW here: the program itself not read (the CI's Windows builds are)"

removeDir(tmp)
echo "winimports: ", passed, " checks passed"
