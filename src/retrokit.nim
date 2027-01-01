## retrokit -- start, check and build Retro Nim UI apps.
##
##   retrokit new myapp [--kind:hello|form|business|files|charts]
##   retrokit doctor                  what this machine has, what is missing
##   retrokit spell en ar             spelling dictionaries in the app's folder dict
##   retrokit run app.nim [options]   build (release) and run it
##       --window      on a screen with no window manager (Termux:X11): the
##                     app as a window of its own size, in its 3.1 frame, in
##                     the middle of a desktop, scaled to the screen
##       --scale:N     everything N percent of its normal size (and the window)
##       --size:WxH    the window this many design pixels (to try layouts)
##       --theme:NAME  a built-in theme ("Dark", "OLED Black"...)
##       --touch       as on a touch screen: finger-sized controls, no hover
##       --controls:K  control sizes: touch, desktop or auto
##       --watch       built again and started again on every save, in the
##                     same place (with --window), where it was -- the kit's
##                     scrolls, fields and focus, what `keep` names
##                     (retroui/keep) --, and started again when a file it
##                     reads changes (a picture, a list); --live is both
##       --hot         as --watch, the window kept: the app's own code loaded
##                     again into it between two frames (Linux, the BSDs)
##       --android     as an APK on the phone adb sees: installed, started,
##                     its log followed (with --watch: again on every save)
##       other options go to the Nim compiler
##       --web         as a web page: built (`retrokit web`), served on
##                     localhost and opened in the browser (with --watch,
##                     built again on every save and the page reloaded)
##   retrokit small app.nim           the smallest build (optimized for size, stripped)
##   retrokit small app.nim --why     ... and what each module adds to it
##   retrokit web app.nim [options]   a web page: WebAssembly made by clang
##                                    alone (no Emscripten), installable
##                                    and working offline (see retroweb)
##   retrokit apk app.nim [options]   an Android APK (the retroapk tool)
##   retrokit aab app.nim [options]   an Android App Bundle for Google Play
##   retrokit sign PROGRAM.exe        Windows' Authenticode signature, made here
##   retrokit msix PROGRAM.exe        an MSIX for the Microsoft Store, signed
##   retrokit mac PROGRAM             a macOS .app: signed ad hoc here, or with
##                                    your Developer ID, notarized and stapled
##                                    on a Mac; zipped
##   retrokit update-key              a key for updates inside apps
##   retrokit update-sign update.json the update file signed (retroui/update)
##   retrokit linux PROGRAM           Linux packages: .deb, .rpm, a .tar.gz with
##                                    install.sh (no administrator), a PKGBUILD,
##                                    --appimage; APP.nim: built for older systems
##   retrokit ipa APP.app             an iOS .ipa for TestFlight and the App Store
##   retrokit model FILE              a 3D model (.blend, .gltf, .obj, .stl) as .glb
##   retrokit designer [app.nim]      Retro Designer: the app's windows, designed
##                                    (built once for this machine, then run)
##   retrokit play [app.wasm]         the Retro Player: an app built for it
##                                    (`retrokit web --player`), sandboxed
##   retrokit symbolize REPORT [SYMBOLS]  a crash report's frames named
##   retrokit drive PORT COMMAND...   an app started with RETRO_DRIVE=PORT,
##                                    driven: click, type, key, wait, tree
##   retrokit mcp PORT                that app as an MCP server, for AI agents
##
## No dependencies but Nim and a C compiler.

import std/[os, osproc, strutils, sequtils, strtabs, times, hashes, sets, tables, algorithm]
when not defined(windows):
  import std/dynlib
import retroweb, retrostore, retrospell
import retroui/[buildjobs, symbolize, driveclient, uistrings, mcpserver, tinybuild, appcheck, pgolearn]
export tinybuild
when defined(linux) or defined(bsd): import retroui/hotbuild   # (--hot: 0.99.8)
import std/[json, base64]

const usage = """
retrokit -- start, check and build Retro Nim UI apps

  retrokit new NAME [--kind:hello|form|business|files|charts]
      a folder NAME with NAME.nim, NAME.nimble (nimble run, fast, small,
      tiny, apk, web) and an icon
  retrokit strings APP.nim [--lang:LL] [--out:FILE]
      the app's texts -- its labels, buttons, menus, titles, tr and trn --
      into APP-LL.txt for a translator ("English = translation" a line;
      what is translated there is kept); setUiLanguage("LL",
      loadUiStrings("APP-LL.txt")) shows the app in that language
  retrokit spell [LANG...] [--out:DIR]
      spelling dictionaries in the folder dict beside the app, for a web
      page and systems without a checker (retroui/spell); without a
      language: those there are
  retrokit check APP.nim [--fix] [--source] [options]
      the app looked over (0.99.48): its own files read for widths scaled
      twice or not at all, names the kit has no more, buttons that are a
      picture alone, what it asks the user's leave for; then built and
      started with no window as a desktop's, in the dark, and a phone's, for
      controls no screen reader can name, words that do not read on their
      ground or are cut, controls too small for a finger. Ends with 1 when
      it found something
        --fix         what has one plain answer put right in the files
        --source      the files read only, nothing built or started
      anything else goes to the Nim compiler
  retrokit doctor
      checks Nim, the C compiler, the screen libraries and the Android tools
      (clang + lld or zig: APKs without the NDK)
  retrokit run APP.nim [options]
      build it (release) and run it; options:
        --window      on a screen with no window manager (Termux:X11): the
                      app as a window of its own size, in its 3.1 frame, in
                      the middle of a desktop, scaled to the screen
        --scale:N     everything N percent of its normal size (the window too)
        --size:WxH    the window W x H design pixels, to try layouts
        --theme:NAME  a built-in theme ("Dark", "OLED Black"...)
        --touch       as on a touch screen: finger-sized controls, no hover
        --controls:K  control sizes only: touch, desktop or auto
        --watch       on every save of a .nim file in the app's folder, built
                      again and started again where the window was, where
                      it was -- every scroll, what was typed, the focus,
                      what `keep` names (retroui/keep) --; a file it reads
                      (a picture, a list, a page) changed: started again;
                      the old one runs on while the code does not build.
                      Built with
                      Nim's incremental compiler (a change in seconds;
                      RETRO_IC=0: as before)
        --live        --window and --watch together
        --hot         as --watch, but the window stays: the app's own code
                      built into a library on every save and loaded between
                      two frames -- the window where and as it is, all the
                      kit holds kept; started again when the kit's code
                      changed or the library does not load (Linux, the
                      BSDs; elsewhere as --watch)
        --web         as a web page, served on localhost and opened in the
                      browser (with --watch: built again on every save, the
                      page reloading itself)
        --android     as an APK on the phone adb sees: built, installed,
                      started, its log shown here (with --watch: again on
                      every save); retroapk's options (--id:...) go with it
      anything else goes to the Nim compiler (-d:..., --opt:...)
  retrokit small APP.nim       the smallest build: optimized for size, stripped
                               (--lean: no Vulkan, no fonts carried, X11 alone on Linux,
                               no inspector or script driver)
        --why          what takes the room in it: each of the kit's modules, the
                       app's, Nim's, C's, in KB, what brought each in and how to
                       leave it out (0.99.46; Linux, Termux, Windows with MinGW)
  retrokit tiny APP.nim [--looks:classic,harmony] [--gpu]
      the least the kit can be, under a megabyte: what small --lean leaves out, and
      drawn by the processor alone, the icon font only where the app names an icon,
      only the looks asked for (--why too)
        --gpu         by the graphics card too, 0.4 MB more (Vulkan; Direct3D 12 and
                      11; Metal), the processor where there is none; --gpu:all
                      OpenGL as well
  retrokit fast APP.nim [--pgo] [--seconds:N] [--native] [options]
      the build to hand out, the fastest (0.97): optimized for speed as one
      program (LTO; thin in Termux): a quarter faster than run's, a little
      smaller, longer to build; --pgo: built once to learn, run N seconds (12) as people
      use it -- its window shown, left alone, clicked and typed at
      (RETRO_SMOKE) --, then built again from what it learned (the
      compiler's profile-guided optimization: GCC or Clang); --native: for
      this machine's processor alone (-march=native: not for others)
  retrokit web APP.nim [options]
      the app as a web page in build/web (index.html, app.wasm, retro.js,
      the manifest, icons and a service worker: installable, offline):
      WebAssembly from clang and wasm-ld alone, no Emscripten. Options:
        --out:DIR  --files:DIR (the app's files, in /app)  --icon:FILE.png
        --name:TEXT  --small  --debug
        --lazy-files   the app's files kept offline once read (a site's pages)
        --opens:TYPES  the kinds of file the installed app opens (0.99.59:
                       application/pdf,image/*,.rnote);  --share-target:TYPES
                       what other apps share with it: both come as sharedIn()
        --html:FILE    HTML under the app: shown until it starts, read by
                       search engines;  --head:FILE  HTML in the page's head
        --gpu          frames drawn with the GPU where the browser has a real
                       one (WebGL 2); ?gpu=1 in the address tries it anyway
        --threads[:N]  a second build with threads, taken where the browser
                       allows them (Web Workers on one memory); without it one
                       build, which runs in every browser (0.99.46)
        --threads-only with threads alone (an app that needs them)
        --jobs:N       N C compilers at once (else as the memory allows; at
                       most 4 in Termux, where Android stops builds with
                       too many: "signal 9")
        --lto:K        full, thin (much less memory: Termux's default) or none
        --no-csp       no Content Security Policy (a page with scripts in its HTML)
        --size-report  what takes the room in app.wasm, by module
        --wasi         a WASI program (build/wasi): Wasmtime, Wasmer, WAMR, Node
        --player       an app for the Retro Player (build/player): retrokit play
  retrokit apk APP.nim [...]   an Android APK (same options as retroapk)
  retrokit aab APP.nim [...]   an Android App Bundle (.aab) for Google Play,
      signed with your upload key (--key, --cert)
  retrokit sign PROGRAM.exe [--key:K.pem --cert:C.pem] [--name:TEXT]
      Windows' Authenticode signature (SHA-256), made here on any system
  retrokit msix PROGRAM.exe [--name:Company.App --version:1.0.0.0 --icon:F.png]
      an MSIX for the Microsoft Store and Windows' installer, signed
  retrokit mac PROGRAM [--name --id --version --icon] [--sign:ID --notarize:P]
      a macOS .app, zipped: signed ad hoc here (any system), or on a Mac with
      your Developer ID, notarized and stapled
  retrokit linux PROGRAM|APP.nim [--appimage] [--name --id --version --icon ...]
      Linux packages, made here: .deb, .rpm, a .tar.gz with install.sh (for
      the user alone, no administrator), Arch's PKGBUILD and an AppImage;
      APP.nim is built for older systems first (zig's clang, glibc 2.31)
  retrokit ipa APP.app         an iOS app (built by retroios) as an .ipa
  retrokit model FILE          a 3D model (.blend through Blender, .gltf, .obj, .stl)
      as the .glb an app carries; says its parts and clips by name
  retrokit update-key          a key for updates inside apps (retroui/update):
      update-key.secret (yours alone), the public key printed for the app
  retrokit update-sign update.json [--key:update-key.secret]
      the update file's sizes and SHA-256s filled in, signed (update.json.sig)
  (each with --help for all its options)
  retrokit play [APP.wasm] [--rebuild]
      the Retro Player: an app built for it (retrokit web --player APP.nim makes
      build/player/app.wasm) run sandboxed -- its folder, a home of its own.
      Built once for this machine
  retrokit designer [APP.nim] [--package:DIR]... [--rebuild]
      Retro Designer: the file's windows drawn with the real controls, to
      design by dragging and setting properties; every change written into
      the same file. Built once for this machine (it needs Nim's compiler
      sources: a normal Nim has them; else `nimble install compiler`); with
      the controls of the Retro packages the file imports (and --package's)
  retrokit package new NAME [--dir:DIR]
      a Retro package to start from: its module, its Java and its page's
      script, a test, a README (docs/packages.md)
  retrokit symbolize REPORT.txt [SYMBOLS]
      an app's crash report (the "stopped" screen's Copy, or Android's
      logcat) with each frame in its library named: SYMBOLS is the folder
      retroapk kept beside the APK (APP-symbols), or a libmain.so with its
      names; without it, the APP-symbols folders here and in build/
  retrokit drive PORT COMMAND [ARGS] [--role R] [--nth N] [--json]
      an app started with RETRO_DRIVE=PORT, driven as a person would, by its
      controls' names (as the inspector, F12, shows them):
        tree | info | find NAME | focused NAME (it has the focus)
        click NAME (or X,Y; --right, --double, --finger, --hold MS)
        press NAME | focus NAME | set NAME VALUE | move NAME
        scroll NAME LINES | key ctrl+s | type TEXT | quit
        drag NAME (or X,Y) X2,Y2 [--steps N] (pressed, moved, let go)
        wait MS | wait --frames N | wait NAME [--gone] [--timeout MS]
        shot FILE [--max N] (the window's picture)
        frames N | report [FILE] | memory [FILE] (what N frames took, the reports)
        lowmemory [low|critical] | gpulost | background [SECONDS] | size WxH
        (what Android does to an app)
      each answered once the app has done it; exit 1 when it could not.
      `retrokit drive PORT -` takes one command a line from stdin (words or
      JSON), stopping at the first that fails
  retrokit mcp PORT
      the app started with RETRO_DRIVE=PORT as an MCP server on stdin and
      stdout, for an AI agent (Claude's desktop app, an editor's): its window's
      controls listed, clicked, typed into, pictured, and the app's own tools
"""

