## Dhakira -- an honest memory monitor, with real swap for rooted devices.
## Made with Retro Nim UI (retroui), in its Harmony look, with colors of its own: its pages are the
## kit's dashboard parts (cards, a ring, tiles, a trend, meters, a busy bar, a notice), its root the
## kit's `runAsRoot`, the kernel's numbers the kit's `retroui/sysmon`.
##
## What it does: shows what the memory, the swap and zram are doing (live, animated), reads the
## kernel's own numbers, and -- only where the device is rooted -- makes a real swap file
## (mkswap, swapon) and sets the swappiness. Without root it promises nothing: Android lets no
## app add swap. (1.2) It turns the swap file on as the phone starts, keeps watching in the
## background with its numbers in a notification, has a Quick Settings tile for the swap, an Apps
## page with each app's memory (root), and a home screen widget with the ring.
##
##   nim c -r -d:release -d:useMalloc examples/dhakira.nim                        # this computer
##   retroapk examples/dhakira.nim --name:"Dhakira" --id:net.foxoman.dhakira --boot --tile:"Swap=swap"
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[math, strutils, os, algorithm]
import retroui, retroui/[system, sysmon, admin, bgcheck, service, notify]

const
  Version = "1.2"
  SwapFile = "/data/local/dhakira.swap"
  Sizes = [1, 2, 4, 8]                       # a swap file's size, GB
  Intervals = [1000, 2000, 5000]             # how often the numbers are read, ms

# ---- the app's own colors: sea green on warm paper, mint on a deep night ---------------------------

let
  lightScheme = harmonyScheme(color(0, 128, 114), color(244, 241, 234), color(22, 34, 36), dark = false)
  darkScheme = harmonyScheme(color(52, 211, 178), color(9, 14, 15), color(226, 236, 233), dark = true)

# ---- work with no window: at the start of the phone, a tile, the service's tick --------------------

proc swapIsOn(): bool =
  ## (the swap file among the swap areas the kernel uses -- root's /proc/swaps where the app's hides it)
  SwapFile in readFile("/proc/swaps") or
    (canRunAsRoot() and SwapFile in runAsRootNow("cat /proc/swaps").output)

proc atBoot() {.nimcall, gcsafe.} =
  ## (the phone started: the swap file turned on again, when there is one)
  discard runAsRootNow("[ -f " & SwapFile & " ] && swapon " & SwapFile)
  tileState("swap", swapIsOn(), "At start")

proc atTile(action: string) {.nimcall, gcsafe.} =
  ## (the Quick Settings tile: the swap file off, or on again)
  if action != "swap": return
  let on = swapIsOn()
  let r = runAsRootNow(if on: "swapoff " & SwapFile else: "[ -f " & SwapFile & " ] && swapon " & SwapFile)
  let now = if r.state == adDone and r.code == 0: not on else: on
  tileState("swap", now, if r.state == adNone: "Needs root" elif now: "On" else: "Off")

proc ring(used, swapped: float) =
  ## (the widget's picture: the ring alone, as the Overview has it)
  centered:
    discard ringProgress(round(used), 0, 100, size = dp(140), color = accentColor(), inner = round(swapped),
                         innerColor = mixColor(accentColor(), ui.theme.field, 0.45), caption = "in use",
                         name = "Memory in use")

proc numbersOf(s: Sample): tuple[used, swapped: float; line: string] =
  result.used = if s.memTotal > 0: 100 * float(s.memUsed) / float(s.memTotal) else: 0
  result.swapped = if s.swapTotal > 0: 100 * float(s.swapUsed) / float(s.swapTotal) else: 0
  result.line = "Memory " & $int(round(result.used)) & " %, swap " &
                (if s.swapTotal > 0: bytesText(s.swapUsed) else: "none")

var tickWarned = false
proc tick() {.nimcall, gcsafe.} =
  ## (the service's one wake: a sample's numbers in the notification and the widget, a warning when tight)
  {.cast(gcsafe).}:                # (on the service's thread: the sample, the notification, the widget)
    let s = latestSample()
    if s == nil or s.memTotal <= 0: return
    let n = numbersOf(s)
    updateService("Dhakira", n.line)
    homeWidgetPicture("memory", 160, 160, proc () = ring(n.used, n.swapped))
    if n.used >= 92 and not tickWarned:
      tickWarned = true
      discard notify("Memory is tight", n.line, tag = "tight")
    elif n.used < 80: tickWarned = false

onBoot(atBoot)
onTile(atTile)
onServiceTick(5000, tick)

