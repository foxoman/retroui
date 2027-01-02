## Unit checks of the APK builder's own SHA-256, CRC-32 and PNG writer, and
## of the Android sysroot it carries (APKs without the NDK).

import std/[strutils, os, osproc, algorithm, sequtils, sets, tables, importutils]
import ../src/retroapk {.all.}
import retroui/[appicon, rsa, zip, androiddex, buildjobs]
from retroui/sign import jarSign
from retroui/sha2 import sha256Hex
import retroui/symbolize
from retroui/apkinfo {.all.} as apkRead import nil

proc hex(b: Bytes): string =
  for x in b: result.add x.toHex(2).toLowerAscii

doAssert hex(sha256(@[])) ==
  "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
doAssert hex(sha256("abc".toBytes)) ==
  "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
var long = newSeq[byte](1_000_000)
for i in 0 ..< long.len: long[i] = byte('a')
doAssert hex(sha256(long)) ==
  "cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0"
doAssert crc32("123456789".toBytes) == 0xCBF43926'u32

proc javaSources(): string =
  ## (the SHA-256 of tools/android/*.java -- each file's name and text, by name -- as
  ## tools/android/build_dex.sh takes it)
  var names: seq[string]
  for f in walkFiles(currentSourcePath.parentDir.parentDir / "tools" / "android" / "*.java"):
    names.add f.extractFilename
  names.sort(system.cmp)
  var all = ""
  for n in names:
    all.add n & "\n"
    all.add readFile(currentSourcePath.parentDir.parentDir / "tools" / "android" / n).replace("\r\n", "\n")
  sha256Hex(all)
# (the Java in every APK is androiddex.nim, made from tools/android/*.java by build_dex.sh:
# a change to the Java not made into it again never reaches an APK -- as 0.77.0's did not)
doAssert classesDexOf == javaSources(),
  "tools/android/*.java changed: run sh tools/android/build_dex.sh"
block playbackForeground:
  # (Android stops an app whose service, started with startForegroundService, is stopped before
  # it calls startForeground -- Retro Music 2.1.1 on Android 12: the service goes to the
  # foreground as it is made and on every start, and a stop asked before that waits for it)
  let j = readFile(currentSourcePath.parentDir.parentDir / "tools" / "android" / "RetroPlayback.java")
  let create = j.find("public void onCreate()")
  let start = j.find("public int onStartCommand(")
  doAssert create > 0 and j.find("toForeground()", create) in create .. create + 120,
           "RetroPlayback: in the foreground in onCreate"
  doAssert start > 0 and j.find("toForeground()", start) in start .. start + 200,
           "RetroPlayback: in the foreground on every start"
  let stop = j.find("static void stop(")
  doAssert stop > 0 and j.find("if (!foreground)", stop) in stop .. stop + 200 and
           j.find("stopWanted = true", stop) in stop .. stop + 300,
           "RetroPlayback: a stop before it is in the foreground kept until it is"
block sessionsQueries:
  # (0.99.17: an app that reads the other apps' media sessions sees the launchers' apps -- their
  # icons, opening them -- in <queries>, not with QUERY_ALL_PACKAGES; Now Playing added it itself)
  let q = queriesNode(@["com.termux"], launchers = true)
  doAssert q.name == "queries" and q.kids.len == 3 and q.kids[0].name == "package"
  let intent = q.kids[1]
  doAssert intent.name == "intent" and intent.kids.len == 2 and
           intent.kids[0].name == "action" and intent.kids[0].attrs[0].str == "android.intent.action.MAIN" and
           intent.kids[1].name == "category" and
           intent.kids[1].attrs[0].str == "android.intent.category.LAUNCHER",
           "--media-sessions: the launchers' apps in <queries>"
  # (0.99.18: and a player with no launcher icon -- a media browser service's)
  doAssert q.kids[2].name == "intent" and q.kids[2].kids.len == 1 and
           q.kids[2].kids[0].attrs[0].str == "android.media.browse.MediaBrowserService",
           "--media-sessions: the media browser services' apps in <queries>"
  doAssert queriesNode(@[], launchers = false).kids.len == 0
  # (0.99.51: the voices' services, for `speak`)
  let v = queriesNode(@[], launchers = false, actions = @["android.intent.action.TTS_SERVICE"])
  doAssert v.kids.len == 1 and v.kids[0].name == "intent" and v.kids[0].kids[0].name == "action"
block pictureInView:
  # (a tablet's small floating window, a free window: the system's frame round it -- drawn by
  # the window's own views, which a native activity's surface taken whole left out: the app's
  # picture in a surface view in them, touches and the views over it moved by its place)
  let dir = currentSourcePath.parentDir.parentDir / "tools" / "android"
  let a = readFile(dir / "RetroActivity.java")
  let p = a.find("private void pictureInView()")
  doAssert p > 0 and a.find("super.onCreate(state);\n    pictureInView();") > 0,
           "RetroActivity: the picture in a view, as it is made"
  doAssert a.find("getWindow().takeSurface(null)", p) > p and a.find("addContentView(sv", p) > p and
           a.find("nativeSurfaceAt(at[0], at[1])", p) > p,
           "... the window's surface given back, a surface view in the window, its place told"
  doAssert "RetroActivity.surfaceX" in readFile(dir / "RetroWeb.java") and
           "RetroActivity.surfaceX" in readFile(dir / "RetroMedia.java") and
           "RetroActivity.surfaceX" in readFile(dir / "RetroAccess.java"),
           "the web pages, videos and screen reader's boxes over it moved by its place"
  let glue = readFile(currentSourcePath.parentDir.parentDir / "src" / "retroui" / "uirelays" / "drivers" /
                      "android_glue.c")
  doAssert glue.count("AMotionEvent_getX(") == 2 and glue.count("evX(ev, ") >= 4 and
           "static int besidePicture(" in glue and "if (g.beside)" in glue,
           "the glue's touches all moved by it; one beside the picture (a free window's title bar) " &
           "left to the window's views"
  doAssert a.find("underBars(!inMultiWindow())") > 0 and a.find("void sendInsets()") > 0,
           "... the bars over it in split screen and small windows, the insets the picture's"
let icon = iconPng(192)
doAssert icon[1 .. 3] == "PNG".toBytes and icon.len < 10_000, "a small PNG"

# deflate round trip, through a small inflater for fixed-Huffman blocks
proc inflateFixed(z: Bytes): Bytes =
  var pos = 0
  proc bit(): int =
    result = int(z[pos shr 3] shr (pos and 7)) and 1
    inc pos
  proc bits(n: int): int =
    for i in 0 ..< n: result = result or (bit() shl i)
  proc huff(n: int): int =
    for i in 0 ..< n: result = (result shl 1) or bit()
  const lenBase = [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35,
                   43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258]
  const lenExtra = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3,
                    4, 4, 4, 4, 5, 5, 5, 5, 0]
  const distBase = [1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193,
                    257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193,
                    12289, 16385, 24577]
  const distExtra = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8,
                     9, 9, 10, 10, 11, 11, 12, 12, 13, 13]
  doAssert bit() == 1 and bits(2) == 1, "one fixed-Huffman block"
  while true:
    var c = huff(7)
    if c <= 0x17: c += 256
    else:
      c = (c shl 1) or bit()
      if c in 0x30 .. 0xBF: c -= 0x30
      elif c in 0xC0 .. 0xC7: c = c - 0xC0 + 280
      else: c = ((c shl 1) or bit()) - 0x190 + 144
    if c < 256: result.add byte(c)
    elif c == 256: break
    else:
      let li = c - 257
      let length = lenBase[li] + bits(lenExtra[li])
      let di = huff(5)
      let dist = distBase[di] + bits(distExtra[di])
      for k in 0 ..< length: result.add result[result.len - dist]