const templates = [
  ("hello", """import retroui

var name = "World"
var greeted = ""

app "$1", 360, 160:
  row([50, -1]):
    label "&Name:"
    edit name
  row:
    if button("&Greet", isDefault = true):
      greeted = "Hello, " & name & "!"
    if button("E&xit"): quitApp()
  label greeted
"""),
  ("form", """import retroui

var name, email, phone = ""
var birthday = today()
var plan = 0
var news = true
var saved = ""

app "$1", 520, 360:
  form 0:
    field "&Name:": edit name
    field "&E-mail:": edit email
    field "&Phone:": maskedEdit(phone, "+### #### ####")
    field "&Birthday:": datePicker birthday
    field "Pl&an:": combo(["Free", "Pro", "Business"], plan)
    field "": checkbox("Send me &news", news)
  row:
    spring()
    if button("&Save", isDefault = true, enabled = name.len > 0):
      saved = "Saved " & name & "."
    if button("Cancel"): quitApp()
  label saved
"""),
  ("business", """import retroui

type Order = object                    # the table and the form are made from it
  customer {.required.}: string
  amount: float
  due: Date
  paid: bool

var orders = @[
  Order(customer: "Al Noor Trading", amount: 1250.5, due: today().addDays(-6), paid: true),
  Order(customer: "Gulf Print House", amount: 830.0, due: today().addDays(9)),
  Order(customer: "Sohar Steel", amount: 4200.75, due: today().addDays(21))]
var sel = 0                            # the order chosen in the table

proc newOrder() =
  orders.add Order(due: today().addDays(30))
  sel = orders.high

proc total(): float =
  for o in orders: result += o.amount

app "$1", 860, 460:
  menubar:
    menu "&File":
      if menuItem("&New order", "Ctrl+N"): newOrder()
      if menuItem("E&xit"): quitApp()
  row([-1, 280]):
    gridOf(orders, sel, height = -1)
    group "Order":
      if sel in 0 .. orders.high: formOf(orders[sel], labelW = 80)
  case recordNav(sel, orders.len)      # |< < Record 2 of 3 > >|  New  Delete
  of raNew: newOrder()
  of raDelete: orders.delete(sel)
  else: discard
  statusbar($orders.len & " orders, " & formatNumber(total()) & " in all")
"""),
  ("files", """import std/os
import retroui

var folder = newFolderModel(getHomeDir())
var paneW = 280          # the details pane's width (beside) and height (under)
var paneH = 200

app "$1", 900, 600:
  let pb = pathBar(folder.dir)
  if pb.go.len > 0: folder.open(pb.go)
  sidePane(true, paneW, paneH):
    let ev = fileList(folder, fvIcons)
    if ev.activated:
      if ev.item.isDir: folder.open(ev.item.path)
      else: discard openFile(ev.item.path)
  do:
    discard filePreview(folder)
"""),
  ("charts", """import retroui

let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun"]

app "$1", 800, 520:
  chart("Sales and costs (thousands)", chBar, months,
        [series("Sales", [12.0, 15.5, 14.2, 18.9, 21.3, 24.0]),
         series("Costs", [8.0, 9.1, 9.8, 11.0, 12.4, 13.0])],
        height = -1)
"""),
]

proc nimbleFor(name: string): string =
  "# Package\n\nversion       = \"0.1.0\"\nauthor        = \"You\"\n" &
  "description   = \"" & name & ", made with Retro Nim UI\"\nlicense       = \"MIT\"\n" &
  "bin           = @[\"" & name & "\"]\n\n# Dependencies\n\nrequires \"nim >= 2.4.4\"\n" &
  "requires \"retroui\"\n\n# Tasks (nimble run: build and run)\n\n" &
  # (0.99.49: nimble installs a tool on Windows as a .cmd, which only the command shell starts)
  "proc kit(command: string) =\n  exec (if defined(windows): \"cmd /c \" else: \"\") & command\n\n" &
  "task fast, \"The build to hand out: the fastest, a longer build\":\n  kit \"retrokit fast " & name & ".nim\"\n\n" &
  "task small, \"The smallest full build\":\n  kit \"retrokit small " & name & ".nim\"\n\n" &
  "task tiny, \"Under a megabyte: one look, the system's fonts\":\n  kit \"retrokit tiny " & name &
  ".nim --looks:classic\"\n\n" &
  "task apk, \"An Android APK\":\n  kit \"retroapk " & name & ".nim --name:\\\"" & name &
  "\\\" --icon:icon.png\"\n\n" &
  "task web, \"A web page that installs and works offline\":\n  kit \"retrokit web " & name &
  ".nim --icon:icon.png\"\n"

proc tinyIcon(): string =
  ## A 32x32 PNG: a 3.1 window (navy title, gray frame, white inside).
  ## Written without the kit, so the tool stays small.
  proc crc32(s: string): uint32 =
    var c = 0xFFFFFFFF'u32
    for ch in s:
      c = c xor uint32(ord(ch))
      for _ in 0 ..< 8: c = if (c and 1) != 0: (c shr 1) xor 0xEDB88320'u32 else: c shr 1
    not c
  proc be32(v: uint32): string =
    result = newString(4)
    result[0] = char((v shr 24) and 255)
    result[1] = char((v shr 16) and 255)
    result[2] = char((v shr 8) and 255)
    result[3] = char(v and 255)
  proc chunk(kind, data: string): string =
    be32(uint32(data.len)) & kind & data & be32(crc32(kind & data))
  proc adler(s: string): uint32 =
    var a = 1'u32
    var b = 0'u32
    for ch in s:
      a = (a + uint32(ord(ch))) mod 65521
      b = (b + a) mod 65521
    (b shl 16) or a
  var raw = ""
  for y in 0 ..< 32:
    raw.add '\0'
    for x in 0 ..< 32:
      let edge = x == 0 or y == 0 or x == 31 or y == 31
      let (r, g, b) =
        if edge: (0, 0, 0)
        elif y < 8: (0, 0, 128)
        elif x < 2 or x > 29 or y > 29: (192, 192, 192)
        else: (255, 255, 255)
      raw.add char(r)
      raw.add char(g)
      raw.add char(b)
  # stored (uncompressed) deflate blocks
  var z = "\x78\x01"
  var i = 0
  while i < raw.len:
    let n = min(65535, raw.len - i)
    z.add(if i + n >= raw.len: '\1' else: '\0')
    z.add char(n and 255)
    z.add char(n shr 8)
    z.add char((not n) and 255)
    z.add char(((not n) shr 8) and 255)
    z.add raw[i ..< i + n]
    i += n
  z.add be32(adler(raw))
  "\x89PNG\r\n\x1a\n" & chunk("IHDR", be32(32) & be32(32) & "\x08\x02\x00\x00\x00") &
    chunk("IDAT", z) & chunk("IEND", "")

proc newApp(name, kind: string) =
  if name.len == 0 or not name.validIdentifier:
    quit "retrokit: the name must be a Nim identifier (letters, digits, _): " & name
  if dirExists(name): quit "retrokit: " & name & " already exists"
  var body = ""
  for (k, t) in templates:
    if k == kind: body = t.replace("$1", name)
  if body.len == 0:
    quit "retrokit: no kind " & kind & " (hello, form, business, files, charts)"
  createDir(name)
  writeFile(name / name & ".nim", body)
  writeFile(name / name & ".nimble", nimbleFor(name))
  writeFile(name / "icon.png", tinyIcon())
  writeFile(name / "config.nims",
    "# where the retroui package is when it is not installed with nimble:\n" &
    "# switch(\"path\", \"/path/to/retroui/src\")\n" &
    "# (the system's malloc: memory let go of goes back to the system)\n" &
    "switch(\"define\", \"useMalloc\")\n" &
    "when defined(windows): switch(\"app\", \"gui\")\n")
  echo "Made ", name, "/ (", kind, "):"
  echo "  cd ", name
  for (cmd, what) in {"nimble run": "build and run (the first build takes half a minute or so)",
                      "retrokit run --watch " & name & ".nim": "... again on every save",
                      "retrokit designer " & name & ".nim": "its window drawn: drag, drop, and the file is written",
                      "nimble small": "the smallest full build", "nimble tiny": "under a megabyte",
                      "nimble apk": "an Android app", "nimble web": "a web page"}:
    echo "  ", cmd.alignLeft(28 + name.len), what

proc found(cmd: string): string =
  let p = findExe(cmd)
  if p.len > 0: p else: ""

proc sourceRoots(): seq[string]
proc parserBuilds(root: string; why: var string): bool
proc distMissing(root: string): seq[string]

proc stringsCmd(args: seq[string]): int =
  ## retrokit strings APP.nim [--lang:LL] [--out:FILE]: the app's texts into
  ## a strings file for a translator (its translations kept when it is there)
  var app, lang, outFile = ""
  lang = "xx"
  for a in args:
    if a.startsWith("--lang:"): lang = a[7 .. ^1]
    elif a.startsWith("--out:"): outFile = a[6 .. ^1]
    elif app.len == 0: app = a
  if app.len == 0 or not fileExists(app):
    echo "retrokit strings APP.nim [--lang:LL] [--out:FILE]"
    return 2
  if outFile.len == 0: outFile = app.changeFileExt("") & "-" & lang & ".txt"
  let keys = collectUiStrings(appSources(app))
  let kept = loadUiStrings(outFile)
  writeFile(outFile, writeUiStrings(keys, kept, lang))
  var done = 0
  for (k, v) in kept:
    if v.len > 0 and k in keys: inc done
  echo outFile, ": ", keys.len, " texts, ", done, " translated"
  0

