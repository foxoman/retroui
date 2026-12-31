## Retro Task Manager -- what the computer is doing: every program with
## its share of the processor, the memory and the disk (end one, or it
## with all it started; give it another priority), the processor's, the
## memory's, the disks' and the network's graphs, the programs that start
## with the system, the network's connections, and the last week's
## history. What Argus taught about doing it lightly is here: the system
## is read on a thread of its own, the graphs move their picture instead
## of drawing it again, the lists draw only the rows on the screen, and
## the system is read less often while nobody looks.
##
## Linux, Windows, macOS, Termux (a BSD: what its Linux /proc shows); an
## Android app sees its own process, the memory, the storage, the network
## and the battery (Android shows an app no other).
##
##   nimble taskman                  (nim c -r -d:release examples/taskman.nim)
##   nimble taskmanapk               (an APK)
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, times, os, math, tables]
import retroui
import retroui/[sysmon, system]

const
  AppTitle = "Retro Task Manager"
  AppVersion* = "1.0.6"
  AppId = "RetroTaskManager"
  IconPng = staticRead("assets/taskman-icon.png")

type
  Page = enum pgProcesses, pgPerformance, pgStartup, pgNetwork, pgHistory

const
  pageNames = ["Processes", "Performance", "Startup", "Network", "History"]
  pageItems = ["&Processes", "P&erformance", "&Startup", "&Network", "&History"]
    ## (View's items: a letter each)
  speeds = [500, 1000, 4000]          ## (how often the system is read, ms)
  speedNames = ["&High (twice a second)", "&Normal (every second)",
                "&Low (every 4 seconds)", "&Paused"]

var
  page = pgProcesses
  query = ""
  sel = -1                             ## the row selected in the list shown
  selKey: tuple[pid: int; started: float] = (-1, 0.0)   ## ... the process it is
  sortCol = 2
  sortDesc = true
  shown: seq[int32]                    ## the processes in the list, sorted, filtered: each its
                                       ## place in `current`'s (0.99.22: none copied a sample)
  shownOf = -1.0                       ## (the sample they come from)
  speed = 1                            ## 0 high, 1 normal, 2 low, 3 paused
  perfSel = 0                          ## the resource on the Performance page
  perfListW = 230
  status = ""
  statusAt = 0.0
  askEnd = false
  askTree = false
  aboutOpen = false
  propsOpen = false
  propsOf: ProcInfo
  startup: seq[StartupItem]
  startupSel = 0
  startupRead = -1e9
  conns: seq[Connection]
  connsWhy = ""
  connsRead = -1e9
  connSel = 0
  names: Table[int, string]            ## the programs' names by their ids (for the connections)
  namesOf = -1
  histRange = 0                        ## 0 the last hour, 1 the day, 2 the week
  hist: seq[HistoryPoint]
  histLabels: seq[string]              ## (its times as text, made when it is read)
  histRead = -1e9
  histFile = ""
  lastRecorded = 0.0
  current: Sample                      ## the sample shown (kept while paused)
  sampleNo = 0                         ## grows with each new sample (the graphs move)
  recent: seq[HistoryPoint]            ## the last minutes, for the graphs
  procCols = @[column("Name", 190), numberColumn("PID", 64), numberColumn("CPU", 58),
               numberColumn("Memory", 86), numberColumn("Disk", 86), numberColumn("Threads", 62),
               column("User", 90), column("Status", 72)]
  phoneCols = @[column("Name", 150), numberColumn("CPU", 54), numberColumn("Memory", 78)]
  startCols = @[checkColumn("On", 36), column("Name", 180), column("Command", 320),
                column("For", 76)]
  connCols = @[column("Protocol", 70), column("Local", 180), column("Remote", 180),
               column("State", 96), column("Program", 150), numberColumn("PID", 60)]

const phoneOf = [0, 2, 3]              ## (the phone's columns: name, CPU, memory)

# (0.99.20: made once a sample, not once a frame -- between samples a frame makes nothing)
var
  cellText: seq[array[8, string]]      ## (the list's cells as text, row by row)
  compactNow = false                   ## (the phone's columns: the cells' callbacks read it)
  barOf: (float, float, bool, int, bool) ## (what the status bar's parts were made from)
  barParts: array[4, string]

