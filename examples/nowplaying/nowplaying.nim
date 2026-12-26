## Now Playing -- what any app on the device is playing (music or a video),
## as a pill of glass that floats over the other apps: a record that turns,
## the track, a slider, the buttons, the artwork. Made with Retro Nim UI.
##
## The kit does the work: its glass material is the body, its own buttons,
## slider and segmented choices are the controls (styled, and in the
## artwork's colour), its floating window is the window, its eased values
## move the drawer. The app's own are the record and the artwork
## (player.nim) and what plays (media.nim, glue/).
##
##   nim c -r -d:release -d:useMalloc nowplaying.nim     a desktop, with a made-up player
##   sh build.sh apk                                      build/NowPlaying.apk
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, times, strutils, tables, math, hashes, locks]
import retroui
import retroui/[floating, native, nerdicons, motion, offframe, switches]
import media, player, online
import retroui/wallpaper

const
  Version = "2.12.2"
  AppIcon = staticRead("icon.png")
  # the pill, in design pixels at its Medium size (everything in it is the kit's, and
  # grows and shrinks with the kit's own scale: `setUiScale`)
  PillW = 548
  PillH = 168
  Scales = [76, 100, 124, 150]         # Small, Medium, Large, XL: percent
  DrawerGap = 8                        # between the pill and its drawer
  DrawerPad = 14
  Blurs = [0, 18, 34]           # how far the system blurs behind each glass, design pixels
  Edge = 14                     # room round the floating player: its shadow's
  SleepMins = [0, 15, 30, 60]
  # the card (the other style): small, and tall when its cover is pressed
  CardW = 380
  CardH = 148
  CardTall = 500
  CardRound = 28

var
  now: NowPlaying
  lastRead = 0.0
  pl = Player(accent: DefaultAccent, fade: 1.0)
  shownArt = "\0"
  artSeen = false               # an artwork was shown before (the next one comes in moving)
  artHash: Hash                 # the picture shown, to tell a new one from the same again
  artAsked = false              # ... one was taken to be made
  bigFor = "\0"                 # the track whose large cover was asked for on the web
  bigHas = "\0"                 # ... and came: the session's smaller one is not taken over it
  artSince = 0.0                # when the track changed
  artGot = true                 # its own picture came since (not the last track's again)
  artPending = false            # a picture is asked for, its answer not here yet
  artNextAt = 0.0               # when it is asked for again (0: no more)
  artAskedAt = 0.0
  shownIcon = "\0"
  shownExtras = "\0"
  extraRaw: seq[Bitmap]         # the playing app's own buttons' pictures, as they came
  extraPics: seq[Bitmap]        # ... in the ink's colour
  themeSel = 0                  # 0: as the system, 1: light, 2: dark
  sizeSel = 1
  glassSel = 0                  # 0: solid, 1: clear glass, 2: clearer
  styleSel = 1                  # 0: the record (a pill), 1: the card
  tall = false                  # the card is open: its cover large
  page = 0                      # the tall card's top: 0 the cover, 1 the lyrics, 2 the artist
  onlineSel = 0                 # 1: lyrics and the artist's songs are looked up on the web
  lyr: Lyrics                   # the lyrics of the track that plays, as they came
  lyrKey = "\0"                 # ... the track they were asked for
  lyrWait = false
  lyrRows: seq[seq[string]]     # each line as the rows it takes in the card
  lyrRowsFor = ""
  who: Artist                   # the artist's songs
  whoKey = "\0"
  whoWait = false
  whoPics: seq[Bitmap]
  tapArmed = false              # a press beside the controls, that may be a tap
  tapPlace = (x: 0, y: 0)
  wallSharp: Bitmap             # the wallpaper as it is (the glass's lip bends it)
  motionSel = 1                 # 1: the cover and the record move while it plays
  remainSel = 0                 # 1: the slider's right end says what is left, not the length
  sleepSel = 0                  # pause after: 0 never, else SleepMins[sleepSel] minutes
  sleepAt = 0.0
  lyrSpots: seq[tuple[y0, y1, ms: int]]    # where each timed line is drawn (a tap goes there)
  drawerOpen = false
  drawerUsed = 286              # how high the drawer's rows were, the last time drawn
  sysDark = false
  sysDarkAt = -10.0
  lookDark = -1                 # the kit's colours now: 0 light, 1 dark (-1: not set yet)
  seekTo = -1                   # the slider was moved to here: sent when it is let go
  sliderAt = 0
  volUntil = 0.0                # the slider is the volume until then
  frameAt = 0.0
  blurCan = false               # the system blurs behind the floating window (Android 12 on)
  blurSent = ""
  wall: Bitmap                  # the home screen's wallpaper, blurred (the kit's)
  wallAt = 0.0
  wallTries = 0                 # asked for again while there is none (the permission's answer)
  place: tuple[x, y, screenW, screenH: int]    # the floating window on the screen
  joined = false                # the pill and its drawer one pane: the window's own shape
  sizeSent = ""
  floatAt = 0.0
  mayFloat = true
  lit = true                    # the screen is on
  settings: Settings

proc keep() =
  settings["theme"] = $themeSel
  settings["size"] = $sizeSel
  settings["glass"] = $glassSel
  settings["style"] = $styleSel
  settings["online"] = $onlineSel
  settings["motion"] = $motionSel
  settings["remain"] = $remainSel
  settings["tall"] = $ord(tall)
  saveSettings("nowplaying", settings)

proc dark(): bool =
  case themeSel
  of 1: false
  of 2: true
  else: sysDark

proc pictureOf(data: string; isFile: bool; most: int): Bitmap =
  ## A picture of the session's: a file's bytes (the kit's decoder), or the made-up player's file.
  if data.len == 0: nil
  elif isFile: loadPicture(data, most, most)
  else: pictureFromBytes(data, most, most)

type ArtSet = object
  ## A track's pictures as the player draws them, made off the frame from the artwork: the
  ## frame that shows a new cover only takes them (decoding, cutting and blurring it there
  ## held that frame, and the touch in it, for a tenth of a second on a tablet).
  key: string
  accent: Color
  art, square, cover, blur, poster: Bitmap

var
  artLock: Lock
  artMade: seq[ArtSet]          # guarded by artLock: what was made, for the frame to take
initLock(artLock)

proc makeArt(key, data: string; isFile: bool) =
  ## The pictures of an artwork (a file's bytes, or the made-up player's file) made on the
  ## kit's worker; `artMade` has them then.
  offFrame("now playing: a cover's pictures", proc () =
    {.cast(gcsafe).}:
      var s = ArtSet(key: key)
      # (as large as a tablet shows them, no larger than the artwork is: the tall card's cover
      # is 380 design pixels wide -- 760 of a tablet's; 256 across were soft there)
      let whole = pictureOf(data, isFile, 1024)
      s.accent = accentOf(whole)
      s.art = cutRound(whole, 256)             # (the record's label and the round artwork)
      if whole != nil:
        let side = clamp(min(whole.w, whole.h), 64, 640)
        s.square = squareOf(whole, side)
        s.cover = roundedOf(squareOf(whole, min(side, 512)), 0.15)
        s.blur = if s.square != nil: blurredPicture(squareOf(whole, 256), 24) else: nil
        s.poster = posterOf(s.square, s.blur, side, side * CardTall div CardW)
      withLock artLock: artMade.add move(s))

var
  track: string                                        # what plays, as one name ...
  trackFor: tuple[pkg, artist, title: string]          # ... made for these