proc doctor() =
  var ok = true
  proc line(good: bool; what, detail: string; fix = "") =
    echo (if good: "  ok    " else: "  MISS  "), what, (if detail.len > 0: ": " & detail else: "")
    if not good and fix.len > 0: echo "        -> ", fix
  echo "Retro Nim UI doctor (", hostOS, " ", hostCPU, ")"
  let nimV = try: execProcess("nim --version").splitLines[0] except CatchableError: ""
  # (the kit is built, tested and released with Nim 2.4; 2.2 still builds it, tested too)
  var major, minor = 0
  for w in nimV.split(' '):
    let p = w.split('.')
    if p.len == 3 and p[0].len > 0 and p[0][0] in {'0'..'9'}:
      try: (major, minor) = (parseInt(p[0]), parseInt(p[1])) except ValueError: discard
      break
  let recent = (major, minor) >= (2, 4)
  line(nimV.len > 0 and (major, minor) >= (2, 2), "Nim",
       nimV & (if nimV.len > 0 and not recent: " (it builds the kit; Nim 2.4 is what it is made and tested with)" else: ""),
       "install Nim 2.4: https://nim-lang.org/install.html")
  if nimV.len == 0 or (major, minor) < (2, 2): ok = false
  var cc = ""
  for c in ["gcc", "clang", "cc", "cl"]:
    if found(c).len > 0:
      cc = c
      break
  line(cc.len > 0, "C compiler", cc,
       when defined(windows): "install MinGW-w64 (choosenim installs it) or Visual Studio Build Tools"
       elif defined(macosx): "xcode-select --install"
       else: "install gcc or clang (apt install gcc, pkg install clang in Termux)")
  if cc.len == 0: ok = false
  when defined(linux) or defined(bsd):
    if existsEnv("TERMUX_VERSION") and not existsEnv("DISPLAY"):
      line(false, "screen", "no DISPLAY",
           "start Termux:X11 (or a VNC server) and export DISPLAY=:0; or build an APK")
    for lib in ["libX11.so.6", "libXft.so.2"]:
      let h = loadLib(lib)
      line(h != nil, lib, (if h != nil: "found" else: "not found"),
           "install the X11 client libraries (apt install libx11-6 libxft2)")
      if h != nil: unloadLib(h)
    line(existsEnv("DISPLAY") or existsEnv("WAYLAND_DISPLAY"), "display",
         getEnv("DISPLAY", getEnv("WAYLAND_DISPLAY")),
         "run inside a desktop session (Wayland works through XWayland)")
  # Android: Termux's clang, an NDK, or -- no NDK -- a clang that has lld,
  # or zig, with the sysroot retroapk carries; with none of them retroapk
  # fetches the NDK
  let termuxCC = existsEnv("TERMUX_VERSION") and found("clang").len > 0
  let ndk = getEnv("ANDROID_NDK_HOME", getEnv("ANDROID_NDK_ROOT"))
  let fetched = getEnv("RETRO_NDK_DIR", getHomeDir() / ".retro" / "ndk")
  var have = ""
  if termuxCC: have = "Termux clang"
  elif existsEnv("RETRO_ANDROID_CC"): have = getEnv("RETRO_ANDROID_CC")
  elif ndk.len > 0 and dirExists(ndk): have = "NDK " & ndk
  elif dirExists(fetched):
    for kind, p in walkDir(fetched):
      if kind == pcDir and p.extractFilename.startsWith("android-ndk"): have = "NDK " & p
  # (the same search as retroapk's: clang with ld.lld beside it or on the
  # PATH -- Apple's clang has none --, then zig or pip's ziglang)
  var clangs: seq[string]
  when defined(macosx):
    clangs.add ["/opt/homebrew/opt/llvm/bin/clang", "/usr/local/opt/llvm/bin/clang"]
  clangs.add found("clang")
  when defined(windows):
    clangs.add getEnv("ProgramFiles", r"C:\Program Files") / "LLVM" / "bin" / "clang.exe"
  for v in countdown(30, 14): clangs.add found("clang-" & $v)
  var noNdk = ""
  for c in clangs:
    if c.len == 0 or not fileExists(c): continue
    let ver = c.extractFilename.changeFileExt("").substr(5)    # "-18" of clang-18
    var llds = @[c.parentDir / "ld.lld" & ExeExt, found("ld.lld"), found("ld.lld" & ver)]
    when defined(macosx):
      llds.add ["/opt/homebrew/opt/lld/bin/ld.lld", "/usr/local/opt/lld/bin/ld.lld"]
    if llds.anyIt(it.len > 0 and fileExists(it)):
      noNdk = "clang + lld (no NDK needed): " & c
      break
  if noNdk.len == 0 and found("zig").len > 0: noNdk = "zig (no NDK needed): " & found("zig")
  if noNdk.len == 0:
    for py in ["python3", "python", "py"]:
      if found(py).len > 0 and execCmdEx(quoteShellCommand([found(py), "-c",
                                         "import ziglang"])).exitCode == 0:
        noNdk = "zig from pip's ziglang (no NDK needed)"
        break
  if have.len > 0 or noNdk.len > 0:
    line(true, "Android APKs", (if have.len > 0: have else: noNdk))
  elif existsEnv("TERMUX_VERSION"):
    line(true, "Android APKs", "retroapk installs clang with pkg on first use")
  else:
    line(false, "Android APKs", "no clang with lld, no zig, no NDK",
         (when defined(windows): "winget install LLVM.LLVM (or zig.zig)"
          elif defined(macosx): "brew install llvm lld (or zig)"
          elif defined(bsd): "clang and lld from packages or ports (or zig)"
          else: "install clang and lld (apt install clang lld) or zig") &
         "; without them retroapk fetches the NDK once (about 700 MB; nimble ndk: now)")
  line(true, "APK signing", "built in (no apksigner, no OpenSSL, no Java)")
  line(found("adb").len > 0 or existsEnv("TERMUX_VERSION"), "installing on a device",
       (if found("adb").len > 0: "adb" elif existsEnv("TERMUX_VERSION"): "Termux's installer" else: "no adb"),
       "optional: install adb to put the APK on a phone from here")
  when defined(macosx):
    line(found("xcrun").len > 0, "iOS", "xcrun", "install Xcode for retroios")
  # Retro Designer: Nim's parser, from the compiler's sources
  let roots = sourceRoots()
  var why = ""
  if roots.len == 0:
    line(false, "Retro Designer", "Nim's compiler sources not found",
         "optional: retrokit designer installs them the first time (nimble install compiler)")
  elif parserBuilds(roots[0], why):
    line(true, "Retro Designer", "Nim's compiler sources: " & roots[0])
  elif distMissing(roots[0]).len > 0:
    let what = distMissing(roots[0]).mapIt("dist/" & it).join(" and ")
    line(found("git").len > 0, "Retro Designer",
         "the compiler's sources come without " & what & (if found("git").len > 0:
           ": retrokit designer fetches them with git the first time" else: ""),
         "optional: install git (" & (if existsEnv("TERMUX_VERSION"): "pkg install git" else: "your package manager") &
         "): retrokit designer fetches them with it")
  else:
    line(false, "Retro Designer", "Nim's parser does not build: " & why,
         "optional: nimble install compiler")
  echo(if ok: "Ready to build Retro apps." else: "Fix what is missing above, then run retrokit doctor again.")
  if not ok: quit(1)

proc build(app: string; extra: openArray[string]; run: bool): int =
  if not fileExists(app): quit "retrokit: no file " & app
  var args = @["c", "-d:release", "-d:useMalloc", "--hints:off"]
  # (C compilers at once as the memory allows -- in Termux a build with too
  # many is stopped by Android, "signal 9" -- unless the call says)
  var asked = 0
  for e in extra:
    if e.startsWith("--jobs:"):
      asked = (try: parseInt(e[7 .. ^1]) except ValueError: 0)
  let jobs = buildJobs(asked)
  if not extra.anyIt(it.startsWith("--parallelBuild")): args.add "--parallelBuild:" & $jobs
  for e in extra:
    if not e.startsWith("--jobs:"): args.add e
  if run: args.add "-r"
  args.add app
  # (Nim's own cache for the program: where a build stopped half way shows)
  let cache = getEnv("XDG_CACHE_HOME", getHomeDir() / ".cache") / "nim" / (app.splitFile.name & "_r")
  if lastBuildCut(cache): echo "retrokit: ", cutNote(jobs)
  echo "nim ", args.join(" ")
  buildStarted(cache)
  let p = startProcess(findExe("nim"), args = args, options = {poParentStreams})
  result = p.waitForExit()
  p.close()
  buildEnded(cache)

# ---- the tiny build (0.99.47; what it is made of: retroui/tinybuild) ----------------------------------

# (`retrokit check`, 0.99.48)

proc checkCmd(app: string; rest: openArray[string]): int =
  if not fileExists(app): quit "retrokit: no file " & app
  var fix, sourceOnly = false
  var flags: seq[string]
  for a in rest:
    case a
    of "--fix": fix = true
    of "--source": sourceOnly = true
    else: flags.add a
  let files = ownFiles(app)
  var own: HashSet[string]
  for f in files: own.incl ownNames(readFile(f))
  var found, fixed = 0
  var asked: seq[string]
  for f in files:
    let text = readFile(f)
    for a in asksOf(text, own):
      if a notin asked: asked.add a
    var seen = checkSource(f, text, own)
    if fix and seen.len > 0:
      let (better, n) = mended(text, seen)
      if n > 0:
        writeFile(f, better)
        fixed += n
        seen = checkSource(f, better, own)
    for s in seen:
      inc found
      echo f.relativePath(getCurrentDir()), "(", s.line, ", ", s.col, ") ", s.what, "\n    write: ", s.write
  if fixed > 0: echo fixed, " put right"
  if asked.len > 0:
    # (what a phone's system must be told: retroapk finds it in the code; Apple's want the reason)
    echo "asks the user for: ", asked.join(", ")
    let whys = asked.filterIt(it != "notifications")
    echo "    retroapk adds them to the APK by itself",
         (if whys.len > 0: "; say why in your own words for iOS and macOS:" else: "")
    if whys.len > 0:
      echo "    --usage:\"", whys.mapIt(it & "=...").join("; "), "\" (retroios, retrokit mac)"
  if not sourceOnly:
    # (a build of the maker's kind -- the kit's own notes of a debug build are in it)
    let dir = getTempDir() / "retrokit-check-" & $getCurrentProcessId()
    createDir(dir)
    let exe = dir / app.splitFile.name.addFileExt(ExeExt)
    echo "building it to look at it running..."
    let cache = getEnv("XDG_CACHE_HOME", getHomeDir() / ".cache") / "nim" / (app.splitFile.name & "_check")
    let (o, code) = execCmdEx(quoteShellCommand(@["nim", "c", "--hints:off", "--warnings:off", "-d:retroCheck",
                                                  "-d:retroInkCheck", "--nimcache:" & cache, "-o:" & exe] & flags & @[app]))
    if code != 0:
      echo o.strip
      # (a name the compiler does not know that the kit had once)
      for w in o.split({' ', '\'', '\n', ',', ':'}):
        if w in oldNames: echo "retrokit: ", w, " is gone from the kit", (if oldNames[w].len > 0: ": write " & oldNames[w] else: "")
      removeDir(dir)
      return 1
    var told: seq[string]
    for (name, env) in [("a desktop", @[("RETRO_SIZE", "1000x700"), ("RETRO_SYSTEM_DARK", "0")]),
                        ("a desktop in the dark", @[("RETRO_SIZE", "1000x700"), ("RETRO_SYSTEM_DARK", "1")]),
                        ("a phone", @[("RETRO_SIZE", "390x800"), ("RETRO_TOUCH", "1"), ("RETRO_SYSTEM_DARK", "0")])]:
      # (its settings and files in a home of its own: the user's stay as they are)
      let home = dir / "home"
      createDir(home)
      let report = dir / "found.txt"
      removeFile(report)
      var e = newStringTable()
      for k, v in envPairs(): e[k] = v
      for (k, v) in env: e[k] = v
      e["HOME"] = home
      e["XDG_CONFIG_HOME"] = home / ".config"
      e["RETRO_TEST"] = "1"
      e["RETRO_CHECK"] = report
      e["RETRO_SNAPSHOT"] = dir / "shot.png"
      e["RETRO_SCRIPT"] = "wait:1"
      let p = startProcess(exe, workingDir = getCurrentDir(), env = e, options = {poStdErrToStdOut})
      let ended = p.waitForExit(45_000)
      if ended == -1: p.kill()
      p.close()
      let lines = if fileExists(report): readFile(report).strip.splitLines else: @[]
      if lines.len == 0 or lines[^1] != "checked":
        inc found
        echo "as ", name, ": it did not draw a frame", (if ended notin [-1, 0]: " (it ended with " & $ended & ")" else: "")
        continue
      for l in lines[0 .. ^2]:
        let part = l.split('\t', 2)
        if part.len < 3 or part[2] in told: continue
        told.add part[2]
        inc found
        echo "as ", name, ", at ", part[1], ": ", part[0], ": ", part[2]
    removeDir(dir)
  echo (if found == 0: "nothing to mend" else: $found & " to look at") & " (" & $files.len &
       (if files.len == 1: " file" else: " files") & (if sourceOnly: ", not started)" else: ")")
  if found > 0: 1 else: 0

