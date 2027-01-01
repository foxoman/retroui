## An app's APK built as retroapk builds one without the NDK (0.99.13):
## --toolchain:clang, a clang with lld and the Android sysroot retroapk
## carries. A C file of the kit's that needs a header the sysroot lacks
## (0.99.12's vkvideo_android.c and vulkan/vulkan.h) fails here, in the
## kit's own run, not on the computer of whoever has no NDK.

import std/[os, osproc, strutils]
import ../src/retroapk {.all.}
import retroui/[zip, apkinfo]

if clangCandidates().len == 0:
  # (the CI installs them: there a skip would hide what this is for)
  doAssert getEnv("CI").len == 0, "no clang with lld on the CI (sh tools/apt.sh clang lld)"
  echo "test_apkclang: skipped (no clang with lld here)"
  quit 0
# (ccache's folder of links first on the PATH, as the CI runs the tests: a link kept, never
# ccache itself -- given clang's arguments, it took --target for its own)
for (cc, lld) in clangCandidates():
  doAssert not cc.extractFilename.startsWith("ccache"), cc
  # (and lld by the name that links: Debian's ld.lld is a link to lld, which by its own name won't)
  doAssert lld.extractFilename.startsWith("ld.lld"), lld

let root = currentSourcePath.parentDir.parentDir
let dir = getTempDir() / "retro-test-apkclang-" & $getCurrentProcessId()
removeDir(dir)
createDir(dir)
let tool = dir / "retroapk".addFileExt(ExeExt)
doAssert execCmd(quoteShellCommand([getCurrentCompilerExe(), "c", "--hints:off", "-d:release",
  "--nimcache:" & dir / "cache", "-o:" & tool, root / "src" / "retroapk.nim"])) == 0
# (its own sysroot, unpacked from the one in this retroapk, and its own build folder: what
# an earlier run or $RETRO_SYSROOT_DIR left is not what is tested)
putEnv("RETRO_SYSROOT_DIR", dir / "sysroot")
let apk = dir / "hello.apk"
# (0.99.59: files the app brings, one of them kept as it is)
createDir(dir / "files" / "sets")
writeFile(dir / "files" / "notes.txt", repeat("the same line\n", 400))
writeFile(dir / "files" / "sets" / "big.pack", repeat("the same line\n", 400))
let (o, code) = execCmdEx(quoteShellCommand([tool, root / "examples" / "hello.nim",
  "--files:" & dir / "files", "--store:*.pack",
  "--toolchain:clang", "--abi:arm64-v8a,x86_64", "--work:" & dir / "work", "--out:" & apk]))
doAssert code == 0 and fileExists(apk), o
doAssert "no NDK" in o, "built with clang and the sysroot: " & o
let z = readFile(apk)
var held: seq[(string, int, int)]
for e in zipEntries(apk):
  if e.name.startsWith("assets/") and "retro-symbols" notin e.name: held.add (e.name, int(e.size), int(e.packed))
doAssert held.len == 2 and held[0][0] == "assets/notes.txt" and held[0][2] < held[0][1] div 10, $held
doAssert held[1][0] == "assets/sets/big.pack" and held[1][2] == held[1][1] and repeat("the same line\n", 400) in z, $held
for abi in ["arm64-v8a", "x86_64"]:
  doAssert "lib/" & abi & "/libmain.so" in z, abi
# (0.99.61, from Daftar) a release's native code with its guards: a stack smashed is seen; on arm64 signed return
# addresses, and the library saying each branch lands at a marked place -- one object without the mark takes it away
proc library(abi: string): string =
  for e in zipEntries(apk):
    if e.name == "lib/" & abi & "/libmain.so": return readEntry(apk, e)
doAssert "__stack_chk_fail" in library("arm64-v8a") and "__stack_chk_fail" in library("x86_64"), "the stack protector"
doAssert landingsMarked(library("arm64-v8a")) and not landingsMarked(library("x86_64")), "branch landings marked: " & o

