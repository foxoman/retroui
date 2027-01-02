## retrokit's store commands: what an app is shipped in, made and signed
## in Nim (retroui/sign, retroui/msix, retroui/macapp), on any system.
##
##   retrokit sign PROGRAM.exe     Windows' Authenticode signature
##   retrokit msix PROGRAM.exe     an MSIX for the Microsoft Store (signed)
##   retrokit mac PROGRAM          a macOS .app (signed ad hoc, or with your
##                                 Developer ID, notarized and stapled on a Mac)
##   retrokit ipa APP.app          an iOS .ipa for TestFlight and the App Store
##   retrokit aab APP.nim          an Android App Bundle (retroapk --aab)
##   retrokit model FILE           a 3D model (.blend, .gltf, .obj, .stl) as the .glb
##                                 an app carries, with its parts and clips listed
##   retrokit update-key           a key for updates inside apps (retroui/update)
##   retrokit update-sign FILE     update.json signed with it (FILE.sig)

import std/[os, osproc, strutils, algorithm, hashes]
import std/json
from retroui/appicon import iconPng
import retroui/[sign, msix, macapp, applewhy, rsa, http, view3d, gltf, update, sha2, linuxpkg, opentypes, elfneeds, appimage]

proc die(msg: string) {.noreturn.} =
  stderr.writeLine "retrokit: " & msg
  quit 1

proc options(args: openArray[string]): tuple[files: seq[string]; opts: seq[(string, string)]] =
  for a in args:
    if a.startsWith("-"):
      let s = a.strip(trailing = false, chars = {'-'})
      let i = s.find({':', '='})
      if i < 0: result.opts.add (s.toLowerAscii.replace("-", ""), "")
      else: result.opts.add (s[0 ..< i].toLowerAscii.replace("-", ""), s[i + 1 .. ^1])
    else: result.files.add a

proc opt(o: seq[(string, string)]; names: varargs[string]; default = ""): string =
  result = default
  for (k, v) in o:
    if k in names: result = v

proc has(o: seq[(string, string)]; names: varargs[string]): bool =
  for (k, _) in o:
    if k in names: return true

proc all(o: seq[(string, string)]; name: string): seq[string] =
  for (k, v) in o:
    if k == name: result.add v

proc bytesOf(s: string): seq[byte] =
  result = newSeq[byte](s.len)
  if s.len > 0: copyMem(addr result[0], unsafeAddr s[0], s.len)

proc keyAndCert(o: seq[(string, string)]; testDir, testSubject: string):
    tuple[key: RsaKey; cert: seq[byte]; chain: seq[seq[byte]]] =
  ## --key and --cert (PEM; the cert's file may hold its chain too), and
  ## --chain; none: a test key made once in `testDir`.
  let keyPath = o.opt("key")
  let certPath = o.opt("cert")
  if keyPath.len == 0 and certPath.len == 0:
    let (k, c) = devKey(testDir, testSubject)
    echo "Signing with a test certificate (", certSubject(c), ", in ", testDir,
         "); for people to trust it, give yours: --key:KEY.pem --cert:CERT.pem"
    return (k, c, @[])
  if keyPath.len == 0 or certPath.len == 0: die "--key and --cert go together"
  try:
    result.key = readRsaKey(readFile(keyPath))
    let certs = readCerts(readFile(certPath))
    if certs.len == 0: die "no certificate in " & certPath
    result.cert = certs[0]
    result.chain = certs[1 .. ^1]
    for c in o.all("chain"): result.chain.add readCerts(readFile(c))
  except IOError as e: die e.msg
  except RsaError as e: die "the key " & keyPath & ": " & e.msg
  except SignError as e: die e.msg

proc stamper(o: seq[(string, string)]): Timestamper =
  ## --timestamp:URL (or $RETRO_TIMESTAMP): the time-stamping authority to
  ## ask (http://timestamp.digicert.com, http://timestamp.sectigo.com,
  ## your certificate's seller's)
  let url = o.opt("timestamp", "tsa", default = getEnv("RETRO_TIMESTAMP"))
  if url.len == 0: return nil
  result = proc (query: seq[byte]): seq[byte] =
    var body = newString(query.len)
    if query.len > 0: copyMem(addr body[0], unsafeAddr query[0], query.len)
    let r = httpRequest("POST", url, [("Content-Type", "application/timestamp-query")], body,
                        timeoutSec = 30)
    if r.status != 200:
      raise newException(SignError, "the time-stamping authority " & url & " answered " &
                         (if r.status == 0: r.error else: $r.status))
    bytesOf(r.body)