var sample: Bytes
for i in 0 ..< 70_000: sample.add byte((i * 7 + i div 300) mod 251)
sample.add "the quick brown fox jumps over the lazy dog, the quick brown fox".toBytes
for data in [sample, @[], "a".toBytes, readFile("tests/test_apk.nim").toBytes]:
  doAssert inflateFixed(deflate(data)) == data, "deflate round trip"

# gzip: a member made by the test (with a file name in its header) read back
proc gzipOf(data: Bytes; name = ""): string =
  var g = "\x1f\x8b\x08" & (if name.len > 0: "\x08" else: "\x00") & "\0\0\0\0\0\xff"
  if name.len > 0: g.add name & "\0"
  g.add deflate(data).toStr
  for v in [crc32(data), uint32(data.len)]:
    for i in 0 .. 3: g.add char((v shr (8 * i)) and 0xFF)
  g
doAssert gunzip(gzipOf(sample, "sample.bin")) == sample
doAssert gunzip(gzipOf(@[])) == newSeq[byte]()
var damaged = gzipOf(sample)
damaged[^6] = char(ord(damaged[^6]) xor 1)
doAssertRaises(ValueError): discard gunzip(damaged)

# the sysroot carried for building without the NDK: everything each ABI
# needs, each library for its own machine
doAssert SysrootPacked.len > 500_000 and SysrootPacked.len < 4_000_000,
  "tools/android/sysroot.tar.gz is carried (" & $SysrootPacked.len & " bytes)"
let sys = getTempDir() / "retro-test-sysroot-" & $getCurrentProcessId()
removeDir(sys)
untar(gunzip(SysrootPacked), sys)
for f in ["NOTICE", "licenses/bionic-libc.NOTICE", "licenses/llvm-compiler-rt.LICENSE.TXT",
          "licenses/frameworks-native.NOTICE", "usr/include/stdio.h", "usr/include/jni.h",
          "usr/include/android/native_activity.h", "usr/include/android/log.h",
          # (0.99.13: the kit's Vulkan video, vkvideo_android.c, includes them)
          "usr/include/android/hardware_buffer.h", "usr/include/vulkan/vulkan.h",
          "usr/include/vulkan/vulkan_android.h", "usr/include/vk_video/vulkan_video_codec_h264std.h",
          "licenses/vulkan-headers.LICENSE.md"]:
  doAssert fileExists(sys / f), f
proc machine(path: string): int =
  let f = readFile(path)
  doAssert f.startsWith("\x7fELF"), path
  ord(f[18]) or (ord(f[19]) shl 8)
for (abi, dir, rtName, m) in [("arm64-v8a", "aarch64-linux-android", "aarch64", 183),
                              ("x86_64", "x86_64-linux-android", "x86_64", 62)]:
  doAssert abi in SysrootAbis
  doAssert fileExists(sys / "usr/include" / dir / "asm/unistd.h"), abi
  let lib = sys / "usr/lib" / dir / $SysrootApi
  for so in ["libc.so", "libm.so", "libdl.so", "liblog.so", "libandroid.so"]:
    doAssert machine(lib / so) == m, abi & " " & so
    doAssert neededLibs(lib / so).len == 0, so & " is a stub: it needs nothing"
  for o in ["crtbegin_so.o", "crtend_so.o", "crtbegin_dynamic.o", "crtend_android.o"]:
    doAssert machine(lib / o) == m, abi & " " & o
  let rt = sys / "usr/lib" / dir / "libclang_rt.builtins-" & rtName & "-android.a"
  doAssert readFile(rt).startsWith("!<arch>\n"), rt
removeDir(sys)

# the wrappers Nim runs: the arguments reach the program unchanged
when not defined(windows):
  let w = getTempDir() / "retro-test-wrapper-" & $getCurrentProcessId()
  doAssert writeWrapper(w, [("RETRO_T", "it's")], ["printf"], ["[%s]"], ["[$RETRO_T]"])
  doAssert not writeWrapper(w, [("RETRO_T", "it's")], ["printf"], ["[%s]"], ["[$RETRO_T]"])
  doAssert writeWrapper(w, [("RETRO_T", "it's")], ["printf"], ["[%s]"], ["after"]), "changed"
  let (o, code) = execCmdEx(quoteShellCommand([w, "a b", "c'd", "$HOME"]))
  # (execCmdEx ends the last line with a newline of its own)
  doAssert code == 0 and o.strip == "[a b][c'd][$HOME][after]", $code & " " & o.repr
  # and its environment (zig's ZIG_LIBC) reaches it
  doAssert writeWrapper(w, [("RETRO_T", "it's $x")],
                        ["sh", "-c", "printf '%s|' \"$RETRO_T\" \"$@\"", "sh"], [], [])
  let (o2, code2) = execCmdEx(quoteShellCommand([w, "x y"]))
  doAssert code2 == 0 and o2.strip == "it's $x|x y|", o2.repr
  removeFile(w)

# ---- an App Bundle (.aab): aapt2's proto formats, a JAR signature ---------------------------------

type PbField = tuple[field, wire: int; data: string; v: uint64]

