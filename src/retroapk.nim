## retroapk -- build (and install) an Android APK from a retro app.
##
## No Gradle, no Java, no Android SDK: the manifest, the resource table,
## the icon, the zip and the signature are written by this program, and
## the small Java activity comes with it already compiled, and the APK is
## signed here too (RSA in plain Nim: no OpenSSL, no apksigner). It needs
## Nim and a C compiler for Android -- found, or fetched:
##
## * Termux on the phone or tablet itself: its clang (installed with `pkg`
##   when missing)
## * a desktop with the Android NDK ($ANDROID_NDK_HOME, the SDK's ndk/)
## * no NDK: any clang with lld (LLVM's installer on Windows, Homebrew's
##   llvm and lld on macOS, the system's on Linux and the BSDs) or zig, with
##   the Android sysroot that retroapk carries inside itself (headers, Vulkan's
##   too, crt objects, stub libraries, compiler-rt; about 1.3 MB, unpacked once into
##   ~/.retro/android-sysroot; tools/android/mksysroot.sh makes it)
## * none of these: the NDK is downloaded once into ~/.retro/ndk
##   (`--fetch-ndk` does it ahead; `RETRO_NDK_URL` points elsewhere)
##
## Usage:
##   retroapk app.nim [--name:"My App"] [--id:org.me.myapp] [--install]
##
## An app that brings Java of its own -- a service, a receiver, which
## Android starts only from a class its manifest declares -- gives it with
## `--java:DIR`: the folder's classes.dex (compiled ahead with javac and d8;
## examples/retrodns/glue/build-dex.sh) goes in as classes2.dex, and its
## manifest.txt's entries into the manifest. Nim calls the Java by
## reflection (retroui/native).
##
## Run `retroapk --help` for every option.

import std/[os, osproc, strutils, parseopt, algorithm, sequtils, tables, streams]
import std/unicode except strip   # (its strip cuts letters: docs/nim-bugs.md)
import std/[xmltree, xmlparser, strtabs, sets]
import retroui/[appicon, androiddex, rsa, zip, codec, parallel, buildjobs, gluemarks, symbolize, apkinfo, tinybuild, pgolearn, omnijar]
from retroui/apkinfo import xmlElements
from retroui/sign import jarSign, SignError

const Usage = """
retroapk -- build an Android APK from a retro app

  retroapk app.nim [options]

Options:
  --name:TEXT        app name on the launcher (default: file name)
  --name:ar:TEXT     (0.99.58) ... where the phone's language is Arabic; as often as
                     needed (ar, ckb, zh-TW): the launcher, Settings, the list
                     of keyboards. Any other language has --name's
  --id:PACKAGE       package id, e.g. org.me.myapp (default: org.retro.<file>)
  --version:X.Y      version name (default 1.0); --code:N version code (default 1)
  --variant:NAME     (0.99.7) one build of several of the same app (a player of
                     the kit's beside one of its own): its own cache of compiled
                     pieces, each --java:DIR taken from DIR/NAME or DIR-NAME
                     where there is one, "-NAME" after the version name, and
                     -d:variant_NAME for the app's code (`when defined(...)`)
  --icon:FILE.png    launcher icon (default: a drawn 3.1 window)
  --icon-fg:FILE.png --icon-bg:FILE.png|#RRGGBB   the icon's two layers for
                     Android 8 and later (an adaptive icon: 108 dp square, its
                     middle 72 dp always seen; the launcher cuts its own shape
                     round them); --icon stays the icon before Android 8
  --notify-icon:FILE.png   (0.99.51) the small icon of the app's notifications and
                     services: a shape on nothing (Android draws it in one color);
                     without it --icon-fg's shape, else the launcher icon, which
                     the status bar shows as a square
  --shortcut:"Label=action"   a shortcut on the app's icon (a long press on it;
                     repeatable, at most 4 shown): it starts the app, which gets
                     ("shortcut", action) from retroui/notify's notificationActions
  --tv               the app is on a TV box's home row too (Android TV's leanback
                     launcher; a touch screen not needed)
  --game-loop        the app runs as a Game Loop test (Firebase Test Lab, 0.99.4): its
                     scenario in RETRO_TEST_LOOP, its results' file open as the
                     descriptor in RETRO_TEST_LOOP_FD (scenario 2: drawn by Vulkan)
  --banner:FILE.png  its banner there (320 x 180; default: the icon)
  --abi:LIST         arm64-v8a (default), x86_64; comma separated (armeabi-v7a
                     and x86, 32-bit, build with the NDK only)
  --orientation:O    any (default), portrait, landscape (a phone's: Android 16
                     turns a tablet's and a big screen's as the person holds it)
  --permission:NAME  add a permission, e.g. INTERNET (repeatable); the ones
                     the app's code needs -- the camera, the microphone,
                     notifications, the place, a buzz, the network -- are
                     added by themselves (said as they are; the app asks
                     the user when the feature is first used)
  --no-auto-permissions  only the --permission ones
  --query:PACKAGE    an app this one needs to see installed (Android 11+;
                     repeatable; --storage adds com.termux)
  --storage          the app works with all the user's files (a file
                     manager): asks for "All files access"
  --java:DIR         the app's own Java: DIR/classes.dex (compiled ahead:
                     javac, then d8 or dx -- or, 0.99.9, when there is none,
                     DIR's .java compiled here: javac, the SDK's android.jar,
                     d8 or dx; DIR/stubs/ built against, not put in the APK)
                     goes in as classes2.dex, the
                     entries of DIR/manifest.txt into the manifest (a
                     service, a receiver; the file says how to write them),
                     and DIR/lib/<abi>/*.so beside the app's library (what
                     its Java loads: a decoder -- a folder of those alone
                     too: retro_exoplayer's libffmpegJNI.so); repeatable
  --manifest:FILE    entries for the manifest, as a manifest.txt is written
  --aar:FILE.aar     an Android library (or a folder of them; repeatable): its
                     classes (d8), its manifest's entries, its resources (linked
                     with the app's by aapt2, its R classes made: javac), its
                     native libraries and assets -- give its dependencies too
                     (the Android SDK's build-tools and a platform's android.jar,
                     found in $ANDROID_HOME, or $RETRO_AAPT2, $RETRO_D8 or
                     $RETRO_R8_JAR, $RETRO_ANDROID_JAR)
  --maven:G:A:V      a library from Google's Maven or Maven Central
                     (androidx.media3:media3-exoplayer:1.4.1; repeatable) and
                     what it needs, each at the newest version asked for,
                     fetched into a cache and put in as --aar (or a .jar)
  --maven-repo:R     one more repository for --maven, asked first: a URL, or
                     a folder laid out as a Maven repository (repeatable)
  --maven-mirror:DIR the --maven libraries and all they need -- their POMs,
                     .aar and .jar files -- fetched once into DIR, laid out as a
                     Maven repository, and nothing built: later builds take
                     them from there with --maven-repo:DIR --offline (a
                     computer or a CI with no network to the repositories)
  --offline          --maven from the folders (--maven-repo) and the cache
                     only: nothing asked of the network
  --shrink           the libraries' classes through R8: what nothing uses left
                     out (their own rules, the manifest's classes; nothing
                     renamed); name what your Java uses with --keep-rules
  --keep-rules:FILE  more ProGuard rules for --shrink (-keep class ...)
  --files:DIR        (0.99.59) the files the app brings with it, in the package's assets/
                     (retroui/mapfile's mapAsset; retrokit web, linux, mac, msix and
                     retroios take the same option)
  --store:PATTERN    (0.99.59) assets kept as they are, not deflated (*.pack; repeatable,
                     comma separated; with a / the whole path under assets/): read in
                     the package itself, nothing unpacked (retroui/mapfile's mapAsset)
  --placeholder:K=V  a library manifest's ${K} (beside ${applicationId})
  --background       the app checks while it is closed (retroui/bgcheck): its
                     job service, kept across reboots
  --boot             (0.99.34) the app's onBoot work runs as the device starts
                     (retroui/bgcheck's runAtBoot): its BOOT_COMPLETED receiver
  --tile:"Label=action"  (0.99.34) a tile in Quick Settings, up to three: its
                     press runs the app's onTile with the action (retroui/bgcheck),
                     the app sets it with tileState
  --share-target:TYPES  the app is in other apps' share sheets for these
                     kinds (comma separated: text/plain, image/*, */*); what
                     comes is retroui/system's sharedIn()
  --opens:TYPES      the app is in a file manager's "Open with" for these
                     kinds (comma separated MIME types; application/octet-stream
                     for files the system has no kind for, as IDML often is):
                     the file comes as sharedIn() does, with its document to
                     write back to when the other app allows it
  --links:LINKS      the app opens these links (comma separated): a scheme of
                     its own (myapp: myapp://song/12 opens it) or a web
                     address's start (https://foxoman.net/app); the link it
                     was opened with is retroui/device's takeLink()
  --pip              the app can go on in a small window over the others
                     (picture in picture: retroui/device's pictureInPicture)
  --home             (0.99.40) the app is a home screen, a launcher: it answers
                     Home (MAIN, HOME, DEFAULT), its task cleared when brought
                     back, nothing kept for the system to restore; Home pressed
                     while it is in front is retroui/system's homePressed()
  --ime              (0.99.50) the app is a keyboard (retroui/ime): Android's input
                     method, drawing in the keyboard's window in a process of its own;
                     opened from its icon it is an app, the keyboard's settings.
                     --ime:"en_US,ar": the languages it types, as the system lists them
                     (its first is what it is when none is said: en_US); from Android 8
                     (--min-sdk:26 by itself)
  --backup:off       (0.99.54) nothing the app keeps leaves the phone by itself: not in
                     Android's backup in the cloud, not to a new phone set up from this one.
                     Without it Android copies the app's folder (up to 25 MB)
  --backup-not:PATH  that file or folder of the app's own folder (`dataDir`) stays out of
                     both, the rest is copied: keys, what was typed (repeatable; a folder
                     ends in /)
  --overlay          the app floats its window over the other apps (retroui/
                     floating's setFloatingWindow: "Display over other apps";
                     added by itself when the code uses it)
  --float-only       the app is only a floating window: its activity is never
                     seen (see-through, no picture of its own); with --overlay
  --media-sessions   the app reads the other apps' media sessions (retroui/
                     mediasession's mediaSessions: the user gives it
                     "Notification access"; added by itself when the code
                     uses it), with INTERNET and the launchers' apps in
                     <queries> (a session's picture, its app's icon)
  --widget           the app has a widget for the home screen: its icon, a
                     title, a line and two buttons, which the app sets
                     (retroui/system's homeWidget)
  --cleartext        the app may use plain http:// addresses (a browser, a
                     podcast player: feeds and sounds still on http); without
                     it Android 9 and later refuse them, and the kit asks
                     for https instead
  --min-sdk:N        lowest Android API level (default 24, Android 7)
  --target-sdk:N     API level the app is made for (default 36, Android 16:
                     what Google Play asks of new apps and updates; Back
                     comes to the app as Android 16 says it, the gesture's
                     and the button's alike)
  --pgo              (0.99.49) made fast from how the app runs: it is built and run once on
                     this computer, 12 seconds, clicked and typed at in a phone's window with
                     a home of its own (--pgo:N: N seconds; it takes Clang and a screen, or
                     xvfb), then built for the phone from what that taught -- what runs often
                     fast and side by side, what hardly runs small
  --pgo:FILE         ... from a profile made before (.profdata)
  --no-profile       a release build made without the kit's own profile (0.99.49: which of
                     its functions run often, learned from its examples; every release
                     build with Clang has it: 3 to 10 % less of the processor a frame)
  --no-lto           not optimized as one program (release builds are, thin: 0.97) -- quicker
                     (release builds also leave out what nothing reaches -- each function
                     and its data in a section of its own: 0.99.25)
  --debuggable       allow debugging (run-as, logcat of the app; RETRO_ settings
                     in its start's extras -- RETRO_DRIVE, RETRO_SCRIPT...: without
                     it only those that change the look are taken); its library
                     not stripped, Nim's stack traces on, the table of its
                     functions' names in it as a release build's (0.99.38)
                     (without it the library in the APK is stripped and a
                     copy with its functions' names is kept beside it, in
                     APP-symbols/ABI/libmain.so: `retrokit symbolize`; the
                     APK carries a small table of those names -- its
                     "stopped" screen names a crash's frames by itself)
  --no-crash-names   no such table in the APK (a few hundred KB less)
  --no-harden        (0.99.61) a release build without its guards: the stack protector -- a
                     buffer written past its end ends the app before anyone's address
                     is jumped to --, and on arm64 return addresses signed and
                     branches that land only where a function begins (ARMv8.3's and
                     8.5's; nothing on an older processor). They are in every release
                     build but --tiny (--harden puts them there too), 30 KB or so
  --small            (0.99.9) built for size, not speed: Nim's --opt:size, each
                     function in a section of its own and the unused ones left
                     out at the link, the same ones folded into one, no table
                     of the functions' names (--no-crash-names)
  --tiny             (0.99.48) the smallest: as `retrokit tiny` builds a desktop's
                     program -- drawn by the processor, the phone's own font, no
                     crash screen, the icons only when the app names one
  --gpu              ... with Vulkan too, the processor where there is none
                     (--gpu:all: OpenGL ES as well)
  --looks:LIST       ... only these looks: classic, harmony, lumen...
  --size-report      (0.99.9) after the build, what takes the room: the APK's
                     files, the library's largest functions (from the copy
                     with their names kept beside it)
  --cc:PATH          C compiler for Android (default: found, see below)
  --toolchain:T      auto (default), ndk, clang (clang + lld, no NDK) or zig
                     (zig cc, no NDK); also $RETRO_ANDROID_TOOLCHAIN
  --fetch-ndk        download the Android NDK into ~/.retro/ndk now (it is
                     fetched by itself the first time nothing else is found)
  --key:FILE.pem --cert:FILE.der   sign with your own key (default: a
                     debug key made once in ~/.retro/android)
  --signer:S         builtin (default: signed here, nothing needed) or apksigner
  --aab              an Android App Bundle (.aab) for Google Play instead,
                     signed (JAR signature) with --key/--cert: your upload key
  -o:FILE.apk        output (default: <file>.apk, or .aab, next to the source)
  --install          install it (adb, or Termux's package installer)
  --run              start it after installing (adb)
  --screenshot:FILE.png[,SECONDS]   start it (adb, as --run) and save the
                     device's screen into FILE.png when SECONDS (default 4) have
                     passed -- repeatable, each after the one before
  --nim:FLAG         pass a flag to the Nim compiler (repeatable)
  --path:DIR         where Nim looks for modules too (repeatable): --nim:--path:DIR
  --verbose          show the commands
  --jobs:N           N C compilers at once (else one a core while the memory
                     lasts, at most 4 in Termux; or $RETRO_JOBS)
  --clean            remove the compiled pieces after (they are kept in the
                     user's cache folder, ~/.cache/retro/apk, for quick rebuilds)
  --work:DIR         keep them in DIR instead

Compilers, in this order: --cc, $RETRO_ANDROID_CC, Termux's clang (installed
with pkg when missing); a clang that has lld (on the PATH; LLVM's folder on
Windows; Homebrew's llvm on macOS) with the Android sysroot in retroapk
(arm64-v8a, x86_64; unpacked once into ~/.retro/android-sysroot, or
$RETRO_SYSROOT_DIR); the NDK in $ANDROID_NDK_HOME / $ANDROID_NDK_ROOT /
$ANDROID_HOME/ndk/* or one fetched before into ~/.retro/ndk; zig (on the PATH,
or pip's ziglang) with the sysroot; last, the NDK downloaded into ~/.retro/ndk
($RETRO_NDK_URL, $RETRO_NDK_DIR). An app that wants what the sysroot has not
(C++, say) is built with the NDK that is there; --toolchain:ndk asks for it.
"""

var verbose = false

proc permissionsOfCode*(caches: openArray[string]): seq[tuple[name, why: string]] =
  ## The permissions an app's compiled code needs, read from its C files
  ## (Nim writes C only for what the program uses): the camera's views,
  ## recording sound, notifications, the place, a buzz, the network. An app
  ## asks for them when the feature is first used; the manifest must list
  ## them, or Android refuses before asking.
  var files: seq[string]
  for c in caches:
    let now = builtFrom(c)
    for f in walkFiles(c / "*.c"):
      if now.len == 0 or f.extractFilename in now: files.add f
  var texts: Table[string, string]
  proc code(module: string): string =
    ## (the C of one of the kit's modules, "" when the app does not use it)
    if module in texts: return texts[module]
    result = ""
    for f in files:
      # (0.99.34: "@p" too -- the kit's umbrella module, retroui.nim, found on a --path:)
      if f.endsWith("@s" & module & ".nim.c") or f.endsWith("@m" & module & ".nim.c") or
         f.extractFilename == "@p" & module & ".nim.c":
        try: result = readFile(f) except IOError: discard
        break
    texts[module] = result
  proc defines(c, p: string): bool =
    ## (the C has the proc `p`: Nim 2.4 names it `p_u12__...`, Nim 2.2 `p__...`)
    if (p & "__") in c: return true
    var at = c.find(p & "_u")
    while at >= 0:
      var k = at + p.len + 2
      while k < c.len and c[k] in {'0'..'9'}: inc k
      if k > at + p.len + 2 and k + 1 < c.len and c[k] == '_' and c[k + 1] == '_' and
         (at == 0 or c[at - 1] notin {'A'..'Z', 'a'..'z', '0'..'9'}):
        return true
      at = c.find(p & "_u", at + 1)
    false
  proc uses(module: string; procs: openArray[string]): bool =
    let c = code(module)
    if c.len == 0: return false
    for p in procs:
      if defines(c, p): return true
    false
  template need(p, why: string) =
    if result.allIt(it.name != p): result.add ("android.permission." & p, why)
  if uses("capture", ["cameraView", "cameraPhoto", "cameraFrame", "cameraRecord", "cameraStream"]) or
     uses("allow", ["askCamera"]):
    need("CAMERA", "the camera (retroui/capture)")
  if uses("capture", ["recordSound", "cameraRecord"]) or uses("allow", ["askMicrophone"]) or
     uses("soundstream", ["openMicrophone"]):
    need("RECORD_AUDIO", "recording sound (retroui/capture)")
  if uses("notify", ["notify", "notifyAt", "setBadge"]) or uses("system", ["notify"]) or
     uses("allow", ["askNotifications"]):
    need("POST_NOTIFICATIONS", "notifications (retroui/notify)")
  if uses("system", ["speak"]):
    # (no permission: the voices' services in <queries>, as QUERY_LAUNCHERS is)
    need("QUERY_VOICES", "the system's voices (retroui/system's speak)")
  if uses("system", ["location"]) or uses("allow", ["askPlace"]):
    need("ACCESS_COARSE_LOCATION", "the place (retroui/system's location)")
    need("ACCESS_FINE_LOCATION", "the place, precise (retroui/system's location)")
  if uses("media", ["audioView", "audioPlayer"]):
    # (a sound plays on with the app in the background: RetroPlayback)
    need("FOREGROUND_SERVICE", "sounds playing on in the background (audioView, audioPlayer)")
    need("FOREGROUND_SERVICE_MEDIA_PLAYBACK", "sounds playing on in the background (audioView, audioPlayer)")
  if uses("service", ["startService"]):
    # (0.99.34: retroui/service -- a foreground service of the special use kind, its notification)
    need("FOREGROUND_SERVICE", "a service that keeps running (retroui/service)")
    need("FOREGROUND_SERVICE_SPECIAL_USE", "a service that keeps running, Android 14 on (retroui/service)")
    need("FOREGROUND_SERVICE_DATA_SYNC", "a service that keeps running, before Android 14 (retroui/service)")
    need("POST_NOTIFICATIONS", "a running service's notification (retroui/service)")
  if uses("workservice", ["holdWork"]):
    # (0.99.62: retroui/workservice -- downloads and recordings that go on with the app away)
    need("FOREGROUND_SERVICE", "work that goes on with the app away (retroui/workservice)")
    need("FOREGROUND_SERVICE_DATA_SYNC", "work that goes on with the app away (retroui/workservice)")
    need("POST_NOTIFICATIONS", "that work's notification (retroui/workservice)")
    need("WAKE_LOCK", "the processor and the Wi-Fi awake for it, the screen off (retroui/workservice)")
    need("WORK_SERVICE", "its service (retroui/workservice)")
  if uses("system", ["homeWidget"]) or uses("retroui", ["homeWidgetPicture"]):
    # (0.99.34: not a permission: the widget's receiver -- retroapk adds it, as --widget does)
    need("APP_WIDGET", "the home screen's widget (homeWidget, homeWidgetPicture)")
  if uses("sysmon", ["appLabelOf"]):
    # (not a permission: the launchers' apps seen, their names -- retroapk adds the query)
    need("QUERY_LAUNCHERS", "the apps' names in the processes (retroui/sysmon's appLabelOf)")
  if uses("system", ["installedApps", "appShortcuts"]) or uses("sysmon", ["themedIcon"]):
    # (0.99.40: a launcher's -- the apps with an icon, theirs)
    need("QUERY_LAUNCHERS", "the apps with an icon (retroui/system's installedApps)")
  if uses("system", ["removeApp"]):
    need("REQUEST_DELETE_PACKAGES", "an app removed, the user asked (retroui/system's removeApp)")
  if uses("system", ["openNotifications"]):
    need("EXPAND_STATUS_BAR", "the notification panel pulled down (retroui/system's openNotifications)")
  if uses("mediasession", ["notifiedPackages"]):
    need("BIND_NOTIFICATION_LISTENER_SERVICE",
         "the packages with notifications (retroui/mediasession's notifiedPackages)")
  if uses("media", ["setPlayerEqualizer"]):
    need("MODIFY_AUDIO_SETTINGS", "the equalizer (setPlayerEqualizer)")
  if uses("media", ["askMusicAccess"]):
    need("READ_MEDIA_AUDIO", "the music on the device, Android 13 on (askMusicAccess)")
    need("READ_EXTERNAL_STORAGE", "the music on the device, before Android 13 (askMusicAccess)")
  if uses("floating", ["setFloatingWindow"]):
    need("SYSTEM_ALERT_WINDOW", "a window over the other apps (retroui/floating's setFloatingWindow)")
  if uses("mediasession", ["mediaSessions"]):
    # (not a permission: the listener service the user gives "Notification access" to --
    # retroapk adds it when it sees this, as --media-sessions does)
    need("BIND_NOTIFICATION_LISTENER_SERVICE",
         "the other apps' media sessions (retroui/mediasession's mediaSessions)")
  if uses("personal", ["askContacts", "contacts"]):
    need("READ_CONTACTS", "the user's contacts (retroui/personal's contacts)")
  if uses("personal", ["askCalendar", "calendarEvents"]):
    need("READ_CALENDAR", "the user's calendar (retroui/personal's calendarEvents)")
    need("WRITE_CALENDAR", "the user's calendar (retroui/personal)")
  if uses("personal", ["askPhotos", "photos"]):
    need("READ_MEDIA_IMAGES", "the user's photos, Android 13 on (retroui/personal's photos)")
    need("READ_EXTERNAL_STORAGE", "the user's photos, before Android 13 (retroui/personal's photos)")
  if uses("hardware", ["bluetoothState"]):
    need("BLUETOOTH", "whether Bluetooth is on, up to Android 11 (retroui/hardware)")
  if uses("native", ["vibrate"]) or uses("system", ["haptic"]):
    need("VIBRATE", "a buzz (vibrate, haptic)")
  # (the network: every request of the kit goes through http's, a download,
  # chat's connection, or a web view)
  if uses("http", ["httpRequest"]): need("INTERNET", "the network (retroui/http)")
  elif uses("fetch", ["downloadFile"]): need("INTERNET", "downloads (retroui/fetch)")
  elif uses("xmpp", ["xmppStart"]): need("INTERNET", "chat (retroui/xmpp)")
  elif uses("htmlview", ["webView"]): need("INTERNET", "web pages (webView)")
  elif uses("netconn", ["netOpen"]): need("INTERNET", "connections (retroui/netconn: IMAP, SMTP)")
var jobsAsked = 0         # (--jobs: C compilers at once; 0 as the memory allows)
var autoPermissions = true  # (the permissions the code needs, added: --no-auto-permissions leaves them)

proc hashOf(s: string): uint32 =
  ## FNV-1a: a short name for a source path (its own build folder).
  result = 2166136261'u32
  for c in s:
    result = (result xor uint32(ord(c))) * 16777619'u32

proc die(msg: string) {.noreturn.} =
  stderr.writeLine "retroapk: " & msg
  quit 1

proc runShown(cmd: string; what: string) =
  ## (a command whose progress the user sees: a download)
  if verbose: echo "+ ", cmd
  let code = execCmd(cmd)
  if code != 0: die what & " failed (exit code " & $code & ")"

proc run(cmd: string; what: string) =
  if verbose: echo "+ ", cmd
  let (output, code) = execCmdEx(cmd)
  if code != 0:
    stderr.write output
    die what & " failed (exit code " & $code & ")"
  elif verbose and output.strip.len > 0:
    echo output

# ---- bytes ----------------------------------------------------------------------

proc u8(b: var Bytes; v: SomeInteger) = b.add byte(v and 0xFF)
proc u16(b: var Bytes; v: SomeInteger) =
  b.u8(v); b.u8(v shr 8)
proc u32(b: var Bytes; v: SomeInteger) =
  let x = uint32(v)
  for i in 0 .. 3: b.add byte((x shr (8 * i)) and 0xFF)
proc u64(b: var Bytes; v: SomeInteger) =
  let x = uint64(v)
  for i in 0 .. 7: b.add byte((x shr (8 * i)) and 0xFF)
proc add(b: var Bytes; s: string) =
  for c in s: b.add byte(c)
proc put32(b: var Bytes; at: int; v: SomeInteger) =
  let x = uint32(v)
  for i in 0 .. 3: b[at + i] = byte((x shr (8 * i)) and 0xFF)
