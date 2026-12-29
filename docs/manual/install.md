# Install

What the kit needs on each system, the `retrokit` command and the tasks.

[The manual](README.md) · next: [The basics](basics.md)

You need **Nim 2.4.4 or newer** (the kit is built, tested and released with
it) and **a C compiler**:

| System | Get them | Notes |
|---|---|---|
| Windows | `choosenim` (brings MinGW-w64) | GDI, nothing else |
| macOS | `brew install nim`, `xcode-select --install` | Cocoa |
| Linux / BSD | `gcc` or `clang` from your package manager, Nim with `choosenim` (a distribution's own is often older than 2.4.4) | X11 is loaded at run time, Wayland spoken by the kit itself: no `-dev` packages |
| Android, on the device | Termux: `pkg install nim clang ndk-sysroot git` | builds APKs right on the phone |
| Android, from a desktop | a clang with lld (LLVM on Windows, `brew install llvm lld`, `clang lld` packages) or zig; with neither, the first APK build fetches the NDK into `~/.retro/ndk` | no NDK, no Java, no Gradle, no SDK, no OpenSSL |
| iOS | a Mac with Xcode | |
| The web | clang and lld (`apt install clang lld`, LLVM on Windows, `brew install llvm lld`) | WebAssembly without Emscripten |

Then:

```sh
nimble install retroui          # the library and its tools (or the repository's URL)
retrokit doctor                                # checks what this machine has
retrokit new myapp --kind:business             # a ready app: hello, form, business, files, charts
cd myapp && nimble run                         # the first build takes half a minute or so
```

The business app is a small one that works: a table and a form made from one
type of yours, orders added, changed and deleted. Change a line, save, and
`retrokit run --watch myapp.nim` shows it. (`tests/first/run.sh` goes through
these steps on a clean Linux, Windows and macOS at every push.)

`retrokit` is the helper that comes with the package:

| Command | What it does |
|---|---|
| `retrokit new NAME --kind:K` | a folder with `NAME.nim`, `NAME.nimble` (`nimble run`, `fast`, `small`, `tiny`, `apk`, `web`) and an icon |
| `retrokit check app.nim` | the app looked over: its source for sizes wrong on a phone and old names (`--fix` mends them), then its window, as a desktop's, in the dark and a phone's, for words cut or too pale, controls with no name or too small for a finger |
| `retrokit doctor` | checks Nim, the C compiler, the screen libraries, the Android tools, what Retro Designer needs, and says how to fix what is missing |
| `retrokit run app.nim` | builds in release mode and runs it |
| `retrokit fast app.nim` | the build to hand out: for speed, as one program (link-time optimization) -- frames a quarter faster, a little smaller, a little longer to build; `--pgo`: taught by a run of the app |
| `retrokit small app.nim` | the smallest build (optimized for size, stripped), and its size; `--why`: what each module adds to it |
| `retrokit tiny app.nim` | under a megabyte: the looks you list (`--looks:classic`), the system's font, the processor's drawing; `--gpu`: the graphics card's too, 0.4 MB more ([Sizes](speed-and-size.md)) |
| `retrokit apk app.nim` | an Android APK (the `retroapk` tool, below); `--tiny`: Hello in 0.7 MB |
| `retrokit aab app.nim` | an Android App Bundle for Google Play, signed with your upload key |
| `retrokit web app.nim` | the app as a web page: installable, offline ([Apps as web pages](platforms-and-stores.md#apps-as-web-pages)); `retrokit run --web --watch` serves it and reloads on every save |
| `retrokit spell en ar` | spelling dictionaries into `dict/` beside the app, for web pages and systems without a checker ([Spelling](text-and-languages.md#spelling)) |
| `retrokit sign app.exe` | Windows' Authenticode signature, made here, with a time stamp |
| `retrokit msix app.exe` | an MSIX for the Microsoft Store and Windows' installer, signed |
| `retrokit mac app` | a macOS `.app`, signed ad hoc here or with your Developer ID, notarized and stapled on a Mac |
| `retrokit ipa App.app` | an iOS app as the `.ipa` TestFlight and the App Store take |
| `retrokit model car.blend` | a 3D model (Blender's, glTF, OBJ, STL) as the `.glb` an app carries, its parts and clips named |
| `retrokit designer app.nim` | [Retro Designer](../designer.md): the file's windows to design, every change written into the file (built once for this computer); with the controls of the Retro packages it imports |
| `retrokit package new NAME` | a [Retro package](system-and-packages.md#retro-packages) to start from: its module, its Java, its page's script, its designer module, a test |
| `retrokit play app.wasm` | the Retro Player: an app built with `retrokit web app.nim --player`, run in its window, sandboxed ([outside the browser](platforms-and-stores.md#apps-as-web-pages)) |

From a clone of this repository (the examples are built only when you ask,
one at a time; `nimble install retroui` installs only the toolkit and its
tools):

```sh
nimble gallery        # every control in one window
nimble files          # Retro Files, the file manager (a folder after it: opens there)
nimble ledger         # a small business app: invoices, customers, reports
nimble invoice        # an invoice from an HTML template: preview, PDF, printing
nimble charts         # Chart Viewer: a CSV file as charts, saved as PNG
nimble photo          # Retro Atelier: pictures, drawings and pages
nimble board          # Retro Board, the whiteboard
nimble taskman        # Retro Task Manager: the programs, the processor, the memory, the network
nimble mail           # Retro Mail: Microsoft 365, Outlook.com, Gmail, IMAP, POP3, JMAP, Exchange (mailexe, mailapk)
nimble hrbook         # HR Book: employee records of several hotels, sealed with a PIN
nimble apk            # Retro Files as an Android APK (build/RetroFiles.apk)
nimble photoapk       # Retro Atelier as an APK (photoinstall: build and adb install)
nimble galleryapk     # the gallery as an APK
nimble boardapk       # Retro Board as an APK (boardinstall: build and adb install)
nimble taskmanapk     # Retro Task Manager as an APK (taskmanexe: for Windows)
nimble photoexe       # Retro Atelier for Windows, with its icon (from Linux or macOS: MinGW; build/win/)
nimble filesexe       # Retro Files for Windows (galleryexe, boardexe: the others)
nimble photoappimage  # Retro Atelier as a Linux AppImage, with its icon and menu entry (one file, runs anywhere:
nimble filesappimage  # Retro Files as an AppImage      built against glibc 2.31 with zig when it is there)
RETRO_APP=hrbook nimble exe        # any one app of the table in retroui.nimble: exe, appapk,
RETRO_APP=hrbook nimble appapk     #   appimage, macapp
nimble apks           # every app as an APK            (the apps: the table in retroui.nimble)
nimble exes           # every app for Windows
nimble appimages      # every app as an AppImage
nimble macapps        # every app for macOS, zipped .app (on a Mac: build/mac/)
nimble apps           # every example for this computer, into build/
nimble dist           # the apps and all the APKs, into build/
nimble test           # the headless tests
nimble fuzz           # the fuzzers
nimble libfuzz        # every reader under libFuzzer, a minute each (clang)
nimble docs           # the API reference (docs/api) and docs/controls.md
```

**Step by step** -- an APK from Windows, macOS, Linux or a BSD without
the Android SDK, an iOS app on a Mac, signing and installing: see
[BUILDING.md](../../BUILDING.md).

Every task builds with what `nimble install` brought: the APK tasks need
no Android NDK -- `retroapk` carries Android's headers and libraries (1.3 MB,
unpacked once into `~/.retro/android-sysroot`) and builds with a clang that
has lld, or zig; with neither they fetch the NDK once (about 700 MB, into
`~/.retro/ndk`; `nimble ndk` does it now, `ANDROID_NDK_HOME` names yours, taken where an app wants more than
`retroapk` carries), sign with a key made for you in
`~/.retro/android` (`RETRO_KEYS` another folder), and need no Java, Gradle, SDK, OpenSSL or apksigner. In
Termux the compiler is installed with `pkg` the first time.

GitHub builds them too: **CI** runs the tests on each push, compiles
the tools on Linux, Windows and macOS (the examples when run by hand) and
builds Retro Atelier's Windows .exe with MinGW's GCC and with zig (the
run's Artifacts: `RetroAtelier-windows`, `RetroAtelier-windows-zig`);
**Release** -- a `v...` tag pushed, or by hand -- makes the apps I use
every day, Retro Gallery, Retro Files, Retro Atelier, Retro Board, Retro
Mail, Retro Navigator, Retro DNS, Retro Podcast, Retro Music, Dial and the
Retro Player, as an AppImage, a Windows .exe, an APK and a macOS .app (Ramsa
TV as an APK only), and puts them on the GitHub release of that tag. Its APKs are signed with the key in
the secrets `ANDROID_KEY_PEM` and `ANDROID_CERT_DER` (base64 of the files in
`~/.retro/android`), so a new one installs over the one before.