proc tinyNotes(app, looks: string; gpu: TinyGpu): seq[string] =
  let uses = tinyUses(app)
  let own = when defined(windows): "Direct3D 12, else 11" elif defined(macosx): "Metal" else: "Vulkan"
  result.add (case gpu
              of tgNone: "drawn by the processor (--gpu: by " & own & " too, 0.4 MB more)"
              of tgOwn: "drawn by " & own & ", by the processor where there is none"
              of tgAll: "drawn by " & own & ", else OpenGL, else the processor") &
             "; no crash screen, no pictures of a fault"
  if not uses.syllables:
    result.add "Hindi's, Bengali's, Tamil's... letters are not put in order: none in the app; -d:retroIndic puts it in"
  if not uses.icons: result.add "no icon font: the app names none (nf...); -d:retroIcons puts it in"
  when defined(linux) or defined(bsd):
    if findExe("clang").len == 0 or findExe("ld.lld").len == 0:
      result.add "a tenth quicker with Clang and LLD (apt install clang lld)"
  if looks.len == 0: result.add "every look is in it; --looks:classic (harmony, lumen...) keeps those alone"

# ---- small --why: what each module adds (0.99.46) --------------------------------------------

proc moduleOfObject*(path: string): string =
  ## (the module an object file is of, by the name Nim gives it: `@pretroui@score.nim.c.o` is
  ## retroui/core; a C file's its own name)
  var n = path
  let paren = n.find('(')                   # (a library's member: libc.a(printf.o))
  if paren > 0 and n.endsWith(")"): n = n[paren + 1 .. ^2]
  n = n[max(n.rfind('/'), n.rfind('\\')) + 1 .. ^1]
  let nim = n.find(".nim.c")
  if nim < 0:
    let at = n.rfind("@s")
    if at >= 0: n = n[at + 2 .. ^1]
    let dot = n.find('.')
    return "C: " & (if dot > 0: n[0 ..< dot] else: n)
  let package = n.startsWith("@p")
  n = n[0 ..< nim]
  # (@m the program's own folder, @p a package's, @h .., @s /, @d ., @c :)
  n = n.multiReplace(("@m", ""), ("@p", ""), ("@h", "../"), ("@s", "/"), ("@d", "."), ("@c", ":"), ("@@", "@"))
  for lead in ["src/retroui/", "retroui/"]:
    let i = n.rfind(lead)
    if i >= 0: return "retroui/" & n[i + lead.len .. ^1]
  let lib = n.rfind("/lib/")
  if lib >= 0: "Nim: " & n[lib + 5 .. ^1]
  elif package and ('/' notin n or n.split('/')[0] in ["std", "system", "pure", "core", "impure"]): "Nim: " & n
  else: n

proc sizesInMap*(map: string): seq[tuple[module: string; code, data: int]] =
  ## The linker's map (GNU ld's, LLVM lld's) as what each module put in the program: code, and what
  ## it carries (constants, tables, fonts), the biggest first; what the linker left out is not in it.
  var by: OrderedTable[string, (int, int)]
  template put(obj, section: string; size: int) =
    if size > 0:
      let m = moduleOfObject(obj)
      var e = by.getOrDefault(m)
      if section.startsWith(".text"): e[0] += size
      elif section.startsWith(".rodata") or section.startsWith(".data") or section.startsWith(".rdata"): e[1] += size
      by[m] = e
  let lld = "Symbol" in map[0 ..< min(map.len, 200)] and "VMA" in map[0 ..< min(map.len, 200)]
  var on = lld
  var held = ""                             # (GNU's: a section's name too long for its line)
  for line in map.splitLines:
    if not on:
      if line.startsWith("Linker script and memory map"): on = true
      continue
    if lld:
      # (VMA LMA Size Align file.o:(.text.name))
      let f = line.splitWhitespace(maxsplit = 4)
      if f.len == 5 and ":(" in f[4] and f[4].endsWith(")"):
        let k = f[4].rfind(":(")
        put(f[4][0 ..< k], f[4][k + 2 .. ^2], (try: parseHexInt(f[2]) except ValueError: 0))
      continue
    if line.len < 3 or line[0] != ' ': (held = ""; continue)
    if line[1] == '.':
      let f = line.splitWhitespace(maxsplit = 3)
      if f.len == 1: held = f[0]
      elif f.len == 4 and f[1].startsWith("0x") and f[2].startsWith("0x"):
        put(f[3], f[0], (try: parseHexInt(f[2]) except ValueError: 0))
        held = ""
      else: held = ""
    elif held.len > 0:
      let f = line.splitWhitespace(maxsplit = 2)
      if f.len == 3 and f[0].startsWith("0x") and f[1].startsWith("0x"):
        put(f[2], held, (try: parseHexInt(f[1]) except ValueError: 0))
      held = ""
  for m, e in by: result.add (m, e[0], e[1])
  result.sort(proc (a, b: tuple[module: string; code, data: int]): int = cmp(b.code + b.data, a.code + a.data))

proc whoBrings(app: string; rest: openArray[string]): Table[string, string] =
  ## (each module, and the one nearest the app that imports it: `nim genDepend`'s graph walked from
  ## the app)
  let dot = app.changeFileExt("dot")
  let had = fileExists(dot)
  discard execCmdEx(quoteShellCommand(@["nim", "genDepend", "--hints:off", "--warnings:off"] &
                                              rest.filterIt(it.startsWith("-d:") or it.startsWith("--path") or it.startsWith("-p:")) & @[app]))
  # (its picture is drawn by Graphviz, where it is: the text is all that is wanted)
  if not fileExists(dot): return
  var imports: Table[string, seq[string]]
  for l in lines(dot):
    let q = l.split('"')
    if q.len >= 5 and "->" in q[2]:
      imports.mgetOrPut(q[1].split('/')[^1], @[]).add q[3].split('/')[^1]
  if not had:
    for ext in ["dot", "png", "deps"]: removeFile(app.changeFileExt(ext))
    removeFile(app.splitFile.name & ".deps")
  var queue = @[app.splitFile.name]
  var i = 0
  while i < queue.len:
    for m in imports.getOrDefault(queue[i]):
      if m notin result and m != queue[0]:
        result[m] = queue[i]
        queue.add m
    inc i

const LeaveOut = {
  "vulkan": "-d:useOpenGl (--lean)", "vkvideo": "-d:useOpenGl (--lean)",
  "fontsdata": "-d:retroFonts=none (--lean): the system's fonts", "fontdata": "-d:retroFonts=none (--lean): the system's fonts",
  "inspect": "-d:retroLean (--lean)", "drive": "-d:retroLean (--lean)",
  "wayland_driver": "-d:x11 (--lean)", "wayland": "-d:x11 (--lean)"}.toTable
  ## (how a build leaves a module out, where it has a switch of its own; an umbrella's by name:
  ## `-d:retroWithout=...`)

const UmbrellaParts* = ["view3d", "mapview", "media", "report", "charts", "planning", "canvas2d",
  "codeedit", "mermaid", "markdown", "htmlview", "dock", "typeforms", "records", "filewidgets",
  "dashboard", "designmd", "lorem", "zip", "docfs", "undo", "pages", "templates", "shellparts", "pdf"]
  ## (the parts of `import retroui` that `-d:retroWithout` can leave out)

proc whyBuild(app: string; flags: openArray[string]): int =
  ## (`retrokit small --why`: the small build linked once more with each proc in a section of its
  ## own and the linker's map kept -- not as one program, `-d:lto` mixes the modules --, and the map
  ## read)
  when defined(macosx):
    echo "retrokit: --why reads GNU ld's or lld's map: Linux, Termux, or Windows with MinGW"
    return 1
  else:
    let dir = "build" / "why"
    createDir(dir)
    let map = dir / app.splitFile.name & ".map"
    let exe = dir / app.splitFile.name.addFileExt(ExeExt)
    var args = @["--opt:size", "--passC:-ffunction-sections", "--passC:-fdata-sections",
                 "--passL:-Wl,--gc-sections", "--passL:-Wl,-Map=" & map, "-o:" & exe,
                 "--nimcache:" & (dir / "cache")]
    for f in flags:
      # (0.99.48: LLVM's own `-flto` too, which `tiny` has with Clang: all of it was one module)
      if f notin ["-d:lto", "--opt:size"] and "gc-sections" notin f and "-sections" notin f and
         not f.endsWith(":-flto") and not f.startsWith("-o:") and not f.startsWith("--out:"): args.add f
    result = build(app, args, false)
    if result != 0 or not fileExists(map): return
    let sizes = sizesInMap(readFile(map))
    let brings = whoBrings(app, flags)
    var code, data, kit, app0, nimlib, c = 0
    for s in sizes:
      code += s.code
      data += s.data
      let n = s.code + s.data
      if s.module.startsWith("retroui/"): kit += n
      elif s.module.startsWith("Nim: "): nimlib += n
      elif s.module.startsWith("C: "): c += n
      else: app0 += n
    template kb(n: int): string = align($((n + 512) div 1024), 6)
    echo ""
    echo exe, ": ", getFileSize(exe) div 1024, " KB -- code ", (code + 512) div 1024, " KB, what it carries ",
         (data + 512) div 1024, " KB (as `small` makes it, one program, it is smaller: the shares hold)"
    echo "the kit's modules ", (kit + 512) div 1024, " KB, the app's ", (app0 + 512) div 1024, ", Nim's ",
         (nimlib + 512) div 1024, ", C's ", (c + 512) div 1024
    echo ""
    echo "    KB   code  carried  module                      brought in by"
    var small, smallN = 0
    for s in sizes:
      let n = s.code + s.data
      if n < 6 * 1024:
        small += n
        inc smallN
        continue
      let short = s.module.split({'/', ' '})[^1]
      let by = brings.getOrDefault(short)
      let out0 = if short in LeaveOut: "   leave out: " & LeaveOut[short]
                 elif s.module.startsWith("retroui/") and short in UmbrellaParts and
                      (by == "retroui" or sizes.anyIt(it.module == "retroui/" & by)): "   leave out: -d:retroWithout=" & short
                 else: ""
      echo kb(n), " ", kb(s.code), "  ", kb(s.data), "  ", alignLeft(s.module, 26), "  ",
           alignLeft((if by.len > 0: by else: ""), 12), out0
    echo kb(small), "                  (", smallN, " more, under 6 KB each)"

# ---- fast: optimized as one program, and from how it runs (0.97) ----------------------------

proc fastBuild(app: string; extra: openArray[string]): int =
  ## (`retrokit fast`: LTO -- thin in Termux, where memory is short --, and with --pgo the
  ## compiler's profile-guided optimization from a smoke run of the app)
  let lto = if existsEnv("TERMUX_VERSION"): "-d:lto_incremental" else: "-d:lto"
  var rest: seq[string]
  var pgo = false
  var secs = 12
  for e in extra:
    if e == "--pgo": pgo = true
    elif e.startsWith("--seconds:"): secs = (try: parseInt(e[10 .. ^1]) except ValueError: 12)
    elif e == "--native": rest.add "--passC:-march=native"
    else: rest.add e
  let clang = defined(macosx) or existsEnv("TERMUX_VERSION") or rest.anyIt(it == "--cc:clang")
  if not pgo:
    # (0.99.49: with Clang, the kit's own profile: which of its functions run often)
    if clang:
      let kit = kitProfile(findExe("clang", followSymlinks = false), app, getTempDir() / "retro-kit-profile")
      if kit.file.len > 0: rest.add profileFlags(kit.file)
    return build(app, @["--opt:speed", lto] & rest, false)
  let dir = getTempDir() / ("retro-pgo-" & app.splitFile.name)
  removeDir(dir)
  createDir(dir)
  let learner = dir / app.splitFile.name.addFileExt(ExeExt)
  echo "retrokit: built to learn how it runs ..."
  result = build(app, @["--opt:speed", lto, "--passC:-fprofile-generate=" & dir,
                        "--passL:-fprofile-generate=" & dir, "-o:" & learner] & rest, false)
  if result != 0: return
  echo "retrokit: run ", secs, " seconds as people use it (its window shown, clicked, typed at) ..."
  putEnv("RETRO_SMOKE", $secs)
  putEnv("LLVM_PROFILE_FILE", dir / "app-%p.profraw")
  let p = startProcess(learner, workingDir = getTempDir(), options = {poParentStreams})
  discard p.waitForExit(max(60, secs * 4) * 1000)
  p.close()
  delEnv("RETRO_SMOKE")
  var use: seq[string]
  if clang:
    let merge = findExe("llvm-profdata")
    if merge.len == 0:
      echo "retrokit: no llvm-profdata (Clang's profiles are merged by it): built without them"
      return build(app, @["--opt:speed", lto] & rest, false)
    var raws: seq[string]
    for f in walkFiles(dir / "*.profraw"): raws.add f
    let prof = dir / "app.profdata"
    # (0.99.49: what never ran left out -- it is compiled as without a profile, as GCC's
    # -fprofile-partial-training has it, not taken for a function that does not matter)
    if execCmd(quoteShellCommand(@[merge, "merge", "-sparse", "-o", prof] & raws)) != 0 or not fileExists(prof):
      echo "retrokit: its profile not merged: built without it"
      return build(app, @["--opt:speed", lto] & rest, false)
    use = @["--passC:-fprofile-use=" & prof, "--passL:-fprofile-use=" & prof,
            "--passC:-Wno-profile-instr-unprofiled", "--passC:-Wno-profile-instr-out-of-date"]
  else:
    use = @["--passC:-fprofile-use=" & dir, "--passC:-fprofile-partial-training",
            "--passC:-Wno-missing-profile", "--passL:-fprofile-use=" & dir]
  echo "retrokit: built again from what it learned ..."
  result = build(app, @["--opt:speed", lto] & use & rest, false)

