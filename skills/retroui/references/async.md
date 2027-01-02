# Work off the frame: jobs, queries, the system's calls

(Retro Nim UI 0.99.63 -- a reference of the `retroui` skill: SKILL.md says when to read it.)

The frame never waits: what is slow -- the network, a big file, a call into the system that
waits for another thread -- runs elsewhere and comes back in a later frame.

## New in 0.99.15

- The kit's own calls into the system answer at once and run on a thread of their own, one after
  another in the order asked (`offFrame`, 0.99.14): `notify`, `clearNotification`, `setBadge`,
  `keepScreenOn`, `notifyAt` and `cancelNotifyAt` -- on a Maleoon tablet they cost 14-57 ms each
  inside a frame. 0.99.15: the floating window's place too (`floatingPlace` is a read); a tag not
  set is cancelled for nothing; every call into the system is a span of the frame report
  ("system: notify"), in the frame or off it.
- `job(work, key = "search", debounce = 250)`: a new job of the same key cancels the one before
  (its `onDone` still runs, `state` `jsCancelled`); `debounce` starts it that long after it is
  asked, and never when another of its key comes meanwhile -- one search when the typing stops.
- `query("find:" & words, load, group = "find", debounce = 250)`: a new key of the group stops the
  load of the one before, which is not tried again.
- What a closure captures, the frame that made it is gone when it runs: see the first row below.

## In detail

- **Never block the frame.** Long work goes off the UI thread:
  `retroui/background` (`pictureAsync`, `folderAsync`, results by
  callback or `finished()`; `later(akDiskSpace, dir)`, `later(akFolders,
  dir)`... for what a frame wants to know of a disk -- never `dirExists`,
  `walkDir` or a file read in what is drawn every frame: a network drive
  that is not connected holds the window for half a minute),
  `retroui/parallel` (`parallelFor`,
  `parallelRows`), `httpRequest` from a thread; `busy("Saving..."): ...`
  shows a busy box for work that must run on the UI thread. Ask for a
  frame later with `wakeIn(ms)`; for something that moves by itself where
  it is drawn (an animation, a clock), `wakeInShown(rect, ms)`: no frames
  while it is out of view, so an app at rest takes no CPU. A window
  minimized or covered all over draws nothing (`ui.hidden`; its frames and
  timers go on): read what changes by itself less often then. A caret
  rests after `CaretBlinkFor` (10 s). Setters such as `setToolbarLook`,
  `setTabLook`, `setUiScale` are cheap every frame: only a change draws
  again -- a call of your own that sets `ui.redraw` or `wakeIn` every frame
  keeps the app busy for nothing.

- `job(proc (c: JobCtl): T = ...)` runs on a worker; read `progress`,
  `done`, `value`, `failed`, `error`, `cancel()` in the frames. The
  closure must not touch the UI or the app's globals (copy what it needs
  into locals first); in a loop, make each job in a proc of its own.

- `retroui/flows`: steps that wait, one after another --
  `discard flow("close"): (case ask("Save?", ["&Yes", "&No", "Cancel"]) of 1:
  save(); waitUntil(not saving) ...; return ends it)`; `pickFile`,
  `onWorker(T, work)`, `pause(ms)`, `nextFrame()`; `ownedFlow(owner, name)`
  with `cancelFlows(owner)` when its window closes. Not state flags kept
  across frames for a question and its answer.

