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

import std/[os, times, strutils, tables, math, hashes]
import retroui
import retroui/[floating, native, nerdicons, motion]
import media, player
import retroui/wallpaper

const
  Version = "2.7.1"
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

var
  now: NowPlaying
  lastRead = 0.0
  pl = Player(accent: DefaultAccent, fade: 1.0)
  shownArt = "\0"
  artSeen = false               # an artwork was shown before (the next one comes in moving)
  shownIcon = "\0"
  shownExtras = "\0"
  extraRaw: seq[Bitmap]         # the playing app's own buttons' pictures, as they came
  extraPics: seq[Bitmap]        # ... in the ink's colour
  themeSel = 0                  # 0: as the system, 1: light, 2: dark
  sizeSel = 1
  glassSel = 0                  # 0: solid, 1: clear glass, 2: clearer
  drawerOpen = false
  drawerUsed = 150              # how high the drawer's rows were, the last time drawn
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

proc refresh(t: float) =
  ## What plays, read again twice a second (and soon after a command); its pictures asked
  ## off the frame when they may have changed, shown when they come.
  for p in takePictures():
    if p.key == shownArt:
      pl.prevArt = pl.art
      pl.fade = if artSeen: 0.0 else: 1.0
      artSeen = true
      let whole = pictureOf(p.art, p.files, 512)
      pl.accent = accentOf(whole)
      pl.art = cutRound(whole, 192)            # (192 across: all the artwork ever shows)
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
      if now.has: askPictures(now, art, icons)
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

proc clock(ms: int): string =
  let s = max(0, ms) div 1000
  if s >= 3600: $(s div 3600) & ":" & align($(s mod 3600 div 60), 2, '0') & ":" & align($(s mod 60), 2, '0')
  else: $(s div 60) & ":" & align($(s mod 60), 2, '0')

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

proc pane(r: Rect; radius: float) =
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

proc drawPill(x0, y0: int; t: float; floating: bool; body = true) =
  ## The player at (x0, y0): the glass, the record and the artwork, and on it the kit's
  ## own controls.
  let w = dp(PillW)
  let h = dp(PillH)
  let ink = if dark(): color(243, 243, 245) else: color(38, 38, 42)
  if body:
    pane(rect(x0, y0, w, h), float(h) / 2)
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
    let title =
      if not now.access: "Notification access needed"
      elif not now.has: "Nothing is playing"
      elif now.title.len > 0: now.title
      else: "Unknown title"
    let st = style(bold = true, size = 1.25)
    let room = mw - (if floating: dp(26) else: 0)
    # (the kit's own gliding line: it asks for its frames only while it moves and is seen)
    marqueeText(rect(mx, y0 + dp(14), room, lineHeight(st)), title, ink, st, key = "np:title")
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
      line2 = (if not now.access: "Open the app to allow it"
               elif not now.has: "Start music or a video"
               elif now.artist.len > 0: now.artist
               elif now.album.len > 0: now.album
               else: now.app).toUpperAscii
    pushClip(rect(mx, y0 + dp(40), mw, lineHeight(small)))
    text(mx, y0 + dp(40), line2, quiet(), small)
    popClip()

    # the slider: the place in the track -- or, after the speaker is pressed, the volume
    let volMode = t < volUntil and now.volMax > 0
    pushFrame(rect(mx, y0 + dp(60), mw, 0))
    if volMode:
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

    # the times, and between them the playing app's own buttons (a like, a shuffle)
    let ly = y0 + dp(92)
    let left = if volMode: "VOLUME"
               elif now.has: clock(if seekTo >= 0: seekTo else: positionNow(now))
               else: "-:--"
    let right = if volMode: $(now.vol * 100 div max(1, now.volMax)) & "%"
                elif now.has and now.durMs > 0: clock(now.durMs)
                elif now.has: "LIVE"
                else: "-:--"
    text(mx, ly, left, quiet(), small)
    text(mx + mw - textWidth(right, small), ly, right, quiet(), small)
    let n = min(extraPics.len, now.extras.len)
    for i in 0 ..< n:
      # (a control of the app's own, with the kit's hands: `control`)
      let side = dp(24)
      let ex = mx + mw div 2 + int((float(i) - float(n - 1) / 2) * float(dp(30))) - side div 2
      let er = rect(ex, ly + lineHeight(small) div 2 - side div 2, side, side)
      let hit = control(idOf("np:extra" & $i), er, arButton, now.extras[i].name)
      if hit.down or hit.hover:
        disc(float(er.x) + float(side) / 2, float(er.y) + float(side) / 2, float(side) / 2,
             Color(r: pl.accent.r, g: pl.accent.g, b: pl.accent.b, a: (if hit.down: 90 else: 40)))
      if extraPics[i] != nil: drawBitmap(inset(er, dp(3)), extraPics[i])
      if hit.focused: focusDots(er)
      if hit.clicked:
        mediaExtra(now, now.extras[i].id)
        soon()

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
        now.posMs = positionNow(now)
        now.at = epochTime()
        now.playing = not now.playing
        mediaCommand(now, "toggle")
        soon()