proc say(s: string) =
  status = s
  statusAt = epochTime()

proc interval(): int =
  ## How often the system is read: as asked, every 5 seconds while the
  ## window is minimized, the app put away (a phone) or paused -- nobody
  ## looks.
  if speed == 3 or ui.paused or ui.hidden: 5000 else: speeds[speed]

# ---- the processes ------------------------------------------------------------------------------

proc stateName(c: char): string =
  case c
  of 'R': "Running"
  of 'S': "Sleeping"
  of 'D': "Waiting"
  of 'T', 't': "Stopped"
  of 'Z': "Ended"
  of 'I': "Idle"
  else: ""

proc pct(v: float): string =
  if v < 0: "" elif v < 0.05: "0" elif v < 10: formatFloat(v, ffDecimal, 1) else: $int(v + 0.5)

proc shownAt(r: int): ptr ProcInfo =
  ## (row `r`'s process, in the sample shown)
  addr current.processes[shown[r]]

proc cellInto(p: ProcInfo; col: int; into: var string) =
  ## (a cell's text written over the one it had: a sample makes no text where it can)
  into.setLen(0)
  case col
  of 0: into.add p.name
  of 1: into.addInt p.pid
  of 2:
    if p.cpu < 0: discard
    elif p.cpu < 0.05: into.add '0'
    elif p.cpu < 10: into.addNumber(p.cpu, 1, thousands = false)
    else: into.addInt int(p.cpu + 0.5)
  of 3: into.addBytesText p.memory
  of 4: (if p.readRate + p.writeRate > 0: into.addRateText(p.readRate + p.writeRate))
  of 5: (if p.threads > 0: into.addInt p.threads)
  of 6: into.add p.user
  else: into.add stateName(p.state)

proc makeCells() =
  cellText.setLen(shown.len)
  for r in 0 ..< shown.len:
    for c in 0 .. 7: cellInto(shownAt(r)[], c, cellText[r][c])

proc findSelected() =
  sel = -1
  for r in 0 ..< shown.len:
    let p = shownAt(r)
    if p.pid == selKey.pid and p.started == selKey.started: sel = r

proc before(a, b: ProcInfo): bool =
  ## (the list's order: the column sorted by, then the id)
  var c = case sortCol
          of 0: cmpIgnoreCase(a.name, b.name)
          of 1: cmp(a.pid, b.pid)
          of 2: cmp(a.cpu, b.cpu)
          of 3: cmp(a.memory, b.memory)
          of 4: cmp(a.readRate + a.writeRate, b.readRate + b.writeRate)
          of 5: cmp(a.threads, b.threads)
          of 6: cmp(a.user, b.user)
          else: cmp(a.state, b.state)
  if c == 0: c = cmp(a.pid, b.pid)
  if sortDesc: c = -c
  c < 0

proc sortShown() =
  # (in place, Shell's sort -- `sort` makes a list for its merges -- the rows' places moved, not
  # the processes: 0.99.22)
  var gap = shown.len div 2
  while gap > 0:
    for i in gap ..< shown.len:
      let t = shown[i]
      var j = i
      while j >= gap and before(current.processes[t], current.processes[shown[j - gap]]):
        shown[j] = shown[j - gap]
        j -= gap
      shown[j] = t
    gap = gap div 2

proc refreshShown(s: Sample) =
  ## The list from a sample (`current`): filtered, sorted, the selection kept on the
  ## same process (an id is used again: with its start time).
  shown.setLen(0)
  if s == nil: return
  let q = if query.len == 0 and ui.composing.len == 0: "" else: withWord(query).strip.toLowerAscii   # (nothing made: no search)
  for i, p in s.processes.mpairs:
    if q.len == 0 or q in p.name.toLowerAscii or q in $p.pid or q in p.user.toLowerAscii or
       q in p.command.toLowerAscii:
      shown.add int32(i)
  sortShown()
  makeCells()
  findSelected()
  shownOf = s.at

proc selected(): ProcInfo =
  if sel in 0 ..< shown.len: shownAt(sel)[] else: ProcInfo(pid: -1)