# ---- run --watch: built again on every save ------------------------------------------------
#
# The app is built to one of two files in turn (a running program's file
# cannot be written over), the new one is started, and the one before is
# ended once the new one is up: the window is never gone in between, and
# with --window it opens where the last one was ($RETRO_WINDOW_STATE). The
# compiler's cache is the usual one, so only what changed is compiled again.
# Closing the window ends it; an app that crashes is started again with the
# next save.

var watching = false
var hotWanted = false   # (0.99.8: --hot)

const AssetExts = [".png", ".jpg", ".jpeg", ".webp", ".svg", ".gif", ".json", ".txt", ".md", ".csv",
                  ".nif", ".ttf", ".otf", ".wav", ".ogg", ".mp3", ".html", ".css", ".js", ".m3u", ".m3u8"]
  ## (0.99.4: what the app reads as it runs: a change to one starts it again, not built again)

proc sourcesStamp(dir: string; assets = false): Hash =
  ## (the sources in the app's folder and two levels below it, and when each
  ## was written: hidden folders, caches and links to folders -- Termux's
  ## ~/storage -- left out, so an app in the home folder is cheap to watch;
  ## `assets`: the files it reads as it runs instead)
  var h: Hash = 0
  var todo = @[(dir, 0)]
  while todo.len > 0:
    let (d, depth) = todo.pop()
    for kind, f in walkDir(d):
      let n = f.extractFilename
      if n.startsWith("."): continue
      case kind
      of pcFile:
        let want = if assets: n.splitFile.ext.toLowerAscii in AssetExts
                   else: n.endsWith(".nim") or n.endsWith(".nims") or n == "nim.cfg"
        if want:
          try: h = h !& hash(f) !& hash(getLastModificationTime(f).toUnixFloat)
          except OSError: discard
      of pcDir:
        if depth < 2 and n notin ["nimcache", "build", "node_modules", "storage"]:
          todo.add (f, depth + 1)
      else: discard
  !$h

proc watchRun(app: string; extra: seq[string]): int =
  let name = app.splitFile.name
  let dir = app.absolutePath.parentDir
  let work = getTempDir() / "retrokit-" & name & "-" & $getCurrentProcessId()
  createDir(work)
  putEnv("RETRO_WINDOW_STATE", work / "window")
  putEnv("RETRO_KEEP_STATE", work / "state.json")      # (what `keep` names: retroui/keep)
  var running: Process = nil
  var slot = 0
  var builds = 0
  # (Nim 2.4's incremental compiling -- each module kept as NIF, only those a save changed made
  # again: a change to an app built in a few seconds, not tens. Its cache is the app's own and
  # stays for the next session; RETRO_IC=0, or --incremental:off, builds as before. 0.98)
  var ic = getEnv("RETRO_IC") != "0" and "--incremental:off" notin extra and
           "--incremental:on" notin extra
  let icCache = getTempDir() / ("retrokit-ic-" & name & "-" & $(hash(dir) and 0xFFFFFF))

  proc buildOnce(): string =
    ## The app built again; its file, or "" when it does not build.
    slot = 1 - slot
    let exe = work / (name & $slot & ExeExt)
    proc compile(incremental: bool): int =
      var args = @["c", "-d:release", "-d:useMalloc", "--hints:off", "-o:" & exe]
      if incremental: args.add ["--incremental:on", "--nimcache:" & icCache]
      for e in extra: args.add e
      args.add app
      if builds == 0: echo "nim ", args.join(" ")
      let p = startProcess(findExe("nim"), args = args, options = {poParentStreams})
      result = p.waitForExit()
      p.close()
    let t0 = epochTime()
    var code = compile(ic)
    if code != 0 and ic:
      # (the incremental compiler is new: what it does not build, the usual one may -- a
      # mistake in the code fails both, and then the usual one's message is the one read)
      echo "retrokit: built again without the incremental compiler ..."
      code = compile(false)
      if code == 0:
        ic = false
        echo "retrokit: the incremental compiler left out for this session (RETRO_IC=0 always)"
    inc builds
    if code != 0: return ""
    echo "retrokit: built in ", formatFloat(epochTime() - t0, ffDecimal, 1), " s",
         (if ic and builds == 1: " (the first build keeps every module: the next are quicker)" else: "")
    exe

  proc start(exe: string) =
    let p = startProcess(exe, workingDir = getCurrentDir(), options = {poParentStreams})
    # (the one before goes once the new one is up: no blank screen between)
    sleep(700)
    if running != nil:
      running.terminate()
      if running.waitForExit(2000) == -1 or running.running: running.kill()
      running.close()
    running = p

  var stamp = sourcesStamp(dir)
  var assetStamp = sourcesStamp(dir, assets = true)
  var current = buildOnce()
  if current.len > 0: start(current)
  echo "retrokit: watching ", dir, " -- save to see the change; close the window or Ctrl+C to stop"
  while true:
    sleep(300)
    if running != nil and not running.running:
      let code = running.peekExitCode
      running.close()
      running = nil
      if code == 0:
        removeDir(work)
        return 0                                  # (the window was closed)
      echo "retrokit: the app ended (", code, "); save a fix to start it again"
    let now = sourcesStamp(dir)
    if now != stamp:
      sleep(150)                                  # (an editor may write in steps)
      stamp = sourcesStamp(dir)
      assetStamp = sourcesStamp(dir, assets = true)
      let exe = buildOnce()
      if exe.len > 0:
        current = exe
        start(exe)
      elif running != nil: echo "retrokit: the window keeps the code before; fix it and save"
    elif current.len > 0 and sourcesStamp(dir, assets = true) != assetStamp:
      # (0.99.4: a picture, a list, a page the app reads: started again as it is, where it was)
      sleep(150)
      assetStamp = sourcesStamp(dir, assets = true)
      echo "retrokit: a file it reads changed: started again"
      start(current)

# ---- run --hot: the app's own code loaded again into the running window (0.99.8) ----------------

when defined(linux) or defined(bsd):
  proc hotRun(app: string; extra: seq[string]): int =
    ## As `watchRun`, the window kept: the app built for hot reload (retroui/hotbuild); on a save
    ## built again, its own modules a library the window loads between two frames; the kit's code
    ## changed, or a library the window did not load: started again, as --watch does.
    let name = app.splitFile.name
    let dir = app.absolutePath.parentDir
    let work = getTempDir() / "retrokit-hot-" & name & "-" & $getCurrentProcessId()
    createDir(work)
    putEnv("RETRO_WINDOW_STATE", work / "window")
    putEnv("RETRO_KEEP_STATE", work / "state.json")
    putEnv("RETRO_HOT_DIR", work)
    var running: Process = nil
    var n = 0
    proc start(exe: string) =
      let p = startProcess(exe, workingDir = getCurrentDir(), options = {poParentStreams})
      sleep(700)
      if running != nil:
        running.terminate()
        if running.waitForExit(2000) == -1 or running.running: running.kill()
        running.close()
      running = p
    proc build(into: string): bool =
      let t0 = epochTime()
      let (ok, log) = hotBuild(app, work, into, extra)
      if not ok:
        stdout.write log
        return false
      echo "retrokit: built in ", formatFloat(epochTime() - t0, ffDecimal, 1), " s"
      true
    var exe = work / name
    if build(exe): start(exe)
    echo "retrokit: watching ", dir, " -- save to see the change in the same window; close it or Ctrl+C to stop"
    var stamp = sourcesStamp(dir)
    while true:
      sleep(300)
      if running != nil and not running.running:
        let code = running.peekExitCode
        running.close()
        running = nil
        if code == 0:
          removeDir(work)
          return 0
        echo "retrokit: the app ended (", code, "); save a fix to start it again"
      let now = sourcesStamp(dir)
      if now == stamp: continue
      sleep(150)
      stamp = sourcesStamp(dir)
      inc n
      let t0 = getTime()
      let next = work / (name & "-" & $n)
      if not build(next):
        if running != nil: echo "retrokit: the window keeps the code before; fix it and save"
        continue
      if running != nil:
        let lib = hotLib(app, work, n, t0)
        if lib.why.len == 0:
          hotSignal(work, lib.lib, lib.inits)
          let said = hotWait(lib.lib)
          if said.loaded:
            echo "retrokit: loaded into the window"
            exe = next
            continue
          echo "retrokit: not loaded (", (if said.why.len > 0: said.why else: "the window did not answer"),
               "): started again"
        else: echo "retrokit: ", lib.why, ": started again"
      exe = next
      start(exe)

# ---- run --android: built as an APK, put on the phone, started, its log followed ---------------

proc apkIdOf(app: string; extra: seq[string]): string =
  ## (the app's package, as retroapk names it: --id, else org.retro.NAME)
  for a in extra:
    for p in ["--id:", "--id="]:
      if a.startsWith(p): return a[p.len .. ^1]
  var clean = ""
  for c in app.splitFile.name.toLowerAscii:
    if c in {'a'..'z', '0'..'9'}: clean.add c
  "org.retro." & (if clean.len > 0 and clean[0] in {'a'..'z'}: clean else: "app" & clean)

proc androidRun(app: string; extra: seq[string]; watch: bool): int =
  ## `retrokit run APP.nim --android [--watch]`: the APK built (retroapk), installed on the phone
  ## adb sees and started; its log shown here until the app ends (or Ctrl+C) -- with --watch,
  ## built, installed and started again on every save.
  let adb = findExe("adb")
  if adb.len == 0:
    echo "retrokit: --android needs adb on the PATH, and a phone with USB debugging on"
    return 1
  var tool = findExe("retroapk")
  if tool.len == 0 and fileExists(getAppDir() / ("retroapk" & ExeExt)): tool = getAppDir() / ("retroapk" & ExeExt)
  if tool.len == 0:
    echo "retrokit: retroapk is not installed (nimble install retroui)"
    return 1
  let id = apkIdOf(app, extra)
  let devices = execProcess(adb, args = ["devices"], options = {poUsePath}).splitLines.filterIt(it.endsWith("\tdevice"))
  if devices.len == 0:
    echo "retrokit: no phone found (adb devices): connect one with USB debugging on"
    return 1
  proc install(): bool =
    let p = startProcess(tool, args = @[app, "--run"] & extra, options = {poParentStreams})
    result = p.waitForExit() == 0
    p.close()
  proc pidOf(): string =
    try: execProcess(adb, args = ["shell", "pidof", "-s", id], options = {poUsePath}).strip
    except CatchableError: ""
  var log: Process = nil
  proc follow() =
    if log != nil:
      log.terminate()
      discard log.waitForExit(2000)
      log.close()
      log = nil
    var pid = ""
    for i in 0 ..< 40:                               # (it starts: up to ten seconds)
      pid = pidOf()
      if pid.len > 0: break
      sleep(250)
    if pid.len == 0:
      echo "retrokit: ", id, " did not start (adb logcat shows why)"
      return
    echo "retrokit: ", id, " runs (pid ", pid, "); its log:"
    log = startProcess(adb, args = ["logcat", "-v", "brief", "--pid=" & pid], options = {poParentStreams, poUsePath})
  if not install():
    if not watch: return 1
    echo "retrokit: it did not build; save a fix"
  else: follow()
  let dir = app.absolutePath.parentDir
  var stamp = sourcesStamp(dir)
  if watch: echo "retrokit: watching ", dir, " -- save to see the change on the phone; Ctrl+C to stop"
  while true:
    sleep(500)
    if not watch:
      if pidOf().len == 0:
        if log != nil:
          log.terminate()
          log.close()
        echo "retrokit: ", id, " ended"
        return 0
      continue
    let now = sourcesStamp(dir)
    if now != stamp:
      sleep(150)
      stamp = sourcesStamp(dir)
      if install(): follow()
      else: echo "retrokit: the phone keeps the code before; fix it and save"

