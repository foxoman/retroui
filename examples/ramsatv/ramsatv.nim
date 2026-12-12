## Ramsa TV -- an IPTV player made with Retro Nim UI. Playlists of every usual kind: an M3U
## link, an M3U file, an Xtream Codes account (live channels, films, series, the guide,
## catch-up), a Stalker / Ministra portal (a MAC address); free lists to start with. Groups,
## a search on every page and in the player, your channels, blocks you name and fill,
## channels and groups deleted from a list, the guide (XMLTV), recording (HLS), what you
## watched, where a film was left, a sleep timer, the whole screen, picture in picture.
##
##   nim c -r -d:release -d:useMalloc --threads:on ramsatv.nim
##   retroapk ramsatv.nim --name:"Ramsa TV" --id:net.foxoman.ramsatv --cleartext --pip
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
## Ramsa TV is free software under the GNU General Public License, version 3 (LICENSE).

import std/[os, json, tables, sets, strutils, times, hashes, algorithm, math, sequtils]
from std/unicode import toRunes, toUpper, `$`, Rune, runeLen, runeSubStr
import retroui
import retroui/[jobs, device, webp, jpeg, pages, motion, mediasession, memwatch, glue, hardware, notify, parallel, downloads, gpuframes]
from retroui/system import homeWidget, notificationActions
from retroui/system import haptic
import tvdata
import retroui/frameprof                 # (2.5.2: where a slow frame's time went, for the report)
import retroui/[picture, assetfetch]       # (2.8: the kit's own pictures and its cache of what it fetched)
when defined(android): import retro_exoplayer   # (2.7: the kit's own stream player plays)

const
  TvVersion = "2.9.3"
  AppKey = "ramsatv"
  IconPng = staticRead("icon.png")
  KindNames: array[ChanKind, string] = ["Live TV", "Movies", "Series"]
  KindGlyphs: array[ChanKind, string] = [nfDesktop, nfFilm, nfVideo]
  SleepNames = ["Off", "15 minutes", "30 minutes", "1 hour", "2 hours"]
  SleepMinutes = [0, 15, 30, 60, 120]
  RefreshNames = ["Only when I ask", "Every time the app starts", "Every 6 hours", "Every day", "Every week"]
  RefreshSecs = [0, 0, 6 * 3600, 24 * 3600, 7 * 24 * 3600]
  Tints = [color(30, 176, 96), color(226, 84, 104), color(40, 150, 200), color(232, 150, 48),
           color(132, 104, 232), color(24, 160, 140), color(204, 96, 170), color(120, 170, 60)]
  Roots = ["home", "browse", "library", "settings"]
  manualRtl = false                      # (the kit mirrors what the app draws when the interface is right
                                         # to left: nothing is turned round by hand here)
  RootTitles = ["Home", "Channels", "Library", "Settings"]
  LiveRed = color(226, 44, 66)

type
  ExoSlot = object
    shown: bool
    rect: Rect
    url: string
    ev: VideoEvent
    buffering: bool
    posAt: int                           # (when the player last told its place: counted on from there)
    pos: int
    tracks, format: string
    vw, vh: int                          # (2.0.11: the picture's own size: its place is cut to its shape)
    cue: string                          # (2.0.7: the subtitle's words now, drawn by the app on the picture)
  RowData = object
    title, sub, detail, logo, glyph: string
    star, chevron, playing, off: bool
    prog: float                          # how far it was watched (0: not begun; 1: to its end)
  RowHit = tuple[clicked, held: int]
  Tile = tuple[glyph, title, detail: string; tint: Color]