proc winKeys(): string = getEnv("RETRO_KEYS", getHomeDir() / ".retro") / "windows"
proc macKeys(): string = getEnv("RETRO_KEYS", getHomeDir() / ".retro") / "mac"

# ---- Windows ---------------------------------------------------------------------------------

proc signCmd*(args: seq[string]): int =
  let (files, o) = options(args)
  if files.len != 1 or o.has("help", "h"):
    echo """retrokit sign PROGRAM.exe [options]   Windows' Authenticode signature (SHA-256)
  --key:KEY.pem --cert:CERT.pem  your code signing key and certificate (PEM;
                     from a .pfx: openssl pkcs12 -in my.pfx -nocerts -nodes -out key.pem,
                     openssl pkcs12 -in my.pfx -clcerts -nokeys -out cert.pem); none: a
                     test certificate made once in ~/.retro/windows
  --chain:CA.pem     the authority's certificates that come with yours
  --name:TEXT        what Windows shows as the program's name when it asks
  --url:URL          the app's site, shown with it
  --timestamp:URL    stamped with the time by this authority (e.g.
                     http://timestamp.digicert.com; or $RETRO_TIMESTAMP): the
                     signature stays good after the certificate expires
  -o:FILE            write the signed program there (default: in place)"""
    return (if o.has("help", "h"): 0 else: 1)
  let path = files[0]
  if not fileExists(path): die "no such file: " & path
  let (key, cert, chain) = keyAndCert(o, winKeys(), "CN=Retro Nim UI test")
  let name = o.opt("name", default = path.splitFile.name)
  try:
    let signed = authenticodeSign(readFile(path), key, cert, name, o.opt("url"), chain, stamper(o))
    let output = o.opt("o", "out", "output", default = path)
    writeFile(output, signed)
    echo "Signed ", output, " (", certSubject(cert), ")"
  except SignError as e: die path & ": " & e.msg
  except IOError as e: die e.msg

proc peArch(pe: string): string =
  if pe.len < 0x40 or pe[0 .. 1] != "MZ": return "x64"
  let at = int(uint8(pe[0x3C])) or (int(uint8(pe[0x3D])) shl 8) or (int(uint8(pe[0x3E])) shl 16)
  if at + 6 > pe.len: return "x64"
  case int(uint8(pe[at + 4])) or (int(uint8(pe[at + 5])) shl 8)
  of 0xAA64: "arm64"
  of 0x14C: "x86"
  else: "x64"

proc fourPart(v: string): string =
  var parts = v.split('.')
  while parts.len < 4: parts.add "0"
  parts[0 .. 3].join(".")

proc cnOf(subject: string): string =
  for part in subject.split(", "):
    if part.startsWith("CN="): return part[3 .. ^1].strip(chars = {'"'})
  subject

proc opensOf(o: seq[(string, string)]; id: string): seq[OpenKind] =
  ## (`--opens:TYPES`)
  try: openKinds(o.opt("opens"), id) except ValueError as e: die "--opens: " & e.msg

proc filesUnder(dir: string): seq[(string, string)] =
  ## (`--files:DIR`: each file's path in it and its bytes, in one order whatever the disk's)
  if dir.len == 0: return
  if not dirExists(dir): die "no folder " & dir
  for f in walkDirRec(dir, relative = true): result.add (f.replace('\\', '/'), readFile(dir / f))
  result.sort(proc (a, b: (string, string)): int = cmp(a[0], b[0]))