# ---- designer: Retro Designer, built for this machine and run ---------------------------------

const RetroVersion = block:
  # (read from the toolkit beside retrokit: one version for both)
  let here = currentSourcePath()
  let core = staticRead(here[0 ..< here.rfind({'/', '\\'})] & "/retroui/core.nim")
  let k = core.find("RetroVersion* = \"")
  if k < 0: "0" else: core[k + 17 ..< core.find('"', k + 17)]

proc playerSource(): string =
  ## The Retro Player's source: beside retrokit's, else where nimble says retroui is.
  let here = currentSourcePath().parentDir / "retroplayer.nim"
  if fileExists(here): return here
  try:
    let (o, code) = execCmdEx("nimble path retroui")
    if code == 0:
      for l in o.splitLines:
        if l.strip.len > 0 and fileExists(l.strip / "retroplayer.nim"): return l.strip / "retroplayer.nim"
  except OSError: discard
  ""

proc player(args: seq[string]): int =
  ## (the Retro Player built once for this machine -- again when the kit changed -- then run)
  let src = playerSource()
  if src.len == 0: quit "retrokit: the Retro Player's source is not here (nimble install retroui)"
  var h = hash(src)
  for f in walkDirRec(src.parentDir / "retroui"):
    if f.endsWith(".nim") or f.endsWith(".c"):
      try: h = h !& hash(f) !& hash(getLastModificationTime(f).toUnixFloat)
      except OSError: discard
  let dir = getCacheDir("retroui") / ("player-" & RetroVersion & "-" & $(!$h and 0xffffff))
  let exe = dir / ("retroplayer" & ExeExt)
  if "--rebuild" in args or not fileExists(exe):
    createDir(dir)
    echo "retrokit: building the Retro Player for this machine (once; a minute or two)..."
    var b = @["c", "-d:release", "-d:useMalloc", "--hints:off", "--path:" & src.parentDir,
              "--nimcache:" & dir / "cache", "-o:" & exe]
    when defined(windows): b.add "--app:gui"
    b.add src
    let p = startProcess(findExe("nim"), args = b, options = {poParentStreams})
    let code = p.waitForExit()
    p.close()
    if code != 0: quit "retrokit: the Retro Player did not build (see above)"
    removeDir(dir / "cache")
  var files: seq[string]
  for a in args:
    if a != "--rebuild": files.add a
  let p = startProcess(exe, args = files, workingDir = getCurrentDir(), options = {poParentStreams})
  result = p.waitForExit()
  p.close()

proc designerSource(): string =
  ## Retro Designer's sources: beside retrokit's (in the repository and where
  ## nimble installs Retro Nim UI), else where nimble says retroui is.
  let here = currentSourcePath().parentDir / "retrodesigner" / "retrodesigner.nim"
  if fileExists(here): return here
  try:
    let (o, code) = execCmdEx("nimble path retroui")
    if code == 0:
      for l in o.splitLines:
        let f = l.strip / "retrodesigner" / "retrodesigner.nim"
        if l.strip.len > 0 and fileExists(f): return f
  except OSError: discard
  ""

proc nimVersionNumber(): string =
  ## The version of the Nim that builds ("2.4.1"), "" when it does not say.
  try:
    let l = execCmdEx("nim --version")[0].splitLines[0]
    for w in l.splitWhitespace:
      if w.len > 2 and w[0] in Digits and '.' in w: return w
  except OSError: discard
  ""

proc parserBuilds(root: string; why: var string): bool =
  ## Nim's parser builds from `root` (its `compiler` folder and what that
  ## imports); else `why` has the compiler's first error.
  let dir = getCacheDir("retroui") / "probe"
  try:
    createDir(dir)
    writeFile(dir / "probe.nim",
              "import compiler/[parser, ast, idents, options, lineinfos, llstream, pathutils]\n")
    let (o, code) = execCmdEx(quoteShellCommand([findExe("nim"), "check", "--hints:off",
                                                 "--warnings:off", "--path:" & root,
                                                 dir / "probe.nim"]))
    if code != 0:
      why = ""
      for l in o.splitLines:
        if "Error:" in l:
          why = l.strip
          break
    code == 0
  except OSError, IOError:
    false

proc distImports(root: string): seq[string] =
  ## The folders of Nim's `dist` the compiler's sources import (nimony,
  ## checksums).
  for f in walkDirRec(root / "compiler"):
    if not f.endsWith(".nim"): continue
    let t = try: readFile(f) except IOError: ""
    var k = t.find("../dist/")
    while k >= 0:
      var b = k + 8
      while b < t.len and t[b] in IdentChars: inc b
      let name = t[k + 8 ..< b]
      if name.len > 0 and name notin result: result.add name
      k = t.find("../dist/", b)

proc distMissing(root: string): seq[string] =
  ## The folders of Nim's `dist` the compiler's sources import that are not
  ## beside them.
  for name in distImports(root):
    if not dirExists(root / "dist" / name): result.add name

proc gitRun(args: varargs[string]): bool =
  try: execCmdEx(quoteShellCommand(@[findExe("git")] & @args)).exitCode == 0
  except OSError: false

proc kochOf(ver: string): string =
  ## The koch.nim of Nim `ver` (its release on GitHub, else its branch, else
  ## devel): the commits of `dist` that version pins. "" when it cannot be had.
  let tmp = getCacheDir("retroui") / ".nim-koch"
  let parts = ver.split('.')
  var refs: seq[string]
  if ver.len > 0: refs.add "v" & ver
  if parts.len >= 2: refs.add "version-" & parts[0] & "-" & parts[1]
  refs.add "devel"
  for r in refs:
    removeDir(tmp)
    if gitRun("clone", "-q", "--depth", "1", "--filter=blob:none", "--no-checkout", "--branch", r,
              "https://github.com/nim-lang/Nim", tmp):
      try:
        let (o, code) = execCmdEx(quoteShellCommand([findExe("git"), "-C", tmp, "show",
                                                     "HEAD:koch.nim"]))
        if code == 0:
          result = o
          break
      except OSError: discard
  removeDir(tmp)

proc fetchDist(dest, name, koch: string): bool =
  ## `dist/name` fetched into `dest` with git, at the commit `koch` pins
  ## (`NameStableCommit`), else at its newest.
  var commit = "HEAD"
  let key = name[0].toUpperAscii & name.substr(1) & "StableCommit"
  let k = koch.find(key)
  if k >= 0:
    let a = koch.find('"', k)
    let b = koch.find('"', a + 1)
    if a > 0 and b > a: commit = koch[a + 1 ..< b]
  let d = dest / "dist" / name
  removeDir(d)
  createDir(d)
  result = gitRun("init", "-q", d) and
           gitRun("-C", d, "fetch", "-q", "--depth", "1", "https://github.com/nim-lang/" & name,
                  commit) and
           gitRun("-C", d, "checkout", "-q", "FETCH_HEAD")
  if not result: echo "retrokit: could not fetch ", name, " from github.com/nim-lang/", name

proc completeSources(root: string): string =
  ## A copy of `root`'s compiler sources with the folders of `dist` they
  ## import, in the cache: what the system has of them copied, what it has
  ## not fetched with git at the commits this Nim's version pins (its
  ## koch.nim). Nim 2.4 and later as some systems package it (Termux's) has
  ## the compiler's sources without them, or without some. "" when they
  ## cannot be had.
  let ver = nimVersionNumber()
  let dest = getCacheDir("retroui") / ("nim-" & (if ver.len > 0: ver else: "sources"))
  var why = ""
  if dirExists(dest / "compiler") and parserBuilds(dest, why): return dest
  let wanted = distImports(root)
  if wanted.len == 0: return ""
  let missing = distMissing(root)
  let what = (if missing.len > 0: missing else: wanted).mapIt("dist/" & it).join(" and ")
  if findExe("git").len == 0:
    echo "retrokit: this Nim's compiler sources come without ", what, "; git fetches them:"
    echo "          ", (if existsEnv("TERMUX_VERSION"): "pkg install git"
                        else: "install git"), ", then retrokit designer again"
    return ""
  echo "retrokit: this Nim's compiler sources come without ", what, "; fetching them (once)..."
  try:
    removeDir(dest)
    createDir(dest)
    copyDir(root / "compiler", dest / "compiler")
    for name in wanted:
      if dirExists(root / "dist" / name): copyDir(root / "dist" / name, dest / "dist" / name)
  except OSError, IOError:
    echo "retrokit: could not copy the compiler's sources into ", dest
    return ""
  let koch = kochOf(ver)
  var fetched: seq[string]
  for name in missing:
    if not fetchDist(dest, name, koch): return ""
    fetched.add name
  # (a folder the system has only part of: the file the parser misses names it)
  for round in 0 ..< wanted.len + 1:
    if parserBuilds(dest, why): return dest
    let k = why.find("../dist/")
    if k < 0: break
    var b = k + 8
    while b < why.len and why[b] in IdentChars: inc b
    let name = why[k + 8 ..< b]
    if name.len == 0 or name in fetched: break
    echo "retrokit: its dist/", name, " is not whole; fetching it too..."
    if not fetchDist(dest, name, koch): return ""
    fetched.add name
  echo "retrokit: Nim's parser does not build from the sources fetched: ", why
  ""

proc sourceRoots(): seq[string] =
  ## Where Nim's compiler sources are: beside the `lib` of the Nim that
  ## builds, and nimble's `compiler` package.
  try:
    let (o, code) = execCmdEx("nim dump --hints:off --dump.format:json dummy")
    if code == 0:
      let k = o.find("\"libpath\"")
      if k >= 0:
        let a = o.find('"', k + 10)
        let b = o.find('"', a + 1)
        if a > 0 and b > a:
          let root = o[a + 1 ..< b].replace("\\\\", "\\").parentDir
          if fileExists(root / "compiler" / "parser.nim"): result.add root
  except OSError: discard
  try:
    let (o, code) = execCmdEx("nimble path compiler")
    if code == 0:
      for l in o.splitLines:
        let d = l.strip
        if d.len == 0: continue
        if fileExists(d / "compiler" / "parser.nim"): result.add d
        elif fileExists(d / "parser.nim"): result.add d.parentDir
  except OSError: discard

proc compilerSources(): string =
  ## The folder to put on the path so that `import compiler/parser` finds
  ## Nim's own parser, checked by building it: the Nim that builds (its
  ## `compiler` beside its `lib`), else nimble's `compiler` package -- each
  ## completed with the folders of `dist` it imports when they are not
  ## there; "" when there is none.
  let roots = sourceRoots()
  var why = ""
  for root in roots:
    if parserBuilds(root, why): return root
    if distMissing(root).len > 0:
      let done = completeSources(root)
      if done.len > 0: return done
  if roots.len > 0 and why.len > 0:
    echo "retrokit: Nim's parser does not build from ", roots[0], ": ", why
  ""

proc packageDesigner(dir: string): string =
  ## (a Retro package's designer module, in its folder -- the package's, its src, its module's)
  if fileExists(dir) and dir.endsWith(".nim"): return absolutePath(dir)
  if fileExists(dir / "designer.nim"): return absolutePath(dir / "designer.nim")
  for pat in [dir / "*" / "designer.nim", dir / "src" / "*" / "designer.nim"]:
    for f in walkPattern(pat): return absolutePath(f)
  ""