var
  sources: seq[Source]
  curId = ""
  chans: seq[Chan]                       # the playlist that is open (what was deleted left out)
  groups: array[ChanKind, seq[tuple[name: string; count: int]]]
  byGroup: Table[string, seq[int]]       # ($kind & ":" & group) -> places in `chans`
  byKind: array[ChanKind, seq[int]]
  nameOrder: seq[int32]                  # (the films and series by name: app/playlist's `startingWith`)
  rawCount = 0
  cacheJob: Job[seq[Chan]]
  loadJob: Job[Loaded]
  loadStage = 0                          # 0 nothing, 1 the kept list read, 2 the list fetched
  wantFresh = false
  loadFor = ""
  loadErr, loadInfo = ""
  portalToken, portalBase = ""
  nav = initPages("home")
  filter = ""                            # the page's own search
  filterPage = ""
  viewIdx: seq[int]                      # (the page's channels, by `viewKey`)
  viewKey = "\x01"
  words = ""                             # Home's search over everything
  found: seq[int]
  foundFor = "\x01"
  # options
  optTs = false
  optRefresh = 1
  optResume = true
                                         # 2 Emerald Glass, 3 your own
  searchOpen = false                     # (a phone: the search bar slid out under the top bar)
  heroShift = 0                          # (a side banner tapped: the banners turned to it)
  heroAt = -1                            # (the banner in front, and the slide to it: which way, since when)
  heroDir = 0
  heroMoved = 0
  homeSeg = 0                            # Home: Featured, Recent, Starred
  shelfLive: seq[Chan]                   # (live channels with a logo, for Home)
  optGrid = true                         # channels as posters in a grid, not rows
  optProbe = true                        # an M3U list's channels looked at as they show: which are online
  optCardTrailer = true                  # (1.6: a title's card plays its trailer, silent, where YouTube's player is)
  quickSince = 0
  growX = 0                              # (where the finger opened a page: its poster comes from there)
  growY = 0
  bannerTrailer: Table[string, string]   # (2.0: a title in Home's banner: YouTube's id of its trailer, "" none)
  bannerJob: Job[string]
  bannerAsked = ""
  bannerFor = ""                         # (the title in the banner, and since when: its trailer after a moment)
  bannerSince = 0
  bannerHeld = 0
  heroSwipeX = 0                         # (a finger sliding across the banner)
  heroSwipeY = 0
  heroSwiping = false
  heroSwipedAt = -1
  bannerOn = ""                          # (the banner's trailer on the screen: its web page's key)
  barHWas = 0                            # (the bar's height last frame: its ground is drawn before it is laid out)
  pageScroll = 0                         # (how far the page is slid: a shade under the top bar)
  nextWarm = ""                          # (the next episode made ready while it is counted down to)
  optLight = false                       # a lighter picture to start faster
  variants: OrderedTable[string, string] # an HLS address -> the quality to go to straight away
  dead, probed: HashSet[string]
  probeJobs: Table[string, Job[Probe]]
  anyAlive = false
  optExo = true                          # the app's own player (ExoPlayer) on Android, not the system's
  optSide = true                         # a tablet's list beside the picture
  exoBroken = false                      # (it failed here: the system's player for this session)
  exo: array[2, ExoSlot]                 # the app's own players: the picture, and a second beside it
  blocks: seq[Block]                     # the user's blocks, of channels from any playlist
  durs: Table[string, int]               # a film's length (ms), beside where it was left
  plPanelSet = false
  # a film's or a series' page
  infoChan: Chan
  infoList: seq[Chan]
  infoAt = 0
  info: Info
  infoJob: Job[Info]
  infoAsked = false
  seasonSel = 0
  seasonOpen = false
  trailerOpen = false
  tmdbKey = ""
  # a channel's card
  cardOpen = false
  cardChan: Chan
  org: Table[string, OrgInfo]
  orgJob: Job[Table[string, OrgInfo]]
  orgAsked = false
  orgFor = "\x01"
  # the player's extras
  tracksOpen = false
  triedBackup = false
  dlnaOpen = false
  dlnaJob: Job[seq[Renderer]]
  dlnaAsked = false
  renderers: seq[Renderer]
  dlnaSend: Job[string]
  dlnaSending = false
  dlnaTo = ""
  plB: Chan                              # the second channel, beside the first
  plBUrl = ""
  plPickB = false
  plSoundB = false
  plVolFor = ""
  optBg = false                          # the sound goes on when the app is left
  numBuf = ""                            # a channel's number being typed on a remote
  numAt = 0
  # the guide's grid, recordings to come
  gridStart: int64 = 0
  gridIdx: seq[int]
  gridKey = "\x01"
  timers: seq[tuple[name, url: string; start, stop: int64]]
  timersAt = 0
  # the parental lock
  pinHash = ""
  lockedGroups: seq[string]
  unlocked = false
  pinOpen = false
  pinText = ""
  pinThen = ""
  pinNew = false
  restoreOpen = false
  restorePath = ""
  sortMode = 0
  profile = ""                           # whose stars, blocks and history ("" the main one)
  profiles: seq[tuple[id, name: string; kid: bool]]
  profMenuOpen = false
  profMenuAt = -1
  logLines: seq[string]                  # what went wrong, to show and to send
  testOn = false
  testSince = 0
  others: seq[Chan]                      # the other playlists' channels (the search over all)
  othersJob: Job[seq[Chan]]
  othersAsked = false
  othersFor = "\x01"
  otherFound: seq[int]
  foundAt = 0
  otherFoundFor = "\x01"
  widgetShown = "\x01"
  optAuto = false                        # the last channel played again when the app starts
  autoDone = false
  speedOpen = false
  plSpeed = 1.0
  plShape = 0                            # the picture: whole, filling, stretched
  lastList: seq[Chan]                    # the channel before this one, to go back to
  lastAt = -1
  removeAsk = false
  clearAsk = false                       # (Recently Watched: clear it all?)
  cacheSize = -1
  sizeJob: Job[int]                    # (2.9.3: the kept pictures' size, counted on a worker)
  tab = 0                                # Home, Channels, Library, Settings
  browseKind = 0
  optHideOff = false
  optArabic = false
  shelfFilms, shelfShows: seq[Chan]
  shelfNew: seq[Chan]                    # (films and series an account added in the last two weeks)
  shelfTop: seq[Chan]                    # (the account's best rated films and series)
  # 1.4: Home's rows as a film service lays them out
  rowTen: seq[Chan]                      # (the ten best, numbered)
  rowGenres: seq[tuple[title, key: string; list: seq[Chan]]]   # (a few categories of films and series, other ones each day)
  becauseOf = ""                         # (the film or series watched last: "Because You Watched ...")
  becauseList: seq[Chan]
  becauseKey = 0
  homeKey = 0                            # (what was watched, sorted for Home's rows once, not each frame)
  homeLately, homeBegun, homeAgain, homeRest: seq[Chan]
  homeLeft: seq[string]
  snapOn = false                         # (Home as it was last time, shown at once while the list is read)
  snapCount: array[ChanKind, int]
  quickOpen = false                      # (a poster tapped: its card, before its page)
  epPlot: Table[string, string]          # (an episode's number: what happens in it)
  epLen: Table[string, string]           # (... and how long it is)
  nextFor = ""                           # (the episode that ended: the next one counted down to)
  nextDue = 0
  nextOff = false                        # (the count stopped by the viewer)
  # 1.5
  liked, disliked: HashSet[string]       # (titles given a thumb, by their plain name in small letters)
  likedLast: Chan                        # (the one liked last: "Because You Liked ...")
  likedList: seq[Chan]
  likedKey = 0
  intros: Table[string, int]             # (a series' number: where its opening ends, in milliseconds -- "Skip Intro")
  seenDay: Table[string, int]            # (a series' number: the day it was watched last -- "New episodes" after it)
  moreKey = 0                            # (a film's page: others like it)
  moreList: seq[Chan]
  brands: seq[tuple[name, key: string; count: int; art: Chan]]   # (the list's largest categories, as a row of tiles)
  tenTrend = false                       # (the ten best are the week's most watched, not only the best rated)
  hubKey = ""                            # (a category's own page: its front and rows, made once)
  hubFront, hubTop, hubNew: seq[Chan]
  hubTags: seq[string]
  whoOpen = false                        # ("Who's watching?")
  whoAsked = false
  dl: Downloads                          # (2.0: films and episodes kept on the device -- the kit's queue: two at a
                                         # time, each going on from where it stopped, its progress in a notification)
  dlDone = 0
  benchScroll = 0
  optTrailerSound = true                 # (2.0.2: trailers play with their sound; the key by them turns it off, and on)
  barsAt = 0
  barsTop = -1
  barsBottom = -1
  barsSaid = 0
  optGpu = 0                             # (2.0.9: drawing -- 0 the kit's choice, 1 the graphics chip, 2 the processor)
  optAutoPip = true                      # (2.0.6: leaving the app while it plays: the small window by itself)
  optOnPicture = true                    # (2.0.1: the player's keys drawn on the picture; off: round it, as before 2.0)
  optWifiOnly = true                     # (... on Wi-Fi only, not on a phone's data)
  listDropped = false                    # (the device short of memory while a film played: the list let go, read again after)
  autoPipSet = false
  pageSince = 0                          # (when the page on the screen opened: it comes in)
  startedAt = 0                          # (the app's opening: its mark drawn in)
  lastEps: Table[string, string]         # (a series' number: the episode watched last -- its page goes on from there)
  optAudioLang = ""                      # (the sound's language chosen last, as the player names it: asked for again)
  optSubLang = ""                        # (the subtitles' language chosen last; "off": none)
  trending: seq[string]                  # (this week's most watched, by name: The Movie Database, with the user's key)
  trendAsked = false
  trendOn = false
  trendJob: Job[seq[string]]
  omdbKey = ""                           # (the user's OMDb key: IMDb's and Rotten Tomatoes' ratings on a film's page)
  omdbLine = ""
  omdbOn = false
  omdbJob: Job[string]
  castOn = false                         # (an account's film: its people's pictures asked of The Movie Database)
  castJob: Job[Info]
  person: Person                         # (someone of a cast tapped: their page)
  personAbout = ""
  personList: seq[Chan]                  # (their other films and series that this playlist has)
  personOn = false
  personAsked = false
  personJob: Job[tuple[about: string; titles: seq[string]]]
  optSubSize = 1                         # (the subtitles: small, medium, large; on a dark plate or not; white or yellow)
  optSubBg = true
  optSubYellow = false
  foundNear = false                      # (nothing matched as typed: what is one letter away is shown)
  featList: seq[Chan]                    # (Home's front: what to go on with, the week's, the best rated, the new)
  featTags: seq[string]
  featKey = 0
  plTapAt = -100_000                     # (the picture tapped: when, which side -- twice on a side skips ten seconds)
  plTapSide = 0
  plUiWas = 0
  plDragY0, plDragX0 = 0                 # (a finger sliding up or down the picture: the light on its left, the sound on its right)
  plDragVal = 0.0
  plDragOn = false
  plPinch = 0.0
  plPinchAt = 0
  plVod = false
  plPos = 0
  plDur = 0
  plArt = ""
  brightSet = false
  dayNow = 0                             # (this day, as a channel's `added` counts days)
  pausedAway = false
  plOrig = ""                            # (the address as listed, while a remembered quality plays)
  xtJobs: array[ChanKind, Job[Loaded]]   # an Xtream account's three parts, asked for side by side
  xtPending: set[ChanKind]
  xtGot: set[ChanKind]
  xtTried, xtAgain: set[ChanKind]        # (a part that did not come: asked for once more, alone)
  xtErr: array[ChanKind, string]         # (why a part of the account is not here)
  shelfMovies, shelfSeries: seq[int]     # (the open list's film and series channels, for Home)
  positions: OrderedTable[string, int]
  dirty = false
  savedAt = 0
  checkedAt = 0
  # the guide
  guide: Table[string, seq[Programme]]
  guideJob: Job[Table[string, seq[Programme]]]
  guideAsked = false
  guideFor = ""
  # the player
  plList: seq[Chan]
  plAt = -1
  plOpen = false
  plUrl = ""
  plTitle = ""                           # (a programme watched later: its name over the channel's)
  plErr = ""
  plFull = false
  plUiAt = 0                             # (the player's keys: when they were last asked for; they go after a while)
  plUiFor = ""
  plLock = false                         # (locked: nothing answers a touch but the key that unlocks)
  plLockAt = -100_000
  plScrub = 0                            # (the film's line held: the place under the finger)
  plScrubbing = false
  plProblem = false
  fakeExo = false                        # (a desktop's tests: the app's player drawn without one)
  plPaused = false
  plSince = 0
  plTs = false
  plResumed = false
  plPosAt = 0
  plPanel = false                        # the list and its search beside the picture
  plWords = ""
  plFound: seq[int]
  plFoundFor = "\x01"
  plMore = false
  linkJob: Job[string]
  linkAsked = false
  epgJob: Job[seq[Programme]]
  epgAsked = false
  epg: seq[Programme]
  xtGuideJob: Job[seq[Programme]]
  xtGuideAsked = false
  xtGuide: seq[Programme]
  guideOpen = false
  sleepAt = 0
  sleepOpen = false
  # recording
  recJob: Job[string]
  recOn = false
  recName = ""
  recSince = 0
  recFiles: seq[tuple[path: string; size: int64]]
  recListed = -100_000
  recMenuOpen = false
  recMenuPath = ""
  # a series' episodes
  epJob: Job[Loaded]
  epAsked = false
  epList: seq[Chan]
  epErr = ""
  logoCame: Table[string, int]           # (when one came while its place was on the screen: it fades in)
  viewGen = 0                            # (counted up when what the lists show changed other than by their own items: a picture came or went, a place in a film was kept, a star set -- a kept drawing of a row or a card is made again, kit 0.97's `memo`)
  posterW = 200                          # (a poster kept this wide: 240 on a screen of two pixels a point and more)
  # sheets and dialogs
  addOpen = false
  addKind = 0
  addName, addUrl, addUser, addPass, addMac, addGuide = ""
  editId = ""
  fileOpen = false
  filePath = ""
  srcMenuOpen = false
  srcMenuId = ""
  grpMenuOpen = false
  grpMenuName = ""
  chMenuOpen = false
  chMenu: Chan
  chMenuBlock = -1                       # (the block the row is in, -1 none)
  chMenuAt = -1
  pickOpen = false
  blkMenuOpen = false
  blkMenuAt = -1
  nameOpen = false
  nameText = ""
  nameFor = -1                           # (-1 a new block, else the block renamed)
  nameAdds = false                       # (the new block takes `chMenu`)
  refreshOpen = false
  aboutOpen = false
  started = false
  hooked = false

