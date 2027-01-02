# Jobs, undo, pages and words

What most apps build for themselves: background work, undo, pages and Back, kept settings, queries, words that change without an allocation.

[The manual](README.md) · before: [Text, icons and languages](text-and-languages.md) · next: [The inspector and the driver](inspector-and-driver.md)

What most apps build for themselves, in the kit:

```nim
import retroui, retroui/jobs

var feed: Job[HttpResponse]
var history: UndoStack
var nav = initPages("list")
var note = "Draft"

app "Notes", 420, 300:
  menubar:
    menu "&Edit": undoMenuItems(history)          # "Undo Typing", grayed when nothing
  if button("&Refresh"): feed = fetch("https://example.com/notes.json")   # on a worker
  if feed != nil and feed.done: label $feed.value.status   # read between frames, like a click
  pageView(nav):                                  # pages over pages, sliding in
    case nav.page
    of "list":
      pageHeader(nav, "Notes")
      if button("&Open"): nav.push("note")
    of "note":
      pageHeader(nav, "Note")                     # Back: the button, Esc, the phone's
      let before = note
      if edit(note): history.record("Typing", note, before, merge = "note")
  undoKeys(history)                               # Ctrl+Z, Ctrl+Y
```

- **Work off the screen's thread** (`retroui/jobs`): `job(proc (c: JobCtl): T = ...)`
  runs on a worker and returns a `Job` at once; the frames read its
  `progress`, `value` once `done`, `error` when it `failed`, and `cancel`
  it. `fetch(url)` is a web request as a job. The kit draws a frame when
  one ends; in a web page, without threads, a job runs between frames.