proc msixCmd*(args: seq[string]): int =
  let (files, o) = options(args)
  if files.len != 1 or o.has("help", "h"):
    echo """retrokit msix PROGRAM.exe [options]   an MSIX for the Microsoft Store, signed
  --name:Company.App   the package's name (Partner Center gives it; default
                       Retro.<program>)
  --display:TEXT       the app's name in Start (default: the program's name)
  --publisher-name:T   the publisher's name people see (default: the
                       certificate's CN); the publisher is the certificate's
                       subject itself
  --version:1.2.0.0    the version (four numbers; default 1.0.0.0)
  --description:TEXT   one line about the app
  --icon:FILE.png      the icon (square, 256 px or more; default: the 3.1 window)
  --files:DIR          the files the program needs (beside it in the package)
  --capability:NAME    internetClient, webcam, microphone... (repeatable)
  --opens:TYPES        the kinds of file it opens (0.99.59): application/pdf,
                       image/*, .rnote -- in "Open with"; they come as
                       retroui/shell's openedFiles()
  --min-windows:V      lowest Windows (default 10.0.17763.0)
  --key, --cert, --chain, --timestamp  as for `retrokit sign` (the program
                       inside is signed with them too; --no-exe-sign leaves it)
  --unsigned           the package without its signature (to sign elsewhere:
                       signtool, a signing service; the program inside is
                       still signed unless --no-exe-sign)
  -o:FILE.msix         output (default: <program>.msix beside it)
To install a package signed with a test certificate yourself: put the
certificate (~/.retro/windows/dev-cert.der) in the local machine's
"Trusted People", then open the .msix (or Add-AppxPackage FILE.msix)."""
    return (if o.has("help", "h"): 0 else: 1)
  let path = files[0]
  if not fileExists(path): die "no such file: " & path
  let base = path.splitFile.name
  let (key, cert, chain) = keyAndCert(o, winKeys(), "CN=Retro Nim UI test")
  let subject = try: certSubject(cert) except SignError as e: die e.msg
  var exe = readFile(path)
  if not o.has("noexesign"):
    try: exe = authenticodeSign(exe, key, cert, o.opt("display", default = base), "", chain, stamper(o))
    except SignError as e: die path & ": " & e.msg
  var clean = ""
  for c in base:
    if c.isAlphaNumeric: clean.add c
  if clean.len == 0: clean = "App"
  var a = MsixApp(name: o.opt("name", default = "Retro." & clean.capitalizeAscii),
                  publisher: subject,
                  version: fourPart(o.opt("version", default = "1.0.0.0")),
                  arch: o.opt("arch", default = peArch(exe)),
                  displayName: o.opt("display", default = base.capitalizeAscii),
                  publisherName: o.opt("publishername", default = cnOf(subject)),
                  description: o.opt("description"),
                  exe: path.extractFilename,
                  minWindows: o.opt("minwindows"),
                  capabilities: o.all("capability"))
  a.opens = opensOf(o, a.name)
  let icon = o.opt("icon")
  if icon.len > 0:
    try: a.icon = readFile(icon)
    except IOError: die "cannot read the icon " & icon
  a.files.add (a.exe, exe)
  a.files.add filesUnder(o.opt("files"))
  let output = o.opt("o", "out", "output", default = path.changeFileExt("msix"))
  try:
    writeFile(output, if o.has("unsigned"): buildUnsignedMsix(a)
                      else: buildMsix(a, key, cert, chain, stamper(o)))
  except MsixError as e: die e.msg
  except SignError as e: die e.msg
  echo "Built ", output, " (", getFileSize(output) div 1024, " KB, ", a.name, " ", a.version, " ",
       a.arch, ", publisher ", subject, ")"

# ---- macOS and iOS -------------------------------------------------------------------------

proc run(cmd: openArray[string]; what: string) =
  echo "+ ", quoteShellCommand(cmd)
  let p = startProcess(cmd[0], args = cmd[1 .. ^1], options = {poParentStreams, poUsePath})
  let code = p.waitForExit()
  p.close()
  if code != 0: die what & " failed (exit code " & $code & ")"

const ZigCc = staticRead("retroui/zigcc.sh")

proc buildCache(tool, source: string): string =
  ## (where `source` is built: a folder of the user's cache, its own)
  getCacheDir(tool) / (source.splitFile.name & "-" & toHex(hash(source.absolutePath), 8).toLowerAscii)