proc drawDrawer(x0, y0, w: int; body = true): int =
  ## The settings, in a drawer of the same glass under the pill: the kit's own choices, the
  ## chosen one in the artwork's colour. How high it is.
  let h = drawerUsed + 2 * dp(DrawerPad)
  if body:
    pane(rect(x0, y0, w, h), float(dp(24)))
  pushFrame(rect(x0 + dp(DrawerPad + 6), y0 + dp(DrawerPad), w - 2 * dp(DrawerPad + 6), 0))
  onMaterial(pl.accent):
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
      spring()
      label("Now Playing " & Version & "  ·  Sultan Al Isaiee @foxoman  ·  " &
            (if drawnWithGpu(): $gpuApi() else: "CPU"), color = quiet())
      spring()
  drawerUsed = popFrame()
  h

# ---- the app ---------------------------------------------------------------------------------

settings = loadSettings("nowplaying")
themeSel = clamp((try: parseInt(settings.getOrDefault("theme", "0")) except ValueError: 0), 0, 2)
sizeSel = clamp((try: parseInt(settings.getOrDefault("size", "1")) except ValueError: 1), 0, Scales.high)
glassSel = clamp((try: parseInt(settings.getOrDefault("glass", "0")) except ValueError: 0), 0, 2)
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

# (see-through glass in a floating window is over anything, unblurred: more of the pane's own
# body than the kit's, so its words still read over a wallpaper of the other shade)
glassRecipeDark.clearShows = 0.12
glassRecipeDark.frostedShows = 0.28
glassRecipeLight.clearShows = 0.10
glassRecipeLight.frostedShows = 0.24
uiLook = lookGlass
openApp("Now Playing", PillW, PillH + 220, id = "net.foxoman.nowplaying", icon = AppIcon,
        version = Version)
setBareWindow(true)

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
  let moving = lit and pl.tick(playing, t)      # (nothing turns under a dark screen)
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
    blurCan = setFloatingBlur(max(1, Blurs[glassSel]), PillH * Scales[sizeSel] div 200)
    blurSent = ""
    if blurCan:
      glassRecipeDark.clearShows = 0.22
      glassRecipeDark.frostedShows = 0.4
      glassRecipeLight.clearShows = 0.14
      glassRecipeLight.frostedShows = 0.28
    if setFloatingWindow(true, PillW * Scales[sizeSel] div 100 + 2 * Edge,
                         PillH * Scales[sizeSel] div 100 + 2 * Edge,
                         PillW * most div 100 + 2 * Edge, PillH * most div 100 + 2 * Edge + 260):
      setFloatOnly(true)
      sizeSent = ""

  if floatingWindow() or (not onAndroid() and not setup):
    # the player: the pill, and its drawer sliding open under it
    let open = easedTo(if drawerOpen: 1.0 else: 0.0, 190, key = "drawer")
    let pw = dp(PillW)
    let ph = dp(PillH)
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
      place = floatingPlace()
    var drawerH = 0
    if joined:
      let grown = int(open * float(drawerUsed + 2 * dp(DrawerPad) + dp(DrawerGap)))
      glassMaterial(rect(x0, y0, pw, ph + grown), radius = float(ph) / 2, accent = pl.accent,
                    show = show(), lift = 0)
      drawPill(x0, y0, t, floatingWindow(), body = false)
      if open > 0.01:
        pushClip(rect(x0, y0 + ph, pw, grown))
        drawerH = drawDrawer(x0 + dp(16), y0 + ph + dp(DrawerGap), pw - dp(32), body = false)
        popClip()
    else:
      drawPill(x0, y0, t, floatingWindow())
      if open > 0.01:
        drawerH = drawDrawer(x0 + dp(16), y0 + ph + dp(DrawerGap), pw - dp(32))
    if floatingWindow():
      # (the blur as the glass chosen now, its corners the pill's; none behind the solid one --
      # that not before the window is surely made, or it would be made as one never blurred)
      if blurCan and (glassSel > 0 or t - floatAt > 1.5):
        let bk = $Blurs[glassSel] & ":" & $sizeSel
        if bk != blurSent:
          blurSent = bk
          setFloatingBlur(Blurs[glassSel], PillH * Scales[sizeSel] div 200)
      # (the window as large as what shows: only the window changes, its picture keeps its
      # size -- nothing is shown stretched)
      let wantH = PillH * Scales[sizeSel] div 100 + 2 * edgeDp +
                  int(open * float(winDp(drawerH + dp(DrawerGap)) + (if joined: 0 else: 2)))
      let wantW = PillW * Scales[sizeSel] div 100 + 2 * edgeDp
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
  elif t < volUntil: wakeIn(250)
  elif not lit: wakeIn(2000)
  else: wakeIn(500)
  endFrame()
closeApp()