proc pbRead(b: string): seq[PbField] =
  ## (a protocol buffer's fields, one level)
  var i = 0
  proc varint(): uint64 =
    var shift = 0
    while true:
      let c = uint8(b[i])
      inc i
      result = result or (uint64(c and 0x7F) shl shift)
      if (c and 0x80) == 0: break
      shift += 7
  while i < b.len:
    let key = varint()
    let f = int(key shr 3)
    let w = int(key and 7)
    case w
    of 0: result.add (f, w, "", varint())
    of 2:
      let n = int(varint())
      result.add (f, w, b[i ..< i + n], 0'u64)
      i += n
    of 5:
      result.add (f, w, b[i ..< i + 4], 0'u64)
      i += 4
    else: doAssert false, "wire type " & $w

proc pbOne(b: string; field: int): string =
  for f in pbRead(b):
    if f.field == field: return f.data
proc pbAll(b: string; field: int): seq[string] =
  for f in pbRead(b):
    if f.field == field: result.add f.data
proc pbInt(b: string; field: int): uint64 =
  for f in pbRead(b):
    if f.field == field and f.wire == 0: return f.v

let xm = XNode(name: "manifest", attrs: @[
  XAttr(name: "package", kind: TString, str: "org.retro.t"),
  iAttr("versionCode", 0x0101021b, 7),
  sAttr("versionName", 0x0101021c, "1.2")],
  kids: @[XNode(name: "application", attrs: @[
    iAttr("icon", 0x01010002, int(IconRes), TRef),
    bAttr("hasCode", 0x0101000c, true),
    iAttr("configChanges", 0x0101001f, 0x5000FFFF, THex)],
    kids: @[XNode(name: "layout", attrs: @[iAttr("minWidth", 0x0101013f, dp(480), TDimen)])])])
let px = protoXml(xm).toStr
let root = px.pbOne(1)
doAssert root.pbOne(3) == "manifest"
let nsDecl = root.pbOne(1)
doAssert nsDecl.pbOne(1) == "android" and nsDecl.pbOne(2) == AndroidNs
proc attrNamed(el, name: string): string =
  for a in el.pbAll(4):
    if a.pbOne(2) == name: return a
  doAssert false, name
let pkgAttr = root.attrNamed("package")
doAssert pkgAttr.pbOne(1) == "" and pkgAttr.pbOne(3) == "org.retro.t", "package: no namespace"
let vc = root.attrNamed("versionCode")
doAssert vc.pbOne(1) == AndroidNs and vc.pbInt(5) == 0x0101021b'u64
doAssert vc.pbOne(6).pbOne(7).pbInt(6) == 7, "a decimal: its primitive"
doAssert root.attrNamed("versionName").pbOne(6).pbOne(2).pbOne(1) == "1.2", "a string item"
let appEl = root.pbOne(5).pbOne(1)
doAssert appEl.pbOne(3) == "application"
doAssert appEl.attrNamed("icon").pbOne(6).pbOne(1).pbInt(2) == uint64(IconRes), "a reference"
doAssert appEl.attrNamed("hasCode").pbOne(6).pbOne(7).pbInt(8) == 1, "a boolean"
doAssert appEl.attrNamed("configChanges").pbOne(6).pbOne(7).pbInt(7) == 0x5000FFFF'u64, "hex"
let layoutEl = appEl.pbOne(5).pbOne(1)
doAssert layoutEl.attrNamed("minWidth").pbOne(6).pbOne(7).pbInt(13) == uint64(dp(480)), "a dimension"
# resources.pb: package 0x7f, drawable (1), icon (0) -> the PNG
let rt = protoResources("org.retro.t").toStr
let pkg = rt.pbOne(2)
doAssert pkg.pbOne(1).pbInt(1) == 0x7f and pkg.pbOne(2) == "org.retro.t"
let typ = pkg.pbOne(3)
doAssert typ.pbOne(1).pbInt(1) == 1 and typ.pbOne(2) == "drawable"
let ent = typ.pbOne(3)
doAssert ent.pbOne(2) == "icon"
let fileRef = ent.pbOne(6).pbOne(2).pbOne(4).pbOne(5)
doAssert fileRef.pbOne(1) == IconPath and fileRef.pbInt(2) == 1, "a PNG file"
let bc = bundleConfig().toStr
doAssert bc.pbOne(1).pbOne(2).len > 0, "the bundletool version"
doAssert bc.pbOne(2).pbOne(2).pbInt(1) == 1, "native libraries uncompressed"
# (--store: the assets kept as they are, in an APK and in what bundletool makes of a bundle)
for (file, pattern, want) in [("assets/emoji-3d.pack", "*.pack", true), ("assets/sets/a.pack", "*.pack", true),
                              ("assets/sets/a.pack", "sets/*.pack", true), ("assets/sets/b/a.pack", "sets/*.pack", false),
                              ("assets/a.pack", "assets/a.pac?", true), ("assets/a.packs", "*.pack", false),
                              ("lib/x86_64/a.pack", "*.pack", false), ("assets/notes.txt", "*.pack", false)]:
  doAssert file.isStored([pattern]) == want, file & " and " & pattern
let globs = bundleConfig(["*.pack", "sets/*.bin"]).toStr.pbOne(3)
doAssert "assets/*.pack" in globs and "assets/**/*.pack" in globs and "assets/sets/*.bin" in globs, "the bundle's"

# a whole bundle, signed: jarsigner and bundletool check it when they are here
block:
  let key = newRsaKey()
  let cert = key.selfSignedCert("CN=retro test")
  var files = @[("BundleConfig.pb", bc), ("base/manifest/AndroidManifest.xml", px),
                ("base/resources.pb", rt), ("base/dex/classes.dex", classesDex),
                ("base/" & IconPath, iconPng(48).toStr)]
  var z: ZipFile
  for (n, data) in jarSign(files, key, cert) & files: z.addFile(n, data.toBytes, 1)
  let aab = getTempDir() / "retro-test-" & $getCurrentProcessId() & ".aab"
  writeFile(aab, z.finish.toStr)
  let names = block:
    var r: seq[string]
    for e in zipEntries(aab): r.add e.name
    r
  doAssert names[0 .. 2] == @["META-INF/MANIFEST.MF", "META-INF/CERT.SF", "META-INF/CERT.RSA"]
  if findExe("jarsigner").len > 0:
    let (o, code) = execCmdEx(quoteShellCommand(["jarsigner", "-verify", aab]))
    doAssert code == 0 and "jar verified" in o, o
  let bt = getEnv("RETRO_BUNDLETOOL")
  if bt.len > 0 and fileExists(bt):
    let (o, code) = execCmdEx(quoteShellCommand(["java", "-jar", bt, "validate", "--bundle=" & aab]))
    doAssert code == 0 and "Feature module: base" in o, o
  removeFile(aab)

block symbolized:
  # a crash report's frames named from a library's symbol table: this
  # program's own (an ELF file with its names, on Linux)
  let me = readFile(getAppFilename())
  if me.startsWith("\x7fELF") and me[4] == '\x02':
    let e = readElfSymbols(me)
    doAssert e.ok, e.error
    var some = ElfSymbol()
    for s in e.syms:
      if s.size > 64 and "__" in s.name: (some = s; break)
    doAssert some.name.len > 0
    let off = some.start + 16
    doAssert e.lookup(off) == (some.name, 16'u64)
    let report = "--- the app stopped\n  #00 0x7f0000 libmain.so+0x" & toHex(off) & "\n" &
                 "F DEBUG   :       #01 pc " & toHex(off) & "  /data/app/x/lib/x86_64/libmain.so\n"
    writeFile(getTempDir() / "retro-sym.so", me)
    let named = symbolizeReport(report, getTempDir() / "retro-sym.so")
    doAssert named.count(nimName(some.name)) == 2, named
    removeFile(getTempDir() / "retro-sym.so")
    # (0.99.4) the table an APK carries: the same names, read back, the frames named by it alone
    let t = readSymbolTable(symbolTable(e))
    doAssert t.ok and t.syms.len == e.syms.len and t.lookup(off) == (some.name, 16'u64)
    doAssert symbolizeWith(report, t).count(nimName(some.name)) == 2
    doAssert symbolizeWith(symbolizeWith(report, t), t) == symbolizeWith(report, t), "named once"
  doAssert nimName("beginFrame__OOZsrcZretrouiZcore_u12585") == "beginFrame (src/retroui/core)"
  doAssert nimName("memcpy") == "memcpy"
  doAssert not readElfSymbols("not a library").ok
block appsOwnJava:
  # --java's manifest.txt: entries in <application> or <manifest>, nested,
  # their values as Android keeps them, one already there left out
  let entries = parseManifestEntries("""
# a VPN of the app's own
service android:name=org.me.Vpn android:permission=android.permission.BIND_VPN_SERVICE android:exported=false android:process=:vpn
  intent-filter
    action android:name=android.net.VpnService

receiver android:name=org.me.Stop android:exported=false android:priority=10
uses-permission android:name=android.permission.INTERNET
uses-permission android:name=android.permission.FOREGROUND_SERVICE
""")
  doAssert entries.len == 4
  doAssert entries[0].name == "service" and entries[0].kids.len == 1
  doAssert entries[0].kids[0].kids[0].name == "action"
  doAssert entries[0].attrs[2].kind == TBool and entries[0].attrs[2].data == 0
  doAssert entries[0].attrs[3].resId == 0x01010011'u32 and entries[0].attrs[3].str == ":vpn"
  doAssert entries[1].attrs[2].kind == TDec and entries[1].attrs[2].data == 10
  var m = XNode(name: "manifest", kids: @[
    XNode(name: "uses-sdk"),
    XNode(name: "uses-permission", attrs: @[sAttr("name", 0x01010003, "android.permission.INTERNET")]),
    XNode(name: "application", kids: @[XNode(name: "activity")])])
  doAssert m.mergeEntries(entries) == 3, "INTERNET was there"
  doAssert m.kids.len == 4 and m.kids[2].name == "uses-permission" and m.kids[3].name == "application"
  doAssert m.kids[3].kids.len == 3 and m.kids[3].kids[1].name == "service"
  doAssert m.mergeEntries(entries) == 0, "all of them there now"
  # both of retroapk's manifests carry them
  let bin = axml(m).toStr
  let proto = protoXml(m).toStr
  for s in ["org.me.Vpn", "android.net.VpnService", ":vpn", "org.me.Stop"]:
    doAssert s in proto, s
    var utf16 = ""
    for c in s: utf16.add c & '\0'
    doAssert utf16 in bin, s
  # (0.99.63, from Daftar: a value with spaces, in quotes)
  block quoted:
    let q = parseManifestEntries("activity-alias android:name=.Note android:label=\"Quick note\"  android:exported=true\n" &
                                 "service android:name=x android:label=\"a \\\"b\\\" c=d\"")
    doAssert q[0].attrs.len == 3 and q[0].attrs[1].str == "Quick note" and q[0].attrs[2].kind == TBool
    doAssert q[1].attrs[1].str == "a \"b\" c=d", q[1].attrs[1].str
  for bad in ["  service android:name=x", "service android:name", "service android:colour=red",
              "service android:label=\"open", "service android:label=\"Quick\"note"]:
    var failed = false
    try: discard parseManifestEntries(bad)
    except ValueError: failed = true
    doAssert failed, bad

echo "apk tool tests passed"

# ---- the widget (--widget): its ids, layout and info, in an APK and in a bundle -------------------

block widget:
  doAssert resourceTable("org.retro.t") != resourceTable("org.retro.t", true)
  let wp = protoResources("org.retro.t", true).toStr.pbOne(2)
  let ts = wp.pbAll(3)
  doAssert ts.len == 4 and ts[1].pbOne(2) == "id" and ts[1].pbAll(3).len == WidgetIds.len
  doAssert ts[2].pbOne(2) == "layout" and
           ts[2].pbOne(3).pbOne(6).pbOne(2).pbOne(4).pbOne(5).pbInt(2) == 3, "a proto XML file"
  doAssert protoXml(widgetLayout()).toStr.pbOne(1).pbOne(3) == "FrameLayout"
  let aapt = findExe("aapt2")
  if aapt.len > 0:
    # aapt2 reads the APK's, and turns the bundle's into the same
    let dir = getTempDir() / "retro-widget-" & $getCurrentProcessId()
    createDir(dir)
    let man = XNode(name: "manifest", attrs: @[
      XAttr(name: "package", kind: TString, str: "org.retro.t"),
      iAttr("versionCode", 0x0101021b, 1)],
      kids: @[XNode(name: "application", attrs: @[iAttr("icon", 0x01010002, int(IconRes), TRef)])])
    for proto in [false, true]:
      var z: ZipFile
      z.addFile("AndroidManifest.xml", if proto: protoXml(man) else: axml(man))
      if proto: z.addFile("resources.pb", protoResources("org.retro.t", true))
      else: z.addFile("resources.arsc", resourceTable("org.retro.t", true), compress = false)
      z.addFile(IconPath, iconPng(48), compress = false)
      for (path, x) in [(WidgetLayout, widgetLayout()), (WidgetInfo, widgetInfo())]:
        z.addFile(path, if proto: protoXml(x) else: axml(x))
      var apk = dir / (if proto: "proto.apk" else: "w.apk")
      writeFile(apk, z.finish.toStr)
      if proto:
        let (o, code) = execCmdEx(quoteShellCommand([aapt, "convert", "--output-format", "binary",
                                                     "-o", dir / "conv.apk", apk]))
        doAssert code == 0, o
        apk = dir / "conv.apk"
      let (res, c1) = execCmdEx(quoteShellCommand([aapt, "dump", "resources", apk]))
      doAssert c1 == 0 and "0x7f020005 id/button2" in res and
               "0x7f030000 layout/retro_widget" in res and "0x7f040000 xml/retro_widget" in res, res
      let (info, c2) = execCmdEx(quoteShellCommand([aapt, "dump", "xmltree", "--file", WidgetInfo, apk]))
      doAssert c2 == 0 and "initialLayout(0x01010251)=@0x7f030000" in info, info
      let (lay, c3) = execCmdEx(quoteShellCommand([aapt, "dump", "xmltree", "--file", WidgetLayout, apk]))
      doAssert c3 == 0 and "layout_weight(0x01010181)=1" in lay and "#ffc0c0c0" in lay and
               "textSize(0x01010095)=15.000000sp" in lay and "layout_width(0x010100f4)=-1" in lay, lay
    removeDir(dir)

block ime:
  # (0.99.50, --ime: what Android lists of a keyboard -- its settings, a subtype a language, Latin letters
  # or not --, its id beside the widget's and the shortcuts')
  doAssert resId(ResOptions(ime: true), "xml", "retro_ime") == 0x7f020000
  let all = ResOptions(ime: true, widget: true, shortcuts: @["New"])
  doAssert resId(all, "xml", "retro_widget") == WidgetInfoRes and resId(all, "xml", "retro_ime") == WidgetInfoRes + 2
  let x = imeXml(["en_US", "ar", "pt-BR"])
  proc has(n: XNode; name, value: string): bool = n.attrs.anyIt(it.name == name and it.str == value)
  doAssert x.name == "input-method" and x.has("settingsActivity", "org.retro.RetroActivity") and x.kids.len == 3
  doAssert x.kids[1].has("imeSubtypeLocale", "ar") and x.kids[2].has("imeSubtypeLocale", "pt_BR") and
           x.kids[2].has("languageTag", "pt-BR")
  doAssert x.kids.mapIt(it.attrs.filterIt(it.name == "isAsciiCapable")[0].data != 0) == @[true, false, true]
  let ids = x.kids.mapIt(it.attrs.filterIt(it.name == "subtypeId")[0].data)
  doAssert ids.deduplicate.len == 3, "each language an id of its own"
  doAssert axml(x).len > 200 and protoXml(x).len > 100
  echo "a keyboard's method ok"

block backup:
  # (0.99.54, --backup:off and --backup-not: what Android copies to the cloud and to a new phone)
  let o = ResOptions(backup: true, ime: true)
  doAssert resId(o, "xml", "retro_backup") == 0x7f020001 and resId(o, "xml", "retro_transfer") == 0x7f020002
  proc rules(n: XNode): seq[string] = n.kids.mapIt(it.name & " " & it.attrs[0].str & " " & it.attrs[1].str)
  let some = transferXml(false, ["keys/", "words.db"])
  doAssert some.kids.mapIt(it.name) == @["cloud-backup", "device-transfer"]
  doAssert some.kids[1].rules == @["exclude file keys/", "exclude device_file keys/", "exclude file words.db",
                                   "exclude device_file words.db"], $some.kids[1].rules
  doAssert backupXml(true, []).rules.len == 9 and "exclude sharedpref ." in backupXml(true, []).rules
  doAssert axml(some).len > 200 and protoXml(some).len > 100
  echo "what is not backed up ok"

block permissionsFromCode:
  # (the permissions an app's code needs, read from its C: Nim 2.4 names a proc `name_u12__...`,
  # Nim 2.2 `name__...` -- both found; a longer name that starts the same is not it)
  let dir = getTempDir() / "retroapk-perms"
  removeDir(dir)
  createDir(dir)
  writeFile(dir / "@pretroui@smedia.nim.c",
            "N_LIB_PRIVATE void audioPlayer_u12__OOZsrcZretrouiZmedia(void) {}\n" &
            "void askMusicAccess_u3__OOZsrcZretrouiZmedia(void) {}\n")
  writeFile(dir / "@pretroui@snotify.nim.c", "void notifyLater_u4__OOZsrcZretrouiZnotify(void) {}\n")
  writeFile(dir / "@pretroui@scapture.nim.c", "void cameraView__retrouiZcapture(void) {}\n")
  var names: seq[string]
  for (p, why) in permissionsOfCode([dir]): names.add p.replace("android.permission.", "")
  doAssert "FOREGROUND_SERVICE_MEDIA_PLAYBACK" in names and "READ_MEDIA_AUDIO" in names, $names
  doAssert "CAMERA" in names, "Nim 2.2's names too: " & $names
  doAssert "POST_NOTIFICATIONS" notin names, "notifyLater is not notify: " & $names
  # (a window over the other apps, the other apps' media sessions: 0.86)
  writeFile(dir / "@pretroui@sfloating.nim.c", "void setFloatingWindow_u7__OOZsrcZretrouiZfloating(void) {}\n")
  writeFile(dir / "@pretroui@smediasession.nim.c", "void mediaSessions_u9__OOZsrcZretrouiZmediasession(void) {}\n")
  names.setLen(0)
  for (p, why) in permissionsOfCode([dir]): names.add p.replace("android.permission.", "")
  doAssert "SYSTEM_ALERT_WINDOW" in names, "a floating window: " & $names
  doAssert "BIND_NOTIFICATION_LISTENER_SERVICE" in names, "the sessions' listener: " & $names
  # (0.99.40, a launcher's: the apps seen, one removed, the notification panel)
  writeFile(dir / "@pretroui@ssystem.nim.c",
            "void installedApps_u7__OOZsrcZretrouiZsystem(void) {}\n" &
            "void removeApp_u8__OOZsrcZretrouiZsystem(void) {}\n" &
            "void openNotifications_u9__OOZsrcZretrouiZsystem(void) {}\n")
  names.setLen(0)
  for (p, why) in permissionsOfCode([dir]): names.add p.replace("android.permission.", "")
  doAssert "QUERY_LAUNCHERS" in names and "REQUEST_DELETE_PACKAGES" in names and
           "EXPAND_STATUS_BAR" in names, "a launcher's: " & $names
  # (0.99.47: `askSystem`'s -- the parts the app names, and no other)
  for f in walkFiles(dir / "*.c"): removeFile(f)
  writeFile(dir / "@pretroui@sallow.nim.c",
            "void askMicrophone_u7__OOZsrcZretrouiZallow(void) {}\n" &
            "void askNotifications_u8__OOZsrcZretrouiZallow(void) {}\n")
  names.setLen(0)
  for (p, why) in permissionsOfCode([dir]): names.add p.replace("android.permission.", "")
  doAssert "RECORD_AUDIO" in names and "POST_NOTIFICATIONS" in names and "CAMERA" notin names,
           "what the app asks for: " & $names
  # (0.99.53, Qaws': a module the app no longer imports, its C still in Nim's cache: not the program's, as Nim's
  # own list of what it linked says)
  writeFile(dir / "@pretroui@sservice.nim.c", "void startService_u7__OOZsrcZretrouiZservice(void) {}\n")
  writeFile(dir / "app.json", """{"link": ["/x/nimcache/@pretroui@sallow.nim.c.o", "C:\\\\x\\\\@mapp.nim.c.obj"]}""")
  doAssert "@pretroui@sallow.nim.c" in builtFrom(dir) and "@mapp.nim.c" in builtFrom(dir), $builtFrom(dir)
  names.setLen(0)
  for (p, why) in permissionsOfCode([dir]): names.add p.replace("android.permission.", "")
  doAssert "RECORD_AUDIO" in names and not names.anyIt(it.startsWith("FOREGROUND_SERVICE")),
           "an old module's permissions are not the app's: " & $names
  writeFile(dir / "app.json", """{"link": ["/x/@pretroui@sservice.nim.c.o"]}""")
  names.setLen(0)
  for (p, why) in permissionsOfCode([dir]): names.add p.replace("android.permission.", "")
  doAssert names.anyIt(it.startsWith("FOREGROUND_SERVICE")) and "RECORD_AUDIO" notin names, $names
  removeDir(dir)
echo "apk: permissions from the code ok"

block manifestWords:
  # (0.99.53, Qaws': flags as Android writes them, and <application>'s own attributes)
  let e = parseManifestEntries("""
application android:allowBackup=false android:label=Mine
service android:name=org.me.Play android:foregroundServiceType=mediaPlayback|specialUse
activity android:name=org.me.Second android:launchMode=singleTask android:screenOrientation=sensorLandscape android:configChanges=orientation|screenSize|0x1000 android:windowSoftInputMode=stateHidden|adjustResize
""")
  proc attr(n: XNode; name: string): XAttr =
    for a in n.attrs:
      if a.name == name: return a
    doAssert false, "no " & name
  doAssert e[1].attr("foregroundServiceType").data == 0x40000002'u32
  doAssert e[2].attr("launchMode").data == 2 and e[2].attr("screenOrientation").data == 6
  doAssert e[2].attr("configChanges").data == 0x1480 and e[2].attr("windowSoftInputMode").data == 0x12
  var m = XNode(name: "manifest", kids: @[XNode(name: "application", attrs: @[
    XAttr(name: "label", android: true, resId: 0x01010001'u32, kind: TString, str: "App")])])
  doAssert m.mergeEntries(e) == 3
  doAssert m.kids.len == 1 and m.kids[0].kids.len == 2, "the service and the activity in it, no second <application>"
  doAssert m.kids[0].attr("label").str == "Mine" and m.kids[0].attr("allowBackup").data == 0, "over retroapk's own"
  doAssert axml(m).len > 200
  for (bad, why) in [("service android:name=a android:foregroundServiceType=music", "knows no music"),
                     ("activity android:name=a android:launchMode=singleTsk", "singleTask")]:
    try:
      discard parseManifestEntries(bad)
      doAssert false, bad
    except ValueError as x: doAssert why in x.msg, x.msg
echo "apk: flags and <application>'s attributes ok"

# ---- the adaptive icon, a TV's banner, the launcher's shortcuts (0.99) ---------------------------

proc arscValues(t: Bytes): seq[tuple[typ, entry, density, sdk: int; kind: int; data: uint32]] =
  ## (every value of a resources.arsc: its type, entry, configuration's density and version)
  proc u16(at: int): int = int(t[at]) or int(t[at + 1]) shl 8
  proc u32(at: int): uint32 = uint32(u16(at)) or uint32(u16(at + 2)) shl 16
  var at = u16(2)                                # (after the table's header)
  at += int(u32(at + 4))                         # (the values' strings)
  let pkgEnd = at + int(u32(at + 4))
  at += u16(at + 2)                              # (the package's header)
  while at < pkgEnd:
    let kind = u16(at)
    let size = int(u32(at + 4))
    if kind == 0x0201:
      let typ = int(t[at + 8])
      let n = int(u32(at + 12))
      let start = int(u32(at + 16))
      let density = u16(at + 20 + 14)
      let sdk = u16(at + 20 + 24)
      let hdr = u16(at + 2)
      for i in 0 ..< n:
        let off = u32(at + hdr + 4 * i)
        if off == 0xFFFFFFFF'u32: continue
        let e = at + start + int(off)
        result.add (typ, i, density, sdk, int(t[e + 8 + 3]), u32(e + 8 + 4))
    at += size

block adaptiveBannerShortcuts:
  let o = ResOptions(adaptive: true, banner: true, shortcuts: @["New tab", "قائمة"])
  doAssert resId(o, "drawable", "icon") == int(IconRes)
  doAssert resId(o, "drawable", "icon_fg") == 0x7f010001 and resId(o, "drawable", "banner") == 0x7f010003
  doAssert resId(o, "xml", "shortcuts") == 0x7f020000 and resId(o, "string", "shortcut1") == 0x7f030001
  let w = ResOptions(widget: true, shortcuts: @["A"])
  doAssert resId(w, "xml", "retro_widget") == WidgetInfoRes and resId(w, "xml", "shortcuts") == WidgetInfoRes + 1,
    "the widget's ids as they were"
  let vals = arscValues(resourceTable("org.retro.t", o))
  # the icon: a PNG anywhere, the adaptive icon's XML on Android 8 and later at any density
  doAssert vals.countIt(it.typ == 1 and it.entry == 0) == 2
  doAssert vals.anyIt(it.typ == 1 and it.entry == 0 and it.density == 0 and it.sdk == 0)
  doAssert vals.anyIt(it.typ == 1 and it.entry == 0 and it.density == 0xFFFE and it.sdk == 26)
  doAssert vals.anyIt(it.typ == 1 and it.entry == 1 and it.density == 0xFFFF), "its layers not scaled"
  doAssert vals.countIt(it.typ == 3 and it.kind == int(TString)) == 2, "the shortcuts' labels: strings"
  doAssert resourceTable("org.retro.t", ResOptions(widget: true)) == resourceTable("org.retro.t", true)
  # (0.99.51: the notifications' small icon: the last of the pictures, four pixels a dp, the same ids before it)
  let n = ResOptions(adaptive: true, banner: true, notify: true, shortcuts: @["New tab", "قائمة"])
  doAssert resId(n, "drawable", "retro_notify") == 0x7f010004 and resId(n, "drawable", "banner") == 0x7f010003
  let nv = arscValues(resourceTable("org.retro.t", n))
  doAssert nv.anyIt(it.typ == 1 and it.entry == 4 and it.density == 640), "its density"
  doAssert "retro_notify" in protoResources("org.retro.t", n).toStr
  if existsEnv("RETRO_ARSC_OUT"): writeFile(getEnv("RETRO_ARSC_OUT"), resourceTable("org.retro.t", n).toStr)
  # the adaptive icon's layers, the shortcuts' intents
  let ax = adaptiveIconXml(o)
  doAssert ax.name == "adaptive-icon" and ax.kids[0].name == "background" and
           ax.kids[0].attrs[0].resId == 0x01010199'u32 and ax.kids[1].attrs[0].data == 0x7f010001
  let sx = shortcutsXml(o, "org.retro.t", ["newtab", "list"])
  doAssert sx.kids.len == 2 and sx.kids[1].attrs[3].data == 0x7f030001
  let extra = sx.kids[0].kids[0].kids[0]
  doAssert extra.name == "extra" and extra.attrs[0].str == ShortcutExtra and extra.attrs[1].str == "newtab"
  doAssert axml(sx).len > 0 and axml(ax).len > 0
  # the bundle's: the same entries, the icon in two configurations
  let pp = protoResources("org.retro.t", o).toStr.pbOne(2)
  let dr = pp.pbAll(3)[0]
  let iconEntry = dr.pbAll(3)[0]
  doAssert iconEntry.pbOne(2) == "icon" and iconEntry.pbAll(6).len == 2
  let v26 = iconEntry.pbAll(6)[1].pbOne(1)
  doAssert v26.pbInt(18) == 0xFFFE and v26.pbInt(24) == 26
  let strs = pp.pbAll(3)[2]
  doAssert strs.pbOne(2) == "string" and
           strs.pbAll(3)[1].pbOne(6).pbOne(2).pbOne(4).pbOne(2).pbOne(1) == "قائمة"
  let aapt = findExe("aapt2")
  if aapt.len > 0:
    let dir = getTempDir() / "retro-adaptive-" & $getCurrentProcessId()
    createDir(dir)
    var z: ZipFile
    let man = XNode(name: "manifest", attrs: @[
      XAttr(name: "package", kind: TString, str: "org.retro.t"),
      iAttr("versionCode", 0x0101021b, 1)],
      kids: @[XNode(name: "application", attrs: @[iAttr("icon", 0x01010002, int(IconRes), TRef)])])
    z.addFile("AndroidManifest.xml", axml(man))
    z.addFile("resources.arsc", resourceTable("org.retro.t", o), compress = false)
    z.addFile(IconPath, iconPng(48), compress = false)
    for p in [IconFgPath, IconBgPath, BannerPath]: z.addFile(p, iconPng(48), compress = false)
    z.addFile(AdaptiveIcon, axml(ax))
    z.addFile(ShortcutsXml, axml(sx))
    writeFile(dir / "a.apk", z.finish.toStr)
    let (res, c1) = execCmdEx(quoteShellCommand([aapt, "dump", "resources", dir / "a.apk"]))
    doAssert c1 == 0 and "anydpi-v26" in res and "nodpi" in res and "string/shortcut1" in res, res
    removeDir(dir)
  echo "apk: the adaptive icon, a TV's banner, the shortcuts ok"

# ---- Android libraries (--aar): their manifests, resources and R classes (0.99) -------------------

block androidLibraries:
  let dir = getTempDir() / "retro-aar-" & $getCurrentProcessId()
  createDir(dir)
  var w = newZipWriter()
  w.addFile("AndroidManifest.xml", """<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android"
    xmlns:tools="http://schemas.android.com/tools" package="org.lib.cast">
  <uses-sdk android:minSdkVersion="21" />
  <uses-permission android:name="android.permission.INTERNET" />
  <uses-permission android:name="${applicationId}.PRIVATE" />
  <application>
    <service android:name="org.lib.cast.Media" android:exported="false" tools:ignore="Foo" />
    <receiver android:name="org.lib.cast.Gone" tools:node="remove" />
    <meta-data android:name="org.lib.cast.OPTIONS" android:value="@string/lib_name" />
  </application>
</manifest>""")
  w.addFile("res/values/values.xml", """<resources><string name="lib_name">Cast</string>
<color name="lib_color">#ff102030</color></resources>""")
  writeFile(dir / "cast.aar", w.finish)
  var a = openAar(dir / "cast.aar", dir / "work", "org.retro.t")
  doAssert a.pkg == "org.lib.cast" and a.hasRes
  doAssert a.inManifest.len == 2 and "org.retro.t.PRIVATE" in a.inManifest[1], $a.inManifest
  doAssert a.inApp.len == 2 and "tools:" notin a.inApp[0] and "Gone" notin a.inApp.join, $a.inApp
  # (a binary manifest read back as retroapk's own tree)
  let back = fromBinaryXml(axml(XNode(name: "manifest", kids: @[
    XNode(name: "uses-permission", attrs: @[sAttr("name", 0x01010003, "a.B")]),
    XNode(name: "application", kids: @[XNode(name: "service", attrs: @[bAttr("exported", 0x01010010, false)])])])).toStr)
  doAssert back.name == "manifest" and back.kids.len == 2 and back.kids[1].kids[0].name == "service" and
           back.kids[1].kids[0].attrs[0].resId == 0x01010010'u32
  let aapt = sdkTool("RETRO_AAPT2", ["aapt2"], "build-tools")
  let jar = androidJar()
  if aapt.len > 0 and jar.len > 0:
    # the library's resources linked with the app's: the app's keep their ids
    let o = ResOptions(widget: true, shortcuts: @["New"])
    let sx = shortcutsXml(o, "org.retro.t", ["new"])
    let l = linkAars(@[a], o, "org.retro.t", 24, 36, @[], @[(ShortcutsXml, sx)], iconPng(48),
                     dir / "work", aapt, jar, false)
    doAssert l.resources.len > 0 and l.files.anyIt(it[0] == ShortcutsXml and it[1] == axml(sx).toStr)
    var m = l.manifest
    doAssert m.kids.anyIt(it.name == "uses-permission") and
             m.kids.anyIt(it.name == "application" and it.kids.len == 2)
    let r = readFile(l.rDir / "org" / "lib" / "cast" / "R.java")
    doAssert "lib_name" in r, r
    var z: ZipFile
    z.addFile("AndroidManifest.xml", axml(m))
    z.addFile("resources.arsc", l.resources.toBytes, compress = false)
    for (p, d) in l.files: z.addFile(p, d.toBytes)
    writeFile(dir / "l.apk", z.finish.toStr)
    let (res, code) = execCmdEx(quoteShellCommand([aapt, "dump", "resources", dir / "l.apk"]))
    doAssert code == 0 and "0x7f040001 xml/shortcuts" in res and "0x7f020000 id/box" in res and
             "string/lib_name" in res, res
    echo "apk: an Android library linked (aapt2)"
  removeDir(dir)
  echo "apk: Android libraries ok"

# ---- (0.99.1) a library manifest's placeholders, the manifest merger, libraries from Maven, R8 ------

block libraries0991:
  let dir = getTempDir() / "retro-lib-" & $getCurrentProcessId()
  createDir(dir)
  # --placeholder: a library manifest's ${key}
  var w = newZipWriter()
  w.addFile("AndroidManifest.xml", """<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="org.lib.auth">
  <application><activity android:name="org.lib.auth.Redirect" android:exported="true">
    <intent-filter><data android:scheme="${appAuthRedirectScheme}" /></intent-filter></activity>
  </application></manifest>""")
  writeFile(dir / "auth.aar", w.finish)
  let a = openAar(dir / "auth.aar", dir / "work", "org.retro.t", @[("appAuthRedirectScheme", "net.foxoman.t")])
  doAssert "net.foxoman.t" in a.inApp[0] and "${" notin a.inApp[0], $a.inApp
  # the merger: a library's element into the app's of the same name -- its attributes added, the
  # app's kept where both have one, tools:node="remove" taking both out, tools: attributes gone
  var m = XNode(name: "manifest", kids: @[XNode(name: "application")])
  discard m.mergeEntries(parseManifestEntries("""
provider android:name=androidx.core.content.FileProvider android:authorities=org.retro.t.files tools:replace=android:authorities
  meta-data android:name=android.support.FILE_PROVIDER_PATHS android:resource=@0x7f050000
receiver android:name=org.lib.Boot tools:node=remove
"""))
  let lib = parseManifestEntries("""
provider android:name=androidx.core.content.FileProvider android:authorities=lib.files android:exported=false android:grantUriPermissions=true
receiver android:name=org.lib.Boot android:exported=true
service android:name=org.lib.Sync
""")
  doAssert m.mergeEntries(lib) == 1                       # (the service: the others were there)
  withoutToolsAttrs(m)
  let app = m.kids[0]
  doAssert app.kids.len == 2 and app.kids[0].name == "provider" and app.kids[1].name == "service", $app.kids.mapIt(it.name)
  let prov = app.kids[0]
  doAssert prov.attrs.anyIt(it.name == "authorities" and it.str == "org.retro.t.files") and
           prov.attrs.anyIt(it.name == "exported") and prov.attrs.anyIt(it.name == "grantUriPermissions") and
           not prov.attrs.anyIt(it.name.startsWith("tools:")) and prov.kids.len == 1, $prov.attrs.mapIt(it.name)
  doAssert manifestClasses(m) == @["androidx.core.content.FileProvider", "org.lib.Sync"], $manifestClasses(m)
  echo "apk: --placeholder, the manifest merger ok"
  # --maven: a repository of the test's own -- a library needing two, one of them needing a newer
  # version of the other's; a version from its parent's properties
  let repo = dir / "repo"
  proc pom(g, a, v, packaging: string; deps: openArray[(string, string, string)]; parent = ""): string =
    result = "<project><groupId>" & g & "</groupId><artifactId>" & a & "</artifactId><version>" & v &
             "</version><packaging>" & packaging & "</packaging>" & parent & "<dependencies>"
    for (dg, da, dv) in deps:
      result.add "<dependency><groupId>" & dg & "</groupId><artifactId>" & da & "</artifactId><version>" & dv &
                 "</version></dependency>"
    result.add "<dependency><groupId>t</groupId><artifactId>tests</artifactId><version>1</version><scope>test</scope></dependency>"
    result.add "</dependencies></project>"
  proc put(g, a, v, ext, text: string) =
    let d = repo / g.replace('.', '/') / a / v
    createDir(d)
    writeFile(d / a & "-" & v & "." & ext, text)
  put("org.t", "app", "1.0", "pom", pom("org.t", "app", "1.0", "aar", [("org.t", "dep", "1.0"), ("org.t", "mid", "${mid.version}")],
      "<parent><groupId>org.t</groupId><artifactId>parent</artifactId><version>1</version></parent>"))
  put("org.t", "parent", "1", "pom", "<project><properties><mid.version>3.1</mid.version></properties></project>")
  put("org.t", "app", "1.0", "aar", "x")
  put("org.t", "mid", "3.1", "pom", pom("org.t", "mid", "3.1", "jar", [("org.t", "dep", "[1.10]")]))
  put("org.t", "mid", "3.1", "jar", "x")
  for v in ["1.0", "1.9", "1.10"]:
    put("org.t", "dep", v, "pom", pom("org.t", "dep", v, "jar", []))
    put("org.t", "dep", v, "jar", "x")
  putEnv("RETRO_MAVEN_REPOS", "file://" & repo)
  putEnv("RETRO_MAVEN_CACHE", dir / "cache")
  let got = resolveMaven(@["org.t:app:1.0", "org.t:dep:1.9"])
  let names = got.mapIt(it[0].artifact & ":" & it[0].version).sorted
  doAssert names == @["app:1.0", "dep:1.10", "mid:3.1"], $names
  doAssert got.anyIt(it[1].endsWith("app-1.0.aar")) and fileExists(dir / "cache" / "org/t/dep/1.10/dep-1.10.jar")
  # (0.99.52: a repository's "too many requests" is no "none there")
  doAssert notThere("curl: (22) The requested URL returned error: 404") and
           not notThere("curl: (22) The requested URL returned error: 429") and not notThere("curl: (6) Could not resolve host: x")
  doAssert newerVersion("1.10", "1.9") and newerVersion("1.0", "1.0-beta01") and not newerVersion("1.0-rc1", "1.0")
  # (0.99.3) --maven-repo: a folder as it is, asked before the others (theirs lack it all here)
  putEnv("RETRO_MAVEN_REPOS", "file://" & dir / "none")
  putEnv("RETRO_MAVEN_CACHE", dir / "cache2")
  mavenRepoArgs = @[repo]
  let got2 = resolveMaven(@["org.t:app:1.0"])
  doAssert got2.mapIt(it[0].artifact).sorted == @["app", "dep", "mid"], $got2.mapIt(it[0].artifact)
  mavenRepoArgs.setLen(0)
  # (0.99.4) --maven-mirror: all of it fetched once into a folder; then --maven-repo:it --offline
  # with no other repository reachable and an empty cache: from the folder alone
  putEnv("RETRO_MAVEN_REPOS", "file://" & repo)
  putEnv("RETRO_MAVEN_CACHE", dir / "cache3")
  doAssert mirrorMaven(@["org.t:app:1.0"], dir / "mirror") >= 7
  doAssert fileExists(dir / "mirror" / "org/t/parent/1/parent-1.pom") and
           fileExists(dir / "mirror" / "org/t/dep/1.10/dep-1.10.jar") and
           fileExists(dir / "mirror" / "org/t/app/1.0/app-1.0.aar")
  delEnv("RETRO_MAVEN_REPOS")                       # (the network's, as by default)
  putEnv("RETRO_MAVEN_CACHE", dir / "cache4")
  mavenRepoArgs = @[dir / "mirror"]
  mavenOffline = true
  doAssert mavenRepos() == @[dir / "mirror"], $mavenRepos()
  let got3 = resolveMaven(@["org.t:app:1.0"])
  doAssert got3.mapIt(it[0].artifact & ":" & it[0].version).sorted == @["app:1.0", "dep:1.10", "mid:3.1"]
  mavenOffline = false
  # (0.99.53: Maven Central that does not answer -- no one at that port --: its mirror)
  putEnv("RETRO_MAVEN_CACHE", dir / "cache5")
  let central = mavenCentral
  mavenCentral = ["http://127.0.0.1:9/maven2", "file://" & repo]
  mavenRepoArgs = @[dir / "none"]
  doAssert mavenFile(("org.t", "mid", "3.1"), "jar").endsWith("mid-3.1.jar") and mavenRepos()[^1] == "file://" & repo
  mavenCentral = central
  mavenRepoArgs.setLen(0)
  delEnv("RETRO_MAVEN_REPOS")
  delEnv("RETRO_MAVEN_CACHE")
  echo "apk: --maven (what each needs, the newest asked for; --maven-repo, a folder; " &
       "--maven-mirror, --offline) ok"
  # --shrink: R8 leaves out what nothing keeps
  let javac = findExe("javac")
  if r8Command().len > 0 and javac.len > 0 and androidJar().len > 0:
    createDir(dir / "src" / "org" / "lib")
    writeFile(dir / "src" / "org" / "lib" / "Used.java", "package org.lib; public class Used { public Used() {} }")
    writeFile(dir / "src" / "org" / "lib" / "Unused.java", "package org.lib; public class Unused { public int x() { return 1; } }")
    createDir(dir / "cls")
    doAssert execCmd(quoteShellCommand([javac, "-nowarn", "-source", "8", "-target", "8", "-Xlint:-options", "-d", dir / "cls",
                                        dir / "src" / "org" / "lib" / "Used.java",
                                        dir / "src" / "org" / "lib" / "Unused.java"])) == 0
    zipFolder(dir / "cls", dir / "lib.jar")
    createDir(dir / "w2")
    let dex = aarDex(@[jarAar(dir / "lib.jar")], "", dir / "w2", androidJar(), 24, true, @["org.lib.Used"])
    doAssert dex.len == 1 and "Lorg/lib/Used;" in dex[0] and "Lorg/lib/Unused;" notin dex[0]
    echo "apk: --shrink (R8) ok"
  else: echo "apk: (no R8, javac or android.jar here: --shrink not checked)"
  removeDir(dir)

block:
  # (0.99.7: --variant:NAME -- its own Java folder where there is one, its version and flag)
  let dir = getTempDir() / "retroapk-variant"
  removeDir(dir)
  createDir(dir / "java" / "kitplayer")
  createDir(dir / "glue-kitplayer")
  createDir(dir / "plain")
  var javas = @[dir / "java", dir / "glue", dir / "plain"]
  var version = "2.5.5"
  var flags: seq[string]
  applyVariant("kitplayer", javas, version, flags)
  doAssert javas == @[dir / "java" / "kitplayer", dir / "glue-kitplayer", dir / "plain"], $javas
  doAssert version == "2.5.5-kitplayer" and flags == @["-d:variant_kitplayer"], version & " " & $flags
  var same = @[dir / "java"]
  var v2 = "1.0"
  var f2: seq[string]
  applyVariant("", same, v2, f2)
  doAssert same == @[dir / "java"] and v2 == "1.0" and f2.len == 0
  removeDir(dir)
  echo "apk: --variant (its Java folder, version and flag) ok"

block home:
  # (0.99.40, Kaff) --home: the activity answers Home beside its icon; a launcher's attributes are
  # ones manifest.txt may use
  var a = XNode(name: "activity")
  makeHome(a)
  doAssert a.kids.len == 1 and a.kids[0].name == "intent-filter"
  var cats: seq[string]
  for k in a.kids[0].kids: cats.add k.attrs[0].str
  doAssert cats == @["android.intent.action.MAIN", "android.intent.category.HOME",
                     "android.intent.category.DEFAULT"], $cats
  var names: seq[string]
  for at in a.attrs: names.add at.name
  doAssert names == @["clearTaskOnLaunch", "stateNotNeeded"], $names
  let e = parseManifestEntries("activity-alias android:name=org.me.Home " &
    "android:targetActivity=org.retro.RetroActivity android:stateNotNeeded=true " &
    "android:clearTaskOnLaunch=true android:excludeFromRecents=true android:exported=true")
  doAssert e.len == 1 and e[0].attrs.len == 6
  doAssert e[0].attrs[1].resId == 0x01010202'u32 and e[0].attrs[1].str == "org.retro.RetroActivity"
  doAssert e[0].attrs[2].resId == 0x01010016'u32 and e[0].attrs[2].kind == TBool
  doAssert e[0].attrs[3].resId == 0x01010015'u32 and e[0].attrs[4].resId == 0x01010017'u32
  echo "apk: --home and a launcher's manifest attributes ok"

# ---- (0.99.58) the app's name by language: --name:ar:... ----
doAssert nameIn("Naqra") == ("", "Naqra")
doAssert nameIn("ar:\u0646\u0642\u0631\u0629") == ("ar", "\u0646\u0642\u0631\u0629")
doAssert nameIn("zh-tw:X") == ("zh-TW", "X") and nameIn("zh_TW:X") == ("zh-TW", "X") and nameIn("ckb:X") == ("ckb", "X")
doAssert nameIn("Retro: Files") == ("", "Retro: Files") and nameIn("to: do") == ("", "to: do") and nameIn("x:y") == ("", "x:y")
doAssert langsOf("he") == @["he", "iw"] and langsOf("ar") == @["ar"] and langsOf("id-ID") == @["id-ID", "in-ID"]
block:
  let o = ResOptions(shortcuts: @["New"], name: "Naqra", names: @[("ar", "\u0646\u0642\u0631\u0629"), ("ckb", "K"), ("zh-TW", "Z")])
  doAssert resId(o, "string", "app_name") == resId(o, "string", "shortcut0") + 1
  doAssert configBytes(rcAny, "ar")[8 .. 11] == @[byte('a'), byte('r'), 0'u8, 0'u8]
  doAssert configBytes(rcAny, "zh-TW")[8 .. 11] == @[byte('z'), byte('h'), byte('T'), byte('W')]
  # (three letters packed in two bytes, as Android's own does: c k b)
  doAssert configBytes(rcAny, "ckb")[8 .. 9] == @[0x85'u8, 0x42'u8]
  let table = resourceTable("org.retro.nm", o)
  let (values, res) = apkRead.resources(table.toStr)
  privateAccess(apkRead.ResValue)
  var said: seq[(string, string)]
  for v in res[uint32(resId(o, "string", "app_name"))]: said.add (v.language, values[int(v.data)])
  doAssert ("", "Naqra") in said and ("ar", "\u0646\u0642\u0631\u0629") in said, $said
  let pb = protoResources("org.retro.nm", o).toStr
  doAssert "\x1a\x02ar" in pb and "\x1a\x05zh-TW" in pb and "\u0646\u0642\u0631\u0629" in pb
echo "apk: a name for each language ok"
