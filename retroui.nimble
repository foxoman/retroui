import std/strutils

# Package

version       = "0.99.63"
author        = "Sultan Al Isaiee (@foxoman) <sultan@foxoman.net>"
description   = "Retro Nim UI (retroui): a small, fast, dependency-free Windows 3.1 style UI toolkit for business and desktop apps on Windows, macOS, Linux, Android and iOS"
license       = "MIT"
srcDir        = "src"
skipDirs      = @["examples", "tests", "tools", "docs"]
installExt    = @["nim", "nims", "c", "m", "h", "md", "ttf", "z", "txt", "dex", "java", "sh", "bin"]   # drivers' C and Objective-C, fonts; Android glue (0.99.9); a country's regions (0.99.43)
bin           = @["retroapk", "retroios", "retrokit"]   # Android, iOS, new apps / doctor

# Dependencies

requires "nim >= 2.4.4"   # (0.99.31: made, tested and released with Nim 2.4.4; 2.2 no more)

# Tasks

task gallery, "Build and run the control gallery":
  exec "nim c -r -d:release examples/gallery.nim"

task ledger, "Build and run the Ledger business example":
  exec "nim c -r -d:release examples/ledger.nim"

task files, "Build and run Retro Files, the file manager example":
  exec "nim c -r -d:release examples/filemanager.nim"

task notepad, "Build and run the Notepad example":
  exec "nim c -r -d:release examples/notepad.nim"

task charts, "Build and run Chart Viewer (a CSV file as charts)":
  exec "nim c -r -d:release examples/charts.nim"

task invoice, "Build and run the invoice example (HTML template, PDF, printing)":
  exec "nim c -r -d:release examples/invoice.nim"