proc endSelected(tree: bool) =
  let p = selected()
  if p.pid < 0: return
  if smokeOn():
    # (random input ends nothing: one night it ended the shell that ran it)
    say("A smoke run: " & p.name & " is left running")
    return
  let err = if tree: endProcessTree(p) else: endProcess(p)
  say(if err.len == 0: (if tree: "Ended " & p.name & " and what it started" else: "Ended " & p.name)
      else: "Could not end " & p.name & ": " & err)

proc prioritize(nice: int) =
  let p = selected()
  if p.pid < 0: return
  if smokeOn():
    say("A smoke run: " & p.name & " keeps its priority")
    return
  let err = setPriority(p, nice)
  say(if err.len == 0: p.name & ": its priority changed" else: "Could not: " & err)

proc copyProcess(p: ProcInfo) =
  putClipboardText(p.name & "\t" & $p.pid & "\t" & pct(p.cpu) & "\t" & bytesText(p.memory) &
                   (if p.command.len > 0: "\t" & p.command else: ""))
  say("Copied: " & p.name)

proc showProperties(p: ProcInfo) =
  propsOf = p
  propsOpen = true

proc processKeys() =
  ## (the keys the menu shows: Delete, Ctrl+C, Alt+Enter -- not while
  ## typing in the search box)
  if not canInput() or ui.keyUsed or ui.takesText: return
  let p = selected()
  if p.pid < 0: return
  case ui.key
  of KeyDelete:
    askEnd = true
    ui.keyUsed = true
  of KeyC:
    if CtrlPressed in ui.mods:
      copyProcess(p)
      ui.keyUsed = true
  of KeyEnter:
    if AltPressed in ui.mods:
      showProperties(p)
      ui.keyUsed = true
  else: discard

proc processMenu() =
  let p = selected()
  if menuItem("&End task", "Del", enabled = p.pid >= 0): askEnd = true
  if menuItem("End process &tree", enabled = p.pid >= 0): askTree = true
  menuSeparator()
  submenu "Set &priority":
    for (name, nice) in [("&High", -10), ("&Above normal", -5), ("&Normal", 0),
                         ("&Below normal", 5), ("&Low", 10)]:
      if menuItem(name, checked = p.pid >= 0 and p.nice == nice, enabled = p.pid >= 0):
        prioritize(nice)
  menuSeparator()
  if menuItem("Open file &location", enabled = p.exe.len > 0): revealFile(p.exe)
  if menuItem("&Copy", "Ctrl+C", enabled = p.pid >= 0): copyProcess(p)
  if menuItem("P&roperties", "Alt+Enter", enabled = p.pid >= 0): showProperties(p)

proc procCellInto(r, c: int; into: var string) =
  ## (a cell of the list: its text made with the sample)
  into.setLen 0
  if r < cellText.len: into.add cellText[r][if compactNow: phoneOf[c] else: c]

proc procCellStyle(r, c: int): CellStyle =
  ## (a busy process: its CPU cell yellower the busier)
  let col = if compactNow: phoneOf[c] else: c
  if r < shown.len and col == 2 and shownAt(r).cpu >= 1:
    let k = clamp(shownAt(r).cpu / 50, 0.0, 1.0)
    CellStyle(bg: color(255, uint8(255 - int(k * 60)), uint8(200 - int(k * 130))))
  else: CellStyle()

proc processesPage(s: Sample) =
  let compact = isCompact()
  row:
    if searchBox(query, "Search processes", w = (if compact: 0 else: dp(260))):
      refreshShown(s)
    if not compact:
      spring()
      if button("&End task", enabled = sel in 0 ..< shown.len, w = dp(96)): askEnd = true
  compactNow = compact
  # (the columns themselves, not a copy: a copy of a seq a frame is made anew)
  let cols = if compact: addr phoneCols else: addr procCols
  accessName "Processes"
  let ev = grid(cols[], shown.len, procCellInto, sel, height = -1,
                sortColumn = (if compact: max(0, phoneOf.find(sortCol)) else: sortCol),
                sortDescending = sortDesc, typeToEdit = false, style = procCellStyle)
  if ev.selChanged and sel in 0 ..< shown.len:
    selKey = (shownAt(sel).pid, shownAt(sel).started)
  if ev.sorted:
    sortCol = if compact: phoneOf[clamp(ev.sortColumn, 0, phoneOf.high)] else: ev.sortColumn
    sortDesc = ev.sortDescending
    sortShown()
    makeCells()
    findSelected()
  if ev.activated and sel in 0 ..< shown.len: showProperties(shownAt(sel)[])
  contextMenu: processMenu()
  if s != nil and not s.seesAll:
    label "This system shows an app its own processes only."

