## retroweb -- a Retro Nim UI app as a web page: WebAssembly made from Nim's
## C by clang and wasm-ld alone (no Emscripten, no WASI SDK, no other
## tool), with the kit's own C library (`retroui/web/libc`) and page side
## (`retroui/web/retro.js`), both carried inside this program. The page is
## an installable web app (a manifest, icons, a service worker that keeps
## it working offline).
##
##   retroweb app.nim [options]          the page, in build/web
##   retrokit web app.nim [options]      the same
##   retrokit run --web app.nim          built, served, opened in a browser
##
## Options:
##   --out:DIR        where the page goes (build/web)
##   --files:DIR      the app's own files: in /app when it runs, and at
##                    app/... beside the page (`webAppUrl`)
##   --lazy-files     those files kept for offline use only once read (else
##                    the ones under 1 MB at once): many pages of a site
##   --html:FILE      HTML put in the page under the app: what it shows until
##                    the app starts, and what search engines and browsers
##                    without JavaScript read
##   --head:FILE      HTML put in the page's head (a description, a card for
##                    links shared)
##   --icon:FILE.png  the app's icon (a square PNG; a 3.1 window else)
##   --name:TEXT      the name the browser installs it under
##   --small          optimized for size instead of speed (-Oz)
##   --threads[:N]    threads too: a second build with them (app-threads.wasm)
##                    the page takes where the browser allows them -- the
##                    kit's drawing, pictures and maps on every core, the
##                    app's own `createThread` -- N Web Workers started with
##                    the page (the computer's cores, at most 8, else). Not
##                    the default since 0.99.46: a page is one build, without
##                    threads, and runs in every browser -- the second one
##                    takes as long and as much room again
##   --no-threads     one build, without threads: the default
##   --threads-only   with threads alone: no build without them (an app that
##                    cannot do without, Retro Mail); a browser that will not
##                    keep the page apart from other sites gets a message
##   --gpu            its frames drawn with the GPU where the browser has a
##                    real one (the canvas's WebGL 2; the CPU's else, and
##                    without it -- `?gpu=1` in the address tries it anyway)
##   --debug          checks and stack traces kept (slower, bigger; the function
##                    names kept in app.wasm)
##   --no-csp         no Content Security Policy in the page (one with scripts of
##                    its own in --html or --head)
##   --size-report    what takes the room in app.wasm, by module, biggest first
##   --wasi           a WASI program (build/wasi/app.wasm) for Wasmtime, Wasmer,
##                    WAMR, Node: no page, no window, its files through WASI
##   --player         an app for the Retro Player (build/player/app.wasm):
##                    `retrokit play build/player/app.wasm`
##   --memory:MB      the most memory the build with threads may have (1024, 256
##                    to 4096: a big app's -- a big picture --, where a browser
##                    gives it; one that will not gets half as much, down to 256
##                    MB, then the build without threads)
##   --jobs:N         N C compilers at once (else: one a core while the memory
##                    lasts, at most 4 in Termux; or $RETRO_JOBS)
##   --lto:K          full (one optimization of the whole program, the
##                    default), thin (the same in pieces: much less memory --
##                    the default in Termux or with under 3 GB free) or none
##                    (the default for --serve: quick to build)
##   --serve, --watch built and served (and built again on every save)
##   --opens:TYPES    the kinds of file the installed app opens (application/pdf,image/*,.rnote;
##                    Chrome, Edge); --share-target:TYPES what other apps share with it
##                    (text/plain,image/*; Chrome on Android, Edge): `sharedIn` has them (0.99.59)
##   --port:N         served on port N (8765 or the next free one else)
##   --no-open        served without opening the browser
##   anything else goes to the Nim compiler (-d:..., --path:...)
##
## Needs: Nim, and clang with the WebAssembly target and wasm-ld (LLVM's
## lld): `apt install clang lld`, `brew install llvm lld`, LLVM's
## installer on Windows.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, osproc, strutils, hashes, times, asynchttpserver, asyncdispatch, uri, streams,
            tables, algorithm, base64]
import retroui/[codec, buildjobs, sha2, gluemarks, opentypes]

const
  # (joined with "/": read while compiling, on this system, whatever system
  # the tool is built for)
  srcDir = block:
    let p = currentSourcePath()
    p[0 ..< p.rfind({'/', '\\'})]
  webDir = srcDir & "/retroui/web"
  libcSources = ["alloc.c", "string.c", "strconv.c", "printf.c", "stdio.c", "math.c", "cmath.c",
                 "sys.c", "threads.c", "more.c", "wasi.c", "retrolibc.c"]
  libcHeaders = ["_rl.h", "arpa/inet.h", "assert.h", "ctype.h", "dirent.h", "dlfcn.h",
    "errno.h", "fcntl.h", "grp.h", "iconv.h", "inttypes.h", "limits.h", "locale.h", "malloc.h",
    "math.h", "net/if.h", "netdb.h", "netinet/in.h", "netinet/tcp.h", "poll.h",
    "pthread.h", "pwd.h", "sched.h", "setjmp.h", "signal.h", "spawn.h", "stdio.h",
    "stdlib.h", "string.h", "strings.h", "sys/ioctl.h", "sys/mman.h", "sys/resource.h",
    "sys/select.h", "sys/socket.h", "sys/stat.h", "sys/statvfs.h", "sys/syscall.h",
    "sys/time.h", "sys/types.h", "sys/uio.h", "sys/un.h", "sys/utsname.h", "sys/wait.h",
    "termios.h", "time.h", "unistd.h", "wchar.h"]

const cflags = ["--target=wasm32", "-mbulk-memory", "-mnontrapping-fptoint", "-msign-ext",
                "-mmutable-globals", "-mno-atomics", "-msimd128", "-ffunction-sections",
                "-fdata-sections"]
  ## (SIMD: every browser since 2021 -- Chrome 91, Firefox 89, Safari 16.4;
  ## the drawing's loops and the decoders use it as clang finds them)

const kitFonts = ["FreeSans.ttf.z", "FreeSansBold.ttf.z", "FreeSansOblique.ttf.z",
  "FreeSansBoldOblique.ttf.z", "FreeSerif.ttf.z", "FreeSerifBold.ttf.z", "FreeSerifItalic.ttf.z",
  "FreeSerifBoldItalic.ttf.z", "FreeMono.ttf.z", "FreeMonoBold.ttf.z", "FreeMonoOblique.ttf.z",
  "FreeMonoBoldOblique.ttf.z", "LICENSE-FreeFont.txt"]
  ## (GNU FreeFont, the interface's font: FreeSans's Arabic RetroSans's; a page gets those its program
  ## names -- `-d:retroFonts=`)