task test, "Run the headless tests (as many at once as there are cores: tests/runall.sh)":
  if not defined(windows) and findExe("sh").len > 0:
    exec "sh tests/runall.sh"
    return
  for t in ["test_widgets", "test_business", "test_text", "test_bidi", "test_files", "test_apps",
            "test_explorer", "test_input", "test_docfs", "test_records", "test_desktop",
            "test_charts", "test_planning", "test_mapview", "test_view3d", "test_htmlview",
            "test_media", "test_native", "test_canvas2d", "test_pdf", "test_report",
            "test_scroll", "test_nestedscroll", "test_rows", "test_apk", "test_xlsx", "test_letters", "test_photo",
            "test_parallel", "test_textengine", "test_uifonts", "test_photomore", "test_photopro", "test_photoapp",
            "test_photomerge", "test_icc", "test_brushfiles", "test_raw", "test_brushes",
            "test_adobefiles", "test_deep", "test_gpu", "test_rsa", "test_morecontrols", "test_neural", "test_photopdf", "test_pdfread", "test_googlefonts", "test_downloads", "test_filecolumns", "test_blendfast", "test_dock", "test_presets", "test_photocc", "test_photoartistic", "test_photoblurs", "test_photohdr", "test_channelspanel", "test_photodeep", "test_photoanim", "test_photovp", "test_photosvg", "test_photobook", "test_photobookapp", "test_photospeed", "test_booklists", "test_datamerge", "test_textsearch", "test_textcompose", "test_hyperlinks", "test_simd", "test_headless", "test_perspectivegrid", "test_pathbrush", "test_handpass", "test_photoparity", "test_pathtools", "test_imagetrace", "test_outlines", "test_infographics", "test_idml", "test_systemfiles", "test_otshape", "test_icccmyk", "test_webp", "test_exrgif", "test_rawformats", "test_rscript", "test_psdround", "test_phototemplates", "test_gpucomposite", "test_penmap", "test_systemimage", "test_qrcode", "test_videoenc", "test_jxl", "test_assetstore", "test_svgimport", "test_morepictures", "test_memcache", "test_memsoak", "test_filespeed", "test_filesapp", "test_bigpicture", "test_edgetrace", "test_board", "test_boardapp", "test_http", "test_oauth", "test_secrets", "test_db", "test_mime", "test_htmlmail", "test_richedit", "test_mail", "test_toolcustom", "test_mailextra", "test_calendar", "test_spell", "test_mailimport", "test_frame", "test_filedrop", "test_notify", "test_bgcheck", "test_fileout", "test_widgetfixes", "test_x11close", "test_hardening", "test_gpuparts", "test_busykeys", "test_drawalloc", "test_hrbook", "test_x11input", "test_xmpp", "test_omemo", "test_retrokit", "test_access", "test_scale", "test_touchsizes", "test_mediasession", "test_capture", "test_windows", "test_shm", "test_atspi", "test_designer", "test_tilemap", "test_gltf", "test_store", "test_system", "test_update", "test_fontsoption", "test_keys", "test_stopped", "test_buildjobs", "test_imap", "test_sysmon", "test_taskman", "test_inspect", "test_drive", "test_sevenguis", "test_navigator", "test_retrodns", "test_feeds", "test_jobs", "test_undo", "test_pages", "test_typeforms", "test_uistrings", "test_codeedit", "test_tray", "test_podcast", "test_grow", "test_lzma", "test_apkinfo", "test_looks", "test_bmi", "test_hangwatch", "test_simdkit", "test_textchanges", "test_mathtype", "test_flexlayout", "test_publish", "test_vectormake", "test_relight", "test_mockups", "test_designstyles", "test_aiconnect", "test_mailauth", "test_mailsafety", "test_dbcrypt", "test_mailkinds", "test_mimefast", "test_motion", "test_forcegraph", "test_flows", "test_fontfolders", "test_script", "test_aichat", "test_mcp", "test_mailassist", "test_llm", "test_devicemodel", "test_nnet", "test_vision", "test_cff", "test_fontkinds", "test_commandhud", "test_lorem", "test_photoaffinity", "test_proctexture", "test_colorfonts", "test_apng", "test_screenexport", "test_dxf", "test_psvector", "test_threed", "test_dimensions", "test_editcommands", "test_photokeys", "test_objectcmds", "test_layoutmore", "test_ink", "test_paintbehind", "test_gpucompute", "test_arabictype", "test_frameprof", "test_aivector", "test_photoextras", "test_atelierextras", "test_signals", "test_photoleaks", "test_queries", "test_backdrop", "test_terminal", "test_mobile", "test_phoneparts", "test_glosstouch", "test_reach", "test_audiotags", "test_musiclibrary", "test_musicsources", "test_tasks", "test_music", "test_touchpages", "test_diagrams", "test_dnsapp", "test_mailtouch", "test_comfyui", "test_sansarabic", "test_higdesk", "test_higphone", "test_modern", "test_persist", "test_codes", "test_gaps", "test_v087", "test_v088", "test_ownui", "test_glass", "test_v089", "test_v090", "test_v091", "test_v092", "test_v093", "test_v094", "test_glossfeel", "test_apple", "test_systemtext", "test_androidaudit", "test_player", "test_glue", "test_winimports",
            "test_lru", "test_feed", "test_feedsizes", "test_picture", "test_memo", "test_idle",
            "test_scrollmove", "test_strict", "test_latency", "test_game", "test_animate",
            "test_lottie", "test_speedapp", "test_noalloc", "test_flowkit", "test_powerwatch", "test_under", "test_bitmapformats", "test_v099", "test_shelves", "test_streaming", "test_mapfile", "test_singleinstance", "test_vulkan", "test_lists", "test_downloadlist", "test_x11present", "test_compositor", "test_canvasgpu", "test_gpuframes", "test_vkwindow", "test_angle", "test_topmost", "test_scrollground", "test_frametimes", "test_golden", "test_vkupload", "test_testmode", "test_scrollfeel", "test_mediapieces", "test_livereload", "test_gpubackends", "test_gpuwindow", "test_gpubudget", "test_gpuguard", "test_still", "test_framereport", "test_switches", "test_vkpixels", "test_notifyactions", "test_hotreload", "test_arrowtree", "test_gpuscroll", "test_overview", "test_cheapglass", "test_fade", "test_v0999", "test_timezones", "test_notifyat", "test_v09910", "test_v09911", "test_v09912", "test_pipback", "test_apkclang", "test_appblock", "test_v09914", "test_ninepatch", "test_v09915", "test_dialfixes", "test_v09916", "test_v09917", "test_v09918", "test_v09919", "test_v09920", "test_v09921", "test_v09922", "test_v09923", "test_v09924", "test_v09925", "test_v09926", "test_v09927", "test_v09928", "test_v09929", "test_vklost", "test_v09930", "test_v09931", "test_fingerdrag", "test_mesh", "test_v09932", "test_hlslcompile", "test_v09933", "test_v09934", "test_effects", "test_macreal", "test_dhakirakit", "test_termdriver", "test_feedfollow", "test_dragnumber", "test_schemeeditor", "test_frametext", "test_v09935", "test_gridrange", "test_calendarmore", "test_newcontrols", "test_lspclient", "test_v09936", "test_v09937", "test_v09938", "test_v09939", "test_v09940", "test_fontfallback", "test_v09942", "test_appfontonly", "test_v09943", "test_v09944", "test_oracle", "test_webreadgtk", "test_landkeep", "test_v09945", "test_v09946", "test_v09947", "test_v09947b", "test_everyday", "test_systemall", "test_unified", "test_inks", "test_presses", "test_v09948", "test_spelldict", "test_appcheck", "test_indic", "test_pagesatonce", "test_v09949", "test_v09950", "test_v09951", "test_gecko", "test_v09952", "test_v09953", "test_v09954", "test_v09955", "test_v09956", "test_v09957", "test_v09958", "test_cmdhash", "test_scenes", "test_v09960", "test_v09961", "test_mended", "test_v09962", "test_cliphtml", "test_soundstream", "test_morekinds", "test_elfneeds", "test_looks62", "test_workservice", "test_livevideo", "test_v09963", "test_windowowner", "test_anyapi", "test_restall", "test_v09959", "test_finescroll", "test_touchrows", "test_busybox", "test_busyshows", "test_vkpasses", "test_fingerbox", "test_atlasmost", "test_omnijar", "test_foldables", "test_gpupicture", "test_pdfoutline", "test_pgolearn", "test_tableview"]:
    # (test_noalloc counts what a frame allocates: Nim's allocator counting; test_inks keeps the lines drawn)
    exec "nim c -r --hints:off " & (if t in ["test_noalloc", "test_restall"]: "-d:nimAllocStats -d:nimOrcStats " elif t == "test_inks": "-d:retroInkCheck " else: "") &
         "tests/" & t & ".nim"
  # (fewer faces built in: the others drawn with FreeSans)
  exec "nim c -r --hints:off -d:retroFonts=ui tests/test_fontsoption.nim"
  # (0.99.40: no FreeFont at all -- the app's own font, the system's for the rest)
  exec "nim c -r --hints:off -d:retroFonts=none tests/test_fontfallback.nim"