proc builtForOlder(source, program, arch: string; o: seq[(string, string)]) =
  ## (0.99.62: the app built by zig's clang for glibc 2.31 and any x86-64 or ARM64: what this computer's own compiler makes
  ## runs on systems as new as it alone)
  when defined(windows): die "a Linux program is built on Linux, macOS or in WSL; or give the program"
  else:
    if getEnv("RETRO_ZIG").len == 0 and findExe("zig").len == 0 and
       execCmdEx("python3 -m ziglang version").exitCode != 0:
      die "building for older systems takes zig's clang: pip install ziglang (or zig on the PATH, or RETRO_ZIG its path)"
    let dir = getCacheDir("retro-zig")
    createDir(dir)
    let cc = dir / "zigcc.sh"
    writeFile(cc, ZigCc)
    setFilePermissions(cc, {fpUserRead, fpUserWrite, fpUserExec})
    putEnv("RETRO_ZIG_TARGET", arch & "-linux-gnu." & getEnv("RETRO_GLIBC", "2.31"))
    createDir(program.parentDir)
    var cmd = @["nim", "c", "-d:release", "-d:lto_incremental", "--os:linux",
                "--cpu:" & (if arch == "aarch64": "arm64" else: "amd64"), "--cc:clang", "--clang.exe:" & cc,
                "--clang.linkerexe:" & cc, "--passL:-s", "--hints:off",
                "--nimcache:" & program.parentDir / ("nimcache-" & arch), "-o:" & program]
    for (k, v) in o:
      if k in ["d", "define", "p", "path", "mm", "opt"]: cmd.add (if k.len == 1: "-" else: "--") & k & ":" & v
    run(cmd & source, "building for Linux")

proc linuxCmd*(args: seq[string]): int =
  let (files, o) = options(args)
  if files.len != 1 or o.has("help", "h"):
    echo """retrokit linux PROGRAM [options]   Linux packages of an app, made here
  PROGRAM            the app built for Linux (or its AppImage); APP.nim: built
                     here first (0.99.62), by zig's clang (pip install ziglang)
                     for glibc 2.31 (RETRO_GLIBC) and every x86-64 processor;
                     its -d:, --path:, --mm: and --opt: go to Nim
  --appimage         an AppImage too (0.99.62): one file that runs anywhere
                     (appimagetool is fetched once, into ~/.cache)
  --name:TEXT        its name in menus (default: the program's)
  --id:NAME          its command and package name (default: the program's)
  --version:X.Y      the version (default 1.0)
  --summary:TEXT     one line about it
  --icon:FILE.png    its icon (256 px)
  --maintainer:TEXT  "Name <mail@example.com>"
  --license:NAME     MIT, GPL-3.0... ; --url:ADDRESS its home page
  --categories:TEXT  the menu's ("Utility;", "Graphics;", "Network;")
  --depends:A,B      Debian packages it needs (libwebkit2gtk-4.1-0...)
  --arch:NAME        x86_64 or aarch64 (default: the program's; APP.nim is
                     built for it)
  --files:DIR        the files the app brings (0.99.59): in /usr/share/ID/files,
                     found by retroui/mapfile's mapAsset
  --opens:TYPES      the kinds of file it opens (0.99.59): application/pdf,
                     image/*, .rnote -- in "Open With"; they come as
                     retroui/shell's openedFiles()
  -o:DIR             where (default: build/linux beside the program)
Writes the .deb, the .rpm, a .tar.gz with install.sh (the app for the user
alone, no administrator: its updates can replace it; --uninstall takes it
away) and Arch's PKGBUILD. It says where the program does not start: a
processor or a glibc newer than many computers have."""
    return (if o.has("help", "h"): 0 else: 1)
  var program = files[0]
  if not fileExists(program): die "no such file: " & program
  let base = program.splitFile.name
  let outDir = o.opt("o", "out", "output", default = program.parentDir / "build" / "linux")
  let source = program.endsWith(".nim")
  if source:
    let arch = o.opt("arch", default = if hostCPU == "arm64": "aarch64" else: "x86_64")
    if arch notin ["x86_64", "aarch64"]: die "no such machine: " & arch & " (x86_64, aarch64)"
    # (0.99.63, from Jamra: what Nim and clang leave behind in a cache of the app's own, not beside the packages)
    program = buildCache("retro-linux", files[0]) / arch / base
    builtForOlder(files[0], program, arch, o)
  let needs = elfNeeds(readFile(program))
  if not needs.ok: die program & " is not a Linux program (ELF)"
  var clean = ""
  for c in base.toLowerAscii:
    if c in {'a'..'z', '0'..'9', '-'}: clean.add c
  let icon = o.opt("icon")
  if icon.len > 0 and not fileExists(icon): die "no such icon: " & icon
  var a = LinuxApp(id: o.opt("id", default = if clean.len > 0: clean else: "app"),
    name: o.opt("name", default = base.capitalizeAscii), version: o.opt("version", default = "1.0"),
    summary: o.opt("summary", default = "An app made with Retro Nim UI"),
    maintainer: o.opt("maintainer"), license: o.opt("license"), url: o.opt("url"),
    categories: o.opt("categories", default = "Utility;"),
    depends: (let d = o.opt("depends"); if d.len > 0: d.split(',') else: @[]),
    arch: o.opt("arch"), program: program, icon: icon)
  a.opens = opensOf(o, a.id)
  a.files = filesUnder(o.opt("files"))
  for p in makeLinuxPackages(a, outDir): echo "made: ", p
  if o.has("appimage"):
    if icon.len == 0:
      # (an AppImage has an icon: the kit's own window)
      a.icon = outDir / a.id & "-icon.png"
      writeFile(a.icon, iconPng(256))
    try: echo "made: ", makeAppImage(a, outDir / (a.name.replace(" ", "") & "-" & a.version & "-" & needs.arch & ".AppImage"))
    except ValueError, OSError, IOError: die getCurrentExceptionMsg()
    if icon.len == 0: removeFile(a.icon)
  let hard = hardToRun(needs)
  for line in hard:
    stderr.writeLine "WARNING: ", base, ": ", line
    if getEnv("GITHUB_ACTIONS") == "true": echo "::warning title=", base, " will not start everywhere::", line
  if hard.len > 0 and not source:
    stderr.writeLine "  This computer's own compiler made it so. For older ones too: retrokit linux ", base,
                     ".nim (zig's clang, glibc 2.31; pip install ziglang)"
  0