proc pad4(b: var Bytes) =
  while b.len mod 4 != 0: b.add 0
proc toStr(b: openArray[byte]): string =
  result = newString(b.len)
  if b.len > 0: copyMem(addr result[0], unsafeAddr b[0], b.len)

# ---- SHA-256 -------------------------------------------------------------------------

const K256 = [
  0x428a2f98'u32, 0x71374491'u32, 0xb5c0fbcf'u32, 0xe9b5dba5'u32, 0x3956c25b'u32, 0x59f111f1'u32,
  0x923f82a4'u32, 0xab1c5ed5'u32, 0xd807aa98'u32, 0x12835b01'u32, 0x243185be'u32, 0x550c7dc3'u32,
  0x72be5d74'u32, 0x80deb1fe'u32, 0x9bdc06a7'u32, 0xc19bf174'u32, 0xe49b69c1'u32, 0xefbe4786'u32,
  0x0fc19dc6'u32, 0x240ca1cc'u32, 0x2de92c6f'u32, 0x4a7484aa'u32, 0x5cb0a9dc'u32, 0x76f988da'u32,
  0x983e5152'u32, 0xa831c66d'u32, 0xb00327c8'u32, 0xbf597fc7'u32, 0xc6e00bf3'u32, 0xd5a79147'u32,
  0x06ca6351'u32, 0x14292967'u32, 0x27b70a85'u32, 0x2e1b2138'u32, 0x4d2c6dfc'u32, 0x53380d13'u32,
  0x650a7354'u32, 0x766a0abb'u32, 0x81c2c92e'u32, 0x92722c85'u32, 0xa2bfe8a1'u32, 0xa81a664b'u32,
  0xc24b8b70'u32, 0xc76c51a3'u32, 0xd192e819'u32, 0xd6990624'u32, 0xf40e3585'u32, 0x106aa070'u32,
  0x19a4c116'u32, 0x1e376c08'u32, 0x2748774c'u32, 0x34b0bcb5'u32, 0x391c0cb3'u32, 0x4ed8aa4a'u32,
  0x5b9cca4f'u32, 0x682e6ff3'u32, 0x748f82ee'u32, 0x78a5636f'u32, 0x84c87814'u32, 0x8cc70208'u32,
  0x90befffa'u32, 0xa4506ceb'u32, 0xbef9a3f7'u32, 0xc67178f2'u32]