- **A terminal** (`retroui/terminal`): `terminalView(term)` with `term.spawn()`
  runs the user's shell (or `top`, `vim`, a build) in a box of the window --
  xterm's colors and keys, scrolling back, copy and paste, the mouse to a
  program that asks, kitty's keyboard and graphics protocols (its keys told apart,
  its pictures in the cells), Arabic and Hebrew shown as they are read (Unicode's
  bidirectional order, Arabic's letters joined: `bidi`), its screen read by screen
  readers; Linux, macOS, the BSDs, Android, Windows 10. Fed by the
  app, it shows a build's output in its colors. Its right-click menu takes the app's
  own items, and its Copy, Paste, text size, Clear Scrollback and Reset go in the app's
  menu bar (`terminalEditItems`, `terminalViewItems`, `terminalItems`;
  `terminalKeysFirst` before it gives the program Alt and a letter and F10).
- **Frosted glass, masks, surfaces**: `surface frostedSurface(): ...` (a
  panel blurring what is under it, rounded, shadowed), `backdropBlur(r, radius,
  tint, corner)`, `masked(r, corner): ...` (kept inside rounded corners: a
  picture in a circle); the Glass look's menus and dialogs are frosted glass.
- **Data loaded once and shared** (`retroui/queries`): `query("feed:" & url,
  proc (): seq[Episode] = loadFeed(url), maxAge = 15 * 60_000)` -- loaded on a
  worker the first time; every page asking for the same key gets the one entry
  (`loading`, `value`, `has`, `failed`, `error`); loaded again when too old or
  `invalidate("feed:")` says so, its value shown meanwhile; a failed load tried
  again before it is told; `setQuery` puts a change in at once; one nobody asks
  for let go of.
- **Undo** (`UndoStack`): `record` keeps a value before and after a change
  (`did` takes procs, for a big document); typing in a row is one step,
  `undoMenuItems` says what Undo takes back, `changed` and `markClean`
  track work not saved, and `revision` tells an app that saves as it goes.
- **Pages** (`pageView`, `pageHeader`, `push`, `pop`, `goHome`): pages one
  over another as phones go through an app; `listDetail(open, listW)` puts
  a list beside the details of what is picked where there is room, and one
  over the other on a phone.
- **Forms and grids from your types** (`formOf`, `gridOf`): a field for
  each field of an object, captioned from its name, with pragmas for the
  rules (`caption`, `help`, `required`, `limits`, `maxLen`, `multiline`,
  `decimals`, `readonly`, `noForm`) and what breaks one said under it;
  `gridOf` shows a seq of them, sorted by a header's click.
- **Movement** (`animated(target, ms)`): a number that glides to where it
  is asked to be, a frame at a time; at once when the user asked for less;
  `start = 0` counts up from there when its page first shows.
  `retroui/motion` moves things as things move: `sprung` (a spring that
  turns with the speed it has when sent elsewhere), `presence` (a box
  that comes in, and goes out before it is gone), `glided` (a box the
  layout moved glides there), `dragSnap` (dragged, thrown, sprung to the
  nearest point), `staggered` (rows one after another), `fixedSteps` (a
  simulation's steps at any frame rate), `played` (timed steps one after
  another or together, played forward and back from where they are, in a
  loop -- eleven curves: Expo, Back, Elastic, Bounce...), `travelled` (a
  box flying from one part of the window to another: a card into the
  dialog that shows it) -- frames only while something moves, nothing to
  hold. And from `retroui/core`: `appeared(r)` (a box coming into sight:
  pictures loaded only for the rows scrolled to), `resized(r)` (a box
  laid out at another size).
- **Flows that wait** (`retroui/flows`): `flow("close"): case ask("Save
  changes?", ["&Yes", "&No", "Cancel"]) ...` -- a question, a file picked,
  work on a worker, a condition, each waited for, written one after
  another; the window goes on meanwhile. The kit's own waits are steps of
  a flow too (`retroui/flowkit`): `if not unlocked("To show the
  passwords"): return` (the screen lock), `bought(id)` (the store's sheet),
  `allowed(acContacts)`, `signedIn(provider)`, `updateFound(...)`,
  `downloaded(url, dest)`, and `keepChanges(doc.name, saveDoc(doc))` -- the
  question before a document with changes closes; a Close All is a loop
  of it.
- **Font folders of your own** (`retroui/fontfolders`): `useFontFolders(app)`
  at the start, `fontFoldersPanel(app)` in a settings page -- a folder of
  fonts on a desktop, a phone (the system's picker) or in a web page.
- **AI in your app, with the service its user chooses** (`retroui/aichat`,
  `retroui/assistant`): `newAiChat(settings, "You help with...", tools)`
  -- the tools are Nim procs with their arguments (`aiTool(name, what,
  [param(...)], proc)`); the service (any OpenAI-compatible one, a local
  Ollama or LM Studio, or Anthropic's) calls them, sees what they did and
  answers; one that changes something asks first. `assistantPanel(chat)`
  draws the conversation beside the app's work, a copilot; `uiTools()`
  lets it work the app's own controls by their names. `publishTools`
  offers the tools to agents outside the app, which `retrokit mcp PORT`
  serves over MCP -- any app worked by an AI agent. A tool that answers
  `"data:image/png;base64,..."` shows that agent a picture; arguments may be
  an `"object"` or an `"array"` of them, so one tool can do several things at
  once, all or none, as Retro Atelier's `do_steps` does. What an agent must
  not do alone is the app's to mark: `agentConfirm("Deletes the
  message")` before a control -- its click waits for the person
  (`agentAllow`) or is refused --, `agentSecret()` a value it fills and
  never reads, `agentHidden:` a part it does not see; `byAgent()` says a
  change came from one. `retroui/aiimage`:
  pictures from words, a picture changed where a mask says, something
  taken out -- through OpenAI's images API or a ComfyUI server on your own
  computer (`retroui/comfyui`, reached from a phone over your network).
  `retroui/aivector`: vector art from words -- a subject, a scene, an icon,
  a pattern -- as an SVG of plain shapes kept to what draws (`safeSvg`:
  no scripts, pictures, links or styles), placed as shapes to edit
  (`placeSvg`); by the user's service, or offline by the device's model.
  `vectorDialog(ask, settings, onDone)` is the whole Generate Vector dialog
  -- the words, the kind, the app's colors, the request on a worker --
  as Retro Atelier and Retro Board have it.
- **An AI of the device's own** (`retroui/llm`, `retroui/modelstore`,
  `retroui/devicemodel`, `retroui/meaning`): language models run in Nim
  in the app itself -- BitNet b1.58's ternary ones, Llama's, Qwen's,
  from their GGUF files -- downloaded when the user asks
  (`modelStoreDialog`: size, license, Cancel, checksum, Delete), kept
  outside the app; "This device" is one more AI service (`akDevice`), so
  the assistant, a summary or a shorter text work offline and send
  nothing anywhere; `retroui/meaning` finds texts by what they mean.
  `aiServiceForm` is the AI Connector's form.
- **Models trained for pictures** (`retroui/nnet`, `retroui/vision`):
  ONNX models run in Nim on the device's own cores -- convolutions,
  attention, 88 of ONNX's operations, the matrix products with the
  compilers' vectors (`simdnet.h`) -- and pictures put through them:
  `depthOf` (how near each place is, Depth Anything), `subjectOf` (the
  subject, U-2-Net), `readText` (the lines of text and where they are,
  PaddleOCR's detector and readers, Arabic too). The store downloads them
  as it does the language models; `tools/netcheck.py` and `netcheck.nim`
  compare any model with onnxruntime. Their big matrix products go to the
  GPU (`retroui/gpucompute`) where there is a real one and a product timed
  both ways found it quicker -- `setNetGpu`, or `RETRO_NET_GPU` at the
  start: 1 any GPU, a software one too, -1 the CPU only. The GPU is
  Vulkan's first (`retroui/vulkan`: loaded at run time, nothing to
  build with -- Windows, Linux, Android, macOS with MoltenVK; any thread),
  else an OpenGL ES context of the thread's own.
- **Long lists as they come, downloads that go on** (`retroui/lists`,
  `retroui/downloads`): `httpRequest(onChunk = ...)` hands the body over a
  piece at a time on every system, the web's threads too; `lineChunks`,
  `m3uEntries` and `xmltvProgrammes` read a playlist or a TV guide of 50 MB
  as it arrives. `openDownloads` keeps a queue that goes on where it
  stopped after the app is closed -- two at a time, on Wi-Fi only when
  asked, its progress in a notification. `maxBytes` ends a body that is
  longer than a list can be, and with `onChunk` a 200 may come with an
  `error`: the connection dropped half way.
- **Work that goes on with the app away** (`retroui/workservice`,
  0.99.62): Android ends an app nobody looks at, and its downloads with
  it. `dl.keepRunning()` after `openDownloads` keeps the app for as long
  as anything in the queue is being fetched, `job.keepRunning("Recording",
  file)` until a `recordStream` or another job ends, `holdWork(key, title,
  text, progress)` and `dropWork(key)` for anything else. The notification
  is the work's own progress; several works share one. It begins while the
  app is on the screen, and Android 15 gives it six hours a day. Google
  Play asks in its console what a data sync service is for: say what the
  app fetches, and that the user started it. (0.99.63) The processor and
  the Wi-Fi stay awake for as long as there is work, the screen dark or
  not.
- **The app woken at a time** (`retroui/notifyat`, 0.99.63):
  `onAppWoken(proc (tag: string) {.nimcall, gcsafe.} = ...)` at every
  start, before the window, then `wakeAppAt(time, "record-7")`. At that
  time Android starts the app with no window, or finds it running, and the
  work is done on a thread of its own: a recording, a sync, and with
  `keepRunning` it goes on for as long as it must. To the minute where the
  user allows alarms on time (`exactAllowed`, `askExactAllowed`).
- **Graphs that lay themselves out** (`retroui/forcegraph`):
  `graphView(g, h, sel)` shows a `ForceGraph` -- nodes that push each
  other away, links that pull -- moving until it settles, its nodes
  dragged; `retroui/forcelayout` is the layout alone, with no window
  (`settle`: a mind map arranged, Retro Board's Tidy Up by Arrows).
- **Words in other languages:** `retrokit strings app.nim --lang:ar`
  writes every text the app shows into app-ar.txt for a translator (and
  keeps the translations when run again); `loadUiStrings` reads it for
  `setUiLanguage`. `trn(n, "{n} file", "{n} files")` takes the number's
  form in each language (`pluralForm`: Arabic's six, Russian's and
  Polish's three...).
- **Code** (`codeEdit`): Nim, Python, C, JSON and shell colored as typed,
  line numbers, indenting, Ctrl+/ comments, find, its own undo.
- **The system's tray** (`retroui/tray`): `trayIcon(png, tip, menu)` --
  the notification area on Windows, StatusNotifierItem on Linux, the menu
  bar on macOS -- with its clicks and its menu's picks as events.
- **Feeds** (`retroui/feeds`): RSS (with the iTunes and Podcasting 2.0
  tags), Atom and OPML read and written, in pure Nim.
- **The app's state kept** (`keepState`, `restoreState`): what the user
  was doing -- the page, a draft, the list -- written as NIF as the app
  goes to the background or ends, and read back as it starts: Android and
  iOS end an app whenever they need its memory. `retroui/nif` writes any
  value as NIF text and reads it back (`toNif`, `fromNif`, `saveNif`,
  `loadNif`).
- **Values never changed in place** (`retroui/persist`, in `import
  retroui`): a vector, a map, a set, a rope and a box (`PVec`, `PMap`,
  `PSet`, `Rope`, `PBox`) whose versions share all they didn't change -- a
  thousand undo steps of a big document for next to nothing, what changed
  between two versions found at once (`diff`); builders for a large one.
  Their numbers are in
  [docs/benchmarks.md](../benchmarks.md#persistent-collections).

[Retro Podcast](../../examples/README.md#retro-podcast) is built from all of
them; the Gallery's Forms & Code page shows them, and its View, This
Page's Code (Ctrl+U) shows how each page is made.