proc designerPackages(files, given: seq[string]): seq[string] =
  ## The designer modules of the packages the files import (found with `nimble path`) and of
  ## those given (--package).
  for d in given:
    let f = packageDesigner(d)
    if f.len == 0: echo "retrokit: ", d, " has no designer.nim (docs/packages.md)"
    elif f notin result: result.add f
  var names: seq[string]
  for file in files:
    let text = try: readFile(file) except IOError: ""
    for l in text.splitLines:
      let t = l.strip
      if not t.startsWith("import "): continue
      for w in t[7 .. ^1].split({',', ' ', '[', ']'}):
        if w.len > 0 and '/' notin w and w notin ["std", "retroui", "pkg"] and w notin names:
          names.add w
  for n in names:
    if not n.startsWith("retro_"): continue        # (a Retro package's name: retro_...)
    let (o, code) = try: execCmdEx("nimble path " & quoteShell(n)) except OSError: ("", 1)
    if code != 0: continue
    let f = packageDesigner(o.strip.splitLines[^1].strip)
    if f.len > 0 and f notin result: result.add f

proc designer(args: seq[string]): int =
  let src = designerSource()
  if src.len == 0: quit "retrokit: Retro Designer's sources are not here (nimble install retroui)"
  let nimVer = block:
    try: execCmdEx("nim --version")[0].splitLines[0] except OSError: ""
  var given, files: seq[string]
  for a in args:
    if a.startsWith("--package:") or a.startsWith("--package="): given.add a[10 .. ^1]
    elif a != "--rebuild": files.add a
  let packages = designerPackages(files, given)
  for p in packages: echo "retrokit: with the package's controls: ", p
  var h = hash(nimVer & src & packages.join("|"))
  for p in packages:
    for f in walkDirRec(p.parentDir.parentDir):
      if f.endsWith(".nim"):
        try: h = h !& hash(f) !& hash(getLastModificationTime(f).toUnixFloat)
        except OSError: discard
  for f in walkDirRec(src.parentDir.parentDir):    # (its sources and the toolkit's: a
    if f.endsWith(".nim"):                         #  changed file is built again)
      try: h = h !& hash(f) !& hash(getLastModificationTime(f).toUnixFloat)
      except OSError: discard
  let dir = getCacheDir("retroui") / ("designer-" & RetroVersion & "-" & $(!$h and 0xffffff))
  let exe = dir / ("retrodesigner" & ExeExt)
  let rebuild = "--rebuild" in args
  if rebuild or not fileExists(exe):
    # (Nim's parser, which it reads your files with: the compiler's sources)
    var nimSrc = compilerSources()
    if nimSrc.len == 0 and sourceRoots().len == 0:
      echo "retrokit: Retro Designer reads your files with Nim's own parser; this Nim has no"
      echo "          compiler sources, so the `compiler` package is installed (once):"
      echo "          nimble install -y compiler"
      try:
        let p = startProcess(findExe("nimble"), args = ["install", "-y", "compiler"],
                             options = {poParentStreams})
        discard p.waitForExit()
        p.close()
      except OSError: discard
      nimSrc = compilerSources()
    if nimSrc.len == 0:
      quit "retrokit: Retro Designer needs Nim's compiler sources (see above; docs/designer.md)"
    createDir(dir)
    echo "retrokit: building Retro Designer for this machine (once; a minute or two)..."
    var b = @["c", "-d:release", "-d:useMalloc", "--hints:off", "--warnings:off",
              "--path:" & nimSrc, "--path:" & src.parentDir.parentDir, "--nimcache:" & dir / "cache", "-o:" & exe]
    when defined(windows): b.add "--app:gui"
    if packages.len > 0: b.add "-d:retroDesignerPackages=" & packages.join("|")
    b.add src
    let p = startProcess(findExe("nim"), args = b, options = {poParentStreams})
    let code = p.waitForExit()
    p.close()
    if code != 0: quit "retrokit: Retro Designer did not build (see above)"
    removeDir(dir / "cache")
  let p = startProcess(exe, args = files, workingDir = getCurrentDir(), options = {poParentStreams})
  result = p.waitForExit()
  p.close()

# ---- package new: a Retro package to start from (docs/packages.md) ---------------------------------

const
  pkgNimble = """# A Retro package: Nim, and code of its own for the systems that need it (docs/packages.md of
# Retro Nim UI)
version       = "0.1.0"
author        = "AUTHOR"
description   = "NAME: a Retro package"
license       = "MIT"
srcDir        = "src"

requires "nim >= 2.0.0", "retroui >= 0.96.0"

task test, "the package's checks":
  exec "nim c -r --hints:off --path:src tests/test_NAME.nim"
"""
  pkgModule = """## NAME: a Retro package (docs/packages.md of Retro Nim UI). Import it and its controls are
## the app's -- its Java in the app's APK, its script in the app's page, nothing to set up.
##
## .. code-block:: nim
##   import retroui, NAME
##   app "Hello", 320, 120:
##     greetingLabel()

import retroui, retroui/glue

# (its folders beside this module: android/ -- classes.dex, made by android/build-dex.sh from
# its Java --, web/ -- the scripts put in the app's page)
retroGlue(android = "android", web = "web")

const glueClass = "JAVAPKG.Glue"
  ## (its Java's class; the page's script registers the same name)

var lastEvent* = ""
  ## What the package's code said last (`onGlue` below).

proc greeting*(): string =
  ## A greeting from the system's own code: Android's Java, the page's JavaScript; Nim's
  ## elsewhere.
  result = glueCall(glueClass, "hello", "Nim")
  if result.len == 0: result = "Hello from Nim"

proc greetingLabel*() =
  ## A control of the package: the greeting, as a label.
  label greeting()

onGlue("NAME", proc (event, data: string) =
  lastEvent = event & ": " & data)
"""
  pkgJava = """package JAVAPKG;

import android.app.Activity;
import android.os.Build;
import org.retro.RetroGlue;

/** NAME's Java: the app's Nim calls call(); what happens later is posted back with
 *  RetroGlue.post(channel, event, data) (any thread) and heard by onGlue. A view of its own
 *  goes over the app's window with RetroGlue.view(activity, key, view) and glueView(key, rect). */
public final class Glue {
  public static String call(Activity a, String what, String[] args) {
    if (what.equals("hello")) {
      RetroGlue.post("NAME", "greeted", args.length > 0 ? args[0] : "");
      return "Hello from Android " + Build.VERSION.RELEASE + " (" + Build.MODEL + ")";
    }
    return "";
  }
}
"""
  pkgBuildDex = """#!/bin/sh
# Makes classes.dex in this folder from its Java -- what `retroapk` puts in the APK of an app that
# imports the package. Run it after a change to the Java and keep the dex beside it (the
# package's users build no Java). Needs java and javac (11 or newer), curl and an android.jar
# (ANDROID_JAR, or the newest platform of the Android SDK in ANDROID_HOME). A library from
# Google's Maven -- an AAR -- goes in the same way: see retro_exoplayer's build-dex.sh.
set -e
here=$(cd "$(dirname "$0")" && pwd)
R8=${R8:-9.5.34}
jar=${ANDROID_JAR:-$(ls "${ANDROID_HOME:-$HOME/Android/Sdk}"/platforms/*/android.jar | sort -V | tail -1)}
[ -f "$jar" ] || { echo "no android.jar: set ANDROID_JAR"; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/stub/org/retro" "$work/stubc" "$work/classes" "$work/out"
curl -sfL -o "$work/r8.jar" "https://dl.google.com/android/maven2/com/android/tools/r8/$R8/r8-$R8.jar"
# (the kit's RetroGlue, compiled against only: every retro APK has it)
cat > "$work/stub/org/retro/RetroGlue.java" <<'JAVA'
package org.retro;
public final class RetroGlue {
  public static void post(String channel, String event, String data) {}
  public static void view(android.app.Activity a, String key, android.view.View v) {}
  public static void forget(android.app.Activity a, String key) {}
}
JAVA
javac -nowarn -source 8 -target 8 -bootclasspath "$jar" -d "$work/stubc" "$work/stub/org/retro/RetroGlue.java"
javac -nowarn -source 8 -target 8 -bootclasspath "$jar" -cp "$work/stubc" -d "$work/classes" "$here"/*.java
(cd "$work/classes" && jar cf "$work/glue.jar" .)
(cd "$work/stubc" && jar cf "$work/retroglue.jar" .)
java -cp "$work/r8.jar" com.android.tools.r8.D8 --release --min-api 24 --lib "$jar" \
  --classpath "$work/retroglue.jar" --output "$work/out" "$work/glue.jar"
cp "$work/out/classes.dex" "$here/classes.dex"
echo "wrote $here/classes.dex"
"""
  pkgJs = """// NAME's script, put in the page of an app that imports the package (before the app
// starts): what the app's glueCall("JAVAPKG.Glue", what, ...) calls, by `what`; what it posts
// is heard by onGlue; Retro.glue.view(key, element) gives an element glueView shows.
Retro.glue.register("JAVAPKG.Glue", {
  hello(name) {
    Retro.glue.post("NAME", "greeted", name);
    return "Hello from the page (" + navigator.language + ")";
  },
});
"""
  pkgDesigner = """## NAME in Retro Designer: its controls, which `retrokit designer` builds into the designer
## when the app imports the package (docs/packages.md).

import std/tables
import retrodesigner/[registry, values]
import ../NAME

proc callGreetingLabel(a: var Args): Value =
  greetingLabel()
  Value()

packageControls.add proc () =
  controls["greetingLabel"] = Control(name: "greetingLabel", module: "NAME",
    doc: "A greeting from the system's own code, as a label.",
    overloads: @[Overload(params: @[], call: callGreetingLabel)])
  widgetBox.add Example(name: "greetingLabel", title: "Greeting (NAME)",
    about: "The package's control.", part: "Packages", w: 240, h: 40,
    code: "greetingLabel()", decls: "", imports: @["NAME"])
"""
  pkgTest = """import NAME

doAssert greeting().len > 0
echo "NAME: ", greeting()
"""
  pkgReadme = """# NAME

A Retro package for [Retro Nim UI](https://github.com/foxoman/retroui) apps
(docs/packages.md there): `import NAME` and its controls are the app's, its Java in the app's
APK and its script in the app's page, nothing to set up.

```nim
import retroui, NAME
app "Hello", 320, 120:
  greetingLabel()
```

- `src/NAME.nim` -- the module: `retroGlue(android = "android", web = "web")` names its folders.
- `src/android/` -- its Java (`Glue.java`); `build-dex.sh` makes `classes.dex`, which is kept
  in the package.
- `src/web/` -- its scripts, put in the page.
- `src/NAME/designer.nim` -- its controls in Retro Designer.
- `nimble test` -- its checks.
"""

proc packageNew(args: seq[string]): int =
  ## `retrokit package new NAME [--dir:DIR]`: a Retro package's folder, ready to grow.
  var name, dir = ""
  for a in args:
    if a.startsWith("--dir:") or a.startsWith("--dir="): dir = a[6 .. ^1]
    elif not a.startsWith("-") and name.len == 0: name = a
  if name.len == 0 or not name.validIdentifier:
    echo "retrokit package new NAME: NAME is a Nim module's name (retro_maps, retro_charts...)"
    return 1
  let root = (if dir.len > 0: dir else: getCurrentDir()) / name
  if dirExists(root):
    echo "retrokit: ", root, " is there already"
    return 1
  let javaPkg = "org.retro." & name.toLowerAscii.replace("_", "")
  proc put(rel, text: string) =
    createDir((root / rel).parentDir)
    writeFile(root / rel, text.multiReplace(("JAVAPKG", javaPkg), ("NAME", name),
                                            ("AUTHOR", getEnv("USER", "you"))))
  put(name & ".nimble", pkgNimble)
  put("src" / name & ".nim", pkgModule)
  put("src" / "android" / "Glue.java", pkgJava)
  put("src" / "android" / "build-dex.sh", pkgBuildDex)
  put("src" / "web" / name & ".js", pkgJs)
  put("src" / name / "designer.nim", pkgDesigner)
  put("tests" / "test_" & name & ".nim", pkgTest)
  put("README.md", pkgReadme)
  try: setFilePermissions(root / "src" / "android" / "build-dex.sh",
                          {fpUserRead, fpUserWrite, fpUserExec, fpGroupRead, fpGroupExec,
                           fpOthersRead, fpOthersExec})
  except OSError: discard
  echo "retrokit: a Retro package in ", root
  echo "  its Java: sh ", root / "src" / "android" / "build-dex.sh", " (once, and after a change)"
  echo "  its checks: cd ", root, " && nimble test"
  echo "  in an app: nimble install (or --path:", root / "src", "), then import ", name