proc sha256(parts: varargs[Bytes]): Bytes =
  var h = [0x6a09e667'u32, 0xbb67ae85'u32, 0x3c6ef372'u32, 0xa54ff53a'u32, 0x510e527f'u32,
           0x9b05688c'u32, 0x1f83d9ab'u32, 0x5be0cd19'u32]
  var msg: Bytes
  for p in parts: msg.add p
  let bits = uint64(msg.len) * 8
  msg.add 0x80
  while msg.len mod 64 != 56: msg.add 0
  for i in countdown(7, 0): msg.add byte((bits shr (8 * i)) and 0xFF)
  template rotr(x: uint32; n: int): uint32 = (x shr n) or (x shl (32 - n))
  var w: array[64, uint32]
  for blk in countup(0, msg.len - 1, 64):
    for i in 0 .. 15:
      w[i] = (uint32(msg[blk + 4*i]) shl 24) or (uint32(msg[blk + 4*i + 1]) shl 16) or
             (uint32(msg[blk + 4*i + 2]) shl 8) or uint32(msg[blk + 4*i + 3])
    for i in 16 .. 63:
      let s0 = rotr(w[i-15], 7) xor rotr(w[i-15], 18) xor (w[i-15] shr 3)
      let s1 = rotr(w[i-2], 17) xor rotr(w[i-2], 19) xor (w[i-2] shr 10)
      w[i] = w[i-16] + s0 + w[i-7] + s1
    var (a, b, c, d, e, f, g, hh) = (h[0], h[1], h[2], h[3], h[4], h[5], h[6], h[7])
    for i in 0 .. 63:
      let S1 = rotr(e, 6) xor rotr(e, 11) xor rotr(e, 25)
      let ch = (e and f) xor ((not e) and g)
      let t1 = hh + S1 + ch + K256[i] + w[i]
      let S0 = rotr(a, 2) xor rotr(a, 13) xor rotr(a, 22)
      let maj = (a and b) xor (a and c) xor (b and c)
      let t2 = S0 + maj
      hh = g; g = f; f = e; e = d + t1; d = c; c = b; b = a; a = t1 + t2
    h[0] += a; h[1] += b; h[2] += c; h[3] += d
    h[4] += e; h[5] += f; h[6] += g; h[7] += hh
  for x in h:
    for i in countdown(3, 0): result.add byte((x shr (8 * i)) and 0xFF)

# ---- binary XML (the manifest) --------------------------------------------------------

const
  AndroidNs = "http://schemas.android.com/apk/res/android"
  TString = 0x03'u8
  TRef = 0x01'u8
  TDec = 0x10'u8
  THex = 0x11'u8
  TBool = 0x12'u8
  TDimen = 0x05'u8
  TFloat = 0x04'u8
  TColor = 0x1c'u8         ## (#AARRGGBB)

proc dp(v: int): int = (v shl 8) or 1     ## a dimension in dp (complex: mantissa, unit 1)
proc sp(v: int): int = (v shl 8) or 2     ## (a text size in sp: unit 2)

type
  XAttr = object
    android*: bool
    name*: string
    resId*: uint32
    kind*: uint8
    str*: string
    data*: uint32
  XNode = object
    name*: string
    attrs*: seq[XAttr]
    kids*: seq[XNode]

proc sAttr(name: string; id: uint32; v: string): XAttr =
  XAttr(android: true, name: name, resId: id, kind: TString, str: v)
proc iAttr(name: string; id: uint32; v: int; kind = TDec): XAttr =
  XAttr(android: true, name: name, resId: id, kind: kind,
        data: uint32(cast[uint](v) and 0xFFFFFFFF'u))
proc colorAttr(name: string; id: uint32; argb: uint32): XAttr =
  ## (a colour, #AARRGGBB: as it is -- an int of 32 bits cannot hold it)
  XAttr(android: true, name: name, resId: id, kind: TColor, data: argb)
proc bAttr(name: string; id: uint32; v: bool): XAttr =
  XAttr(android: true, name: name, resId: id, kind: TBool,
        data: if v: 0xFFFFFFFF'u32 else: 0)

# ---- an app's own manifest entries (--java, --manifest) --------------------------------
#
# manifest.txt: one element a line, its name and then its attributes as
# name=value, a value with spaces in quotes (0.99.63: android:label="Quick note"); two more spaces of indent put an element
# inside the one above; # starts a comment. uses-permission, uses-feature,
# permission and queries go in <manifest>, the rest in <application>, whose own
# attributes a line `application android:allowBackup=false` gives (0.99.53). A
# value of Android's words is written as Android's: mediaPlayback|specialUse:
#
#   service android:name=org.me.MyVpn android:permission=android.permission.BIND_VPN_SERVICE android:exported=false
#     intent-filter
#       action android:name=android.net.VpnService

const ManifestAttrIds = [
  ("theme", 0x01010000'u32), ("label", 0x01010001'u32), ("icon", 0x01010002'u32),
  ("name", 0x01010003'u32), ("permission", 0x01010006'u32), ("enabled", 0x0101000e'u32),
  ("exported", 0x01010010'u32), ("process", 0x01010011'u32),
  ("authorities", 0x01010018'u32), ("grantUriPermissions", 0x0101001b'u32),
  ("priority", 0x0101001c'u32), ("description", 0x01010020'u32), ("value", 0x01010024'u32),
  ("resource", 0x01010025'u32), ("maxSdkVersion", 0x01010271'u32),
  ("required", 0x0101028e'u32), ("stopWithTask", 0x0101036a'u32),
  ("directBootAware", 0x01010505'u32), ("foregroundServiceType", 0x01010599'u32),
  # (0.99.40: a launcher's -- Kaff's activity entries)
  ("clearTaskOnLaunch", 0x01010015'u32), ("stateNotNeeded", 0x01010016'u32),
  ("excludeFromRecents", 0x01010017'u32), ("targetActivity", 0x01010202'u32),
  # (0.99.53, Qaws': <application>'s own, an activity's, a provider's, a link's)
  ("allowBackup", 0x01010280'u32), ("fullBackupOnly", 0x01010473'u32), ("backupAgent", 0x0101027f'u32),
  ("hasFragileUserData", 0x0101059a'u32), ("largeHeap", 0x0101035a'u32), ("supportsRtl", 0x010103af'u32),
  ("usesCleartextTraffic", 0x010104ec'u32), ("requestLegacyExternalStorage", 0x01010603'u32),
  ("hardwareAccelerated", 0x010102d3'u32), ("isGame", 0x010103f4'u32), ("extractNativeLibs", 0x010104ea'u32),
  ("allowAudioPlaybackCapture", 0x01010601'u32), ("allowNativeHeapPointerTagging", 0x01010612'u32),
  ("enableOnBackInvokedCallback", 0x0101066c'u32), ("resizeableActivity", 0x010104f6'u32),
  ("supportsPictureInPicture", 0x010104f7'u32), ("taskAffinity", 0x01010012'u32),
  ("allowTaskReparenting", 0x01010204'u32), ("noHistory", 0x0101022d'u32), ("immersive", 0x010102c0'u32),
  ("showWhenLocked", 0x01010569'u32), ("turnScreenOn", 0x0101056a'u32), ("launchMode", 0x0101001d'u32),
  ("screenOrientation", 0x0101001e'u32), ("configChanges", 0x0101001f'u32),
  ("windowSoftInputMode", 0x0101022b'u32), ("documentLaunchMode", 0x01010445'u32), ("colorMode", 0x0101054a'u32),
  ("alwaysRetainTaskState", 0x01010203'u32), ("finishOnTaskLaunch", 0x01010014'u32),
  ("isolatedProcess", 0x010103a9'u32), ("externalService", 0x0101050e'u32), ("multiprocess", 0x01010013'u32),
  ("syncable", 0x01010019'u32), ("initOrder", 0x0101001a'u32), ("readPermission", 0x01010007'u32),
  ("writePermission", 0x01010008'u32), ("protectionLevel", 0x01010009'u32), ("scheme", 0x01010027'u32),
  ("host", 0x01010028'u32), ("port", 0x01010029'u32), ("path", 0x0101002a'u32), ("pathPrefix", 0x0101002b'u32),
  ("pathPattern", 0x0101002c'u32), ("mimeType", 0x01010026'u32), ("autoVerify", 0x010104ee'u32),
  ("minSdkVersion", 0x0101020c'u32), ("glEsVersion", 0x01010281'u32), ("usesPermissionFlags", 0x01010644'u32)]
  ## (the android: attributes manifest.txt may use, with their resource ids)

const ManifestWords = {          # (0.99.53: the attributes whose values are words, one or several (`a|b`))
  "foregroundServiceType": @{"dataSync": 1, "mediaPlayback": 2, "phoneCall": 4, "location": 8, "connectedDevice": 0x10,
    "mediaProjection": 0x20, "camera": 0x40, "microphone": 0x80, "health": 0x100, "remoteMessaging": 0x200,
    "systemExempted": 0x400, "shortService": 0x800, "mediaProcessing": 0x2000, "specialUse": 0x40000000},
  "configChanges": @{"mcc": 1, "mnc": 2, "locale": 4, "touchscreen": 8, "keyboard": 0x10, "keyboardHidden": 0x20,
    "navigation": 0x40, "orientation": 0x80, "screenLayout": 0x100, "uiMode": 0x200, "screenSize": 0x400,
    "smallestScreenSize": 0x800, "density": 0x1000, "layoutDirection": 0x2000, "colorMode": 0x4000,
    "grammaticalGender": 0x8000, "fontScale": 0x40000000, "fontWeightAdjustment": 0x10000000},
  "windowSoftInputMode": @{"stateUnspecified": 0, "stateUnchanged": 1, "stateHidden": 2, "stateAlwaysHidden": 3,
    "stateVisible": 4, "stateAlwaysVisible": 5, "adjustUnspecified": 0, "adjustResize": 0x10, "adjustPan": 0x20,
    "adjustNothing": 0x30},
  "launchMode": @{"standard": 0, "singleTop": 1, "singleTask": 2, "singleInstance": 3, "singleInstancePerTask": 4},
  "documentLaunchMode": @{"none": 0, "intoExisting": 1, "always": 2, "never": 3},
  "colorMode": @{"default": 0, "wideColorGamut": 1, "hdr": 2},
  "screenOrientation": @{"unspecified": -1, "landscape": 0, "portrait": 1, "user": 2, "behind": 3, "sensor": 4,
    "nosensor": 5, "sensorLandscape": 6, "sensorPortrait": 7, "reverseLandscape": 8, "reversePortrait": 9,
    "fullSensor": 10, "userLandscape": 11, "userPortrait": 12, "fullUser": 13, "locked": 14},
  "protectionLevel": @{"normal": 0, "dangerous": 1, "signature": 2, "privileged": 0x10, "development": 0x20,
    "appop": 0x40, "runtime": 0x2000, "knownSigner": 0x8000000},
  "usesPermissionFlags": @{"neverForLocation": 0x10000}}

const InManifest = ["uses-permission", "uses-feature", "permission", "queries"]
  ## (the entries that go in <manifest>; the rest go in <application>)

proc entryAttr(name, v: string; android: bool): XAttr =
  ## (an attribute of manifest.txt: true and false, @0x references, 0x and
  ## decimal numbers as Android keeps them; the rest as text)
  if not android: return XAttr(name: name, kind: TString, str: v)
  # (its id looked up before anything is made: a result half made when it
  # raises is not freed)
  var id = 0'u32
  for (n, i) in ManifestAttrIds:
    if n == name: id = i
  if id == 0:
    raise newException(ValueError, "android:" & name & " is not an attribute retroapk knows")
  for (n, words) in ManifestWords:
    if n != name or (v.len > 0 and v[0] in Digits and '|' notin v): continue
    var all = 0
    for w in v.split('|'):
      var at = -1
      for i, (word, _) in words:
        if word == w: at = i
      if at >= 0: all = all or words[at][1]
      elif w.startsWith("0x") and w.len in 3 .. 10 and w[2 .. ^1].allCharsInSet(HexDigits): all = all or parseHexInt(w)
      else:
        raise newException(ValueError, "android:" & name & " knows no " & w & " (it has " &
                                       words.mapIt(it[0]).join(", ") & ")")
    return iAttr(name, id, all, if name in ["launchMode", "documentLaunchMode", "colorMode", "screenOrientation"]: TDec
                                else: THex)
  if v == "true" or v == "false": bAttr(name, id, v == "true")
  elif v.startsWith("@0x") and v.len > 3 and v[3 .. ^1].allCharsInSet(HexDigits):
    iAttr(name, id, parseHexInt(v[1 .. ^1]), TRef)
  elif v.startsWith("0x") and v.len > 2 and v[2 .. ^1].allCharsInSet(HexDigits):
    iAttr(name, id, parseHexInt(v), THex)
  elif v.len > 0 and v.len < 10 and v.allCharsInSet(Digits):
    iAttr(name, id, parseInt(v))
  else: sAttr(name, id, v)

proc makeHome*(activity: var XNode) =
  ## (0.99.40, `--home`) The app's activity a home screen: it answers Home (MAIN, HOME, DEFAULT)
  ## beside its icon's LAUNCHER, its task cleared when it is brought back
  ## (`clearTaskOnLaunch`), nothing of it kept for the system to bring back (`stateNotNeeded`).
  activity.kids.add XNode(name: "intent-filter", kids: @[
    XNode(name: "action", attrs: @[sAttr("name", 0x01010003, "android.intent.action.MAIN")]),
    XNode(name: "category", attrs: @[sAttr("name", 0x01010003, "android.intent.category.HOME")]),
    XNode(name: "category", attrs: @[sAttr("name", 0x01010003, "android.intent.category.DEFAULT")])])
  activity.attrs.add bAttr("clearTaskOnLaunch", 0x01010015, true)
  activity.attrs.add bAttr("stateNotNeeded", 0x01010016, true)

proc entryWords(body: string): seq[string] =
  ## (0.99.63, from Daftar) A line's words, a value in quotes one with its spaces -- android:label="Quick note" --, a quote in
  ## it written \". Raises ValueError for one left open.
  var i = 0
  while i < body.len:
    if body[i] in Whitespace:
      inc i
      continue
    var w = ""
    while i < body.len and body[i] notin Whitespace:
      if body[i] == '"' and w.endsWith("="):
        inc i
        while i < body.len and body[i] != '"':
          if body[i] == '\\' and i + 1 < body.len and body[i + 1] in {'"', '\\'}: inc i
          w.add body[i]
          inc i
        if i >= body.len: raise newException(ValueError, "a quote is not closed: " & w)
        inc i
        if i < body.len and body[i] notin Whitespace: raise newException(ValueError, "letters behind a closing quote: " & w)
      else:
        w.add body[i]
        inc i
    result.add w

proc parseManifestEntries*(text: string): seq[XNode] =
  ## The elements of a manifest.txt, with those inside them. Raises
  ## ValueError for a line it cannot read.
  var stack: seq[(int, XNode)]                    # (indent, element)
  var tops: seq[XNode]
  proc close(downTo: int) =
    while stack.len > 0 and stack[^1][0] >= downTo:
      let (_, n) = stack.pop()
      if stack.len > 0: stack[^1][1].kids.add n
      else: tops.add n
  var n = -1
  for raw in text.splitLines:
    inc n
    let line = raw.strip(leading = false)
    let body = line.strip
    if body.len == 0 or body.startsWith("#"): continue
    let indent = line.len - line.strip(trailing = false).len
    if stack.len == 0 and indent > 0:
      raise newException(ValueError, "line " & $(n + 1) & ": indented with nothing above it")
    close(indent)
    let parts = try: entryWords(body)
                except ValueError as x: raise newException(ValueError, "line " & $(n + 1) & ": " & x.msg)
    var e = XNode(name: parts[0])
    for p in parts[1 .. ^1]:
      let eq = p.find('=')
      if eq <= 0: raise newException(ValueError, "line " & $(n + 1) & ": " & p & " is not name=value")
      var key = p[0 ..< eq]
      let android = key.startsWith("android:")
      if android: key = key[8 .. ^1]
      try: e.attrs.add entryAttr(key, p[eq + 1 .. ^1], android)
      except ValueError as x: raise newException(ValueError, "line " & $(n + 1) & ": " & x.msg)
    stack.add (indent, e)
  close(0)
  tops

proc nameOf(n: XNode): string =
  for a in n.attrs:
    if a.name == "name" and a.kind == TString: return a.str

proc toolsAttr(n: XNode; name: string): string =
  ## (an element's tools: attribute, as manifest.txt writes it: tools:replace=android:label)
  for a in n.attrs:
    if not a.android and a.name == "tools:" & name: return a.str

proc sameValue(a, b: XAttr): bool =
  # (0.99.52: a string's number is its place in the file it was read from, not what it says)
  a.kind == b.kind and a.str == b.str and (a.kind == TString or a.data == b.data)

proc sameNode(a, b: XNode): bool =
  ## (two elements alike: their names, attributes and children -- an intent-filter met twice)
  if a.name != b.name or a.attrs.len != b.attrs.len or a.kids.len != b.kids.len: return false
  for i in 0 ..< a.attrs.len:
    if a.attrs[i].name != b.attrs[i].name or a.attrs[i].android != b.attrs[i].android or
       not sameValue(a.attrs[i], b.attrs[i]): return false
  for i in 0 ..< a.kids.len:
    if not sameNode(a.kids[i], b.kids[i]): return false
  true

proc mergeInto(k: var XNode; e: XNode) =
  ## (0.99.1, the manifest merger's way: a library's element `e` into the app's own `k` of the same
  ## kind and name -- its attributes the app's lacks added, one both have the app's (`tools:replace`
  ## says so; else it is said), those `tools:remove` names left out, its children merged the same
  ## way; `tools:node="replace"` on the app's keeps the app's as it is)
  if k.toolsAttr("node") in ["replace", "strict"]: return
  let replace = k.toolsAttr("replace").split(',').mapIt(it.strip.replace("android:", ""))
  let remove = k.toolsAttr("remove").split(',').mapIt(it.strip.replace("android:", ""))
  for a in e.attrs:
    if not a.android or a.name in remove: continue
    var have = -1
    for i, b in k.attrs:
      if b.android and b.name == a.name: have = i
    if have < 0: k.attrs.add a
    elif not sameValue(k.attrs[have], a) and a.name notin replace:
      echo "  the manifest: ", k.name, " ", nameOf(k), ": the app's android:", a.name,
           " kept over a library's (tools:replace=android:", a.name, " to say so)"
  if k.toolsAttr("node") == "mergeOnlyAttributes": return
  for c in e.kids:
    var at = -1
    for i, kc in k.kids:
      if kc.name == c.name and (nameOf(c).len > 0 and nameOf(kc) == nameOf(c) or
                                nameOf(c).len == 0 and sameNode(kc, c)): at = i
    if at < 0: k.kids.add c
    elif nameOf(c).len > 0: mergeInto(k.kids[at], c)

proc withoutToolsAttrs*(n: var XNode) =
  ## (the merger's work done: the app's elements with tools:node="remove" taken out, and the
  ## tools: attributes the app's own entries had for it -- not in the package)
  n.attrs.keepItIf(it.android or not it.name.startsWith("tools:"))
  n.kids.keepItIf(it.toolsAttr("node") notin ["remove", "removeAll"])
  for k in n.kids.mitems: withoutToolsAttrs(k)

proc mergeEntries*(manifest: var XNode; entries: openArray[XNode]): int =
  ## Puts `entries` in `manifest` (in <manifest> or its <application>). One whose kind and
  ## android:name are there already is merged into the app's (0.99.1: `mergeInto`); the app's
  ## with tools:node="remove" takes both away. How many went in.
  var app = -1
  for i, k in manifest.kids:
    if k.name == "application": app = i
  for e in entries:
    if e.name == "application" and app >= 0:
      # (0.99.53, Qaws': its attributes -- android:allowBackup=false --, over retroapk's own; what is inside it in)
      for a in e.attrs:
        if not a.android: continue
        var have = -1
        for i, b in manifest.kids[app].attrs:
          if b.android and b.name == a.name: have = i
        if have < 0: manifest.kids[app].attrs.add a
        else: manifest.kids[app].attrs[have] = a
      if e.kids.len > 0: inc result, mergeEntries(manifest, e.kids)
      inc result
      continue
    let inRoot = e.name in InManifest or app < 0
    proc mergedIn(list: var seq[XNode]; e: XNode): bool =
      for i in 0 ..< list.len:
        if list[i].name == e.name and nameOf(list[i]) == nameOf(e) and nameOf(e).len > 0:
          if list[i].toolsAttr("node") notin ["remove", "removeAll"]: mergeInto(list[i], e)
          return true
    let there = if inRoot: mergedIn(manifest.kids, e) else: mergedIn(manifest.kids[app].kids, e)
    if there: continue
    if inRoot and app >= 0:
      manifest.kids.insert(e, app)                # (before <application>)
      inc app
    elif inRoot: manifest.kids.add e
    else: manifest.kids[app].kids.add e
    inc result

proc stringPool(strs: openArray[string]; utf8 = false): Bytes =
  ## A ResStringPool chunk (UTF-16 strings by default).
  var data: Bytes
  var offs: seq[int]
  for s in strs:
    offs.add data.len
    if utf8:
      var n16 = 0
      for r in s.toRunes: n16 += (if int(r) >= 0x10000: 2 else: 1)
      for n in [n16, s.len]:
        if n > 0x7F: data.u8(0x80 or (n shr 8))
        data.u8(n and 0xFF)
      data.add s
      data.add 0
    else:
      let w = newWideCString(s)
      var n = 0
      while int(w[n]) != 0: inc n
      data.u16(n)
      for i in 0 ..< n: data.u16(int(w[i]))
      data.u16(0)
  data.pad4
  let header = 28
  result.u16(0x0001); result.u16(header)
  result.u32(header + 4 * strs.len + data.len)
  result.u32(strs.len); result.u32(0)
  result.u32(if utf8: 0x100 else: 0)
  result.u32(header + 4 * strs.len); result.u32(0)
  for o in offs: result.u32(o)
  result.add data

proc axml(root: XNode): Bytes =
  # The string pool starts with the attribute names that have resource
  # ids, in the order of the resource map.
  var named: seq[(uint32, string)]
  proc collect(n: XNode) =
    for a in n.attrs:
      if a.resId != 0 and (a.resId, a.name) notin named: named.add (a.resId, a.name)
    for k in n.kids: collect(k)
  collect(root)
  named.sort(proc (a, b: (uint32, string)): int = cmp(a[0], b[0]))
  var pool: seq[string]
  for (_, n) in named: pool.add n
  proc idx(s: string; attrName = false; resId = 0'u32): uint32 =
    if attrName and resId != 0:
      for i, (id, n) in named:
        if id == resId: return uint32(i)
    for i in named.len ..< pool.len:
      if pool[i] == s: return uint32(i)
    pool.add s
    uint32(pool.high)
  let nsPrefix = idx("android")
  let nsUri = idx(AndroidNs)
  var body: Bytes
  var line = 1
  proc element(n: XNode) =
    var attrs = n.attrs
    attrs.sort(proc (a, b: XAttr): int =
      if a.resId != 0 and b.resId != 0: cmp(a.resId, b.resId)
      elif a.resId != 0: -1
      elif b.resId != 0: 1
      else: cmp(a.name, b.name))
    let name = idx(n.name)
    body.u16(0x0102); body.u16(16); body.u32(36 + 20 * attrs.len)
    body.u32(line); body.u32(0xFFFFFFFF'u32)
    inc line
    body.u32(0xFFFFFFFF'u32); body.u32(name)
    body.u16(20); body.u16(20); body.u16(attrs.len)
    body.u16(0); body.u16(0); body.u16(0)
    for a in attrs:
      body.u32(if a.android: nsUri else: 0xFFFFFFFF'u32)
      body.u32(idx(a.name, true, a.resId))
      if a.kind == TString:
        let v = idx(a.str)
        body.u32(v); body.u16(8); body.u8(0); body.u8(TString); body.u32(v)
      else:
        body.u32(0xFFFFFFFF'u32); body.u16(8); body.u8(0); body.u8(a.kind)
        body.u32(a.data)
    for k in n.kids: element(k)
    body.u16(0x0103); body.u16(16); body.u32(24)
    body.u32(line); body.u32(0xFFFFFFFF'u32)
    body.u32(0xFFFFFFFF'u32); body.u32(name)
  var nsStart: Bytes
  nsStart.u16(0x0100); nsStart.u16(16); nsStart.u32(24)
  nsStart.u32(0); nsStart.u32(0xFFFFFFFF'u32); nsStart.u32(nsPrefix); nsStart.u32(nsUri)
  element(root)
  var nsEnd: Bytes
  nsEnd.u16(0x0101); nsEnd.u16(16); nsEnd.u32(24)
  nsEnd.u32(line); nsEnd.u32(0xFFFFFFFF'u32); nsEnd.u32(nsPrefix); nsEnd.u32(nsUri)
  var resMap: Bytes
  resMap.u16(0x0180); resMap.u16(8); resMap.u32(8 + 4 * named.len)
  for (id, _) in named: resMap.u32(id)
  let sp = stringPool(pool)
  result.u16(0x0003); result.u16(8)
  result.u32(8 + sp.len + resMap.len + nsStart.len + body.len + nsEnd.len)
  result.add sp
  result.add resMap
  result.add nsStart
  result.add body
  result.add nsEnd

# ---- resources.arsc: the icon (and the widget's layout, ids and its info) ---------------

const IconRes = 0x7f010000'u32
const IconPath = "res/drawable/icon.png"

type
  ResConfig = enum
    ## (where a value is for: any device; any, its pictures never scaled to the screen's
    ## density; Android 8 and later, any density -- an adaptive icon; 0.99.51: four pixels a dp)
    rcAny, rcNoDpi, rcV26, rcDense
  ResEntry = object
    key: string
    kind: uint8           ## TString: a file, `path` (or a string's own text there); else `data`
    path: string
    data: uint32
    cfg: ResConfig
    lang: string          ## (0.99.58) a string's language ("ar", "zh-TW"): "" any
  ResOptions = object
    ## (what the app's resources hold besides the icon)
    widget*: bool          ## --widget: its views' ids, its layout and its info
    adaptive*: bool        ## --icon-fg: the icon's two layers for Android 8 and later
    banner*: bool          ## --banner: a TV's banner
    shortcuts*: seq[string]   ## --shortcut: the launcher's shortcuts' labels
    ime*: bool                ## --ime: what the system reads of the keyboard
    backup*: bool             ## --backup:off, --backup-not: what Android leaves out of its copies
    notify*: bool             ## --notify-icon, or --icon-fg's shape: the notifications' small icon
    name*: string             ## (0.99.58) the app's name, where it has others for some languages
    names*: seq[(string, string)]   ## ... --name:LANGUAGE:NAME: those

const
  WidgetIds = ["box", "icon", "title", "text", "button1", "button2", "picture"]
    ## ("picture", 0.99.34: a picture the app drew over all of it -- homeWidgetPicture)
  WidgetLayout = "res/layout/retro_widget.xml"
  WidgetInfo = "res/xml/retro_widget.xml"
  AdaptiveIcon = "res/drawable-anydpi-v26/icon.xml"
  IconFgPath = "res/drawable-nodpi/icon_fg.png"
  IconBgPath = "res/drawable-nodpi/icon_bg.png"
  BannerPath = "res/drawable-nodpi/banner.png"
  NotifyIconPath = "res/drawable-xxxhdpi/retro_notify.png"
  ShortcutsXml = "res/xml/shortcuts.xml"
  ImeXml = "res/xml/retro_ime.xml"
  BackupXml = "res/xml/retro_backup.xml"
  TransferXml = "res/xml/retro_transfer.xml"

proc resTypes(o: ResOptions): seq[(string, seq[ResEntry])] =
  ## The app's resources, a type at a time (ids 0x7f01..., 0x7f02...): the
  ## icon (its layers, a TV's banner); with the widget, its views' ids, its
  ## layout and its info; the launcher's shortcuts and their labels; a
  ## keyboard's method.
  var drawables = @[ResEntry(key: "icon", kind: TString, path: IconPath)]
  if o.adaptive:
    drawables.add ResEntry(key: "icon", kind: TString, path: AdaptiveIcon, cfg: rcV26)
    drawables.add ResEntry(key: "icon_fg", kind: TString, path: IconFgPath, cfg: rcNoDpi)
    drawables.add ResEntry(key: "icon_bg", kind: TString, path: IconBgPath, cfg: rcNoDpi)
  if o.banner: drawables.add ResEntry(key: "banner", kind: TString, path: BannerPath, cfg: rcNoDpi)
  # (its name is asked for by the kit's Java: RetroSystem.smallIcon)
  if o.notify: drawables.add ResEntry(key: "retro_notify", kind: TString, path: NotifyIconPath, cfg: rcDense)
  result.add ("drawable", drawables)
  var xmls: seq[ResEntry]
  if o.widget:
    var ids: seq[ResEntry]
    for k in WidgetIds: ids.add ResEntry(key: k, kind: TBool, data: 0)
    result.add ("id", ids)
    result.add ("layout", @[ResEntry(key: "retro_widget", kind: TString, path: WidgetLayout)])
    xmls.add ResEntry(key: "retro_widget", kind: TString, path: WidgetInfo)
  if o.shortcuts.len > 0: xmls.add ResEntry(key: "shortcuts", kind: TString, path: ShortcutsXml)
  if o.ime: xmls.add ResEntry(key: "retro_ime", kind: TString, path: ImeXml)
  if o.backup:
    xmls.add ResEntry(key: "retro_backup", kind: TString, path: BackupXml)
    xmls.add ResEntry(key: "retro_transfer", kind: TString, path: TransferXml)
  if xmls.len > 0: result.add ("xml", xmls)
  if o.shortcuts.len > 0 or o.names.len > 0:
    var labels: seq[ResEntry]
    for i, l in o.shortcuts: labels.add ResEntry(key: "shortcut" & $i, kind: TString, path: l)
    if o.names.len > 0:
      labels.add ResEntry(key: "app_name", kind: TString, path: o.name)
      for (l, n) in o.names: labels.add ResEntry(key: "app_name", kind: TString, path: n, lang: l)
    result.add ("string", labels)

proc resTypes(widget: bool): seq[(string, seq[ResEntry])] = resTypes(ResOptions(widget: widget))

proc keysOf(es: seq[ResEntry]): seq[string] =
  ## (a type's entries, each once: their ids in order)
  for e in es:
    if e.key notin result: result.add e.key

proc resId(o: ResOptions; typ, key: string): int =
  ## The id of resource `typ`/`key` among the app's.
  for ti, (t, es) in resTypes(o):
    if t == typ:
      let k = es.keysOf.find(key)
      if k >= 0: return 0x7f000000 + (ti + 1) shl 16 + k
  raiseAssert "no resource " & typ & "/" & key

proc widgetId(name: string): int = 0x7f020000 + WidgetIds.find(name)
const WidgetLayoutRes = 0x7f030000
const WidgetInfoRes = 0x7f040000

proc nameIn(val: string): tuple[lang, name: string] =
  ## (--name's value: "ar:\u0646\u0642\u0631\u0629" a name for a language -- "ar", "ckb", "zh-TW" --, else the name itself)
  let at = val.find(':')
  if at < 2 or at == val.high or val[at + 1] == ' ': return ("", val)
  let p = val[0 ..< at].split({'-', '_'})
  if p.len > 2 or p[0].len notin 2 .. 3 or not p[0].allCharsInSet({'a'..'z'}): return ("", val)
  if p.len == 2 and (p[1].len != 2 or not p[1].allCharsInSet({'A'..'Z', 'a'..'z'})): return ("", val)
  (p[0] & (if p.len == 2: "-" & p[1].toUpperAscii else: ""), val[at + 1 .. ^1])

proc langsOf(lang: string): seq[string] =
  ## (a language as Android looks for it: Hebrew, Indonesian and Yiddish by their old codes as well)
  result = @[lang]
  for (now, old) in [("he", "iw"), ("id", "in"), ("yi", "ji")]:
    if lang == now or lang.startsWith(now & "-"): result.add old & lang[2 .. ^1]

proc configBytes(c: ResConfig; lang = ""): Bytes =
  ## (a ResTable_config: its language at 8, its country at 10, its density at 14, its SDK version at 24)
  result = newSeq[byte](64)
  result[0] = 64
  let density = case c
    of rcAny: 0
    of rcNoDpi: 0xFFFF
    of rcV26: 0xFFFE                  # (any density)
    of rcDense: 640
  result[14] = byte(density and 0xFF); result[15] = byte(density shr 8)
  if c == rcV26: result[24] = 26
  if lang.len > 0:
    let p = lang.split('-')
    if p[0].len == 2: (result[8], result[9]) = (byte(p[0][0]), byte(p[0][1]))
    else:
      # (three letters in two bytes, the first bit set: as Android packs them)
      let (a, b, d) = (ord(p[0][0]) - 97, ord(p[0][1]) - 97, ord(p[0][2]) - 97)
      (result[8], result[9]) = (byte(0x80 or (d shl 2) or (b shr 3)), byte(((b shl 5) or a) and 0xFF))
    if p.len > 1: (result[10], result[11]) = (byte(p[1][0]), byte(p[1][1]))

proc resourceTable(pkg: string; o: ResOptions): Bytes =
  let types = resTypes(o)
  var typeNames, keys, values: seq[string]
  for (t, es) in types:
    typeNames.add t
    for e in es:
      if e.key notin keys: keys.add e.key
      if e.kind == TString: values.add e.path
  var p: Bytes                                    # the package chunk
  let typeStrings = stringPool(typeNames, utf8 = true)
  let keyStrings = stringPool(keys, utf8 = true)
  var chunks: Bytes
  for ti, (t, es) in types:
    let tk = es.keysOf
    let n = tk.len
    var spec: Bytes
    spec.u16(0x0202); spec.u16(16); spec.u32(16 + 4 * n)
    spec.u8(ti + 1); spec.u8(0); spec.u16(0); spec.u32(n)
    for k in tk:
      # (what its values differ in: the density, the version -- as aapt2 marks them)
      var flags = 0
      for e in es:
        if e.key == k:
          if e.lang.len > 0: flags = flags or 0x0004
          case e.cfg
          of rcAny: discard
          of rcNoDpi, rcDense: flags = flags or 0x0100
          of rcV26: flags = flags or 0x0500
      spec.u32(flags)
    chunks.add spec
    var configs: seq[(ResConfig, string)]
    for c in ResConfig: configs.add (c, "")
    for e in es:
      if e.lang.len > 0 and (e.cfg, e.lang) notin configs: configs.add (e.cfg, e.lang)
    for (c, lang) in configs:
      var here: seq[ResEntry]
      for e in es:
        if e.cfg == c and e.lang == lang: here.add e
      if here.len == 0: continue
      var typ: Bytes
      let hdr = 20 + 64
      typ.u16(0x0201); typ.u16(hdr); typ.u32(hdr + 4 * n + 16 * here.len)
      typ.u8(ti + 1); typ.u8(0); typ.u16(0); typ.u32(n); typ.u32(hdr + 4 * n)
      typ.add configBytes(c, lang)
      var at = 0
      for k in tk:                                # offsets of the entries (none: not here)
        var found = false
        for e in here:
          if e.key == k: found = true
        if found:
          typ.u32(16 * at)
          inc at
        else: typ.u32(0xFFFFFFFF'u32)
      for k in tk:
        for e in here:
          if e.key != k: continue
          typ.u16(8); typ.u16(0); typ.u32(keys.find(e.key))
          typ.u16(8); typ.u8(0); typ.u8(e.kind)
          typ.u32(if e.kind == TString: uint32(values.find(e.path)) else: e.data)
      chunks.add typ
  const header = 288
  p.u16(0x0200); p.u16(header)
  p.u32(header + typeStrings.len + keyStrings.len + chunks.len)
  p.u32(0x7f)
  let w = newWideCString(pkg)
  var n = 0
  while int(w[n]) != 0 and n < 127:
    p.u16(int(w[n])); inc n
  for _ in n ..< 128: p.u16(0)
  p.u32(header); p.u32(typeNames.len)
  p.u32(header + typeStrings.len); p.u32(keys.len)
  p.u32(0)
  p.add typeStrings
  p.add keyStrings
  p.add chunks
  let valuePool = stringPool(values, utf8 = true)
  result.u16(0x0002); result.u16(12); result.u32(12 + valuePool.len + p.len)
  result.u32(1)
  result.add valuePool
  result.add p

proc resourceTable(pkg: string; widget = false): Bytes =
  resourceTable(pkg, ResOptions(widget: widget))

proc adaptiveIconXml(o: ResOptions): XNode =
  ## (Android 8 and later: the icon of two layers, the launcher's own shape cut round them)
  XNode(name: "adaptive-icon", kids: @[
    XNode(name: "background", attrs: @[iAttr("drawable", 0x01010199, resId(o, "drawable", "icon_bg"), TRef)]),
    XNode(name: "foreground", attrs: @[iAttr("drawable", 0x01010199, resId(o, "drawable", "icon_fg"), TRef)])])

const ShortcutExtra = "org.retro.shortcut"

proc shortcutsXml(o: ResOptions; pkg: string; actions: openArray[string]): XNode =
  ## (the launcher's shortcuts -- a long press on the app's icon --: each starts the app with
  ## its action, which the app reads as notificationActions' ("shortcut", action))
  result = XNode(name: "shortcuts")
  for i, a in actions:
    result.kids.add XNode(name: "shortcut", attrs: @[
      sAttr("shortcutId", 0x01010528, "s" & $i),
      bAttr("enabled", 0x0101000e, true),
      iAttr("icon", 0x01010002, int(IconRes), TRef),
      iAttr("shortcutShortLabel", 0x01010529, resId(o, "string", "shortcut" & $i), TRef)],
      kids: @[XNode(name: "intent", attrs: @[
        sAttr("action", 0x0101002d, "android.intent.action.VIEW"),
        sAttr("targetPackage", 0x01010021, pkg),
        sAttr("targetClass", 0x0101002f, "org.retro.RetroActivity")],
        kids: @[XNode(name: "extra", attrs: @[
          sAttr("name", 0x01010003, ShortcutExtra),
          sAttr("value", 0x01010024, a)])])])

proc imeXml(langs: openArray[string]): XNode =
  ## (0.99.50, --ime: what Android lists of the keyboard -- its settings page, the app's activity; a
  ## subtype for each language)
  # (0.99.51, `configChanges`: Android 12 on leaves the keyboard's view as it is when the screen turns, its density,
  # its size or its colors change: made again, on Android 16 it came without a surface now and then)
  result = XNode(name: "input-method", attrs: @[
    iAttr("configChanges", 0x0101001f, 0x40003FF4, THex),
    sAttr("settingsActivity", 0x01010225, "org.retro.RetroActivity"),
    bAttr("supportsSwitchingToNextInputMethod", 0x010103eb, true)])
  for i, l in langs:
    let latin = l.split({'_', '-'})[0].toLowerAscii notin ["ar", "fa", "ur", "he", "iw", "ru", "uk", "bg", "el", "hi",
      "bn", "ta", "te", "th", "ja", "ko", "zh", "ka", "hy", "am", "ckb", "ps", "sd", "ug"]
    result.kids.add XNode(name: "subtype", attrs: @[
      sAttr("imeSubtypeLocale", 0x010102ec, l.replace('-', '_')),
      sAttr("imeSubtypeMode", 0x010102ed, "keyboard"),
      bAttr("isAsciiCapable", 0x010103e9, latin),
      iAttr("subtypeId", 0x010103c1, 0x5254 + i),
      sAttr("languageTag", 0x01010508, l.replace('_', '-'))])

proc keptBack(all: bool; paths: openArray[string]): seq[XNode] =
  ## (what stays on the phone, --backup: a file or folder of the app's own folder, in both its storages -- the one
  ## that can be read before the phone is unlocked too --, or all of it)
  proc rule(domain, path: string): XNode =
    XNode(name: "exclude", attrs: @[XAttr(name: "domain", kind: TString, str: domain),
                                    XAttr(name: "path", kind: TString, str: path)])
  if all:
    for d in ["root", "file", "database", "sharedpref", "external", "device_root", "device_file",
              "device_database", "device_sharedpref"]:
      result.add rule(d, ".")
  else:
    for p in paths:
      for d in ["file", "device_file"]: result.add rule(d, p)

proc backupXml(all: bool; paths: openArray[string]): XNode =
  ## (0.99.54, Naqra's: Android's own copy in the user's cloud, up to Android 11)
  XNode(name: "full-backup-content", kids: keptBack(all, paths))

proc transferXml(all: bool; paths: openArray[string]): XNode =
  ## (... from Android 12 on: the cloud's, and a new phone set up from this one, which `allowBackup=false` does not stop)
  XNode(name: "data-extraction-rules", kids: @[
    XNode(name: "cloud-backup", kids: keptBack(all, paths)),
    XNode(name: "device-transfer", kids: keptBack(all, paths))])

proc widgetLayout(): XNode =
  ## The widget (RemoteViews' views only): a dark line round a grey face,
  ## the icon, the title over the text, two buttons -- 3.1's colours.
  proc a(name: string; id: uint32; v: int; kind = TDec): XAttr = iAttr(name, id, v, kind)
  proc size(w, h: int): seq[XAttr] =
    @[a("layout_width", 0x010100f4, w, if w < 0: TDec else: TDimen),
      a("layout_height", 0x010100f5, h, if h < 0: TDec else: TDimen)]
  const Match = -1
  const Wrap = -2
  proc button(name: string): XNode =
    XNode(name: "TextView", attrs: @[
      a("id", 0x010100d0, widgetId(name), TRef),
      colorAttr("background", 0x010100d4, 0xFFDFDFDF'u32),
      a("gravity", 0x010100af, 0x11, THex),
      a("paddingLeft", 0x010100d6, dp(12), TDimen),
      a("paddingRight", 0x010100d8, dp(12), TDimen),
      a("layout_marginLeft", 0x010100f7, dp(6), TDimen),
      a("minHeight", 0x01010140, dp(36), TDimen),
      colorAttr("textColor", 0x01010098, 0xFF000000'u32),
      a("textSize", 0x01010095, sp(13), TDimen),
      a("visibility", 0x010100dc, 2)] & size(Wrap, Wrap))  # (gone)
  proc label(name: string; textSize, maxLines: int; bold: bool): XNode =
    result = XNode(name: "TextView", attrs: @[
      a("id", 0x010100d0, widgetId(name), TRef),
      a("ellipsize", 0x010100ab, 3),               # end
      a("maxLines", 0x01010153, maxLines),
      colorAttr("textColor", 0x01010098, 0xFF000000'u32),
      a("textSize", 0x01010095, sp(textSize), TDimen)] & size(Match, Wrap))
    if bold: result.attrs.add a("textStyle", 0x01010097, 1, THex)
  XNode(name: "FrameLayout", attrs: @[
    colorAttr("background", 0x010100d4, 0xFF000000'u32),
    a("padding", 0x010100d5, dp(1), TDimen)] & size(Match, Match),
    kids: @[XNode(name: "LinearLayout", attrs: @[
      a("id", 0x010100d0, widgetId("box"), TRef),
      colorAttr("background", 0x010100d4, 0xFFC0C0C0'u32),
      a("gravity", 0x010100af, 0x10, THex),                    # center_vertical
      a("orientation", 0x010100c4, 0),                         # horizontal
      a("padding", 0x010100d5, dp(8), TDimen)] & size(Match, Match),
      kids: @[
        XNode(name: "ImageView", attrs: @[
          a("id", 0x010100d0, widgetId("icon"), TRef),
          a("src", 0x01010119, int(IconRes), TRef)] & size(dp(40), dp(40))),
        XNode(name: "LinearLayout", attrs: @[
          a("orientation", 0x010100c4, 1),                     # vertical
          a("paddingLeft", 0x010100d6, dp(8), TDimen),
          a("layout_weight", 0x01010181, int(0x3f800000'u32), TFloat)] & size(dp(0), Wrap),
          kids: @[label("title", 15, 1, true), label("text", 13, 2, false)]),
        button("button1"), button("button2")]),
      XNode(name: "ImageView", attrs: @[
        a("id", 0x010100d0, widgetId("picture"), TRef),
        a("scaleType", 0x0101011d, 3),                         # fitCenter
        a("visibility", 0x010100dc, 2)] & size(Match, Match))])

proc widgetInfo(): XNode =
  ## (the widget for the launcher: four cells by one, sized as the user
  ## likes; the app updates it, the launcher never asks)
  XNode(name: "appwidget-provider", attrs: @[
    iAttr("minWidth", 0x0101013f, dp(250), TDimen),
    iAttr("minHeight", 0x01010140, dp(40), TDimen),
    iAttr("updatePeriodMillis", 0x01010250, 0),
    iAttr("initialLayout", 0x01010251, WidgetLayoutRes, TRef),
    iAttr("resizeMode", 0x01010363, 3, THex),                 # horizontal|vertical
    iAttr("minResizeWidth", 0x01010395, dp(110), TDimen),
    iAttr("minResizeHeight", 0x01010396, dp(40), TDimen),
    iAttr("widgetCategory", 0x010103c4, 1, THex)])            # home_screen

# ---- an App Bundle's manifest and resources: protocol buffers (aapt2's) ----------------

proc pbVarint(b: var Bytes; v: uint64) =
  var x = v
  while x >= 0x80:
    b.add byte((x and 0x7F) or 0x80)
    x = x shr 7
  b.add byte(x)

proc pbInt(b: var Bytes; field: int; v: uint64) =
  b.pbVarint(uint64(field shl 3))
  b.pbVarint(v)

proc pbBytes(b: var Bytes; field: int; v: Bytes) =
  b.pbVarint(uint64((field shl 3) or 2))
  b.pbVarint(uint64(v.len))
  b.add v

proc pbStr(b: var Bytes; field: int; s: string) = b.pbBytes(field, s.toBytes)

proc protoXml(n: XNode; root = true): Bytes =
  ## A manifest in aapt2's proto XML (an App Bundle's manifest).
  var el: Bytes
  if root:
    var ns: Bytes
    ns.pbStr(1, "android"); ns.pbStr(2, AndroidNs)
    el.pbBytes(1, ns)
  el.pbStr(3, n.name)
  for a in n.attrs:
    var at: Bytes
    if a.android: at.pbStr(1, AndroidNs)
    at.pbStr(2, a.name)
    var item, inner: Bytes
    case a.kind
    of TString:
      at.pbStr(3, a.str)
      if a.android:
        inner.pbStr(1, a.str)
        item.pbBytes(2, inner)                    # String
    of TRef:
      at.pbStr(3, "@0x" & toHex(a.data, 8).toLowerAscii)
      inner.pbInt(2, uint64(a.data))
      item.pbBytes(1, inner)                      # Reference
    of TBool:
      at.pbStr(3, if a.data != 0: "true" else: "false")
      inner.pbInt(8, if a.data != 0: 1 else: 0)
      item.pbBytes(7, inner)                      # Primitive: boolean
    of THex:
      at.pbStr(3, "0x" & toHex(a.data, 8).toLowerAscii)
      inner.pbInt(7, uint64(a.data))
      item.pbBytes(7, inner)
    of TDimen:
      at.pbStr(3, $(a.data shr 8) & (if (a.data and 0xF) == 2: "sp" else: "dp"))
      inner.pbInt(13, uint64(a.data))
      item.pbBytes(7, inner)
    of TColor:
      at.pbStr(3, "#" & toHex(a.data, 8).toLowerAscii)
      inner.pbInt(9, uint64(a.data))
      item.pbBytes(7, inner)                      # Primitive: #aarrggbb
    of TFloat:
      at.pbStr(3, $cast[float32](a.data))
      inner.pbVarint(uint64((3 shl 3) or 5))      # (float: fixed 32 bits)
      for i in 0 .. 3: inner.add byte((a.data shr (8 * i)) and 0xFF)
      item.pbBytes(7, inner)
    else:
      at.pbStr(3, $cast[int32](a.data))
      inner.pbInt(6, cast[uint64](int64(cast[int32](a.data))))
      item.pbBytes(7, inner)                      # Primitive: decimal
    if a.resId != 0: at.pbInt(5, uint64(a.resId))
    if item.len > 0: at.pbBytes(6, item)
    el.pbBytes(4, at)
  for k in n.kids: el.pbBytes(5, protoXml(k, false))
  result.pbBytes(1, el)

proc protoResources(pkg: string; o: ResOptions): Bytes =
  ## resources.pb: the resources of resourceTable, as aapt2 writes them.
  var package, pid: Bytes
  pid.pbInt(1, 0x7f)
  package.pbBytes(1, pid); package.pbStr(2, pkg)
  for ti, (t, es) in resTypes(o):
    var typ, tid: Bytes
    tid.pbInt(1, uint64(ti + 1))
    typ.pbBytes(1, tid); typ.pbStr(2, t)
    for ei, k in es.keysOf:
      var entry, eid: Bytes
      eid.pbInt(1, uint64(ei))
      entry.pbBytes(1, eid); entry.pbStr(2, k)
      for e in es:
        if e.key != k: continue
        var item, value, cv, cfg: Bytes
        if e.kind == TString and t == "string":
          var str: Bytes
          str.pbStr(1, e.path)
          item.pbBytes(2, str)                    # String
        elif e.kind == TString:
          var file: Bytes
          file.pbStr(1, e.path)
          file.pbInt(2, if e.path.endsWith(".png"): 1 else: 3)   # PNG, proto XML
          item.pbBytes(5, file)
        else:
          item.pbBytes(6, @[])                    # Id
        value.pbBytes(4, item)
        if e.lang.len > 0: cfg.pbStr(3, e.lang)   # Configuration: locale 3, density 18, sdk_version 24
        case e.cfg
        of rcAny: discard
        of rcNoDpi: cfg.pbInt(18, 0xFFFF)
        of rcDense: cfg.pbInt(18, 640)
        of rcV26:
          cfg.pbInt(18, 0xFFFE)
          cfg.pbInt(24, 26)
        cv.pbBytes(1, cfg)
        cv.pbBytes(2, value)
        entry.pbBytes(6, cv)
      typ.pbBytes(3, entry)
    package.pbBytes(3, typ)
  result.pbBytes(2, package)

proc protoResources(pkg: string; widget = false): Bytes =
  protoResources(pkg, ResOptions(widget: widget))

proc isStored(inZip: string; patterns: openArray[string]): bool =
  ## (--store) The file `inZip` (assets/...) is one of `patterns`': "*.pack" by its name, "sets/*.bin" by its path
  ## under assets/. `*`: any letters but "/"; `?`: one.
  func like(s, p: string; i, j: int): bool =
    if j == p.len: return i == s.len
    if p[j] == '*':
      for k in i .. s.len:
        if like(s, p, k, j + 1): return true
        if k < s.len and s[k] == '/': return false
      return false
    i < s.len and (p[j] == s[i] or (p[j] == '?' and s[i] != '/')) and like(s, p, i + 1, j + 1)
  if not inZip.startsWith("assets/"): return false
  let path = inZip["assets/".len .. ^1]
  for raw in patterns:
    let p = if raw.startsWith("assets/"): raw["assets/".len .. ^1] else: raw
    if like(if '/' in p: path else: path[path.rfind('/') + 1 .. ^1], p, 0, 0): return true

proc bundleConfig(stored: openArray[string] = []): Bytes =
  ## BundleConfig.pb: the bundletool it is made for, and the native
  ## libraries kept uncompressed in the APKs made of it, on 16 KB pages; the
  ## assets of `stored` (--store) too.
  var tool, opt, uncompressed: Bytes
  tool.pbStr(2, "1.15.6")
  result.pbBytes(1, tool)
  uncompressed.pbInt(1, 1)
  uncompressed.pbInt(2, 2)
  opt.pbBytes(2, uncompressed)
  result.pbBytes(2, opt)
  var globs: Bytes
  for raw in stored:
    let p = if raw.startsWith("assets/"): raw["assets/".len .. ^1] else: raw
    globs.pbStr(1, "assets/" & p)
    if '/' notin p: globs.pbStr(1, "assets/**/" & p)
  if globs.len > 0: result.pbBytes(3, globs)

# ---- zip -------------------------------------------------------------------------

type ZipFile = object
  data: Bytes
  central: Bytes
  count: int

proc addFile(z: var ZipFile; name: string; content: Bytes; align = 4;
             compress = true) =
  ## Deflated when that makes it smaller, else stored with its data aligned
  ## to `align` bytes (as zipalign does).
  let offset = z.data.len
  let crc = crc32(content)
  # (0.99.52, Qaws': codes made for what is in it, at the highest level, on all the cores: a library an eighth
  # smaller than with deflate's fixed ones)
  var packed = if compress: deflatePieces(content, 1 shl 20, 9).stream else: @[]
  let deflated = compress and packed.len < content.len
  if not deflated: packed = content
  let methodNo = if deflated: 8 else: 0
  var extra = 0
  if align > 1 and not deflated:
    let base = offset + 30 + name.len
    extra = 6
    while (base + extra) mod align != 0: inc extra
  var h: Bytes
  h.u32(0x04034b50); h.u16(if deflated: 20 else: 10); h.u16(0); h.u16(methodNo)
  h.u16(0); h.u16(0x21)                           # 1980-01-01 00:00
  h.u32(crc); h.u32(packed.len); h.u32(content.len)
  h.u16(name.len); h.u16(extra)
  h.add name
  if extra > 0:
    h.u16(0xd935); h.u16(extra - 4); h.u16(align)  # zipalign's own field
    for _ in 6 ..< extra: h.add 0
  z.data.add h
  z.data.add packed
  var c: Bytes
  c.u32(0x02014b50); c.u16(0x031E); c.u16(if deflated: 20 else: 10); c.u16(0)
  c.u16(methodNo); c.u16(0); c.u16(0x21)
  c.u32(crc); c.u32(packed.len); c.u32(content.len)
  c.u16(name.len); c.u16(0); c.u16(0); c.u16(0); c.u16(0)
  c.u32(0o100644 shl 16); c.u32(offset)
  c.add name
  z.central.add c
  inc z.count

proc eocd(z: ZipFile; cdOffset: int): Bytes =
  result.u32(0x06054b50); result.u16(0); result.u16(0)
  result.u16(z.count); result.u16(z.count)
  result.u32(z.central.len); result.u32(cdOffset); result.u16(0)

proc finish(z: ZipFile): Bytes =
  result = z.data
  result.add z.central
  result.add z.eocd(z.data.len)

# ---- APK signature scheme v2 ---------------------------------------------------------

proc lp(b: Bytes): Bytes =
  result.u32(b.len)
  result.add b

proc chunkedDigest(sections: openArray[Bytes]): Bytes =
  const Mb = 1 shl 20
  var digests: Bytes
  var n = 0
  for s in sections:
    var i = 0
    while i < s.len:
      let e = min(s.len, i + Mb)
      var head: Bytes = @[0xa5'u8]
      head.u32(e - i)
      digests.add sha256(head, s[i ..< e])
      inc n
      i = e
  var top: Bytes = @[0x5a'u8]
  top.u32(n)
  sha256(top, digests)

proc signV2(z: ZipFile; keyPem, certDer, work: string): Bytes =
  let entries = z.data
  let cdOffset = entries.len
  let tail = z.eocd(cdOffset)
  let digest = chunkedDigest([entries, z.central, tail])
  const Alg = 0x0103            # RSASSA-PKCS1-v1_5, SHA2-256 chunks
  var digestPair: Bytes
  digestPair.u32(Alg)
  digestPair.add lp(digest)
  let cert = readFile(certDer).toBytes
  var signedData = lp(lp(digestPair))
  signedData.add lp(lp(cert))
  signedData.add lp(@[])
  let key = try: readRsaKey(readFile(keyPem))
            except RsaError as e: die "the key " & keyPem & ": " & e.msg
            except IOError: die "cannot read the key " & keyPem
  var sigPair: Bytes
  sigPair.u32(Alg)
  sigPair.add lp(key.sign(signedData))
  var signer = lp(signedData)
  signer.add lp(lp(sigPair))
  signer.add lp(key.publicKeyDer)
  let value = lp(lp(signer))
  var pairs: Bytes
  pairs.u64(4 + value.len)
  pairs.u32(0x7109871a)
  pairs.add value
  var blk: Bytes
  let size = pairs.len + 8 + 16
  blk.u64(size)
  blk.add pairs
  blk.u64(size)
  blk.add "APK Sig Block 42"
  result = entries
  result.add blk
  result.add z.central
  result.add z.eocd(cdOffset + blk.len)

# ---- checks on the built library --------------------------------------------------------

const SystemLibs = ["libc.so", "libm.so", "libdl.so", "liblog.so", "libandroid.so",
                    "libz.so", "libEGL.so", "libGLESv2.so", "libGLESv3.so",
                    "libvulkan.so", "libjnigraphics.so", "libOpenSLES.so",
                    "libaaudio.so", "libmediandk.so", "libcamera2ndk.so",
                    "libnativewindow.so", "libstdc++.so", "libsync.so"]

proc neededLibs(path: string): seq[string] =
  ## DT_NEEDED entries of a 64- or 32-bit little-endian ELF shared library.
  let f = readFile(path)
  if f.len < 64 or f[0 .. 3] != "\x7fELF": die path & " is not an ELF file"
  let is64 = f[4] == '\x02'
  proc rd(at, n: int): int =
    for i in countdown(n - 1, 0): result = (result shl 8) or ord(f[at + i])
  let phoff = if is64: rd(0x20, 8) else: rd(0x1C, 4)
  let phsize = if is64: rd(0x36, 2) else: rd(0x2A, 2)
  let phnum = if is64: rd(0x38, 2) else: rd(0x2C, 2)
  var loads: seq[(int, int, int)]          # vaddr, offset, filesz
  var dynOff, dynSize = 0
  for i in 0 ..< phnum:
    let p = phoff + i * phsize
    let kind = rd(p, 4)
    let (off, vaddr, filesz) =
      if is64: (rd(p + 8, 8), rd(p + 16, 8), rd(p + 32, 8))
      else: (rd(p + 4, 4), rd(p + 8, 4), rd(p + 16, 4))
    if kind == 1: loads.add (vaddr, off, filesz)
    if kind == 2: (dynOff, dynSize) = (off, filesz)
  proc fileOf(vaddr: int): int =
    for (va, off, sz) in loads:
      if vaddr >= va and vaddr < va + sz: return vaddr - va + off
    -1
  let entSize = if is64: 16 else: 8
  var strtab = -1
  var needed: seq[int]
  var i = dynOff
  while i + entSize <= dynOff + dynSize:
    let tag = if is64: rd(i, 8) else: rd(i, 4)
    let val = if is64: rd(i + 8, 8) else: rd(i + 4, 4)
    if tag == 0: break
    if tag == 1: needed.add val
    if tag == 5: strtab = fileOf(val)
    i += entSize
  if strtab < 0: return
  for n in needed:
    var s = ""
    var k = strtab + n
    while k < f.len and f[k] != '\0':
      s.add f[k]
      inc k
    result.add s

# ---- toolchain ----------------------------------------------------------------------------

type
  Abi = object
    name, cpu, triple: string
    dir: string          ## its folder in a sysroot's usr/lib and usr/include
    rt: string           ## compiler-rt's name for it
    zig: string          ## zig's target (the API level is added: .24)
  Toolchain = object
    cc, ld: string       ## what Nim runs to compile, and to link
    kind: string         ## cc, termux, ndk, clang or zig: each its own nimcache
    what: string         ## (shown when compiling)

const Abis = [
  Abi(name: "arm64-v8a", cpu: "arm64", triple: "aarch64-linux-android",
      dir: "aarch64-linux-android", rt: "aarch64", zig: "aarch64-linux-android"),
  Abi(name: "armeabi-v7a", cpu: "arm", triple: "armv7a-linux-androideabi",
      dir: "arm-linux-androideabi", rt: "arm", zig: "arm-linux-androideabi"),
  Abi(name: "x86_64", cpu: "amd64", triple: "x86_64-linux-android",
      dir: "x86_64-linux-android", rt: "x86_64", zig: "x86_64-linux-android"),
  Abi(name: "x86", cpu: "i386", triple: "i686-linux-android",
      dir: "i686-linux-android", rt: "i686", zig: "x86-linux-android")]

proc inTermux(): bool =
  getEnv("PREFIX").contains("com.termux") or getEnv("TERMUX_VERSION").len > 0

proc ndkRoot(): string =
  for v in ["ANDROID_NDK_HOME", "ANDROID_NDK_ROOT", "ANDROID_NDK", "NDK_HOME"]:
    let d = getEnv(v)
    if d.len > 0 and dirExists(d): return d
  for v in ["ANDROID_HOME", "ANDROID_SDK_ROOT"]:
    let d = getEnv(v) / "ndk"
    if dirExists(d):
      var best = ""
      for kind, p in walkDir(d):
        if kind in {pcDir, pcLinkToDir} and p > best: best = p
      if best.len > 0: return best
  ""

# ---- the NDK, fetched when there is none --------------------------------------------------

const NdkVersion = "r27c"
  ## The NDK fetched (an LTS release)

proc ndkUrl(): string =
  let env = getEnv("RETRO_NDK_URL")
  if env.len > 0: return env
  let host = when defined(windows): "windows" elif defined(macosx): "darwin" else: "linux"
  let ext = when defined(macosx): ".dmg" else: ".zip"
  "https://dl.google.com/android/repository/android-ndk-" & NdkVersion & "-" & host & ext

proc fetchedNdkHome(): string =
  getEnv("RETRO_NDK_DIR", getHomeDir() / ".retro" / "ndk")

proc findNdkIn(dir: string): string =
  ## (an NDK under `dir`: the folder holding toolchains/)
  if dirExists(dir / "toolchains" / "llvm"): return dir
  if not dirExists(dir): return ""
  for kind, p in walkDir(dir):
    if kind in {pcDir, pcLinkToDir} and dirExists(p / "toolchains" / "llvm"): return p
  ""

proc download(url, file: string) =
  ## (with what the system has: curl -- Windows 10, macOS and Linux have it --,
  ## wget, or PowerShell)
  if url.startsWith("file://"):
    try: copyFile(url[7 .. ^1], file)
    except OSError as e: die "cannot copy " & url & ": " & e.msg
    return
  if findExe("curl").len > 0:
    runShown(quoteShellCommand(["curl", "-fL", "--retry", "3", "-o", file, url]), "downloading " & url)
  elif findExe("wget").len > 0:
    runShown(quoteShellCommand(["wget", "-O", file, url]), "downloading " & url)
  elif defined(windows):
    runShown("powershell -NoProfile -Command \"Invoke-WebRequest -Uri '" & url & "' -OutFile '" & file & "'\"",
             "downloading " & url)
  else:
    die "cannot download " & url & ": no curl or wget"

proc unpack(file, dest: string) =
  ## (a zip with the system's unzip or tar, else our own; a .dmg on a Mac)
  if file.toLowerAscii.endsWith(".dmg"):
    let mnt = dest / "mnt"
    createDir(mnt)
    run(quoteShellCommand(["hdiutil", "attach", "-nobrowse", "-readonly", "-mountpoint", mnt, file]),
        "opening the NDK disk image")
    try:
      for kind, p in walkDir(mnt):
        if p.endsWith(".app") and dirExists(p / "Contents" / "NDK"):
          run(quoteShellCommand(["cp", "-R", p / "Contents" / "NDK", dest / ("android-ndk-" & NdkVersion)]),
              "copying the NDK")
    finally:
      discard execCmd(quoteShellCommand(["hdiutil", "detach", mnt]))
    return
  if findExe("unzip").len > 0 and not defined(windows):
    run(quoteShellCommand(["unzip", "-q", "-o", file, "-d", dest]), "unpacking the NDK")
  elif findExe("tar").len > 0 and (defined(windows) or defined(macosx)):
    run(quoteShellCommand(["tar", "-xf", file, "-C", dest]), "unpacking the NDK")
  else:
    try: extractZip(file, dest)
    except ZipError as e: die "unpacking the NDK: " & e.msg
    # (our unzip keeps no permissions: the tools made runnable)
    for p in walkDirRec(dest):
      if "/bin/" in p.replace('\\', '/'):
        try: setFilePermissions(p, getFilePermissions(p) + {fpUserExec, fpGroupExec, fpOthersExec})
        except OSError: discard

proc fetchNdk*(): string =
  ## The NDK fetched once into ~/.retro/ndk (or $RETRO_NDK_DIR): its root.
  let base = fetchedNdkHome()
  result = findNdkIn(base)
  if result.len > 0: return
  createDir(base)
  let url = ndkUrl()
  var name = url.extractFilename
  let q = name.find('?')
  if q >= 0: name = name[0 ..< q]
  let file = base / name
  echo "Fetching the Android NDK ", NdkVersion, " (once; about 700 MB) into ", base
  if not fileExists(file): download(url, file)
  echo "Unpacking it..."
  unpack(file, base)
  removeFile(file)
  result = findNdkIn(base)
  if result.len == 0: die "the NDK fetched from " & url & " has no toolchains/ folder"
  echo "The NDK is in ", result

# ---- no NDK: the Android sysroot in retroapk -----------------------------------------
#
# Android's headers (Vulkan's as the NDK has them), the crt objects, stubs of the
# system libraries (libc, libm, libdl, liblog, libandroid) and LLVM's compiler-rt
# builtins, for arm64-v8a (phones) and x86_64 (the emulator) at API 24: made by
# tools/android/mksysroot.sh from AOSP's, LLVM's and Khronos's sources, carried inside
# retroapk (staticRead) and unpacked once. With it any clang that has lld,
# or zig, builds an app's libmain.so as the NDK's clang does.

const
  SysrootApi = 24
    ## the API level of the sysroot's libraries (the kit's minSdk)
  SysrootAbis = ["arm64-v8a", "x86_64"]
    ## (armeabi-v7a and x86, 32-bit, need the NDK)
  SysrootFile = currentSourcePath().parentDir.parentDir / "tools" / "android" /
                "sysroot.tar.gz"
  SysrootPacked = when fileExists(SysrootFile): staticRead(SysrootFile) else: ""

proc sysrootArchive(): string =
  ## (inside retroapk; else the file, if it is where retroapk was built from)
  if SysrootPacked.len > 0: return SysrootPacked
  try: readFile(SysrootFile) except IOError: ""

proc gunzip(z: string): Bytes =
  ## The content of a gzip file (its one member).
  if z.len < 18 or ord(z[0]) != 0x1f or ord(z[1]) != 0x8b or ord(z[2]) != 8:
    raise newException(ValueError, "not a gzip file")
  let flags = ord(z[3])
  var p = 10
  if (flags and 4) != 0: p += 2 + (ord(z[p]) or (ord(z[p + 1]) shl 8))  # extra
  for bit in [8, 16]:                                                    # name, comment
    if (flags and bit) != 0:
      while p < z.len and z[p] != '\0': inc p
      inc p
  if (flags and 2) != 0: p += 2                                          # header CRC
  var used = 0
  result = inflate(z.toOpenArrayByte(0, z.high), p, addr used)
  let q = p + used
  if q + 8 > z.len: raise newException(ValueError, "the gzip file ends too soon")
  var crc = 0'u32
  for i in 0 .. 3: crc = crc or (uint32(ord(z[q + i])) shl (8 * i))
  if crc32(result) != crc: raise newException(ValueError, "the gzip file is damaged")

proc untar(t: Bytes; dest: string) =
  ## The files and folders of a tar archive (ustar) under `dest`.
  proc field(at, n: int): string =
    for i in at ..< at + n:
      if t[i] == 0: break
      result.add char(t[i])
  var p = 0
  while p + 512 <= t.len:
    let name = field(p, 100)
    if name.len == 0: break                      # the end (zero blocks)
    let prefix = if field(p + 257, 5) == "ustar": field(p + 345, 155) else: ""
    let size = parseOctInt(field(p + 124, 12).strip)
    let kind = char(t[p + 156])
    let target = safeTarget(dest, (if prefix.len > 0: prefix & "/" else: "") & name)
    p += 512
    if size < 0 or p + size > t.len: raise newException(ValueError, "the tar file ends too soon")
    case kind
    of '0', '\0':
      createDir(target.parentDir)
      writeFile(target, t.toOpenArray(p, p + size - 1))
    of '5': createDir(target)
    else: discard                                # (links: the sysroot has none)
    p += (size + 511) div 512 * 512

proc sysrootDir(): string =
  ## The sysroot, unpacked once into ~/.retro/android-sysroot/api24-<crc>
  ## (or into $RETRO_SYSROOT_DIR; a sysroot already there is used as it is).
  ## "" when retroapk carries none.
  let own = getEnv("RETRO_SYSROOT_DIR")
  if own.len > 0 and fileExists(own / "usr" / "include" / "stdio.h"): return own
  let packed = sysrootArchive()
  if packed.len == 0: return ""
  let id = "api" & $SysrootApi & "-" &
           toHex(crc32(packed.toOpenArrayByte(0, packed.high)), 8).toLowerAscii
  result = if own.len > 0: own else: getHomeDir() / ".retro" / "android-sysroot" / id
  if fileExists(result / ".retro-sysroot"): return
  echo "Unpacking the Android sysroot (", packed.len div 1024, " KB: headers and ",
       "libraries, no NDK) into ", result
  # (into a folder of its own, renamed when complete: two builds at once
  # never see half a sysroot)
  let part = if own.len > 0: own else: result & ".part" & $getCurrentProcessId()
  try:
    if part != own: removeDir(part)
    untar(gunzip(packed), part)
    writeFile(part / ".retro-sysroot", id & "\n")
  except CatchableError as e:
    die "unpacking the Android sysroot into " & part & ": " & e.msg
  if part != result:
    try: moveDir(part, result)
    except OSError:
      try: removeDir(part) except OSError: discard
      if not fileExists(result / ".retro-sysroot"): die "cannot make " & result

proc clangCandidates(): seq[tuple[clang, lld: string]] =
  ## Every clang found that has an lld to link with: next to it, on the
  ## PATH, or (macOS) Homebrew's lld. Apple's clang has none.
  var clangs: seq[string]
  proc add(p: string) =
    if p.len > 0 and fileExists(p) and p notin clangs: clangs.add p
  proc found(name: string) =
    # (ccache's folder first on the PATH -- Fedora's way, the CI's: its link to ccache kept as
    # it is, not ccache itself, which run as clang runs the real one)
    let p = findExe(name)
    add(if p.extractFilename.startsWith("ccache"): findExe(name, followSymlinks = false) else: p)
  when defined(macosx):
    for d in ["/opt/homebrew/opt/llvm/bin", "/usr/local/opt/llvm/bin"]: add(d / "clang")
  found("clang")
  when defined(windows):
    for v in ["ProgramFiles", "ProgramW6432"]:
      if getEnv(v).len > 0: add(getEnv(v) / "LLVM" / "bin" / "clang.exe")
    add(r"C:\Program Files\LLVM\bin\clang.exe")
  for v in countdown(30, 14): found("clang-" & $v)   # (Debian's clang-18...)
  for c in clangs:
    let name = c.extractFilename.changeFileExt("")
    let ver = if name.startsWith("clang-"): name[5 .. ^1] else: ""
    var llds = @[c.parentDir / "ld.lld" & ExeExt]
    if ver.len > 0: llds.add c.parentDir / "ld.lld" & ver & ExeExt
    # (the link's own name: Debian's ld.lld links to lld, which run by that name will not link)
    llds.add findExe("ld.lld", followSymlinks = false)
    if ver.len > 0: llds.add findExe("ld.lld" & ver, followSymlinks = false)
    when defined(macosx):
      llds.add ["/opt/homebrew/opt/lld/bin/ld.lld", "/usr/local/opt/lld/bin/ld.lld"]
    for l in llds:
      if l.len > 0 and fileExists(l):
        result.add (c, l)
        break

proc findZig(): string =
  ## zig on the PATH, or the one pip installs (pip install ziglang).
  result = findExe("zig")
  if result.len > 0: return
  for py in ["python3", "python", "py"]:
    let exe = findExe(py)
    if exe.len == 0: continue
    let (dir, code) = execCmdEx(quoteShellCommand([exe, "-c",
      "import os, sys, ziglang; sys.stdout.write(os.path.dirname(ziglang.__file__))"]))
    if code == 0 and fileExists(dir.strip / "zig" & ExeExt): result = dir.strip / "zig" & ExeExt; return

proc writeWrapper(path: string; env: openArray[(string, string)];
                  cmd, before, after: openArray[string]): bool =
  ## A script that runs `cmd before... <its own arguments> after...`: Nim
  ## runs one program to compile and one to link (a sh script; a .cmd on
  ## Windows, as the NDK's own). True when it is new or changed.
  var s = ""
  when defined(windows):
    proc q(a: string): string = "\"" & a.replace("%", "%%") & "\""
    s = "@echo off\r\nrem made by retroapk for each build (Android without the NDK)\r\n"
    for (k, v) in env: s.add "set \"" & k & "=" & v.replace("%", "%%") & "\"\r\n"
    for a in cmd: s.add q(a) & " "
    for a in before: s.add q(a) & " "
    s.add "%*"
    for a in after: s.add " " & q(a)
    s.add "\r\nif errorlevel 1 exit /b 1\r\n"
  else:
    proc q(a: string): string = "'" & a.replace("'", "'\\''") & "'"
    s = "#!/bin/sh\n# made by retroapk for each build (Android without the NDK)\n"
    for (k, v) in env: s.add k & "=" & q(v) & "; export " & k & "\n"
    s.add "exec"
    for a in cmd: s.add " " & q(a)
    for a in before: s.add " " & q(a)
    s.add " \"$@\""
    for a in after: s.add " " & q(a)
    s.add "\n"
  if fileExists(path) and readFile(path) == s: return false
  writeFile(path, s)
  when not defined(windows):
    setFilePermissions(path, {fpUserRead, fpUserWrite, fpUserExec, fpGroupRead,
                              fpGroupExec, fpOthersRead, fpOthersExec})
  true

proc probe(t: Toolchain; dir, tag: string; changed: bool): string =
  ## "" when `t` compiles and links a small library for Android, else what
  ## went wrong (tried once for each new set of wrappers).
  let stamp = dir / tag & ".ok"
  if not changed and fileExists(stamp): return ""
  let c = dir / tag & "-probe.c"
  writeFile(c, "#include <stdio.h>\n#include <android/log.h>\n" &
               "int retro_probe(void) {\n  __android_log_print(ANDROID_LOG_INFO, \"retro\", \"probe\");\n" &
               "  return printf(\"%d\", __ANDROID_API__);\n}\n")
  let o = dir / tag & "-probe.o"
  let so = dir / tag & "-probe.so"
  removeFile(stamp)
  for cmd in [quoteShellCommand([t.cc, "-O2", "-c", c, "-o", o]),
              quoteShellCommand([t.ld, "-shared", "-o", so, o])]:
    if verbose: echo "+ ", cmd
    let (output, code) = execCmdEx(cmd)
    if code != 0: return (if output.strip.len > 0: output.strip else: "exit code " & $code)
  writeFile(stamp, "")
  ""

proc hardenFlags(t: Toolchain; abi: Abi; dir: string): seq[string] =
  ## (0.99.61, from Daftar) The guards of a release build this compiler knows, each tried on a small file: the stack
  ## protector; on arm64 signed return addresses and marked landing places (the linker says so in the library where every
  ## object of it does -- Nim's, the kit's C, the start files and compiler-rt retroapk carries).
  for flag in ["-fstack-protector-strong", "-mbranch-protection=standard"]:
    if "branch" in flag and abi.name != "arm64-v8a": continue
    let c = dir / "guard.c"
    writeFile(c, "extern int g(char *);\nint f(int n) { char b[64]; b[0] = (char)n; return g(b); }\n")
    let (_, code) = execCmdEx(quoteShellCommand([t.cc, flag, "-Werror", "-O2", "-c", c, "-o", dir / "guard.o"]))
    if code == 0: result.add "--passC:" & flag

proc firstError(output: string): string =
  ## (the line of a compiler's output that says what is wrong)
  for l in output.splitLines:
    if "error" in l.toLowerAscii: return l.strip
  output.strip.splitLines[^1]

proc noNdkToolchain(abi: Abi; minSdk: int; work, choice: string): Toolchain =
  ## The sysroot in retroapk with a clang that has lld ("clang"), or with
  ## zig ("zig"), or the first of them that works ("auto"); kind "" when
  ## there is none.
  if abi.name notin SysrootAbis or minSdk < SysrootApi: return
  let sys = sysrootDir()
  if sys.len == 0: return
  let api = $max(minSdk, SysrootApi)
  let lib = sys / "usr" / "lib" / abi.dir / $SysrootApi
  let rt = sys / "usr" / "lib" / abi.dir / "libclang_rt.builtins-" & abi.rt & "-android.a"
  let dir = work / "toolchain"
  createDir(dir)
  let ext = when defined(windows): ".cmd" else: ""
  # as the NDK's clang: position-independent; 16 KB pages; the library's
  # own name (DT_SONAME)
  let linking = @["-Wl,-z,max-page-size=16384", "-Wl,-z,noexecstack",
                  "-Wl,-soname,libmain.so", "-L" & lib] &
    # (0.99.58: AAudio and the libraries that came with Android 8, for an app made for no older one)
    (if max(minSdk, SysrootApi) >= 26: @["-L" & sys / "usr" / "lib" / abi.dir / "26"] else: @[])
  # Android before 10 (API 29) has no ELF TLS: emulated TLS, also for the
  # code an LTO link makes
  let tls = if parseInt(api) < 29: @["-Wl,-plugin-opt=-emulated-tls"] else: @[]
  if choice in ["auto", "clang"]:
    for (clang, lld) in clangCandidates():
      let target = @["--target=" & abi.triple & api, "--sysroot=" & sys, "-fPIC", "-DANDROID"]
      let useLld = if lld == clang.parentDir / "ld.lld" & ExeExt: "-fuse-ld=lld"
                   else: "--ld-path=" & lld
      let t = Toolchain(cc: dir / abi.name & "-clang-cc" & ext,
                        ld: dir / abi.name & "-clang-ld" & ext, kind: "clang",
                        what: "clang + lld, no NDK: " & clang)
      var changed = writeWrapper(t.cc, [], [clang], target, [])
      # the crt objects, the stubs and compiler-rt as the NDK's clang adds
      # them; nothing of the system the build runs on
      changed = writeWrapper(t.ld, [], [clang],
        target & @[useLld, "-nostdlib"] & linking & tls & @[lib / "crtbegin_so.o"],
        [rt, "-lc", "-lm", "-ldl", "-llog", "-landroid", rt, lib / "crtend_so.o"]) or changed
      let why = probe(t, dir, abi.name & "-clang", changed)
      if why.len == 0: return t
      echo "(", clang, " cannot build for ", abi.name, ": ", firstError(why), ")"
  if choice in ["auto", "zig"]:
    let zig = findZig()
    if zig.len > 0:
      # zig cc reads the sysroot from a "libc paths" file (and adds the crt
      # objects and libc, libm, libdl itself, and its own compiler-rt)
      let libc = dir / abi.name & "-zig-libc.txt"
      let paths = "include_dir=" & sys / "usr" / "include" & "\n" &
                  "sys_include_dir=" & sys / "usr" / "include" / abi.dir & "\n" &
                  "crt_dir=" & lib & "\ngcc_dir=" & lib & "\n" &
                  "msvc_lib_dir=\nkernel32_lib_dir=\ndarwin_sdk_dir=\n"
      var changed = not fileExists(libc) or readFile(libc) != paths
      if changed: writeFile(libc, paths)
      let target = @["-target", abi.zig & "." & api, "-fno-sanitize=all", "-fPIC", "-DANDROID"]
      let t = Toolchain(cc: dir / abi.name & "-zig-cc" & ext,
                        ld: dir / abi.name & "-zig-ld" & ext, kind: "zig",
                        what: "zig cc, no NDK: " & zig)
      let env = [("ZIG_LIBC", libc)]
      # (zig's LTO link makes native TLS whatever it is told: no LTO with
      # zig below API 29, -fno-lto after Nim's -flto)
      let noLto = if tls.len > 0: @["-fno-lto"] else: @[]
      changed = writeWrapper(t.cc, env, [zig, "cc"], target, noLto) or changed
      changed = writeWrapper(t.ld, env, [zig, "cc"], target & linking,
                             noLto & @["-llog", "-landroid"]) or changed
      if changed or not fileExists(dir / abi.name & "-zig.ok"):
        echo "Trying zig for ", abi.name, " (the first time, zig builds its compiler-rt: ",
             "a minute or two)"
      let why = probe(t, dir, abi.name & "-zig", changed)
      if why.len == 0: return t
      echo "(", zig, " cannot build for ", abi.name, ": ", firstError(why), ")"

proc ndkToolchain(ndk: string; abi: Abi; minSdk: int): Toolchain =
  let host = when defined(windows): "windows-x86_64"
             elif defined(macosx): "darwin-x86_64"
             else: "linux-x86_64"
  let bin = ndk / "toolchains" / "llvm" / "prebuilt" / host / "bin"
  let ext = when defined(windows): ".cmd" else: ""
  # the NDK has a wrapper for every API level it supports; take ours, or
  # the lowest one above it
  for api in max(minSdk, 21) .. 40:
    let cc = bin / abi.triple & $api & "-clang" & ext
    if fileExists(cc): return Toolchain(cc: cc, ld: cc, kind: "ndk", what: "NDK " & ndk)
  die "no " & abi.triple & "-clang in " & bin

proc ndkThere(): string =
  ## (an NDK on this machine, or one fetched before; "" when there is none)
  result = ndkRoot()
  if result.len == 0: result = findNdkIn(fetchedNdkHome())

proc lackingIn(output: string): string =
  ## (what a failed build wanted of Android and did not find: a header, a library, a function; "" when it failed
  ## for another reason)
  for l in output.splitLines:
    if "file not found" in l and "fatal error:" in l and l.count('\'') >= 2: return l.split('\'')[1]
    for (mark, name) in [("unable to find library -l", "lib"), ("undefined symbol: ", "")]:
      let at = l.find(mark)
      if at >= 0: return name & l[at + mark.len .. ^1].strip.split(' ')[0]

proc stripTool(tc: Toolchain): string =
  ## (llvm-strip: the NDK's, beside the compiler, on the PATH or LLVM's own
  ## folder, else that of an NDK that is there; "" when there is none -- the
  ## library is then linked stripped and its names are not kept)
  if tc.kind == "ndk":
    let s = tc.cc.parentDir / "llvm-strip" & ExeExt
    if fileExists(s): return s
  if tc.kind == "clang":
    # (0.99.57: beside the Clang behind the wrapper: LLVM's folder on Windows is on no PATH)
    let (told, code) = execCmdEx(quoteShellCommand([tc.cc, "-print-prog-name=llvm-strip"]))
    if code == 0 and fileExists(told.strip): return told.strip
  result = findExe("llvm-strip")
  if result.len > 0: return
  for v in countdown(30, 14):
    for dir in ["/usr/lib/llvm-" & $v & "/bin", "/opt/homebrew/opt/llvm/bin", "/usr/local/opt/llvm/bin"]:
      if fileExists(dir / "llvm-strip"):
        result = dir / "llvm-strip"
        return
    result = findExe("llvm-strip-" & $v)
    if result.len > 0: return
  let ndk = ndkThere()
  if ndk.len > 0:
    for f in walkPattern(ndk / "toolchains" / "llvm" / "prebuilt" / "*" / "bin" / "llvm-strip" & ExeExt): return f

proc compilerFor(abi: Abi; minSdk: int; explicit, choice, work: string): Toolchain =
  ## The C compiler for `abi`: --cc, $RETRO_ANDROID_CC, Termux's clang, the
  ## sysroot in retroapk with clang + lld, an NDK that is there, the sysroot
  ## with zig, else the NDK fetched.
  if explicit.len > 0: return Toolchain(cc: explicit, ld: explicit, kind: "cc", what: explicit)
  let env = getEnv("RETRO_ANDROID_CC")
  if env.len > 0: return Toolchain(cc: env, ld: env, kind: "cc", what: env)
  if choice notin ["auto", "ndk", "clang", "zig"]:
    die "unknown toolchain " & choice & " (auto, ndk, clang or zig)"
  if choice == "auto" and inTermux():
    let hostAbi = when defined(arm64): "arm64-v8a"
                  elif defined(arm): "armeabi-v7a"
                  elif defined(amd64): "x86_64"
                  else: "x86"
    if abi.name != hostAbi:
      # (Termux's clang and lld, with the sysroot in retroapk)
      let t = noNdkToolchain(abi, minSdk, work, "auto")
      if t.kind.len > 0: return t
      die "Termux's clang builds for this device only (" & hostAbi &
          "); for " & abi.name & " install lld (pkg install lld) or use the Android NDK"
    var cc = findExe("clang")
    if cc.len > 0 and not dirExists(getEnv("PREFIX") / "lib" / "android"):
      # (0.99.57: no NDK's headers in this Termux: the ones retroapk carries, before any are installed)
      let t = noNdkToolchain(abi, minSdk, work, "clang")
      if t.kind.len > 0: return t
    if cc.len == 0 or not dirExists(getEnv("PREFIX") / "lib" / "android"):
      # (Termux: its clang and the NDK's headers, installed here)
      echo "Installing clang and the NDK's headers (pkg install clang ndk-sysroot)..."
      runShown("pkg install -y clang ndk-sysroot", "pkg install")
      cc = findExe("clang")
    if cc.len == 0: die "no clang: pkg install clang ndk-sysroot"
    return Toolchain(cc: cc, ld: cc, kind: "termux", what: "Termux's clang")
  if choice == "auto":
    # (0.99.57: retroapk's own first. A machine that has an NDK -- GitHub's do -- built with it, and nobody had chosen it)
    let t = noNdkToolchain(abi, minSdk, work, "clang")
    if t.kind.len > 0: return t
  if choice in ["auto", "ndk"]:
    let ndk = ndkThere()
    if ndk.len > 0: return ndkToolchain(ndk, abi, minSdk)
  if choice != "ndk":
    let t = noNdkToolchain(abi, minSdk, work, if choice == "auto": "zig" else: choice)
    if t.kind.len > 0: return t
    let why =
      if abi.name notin SysrootAbis: "the sysroot in retroapk has no " & abi.name
      elif minSdk < SysrootApi: "the sysroot in retroapk starts at API " & $SysrootApi &
                                " (--min-sdk:" & $minSdk & ")"
      elif sysrootArchive().len == 0 and getEnv("RETRO_SYSROOT_DIR").len == 0:
        "this retroapk was built without tools/android/sysroot.tar.gz"
      elif choice == "zig": "no zig found (pip install ziglang, or zig on the PATH)"
      elif choice == "clang": "no clang with lld found"
      else: "no clang with lld and no zig found"
    if choice != "auto": die "no NDK-less build for " & abi.name & ": " & why
    echo "No Android NDK found, and ", why, ": fetching the NDK instead.",
         (if why.startsWith("no "): " (To build without it: install clang and lld, " &
                                    "or zig -- see BUILDING.md.)" else: "")
  ndkToolchain(fetchNdk(), abi, minSdk)

# ---- keys -------------------------------------------------------------------------------

proc debugKey(): tuple[key, cert: string] =
  let dir = getEnv("RETRO_KEYS", getHomeDir() / ".retro" / "android")
  result = (dir / "debug-key.pem", dir / "debug-cert.der")
  if fileExists(result.key) and fileExists(result.cert): return
  createDir(dir)
  echo "Making a debug signing key in ", dir
  let key = newRsaKey()
  writeFile(result.key, key.pem)
  writeFile(result.cert, key.selfSignedCert("CN=retro debug, O=retro").toStr)

# ---- main ---------------------------------------------------------------------------------

# ---- an .aar (--aar): its classes, manifest, resources, native libraries, assets -------------------
#
# An Android library's archive: classes.jar (and libs/*.jar), AndroidManifest.xml, res/, jni/<abi>/
# and assets/. Its classes go in as dex (d8); its manifest's entries into the app's; its resources
# are linked with the app's by aapt2, the app's own kept at the ids retroapk gives them (stable
# ids) -- the app's XML files put back as retroapk writes them --, and its R classes made for the
# ids they got. The tools are the Android SDK's (build-tools, a platform's android.jar), found as
# the NDK is, or named: $RETRO_AAPT2, $RETRO_D8 (or $RETRO_R8_JAR), $RETRO_ANDROID_JAR.

type Aar = object
  name*, dir*, pkg*: string
  jars*: seq[string]
  rules*: string                     ## (its proguard.txt: what --shrink must keep of it)
  inManifest*, inApp*: seq[string]   ## (its manifest's entries, as XML text)
  hasRes*: bool

proc sdkTool(env: string; names: openArray[string]; sub: string): string =
  ## (a tool of the Android SDK: $env, the PATH, or the newest of $ANDROID_HOME/<sub>/*)
  let e = getEnv(env)
  if e.len > 0: return e
  for n in names:
    let f = findExe(n)
    if f.len > 0: return f
  for v in ["ANDROID_HOME", "ANDROID_SDK_ROOT"]:
    let d = getEnv(v) / sub
    if getEnv(v).len == 0 or not dirExists(d): continue
    var best = ""
    for kind, p in walkDir(d):
      if kind in {pcDir, pcLinkToDir}:
        for n in names:
          if fileExists(p / n) and p > best.parentDir: best = p / n
    if best.len > 0: return best
  ""

proc androidJar(): string =
  ## (the newest platform's android.jar: what aapt2 links against, d8 and javac read)
  let e = getEnv("RETRO_ANDROID_JAR")
  if e.len > 0: return e
  var best = (0, "")
  for v in ["ANDROID_HOME", "ANDROID_SDK_ROOT"]:
    if getEnv(v).len == 0: continue
    for kind, p in walkDir(getEnv(v) / "platforms"):
      let n = try: parseInt(p.extractFilename.replace("android-", "")) except ValueError: 0
      if n > best[0] and fileExists(p / "android.jar"): best = (n, p / "android.jar")
  best[1]

proc d8Command(): seq[string] =
  let jar = getEnv("RETRO_R8_JAR")
  if jar.len > 0: return @["java", "-cp", jar, "com.android.tools.r8.D8"]
  let d8 = sdkTool("RETRO_D8", ["d8"], "build-tools")
  if d8.len > 0: @[d8] else: @[]

proc javaToDex(dir, work: string; minSdk: int): string =
  ## (0.99.9: a --java folder of .java files and no classes.dex: compiled here -- javac against
  ## the SDK's android.jar, then d8, or dx -- into the work folder; the classes.dex made)
  var sources: seq[string]
  for f in walkDirRec(dir):
    if f.endsWith(".java") and "/stubs/" notin f.replace('\\', '/'): sources.add f
  if sources.len == 0: return ""
  let jar = androidJar()
  if jar.len == 0:
    die "--java:" & dir & " has .java files and no classes.dex: compiling them needs a platform's " &
        "android.jar ($ANDROID_HOME/platforms/android-NN; or $RETRO_ANDROID_JAR)"
  let javac = findExe("javac")
  if javac.len == 0: die "--java:" & dir & " has .java files: compiling them needs javac (a JDK)"
  let outDir = work / "java-" & dir.extractFilename.replace(" ", "_")
  removeDir(outDir)
  createDir(outDir / "classes")
  var cp = jar
  if dirExists(dir / "stubs"):
    # (classes of newer Androids its Java is built against, not put in the APK: tools/android's way)
    var stubs: seq[string]
    for f in walkDirRec(dir / "stubs"):
      if f.endsWith(".java"): stubs.add f
    createDir(outDir / "stubs")
    run(quoteShellCommand(@[javac, "-source", "8", "-target", "8", "-nowarn", "-bootclasspath", jar,
                            "-d", outDir / "stubs"] & stubs), "javac (" & dir & "'s stubs)")
    cp = outDir / "stubs"
  run(quoteShellCommand(@[javac, "-source", "8", "-target", "8", "-nowarn", "-bootclasspath", jar,
                          "-classpath", cp, "-d", outDir / "classes"] & sources), "javac (" & dir & ")")
  var classes: seq[string]
  for f in walkDirRec(outDir / "classes"):
    if f.endsWith(".class"): classes.add f
  let d8 = d8Command()
  if d8.len > 0:
    run(quoteShellCommand(d8 & @["--release", "--min-api", $minSdk, "--lib", jar, "--output", outDir] & classes),
        "d8 (" & dir & ")")
  else:
    let dx = if findExe("dx").len > 0: findExe("dx") else: findExe("dalvik-exchange")
    if dx.len == 0:
      die "--java:" & dir & " has .java files: making them dex needs d8 (the Android SDK's build-tools; " &
          "or $RETRO_D8) or dx"
    run(quoteShellCommand([dx, "--dex", "--min-sdk-version=" & $minSdk, "--output=" & outDir / "classes.dex",
                           outDir / "classes"]), "dx (" & dir & ")")
  result = outDir / "classes.dex"
  if not fileExists(result): die "--java:" & dir & ": no classes.dex was made"

proc withoutTools(n: XmlNode): XmlNode =
  ## (an element of a library's manifest as the app's takes it: the manifest merger's tools:
  ## attributes left out, an element it says to remove dropped)
  if n.kind != xnElement: return n
  if n.attr("tools:node") in ["remove", "removeAll"]: return nil
  result = newElement(n.tag)
  if n.attrs != nil:
    var keep: seq[(string, string)]
    for k, v in n.attrs:
      if not k.startsWith("tools:") and k != "xmlns:tools": keep.add (k, v)
    result.attrs = keep.toXmlAttributes
  for k in n:
    let c = withoutTools(k)
    if c != nil and c.kind == xnElement: result.add c

proc aarManifest(a: var Aar; text, appId: string; placeholders: seq[(string, string)] = @[]) =
  ## (the library's package, and the entries of its manifest -- for <manifest>, for <application>
  ## -- with ${applicationId} filled, and the --placeholder ones: 0.99.1)
  let root = try: parseXml(text) except XmlError, ValueError: die a.name & ": its AndroidManifest.xml cannot be read"
  a.pkg = root.attr("package")
  let name = a.name
  proc textOf(n: XmlNode): string =
    result = $n
    result = result.replace("${applicationId}", appId)
    for (k, v) in placeholders: result = result.replace("${" & k & "}", v)
    if "${" in result:
      let what = result[result.find("${") + 2 .. ^1].split('}')[0]
      die name & ": its manifest wants ${" & what & "}: give it with --placeholder:" & what & "=VALUE"
  for k in root:
    if k.kind != xnElement or k.tag == "uses-sdk": continue
    if k.tag == "application":
      for e in k:
        let c = withoutTools(e)
        if c != nil and c.kind == xnElement: a.inApp.add textOf(c)
    else:
      let c = withoutTools(k)
      if c != nil: a.inManifest.add textOf(c)

proc openAar(path, work, appId: string; placeholders: seq[(string, string)] = @[]): Aar =
  ## (the library unpacked into the work folder)
  result.name = path.extractFilename
  if not fileExists(path): die "--aar:" & path & ": no such file"
  result.dir = work / "aar" / path.splitFile.name
  removeDir(result.dir)
  createDir(result.dir)
  try: extractZip(path, result.dir)
  except CatchableError as e: die path & ": " & e.msg
  if fileExists(result.dir / "classes.jar"): result.jars.add result.dir / "classes.jar"
  for f in walkFiles(result.dir / "libs" / "*.jar"): result.jars.add f
  if fileExists(result.dir / "AndroidManifest.xml"):
    result.aarManifest(readFile(result.dir / "AndroidManifest.xml"), appId, placeholders)
  if fileExists(result.dir / "proguard.txt"): result.rules = result.dir / "proguard.txt"
  if dirExists(result.dir / "res"):
    for f in walkDirRec(result.dir / "res"):
      result.hasRes = true
      break

proc queriesNode(packages: seq[string]; launchers: bool; actions: seq[string] = @[]): XNode =
  ## (<queries>: the packages named, and with `launchers` every app the launcher shows -- seen by
  ## Android 11 on without QUERY_ALL_PACKAGES, which Play asks a reason for -- and, 0.99.18, every
  ## app with a media browser service: a player with no icon in the launcher, its name and icon
  ## seen too (Now Playing 2.7.1)). `actions` (0.99.51): the services that answer them
  result = XNode(name: "queries")
  for a in actions:
    result.kids.add XNode(name: "intent", kids: @[
      XNode(name: "action", attrs: @[sAttr("name", 0x01010003, a)])])
  for pkg in packages:
    result.kids.add XNode(name: "package", attrs: @[sAttr("name", 0x01010003, pkg)])
  if launchers:
    result.kids.add XNode(name: "intent", kids: @[
      XNode(name: "action", attrs: @[sAttr("name", 0x01010003, "android.intent.action.MAIN")]),
      XNode(name: "category", attrs: @[sAttr("name", 0x01010003, "android.intent.category.LAUNCHER")])])
    result.kids.add XNode(name: "intent", kids: @[
      XNode(name: "action", attrs: @[sAttr("name", 0x01010003, "android.media.browse.MediaBrowserService")])])

proc xmlText(s: string): string =
  ## (a string resource's text as aapt2 reads it: its quotes, backslashes, a leading @ or ?)
  for i, c in s:
    case c
    of '\\': result.add "\\\\"
    of '"': result.add "\\\""
    of '\'': result.add "\\'"
    of '\n': result.add "\\n"
    of '&': result.add "&amp;"
    of '<': result.add "&lt;"
    of '@', '?':
      if i == 0: result.add '\\'
      result.add c
    else: result.add c

proc fromBinaryXml(x: string): XNode =
  ## (a binary XML file -- aapt2's manifest -- as retroapk's own tree)
  var stack: seq[XNode]
  for e in xmlElements(x):
    var n = XNode(name: e.name)
    for a in e.attrs:
      n.attrs.add XAttr(android: a.resId != 0, name: a.name, resId: a.resId, kind: a.kind,
                        data: a.data, str: a.str)
    while stack.len > max(1, e.depth):            # (its parent last on the stack)
      let k = stack.pop()
      stack[^1].kids.add k
    stack.add n
  while stack.len > 1:
    let k = stack.pop()
    stack[^1].kids.add k
  if stack.len == 1: stack[0] else: XNode()

type AarLinked = object
  resources*: string                 ## resources.arsc (or resources.pb)
  files*: seq[(string, string)]      ## res/... as aapt2 wrote them
  manifest*: XNode                   ## its manifest, with the libraries' entries
  rDir*: string                      ## the R classes' sources
  rules*: string                     ## (aapt2's keep rules for the classes its files name)

proc linkAars(aars: seq[Aar]; res: ResOptions; id: string; minSdk, targetSdk: int;
              resFiles: seq[(string, Bytes)]; resXml: seq[(string, XNode)];
              icon: Bytes; work, aapt2, jar: string; proto: bool): AarLinked =
  ## (aapt2: the libraries' resources and the app's linked, the app's at the ids it has)
  let dir = work / (if proto: "aar-link-pb" else: "aar-link")
  removeDir(dir)
  createDir(dir / "app" / "values")
  # the app's own: its pictures, its strings and ids; for its XML files a stand-in of the same
  # kind (they are put back as retroapk writes them)
  proc put(path: string; data: string) =
    createDir((dir / "app" / path.substr(4)).parentDir)
    writeFile(dir / "app" / path.substr(4), data)
  put(IconPath, icon.toStr)
  for (path, data) in resFiles: put(path, data.toStr)
  for (path, x) in resXml:
    let stand = case x.name
      of "adaptive-icon":
        "<adaptive-icon xmlns:android=\"http://schemas.android.com/apk/res/android\">" &
          "<background android:drawable=\"@drawable/icon_bg\"/><foreground android:drawable=\"@drawable/icon_fg\"/></adaptive-icon>"
      of "shortcuts": "<shortcuts/>"
      of "appwidget-provider": "<appwidget-provider/>"
      of "input-method": "<input-method/>"
      else: "<FrameLayout/>"
    put(path, stand)
  var values = "<resources>\n"
  var ids = ""
  for ti, (t, es) in resTypes(res):
    for k, key in es.keysOf:
      ids.add id & ":" & t & "/" & key & " = 0x" & toHex(0x7f000000 + (ti + 1) shl 16 + k, 8).toLowerAscii & "\n"
      if t == "id": values.add "  <item type=\"id\" name=\"" & key & "\"/>\n"
      if t == "string":
        for e in es:
          if e.key != key: continue
          let line = "  <string name=\"" & key & "\">" & xmlText(e.path) & "</string>\n"
          if e.lang.len == 0: values.add line
          else: put("res/values-" & e.lang.replace("-", "-r") & "/retro.xml", "<resources>\n" & line & "</resources>\n")
  writeFile(dir / "app" / "values" / "retro.xml", values & "</resources>\n")
  writeFile(dir / "ids.txt", ids)
  run(quoteShellCommand([aapt2, "compile", "--dir", dir / "app", "-o", dir / "app.zip"]),
      "aapt2 compile (the app's resources)")
  var inputs: seq[string]
  for i, a in aars:
    if not a.hasRes: continue
    let z = dir / $i & ".zip"
    run(quoteShellCommand([aapt2, "compile", "--dir", a.dir / "res", "-o", z]),
        "aapt2 compile (" & a.name & ")")
    inputs.add ["-R", z]
  inputs.add ["-R", dir / "app.zip"]                 # (the app's last: its own win)
  var m = "<manifest xmlns:android=\"http://schemas.android.com/apk/res/android\" package=\"" & id &
          "\">\n<uses-sdk android:minSdkVersion=\"" & $minSdk & "\" android:targetSdkVersion=\"" &
          $targetSdk & "\"/>\n"
  for a in aars:
    for e in a.inManifest: m.add e & "\n"
  m.add "<application>\n"
  for a in aars:
    for e in a.inApp: m.add e & "\n"
  m.add "</application>\n</manifest>\n"
  writeFile(dir / "AndroidManifest.xml", m)
  var pkgs: seq[string]
  for a in aars:
    if a.pkg.len > 0 and a.pkg != id and a.pkg notin pkgs: pkgs.add a.pkg
  var args = @[aapt2, "link", "-o", dir / "linked.apk", "-I", jar, "--manifest", dir / "AndroidManifest.xml",
               "--stable-ids", dir / "ids.txt", "--auto-add-overlay", "--java", dir / "gen",
               "--min-sdk-version", $minSdk, "--target-sdk-version", $targetSdk]
  if pkgs.len > 0: args.add ["--extra-packages", pkgs.join(":")]
  if proto: args.add "--proto-format"
  else:
    args.add ["--proguard", dir / "aapt-rules.pro"]   # (what --shrink must keep for the resources)
    result.rules = dir / "aapt-rules.pro"
  args.add inputs
  run(quoteShellCommand(args), "aapt2 link (the libraries' resources)")
  result.rDir = dir / "gen"
  let linked = dir / "linked.apk"
  let ours = resXml.mapIt(it[0])
  for e in zipEntries(linked):
    if e.name == "AndroidManifest.xml":
      if not proto: result.manifest = fromBinaryXml(readEntry(linked, e))
    elif e.name == "resources.arsc" or e.name == "resources.pb": result.resources = readEntry(linked, e)
    elif e.name.startsWith("res/"):
      if e.name in ours: continue                   # (the app's own, put back below)
      result.files.add (e.name, readEntry(linked, e))
  # (the app's XML files: aapt2 keeps their paths)
  for (path, x) in resXml: result.files.add (path, (if proto: protoXml(x) else: axml(x)).toStr)

# ---- libraries from Maven (--maven, 0.99.1) ---------------------------------------------------------
#
# group:artifact:version fetched from Google's Maven (Android's own: androidx, Material, Play
# services) and Maven Central, with what each needs -- the POMs read, a library asked for in two
# versions taken at the newer, as Gradle does --, kept in a cache folder; each is then an --aar
# (or a plain .jar, whose classes go in as dex). $RETRO_MAVEN_REPOS: other repositories instead
# (space separated; file:// ones too); Maven Central's mirror where Central does not answer (0.99.53). --maven-repo:URL or a folder (0.99.3, repeatable): one
# more, asked first -- a company's, a folder of what the others lack (kotlin-stdlib, a library
# not published).

type MavenId = tuple[group, artifact, version: string]

var mavenRepoArgs: seq[string]
  ## (--maven-repo: repositories asked before the others)
var mavenOffline* = false
  ## (--offline, 0.99.4: the folders and the cache only -- no network)
var mavenUsed: seq[string]
  ## (every file of the repositories the libraries took, its path in a repository: --maven-mirror)

var mavenCentral* = ["https://repo1.maven.org/maven2", "https://maven-central.storage-download.googleapis.com/maven2"]
  ## (0.99.53: Maven Central, and Google's mirror of it, taken from the first time Central does not answer as it should --
  ## it turns away an address that asks much, a CI's: a 429)
var centralBusy = false

proc mavenRepos(): seq[string] =
  for r in mavenRepoArgs:
    let t = r.strip(chars = {'/'}, leading = false)
    # (a folder: its absolute path -- found again whatever the current folder is)
    result.add(if t.startsWith("http://") or t.startsWith("https://") or t.startsWith("file://"): t
               else: absolutePath(expandTilde(t)))
  let e = getEnv("RETRO_MAVEN_REPOS")
  if e.len > 0:
    result.add strutils.splitWhitespace(e).mapIt(it.strip(chars = {'/'}, leading = false))
  else:
    result.add "https://dl.google.com/android/maven2"
    result.add mavenCentral[ord(centralBusy)]
  if mavenOffline:
    result.keepItIf(not (it.startsWith("http://") or it.startsWith("https://")))

proc mavenCache(): string =
  let e = getEnv("RETRO_MAVEN_CACHE")
  if e.len > 0: e else: getCacheDir() / "retroui" / "maven"

var mavenTrouble: seq[string]
  ## (0.99.52: repositories that did not answer as they should -- a 429, too many requests; no network --, not
  ## those that said they have none: a library "in no repository" was there, its server busy)

proc notThere*(said: string): bool =
  ## (what curl or wget said of a file: that there is none, not that something went wrong)
  for code in ["404", "403", "410", "couldn't open file", "Couldn't open file"]:
    if code in said: return true

proc fetchQuiet(url, file: string): bool =
  ## (a file of a repository into the cache; false when it is not there)
  createDir(file.parentDir)
  if url.startsWith("file://") or not (url.startsWith("http://") or url.startsWith("https://")):
    # (a repository in a folder: its file copied, when it has it)
    let path = if url.startsWith("file://"): url[7 .. ^1] else: url
    if not fileExists(path): return false
    try: copyFile(path, file); return true
    except OSError: return false
  let tmp = file & ".part"
  let cmd = if findExe("curl").len > 0: quoteShellCommand(["curl", "-fsSL", "--retry", "6", "-o", tmp, url])
            elif findExe("wget").len > 0: quoteShellCommand(["wget", "-nv", "-O", tmp, url])
            else: die "--maven needs curl or wget"
  if verbose: echo "+ ", cmd
  let got = execCmdEx(cmd)
  if got.exitCode != 0:
    try: removeFile(tmp) except OSError: discard
    if not notThere(got.output):
      let why = got.output.strip.splitLines
      mavenTrouble.add url & ": " & (if why.len > 0: why[^1].strip else: "no answer")
    return false
  moveFile(tmp, file)
  true

proc mavenFile(m: MavenId; ext: string): string =
  ## (the artifact's file of kind `ext` -- pom, aar, jar -- from the cache, else the first
  ## repository that has it; "" when none has)
  let rel = m.group.replace('.', '/') & "/" & m.artifact & "/" & m.version & "/" &
            m.artifact & "-" & m.version & "." & ext
  result = mavenCache() / rel
  if fileExists(result):
    if rel notin mavenUsed: mavenUsed.add rel
    return
  for r in mavenRepos():
    if fetchQuiet(r & "/" & rel, result):
      echo "  maven: ", r & "/" & rel
      if rel notin mavenUsed: mavenUsed.add rel
      return
  if not centralBusy and mavenTrouble.anyIt(it.startsWith(mavenCentral[0])):
    centralBusy = true
    echo "  maven: ", mavenCentral[0], " does not answer: from its mirror"
    return mavenFile(m, ext)
  result = ""

proc notFound(m: MavenId): string =
  ## (why a library is not here: none has it, or one that may did not answer)
  let name = m.group & ":" & m.artifact & ":" & m.version
  let rel = "/" & m.artifact & "-" & m.version & "."
  for t in mavenTrouble:
    if rel in t:
      return name & " could not be fetched: " & t & " -- try again in a while, or give a folder that has it (--maven-repo:DIR)"
  name & " is in no repository"

proc newerVersion(a, b: string): bool =
  ## (version `a` after `b`: their numbers compared one by one, "1.10" after "1.9"; a release
  ## after its alpha, beta and rc)
  let pa = a.split({'.', '-'})
  let pb = b.split({'.', '-'})
  for i in 0 ..< max(pa.len, pb.len):
    let x = if i < pa.len: pa[i] else: ""
    let y = if i < pb.len: pb[i] else: ""
    if x == y: continue
    let xn = x.len > 0 and x.allCharsInSet(Digits)
    let yn = y.len > 0 and y.allCharsInSet(Digits)
    if xn and yn: return parseBiggestInt(x) > parseBiggestInt(y)
    if x.len == 0: return y.len > 0 and not yn     # ("1.0" after "1.0-beta")
    if y.len == 0: return xn                       # ("1.0.1" after "1.0"; "1.0" after "1.0-rc")
    if xn != yn: return xn
    return x > y
  false

const annotationsOnly = ["com.google.errorprone:error_prone_annotations", "com.google.j2objc:j2objc-annotations",
                         "org.checkerframework:checker-qual", "com.google.code.findbugs:jsr305",
                         "org.codehaus.mojo:animal-sniffer-annotations", "org.jetbrains:annotations"]
  ## (0.99.52: libraries of marks for a compiler or a checker -- no app calls them, and Android passes over a mark
  ## whose class is not there: not fetched, not in the APK)

type MavenPom = object
  packaging: string
  deps: seq[MavenId]

proc readPom(m: MavenId; depth = 0): MavenPom =
  ## (what a POM says: its packaging, and the libraries it needs at run time -- versions from its
  ## properties or its parent's, a range "[1.2]" as its version)
  let f = mavenFile(m, "pom")
  if f.len == 0: die "--maven: " & notFound(m)
  let x = try: parseXml(readFile(f)) except XmlError, ValueError, IOError: die f & ": not a POM"
  var props = newStringTable()
  var managed: Table[string, string]
  props["project.version"] = m.version
  props["project.groupId"] = m.group
  props["version"] = m.version
  let parent = x.child("parent")
  if parent != nil and depth < 5:
    let pv = parent.child("version")
    let pg = parent.child("groupId")
    let pa = parent.child("artifactId")
    if pv != nil and pg != nil and pa != nil:
      props["project.parent.version"] = pv.innerText.strip
      let pf = mavenFile((pg.innerText.strip, pa.innerText.strip, pv.innerText.strip), "pom")
      if pf.len > 0:
        let px = try: parseXml(readFile(pf)) except CatchableError: nil
        if px != nil:
          let pp = px.child("properties")
          if pp != nil:
            for e in pp:
              if e.kind == xnElement: props[e.tag] = e.innerText.strip
          let dm = px.child("dependencyManagement")
          if dm != nil and dm.child("dependencies") != nil:
            for d in dm.child("dependencies"):
              if d.kind == xnElement and d.child("version") != nil:
                managed[d.child("groupId").innerText.strip & ":" & d.child("artifactId").innerText.strip] =
                  d.child("version").innerText.strip
  let pp = x.child("properties")
  if pp != nil:
    for e in pp:
      if e.kind == xnElement: props[e.tag] = e.innerText.strip
  proc fill(v: string): string =
    result = v
    for _ in 0 .. 3:
      let a = result.find("${")
      if a < 0: break
      let b = result.find('}', a)
      if b < 0: break
      let key = result[a + 2 ..< b]
      result = result[0 ..< a] & (if props.hasKey(key): props[key] else: "") & result[b + 1 .. ^1]
  let pk = x.child("packaging")
  result.packaging = if pk != nil: pk.innerText.strip else: "jar"
  let ds = x.child("dependencies")
  if ds == nil: return
  for d in ds:
    if d.kind != xnElement or d.tag != "dependency": continue
    let scope = if d.child("scope") != nil: d.child("scope").innerText.strip else: "compile"
    if scope notin ["compile", "runtime"]: continue
    if d.child("optional") != nil and d.child("optional").innerText.strip == "true": continue
    let g = fill(d.child("groupId").innerText.strip)
    let a = fill(d.child("artifactId").innerText.strip)
    var v = if d.child("version") != nil: fill(d.child("version").innerText.strip) else: ""
    if v.len == 0: v = fill(managed.getOrDefault(g & ":" & a))
    v = v.strip(chars = {'[', ']', '(', ')'})
    if ',' in v: v = v.split(',')[0].strip   # (a range: its lowest -- the newest asked wins anyway)
    if v.len == 0:
      echo "  maven: ", g, ":", a, " has no version said: left out"
      continue
    if (g & ":" & a) in annotationsOnly: continue
    result.deps.add (g, a, v)

proc parseMavenId(s: string): MavenId =
  let p = s.split('@')[0].split(':')
  if p.len != 3 or p.anyIt(it.len == 0): die "--maven:" & s & ": not group:artifact:version"
  (p[0], p[1], p[2])

proc resolveMaven*(roots: seq[string]): seq[(MavenId, string)] =
  ## The libraries `roots` name and those they need, each at the newest version asked for: each
  ## with its file in the cache (an .aar or a .jar).
  var chosen: Table[string, string]               # (group:artifact -> version)
  var pomOf: Table[string, MavenPom]              # (group:artifact:version -> what it says)
  let rs = roots.mapIt(parseMavenId(it))
  for r in rs:
    let k = r.group & ":" & r.artifact
    if k notin chosen or newerVersion(r.version, chosen[k]): chosen[k] = r.version
  # (to a fixpoint: a newer version met later may need other things)
  var order: seq[string]
  for round in 0 .. 50:
    var changed = false
    order.setLen 0
    var seen: seq[string]
    var stack = rs.mapIt(it.group & ":" & it.artifact)
    while stack.len > 0:
      let k = stack.pop()
      if k in seen: continue
      seen.add k
      order.add k
      let ga = k.split(':')
      let id = k & ":" & chosen[k]
      if id notin pomOf: pomOf[id] = readPom((ga[0], ga[1], chosen[k]))
      for d in pomOf[id].deps:
        let dk = d.group & ":" & d.artifact
        if dk notin chosen or newerVersion(d.version, chosen[dk]):
          if dk in chosen: changed = true
          chosen[dk] = d.version
        stack.add dk
    if not changed: break
  for k in order:
    let ga = k.split(':')
    let m: MavenId = (ga[0], ga[1], chosen[k])
    let pom = pomOf[k & ":" & chosen[k]]
    if pom.packaging == "pom": continue          # (only what it names)
    var f = mavenFile(m, if pom.packaging == "aar": "aar" else: "jar")
    if f.len == 0: f = mavenFile(m, if pom.packaging == "aar": "jar" else: "aar")
    if f.len == 0: die "--maven: " & notFound((ga[0], ga[1], chosen[k]))
    result.add (m, f)

proc mirrorMaven*(ids: seq[string]; dir: string): int =
  ## (--maven-mirror, 0.99.4) The libraries `ids` name and all they need -- their POMs, their
  ## parents', their .aar and .jar files -- copied into `dir`, laid out as a Maven repository
  ## (`--maven-repo:dir --offline` takes them from there); how many files.
  mavenUsed.setLen(0)
  discard resolveMaven(ids)
  for rel in mavenUsed:
    createDir((dir / rel).parentDir)
    copyFile(mavenCache() / rel, dir / rel)
  mavenUsed.len

proc jarAar(path: string): Aar =
  ## (a plain .jar as a library: only its classes)
  Aar(name: path.extractFilename, jars: @[path])

proc r8Command(): seq[string] =
  ## (R8, which shrinks: $RETRO_R8_JAR, r8 on the PATH, or the SDK's command-line tools')
  let jar = getEnv("RETRO_R8_JAR")
  if jar.len > 0: return @["java", "-cp", jar, "com.android.tools.r8.R8"]
  let r8 = findExe("r8")
  if r8.len > 0: return @[r8]
  for v in ["ANDROID_HOME", "ANDROID_SDK_ROOT"]:
    let f = getEnv(v) / "cmdline-tools" / "latest" / "bin" / "r8"
    if getEnv(v).len > 0 and fileExists(f): return @[f]
  @[]

proc manifestClasses*(n: XNode): seq[string] =
  ## (every android:name of the manifest that may be a class -- its activities, services,
  ## receivers, providers, an initializer named in a meta-data --: kept when shrinking)
  for a in n.attrs:
    if a.android and a.name in ["name", "targetActivity"] and a.kind == TString and '.' in a.str and
       ' ' notin a.str and not a.str.startsWith("android."): result.add a.str
  for k in n.kids: result.add manifestClasses(k)

proc aarDex(aars: seq[Aar]; rDir, work, jar: string; minSdk: int; shrink = false;
            keep: seq[string] = @[]; keepFiles: seq[string] = @[]): seq[string] =
  ## (the libraries' classes and their R classes as dex: d8 -- with `shrink` R8, what nothing
  ## keeps left out: the libraries' own rules, aapt2's for their resources, the manifest's
  ## classes, `keep` (classes) and `keepFiles` (rules); nothing renamed)
  let d8 = if shrink: r8Command() else: d8Command()
  if d8.len == 0:
    if shrink: die "--shrink needs R8 ($RETRO_R8_JAR, r8 on the PATH, or the SDK's cmdline-tools)"
    die "--aar needs d8 (the Android SDK's build-tools; or $RETRO_D8, $RETRO_R8_JAR)"
  var jars: seq[string]
  for a in aars: jars.add a.jars
  if rDir.len > 0 and dirExists(rDir):
    let javac = findExe("javac")
    if javac.len == 0: die "--aar needs javac (a JDK) for the libraries' R classes"
    let classes = work / "aar-r"
    removeDir(classes)
    createDir(classes)
    var srcs: seq[string]
    for f in walkDirRec(rDir):
      if f.endsWith(".java"): srcs.add f
    if srcs.len > 0:
      run(quoteShellCommand(@[javac, "-nowarn", "-source", "8", "-target", "8", "-Xlint:-options",
                              "-cp", jar, "-d", classes] & srcs), "javac (the R classes)")
      zipFolder(classes, work / "aar-r.jar")
      jars.add work / "aar-r.jar"
  if jars.len == 0: return
  let outDir = work / "aar-dex"
  removeDir(outDir)
  createDir(outDir)
  var args = d8 & @["--release", "--min-api", $minSdk, "--output", outDir]
  if jar.len > 0: args.add ["--lib", jar]
  if shrink:
    var rules = "-dontobfuscate\n-ignorewarnings\n" &
                "-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod,Exceptions\n" &
                "-keep class org.retro.** { *; }\n"
    for c in keep: rules.add "-keep class " & c & " { <init>(...); }\n"
    writeFile(work / "shrink-rules.pro", rules)
    args.add ["--pg-conf", work / "shrink-rules.pro"]
    for a in aars:
      if a.rules.len > 0: args.add ["--pg-conf", a.rules]
    for f in keepFiles:
      if fileExists(f): args.add ["--pg-conf", f]
  args.add jars
  run(quoteShellCommand(args), if shrink: "R8 (the libraries' classes, shrunk)" else: "d8 (the libraries' classes)")
  var i = 1
  while fileExists(outDir / (if i == 1: "classes.dex" else: "classes" & $i & ".dex")):
    result.add readFile(outDir / (if i == 1: "classes.dex" else: "classes" & $i & ".dex"))
    inc i

proc applyVariant(variant: string; javaDirs: var seq[string]; version: var string;
                  nimFlags: var seq[string]) =
  ## (0.99.7: `--variant:NAME` -- each --java:DIR from DIR/NAME or DIR-NAME where there is one,
  ## "-NAME" after the version name, -d:variant_NAME for the app's code)
  if variant.len == 0: return
  for d in javaDirs.mitems:
    if dirExists(d / variant): d = d / variant
    elif dirExists(d & "-" & variant): d = d & "-" & variant
  version.add "-" & variant
  nimFlags.add "-d:variant_" & variant

proc main() =
  var
    src, name, id, outPath, iconPath, cc, keyPem, certDer = ""
    version = "1.0"
    code = 1
    minSdk = 24
    minSdkSaid = false
    noBackup = false                   ## (0.99.54: --backup:off: nothing of the app's leaves the phone by itself)
    backupNot: seq[string]             ## (... --backup-not: what does not)
    targetSdk = 36      # (Android 16: Google Play's floor for apps and updates from August 2026)
    abiList = @["arm64-v8a"]
    orientation = "any"
    permissions: seq[string]
    queries: seq[string]
    nimFlags: seq[string]
    noLto = false          # (--no-lto: not optimized as one program -- quicker to build)
    javaDirs, manifestFiles: seq[string]
    aarPaths: seq[string]   ## (--aar: Android libraries, or folders of them)
    mavenIds: seq[string]   ## (--maven: group:artifact:version, 0.99.1)
    mavenMirror = ""        ## (--maven-mirror: the folder they are fetched into, 0.99.4)
    crashNames = true       ## (--no-crash-names: no table of the functions' names in it, 0.99.4)
    harden = -1             ## (--harden, --no-harden, 0.99.61: -1 as the build is, a release's)
    small, sizeReport = false   ## (--small, --size-report: 0.99.9)
    tiny = false            ## (--tiny, its --gpu and --looks: 0.99.48)
    tinyGpu = tgNone
    looks = ""
    kitTaught = true        ## (--no-profile, 0.99.49)
    pgo = ""                ## (--pgo, 0.99.49: the seconds, or a profile's file)
    placeholders: seq[(string, string)]   ## (--placeholder:key=value: a library manifest's ${key})
    shrink = false          ## (--shrink: the libraries' classes through R8)
    keepRules: seq[string]  ## (--keep-rules:FILE)
    stored: seq[string]     ## (0.99.59: --store:PATTERN)
    filesDir = ""           ## (0.99.59: --files:DIR)
    debuggable, install, runIt, storage, background, clean, aab, cleartext, widget = false
    overlay, floatOnly, mediaWatch = false
    shareTypes, openTypes, linkSchemes: seq[string]
    pip = false
    home = false            ## (--home: a launcher, 0.99.40)
    tvApp = false
    gameLoop = false        ## (--game-loop: started by Firebase Test Lab's Game Loop, 0.99.4)
    shots: seq[(string, int)]   ## (--screenshot: the file, the seconds before it)
    iconFg, iconBg, bannerPath = ""
    shortcuts: seq[(string, string)]   ## (label, action)
    tiles: seq[(string, string)]       ## (0.99.34: --tile, label and action)
    boot = false                       ## (0.99.34: --boot)
    imeLangs: seq[string]              ## (0.99.50: --ime, the languages it types)
    names: seq[(string, string)]       ## (0.99.58: --name:LANGUAGE:NAME)
    launchersSeen = false              ## (0.99.34: the launchers' apps in <queries>: sysmon's names)
    workService = false               ## (0.99.62: RetroWork, `holdWork`'s service)
    voices = false                     ## (0.99.51: the voices' in <queries>: `speak` found none on Android 11)
    notifyIcon = ""
    signer = "auto"
    workDir = ""
    variant = ""                       ## (0.99.7: --variant)
    toolchain = getEnv("RETRO_ANDROID_TOOLCHAIN", "auto").toLowerAscii
  for kind, key, val in getopt(commandLineParams()):
    case kind
    of cmdArgument: src = key
    of cmdLongOption, cmdShortOption:
      case key.normalize.replace("-", "")   # (--min-sdk, --fetch-ndk: as minsdk, fetchndk)
      of "name":
        let (lang, n) = nameIn(val)               # (0.99.58: --name:ar:..., the name where the phone speaks Arabic)
        if lang.len == 0: name = val
        else:
          names.keepItIf(it[0] notin langsOf(lang))
          for l in langsOf(lang): names.add (l, n)
      of "id": id = val
      of "version": version = val
      of "variant":
        variant = val.strip
        if variant.len == 0 or not variant.allCharsInSet({'a'..'z', 'A'..'Z', '0'..'9', '_'}):
          die "--variant:NAME -- letters, digits and _ (not \"" & val & "\")"
      of "code": code = parseInt(val)
      of "icon": iconPath = val
      of "iconfg": iconFg = val
      of "iconbg": iconBg = val
      of "notifyicon": notifyIcon = val
      of "banner": bannerPath = val
      of "tv": tvApp = true
      of "gameloop": gameLoop = true
      of "shortcut":
        let eq = val.find('=')
        if eq <= 0 or eq == val.high: die "--shortcut:\"Label=action\" (not " & val & ")"
        shortcuts.add (val[0 ..< eq].strip, val[eq + 1 .. ^1].strip)
      of "tile":
        let eq = val.find('=')
        if eq <= 0 or eq == val.high: die "--tile:\"Label=action\" (not " & val & ")"
        if tiles.len >= 3: die "--tile: three at most"
        tiles.add (val[0 ..< eq].strip, val[eq + 1 .. ^1].strip)
      of "boot": boot = true
      of "ime":
        for l in val.split(','):
          let t = l.strip
          if t.len == 0: continue
          if not t.allCharsInSet({'a'..'z', 'A'..'Z', '0'..'9', '_', '-'}):
            die "--ime:LANGUAGES -- en_US,ar (not \"" & val & "\")"
          imeLangs.add t
        if imeLangs.len == 0: imeLangs.add "en_US"
        if "-d:retroIme" notin nimFlags: nimFlags.add "-d:retroIme"
      of "backup":
        case val.toLowerAscii
        of "off", "no", "none": noBackup = true
        of "on", "yes", "": noBackup = false
        else: die "--backup:off or --backup:on (not \"" & val & "\")"
      of "backupnot":
        var p = val.strip.replace('\\', '/')
        p.removePrefix("./")
        if p.len == 0 or p[0] == '/' or ".." in p:
          die "--backup-not:PATH -- a file or a folder of the app's own folder (not \"" & val & "\")"
        backupNot.add p
      of "abi": abiList = val.split(',')
      of "orientation": orientation = val.toLowerAscii
      of "permission":
        permissions.add(if '.' in val: val else: "android.permission." & val)
      of "query": queries.add val
      of "storage": storage = true
      of "background": background = true
      of "cleartext": cleartext = true
      of "widget": widget = true
      of "sharetarget":
        for t in val.split(','):
          if t.strip.len > 0: shareTypes.add t.strip
      of "opens":
        for t in val.split(','):
          if t.strip.len > 0: openTypes.add t.strip
      of "links":
        for t in val.split(','):
          if t.strip.len > 0: linkSchemes.add t.strip
      of "pip": pip = true
      of "home": home = true
      of "overlay": overlay = true
      of "floatonly": floatOnly = true; overlay = true
      of "mediasessions": mediaWatch = true
      of "java": javaDirs.add val
      of "aar": aarPaths.add val
      of "maven": mavenIds.add val
      of "mavenrepo": mavenRepoArgs.add val
      of "mavenmirror": mavenMirror = val
      of "offline": mavenOffline = true
      of "nocrashnames": crashNames = false
      of "harden": harden = 1
      of "noharden": harden = 0
      of "small": small = true
      of "tiny": tiny = true
      of "gpu":
        case val.toLowerAscii
        of "", "own": tinyGpu = tgOwn
        of "all": tinyGpu = tgAll
        else: die "--gpu (Vulkan), or --gpu:all (OpenGL ES too)"
      of "looks", "look": looks = val
      of "noprofile": kitTaught = false
      of "pgo": pgo = if val.len > 0: val else: "12"
      of "sizereport": sizeReport = true
      of "shrink": shrink = true
      of "keeprules": keepRules.add val
      of "files": filesDir = val
      of "store":
        for p in val.split(','):
          if p.strip.len > 0: stored.add p.strip
        if stored.len == 0: die "--store:PATTERN -- the assets not deflated, as \"*.pack\""
      of "placeholder":
        let eq = val.find('=')
        if eq <= 0: die "--placeholder:" & val & ": not key=value"
        placeholders.add (val[0 ..< eq], val[eq + 1 .. ^1])
      of "manifest": manifestFiles.add val
      of "minsdk":
        minSdk = parseInt(val)
        minSdkSaid = true
      of "targetsdk": targetSdk = parseInt(val)
      of "debuggable": debuggable = true
      of "nolto": noLto = true
      of "cc": cc = val
      of "toolchain": toolchain = val.toLowerAscii
      of "key": keyPem = val
      of "cert": certDer = val
      of "signer": signer = val
      of "aab", "bundle": aab = true
      of "o", "out", "output": outPath = val
      of "install": install = true
      of "run": install = true; runIt = true
      of "screenshot":
        install = true
        runIt = true
        let p = val.rsplit(',', 1)
        let secs = if p.len == 2: (try: parseInt(p[1].strip) except ValueError: -1) else: 4
        if p[0].len == 0 or secs < 0: die "--screenshot:FILE.png[,SECONDS] (not " & val & ")"
        shots.add (p[0], secs)
      of "nim": nimFlags.add val
      of "path": nimFlags.add "--path:" & val        # (0.99.31: as `nim c`'s, not only through --nim)
      of "verbose", "v": verbose = true
      of "jobs": jobsAsked = (try: max(1, parseInt(val)) except ValueError: 0)
      of "noautopermissions": autoPermissions = false
      of "clean": clean = true
      of "work": workDir = val
      of "help", "h": echo Usage; quit 0
      of "fetchndk":
        echo "The NDK: ", fetchNdk()
        quit 0
      else: die "unknown option --" & key & " (see --help)"
    of cmdEnd: discard
  if mavenMirror.len > 0:
    # (--maven-mirror: the libraries fetched into a folder of their own, nothing built)
    if mavenIds.len == 0: die "--maven-mirror needs the libraries: --maven:G:A:V"
    let dir = absolutePath(expandTilde(mavenMirror))
    let n = mirrorMaven(mavenIds, dir)
    echo "  ", n, " files in ", dir, " -- build with --maven-repo:", dir, " --offline"
    quit 0
  if src.len == 0: (echo Usage; quit 1)
  if not fileExists(src): die "no such file: " & src
  let base = src.splitFile.name
  if name.len == 0: name = base.capitalizeAscii
  if id.len == 0:
    var clean = ""
    for c in base.toLowerAscii:
      if c in {'a'..'z', '0'..'9'}: clean.add c
    id = "org.retro." & (if clean.len > 0 and clean[0] in {'a'..'z'}: clean
                           else: "app" & clean)
  applyVariant(variant, javaDirs, version, nimFlags)
  let askedFlags = nimFlags       # (the app's own: `--pgo` builds it here with the same)
  if pgo.len > 0 and (tiny or debuggable): die "--pgo is for a release build, not --tiny or --debuggable"
  if not tiny and (tinyGpu != tgNone or looks.len > 0): die "--gpu and --looks go with --tiny"
  if tiny:
    # (0.99.48: the least of the kit, one program, and nothing of it seen from outside but what
    # Android and the kit's Java call)
    nimFlags.add tinyFlags(src, looks, tinyGpu, android = true)
    noLto = true
    crashNames = false
  elif small:
    # (0.99.9: for size -- the C at -Os, the functions the program never calls left out and the
    # ones the same folded into one by the linker)
    nimFlags.add ["--opt:size", "--passC:-ffunction-sections", "--passC:-fdata-sections",
                  "--passL:-Wl,--gc-sections", "--passL:-Wl,--icf=all"]
    crashNames = false
  elif not debuggable:
    # (0.99.25: a release build's functions and data each in a section of their own, those nothing
    # reaches left out at the link -- built so on Linux, beside thin LTO, the bench's program came
    # out 8% smaller and held 0.3 MB less at rest; the speed as it was, not --small's -Os)
    nimFlags.add ["--passC:-ffunction-sections", "--passC:-fdata-sections", "--passL:-Wl,--gc-sections"]
  if outPath.len == 0:
    outPath = src.changeFileExt("") & (if variant.len > 0: "-" & variant else: "") & (if aab: ".aab" else: ".apk")
  if aab and install:
    die "an App Bundle is for Google Play, not to install; leave out --aab to install an APK"
  if imeLangs.len > 0 and minSdk < 26:
    # (0.99.54, Naqra's: Android 7 puts a picture inside a keyboard's window once more its own top lower at each
    # redraw -- the keys under the screen's foot --, and never says that the first one is wanted)
    if minSdkSaid: echo "note: a keyboard (--ime) needs Android 8: --min-sdk:26 instead of ", minSdk
    minSdk = 26
  # (the compiled pieces: kept for quick rebuilds -- out of the source
  # folder, in the user's cache; --clean removes them after)
  let work = if workDir.len > 0: workDir
             else: getCacheDir("retro") / "apk" / base & "-" & toHex(hashOf(src.absolutePath), 8) &
                   (if variant.len > 0: "-" & variant else: "")
  createDir(work)
  let nim = findExe("nim")
  if nim.len == 0: die "nim is not on the PATH"

  if tiny:
    writeFile(work / "tiny.map", "{ global: Java_*; JNI_On*; ANativeActivity_*; local: *; };\n")
    nimFlags.add "--passL:-Wl,--version-script=" & (work / "tiny.map").quoteShell

  # (0.99.49: how it runs, learned here)
  var profile = ""
  if pgo.len > 0:
    if allCharsInSet(pgo, Digits):
      echo "Built once to learn how it runs (--pgo), then run ", pgo, " seconds ..."
      let learned = learnProfile(nim, src, askedFlags, parseInt(pgo), work / "pgo")
      if learned.file.len == 0: die "--pgo: " & learned.why
      profile = learned.file
    elif fileExists(pgo): profile = pgo.absolutePath
    else: die "--pgo:" & pgo & ": seconds, or a .profdata that is there"

  # 1. compile libmain.so for every ABI
  var libs: seq[(string, string)]
  var caches: seq[string]
  var symbolsKept = ""            ## (where the libraries with their names went)
  var symbolTables: seq[(string, string)]  ## (0.99.4: each ABI's functions' names, for the APK)
  for an in abiList:
    var abi: Abi
    var found = false
    for a in Abis:
      if a.name == an.strip: (abi = a; found = true)
    if not found: die "unknown ABI " & an
    var tc = compilerFor(abi, minSdk, cc, toolchain, work)
    var guards: seq[string]
    var strip, cache = ""
    # (a release build optimized as one program, thin -- quick and light on memory -- unless the
    # call says otherwise or --no-lto: 0.97)
    if not debuggable and not noLto and not nimFlags.anyIt(it.toLowerAscii.endsWith(":lto") or
                                                       it.toLowerAscii.endsWith(":lto_incremental")):
      nimFlags.add "-d:lto_incremental"
    let ltoLink =
      if nimFlags.anyIt(it.toLowerAscii.endsWith(":lto_incremental")): " -flto=thin"
      elif nimFlags.anyIt(it.toLowerAscii.endsWith(":lto")): " -flto"
      else: ""
    let lib = work / "lib" / abi.name / "libmain.so"
    createDir(lib.parentDir)
    while true:
      # (the library is linked with its functions' names, kept beside the
      # package -- <app>-symbols/<abi>/libmain.so, for `retrokit symbolize` --
      # and stripped in it; --debuggable keeps them in it)
      strip = if debuggable: "" else: stripTool(tc)
      echo "Compiling ", src, " for ", abi.name, " (", tc.what, ") ..."
      var args = @[nim, "c", "--os:android", "--cpu:" & abi.cpu, "--app:lib",
                   "--noMain", "-d:noSignalHandler", "-d:release", "--cc:clang",
                   # (0.99.32: std/osproc forks -- Android before 9, the API the APKs are made for, has
                   # no posix_spawn: an app that runs a command did not build without a .nims of its own)
                   "-d:useFork",
                   "--clang.exe:" & tc.cc, "--clang.linkerexe:" & tc.ld,
                   # replaces Termux's "-landroid-glob" (an app cannot load
                   # Termux's libraries), strips the library and aligns it for
                   # phones with 16 KB memory pages -- and keeps the -flto that
                   # Nim's -d:lto puts there: without it lld still links the
                   # LTO objects, but with native TLS, which Android before 10
                   # cannot load (emulated TLS below API 29)
                   # (--debuggable: not stripped, its functions' names exported,
                   # so a crash's report names them; Nim's stack traces on)
                   "--clang.options.linker:" & (if debuggable: "-Wl,--export-dynamic"
                                                elif strip.len > 0: "" else: "-s") &
                     " -Wl,-z,max-page-size=16384" & ltoLink,
                   # (a nimcache for each compiler: Nim reuses an object whose
                   # C is unchanged, whatever made it -- zig's LTO objects are
                   # not clang 18's)
                   "--nimcache:" & work / "nimcache-" & abi.name & "-" & tc.kind,
                   # (C compilers at once as the memory allows: in Termux a
                   # build with too many is stopped by Android -- "signal 9")
                   "--parallelBuild:" & $buildJobs(jobsAsked),
                   "--hints:off", "-o:" & lib]
      # (the system's malloc, unless the program asks for Nim's allocator:
      # with it the app's memory would only grow -- see retroui/memwatch)
      if not nimFlags.anyIt("retroNimAlloc" in it): args.add "-d:useMalloc"
      if debuggable: args.add ["--stackTrace:on", "--lineTrace:on"]
      guards = @[]
      if harden == 1 or (harden < 0 and not debuggable and not tiny):
        guards = hardenFlags(tc, abi, work)
        args.add guards
      # (0.99.9: the kit's own packages -- packages/*/src beside a kit cloned from git -- found as an
      # app imports them, as nimble's installed ones are)
      for d in walkDirs(currentSourcePath().parentDir.parentDir / "packages" / "*" / "src"):
        args.add "--path:" & d
      args.add nimFlags
      if profile.len > 0:
        # (0.99.50: by way of its text where this computer's Clang is newer than the NDK's)
        let read = profileFor(tc.cc, profile, work / "pgo")
        if read.file.len == 0: die "--pgo: " & tc.what & " does not read the profile: " & read.why
        args.add profileFlags(read.file)
      elif kitTaught and not (tiny or small or debuggable):
        # (0.99.49: the kit's functions that run often, made fast; without it where the compiler
        # has no llvm-profdata beside it -- zig's -- or does not read one)
        let kit = kitProfile(tc.cc, src, work)
        if kit.file.len > 0: args.add profileFlags(kit.file)
        else: echo "  (built without the kit's profile: ", kit.why, ")"
      args.add src
      cache = work / "nimcache-" & abi.name & "-" & tc.kind
      if lastBuildCut(cache): echo cutNote(buildJobs(jobsAsked))
      buildStarted(cache)
      # (linked again, whatever changed: the last build's copy is stripped)
      if strip.len > 0: removeFile(lib)
      if verbose: echo "+ ", quoteShellCommand(args)
      let (output, code) = execCmdEx(quoteShellCommand(args))
      if code == 0:
        if verbose and output.strip.len > 0: echo output
        buildEnded(cache)
        break
      # (0.99.57: something the sysroot in retroapk has not -- C++, OpenSL ES, a function newer than Android 7's: with an
      # NDK that is there, when the choice was left to retroapk)
      let lacks = if tc.kind in ["clang", "zig"]: lackingIn(output) else: ""
      let ndk = if lacks.len > 0 and toolchain == "auto": ndkThere() else: ""
      if ndk.len == 0:
        stderr.write output
        if lacks.len > 0:
          echo "(The Android files retroapk carries have no ", lacks, ". Android's own NDK may: --toolchain:ndk",
               (if ndkThere().len == 0: ", which fetches it once, about 700 MB)" else: ")")
        die "compiling for " & abi.name & " failed (exit code " & $code & ")"
      echo "  the Android files retroapk carries have no ", lacks, ": once more, with the NDK"
      tc = ndkToolchain(ndk, abi, minSdk)
    caches.add cache
    # (a library linked as a program -- its compiler not given -shared, or given its own start
    # files -- wants libc's start of a program, which Android does not give a library it loads:
    # the app would not start at all)
    if "\0__libc_init\0" in readFile(lib):
      die abi.name & ": libmain.so was linked as a program, not as a library (" & tc.what &
          " was not given -shared, or gave its own start files): Android could not load it"
    for n in neededLibs(lib):
      if n notin SystemLibs:
        die abi.name & ": libmain.so needs " & n & ", which is not part of " &
            "Android; an app cannot load it (on Termux, libraries in $PREFIX " &
            "are not visible to apps)"
    if guards.anyIt("branch" in it) and not landingsMarked(readFile(lib)):
      echo "  note: ", abi.name, ": the library does not say that its branches land where they may (BTI), so Android does ",
           "not check them: an object handed to it, a .o or .a, was made without -mbranch-protection=standard"
    if (strip.len > 0 or debuggable) and crashNames:
      # (0.99.4: the functions' names, a small table in the APK -- its "stopped" screen names a
      # crash's frames by itself, nothing to look up on a computer. 0.99.38: a debuggable build's
      # too -- its functions are hidden from `dladdr` whatever is exported, Nim makes them so: its
      # fault report showed places, not names, Jamra's)
      let e = readElfSymbols(readFile(lib))
      if e.ok:
        let t = work / ("symbols-" & abi.name & ".txt")
        writeFile(t, symbolTable(e))
        symbolTables.add ("assets/retro-symbols/" & abi.name & ".txt", t)
    if strip.len > 0:
      let keep = outPath.changeFileExt("") & "-symbols" / abi.name
      createDir(keep)
      copyFile(lib, keep / "libmain.so")
      run(quoteShellCommand([strip, "--strip-all", lib]), "stripping the library")
      symbolsKept = outPath.changeFileExt("") & "-symbols"
    libs.add ("lib/" & abi.name & "/libmain.so", lib)
  # (the Java of the Retro packages the app imports -- `retroGlue(android = ...)` -- as if each
  # folder were given with --java)
  for d in glueDirs(caches, "android"):
    if d in javaDirs: continue
    if not fileExists(d / "classes.dex") and not fileExists(d / "manifest.txt"):
      echo "  a package's Java not built yet (its build-dex.sh makes classes.dex): ", d
      continue
    javaDirs.add d
    echo "  a package's Java: ", d
  # (a --java folder's own native libraries -- DIR/lib/<abi>/*.so, what its Java loads with
  # System.loadLibrary: a decoder, say -- go in beside libmain.so)
  for d in javaDirs:
    for an in abiList:
      for f in walkFiles(d / "lib" / an.strip / "*.so"):
        let inZip = "lib/" & an.strip & "/" & f.extractFilename
        if inZip == "lib/" & an.strip & "/libmain.so": die f & ": the app's own library has that name"
        if libs.anyIt(it[0] == inZip): continue
        libs.add (inZip, f)
        echo "  a native library: ", f
  # (Android libraries, --aar: unpacked; their native libraries and assets go in as they are)
  var aars: seq[Aar]
  var assets: seq[(string, string)]          ## (in the package, the file)
  for p in aarPaths:
    if dirExists(p):
      for f in walkFiles(p / "*.aar"): aars.add openAar(f, work, id, placeholders)
    else: aars.add openAar(p, work, id, placeholders)
  if mavenIds.len > 0:
    # (--maven: the libraries and what they need, from the repositories -- kept in a cache)
    for (m, f) in resolveMaven(mavenIds):
      if aars.anyIt(it.name == f.extractFilename): continue
      if f.endsWith(".aar"): aars.add openAar(f, work, id, placeholders)
      else:
        aars.add jarAar(f)
        echo "  a library: ", f.extractFilename
  for a in aars:
    echo "  a library: ", a.name, (if a.pkg.len > 0: " (" & a.pkg & ")" else: "")
    for an in abiList:
      for f in walkFiles(a.dir / "jni" / an.strip / "*.so"):
        let inZip = "lib/" & an.strip & "/" & f.extractFilename
        if inZip == "lib/" & an.strip & "/libmain.so": die f & ": the app's own library has that name"
        if not libs.anyIt(it[0] == inZip): libs.add (inZip, f)
    if dirExists(a.dir / "assets"):
      for f in walkDirRec(a.dir / "assets"):
        let inZip = "assets/" & f.relativePath(a.dir / "assets").replace('\\', '/')
        if assets.anyIt(it[0] == inZip): continue
        if inZip == "assets/omni.ja":
          # (0.99.57: GeckoView's, a page closed let go of whole: retroui/omnijar)
          let jar = readFile(f)
          let better = mendedOmni(jar)
          if better.len != jar.len:
            writeFile(work / "omni.ja", better)
            assets.add (inZip, work / "omni.ja")
            echo "  the engine's script mended: a closed page's memory comes back"
            continue
        assets.add (inZip, f)
  # (what the code uses asks for its permission when it is first used: the
  # manifest lists them, or Android refuses at once)
  if autoPermissions:
    for (p, why) in permissionsOfCode(caches):
      if p == "android.permission.BIND_NOTIFICATION_LISTENER_SERVICE":
        if not mediaWatch: echo "  the media sessions' listener: ", why
        mediaWatch = true
      elif p == "android.permission.APP_WIDGET":
        if not widget: echo "  the home screen's widget: ", why
        widget = true
      elif p == "android.permission.QUERY_LAUNCHERS":
        if not launchersSeen: echo "  the launchers' apps seen: ", why
        launchersSeen = true
      elif p == "android.permission.QUERY_VOICES":
        voices = true
      elif p == "android.permission.WORK_SERVICE":
        workService = true
      elif p notin permissions:
        permissions.add p
        echo "  ", p.replace("android.permission.", ""), ": ", why
  if overlay and "android.permission.SYSTEM_ALERT_WINDOW" notin permissions:
    permissions.add "android.permission.SYSTEM_ALERT_WINDOW"

  # 2. manifest, resources, icon
  if iconBg.len > 0 and iconFg.len == 0: die "--icon-bg goes with --icon-fg (the icon's front layer)"
  # (0.99.51: the notifications' small icon, a shape in white: the one given, else the front layer's own)
  var statusIcon: Bytes
  let statusFrom = if notifyIcon.len > 0: notifyIcon else: iconFg
  if statusFrom.len > 0:
    try: statusIcon = statusIconPng(readFile(statusFrom).toBytes)
    except IOError: die "cannot read " & statusFrom
    except ValueError as e:
      if notifyIcon.len > 0: die "--notify-icon: " & notifyIcon & ": " & e.msg
    if notifyIcon.len > 0 and statusIcon.len == 0:
      die "--notify-icon: " & notifyIcon & " has nothing clear round its shape: the status bar would show a square"
  let res = ResOptions(widget: widget, adaptive: iconFg.len > 0, banner: bannerPath.len > 0,
                       shortcuts: shortcuts.mapIt(it[0]), ime: imeLangs.len > 0, notify: statusIcon.len > 0,
                       name: name, names: names,
                       backup: noBackup or backupNot.len > 0)
  # (the name: a text, or -- a name for each language -- the resource Android reads in the phone's own)
  let labeled = if names.len == 0: sAttr("label", 0x01010001, name)
                else: iAttr("label", 0x01010001, resId(res, "string", "app_name"), TRef)
  let orient = case orientation
    of "portrait": 7         # sensorPortrait
    of "landscape": 6        # sensorLandscape
    else: -1
  var activity = XNode(name: "activity", attrs: @[
    sAttr("name", 0x01010003, "org.retro.RetroActivity"),
    labeled,
    # every configuration change is the app's (rotation, size, language,
    # font size, dark mode...): the activity is never recreated
    iAttr("configChanges", 0x0101001f, 0x5000FFFF, THex),
    # one activity, the task's: started again (its icon, an intent, adb's
    # am start) it is brought back as it is -- never a second one beside it,
    # whose start would run the app's again in the same process
    iAttr("launchMode", 0x0101001d, 2),          # singleTask
    iAttr("windowSoftInputMode", 0x0101022b, 0x11, THex),       # adjustResize | stateUnchanged: 0.99.52, Qaws'
    # a window the user sizes with the mouse (DeX, desktop windowing,
    # split screen) -- the app follows every size
    bAttr("resizeableActivity", 0x010104f6, true),
    bAttr("exported", 0x01010010, true)],
    kids: @[
      # (a free window's first and smallest sizes: as small as a phone's, for a tablet's small
      # floating window -- the kit's layouts are a phone's there)
      XNode(name: "layout", attrs: @[
        iAttr("defaultWidth", 0x010104f4, dp(1280), TDimen),
        iAttr("defaultHeight", 0x010104f5, dp(800), TDimen),
        iAttr("gravity", 0x010100af, 0x11, THex),        # center
        iAttr("minWidth", 0x0101013f, dp(320), TDimen),
        iAttr("minHeight", 0x01010140, dp(320), TDimen)]),
      XNode(name: "meta-data", attrs: @[
        sAttr("name", 0x01010003, "android.app.lib_name"),
        sAttr("value", 0x01010024, "main")]),
      XNode(name: "intent-filter", kids: @[
        XNode(name: "action", attrs: @[
          sAttr("name", 0x01010003, "android.intent.action.MAIN")]),
        XNode(name: "category", attrs: @[
          sAttr("name", 0x01010003, "android.intent.category.LAUNCHER")])])])
  if tvApp:
    # (a TV box's home row: the app offered there too, its banner its picture)
    activity.kids[^1].kids.add XNode(name: "category", attrs: @[
      sAttr("name", 0x01010003, "android.intent.category.LEANBACK_LAUNCHER")])
  if gameLoop:
    # (Firebase Test Lab's Game Loop: the app started with this action, a file for its results)
    activity.kids.add XNode(name: "intent-filter", kids: @[
      XNode(name: "action", attrs: @[sAttr("name", 0x01010003, "com.google.intent.action.TEST_LOOP")]),
      XNode(name: "category", attrs: @[sAttr("name", 0x01010003, "android.intent.category.DEFAULT")]),
      XNode(name: "data", attrs: @[sAttr("mimeType", 0x01010026, "application/javascript")])])
  if shortcuts.len > 0:
    activity.kids.add XNode(name: "meta-data", attrs: @[
      sAttr("name", 0x01010003, "android.app.shortcuts"),
      iAttr("resource", 0x01010025, resId(res, "xml", "shortcuts"), TRef)])
  if orient >= 0:
    activity.attrs.add iAttr("screenOrientation", 0x0101001e, orient)
  if shareTypes.len > 0:
    # (in the other apps' share sheets: one thing, or several when not text)
    for action in ["android.intent.action.SEND", "android.intent.action.SEND_MULTIPLE"]:
      var f = XNode(name: "intent-filter", kids: @[
        XNode(name: "action", attrs: @[sAttr("name", 0x01010003, action)]),
        XNode(name: "category", attrs: @[
          sAttr("name", 0x01010003, "android.intent.category.DEFAULT")])])
      var any = false
      for t in shareTypes:
        if action.endsWith("MULTIPLE") and t.startsWith("text/"): continue
        f.kids.add XNode(name: "data", attrs: @[sAttr("mimeType", 0x01010026, t)])
        any = true
      if any: activity.kids.add f
  if linkSchemes.len > 0:
    # (links that open the app: a scheme of its own, or a web address's start -- retroui/device's
    # takeLink)
    var f = XNode(name: "intent-filter", kids: @[
      XNode(name: "action", attrs: @[sAttr("name", 0x01010003, "android.intent.action.VIEW")]),
      XNode(name: "category", attrs: @[sAttr("name", 0x01010003, "android.intent.category.DEFAULT")]),
      XNode(name: "category", attrs: @[sAttr("name", 0x01010003, "android.intent.category.BROWSABLE")])])
    for l in linkSchemes:
      let k = l.find("://")
      if k < 0:
        f.kids.add XNode(name: "data", attrs: @[sAttr("scheme", 0x01010027, l.strip(chars = {':', '/'}))])
      else:
        let rest = l[k + 3 .. ^1]
        let slash = rest.find('/')
        let host = if slash < 0: rest else: rest[0 ..< slash]
        var attrs = @[sAttr("scheme", 0x01010027, l[0 ..< k]), sAttr("host", 0x01010028, host)]
        if slash >= 0 and slash < rest.high: attrs.add sAttr("pathPrefix", 0x0101002b, rest[slash .. ^1])
        f.kids.add XNode(name: "data", attrs: attrs)
    activity.kids.add f
  if pip:
    activity.attrs.add bAttr("supportsPictureInPicture", 0x010104f7, true)
  if home: makeHome(activity)
  if floatOnly:
    # (only a floating window: the activity see-through and not in the recent apps, never seen)
    activity.attrs.add iAttr("theme", 0x01010000, 0x0103000f, TRef)   # Translucent.NoTitleBar
    activity.attrs.add bAttr("excludeFromRecents", 0x01010017, true)
  if openTypes.len > 0:
    # (in a file manager's "Open with" for these kinds: the file opened -- a copy, written back
    # when the other app let it be written: retroui/system's sharedIn)
    for action in ["android.intent.action.VIEW", "android.intent.action.EDIT"]:
      var f = XNode(name: "intent-filter", kids: @[
        XNode(name: "action", attrs: @[sAttr("name", 0x01010003, action)]),
        XNode(name: "category", attrs: @[
          sAttr("name", 0x01010003, "android.intent.category.DEFAULT")])])
      for t in openTypes:
        f.kids.add XNode(name: "data", attrs: @[sAttr("mimeType", 0x01010026, t)])
      activity.kids.add f
  var app = XNode(name: "application", attrs: @[
    labeled,
    iAttr("icon", 0x01010002, int(IconRes), TRef),
    bAttr("hasCode", 0x0101000c, true),     # classes.dex: RetroActivity
    bAttr("largeHeap", 0x0101035a, true),   # room to decode big photos
    # (every activity of the app sized as the user sizes it -- split screen, a small window --,
    # said for the whole app too: some systems ask the application, not the activity)
    bAttr("resizeableActivity", 0x010104f6, true),
    # (0.99.54: Back through the activity's listener from Android 13 on, as Android 16 has it by itself: the
    # gesture's progress for the page that follows it, the home screen's preview)
    bAttr("enableOnBackInvokedCallback", 0x0101066c, true),
    iAttr("theme", 0x01010000, 0x0103012c, TRef)],   # DeviceDefault.Light.NoActionBar
    kids: @[activity,
      # hands files to other apps for "Open" and "Share" (read only)
      XNode(name: "provider", attrs: @[
        sAttr("name", 0x01010003, "org.retro.RetroFiles"),
        sAttr("authorities", 0x01010018, id & ".files"),
        bAttr("exported", 0x01010010, false),
        bAttr("grantUriPermissions", 0x0101001b, true)])])
  if res.backup:
    app.attrs.add bAttr("allowBackup", 0x01010280, not noBackup)
    app.attrs.add iAttr("fullBackupContent", 0x010104eb, resId(res, "xml", "retro_backup"), TRef)
    app.attrs.add iAttr("dataExtractionRules", 0x0101063e, resId(res, "xml", "retro_transfer"), TRef)
  # (0.99.44: a foldable's window extensions -- where its fold is, how it is held -- loaded into the
  # app where the system has them; nothing elsewhere: required false)
  app.kids.add XNode(name: "uses-library", attrs: @[
    sAttr("name", 0x01010003, "androidx.window.extensions"),
    bAttr("required", 0x0101028e, false)])
  if background:
    # the background check: a job only the system may start (JobScheduler);
    # kept across reboots (RECEIVE_BOOT_COMPLETED), with a network
    # (ACCESS_NETWORK_STATE: Android 14+ refuses such a job without it)
    app.kids.add XNode(name: "service", attrs: @[
      sAttr("name", 0x01010003, "org.retro.RetroBackground"),
      sAttr("permission", 0x01010006, "android.permission.BIND_JOB_SERVICE"),
      bAttr("exported", 0x01010010, true)])
    for p in ["android.permission.RECEIVE_BOOT_COMPLETED",
              "android.permission.ACCESS_NETWORK_STATE"]:
      if p notin permissions: permissions.add p
  if mediaWatch:
    # the other apps' media sessions: Android gives them to an app whose listener the user
    # allowed "Notification access" (only the system binds to it; it reads no notification)
    # (0.99.17: with the network for a session's picture at an address -- `sessionArt` -- and
    # the launchers seen -- `sessionAppIcon`, `openSessionApp` --: Now Playing added both itself)
    if "android.permission.INTERNET" notin permissions: permissions.add "android.permission.INTERNET"
    app.kids.add XNode(name: "service", attrs: @[
      sAttr("name", 0x01010003, "org.retro.RetroSessions$Watch"),
      sAttr("permission", 0x01010006, "android.permission.BIND_NOTIFICATION_LISTENER_SERVICE"),
      bAttr("exported", 0x01010010, true)],
      kids: @[XNode(name: "intent-filter", kids: @[XNode(name: "action", attrs: @[
        sAttr("name", 0x01010003, "android.service.notification.NotificationListenerService")])])])
  if "android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK" in permissions:
    # a sound playing on in the background (audioView): a foreground
    # service of the media playback kind while it plays
    app.kids.add XNode(name: "service", attrs: @[
      sAttr("name", 0x01010003, "org.retro.RetroPlayback"),
      iAttr("foregroundServiceType", 0x01010599, 2, THex),     # mediaPlayback
      bAttr("exported", 0x01010010, false)])
  if widget:
    # the widget: the launcher asks the receiver to draw it (onUpdate); the
    # app sets what it shows (homeWidget)
    app.kids.add XNode(name: "receiver", attrs: @[
      labeled,
      sAttr("name", 0x01010003, "org.retro.RetroWidget"),
      bAttr("exported", 0x01010010, false)],
      kids: @[
        XNode(name: "intent-filter", kids: @[XNode(name: "action", attrs: @[
          sAttr("name", 0x01010003, "android.appwidget.action.APPWIDGET_UPDATE")])]),
        XNode(name: "meta-data", attrs: @[
          sAttr("name", 0x01010003, "android.appwidget.provider"),
          iAttr("resource", 0x01010025, WidgetInfoRes, TRef)])])
  if workService:
    # (0.99.62) downloads and recordings that go on with the app away (retroui/workservice)
    app.kids.add XNode(name: "service", attrs: @[
      sAttr("name", 0x01010003, "org.retro.RetroWork"),
      iAttr("foregroundServiceType", 0x01010599, 1, THex),     # dataSync
      bAttr("exported", 0x01010010, false)])
  if "android.permission.FOREGROUND_SERVICE_SPECIAL_USE" in permissions:
    # (0.99.34) a service that keeps running, its notification live (retroui/service): of the special
    # use kind on Android 14 (its reason said, as Play asks), data sync's before it
    app.kids.add XNode(name: "service", attrs: @[
      sAttr("name", 0x01010003, "org.retro.RetroService"),
      iAttr("foregroundServiceType", 0x01010599, 0x40000001, THex),     # specialUse|dataSync
      bAttr("exported", 0x01010010, false)],
      kids: @[XNode(name: "property", attrs: @[
        sAttr("name", 0x01010003, "android.app.PROPERTY_SPECIAL_USE_FGS_SUBTYPE"),
        sAttr("value", 0x01010024, "Keeps doing what the user started, its notification live")])])
  if boot:
    # (0.99.34) the app's work at the device's start (retroui/bgcheck's onBoot): the system's
    # broadcast, so exported; it runs only when the app turned it on
    app.kids.add XNode(name: "receiver", attrs: @[
      sAttr("name", 0x01010003, "org.retro.RetroBoot"),
      bAttr("exported", 0x01010010, true)],
      kids: @[XNode(name: "intent-filter", kids: @[
        XNode(name: "action", attrs: @[sAttr("name", 0x01010003, "android.intent.action.BOOT_COMPLETED")]),
        XNode(name: "action", attrs: @[sAttr("name", 0x01010003, "android.intent.action.LOCKED_BOOT_COMPLETED")])])])
    if "android.permission.RECEIVE_BOOT_COMPLETED" notin permissions:
      permissions.add "android.permission.RECEIVE_BOOT_COMPLETED"
  for i, (label, action) in tiles:
    # (0.99.34) a tile in Quick Settings (retroui/bgcheck's onTile, tileState): only the system binds
    app.kids.add XNode(name: "service", attrs: @[
      sAttr("name", 0x01010003, "org.retro.RetroTile$T" & $i),
      sAttr("label", 0x01010001, label),
      iAttr("icon", 0x01010002, int(IconRes), TRef),
      sAttr("permission", 0x01010006, "android.permission.BIND_QUICK_SETTINGS_TILE"),
      bAttr("exported", 0x01010010, true)],
      kids: @[
        XNode(name: "intent-filter", kids: @[XNode(name: "action", attrs: @[
          sAttr("name", 0x01010003, "android.service.quicksettings.action.QS_TILE")])]),
        XNode(name: "meta-data", attrs: @[
          sAttr("name", 0x01010003, "org.retro.tileAction"),
          sAttr("value", 0x01010024, action)]),
        XNode(name: "meta-data", attrs: @[
          sAttr("name", 0x01010003, "android.service.quicksettings.TOGGLEABLE_TILE"),
          bAttr("value", 0x01010024, true)])])
  if imeLangs.len > 0:
    # (0.99.50) a keyboard: the service only the system binds, in a process of its own -- the app's
    # window, its settings, is another run of the same program
    app.kids.add XNode(name: "service", attrs: @[
      labeled,
      iAttr("icon", 0x01010002, int(IconRes), TRef),
      sAttr("name", 0x01010003, "org.retro.RetroIme"),
      sAttr("permission", 0x01010006, "android.permission.BIND_INPUT_METHOD"),
      bAttr("exported", 0x01010010, true),
      sAttr("process", 0x01010011, ":ime"),
      # (0.99.51: there before the phone's first unlock after a restart: its password is typed with it)
      bAttr("directBootAware", 0x01010505, true)],
      kids: @[
        XNode(name: "intent-filter", kids: @[XNode(name: "action", attrs: @[
          sAttr("name", 0x01010003, "android.view.InputMethod")])]),
        XNode(name: "meta-data", attrs: @[
          sAttr("name", 0x01010003, "android.view.im"),
          iAttr("resource", 0x01010025, resId(res, "xml", "retro_ime"), TRef)])])
  if tvApp:
    app.attrs.add iAttr("banner", 0x010103f2,
                        if res.banner: resId(res, "drawable", "banner") else: int(IconRes), TRef)
  if debuggable: app.attrs.add bAttr("debuggable", 0x0101000f, true)
  if cleartext: app.attrs.add bAttr("usesCleartextTraffic", 0x010104ec, true)
  var manifest = XNode(name: "manifest", attrs: @[
    XAttr(name: "package", kind: TString, str: id),
    iAttr("versionCode", 0x0101021b, code),
    sAttr("versionName", 0x0101021c, version)],
    kids: @[XNode(name: "uses-sdk", attrs: @[
      iAttr("minSdkVersion", 0x0101020c, minSdk),
      iAttr("targetSdkVersion", 0x01010270, targetSdk)])])
  if storage:
    # all files: the settings switch on Android 11+, the dialog before
    manifest.kids.add XNode(name: "uses-permission", attrs: @[
      sAttr("name", 0x01010003, "android.permission.READ_EXTERNAL_STORAGE"),
      iAttr("maxSdkVersion", 0x01010271, 32)])
    manifest.kids.add XNode(name: "uses-permission", attrs: @[
      sAttr("name", 0x01010003, "android.permission.WRITE_EXTERNAL_STORAGE"),
      iAttr("maxSdkVersion", 0x01010271, 29)])
    permissions.add "android.permission.MANAGE_EXTERNAL_STORAGE"
    if "com.termux" notin queries: queries.add "com.termux"   # its files, through SAF
  for p in permissions:
    if storage and p == "android.permission.READ_EXTERNAL_STORAGE": continue   # (above)
    var attrs = @[sAttr("name", 0x01010003, p)]
    if p == "android.permission.READ_EXTERNAL_STORAGE":
      attrs.add iAttr("maxSdkVersion", 0x01010271, 32)    # (Android 13 on: READ_MEDIA_*)
    manifest.kids.add XNode(name: "uses-permission", attrs: attrs)
  # (a permission implies the hardware: not required, so the app installs
  # on a device without a camera, a microphone, GPS -- it asks and goes on)
  var features: seq[string]
  for p in permissions:
    case p.replace("android.permission.", "")
    of "CAMERA": features.add ["android.hardware.camera", "android.hardware.camera.autofocus"]
    of "RECORD_AUDIO": features.add "android.hardware.microphone"
    of "ACCESS_FINE_LOCATION", "ACCESS_COARSE_LOCATION":
      features.add ["android.hardware.location", "android.hardware.location.gps",
                    "android.hardware.location.network"]
    else: discard
  if tvApp: features.add ["android.software.leanback", "android.hardware.touchscreen"]
  for f in features.deduplicate:
    manifest.kids.add XNode(name: "uses-feature", attrs: @[sAttr("name", 0x01010003, f),
                                                           bAttr("required", 0x0101028e, false)])
  if queries.len > 0 or mediaWatch or launchersSeen or voices:
    manifest.kids.add queriesNode(queries, launchers = mediaWatch or launchersSeen,
                                  actions = if voices: @["android.intent.action.TTS_SERVICE"] else: @[])
  manifest.kids.add app
  if filesDir.len > 0:
    if not dirExists(filesDir): die "--files:" & filesDir & " is not a folder"
    for f in walkDirRec(filesDir):
      let inZip = "assets/" & f.relativePath(filesDir).replace('\\', '/')
      if not assets.anyIt(it[0] == inZip): assets.add (inZip, f)
  # the app's own Java (--java) and manifest entries (--java, --manifest)
  var dexes: seq[string]                    ## (classes2.dex, classes3.dex...)
  var dexFrom: seq[string]                  ## (where each came from: a folder, the libraries)
  for d in javaDirs:
    if not dirExists(d): die "--java:" & d & " is not a folder"
    var dexPath = d / "classes.dex"
    if not fileExists(dexPath):
      let made = javaToDex(d, work, minSdk)      # (0.99.9: its .java compiled here)
      if made.len > 0: dexPath = made
    if fileExists(dexPath):
      let dex = readFile(dexPath)
      if not dex.startsWith("dex\n"): die dexPath & " is not a dex file"
      dexes.add dex
      dexFrom.add d
    if dirExists(d / "assets"):
      # (0.99.32: a --java folder's assets -- a package's: retro_geckoview's built-in extension --
      # go in as an AAR's do)
      for f in walkDirRec(d / "assets"):
        let inZip = "assets/" & f.relativePath(d / "assets").replace('\\', '/')
        if not assets.anyIt(it[0] == inZip): assets.add (inZip, f)
    if fileExists(d / "manifest.txt"): manifestFiles.add d / "manifest.txt"
    elif not fileExists(dexPath) and not dirExists(d / "lib"):
      die "--java:" & d & " has no classes.dex, no manifest.txt and no lib/ (native libraries)"
  for f in manifestFiles:
    # (0.99.52: ${applicationId} here too, as in a library's own manifest: a provider's authority is each app's)
    let text = try: readFile(f).replace("${applicationId}", id) except IOError: die "cannot read " & f
    let entries = try: parseManifestEntries(text)
                  except ValueError as e: die f & ": " & e.msg
    let n = manifest.mergeEntries(entries)
    echo "  ", f, ": ", n, " manifest entr", (if n == 1: "y" else: "ies")
  proc pngFile(path, what: string): Bytes =
    result = try: readFile(path).toBytes except IOError: die "cannot read " & path
    if result.len < 8 or result[1] != byte('P') or result[2] != byte('N'):
      die what & " must be a PNG file: " & path
  let icon = if iconPath.len > 0: pngFile(iconPath, "the icon") else: iconPng(192)
  # (the files of the resources besides the icon: the adaptive icon's, the banner, the shortcuts)
  var resFiles: seq[(string, Bytes)]
  var resXml: seq[(string, XNode)]
  if res.adaptive:
    resFiles.add (IconFgPath, pngFile(iconFg, "--icon-fg"))
    resFiles.add (IconBgPath,
      if iconBg.len == 0: png(1, 1, [0xFFFFFFFF'u32])      # (white)
      elif iconBg.startsWith("#") and iconBg.len == 7:
        let c = try: uint32(parseHexInt(iconBg[1 .. ^1])) except ValueError: die "--icon-bg:" & iconBg
        png(1, 1, [0xFF000000'u32 or c])
      else: pngFile(iconBg, "--icon-bg"))
    resXml.add (AdaptiveIcon, adaptiveIconXml(res))
  if res.banner: resFiles.add (BannerPath, pngFile(bannerPath, "--banner"))
  if res.notify: resFiles.add (NotifyIconPath, statusIcon)
  if shortcuts.len > 0: resXml.add (ShortcutsXml, shortcutsXml(res, id, shortcuts.mapIt(it[1])))
  if imeLangs.len > 0: resXml.add (ImeXml, imeXml(imeLangs))
  if res.backup:
    resXml.add (BackupXml, backupXml(noBackup, backupNot))
    resXml.add (TransferXml, transferXml(noBackup, backupNot))
  if widget:
    resXml.add (WidgetLayout, widgetLayout())
    resXml.add (WidgetInfo, widgetInfo())
  # the libraries' (--aar): their resources linked with the app's, their manifests' entries in
  # the app's, their classes as dex
  var linked: AarLinked
  if aars.len > 0:
    let jar = androidJar()
    if aars.anyIt(it.hasRes or it.inManifest.len > 0 or it.inApp.len > 0):
      let aapt2 = sdkTool("RETRO_AAPT2", ["aapt2"], "build-tools")
      if aapt2.len == 0: die "--aar needs aapt2 (the Android SDK's build-tools; or $RETRO_AAPT2)"
      if jar.len == 0:
        die "--aar needs a platform's android.jar ($ANDROID_HOME/platforms/android-NN; or $RETRO_ANDROID_JAR)"
      linked = linkAars(aars, res, id, minSdk, targetSdk, resFiles, resXml, icon, work, aapt2, jar, false)
      var entries: seq[XNode]
      for k in linked.manifest.kids:
        if k.name == "application": entries.add k.kids
        elif k.name != "uses-sdk": entries.add k
      let n = manifest.mergeEntries(entries)
      echo "  the libraries' manifests: ", n, " entr", (if n == 1: "y" else: "ies")
      if aab:
        let pb = linkAars(aars, res, id, minSdk, targetSdk, resFiles, resXml, icon, work, aapt2, jar, true)
        linked.resources = pb.resources
        linked.files = pb.files
    let more = aarDex(aars, linked.rDir, work, jar, minSdk, shrink, manifestClasses(manifest),
                      keepRules & (if linked.rules.len > 0: @[linked.rules] else: @[]))
    dexes.add more
    for _ in more: dexFrom.add "the libraries (--aar)"
    echo "  the libraries' classes: ", more.len, " dex file", (if more.len == 1: "" else: "s")

  # (0.99.7: one class in two dex files -- two copies of one library, two ExoPlayers -- plays one
  # and breaks the other; stopped here, as Gradle stops a "duplicate class")
  block:
    var all = @[("the kit (RetroActivity)", classesDex)]
    for i, d in dexes: all.add (dexFrom[i], d)
    let c = dexClash(all)
    if c.class.len > 0:
      die "the class " & c.class[1 .. ^2].replace('/', '.') & " is in two dex files: " & c.first &
          " and " & c.second & " -- two copies of one library in the APK (a package's and the " &
          "app's own?): keep one (docs/packages.md, \"One copy of a library\")"
  withoutToolsAttrs(manifest)
  if aab:
    # 3. the bundle: Google Play makes the APKs of it (bundletool's layout,
    # aapt2's proto formats), signed here with the upload key
    if keyPem.len == 0:
      (keyPem, certDer) = debugKey()
      echo "Signing with the debug key: Google Play wants your upload key (--key, --cert)"
    let key = try: readRsaKey(readFile(keyPem))
              except RsaError as e: die "the key " & keyPem & ": " & e.msg
              except IOError: die "cannot read the key " & keyPem
    let cert = try: readFile(certDer).toBytes
               except IOError: die "cannot read the certificate " & certDer
    var files = @[("BundleConfig.pb", bundleConfig(stored).toStr),
                  ("base/manifest/AndroidManifest.xml", protoXml(manifest).toStr),
                  ("base/resources.pb",
                   if linked.resources.len > 0: linked.resources else: protoResources(id, res).toStr),
                  ("base/dex/classes.dex", classesDex)]
    for i, dex in dexes: files.add ("base/dex/classes" & $(i + 2) & ".dex", dex)
    if linked.resources.len > 0:
      for (path, data) in linked.files: files.add ("base/" & path, data)
    else:
      files.add ("base/" & IconPath, icon.toStr)
      for (path, data) in resFiles: files.add ("base/" & path, data.toStr)
      for (path, x) in resXml: files.add ("base/" & path, protoXml(x).toStr)
    for (inZip, path) in assets: files.add ("base/" & inZip, readFile(path))
    for (inZip, path) in libs: files.add ("base/" & inZip, readFile(path))
    let meta = try: jarSign(files, key, cert)
               except SignError as e: die "signing the bundle: " & e.msg
    var z: ZipFile
    for (n, data) in meta & files: z.addFile(n, data.toBytes, 1)
    writeFile(outPath, z.finish.toStr)
    echo "Built ", outPath, " (", getFileSize(outPath) div 1024, " KB, ", id, ", for Google Play)"
    if symbolsKept.len > 0:
      echo "  its functions' names: ", symbolsKept, " (retrokit symbolize report.txt ", symbolsKept, ")"
    if clean:
      try: removeDir(work) except OSError: discard
    return

  # 3. the zip; Android unpacks the (deflated) libraries when installing
  var z: ZipFile
  z.addFile("AndroidManifest.xml", axml(manifest))
  z.addFile("classes.dex", classesDex.toBytes)
  for i, dex in dexes: z.addFile("classes" & $(i + 2) & ".dex", dex.toBytes)
  if linked.resources.len > 0:
    z.addFile("resources.arsc", linked.resources.toBytes, compress = false)  # Android 11+
    for (path, data) in linked.files: z.addFile(path, data.toBytes, compress = not path.endsWith(".png"))
  else:
    z.addFile("resources.arsc", resourceTable(id, res), compress = false)  # Android 11+
    z.addFile(IconPath, icon, compress = false)
    for (path, data) in resFiles: z.addFile(path, data, compress = false)
    for (path, x) in resXml: z.addFile(path, axml(x))
  for (inZip, path) in assets: z.addFile(inZip, readFile(path).toBytes, compress = not inZip.isStored(stored))
  for (inZip, path) in symbolTables: z.addFile(inZip, readFile(path).toBytes)
  for (inZip, path) in libs: z.addFile(inZip, readFile(path).toBytes, 16384)

  # 4. sign
  let unsigned = work / "unsigned.apk"
  writeFile(unsigned, z.finish.toStr)
  if keyPem.len == 0: (keyPem, certDer) = debugKey()
  let apksigner = findExe("apksigner")
  let useApksigner = signer == "apksigner"     # (else signed here: nothing else needed)
  if useApksigner:
    if apksigner.len == 0: die "apksigner is not on the PATH"
    let pk8 = work / "key.pk8"
    try: writeFile(pk8, readRsaKey(readFile(keyPem)).pkcs8Der.toStr)
    except RsaError as e: die "the key " & keyPem & ": " & e.msg
    run(quoteShellCommand([apksigner, "sign", "--key", pk8, "--cert", certDer,
                           "--min-sdk-version", $minSdk, "--out", outPath,
                           unsigned]), "apksigner")
    removeFile(pk8)
  else:
    writeFile(outPath, signV2(z, keyPem, certDer, work).toStr)
  echo "Built ", outPath, " (", getFileSize(outPath) div 1024, " KB, ", id, ")"
  if symbolsKept.len > 0:
    echo "  its functions' names: ", symbolsKept, " (retrokit symbolize report.txt ", symbolsKept, ")"
  if sizeReport:
    var libsKept: seq[string]
    for an in abiList:
      let f = symbolsKept / an.strip / "libmain.so"
      libsKept.add(if symbolsKept.len > 0 and fileExists(f): f else: work / "lib" / an.strip / "libmain.so")
    echo apkSizeReport(outPath, libsKept)
  if clean:
    try: removeDir(work) except OSError: discard

  # 5. install
  if install:
    let adb = findExe("adb")
    if adb.len > 0:
      run(quoteShellCommand([adb, "install", "-r", outPath]), "adb install")
      echo "Installed."
      if runIt:
        run(quoteShellCommand([adb, "shell", "am", "start", "-n",
                               id & "/org.retro.RetroActivity"]), "starting it")
        for (file, secs) in shots:
          # (the device's screen as a PNG, straight from adb: nothing left on the device)
          sleep(secs * 1000)
          let p = startProcess(adb, args = ["exec-out", "screencap", "-p"], options = {})
          let png = p.outputStream.readAll()
          let code = p.waitForExit()
          p.close()
          if code != 0 or not png.startsWith("\x89PNG"):
            echo "  no screenshot (adb exec-out screencap failed)"
          else:
            writeFile(file, png)
            echo "  the screen: ", file
    elif inTermux():
      # Android's package installer asks the user; Termux hands the file over
      let opener = findExe("termux-open")
      if opener.len == 0: die "termux-open is missing (pkg install termux-tools)"
      run(quoteShellCommand([opener, "--view", "--content-type",
                             "application/vnd.android.package-archive",
                             outPath]), "opening the installer")
      echo "Confirm the installation on the screen."
    else:
      die "to install, connect a device and put adb on the PATH"

when isMainModule: main()