proc macCmd*(args: seq[string]): int =
  let (files, o) = options(args)
  if files.len != 1 or o.has("help", "h"):
    echo """retrokit mac PROGRAM [options]   a macOS app (.app), signed, and zipped
  PROGRAM            the app built for macOS (one architecture or universal;
                     lipo -create puts two together); on a Mac, APP.nim is
                     built here (--universal: for Apple silicon and Intel)
  --name:TEXT        the app's name (default: the program's)
  --id:BUNDLE_ID     org.me.myapp (default org.retro.<program>)
  --version:X.Y      the version (default 1.0); --build:N its build number
  --icon:FILE.png    the icon (1024 px is best; default: the 3.1 window)
  --min-macos:V      lowest macOS (default 11.0)
  --files:DIR        files for Contents/Resources
  --opens:TYPES      the kinds of file it opens (0.99.59): application/pdf,
                     image/*, .rnote -- in the Finder's "Open With"; they
                     come as retroui/shell's openedFiles()
  --sign:IDENTITY    on a Mac: codesign with your "Developer ID Application:
                     ..." (the hardened runtime, a secure timestamp);
                     without it: signed ad hoc, here, on any system
  --usage:"KIND=WORDS; ..."   why it asks for the camera, microphone, place,
                     contacts, calendar, photos, bluetooth, in your words
  --entitlements:F   the entitlements to sign with (with --sign)
  --notarize:PROFILE on a Mac: send it to Apple (xcrun notarytool, the
                     keychain profile made by `xcrun notarytool
                     store-credentials PROFILE`), wait, staple the ticket
  -o:DIR             where (default: build/mac beside the program)"""
    return (if o.has("help", "h"): 0 else: 1)
  var program = files[0]
  if not fileExists(program): die "no such file: " & program
  let base = program.splitFile.name
  let name = o.opt("name", default = base.capitalizeAscii)
  var clean = ""
  for c in base.toLowerAscii:
    if c in {'a'..'z', '0'..'9'}: clean.add c
  let id = o.opt("id", default = "org.retro." & (if clean.len > 0: clean else: "app"))
  let outDir = o.opt("o", "out", "output", default = program.parentDir / "build" / "mac")
  createDir(outDir)
  if program.endsWith(".nim"):
    when not defined(macosx):
      die "a macOS program is built on a Mac (Xcode's SDK); build it there, or give the program"
    else:
      let work = buildCache("retro-mac", program)
      createDir(work)
      var built: seq[string]
      let cpus = if o.has("universal"): @["arm64", "amd64"] else: @[hostCPU]
      for cpu in cpus:
        let exe = work / base & "-" & cpu
        let arch = if cpu == "amd64": "x86_64" else: "arm64"
        run(["nim", "c", "-d:release", "--hints:off", "--cpu:" & cpu,
             "--passC:-arch " & arch, "--passL:-arch " & arch,
             "--nimcache:" & work / "nimcache-" & cpu, "-o:" & exe, program], "building for " & arch)
        built.add exe
      if built.len > 1:
        run(@["lipo", "-create"] & built & @["-output", work / base], "lipo")
        program = work / base
      else: program = built[0]
  let extra = filesUnder(o.opt("files"))
  let (why, wrong) = appleWhy(o.opt("usage"))
  if wrong.len > 0: die "--usage: no such thing asked for: " & wrong & " (camera, microphone, place...)"
  let app = try:
      writeMacApp(outDir, program, name, id, o.opt("version", default = "1.0"), o.opt("icon"),
                  o.opt("build"), o.opt("minmacos", default = "11.0"), extra, why, opensOf(o, id.split('.')[^1]))
    except MacError as e: die e.msg
    except IOError, OSError: die getCurrentExceptionMsg()
  let identity = o.opt("sign")
  if identity.len > 0:
    when not defined(macosx): die "--sign is codesign's, on a Mac (without it: signed ad hoc here)"
    else:
      var cmd = @["codesign", "--force", "--options", "runtime", "--timestamp", "--sign", identity]
      let ent = o.opt("entitlements")
      if ent.len > 0: cmd.add @["--entitlements", ent]
      cmd.add app
      run(cmd, "codesign")
      run(["codesign", "--verify", "--strict", "--verbose=2", app], "checking the signature")
  else:
    try: adhocSign(app)
    except MacError as e: die e.msg
  let zipPath = outDir / app.extractFilename.changeFileExt("zip")
  let profile = o.opt("notarize")
  if profile.len > 0:
    when not defined(macosx): die "--notarize is Apple's notarytool, on a Mac"
    else:
      if identity.len == 0: die "--notarize needs --sign (a Developer ID Application certificate)"
      run(["ditto", "-c", "-k", "--keepParent", app, zipPath], "zipping")
      run(["xcrun", "notarytool", "submit", zipPath, "--keychain-profile", profile, "--wait"],
          "notarizing")
      run(["xcrun", "stapler", "staple", app], "stapling")
  when defined(macosx):
    run(["ditto", "-c", "-k", "--keepParent", app, zipPath], "zipping")
  else:
    try: zipBundle(app, zipPath)
    except MacError as e: die e.msg
  echo "Built ", app, " and ", zipPath, " (", id, ", ",
       (if identity.len > 0: "signed by " & identity else: "signed ad hoc"),
       (if profile.len > 0: ", notarized" else: ""), ")"

