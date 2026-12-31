# (the notifications of a web page: `notify.nim` includes this; see its
# documentation)

import uirelays/services
from std/strutils import splitLines

var badgeNow = 0

proc jsonText(s: string): string =
  result = "\""
  for c in s:
    case c
    of '"': result.add "\\\""
    of '\\': result.add "\\\\"
    of '\n': result.add "\\n"
    of '\r', '\t': result.add ' '
    of '\0' .. '\x08', '\x0b', '\x0c', '\x0e' .. '\x1f': discard
    else: result.add c
  result.add '"'

proc iconProgress*(value: float): bool {.discardable.} =
  ## (0.99.47; a page's, 0.99.59) How far something is (0..1), a ring filling on the tab's icon; less
  ## than 0 takes it away.
  systemCall("icon.progress", if value < 0: "-1" else: $min(value, 1.0)) == "1"

proc notifyAvailable*(): bool =
  ## The browser shows notifications and the user did not refuse them.
  systemCall("notify.allowed", "") notin ["no", "denied", "\0"]

proc notify*(title, body: string; app = ""; icon = ""; tag = "";
             actions: openArray[string] = []; progress = -1.0; ongoing = false;
             silent = false; inPlace = false; channel = ""): bool {.discardable.} =
  ## A notification of the browser (it asks the user the first time). `actions` (0.99.59): its buttons,
  ## two in most browsers, shown by the page's service worker (`retrokit web` writes it; not Firefox's
  ## nor Safari's, which show it without them); what was pressed comes to `notificationActions`, the page
  ## opened for it when it was closed -- left where it is with `inPlace`. `progress` and `ongoing` are left
  ## out: a page's have no bar (`iconProgress`: the tab's).
  if title.len == 0 and body.len == 0: return false
  var acts = ""
  for a in actions: acts.add (if acts.len > 0: "," else: "") & jsonText(a[0 ..< min(a.len, 60)])
  systemCall("notify", "{\"title\":" & jsonText(title[0 ..< min(title.len, 120)]) &
             ",\"body\":" & jsonText(body[0 ..< min(body.len, 600)]) &
             ",\"tag\":" & jsonText(tag) & (if silent or progress >= 0: ",\"silent\":true" else: "") &
             (if inPlace: ",\"stay\":true" else: "") & (if acts.len > 0: ",\"actions\":[" & acts & "]" else: "") &
             "}") == "1"

type NotifyImportance* = enum
  ## (0.99.43) How much a channel's notifications ask for (`notifyChannel`; Android's).
  niLow, niDefault, niHigh

proc notifyChannel*(id, name: string; importance = niDefault; sound = true; badge = true;
                    about = ""): bool {.discardable.} = false
  ## (0.99.43) A channel of the app's own: Android's (a page has none).

proc notifyChannels*(): seq[string] = discard
  ## (0.99.43) The app's channels: Android's (a page has none).

proc removeNotifyChannel*(id: string) = discard
  ## (0.99.43) Android's (a page has none).

proc notificationsShown*(): seq[string] = discard
  ## (0.99.43) The tags of the app's notifications shown now: Android's (a page's unknown).

proc notificationActions*(): seq[tuple[tag, action: string]] =
  ## The buttons of the page's notifications pressed since it was last asked (`notify`'s `actions`,
  ## 0.99.59), taken: the notification's tag and the button's text. Ask each frame, the first ones too.
  for line in systemCall("notify.actions", "").splitLines:
    let i = line.find('\t')
    if i >= 0: result.add (line[0 ..< i], line[i + 1 .. ^1])

proc clearNotification*(tag = "") =
  ## Takes the notification with `tag` away.
  discard systemCall("notify.close", tag)

proc setBadge*(count: int) =
  ## The count on the installed app's icon (where the browser can).
  let c = max(0, count)
  if c == badgeNow: return
  badgeNow = c
  discard systemCall("badge", $c)

proc badgeCount*(): int = badgeNow
  ## The count `setBadge` set last.

proc notifyWait*(timeoutMs = 3000): bool = true
  ## (a page hands notifications over at once)