# The app's parts, in the order they build on one another (each is `include`d: one program,
# its state above shared by all -- split from one file of 4,600 lines in 2.8).
proc markDirty() {.inline.} =
  ## Something the app keeps changed: saved soon, and every kept drawing (`memo`) made again.
  dirty = true
  inc viewGen

include "app/diag"
include "app/kept"
include "app/playlist"
include "app/pictures"
include "app/watching"
include "app/drawing"
include "app/rows"
include "app/pages"
include "app/player"
include "app/sheets"

# ---- the window ------------------------------------------------------------------------------------------------------

proc headButton(id: Id; cx, cy: int; glyph, name: string; busy = false): bool =
  ## (a round button at a page's head; `busy`: its sign turning)
  let d = dp(38)
  let r = rect(cx - d div 2, cy - d div 2, d, d)
  let h = interact(id, r)
  let rad = float(d) / 2 * (if h.down: 0.92 else: 1.0)
  disc(float(cx), float(cy) + 1, rad, withAlpha(color(0, 0, 0), 50))
  disc(float(cx), float(cy), rad, withAlpha(color(255, 255, 255), if h.down: 60 else: 30))
  roundFrame(rect(cx - int(rad), cy - int(rad), int(rad) * 2, int(rad) * 2), rad, 1, withAlpha(color(255, 255, 255), 50))
  let gs = style(size = 1.1)
  if busy:
    # (three dots chasing round: the list is on its way)
    for k in 0 .. 2:
      let a = float((ui.now div 3 + k * 120) mod 360) * 3.14159 / 180
      disc(float(cx) + cos(a) * float(dp(9)), float(cy) + sin(a) * float(dp(9)), float(dp(2)) + float(k) * 0.6,
           ui.theme.link)
    wakeInShown(r, 40)
  else: text(cx - textWidth(glyph, gs) div 2, cy - lineHeight(gs) div 2, glyph, ui.theme.text, gs)
  if accessOn: accessNode(arButton, name, id = id, r = r)
  h.clicked