# ---- performance ---------------------------------------------------------------------------------

proc detail(name, value: string) =
  row([140, -1]):
    label name
    label value, bold = true

proc topOf(values: openArray[float]; least: float): float =
  ## (the top of a graph of bytes a second: a power of two over the most,
  ## so the graph is drawn again only when the most goes past it)
  var most = least
  for v in values: most = max(most, v)
  pow(2.0, ceil(log2(most * 1.1)))

# (0.99.22: the Performance page's texts and graphs made once a sample -- and when another resource
# is picked --, each written over the last: between samples a frame makes nothing)
type PerfKind = enum pkCpu, pkMemory, pkDisk, pkNet, pkBattery
var
  perfOf = (-1, -1, false)             ## (the sample, the resource and the look they were made for)
  perfRes: seq[tuple[kind: PerfKind; at: int; name, value: string]]   ## the resources (`at`: which)
  perfItems, perfItemsCompact: seq[string]   ## ... as the list and the phone's list show them
  perfDetails: seq[tuple[name, value: string]]
  perfDetailN = 0                      ## (how many of `perfDetails` are shown)
  perfCaption = ""                     ## (the big graph's caption)
  perfGraph: seq[float]                ## the big graph's last 60 values ...
  perfTop = 100.0                      ## ... and its top
  coreGraphs: seq[seq[float]]          ## each core's
  coreKeys: seq[string]

template put(s: var string; body: untyped) =
  s.setLen(0)
  body

proc addPct(s: var string; v: float) =
  if v < 0: discard
  elif v < 0.05: s.add '0'
  elif v < 10: s.addNumber(v, 1, thousands = false)
  else: s.addInt int(v + 0.5)

proc addTwo(s: var string; n: int) =
  if n < 10: s.add '0'
  s.addInt n

proc addUptime(s: var string; t: float) =
  let d = int(t) div 86400
  if d > 0: (s.addInt d; s.add " d ")
  s.addTwo((int(t) div 3600) mod 24)
  s.add ':'
  s.addTwo((int(t) div 60) mod 60)
  s.add ':'
  s.addTwo(int(t) mod 60)

proc resAt(i: int): var tuple[kind: PerfKind; at: int; name, value: string] =
  if perfRes.len <= i: perfRes.setLen(i + 1)
  perfRes[i]

proc nextDetail(): var tuple[name, value: string] =
  if perfDetails.len <= perfDetailN: perfDetails.setLen(perfDetailN + 1)
  inc perfDetailN
  perfDetails[perfDetailN - 1]

template detailOf(n: string; body: untyped) =
  block:
    let d = addr nextDetail()
    d.name.put: d.name.add n
    template it: untyped = d.value
    d.value.put: body

proc graphFrom(into: var seq[float]; kind: PerfKind; core = -1) =
  ## (the last 60 values of one resource, oldest first, written over `into`)
  let first = max(0, recent.len - 60)
  into.setLen(recent.len - first)
  for i in first ..< recent.len:
    let p = addr recent[i]
    into[i - first] = case kind
      of pkCpu: (if core < 0: max(0.0, p.cpu)
                 elif core < p.cores.len: max(0.0, p.cores[core]) else: 0.0)
      of pkMemory: p.memPercent
      of pkDisk: p.diskRate
      of pkNet: p.netRate
      of pkBattery: 0.0