proc embedded(): seq[(string, string)] {.compileTime.} =
  for f in libcSources: result.add ("libc" / f, staticRead(webDir & "/libc/" & f))
  for f in libcHeaders: result.add ("libc/include" / f, staticRead(webDir & "/libc/include/" & f))
  result.add ("retro.js", staticRead(webDir & "/retro.js"))
  # (the kit's fonts beside the page: the one it starts in beside the program, the others after)
  for f in kitFonts: result.add ("kit/fonts/" & f, staticRead(srcDir & "/retroui/fonts/" & f))

const files = embedded()

proc kitHash(): string =
  var h: Hash = 0
  for (n, d) in files: h = h !& hash(n) !& hash(d)
  for f in cflags: h = h !& hash(f)
  toHex(cast[uint32](!$h))

proc cacheDir(): string =
  ## Where the C library is written and compiled once (per version of it).
  result = getEnv("RETROWEB_CACHE")
  if result.len == 0:
    result = (when defined(windows): getEnv("LOCALAPPDATA", getHomeDir())
              else: getEnv("XDG_CACHE_HOME", getHomeDir() / ".cache")) / "retroui" / "web-" & kitHash()

proc say(s: string) = stderr.writeLine "retroweb: ", s

proc clang(): string =
  # (0.99.16: its link as found -- ccache's "clang" in the PATH is ccache itself once followed,
  # and ccache called by its own name takes clang's options for its own)
  for name in ["clang", "clang-19", "clang-18", "clang-17", "clang-16"]:
    let p = findExe(name, followSymlinks = false)
    if p.len > 0: return p
  ""

proc run(exe: string; args: openArray[string]; quiet = false): (string, int) =
  try:
    let p = startProcess(exe, args = args, options = {poStdErrToStdOut, poUsePath})
    let outp = p.outputStream.readAll()
    let code = p.waitForExit()
    p.close()
    (outp, code)
  except OSError as e:
    (e.msg, -1)

proc cflagsFor(threads: bool; flavor = ""): seq[string] =
  ## (with threads: WebAssembly's atomics, a memory shared by the workers; for the Retro Player
  ## and the runtimes outside the browser -- "player", "wasi" -- no SIMD: WAMR's interpreter
  ## and wasm3 have none; WASI's C library over WASI's calls, not the page's)
  for f in cflags:
    if f == "-msimd128" and flavor.len > 0: continue
    result.add(if threads and f == "-mno-atomics": "-matomics" else: f)
  if flavor == "wasi": result.add "-DRL_WASI"
  if flavor.len > 0: result.add "-DRL_CMATH"

proc libcObject(threads: bool; flavor: string): string =
  if flavor.len > 0: "retrolibc-" & flavor & ".o"
  elif threads: "retrolibc-threads.o"
  else: "retrolibc.o"

proc prepare(cc: string; threads = false; flavor = ""): string =
  ## The C library, its headers and the empty libraries Nim asks for, in the
  ## cache; the library compiled (once with threads, once without, once for each other
  ## flavor). The cache folder.
  let dir = cacheDir()
  let obj = dir / libcObject(threads, flavor)
  if fileExists(obj): return dir
  createDir(dir)
  for (n, d) in files:
    createDir((dir / n).parentDir)
    writeFile(dir / n, d)
  createDir(dir / "lib")
  for l in ["m", "dl", "pthread", "rt"]: writeFile(dir / "lib" / "lib" & l & ".a", "!<arch>\n")
  let (res, _) = run(cc, ["-print-resource-dir"])
  let args = cflagsFor(threads, flavor) & @["-O2", "-fno-builtin", "-nostdinc", "-isystem", dir / "libc" / "include",
             "-isystem", res.strip / "include", "-c", dir / "libc" / "retrolibc.c", "-o", obj]
  let (o, code) = run(cc, args)
  if code != 0:
    removeFile(obj)
    say "the C library did not compile:\n" & o
    if "wasm32" in o or "target" in o:
      say "this clang has no WebAssembly target (install clang from LLVM)"
    quit 1
  dir

proc pngIcon(size: int; png: string): string =
  ## A PNG of `size` x `size`: a window of Windows 3.1 (navy title, gray
  ## frame, white inside) -- or the app's own icon.
  if png.len > 0: return png
  proc crc32(s: string): uint32 =
    var c = 0xFFFFFFFF'u32
    for ch in s:
      c = c xor uint32(ord(ch))
      for _ in 0 ..< 8: c = if (c and 1) != 0: (c shr 1) xor 0xEDB88320'u32 else: c shr 1
    not c
  proc be32(v: uint32): string =
    result = newString(4)
    for i in 0 .. 3: result[i] = char((v shr (24 - 8 * i)) and 255)
  proc chunk(kind, data: string): string = be32(uint32(data.len)) & kind & data & be32(crc32(kind & data))
  let k = size / 32
  var raw = newSeqOfCap[byte](size * (size * 3 + 1))
  for y in 0 ..< size:
    raw.add 0
    let yy = int(y.float / k)
    for x in 0 ..< size:
      let xx = int(x.float / k)
      let edge = xx == 0 or yy == 0 or xx == 31 or yy == 31
      let (r, g, b) =
        if edge: (0, 0, 0)
        elif yy < 8: (0, 0, 128)
        elif xx < 2 or xx > 29 or yy > 29: (192, 192, 192)
        else: (255, 255, 255)
      raw.add byte(r)
      raw.add byte(g)
      raw.add byte(b)
  let z = zlibCompress(raw)
  var zs = newString(z.len)
  for i, c in z: zs[i] = char(c)
  "\x89PNG\r\n\x1a\n" & chunk("IHDR", be32(uint32(size)) & be32(uint32(size)) & "\x08\x02\x00\x00\x00") &
    chunk("IDAT", zs) & chunk("IEND", "")

proc gzipOf(data: string): string =
  ## `data` as a gzip file (RFC 1952): what a server hands a browser that
  ## takes gzip (Content-Encoding), a third of the size of WebAssembly.
  let z = deflateLevel(data.toOpenArrayByte(0, data.high), 9)
  result = "\x1f\x8b\x08\x00\x00\x00\x00\x00\x02\xff"
  for b in z: result.add char(b)
  let c = crc32(data.toOpenArrayByte(0, data.high))
  let n = uint32(data.len and 0xFFFFFFFF)
  for v in [c, n]:
    for i in 0 .. 3: result.add char((v shr (8 * i)) and 255)