proc newPlaylist() =
  editId = ""
  addName = ""
  addUrl = ""
  addUser = ""
  addPass = ""
  addMac = ""
  addGuide = ""
  addOpen = true
  focusFirstText(inDialog = true)

var tabHits: array[5, Hit]
var digitsDue = ""                       # (digits a soft keyboard sent as keys: typed next frame)

proc tabBarHits(r: Rect) =
  ## A phone's bar floats over the page's foot: its presses are asked before the page's -- the
  ## first control under a finger takes the press (2.0.5: a tap on the bar went to the row under
  ## it) --, and the bar is drawn after the page, from these (`tabBar(hits = true)`).
  let base = idOf("tabbar")
  for i in 0 ..< 5:
    let slot = if manualRtl: 4 - i else: i
    tabHits[i] = interact(base + Id(i + 1), rect(r.x + slot * r.w div 5, r.y, r.w div 5, r.h))

proc tabBar(r: Rect; vertical: bool; hits = false) =
  ## The app's places: along the foot of a phone, down the side of a tablet -- Home, Channels,
  ## the green + (a playlist added), Library, Settings.
  let face = mixColor(ui.theme.window, ui.theme.face, 0.7)
  if vertical:
    fill(r, withAlpha(color(255, 255, 255), 10))
    vline(r.x + r.w - 1, r.y, r.h, withAlpha(color(255, 255, 255), 26))
  else:
    # (a capsule of glass floating over the page's foot; what is under it blurred where the
    # system can, else smoked)
    let rad = float(r.h) / 2
    softShadow(r, rad, 5)
    if not frostedFace(r, face, rad): roundRect(r, rad, withAlpha(face, 238))
    sheen(r, rad, edge = 56)
  const items = [(nfHome, "Home", 0), (nfDesktop, "Channels", 1), (nfPlus, "", -1), (nfBookmark, "Library", 2),
                 (nfCog, "Settings", 3)]
  let base = idOf("tabbar")
  let ls = style(size = 0.78)
  let gs = style(size = 1.35)
  for i, it in items:
    let slot = if manualRtl and not vertical: items.high - i else: i
    let cell = if vertical: rect(r.x, r.y + dp(10) + i * dp(76), r.w, dp(72))
               else: rect(r.x + slot * r.w div items.len, r.y, r.w div items.len, r.h)
    let h = if hits: tabHits[i] else: interact(base + Id(i + 1), cell)
    let cx = cell.x + cell.w div 2
    if it[2] < 0:
      # (the green +: a little above the bar on a phone)
      let cy = cell.y + cell.h div 2
      let rad = float(if vertical: dp(27) else: dp(23)) * (if h.down: 0.93 else: 1.0)
      disc(float(cx), float(cy) + float(dp(2)), rad, withAlpha(color(0, 0, 0), 60))
      disc(float(cx), float(cy), rad, ui.theme.select)
      pushClip(rect(cx - int(rad), cy - int(rad), int(rad) * 2, int(rad)))
      disc(float(cx), float(cy), rad, withAlpha(color(255, 255, 255), 40))
      popClip()
      let ps = style(size = 1.5)
      text(cx - textWidth(nfPlus, ps) div 2, cy - lineHeight(ps) div 2, nfPlus, color(255, 255, 255), ps)
      if accessOn: accessNode(arButton, "Add a Playlist", id = base + Id(i + 1), r = cell)
      if h.clicked: newPlaylist()
      continue
    let on = it[2] == tab
    let c = if on: ui.theme.link elif h.down: ui.theme.text else: mixColor(ui.theme.text, ui.theme.gray, 0.45)
    let gy = cell.y + (cell.h - lineHeight(gs) - lineHeight(ls) - dp(3)) div 2
    if on:
      roundRect(rect(cx - dp(26), gy - dp(4), dp(52), lineHeight(gs) + dp(8)), float(dp(16)),
                withAlpha(ui.theme.select, 46))
    text(cx - textWidth(it[0], gs) div 2, gy, it[0], c, gs)
    let lab = tr(it[1])
    text(cx - textWidth(lab, ls) div 2, gy + lineHeight(gs) + dp(4), lab, c, ls)
    if accessOn: accessNode(arButton, it[1], id = base + Id(i + 1), r = cell)
    if h.clicked:
      if on: nav = initPages(Roots[tab])     # (its own tab again: back to its first page)
      else: setTab(it[2])