# (0.99.58) an app that calls EGL, OpenGL ES, OpenSL ES, AAudio, zlib, a codec...: built with what retroapk carries (min-sdk 26:
# AAudio and the hardware buffers came with Android 8); for Android 7 AAudio is said to be wanting
block:
  let more = dir / "libs.apk"
  proc libs(sdk: string): (string, int) = execCmdEx(quoteShellCommand([tool, root / "tests" / "android" / "libscheck.nim",
    "--toolchain:clang", "--min-sdk:" & sdk, "--abi:arm64-v8a", "--nim:--path:" & root / "src", "--work:" & dir / "work3", "--out:" & more]))
  let (o, code) = libs("26")
  doAssert code == 0 and fileExists(more) and "no NDK" in o, o
  let (p, wrong) = libs("24")
  doAssert wrong != 0 and "aaudio" in p, p

# (0.99.57) what a failed build wanted of Android
doAssert lackingIn("a.c:3:10: fatal error: 'SLES/OpenSLES.h' file not found\n#include") == "SLES/OpenSLES.h"
doAssert lackingIn("ld.lld: error: unable to find library -lOpenSLES\nclang: error") == "libOpenSLES"
doAssert lackingIn("ld.lld: error: undefined symbol: AThing_new\n>>> referenced by") == "AThing_new"
doAssert lackingIn("app.nim(3, 1) Error: undeclared identifier: 'x'") == ""

when defined(linux):
  # (0.99.57) with an NDK on the machine and nothing said, retroapk's own is taken all the same -- GitHub's machines
  # have one --, and the NDK where the app wants what the sysroot has not: a header here. The NDK is made up: the
  # same Clang by the NDK's name, with that header
  let ndk = dir / "ndk"
  let bin = ndk / "toolchains" / "llvm" / "prebuilt" / "linux-x86_64" / "bin"
  createDir(bin)
  createDir(ndk / "more" / "ndkonly")
  writeFile(ndk / "more" / "ndkonly" / "thing.h", "#define THING 7\n")
  let made = bin / "aarch64-linux-android24-clang"
  writeFile(made, "#!/bin/sh\nfor a in \"$@\"; do if [ \"$a\" = -c ]; then exec '" &
    dir / "work" / "toolchain" / "arm64-v8a-clang-cc" & "' -I'" & ndk / "more" & "' \"$@\"; fi; done\n" &
    "exec '" & dir / "work" / "toolchain" / "arm64-v8a-clang-ld" & "' \"$@\"\n")
  setFilePermissions(made, {fpUserRead, fpUserWrite, fpUserExec})
  putEnv("ANDROID_NDK_HOME", ndk)
  delEnv("RETRO_ANDROID_TOOLCHAIN")
  proc built(app: string; flags: varargs[string]): string =
    let (o, code) = execCmdEx(quoteShellCommand(@[tool, app, "--abi:arm64-v8a", "--tiny", "--nim:--path:" & root / "src",
      "--work:" & dir / "work2", "--out:" & apk] & @flags))
    doAssert code == 0, o
    o
  let plain = built(root / "examples" / "hello.nim")
  doAssert "no NDK" in plain and "(NDK " notin plain, plain
  doAssert not landingsMarked(library("arm64-v8a")), "--tiny: without the guards"
  discard built(root / "examples" / "hello.nim", "--harden")
  doAssert landingsMarked(library("arm64-v8a")), "--tiny --harden: with them"
  writeFile(dir / "wants.nim", "import retroui\n{.emit: \"\"\"#include <ndkonly/thing.h>\nint thing(void) { return THING; }\n\"\"\".}\n" &
    "proc thing(): cint {.importc, nodecl.}\napp \"Wants\", 200, 100:\n  label $thing()\n")
  let wants = built(dir / "wants.nim")
  doAssert "have no ndkonly/thing.h: once more, with the NDK" in wants and "(NDK " in wants, wants
  doAssert "(NDK " in built(root / "examples" / "hello.nim", "--toolchain:ndk"), "asked for, it is the NDK"
removeDir(dir)
echo "test_apkclang: ok"
