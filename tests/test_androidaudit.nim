## What the audit against Google's Android skills changed (0.95, docs/android-audit.md), read
## from the Java every APK carries, the Android glue and the APK builder -- none of it runs off a
## phone: APKs made for Android 16 (Google Play's floor), Back as Android 16 sends it (not as a
## key) to the activity, a web page's window and a video's full screen; a camera's cutout kept
## clear; the mouse's pointer shown on Android; a release APK's start taking only the RETRO_
## settings of its look; a notification's or a widget's button taken only with the app's own key;
## Android's text size at its body's 16 sp (larger sizes growing less, as Android's own).

import std/[os, strutils]
import retroui/uirelays/screen

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

let root = currentSourcePath.parentDir.parentDir
proc src(path: string): string = readFile(root / path)

let act = src("tools/android/RetroActivity.java")
let web = src("tools/android/RetroWeb.java")
let widget = src("tools/android/RetroWidget.java")
let system = src("tools/android/RetroSystem.java")
let generic = src("src/retroui/uirelays/drivers/android/UiRelaysActivity.java")
let glue = src("src/retroui/uirelays/drivers/android_glue.c")
let driver = src("src/retroui/uirelays/drivers/android_driver.nim")
let apk = src("src/retroapk.nim")
let core = src("src/retroui/core.nim")

# ---- Android 16 ------------------------------------------------------------------------------------

check "targetSdk = 36" in apk, "an APK is made for Android 16 (API 36), Google Play's floor"
check "--target-sdk:N" in apk and "default 36" in apk, "...and its help says so"
check "bAttr(\"enableOnBackInvokedCallback\", 0x0101066c, true)" in apk,       # (0.99.54: Android 13 to 15 too)
      "no opting out of Android 16's Back: the app takes it as Android 16 sends it, from Android 13 on"

# ---- Back --------------------------------------------------------------------------------------------

check "getOnBackInvokedDispatcher" in act and "registerOnBackInvokedCallback" in act and
      "OnBackInvokedCallback" in act, "the activity listens for Back as Android 13 on says it"
check "nativeKey(4, true)" in act and "nativeKey(4, false)" in act,
      "...and gives it to the app as the Back key always came (pressed, let go)"
check "SDK_INT < 33" in act, "...only where Android has it (13 on)"
check "findOnBackInvokedDispatcher" in act and "onBackOfView" in act,
      "a view in a window of its own: Back from that window's own dispatcher"
check web.count("RetroActivity.onBackOfView(") == 2,
      "a web page's window and a video's full screen: Back too (its page before, the full screen left)"
check "void back()" in web and "if (e.getAction() == KeyEvent.ACTION_UP) back();" in web,
      "...the same as their Back key did"
check "listenBack()" in generic and "nativeKey(4, true)" in generic,
      "uirelays' own activity: Back as Android 16 sends it"

# ---- the screen's cutout -------------------------------------------------------------------------------

check "getDisplayCutout" in act and "cutoutInsets(in, windowInsets)" in act,
      "a camera's cutout: its safe margins over the bars' (Android 15 lays every app under it)"
check "getDisplayCutout" in generic, "...in uirelays' activity too"

# ---- the mouse's pointer ---------------------------------------------------------------------------------

proc typesOf(java: string): int =
  let at = java.find("final int[] types = {")
  doAssert at >= 0
  let close = java.find('}', at)
  java[at ..< close].split(',').len
check typesOf(act) == ord(high(CursorKind)) + 1 and typesOf(generic) == ord(high(CursorKind)) + 1,
      "a pointer for each of the app's cursors (" & $(ord(high(CursorKind)) + 1) & ")"
check "\"pointer\", \"(I)V\"" in glue and "uirelays_pointer" in glue and
      "urPointer" in driver and "windowRelays.setCursor" in driver,
      "the driver's cursor reaches the activity's pointer"
check "(not ui.touch or ui.hovering)" in core,
      "a touch screen's mouse sets the pointer too (Android is a touch screen with a mouse on it)"
check "finger || (g.pointerMethod && g_mouse) ? 0 : 1" in glue,
      "a mouse's hover goes through the window's views too (they show the pointer), a finger's as well: a screen reader's"

# ---- what other apps can start it with -------------------------------------------------------------------

check "debuggable || lookSetting(k)" in act, "a release APK: only the look's RETRO_ settings from its start"
let looks = act[act.find("static boolean lookSetting") .. act.find("static void cutoutInsets")]
for k in ["RETRO_DRIVE", "RETRO_SCRIPT", "RETRO_PLAY", "RETRO_SNAPSHOT", "RETRO_HTTP_CURL_COMMAND",
          "RETRO_SECRETS_DIR", "RETRO_UPDATE_KEY", "RETRO_FONT\"", "RETRO_INSPECT", "RETRO_SMOKE"]:
  check k notin looks, k.strip(chars = {'"'}) & ": never from another app's start"
for k in ["RETRO_THEME", "RETRO_LOOK", "RETRO_SCALE"]:
  check k in looks, k & ": a look's, taken"
check "actionKey(this)" in act and "key.equals(actionKey(this))" in act and
      "it.putExtra(KeyExtra, actionKey(c))" in act and
      "it.putExtra(RetroActivity.KeyExtra, RetroActivity.actionKey(c))" in widget,
      "a notification's and a widget's buttons carry the app's key; an action without it is not taken"
check "SecureRandom" in act and "MODE_PRIVATE" in act, "...a key made once, kept in the app's own settings"

# ---- the text's size -------------------------------------------------------------------------------------

check "applyDimension(2, 16f, dm)" in system and "/ 15f" in system,
      "Android's text: its body's 16 sp at the person's font size, over the kit's 15"

echo "androidaudit: ", passed, " ok"