proc jsonStr(s: string): string =
  result = "\""
  for c in s:
    case c
    of '"': result.add "\\\""
    of '\\': result.add "\\\\"
    of '\n': result.add "\\n"
    of '\0' .. '\x09', '\x0b' .. '\x1f': result.add "\\u" & toHex(ord(c), 4)
    else: result.add c
  result.add '"'

proc htmlEsc(s: string): string =
  s.multiReplace(("&", "&amp;"), ("<", "&lt;"), (">", "&gt;"), ("\"", "&quot;"))

template mapIt2(s, op: untyped): untyped =
  var r: seq[string]
  for it {.inject.} in s: r.add op(it)
  r

const webThreadsMaxMemory = 1 shl 30
  ## (with threads the memory is made at its largest size up front: 1 GB, unless `--memory`)

type WebOptions* = object
  outDir*, filesDir*, icon*, name*: string
  opens*, shares*: string   ## (0.99.59) the kinds of file it opens, and those other apps share with it
  html*, head*: string      ## files of HTML put in the page: in its body, under the app (what the
                            ## page says before it starts, and to search engines), and in its head
  lazyFiles*: bool          ## the app's files not kept for offline use until they are read
  small*, debug*, dev*, noOpen*, threadsOnly*, gpu*: bool
  noCsp*: bool              ## no Content-Security-Policy in the page (its own scripts inline)
  sizeReport*: bool         ## what takes the room in app.wasm, by module, said after the build
  wasi*: bool               ## a WASI program for runtimes outside the browser (`buildWasi`)
  player*: bool             ## the build the Retro Player runs (`retroui/player`): no SIMD, no threads
  threadsSet*: bool         ## --threads, --threads-only or --no-threads given (else: threads for
                            ## a page built, none for one tried with `run --web`)
  jobs*: int               ## C compilers at once (0: as the memory allows, see buildjobs)
  memoryMb*: int            ## the build with threads: its most memory (0: 1024 MB)
  lto*: string              ## "full", "thin", "none"; "": full, thin where memory is short,
                            ## none for `run --web` (built to try, quickly)
  threads*: int             ## -1: one thread; 0: threads, as many workers as cores; N: N workers
  port*: int                ## (serving it) 0: 8765 or the next free one
  extra*: seq[string]

proc parseWebOptions*(args: openArray[string]; app: var string): WebOptions =
  result.threads = -1
  for a in args:
    let (key, value) =
      if a.startsWith("--") and (':' in a or '=' in a):
        let i = a.find({':', '='})
        (a[2 ..< i], a[i + 1 .. ^1])
      else: (a.strip(leading = true, trailing = false, chars = {'-'}), "")
    case key
    of "out": result.outDir = value
    of "files": result.filesDir = value
    of "html": result.html = value
    of "head": result.head = value
    of "lazy-files": result.lazyFiles = true
    of "icon": result.icon = value
    of "name": result.name = value
    of "opens": result.opens = value
    of "share-target": result.shares = value
    of "small": result.small = true
    of "threads":
      result.threads = (if value.len == 0: 0 else: (try: max(1, parseInt(value)) except ValueError: 0))
      result.threadsSet = true
    of "threads-only":
      result.threadsOnly = true
      result.threadsSet = true
      if result.threads < 0: result.threads = 0
    of "no-threads":
      result.threads = -1
      result.threadsOnly = false
      result.threadsSet = true
    of "debug": result.debug = true
    of "gpu": result.gpu = true
    of "no-csp": result.noCsp = true
    of "size-report": result.sizeReport = true
    of "wasi": result.wasi = true
    of "player": result.player = true
    of "jobs": result.jobs = (try: max(1, parseInt(value)) except ValueError: 0)
    of "memory": result.memoryMb = (try: clamp(parseInt(value), 256, 4096) except ValueError: 0)
    of "lto":
      if value notin ["full", "thin", "none"]: say "--lto: full, thin or none (not " & value & ")"
      else: result.lto = value
    of "port": result.port = (try: parseInt(value) except ValueError: 0)
    of "no-open": result.noOpen = true
    of "web": discard
    else:
      if a.endsWith(".nim") and app.len == 0: app = a
      else: result.extra.add a

proc leb(s: string; i: var int): int =
  ## (an unsigned LEB128 number of a WebAssembly file at `i`, `i` past it)
  var shift = 0
  while i < s.len and shift < 35:
    let b = ord(s[i])
    inc i
    result = result or ((b and 0x7f) shl shift)
    if (b and 0x80) == 0: break
    shift += 7

proc wasmSections(s: string): seq[tuple[id: int; name: string; at, len, start: int]] =
  ## (the sections of a WebAssembly file: their id, a custom one's name, where the body is and
  ## where the section starts)
  var i = 8
  while i < s.len:
    let start = i
    let id = ord(s[i])
    inc i
    let n = leb(s, i)
    var name = ""
    if id == 0:
      var j = i
      let nl = leb(s, j)
      name = s[j ..< min(s.len, j + nl)]
    if i + n > s.len: break
    result.add (id, name, i, n, start)
    i += n

proc moduleOfName(n: string): string =
  ## (the module a function comes from, by its name: Nim's `proc_u12__OOZsrcZretrouiZgfx` is
  ## retroui/gfx; the rest is C -- the kit's libc, clang's own)
  let at = n.rfind("__")
  if at < 0 or at + 2 >= n.len: return "C (the kit's libc, clang's)"
  var m = n[at + 2 .. ^1].replace("OO", "..").replace("Z", "/")
  while m.startsWith("../"): m = m[3 .. ^1]
  if m.startsWith("src/"): m = m[4 .. ^1]
  m

proc sizeReport*(wasm: string): seq[tuple[module: string; bytes: int]] =
  ## The code of a WebAssembly file built with its names, by the module it comes from, the
  ## biggest first (`retrokit web --size-report`).
  var imported = 0
  var bodies: seq[int]
  var names: seq[(int, string)]
  for (id, name, at, len, _) in wasmSections(wasm):
    var i = at
    if id == 2:                              # (imports: the functions numbered first)
      for _ in 0 ..< leb(wasm, i):
        for _ in 0 .. 1: i += leb(wasm, i)  # (module and field names)
        let kind = ord(wasm[i])
        inc i
        case kind
        of 0: (discard leb(wasm, i); inc imported)
        of 1: (i += 1; (let f = ord(wasm[i]); inc i; discard leb(wasm, i); if (f and 1) != 0: discard leb(wasm, i)))
        of 2: (let f = ord(wasm[i]); inc i; discard leb(wasm, i); if (f and 1) != 0: discard leb(wasm, i))
        of 3: i += 2
        else: i += 1
    elif id == 10:                           # (the functions' bodies)
      for _ in 0 ..< leb(wasm, i):
        let n = leb(wasm, i)
        bodies.add n
        i += n
    elif id == 0 and name == "name":
      i += 1 + name.len                      # (its name)
      while i < at + len:
        let sub = ord(wasm[i])
        inc i
        let n = leb(wasm, i)
        if sub == 1:
          var j = i
          for _ in 0 ..< leb(wasm, j):
            let idx = leb(wasm, j)
            let l = leb(wasm, j)
            names.add (idx, wasm[j ..< j + l])
            j += l
        i += n
  var byModule: Table[string, int]
  var named = 0
  for (idx, n) in names:
    let k = idx - imported
    if k in 0 ..< bodies.len:
      byModule.mgetOrPut(moduleOfName(n), 0) += bodies[k]
      named += bodies[k]
  var all = 0
  for b in bodies: all += b
  if all > named: byModule.mgetOrPut("(no name)", 0) += all - named
  for m, b in byModule: result.add (m, b)
  result.sort(proc (a, b: (string, int)): int = cmp(b[1], a[1]))