proc perfMake(s: Sample) =
  ## (the page's texts and graphs, for this sample and the resource picked)
  var n = 0
  block:
    let r = addr resAt(n)
    r.kind = pkCpu
    r.name.put: r.name.add "CPU"
    r.value.put: (r.value.addPct s.cpu; r.value.add " %")
    inc n
  block:
    let r = addr resAt(n)
    r.kind = pkMemory
    r.name.put: r.name.add "Memory"
    r.value.put: (r.value.addBytesText s.memUsed; r.value.add " / "; r.value.addBytesText s.memTotal)
    inc n
  for i, d in s.disks.mpairs:
    let r = addr resAt(n)
    r.kind = pkDisk
    r.at = i
    r.name.put: (r.name.add "Disk "; r.name.add d.name)
    r.value.put: (r.value.addPct d.busy; r.value.add " %")
    inc n
  for i, nt in s.nets.mpairs:
    let r = addr resAt(n)
    r.kind = pkNet
    r.at = i
    r.name.put: (r.name.add "Network "; r.name.add nt.name)
    r.value.put: r.value.addRateText(nt.rxRate + nt.txRate)
    inc n
  if s.battery >= 0:
    let r = addr resAt(n)
    r.kind = pkBattery
    r.name.put: r.name.add "Battery"
    r.value.put: (r.value.addInt s.battery; r.value.add " %";
                  (if s.charging: r.value.add ", charging"))
    inc n
  perfRes.setLen(n)
  perfItems.setLen(n)
  perfItemsCompact.setLen(n)
  for i in 0 ..< n:
    perfItems[i].put: (perfItems[i].add perfRes[i].name; perfItems[i].add '\t'; perfItems[i].add perfRes[i].value)
    perfItemsCompact[i].put: (perfItemsCompact[i].add perfRes[i].name; perfItemsCompact[i].add "  ";
                              perfItemsCompact[i].add perfRes[i].value)
  perfSel = clamp(perfSel, 0, n - 1)
  # (the resource picked: its graphs and details)
  perfDetailN = 0
  let r = addr perfRes[perfSel]
  graphFrom(perfGraph, r.kind)
  case r.kind
  of pkCpu:
    if coreKeys.len != s.cores.len:
      coreKeys.setLen(s.cores.len)
      for i in 0 ..< s.cores.len: coreKeys[i].put: (coreKeys[i].add "core"; coreKeys[i].addInt i)
    coreGraphs.setLen(s.cores.len)
    for i in 0 ..< s.cores.len: graphFrom(coreGraphs[i], pkCpu, i)
    detailOf("Utilization"): (it.addPct s.cpu; it.add " %")
    var mhz = 0
    for c in s.cores: mhz = max(mhz, c.mhz)
    if mhz > 0: detailOf("Speed"): (it.addNumber(mhz / 1000, 2, thousands = false); it.add " GHz")
    detailOf("Processes"): it.addInt s.processes.len
    if s.threadCount > 0: detailOf("Threads"): it.addInt s.threadCount
    detailOf("Cores"): it.addInt s.cores.len
    if s.uptime > 0: detailOf("Up time"): it.addUptime s.uptime
  of pkMemory:
    perfCaption.put: perfCaption.addBytesText s.memTotal
    detailOf("In use"): it.addBytesText s.memUsed
    detailOf("Available"): it.addBytesText s.memAvailable
    if s.memCached > 0: detailOf("Cached"): it.addBytesText s.memCached
    if s.swapTotal > 0: detailOf("Swap"): (it.addBytesText s.swapUsed; it.add " / "; it.addBytesText s.swapTotal)
    detailOf("Total"): it.addBytesText s.memTotal
  of pkDisk:
    if r.at < s.disks.len:
      let d = addr s.disks[r.at]
      perfTop = topOf(perfGraph, 1048576)
      perfCaption.put: perfCaption.addRateText(d.readRate + d.writeRate)
      detailOf("Active time"): (it.addPct d.busy; it.add " %")
      detailOf("Reading"): it.addRateText d.readRate
      detailOf("Writing"): it.addRateText d.writeRate
    for v in s.volumes.mitems:
      detailOf(v.path): (it.addBytesText(v.total - v.free); it.add " used of "; it.addBytesText v.total)
  of pkNet:
    if r.at < s.nets.len:
      let nt = addr s.nets[r.at]
      perfTop = topOf(perfGraph, 65536)
      perfCaption.put: perfCaption.addRateText(nt.rxRate + nt.txRate)
      detailOf("Receiving"): it.addRateText nt.rxRate
      detailOf("Sending"): it.addRateText nt.txRate
      detailOf("Received"): it.addBytesText nt.rxTotal
      detailOf("Sent"): it.addBytesText nt.txTotal
  of pkBattery:
    detailOf("Charge"): (it.addInt s.battery; it.add " %")
    detailOf("Charging"): it.add(if s.charging: "yes" else: "no")