proc whoPage() =
  ## "Who's watching?" (1.5): each profile a face of its own color, at the app's opening when
  ## there is more than the main one, and from Home's top. A kids' profile is left with the PIN.
  let whole = rect(ui.winX + ui.safe.left, ui.barY, ui.w - ui.safe.left - ui.safe.right, ui.bottom - ui.barY)
  fill(rect(ui.winX, 0, ui.w, ui.h), ui.theme.window)
  var who: seq[tuple[id, name: string; kid: bool]]
  who.add ("", tr("Main"), false)
  for p in profiles: who.add p
  let side = clamp(whole.w div 5, dp(84), dp(128))
  let gap = dp(22)
  let n = who.len + 1                    # (and "Add")
  let perRow = clamp((whole.w - dp(32) + gap) div (side + gap), 2, n)
  let rowsN = (n + perRow - 1) div perRow
  let cellH = side + dp(40)
  let ts = style(bold = true, size = 1.7)
  let title = tr("Who's watching?")
  let blockH = lineHeight(ts) + dp(34) + rowsN * cellH
  var y = whole.y + max(dp(16), (whole.h - blockH) div 2)
  text(whole.x + (whole.w - textWidth(title, ts)) div 2, y, title, ui.theme.text, ts)
  y += lineHeight(ts) + dp(34)
  let base = idOf("who")
  for i in 0 ..< n:
    let inRow = min(perRow, n - (i div perRow) * perRow)
    let rowW = inRow * side + (inRow - 1) * gap
    let x = whole.x + (whole.w - rowW) div 2 + (i mod perRow) * (side + gap)
    let cell = rect(x, y + (i div perRow) * cellH, side, side)
    var h = interact(base + Id(i + 1), rect(cell.x, cell.y, side, cellH - dp(8)), focusable = true)
    if h.focused and canInput():
      if keyHit(KeyEnter): h.clicked = true
      elif keyHit(KeyRight) and i + 1 < n: ui.focus = base + Id(i + 2)
      elif keyHit(KeyLeft) and i > 0: ui.focus = base + Id(i)
    let r = pressShape(cell, h.down)
    let add = i == who.len
    let name = if add: tr("Add Profile") else: who[i].name
    if add:
      roundRect(r, float(dp(14)), color(34, 34, 38))
      let gs = style(size = 2.4)
      text(r.x + (r.w - textWidth(nfPlus, gs)) div 2, r.y + (r.h - lineHeight(gs)) div 2, nfPlus, color(150, 150, 156), gs)
    else:
      let t = if i == 0: color(229, 0, 43) else: tintOf(who[i].name & who[i].id)
      roundRectShaded(r, float(dp(14)), mixColor(t, color(255, 255, 255), 0.12), mixColor(t, color(0, 0, 0), 0.35))
      if who[i].kid:
        let ks = style(bold = true, size = float(side) / float(dp(64)))
        let kl = tr("KIDS")
        text(r.x + (r.w - textWidth(kl, ks)) div 2, r.y + (r.h - lineHeight(ks)) div 2, kl, color(255, 255, 255), ks)
      else:
        # (a face: two eyes, a smile)
        let e = float(r.w) * 0.06
        disc(float(r.x) + float(r.w) * 0.32, float(r.y) + float(r.h) * 0.40, e, color(255, 255, 255))
        disc(float(r.x) + float(r.w) * 0.68, float(r.y) + float(r.h) * 0.40, e, color(255, 255, 255))
        pushClip(rect(r.x, r.y + r.h * 58 div 100, r.w, r.h * 30 div 100))
        ring(float(r.x) + float(r.w) * 0.5, float(r.y) + float(r.h) * 0.45, float(r.w) * 0.24, e * 1.3, color(255, 255, 255))
        popClip()
      if who[i].id == profile: roundFrame(inset(r, -dp(4)), float(dp(17)), 2, color(255, 255, 255))
    if h.focused: roundFrame(inset(r, -dp(4)), float(dp(17)), 2, ui.theme.select)
    let ns = style(size = 0.95)
    let nm = ellipsize(name, side + gap - dp(4), ns)
    text(cell.x + (side - textWidth(nm, ns)) div 2, cell.y + side + dp(10), nm,
         if not add and who[i].id == profile: ui.theme.text else: ui.theme.gray, ns)
    if accessOn: accessNode(arButton, name, id = base + Id(i + 1), r = cell)
    if h.clicked:
      haptic()
      if add:
        nameFor = -3
        nameText = ""
        nameOpen = true
      else:
        if who[i].id != profile: switchProfile(who[i].id)
        if not pinOpen: whoOpen = false
  if canInput() and (backPressed() or keyHit(KeyEsc)):
    cancelClose()
    whoOpen = false

proc openingMark() =
  ## The app's opening (1.4): its mark comes forward on the dark, then gives way to Home --
  ## which is ready behind it, drawn from what was kept (`loadSnap`). Under a second.
  if startedAt == 0: startedAt = max(1, ui.now)
  let d = ui.now - startedAt
  if d >= 900 or not smoothScrolling: return
  let whole = rect(ui.winX, 0, ui.w, ui.h)
  let a = if d < 560: 255 else: max(1, 255 - (d - 560) * 255 div 340)
  fill(whole, withAlpha(ui.theme.window, a))
  let k = 0.82 + 0.18 * easeOut(min(1.0, float(d) / 520.0))
  let side = int(float(dp(104)) * k)
  let m = rect(whole.x + (whole.w - side) div 2, whole.y + (whole.h - side) div 2 - dp(20), side, side)
  roundRectShaded(m, float(side) * 0.24, withAlpha(color(232, 30, 60), a), withAlpha(color(168, 8, 34), a))
  let gs = style(bold = true, size = 4.2 * k)
  let g = "\xD8\xB1"
  text(m.x + (m.w - textWidth(g, gs)) div 2, m.y + (m.h - lineHeight(gs)) div 2 - dp(6), g, withAlpha(color(255, 255, 255), a), gs)
  let ns = style(bold = true, size = 1.25)
  text(whole.x + (whole.w - textWidth("Ramsa TV", ns)) div 2, m.y + m.h + dp(16), "Ramsa TV",
       withAlpha(color(255, 255, 255), a * min(d, 400) div 400 + 1), ns)
  wakeIn(16)