proc ipaCmd*(args: seq[string]): int =
  let (files, o) = options(args)
  if files.len != 1 or o.has("help", "h"):
    echo """retrokit ipa APP.app [-o:FILE.ipa]   an iOS app as the .ipa that TestFlight and the
  App Store take (build and sign it first: retroios --sign --profile)"""
    return (if o.has("help", "h"): 0 else: 1)
  let app = files[0].strip(leading = false, chars = {'/', '\\'})
  if not dirExists(app): die "no bundle " & app
  if not fileExists(app / "_CodeSignature" / "CodeResources"):
    echo "Note: ", app, " is not signed; the App Store takes it signed with your ",
         "distribution certificate and profile (retroios --sign --profile)."
  let output = o.opt("o", "out", "output", default = app.changeFileExt("ipa"))
  try: ipaOf(app, output)
  except MacError as e: die e.msg
  echo "Built ", output, " (", getFileSize(output) div 1024, " KB)"

# ---- 3D models ---------------------------------------------------------------------------

proc modelCmd*(args: seq[string]): int =
  let (files, o) = options(args)
  if files.len != 1 or o.has("help", "h"):
    echo """retrokit model FILE [-o:OUT.glb]   a 3D model as the .glb an app carries
  FILE               a .blend (made into glTF by Blender: `blender` on the PATH, or
                     $RETRO_BLENDER), a .gltf with its files, an .obj or an .stl
  -o:OUT.glb         where (default: beside it)
It says the model's parts (nodes) and clips by name: the names an app
moves, hides, tints and plays them by (view3d's turnNode, setVisible,
tint, play)."""
    return (if o.has("help", "h"): 0 else: 1)
  let path = files[0]
  if not fileExists(path): die "no such file: " & path
  let output = o.opt("o", "out", "output", default = path.changeFileExt("glb"))
  var scene: Scene3
  try:
    if path.toLowerAscii.endsWith(".blend"):
      let glb = blendToGlb(path, output)
      if glb.len == 0: die "Blender could not export " & path &
                           " (install Blender, or put it in $RETRO_BLENDER)"
      scene = loadGltf(glb)
    else:
      scene = loadScene(path)
      if output.absolutePath != path.absolutePath: writeFile(output, toGlb(scene))
  except GltfError as e: die e.msg
  except ValueError as e: die path & ": " & e.msg
  except IOError, OSError: die getCurrentExceptionMsg()
  var tris = 0
  for m in scene.meshes: tris += m.tris.len
  echo "Made ", output, " (", scene.meshes.len, " meshes, ", tris, " triangles, ",
       scene.materials.len, " materials)"
  let names = scene.nodeNames
  if names.len > 0: echo "Parts: ", names.join(", ")
  let clips = scene.animationNames
  if clips.len > 0: echo "Clips: ", clips.join(", ")

