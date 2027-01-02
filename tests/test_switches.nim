## The kit's RETRO_* switches from the app's code (0.99.7, `retroui/switches`): each switch the kit
## reads as it runs is in `retroSwitches`, with a proc that sets it; each proc there is one; each
## named one sets its variable.

import std/[os, strutils, sets]
import retroui/switches

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

let root = currentSourcePath().parentDir.parentDir
var read: HashSet[string]
var source = ""
for f in walkDirRec(root / "src" / "retroui"):
  if f.endsWith(".nim"):
    let t = readFile(f)
    source.add t
    var i = 0
    while true:
      i = t.find("getEnv(\"RETRO_", i)
      if i < 0: break
      let e = t.find('"', i + 8)
      read.incl t[i + 8 ..< e]
      i = e
# (switches of the tools, of tests and of what builds the apps: not the app's to set)
const notApps = ["RETRO_SMOKE", "RETRO_SMOKE_OUT", "RETRO_SMOKE_SEED", "RETRO_SMOKE_STAY", "RETRO_SCRIPT",
                 "RETRO_SNAPSHOT", "RETRO_PLAY", "RETRO_DRIVE", "RETRO_PLAYER", "RETRO_TEST_LOOP",
                 "RETRO_TEST_LOOP_FD", "RETRO_KEEP_STATE", "RETRO_WINDOW_STATE", "RETRO_WINDOW_STATE_FOR",
                 "RETRO_HELD_LOG", "RETRO_DEVICE_MB", "RETRO_MODELS", "RETRO_FONTS", "RETRO_BLENDER",
                 "RETRO_HTTP_CURL_COMMAND", "RETRO_MAIL_ISPDB", "RETRO_MAIL_DOH", "RETRO_DNS", "RETRO_NET_GPU",
                 "RETRO_KMS_CARD", "RETRO_KMS_MODE", "RETRO_FBDEV", "RETRO_FB_GRAB", "RETRO_FB_INPUT",
                 "RETRO_FB_FILE", "RETRO_WEB_TOOLS", "RETRO_3D_DEBUG", "RETRO_IC", "RETRO_KEYS",
                 "RETRO_SYSROOT_DIR", "RETRO_NDK_DIR", "RETRO_NDK_URL", "RETRO_ANDROID_CC",
                 "RETRO_ANDROID_TOOLCHAIN", "RETRO_ANDROID_JAR", "RETRO_R8_JAR", "RETRO_MAVEN_REPOS",
                 "RETRO_MAVEN_CACHE", "RETRO_TIMESTAMP", "RETRO_UPDATE_KEY", "RETRO_JOBS", "RETRO_SYSTEM_CONTRAST",
                 "RETRO_TEST_GPU_API", "RETRO_GOLDEN_WRITE", "RETRO_LIVE_GPU_NEED", "RETRO_SECRETS",
                 "RETRO_HOT_DIR", "RETRO_POLKIT_ACTIONS", "RETRO_VULKAN_UPRIGHT", "RETRO_VULKAN_TURN",
                 "RETRO_EDITOR", "RETRO_TEXT_WRITE", "RETRO_CHECK",   # (0.99.34: the programmer's editor, a test's)
                 "RETRO_IME",   # (0.99.50: a keyboard tried on the computer that makes it)
                 "RETRO_SOUND_STREAM", "RETRO_SCREEN_HZ", "RETRO_ALSA_DEVICE", "RETRO_APPIMAGE_DIR"]   # (0.99.62: a machine's, a test's; the packer's)
var named: HashSet[string]
for s in retroSwitches: named.incl s.name
var missing: seq[string]
for r in read:
  if r notin named and r notin notApps: missing.add r
check missing.len == 0, "each switch the kit reads as it runs has a proc (" & $missing & ")"
var noProc: seq[string]
for s in retroSwitches:
  if ("proc " & s.procName & "*") notin source and ("template " & s.procName & "*") notin source and
     ("var " & s.procName & "*") notin source:
    noProc.add s.procName
check noProc.len == 0, "each switch's proc is there (" & $noProc & ")"
setDriver("wayland")
setVulkanMailbox()
setGpuKeep(false)
setPseudoText()
setWorkerThreads(3)
check getEnv("RETRO_DRIVER") == "wayland" and getEnv("RETRO_VULKAN_MAILBOX") == "1" and
      getEnv("RETRO_GPU_KEEP") == "0" and getEnv("RETRO_LANG") == "pseudo" and getEnv("RETRO_THREADS") == "3",
      "the procs set their switches"
setGpuKeep(true)
setVulkanMailbox(false)
setWorkerThreads(0)
check not existsEnv("RETRO_GPU_KEEP") and not existsEnv("RETRO_VULKAN_MAILBOX") and not existsEnv("RETRO_THREADS"),
      "...and take them away (the default again)"
var raised = false
try: setSwitch("RETRO_NONE", "1")
except ValueError: raised = true
check raised, "a name that is not a switch: ValueError"
echo "switches: ", passed, " checks passed"