# ---- the state ------------------------------------------------------------------------------------

var
  page = restoreState("dhakira.page", 0)
  mode = restoreState("dhakira.mode", 0)           # colors: 0 as the system, 1 light, 2 dark
  every = restoreState("dhakira.every", 0)         # of Intervals
  sizeAt = restoreState("dhakira.size", 1)         # of Sizes
  buzz = restoreState("dhakira.buzz", true)
  warn = restoreState("dhakira.warn", true)
  watching = restoreState("dhakira.watch", false)  # the service: on in the background
  atStart = runsAtBoot()                           # the swap file on again at the phone's start
  cur: Sample
  sampleNo = 0
  trend: seq[float]                                # the last minute, percent used
  showGb = false                                   # the ring's number: percent, or what is used
  warned = false
  memRows: seq[(string, string)]                   # /proc/meminfo's lines worth showing
  root = 0                                         # 0 not asked, 1 asking, 2 yes, 3 no
  working, workCmd = ""                            # what the root command is doing, and it
  wantSwappy = 60
  swappySet = false
  removeOpen, aboutOpen = false
  removeFrom: Rect
  widgetAt = 0.0                                   # when the widget was drawn last
  # the words drawn, made when a sample comes (nothing made in a frame at rest)
  usedPct, swapPct, availFrac, cachedFrac = 0.0
  tSubtitle = "Reading..."
  tUsed, tTotal, tAvail, tCached, tSwap, tSwapOf, tSwapLine, tSwapAreas, tUptime, tZram, tSwappy, tPressure: string
  tSwaps, tVolumes: seq[(string, string, float)]
  apps: seq[tuple[name, memory, swapped: string; frac: float]]   # the Apps page's rows

proc tap() =
  if buzz: discard haptic(hTap)

proc tone(pct: float): Color =
  if pct >= 88: badColor() elif pct >= 72: warnColor() else: accentColor()

proc ringWidget(u, w: float) =
  # (0.99.39: in a proc of its own -- the drawing's closure takes `u` and `w`, and a closure made in
  # `takeSample` gave it an environment made at every call, each frame: one allocation a frame at
  # rest, CI's tools/restallocs.sh)
  homeWidgetPicture("memory", 160, 160, proc () = ring(u, w))