task fuzz, "Feed damaged files to the decoders and random input to the widgets":
  exec "nim c -r -d:release --stackTrace:on --lineTrace:on tests/fuzz/fuzz.nim tests/fuzz/seeds 20000"
  exec "nim c -r -d:release --stackTrace:on --lineTrace:on tests/fuzz/fuzzui.nim 1000"
  for f in ["fuzz_charts", "fuzz_htmlview", "fuzz_view3d", "fuzz_media", "fuzz_canvas2d",
            "fuzz_report", "fuzz_photo", "fuzz_store", "fuzz_models", "fuzz_maps"]:
    exec "nim c -r -d:release --stackTrace:on --lineTrace:on tests/fuzz/" & f & ".nim"

task libfuzz, "Every reader of what comes from outside under libFuzzer, a minute each (clang)":
  exec "sh tests/fuzz/libfuzz.sh"

task docs, "Make the API reference (docs/api) and the controls reference (docs/controls.md)":
  exec "nim doc --hints:off --project --index:on --outdir:docs/api src/retroui.nim"
  # the generated data modules (the map, Arabic's forms) would only list numbers
  for m in ["worlddata", "arabicdata"]:
    writeFile("docs/api/retroui/" & m & ".html",
              "<!DOCTYPE html><meta charset=\"utf-8\"><title>retroui/" & m & "</title>" &
              "<p>Generated data (the world map, Arabic's letter forms) used by the toolkit; see " &
              "<code>src/retroui/" & m & ".nim</code>.</p>")
  for f in listFiles("docs/api") & listFiles("docs/api/retroui") &
           listFiles("docs/api/retroui/uirelays") & listFiles("docs/api/retroui/uirelays/drivers"):
    if f.endsWith(".idx"): rmFile(f)
  exec "nim c -r -d:release --hints:off tools/shots.nim"

task tutorials, "The tutorials' pictures made again from their steps; every step built (tutorials/)":
  exec "sh tools/tutorialshots/make.sh"

task examples, "Check that every example builds (nim check; EXAMPLES_FOR=android, windows, macosx: for that system)":
  exec "sh tools/examplescheck.sh"

task bench, "Measure how long a frame takes (RETRO_GPU=gpu: with OpenGL, off screen)":
  # (-d:nimAllocStats: each line also says how much memory a change takes)
  exec "nim c -r -d:release -d:nimAllocStats tests/bench.nim"

# ---- one command each: nothing to install by hand ----------------------------------------
#
# A desktop build needs only Nim and the C compiler it came with (X11,
# Win32, Cocoa are reached at run time). An APK needs clang with lld, or
# zig (retroapk carries Android's headers and libraries itself; the NDK
# only when neither is there, fetched once into ~/.retro/ndk), and the
# package is signed here (a debug key made in ~/.retro/android, or the
# one in $RETRO_KEYS). The examples are built only when asked, one at a
# time: `nimble photoexe`, or `RETRO_APP=photo nimble exe` for any app of
# the table below.

type RetroApp = tuple
  key, src, name, stem, id, version, icon, apk: string
  code: int
  small: bool                            ## built for size (--opt:size)