proc runOptions(args: openArray[string]): seq[string] =
  ## `run`'s own options, put in the environment the app starts with; what
  ## is left goes to the compiler.
  for a in args:
    let (key, value) =
      if a.startsWith("--") and (':' in a or '=' in a):
        let i = a.find({':', '='})
        (a[2 ..< i], a[i + 1 .. ^1])
      else: (a.strip(chars = {'-'}), "")
    case key
    of "window", "w": putEnv("RETRO_WINDOW", "1")
    of "scale":
      try: putEnv("RETRO_SCALE", $clamp(parseInt(value.strip(chars = {'%'})), 50, 300))
      except ValueError: quit "retrokit: --scale wants a percent, like --scale:150"
    of "size":
      if 'x' notin value: quit "retrokit: --size wants a width and a height, like --size:420x840"
      putEnv("RETRO_SIZE", value)
    of "theme": putEnv("RETRO_THEME", value)
    of "touch": putEnv("RETRO_TOUCH", "1")
    of "controls":
      if value.toLowerAscii notin ["touch", "desktop", "auto"]:
        quit "retrokit: --controls wants touch, desktop or auto"
      putEnv("RETRO_CONTROLS", value)
    of "watch": watching = true
    of "hot":
      watching = true
      hotWanted = true
    of "live":
      putEnv("RETRO_WINDOW", "1")
      watching = true
    else: result.add a

proc driveCmd(args: seq[string]): int =
  ## `retrokit drive PORT COMMAND...`: one command (or one a line from
  ## stdin, `-`), its answer printed: a node or the tree as lines, or the
  ## JSON with --json.
  if args.len < 2:
    echo usage
    return 2
  let port = try: parseInt(args[0]) except ValueError: -1
  if port notin 1 .. 65535:
    echo "retrokit: not a port: ", args[0]
    return 2
  let raw = "--json" in args
  let words = args[1 .. ^1].filterIt(it != "--json")
  var app: DriveClient
  try: app = driveConnect(port, timeoutMs = 5000, probe = true)   # (through adb forward too)
  except DriveError as e:
    echo "retrokit: ", e.msg
    return 1
  defer: app.close()
  proc one(w: seq[string]): int =
    var req: JsonNode
    try: req = request(w)
    except CatchableError as e:
      echo "retrokit: ", e.msg
      return 2
    # (a picture is written here, not where the app runs: an app on a phone)
    var shotFile = ""
    if req{"cmd"}.getStr in ["shot", "report", "memory"] and req.hasKey("file"):
      shotFile = req["file"].getStr
      req.delete("file")
    var r: JsonNode
    try: r = app.ask(req, timeoutMs = 60000)
    except DriveError as e:
      echo "retrokit: ", e.msg
      return 1
    if shotFile.len > 0 and r{"ok"}.getBool:
      try:
        if r.hasKey("png"):
          writeFile(shotFile, base64.decode(r{"png"}.getStr))
          r.delete("png")
          echo shotFile, ": ", r{"w"}.getInt, " x ", r{"h"}.getInt
        else:
          # (0.99.61: a report, the memory)
          writeFile(shotFile, r{"text"}.getStr)
          r.delete("text")
          echo shotFile
      except CatchableError as e:
        echo "retrokit: ", shotFile, ": ", e.msg
        return 1
    if raw: echo r
    elif not r{"ok"}.getBool: echo "retrokit: ", r{"error"}.getStr
    elif r.hasKey("nodes"):
      var depth = newSeq[int]()
      for n in r{"nodes"}.getElems:
        let p = n{"parent"}.getInt(-1)
        depth.add(if p >= 0 and p < depth.len: depth[p] + 1 else: 0)
        echo repeat("  ", depth[^1]), describe(n)
    elif r.hasKey("node"): echo describe(r["node"])
    elif r.hasKey("text"): echo r["text"].getStr.strip(leading = false)
    elif r.hasKey("most"):
      echo r["frames"].getInt, " frames: ", r["ms"].getFloat, " ms each in the mean, ", r["most"].getFloat, " the longest, ",
           r["changed"].getInt, " showed something new", (if r.hasKey("allocs"): ", " & $r["allocs"].getInt & " allocations at rest" else: "")
    elif r.hasKey("title"):
      echo "\"", r["title"].getStr, "\" ", r["w"].getInt, " x ", r["h"].getInt,
           " (zoom ", r["zoom"].getInt, (if r["rtl"].getBool: ", right to left" else: ""),
           "), ", r["frames"].getInt, " frames"
      if r.hasKey("focused"): echo "focused: ", describe(r["focused"])
    if r{"ok"}.getBool: 0 else: 1
  if words == @["-"]:
    for line in stdin.lines:
      let l = line.strip
      if l.len == 0 or l.startsWith("#"): continue
      let w = if l.startsWith("{"): @[l] else: parseCmdLine(l)
      let code = one(w)
      if code != 0: return code
    0
  else: one(words)

proc appFirst*(args: seq[string]): seq[string] =
  ## (0.99.47) `retrokit small --lean app.nim`: the app right after the command, wherever it was
  ## written, as `retrokit small app.nim --lean`.
  result = args
  if args.len > 2 and args[1].startsWith("-"):
    for i in 2 .. args.high:
      if args[i].endsWith(".nim") and not args[i].startsWith("-"):
        result.delete(i)
        result.insert(args[i], 1)
        return

proc main() =
  let args = appFirst(commandLineParams())
  if args.len == 0 or args[0] in ["-h", "--help", "help"]:
    echo usage
    return
  case args[0]
  of "new":
    var name, kind = ""
    kind = "hello"
    for a in args[1 .. ^1]:
      if a.startsWith("--kind:"): kind = a[7 .. ^1]
      elif name.len == 0: name = a
    newApp(name, kind)
  of "doctor": doctor()
  of "strings": quit stringsCmd(args[1 .. ^1])
  of "spell": quit spellCmd(args[1 .. ^1])
  of "web":
    var app = ""
    let o = parseWebOptions(args[1 .. ^1], app)
    if app.len == 0: quit usage
    quit buildWeb(app, o)
  of "run":
    # (the file may come before or after the options)
    if "--web" in args:
      var app = ""
      let o = parseWebOptions(args[1 .. ^1].filterIt(it notin ["--watch", "--live"]), app)
      if app.len == 0: quit usage
      quit runWeb(app, o, "--watch" in args or "--live" in args)
    let rest = runOptions(args[1 .. ^1].filterIt(it != "--android"))
    let app = rest.filterIt(it.endsWith(".nim"))
    if app.len == 0: quit usage
    if not fileExists(app[0]): quit "retrokit: no file " & app[0]
    if "--android" in args: quit androidRun(app[0], rest.filterIt(it != app[0]), watching)
    when defined(linux) or defined(bsd):
      if hotWanted: quit hotRun(app[0], rest.filterIt(it != app[0]))
    if watching: quit watchRun(app[0], rest.filterIt(it != app[0]))
    quit build(app[0], rest.filterIt(it != app[0]), true)
  of "check":
    if args.len < 2: quit usage
    quit checkCmd(args[1], args[2 .. ^1])
  of "tiny":
    if args.len < 2 or not fileExists(args[1]): quit usage
    var looks = ""
    var why = false
    var gpu = tgNone
    var rest: seq[string]
    for a in args[2 .. ^1]:
      if a.startsWith("--looks:") or a.startsWith("--look:"): looks = a[a.find(':') + 1 .. ^1]
      elif a == "--gpu": gpu = tgOwn
      elif a == "--gpu:all": gpu = tgAll
      elif a.startsWith("--gpu:"): quit "retrokit: tiny --gpu (the system's own), or --gpu:all (OpenGL too)"
      elif a == "--why": why = true
      else: rest.add a
    let flags = tinyFlags(args[1], looks, gpu)
    if why: quit whyBuild(args[1], flags & rest)
    let code = build(args[1], flags & rest, false)
    let exe = args[1].changeFileExt(ExeExt)
    if code == 0 and fileExists(exe):
      echo exe, ": ", getFileSize(exe) div 1024, " KB"
      for n in tinyNotes(args[1], looks, gpu): echo "  ", n
    quit code
  of "small":
    if args.len < 2: quit usage
    var flags = @["--opt:size", "-d:lto", "--passL:-s"]
    when defined(linux) or defined(bsd):
      # (0.99.47: what is never called left out in every small build, not a lean one's alone)
      flags.add ["--passC:-ffunction-sections", "--passC:-fdata-sections", "--passL:-Wl,--gc-sections"]
      # (0.99.57: nothing of the kit unwinds the stack: the tables for it are 5 % of the program. Android's own
      # crash reports read them, Termux's programs there too)
      if not existsEnv("TERMUX_VERSION"): flags.add noUnwindFlags
    var rest: seq[string]
    var why = false
    for a in args[2 .. ^1]:
      if a == "--lean":
        # (0.99.44: the least -- no Vulkan, no fonts carried (the system's), on Linux the X11
        # driver alone and what is never called left out: a first app 2.3 MB, not 4.4)
        flags.add ["-d:useOpenGl", "-d:retroFonts=none", "-d:retroLean"]   # (0.99.45: no inspector,
                                                                            # no script driver)
        when defined(linux):
          flags.add "-d:x11"
      elif a == "--why": why = true
      else: rest.add a
    if why: quit whyBuild(args[1], flags & rest)
    let code = build(args[1], flags & rest, false)
    let exe = args[1].changeFileExt(ExeExt)
    if code == 0 and fileExists(exe):
      echo exe, ": ", getFileSize(exe) div 1024, " KB"
    quit code
  of "fast":
    if args.len < 2: quit usage
    quit fastBuild(args[1], args[2 .. ^1])
  of "play":
    quit player(args[1 .. ^1])
  of "designer":
    quit designer(args[1 .. ^1])
  of "package":
    if args.len < 2 or args[1] != "new": quit "retrokit package new NAME [--dir:DIR]"
    quit packageNew(args[2 .. ^1])
  of "apk", "aab":
    let tool = findExe("retroapk")
    if tool.len == 0: quit "retrokit: retroapk is not installed (nimble install retroui)"
    let more = if args[0] == "aab": @["--aab"] else: @[]
    let p = startProcess(tool, args = args[1 .. ^1] & more, options = {poParentStreams})
    let code = p.waitForExit()
    p.close()
    quit code
  of "sign": quit signCmd(args[1 .. ^1])
  of "msix": quit msixCmd(args[1 .. ^1])
  of "mac": quit macCmd(args[1 .. ^1])
  of "linux": quit linuxCmd(args[1 .. ^1])
  of "ipa": quit ipaCmd(args[1 .. ^1])
  of "model": quit modelCmd(args[1 .. ^1])
  of "update-key": quit updateKeyCmd(args[1 .. ^1])
  of "update-sign": quit updateSignCmd(args[1 .. ^1])
  of "drive": quit driveCmd(args[1 .. ^1])
  of "mcp":
    let port = if args.len >= 2: (try: parseInt(args[1]) except ValueError: -1) else: -1
    if port notin 1 .. 65535: quit usage
    quit serveMcp(port)
  of "symbolize":
    if args.len < 2 or not fileExists(args[1]): quit usage
    var syms = if args.len >= 3: args[2] else: ""
    if syms.len == 0:
      for d in walkDirs("*-symbols") : syms = d
      for d in walkDirs("build" / "*-symbols"): (if syms.len == 0: syms = d)
    if syms.len == 0: quit "retrokit: no APP-symbols folder here; give it after the report"
    echo symbolizeReport(readFile(args[1]), syms)
  else:
    quit usage

when isMainModule: main()