proc refresh(t: float) =
  ## What plays, read again twice a second (and soon after a command); its pictures asked
  ## off the frame when they may have changed, shown when they come.
  var made: seq[ArtSet]
  withLock artLock: swap(made, artMade)
  for s in made.mitems:
    if s.key != shownArt: continue             # (another track since: its own are on their way)
    pl.prevArt = pl.art
    pl.prevCover = pl.cover
    pl.prevBlur = pl.blur
    pl.prevPoster = pl.poster
    pl.fade = if artSeen: 0.0 else: 1.0
    artSeen = true
    pl.accent = s.accent
    pl.art = move s.art
    pl.square = move s.square
    pl.cover = move s.cover
    pl.blur = move s.blur
    pl.poster = move s.poster
  # a large cover from the web (lookups on): taken for the track it was asked for
  # (its name made when what plays changes, not every frame)
  if trackFor != (now.pkg, now.artist, now.title):
    trackFor = (now.pkg, now.artist, now.title)
    track = now.pkg & "\x1f" & now.artist & "\x1f" & now.title
  for c in takeCovers():
    if c.key == track and c.art.len > 0 and now.has:
      bigHas = track
      artGot = true
      artNextAt = 0
      makeArt(shownArt, c.art, false)
  if onlineSel == 1 and now.has and now.pkg != "demo" and track != bigFor and now.title.len > 0:
    bigFor = track
    askCover(track, now.artist, now.title)
  for p in takePictures():
    if p.key == shownArt:
      # (a player gives a new track's title first and its picture a moment later -- or the
      # last track's until then: the picture is asked for again, below; one that is none
      # yet waits for the last asking, the same one again changes nothing)
      let h = hash(p.art)
      artPending = false
      let since = epochTime() - artSince
      if (p.art.len == 0 and since < 6) or (h == artHash and artAsked) or bigHas == track:
        # (not yet: again in a moment -- often at first, then each second; a picture that
        # came and stays the same: done)
        # (a session that says when its picture changes -- `artStamp`, in the key -- is asked
        # then; a look again each second besides, as a net; one that says nothing: often)
        artNextAt = if artGot or since > 14: 0.0
                    elif now.sess.artStamp != 0: epochTime() + 1.0
                    else: epochTime() + (if since < 4: 0.3 else: 1.0)
        continue
      artHash = h
      artAsked = true
      artGot = true
      artNextAt = epochTime() + 2.5            # (once more: some players send a better one after)
      makeArt(p.key, p.art, p.files)
    elif p.key == shownIcon:
      pl.appIcon = cutRound(pictureOf(p.appIcon, p.files, 256), 64)
      extraRaw.setLen 0
      for e in p.extras: extraRaw.add pictureOf(e, p.files, 48)
      shownExtras = "\0"
  if t - lastRead >= 0.5:
    lastRead = t
    now = readNowPlaying()
    if onAndroid() and not floatingWindow(): mayFloat = canFloat()
    let art = now.artKey != shownArt
    let icons = now.iconKey != shownIcon
    if art or icons:
      shownArt = now.artKey
      shownIcon = now.iconKey
      if art:
        artSince = t
        artGot = false
        artPending = now.has
        artAskedAt = t
        artNextAt = 0
      if now.has: askPictures(now, art, icons)
  if artPending and t - artAskedAt > 10: artPending = false     # (no answer came: let go)
  if now.has and not artPending and artNextAt > 0 and t >= artNextAt:
    artPending = true
    artAskedAt = t
    artNextAt = 0
    askPictures(now, true, false)
  # the web's: taken when they come; asked for when their page is open and the track is another
  for l in takeLyrics():
    if l.key == lyrKey:
      lyr = l
      lyrWait = false
      lyrRowsFor = ""
  for a in takeArtists():
    if a.key == whoKey:
      who = a
      whoWait = false
      whoPics.setLen 0
      for s in a.songs: whoPics.add (if s.art.len > 0: pictureFromBytes(s.art, 96, 96) else: nil)
  if onlineSel == 1 and tall and styleSel == 1 and now.has:
    if page == 1:
      let k = now.pkg & "\x1f" & now.artist & "\x1f" & now.title
      if k != lyrKey:
        lyrKey = k
        lyr = Lyrics()
        lyrRowsFor = ""
        if now.pkg == "demo":
          lyr = Lyrics(key: k, found: true, timed: true)
          for i, s in ["The harbour lights are low tonight", "and every ferry knows its way",
                       "", "I counted them from the old sea wall", "one for each thing I meant to say",
                       "Slow water, carry me over", "slow water, carry me home",
                       "The night ferries never hurry", "and neither, tonight, do I"]:
            lyr.lines.add LyricLine(ms: 30_000 + i * 4500, text: s)
        else:
          lyrWait = true
          askLyrics(k, now.artist, now.title, now.durMs)
    elif page == 2:
      let k = whoAndWhat(now.artist, now.title).artist.toLowerAscii
      if k != whoKey:
        whoKey = k
        who = Artist()
        whoPics.setLen 0
        if now.pkg == "demo":
          who = Artist(key: k, found: true, name: now.artist, genre: "Indie Pop")
          for s in [("Harbour Lights", "Slow Water", "2024"), ("Night Crossing", "Slow Water", "2024"),
                    ("Salt and Neon", "Salt and Neon - Single", "2023"), ("Low Tide", "First Light", "2021")]:
            who.songs.add Song(title: s[0], album: s[1], year: s[2])
        else:
          whoWait = true
          askArtist(k, now.artist, now.title)
  let key = $dark()
  if key != shownExtras:
    # the playing app's own buttons: its icons, in the ink's colour
    shownExtras = key
    extraPics.setLen 0
    let ink = if dark(): color(228, 228, 232) else: color(58, 58, 62)
    for raw in extraRaw:
      var b: Bitmap = nil
      if raw != nil and raw.w > 0:
        b = newBitmap(raw.w, raw.h)
        for i in 0 ..< raw.px.len:
          b.px[i] = (raw.px[i] and 0xff000000'u32) or (uint32(ink.r) shl 16) or
                    (uint32(ink.g) shl 8) or uint32(ink.b)
        b.opaque = false
        b.changed()
      extraPics.add b

proc soon() = lastRead = epochTime() - 0.3      # (read again in a moment: the command's result)

proc addClock(dst: var string; ms: int) =
  ## (a time as "m:ss" or "h:mm:ss", added to `dst`: no string made)
  let s = max(0, ms) div 1000
  if s >= 3600:
    dst.addInt s div 3600
    dst.add ':'
    if s mod 3600 div 60 < 10: dst.add '0'
    dst.addInt s mod 3600 div 60
  else: dst.addInt s div 60
  dst.add ':'
  if s mod 60 < 10: dst.add '0'
  dst.addInt s mod 60

proc winDp(units: int): int =
  ## Units of the kit's (at its scale now) as the floating window's design pixels.
  units * 1000 div max(1, dp(1000)) * uiScale() div 100

proc winPx(d: int): int =
  ## The floating window's design pixels as pixels of the kit's (whatever its scale now).
  d * dp(1000) div 1000 * 100 div max(1, uiScale())

# ---- the pill --------------------------------------------------------------------------------

proc quiet(): Color =
  ## The small words' colour: muted on the solid pane; nearer the text's own on see-through
  ## glass, where what is behind may be any colour.
  if glassSel == 0: materialMuted()
  else: mixColor(ui.theme.text, glassRecipe().body, 0.15)

proc frosted(): bool =
  ## Glass with the wallpaper to show: the blurred wallpaper behind the pane (Clear: less of
  ## it than Clearer).
  glassSel >= 1 and wall != nil and not joined

proc pane(r: Rect; radius: float; lip = false) =
  ## A pane of the player's glass: the kit's material; the see-through ones over the wallpaper,
  ## blurred, where there is one to show (the home screen behind a floating window) -- the
  ## screen's picture as big as the screen, from the window's top left, in the pane's corners.
  if frosted() and place.screenW > 0:
    let s = max(1, pxScale)
    let (c, sq) = glassCorner(r, radius)
    beginMask(r, c, sq)
    drawBitmap(rect(-place.x div s, -place.y div s, place.screenW div s, place.screenH div s), wall)
    endMask()
    glassMaterial(r, radius = radius, accent = pl.accent, show = gsTint,
                  shows = if dark(): (if glassSel == 1: 0.3 else: 0.52)
                          else: (if glassSel == 1: 0.24 else: 0.44))
    if lip and wallSharp != nil:
      # the glass's lip, along its lower edge: what is behind seen larger through it, as a
      # thick edge of glass bends it, a line of light above
      let lh = dp(11)
      let lr = rect(r.x, r.y + r.h - lh, r.w, lh)
      const Mag = 1.9
      let cx = float(lr.x) + float(lr.w) / 2
      let cy = float(lr.y) + float(lr.h) / 2
      let bx = float(-place.x div s)
      let by = float(-place.y div s)
      beginMask(r, c, sq)
      pushClip(lr)
      drawBitmap(rect(int(cx + (bx - cx) * Mag), int(cy + (by - cy) * Mag),
                      int(float(place.screenW div s) * Mag), int(float(place.screenH div s) * Mag)),
                 wallSharp)
      fill(lr, Color(r: 255, g: 255, b: 255, a: (if dark(): 22 else: 60)))
      fill(rect(lr.x, lr.y, lr.w, 1), Color(r: 255, g: 255, b: 255, a: 110))
      popClip()
      endMask()
  else:
    glassMaterial(r, radius = radius, accent = pl.accent,
                  show = [gsSolid, gsClear, gsFrosted][clamp(glassSel, 0, 2)])

proc show(): GlassShow = [gsSolid, gsClear, gsFrosted][clamp(glassSel, 0, 2)]

proc flat(): ControlStyle =
  ## The small buttons on the glass: no face until held, the ink alone.
  let ink = if dark(): color(228, 228, 232) else: color(58, 58, 62)
  ControlStyle(face: paint(Color(r: ink.r, g: ink.g, b: ink.b, a: 1)),
               hover: paint(Color(r: ink.r, g: ink.g, b: ink.b, a: 26)),
               pressed: paint(Color(r: pl.accent.r, g: pl.accent.g, b: pl.accent.b, a: 90)),
               ink: ink, radius: 999)

proc main(): ControlStyle =
  ## The play button: a disc in the artwork's colour.
  let pale = lumaOfColor(pl.accent) > 170
  ControlStyle(face: paint(mixColor(pl.accent, color(255, 255, 255), 0.18), pl.accent),
               pressed: paint(mixColor(pl.accent, color(0, 0, 0), 0.2)),
               ink: if pale: color(38, 38, 42) else: color(255, 255, 255),
               radius: 999, shadow: 4)

proc glassButton(onCover = false): ControlStyle =
  ## The card's buttons: each a small pane of glass -- a see-through face lighter at its top, a
  ## hairline of light round it; held, the artwork's colour in it. `onCover`: smoked glass, for
  ## the ones on the cover itself (which is of any colour, whatever the look).
  let w = color(255, 255, 255)
  if onCover:
    let k = color(10, 10, 14)
    return ControlStyle(face: paint(withAlpha(k, 96), withAlpha(k, 132)),
                        hover: paint(withAlpha(k, 130), withAlpha(k, 160)),
                        pressed: paint(withAlpha(pl.accent, 170)),
                        selected: paint(withAlpha(mixColor(pl.accent, w, 0.25), 225), withAlpha(pl.accent, 190)),
                        ink: w, selectedInk: (if lumaOfColor(pl.accent) > 150: color(30, 30, 36) else: w),
                        border: withAlpha(w, 96), radius: 999, shadow: 2)
  let d = dark()
  let ink = if d: color(244, 244, 248) else: color(34, 34, 40)
  ControlStyle(face: paint(withAlpha(w, if d: 50 else: 170), withAlpha(w, if d: 16 else: 96)),
               hover: paint(withAlpha(w, if d: 78 else: 210), withAlpha(w, if d: 34 else: 140)),
               pressed: paint(withAlpha(pl.accent, 150)),
               selected: paint(withAlpha(mixColor(pl.accent, w, 0.25), 210), withAlpha(pl.accent, 170)),
               ink: ink, selectedInk: (if lumaOfColor(pl.accent) > 150: color(30, 30, 36) else: w),
               border: withAlpha(w, if d: 64 else: 220), radius: 999, shadow: 2)

proc glassPlay(): ControlStyle =
  ## The card's play button: glass in the artwork's colour, a brighter line of light round it.
  let w = color(255, 255, 255)
  let pale = lumaOfColor(pl.accent) > 150
  ControlStyle(face: paint(withAlpha(mixColor(pl.accent, w, 0.42), 226), withAlpha(pl.accent, 176)),
               hover: paint(withAlpha(mixColor(pl.accent, w, 0.55), 236), withAlpha(pl.accent, 196)),
               pressed: paint(withAlpha(mixColor(pl.accent, color(0, 0, 0), 0.18), 220)),
               ink: (if pale: color(30, 30, 36) else: w),
               border: withAlpha(w, 150), radius: 999, shadow: 6)

proc slideRow(r: Rect; t: float): bool =
  ## (The kit's own slider, unstyled: the Glass look's knob is a drop of glass that swells
  ## and bends what is under it while it is held -- a style of the app's own took that away.)
  ## The slider in `r`: the place in the track -- or, after the speaker is pressed, the volume
  ## (true then).
  result = t < volUntil and now.volMax > 0
  pushFrame(rect(r.x, r.y, r.w, 0))
  if result:
    var v = now.vol
    if slider(v, 0, now.volMax, ticks = 0):
      now.vol = v
      mediaCommand(now, "vol", v)
      volUntil = t + 3
  else:
    let live = now.has and now.durMs > 0 and now.canSeek
    if seekTo < 0: sliderAt = positionNow(now)
    if slider(sliderAt, 0, max(1, now.durMs), ticks = 0, enabled = live): seekTo = sliderAt
    if seekTo >= 0 and ui.active == 0:
      # (let go: there)
      mediaCommand(now, "seek", seekTo)
      now.posMs = seekTo
      now.at = epochTime()
      seekTo = -1
      soon()
  discard popFrame()

var timeL, timeR: string      # (the slider's two ends, written in place: 0.99.39, a frame at rest
                              # made eight strings -- CI's tools/restallocs.sh, a desktop with D-Bus)

proc timesNow(volMode: bool) =
  ## What stands at the slider's two ends: `timeL` and `timeR`.
  timeL.setLen 0
  timeR.setLen 0
  if volMode: timeL.add "VOLUME"
  elif now.has: timeL.addClock(if seekTo >= 0: seekTo else: positionNow(now))
  else: timeL.add "-:--"
  if volMode:
    timeR.addInt now.vol * 100 div max(1, now.volMax)
    timeR.add '%'
  elif now.has and now.durMs > 0 and remainSel == 1:
    timeR.add '-'
    timeR.addClock(now.durMs - (if seekTo >= 0: seekTo else: positionNow(now)))
  elif now.has and now.durMs > 0: timeR.addClock(now.durMs)
  elif now.has: timeR.add "LIVE"
  else: timeR.add "-:--"

proc rightTime(xRight, y: int; s: string; c: Color; st: TextStyle) =
  ## The time at the slider's right end, pressed: the track's length, or what is left of it.
  let w = textWidth(s, st)
  let r = rect(xRight - w - dp(6), y - dp(6), w + dp(12), lineHeight(st) + dp(12))
  text(xRight - w, y, s, c, st)
  if now.has and now.durMs > 0 and
     control(idOf("np:time"), r, arButton, "Length or time left").clicked:
    remainSel = 1 - remainSel
    keep()

proc ownButtonsAt(cx, cy: int; glass = false) =
  ## The playing app's own buttons (a like, a shuffle), in a row about (cx, cy).
  let n = min(extraPics.len, now.extras.len)
  for i in 0 ..< n:
    # (a control of the app's own, with the kit's hands: `control`)
    let side = dp(24)
    let ex = cx + int((float(i) - float(n - 1) / 2) * float(dp(30))) - side div 2
    let er = rect(ex, cy - side div 2, side, side)
    let hit = control(idOf("np:extra" & $i), er, arButton, now.extras[i].name)
    if glass:
      # (the card's: each on a small pane of glass, as its other buttons are)
      let w = color(255, 255, 255)
      let c = (float(er.x) + float(side) / 2, float(er.y) + float(side) / 2)
      disc(c[0], c[1], float(side) / 2 + float(dp(2)),
           (if hit.down: withAlpha(pl.accent, 150) else: withAlpha(w, if dark(): (if hit.hover: 70 else: 40) else: 170)))
      ring(c[0], c[1], float(side) / 2 + float(dp(2)), 1.0, withAlpha(w, if dark(): 64 else: 220))
    elif hit.down or hit.hover:
      disc(float(er.x) + float(side) / 2, float(er.y) + float(side) / 2, float(side) / 2,
           Color(r: pl.accent.r, g: pl.accent.g, b: pl.accent.b, a: (if hit.down: 90 else: 40)))
    if extraPics[i] != nil: drawBitmap(inset(er, dp(3)), extraPics[i])
    if hit.focused: focusDots(er)
    if hit.clicked:
      mediaExtra(now, now.extras[i].id)
      soon()

proc pressPlay() =
  now.posMs = positionNow(now)
  now.at = epochTime()
  now.playing = not now.playing
  mediaCommand(now, "toggle")
  soon()

proc titleNow(): string =
  if not now.access: "Notification access needed"
  elif not now.has: "Nothing is playing"
  elif now.title.len > 0: now.title
  else: "Unknown title"

proc byNow(): string =
  if not now.access: "Open the app to allow it"
  elif not now.has: "Start music or a video"
  elif now.artist.len > 0: now.artist
  elif now.album.len > 0: now.album
  else: now.app

proc drawPill(x0, y0: int; t: float; floating: bool; body = true) =
  ## The player at (x0, y0): the glass, the record and the artwork, and on it the kit's
  ## own controls.
  let w = dp(PillW)
  let h = dp(PillH)
  let ink = if dark(): color(243, 243, 245) else: color(38, 38, 42)
  if body:
    pane(rect(x0, y0, w, h), float(h) / 2, lip = true)
  let rr = float(h) / 2
  pl.drawRecord(float(x0) + rr, float(y0) + rr, rr - float(dp(13)), dark())
  pl.drawArtwork(float(x0 + w) - rr, float(y0) + rr, rr - float(dp(24)), dark())
  # (the artwork opens the app that plays)
  let artR = rect(x0 + w - h + dp(24), y0 + dp(24), h - dp(48), h - dp(48))
  if now.has and control(idOf("np:art"), artR, arButton, "Open " & now.app).clicked:
    mediaCommand(now, "open")

  let mx = x0 + h + dp(4)
  let mw = w - 2 * h - dp(8)
  onMaterial(pl.accent):
    # the title: one too long for its room goes by
    let title = titleNow()
    let st = style(bold = true, size = 1.25)
    let room = mw - (if floating: dp(26) else: 0)
    # (the kit's own gliding line: it asks for its frames only while it moves and is seen)
    marqueeText(rect(mx, y0 + dp(14), room, lineHeight(st)), title, ink, st, key = "np:title", fade = 16)
    if floating:
      styled(buttonStyle, flat()):
        if buttonAt("close", rect(mx + mw - dp(24), y0 + dp(10), dp(26), dp(26)), nfTimes): quitApp()
    # the artist: an instrument's label (small capitals of the fixed-width font, muted)
    let small = style(mono = true, bold = true)
    # (in capitals, made when what it says changed: not each frame)
    var line2 {.global.}: string
    var line2Of {.global.}: Hash
    let lk = hash(now.access) !& hash(now.has) !& hash(now.artist) !& hash(now.album) !& hash(now.app)
    if lk != line2Of or line2.len == 0:
      line2Of = lk
      line2 = byNow().toUpperAscii
    pushClip(rect(mx, y0 + dp(40), mw, lineHeight(small)))
    text(mx, y0 + dp(40), line2, quiet(), small)
    popClip()

    let volMode = slideRow(rect(mx, y0 + dp(60), mw, 0), t)

    # the times, and between them the playing app's own buttons (a like, a shuffle)
    let ly = y0 + dp(92)
    timesNow(volMode)
    text(mx, ly, timeL, quiet(), small)
    rightTime(mx + mw, ly, timeR, quiet(), small)
    ownButtonsAt(mx + mw div 2, ly + lineHeight(small) div 2)

    # the buttons: the kit's own, their faces the app's style
    let glyphs = style(size = 1.25)
    styled(buttonStyle, flat()):
      let bs = dp(38)
      let by = y0 + h - dp(12) - bs
      let step = (mw - bs) div 4
      if buttonAt("vol", rect(mx, by, bs, bs),
                  (if now.volMax > 0 and now.vol == 0: nfVolumeOff else: nfVolumeUp), glyphs,
                  enabled = now.has and now.volMax > 0):
        volUntil = if volMode: 0.0 else: t + 3
      if buttonAt("prev", rect(mx + step, by, bs, bs), nfStepBackward, glyphs, enabled = now.has):
        mediaCommand(now, "prev")
        soon()
      if buttonAt("next", rect(mx + 3 * step, by, bs, bs), nfStepForward, glyphs, enabled = now.has):
        mediaCommand(now, "next")
        soon()
      if buttonAt("gear", rect(mx + 4 * step, by, bs, bs), nfCog, glyphs, down = drawerOpen):
        drawerOpen = not drawerOpen
    styled(buttonStyle, main()):
      let bs = dp(48)
      let by = y0 + h - dp(7) - bs
      if buttonAt("play", rect(mx + (mw - bs) div 2, by, bs, bs),
                  (if now.playing: nfPause else: nfPlay), style(size = 1.4), enabled = now.has):
        pressPlay()

# ---- the card --------------------------------------------------------------------------------

proc veil(a: float): Color =
  ## What lies over the artwork so the words on it read: the look's own shade, `a` of it.
  let v = uint8(clamp(int(a * 255), 1, 254))
  if dark(): Color(r: 12, g: 12, b: 16, a: v) else: Color(r: 250, g: 250, b: 252, a: v)

proc tapIn(r: Rect): bool =
  ## A tap in `r` beside the controls -- not a press that moved the window: there the player
  ## is held to move it (the kit's floating window gives the app such a tap).
  if floatingWindow(): return floatingTap(r)     # (the kit's own: a drag never is one)
  let inside = ui.mx >= r.x and ui.mx < r.x + r.w and ui.my >= r.y and ui.my < r.y + r.h
  if ui.pressed and inside and ui.active == 0:
    tapArmed = true
    let p = floatingPlace()
    tapPlace = (p.x, p.y)
  if ui.released:
    if tapArmed and inside:
      let p = floatingPlace()
      result = abs(p.x - tapPlace.x) + abs(p.y - tapPlace.y) < 6
    tapArmed = false

proc askOnline(area: Rect; what: string) =
  ## Before anything is looked up: what is sent, and where -- the user's to turn on.
  pushFrame(area)
  paragraph what & " are looked up on the web: the track's title and artist are sent to " &
            "lrclib.net (lyrics) and to Apple's iTunes Search (songs). Nothing else."
  space(dp(6))
  row:
    if button("Turn on"):
      onlineSel = 1
      keep()
    spring()
  discard popFrame()

proc note(area: Rect; s: string; c: Color) =
  let st = style(size = 1.05)
  text(area.x + (area.w - textWidth(s, st)) div 2, area.y + area.h div 2 - lineHeight(st), s, c, st)

proc drawLyrics(area: Rect; ink, soft: Color) =
  ## The lyrics in `area`: the line sung now in the middle, larger; the others round it.
  if onlineSel == 0:
    askOnline(area, "Lyrics")
    return
  if not now.has: (note(area, "Nothing is playing", soft); return)
  if lyrWait: (note(area, "Looking for the lyrics...", soft); return)
  if not lyr.found:
    note(area, (if lyr.error.len > 0: lyr.error else: "No lyrics found for this track"), soft)
    return
  let st = style(bold = true, size = 1.2)
  let lh = lineHeight(st)
  let gap = dp(10)
  let rowsKey = lyr.key & ":" & $area.w & ":" & $lh
  if rowsKey != lyrRowsFor:
    # (each line as the rows it takes here, made when the lyrics or the card's size changed)
    lyrRowsFor = rowsKey
    lyrRows.setLen 0
    for ln in lyr.lines:
      var rows = if ln.text.len > 0: wrapLines(ln.text, area.w, st) else: @["♪"]
      if rows.len == 0: rows = @[""]
      lyrRows.add rows
  # where each line begins, and the one sung now
  let pos = positionNow(now) + 200
  var cur = lineAt(lyr, pos)
  if not lyr.timed and now.durMs > 0:
    cur = clamp(pos * lyr.lines.len div now.durMs, 0, lyr.lines.len - 1)
  var tops = newSeq[int](lyrRows.len + 1)
  for i, rows in lyrRows: tops[i + 1] = tops[i] + rows.len * lh + gap
  let want = if cur >= 0: float(tops[cur] + (tops[cur + 1] - tops[cur] - gap) div 2) else: 0.0
  let at = easedTo(want, 380, key = "lyrics")
  pushClip(area)
  let mid = area.y + area.h * 2 div 5
  lyrSpots.setLen 0
  for i, rows in lyrRows:
    var y = mid + tops[i] - int(at)
    if y > area.y + area.h or y + rows.len * lh < area.y:
      continue
    let far = abs(i - max(cur, 0))
    let c = if i == cur and lyr.timed: ink
            elif far <= 1: mixColor(ink, soft, 0.55)
            else: mixColor(soft, (if dark(): color(12, 12, 16) else: color(250, 250, 252)), min(0.6, 0.18 * float(far)))
    if lyr.timed and lyr.lines[i].text.len > 0:
      lyrSpots.add (max(area.y, y - gap div 2), min(area.y + area.h, y + rows.len * lh + gap div 2),
                    lyr.lines[i].ms)
    for row in rows:
      text(area.x, y, row, c, st)
      y += lh
  popClip()

proc drawArtist(area: Rect; ink, soft: Color) =
  ## The artist in `area`: the name, the kind of music, and some of the artist's songs.
  if onlineSel == 0:
    askOnline(area, "The artist's songs")
    return
  if not now.has: (note(area, "Nothing is playing", soft); return)
  if whoWait: (note(area, "Looking for the artist...", soft); return)
  if not who.found:
    note(area, (if who.error.len > 0: who.error else: "Nothing found for this artist"), soft)
    return
  pushClip(area)
  let big = style(bold = true, size = 1.5)
  text(area.x, area.y, who.name, ink, big)
  var y = area.y + lineHeight(big) + dp(2)
  let small = style(mono = true, bold = true)
  text(area.x, y, (if who.genre.len > 0: who.genre.toUpperAscii & "  ·  " else: "") & "SONGS", soft, small)
  y += lineHeight(small) + dp(10)
  let rowH = dp(44)
  let cs = dp(36)
  let bold = style(bold = true)
  for i, s in who.songs:
    if y + rowH > area.y + area.h + dp(4): break
    let cr = rect(area.x, y + (rowH - cs) div 2, cs, cs)
    if i < whoPics.len and whoPics[i] != nil: drawBitmap(cr, whoPics[i], float(dp(8)), true)
    else: roundRect(cr, float(dp(8)), veil(0.4))
    let tx = cr.x + cs + dp(10)
    let tw = area.x + area.w - tx
    pushClip(rect(tx, y, tw, rowH))
    text(tx, y + dp(5), s.title, ink, bold)
    text(tx, y + dp(5) + lineHeight(bold), s.album & (if s.year.len > 0: "  ·  " & s.year else: ""),
         soft, style(size = 0.9))
    popClip()
    y += rowH
  popClip()

proc drawCard(x0, y0: int; t: float; floating: bool; open: float; body = true) =
  ## The player as a card at (x0, y0): its body the artwork, blurred (the glass, when a glass
  ## is chosen), the cover, the track, the kit's own controls. `open` 0 .. 1: how far it has
  ## grown into the tall card, whose top is the cover itself.
  let w = dp(CardW)
  let hTall = dp(CardTall)
  let h = dp(CardH) + int(open * float(hTall - dp(CardH)))
  let r = rect(x0, y0, w, h)
  let rad = float(dp(CardRound))
  let ink = if dark(): color(246, 246, 248) else: color(30, 30, 34)
  let soft = mixColor(ink, (if dark(): color(12, 12, 16) else: color(250, 250, 252)), 0.3)
  let onArt = glassSel == 0 and pl.poster != nil and pl.blur != nil
  let big = open > 0.5
  let pageK = if big: easedTo(if page != 0: 1.0 else: 0.0, 200, key = "page") else: 0.0
  if body:
    if onArt:
      softShadow(r, rad, 6)
      beginMask(r, rad, true)
      if open > 0.01:
        # (the tall card's body, from the top: the cover, and its blur below it -- a little
        # alive while it plays, the last track's under it while the new comes in)
        pl.drawBody(pl.poster, pl.prevPoster, float(x0) + float(w) / 2, float(y0) + float(hTall) / 2,
                    float(w), float(hTall), alive = page == 0)
        let from0 = int(float(hTall) * 0.34 * open)
        let to0 = max(from0 + 1, int(float(hTall) * 0.60 * open))
        let full = if dark(): 0.62 else: 0.7
        # (the veil comes in over the cover's lower part: the kit's gradient, clear to full)
        let rampTo = min(h, to0)
        if rampTo > from0:
          gradientFill(rect(x0, y0 + from0, w, rampTo - from0), veil(0.004),
                       veil(full * float(rampTo - from0) / float(to0 - from0)))
        if rampTo < h: fill(rect(x0, y0 + rampTo, w, h - rampTo), veil(full))
        # (the lyrics, the artist: words over the cover -- it goes behind the veil)
        if pageK > 0.01: fill(r, veil(0.84 * pageK))
      else:
        pl.drawBody(pl.blur, pl.prevBlur, float(x0) + float(w) / 2, float(y0) + float(h) / 2,
                    float(w), float(h))
        fill(r, veil(if dark(): 0.62 else: 0.7))
      endMask()
    else:
      pane(r, rad, lip = true)
  pushClip(r)
  onMaterial(pl.accent):
    let small = style(mono = true, bold = true)
    let glyphs = style(size = 1.25)
    if not big:
      # ---- small: the cover, the track beside it, the slider between its times, the buttons
      let pad = dp(14)
      let cs = dp(54)
      let cover = rect(x0 + pad, y0 + pad, cs, cs)
      pl.drawCover(float(cover.x) + float(cs) / 2, float(cover.y) + float(cs) / 2, float(cs), dark())
      if now.has and control(idOf("np:cover"), cover, arButton, "Larger").clicked:
        tall = true
        keep()
      let tx = cover.x + cs + dp(12)
      let room = x0 + w - pad - tx - (if floating: dp(28) else: 0)
      let st = style(bold = true, size = 1.15)
      marqueeText(rect(tx, y0 + dp(17), room, lineHeight(st)), titleNow(), ink, st, key = "np:title", fade = 16)
      pushClip(rect(tx, y0 + dp(41), room, lineHeight(style())))
      text(tx, y0 + dp(41), byNow(), soft, style())
      popClip()
      if floating:
        styled(buttonStyle, glassButton()):
          if buttonAt("close", rect(x0 + w - pad - dp(26), y0 + dp(12), dp(26), dp(26)), nfTimes): quitApp()
      let sy = y0 + dp(69)
      let tw = dp(46)
      let volMode = slideRow(rect(x0 + pad + tw, sy, w - 2 * pad - 2 * tw, 0), t)
      timesNow(volMode)
      let ty = sy + dp(3)
      if volMode: text(x0 + pad, ty, "VOL", soft, small)
      else: text(x0 + pad, ty, timeL, soft, small)
      rightTime(x0 + w - pad, ty, timeR, soft, small)
      styled(buttonStyle, glassButton()):
        let bs = dp(36)
        let by = y0 + h - dp(9) - bs
        let cx = x0 + w div 2
        if buttonAt("gear", rect(x0 + pad - dp(4), by, bs, bs), nfCog, glyphs, down = drawerOpen):
          drawerOpen = not drawerOpen
        if buttonAt("prev", rect(cx - dp(58) - bs div 2, by, bs, bs), nfStepBackward, glyphs,
                    enabled = now.has):
          mediaCommand(now, "prev")
          soon()
        if buttonAt("next", rect(cx + dp(58) - bs div 2, by, bs, bs), nfStepForward, glyphs,
                    enabled = now.has):
          mediaCommand(now, "next")
          soon()
        if buttonAt("vol", rect(x0 + w - pad + dp(4) - bs, by, bs, bs),
                    (if now.volMax > 0 and now.vol == 0: nfVolumeOff else: nfVolumeUp), glyphs,
                    enabled = now.has and now.volMax > 0):
          volUntil = if volMode: 0.0 else: t + 3
      styled(buttonStyle, glassPlay()):
        let bs = dp(44)
        if buttonAt("play", rect(x0 + (w - bs) div 2, y0 + h - dp(5) - bs, bs, bs),
                    (if now.playing: nfPause else: nfPlay), style(size = 1.35), enabled = now.has):
          pressPlay()
    else:
      # ---- tall: the cover on top (pressed: small again), the rest from the bottom up
      let pad = dp(18)
      let b = y0 + h
      let coverH = max(dp(40), h - dp(222))
      if not onArt and (pl.cover != nil or pl.prevCover != nil) and page == 0:
        # (on a glass: the cover as a picture of its own, in the pane)
        let side = min(w - 2 * dp(22), coverH - dp(64))
        pl.drawCover(float(x0) + float(w) / 2, float(y0 + dp(52)) + float(side) / 2, float(side), dark(),
                     badge = false)
      # the top's own buttons: smaller again; the lyrics, the artist; close. Small ones --
      # the rest of the cover is where the card is held to move it, and a tap there
      # turns back (the cover: small again)
      let tb = dp(30)
      let ty0 = y0 + dp(12)
      # (a template, not a nested proc: one that reads `ty0` and `tb` was a closure, its room
      # made each frame -- the kit's check of the examples at rest, 0.99.29)
      template topButton(k: string; at: int; g: string; on = false): bool =
        let br = rect(at, ty0, tb, tb)
        var hit = false
        styled(buttonStyle, glassButton(onCover = page == 0)):
          hit = buttonAt(k, br, g, down = on)
        hit
      if topButton("small", x0 + dp(12), nfChevronDown):
        tall = false
        keep()
      if topButton("lyrics", x0 + dp(12) + tb + dp(8), nfAlignLeft, on = page == 1):
        page = if page == 1: 0 else: 1
      if topButton("artist", x0 + dp(12) + 2 * (tb + dp(8)), nfUser, on = page == 2):
        page = if page == 2: 0 else: 2
      if floating and topButton("close", x0 + w - dp(12) - tb, nfTimes): quitApp()
      let area = rect(x0 + pad, ty0 + tb + dp(8), w - 2 * pad, coverH - (tb + dp(24)))
      if page == 1: drawLyrics(area, ink, soft)
      elif page == 2: drawArtist(area, ink, soft)
      if tapIn(rect(x0, y0, w, coverH)):
        var went = false
        if page == 1:
          # (a line of the lyrics: the track goes there)
          for sp in lyrSpots:
            if ui.my >= sp.y0 and ui.my < sp.y1 and now.canSeek:
              mediaCommand(now, "seek", sp.ms)
              now.posMs = sp.ms
              now.at = epochTime()
              soon()
              went = true
              break
        if went: discard
        elif page != 0: page = 0
        else:
          tall = false
          keep()
      # the app that plays: its icon, which opens it
      let ic = dp(34)
      let ir = rect(x0 + w - pad - ic, b - dp(212), ic, ic)
      if pl.appIcon != nil: drawBitmap(ir, pl.appIcon)
      if now.has and pl.appIcon != nil and
         control(idOf("np:art"), ir, arButton, "Open " & now.app).clicked:
        mediaCommand(now, "open")
      let room = w - 2 * pad - ic - dp(10)
      let st = style(bold = true, size = 1.35)
      marqueeText(rect(x0 + pad, b - dp(216), room, lineHeight(st)), titleNow(), ink, st, key = "np:title", fade = 16)
      pushClip(rect(x0 + pad, b - dp(188), room, lineHeight(style(size = 1.05))))
      text(x0 + pad, b - dp(188), byNow(), soft, style(size = 1.05))
      popClip()
      let volMode = slideRow(rect(x0 + pad, b - dp(158), w - 2 * pad, 0), t)
      timesNow(volMode)
      let ly = b - dp(116)
      text(x0 + pad, ly, timeL, soft, small)
      rightTime(x0 + w - pad, ly, timeR, soft, small)
      ownButtonsAt(x0 + w div 2, ly + lineHeight(small) div 2, glass = true)
      let cx = x0 + w div 2
      styled(buttonStyle, glassButton()):
        let bs = dp(42)
        let by = b - dp(22) - bs
        let big2 = style(size = 1.45)
        if buttonAt("gear", rect(x0 + pad - dp(6), by, bs, bs), nfCog, glyphs, down = drawerOpen):
          drawerOpen = not drawerOpen
        if buttonAt("prev", rect(cx - dp(76) - bs div 2, by, bs, bs), nfStepBackward, big2,
                    enabled = now.has):
          mediaCommand(now, "prev")
          soon()
        if buttonAt("next", rect(cx + dp(76) - bs div 2, by, bs, bs), nfStepForward, big2,
                    enabled = now.has):
          mediaCommand(now, "next")
          soon()
        if buttonAt("vol", rect(x0 + w - pad + dp(6) - bs, by, bs, bs),
                    (if now.volMax > 0 and now.vol == 0: nfVolumeOff else: nfVolumeUp), glyphs,
                    enabled = now.has and now.volMax > 0):
          volUntil = if volMode: 0.0 else: t + 3
      styled(buttonStyle, glassPlay()):
        let bs = dp(58)
        if buttonAt("play", rect(cx - bs div 2, b - dp(14) - bs, bs, bs),
                    (if now.playing: nfPause else: nfPlay), style(size = 1.7), enabled = now.has):
          pressPlay()
  popClip()

proc drawDrawer(x0, y0, w: int; body = true): int =
  ## The settings, in a drawer of the same glass under the pill: the kit's own choices, the
  ## chosen one in the artwork's colour. How high it is.
  let h = drawerUsed + 2 * dp(DrawerPad)
  if body:
    pane(rect(x0, y0, w, h), float(dp(24)))
  pushFrame(rect(x0 + dp(DrawerPad + 6), y0 + dp(DrawerPad), w - 2 * dp(DrawerPad + 6), 0))
  onMaterial(pl.accent):
    row:
      materialLabel("", "Style", ink = quiet())
      spring()
      if segmented(["Record", "Card"], styleSel):
        keep()
        sizeSent = ""
    row:
      materialLabel("", "Look", ink = quiet())
      spring()
      if segmented(["Auto", "Light", "Dark"], themeSel): keep()
    row:
      materialLabel("", "Size", ink = quiet())
      spring()
      if segmented(["Small", "Medium", "Large", "XL"], sizeSel): keep()
    row:
      materialLabel("", "Glass", ink = quiet())
      spring()
      if segmented(["Solid", "Clear", "Clearer"], glassSel):
        keep()
        wallTries = 0
        wallAt = 0
    row:
      materialLabel("", "Lyrics, artist", ink = quiet())
      spring()
      if segmented(["Off", "On"], onlineSel): keep()
    row:
      materialLabel("", "Motion", ink = quiet())
      spring()
      if segmented(["Off", "On"], motionSel): keep()
    row:
      let left = if sleepAt > 0: max(1, int((sleepAt - epochTime()) / 60 + 0.99)) else: 0
      materialLabel("", (if left > 0: "Sleep in " & $left & " min" else: "Sleep"), ink = quiet())
      spring()
      if segmented(["Off", "15", "30", "60"], sleepSel):
        sleepAt = if sleepSel == 0: 0.0 else: epochTime() + float(SleepMins[sleepSel] * 60)
    if sources() > 1:
      row:
        materialLabel("", "Source", ink = quiet())
        spring()
        if button(literalLabel(now.app) & "  " & nfRefresh):
          nextSource()
          soon()
    row:
      spring()
      # (the card is narrow: the short form there)
      label("Now Playing " & Version & "  ·  " &
            (if styleSel == 0: "Sultan Al Isaiee @foxoman" else: "@foxoman") & "  ·  " &
            (if drawnWithGpu(): $gpuApi() else: "CPU"), color = quiet())
      spring()
  drawerUsed = popFrame()
  h

# ---- the app ---------------------------------------------------------------------------------

proc bodyW(): int =
  ## The player's width, design pixels at Medium.
  if styleSel == 0: PillW else: CardW

proc bodyH(grown: float): int =
  ## ... its height (the card: `grown` 0 .. 1 of the way to its tall form).
  if styleSel == 0: PillH else: CardH + int(grown * float(CardTall - CardH))

proc bodyRound(): int =
  ## ... its corners.
  if styleSel == 0: PillH div 2 else: CardRound


settings = loadSettings("nowplaying")
themeSel = clamp((try: parseInt(settings.getOrDefault("theme", "0")) except ValueError: 0), 0, 2)
sizeSel = clamp((try: parseInt(settings.getOrDefault("size", "1")) except ValueError: 1), 0, Scales.high)
glassSel = clamp((try: parseInt(settings.getOrDefault("glass", "0")) except ValueError: 0), 0, 2)
styleSel = clamp((try: parseInt(settings.getOrDefault("style", "1")) except ValueError: 1), 0, 1)
onlineSel = clamp((try: parseInt(settings.getOrDefault("online", "0")) except ValueError: 0), 0, 1)
motionSel = clamp((try: parseInt(settings.getOrDefault("motion", "1")) except ValueError: 1), 0, 1)
remainSel = clamp((try: parseInt(settings.getOrDefault("remain", "0")) except ValueError: 0), 0, 1)
tall = settings.getOrDefault("tall", "0") == "1"
demoArt = getEnv("NOWPLAYING_ART")
if ',' in demoArt: demoArts = demoArt.split(',')
if getEnv("NOWPLAYING_POS").len > 0: demoSeek(parseInt(getEnv("NOWPLAYING_POS")))
demoAppIcon = getEnv("NOWPLAYING_APPICON")
demoTitle = getEnv("NOWPLAYING_TITLE")
if getEnv("NOWPLAYING_LOOK").len > 0: themeSel = clamp(parseInt(getEnv("NOWPLAYING_LOOK")), 0, 2)
if getEnv("NOWPLAYING_SIZE").len > 0: sizeSel = clamp(parseInt(getEnv("NOWPLAYING_SIZE")), 0, Scales.high)
if getEnv("NOWPLAYING_GLASS").len > 0: glassSel = clamp(parseInt(getEnv("NOWPLAYING_GLASS")), 0, 2)
if getEnv("NOWPLAYING_EXTRAS").len > 0: demoExtras = getEnv("NOWPLAYING_EXTRAS").split(',')
drawerOpen = getEnv("NOWPLAYING_DRAWER") == "1"
if getEnv("NOWPLAYING_STYLE").len > 0: styleSel = clamp(parseInt(getEnv("NOWPLAYING_STYLE")), 0, 1)
if getEnv("NOWPLAYING_TALL").len > 0: tall = getEnv("NOWPLAYING_TALL") == "1"
if getEnv("NOWPLAYING_MOTION").len > 0: motionSel = clamp(parseInt(getEnv("NOWPLAYING_MOTION")), 0, 1)
if getEnv("NOWPLAYING_PAGE").len > 0: page = clamp(parseInt(getEnv("NOWPLAYING_PAGE")), 0, 2)
if getEnv("NOWPLAYING_ONLINE").len > 0: onlineSel = clamp(parseInt(getEnv("NOWPLAYING_ONLINE")), 0, 1)

# (see-through glass in a floating window is over anything, unblurred: more of the pane's own
# body than the kit's, so its words still read over a wallpaper of the other shade)
glassRecipeDark.clearShows = 0.12
glassRecipeDark.frostedShows = 0.28
glassRecipeLight.clearShows = 0.10
glassRecipeLight.frostedShows = 0.24
uiLook = lookGlass
# The system's own fonts, none of the kit's carried (the build: -d:retroFonts=none, in
# config.nims) -- the icons' font stays; the lowest lag the system gives (one frame queued for
# the screen at most; a finger's frames begun just before the refresh).
setFontFallback([ffSystem])
setLowLatency(true)
openApp("Now Playing", PillW, CardTall + 250, id = "net.foxoman.nowplaying", icon = AppIcon,
        version = Version)
setBareWindow(true)
# (the GPU draws it, always: never the CPU's frames where auto would choose them)
setGpuMode(gmGpu)

while beginFrame():
  let t = epochTime()
  if themeSel == 0 and t - sysDarkAt > 2:
    sysDarkAt = t
    sysDark = systemDarkMode()
  if ord(dark()) != lookDark:
    lookDark = ord(dark())
    setLook(lookGlass, dark())
    shownExtras = "\0"                 # (the icons' ink follows)
  setUiScale(Scales[sizeSel])
  refresh(t)
  lit = not framesHeld()        # (the screen off: the kit runs no timed frames either)
  let playing = now.has and now.playing
  # (with no motion asked: nothing turns or sways -- a new cover still comes in)
  let turned = pl.tick(playing and motionSel == 1, t)
  let moving = lit and turned                   # (nothing moves under a dark screen)
  if sleepAt > 0 and t >= sleepAt:
    # the sleep's time has come: what plays is paused, once
    sleepAt = 0
    sleepSel = 0
    if playing:
      mediaCommand(now, "pause")
      soon()
  frameAt = t

  let setup = getEnv("NOWPLAYING_SETUP") == "1"           # (to see the page on a desktop)
  if setup:
    now.access = false
    mayFloat = false
  let floatOnly = onAndroid() and now.access and mayFloat
  if floatOnly and not floatingWindow() and t - floatAt > 1:
    # (Android, both permissions given: the app is the floating player, and nothing else;
    # its picture is as large as its largest size with its drawer, from the start)
    floatAt = t
    let most = Scales[Scales.high]
    # (asked before it floats: the window is then one the system blurs behind, where it can;
    # glass that is really blurred may show more of what is behind, and still read)
    blurCan = setFloatingBlur(max(1, Blurs[glassSel]), bodyRound() * Scales[sizeSel] div 100)
    blurSent = ""
    if blurCan:
      glassRecipeDark.clearShows = 0.22
      glassRecipeDark.frostedShows = 0.4
      glassRecipeLight.clearShows = 0.14
      glassRecipeLight.frostedShows = 0.28
    if setFloatingWindow(true, bodyW() * Scales[sizeSel] div 100 + 2 * Edge,
                         bodyH(0) * Scales[sizeSel] div 100 + 2 * Edge,
                         max(PillW, CardW) * most div 100 + 2 * Edge,
                         max(PillH, CardTall) * most div 100 + 2 * Edge + 520):
      setFloatOnly(true)
      sizeSent = ""

  if floatingWindow() or (not onAndroid() and not setup):
    # the player: the pill, and its drawer sliding open under it
    let open = easedTo(if drawerOpen: 1.0 else: 0.0, 190, key = "drawer")
    let grown = if styleSel == 1: easedTo(if tall: 1.0 else: 0.0, 240, key = "tall") else: 0.0
    let pw = dp(bodyW())
    let ph = dp(bodyH(grown))
    # (see-through glass the system blurs behind: the blur is the window's whole shape, so
    # the window is the pane itself -- no margin, the drawer part of the one pane)
    let forced = getEnv("NOWPLAYING_JOINED") == "1"
    joined = glassSel > 0 and ((blurCan and floatingWindow()) or forced)
    let edgeDp = if joined: 0 else: Edge
    let edge = winPx(edgeDp)     # (the window's own pixels: it does not grow with the player)
    let x0 = if floatingWindow(): edge else: max(0, (ui.w - pw) div 2)
    let y0 = if floatingWindow(): edge else: dp(12)
    if glassSel >= 1 and not joined and (floatingWindow() or not onAndroid()):
      # (the wallpaper read once -- asked for again a few times while there is none: the kit
      # asks the permission the first time, and its answer comes later; where the window is,
      # each frame -- it is dragged)
      if wall == nil and t - wallAt > 1.5 and
         (wallTries == 0 or wallpaperState() in {wsReady, wsAsking}) and wallTries < 60:
        # (again while the user is asked, and once allowed; not after a no, nor where there is none)
        wallAt = t
        inc wallTries
        let demo = getEnv("NOWPLAYING_WALL")
        wall = if demo.len > 0: loadPicture(demo, 512, 512) else: wallpaperPicture(blur = 28)
        if wall != nil and wallSharp == nil:
          let demo0 = getEnv("NOWPLAYING_WALL0")
          wallSharp = if demo0.len > 0: loadPicture(demo0, 1024, 1024)
                      elif demo.len > 0: nil
                      else: wallpaperPicture(blur = 0, most = 1024)
      place = floatingPlace()
    var drawerH = 0
    if joined:
      let more = int(open * float(drawerUsed + 2 * dp(DrawerPad) + dp(DrawerGap)))
      glassMaterial(rect(x0, y0, pw, ph + more), radius = float(dp(bodyRound())), accent = pl.accent,
                    show = show(), lift = 0)
      if styleSel == 0: drawPill(x0, y0, t, floatingWindow(), body = false)
      else: drawCard(x0, y0, t, floatingWindow(), grown, body = false)
      if open > 0.01:
        pushClip(rect(x0, y0 + ph, pw, more))
        drawerH = drawDrawer(x0 + dp(16), y0 + ph + dp(DrawerGap), pw - dp(32), body = false)
        popClip()
    else:
      if styleSel == 0: drawPill(x0, y0, t, floatingWindow())
      else: drawCard(x0, y0, t, floatingWindow(), grown)
      if open > 0.01:
        drawerH = drawDrawer(x0 + dp(16), y0 + ph + dp(DrawerGap), pw - dp(32))
    if floatingWindow():
      # (the blur as the glass chosen now, its corners the pill's; none behind the solid one --
      # that not before the window is surely made, or it would be made as one never blurred)
      if blurCan and (glassSel > 0 or t - floatAt > 1.5):
        let bk = $Blurs[glassSel] & ":" & $sizeSel & ":" & $styleSel
        if bk != blurSent:
          blurSent = bk
          setFloatingBlur(Blurs[glassSel], bodyRound() * Scales[sizeSel] div 100)
      # (the window as large as what shows: only the window changes, its picture keeps its
      # size -- nothing is shown stretched)
      let wantH = winDp(ph) + 2 * edgeDp +
                  int(open * float(winDp(drawerH + dp(DrawerGap)) + (if joined: 0 else: 2)))
      let wantW = bodyW() * Scales[sizeSel] div 100 + 2 * edgeDp
      let key = $sizeSel & ":" & $wantW & ":" & $wantH
      if key != sizeSent:
        sizeSent = key
        setFloatingSize(wantW, wantH)
  else:
    # Android, before it may float: what it asks, on a card of the same glass
    setUiScale(100)
    space(dp(24))
    row:
      space(dp(16))
      col:
        materialCard(DefaultAccent):
          materialValue("Now Playing")
          paragraph "What any app is playing, as a small player that floats over your other apps."
          space(dp(8))
          if not now.access:
            materialLabel("1. Notification access")
            paragraph "Android gives what other apps play only to an app with it."
            if button("Allow &access...", isDefault = true): openMediaAccess()
            space(dp(8))
          if not mayFloat:
            materialLabel((if now.access: "1" else: "2") & ". Display over other apps")
            paragraph "The floating player."
            if button("Allow &floating...", isDefault = now.access): askToFloat()
          materialLabel("Now Playing " & Version, "@foxoman")
      space(dp(16))

  # the next frame: at once while something moves or is held, else when the clock's second
  # or the track may have changed
  # (the record turns well at thirty frames a second: half the work of sixty; a finger on a
  # control gets every frame)
  if ui.active != 0: wakeIn(16)
  elif moving: wakeIn(33)
  elif artPending or artNextAt > 0: wakeIn(120)     # (a track's picture on its way: taken at once)
  elif playing and lit and styleSel == 1 and tall and page == 1: wakeIn(120)   # (the line sung now, on time)
  elif t < volUntil: wakeIn(250)
  elif not lit: wakeIn(2000)
  else: wakeIn(500)
  endFrame()
closeApp()