const RetroApps: seq[RetroApp] = @[
  # the apps: every package of each is made from this table
  (key: "photo", src: "examples/photo.nim", name: "Retro Atelier", stem: "RetroAtelier",
   id: "org.retro.photo", version: "5.23.0", icon: "examples/assets/photo-icon-512.png",
   apk: "--storage --share-target:image/*,application/pdf,application/postscript,image/vnd.adobe.photoshop," &
        "application/x-photoshop,application/vnd.adobe.indesign-idml-package " &
        "--opens:image/*,application/pdf,application/postscript,application/illustrator,image/vnd.adobe.photoshop," &
        "application/x-photoshop,application/photoshop,application/vnd.adobe.indesign-idml-package," &
        "application/zip,application/octet-stream --permission:INTERNET --nim:-d:lto", code: 67, small: false),
  (key: "files", src: "examples/filemanager.nim", name: "Retro Files", stem: "RetroFiles",
   id: "org.retro.files", version: "3.9.0", icon: "examples/assets/filemanager-icon.png",
   apk: "--storage --permission:REQUEST_INSTALL_PACKAGES --share-target:*/* --permission:INTERNET --nim:-d:lto",
   code: 51, small: true),
  (key: "board", src: "examples/retroboard.nim", name: "Retro Board", stem: "RetroBoard",
   id: "org.retro.board", version: "1.7.0", icon: "examples/assets/board-icon-512.png",
   apk: "--storage --share-target:image/*,text/plain --nim:-d:lto", code: 19, small: true),
  (key: "mail", src: "examples/mail.nim", name: "Retro Mail", stem: "RetroMail",
   id: "org.retro.mail", version: "1.6.1", icon: "examples/assets/mail-icon-512.png",
   apk: "--permission:INTERNET --permission:POST_NOTIFICATIONS --background --nim:-d:lto", code: 28, small: false),
  (key: "taskman", src: "examples/taskman.nim", name: "Retro Task Manager", stem: "RetroTaskManager",
   id: "org.retro.taskman", version: "1.0.6", icon: "examples/assets/taskman-icon-512.png",
   apk: "--nim:-d:lto", code: 7, small: true),
  (key: "navigator", src: "examples/navigator.nim", name: "Retro Navigator", stem: "RetroNavigator",
   id: "org.retro.navigator", version: "0.6.0", icon: "examples/assets/navigator-icon-512.png",
   apk: "--permission:INTERNET --cleartext --nim:-d:lto", code: 8, small: true),
  (key: "dns", src: "examples/retrodns.nim", name: "Retro DNS", stem: "RetroDNS",
   id: "net.foxoman.retrodns", version: "1.9.9", icon: "examples/retrodns/icon.png",
   # (its VPN is Java of its own: --java)
   apk: "--java:examples/retrodns/glue --permission:INTERNET --permission:POST_NOTIFICATIONS --widget " &
        "--target-sdk:36 --nim:-d:lto --nim:--opt:size", code: 22, small: true),
  (key: "hrbook", src: "examples/hrbook.nim", name: "HR Book", stem: "HRBook",
   id: "org.retro.hrbook", version: "0.2.5", icon: "examples/assets/hrbook-icon-512.png",
   apk: "--storage --nim:-d:lto", code: 7, small: true),
  (key: "gallery", src: "examples/gallery.nim", name: "Retro Gallery", stem: "RetroGallery",
   id: "org.retro.gallery", version: "0.99.7", icon: "examples/assets/gallery-icon.png",
   apk: "--permission:INTERNET --permission:VIBRATE --nim:-d:lto --nim:--opt:size", code: 272, small: true),
  # the small examples (the gallery's icon)
  (key: "notepad", src: "examples/notepad.nim", name: "Retro Notepad", stem: "RetroNotepad",
   id: "org.retro.notepad", version: "0.65.0", icon: "examples/assets/gallery-icon.png",
   apk: "--storage --share-target:text/plain --nim:-d:lto --nim:--opt:size", code: 252, small: true),
  (key: "ledger", src: "examples/ledger.nim", name: "Retro Ledger", stem: "RetroLedger",
   id: "org.retro.ledger", version: "0.65.0", icon: "examples/assets/gallery-icon.png",
   apk: "--nim:-d:lto --nim:--opt:size", code: 252, small: true),
  (key: "charts", src: "examples/charts.nim", name: "Retro Charts", stem: "RetroCharts",
   id: "org.retro.charts", version: "0.65.0", icon: "examples/assets/gallery-icon.png",
   apk: "--storage --nim:-d:lto --nim:--opt:size", code: 252, small: true),
  (key: "invoice", src: "examples/invoice.nim", name: "Retro Invoice", stem: "RetroInvoice",
   id: "org.retro.invoice", version: "0.65.0", icon: "examples/assets/gallery-icon.png",
   apk: "--storage --nim:-d:lto --nim:--opt:size", code: 252, small: true),
  (key: "native", src: "examples/native.nim", name: "Retro Native", stem: "RetroNative",
   id: "org.retro.native", version: "0.65.0", icon: "examples/assets/gallery-icon.png",
   apk: "--permission:VIBRATE --nim:-d:lto --nim:--opt:size", code: 252, small: true),
  (key: "hello", src: "examples/hello.nim", name: "Retro Hello", stem: "RetroHello",
   id: "org.retro.hello", version: "0.65.0", icon: "examples/assets/gallery-icon.png",
   apk: "--nim:-d:lto --nim:--opt:size", code: 252, small: true),
  (key: "sevenguis", src: "examples/sevenguis.nim", name: "Retro 7GUIs", stem: "Retro7GUIs",
   id: "org.retro.sevenguis", version: "0.65.0", icon: "examples/assets/sevenguis-icon-512.png",
   apk: "--nim:-d:lto --nim:--opt:size", code: 252, small: true),
  (key: "podcast", src: "examples/podcast.nim", name: "Retro Podcast", stem: "RetroPodcast",
   id: "org.retro.podcast", version: "1.2.2", icon: "examples/assets/podcast-icon-512.png",
   apk: "--storage --cleartext --share-target:text/plain --widget --nim:-d:lto --nim:--opt:size", code: 6, small: true),
  (key: "music", src: "examples/music.nim", name: "Retro Music", stem: "RetroMusic",
   id: "net.foxoman.retromusic", version: "2.2.4", icon: "examples/assets/music-icon-512.png",
   apk: "--permission:INTERNET --cleartext --nim:-d:lto --nim:--opt:size", code: 21, small: true),
  (key: "tasks", src: "examples/tasks.nim", name: "Retro Tasks", stem: "RetroTasks",
   id: "net.foxoman.retrotasks", version: "1.0.9", icon: "examples/assets/tasks-icon-512.png",
   apk: "--permission:POST_NOTIFICATIONS --background --nim:-d:lto --nim:--opt:size", code: 10, small: true),
  (key: "grow", src: "examples/grow.nim", name: "Grow", stem: "Grow",
   id: "net.foxoman.grow", version: "1.0.0", icon: "examples/assets/grow-icon-512.png",
   apk: "--orientation:portrait --nim:-d:lto --nim:--opt:size", code: 1, small: true),
  (key: "bmi", src: "examples/bmi.nim", name: "BMI Studio", stem: "BMIStudio",
   id: "net.foxoman.bmistudio", version: "2.0.0", icon: "examples/assets/bmi-icon-512.png",
   apk: "--nim:-d:lto --nim:--opt:size", code: 2, small: true),
  (key: "dial", src: "examples/dial.nim", name: "Dial", stem: "Dial",
   id: "net.foxoman.dial", version: "2.16", icon: "examples/assets/dial-icon-512.png",
   apk: "--orientation:portrait --nim:-d:lto --nim:--opt:size", code: 216, small: true),
  (key: "player", src: "src/retroplayer.nim", name: "Retro Player", stem: "RetroPlayer",
   id: "org.retro.player", version: "0.96.0", icon: "examples/assets/gallery-icon.png",
   apk: "--storage --nim:-d:lto", code: 1, small: true)]