proc stripNames(wasm: string): string =
  ## (the file without its custom sections of names and tools: what a page needs to run it)
  result = wasm[0 ..< 8]
  for (id, name, at, len, start) in wasmSections(wasm):
    if id == 0 and name in ["name", "producers", "target_features", "external_debug_info"]: continue
    result.add wasm[start ..< at + len]

proc finishWasm(file: string; o: WebOptions; threads: bool) =
  ## (after the link: what takes the room, said; the names left out; binaryen's wasm-opt over
  ## it where it is installed -- 10 to 30 % smaller, optional: clang alone makes the page)
  if not fileExists(file): return
  var wasm = readFile(file)
  if o.sizeReport:
    let r = sizeReport(wasm)
    var all = 0
    for (_, b) in r: all += b
    say file.extractFilename & ": its code " & $(all div 1024) & " KB, by module:"
    for k, (m, b) in r:
      if k >= 25: break
      say "  " & align($(b div 1024), 6) & " KB  " & align(formatFloat(100 * b / max(all, 1), ffDecimal, 1), 5) &
          " %  " & m
    if not o.debug: wasm = stripNames(wasm)
    writeFile(file, wasm)
  let opt = findExe("wasm-opt")
  if opt.len > 0 and not o.debug:
    let flags = @[(if o.small: "-Oz" else: "-O3"), "--enable-bulk-memory", "--enable-sign-ext",
                  "--enable-nontrapping-float-to-int", "--enable-mutable-globals"] &
                (if o.player: @[] else: @["--enable-simd"]) &
                (if threads: @["--enable-threads"] else: @[])
    let (outp, code) = execCmdEx(quoteShell(opt) & " " & flags.join(" ") & " " & quoteShell(file) &
                                 " -o " & quoteShell(file & ".opt"))
    if code == 0 and fileExists(file & ".opt"):
      let before = wasm.len
      moveFile(file & ".opt", file)
      say file.extractFilename & ": wasm-opt " & $(before div 1024) & " -> " &
          $(getFileSize(file) div 1024) & " KB"
    else:
      removeFile(file & ".opt")
      say "wasm-opt failed (the file is as clang made it): " & outp.strip.splitLines()[^1]

proc maxMemory(o: WebOptions): int =
  ## (the build with threads: its most memory, whole 64 KB pages)
  if o.memoryMb > 0: o.memoryMb * (1 shl 20) else: webThreadsMaxMemory