# ---- updates inside apps (retroui/update) --------------------------------------------------

proc updateKeyCmd*(args: seq[string]): int =
  let (files, o) = options(args)
  if o.has("help", "h") or files.len > 0:
    echo """retrokit update-key [--out:update-key.secret]   a key for updates inside apps
  Writes the secret key (keep it to yourself: never in the repository, in
  CI a secret) and prints the public key, for the app's checkForUpdate."""
    return (if o.has("help", "h"): 0 else: 1)
  let path = o.opt("out", "o", default = "update-key.secret")
  if fileExists(path): die path & " is there already (a second key would not match the apps out there)"
  let (secret, public) = newUpdateKeys()
  writeFile(path, secret & "\n")
  when not defined(windows):
    setFilePermissions(path, {fpUserRead, fpUserWrite})
  echo "the secret key: ", path, " (keep it; anyone with it can ship to your users)"
  echo "the public key, for the app:"
  echo "  const updateKey = \"", public, "\""
  0

proc updateSignCmd*(args: seq[string]): int =
  let (files, o) = options(args)
  if o.has("help", "h") or files.len != 1:
    echo """retrokit update-sign update.json [--key:update-key.secret]
  Fills in each file's "size", "sha256" and "chunks" -- its pieces, so an
  app downloads only the ones it lacks -- (from the files beside it, by
  the name their address ends in), writes update.json again and signs it:
  update.json.sig. Publish both where the app's checkForUpdate looks.
  --key: the secret key file (or $RETRO_UPDATE_KEY, the key itself)."""
    return (if o.has("help", "h"): 0 else: 1)
  let path = files[0]
  if not fileExists(path): die "no such file: " & path
  var secret = getEnv("RETRO_UPDATE_KEY").strip
  let keyFile = o.opt("key", "k", default = "update-key.secret")
  if secret.len == 0:
    if not fileExists(keyFile): die "no key: " & keyFile & " (retrokit update-key makes one)"
    secret = readFile(keyFile).strip
  var j: JsonNode
  try: j = parseJson(readFile(path))
  except CatchableError as e: die "not JSON: " & e.msg
  if j{"version"}.getStr.len == 0: die "update.json has no \"version\""
  let files2 = j{"files"}
  if files2 != nil and files2.kind == JObject:
    for platform, f in files2.pairs:
      let name = f{"url"}.getStr.split('?')[0].split('/')[^1]
      let local = path.parentDir / name
      if name.len > 0 and fileExists(local):
        let data = readFile(local)
        f["size"] = %data.len
        f["sha256"] = %sha256(data).toHex.toLowerAscii
        # (its pieces: an app downloads only the ones its own file lacks)
        var cs = newJArray()
        for c in chunksOf(data): cs.add %*[c.size, c.hash]
        f["chunks"] = cs
        echo platform, ": ", name, " ", data.len, " bytes, ", cs.len, " pieces"
      elif f{"sha256"}.getStr.len != 64:
        die platform & ": " & name & " is not beside " & path & " and has no sha256"
  let text = j.pretty & "\n"
  writeFile(path, text)
  let sig = signUpdate(text, secret)
  if not verifyUpdate(text, sig, publicKeyOf(secret)): die "the signature does not check (a bad key?)"
  writeFile(path & ".sig", sig & "\n")
  echo "signed: ", path & ".sig", " (public key ", publicKeyOf(secret), ")"
  0