proc app(key: string): RetroApp =
  for a in RetroApps:
    if a.key == key: return a
  quit "no app " & key

proc nimcacheFor(a: RetroApp; kind: string): string =
  ## (a nimcache of its own for each kind of build: Nim reuses an object file
  ## whose C is unchanged, whatever compiler made it -- the objects of a
  ## Linux build cannot be linked into a Windows one, nor gcc's with zig's)
  getEnv("XDG_CACHE_HOME", getEnv("HOME") & "/.cache") & "/nim/" & a.key & "_" & kind

proc apkOf(a: RetroApp; extra = "") =
  ## (an app as an APK, build/<Stem>.apk)
  mkDir "build"
  exec "nim c -r -d:release --hints:off src/retroapk.nim " & a.src &
       " --name:\"" & a.name & "\" --id:" & a.id & " --icon:" & a.icon &
       " --version:" & a.version & " --code:" & $a.code & " " & a.apk &
       " -o:build/" & a.stem & ".apk " & extra

proc frameOpt(): string =
  ## (the window's frame a desktop build draws: RETRO_FRAME=classic for
  ## Windows 3.1's, drawn by the app itself; system, or not set, for the
  ## system's own)
  case getEnv("RETRO_FRAME")
  of "classic": "-d:retroFrame=classic "
  of "", "system": ""
  else: quit "RETRO_FRAME is classic or system"

proc windowsZig(): string =
  ## (a zig that links a Windows program optimized at link time -- 0.15: 0.16 and 0.17 leave
  ## their own C library's names undefined -- found as RETRO_ZIG, zig on the PATH or Python's
  ## `pip install ziglang==0.15.2`; "" when there is none)
  var found: seq[string]
  if getEnv("RETRO_ZIG").len > 0: found.add getEnv("RETRO_ZIG")
  let onPath = findExe("zig")
  if onPath.len > 0: found.add onPath
  let py = gorgeEx("python3 -c \"import ziglang, os; print(os.path.join(os.path.dirname(ziglang.__file__), 'zig'))\"")
  if py.exitCode == 0 and py.output.strip.len > 0: found.add py.output.strip
  for z in found:
    let v = gorgeEx("\"" & z & "\" version")
    if v.exitCode == 0 and v.output.strip.startsWith("0.15."): return z
  ""