proc buildWeb*(app: string; o: WebOptions): int =
  ## The page of `app` in `o.outDir` (build/web): index.html, retro.js,
  ## app.wasm, the manifest, the icons, the service worker, app/... .
  var o = o
  # (0.99.46: one build, unless asked: without threads, it runs in every browser. `--threads` links
  # the program a second time, with them -- minutes and as many megabytes again, Jamra's)
  if not fileExists(app):
    say "no file " & app
    return 1
  let cc = clang()
  if cc.len == 0:
    say "clang is needed (with wasm-ld: apt install clang lld; brew install llvm lld)"
    return 1
  if findExe("wasm-ld").len == 0 and findExe("wasm-ld-18").len == 0 and
     findExe("wasm-ld-19").len == 0 and findExe("ld.lld").len == 0:
    say "wasm-ld is needed (LLVM's lld: apt install lld; brew install lld)"
    return 1
  let outDir = if o.outDir.len > 0: o.outDir
               else: app.parentDir / "build" / (if o.wasi: "wasi" elif o.player: "player" else: "web")
  createDir(outDir)
  let (res, _) = run(cc, ["-print-resource-dir"])
  # (how hard the build pushes the computer: a phone or a tablet stops a
  # build that starts too many compilers or takes too much memory)
  let jobs = buildJobs(o.jobs)
  let free = memAvailableMB()
  let lto = if o.debug: "none"
            elif o.lto.len > 0: o.lto
            elif o.dev: "none"                              # (to try: linked in seconds)
            elif inTermux() or free in 0 ..< 3000: "thin"   # (a link in pieces: far less memory)
            else: "full"

  # (outside the browser: a WASI program -- its own main, the files through WASI -- or the build
  # the Retro Player runs: the page's, without SIMD and threads)
  let flavor = if o.wasi: "wasi" elif o.player: "player" else: ""
  var caches: seq[string]                     # (the builds' C: the packages' glue marks)

  proc compile(threads: bool; wasmName: string): int =
    let kit = prepare(cc, threads, flavor)
    var passC = cflagsFor(threads, flavor) & @["-nostdinc", "-isystem", kit / "libc" / "include",
                                               "-isystem", res.strip / "include"]
    case lto
    of "full": passC.add "-flto"
    of "thin": passC.add "-flto=thin"
    else: discard
    if o.small: passC.add "-Oz"
    let cache = app.parentDir / "build" / ("web-nimcache-" & app.splitFile.name &
                                           (if threads: "-threads" else: "") &
                                           (if flavor.len > 0: "-" & flavor else: "") &
                                           (if lto == "full": "" else: "-" & lto))
    caches.add cache
    var exports = @["NimMain", "retro_frame", "retro_audio", "retro_rgba", "retro_swap_rb",
                    "retro_glue_post", "retro_page", "retro_page_out", "retro_faces_first",
                    "retro_own_font", "malloc", "free"]
    if o.wasi: exports = @[]                  # (a WASI program: _start, its memory)
    # (16 MB to start, grown as the program asks: a phone's browser keeps less for a page that
    # needs little -- 32 MB before 0.96)
    var passL = @["--target=wasm32", "-nostdlib", "-L" & kit / "lib",
                  "-Wl,--gc-sections", "-Wl,-z,stack-size=2097152", "-Wl,--allow-undefined",
                  "-Wl,--initial-memory=16777216"]
    if not o.wasi: passL.add "-Wl,--no-entry"
    if threads:
      # (one memory for the page and its workers, made by the page; each
      # worker its own stack and thread-local storage)
      passL.add ["-Wl,--shared-memory", "-Wl,--import-memory", "-Wl,--max-memory=" & $o.maxMemory]
      exports.add ["__stack_pointer", "__wasm_init_tls", "__tls_size", "__tls_align",
                   "retro_thread_entry", "retro_thread_reap"]
    for e in exports: passL.add "-Wl,--export-if-defined=" & e
    if not o.debug and not o.sizeReport:
      # (the names section left out: a release needs no function names; --size-report reads
      # them first, then leaves them out)
      passL.add "-Wl,--strip-all"
    case lto
    of "full":
      # (link-time optimization: the program as one, its unused parts gone)
      passL.add ["-flto", (if o.small: "-Wl,--lto-O2" else: "-Wl,--lto-O3")]
    of "thin":
      # (the same in pieces, on threads of one process: a fraction of the memory)
      passL.add ["-flto=thin", (if o.small: "-Wl,--lto-O2" else: "-Wl,--lto-O3"),
                 "-Wl,--thinlto-jobs=" & $jobs]
    else: discard
    passL.add kit / libcObject(threads, flavor)
    var args = @["c", "--cpu:wasm32", "--os:linux", "-d:wasm", "-d:useMalloc",
                 (if threads: "--threads:on" else: "--threads:off"),
                 "--mm:orc", "--cc:clang", "--clang.exe:" & cc, "--clang.linkerexe:" & cc,
                 "--hints:off", "--parallelBuild:" & $jobs,
                 # (one for each app and each build: several built at once in one folder)
                 "--nimcache:" & cache,
                 "--passC:" & passC.mapIt2(quoteShell).join(" "), "--passL:" & passL.mapIt2(quoteShell).join(" "),
                 "-o:" & (outDir / wasmName)]
    if not o.debug: args.add "-d:release"
    if o.small: args.add "--opt:size"
    args.add "--noMain"                       # (WASI's start is the C library's: wasi.c)
    if o.wasi: args.add "-d:retroWasi"
    if o.player: args.add "-d:retroPlayer"
    args.add o.extra
    args.add app
    say "building " & app & (if o.wasi: " for WASI" elif o.player: " for the Retro Player" else: " for the web") &
        (if threads: " (with threads)" else: "") &
        " -- " & $jobs & " compiler" & (if jobs == 1: "" else: "s") & " at once" &
        (case lto
         of "full": ", optimized as one"
         of "thin": ", optimized in pieces (less memory)"
         else: ", not optimized as one (quicker)")
    if lastBuildCut(cache): say cutNote(jobs)
    buildStarted(cache)
    let p = startProcess(findExe("nim"), args = args, options = {poParentStreams})
    result = p.waitForExit()
    p.close()
    buildEnded(cache)
    if result == 0: finishWasm(outDir / wasmName, o, threads)

  if o.wasi or o.player:
    # (one program, no page: app.wasm, for a runtime -- `wasmtime run app.wasm` -- or the Retro
    # Player -- `retrokit play app.wasm`)
    result = compile(false, "app.wasm")
    if result == 0:
      say outDir / "app.wasm" & ": " & $(getFileSize(outDir / "app.wasm") div 1024) & " KB" &
          (if o.wasi: " (run it: wasmtime run --dir=. app.wasm; wasmer, WAMR's iwasm, node)"
           else: " (run it: retrokit play " & outDir / "app.wasm" & ")")
    return

  if o.threadsOnly:
    removeFile(outDir / "app.wasm")
    removeFile(outDir / "app.wasm.gz")
  else:
    result = compile(false, "app.wasm")
    if result != 0: return
  if o.threads >= 0:
    result = compile(true, "app-threads.wasm")
    if result != 0: return
  else:
    removeFile(outDir / "app-threads.wasm")
    removeFile(outDir / "app-threads.wasm.gz")
  # (0.99.48: the kit's fonts the program may read -- `-d:retroFonts=ui`, `none` with a font of the app's
  # own --, whichever way it was told: their names are in it)
  let program = readFile(outDir / (if o.threadsOnly: "app-threads.wasm" else: "app.wasm"))
  proc fontAsked(file: string): bool = "/" & file in program
  var appHasFont = false              # (a font among the app's files: its own, most likely)
  if o.filesDir.len > 0 and dirExists(o.filesDir):
    for f in walkDirRec(o.filesDir):
      if f.splitFile.ext.toLowerAscii in [".ttf", ".otf", ".ttc"]: appHasFont = true
  removeDir(outDir / "kit")
  # the page
  let name = if o.name.len > 0: o.name else: app.splitFile.name
  let iconPng = if o.icon.len > 0 and fileExists(o.icon): readFile(o.icon) else: ""
  writeFile(outDir / "icon-192.png", pngIcon(192, iconPng))
  writeFile(outDir / "icon-512.png", pngIcon(512, iconPng))
  var kitList = ""
  var kitFiles: seq[string]
  var firstFont = ""
  for (n, d) in files:
    if n == "retro.js": writeFile(outDir / "retro.js", d)
    elif n.startsWith("kit/"):
      if not (if n.endsWith(".txt"): "/kit/fonts/Free" in program else: fontAsked(n)): continue
      createDir((outDir / n).parentDir)
      writeFile(outDir / n, d)
      # (", 1": the page asks for it as it starts, beside the program: the font of an app without its own)
      if n.endsWith("/FreeSans.ttf.z") and "retro_own_font" notin program and not appHasFont: firstFont = n
      kitList.add (if kitList.len > 0: ", " else: "") & "[" & jsonStr(n) & ", " & $d.len &
                  (if n == firstFont: ", 1]" else: "]")
      kitFiles.add n
  # (the packages the app imports: their scripts, before the app starts -- `retroGlue(web = ..)`)
  var glueFiles: seq[string]
  removeDir(outDir / "glue")
  for i, d in glueDirs(caches, "web"):
    for f in walkFiles(d / "*.js"):
      let rel = "glue/" & $i & "-" & d.parentDir.lastPathPart & "/" & f.extractFilename
      createDir((outDir / rel).parentDir)
      copyFile(f, outDir / rel)
      glueFiles.add rel
      say "  a package's script: " & f
  var appFiles: seq[string]
  var fileList = ""
  if o.filesDir.len > 0 and dirExists(o.filesDir):
    for f in walkDirRec(o.filesDir, relative = true):
      let rel = f.replace('\\', '/')
      createDir((outDir / "app" / rel).parentDir)
      copyFile(o.filesDir / f, outDir / "app" / rel)
      appFiles.add "app/" & rel
      fileList.add (if fileList.len > 0: ", " else: "") & "[" & jsonStr("app/" & rel) & ", " &
                   $getFileSize(o.filesDir / f) & "]"
  # (0.99.48: the app's spelling dictionaries, `retrokit spell en ar`: a page has no checker of its own)
  let dicts = app.parentDir / "dict"
  if dirExists(dicts) and not dirExists(o.filesDir / "dict"):
    for f in walkFiles(dicts / "*"):
      if f.splitFile.ext notin [".aff", ".dic", ".txt"]: continue
      let rel = "dict/" & f.extractFilename
      createDir(outDir / "app" / "dict")
      copyFile(f, outDir / "app" / rel)
      appFiles.add "app/" & rel
      fileList.add (if fileList.len > 0: ", " else: "") & "[" & jsonStr("app/" & rel) & ", " & $getFileSize(f) & "]"
  let stamp = $toUnix(getTime())
  let appId = app.splitFile.name
  let given = try: webOpens(openKinds(o.opens, appId), o.shares, appId)
              except ValueError as e:
                say "--opens, --share-target: " & e.msg
                return 1
  writeFile(outDir / "manifest.webmanifest", """{
  "name": $1,
  "short_name": $1,
  "start_url": ".",
  "display": "standalone",
  "background_color": "#c0c0c0",
  "theme_color": "#000080",
  "icons": [
    { "src": "icon-192.png", "sizes": "192x192", "type": "image/png" },
    { "src": "icon-512.png", "sizes": "512x512", "type": "image/png", "purpose": "any maskable" }
  ]$2
}
""" % [jsonStr(name), given])
  var cached = @["./", "index.html", "retro.js", "boot.js", "manifest.webmanifest", "icon-192.png",
                 "icon-512.png"]
  # (0.99.49: the programs as the page asks for them, packed where the browser unpacks them: `PROGRAMS`)
  var programs = ""
  if not o.threadsOnly: programs.add jsonStr("app.wasm")
  if o.threads >= 0: programs.add (if programs.len > 0: ", " else: "") & jsonStr("app-threads.wasm")
  # (0.99.49: of the kit's fonts the one the start asks for; the others kept once a letter wanted them --
  # those read before the service worker was there told by the page, `retroKeep`. All twelve were: 1.2 MB)
  for f in kitFiles:
    if f == firstFont: cached.add f
  for f in glueFiles: cached.add f
  if not o.lazyFiles:
    for f in appFiles:
      if getFileSize(outDir / f) <= 1 shl 20: cached.add f
  var cacheList = ""
  for f in cached: cacheList.add (if cacheList.len > 0: ", " else: "") & jsonStr(f)
  writeFile(outDir / "sw.js", """// (written by retroweb) the page kept for working offline: what it is made
// of is taken from the cache, a newer build replaces it; the app's bigger
// files are kept once they were used
const CACHE = "retro-$1-$2";
// (the program packed, as the page asks for it, where this browser unpacks it: not the plain one too)
const PACKED = typeof DecompressionStream === "function" && self.crypto && crypto.subtle ? ".gz" : "";
const FILES = [$3].concat([$5].map((f) => f + PACKED));
self.addEventListener("install", (e) => {
  e.waitUntil(caches.open(CACHE).then((c) => c.addAll(FILES)));
  self.skipWaiting();
});
// (the kit's fonts the page read before this was there)
self.addEventListener("message", (e) => {
  const l = e.data && e.data.retroKeep;
  if (Array.isArray(l)) e.waitUntil(caches.open(CACHE).then((c) => Promise.all(l.map((f) =>
    c.match(f).then((r) => r || c.add(f).catch(() => {}))))));
});
// (0.99.59: a notification's buttons, `notify(actions = ...)`: what was pressed told to the page; with the page
// closed it is opened, and what was pressed kept until it asks)
let pressed = [];
self.addEventListener("message", (e) => {
  if (!e.data || !e.data.retroNotes || !e.source) return;
  for (const n of pressed.splice(0)) e.source.postMessage({ retroNote: n });
});
self.addEventListener("notificationclick", (e) => {
  const d = e.notification.data;
  if (!d || !d.retro) return;
  e.notification.close();
  const action = e.action === "" ? "" : d.actions[+e.action] || "";
  e.waitUntil(self.clients.matchAll({ type: "window", includeUncontrolled: true }).then((all) => {
    const page = all.find((w) => w.url.startsWith(self.registration.scope));
    if (!page) {
      if (action) pressed.push({ tag: d.tag, action });
      return self.clients.openWindow("./");
    }
    if (action) page.postMessage({ retroNote: { tag: d.tag, action } });
    return action && d.stay ? null : page.focus();
  }).catch(() => {}));
});
self.addEventListener("activate", (e) => {
  e.waitUntil(caches.keys().then((keys) =>
    Promise.all(keys.filter((k) => k.startsWith("retro-") && k !== CACHE).map((k) => caches.delete(k)))));
  self.clients.claim();
});
const ISOLATE = $4;
// (threads: the page kept apart from other sites -- COOP and COEP, which
// is what lets a browser share memory with workers -- whatever the server)
const isolated = (res) => {
  if (!ISOLATE || res.status === 0 || res.type === "opaque") return res;
  const h = new Headers(res.headers);
  h.set("Cross-Origin-Opener-Policy", "same-origin");
  h.set("Cross-Origin-Embedder-Policy", "require-corp");
  h.set("Cross-Origin-Resource-Policy", "same-origin");
  return new Response(res.body, { status: res.status, statusText: res.statusText, headers: h });
};
const SCOPE = new URL(self.registration.scope).pathname;
// (0.99.59: what another app shared with this one -- the manifest's share_target: a form with words and files --,
// kept until the page it opens asks, `sharedIn`)
const takeShared = async (req) => {
  try {
    const form = await req.formData(), word = (k) => typeof form.get(k) === "string" ? form.get(k).trim() : "";
    let text = word("text");
    if (word("url") && !text.includes(word("url"))) text += (text ? "\n" : "") + word("url");
    const kept = await caches.open("shared-in"), at = Date.now() + "-", files = [];
    for (const f of form.getAll("files")) {
      if (typeof f === "string" || !(f.name || f.size)) continue;
      await kept.put("./shared/" + at + files.length, new Response(f));
      files.push([at + files.length, f.name]);
    }
    await kept.put("./shared/" + at + "list", new Response(JSON.stringify({ text: text || word("title"), files })));
  } catch (e) {}
  return Response.redirect("./?shared", 303);
};
self.addEventListener("fetch", (e) => {
  const req = e.request;
  const url = new URL(req.url);
  if (req.method === "POST" && url.pathname === SCOPE + "shared" && url.origin === location.origin) {
    e.respondWith(takeShared(req));
    return;
  }
  if (req.method !== "GET" || url.origin !== location.origin) return;
  if (req.headers.has("range")) return;
  // (this page's files alone: another app's page in a folder below it -- a site's apps -- is
  // its own service worker's)
  const rel = url.pathname.startsWith(SCOPE) ? url.pathname.slice(SCOPE.length) : "";
  if (rel.includes("/") && !/^(app|kit|glue)\//.test(rel)) return;
  e.respondWith(caches.match(url.search === "?shared" ? "./" : req).then((r) => r || fetch(req).then((res) => {
    if (res.ok && res.status === 200 && /\/(app|kit)\//.test(new URL(req.url).pathname)) {
      const copy = res.clone();
      caches.open(CACHE).then((c) => c.put(req, copy));
    }
    return res;
  })).then(isolated));
});
""" % [name.multiReplace((" ", "-")), stamp, cacheList, (if o.threads >= 0: "true" else: "false"), programs])
  # (where a sign-in comes back to, `retroui/oauth`: it hands the address's
  # answer to the app's page and closes)
  writeFile(outDir / "oauth.html", """<!doctype html>
<html lang="en"><head><meta charset="utf-8"><title>Signing in</title>
<style>body{font:15px system-ui,sans-serif;margin:3em;color:#222}</style></head>
<body><p>Signed in. This window closes by itself.</p>
<script>
(function () {
  var q = location.search || location.hash;
  try { if (window.opener) window.opener.postMessage({ retroSignIn: q }, location.origin); } catch (e) {}
  try { new BroadcastChannel("retro-signin").postMessage(q); } catch (e) {}
  setTimeout(function () { window.close(); }, 400);
})();
</script></body></html>
""")
  let devPoll = if o.dev: """
<script>(function(){let v=null;setInterval(async()=>{try{const r=await fetch("__retro_version");const t=await r.text();if(v!==null&&t!==v)location.reload();v=t;}catch(e){}},700);})();</script>""" else: ""
  # (each file the page runs with its hash: a copy changed on the way -- a server's, a cache's
  # -- is refused, not run)
  proc sri(file: string): string =
    if fileExists(outDir / file): "sha256-" & encode(sha256(readFile(outDir / file))) else: ""
  var integrity, packed = ""
  for w in ["app.wasm", "app-threads.wasm"]:
    if fileExists(outDir / w):
      integrity.add (if integrity.len > 0: ", " else: "") & jsonStr(w) & ": " & jsonStr(sri(w))
      packed.add (if packed.len > 0: ", " else: "") & jsonStr(w) & ": " & jsonStr(w & ".gz")
  # (0.99.49: `packed`: the copies the page asks for and unpacks itself, whatever the server does)
  writeFile(outDir / "boot.js", "Retro.boot({ wasm: \"app.wasm\", name: $1, files: [$2], kit: [$3]$4$5, integrity: { $6 }, packed: { $7 } })" %
    [jsonStr(app.splitFile.name), fileList, kitList,
     (if o.dev: "" else: ", serviceWorker: \"sw.js\"") & (if o.gpu: ", gpu: true" else: ""),
     (if o.threads < 0: "" else: ", threads: { wasm: \"app-threads.wasm\", workers: " & $o.threads &
        ", memory: [" & $(16777216 div 65536) & ", " & $(o.maxMemory div 65536) & "]" &
        (if o.threadsOnly: ", only: true" else: "") & " }"), integrity, packed] &
    ".catch((e) => console.error(e));\n")
  # (what the page may run and reach: its own scripts alone, WebAssembly compiled, no inline
  # script, no plugin; pictures, sounds, videos, pages in frames and fetches from anywhere --
  # an app's -- `--no-csp` for a page with scripts of its own in its HTML)
  var glueTags = ""
  for f in glueFiles: glueTags.add "\n<script src=\"" & f & "\" integrity=\"" & sri(f) & "\"></script>"
  let csp = if o.dev or o.noCsp: "" else:
    "\n<meta http-equiv=\"Content-Security-Policy\" content=\"default-src 'self'; " &
    "script-src 'self' 'wasm-unsafe-eval'; worker-src 'self' blob:; style-src 'self' 'unsafe-inline'; " &
    "img-src * data: blob:; media-src * data: blob:; font-src 'self' data:; connect-src * data: blob:; " &
    "frame-src *; object-src 'none'; base-uri 'self'; form-action 'self'\">"
  writeFile(outDir / "index.html", """<!doctype html>
<html lang="en"><head>
<meta charset="utf-8">$7
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="theme-color" content="#000080">
<title>$1</title>
<link rel="manifest" href="manifest.webmanifest">
<link rel="icon" href="icon-192.png">
<link rel="apple-touch-icon" href="icon-192.png">
<style>html,body{margin:0;height:100%;overflow:hidden;background:#c0c0c0}#retro{position:fixed;inset:0}#retro:empty{pointer-events:none}#retro-text{position:fixed;inset:0;overflow:auto}$9</style>$3
</head><body>$4
<div id="retro"></div>
<noscript>This app needs JavaScript and WebAssembly.</noscript>
<script src="retro.js" integrity="$5"></script>$8
<script src="boot.js" integrity="$6"></script>$2
</body></html>
""" % [htmlEsc(name), devPoll,
       # (the page's own HTML: in its head; in its body under the app, seen until it starts --
       # and by search engines, and without JavaScript)
       (if o.head.len > 0 and fileExists(o.head): "\n" & readFile(o.head).strip else: ""),
       (if o.html.len > 0 and fileExists(o.html):
          "\n<div id=\"retro-text\">\n" & readFile(o.html).strip & "\n</div>" else: ""),
       sri("retro.js"), sri("boot.js"), csp, glueTags,
       # (0.99.49: the page's own HTML seen until the app's first frame that stands, then the app in its
       # place -- a headline drawn at the same place does not move --: `data-retro`, retro.js's `settled`)
       (if o.html.len > 0 and fileExists(o.html):
          "html:not([data-retro]) #retro{opacity:0}html[data-retro=ready] #retro-text{visibility:hidden}"
        else: "")])
  # (beside it, gzipped: the page asks for it (0.99.49) and unpacks it itself; a browser that cannot
  # gets the plain one, compressed where the server does)
  for w in ["app.wasm", "app-threads.wasm"]:
    if not fileExists(outDir / w): continue
    let wasm = readFile(outDir / w)
    let gz = gzipOf(wasm)
    writeFile(outDir / w & ".gz", gz)
    say outDir & ": " & w & " " & $(wasm.len div 1024) & " KB (" & $(gz.len div 1024) & " KB gzipped)"
  result = 0