proc perfDetail(s: Sample) =
  if perfOf[1] != perfSel:               # (picked in the list this frame)
    perfMake(s)
    perfOf[1] = perfSel
  let r = addr perfRes[perfSel]
  heading r.name, 2
  case r.kind
  of pkCpu:
    liveGraph("cpu", perfGraph, sampleNo, h = dp(150), label = "% Utilization", caption = "60 seconds")
    if s.cores.len > 1:
      # each core, small
      let per = min(s.cores.len, if isCompact(): 4 else: 8)
      let w = max(dp(40), (available() - (per - 1) * Gap) div per)
      var i = 0
      while i < coreGraphs.len:
        row:
          for k in i ..< min(i + per, coreGraphs.len):
            liveGraph(coreKeys[k], coreGraphs[k], sampleNo, w = w, h = dp(44), step = 2)
        i += per
  of pkMemory:
    liveGraph("mem", perfGraph, sampleNo, h = dp(150), color = color(150, 110, 255),
              label = "Memory in use", caption = perfCaption, fillUnder = true)
  of pkDisk:
    liveGraph("disk", perfGraph, sampleNo, maxValue = perfTop, h = dp(150),
              color = color(90, 210, 90), label = "Read and written (every disk)", caption = perfCaption)
  of pkNet:
    liveGraph("net", perfGraph, sampleNo, maxValue = perfTop, h = dp(150),
              color = color(255, 170, 50), label = "Received and sent (every network)",
              caption = perfCaption)
  of pkBattery:
    progress(s.battery / 100)
  if r.kind != pkBattery: space()
  for i in 0 ..< perfDetailN: detail perfDetails[i].name, perfDetails[i].value

proc performancePage(s: Sample) =
  if s == nil:
    label "Reading the system..."
    return
  let compact = isCompact()
  if perfOf != (sampleNo, perfSel, compact):
    perfMake(s)
    perfOf = (sampleNo, perfSel, compact)
  if compact:
    discard combo(perfItemsCompact, perfSel)
    perfDetail(s)
  else:
    split(perfListW, -1, 140, 240):
      discard listbox(perfItems, perfSel, rows = -1, tabs = [dp(110)])
    do:
      perfDetail(s)

# ---- startup, network, history --------------------------------------------------------------------

proc startupPage() =
  if epochTime() - startupRead > 10:
    startup = startupItems()
    startupRead = epochTime()
  if startup.len == 0:
    paragraph "Nothing starts with the system here for this app to show (on a phone, " &
              "the system decides)."
    return
  accessName "Programs that start with the system"
  let ev = grid(startCols, startup.len,
                proc (r, c: int): string =
                  if r >= startup.len: ""
                  else:
                    case c
                    of 0: (if startup[r].enabled: "1" else: "0")
                    of 1: startup[r].name
                    of 2: startup[r].command
                    else: (if startup[r].forAll: "Everyone" else: "You"),
                startupSel, height = -1, typeToEdit = false)
  proc flip(i: int) =
    let it = startup[i]
    let err = setStartupEnabled(it, not it.enabled)
    say(if err.len == 0: it.name & (if it.enabled: " no longer starts" else: " starts again") &
          " with the system"
        else: it.name & ": " & err)
    startupRead = -1e9
  if ev.toggled and ev.row in 0 ..< startup.len: flip(ev.row)
  contextMenu:
    let ok = startupSel in 0 ..< startup.len
    if menuItem(if ok and startup[startupSel].enabled: "&Disable" else: "&Enable",
                enabled = ok and startup[startupSel].canChange):
      flip(startupSel)
    if menuItem("Open file &location", enabled = ok and fileExists(startup[startupSel].where)):
      revealFile(startup[startupSel].where)