- `retroui/flowkit` (0.98): the kit's waits as steps of a flow --
  `if not unlocked("To show the passwords"): return`, `let p = bought("pro")`
  (an `sePurchase` or `seError`), `allowed(acContacts)`, `signedIn(provider)`,
  `updateFound(url, key, version)`, `fetchedUpdate(u)`, `downloaded(url, dest)`
  ("" when it came), `keepChanges(doc.name, saveDoc(doc))` -- the "Save
  changes?" question in `saveChangesBox`'s words (true: it may close). An
  untitled document's save in it: `(let p = pickFile(fmSave, ["*.txt"]);
  p.len > 0 and writeDoc(p))` -- the flow goes on to close after Save As.

- `retroui/queries`: `let q = query("feed:" & url, proc (): seq[Item] =
  load(url), maxAge = 600_000)` -- the same entry for every page asking (loaded
  once on a worker; `q.loading`, `q.has`, `q.value`, `q.failed`, `q.error`);
  `invalidate("feed:")` loads them again (the old value shown meanwhile);
  `setQuery(key, v)` puts a change in at once. Use it for anything several
  pages show that comes from a server or a slow file.

- AI with the user's own service (`retroui/aichat`, `retroui/assistant`):
  `let chat = newAiChat(loadAiSettings(app), "You help with...", [aiTool("add_note",
  "Adds a note.", [param("text", "string", "the note")], proc (a: JsonNode): string =
  notes.add a["text"].getStr; "added", confirm = true)])`, then
  `assistantPanel(chat)` in a pane (`bubbles = true`: a phone's bubbles and three dots while it
  works; a tool's `label = "Read the notes"` is its one line there; Anthropic's answers stream
  in by themselves); `chat.tools.add uiTools()` lets it work the
  app's controls by name; `aiToolLater` for a tool done frames later (`done(text)`);
  `publishTools(tools)` for agents outside (`retrokit mcp PORT` with RETRO_DRIVE; an answer
  `"data:image/png;base64,..."` is a picture there). `param(name, "object" or "array", ...)`: named values, a list of steps.
  Pictures: `retroui/aiimage` (`generateImage`, `editImage` through a mask,
  `removeFromImage`) as a job's work -- OpenAI's images API, or a ComfyUI server
  of the user's (`kind = "comfyui"`, its address and checkpoint; `retroui/comfyui`:
  `comfyPing`, `comfyModels`, `comfyLama`, `comfyGenerate`, `comfyFill`). Vector art: `askVector(settings, words, vkIcon)` then
  `vectorAnswer` (an SVG of shapes only) and `doc.placeSvg(svg, box)`
  (`retroui/aivector`; `akDevice` works offline); the whole dialog is
  `vectorDialog(newVectorAsk(), settings, proc (svg, error, words: string) = ...)`
  (open it with `ask.open = true`). A tool that changes
  something: `confirm = true`.

- `retroui/feeds`: `parseFeed(xml)` (RSS, Atom), `parseOpml`, `toOpml`.

- **A file up (0.99.43):** `upload(url, path, "PUT", headers)` -- a job: `progress`, `cancel()`,
  `value.status`; `httpUpload(meth, url, path, onSent = ...)` inside a job of your own.
- **A page whose scripts make it, read with no window (0.99.43, Android; 0.99.44 Linux, WebKitGTK
  -- test it on the desktop):** `import retroui/webread` -- `webRead(url, script, ready = "...")`
  in a job or a background check (it waits: never in the frame). (0.99.61) `agent = "MyApp/1.0 (+https://example.com)"`:
  who reads, said to the site. No disguise: a site that turns automatic readers away is asked, or left alone.
- **Network:** `import retroui/http` -- `httpRequest("GET", url)` from any
  thread (status, headers, body; `error` when no answer came). `import
  retroui/netconn` -- a connection with the system's TLS: `netOpen(host,
  port, tls = true)`, `readLine`, `readBytes`, `write`, `startTls` after a
  protocol's STARTTLS (raises `NetError`). Mail: `retroui/imap`
  (`imapConnect`, `login`, `listFolders`, `select`, `uidSearch`,
  `fetchHeaders`, `fetchMessage`, `addFlags`, `move`, `append`),
  `retroui/smtp` (`smtpSend(host, port, security, user, password, from,
  rcpts, rawMessage)`: "" when sent; a Bcc header is never sent),
  `retroui/mailsetup` (`findMailServers(email)`: IMAP, SMTP, POP3, a JMAP
  session, `appPassword` -- where the provider wants one); IMAP's `idle(c,
  seconds, stop)` waits for new mail (push); `retroui/pop3`
  (`pop3Connect`, `uidl`, `retr`, `dele`, `quit`), `retroui/jmap`
  (`jmapConnect(url, jmapBearer(token))`, `mailboxes`, `queryEmails`,
  `getEmails`, `emailChanges`, `download`, `sendRaw`), `retroui/ews`
  (Exchange: `ewsConnect(url, "DOMAIN\\user", password)` -- Basic, else NTLM
  by `retroui/ntlm` -- `folders`, `syncItems`, `getItems`, `mimeOf`,
  `sendMime`); blocking: on a thread of their own. Who a message is from:
  `retroui/mailauth` (`checkSender(raw, providerAuthservs(host))`: DKIM
  verified here, the provider's Authentication-Results from its own servers
  only, DMARC policy) and `retroui/mailsafety` (`cleanMail(html)`: tracking
  pictures out, tracking codes off links, links that are not what they say;
  `senderWarnings(name, address, knownDomains)`; `linkWarning(href, text)`
  before opening one); `retroui/domains` (the Public Suffix List's
  `registrableDomain`, IDN `toAsciiHost`/`toUnicodeHost`, look-alikes:
  `skeleton`, `looksLike`, `mixedScripts`); `retroui/dnsquery` (`dnsQuery(name,
  "TXT")`: the system's resolver, DNS over HTTPS where there is none). An
  encrypted database: `openDb(path, key = key32)` (`encryptDb`, `decryptDb`
  for a file made without one). `import
  retroui/xmpp` -- chat: `xmppStart(jid, password)`, take `xmppEvents()`
  every frame (with `wakeIn(250)` while `xmppRunning()`), `sendChat(to,
  text)`; the server's history: when xeServices says "archive",
  `askArchive(after = lastId)` brings xeArchived then xeArchiveDone (ask
  again `after` its `text` until `show == "complete"`); keep each message's
  `archiveId` so none comes twice. End-to-end encryption: `import
  retroui/omemo` -- `omemoOpen(dir, jid)`, `omemoHandle(e)` first for each
  event, `omemoStart()` on xeOnline, `omemoDecrypt(e)` when
  `isEncrypted(e)`, `omemoSend(to, text)`, `omemoNotes()` every frame.
  Build with `-d:ssl`.
  `examples/communicator.nim` is a whole messenger on it.

- Streaming (0.99): `httpRequest("GET", url, onChunk = proc (data: string; total: int64): bool =
  parse(data); true)` (body empty; false stops); `httpDownload(url, dest, ctl)` in a `job` -- its
  progress, stopped by `cancel`, `resume`; `download(url, dest, resume = true)` does it as a job.
  `mapFile(path)` (`retroui/mapfile`): `m.bytes`, `m.lineSpans`, `m.text(span)`, `m.close()`.
  `mapAsset("words.db")` (0.99.59): a file the app brings (`--files:DIR` of `retroapk`, `retroios`, `retrokit`), on every system.
  `notify(title, body, tag = "dl", progress = 0.4, ongoing = true, silent = true)`;
  `setAutoPip(playing, 16, 9)`, `pipChanged()`, `inPictureInPicture()` (`retroapk --pip`).

- Long lists and downloads (0.99.1): `let r = lineChunks(proc (line: string): bool = ...; true)`
  then `httpRequest("GET", url, onChunk = proc (d: string; t: int64): bool = r.feed(d))` and
  `r.finish()`; `m3uChunks(proc (e: M3uEntry): bool)`, `for e in m3uEntries(text)`,
  `xmltvChunks(proc (p: XmltvProgramme): bool)`, `for p in xmltvProgrammes(text)`
  (`retroui/lists`). `var dl = openDownloads("films", unmeteredOnly = true)`, `dl.add(url, dest,
  title)`, `dl.tick()` each frame, `for it in dl.items: it.state, it.progressOf`, `pause`,
  `resume`, `remove(id, deleteFile = true)` (`retroui/downloads`: kept across runs, resumed).
- With the app away (0.99.62, Android): `dl.keepRunning()` once, after `openDownloads`; `rec.keepRunning("Recording", file)`
  for a `recordStream` or another job; else `holdWork("sync", "Sending", "12 of 40", 0.3)` as it goes and `dropWork("sync")`
  (`retroui/workservice`). False: not here, or not allowed to begin with the app away. The processor and the Wi-Fi stay awake with it (0.99.63).
- At a time, the app closed (0.99.63, `retroui/notifyat`): `onAppWoken(proc (tag: string) {.nimcall, gcsafe.} = ...)` before `app`, at every start; then
  `wakeAppAt(time, "rec-7", repeatDays = {})`, `cancelWakeApp("rec-7")`. The work has a thread and no window: files, `httpRequest`, `notify`, `keepRunning`;
  nothing of `ui`. `exactAllowed()` / `askExactAllowed()` for the minute itself.
- `httpRequest` (0.99.62): with `onChunk`, ask `r.ok and r.error.len == 0` -- cut half way it is a 200 with an `error`;
  `maxBytes = 20_000_000` for an address that may be a stream.

- Work on the drawing thread longer than a quarter of a second shows the busy box: `busy "Opening": ...` names it,
  `setBusyBoxShows(bbNamed)` (0.99.59) keeps it to named work, `bbNever` to none; `busyTick()` in a long loop of your own.
- 0.99.7: heavy work on the drawing thread -- a big list taken in, settings saved -- goes in
  `runWhenStill(proc () = ...)` (run between frames once no finger is down and nothing glides;
  `pageMoving()` says which); never in the middle of a drag. A phone's report: `startFrameReport()`,
  `profPage = "Player"` as pages change, `frameReportText()` (frames by their own work, at rest /
  finger down / gliding, the slowest with their spans); `deviceFacts()` (system, model, what draws,
  the GPU's APIs in order) -- the About box shows them already; the app's own lines in both:
  `moreDeviceFacts`, `frameReportNotes` (0.99.9). A frame's cost is `frameWork()`, not
  `frameTime()` (it holds the wait for the screen's refresh, 0.99.10). A long list put in order and searchable on a
  worker: `let j = indexListAsync(names, groups, texts)`, then `ix = j.take` once `j.done`,
  `findIn(ix, query)` (`retroui/lists`); 0.99.16: `byName = false` keeps each group's records in
  the provider's order, `pass = proc (ix: var ListIndex; names, groups, texts: seq[string]): T`
  runs your own pass on the same worker -- `let (ix, own) = j.take`. A live stream recorded with
  no player (a timer's recording, the channel left): `recordStream(url, path, seconds, headers)`
  (`retroui/jobs`), a job; `stopDownload(path)` ends it, what came kept. retro_exoplayer 0.3:
  `streamView(..., timeoutMs = 15000)`, `StreamEvent.waiting` (`swConnecting`, `swHeader`,
  `swKeyFrame`) and `waitedMs` while nothing shows, `unplayable` and `ffmpeg` for a silent film;
  `-d:exoplayerShared` with the app's own Media3 (`--maven`). Pictures: `picturesPerFrame`,
  `pictureFetchTimeoutSec`, `gpuUploadBudget`. A switch from the code: `import retroui/switches`
  (`setDriver("wayland")`, `setVulkanMailbox()`, ...). `retroapk --variant:NAME` for a second build
  of one app. Vulkan now draws on the Wayland driver and the screen driver too.

- 0.99.14: a closure made in the `app` block keeps the block's `let`s and `var`s it uses (the
  block is each frame's own proc at a module's top level) -- but a loop at a module's top level
  shares one variable: make the closures in a proc (`proc ask(i: int) = runWhenStill(proc () =
  use(i))`). A call into the system that may wait -- the app's own `javaCall`s, a process --
  goes in `offFrame(proc () = ...)` (`retroui/offframe`; the kit's notifications, `keepScreenOn`,
  `notifyAt` already go there on Android): in order, never in the frame. The report's frames have
  `workMs` (their own work) beside `ms` (with the wait for the screen), late counted by the
  screen's refresh (`late`, `lateTwice`); `memoryFacts()` (`retroui/memwatch`) says where the
  memory is -- the GPU's driver, the dex, the kit's fonts and atlases -- for the same report.
  Dots that change each frame: `discs` of dots apart (each its shader's, nothing sent), not a
  `polygon` per dot; a shape fading keeps its mask on the GPU.

- Blocking work (big files, network) in the frame code: the window freezes.
  Use `job` / `fetch` (`retroui/jobs`).

- A closure for `job` made in a `for` loop: every one sees the loop's last
  values. Make each job in a proc that takes the values.

## Common mistakes

| Mistake | What happens | Fix |
|---|---|---|
| A closure for `runWhenStill`, `job` or `offFrame` made in a loop at a module's top level, or (before 0.99.14) in the `app` block, using the loop's variable | every one reads the variable as it is when it runs -- the last value; before 0.99.14 a `let` of the block was gone: a SIGSEGV | make each in a proc that takes the value: `proc ask(i: int) = runWhenStill(proc () = use(i))` |
| Blocking work (a file, the network) in the frame's code | the window freezes | `job`, `fetch`, `query` |
| A job's closure touching the UI or the app's globals | a race with the drawing thread | pass in what it needs; use the value in `onDone` or the frames |
| One job per letter typed | a search for each letter, their answers out of order | `job(..., key = "search", debounce = 250)` |
| A query's key that changes as the user types, without `group` | every old key's load runs to its end | `query(key, load, group = "find")` |
| Calling `notify` and `keepScreenOn` and reading their result as done | they run after the frame, on the kit's thread | nothing to do: they are in order; read the state a frame later |
| Waiting on a job in the frame (`while not j.done`) | the frame and the job's wake both wait | ask `j.done` each frame and draw the rest |

## In five lines

1. Nothing slow in the frame: `job`, `fetch`, `query`, `runWhenStill`.
2. A closure gets the values it captured: make it in a proc in loops.
3. `key` and `debounce` keep only the last of a kind.
4. The kit's own system calls are already off the frame, in order.
5. Results come in later frames: draw what you have meanwhile.