# ---- serving it: retrokit run --web ----------------------------------------------------------

proc mimeOf(path: string): string =
  case path.splitFile.ext.toLowerAscii
  of ".html": "text/html; charset=utf-8"
  of ".js": "text/javascript"
  of ".wasm": "application/wasm"
  of ".webmanifest": "application/manifest+json"
  of ".json": "application/json"
  of ".png": "image/png"
  of ".jpg", ".jpeg": "image/jpeg"
  of ".svg": "image/svg+xml"
  of ".css": "text/css"
  of ".txt", ".md": "text/plain; charset=utf-8"
  of ".mp4": "video/mp4"
  of ".webm": "video/webm"
  of ".mp3": "audio/mpeg"
  of ".wav": "audio/wav"
  else: "application/octet-stream"

var serveVersion = "0"

proc serve*(dir: string; port: int) {.async.} =
  ## The page's folder over HTTP on `port` (localhost only).
  var server = newAsyncHttpServer()
  proc handle(req: Request) {.async, gcsafe.} =
    var path = decodeUrl(req.url.path)
    if path == "/__retro_version":
      {.cast(gcsafe).}:
        await req.respond(Http200, serveVersion, newHttpHeaders({"Cache-Control": "no-store"}))
      return
    if path.endsWith("/"): path.add "index.html"
    if ".." in path:
      await req.respond(Http403, "no")
      return
    let file = dir / path
    if fileExists(file):
      let gzipped = "gzip" in req.headers.getOrDefault("accept-encoding") and
                    fileExists(file & ".gz") and not req.headers.hasKey("range")
      let data = readFile(if gzipped: file & ".gz" else: file)
      let headers = newHttpHeaders({"Content-Type": mimeOf(file), "Cache-Control": "no-store",
                                    "Accept-Ranges": "bytes"})
      if fileExists(dir / "app-threads.wasm"):
        # (a page with threads: kept apart from other sites, so it may share
        # its memory with its workers)
        headers["Cross-Origin-Opener-Policy"] = "same-origin"
        headers["Cross-Origin-Embedder-Policy"] = "require-corp"
      if gzipped: headers["Content-Encoding"] = "gzip"
      let range = req.headers.getOrDefault("range")
      if range.startsWith("bytes=") and data.len > 0:
        # (a part: a video seeking)
        let spec = range[6 .. ^1].split(',')[0].strip
        let dash = spec.find('-')
        var a, b = -1
        try:
          if dash > 0: a = parseInt(spec[0 ..< dash])
          if dash >= 0 and dash < spec.high: b = parseInt(spec[dash + 1 .. ^1])
        except ValueError: discard
        if a < 0 and b >= 0: (a = max(0, data.len - b); b = data.high)
        if b < 0 or b > data.high: b = data.high
        if a < 0 or a > b:
          headers["Content-Range"] = "bytes */" & $data.len
          await req.respond(Http416, "", headers)
        else:
          headers["Content-Range"] = "bytes " & $a & "-" & $b & "/" & $data.len
          await req.respond(Http206, data[a .. b], headers)
      else:
        await req.respond(Http200, data, headers)
    else:
      await req.respond(Http404, "not found")
  server.listen(Port(port), "127.0.0.1")
  while true:
    if server.shouldAcceptRequest(): await server.acceptRequest(handle)
    else: await sleepAsync(10)