proc networkPage(s: Sample) =
  if epochTime() - connsRead > (if speed == 3: 1e9 else: 3.0):
    (conns, connsWhy) = connections()
    connsRead = epochTime()
  if connsWhy.len > 0:
    paragraph connsWhy
  if s != nil and namesOf != sampleNo:
    # (the programs' names by their ids: once a sample, not once a frame)
    namesOf = sampleNo
    names.clear()
    for p in s.processes: names[p.pid] = p.name
  accessName "Connections"
  discard grid(connCols, conns.len,
               proc (r, c: int): string =
                 if r >= conns.len: ""
                 else:
                   let k = conns[r]
                   case c
                   of 0: k.proto
                   of 1: k.local
                   of 2: k.remote
                   of 3: k.state
                   of 4: names.getOrDefault(k.pid)
                   else: (if k.pid >= 0: $k.pid else: ""),
               connSel, height = -1, typeToEdit = false)

var histUse, histMoved: array[2, seq[float]]   ## (the charts' series: CPU and memory, disks and network)

proc historyPage() =
  let span = [3600.0, 86400.0, 7 * 86400.0][histRange]
  row:
    label "Show:"
    if combo(["The last hour", "The last day", "The last week"], histRange, w = dp(160)):
      histRead = -1e9
    spring()
  if epochTime() - histRead > 10:
    hist = loadHistory(histFile, epochTime() - span)
    histRead = epochTime()
    histLabels.setLen(0)
    let fmt = if histRange < 2: "HH:mm" else: "ddd HH:mm"
    for p in hist: histLabels.add fromUnixFloat(p.at).local.format(fmt)
    # (0.99.22: the charts' series made when the history is read, not each frame)
    for k in 0 .. 1:
      histUse[k].setLen(hist.len)
      histMoved[k].setLen(hist.len)
    for i, p in hist.mpairs:
      histUse[0][i] = p.cpu.float
      histUse[1][i] = p.memPercent
      histMoved[0][i] = p.diskRate / 1048576
      histMoved[1][i] = p.netRate / 1048576
  if hist.len < 2:
    paragraph "The history fills while Retro Task Manager runs (a point every 5 seconds, " &
              "kept for 7 days)."
    return
  lineChart(histUse, histLabels,
            names = ["CPU %", "Memory %"], h = max(dp(160), remainingH() div 2 - Gap),
            title = "Processor and memory")
  lineChart(histMoved, histLabels,
            names = ["Disk MB/s", "Network MB/s"], h = max(dp(160), remainingH()),
            title = "Disks and network")

# ---- the window ------------------------------------------------------------------------------------

proc menus() =
  menubar:
    menu "&File":
      if menuItem("E&xit", "Alt+F4"): requestClose()
    menu "&Options":
      submenu "&Update speed":
        for i, n in speedNames:
          if menuItem(n, checked = speed == i):
            speed = i
            setMonitorInterval(interval())
    menu "&View":
      for p in Page:
        if menuItem(pageItems[ord(p)], checked = page == p): page = p
    menu "&Help":
      if menuItem("&About Retro Task Manager..."): aboutOpen = true

proc propsDialog() =
  dialog propsOpen, propsOf.name & " Properties", 460:
    detail "Process id", $propsOf.pid
    detail "Started by", $propsOf.ppid
    if propsOf.user.len > 0: detail "User", propsOf.user
    if propsOf.started > 0:
      detail "Started", fromUnixFloat(propsOf.started).local.format("yyyy-MM-dd HH:mm:ss")
    detail "Processor time", formatFloat(propsOf.cpuSeconds, ffDecimal, 1) & " s"
    detail "Memory", bytesText(propsOf.memory)
    if propsOf.threads > 0: detail "Threads", $propsOf.threads
    detail "Priority", $propsOf.nice
    if propsOf.exe.len > 0: detail "File", propsOf.exe
    if propsOf.command.len > 0:
      label "Command line:"
      paragraph propsOf.command
    row:
      spring()
      if button("OK", isDefault = true, w = dp(80)): propsOpen = false

