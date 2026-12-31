# Phone controls

[The guide](../controls.md) · Before: [App parts](app-parts.md) · Next: [Files](files.md)

What phones have and desktops can use as well (`retroui/mobile`, brought by `import retroui`):
a navigation bar, a tab bar, a side menu, rows in groups, a search bar, picker wheels, a number
with - and +, page dots, rows with actions behind them, an action sheet, a bottom sheet, a
popover, an alert and more. They are drawn in every look and work with the mouse, the keys,
fingers and screen readers. Each control's pictures show Classic -- as it is, on a touch screen,
in a dark scheme -- and then the phone's looks: **Gloss**, iOS 6's glossy look; **Glass**, as
phones draw them now -- the default on Android and iOS (in Glass Light, Glass Dark when the phone
is dark; 0.95, Gloss before). In a scheme that is not Gloss's own the bars, the tab bar
and the side menu take that scheme's colors (Dusk below); `MobileStyle` gives them colors and
sizes of the app's own.

A page of a phone app is these controls one under another, as below: the tab bar first (it
takes the window's foot), then the navigation bar, the search bar, the groups of rows. The same
code is a computer's window in Classic.

## A phone's page: navBar, searchBar, tableGroup, bottomNav

The phone controls together, as an app's page is made of them: `bottomNav` first -- the places at the window's foot --, then `navBar` (here with the side menu's button, `menu = true`, and Edit), `searchBar`, and `tableGroup`s of `tableRow`s (an icon on its tile, a count, a chevron: it leads to a page) and a `tableSwitch`. On a tablet the rows go down the left and the page chosen beside them (`tableRow(selected = true)`). Gloss in Dusk shows a scheme that is not Gloss's own coloring its bars and tab bar.

| Gloss | Glass |
|---|---|
| ![A phone's page: navBar, searchBar, tableGroup, bottomNav: Gloss](../controls/phonepage-gloss.png) | ![A phone's page: navBar, searchBar, tableGroup, bottomNav: Glass](../controls/phonepage-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![A phone's page: navBar, searchBar, tableGroup, bottomNav: Gloss, dark](../controls/phonepage-gloss-dark.png) | ![A phone's page: navBar, searchBar, tableGroup, bottomNav: Harmony](../controls/phonepage-harmony.png) |

| Gloss, Dusk | Glass, Dusk |
|---|---|
| ![A phone's page: navBar, searchBar, tableGroup, bottomNav: Gloss, Dusk](../controls/phonepage-gloss-dusk.png) | ![A phone's page: navBar, searchBar, tableGroup, bottomNav: Glass, Dusk](../controls/phonepage-glass-dusk.png) |

```nim
var pageFind = ""
var pageTab = 0
var pageAlerts = true

discard bottomNav([(nfInbox, "Mail"), (nfSearch, "Search"), (nfCog, "Settings")],
                  pageTab)
case navBar("Mailboxes", menu = true, action = "Edit")
of npBack:
  discard
of npAction:
  discard
of npNone:
  discard
searchBar(pageFind, "Search mail")
tableGroup("Inboxes"):
  if tableRow("All Inboxes", "", taChevron, glyph = nfInbox,
              tint = color(38, 110, 220), count = "3").clicked:
    discard
  discard tableRow("Flagged", "", taChevron, glyph = nfFlag,
                   tint = color(236, 136, 24))
tableGroup("Settings", "Kept as they are changed."):
  tableSwitch("New Mail Alerts", pageAlerts, glyph = nfBell,
              tint = color(220, 60, 50))
  discard tableRow("Signature", "Sent from my phone", taChevron)
```

**API**

```nim
proc navBar*(title: string; back = ""; action = ""; enabled = true; done = false;
             menu = false; cancel = ""; actionEnabled = true): NavPick
```

A phone's navigation bar, the width of the row: the page's `title` in the middle, bold;
a Back button before it (`back`: its label, a chevron before it; "" for none) and a
button after it (`action`). Returns what was pressed. Alt+Left is Back too. Classic: a
raised bar; Glass: the title bar's, its buttons' labels in the highlight; Gloss:
the glossy blue-gray bar, white title, bordered buttons, Back with a point. `done`: the
action is the one that finishes the page (Done, Save): blue in Gloss.
`menu` (with no `back`): the button at its start is three lines -- the app's `sideMenu` --
and returns `npBack`. (With a `PageStack`, `pageHeader` says Back by itself.) `cancel` (with
no `back`): a plain button at its start -- Cancel on a sheet that asks for something, with
Done or Save as `action` -- returning `npBack`. `actionEnabled` false: the button at its end
grayed (Done until the form is filled).

```nim
proc bottomNav*(items: openArray[(string, string)]; sel: var int;
                badges: openArray[string]; search = -1; transition = ptNone): bool {.discardable.}
```

`bottomNav` with a badge on the places that have news: a number in a red capsule at the top
of the glyph ("3" unread; "" none). Numbers only, as the guide says -- for what the user
would like to know of but needn't see at once. `search`: the place that is search -- with
the glass effect a round button of its own at the bar's end, apart from the others.

```nim
proc bottomNav*(items: openArray[(string, string)]; sel: var int;
                transition = ptNone): bool {.discardable.}
```

The navigation bar of a phone app at the bottom of the window: a glyph
and a label per place (`[(nfHome, "Home"), (nfSearch, "Search")]`).
Call it before the content (like `statusbar`). True when `sel` changed.
While the on-screen keyboard is up it is left out, as phone apps leave it (`keyboardUp`).
`transition` (0.99.32): how `navPages` changes the pages it draws -- faded, slid.

```nim
proc searchBar*(s: var string; placeholder = "Search"; cancel = "Cancel"): bool {.discardable.}
```

A phone's search bar, the width of the row: the search box on its bar, and while it has
the keys or text, `cancel` beside it -- it empties the box and lets the keyboard go ("":
none). True when the text changed. Gloss: the steel-blue bar, a capsule in it.

```nim
template tableGroup*(header, footer: string; body: untyped)
```

Rows (`tableRow`, `tableSwitch`, `tableButton`) in a group, as a phone's settings show
them: `header` over it, `footer` (a note) under it. Gloss: a white rounded group with a gray
line round it on the window, a line between its rows; Glass: a rounded card;
Classic: a sunk white field.

```nim
template tableGroup*(header: string; body: untyped)
```

A group of rows with a header and no footer (see the other `tableGroup`).

```nim
proc tableRow*(title: string; detail = ""; accessory = taNone; glyph = ""; subtitle = "";
               enabled = true; key = ""; picture: Bitmap = nil; tint = Color();
               selected = false; count = ""; meter = NaN; meterColor = Color(); lines = 1): TableHit
```

A row of a `tableGroup`: an icon (`glyph`, an icon font's -- Gloss and Glass draw it white
on a rounded tile, gray or `tint`) or a `picture` (a cover, a face: square, its corners
rounded), its `title`, a gray
`subtitle` under it, a `detail` at its end (Gloss: in its blue-gray, as values were
written), and an `accessory` -- a chevron (it leads to another page), a check mark (the
one chosen) or an info button. A click, a tap, Enter or Space: `clicked`; the info
button: `info`. `key`: its own id (rows of the same title). `selected`: the row whose
page is shown beside the list (a tablet's): drawn chosen -- Gloss's blue. `count`: a
number in a capsule before the end ("3" unread; Gloss: iOS 6's slate gray, white on it).
A right click or a finger held on it: `menu` -- the app shows what can be done to it (an
`actionSheet`). `meter` (0.99.32): a thin bar that full (0..1) before its end, gliding to it
(`meterBar`), in `meterColor` -- a drive's room used. (0.99.51) `lines`: the title and the subtitle go on
in as many lines at most, the row as tall as they need (1: cut short with "..."). All three texts come in
the interface's language where the app's words have them (`setUiLanguage`, `tr`), as a `tableButton`'s:
what your app has no words for -- a name, a date -- stays as it is.

```nim
proc tableSwitch*(title: string; v: var bool; glyph = ""; subtitle = ""; enabled = true;
                  tint = Color()): bool {.discardable.}
```

A row of a `tableGroup` with a switch at its end (Wi-Fi, Airplane Mode): a click or a tap
on the row or the switch flips it, Space too. True when `v` changed. (0.99.59) Words too long for
the row go on in a second line and a third, the row as tall as they need: none under the switch.

## navBar

A phone's navigation bar: the page's title in the middle, Back before it, a button after it. Alt+Left is Back too. In Gloss the glossy blue-gray bar with bordered buttons; in Glass the buttons are their labels in the highlight. With Glass's modern glass effect the bar, a `searchBar` under it and the status bar are one band of glass over the content: a plain panel or a `pageView` right under it runs on up under it, and what scrolls up there shows through it blurred (`glassBandAbove`, `glassBandFace`); its buttons are glass, and what is under it takes no tap there.

| Gloss | Glass |
|---|---|
| ![navBar: Gloss](../controls/navbar-gloss.png) | ![navBar: Glass](../controls/navbar-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![navBar: Gloss, dark](../controls/navbar-gloss-dark.png) | ![navBar: Harmony](../controls/navbar-harmony.png) |

```nim
case navBar("Order 1042", back = "Orders", action = "Edit")
of npBack:
  discard
of npAction:
  discard
of npNone:
  discard
```

**API**

```nim
proc navBar*(title: string; back = ""; action = ""; enabled = true; done = false;
             menu = false; cancel = ""; actionEnabled = true): NavPick
```

A phone's navigation bar, the width of the row: the page's `title` in the middle, bold;
a Back button before it (`back`: its label, a chevron before it; "" for none) and a
button after it (`action`). Returns what was pressed. Alt+Left is Back too. Classic: a
raised bar; Glass: the title bar's, its buttons' labels in the highlight; Gloss:
the glossy blue-gray bar, white title, bordered buttons, Back with a point. `done`: the
action is the one that finishes the page (Done, Save): blue in Gloss.
`menu` (with no `back`): the button at its start is three lines -- the app's `sideMenu` --
and returns `npBack`. (With a `PageStack`, `pageHeader` says Back by itself.) `cancel` (with
no `back`): a plain button at its start -- Cancel on a sheet that asks for something, with
Done or Save as `action` -- returning `npBack`. `actionEnabled` false: the button at its end
grayed (Done until the form is filled).

## appBar

The look's bar with the app's own controls on it (0.99.45) -- a reader's tool buttons and a title of two lines, a search box --: laid out as its body says, on the bar's face from one side of the pane to the other and up to the bars over it (`bleed`, the band `navBar` takes), as tall as its controls. The kit's labels and tool buttons on it take its ink (`barInk()`, `hereInk()`): white on Gloss's bar -- and what has a face of its own on it, a search box, a button, a chip, keeps the ink of that face (0.99.46). In a pane it reaches the pane's own edges, with a little air over and under its controls. `appBar(key, tools = true)`: a pane's tools on a tool bar's face.

| Gloss | Glass |
|---|---|
| ![appBar: Gloss](../controls/appbar-gloss.png) | ![appBar: Glass](../controls/appbar-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![appBar: Gloss, dark](../controls/appbar-gloss-dark.png) | ![appBar: Harmony](../controls/appbar-harmony.png) |

```nim
appBar:
  row([0, -1, 0, 0]):
    discard toolButton(nfChevronLeft, "Back")
    col(0):
      label("A reader made in Nim", bold = true)
      label("news.example.com · 3 h")
    discard toolButton(nfShare, "Share")
    discard toolButton(nfBookmark, "Save")
```

**API**

```nim
template appBar*(body: untyped)
```

(0.99.45) The look's bar with the app's own controls on it -- a reader's five tool buttons and
a title of two lines, a search box, a menu --: laid out as the body says (a `row`), on the
bar's face from one side of the pane to the other and up to the bars over it (`bleed`), its
height the controls' own. Words on it are in its ink (`barInk()`; the kit's labels and tool
buttons take it by themselves). `navBar` is the bar of a title, Back and one action.

```nim
appBar:
  row([0, -1, 0, 0]):
    if toolButton(nfChevronLeft, "Back"): back()
    label(story.title)
    if toolButton(nfShare, "Share"): share()
    if toolButton(nfBookmark, "Save", checked = saved): save()
```

```nim
template appBar*(key: string; tools: bool; body: untyped)
```

(0.99.45) An `appBar` of its own `key` (two on a page); `tools`: a pane's tools, on a tool
bar's face.

```nim
proc beginAppBar*(key = ""; tools = false)
```

(0.99.45) Starts an `appBar`.

```nim
proc endAppBar*()
```

(0.99.45) Ends a `beginAppBar`: its height kept for the next frame's face.

```nim
proc barInk*(): Color
```

(0.99.45) The color of words on the bar being drawn (`appBar`): white on Gloss's dark one, the
page's text in the flat looks; the text's outside one. (0.99.46: `hereInk`, by its name on
a bar.)

```nim
proc bleed*(cell: Rect): Rect
```

A bar placed at the content's own edges, drawn from one side of the window to the other, up
to the bars over it or to the cell before it -- as a phone's bars are, `navBar`'s and
`appBar`'s (0.99.45: the app's own bands sized as theirs). (0.99.46) In a pane -- a column of a
`row`, a side of a `split`, a panel -- to the pane's own edges, each side by itself: a reader's
bar beside a list had a gap at each end. `cell` as it is where neither side is an edge (a card's).

## wheelPicker

A phone's picker wheel: the items round a drum, the one chosen in the band across its middle. Drag it -- let go fast and it spins on, slowing, and stops on a row --, click a row, turn the mouse wheel; Up and Down, Page Up and Down, Home and End, a letter. A long list (years, numbers) is made as it shows: `wheelPicker(count, proc (i: int): string = ..., sel)`.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![wheelPicker, normal](../controls/wheelpicker-normal.png) | ![wheelPicker, touch screen](../controls/wheelpicker-touch-screen.png) | ![wheelPicker, dark scheme](../controls/wheelpicker-dark-scheme.png) |

More states:

| Keyboard focus | Disabled |
|---|---|
| ![wheelPicker, keyboard focus](../controls/wheelpicker-keyboard-focus.png) | ![wheelPicker, disabled](../controls/wheelpicker-disabled.png) |

In the newer looks:

| Gloss | Glass |
|---|---|
| ![wheelPicker: Gloss](../controls/wheelpicker-gloss.png) | ![wheelPicker: Glass](../controls/wheelpicker-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![wheelPicker: Gloss, dark](../controls/wheelpicker-gloss-dark.png) | ![wheelPicker: Harmony](../controls/wheelpicker-harmony.png) |

```nim
var portion = 1

wheelPicker(["Small", "Medium", "Large", "Family", "Party"], portion,
            label = "Size")
```

**API**

```nim
proc wheelPicker*(items: openArray[string]; sel: var int; rows = 5; w = 0; enabled = true;
                  key = ""; label = ""): bool {.discardable.}
```

A phone's picker wheel: `items` round a drum, `sel` in the band across its middle, `rows`
of them showing (odd). Drag it -- let go fast and it spins on, slowing, and stops on a row
--, click a row to bring it to the band, turn the mouse wheel; the keys: Up and Down, Page
Up and Down, Home and End, a letter (the next item that starts with it). `w`: its width
(0: the widest item's). `key`: its own id (wheels made in a loop); `label`: the name a
screen reader says. True when `sel` changed (when it comes to rest on another row).

```nim
proc wheelPicker*(count: int; item: proc (i: int): string; sel: var int; rows = 5; w = 0;
                  enabled = true; key = ""; label = ""): bool {.discardable.}
```

A wheel of `count` items made as they show (`item(i)`): a long list (years, numbers)
needs no seq of them. As the other `wheelPicker`; give `w` (else it is measured from the
first, the last and the chosen item).

## dateWheels, timeWheels

A day and a time as a phone picks them: wheels side by side -- the day, the month and the year in the order `dateStyle` writes them (a day the month has not becomes its last); the hour and the minute (by a step; 1 to 12 and AM/PM with `hours12`).

| Gloss | Glass |
|---|---|
| ![dateWheels, timeWheels: Gloss](../controls/datewheels-gloss.png) | ![dateWheels, timeWheels: Glass](../controls/datewheels-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![dateWheels, timeWheels: Gloss, dark](../controls/datewheels-gloss-dark.png) | ![dateWheels, timeWheels: Harmony](../controls/datewheels-harmony.png) |

```nim
var trip = date(2026, 11, 25)
var tripHour = 9
var tripMinute = 30

row:
  dateWheels(trip)
  timeWheels(tripHour, tripMinute, minuteStep = 5)
```

**API**

```nim
proc dateWheels*(d: var Date; years = 1900 .. 2100; enabled = true): bool {.discardable.}
```

A day as a phone picks one: wheels for the day, the month and the year side by side, in
the order `dateStyle` writes them. True when `d` changed. (A day the month has not --
31 with April -- becomes its last.)

```nim
proc timeWheels*(h, m: var int; minuteStep = 1; hours12 = false; enabled = true): bool {.discardable.}
```

A time as a phone picks one: wheels for the hour (0 to 23; or 1 to 12 and AM/PM with
`hours12`) and the minute (by `minuteStep`). True when it changed.

```nim
template wheelGroup*(body: untyped)
```

Wheels side by side as one picker, the way phones show a day or a time: one frame round
them, one band across them (Classic: each in its own box).

```nim
wheelGroup:
  wheelPicker(sizes, size, w = dp(110))
  wheelPicker(colors, color, w = dp(90))
```

## quantity

A number between a - and a +, as a phone's stepper: how many in a basket, a text's size. Held, a button goes on; the arrow keys, + and -, Page Up and Down, Home and End; the wheel over it.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![quantity, normal](../controls/quantity-normal.png) | ![quantity, touch screen](../controls/quantity-touch-screen.png) | ![quantity, dark scheme](../controls/quantity-dark-scheme.png) |

More states:

| Keyboard focus | Disabled |
|---|---|
| ![quantity, keyboard focus](../controls/quantity-keyboard-focus.png) | ![quantity, disabled](../controls/quantity-disabled.png) |

In the newer looks:

| Gloss | Glass |
|---|---|
| ![quantity: Gloss](../controls/quantity-gloss.png) | ![quantity: Glass](../controls/quantity-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![quantity: Gloss, dark](../controls/quantity-gloss-dark.png) | ![quantity: Harmony](../controls/quantity-harmony.png) |

```nim
var basket = 3

row:
  label "Cups:"
  quantity(basket, 1, 12, label = "Cups")
```

**API**

```nim
proc quantity*(v: var int; lo, hi: int; step = 1; w = 0; enabled = true; label = ""): bool {.discardable.}
```

A number between a - and a + (a phone's stepper: how many in a basket, a text's size).
Click or tap either -- held, it goes on --; the keys: Up and Down (Right and Left too),
+ and -, Page Up and Down (ten steps), Home and End; the mouse wheel over it. `lo` and
`hi` bound it; `label`: the name a screen reader says. True when `v` changed.

## pageDots

A phone's page dots: one a page, the one shown filled. Click a dot, or either side of them for the page before or after; Left and Right, Home and End.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![pageDots, normal](../controls/pagedots-normal.png) | ![pageDots, touch screen](../controls/pagedots-touch-screen.png) | ![pageDots, dark scheme](../controls/pagedots-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![pageDots, keyboard focus](../controls/pagedots-keyboard-focus.png) |

In the newer looks:

| Gloss | Glass |
|---|---|
| ![pageDots: Gloss](../controls/pagedots-gloss.png) | ![pageDots: Glass](../controls/pagedots-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![pageDots: Gloss, dark](../controls/pagedots-gloss-dark.png) | ![pageDots: Harmony](../controls/pagedots-harmony.png) |

```nim
var shownPage = 1

pageDots(shownPage, 5)
```

**API**

```nim
proc pageDots*(page: var int; pages: int; enabled = true; label = "Page"): bool {.discardable.}
```

A phone's page dots, in the middle of the row: one a page, the one shown filled. Click a
dot for its page, either side of them for the page before or after; the keys: Left and
Right, Home and End. `page` from 0. True when it changed.

## cardShelf

A shelf of cards in a row the finger slides sideways, as phone apps show your playlists or what you played lately: a square picture with rounded corners each (or a glyph on a tint), its title and a gray line under it. Returns the one tapped; the wheel slides it too.

| Gloss | Glass |
|---|---|
| ![cardShelf: Gloss](../controls/cardshelf-gloss.png) | ![cardShelf: Glass](../controls/cardshelf-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![cardShelf: Gloss, dark](../controls/cardshelf-gloss-dark.png) | ![cardShelf: Harmony](../controls/cardshelf-harmony.png) |

```nim
var shelf: seq[ShelfCard] = @[("Morning Mix", "Playlist", Bitmap(nil), nfMusic),
                              ("Oud", "Playlist", Bitmap(nil), nfHeart),
                              ("Focus", "Playlist", Bitmap(nil), nfBook), (
    "Sohar Nights", "Playlist", Bitmap(nil), nfMoon)]

let tapped = cardShelf(shelf, "playlists")
if tapped >= 0:
  discard
```

**API**

```nim
proc cardShelf*(cards: openArray[ShelfCard]; key: string; side = 0;
                art: proc (i: int; r: Rect) {.closure.} = nil): int
```

A shelf of cards in a row the finger slides sideways, as phone apps show "your playlists"
or "recently played": each a square picture with rounded corners, its title and a gray line
under it; `side` its width (0: about a third of a phone's). Returns the one tapped (-1:
none). A wheel or Shift+wheel slides it too; the cards are read as buttons. A card with no
picture: `art` draws card `i`'s in `r` when it is given (its corners rounded), else its
glyph on a tint.

## pullRefresh

On a touch screen a page pulled down past its top, and let go, asks for fresh content: true once, a tap felt; while `refreshing` it stays open a little with a spinner turning. Its ends stretch under the finger and spring back, the thin scroll line flashes when it comes up with more than shows, and a hairline shows under its top once its content has gone up under it (`scrollHint`). Call it right after `beginPanel`.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![pullRefresh, normal](../controls/pullrefresh-normal.png) | ![pullRefresh, touch screen](../controls/pullrefresh-touch-screen.png) | ![pullRefresh, dark scheme](../controls/pullrefresh-dark-scheme.png) |

In the newer looks:

| Gloss | Glass |
|---|---|
| ![pullRefresh: Gloss](../controls/pullrefresh-gloss.png) | ![pullRefresh: Glass](../controls/pullrefresh-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![pullRefresh: Gloss, dark](../controls/pullrefresh-gloss-dark.png) | ![pullRefresh: Harmony](../controls/pullrefresh-harmony.png) |

```nim
var inboxLoading = true

beginPanel(-1, "inbox")
if pullRefresh(inboxLoading):
  inboxLoading = true
for m in ["Al Noor Trading", "Sohar Port", "Nizwa Dates"]:
  label m
endPanel()
```

**API**

```nim
proc pullRefresh*(refreshing: bool): bool
```

Inside a panel (right after `beginPanel`), on a touch screen: pulling its content down from
the top and letting go past a threshold asks for fresh content -- true once, with a tap felt.
While `refreshing` is true it stays pulled open a little, a spinner turning in the room, and
closes when it is false again. (Elsewhere: false, nothing drawn.)

## swipeRow

A list's row with actions behind it: swiped left (or dragged with the mouse) it slides aside and shows them; a tap on one picks it. Left, Right and Enter with the keys; a right click opens them as a menu. One row's actions show at a time. In an `editTableGroup` being edited it is edited as `tableRow`'s are: its minus, its Delete (`deleted`), its grip. `swipeActions(r, key, trailing, leading)` (0.99.38) puts the same behind any row the app draws itself -- a story, a card --, `leading` the actions a swipe to the right shows: draw the row at `area.face`, `area.action` and `area.lead` say what was picked.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![swipeRow, normal](../controls/swiperow-normal.png) | ![swipeRow, touch screen](../controls/swiperow-touch-screen.png) | ![swipeRow, dark scheme](../controls/swiperow-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![swipeRow, keyboard focus](../controls/swiperow-keyboard-focus.png) |

In the newer looks:

| Gloss | Glass |
|---|---|
| ![swipeRow: Gloss](../controls/swiperow-gloss.png) | ![swipeRow: Glass](../controls/swiperow-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![swipeRow: Gloss, dark](../controls/swiperow-gloss-dark.png) | ![swipeRow: Harmony](../controls/swiperow-harmony.png) |

```nim
var inbox = @["Al Noor Trading", "Sohar Port"]

for i in countdown(inbox.high, 0):
  let hit = swipeRow(inbox[i], ["Archive", "Delete"],
                     detail = "Invoice 104" & $i, glyph = nfEnvelope,
                     key = inbox[i])
  if hit.action == 1:
    inbox.delete(i)
```

**API**

```nim
proc swipeRow*(title: string; actions: openArray[string]; detail = ""; glyph = "";
               colors: openArray[Color] = []; back = Color(); key = ""): SwipeHit
```

A list's row with actions behind it, as phones have them (Archive, Delete): swiped
left -- or dragged with the mouse --, the row slides aside and shows them; a tap on one
picks it, a tap on the row closes them. With the keyboard: Left shows them (Right in a
right-to-left interface), Left and Right go along them, Enter picks, Esc hides them; a
right click (a long press) opens them as a menu too. `detail`: a second, gray line;
`glyph`: an icon before it (an icon font's); `colors`: the actions' (the last red when
none is given); `back`: the row's color (the window's). One row's actions show at a
time. `key`: its own id (rows of the same title). In edit mode (`editTableGroup`) it is
edited as `tableRow`'s are: its minus, its Delete (`deleted`), its grip (`tableMoved`),
no actions behind it meanwhile. (0.99.38) Any row of the app's own with actions behind it,
at its start too: `swipeActions`.

```nim
proc swipeActions*(r: Rect; key: string; trailing: openArray[string]; leading: openArray[string] = [];
                   colors: openArray[Color] = []; leadColors: openArray[Color] = [];
                   label = ""): SwipeArea
```

(0.99.38) Actions behind any row at `r` -- a card, a story's row, what the app draws --, as
`swipeRow`'s: swiped toward its start (dragged with the mouse) the row slides aside and shows
`trailing` at its end, toward its end `leading` at its start; a tap on one picks it (`action`,
`lead`), a tap on the row hides them. The keys and a right click (a long press, the actions as
a menu) as `swipeRow`'s. Draw the row's content after it, at `face`, over a fill of its own
(what shows behind it is the actions'); `pushClip(r)` keeps what slides out of `r` cut off.
`key`: the row's own id; `label`: what a screen reader says of it. One row's actions show at
a time.

```nim
let r = place(0, dp(72), fill = true)
let s = swipeActions(r, "story" & $story.id, ["Hide"], ["Save"])
pushClip(r)
fill(s.face, ui.theme.window)
drawStory(s.face, story)
popClip()
if s.lead == 0: save(story)
if s.action == 0: hide(story)
```

## swipeCommit

A row swiped to do something at once, as a phone's mail has it (0.99.45): dragged across -- with the mouse too -- its content goes with the finger and a band behind it names the action, gray until the finger is past two fifths of the row, then in its color (red toward the start, green toward the end by default), felt once; let go past that line -- `swipeLine(w)`: never more than 140 points away, on a tablet's wide row too (0.99.46) -- it is done (`done`: `sdLeft` the `trailing` action, `sdRight` the `leading` one), else it glides back. Draw the row's content at `face`. `swipeActions` shows buttons instead.

| Gloss | Glass |
|---|---|
| ![swipeCommit: Gloss](../controls/swipecommit-gloss.png) | ![swipeCommit: Glass](../controls/swipecommit-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![swipeCommit: Gloss, dark](../controls/swipecommit-gloss-dark.png) | ![swipeCommit: Harmony](../controls/swipecommit-harmony.png) |

```nim
var mailRead = false

let r = place(0, dp(64), fill = true)
let s = swipeCommit(r, "mail1", trailing = "Archive", leading = (
  if mailRead:
    "Unread"
  else:
    "Read"
  ))
pushClip(r)
fill(s.face, ui.theme.window)
text(s.face.x + dp(12), s.face.y + dp(10), "Al Noor Trading", ui.theme.text,
     true)
text(s.face.x + dp(12), s.face.y + dp(12) + FontH, "Invoice 1042 is paid",
     secondaryText())
popClip()
if s.done == sdRight:
  mailRead = not mailRead
```

**API**

```nim
proc swipeCommit*(r: Rect; key: string; trailing = ""; leading = ""; trailColor = Color();
                  leadColor = Color(); label = ""): SwipeCommit
```

(0.99.45) A row swiped to do something at once -- archive, mark read, save --, as a phone's
mail has it: dragged across (with the mouse too), its content goes with the finger and a band
behind it names the action, gray until the finger is past the line (two fifths of the row, 140
design pixels at most: `swipeLine`),
then in its color (`trailColor`: red, `leadColor`: green by default), felt once; let go past
it, it is done (`done`), else it glides back. `trailing`: swiped toward its start; `leading`:
toward its end; "" none that way. Draw the row's content after it, at `face`, over a fill of
its own, inside `pushClip(r)`. `swipeActions` shows buttons instead; offer the same actions
in the row's menu, for the keys and screen readers.

```nim
let r = place(0, dp(72), fill = true)
let s = swipeCommit(r, $story.id, trailing = "Hide", leading = "Save")
pushClip(r)
fill(s.face, ui.theme.window)
drawStory(s.face, story)
popClip()
if s.done == sdLeft: hide(story)
elif s.done == sdRight: save(story)
```

```nim
proc swipeLine*(w: int): int
```

(0.99.46) How far a row `w` wide is swiped before letting go does it: two fifths of it, 140
design pixels at the most -- on a tablet's wide list two fifths was a drag across half the
screen (Jamra).

## actionSheet

A phone's action sheet: what can be done to something, a button each -- the destructive one in red --, Cancel apart. On a phone it comes up from the bottom, elsewhere in the middle of the window; what is behind it dims. Esc, the phone's Back or a tap beside it cancel it.

| Gloss | Glass |
|---|---|
| ![actionSheet: Gloss](../controls/actionsheet-gloss.png) | ![actionSheet: Glass](../controls/actionsheet-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![actionSheet: Gloss, dark](../controls/actionsheet-gloss-dark.png) | ![actionSheet: Harmony](../controls/actionsheet-harmony.png) |

```nim
var shareOpen = true

case actionSheet(shareOpen, "Order 1042",
                 ["Send by mail", "Print", "Delete order"], destructive = 2)
of 0:
  discard
of 2:
  discard
else:
  discard
```

**API**

```nim
proc actionSheet*(open: var bool; title: string; actions: openArray[string]; destructive = -1;
                  cancel = "Cancel"; message = ""; anchor = Rect()): int
```

A phone's action sheet, shown while `open`: what can be done to something, a button each
-- the `destructive` one (Delete) in red --, Cancel apart under them. On a phone it comes
up from the bottom, elsewhere in the middle of the window; what is behind it dims. Returns
the action picked (and closes); -1 meanwhile, or when it was cancelled -- Cancel, Esc,
the phone's Back, a tap beside it. Up and Down go along its buttons. Gloss: white glossy
buttons on a dark sheet; Glass: its actions in a rounded card, Cancel in its own.
`anchor`: the control that opened it (its `ui.lastRect`) -- it comes out of it,
in a popover pointing at it, with no Cancel (a tap beside it is Cancel) and nothing behind
it dimmed, as a tablet's did and the glass effect's do everywhere.

## bottomSheet

A sheet that comes up from the bottom of the window, over the rest, with a handle and a title: filters, options, a short form. Esc, Back, a tap beside it or a drag of its top downward close it -- (0.99.44) it goes with the finger, the page behind lightening in step; let go past a third of its height or flicked down it slides away and closes, else it springs back. `sheetPlace()`: where it is now.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![bottomSheet, normal](../controls/bottomsheet-normal.png) | ![bottomSheet, touch screen](../controls/bottomsheet-touch-screen.png) | ![bottomSheet, dark scheme](../controls/bottomsheet-dark-scheme.png) |

```nim
var filtersOpen = true
var paidOnly = true
var filterCups = 2

label("Coffee near you", bold = true)
label "Al Mouj Roastery -- 0.4 km"
label "Bait Al Luban -- 1.2 km"
label "Dukkan Coffee -- 2.0 km"
bottomSheet(filtersOpen, "Filters"):
  checkbox "&Paid only", paidOnly
  row:
    label "Cups:"
    quantity(filterCups, 1, 12)
  if button("&Apply", isDefault = true):
    filtersOpen = false
```

**API**

```nim
template bottomSheet*(open: var bool; title: string; body: untyped)
```

A sheet that comes up from the bottom of the window while `open`, over the rest (dimmed),
with a handle and its `title` at its top: filters, options, a short form. The full width
on a phone, 560 pixels at most elsewhere. Esc, the phone's Back, a tap beside it or a
drag of its top downward close it.

```nim
proc sheetPlace*(): Rect
```

(0.99.44) Where the sheet drawn last is in the window -- as a finger drags it, where it is
now: something of the app's kept above it (a toast, a mini player).

## paneSheet

A page in a card that rises over one pane (0.99.47) -- a web page over a reader's story, a film's details over its list --, the pane beside it going on as it was; `bottomSheet` and `modalSheet` have the whole window. `paneSheet(open, key): page do: sheet`: the page stays seen behind the card, dimmed, taking no input. The card's top drawn down, a tap above it, Esc and the phone's Back close it. Lay a system's view in it (a web page, a video) once `paneSheetAt()` is 1: it has stopped moving. `paneSheetClosed(key)` (0.99.51) is true in the frame the user closed it; `paneSheetWide: ...` lays its block from side to side of the card, a picture's or a video's.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![paneSheet, normal](../controls/panesheet-normal.png) | ![paneSheet, touch screen](../controls/panesheet-touch-screen.png) | ![paneSheet, dark scheme](../controls/panesheet-dark-scheme.png) |

```nim
var linkOpen = true
var storiesW = 150

split(storiesW, 210, 120, 160):
  panel(210):
    for i in 1 .. 4:
      label "Story " & $i
do:
  paneSheet(linkOpen, "link"):
    panel(210):
      heading "Story 1"
      paragraph "The story goes on under the card, dimmed while it is up."
      if button("Open the &link"):
        linkOpen = true
  do:
    row([-1, 0]):
      label("example.com", bold = true)
      if toolButton(nfTimes, "Close"):
        linkOpen = false
    paragraph "The page's words, in a card of this pane alone."
```

**API**

```nim
template paneSheet*(open: var bool; key: string; page, sheet: untyped)
```

(0.99.47) A page in a card that rises over the pane it is called in -- a web page over a
reader's story, a film's details over its list --: `page` is what the pane shows, `sheet` what
is in the card. While it is `open` the page stays seen behind it, dimmed, taking no input; the
pane beside it goes on as it was (a `bottomSheet` has the whole window). The card's top drawn
down, a tap above it, Esc and the phone's Back close it. Its face is solid while a system's view
(a web page, a video) is in it; lay that in once `paneSheetAt()` is 1.

```nim
split(listW, -1, 240, 400):
  stories()
do:
  paneSheet(webOpen, "web"):
    story()
  do:
    row([-1, 0]):
      label(site, bold = true)
      if toolButton(nfTimes, "Close"): webOpen = false
    if paneSheetAt() >= 1: discard webView(url)

```
(0.99.49) Back and Esc in the page first, then the card: `if backFirst(webCanGoBack()): webGoBack()`
in the `sheet`. (0.99.51) `paneSheetClosed(key)`: the user just closed it. `paneSheetWide`: from side to side.

```nim
proc paneSheetAt*(): float
```

(0.99.47) Inside a `paneSheet`'s card: how far it has come up, 0 to 1. A system's view (a web
page, a video) is laid in it once it is 1: moved with the card every frame it would trail it.

```nim
proc paneSheetUnder*(open: bool; key: string): bool
```

(0.99.47, `paneSheet`'s) The pane's place noted for its card: true while the card shows, the
page under it then drawn without input.

```nim
proc beginPaneSheet*(open: var bool; key: string; gap = 28; solid = false): bool
```

(0.99.47) Starts a `paneSheet`'s card: true while it shows.

```nim
proc endPaneSheet*()
```

(0.99.47) Ends a `beginPaneSheet`.

```nim
proc paneSheetClosed*(key: string): bool
```

(0.99.51) The card of the `paneSheet` of this key was just closed by the user -- Back, Esc, a tap above it,
its top drawn down --, not by the app's own `open = false`: true for one frame, asked before the
`paneSheet` or after it. What was in it is stopped there: a page let go, a video.

```nim
template paneSheetWide*(body: untyped)
```

(0.99.51) In a `paneSheet`'s card: what goes from side to side and down to the end of it, without the card's
margins -- a web page, a picture, a map.

```nim
paneSheetWide:
  if paneSheetAt() >= 1: discard webView(url)
```

```nim
proc beginPaneSheetWide*(h = 0)
```

(0.99.51) Starts a place from one side of a `paneSheet`'s card to the other, `h` high (0: all there is under
what is in it so far): see `paneSheetWide`. Outside of a card the column's own width.

```nim
proc endPaneSheetWide*()
```

Ends a `beginPaneSheetWide`.

## popover

A bubble with an arrow to the control it is for, under it or over it as there is room: a few controls, a note. Esc or a click outside it closes it.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![popover, normal](../controls/popover-normal.png) | ![popover, touch screen](../controls/popover-touch-screen.png) | ![popover, dark scheme](../controls/popover-dark-scheme.png) |

```nim
var infoOpen = true
var infoAt: Rect

if button("Saved"):
  infoOpen = true
infoAt = ui.lastRect
popover(infoOpen, infoAt, 220):
  label "Saved two minutes ago"
  button("Copy link")
```

**API**

```nim
template popover*(open: var bool; anchor: Rect; width: int; body: untyped)
```

A bubble with an arrow to `anchor` -- the button that opened it (`ui.lastRect` right after
it) --, under it or over it as there is room, `width` pixels wide, while `open`: a few
controls or a note about it. Esc or a click outside it closes it.

## alertBox

A phone's alert: a title, a message, its buttons -- two side by side, more one under another. It waits for an answer: Enter presses the last button, Esc and Back its `cancel`; a tap beside it does nothing. Gloss: the dark blue glossy box of its time.

| Gloss | Glass |
|---|---|
| ![alertBox: Gloss](../controls/alertbox-gloss.png) | ![alertBox: Glass](../controls/alertbox-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![alertBox: Gloss, dark](../controls/alertbox-gloss-dark.png) | ![alertBox: Harmony](../controls/alertbox-harmony.png) |

```nim
var askOpen = true

case alertBox(askOpen, "Delete this order?", "It can't be brought back.",
              ["Cancel", "Delete"], cancel = 0)
of 1:
  discard
else:
  discard
```

**API**

```nim
proc alertBox*(open: var bool; title: string; message = ""; buttons: openArray[string] = ["OK"];
               cancel = -1): int
```

A phone's alert while `open`: a title, a message, its buttons -- two side by side, more one
under another. Returns the button pressed (and closes); -1 meanwhile. Enter presses the
last one (it has the keys first); Esc and the phone's Back press `cancel` (-1: they do
nothing); a tap beside it does nothing -- it waits for an answer. Gloss: the dark blue
glossy box of its time; Glass: frosted, its buttons in the highlight;
Classic: a 3.1 message box.

## tableGroup, tableRow, tableSwitch, tableButton

Rows in groups, as a phone's settings: a header over a group and a note under it; a row's icon, title, gray subtitle, a value at its end, a count in a capsule (`count`) and a chevron (it leads to a page), a check mark (the one chosen) or an info button of its own; a switch's row; a button's row (red: destructive). Gloss: white rounded groups, the values in the scheme's hue, the chosen row blue; Glass: rounded cards.

| Gloss | Glass |
|---|---|
| ![tableGroup, tableRow, tableSwitch, tableButton: Gloss](../controls/tablegroup-gloss.png) | ![tableGroup, tableRow, tableSwitch, tableButton: Glass](../controls/tablegroup-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![tableGroup, tableRow, tableSwitch, tableButton: Gloss, dark](../controls/tablegroup-gloss-dark.png) | ![tableGroup, tableRow, tableSwitch, tableButton: Harmony](../controls/tablegroup-harmony.png) |

```nim
var airplane = false

tableGroup "":
  tableSwitch("Airplane Mode", airplane, glyph = nfBolt)
  discard tableRow("Wi-Fi", "Home", taChevron, glyph = nfWifi)
  discard tableRow("Messages", "", taChevron, glyph = nfEnvelope, count = "3")
tableGroup("DNS", "Lookups go to the server chosen."):
  discard tableRow("Cloudflare", "12 ms", taCheck)
  discard tableRow("AdGuard", "", taInfo, subtitle = "Blocks ads")
tableGroup "":(discard tableButton("Reset Settings", destructive = true))
```

**API**

```nim
template tableGroup*(header, footer: string; body: untyped)
```

Rows (`tableRow`, `tableSwitch`, `tableButton`) in a group, as a phone's settings show
them: `header` over it, `footer` (a note) under it. Gloss: a white rounded group with a gray
line round it on the window, a line between its rows; Glass: a rounded card;
Classic: a sunk white field.

```nim
template tableGroup*(header: string; body: untyped)
```

A group of rows with a header and no footer (see the other `tableGroup`).

```nim
proc tableRow*(title: string; detail = ""; accessory = taNone; glyph = ""; subtitle = "";
               enabled = true; key = ""; picture: Bitmap = nil; tint = Color();
               selected = false; count = ""; meter = NaN; meterColor = Color(); lines = 1): TableHit
```

A row of a `tableGroup`: an icon (`glyph`, an icon font's -- Gloss and Glass draw it white
on a rounded tile, gray or `tint`) or a `picture` (a cover, a face: square, its corners
rounded), its `title`, a gray
`subtitle` under it, a `detail` at its end (Gloss: in its blue-gray, as values were
written), and an `accessory` -- a chevron (it leads to another page), a check mark (the
one chosen) or an info button. A click, a tap, Enter or Space: `clicked`; the info
button: `info`. `key`: its own id (rows of the same title). `selected`: the row whose
page is shown beside the list (a tablet's): drawn chosen -- Gloss's blue. `count`: a
number in a capsule before the end ("3" unread; Gloss: iOS 6's slate gray, white on it).
A right click or a finger held on it: `menu` -- the app shows what can be done to it (an
`actionSheet`). `meter` (0.99.32): a thin bar that full (0..1) before its end, gliding to it
(`meterBar`), in `meterColor` -- a drive's room used. (0.99.51) `lines`: the title and the subtitle go on
in as many lines at most, the row as tall as they need (1: cut short with "..."). All three texts come in
the interface's language where the app's words have them (`setUiLanguage`, `tr`), as a `tableButton`'s:
what your app has no words for -- a name, a date -- stays as it is.

```nim
proc tableSwitch*(title: string; v: var bool; glyph = ""; subtitle = ""; enabled = true;
                  tint = Color()): bool {.discardable.}
```

A row of a `tableGroup` with a switch at its end (Wi-Fi, Airplane Mode): a click or a tap
on the row or the switch flips it, Space too. True when `v` changed. (0.99.59) Words too long for
the row go on in a second line and a third, the row as tall as they need: none under the switch.

```nim
proc tableButton*(title: string; destructive = false; enabled = true): bool
```

A row of a `tableGroup` that does something at once (Sign Out, Reset): its title in the
middle -- red when `destructive`. True when clicked.

## tableItem, tableHeader

A row whose content is its body (0.99.45) -- a story's source, its headline, its points and comments --, as tall as it, pressed, chosen (`selected`, the page shown beside the list) and its line to the next drawn by the look as a `tableRow`'s; `read`: its words softer. The kit's labels in it take the row's ink, white on the highlight (`hereInk()`, `hereMuted()` for what the app draws itself, 0.99.46); controls in it take their own presses. `tableHeader(title)`: a header in a group's style alone, over cards.

| Gloss | Glass |
|---|---|
| ![tableItem, tableHeader: Gloss](../controls/tableitem-gloss.png) | ![tableItem, tableHeader: Glass](../controls/tableitem-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![tableItem, tableHeader: Gloss, dark](../controls/tableitem-gloss-dark.png) | ![tableItem, tableHeader: Harmony](../controls/tableitem-harmony.png) |

```nim
var storyOpen = 1

tableHeader("Top stories")
tableGroup "":
  for i, (site, head, meta) in [("news.example.com",
                                 "A reader for the news, made in Nim",
                                 "120 points · 48 comments"), (
      "blog.example.org", "Frames that wait for the glass",
      "86 points · 12 comments")]:
    let h = tableItem("story" & $i, storyOpen == i, i == 0):
      label(site)
      label(head, bold = true)
      label(meta)
    if h.clicked:
      storyOpen = i
```

**API**

```nim
template tableItem*(key: string; selected, read: bool; body: untyped): TableHit
```

(0.99.45) A row of a `tableGroup` (or a list of the app's own) whose content is the body --
a story's source line, its headline, its points and comments; a message with its sender --
laid out as the body says, the row as tall as it: pressed, `selected` (the page shown beside
the list) and the line between rows the look's, as `tableRow`'s. `read`: its words softer, a
story already read. The kit's labels in it take the row's ink (white on the highlight).
`key`: the row's own id. A click, a tap, Enter or Space: `clicked`; a right click or a finger
held: `menu`. Controls in it take their own presses. What a screen reader says of it, or a
row grayed: `beginTableItem(key, selected, read, enabled, label)` ... `endTableItem()`.

```nim
tableGroup(""):
  for s in stories:
    let h = tableItem($s.id, s.id == open, s.id in seen):
      label(s.site)
      paragraph(s.title)
      label($s.points & " points · " & $s.comments & " comments")
    if h.clicked: openStory(s)
```

```nim
template tableItem*(key: string; selected: bool; body: untyped): TableHit
```

(0.99.45) A `tableItem` not read.

```nim
template tableItem*(key: string; body: untyped): TableHit
```

(0.99.45) A `tableItem` neither chosen nor read.

```nim
proc beginTableItem*(key: string; selected = false; read = false; enabled = true; label = "")
```

(0.99.45) Starts a `tableItem`.

```nim
proc endTableItem*(): TableHit
```

(0.99.45) Ends a `beginTableItem`: what happened to the row.

```nim
proc tableHeader*(header: string)
```

(0.99.45) A header in a table group's style alone -- over a section of cards, not of rows
(Jamra drew an empty group for it): as `tableGroup`'s header, in the look's.

## feedRow

A row of a feed -- a story, a message, a post -- in one call (0.99.46): its content is the body, the row as tall as it; the look draws it held, under the pointer, `selected` (the page beside the list shows it), `read` (softer), `unread` (0.99.47: a dot of the highlight before it) and the line to the next. One call owns the press on it: a tap opens it (`clicked`), a swipe does `trailing` or `leading` at once (`done`), a hold or a right click lifts it with its `menu` (`action`), a scroll is the page's, and a button on it takes its own. The first argument tells the rows apart: the item's own id.

| Gloss | Glass |
|---|---|
| ![feedRow: Gloss](../controls/feedrow-gloss.png) | ![feedRow: Glass](../controls/feedrow-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![feedRow: Gloss, dark](../controls/feedrow-gloss-dark.png) | ![feedRow: Harmony](../controls/feedrow-harmony.png) |

```nim
var newsOpen = 0
var newsSaved = [false, true, false]

for i, (site, head) in [("news.example.com",
                         "A reader for the news, made in Nim"), (
    "blog.example.org", "Frames that wait for the glass"), ("lab.example.net",
    "A font with two scripts, one hand")]:
  let h = feedRow("news" & $i, selected = newsOpen == i, read = i == 2,
                  unread = i == 1, trailing = "Save", leading = "Hide",
                  menu = ["Save", "Copy link", "Share"]):
    row([-1, 0]):
      label(site, color = hereMuted())
      if toolButton(nfBookmark, "Save", checked = newsSaved[i]):
        newsSaved[i] = not newsSaved[i]
    label(head, bold = true)
  if h.clicked:
    newsOpen = i
  if h.done == sdLeft or h.action == 0:
    newsSaved[i] = true
```

**API**

```nim
macro feedRow*(args: varargs[untyped]): untyped
```

(0.99.46) A row of a feed -- a story, a message, a post -- whose content is the body, the row as
tall as it, in the look's own states: held, under the pointer, `selected` (the page beside the
list shows it), `read` (its words softer), `unread` (0.99.47: a dot in its margin, level with the
first thing laid in it; 0.99.49 `unreadLine = 1` the one after: a headline under its small
words), the line between rows. One call owns the press on it:
a tap opens it (`clicked`; Enter and Space too), a swipe does something at once (`trailing`
toward its start, `leading` toward its end: `done`), a hold -- or a right click -- lifts it with
its `menu` (`action`, `destructive` in red), and a scroll is the page's; who wins when is in
docs/hig.md, "One press, one owner". A button, a link, selectable text on it take their own
presses. A screen reader offers the swipes and the menu as actions. The first argument, its
`key`, tells the rows apart: the item's own (a story's id).

All its options, by name: `selected`, `read`, `unread`, `unreadLine`, `trailing`, `leading`, `menu`, `destructive`,
`enabled`, `label` (what a screen reader says), `plain` (no face and no line: a card of the
app's own), `trailColor`, `leadColor` -- `beginFeedRow`'s, `endFeedRow` for a body in pieces.

```nim
for i in feed(stories.len, news):
  let s = stories[i]
  let h = feedRow($s.id, selected = s.id == open, read = s.id in seen, trailing = "Save",
                  leading = "Hide", menu = ["Save", "Copy link", "Share"]):
    label(s.site, color = hereMuted())
    paragraph(s.title)
  if h.clicked: openStory(s)
  if h.done == sdLeft or h.action == 0: save(s)
  elif h.done == sdRight: hide(s)
```

```nim
proc beginFeedRow*(key: string; selected = false; read = false; trailing = ""; leading = "";
                   menu: openArray[string] = []; destructive = -1; enabled = true; label = "";
                   plain = false; trailColor = Color(); leadColor = Color(); unread = false; unreadLine = 0)
```

(0.99.46) Starts a `feedRow`.

```nim
proc endFeedRow*(): FeedRowHit {.discardable.}
```

(0.99.46) Ends a `beginFeedRow`: what happened to the row.

## threadRow, threadLines

A thread (0.99.47): replies set in by how deep they answer, each tied by a line to what it answers -- a mail's conversation, a chat's, a forum's. `threadLines(depths)` says once, as the replies change, which lines go on past each row; `threadRow(key, depth, lines)` draws a row's own, its content the body, as tall as it. `replies` is how many answers it has: a mark on the line folds them (`fold`; the app shows or leaves out those rows), `folded` turns the mark. `held` asks for the row's menu, `tint` colors its line (the person whose thread it is), `plain` leaves out the card, `step` how far each level is set in. 3.1's look has its dotted lines and its [+] box.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![threadRow, threadLines, normal](../controls/threadrow-normal.png) | ![threadRow, threadLines, touch screen](../controls/threadrow-touch-screen.png) | ![threadRow, threadLines, dark scheme](../controls/threadrow-dark-scheme.png) |

```nim
var answersFolded = false
let replyDepths = [0, 1, 2, 0]
let replyLines = threadLines(replyDepths)
let replyAnswers = [2, 1, 0, 0]

for i, (who, words) in [("Ada", "Which room is free on Friday?"),
                        ("Omar", "The one on the second floor."),
                        ("Ada", "Thank you, booked."),
                        ("Lina", "I can bring the projector.")]:
  if answersFolded and i in 1 .. 2:
    continue
  let h = threadRow("reply" & $i, replyDepths[i], replyLines[i],
                    replies = replyAnswers[i], folded = i == 0 and answersFolded):
    label(who, bold = true)
    label(words)
  if h.fold and i == 0:
    answersFolded = not answersFolded
```

**API**

```nim
macro threadRow*(args: varargs[untyped]): untyped
```

(0.99.47) A reply of a thread, its content the body, in a card set in by `depth` and tied by a
line to what it answers. The first argument is its `key` (the reply's own id), then `depth` (0 a
reply to the thing itself) and `lines`, which lines go on below it (`threadLines`, made once from
the depths of the rows shown). `replies`: how many answers it has -- a mark on the line folds
them away or shows them (`fold` of the result; the app leaves their rows out) --, `folded`: they
are away now, their number on the mark. `tint`: its card's face; `plain`: no card, the words
alone; `step`: how far in a level is, design pixels (20).

Rows as deep as leaves their words 220 points are set in; deeper ones stay under them. `held`:
a finger held on it or a right click, nothing in it taking it -- its menu.

```nim
proc threadLines*(depths: openArray[int]): seq[uint32]
```

(0.99.47) For each row of a thread, in the order it is shown (`depths`: 0 a reply to the thing
itself, 1 an answer to it ...), the levels whose line goes on below it: `threadRow`'s `lines`.
Make it once, as the rows change. (Bit `L` set: another row of level `L` comes further down
under the same parent; bit `depth + 1`: the row's own answers come next.)

```nim
proc beginThreadRow*(key: string; depth: int; lines = 0'u32; replies = 0; folded = false;
                     tint = Color(); plain = false; step = 20)
```

(0.99.47) Starts a `threadRow`.

```nim
proc endThreadRow*(): ThreadHit {.discardable.}
```

(0.99.47) Ends a `beginThreadRow`: what happened to the row.

## pieMenu, openPieMenu

Two to eight commands round the pointer (0.99.49), the first over it, the others clockwise, each always the same way from it: learned by the hand, not read. `openPieMenu(key)` opens it where the pointer is -- a right click, a finger held, a key --, `pieMenu(key, items)` draws it and gives the one chosen, that frame. Hold the button, move towards one and let go; or let go first and click; or its number, 1 to 8, or an arrow and Enter. Esc, or the middle, takes none. `icons`: a glyph before each, `off`: those that cannot be chosen now.

| Normal |
|---|
| ![pieMenu, openPieMenu, normal](../controls/piemenu-normal.png) |

```nim
var pieShown = false
var pieTook = 0

let pieNames = ["Copy", "Paste", "Cut", "Delete"]
let r = place(0, 150, fill = true)
text(r.x, r.y, "Took: " & pieNames[pieTook], ui.theme.text)
if not pieShown:
  pieShown = true
  openPieMenu("pie", r.x + r.w div 2, r.y + r.h div 2)
elif ui.rpressed and mouseIn(r):
  openPieMenu("pie")
let k = pieMenu("pie", pieNames, [nfCopy, nfPaste, nfCut, nfTrash], off = {2})
if k >= 0:
  pieTook = k
```

**API**

```nim
proc pieMenu*(key: string; items: openArray[string]; icons: openArray[string] = [];
              off: set[0 .. 7] = {}): int
```

(0.99.49) Two to eight commands round the pointer, the first over it, the others clockwise, each
always the same way from it: learned by the hand, not read. Opened by `openPieMenu(key)`. Hold the
button (or a finger), move towards one and let go; or let go first and click, or press its number, 1
to 8, or an arrow and Enter. Esc, or letting go in the middle, takes none. `icons`: a glyph
before each; `off`: those that cannot be chosen now. The one chosen, that frame; else -1.

```nim
if ui.rpressed and mouseIn(r): openPieMenu("tools")
case pieMenu("tools", ["Brush", "Eraser", "Move", "Fill"])
of 0: tool = tBrush
else: discard
```

```nim
proc openPieMenu*(key: string; x = low(int); y = low(int))
```

(0.99.49) Opens the pie menu `key` round `x`, `y` -- the pointer, when they are not given (a right
click, a finger held, a key); draw it with `pieMenu(key, items)`.

## tableView

A table the user arranges (0.99.49): a `grid` over your rows, which stay as you keep them. A click on a header sorts by it, another turns the order round, a third takes it away; with Ctrl or Shift held it comes after the others. The three lines at a header's end open its own menu: the order, a group for each value, the values shown. A right click on a header hides a column or shows one again; a header is dragged to another place, two clicks on its edge make it as wide as its words. A group's head has its count and `total`'s for each column; a click, Enter, Left and Right close and open it, and it stays at the top while its rows go by. `v.find` keeps the rows with some words. Numbers sort by their worth, words with capitals and Arabic's vowels folded, Item 2 before Item 10, what is empty last. An event's `row` and `col` are yours, however it is arranged; `v` is kept with the app's settings (`sorts`, `groups`, `hidden`, `order`), or as one line of text, its widths too: `v.toText(cols)`, `v.fromText(text, cols)` (0.99.51). With `cellRange`, Ctrl+C copies the cells chosen, Ctrl+Shift+C with their titles, and what Ctrl+V brings from a spreadsheet is in `v.pasted`. `tableText` is the view as CSV; `refresh(v)` says the rows changed.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![tableView, normal](../controls/tableview-normal.png) | ![tableView, touch screen](../controls/tableview-touch-screen.png) | ![tableView, dark scheme](../controls/tableview-dark-scheme.png) |

```nim
var purchases = @[["PO-31", "Kitchen", "Rice", "42.50", "1"],
                  ["PO-32", "Spa", "Oils", "118.00", "0"],
                  ["PO-33", "Kitchen", "Coffee", "96.20", "0"],
                  ["PO-34", "Spa", "Towels", "210.75", "1"],
                  ["PO-35", "Kitchen", "Tea", "18.00", "1"]]
var purchaseCols = @[column("Order", 66), column("Store", 90),
                     column("Item", 90, editable = true),
                     numberColumn("Amount", 90), checkColumn("Paid", 60)]
var purchase = 2
var purchaseView = TableView(groups: @[1],
                             sorts: @[(col: 3, descending: true)])

let ev = tableView(purchaseView, purchaseCols, purchases.len, proc (r, c: int): string =
  purchases[r][c], purchase, height = 9, total = proc (c: int; rows: seq[int]): string =
  if c != 3:
    return ""
  var sum = 0.0
  for r in rows:
    sum += parseFloat(purchases[r][3])
  formatFloat(sum, ffDecimal, 2))
if ev.edited:
  purchases[ev.row][ev.col] = ev.text
```

**API**

```nim
proc tableView*(v: var TableView; cols: var seq[Column]; rows: int; cell: proc (row, col: int): string;
                sel: var int; height = 10; w = 0; enabled = true;
                total: proc (col: int; rows: seq[int]): string = nil;
                value: proc (row, col: int): float = nil; style: proc (row, col: int): CellStyle = nil;
                icon: proc (row: int): Icon = nil; editText: proc (row, col: int): string = nil;
                typeToEdit = true; tapActivates = false; rowHeaders = false; frozen = 0; cellRange = false;
                menus = true; groups = true; filters = true; moves = true): GridEvent {.discardable.}
```

A table of your `rows` the user sorts, groups, filters and searches: `cell(row, col)` gives a
cell's text, `sel` is the row of yours that is chosen, and the event's `row` and `col` are yours
too (`ev.row` -1 on a group's head), however the view is arranged (`v`). `cells` and `rightClicked`'s
place are the view's: `v.rowAt(line)`.

Sorted as people read: numbers by their worth -- 1,250.00, 12%, OMR 40, Arabic digits --, words with
capitals and Arabic's vowels folded, Item 2 before Item 10, empty cells last. `value(row, col)`
gives what to sort by when the text does not say it (a date written out; `NaN`: the text).
`total(col, rows)`: a total for some of your rows, under all of them and beside each group's name.
`menus`: a button at each header's end, with what `groups` and `filters` allow; `moves`: headers are
dragged to other places. The rest as `grid`'s. (0.99.49)

```nim
proc sortBy*(v: var TableView; col: int; descending = false; also = false)
```

The rows in the order of column `col`; `also`: after the columns they are sorted by already.

```nim
proc unsorted*(v: var TableView; col = -1)
```

No longer in the order of `col` (-1: of any column: the rows as you keep them).

```nim
proc leaveOut*(v: var TableView; col: int; value: string; on = true)
```

Leaves the rows whose column `col` says `value` out of the view (`on` false: back in).

```nim
proc showAll*(v: var TableView; col = -1)
```

Every value of `col` shown again (-1: of every column).

```nim
proc filtered*(v: TableView; col = -1): bool
```

Some values of `col` are left out (-1: of any column).

```nim
proc closeGroups*(v: var TableView; closed = true)
```

Closes every group (or opens them).

```nim
proc refresh*(v: var TableView)
```

The rows changed: sorted, grouped and filtered again with the next frame (their number changing is
seen by itself; a cell edited stays where it is until this).

```nim
proc rowCount*(t: ReportTable): int
```

How many rows the table has (header and totals rows too).

```nim
proc rowAt*(v: TableView; line: int): int
```

Your row at line `line` of the view (`GridEvent.cells`' lines), -1 for a group's head.

```nim
proc lineOf*(c: Cmd): tuple[cx, cy, ux, uy, hl, hw: float32]
```

(0.99.11: a thick line's middle, its way along, its half length and half width, device
pixels -- from its four corners)

```nim
proc tableText*(v: TableView; cols: openArray[Column]; cell: proc (row, col: int): string;
                sep = ','; header = true): string
```

What the view shows as CSV text (`sep` a tab: for a spreadsheet's clipboard): its columns in their
places, its rows in their order, those of closed groups left out with the groups' heads.

```nim
proc pastedCells*(text: string): seq[seq[string]]
```

(0.99.49) What a spreadsheet put on the clipboard -- a tab between cells, a line for each row, a
cell with a line end or a tab in quotes -- as rows of cells: for a `grid`'s `pasted`, whose first
cell is `row`, `col`.

```nim
proc toText*(v: TableView; cols: openArray[Column]): string
```

(0.99.51) How the user has the table, as one line of text to keep with the app's settings: the columns'
places, widths and which are hidden, the order of the rows, the groups and which are closed, the values
left out -- not what is searched for. `fromText` puts it back.

```nim
proc fromText*(v: var TableView; text: string; cols: var seq[Column]): bool
```

(0.99.51) Puts back what `toText` gave: the view, and the widths in `cols`. A column that is no longer
there is left out, a new one comes last. False, and nothing changed, for a text that is none of
`toText`'s (an empty one).

## hereInk, withInk, beginInk

Each surface has its own ink (0.99.46): the page's, a bar's, a chosen row's, a control's own face. The kit's words and icons take the one of the surface they lie on; for what the app draws, `hereInk()` is the ink that reads here, `hereMuted()` the softer one, `hereFace()` the face under it -- not `ui.theme.text`, which is the page's. A face of your own: `withInk(ink, face)` round what lies on it -- its buttons and text boxes come in the look's scheme that reads there, `schemeOn(face)` --, or `inkOver(face)` for the ink alone. A color of your own -- a state's green, a link's blue -- is kept where it reads and moved toward white or black where it does not by `readsHere(c)` (on what is under it now) and `readsOn(c, face)`; `bareInk(c)` is what `label` makes of the color it is given, `hintInk()` a box's hint, `inkSurface()` which surface this is.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![hereInk, withInk, beginInk, normal](../controls/hereink-normal.png) | ![hereInk, withInk, beginInk, touch screen](../controls/hereink-touch-screen.png) | ![hereInk, withInk, beginInk, dark scheme](../controls/hereink-dark-scheme.png) |

```nim
let band = color(24, 60, 92)
let r = place(0, 2 * ItemH + dp(32), fill = true)
roundRect(r, float(dp(12)), band)
windowBox(inset(r, dp(12))):
  withInk(inkOver(band), band):
    row([-1, 0]):
      col(0):
        label("On a face of the app's own", bold = true)
        label("the kit's words read on it", color = hereMuted())
      discard button("Open")
```

**API**

```nim
proc hereInk*(): Color
```

(0.99.46) The color of words drawn right on what is under them now: the scheme's text on the
window, a card, a dialog; white on Gloss's bar and its chosen row. A control with a face of
its own -- a button, a text box -- writes in that face's ink instead (`inkOver`), whatever it
stands on. Words an app draws itself with `text` take this.

```nim
proc hereMuted*(): Color
```

(0.99.46) `hereInk`'s softer: a detail, a date, a count (`secondaryText` on the window).

```nim
proc hereFace*(): Color
```

(0.99.46) The color of what is under the controls drawn now, about (a bar's, a chosen row's).

```nim
template withInk*(inkColor, faceColor: Color; body: untyped)
```

(0.99.46) `body`'s controls on a face of the app's own -- a card in the brand's color, a
picture --: their labels, check boxes' words, icons and links in `inkColor`; buttons, text boxes
and the like keep faces and inks of their own, of the look's scheme that reads on `faceColor`
(`schemeOn`: its dark one on a dark card of a light page).

```nim
fill(r, color(120, 20, 60))
withInk(color(255, 255, 255), color(120, 20, 60)):
  label "Tonight"
  checkbox "Late check-out", late
  button "Book"
```

```nim
proc beginInk*(kind: InkSurface; ink = Color(); face = Color(); muted = Color())
```

(0.99.46) What is drawn from here to `endInk` stands on a surface of its own, its color
`face`: words right on it in `ink` (`muted`: softer ones, else worked out from both). With
no `ink`: the window's again -- a card on a bar.

```nim
proc endInk*()
```

(0.99.46) Ends a `beginInk`.

```nim
proc inkOver*(face: Color; own = Color()): Color
```

(0.99.46) The color of words on a face `face` -- a control's, a card's of the app's own --:
`own` (the scheme's text) where it reads there, 3 to 1 at least; else the ink of the surface it
stands on, or white or black, whichever does. A face that is a faint veil (alpha under half):
the surface's ink.

```nim
proc readsHere*(c: Color; ratio = 3.5): Color
```

(0.99.46) `readsOn` what is under the controls drawn now (`hereFace`), moved toward its ink.

```nim
proc readsOn*(c, face: Color; ratio = 3.5; toward = Color()): Color
```

(0.99.46) `c` -- the accent, a link's blue, a state's green -- as words or a glyph on `face`
read it: as it is where it does (3 to 1 and a little: a glyph, large words), else moved
`toward` white or black, the one further from `face`, until it does.

```nim
proc bareInk*(c: Color; enabled = true): Color
```

(0.99.46) The ink of words drawn right on the surface, asked for in `c` (none: the surface's
own): the scheme's text, gray and secondary colors come out as the surface has them, any other
as it is. What `label`, `paragraph` and `icon` draw with.

```nim
proc hintInk*(): Color
```

(0.99.46) The hint in an empty box: `secondaryText`, or -- in a chosen row, whose color shows
through a field of glass -- the field's words softened over it.

```nim
proc inkSurface*(): InkSurface
```

(0.99.46) What the controls drawn now are on.

```nim
proc schemeOn*(face: Color): Theme
```

(0.99.46) The scheme whose controls read on `face`: the one on now, or -- a dark card in a light
scheme, a light one in a dark -- the look's other (`lookSchemes`), with the app's own accent.
`withInk` takes it by itself; for a part of the window drawn in it whole: `withTheme`.

## editTableGroup, tableMoved

A list an Edit button puts in edit mode: a red minus before each row -- tapped, a Delete button at its end, tapped, the row's `deleted` --, and a grip at its end to drag it to another place (`tableMoved` says from where to where). The bar's Edit becomes Done. Its rows: `tableRow`, `checkRow`, `swipeRow`.

| Gloss | Glass |
|---|---|
| ![editTableGroup, tableMoved: Gloss](../controls/edittable-gloss.png) | ![editTableGroup, tableMoved: Glass](../controls/edittable-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![editTableGroup, tableMoved: Gloss, dark](../controls/edittable-gloss-dark.png) | ![editTableGroup, tableMoved: Harmony](../controls/edittable-harmony.png) |

```nim
var groceries = @["Milk", "Bread", "Eggs"]
var editingList = true

if navBar("Groceries", action = if editingList:
  "Done"
else:
  "Edit") ==
    npAction:
  editingList = not editingList
editTableGroup("Today", editingList):
  var gone = -1
  for i, it in groceries:
    if tableRow(it, accessory = taChevron).deleted:
      gone = i
  if gone >= 0:
    groceries.delete(gone)
```

**API**

```nim
template editTableGroup*(header: string; editing: bool; body: untyped)
```

A group of rows that an Edit button puts in edit mode (`editing`): a red minus before each
row -- tapped, a Delete button at its end; tapped, the row's `deleted` -- and a grip at
each one's end to drag it to another place (`tableMoved` says where to). Out of edit mode
it is a plain `tableGroup`. The navigation bar's Edit becomes Done while editing
(`navBar(..., action = if editing: "Done" else: "Edit")`). Its rows: `tableRow`,
`checkRow` and `swipeRow` (their checks and actions wait while it is edited).

```nim
proc tableMoved*(): tuple[moved: bool; a, b: int]
```

The row dragged by its grip and let go of this frame in an `editTableGroup` ended before
this: from row `a` to row `b` (0 the first) -- move the item in the app's list so.

## scopeBar

Under a `searchBar`: where to search, two to four scopes in a segmented control the width of the row.

| Gloss | Glass |
|---|---|
| ![scopeBar: Gloss](../controls/scopebar-gloss.png) | ![scopeBar: Glass](../controls/scopebar-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![scopeBar: Gloss, dark](../controls/scopebar-gloss-dark.png) | ![scopeBar: Harmony](../controls/scopebar-harmony.png) |

```nim
var searchText = ""
var searchScope = 0

searchBar(searchText)
scopeBar(["All", "Mail", "Contacts"], searchScope)
```

**API**

```nim
proc scopeBar*(scopes: openArray[string]; sel: var int): bool {.discardable.}
```

Under a `searchBar`: where to search -- All, Mail, Contacts -- two to four scopes in a
segmented control the width of the row, as the guide has it. True when `sel` changed.

## modalSheet

A sheet for a task of its own -- a new event, a message --, Cancel and Done on a bar at its top: the whole screen on a phone, sliding up; a sheet in the middle of a tablet's or a desktop's window. A tap beside it doesn't close it; Esc and Back are Cancel, Enter is Done. Returns `shDone` or `shCancel` once, as it closes. `beginModalSheet` names the buttons and grays Done until the form is filled.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![modalSheet, normal](../controls/modalsheet-normal.png) | ![modalSheet, touch screen](../controls/modalsheet-touch-screen.png) | ![modalSheet, dark scheme](../controls/modalsheet-dark-scheme.png) |

In the newer looks:

| Gloss | Glass |
|---|---|
| ![modalSheet: Gloss](../controls/modalsheet-gloss.png) | ![modalSheet: Glass](../controls/modalsheet-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![modalSheet: Gloss, dark](../controls/modalsheet-gloss-dark.png) | ![modalSheet: Harmony](../controls/modalsheet-harmony.png) |

```nim
var eventOpen = true
var eventTitle = "Lunch with Sami"

label "Calendar"
discard modalSheet(eventOpen, "New Event"):
  edit(eventTitle, hint = "Title")
```

**API**

```nim
template modalSheet*(open: var bool; title: string; body: untyped): SheetAnswer
```

A sheet for a task of its own -- a new event, a message to write, an account to add --
with Cancel and Done on a bar at its top, as the guide has it: the whole screen on a phone,
sliding up from below; on a tablet or a desktop a sheet in the middle of the window, what is
behind it dimmed. A tap beside it doesn't close it (the work in it would be lost); Esc and
the phone's Back are Cancel, Enter is Done. Returns `shDone` (take what is in it) or
`shCancel` once, as it closes. (`beginModalSheet` names the buttons -- "Save", "Add" -- and
grays Done until the form is filled.)

```nim
proc beginModalSheet*(open: var bool; title: string; cancel = "Cancel"; done = "Done";
                      doneEnabled = true; width = 540): bool
```

Starts a modal sheet (see `modalSheet`): true while it is `open`.

```nim
proc endModalSheet*(open: var bool): SheetAnswer
```

Ends a `beginModalSheet`: how it was left this frame (`open` false once it was).

## largeTitle, skeletonRows, skeletonBlock

A page's title in large letters at the top of its content: it scrolls with it, and once it has gone up under the bars the `navBar` of the same title shows its own (until then it leaves it out). Gray placeholders where content is still coming -- `skeletonRows` for a list, `skeletonBlock` for a picture --, a light sweeping over them: the page has its shape at once.

| Gloss | Glass |
|---|---|
| ![largeTitle, skeletonRows, skeletonBlock: Gloss](../controls/largetitle-gloss.png) | ![largeTitle, skeletonRows, skeletonBlock: Glass](../controls/largetitle-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![largeTitle, skeletonRows, skeletonBlock: Gloss, dark](../controls/largetitle-gloss-dark.png) | ![largeTitle, skeletonRows, skeletonBlock: Harmony](../controls/largetitle-harmony.png) |

```nim
discard navBar("Library")
largeTitle("Library", "12 albums")
skeletonRows(3)
```

**API**

```nim
proc largeTitle*(title: string; subtitle = "")
```

A page's title in large bold letters at the top of its content, as phones' pages have it
(`subtitle`: a gray line under it -- a count, a date). It scrolls with the content; once it
has gone up under the bars, the `navBar` of the same title shows its title, small, in its
middle -- until then it leaves it out, the large one saying it. Put it first in the page's
panel. 0.99.47: 3.1's look has one title, the bar's: under a `navBar` of the same words only
the `subtitle` is drawn (the bar stood empty over it).

```nim
proc largeTitleShown*(title: string): bool
```

The `largeTitle` of these words is on the screen, out from under the bars (last frame): the
bar's own title is left out meanwhile (`navBar` does it by itself).

```nim
proc skeletonRows*(count: int; lines = 2; picture = true)
```

`count` placeholder rows while a list loads -- a square for its picture (`picture`) and
`lines` gray bars of words, the last shorter --, where the rows will be: the page has its
shape at once, and nothing jumps when they come. Show it only while the content is late
(not for what comes at once), and the real rows in its place.

```nim
proc skeletonBlock*(w, h: int; round = false)
```

A gray placeholder `w` x `h` where content is still coming (0 `w`: the row's width), a light
sweeping over it: a picture, a paragraph, a button. `round`: a circle (a face).

## liftMenu, growing

A finger held on an item -- or a right click -- lifts it out of the page with its actions in a card under it, the rest dimmed and blurred (`liftMenu`: call it after the item). `growing(key, cardRect)` makes a page grow out of the card that opened it as it first shows.

*It shows when a finger is held on the item: try it in examples/androidapis.nim or examples/music.nim.*

```nim
let song = place(0, dp(48), fill = true)
roundRect(song, float(dp(10)), ui.theme.field)
text(song.x + dp(14), song.y + (song.h - FontH) div 2, "Harbour Lights",
     ui.theme.text)
discard liftMenu(song, "song1", ["Play Next", "Add to Library", "Delete"],
                 destructive = 2)
```

**API**

```nim
proc liftMenu*(r: Rect; key: string; actions: openArray[string]; destructive = -1;
               radius = -1.0): int
```

A menu for the item drawn at `r` (call it after the item; `key` tells the items apart -- the
item's own: a story's id, not the list's name): a finger held on it -- or a right click --
lifts it out of the page, a little bigger, with its shadow, the rest dimmed and blurred
behind it, and its actions in a card of glass under it (over it, near the foot of the
screen); the `destructive` one in red. Returns the action tapped, once (the menu closing); -1
meanwhile, or when a tap beside it closed it. The same actions as the item's swipe ones,
first, as the guide asks. `radius` (0.99.45): the item's corners, its outline's (-1: 12 design
pixels; 0 a square row's). One key for all the rows works too: only the row lifted draws it.

```nim
proc liftedItem*(): string
```

The `key` of the item lifted with its menu now ("" none).

```nim
template growing*(key: string; src: Rect; body: untyped)
```

A page (or a panel) that grows out of the card that opened it, `src` -- the card's
`ui.lastRect` kept when it was tapped -- to the whole window as it first shows, as a phone's
album opens out of its cover. `key` tells pages apart (the album's id). Draw the page in
`body` as always; with motion reduced it is simply there.

```nim
proc beginGrow*(key: string; src: Rect)
```

Starts what grows out of `src` (see `growing`).

```nim
proc endGrow*()
```

Ends a `beginGrow`: what was drawn since shows only inside a box growing from the card to
the whole window over a quarter of a second, the first frames it is drawn.

## MobileStyle, withMobileStyle

The phone controls in colors and sizes of the app's own, past the scheme and the look, as `withTheme` does for every control: the bars at the top and the status bar over them, the tab bar, the side menu, a group's face and corners, the lines between its rows, a row's words, its value and its height (`MobileStyle`; a color with alpha 0, a size 0: the look's own). `mobileStyle` for the whole app, `withMobileStyle` for a part of it. Without one, Gloss's bars, tab bar and side menu take the scheme's colors -- iOS 6's steel blue and black in Gloss's own schemes (`glossOwnScheme`) -- and the status bar the top bar's, darker (`statusBarColor`, `glossDarkFace`).

| Gloss | Glass |
|---|---|
| ![MobileStyle, withMobileStyle: Gloss](../controls/mobilestyle-gloss.png) | ![MobileStyle, withMobileStyle: Glass](../controls/mobilestyle-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![MobileStyle, withMobileStyle: Gloss, dark](../controls/mobilestyle-gloss-dark.png) | ![MobileStyle, withMobileStyle: Harmony](../controls/mobilestyle-harmony.png) |

```nim
var wifiOn = true

withMobileStyle(MobileStyle(bar: color(150, 30, 60),
                            group: color(255, 248, 240),
                            rowText: color(60, 20, 30),
                            rowDetail: color(150, 30, 60), groupCorner: 14)):
  discard navBar("Settings", back = "Back")
  tableGroup "":
    tableSwitch("Wi-Fi", wifiOn)
    discard tableRow("Bluetooth", "On", taChevron)
```

**API**

```nim
template withMobileStyle*(s: MobileStyle; body: untyped)
```

Draws `body` with the phone controls in `s` (`MobileStyle`), then as they were.

```nim
proc statusBarColor*(): Color
```

What the app draws under the system's status bar over its own bars (`appNavBars`): the top
bar's color, darker -- as iOS 6 tinted its status bar to the navigation bar --, so the
system's icons stand on the scheme's colors (`MobileStyle.statusBar`: that color).

```nim
proc glossOwnScheme*(): bool
```

Gloss in a scheme of its own (Gloss Light, Gloss Dark, Gloss Onyx): iOS 6's steel blue and
black bars. In another scheme the bars, the tab bar and the side menu take its colors.

```nim
proc glossDarkFace*(): Color
```

Gloss: the face of its dark parts -- the tab bar, the side menu: iOS 6's black and charcoal
in Gloss's own schemes, the bars' color made darker in the others.

## Shadows, not lines: the phone looks' shapes

In Glass, Gloss and Harmony (0.93) a surface has no line round it: a soft shadow half a design pixel under it and a line of light along its top inside -- a field's a shadow, cut in; on a dark window both softer (`liftedFace`). A control is a capsule, a line's text a third of its height in from its ends (`textInset`), an icon in the middle of the capsule's round end (`capPad`); a card's corners smoothed into its sides (`smoothShape`). The ring round what has the keys is outside it, apart from it -- black on a light window, white on a dark one, the highlight in Harmony and Gloss (`focusHalo`). Check boxes and radio buttons are as big as the letters (`checkSize`), their marks coming in over a short movement; a chosen chip a tint of the accent with a line of it (`readableAccent`). Each is `MobileStyle`'s to change: `corner`, `cardCorner`, `smoothing`, `gap`, `shadow`, `edge`, `focusRing`, `focusGap`, `focusWidth`, `motion` (`motionMs`, `lookGap`); `softRoundRect` draws a soft shadow in one shape, `fadeToTheme` sets a scheme with its colors cross-fading over `themeFade` ms.

| Glass | Glass, dark |
|---|---|
| ![Shadows, not lines: the phone looks' shapes: Glass](../controls/phoneshapes-glass.png) | ![Shadows, not lines: the phone looks' shapes: Glass, dark](../controls/phoneshapes-glass-dark.png) |

| Harmony | Gloss |
|---|---|
| ![Shadows, not lines: the phone looks' shapes: Harmony](../controls/phoneshapes-harmony.png) | ![Shadows, not lines: the phone looks' shapes: Gloss](../controls/phoneshapes-gloss.png) |

```nim
var shapeName = "Sultan"
var shapeFind = ""
var shapeKeep = true
var shapeSize = 1

searchBox(shapeFind)
ui.focus = idOf(shapeName, "edit")
edit(shapeName)
checkbox("Keep me signed in", shapeKeep)
discard chips(["Small", "Medium", "Large"],
              [shapeSize == 0, shapeSize == 1, shapeSize == 2])
row([-1, -1]):
  discard button("Cancel")
  discard button("Save", isDefault = true)
```

**API**

```nim
proc liftedFace*(r: Rect; face: Color; radius = -1.0; sunk = false; pressed = false;
                 shade = true; lift = true)
```

Glass: a surface drawn with shadows, not a line round it (0.93) -- a soft shadow under it,
half a design pixel down (`lift`); `face` in it (`shade`: lit from above, a raised one); along
its top inside a line of light -- of shadow on a `sunk` one, a field, cut in; on a dark window
a soft glow, both. `pressed`: no shadow, the line a shadow. A light face on a light window
gets a faint line round it, so it still shows on a white card too. Three shapes where five
were.

```nim
proc softRoundRect*(r: Rect; radius, blur: float; c: Color; hollow = false)
```

A shadow: a rectangle with rounded corners whose edge fades out over `blur` pixels -- half of
them outside `r`, half inside --, drawn by spans as one shape: the soft shadow under a card,
a menu, a lifted row, a glow round a chosen item, in one command where rings of fainter
outlines took several (0.93). `hollow`: only its fading edge, none of it where it is whole
-- under a surface that covers that, not drawn twice. `blur` under a pixel: `roundRect`.

```nim
proc smoothShape*(r: Rect; rad: float): tuple[rad: float; smooth: bool]
```

A corner of `rad` as the phone looks draw it: a card's smoothed -- its curve running on into
its sides, a squircle's, as round as the arc it replaces looks (`MobileStyle.smoothing`,
0.6) --, a capsule's ends round. Gloss keeps the arcs of its time; the 3.1 look draws none.

```nim
proc textInset*(r: Rect): int
```

How far in from its side a line of text box `r` starts its text (and its hint): in a phone
look's capsule a third of its height (0.93), else a few pixels.

```nim
proc capPad*(r: Rect): int
```

How far in from a capsule's end its icon or text starts, in the phone looks: as far as the
line of text is from its top (0.93: an icon as big as the line centred in the cap); else the
3.1 look's few pixels.

```nim
proc fieldRadius*(r: Rect): float
```

The corners of a text box, a list, a field of `r` as the look draws it: the phone looks' line
of text a capsule (Gloss's rounded 6), a bigger one a card's; the 3.1 look's square.

```nim
proc focusHalo*(r: Rect; radius = -1.0; ink = Color(); gap = -1)
```

The ring round what has the keys, in the phone looks (0.93): outside it, apart from it -- 2
design pixels, 2 wide (`MobileStyle.focusGap`, `focusWidth`; `gap` the caller's) -- in the
text's color, black on a light window and white on a dark one (Harmony and Gloss: the
highlight's; `MobileStyle.focusRing`, `ink`: one of the app's), moving out to its place as
the focus comes.

```nim
proc checkSize*(): int
```

How big a check box's square and a radio button's circle are: 13 design pixels in the 3.1
look; in the phone looks as big as the line's letters (0.93), 13 at the least.

```nim
proc readableAccent*(bg: Color; ratio = 4.5): Color
```

The accent (`accentColor`) as words or a glyph on `bg` read it: darker on a light `bg`,
lighter on a dark one, until it reads clearly there (`ratio` to 1, 4.5: text's) -- a chosen
chip's label, a link on a card (0.93).

```nim
proc motionMs*(): int
```

How long a control's change takes in the phone looks -- the focus ring coming, a check
box's mark, a chip chosen (`MobileStyle.motion`: 140 ms): 0 at once, when it is asked so or
less movement is (`smoothScrolling` off).

```nim
proc lookGap*(): int
```

The room between a field's label, its box and its caption (`MobileStyle.gap`: 6 design
pixels in the phone looks, 4 in the 3.1 look).

```nim
proc fadeToTheme*(t: Theme)
```

Sets the scheme `t` (`ui.theme`), its colors cross-fading from those shown now over
`themeFade` milliseconds, as a phone's light and dark do (0.93) -- at once when that is 0,
less movement is asked or the window is headless. The kit's Appearance settings and its
following of the system's light or dark use it.

```nim
proc mixTheme*(a, b: Theme; t: float): Theme
```

The scheme `t` (0..1) of the way from `a` to `b`, each color mixed; one left to its
default in either (alpha 0) is the nearer's.

```nim
proc themeFading*(): bool
```

The colors are on their way from one scheme to another (`themeFade`).

## inputField

A form's field as phones draw it (0.93): its label over it, an icon in its start, a caption under it in quieter words that still read (`quietInk`: 4.5 to 1) -- and what is wrong in the caption's place, the box ringed in red. The label and the caption start where the icon does, a little room between them and the box (`lookGap`). `password`: dots, and an eye at its end to show what is typed. True when the text changed.

| Glass | Harmony, dark |
|---|---|
| ![inputField: Glass](../controls/inputfield-glass.png) | ![inputField: Harmony, dark](../controls/inputfield-harmony-dark.png) |

| Gloss | Classic |
|---|---|
| ![inputField: Gloss](../controls/inputfield-gloss.png) | ![inputField: Classic](../controls/inputfield-classic.png) |

```nim
var formMail = "sultan@"
var formPass = "secret"

inputField("Email", formMail, caption = "We never share it", icon = nfEnvelope, error = (
  if '.' notin formMail:
    "Add the part after the @"
  else:
    ""
  ))
inputField("Password", formPass, caption = "8 letters or more", icon = nfLock,
           password = true)
```

**API**

```nim
proc inputField*(label: string; s: var string; caption = ""; icon = ""; error = "";
                 hint = ""; password = false; enabled = true; w = 0;
                 check: proc (s: string): string = nil; required = false): bool {.discardable.}
```

A text box with what goes with it, as phones draw a form's field (0.93): its `label` over
it, an `icon` (a glyph: `nfEnvelope`...) in its start, a `caption` under it -- a hint of what to
type, in quieter words -- and `error` in the caption's place when what is typed is not
right (the box ringed in red). The label and the caption start where the icon does, a
little room between them and the box (`lookGap`); `password`: dots, and an eye at its end
to show what is typed. True when the text changed. In the phone looks the box is a capsule
drawn with shadows, its ring outside it while it has the keys; in the 3.1 look a sunk box.

`check` says what is wrong with what is typed ("" nothing), as forms should (0.94): not
while the first characters go in, but once the box is left; from then on at every change,
so the message goes as soon as it is put right. `required`: the label marked with a star,
and left empty "Required". A screen reader hears the message when it comes. An empty box
left is not wrong yet; `checkFields()` -- on Save -- shows every message.

```nim
proc quietInk*(bg = Color()): Color
```

Secondary words -- a field's caption, a note under a row -- quieter than the text but still
read clearly on `bg` (the window when not given): the text's color moved toward `bg` only
as far as 4.5 to 1 allows.

## codeInput

A one-time code's boxes (0.93): each character typed fills the next box, Backspace empties the last, a code pasted (Ctrl+V) fills them all; `numeric` takes digits only and asks a phone for its keyboard of digits. One stop for Tab; true when the code changed -- whole when it is `digits` long.

| Glass | Harmony |
|---|---|
| ![codeInput: Glass](../controls/codeinput-glass.png) | ![codeInput: Harmony](../controls/codeinput-harmony.png) |

| Gloss | Classic |
|---|---|
| ![codeInput: Gloss](../controls/codeinput-gloss.png) | ![codeInput: Classic](../controls/codeinput-classic.png) |

```nim
var otp = "472"

codeInput(otp, 6)
```

**API**

```nim
proc codeInput*(s: var string; digits = 6; numeric = true; enabled = true;
                label = "Code"): bool {.discardable.}
```

A one-time code's boxes (0.93): `digits` of them in a row, the code `s` a character in
each -- typed, each fills the next box; Backspace empties the last; a code pasted (Ctrl+V)
fills them all. `numeric`: digits only, and a phone's keyboard of digits. One stop for Tab;
true when the code changed (it is whole when `s.len == digits`).

## dropZone

A place to drop files (0.93): a box of dashes, an arrow going up in it, what to drop and a hint. A drag of the app's own over it (`startDrag` of its `kind`) turns it solid and says "Release to drop"; the files let go on it -- from the system's file manager too -- come back in `files`; clicked or tapped, `browse` (show `openFileDialog`). `dashedRoundFrame` is its outline, for a place of your own; `dropHighlight` lights a place a drag is over, `dropLine` shows where a row or a card will go between two others.

| Glass | Glass, dark |
|---|---|
| ![dropZone: Glass](../controls/dropzone-glass.png) | ![dropZone: Glass, dark](../controls/dropzone-glass-dark.png) |

| Gloss | Classic |
|---|---|
| ![dropZone: Gloss](../controls/dropzone-gloss.png) | ![dropZone: Classic](../controls/dropzone-classic.png) |

```nim
let dz = dropZone(hint = "PNG, JPG or PDF, up to 20 MB")
if dz.browse:
  discard
```

**API**

```nim
proc dropZone*(label = "Drop files here or browse"; hint = ""; h = 0; kind = "files";
               enabled = true): DropZone {.discardable.}
```

A place to drop files (0.93): a box of dashes as wide as the row, an arrow going up in it,
`label` and under it `hint` -- what files, how big. A drag of the app's own over it (one of
`kind`) makes it solid and says "Release to drop"; files let go on it -- from the system's
file manager too -- come back in `files`. Clicked or tapped: `browse`, for the app's file
dialog. One stop for Tab.

```nim
proc dashedRoundFrame*(r: Rect; radius, width: float; c: Color; dash = 0)
```

The outline of a rounded rectangle in dashes (`dash` long, as far apart; 0: 4 design pixels)
-- where a dragged row or card will land, a place to drop files (0.93). Its corners drawn
whole, its sides in dashes.

```nim
proc dropLine*(x, y, w: int; c = Color())
```

Where a dragged thing will go between two others -- rows, cards --: a line across at `y`,
`w` long, from `x`; in the newer looks a ring at its start, as drawing programs show it
(0.93). `c`: its color (the accent's).

```nim
proc edgeScroll*(y: var int; maxY: int; r: Rect): bool
```

While something is dragged, the scrolling area `r` -- its content `y` of `maxY` scrolled --
scrolls when the pointer is near its top or its foot (or past them): 48 design pixels in,
faster nearer the edge, 18 a frame at the most -- the innermost area first, the ones round
it when it can go no further. True when it scrolled. (`beginScroll`'s and `beginPanel`'s
areas do it themselves.)

```nim
proc noteEdgeDrag*()
```

A drag of the control's own -- a row moved by its grip, a card dragged on a board -- is on
this frame: a scrolling area under it scrolls as the pointer nears its top or its foot, as
it does for `startDrag`'s.

## A form's checks: checkFields

What is wrong with a field, said where it is (0.94). `inputField(check = ...)` says it for what is typed -- not while the first characters go in, but once the box is left, then at every change, gone as soon as it is right; `required = true` puts a star by the label and says "Required" when it is left empty. A screen reader hears each message as it comes. `checkFields()` -- the form's Save pressed -- shows every box's message at once, the boxes not visited yet too, what was typed kept as it is. Save is never grayed: pressed, it says what is wrong.

| Glass | Harmony, dark |
|---|---|
| ![A form's checks: checkFields: Glass](../controls/formchecks-glass.png) | ![A form's checks: checkFields: Harmony, dark](../controls/formchecks-harmony-dark.png) |

| Gloss | Classic |
|---|---|
| ![A form's checks: checkFields: Gloss](../controls/formchecks-gloss.png) | ![A form's checks: checkFields: Classic](../controls/formchecks-classic.png) |

```nim
var chkName = ""
var chkPhone = "968"

inputField("Name", chkName, icon = nfUser, required = true)
inputField("Phone", chkPhone, caption = "8 digits", icon = nfPhone, check = proc (
    s: string): string =
  if s.len != 8:
    "8 digits, please"
  else:
    ""
  )
if button("Save", isDefault = true):
  checkFields()
checkFields()
```

**API**

```nim
proc checkFields*()
```

Every `inputField` with a `check` or `required` shows what is wrong now, those not yet left
too -- the form's Save pressed (0.94): its errors in their places, the rest kept as typed.

## A press, shadows in layers, digits as wide: the newer looks' feel

What makes a control of your own feel as the kit's do in Glass, Gloss and Harmony (0.94; Gloss's press and rim light 0.95). Its shadows in layers, close and crisp then wider and fainter, drawn before it: `elevation(r, radius, elControl | elCard | elFloat)` -- stronger on a dark window; Glass's and Gloss's cards catch the pointer's light (`rimLight`): a faint glow under it, the rim lit there and fading along it. Pressed, it is drawn 96% of its size (`pressShape`) and a soft light comes where the press did, a wave of it out to its edge on letting go (`pressLight`). Its movements timed by what they are (`motionFor`: `mkPress` 140 ms, `mkState` 200, `mkPopover` 260, `mkPage` 450; what goes leaves in two thirds of the time), so `MobileStyle.motion` scales them with the kit's -- none with less movement asked. A pill inside a rounded box has the box's corners less the room round it (`pillRadius`); a number that changes as it is looked at keeps its digits as wide as each other (`drawTabular`, `tabularWidth`); a picture has a faint line just inside it, so a pale one doesn't run into the page (`pictureEdge`). None of it in the 3.1 look.

| Glass | Glass, dark |
|---|---|
| ![A press, shadows in layers, digits as wide: the newer looks' feel: Glass](../controls/feel-glass.png) | ![A press, shadows in layers, digits as wide: the newer looks' feel: Glass, dark](../controls/feel-glass-dark.png) |

| Harmony | Gloss |
|---|---|
| ![A press, shadows in layers, digits as wide: the newer looks' feel: Harmony](../controls/feel-harmony.png) | ![A press, shadows in layers, digits as wide: the newer looks' feel: Gloss](../controls/feel-gloss.png) |

| Gloss, dark |
|---|
| ![A press, shadows in layers, digits as wide: the newer looks' feel: Gloss, dark](../controls/feel-gloss-dark.png) |

```nim
var feelCount = 12

let card = place(0, dp(64), fill = true)
elevation(card, 18, elCard)
roundRect(card, 18, ui.theme.field, smoothCorners)
text(card.x + dp(16), card.y + dp(12), "Mornings", ui.theme.fieldText, true)
drawTabular(card.x + dp(16), card.y + dp(12) + FontH + dp(4), "1,280 steps",
            quietInk(ui.theme.field))
let pic = rect(card.x + card.w - dp(56), card.y + dp(8), dp(48), dp(48))
roundRectShaded(pic, 10, color(214, 232, 250), color(252, 252, 255))
pictureEdge(pic, 10)
progress(0.42)
quantity(feelCount, 0, 99)
```

**API**

```nim
proc elevation*(r: Rect; radius: float; level: Elevation; hollow = true; ink = Color())
```

The shadows of a surface in `r` standing `level` off what it is on, drawn before it -- in
layers, as light falls: a thin, crisp ring where it touches, then a soft layer round it
(0.94); a dark window's stronger, as shadows on dark need. `hollow`: only where they show
past an opaque surface; `ink`: their color (black; on a dark window always black).

```nim
proc rimLight*(r: Rect; radius: float)
```

Glass and Gloss, with a mouse: a card catching the pointer's light, as today's glass does
(0.95; a light along its rim, 0.94) -- a faint glow on its surface under the pointer, and
its edge lit there, the light fading smoothly along the rim away from it: white on a dark
card; on a light one, where white would not show, its edge a little firmer and the glow a
breath of the accent. Not with a finger (no hover), not in Harmony (flat), not with less
movement asked.

```nim
proc pressShape*(r: Rect; pressed: bool): Rect
```

A control pressed in the newer looks -- Glass, Gloss, Harmony --: a little smaller -- 96% --,
as a pressed thing feels; as it is with less movement asked, and in the 3.1 look (0.94).

```nim
proc pressLight*(r: Rect; radius: float; onLight = true)
```

The newer looks' press, on the control drawn last (`ui.lastId`) -- a soft light where the
finger or the pointer came down, held while it is down, and on letting go a wave of it out
to the control's edge, as glass pressed would (0.94; Gloss's too). The keys' press starts in
its middle. Less movement asked: the light alone, no wave. The 3.1 look sinks its buttons.

```nim
proc motionFor*(k: MotionKind; leaving = false): int
```

How long a movement of kind `k` takes in the phone looks, ms: a press 140, a state 200, a
popover 260, a page 450 -- `MobileStyle.motion` scales them (it is a press's); `leaving`:
two thirds of it, as what goes leaves faster than it came. 0: at once (less movement asked).

```nim
proc pillRadius*(inMenu = false): float
```

The corners of a row's pill in the newer looks -- the chosen row's, the one under the
pointer -- in a menu (`inMenu`) or a list: its box's corners less the room round the pill,
so the two curves run side by side, concentric (0.94: they were rounder than their box).

```nim
proc drawTabular*(x, y: int; s: string; c: Color; st = TextStyle(); align = alLeft)
```

`s` with its digits all as wide as the widest, each in the middle of its place -- a count, a
time, a percentage that changes as it is looked at does not shift what is beside it (0.94).
`align`: `x` its left end, its middle or its right end (0.99.9).

```nim
proc tabularWidth*(s: string; st = TextStyle()): int
```

How wide `s` is with its digits all as wide as the widest (`drawTabular`).

```nim
proc pictureEdge*(r: Rect; radius = 0.0)
```

A faint line just inside a picture (0.94), in the phone looks: black at a tenth on a light
window, white at a tenth on a dark one -- so a photo's pale sky or dark night keeps its edge
on a page of its own color. The kit's pictures have it (`pictureBox`, the file views'
thumbnails); one an app draws itself gets it from here. The 3.1 look frames its pictures.

## Words that read: secondaryText, goodInk, More contrast

Secondary words -- a detail under a title, a date, a count, a hint -- in `secondaryText()`: the text's color moved toward the window only as far as 4.5 to 1 allows, on the window and the fields, in every scheme (0.95); `Theme.gray` is for what can't be used now. Green words in `goodInk()`, readable on the scheme's fields. Small words in `style(size = smallText(0.75))`: never under 10 points on a desktop, 11 with a finger. `moreContrast` -- More contrast in Appearance, and what a Mac's Increase Contrast and iOS's Darker Colors give -- keeps the look and firms it: secondary words at 7 to 1, the edges round fields and cards stronger.

| Glass | Gloss |
|---|---|
| ![Words that read: secondaryText, goodInk, More contrast: Glass](../controls/readable-glass.png) | ![Words that read: secondaryText, goodInk, More contrast: Gloss](../controls/readable-gloss.png) |

| Glass, more contrast | Harmony, dark |
|---|---|
| ![Words that read: secondaryText, goodInk, More contrast: Glass, more contrast](../controls/readable-glass-more-contrast.png) | ![Words that read: secondaryText, goodInk, More contrast: Harmony, dark](../controls/readable-harmony-dark.png) |

| Classic |
|---|
| ![Words that read: secondaryText, goodInk, More contrast: Classic](../controls/readable-classic.png) |

```nim
var rdHint = ""

label("Invoice 1042", bold = true)
label("Due 12 December -- 3 items", color = secondaryText())
label("Paid", color = goodInk(), bold = true)
edit(rdHint, hint = "Search the invoices")
text(ui.lastRect.x, ui.lastRect.y + ui.lastRect.h + dp(6),
     "Updated a minute ago", secondaryText(), style(size = smallText(0.75)))
```

**API**

```nim
proc secondaryText*(): Color
```

The color of secondary words -- a detail under a title, a date, a count, a hint in an empty
box, an axis's name --: the text's moved toward the window only as far as reading allows,
4.5 to 1 on both the window and the fields (7 with `moreContrast`), in every scheme (0.95).
The grayed text (`Theme.gray`) is for what can't be used now.

```nim
proc goodInk*(): Color
```

The scheme's green as words -- "Paid", "Saved", a figure gone up --: darker on a light
field, lighter on a dark one, until it reads there (4.5 to 1), 0.95.

## searchBar

A phone's search bar the width of the window: the search box on its bar, and while it has the keys or text, Cancel beside it (it empties it and lets the keyboard go).

| Gloss | Glass |
|---|---|
| ![searchBar: Gloss](../controls/searchbar-gloss.png) | ![searchBar: Glass](../controls/searchbar-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![searchBar: Gloss, dark](../controls/searchbar-gloss-dark.png) | ![searchBar: Harmony](../controls/searchbar-harmony.png) |

```nim
var findText = ""

searchBar(findText, "Search servers")
```

**API**

```nim
proc searchBar*(s: var string; placeholder = "Search"; cancel = "Cancel"): bool {.discardable.}
```

A phone's search bar, the width of the row: the search box on its bar, and while it has
the keys or text, `cancel` beside it -- it empties the box and lets the keyboard go ("":
none). True when the text changed. Gloss: the steel-blue bar, a capsule in it.

## actionBar

The bar of a phone screen's actions along the bottom of the window, called before the content: a glyph and a label each, Back at its start; -2 is Back. `signature`: the screen's main action. Gloss: the steel-blue tool bar.

| Gloss | Glass |
|---|---|
| ![actionBar: Gloss](../controls/actionbar-gloss.png) | ![actionBar: Glass](../controls/actionbar-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![actionBar: Gloss, dark](../controls/actionbar-gloss-dark.png) | ![actionBar: Harmony](../controls/actionbar-harmony.png) |

```nim
case actionBar([(nfPlus, "New"), (nfShare, "Share"), (nfTrash, "Delete")],
               back = "Back", signature = 1)
of -2:
  discard
of 1:
  discard
else:
  discard
label "The page's content"
```

**API**

```nim
proc actionBar*(actions: openArray[(string, string)]; back = ""; signature = -1): int
```

The bar of a phone screen's actions along the bottom of the window (call it before the
content, as `bottomNav`): a glyph and a label each (`[(nfPlus, "New"), (nfTrash,
"Delete")]`), Back at its start (`back`: its label; "" none). Returns the action tapped,
-2 for Back, -1 meanwhile. `signature`: the screen's main action, in the middle (Glass: a
capsule of the highlight). Gloss: the steel-blue tool bar, white glyphs; Glass: see-through,
glyphs in the highlight; Classic: a 3.1 tool bar at the foot.

## roundButton

A small round button with a sign on it, as a phone's lists have them: a green plus to add, a red minus to take away (an editing list's rows), a blue chevron for more about one, an "i". Gloss: shining discs with a white ring round them.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![roundButton, normal](../controls/roundbutton-normal.png) | ![roundButton, touch screen](../controls/roundbutton-touch-screen.png) | ![roundButton, dark scheme](../controls/roundbutton-dark-scheme.png) |

More states:

| Keyboard focus | Pressed | Disabled |
|---|---|---|
| ![roundButton, keyboard focus](../controls/roundbutton-keyboard-focus.png) | ![roundButton, pressed](../controls/roundbutton-pressed.png) | ![roundButton, disabled](../controls/roundbutton-disabled.png) |

In the newer looks:

| Gloss | Glass |
|---|---|
| ![roundButton: Gloss](../controls/roundbutton-gloss.png) | ![roundButton: Glass](../controls/roundbutton-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![roundButton: Gloss, dark](../controls/roundbutton-gloss-dark.png) | ![roundButton: Harmony](../controls/roundbutton-harmony.png) |

```nim
row:
  if roundButton(rkRemove, "Remove the row"):
    discard
  if roundButton(rkAdd, "Add a row"):
    discard
  if roundButton(rkDetail, "More about it"):
    discard
  if roundButton(rkInfo, "About"):
    discard
```

**API**

```nim
proc roundButton*(kind: RoundKind; label = ""; enabled = true): bool
```

A small round button with a sign on it, as a phone's lists have them: a green plus to add,
a red minus to take away (an editing list's rows), a blue chevron for more about one, an
"i". `label`: what it does, for its tooltip and screen readers (else the sign's name).
True when clicked (Space and Enter with the focus). Gloss: iOS 6's -- a shining disc, a
white ring round it, a shadow under it; Glass: a flat disc; Classic: 3.1's
round button, the sign in its color.

## indexBar

The letters down the side of a long list: touch one, or drag along them, and it returns the one under the finger while it is down, for the list to go to. Too many for its height, every other one shows.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![indexBar, normal](../controls/indexbar-normal.png) | ![indexBar, touch screen](../controls/indexbar-touch-screen.png) | ![indexBar, dark scheme](../controls/indexbar-dark-scheme.png) |

In the newer looks:

| Gloss | Glass |
|---|---|
| ![indexBar: Gloss](../controls/indexbar-gloss.png) | ![indexBar: Glass](../controls/indexbar-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![indexBar: Gloss, dark](../controls/indexbar-gloss-dark.png) | ![indexBar: Harmony](../controls/indexbar-harmony.png) |

```nim
var contacts = @["Aisha", "Badr", "Fatma", "Hamad", "Khalid", "Maryam", "Salim",
                 "Zainab"]

var letters: seq[string]
for c in 'A' .. 'Z':
  letters.add $c
row([-1, 0]):
  col:
    for n in contacts:
      label n
  let at = indexBar(letters, h = 260)
  if at >= 0:
    discard
```

**API**

```nim
proc indexBar*(letters: openArray[string]; h = 0): int
```

The letters down the side of a long list -- A to Z, a contacts list's: touch one, or drag
along them, and it returns the one under the finger (or the mouse) while it is down -- -1
otherwise --, for the list to go to. `h`: its height (0: as the letters need); too many
for it, every other one shows. Screen readers get a button each. Gloss: iOS 6's gray bold
letters, a gray band behind them while they are touched; Glass: in the
highlight; Classic: the text's color.

## messageBubble

A message of a conversation in a bubble with a tail: the other's on the left in gray, yours on the right -- `bkMineText`, sent as a text message, green --, a time or "Delivered" small under it. Gloss: iOS 6's shining bubbles on the window's blue-gray. `typingBubble` (0.99.42): the other side at work, three dots rising in turn, what it is doing beside them.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![messageBubble, normal](../controls/messagebubble-normal.png) | ![messageBubble, touch screen](../controls/messagebubble-touch-screen.png) | ![messageBubble, dark scheme](../controls/messagebubble-dark-scheme.png) |

In the newer looks:

| Gloss | Glass |
|---|---|
| ![messageBubble: Gloss](../controls/messagebubble-gloss.png) | ![messageBubble: Glass](../controls/messagebubble-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![messageBubble: Gloss, dark](../controls/messagebubble-gloss-dark.png) | ![messageBubble: Harmony](../controls/messagebubble-harmony.png) |

```nim
messageBubble("Are we still on for Thursday?", bkTheirs)
messageBubble("Yes -- the meeting room at ten.", bkMine, time = "Delivered")
messageBubble("I'll bring the reports.", bkMineText)
typingBubble("Typing...")
```

**API**

```nim
proc messageBubble*(text: string; kind = bkTheirs; time = ""; maxW = 0)
```

A message of a conversation, as a phone's messages show them: in a bubble with a tail, the
other's (`bkTheirs`) on the left in gray, yours on the right (`bkMine`; `bkMineText`, sent
as a text message: green); `time` (or "Delivered") small under it. Its text wraps at
`maxW` pixels (0: three quarters of the row). Gloss: iOS 6's -- shining, a dark edge, the
words black with a light line under them; Glass: flat, rounded;
Classic: 3.1's colors, a line round it.

```nim
proc typingBubble*(what = ""; kind = bkTheirs)
```

(0.99.42) The other side at work, as a phone's messages show it: a bubble of three dots that
rise in turn, `what` it is doing small beside it ("Thinking...", "Reading the rates...").
It moves only while it is drawn, and not at all when less movement is asked.

## clockFace

A clock with hands -- the hour, the minute, a red second hand --, a city under it. Gloss: a world clock of its time, light by day, black by night (`night`); Classic: 3.1's Clock, dots for the minutes.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![clockFace, normal](../controls/clockface-normal.png) | ![clockFace, touch screen](../controls/clockface-touch-screen.png) | ![clockFace, dark scheme](../controls/clockface-dark-scheme.png) |

In the newer looks:

| Gloss | Glass |
|---|---|
| ![clockFace: Gloss](../controls/clockface-gloss.png) | ![clockFace: Glass](../controls/clockface-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![clockFace: Gloss, dark](../controls/clockface-gloss-dark.png) | ![clockFace: Harmony](../controls/clockface-harmony.png) |

```nim
row:
  clockFace(10, 9, 30, label = "Muscat")
  clockFace(22, 41, 12, night = true, label = "Tokyo")
```

**API**

```nim
proc clockFace*(h, m: int; s = -1; size = 0; night = false; label = "")
```

A clock with hands: the hour `h` (0 to 23), the minute `m`, the second `s` (-1: no second
hand), `size` pixels across (0: as a phone's world clock has it); `label` under it (a
city). Gloss: iOS 6's world clock -- light gray (`night`: black), the hours' numbers, black
hands, a red second hand, a shine across its top; Glass: flat, the hours as
marks; Classic: 3.1's Clock -- dots for the minutes, squares for the hours.

## appIcon

An app to open, as a phone's home screen shows one: a rounded square with a glyph or a picture on it, its name under it, a red badge at its corner. Put them in a `row` for a grid. Classic: Program Manager's, the name chosen while it has the focus.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![appIcon, normal](../controls/appicon-normal.png) | ![appIcon, touch screen](../controls/appicon-touch-screen.png) | ![appIcon, dark scheme](../controls/appicon-dark-scheme.png) |

More states:

| Keyboard focus | Pressed |
|---|---|
| ![appIcon, keyboard focus](../controls/appicon-keyboard-focus.png) | ![appIcon, pressed](../controls/appicon-pressed.png) |

In the newer looks:

| Gloss | Glass |
|---|---|
| ![appIcon: Gloss](../controls/appicon-gloss.png) | ![appIcon: Glass](../controls/appicon-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![appIcon: Gloss, dark](../controls/appicon-gloss-dark.png) | ![appIcon: Harmony](../controls/appicon-harmony.png) |

```nim
row:
  if appIcon(nfEnvelope, "Mail", tint = color(36, 112, 216), badge = "3"):
    discard
  if appIcon(nfCalendar, "Calendar", tint = color(200, 40, 40)):
    discard
  if appIcon(nfMusic, "Music", tint = color(240, 120, 20)):
    discard
  if appIcon(nfCog, "Settings", tint = color(120, 124, 132)):
    discard
```

**API**

```nim
proc appIcon*(glyph, label: string; tint = Color(); badge = ""; picture: Bitmap = nil;
              enabled = true): bool
```

An app to open, as a phone's home screen shows one: a rounded square with `glyph` (an
icon font's) or `picture` on it, `label` under it, a red `badge` at its corner ("3"; ""
none). True when clicked (Space and Enter with the focus). Put them in a `row` for a grid.
Gloss: iOS 6's -- `tint` (else the highlight) lit as glass, a shine across its top half, a
shadow under it; Glass: flat `tint`, white glyph; Classic: Program
Manager's -- the glyph alone, its label chosen while it has the focus.

## slideToConfirm

A track with a knob to slide to its end before something happens that should not happen by a stray tap: dragged all the way, true once; let go before, it slides back. Enter or Space confirms with the focus. Gloss: a dark track, a light knob with an arrow, the words lit by a shine crossing them.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![slideToConfirm, normal](../controls/slidetoconfirm-normal.png) | ![slideToConfirm, touch screen](../controls/slidetoconfirm-touch-screen.png) | ![slideToConfirm, dark scheme](../controls/slidetoconfirm-dark-scheme.png) |

More states:

| Keyboard focus | Disabled |
|---|---|
| ![slideToConfirm, keyboard focus](../controls/slidetoconfirm-keyboard-focus.png) | ![slideToConfirm, disabled](../controls/slidetoconfirm-disabled.png) |

In the newer looks:

| Gloss | Glass |
|---|---|
| ![slideToConfirm: Gloss](../controls/slidetoconfirm-gloss.png) | ![slideToConfirm: Glass](../controls/slidetoconfirm-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![slideToConfirm: Gloss, dark](../controls/slidetoconfirm-gloss-dark.png) | ![slideToConfirm: Harmony](../controls/slidetoconfirm-harmony.png) |

```nim
if slideToConfirm("slide to pay 12.500 OMR"):
  discard
```

**API**

```nim
proc slideToConfirm*(label: string; key = ""; enabled = true): bool
```

A track with a knob to slide to its end before something happens that should not happen by
a stray tap -- "slide to answer", "slide to power off", "slide to pay": dragged all the way
(or nearly), true once; let go before, it slides back. With the focus, Enter or Space
confirms (a keyboard's press is meant); a screen reader's press too. Gloss: iOS 6's -- a
dark track sunk into the window, a light gray knob with an arrow on it, the words lit by
a shine that crosses them; Glass: a capsule, the knob in the highlight; Classic:
a groove with a 3.1 button in it.

## bigButton

A button as wide as the row and tall for a thumb, for the one thing a screen is for -- Start and Stop, Call, End, Pay -- gray, green, red or blue (`BigTone`). Gloss: its color lit as glass in a dark frame.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![bigButton, normal](../controls/bigbutton-normal.png) | ![bigButton, touch screen](../controls/bigbutton-touch-screen.png) | ![bigButton, dark scheme](../controls/bigbutton-dark-scheme.png) |

More states:

| Keyboard focus | Pressed | Disabled |
|---|---|---|
| ![bigButton, keyboard focus](../controls/bigbutton-keyboard-focus.png) | ![bigButton, pressed](../controls/bigbutton-pressed.png) | ![bigButton, disabled](../controls/bigbutton-disabled.png) |

In the newer looks:

| Gloss | Glass |
|---|---|
| ![bigButton: Gloss](../controls/bigbutton-gloss.png) | ![bigButton: Glass](../controls/bigbutton-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![bigButton: Gloss, dark](../controls/bigbutton-gloss-dark.png) | ![bigButton: Harmony](../controls/bigbutton-harmony.png) |

```nim
row([-1, -1]):
  if bigButton("Start", btGreen):
    discard
  if bigButton("Stop", btRed):
    discard
if bigButton("Lap"):
  discard
```

**API**

```nim
proc bigButton*(label: string; tone = btGray; enabled = true; key = ""): bool
```

A button as wide as the row and tall for a thumb, for the one thing a screen is for --
Start and Stop, Call, End, Pay. True when clicked (Space and Enter with the focus). Gloss:
iOS 6's -- its color lit as glass in a dark frame, the label large and white; Glass: a
flat capsule-cornered slab; Classic: a 3.1 push button, bold.

## texture

A surface drawn in code, in every look: linen, lined paper, felt, stitched leather, pinstripes -- a page's background, a notes page, a card table, a cover. `tint` changes its color.

| Normal |
|---|
| ![texture, normal](../controls/texture-normal.png) |

In the newer looks:

| Gloss | Glass |
|---|---|
| ![texture: Gloss](../controls/texture-gloss.png) | ![texture: Glass](../controls/texture-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![texture: Gloss, dark](../controls/texture-gloss-dark.png) | ![texture: Harmony](../controls/texture-harmony.png) |

```nim
let r = canvas(0, dp(120))
let w = (r.w - 4 * dp(6)) div 5
for i, k in [txLinen, txPaper, txFelt, txLeather, txPinstripe]:
  texture(rect(r.x + i * (w + dp(6)), r.y, w, r.h), k, tint = if k ==
      txPinstripe:
    color(197, 204, 212)
  else:
    Color())
```

**API**

```nim
proc texture*(r: Rect; kind: Texture; tint = Color(); lineH = 0)
```

Fills `r` with a surface drawn in code, in every look: linen, lined paper, felt, stitched
leather, pinstripes -- a page's background, a notes page, a card table, a cover. `tint`:
its color (alpha 0: its own -- linen gray, paper pale yellow, felt green, leather brown,
pinstripes the window's). `lineH`: paper's line spacing (0: a line of text's, `FontH`
and a little).

## vslider

A slider standing up, its highest value at its top: an equalizer's bands, a mixer's channels -- a label under each. Drag the knob or click along it; Up, Down, Page Up, Page Down, Home and End with the focus. Gloss: blue from its foot up to a round knob, as the sliders of then.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![vslider, normal](../controls/vslider-normal.png) | ![vslider, touch screen](../controls/vslider-touch-screen.png) | ![vslider, dark scheme](../controls/vslider-dark-scheme.png) |

More states:

| Keyboard focus | Disabled |
|---|---|
| ![vslider, keyboard focus](../controls/vslider-keyboard-focus.png) | ![vslider, disabled](../controls/vslider-disabled.png) |

In the newer looks:

| Gloss | Glass |
|---|---|
| ![vslider: Gloss](../controls/vslider-gloss.png) | ![vslider: Glass](../controls/vslider-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![vslider: Gloss, dark](../controls/vslider-gloss-dark.png) | ![vslider: Harmony](../controls/vslider-harmony.png) |

```nim
row:
  for i, name in ["31", "125", "500", "2k", "8k", "16k"]:
    if vslider(eqDemo[i], -12, 12, h = dp(150), label = name,
               ):
      discard
    if i == 2:
```

**API**

```nim
proc vslider*(v: var int; lo, hi: int; h = 0; label = ""; enabled = true;
              usual = low(int)): bool {.discardable.}
```

A slider standing up, bound to `v` in `lo..hi` -- `hi` at its top: an equalizer's band, a
mixer's channel; `label` under it (a band's "125"). Drag its knob, or click along it; Up,
Down, Page Up, Page Down, Home, End with the focus; the wheel while it has it. `h`: its
height (0: 8 lines). Gloss: iOS 6's -- a track cut in, blue from its foot up to a round
knob, gray to white above it; Glass and Classic their sliders' faces, standing. `usual`: what
two quick presses on it bring back (an equalizer's 0, 0.99.52).
True when `v` changed.

## ratingStars

A rating of 0 to 5 stars (or as many as asked): a tap on a star gives that many, on the one it has again none, a drag follows the finger; Left and Right, the digits, Home and End with the focus. Gloss: stars in the bars' slate blue, the missing ones dots, as the music player of then rated songs.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![ratingStars, normal](../controls/ratingstars-normal.png) | ![ratingStars, touch screen](../controls/ratingstars-touch-screen.png) | ![ratingStars, dark scheme](../controls/ratingstars-dark-scheme.png) |

More states:

| Keyboard focus | Disabled |
|---|---|
| ![ratingStars, keyboard focus](../controls/ratingstars-keyboard-focus.png) | ![ratingStars, disabled](../controls/ratingstars-disabled.png) |

In the newer looks:

| Gloss | Glass |
|---|---|
| ![ratingStars: Gloss](../controls/ratingstars-gloss.png) | ![ratingStars: Glass](../controls/ratingstars-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![ratingStars: Gloss, dark](../controls/ratingstars-gloss-dark.png) | ![ratingStars: Harmony](../controls/ratingstars-harmony.png) |

```nim
if ratingStars(starsDemo):
  discard
```

**API**

```nim
proc ratingStars*(v: var int; stars = 5; size = 0; enabled = true): bool {.discardable.}
```

A rating of 0 to `stars`: a tap or a click on a star gives that many (on the one it has
again: none), a drag along them follows the finger; Left and Right, 0 to 9, Home and End
with the focus. `size`: a star's height (0: a line's and a half; a finger's on a phone).
Gloss: iOS 6's -- stars of the bars' slate blue, the empty ones dots; Glass the
highlight's; Classic the text's. True when `v` changed.

## checkRow

A to-do's row: a round check at its start -- a tap on it ticks the task or not (`toggled`; Space with the focus) --, the rest of the row its page (`clicked`; Enter). Ticked, its title is gray. A due date at its end (`detailColor` red when it is late), a flag, a chevron.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![checkRow, normal](../controls/checkrow-normal.png) | ![checkRow, touch screen](../controls/checkrow-touch-screen.png) | ![checkRow, dark scheme](../controls/checkrow-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![checkRow, keyboard focus](../controls/checkrow-keyboard-focus.png) |

In the newer looks:

| Gloss | Glass |
|---|---|
| ![checkRow: Gloss](../controls/checkrow-gloss.png) | ![checkRow: Glass](../controls/checkrow-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![checkRow: Gloss, dark](../controls/checkrow-gloss-dark.png) | ![checkRow: Harmony](../controls/checkrow-harmony.png) |

```nim
tableGroup "Reminders":
  for i in 0 ..< todoDemo.len:
    discard checkRow(todoDemo[i][0], todoDemo[i][1], detail = todoDemo[i][2],
                     accessory = taChevron, flagged = i == 1, detailColor = (
      if i == 2:
        color(220, 40, 40)
      else:
        Color()
    ), key = "todo" & $i)
    if i == 1:
```

**API**

```nim
proc checkRow*(title: string; v: var bool; detail = ""; subtitle = ""; accessory = taNone;
               flagged = false; detailColor = Color(); enabled = true; key = ""): TableHit
```

A row of a `tableGroup` with a round check at its start -- a to-do, a reminder: a tap on the
check ticks it or not (`toggled`; Space with the focus), a tap on the rest of the row is
`clicked` (Enter) -- its page. Ticked, its title is gray. `detail` at its end (a due date;
`detailColor`: red when it is late), `subtitle` under the title, `flagged`: an orange flag
before the end, `accessory` as `tableRow`'s. Gloss: the check a shining blue disc with a
white tick, an empty ring before; Glass in the highlight; Classic 3.1's round
check. In edit mode (`editTableGroup`) the row is edited as `tableRow`'s are: its minus in
place of the check, its grip at its end (`deleted`, `tableMoved`). What it says is the user's own: it is
not translated.

## editRow

A list being edited, as a phone's: a red minus at each row's start -- tapped, it turns up and a Delete button comes at the row's end -- and a grip at its end to drag the row up or down (the others make way). It returns what was done (`RowEdit`: `reDelete`, `reMove` with `index` and `to`); the app changes its list. With the focus, Delete deletes and Alt+Up, Alt+Down move.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![editRow, normal](../controls/editrow-normal.png) | ![editRow, touch screen](../controls/editrow-touch-screen.png) | ![editRow, dark scheme](../controls/editrow-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![editRow, keyboard focus](../controls/editrow-keyboard-focus.png) |

In the newer looks:

| Gloss | Glass |
|---|---|
| ![editRow: Gloss](../controls/editrow-gloss.png) | ![editRow: Glass](../controls/editrow-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![editRow: Gloss, dark](../controls/editrow-gloss-dark.png) | ![editRow: Harmony](../controls/editrow-harmony.png) |

```nim
var e: RowEdit
tableGroup "Up Next":
  for i, t in editDemo:
    let x = editRow(t[0], i, detail = t[1])
    if i == 1:
    if x.kind != reNone:
      e = x
case e.kind
of reDelete:
  editDemo.delete(e.index)
of reMove:
  let t = editDemo[e.index]
  editDemo.delete(e.index)
  editDemo.insert(t, e.to)
of reNone:
  discard
```

**API**

```nim
proc editRow*(title: string; index: int; detail = ""; subtitle = ""; glyph = ""; tint = Color();
              picture: Bitmap = nil; deletable = true; movable = true; key = ""): RowEdit
```

A row of a `tableGroup` while its list is edited, as a phone's: a red minus at its start
-- tapped, it turns up and a Delete button comes at the row's end; tapped, the row is to be
deleted --, a grip at its end to drag it up or down the list (the rows round it make way;
let go, it is to be moved there). `index`: its place in the list, 0 at the top -- the rows
in the order they are, one `editRow` each. It returns what was done (`RowEdit`): the app
deletes or moves the row in its list -- after the loop that draws them: a list changed while `for`
goes through it ends the app. With the focus: Delete deletes, Alt+Up and Alt+Down
move it. `deletable`, `movable`: its minus, its grip. Gloss: iOS 6's -- the shining red
minus, the red Delete, the gray grip lines; the other looks their own.

## coverFlow

Covers in a row, the chosen one in the middle facing you, the others turned away to its sides and shining on the floor under them -- the music player's Cover Flow. Drag or flick them along, tap one at a side to bring it to the middle; Left, Right, Home, End with the focus; a tap on the middle one, or Enter, returns it (to open the album). Its title and subtitle under it.

| Normal | Touch screen |
|---|---|
| ![coverFlow, normal](../controls/coverflow-normal.png) | ![coverFlow, touch screen](../controls/coverflow-touch-screen.png) |

In the newer looks:

| Gloss | Glass |
|---|---|
| ![coverFlow: Gloss](../controls/coverflow-gloss.png) | ![coverFlow: Glass](../controls/coverflow-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![coverFlow: Gloss, dark](../controls/coverflow-gloss-dark.png) | ![coverFlow: Harmony](../controls/coverflow-harmony.png) |

```nim
let tl = ["Morning Tide", "Desert Roads", "Old Harbour", "Night Market",
          "Mountain Air", "Blue Hours", "Salt Wind"]
let sub = ["Al Bahr Quartet", "The Wadi Band", "Sohar Strings", "Lantern",
           "Hajar", "Late Trio", "Coastline"]
if flowCovers.len == 0:
  for i in 0 ..< tl.len:
    flowCovers.add demoCover(i)
discard coverFlow(flowCovers, flowAt, tl, sub, h = dp(260))
```

**API**

```nim
proc coverFlow*(covers: openArray[Bitmap]; sel: var int; titles: openArray[string] = [];
                subtitles: openArray[string] = []; h = 0; key = ""): int
```

Covers in a row, the chosen one (`sel`) in the middle facing you, the others turned away to
its sides and shining on the floor under them -- the music player's Cover Flow: drag or
flick them along, tap one at a side to bring it to the middle, Left and Right, Home and End
with the focus; the middle one's title and subtitle under it. `covers`: the pictures (nil:
a plain square). It returns the cover tapped, or Enter pressed on, in the middle (-1 none).
`h`: its height (0: as the room and the width allow).

## sideMenu

The app's places in a menu that slides out from the left over the page -- the page dimmed beside it --, as the music apps of 2012 had it: `sideMenuItem`s (an icon, a title, a count, the place shown drawn chosen) under `sideMenuHeader`s. `navBar(title, menu = true)` puts its three lines at the bar's start; Esc, the phone's Back or a tap beside the menu close it. On a tablet the same items sit down the left of the window, always there: `sideMenuItem` outside a `sideMenu`, `sideMenuBack` under them -- (0.99.45) without it Gloss's items take the window's ink. `sideMenuSection(title, open)`: a header with a chevron that folds what is under it ("Recents ⌄"). Gloss: the charcoal menu, its headers in lighter bars.

| Gloss | Glass |
|---|---|
| ![sideMenu: Gloss](../controls/sidemenu-gloss.png) | ![sideMenu: Glass](../controls/sidemenu-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![sideMenu: Gloss, dark](../controls/sidemenu-gloss-dark.png) | ![sideMenu: Harmony](../controls/sidemenu-harmony.png) |

```nim
var menuShown = true
var menuPlace = 1
var optionsShown = true

let places = [("Home", nfHome), ("Radio", nfWifi), ("Library", nfList),
              ("Settings", nfCog)]
if navBar(places[menuPlace][0], menu = true) == npBack:
  menuShown = true
label("Your stations, the top ones, a genre's...")
sideMenu(menuShown, 240):
  sideMenuHeader("Listen")
  for i in 0 .. 2:
    if sideMenuItem(places[i][0], places[i][1], if i == 1:
      "4"
    else:
      "", selected = menuPlace == i):
      menuPlace = i
      menuShown = false
  if sideMenuSection("Options", optionsShown):
    if sideMenuItem("Settings", nfCog, selected = menuPlace == 3):
      menuPlace = 3
      menuShown = false
```

**API**

```nim
template sideMenu*(open: var bool; width: int; body: untyped)
```

The app's places in a menu that slides out from the left edge while `open` (the right one
in a right-to-left interface), over the page -- dimmed beside it --, as tall as the window,
`width` pixels wide at most: its `sideMenuItem`s and `sideMenuHeader`s, a search box, a
panel when they are many. Esc, the phone's Back, a tap beside it close it. On a tablet the
same items sit down the left of the window, always there (`sideMenuItem` outside a
`sideMenu`). Gloss: the charcoal menu that slid out from under a page, its headers in
lighter bars.

```nim
proc beginSideMenu*(open: var bool; width = 280): bool
```

Starts a side menu (see `sideMenu`): true while it is `open`.

```nim
proc endSideMenu*()
```

Ends a `beginSideMenu`.

```nim
proc sideMenuItem*(title: string; glyph = ""; detail = ""; selected = false; enabled = true;
                   key = ""): bool
```

An item of a side menu (or of a tablet's column of them): its icon, its title, a gray
`detail` at its end (a count); `selected`: the place shown now, drawn chosen. True when
clicked or tapped (Enter, Space with the focus). Gloss: white on the charcoal, a light line
along its top and a dark one under it, the chosen one darker with the highlight's bar at
its edge -- in a `sideMenu` or over a `sideMenuBack`; (0.99.45) elsewhere, a column of the
app's own on the window, the window's ink as a list's rows, the chosen one in the highlight.

```nim
proc sideMenuHeader*(title: string)
```

A section's header in a side menu (or a column of its items): Gloss a lighter bar, its
title gray; the other looks the title small, gray.

```nim
proc sideMenuBack*(r: Rect)
```

The face of a side menu's items drawn outside a `sideMenu` -- a tablet's column of them
down the left: Gloss's charcoal, the window in the other looks. (0.99.45) Without it Gloss's
items take the window's ink, as a list's rows do.

```nim
proc sideMenuSection*(title: string; open: var bool; key = ""): bool {.discardable.}
```

(0.99.45) A section's header that folds what is under it -- "Recents ⌄" in a side menu or a
column of the app's own --: its title, a chevron after it (down open, right folded); a
click, a tap, Enter or Space turns `open`. True while open: draw its items then.

```nim
if sideMenuSection("Recents", showRecents):
  for c in recents: discard sideMenuItem(c.title, detail = c.ago)
```

## drawer

A panel that slides in from an edge -- `deLeft`, `deRight`, `deTop`, `deBottom` -- over the window, dimmed beside it, `size` pixels wide (or tall): filters, details, settings beside the page. Esc, the phone's Back, a click or a tap beside it close it; `beginDrawer` also takes a title (0.99.35).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![drawer, normal](../controls/drawer-normal.png) | ![drawer, touch screen](../controls/drawer-touch-screen.png) | ![drawer, dark scheme](../controls/drawer-dark-scheme.png) |

```nim
var drawerShown = true
var shotOnlyOpen = true

label("The orders, filtered by the panel beside them")
drawer(drawerShown, deRight, 200):
  heading("Filters", 3)
  checkbox("Paid", shotOnlyOpen)
  discard button("Apply")
```

**API**

```nim
template drawer*(open: var bool; edge: DrawerEdge; size: int; body: untyped)
```

A panel that slides in from `edge` while `open` -- `deLeft`, `deRight`, `deTop`,
`deBottom` --, over the window, dimmed beside it: `size` pixels wide (from a side) or tall
(from the top or the bottom), as tall or as wide as the window. Filters, details, settings
beside the page. Esc, the phone's Back, a click or a tap beside it close it. `beginDrawer`
also takes a title.

```nim
proc beginDrawer*(open: var bool; edge = deRight; size = 320; title = ""): bool
```

Starts a drawer (see `drawer`): true while it is `open`.

```nim
proc endDrawer*()
```

Ends a `beginDrawer`.

## navRail

A tablet's places down its side: an icon each with its name under it, the place shown on a capsule of the highlight -- what a phone's tab bar is at its foot, on a screen wide enough to keep its height for the page. `badges`: a count, or a dot ("•"), on an icon. Up and Down move along it with the focus; Enter or Space chooses. True when the choice changed.

| Gloss | Glass |
|---|---|
| ![navRail: Gloss](../controls/navrail-gloss.png) | ![navRail: Glass](../controls/navrail-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![navRail: Gloss, dark](../controls/navrail-gloss-dark.png) | ![navRail: Harmony](../controls/navrail-harmony.png) |

```nim
var railAt = 0

row([84, -1]):
  navRail(["Home", "Search", "Library", "Settings"], railAt,
          [nfHome, nfSearch, nfList, nfCog], badges = ["", "", "3", "•"])
  col:
    heading(["Home", "Search", "Library", "Settings"][railAt])
    label("The page of the place chosen.")
```

**API**

```nim
proc navRail*(labels: openArray[string]; sel: var int; glyphs: openArray[string];
              w = 0; badges: openArray[string] = []; key = "navrail";
              transition = ptNone): bool {.discardable.}
```

A tablet's places down its side: a column of icons, each with its name under it, the one
shown on a capsule of the highlight (Harmony: in the highlight's color) -- what a phone's
tab bar is at its foot, on a screen
wide enough to keep its height for the content (Android's navigation rail, a tablet's
sidebar in the newer looks). `w`: its width (80 design pixels; never under 64 of them); it
takes the height left.
`badges`: a count or a dot ("•") on an icon ("" none). Up and Down move between them with
the focus, Enter or Space chooses. True when `sel` changed. `transition` (0.99.32): how
`navPages` changes the pages it draws.

## posterShelf, logoShelf

Shelves of pictures, as a film or music service lays out its home (`retroui/shelves`): posters the finger slides sideways under their heading -- tall, wide or square, the ten best numbered, a line of how much was watched along each, a gray line under its name, "See All" by the heading -- and a row of round logos with their names. Only the posters on the screen are asked for, and the pictures of the next few before they are slid to. The left and right keys go along a shelf, as a TV's remote does (and with `arrowFocus`, on by itself on a TV, the up and down keys go between shelves); a poster with a `shared` key moves to the page it opens (`sharedRect`). A shelf scrolled out of sight is not drawn. `posterRow(title, pictures, key)` is the simplest: a heading over pictures you have and their names.

| Gloss | Glass |
|---|---|
| ![posterShelf, logoShelf: Gloss](../controls/postershelf-gloss.png) | ![posterShelf, logoShelf: Glass](../controls/postershelf-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![posterShelf, logoShelf: Gloss, dark](../controls/postershelf-gloss-dark.png) | ![posterShelf, logoShelf: Harmony](../controls/postershelf-harmony.png) |

```nim
let shelfPics = @[samplePicture(80, 120, 0), samplePicture(80, 120, 1),
                  samplePicture(80, 120, 2), samplePicture(80, 120, 3)]
let filmNames = ["Harbour", "The Dunes", "Night Train", "Salt", "Monsoon",
                 "Old Town"]

discard posterShelf("Continue Watching", 6, proc (i: int): ShelfItem =
  let pic = if i < 4:
    shelfPics[i]
  else:
    nil
  ShelfItem(title: filmNames[i], subtitle: $(20 + 7 * i) & " min left",
            picture: pic, progress: 0.2 + 0.12 * float(i)), key = "continue",
                    seeAll = true)
discard posterShelf("Top 10", 6, proc (i: int): ShelfItem =
  ShelfItem(title: filmNames[5 - i], picture: shelfPics[(i + 1) mod 4]),
                    key = "top", numbered = true, width = dp(70))
discard logoShelf([ShelfItem(title: "News"),
                   ShelfItem(title: "Sport", progress: 0.4),
                   ShelfItem(title: "Films", picture: shelfPics[2]),
                   ShelfItem(title: "Music")], "channels", size = dp(48))
```

**API**

```nim
proc posterShelf*(title: string; count: int; item: proc (i: int): ShelfItem; key: string;
                  shape = ssPoster; numbered = false; seeAll = false; width = 0; ahead = 3;
                  wantPicture: proc (i: int) = nil; snap = false): ShelfHit
```

A shelf of `count` pictures under `title` ("": no heading), slid sideways by a finger, the
wheel or the keys; `item(i)` asked only for those on the screen, `wantPicture(i)` for the
`ahead` past them -- their pictures fetched before they are slid to. `numbered`: each with
its place before it, large (the ten best). `width`: a picture's width (0: the shape's own).
`snap` (0.99.4): let go, it comes to rest with a picture at its start (`scrollSnap`). A
remote's or the keys' focus glides along it, the one focused a little larger (0.99.4).

```nim
proc posterShelf*(title: string; items: openArray[ShelfItem]; key: string; shape = ssPoster;
                  numbered = false; seeAll = false; width = 0): ShelfHit
```

A shelf of `items` (see the other `posterShelf`).

```nim
proc posterRow*(title: string; pictures: openArray[(string, Bitmap)]; key: string;
                shape = ssPoster): int
```

The simplest shelf (0.99.1): `title` over pictures and their names -- the one tapped (-1
none). `posterShelf` for the rest (only what shows asked for, progress, held, See All).

```nim
proc logoShelf*(items: openArray[ShelfItem]; key: string; size = 0): int
```

A row of round logos, their names under them -- as many as fit: channels, people. The one
tapped (-1 none). `size`: a logo's width (0: 62 points).

```nim
proc shelfHeading*(title: string; seeAll = false): bool
```

A shelf's heading: its title, bold, and "See All" at its end -- true when that was pressed.

```nim
proc shelfPicture*(r: Rect; it: ShelfItem; corner: float)
```

One of a shelf's pictures in `r`: its picture filling it (or its color and first letter),
darkened when `dim`, its progress line, its badge.

```nim
proc bigNumeral*(r: Rect; n: int)
```

A place among the ten best: its numeral large and hollow -- an outline, the page's color in
it -- at the foot of `r`, as the film services draw them.

## heroBanner

A banner of titles across the page, as a film service's home opens (0.99.4, `retroui/shelves`): one title at a time -- its picture filling it, darker toward its foot under its name, a line and its key --, swiped sideways one title a swipe, on to the next by itself every `everyMs` while nobody touches it, dots under it saying which. The left and right keys with the focus on it go along (a TV's remote); a tap or Enter is `hit`, its key `action`. A picture by its file or web address (`src`) is fetched, decoded at its size and kept by the kit.

| Gloss | Glass |
|---|---|
| ![heroBanner: Gloss](../controls/herobanner-gloss.png) | ![heroBanner: Glass](../controls/herobanner-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![heroBanner: Gloss, dark](../controls/herobanner-gloss-dark.png) | ![heroBanner: Harmony](../controls/herobanner-harmony.png) |

```nim
let heroPics = @[samplePicture(380, 210, 1), samplePicture(380, 210, 2)]

let b = heroBanner(3, proc (i: int): HeroItem =
  HeroItem(title: ["Harbour", "The Dunes", "Night Train"][i],
           subtitle: "2026 · Drama · 1 h 52 min", picture: (
    if i < 2:
      heroPics[i]
    else:
      nil
  ), action: "Play"), "home", height = dp(210))
if b.action >= 0:
  toast("Playing " & ["Harbour", "The Dunes", "Night Train"][b.action])
```

**API**

```nim
proc heroBanner*(count: int; item: proc (i: int): HeroItem; key: string; height = 0;
                 everyMs = 7000): HeroHit
```

A banner across the page, one title at a time -- its picture filling it, darker toward its
foot under its name, a line and its key --, swiped sideways one title a swipe (`scrollSnap`
paging), going on to the next by itself every `everyMs` while nobody touches it (0: never),
dots under it saying which. The left and right keys with the focus on it go along (a TV's
remote), Enter or a tap is `hit`. `height` 0: nine sixteenths of its width, at most two
fifths of the window. `item(i)` asked only for the titles in view.

## titleCard

A title's card where it is laid out -- inside a `bottomSheet`, as the film services show one when a poster is tapped (0.99.4): its picture across the top, its name, a line of what it is, a few lines of what it is about, and its keys in a row, the first the main one (Enter's). It gives the key pressed.

| Gloss | Glass |
|---|---|
| ![titleCard: Gloss](../controls/titlecard-gloss.png) | ![titleCard: Glass](../controls/titlecard-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![titleCard: Gloss, dark](../controls/titlecard-gloss-dark.png) | ![titleCard: Harmony](../controls/titlecard-harmony.png) |

```nim
let cardPic = samplePicture(320, 180, 2)

discard titleCard(TitleCard(title: "The Dunes",
                            meta: "2026 · 2 h 4 min · 13+", picture: cardPic, plot: "Two sisters cross the sands to find the well their father spoke of, " &
    "and the town that grew round it while they were away.",
                            actions: @["Play", "My List"]))
```

**API**

```nim
proc titleCard*(c: TitleCard; plotLines = 4): int
```

A title's card where it is laid out -- inside a `bottomSheet` (retroui/mobile) as the film
services show one when a poster is tapped: its picture across the top, its name, a line of
what it is, `plotLines` of what it is about, and its keys in a row (the first the main one,
Enter's). The key pressed (its place in `actions`; -1 none).

## waitFor

Something asked for and not here yet -- a page's list, a guide, a search (0.99.4): pale lines a light passes along where it will be; past `timeoutMs` the words that it is taking long, and Try Again, whose press is `wsRetry` (ask for it again). Nothing once it is `ready`.

| Gloss | Glass |
|---|---|
| ![waitFor: Gloss](../controls/waitfor-gloss.png) | ![waitFor: Glass](../controls/waitfor-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![waitFor: Gloss, dark](../controls/waitfor-gloss-dark.png) | ![waitFor: Harmony](../controls/waitfor-harmony.png) |

```nim
var guideReady = false

case waitFor("guide", guideReady, timeoutMs = 15000, what = "The guide")
of wsRetry:
  guideReady = false
else:
  discard
```

**API**

```nim
proc waitFor*(key: string; ready: bool; timeoutMs = 15_000; lines = 3; what = ""): WaitState
```

(0.99.4) Something asked for and not here yet -- a page's list, a guide, a search --: while
it is not `ready`, `lines` pale lines a light passes along where it will be; past
`timeoutMs` the words that it is taking long ("`what` is taking long", "It is taking long")
and Try Again, whose press is `wsRetry` (the wait begun again). `key` names the wait.

## backdropHeader

A picture across the top of a page -- a film's -- inside its panel: as the page scrolls the picture drifts a third as fast, and its foot fades into the page (`gradientFill`). It gives its rectangle: the poster and the title go on it. Without a picture, its color shaded.

| Gloss | Glass |
|---|---|
| ![backdropHeader: Gloss](../controls/backdropheader-gloss.png) | ![backdropHeader: Glass](../controls/backdropheader-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![backdropHeader: Gloss, dark](../controls/backdropheader-gloss-dark.png) | ![backdropHeader: Harmony](../controls/backdropheader-harmony.png) |

```nim
let backPic = samplePicture(380, 200, 1)

beginPanel(-1, "film-page", plain = true)
let top = backdropHeader(backPic, dp(170))
textOutlined(top.x + dp(12), top.y + top.h - dp(44), "Harbour",
             color(255, 255, 255), color(0, 0, 0),
             style(bold = true, size = 1.6), 1)
label("2026 · Drama · 1 h 52 min", 0.9)
label("A town by the sea, a ship that never came in, and the people who waited for it.")
endPanel()
```

**API**

```nim
proc backdropHeader*(b: Bitmap; height: int; drift = 3; tint = Color()): Rect
```

A picture across the top of a page, `height` high -- a film's page --, inside its `panel`:
as the page scrolls it drifts `drift` times slower than the page (3: a third as fast), and
its foot fades into the page. Without a picture: `tint` (or the page's face) shaded. Its
rectangle: draw the poster, the title on it.

```nim
proc gradientFill*(r: Rect; top, bottom: Color; radius = 0.0; smooth = smoothCorners)
```

`r` filled from `top` at its top to `bottom` at its foot, their colors and their alphas
both between them (0.99): a picture fading into the page (`withAlpha(page, 0)` to `page`),
a shade under a caption. Its corners rounded `radius`. An alpha of 0 (`Color()`) is opaque,
as everywhere; `withAlpha(c, 0)` clear.

```nim
proc textOutlined*(x, y: int; s: string; fill, outline: Color; st: TextStyle; width = 1)
```

`s` in `fill` with an outline of `outline` round its letters, `width` logical pixels thick
(0.99): a caption on a picture, a place's large numeral. Hollow letters: `fill` the color
of what is under them; the outline alone: `withAlpha(fill, 0)`.

0.99.1: the outline drawn once -- each letter's grown from it in the glyph cache (round, up to
15 pixels thick), on the GPU as on the CPU; text the kit does not draw itself (the system's,
with icons in it) is still drawn round its place.

---

[The guide](../controls.md) · Before: [App parts](app-parts.md) · Next: [Files](files.md)