proc tvView() =
  diagFrame()
  diagTestTick()
  when not defined(android):
    # (a desktop's test hooks: RAMSA_SELFTEST=1 runs the self test, RAMSA_REPORT=file writes the report)
    if existsEnv("RAMSA_SELFTEST") and ui.now > 3000 and diagTesting == 0 and diagResult.len == 0:
      diagResult = "run"
      diagTesting = 1
    if existsEnv("RAMSA_REPORT") and ui.now > parseInt(getEnv("RAMSA_REPORT_AT", "9000")):
      try: writeFile(getEnv("RAMSA_REPORT"), debugReport())
      except CatchableError: discard
  # (2.2: the digits a soft keyboard sends as keys are typed by the kit -- 0.99.3)
  block:
    let t = profBegin("ramsa: load")
    pollLoad()
    profEnd("ramsa: load", t)
  block:
    let t = profBegin("ramsa: probes")
    pollProbes()
    profEnd("ramsa: probes", t)
  block:
    let t = profBegin("ramsa: player poll")
    pollPlayer()
    profEnd("ramsa: player poll", t)
  if not started:
    started = true
    if sources.len == 0:
      # (a build for a store -- `-d:store` -- comes with no list at all: a player, the lists the
      # user's own)
      when not defined(store):
        addSource(Source(name: Starters[DefaultStarter][1], kind: skM3u, url: Starters[DefaultStarter][2]))
    else:
      if not hasCur(): curId = sources[0].id
      startLoad(fresh = optRefresh == 1)
  when not defined(android):
    # (a desktop's test hooks: RETROTV_GO=sources|groups:0 opens pages, RETROTV_PLAY=1 a channel)
    if not loading() and chans.len > 0 and not hooked:
      hooked = true
      fakeExo = getEnv("RETROTV_FAKEEXO").len > 0
      if getEnv("RETROTV_TAB").len > 0: setTab(clamp(parseInt(getEnv("RETROTV_TAB")), 0, 3))
      if getEnv("RETROTV_SEARCH").len > 0: searchOpen = true
      if getEnv("RETROTV_WORDS").len > 0: words = getEnv("RETROTV_WORDS")
      for p in getEnv("RETROTV_GO").split('|'):
        if p == "add": addOpen = true
        elif p == "tracks":
          tracksOpen = true
          exo[0].tracks = "a|0|0|English|1|AAC Stereo;a|1|0|Tamil|0|AAC Stereo;a|2|0|Hindi|0|Dolby Digital 5.1;a|3|0|Korean|0|AAC Stereo;" &
                          "s|4|0|English|1|;s|5|0|Arabic|0|;s|6|0|English|0|CC"
        elif p == "speed": speedOpen = true
        elif p == "plmore": plMore = true
        elif p == "pause": plPaused = true
        elif p == "lock":
          plLock = true
          plLockAt = ui.now
        elif p == "clearask": clearAsk = true
        elif p == "chmenu" and hasCur() and sources[curIdx()].recent.len > 0: chanMenuFor(sources[curIdx()].recent[0])
        elif p == "blocks":
          blocks = @[Block(name: "Evening News", items: chans[0 .. 4]),
                                       Block(name: "Kids", items: chans[5 .. 7]), Block(name: "Football")]
        elif p == "info":
          # (a film's page with made-up details, to look at)
          var film = chan(name = "The Lighthouse Keeper (2021) [1080p]", kind = ckMovie, url = "http://x/film.mp4",
                          g = groupId("Movies"))
          openInfo([film], 0)
          info = Info(found: true, title: "The Lighthouse Keeper", genre: "Drama, Mystery", length: "118 min",
                      released: "2021-10-08", rating: "7.4", director: "A. Example", trailer: "abcdefghijk",
                      people: "First Actor, Second Actor, Third Actor, Fourth Actor",
                      plot: "A keeper alone on a rock in the sea finds a log that is not his own, and a light " &
                            "that answers from the dark. A made-up film, to show this page.")
          for i, (n, r) in [("Mara Ellison", "The Keeper"), ("Tomas Reyes", "Captain Holt"), ("Lina Okafor", "Ada"),
                            ("Sam Whitlock", "The Stranger"), ("Noor Haddad", "Dr. Vale"), ("Peter Lund", "Harbourmaster")]:
            info.persons.add Person(name: n, role: r, photo: (if i < 4: "http://127.0.0.1:8765/q" & $(i + 3) & ".png" else: ""),
                                    id: $(100 + i))
          info.persons.add Person(name: "Alex Example", role: "Director", crew: true, id: "200")
          info.persons.add Person(name: "Jo Sample", role: "Writer", crew: true)
          if film.logo.len == 0: infoChan.logo = "http://127.0.0.1:8765/q2.png"
        elif p == "quick" and rowTen.len > 0:
          var qi = 0
          for i in 0 ..< rowTen.len:
            if rowTen[i].kind == ckMovie:
              qi = i
              break
          openCard(rowTen, qi)
          info = Info(found: true, title: cleanTitle(rowTen[qi].name).title, genre: "Drama, Mystery", length: "118 min",
                      released: "2021-10-08", rating: "7.4",
                      plot: "A keeper alone on a rock in the sea finds a log that is not his own, and a light " &
                            "that answers from the dark. A made-up film, to show this card. It goes on for a " &
                            "while longer than three lines hold, so the card cuts it and the page shows all of it.")
          infoAsked = false
        elif p == "series":
          var show = chan(name = "Harbor Lights", kind = ckSeries, id = "900", g = groupId("Drama Series"),
                          logo = "http://127.0.0.1:8765/q5.png")
          openInfo([show], 0)
          epAsked = false
          info = Info(found: true, title: "Harbor Lights", genre: "Drama", released: "2022-03-01", rating: "8.1",
                      plot: "A town by the sea, and the people who keep its lights. A made-up series, to show this page.")
          for sn in 1 .. 2:
            for i in 1 .. 6:
              let e = chan(name = ["Arrival", "The Log", "Low Tide", "A Light Answers", "Storm Glass", "Home"][i - 1],
                           kind = ckSeries, id = $(sn * 100 + i), ext = "mkv", g = groupId("Season " & $sn), url = "http://x/ep" & $(sn * 100 + i) & ".mkv",
                           logo = (if i mod 3 != 0: "http://127.0.0.1:8765/p" & $(i + sn) & ".png" else: ""))
              epList.add e
              epLen[e.id] = $(40 + i * 3) & " min"
              if i != 4: epPlot[e.id] = "The keeper finds what the sea left on the rock, and the town decides what to do " &
                                        "about the stranger who came with the tide and will not say his name."
          lastEps["900"] = "102"
        elif p == "playep" and epList.len > 1: watch(epList, 1)
        elif p == "who":
          profiles = @[("a", "Sultan", false), ("b", "Sara", false), ("c", "Kids", true)]
          whoOpen = true
        elif p == "hub" and brands.len > 0: go("hub:" & brands[0].key)
        elif p == "intro": intros["900"] = 90_000
        elif p == "like" and rowTen.len > 2: thumb(rowTen[2], true)
        elif p == "dl": go("recordings")
        elif p == "person":
          person = Person(name: "Mara Ellison", role: "The Keeper", photo: "http://127.0.0.1:8765/q3.png", id: "100")
          personAbout = "Acting  \xC2\xB7  born 1984  \xC2\xB7  A made-up place"
          personList = chans[18 ..< min(chans.len, 23)]
          go("person")
        elif p == "infoload":
          # (a film's page while its details are on their way, to look at)
          openInfo([chan(name = "The Lighthouse Keeper (2021)", kind = ckMovie, url = "http://x/film.mp4", g = groupId("Movies"))], 0)
          infoJob = job(proc (): Info {.gcsafe.} =
            sleep(20_000)
            Info())
          infoAsked = true
        elif p == "guidegrid":
          let t0 = getTime().toUnix - 3000
          for n in 0 ..< min(chans.len, 40):
            chans[n].tvg = "ch" & $n
            var list: seq[Programme]
            for k in 0 .. 6:
              list.add Programme(title: ["News", "The Morning Show", "Film: A Day Out", "Weather", "Sport Tonight",
                                         "Documentary", "Late Film"][(k + n) mod 7],
                                 start: t0 + (k * 2700 + (n mod 3) * 600).int64,
                                 stop: t0 + ((k + 1) * 2700 + (n mod 3) * 600).int64)
            guide["ch" & $n] = list
          sources[curIdx()].guide = "x"
          guideAsked = true
          go(p)
        elif p.len > 0: go(p)
      filter = getEnv("RETROTV_FILTER")
      filterPage = nav.page
      if getEnv("RETROTV_PLAY").len > 0:
        let film = getEnv("RETROTV_PLAY") == "f"
        watch(chans[0 ..< min(chans.len, 60)], if film and chans.len > 20: 20 else: 3)
        if film:
          if plUrl.len == 0: plUrl = "http://x/film.mp4"
          plErr = ""
        plPanel = getEnv("RETROTV_PLAY") == "2"
        plPanelSet = true
  if testOn and (nav.page != "selftest" or plOpen):
    testOn = false
    if not plOpen: vidClose()
  # (the home screen's widget: what was watched last, a button to play it again)
  if hasCur():
    let rec = sources[curIdx()].recent
    let line = if plOpen and plAt >= 0 and plAt < plList.len: "Playing: " & plList[plAt].name
               elif rec.len > 0: "Last: " & rec[0].name
               else: "Nothing watched yet"
    if line != widgetShown:
      widgetShown = line
      homeWidget("Ramsa TV", line, if rec.len > 0: @["Play Last"] else: @[])
    for (tag, action) in notificationActions():
      if tag == "widget" and action == "Play Last" and rec.len > 0 and not lockedChan(rec[0]): watch([rec[0]], 0)
      elif tag == "shortcut":
        # (2.0: held on the app's icon -- Continue Watching, Search, Downloads)
        whoAsked = true
        whoOpen = false
        if action == "continue" and rec.len > 0 and not lockedChan(rec[0]): openItem(rec, 0)
        elif action == "search":
          setTab(0)
          focusFirstText()
        elif action == "downloads": go("recordings")
  if optAuto and not autoDone and hasCur() and not loading() and chans.len > 0:
    # (the app opened: what was watched last plays again)
    autoDone = true
    let rec = sources[curIdx()].recent
    if rec.len > 0 and rec[0].kind == ckLive and not lockedChan(rec[0]): watch([rec[0]], 0)
  if plOpen:
    fill(rect(ui.winX, 0, ui.w, ui.barY), color(0, 0, 0))
    fill(rect(ui.winX, ui.bottom, ui.w, ui.h - ui.bottom), color(0, 0, 0))
    tvPlayer(rect(ui.winX + ui.safe.left, ui.barY, ui.w - ui.safe.left - ui.safe.right, ui.bottom - ui.barY))
  else:
    if not whoAsked:
      whoAsked = true
      whoOpen = profiles.len > 0
    if whoOpen: whoPage()
    else:
      let atRoot = nav.atHome
      let page = nav.page
      if page != filterPage:
        filterPage = page
        filter = ""
        searchOpen = false
      let compact = isCompact()
      let barH = dp(62)
      let railW = dp(86)
      let showBar = not keyboardUp()
      let x0 = ui.winX + ui.safe.left
      let w0 = ui.w - ui.safe.left - ui.safe.right
      # (a dark room, the screen's red on the wall above)
      # (2.0.9: the page's ground one flat color -- a shaded one under a scrolled page had every
      # step of a scroll drawn whole --; the room's red is on the bar, over the page)
      fill(rect(ui.winX, 0, ui.w, ui.h), ui.theme.window)
      let content = if compact: rect(x0, ui.barY, w0, ui.bottom - ui.barY)
                    else: rect(x0 + railW, ui.barY, w0 - railW, ui.bottom - ui.barY)
      if compact and showBar:
        let bw = min(w0 - dp(24), dp(420))
        discard bw   # (kit 0.99.3: the bar, drawn after the page, takes its own presses)
      pushFrame(content)
      # (2.0: the bar -- the place's name, its keys, the search box -- lies over the page: clear
      # at the page's top, it grows solid as the page goes up under it)
      let barY0 = layoutY()
      var barArea = rect(content.x, barY0, content.w, max(barHWas, dp(58)))
      barOver(barArea):
        let gone = panelScrollOf(keptText(hash(nav.page) !& hash(curId), "tv:" & nav.page & curId))
        gradientFill(rect(ui.winX, 0, ui.w, barArea.y + barArea.h + dp(90)), withAlpha(color(72, 6, 18), 215),
                     withAlpha(color(72, 6, 18), 1))
        if gone > 0:
          let a = clamp(gone * 4, 1, 244)
          fill(barArea, withAlpha(mixColor(color(40, 5, 12), ui.theme.window, 0.55), a))
          gradientFill(rect(barArea.x, barArea.y + barArea.h, barArea.w, dp(12)), withAlpha(color(0, 0, 0), a div 2),
                       withAlpha(color(0, 0, 0), 1))
        if atRoot:
          # (a place's first page: its name large, its buttons round at the end)
          let hr = place(0, dp(58), fill = true)
          let hs = style(bold = true, size = 1.7)
          template headName: untyped = tr(RootTitles[tab])   # (a literal's: `tr` copies none)
          text(if manualRtl: hr.x + hr.w - dp(16) - textWidth(headName, hs) else: hr.x + dp(16),
               hr.y + (hr.h - lineHeight(hs)) div 2, headName, ui.theme.text, hs)
          let bstep = if manualRtl: -dp(46) else: dp(46)
          var bx = if manualRtl: hr.x + dp(34) else: hr.x + hr.w - dp(34)
          if headButton(idOf("hd:about"), bx, hr.y + hr.h div 2, nfInfo, "About Ramsa TV"): aboutOpen = true
          bx -= bstep
          if tab == 0 and profiles.len > 0:
            if headButton(idOf("hd:who"), bx, hr.y + hr.h div 2, nfUsers, "Profiles"): whoOpen = true
            bx -= bstep
          if tab == 0 and hasCur():
            if headButton(idOf("hd:refresh"), bx, hr.y + hr.h div 2, nfRefresh, "Refresh", busy = loading()) and
               not loading(): startLoad(fresh = true)
            bx -= bstep
          if tab == 1:
            if headButton(idOf("hd:view"), bx, hr.y + hr.h div 2, if optGrid: nfList else: nfTh,
                          if optGrid: "Rows" else: "Posters"):
              optGrid = not optGrid
              markDirty()
          if tab != 0 and canInput() and backPressed():
            cancelClose()                    # (the phone's Back at another place: Home)
            setTab(0)
        else:
          let pick = navBar(pageTitle(), back = if nav.pages.len == 2: tr(RootTitles[tab]) else: "Back",
                            action = if page == "recent": "Clear"
                                     elif searchable(page) and not page.startsWith("groups:") and page != "guidegrid":
                                       (if optGrid: "Rows" else: "Posters")
                                     else: "")
          if pick == npBack: nav.pop()
          elif pick == npAction and page == "recent": clearAsk = true
          elif pick == npAction:
            optGrid = not optGrid
            markDirty()
        if ((page == "home" and hasCur()) or page == "browse" or (not atRoot and searchable(page))):
          let g = ui.m.gap
          ui.m.gap = 0
          space(-g)
          if page == "home": searchBar(words, "Channels, films, groups")
          else: searchBar(filter, keptText(hash(nav.page) !& hash(curId), "Search in " & pageTitle()))
          ui.m.gap = g
        barArea.h = layoutY() - barY0
        barHWas = barArea.h
      pageView(nav):
        beginPanel(-1, keptText(hash(nav.page) !& hash(curId), "tv:" & nav.page & curId), plain = true)
        if benchScroll > 0: panelScrollTo(benchScroll)
        pageScroll = panelScrollY()
        if page == "home" and pullRefresh(loading()): startLoad(fresh = true)
        let margin = if isCompact(): dp(10) else: max(dp(24), (layoutWidth() - dp(920)) div 2)
        let (fx, _) = layoutOrigin()
        pushFrame(rect(fx + margin, layoutY() + dp(6), layoutWidth() - 2 * margin, 0))
        pageBody()
        discard place(0, popFrame() + dp(16) + (if compact: barH + dp(18) else: 0))
        endPanel()
      discard popFrame()
      if compact:
        if showBar:
          let bw = min(w0 - dp(24), dp(420))
          tabBar(rect(x0 + (w0 - bw) div 2, ui.bottom - barH - dp(8), bw, barH), vertical = false)
      else: tabBar(rect(x0, ui.barY, railW, ui.bottom - ui.barY), vertical = true)
    openingMark()
  block:
    let pt = profBegin("ramsa: sheets")
    sheets()
    profEnd("ramsa: sheets", pt)
  # (2.5.5: the settings written when no page is moving -- a file written on the drawing thread;
  # ten seconds at most)
  if dirty and ui.now - savedAt > 1500:
    if pageMoving() and ui.now - savedAt < 12_000: discard      # (the kit's own: no page moving)
    else:
      let pt = profBegin("ramsa: settings saved")
      saveLater()
      profEnd("ramsa: settings saved", pt)
  if closeRequested() and dirty: save()

