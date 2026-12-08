## An app's APK built as retroapk builds one without the NDK (0.99.13):
## --toolchain:clang, a clang with lld and the Android sysroot retroapk
## carries. A C file of the kit's that needs a header the sysroot lacks
## (0.99.12's vkvideo_android.c and vulkan/vulkan.h) fails here, in the
## kit's own run, not on the computer of whoever has no NDK.

import std/[os, osproc, strutils]
import ../src/retroapk {.all.}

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
let (o, code) = execCmdEx(quoteShellCommand([tool, root / "examples" / "hello.nim",
  "--toolchain:clang", "--abi:arm64-v8a,x86_64", "--work:" & dir / "work", "--out:" & apk]))
doAssert code == 0 and fileExists(apk), o
doAssert "no NDK" in o, "built with clang and the sysroot: " & o
let z = readFile(apk)
for abi in ["arm64-v8a", "x86_64"]:
  doAssert "lib/" & abi & "/libmain.so" in z, abi
removeDir(dir)
echo "test_apkclang: ok"