proc takeSample() =
  let s = latestSample()
  if s == nil or s.memTotal <= 0 or (cur != nil and s.at == cur.at): return
  cur = s
  inc sampleNo
  beat("sample")                                   # (the live dot beats)
  usedPct = 100 * float(s.memUsed) / float(s.memTotal)
  swapPct = if s.swapTotal > 0: 100 * float(s.swapUsed) / float(s.swapTotal) else: 0
  availFrac = round(100 * float(s.memAvailable) / float(s.memTotal)) / 100
  cachedFrac = round(100 * float(s.memCached) / float(s.memTotal)) / 100
  trend.add usedPct
  if trend.len > 60: trend.delete(0)
  tUsed = bytesText(s.memUsed)
  tTotal = bytesText(s.memTotal)
  tAvail = bytesText(s.memAvailable)
  tCached = bytesText(s.memCached)
  tSwap = if s.swapTotal > 0: bytesText(s.swapUsed) else: "None"
  tSwapOf = if s.swapTotal > 0: "of " & bytesText(s.swapTotal) else: "no swap or zram"
  tSubtitle = tUsed & " of " & tTotal & " in use"
  tSwapLine = if swapPct > 0 or tSwap != "None": tSwap & " " & tSwapOf else: "None on this device"
  tSwapAreas = if s.swapTotal > 0: tSwapOf else: "None"
  let h = int(s.uptime) div 3600
  tUptime = (if h >= 24: $(h div 24) & " d " else: "") & $(h mod 24) & " h " & $(int(s.uptime) mod 3600 div 60) & " min"
  tZram = if s.zramSize <= 0: "Not readable"
          else: bytesText(s.zramSize) & (if s.zramAlgorithm.len > 0: ", " & s.zramAlgorithm else: "") &
                (if s.zramCompressed > 0: ", " & formatFloat(float(s.zramStored) / float(s.zramCompressed), ffDecimal, 1) & "x smaller" else: "")
  tSwappy = if s.swappiness >= 0: $s.swappiness else: "Not readable"
  tPressure = if s.pressure >= 0: formatFloat(s.pressure, ffDecimal, 2) & " % stalled" else: ""
  if not swappySet and s.swappiness >= 0: (wantSwappy, swappySet) = (s.swappiness, true)
  const Wanted = ["MemTotal", "MemFree", "MemAvailable", "Buffers", "Cached", "Active", "Inactive",
                  "Dirty", "AnonPages", "Mapped", "Shmem", "Slab", "KernelStack", "PageTables"]
  memRows.setLen 0
  for (name, bytes) in s.memInfo:
    if name in Wanted: memRows.add (name, bytesText(bytes))
  tSwaps.setLen 0
  for a in s.swaps: tSwaps.add (a.name.split('/')[^1], bytesText(a.used) & " of " & bytesText(a.size), 0.0)
  tVolumes.setLen 0
  for v in s.volumes:
    if v.total > 0 and tVolumes.len < 4:
      tVolumes.add (v.path, bytesText(v.free) & " free of " & bytesText(v.total), 1 - float(v.free) / float(v.total))
  # (the Apps page: the twelve that hold the most, by memory and swap -- their names as the launcher has them)
  if page == 3 and s.processes.len > 0:
    var ps = s.processes
    ps.sort(proc (a, b: ProcInfo): int = cmp(b.memory + b.swapped, a.memory + a.swapped))
    apps.setLen 0
    for p in ps:
      if apps.len >= 12: break
      let label = appLabelOf(p.package)
      apps.add ((if label.len > 0: label else: p.name), bytesText(p.memory),
                (if p.swapped > 0: bytesText(p.swapped) & " in swap" else: ""),
                float(p.memory + p.swapped) / float(max(1'i64, s.memTotal)))
  if warn and (usedPct >= 92 or s.lowMemory) and not warned:
    warned = true
    if not notify("Memory is tight", tSubtitle, tag = "tight"): toast(tSubtitle, title = "Memory is tight")
  elif usedPct < 80: warned = false
  # (the home screen's widget: the ring again each half a minute while the window is open)
  if s.at - widgetAt >= 30:
    widgetAt = s.at
    ringWidget(usedPct, swapPct)

proc run(what, cmd: string) =
  (working, workCmd) = (what, cmd)

proc watch(on: bool) =
  ## (the background watch: the service and its notification, or none)
  if on:
    if not startService("Dhakira", tSubtitle, buttons = ["Stop"]): watching = false
  else: stopService()

# ---- the pages -------------------------------------------------------------------------------------

proc overviewPage() =
  scrollPage("dhakira:overview"):
    largeTitle("Memory", tSubtitle)
    if cur == nil: skeletonRows(4, lines = 2, picture = false)
    else:
      let c = tone(usedPct)
      let swapInk = mixColor(c, ui.theme.field, 0.45)
      risen(0):
        surfaceCard:
          # (the live dot: it beats once as each sample comes)
          # (in two steps: a monitor left alone stays near rest -- a frame or three a sample)
          legendDot(withAlpha(c, 120 + int(pulse("sample", 600) * 135)), "Live")
          centered:
            # (a tap turns its number from percent to what is used)
            # (whole percents: a change a person sees -- not a glide each second for a hundredth)
            if ringProgress(round(usedPct), 0, 100, size = dp(176), color = c, inner = round(swapPct), innerColor = swapInk,
                            label = (if showGb: tUsed else: ""), caption = "in use", name = "Memory in use").clicked:
              showGb = not showGb
              tap()
          row([-1, -1]):
            legendDot(c, "Memory", tSubtitle)
            legendDot(swapInk, "Swap and zram", tSwapLine)
      risen(1):
        row([-1, -1, -1]):
          statTile("Available", tAvail, availFrac, goodColor())
          statTile("Cached", tCached, cachedFrac, infoColor())
          statTile("Swap used", tSwap, swapPct / 100, warnColor())
      risen(2):
        surfaceCard("The last minute"):
          cardTrailing:
            pill(if usedPct >= 88: "Tight" elif usedPct >= 72: "Busy" else: "Comfortable", c,
                 if usedPct >= 72: nfWarning else: nfCheck)
          # (on a fixed scale, 0 to 100 %: a small change stays small)
          trendChart(trend, 0, 100, version = sampleNo, color = c,
                     name = "Memory in use over the last minute")   # (gliding while it is used)
      risen(3):
        surfaceCard:
          rangeBar([Band(upTo: 72, label: "Comfortable"), Band(upTo: 88, label: "Busy"),
                    Band(upTo: 100, label: "Tight")], usedPct, 0)

proc detailsPage() =
  scrollPage("dhakira:details"):
    largeTitle("Details", "What the kernel says")
    if cur == nil: skeletonRows(6, lines = 1, picture = false)
    else:
      # (each row's words given as they are kept: a tuple taken apart, or an `if` of two texts,
      # copies them each frame)
      tableGroup("Swap and zram", "Without root Android hides some of these from apps."):
        if tSwaps.len == 0: discard tableRow("Swap areas", tSwapAreas, glyph = nfDatabase)
        for i in 0 ..< tSwaps.len:
          withId(i): discard tableRow(tSwaps[i][0], tSwaps[i][1], glyph = nfDatabase)
        discard tableRow("zram", tZram, glyph = nfMicrochip)
        discard tableRow("Swappiness", tSwappy, glyph = nfSliders)
        if tPressure.len > 0: discard tableRow("Pressure", tPressure, glyph = nfBolt)
      tableGroup("Memory"):
        if memRows.len > 0:
          for i in 0 ..< memRows.len:
            withId(i): discard tableRow(memRows[i][0], memRows[i][1])
        else:
          discard tableRow("In use", tUsed)
          discard tableRow("Available", tAvail)
          discard tableRow("Cached", tCached)
          discard tableRow("Total", tTotal)
      tableGroup("Storage", "A nearly full storage slows a phone more than a little memory does."):
        for i in 0 ..< tVolumes.len:
          withId(i): discard tableRow(tVolumes[i][0], subtitle = tVolumes[i][1], glyph = nfHdd,
                                      meter = tVolumes[i][2], meterColor = tone(tVolumes[i][2] * 100))
      tableGroup("Device"):
        discard tableRow("Running for", tUptime)
        if tableRow("Memory settings", "", taChevron, glyph = nfCog).clicked: openSystemSettings(sspMemory)

proc swapPage() =
  # (root: asked once, off the frame -- its answer brings the next frame; then each command, its
  # answer as a toast)
  if root == 1:
    let r = runAsRoot("root", "id -u")
    if r.state != adWaiting:
      root = if r.state == adDone and r.code == 0: 2 else: 3
      if buzz: discard haptic(if root == 2: hSuccess else: hTap)
  if working.len > 0:
    let r = runAsRoot(working, workCmd)
    if r.state != adWaiting:
      let ok = r.state == adDone and r.code == 0
      toast(if ok: working & ": done" elif r.output.len > 0: r.output.splitLines[^1] else: "It did not work",
            title = if ok: "Dhakira" else: working)
      working = ""
      tileState("swap", ok and workCmd.contains("swapon"), "")
  let busy = working.len > 0
  let gbs = Sizes[clamp(sizeAt, 0, Sizes.high)]
  scrollPage("dhakira:swap"):
    largeTitle("Swap", "Real swap needs root")
    risen(0):
      noticeCard(nfShield, "No app can add swap without root",
                 "Turning swap on is the kernel's swapon call, and Android gives it to root alone. " &
                 "An app that says otherwise only fills the storage. Here it is done for real, or not at all.")
    tableGroup("Root access"):
      discard tableRow("This device", ["Not checked", "Asking...", "Rooted", "No root"][root],
                       glyph = if root == 2: nfUnlock else: nfLock,
                       tint = if root == 2: goodColor() elif root == 3: badColor() else: Color())
      if tableButton("Check Root Access", enabled = root != 1):
        root = if canRunAsRoot(): 1 else: 3
    tableGroup("Swap file", "A file of this size at " & SwapFile & "."):
      discard segmented(["1 GB", "2 GB", "4 GB", "8 GB"], sizeAt, enabled = not busy)
      space(dp(8), scaled = false)
      if slideToConfirm(keptText(gbs, "Slide to make " & $gbs & " GB of swap"), enabled = root == 2 and not busy):
        tap()
        run("Swap file", "swapoff " & SwapFile & " 2>/dev/null; dd if=/dev/zero of=" & SwapFile & " bs=1048576 count=" &
            $(gbs * 1024) & " && chmod 600 " & SwapFile & " && mkswap " & SwapFile & " && swapon " & SwapFile)
      busyBar(busy, name = "Working")             # (a light crossing a bar until it is done)
      if canRunAtBoot() and tableSwitch("Turn swap on at start", atStart, glyph = nfPower, enabled = root == 2):
        if not runAtBoot(atStart): atStart = runsAtBoot()
      if tableButton("Remove Swap File", destructive = true, enabled = root == 2 and not busy): removeOpen = true
      removeFrom = ui.lastRect
    tableGroup("Swappiness", "How readily the kernel moves idle memory to swap. Android's zram likes 60 to 100."):
      row([-1, 44]):
        discard slider(wantSwappy, 0, 200, enabled = root == 2 and not busy)
        label keptText(wantSwappy, $wantSwappy), bold = true
      if tableButton("Apply", enabled = root == 2 and not busy and cur != nil and wantSwappy != cur.swappiness):
        run("Swappiness", "echo " & $wantSwappy & " > /proc/sys/vm/swappiness")
  case actionSheet(removeOpen, "", ["Remove Swap File"], destructive = 0, anchor = removeFrom,
                   message = "Swap is turned off and the file deleted.")
  of 0: run("Remove", "swapoff " & SwapFile & "; rm -f " & SwapFile)
  else: discard

proc appsPage() =
  scrollPage("dhakira:apps"):
    largeTitle("Apps", "What each holds in memory")
    if not canListProcesses():
      noticeCard(nfLock, "Android shows an app its own memory alone",
                 "On a rooted phone Dhakira reads every app's memory and swap through root.")
    elif apps.len == 0: skeletonRows(6, lines = 1, picture = false)
    else:
      tableGroup("The most memory", "Memory and swap, read every ten seconds."):
        for i in 0 ..< apps.len:
          withId(i): discard tableRow(apps[i].name, apps[i].memory, subtitle = apps[i].swapped,
                                      meter = apps[i].frac, meterColor = tone(apps[i].frac * 400))

proc settingsPage() =
  scrollPage("dhakira:settings"):
    largeTitle("Settings")
    tableGroup("Colors"):
      if segmented(["As the system", "Light", "Dark"], mode): tap()
    tableGroup("Read the numbers every"):
      if segmented(["1 s", "2 s", "5 s"], every): setMonitorInterval(Intervals[every])
    tableGroup("", "A notice once when 92 % of the memory is in use."):
      discard tableSwitch("Warn when memory is tight", warn, glyph = nfWarning)
      discard tableSwitch("Haptics", buzz, glyph = nfBolt)
    if canRunService():
      tableGroup("", "Its numbers in a notification while the window is closed, and the warning."):
        if tableSwitch("Keep watching in the background", watching, glyph = nfEye): watch(watching)
    tableGroup(""):
      if tableRow("About Dhakira", Version, taChevron, glyph = nfInfo).clicked: aboutOpen = true
  bottomSheet(aboutOpen, "Dhakira " & Version):
    paragraph("An honest memory monitor. It shows what the memory, swap and zram are doing, " &
              "and makes real swap only where the device is rooted.")
    space(dp(6), scaled = false)
    label "Developed by Sultan Al Isaiee @foxoman", bold = true
    if link("www.foxoman.net"): discard openUrl("https://www.foxoman.net")
    label "Made with Retro Nim UI", color = secondaryText()
    space(dp(10), scaled = false)
    if button("Done", accent = true): aboutOpen = false

# ---- the app ---------------------------------------------------------------------------------------

uiLook = lookHarmony
appNavBars = true
# (light or dark as the system goes, or as chosen: the kit changes over with a cross-fade)
schemePair(lightScheme, darkScheme, followSystem = mode == 0, useDark = mode == 2)
startMonitor(Intervals[clamp(every, 0, Intervals.high)])  # (each sample wakes the window: sampleWakes)
if watching: watch(true)

app "Dhakira", 400, 820, version = Version, id = "net.foxoman.dhakira":
  schemePair(lightScheme, darkScheme, followSystem = mode == 0, useDark = mode == 2)
  keepState("dhakira.page", page)
  keepState("dhakira.mode", mode)
  keepState("dhakira.every", every)
  keepState("dhakira.size", sizeAt)
  keepState("dhakira.buzz", buzz)
  keepState("dhakira.warn", warn)
  keepState("dhakira.watch", watching)
  setProcessInterval(if page == 3: 10_000 else: 0)   # (every app's memory: read while its page shows)
  takeSample()
  for a in notificationActions():
    if a.tag == "service" and a.action == "Stop":
      watching = false
      watch(false)
  if bottomNav([(nfHome, "Overview"), (nfList, "Details"), (nfServer, "Swap"), (nfThLarge, "Apps"),
                (nfCog, "Settings")], page, transition = ptSlide): tap()
  navPages(page):                          # (the page going and the page coming slide together)
    case navPage
    of 0: overviewPage()
    of 1: detailsPage()
    of 2: swapPage()
    of 3: appsPage()
    else: settingsPage()
  if closeRequested() and not serviceRunning(): stopMonitor()