proc main() =
  loadProfiles()
  load()
  appNavBars = true
  webPageBase = "https://net.foxoman.ramsatv/"
  setUiFont(ufSystem)                    # (the device's own font; Appearance chooses another)
  uiLook = lookHarmony                   # (the app's one look: Cinema -- black, one red -- in the kit's Harmony)
  ui.theme = TvCinema
  openApp("Ramsa TV", 980, 680, id = AppKey, icon = IconPng, look = AppKey & "-2.9", version = TvVersion)
  applyColors()
  if float(pxScale) >= 2.0: posterW = 240    # (a sharp screen: posters kept a little larger)
  # (the device short of memory, or the app sent to the background: what can be had again goes)
  onMemoryPressure(proc (level: MemoryPressure) =
    if level == mpCritical: picMade.clear()      # (the kit lets its own pictures go by itself)
    if level == mpCritical and plOpen and chans.len > 20_000 and not loading() and
       (plAt < plList.len and plList[plAt].kind != ckLive):
      # (1.5: a film playing and the device out of memory: the whole list goes -- tens of
      # megabytes -- and is read again when the player closes)
      listDropped = true
      setChannels(@[])
      loadSnap()
      trimHeap()
    if words.strip.len == 0:
      others = @[]
      othersFor = "\x01")
  # (2.7: the GPU first, the kit's own order -- Vulkan, then OpenGL, then the CPU -- and its own
  # guard for an API that does not start (0.99.7). Settings can ask for OpenGL or the CPU.)
  try:
    removeFile(dataDir(AppKey) / "draw-trying")
    removeFile(dataDir(AppKey) / "vulkan-trying")
  except CatchableError: discard
  case clamp(optGpu, 0, 2)
  of 1: setGpuApis([gaGl])
  of 2: setGpuMode(gmCpu)
  else: discard
  block:
    # (2.9: the kit keeps what it fetches in Android's cache folder of the app itself, 0.99.16;
    # what 2.8.1 to 2.8.3 kept in the app's own folder goes)
    let old = dataDir(AppKey) / "pictures"
    if dirExists(old):
      discard job(proc (): int {.gcsafe.} =
        try: removeDir(old)
        except CatchableError: discard
        0)
  moreDeviceFacts = proc (): seq[(string, string)] =
    @[("Player", (if optExo: "the kit's stream player" else: "the system's")), ("Channels", $rawCount),
      ("Asked in Settings", ["GPU first", "OpenGL", "Processor"][clamp(optGpu, 0, 2)])]
  frameReportNotes = proc (): string = appNotes()
  startFrameReport()                     # (2.7: the kit's own count of each frame's work, for the report)
  if optArabic: applyLanguage()
  # (a desktop's measure, for the developer: RAMSA_BENCH=300 draws that many frames once the page
  # has had three seconds to settle, and says a frame's time on the processor and -- built with
  # -d:nimAllocStats -- its allocations)
  let benchN = try: parseInt(getEnv("RAMSA_BENCH")) except ValueError: 0
  if existsEnv("RAMSA_MOVES"): scrollMovesAlways = true
  var benchAt = -1
  var benchT = 0.0
  var benchA: AllocStats
  let benchStart = epochTime()
  while beginFrame():
    if stoppedFrame():
      endFrame()
      continue
    let t0 = cpuTime()
    if benchN > 0 and benchAt >= 0 and existsEnv("RAMSA_SCROLL"): benchScroll = 1 + (benchAt * 14) mod 1400
    captionBar()
    tvView()
    endFrame()
    appFrameDone()
    if benchN > 0:
      if benchAt < 0:
        if epochTime() - benchStart > 3.0:
          benchAt = 0
          benchA = getAllocStats()
      else:
        benchT += cpuTime() - t0
        inc benchAt
        if benchAt >= benchN:
          let ds = $(getAllocStats() - benchA)       # ("(allocCount: n, deallocCount: m)": its fields are private)
          let at = ds.find("allocCount: ") + 12
          let n = try: parseInt(ds[at ..< ds.find(',', at)]) except ValueError: 0
          echo "BENCH frames=", benchN, " ms/frame=", formatFloat(benchT * 1000 / float(benchN), ffDecimal, 3),
               " allocs/frame=", formatFloat(float(n) / float(benchN), ffDecimal, 1), " moves=", scrollMoves
          break
      ui.redraw = true
      wakeIn(0)
  if dirty: save()
  closeApp()

main()