proc openBrowser(url: string) =
  let opener = when defined(windows): "cmd" elif defined(macosx): "open" else: "xdg-open"
  let args = when defined(windows): @["/c", "start", "", url] else: @[url]
  if findExe(opener).len > 0:
    try: discard startProcess(opener, args = args, options = {poUsePath, poDaemon})
    except OSError: discard

proc sourcesStamp(dir: string): Hash =
  for f in walkDirRec(dir, relative = true):
    if f.endsWith(".nim") and not f.startsWith("build"):
      result = result !& hash(f) !& hash(getLastModificationTime(dir / f).toUnix)
  result = !$result

proc runWeb*(app: string; o: WebOptions; watch: bool): int =
  ## Built, served on http://localhost:8765 (the next free port), opened;
  ## with `watch` built again on every save, the page reloading itself.
  var o = o
  o.dev = true
  if o.outDir.len == 0: o.outDir = app.parentDir / "build" / "web-dev"
  # (served here with the headers threads need: the build with them is
  # enough -- one build, not two)
  if o.threads >= 0: o.threadsOnly = true
  result = buildWeb(app, o)
  if result != 0 and not watch: return
  var port = if o.port > 0: o.port else: 8765
  while o.port == 0 and port < 8800:
    try:
      let s = newAsyncHttpServer()
      s.listen(Port(port), "127.0.0.1")
      s.close()
      break
    except OSError: inc port
  let url = "http://localhost:" & $port & "/"
  say "serving " & o.outDir & " at " & url & " (Ctrl+C ends it)"
  asyncCheck serve(o.outDir, port)
  if not o.noOpen: openBrowser(url)
  var stamp = sourcesStamp(app.parentDir)
  while true:
    poll(500)
    if watch:
      let now = sourcesStamp(app.parentDir)
      if now != stamp:
        stamp = now
        if buildWeb(app, o) == 0: serveVersion = $toUnix(getTime())

when isMainModule:
  var app = ""
  let args = commandLineParams()
  if args.len == 0 or args[0] in ["-h", "--help"]:
    echo "retroweb APP.nim [--out:DIR] [--files:DIR] [--lazy-files] [--html:FILE] [--head:FILE] [--icon:FILE.png] [--name:TEXT] [--small] [--threads[:N]] [--debug]"
    echo "         [--memory:MB] [--jobs:N] [--lto:full|thin|none] [--no-csp] [--size-report]"
    echo "         [--wasi | --player]   (outside the browser: a WASI program, an app for the Retro Player)"
    echo "         [--serve] [--watch] [--port:N] [--no-open]   (built, served, opened in a browser)"
    quit 0
  var serveIt, watchIt = false
  var rest: seq[string]
  for a in args:
    if a == "--serve": serveIt = true
    elif a == "--watch": (serveIt = true; watchIt = true)
    else: rest.add a
  let o = parseWebOptions(rest, app)
  if app.len == 0: quit "retroweb: which app? (an APP.nim)"
  quit(if serveIt: runWeb(app, o, watchIt) else: buildWeb(app, o))
