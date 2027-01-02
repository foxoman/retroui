# Every module, by what you need

`import retroui` brings the modules marked •: what most apps are made of. The
others are one more import (`import retroui, retroui/jobs`), so an app that does
not need mail or maps is not built with them. What you never call is not in the
program either way.

Each module's own page, with every name in it, is in
[the API reference](https://foxoman.github.io/retroui/api/); each file in
`src/retroui/` starts with what it is for and an example.

## The window and its controls

| Module | What is in it |
|---|---|
| `core` • | `app`, the frame, rows and columns, colors, scale, input |
| `gfx` • | the drawing layer: shapes, text, pictures, clips |
| `widgets` • | labels, buttons, boxes, lists, menus, tabs, dialogs |
| `business` • | the data grid, trees, dates, numbers, forms, splitters |
| `extras` • | switches, chips, banners, toasts, avatars, settings rows |
| `morecontrols` • | range slider, split buttons, tags, autocomplete, knob, accordion |
| `parts` • | one-time codes, phone numbers, multi-select, hover cards, carousel, status |
| `mobile` •, `modern` • | a phone's controls: bars, rows, sheets, swipes, wheels; large titles, menus that lift |
| `records` • | masked fields, a record navigator, property and tree grids, wizards |
| `desktop` • | windows in the window, find and replace, shortcuts, the About box |
| `dashboard` •, `planning` • | tiles, rings, meters, trends; kanban, Gantt, agenda, org charts |
| `shellparts` •, `threadrow` • | a sidebar, a command palette, rows dragged into order; a thread's replies |
| `tableview` • | a table the user sorts, groups, filters and arranges, over your rows |
| `shelves` | a film or music service's rows of posters |
| `charts` • | 21 kinds of chart, CSV tables |
| `typeforms` • | a form and a grid made from your own type |
| `codeedit` •, `lspclient` • | a code editor; a language server for it |
| `textwidgets`, `richedit` | styled text; a rich text editor that reads and writes HTML |
| `dock` •, `toolcustom` • | docked panels; a tool bar the user arranges |
| `commandhud` • | the command search (Ctrl+Shift+P) over the app's menus |
| `icons` •, `pixelicons` •, `nerdicons` •, `lineicons` | icons |
| `emojifont` • | the system's emoji, in color, in the UI's text |

## Looks

| Module | What is in it |
|---|---|
| `lumen` • | Windows 11's look: its accent and faces |
| `designmd` • | a look from a DESIGN.md file |
| `floating`, `wallpaper` | windows that float or are seen through; the wallpaper behind glass |
| `ninepatch` | a picture stretched by its middle: skins, frames |
| `fontfolders`, `arabicfonts`, `dastkhat` | the user's own fonts; Arabic families carried in the program |
| `knobs` | values tuned by eye while the app runs |

## Long lists, pictures, movement

| Module | What is in it |
|---|---|
| `feed`, `lists` | thousands of rows of any height; long lists read as they come |
| `picture`, `thumbcache` •, `imaging` • | pictures for lists; thumbnails kept; pictures read and written |
| `motion` | springs, keyframes, things that come and go |
| `lottie`, `svganim`, `gifanim`, `apng`, `animated` | animations from files; `animated` (0.99.62) plays a long GIF, WebP or PNG a picture at a time |
| `faxcodec` | (0.99.62) a scanned page's lines, packed as a fax's: TIFF's and PDF's |
| `game`, `effects` | sprites, a fixed step, controllers; your own shaders |
| `canvas2d` • | the HTML5 canvas |
| `lru` | a cache that keeps what was used last |

## Work that takes time

| Module | What is in it |
|---|---|
| `jobs` | slow work off the screen's thread; `fetch` |
| `queries` | data loaded once, shared, kept fresh |
| `flows`, `flowkit` | steps that wait -- a question, a file, a job -- written one after another |
| `signals` | values worked out again when what they read changes |
| `background` •, `offframe`, `busy` •, `parallel` | worker threads by hand; calls into the system off the frame; all the cores |
| `opentypes` | the kinds of file an app opens, as each system's packages say it (`--opens`) |
| `elfneeds`, `appimage` | (0.99.62) what a Linux program asks of the computer it runs on; the program as an AppImage (`retrokit linux`) |
| `threadstart` | a thread started, or an answer that the system gives none (`startThread`; `wait = false`: at once, where a frame waits): never an app that ends for it |
| `downloads`, `fetch` | downloads that go on after the app is closed; one file |
| `workservice` | Android keeps the app, the processor and the Wi-Fi awake while its downloads, a recording or other work goes on; `notifyat`'s `wakeAppAt` begins it at a time |

## What the app remembers

| Module | What is in it |
|---|---|
| `platform` • | settings, the app's folders, the clipboard, opening files and links |
| `appstate` •, `lastframe` | the state kept across the app's ends; its last picture at the next start |
| `undo` •, `pages` • | undo and redo; pages one over another |
| `persist` •, `nif` • | collections whose versions share what is the same; any value as text |
| `db` | SQLite, with full-text search |
| `secrets`, `vault` | tokens kept safe; files only a password opens |
| `keep` | values kept across `retrokit run --watch` |

## The system and the device

| Module | What is in it |
|---|---|
| `systemall` | all of the below that apps use most, in one import ([system.md](system.md)) |
| `system`, `notify`, `notifyat`, `sharesheet` | notifications, sharing -- the kit's own sheet where the system has none --, the place, speech, the device |
| `allow`, `personal` | what the user allows; their contacts, calendar, photos |
| `device`, `hardware` | links, one copy, unlocking, motion, purchases; the torch, brightness, volume, sensors (`iio`: Linux's, from the kernel) |
| `tray`, `shell`, `macmenu` • | the tray's icon; file types, recent files, the Dock; a Mac's menu bar |
| `service`, `bgcheck` | work that goes on with the app away; a check now and then, the app closed |
| `ime` | an app that is a keyboard (Android) |
| `mediasession` | media keys, the lock screen, what other apps play |
| `capture`, `scanner`, `barcode`, `qrcode` | the camera, the microphone; codes read and made |
| `livevideo` | (0.99.63) H.264 and H.265 packets from a socket, decoded by the system and drawn a moment later: a remote desktop, a camera over the network |
| `soundstream` | (0.99.62) the microphone's and the speakers' samples as they come and go (`openMicrophone`, `openSpeaker`) |
| `sysmon`, `powerwatch` •, `memwatch` • | the processes, the processor, the memory; saving power; caches that let go |
| `admin`, `install`, `update` | a command as administrator; installing for the user; updates in the app |
| `timezones`, `hijri` | the time elsewhere; the Hijri calendar |
| `anyapi` | anything the system or the hardware can answer, by its name: D-Bus, COM, WMI, the registry, a page's browser, what Java and Apple's systems call back ([system.md](system.md)) |
| `native` •, `glue` | any API of the system, from Nim; a package's own Java, Objective-C or script |
| `terminal` | a terminal in the window |

## Files

| Module | What is in it |
|---|---|
| `files` •, `filewidgets` • | folders, copies, the trash; lists, previews, path and drive bars |
| `docfs` •, `systemfiles` • | other apps' documents (Android); the system's own picker |
| `zip` •, `tar`, `lzma` | archives |
| `xlsx`, `datamerge` | Excel workbooks; a document for each row of a table |
| `mapfile`, `textfile` • | big files read where they lie, and the files an app brings with it (`mapAsset`) |
| `wholefile` | a file written whole or not at all, copies and moves that say when a disk is full (`writeWhole`, `moveFully`) |
| `digest` | checksums |

## The network, the web, mail

| Module | What is in it |
|---|---|
| `http`, `oauth`, `netconn`, `dnsquery`, `domains` | requests, signing in, plain connections, names |
| `htmlview` •, `webbind`, `webread` | HTML, and the system's web view; a page that calls the app; a page read with no window |
| `markdown` •, `mermaid` • | Markdown and its diagrams |
| `feeds` | podcasts and news |
| `imap`, `pop3`, `smtp`, `jmap`, `ews`, `ntlm`, `mailsetup` | mail servers, and finding an address's |
| `mime`, `mailauth`, `mailsafety`, `mailimport` | messages read and written; who sent them; made safe to show |
| `spell`, `spelldict` | spelling, by the system's checker, or the kit's own reader of Hunspell's dictionaries |
| `xmpp`, `omemo` | chat, encrypted |

## Sound, video, maps, 3D

| Module | What is in it |
|---|---|
| `media` • | sound, video, a player of your own |
| `videotexture`, `audiotags` | a video drawn as a picture; what a music file says |
| `mapview` • | the world for dashboards |
| `tilemap`, `geo`, `mvt`, `pmtiles` | street maps, places and routes, vector tiles, a map in a file |
| `view3d` •, `gltf`, `threed` | a 3D view; models; a shape made solid |
| `forcegraph`, `forcelayout` | a graph that lays itself out |

## Documents

| Module | What is in it |
|---|---|
| `report` •, `pdf` •, `templates` • | reports from HTML or Nim, PDF, printing, text with fields |
| `pdfview`, `pdfread` | PDF shown and read: its pages, its words, its table of contents |
| `infographics`, `diagrams`, `citations`, `calendarmaker` | charts as SVG; slides' diagrams; a bibliography; calendars to print |
| `publish`, `flipbook`, `idml` | e-books and web pages; pages that turn; a layout program's files |

## An assistant in the app

| Module | What is in it |
|---|---|
| `aichat`, `assistant`, `aiconnect` | a conversation that can use the app; its panel; the service the user chooses |
| `aiimage`, `aivector`, `comfyui` | pictures and drawings from words |
| `llm`, `modelstore`, `devicemodel`, `meaning` | a model on the device; search by meaning |
| `nnet`, `vision` | models for pictures: depth, a subject, text read |

## Languages

| Module | What is in it |
|---|---|
| `uistrings` •, `lang_ar` | an app's words for translators; the kit's in Arabic |
| `textfold`, `hyphenate`, `codepages`, `lorem` • | finding as people type; hyphenation; old encodings; placeholder text |

## Measuring and testing

| Module | What is in it |
|---|---|
| `inspect` •, `drive` •, `driveclient` | F12; the app used from outside, by its controls' names |
| `frameprof`, `speedlog`, `hangwatch`, `symbolize` | where a frame's time goes; one text to send from a phone; a window that stopped |
| `headless` | a program run with no window |
| `switches` | the `RETRO_*` settings from the code |

## Retro Atelier's engine

For an app that edits pictures, drawings or pages. The names follow what a photo
or a layout program calls things.

| Module | What is in it |
|---|---|
| `photo`, `photofiles`, `photowidgets` | documents of layers, their files, their controls |
| `photopaint`, `pathbrush`, `freehand`, `ink`, `effects` | brushes and ink |
| `photofx`, `photomore`, `photoartistic`, `photoblurs`, `photorender`, `proctexture`, `filterfactory`, `gmicbridge`, `pshost` | filters |
| `photodevelop`, `photolooks`, `photorelight`, `photosmart`, `photocc`, `photowarp`, `photohdr` | photos developed, looks, light, repairs |
| `photostyles`, `designstyles`, `photoshapes`, `photovector`, `pathtools`, `vectorplus`, `vectormake`, `liveshapes`, `liveeffects`, `arrowtool`, `geopatterns`, `perspectivegrid`, `dimensions`, `flexlayout` | styles, shapes and paths |
| `textengine`, `typeset`, `mathtype`, `otshape`, `ttf`, `cff`, `fontconv`, `fontdirs`, `quran` | type |
| `photobook`, `booklists`, `textsearch`, `layouttemplates`, `mockups`, `preflight`, `photoseps`, `photoinks`, `inks` | books, pages, print |
| `psd`, `photopdf`, `photosvg`, `svgimport`, `dxf`, `psvector`, `edgetrace`, `imagetrace`, `screenexport`, `photopublish`, `otherpresets`, `photoanim` | other programs' files |
| `bigpicture`, `exr`, `jxl`, `webp`, `etc2`, `rawphoto`, `systemimage` | big and unusual pictures |
| `board` | a whiteboard |

## Building and the GPU

`appicon`, `sign`, `msix`, `macapp`, `apkinfo`, `peres`, `buildjobs`, `hotbuild`,
`hotreload`, `tinybuild` (what `retrokit tiny` tells the compiler), `omnijar` (GeckoView's own
script, mended in an APK), `appcheck`, `checkrun`
(`retrokit check`), `applewhy` (`--usage`), `pgolearn` (`--pgo`) are the tools' own. `gpuframes`, `gpubackend`, `gpucompute`,
`vulkan`, `angle`, `d3dbuilt`, `gpushaders`, `glapi`, `pacewatch` are the GPU's: the kit
picks by itself ([which API draws](manual/speed-and-size.md#which-api-draws)).
`simd`, `simdkit`, `unpacking`, `envread`, `etc2dec`, `dastkhatdata`,
`predict`, `pacing`, `rawsort`, `shellask`, `spellhook`, `webpage`, `otindic`, `otuse` and `indicdata`
are the kit's inner parts, and so are the readers behind
`imaging`, `htmlview`, `media` and `photo`: `imageformats`, `jpeg`, `codec`, `raster`,
`rawformats`, `cr3`, `iccprofile`, `icclut`, `htmldom`, `htmlcss`, `htmllayout`,
`webnative`, `mediaplayer`, `mediaaudio`, `mediagif`, `mediagst`, `pdfencodings`, `adobefiles`,
`photoimport`, `photoneural`, `photopresets`, `phototemplates`, `photovp`, `gguf`,
`onnx`, `llmtokens`, `sha2`, `rsa`, `worlddata`, `arabicdata`, `assetfetch`. `player` is
the Retro Player's engine.