proc exeOf(a: RetroApp) =
  ## (an app for Windows from Linux or macOS, with its icon and version,
  ## build/win/<Stem>.exe: zig's clang where there is a zig 0.15 (`pip install
  ## ziglang==0.15.2`, or RETRO_ZIG its path) -- every module optimized with
  ## the others (ThinLTO: in pieces, on every core, in the memory a small
  ## machine has; Retro Atelier's full LTO takes over 6 GB), the icon's .rc
  ## compiled by zig itself, the Universal C Runtime of Windows 10 and 11 --,
  ## else MinGW's x86_64-w64-mingw32-gcc and -windres (every Windows).
  ## RETRO_WINCC=gcc: MinGW's GCC whatever there is. RETRO_HANG_STACKS=1:
  ## a window that stops answering tells what it was doing (-d:retroHangStacks,
  ## and with MinGW a table of the program's procs at its end) -- off by
  ## default: virus scanners judge a program by those calls and that table.)
  mkDir "build/win"
  let stacks = if getEnv("RETRO_HANG_STACKS") == "1": "-d:retroHangStacks " else: ""
  let exe = "build/win/" & a.stem & ".exe"
  let zig = if getEnv("RETRO_WINCC") == "gcc": "" else: windowsZig()
  if getEnv("RETRO_WINCC") == "zig" and zig.len == 0:
    quit "RETRO_WINCC=zig: no zig 0.15 (pip install ziglang==0.15.2, or RETRO_ZIG its path)"
  if zig.len > 0:
    let rc = "build/win/" & a.stem & ".rc"
    exec "nim c -r -d:release --hints:off tools/winicon.nim " & a.icon & " \"" & a.name & "\" " &
         a.version & " " & rc
    # (zig's clang links what LLVM made of the whole program -- no object too big for COFF;
    # -mwindows is not zig's: the subsystem said to the linker; Winsock's library named, as
    # Nim's std/selectors names it only for GCC and VC++ -- a program that uses none of it
    # gets nothing from it)
    putEnv("RETRO_ZIG_TARGET", "x86_64-windows-gnu")
    putEnv("RETRO_ZIG", zig)
    let zcc = thisDir() & "/tools/zigcc.sh"
    echo "(zig " & gorgeEx("\"" & zig & "\" version").output.strip & ": " & zig & ")"
    exec "nim c -d:release -d:lto_incremental " & (if a.small: "--opt:size " else: "") &
         frameOpt() & stacks & "--nimcache:\"" & a.nimcacheFor("winzig") & "\" " &
         "--os:windows --cpu:amd64 --cc:clang --clang.exe:" & zcc & " --clang.linkerexe:" & zcc &
         " --app:gui --passL:-Wl,--subsystem,windows --passL:-lws2_32 --hints:off --passL:" & rc &
         " -o:" & exe & " " & a.src
    if stacks.len > 0:
      echo "(zig's linker writes no symbol table: no table of procs for a window that stops answering)"
  else:
    if getEnv("RETRO_WINCC") != "gcc":
      echo "(no zig 0.15 -- pip install ziglang==0.15.2 --: MinGW's GCC)"
    let res = "build/win/" & a.stem & "-res.o"
    exec "nim c -r -d:release --hints:off tools/winicon.nim " & a.icon & " \"" & a.name & "\" " &
         a.version & " " & res
    exec "nim c -d:release -d:lto " & (if a.small: "--opt:size " else: "") &
         frameOpt() & stacks & "--nimcache:\"" & a.nimcacheFor("win") & "\" " &
         "-d:mingw --cpu:amd64 --app:gui --hints:off --passL:" & res &
         " -o:" & exe & " " & a.src
    # (not stripped by the linker: with RETRO_HANG_STACKS=1 tools/winsym.py reads its procs
    # first, strips it, and puts their table at its end -- a window that stops answering says
    # which procs it was in; else it is stripped, nothing after its end)
    if stacks.len == 0 or gorgeEx("python3 tools/winsym.py " & exe).exitCode != 0:
      if stacks.len > 0: echo "(no table of procs: python3, or MinGW's nm, is not there -- stripped as it is)"
      exec "x86_64-w64-mingw32-strip " & exe

proc appImageOf(a: RetroApp) =
  ## (an app for Linux packed as an AppImage with its icon, version and menu
  ## entry: tools/appimage.nim -- appimagetool and its runtime are fetched
  ## once into ~/.cache/retro-appimage. With zig, on the PATH or
  ## `pip install ziglang`, it is linked against glibc 2.31 by
  ## tools/zigcc.sh, so it runs on older systems than this one too; its LTO
  ## is ThinLTO, as the whole-program kind takes over 3 GB for Photo.)
  mkDir "build/linux"
  let bin = a.stem.toLowerAscii
  var cc = "-d:lto "
  if findExe("zig").len > 0 or gorgeEx("python3 -m ziglang version").exitCode == 0:
    let zigcc = thisDir() & "/tools/zigcc.sh"
    exec "chmod +x " & zigcc
    cc = "-d:lto_incremental --cc:clang --clang.exe:" & zigcc & " --clang.linkerexe:" & zigcc & " "
  elif getEnv("CI").len > 0:
    # (0.99.62: a release built so starts on computers as new as the runner alone -- its glibc, its processor -- and nobody
    # sees it there)
    quit "no zig: an AppImage made in CI would start on few computers. pip install ziglang"
  else:
    echo "(no zig: linked with this computer's glibc; `pip install ziglang` for older systems)"
  exec "nim c -d:release " & cc & "--passL:-s " & (if a.small: "--opt:size " else: "") &
       frameOpt() & "--nimcache:\"" & a.nimcacheFor("appimage") & "\" --hints:off -o:build/linux/" &
       bin & " " & a.src
  exec "nim c -r -d:release --hints:off tools/appimage.nim build/linux/" & bin & " \"" & a.name &
       "\" " & a.version & " " & a.icon & " build/" & a.stem & "-x86_64.AppImage"

