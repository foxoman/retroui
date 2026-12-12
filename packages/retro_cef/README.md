# retro_cef

A Retro package with a native library: Chromium -- the Chromium Embedded Framework, CEF -- as an
engine of [Retro Nim UI](../../README.md)'s `webView`. Its pages are drawn off the screen by
Chromium and painted in the app's frame: under glass, in a panel that scrolls, under the app's
menus with nothing hidden; the presses, the wheel and the typing over them go to Chromium as its
own input. `retro.post`, `webRun` and `webPost` work as with the system's engine.

```nim
import retroui, retroui/htmlview, retro_cef

app "Browser", 900, 640:
  let ev = webView("https://nim-lang.org", engineName = "cef", inFrame = true)
  statusbar(ev.title)
```

- Build against a CEF binary distribution: `sh get-cef.sh build/cef` fetches the newest stable
  one for Linux x64 ("minimal") and prints its folder; then `nim c -d:cefRoot=THAT app.nim`, and
  copy its `Release/*` and `Resources/*` beside the program. Without `-d:cefRoot` the package
  builds and registers nothing (`cefAvailable()` is false): an app that imports it builds
  everywhere and shows its pages with the system's engine.
- Importing it makes the program Chromium's helper when Chromium starts it again (its renderer,
  its GPU process): those end at the start, before the app's window.
- `cefAvailable()`: Chromium started. The engine is registered as "cef"
  (`registerWebEngine`, `webView(engineName = "cef")`).
- Built against old and new CEF alike: newer CEF starts some structs with their `size`, which
  the package finds in the distribution's headers as it builds and sets.
- Linux now (0.1). Chromium draws in software (`--disable-gpu`) unless `RETRO_CEF_GPU=1`.
  Windows and macOS later: their main arguments and helper programs differ.
- Checked in CI for real (`tests/cefcheck.nim`, the systems workflow's Linux job): a page's
  pixels in the frame, a press given through the kit, `retro.post` and `webRun`.

How a Retro package is made: [docs/packages.md](../../docs/packages.md).