proc dialogs() =
  # (0.99.21: their texts made only while they are open -- each frame before, closed too)
  if askEnd:
    case msgBox(askEnd, AppTitle, "End " & selected().name & "?\n\nWhat it has not saved is lost.",
                ["&End task", "Cancel"], miWarning)
    of 1: endSelected(false)
    else: discard
  if askTree:
    case msgBox(askTree, AppTitle, "End " & selected().name & " and every program it started?",
                ["&End process tree", "Cancel"], miWarning)
    of 1: endSelected(true)
    else: discard
  if propsOpen: propsDialog()
  aboutBox(aboutOpen, AppTitle, AppVersion,
           ["What the computer is doing: the programs, the processor, the memory, the disks, " &
            "the network, what starts with the system, and the last week.",
            "Copyright (c) 2026 Sultan Al Isaiee. MIT licence."],
           tagline = "What the computer is doing", iconPng = IconPng, glyph = pxGauge,
           whatsNew = ["1.0.6: the processes it cannot look into no longer each keep a little memory",
                       "1.0.5: View's pages each with a letter of its own (Processes and Performance " &
                       "had the same)"],
           credits = ["What Argus (github.com/Ray-lea/Argus) shows, and how lightly it " &
                      "does it, taught this one."])

proc takeNewSample() =
  ## (the newest sample, when there is one: the graphs move, the list
  ## follows; every 5 seconds a point of the history written)
  let s = latestSample()
  if s == nil or (current != nil and s.at == current.at): return
  if s.at - lastRecorded >= 5:
    appendHistory(histFile, s)
    lastRecorded = s.at
  if speed == 3 and current != nil: return          # (paused: what is shown stays)
  current = s
  monitorHistoryInto(recent)
  inc sampleNo
  refreshShown(s)

proc taskmanFrame*() =
  ## One frame of the program (between `beginFrame` and `endFrame`).
  if stoppedFrame(): return
  captionBar()
  setMonitorInterval(interval())
  takeNewSample()
  let s = current
  menus()
  let portrait = isCompact()
  if portrait:
    var nav = ord(page)
    if bottomNav([(pxDetails, "Processes"), (pxChart, "Performance"), (pxApp, "Startup"),
                  (pxGlobe, "Network"), (pxHistory, "History")], nav):
      page = Page(nav)
  else:
    let saying = status.len > 0 and epochTime() - statusAt < 6
    let key = ((if s != nil: s.at else: -1.0), statusAt, saying, speed, s != nil and s.stale)
    if key != barOf:
      barOf = key
      barParts[0] = if saying: status
                    elif s != nil: "Processes: " & $s.processes.len
                    else: "Reading the system..."
      barParts[1] = if s != nil and s.cpu >= 0: "CPU " & pct(s.cpu) & " %" else: ""
      barParts[2] = if s != nil and s.memTotal > 0:
                      "Memory " & $int(s.memUsed.float * 100 / s.memTotal.float) & " %" else: ""
      barParts[3] = if s != nil and s.stale: "Not read: the last numbers" elif speed == 3: "Paused" else: ""
    statusbar(barParts)
  guarded("Retro Task Manager " & AppVersion):
    if portrait:
      panel:
        case page
        of pgProcesses: processesPage(s)
        of pgPerformance: performancePage(s)
        of pgStartup: startupPage()
        of pgNetwork: networkPage(s)
        of pgHistory: historyPage()
    else:
      let pAt = addr keptCopy(page, ord(page))   # (kept: a copy made here moves)
      template p: untyped = pAt[]
      tabs p, pageNames:
        case Page(p)
        of pgProcesses: processesPage(s)
        of pgPerformance: performancePage(s)
        of pgStartup: startupPage()
        of pgNetwork: networkPage(s)
        of pgHistory: historyPage()
      page = Page(p)
  dialogs()
  if page == pgProcesses and not askEnd and not askTree and not propsOpen: processKeys()
  # (0.99.35: no wake of its own -- each sample wakes the window as it comes, `sampleWakes`; this
  # one, every half interval, was half the frames of the app left alone)

proc taskmanStart*() =
  histFile = dataDir(AppId) / "history.bin"
  try: createDir(dataDir(AppId)) except OSError: discard
  startMonitor(interval())
  windowIcon = windowIconFromPng(IconPng)
  reportedVersion = AppVersion
  reportedVersion = AppVersion           # (for a fault's report)
  startApp(AppTitle, 780, 560)

proc taskmanStop*() =
  stopMonitor()
  stopApp()

proc main() =
  taskmanStart()
  while beginFrame():
    taskmanFrame()
    endFrame()
  taskmanStop()

when isMainModule and not declared(taskmanUnderTest): main()