proc macAppOf(a: RetroApp) =
  ## (an app for macOS as an .app, zipped: build/mac/<Stem>-macOS.zip;
  ## tools/macapp.sh makes the bundle, its icon and its Info.plist)
  mkDir "build/mac"
  let bin = "build/mac/" & a.stem.toLowerAscii
  exec "nim c -d:release -d:lto -d:strip " & (if a.small: "--opt:size " else: "") &
       "--nimcache:\"" & a.nimcacheFor("mac") & "\" --hints:off -o:" & bin & " " & a.src
  exec "sh tools/macapp.sh " & bin & " \"" & a.name & "\" " & a.version & " " & a.icon & " " &
       a.id & " build/mac/" & a.stem & "-macOS.zip"

proc chosenApp(): RetroApp =
  ## (the app of $RETRO_APP, for the tasks that build any one of them)
  let k = getEnv("RETRO_APP")
  if k.len == 0:
    var keys: seq[string]
    for a in RetroApps: keys.add a.key
    quit "say which app: RETRO_APP=<" & keys.join("|") & "> nimble <task>"
  app(k)

task exe, "One app for Windows from Linux or macOS: RETRO_APP=photo nimble exe (build/win/; zig 0.15, else MinGW)":
  exeOf(chosenApp())

task appapk, "One app as an Android APK: RETRO_APP=photo nimble appapk (build/)":
  apkOf(chosenApp())

task appimage, "One app as a Linux AppImage: RETRO_APP=photo nimble appimage (build/)":
  appImageOf(chosenApp())

task macapp, "One app for macOS, on a Mac: RETRO_APP=photo nimble macapp (build/mac/)":
  macAppOf(chosenApp())

task navigator, "Build and run Retro Navigator, the web browser":
  exec "nim c -r -d:release examples/navigator.nim"

task dns, "Build and run Retro DNS, the DNS changer":
  exec "nim c -r -d:release examples/retrodns.nim"

task sevenguis, "Build and run 7GUIs, the seven tasks of the GUI benchmark":
  exec "nim c -r -d:release examples/sevenguis.nim"

task player, "Build and run the Retro Player, which runs retro apps built for it (retrokit web --player)":
  exec "nim c -r -d:release src/retroplayer.nim"

task podcast, "Build and run Retro Podcast, a podcast player":
  exec "nim c -r -d:release examples/podcast.nim"

task music, "Build and run Retro Music: your music, YouTube Music, radio and more in one player":
  exec "nim c -r -d:release examples/music.nim"

task tasks, "Build and run Retro Tasks, tasks and notes for phones":
  exec "nim c -r -d:release -d:useMalloc examples/tasks.nim"

task grow, "Build and run Grow, a savings goal planner for phones":
  exec "nim c -r -d:release -d:useMalloc examples/grow.nim"

task bmi, "Build and run BMI Studio, the example of a window with a look of its own":
  exec "nim c -r -d:release -d:useMalloc examples/bmi.nim"

task hrbook, "Build and run HR Book, the HR records app":
  exec "nim c -r -d:release examples/hrbook.nim"

task photo, "Build and run Retro Atelier, the image editor":
  exec "nim c -r -d:release examples/photo.nim"

task magazine, "Make the sample magazine with Retro Atelier's engine (build/magazine: .rpd, .png, .pdf)":
  exec "nim c -r -d:release --hints:off examples/magazine.nim build/magazine"

task book, "Make the sample book with the kit's layout engine (build/book: .rpb, .pdf, its spreads as .png)":
  exec "nim c -r -d:release --hints:off examples/book.nim build/book"

task board, "Build and run Retro Board, the whiteboard":
  exec "nim c -r -d:release examples/retroboard.nim"

task taskman, "Build and run Retro Task Manager, what the computer is doing":
  exec "nim c -r -d:release examples/taskman.nim"

task taskmanapk, "Build Retro Task Manager as an Android APK (build/RetroTaskManager.apk)":
  apkOf(app("taskman"))

task taskmanexe, "Retro Task Manager for Windows from Linux or macOS (zig 0.15, else MinGW)":
  exeOf(app("taskman"))

task mail, "Build and run Retro Mail, the mail program (Microsoft 365, Outlook.com, Gmail)":
  exec "nim c -r -d:release examples/mail.nim"

task communicator, "Build and run Retro Communicator, the chat program (XMPP; OpenSSL at run time)":
  exec "nim c -r -d:release examples/communicator.nim"

task mailapk, "Build Retro Mail as an Android APK (build/RetroMail.apk)":
  apkOf(app("mail"))

task mailexe, "Retro Mail for Windows from Linux or macOS (zig 0.15, else MinGW)":
  exeOf(app("mail"))

task photoapk, "Build Retro Atelier as an Android APK (build/RetroAtelier.apk)":
  apkOf(app("photo"))

task photoinstall, "Build Retro Atelier's APK and install it on the phone or tablet plugged in (adb)":
  apkOf(app("photo"), "--install --run")

task boardapk, "Build Retro Board as an Android APK (build/RetroBoard.apk)":
  apkOf(app("board"))

task boardinstall, "Build Retro Board's APK and install it on the phone or tablet plugged in (adb)":
  apkOf(app("board"), "--install --run")

task galleryapk, "Build the control gallery as an Android APK (build/RetroGallery.apk)":
  apkOf(app("gallery"))

task galleryinstall, "Build the control gallery's APK and install it on the phone or tablet plugged in (adb)":
  apkOf(app("gallery"), "--install --run")

task apk, "Build Retro Files as an Android APK (build/RetroFiles.apk)":
  apkOf(app("files"))

task filesinstall, "Build Retro Files' APK and install it on the phone or tablet plugged in (adb)":
  apkOf(app("files"), "--install --run")

task apks, "Every app as an Android APK (build/*.apk)":
  for a in RetroApps: apkOf(a)

task emuapks, "The main apps' APKs for Android's emulator (x86_64, debuggable): build/apps, and its list.txt":
  # (tests/android/apps.sh opens each of them, with and without its permissions)
  mkDir "build/apps"
  var list = ""
  for a in RetroApps:
    # (0.99.42: Retro Navigator too -- an address typed in it, tests/drive/address.nim)
    if a.key notin ["files", "photo", "board", "gallery", "mail", "hrbook", "notepad", "podcast", "grow",
                    "music", "navigator"]: continue
    # (the network on: the emulator job drives each app on 127.0.0.1, RETRO_DRIVE)
    let net = if "INTERNET" in a.apk: "" else: " --permission:INTERNET"
    exec "nim c -r -d:release --hints:off src/retroapk.nim " & a.src &
         " --name:\"" & a.name & "\" --id:" & a.id & " --icon:" & a.icon &
         " --version:" & a.version & " --code:" & $a.code & " " & a.apk & net &
         " --abi:x86_64 --debuggable -o:build/apps/" & a.stem & ".apk"
    list.add a.id & " build/apps/" & a.stem & ".apk\n"
  writeFile("build/apps/list.txt", list)

task ndk, "Fetch the Android NDK now (~/.retro/ndk; needed only without clang+lld or zig)":
  exec "nim c -r -d:release --hints:off src/retroapk.nim --fetch-ndk"

task apps, "Build every example app for this computer (build/)":
  mkDir "build"
  for a in RetroApps:
    # (built for size, as their packages are, but Photo and Mail: they want speed)
    exec "nim c -d:release -d:strip -d:lto " & (if a.small: "--opt:size " else: "") & frameOpt() &
         "--hints:off -o:build/" & a.src.rsplit('/', 1)[^1][0 .. ^5] & " " & a.src   # (.../X.nim: X)

task dist, "Everything to hand out: the apps for this computer and the Android APKs (build/)":
  exec "nimble apps"
  exec "nimble apks"

task photoexe, "Retro Atelier for Windows from Linux or macOS (zig 0.15, else MinGW)":
  exeOf(app("photo"))

task galleryexe, "The control gallery for Windows from Linux or macOS (zig 0.15, else MinGW)":
  exeOf(app("gallery"))

task filesexe, "Retro Files for Windows from Linux or macOS (zig 0.15, else MinGW)":
  exeOf(app("files"))

task boardexe, "Retro Board for Windows from Linux or macOS (zig 0.15, else MinGW)":
  exeOf(app("board"))

task exes, "Every app for Windows from Linux or macOS (build/win/*.exe; zig 0.15, else MinGW)":
  for a in RetroApps: exeOf(a)

task photoappimage, "Retro Atelier as a Linux AppImage (build/RetroAtelier-x86_64.AppImage)":
  appImageOf(app("photo"))

task galleryappimage, "The control gallery as a Linux AppImage (build/RetroGallery-x86_64.AppImage)":
  appImageOf(app("gallery"))

task filesappimage, "Retro Files as a Linux AppImage (build/RetroFiles-x86_64.AppImage)":
  appImageOf(app("files"))

task boardappimage, "Retro Board as a Linux AppImage (build/RetroBoard-x86_64.AppImage)":
  appImageOf(app("board"))

task appimages, "Every app as a Linux AppImage (build/*-x86_64.AppImage)":
  for a in RetroApps: appImageOf(a)

task macapps, "Every app for macOS, on a Mac (build/mac/*-macOS.zip: the .app zipped)":
  for a in RetroApps: macAppOf(a)
