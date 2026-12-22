# Containers

[The guide](../controls.md) · Before: [Progress and status](progress-and-status.md) · Next: [Menus and bars](menus-and-bars.md)

Groups, cards, forms, tabs, scrolling and splitters are in
[Layout](layout.md). Here are the ones that fold and the tabs of documents.

## expander

A header that folds away what most people do not need.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![expander, normal](../controls/expander-normal.png) | ![expander, touch screen](../controls/expander-touch-screen.png) | ![expander, dark scheme](../controls/expander-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![expander, keyboard focus](../controls/expander-keyboard-focus.png) |

```nim
var more = true

expander("Advanced settings", more):
  label "Hidden until it is opened"
```

**API**

```nim
template expander*(label: string; open: var bool; body: untyped)
```

A section that opens and closes (click its header, or Left/Right).

## accordionHeader

Sections of which one is open at a time: true for the open one, so draw its content then.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![accordionHeader, normal](../controls/accordion-normal.png) | ![accordionHeader, touch screen](../controls/accordion-touch-screen.png) | ![accordionHeader, dark scheme](../controls/accordion-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![accordionHeader, keyboard focus](../controls/accordion-keyboard-focus.png) |

```nim
var openSection = 0

for i, t in ["General", "Advanced", "About"]:
  if accordionHeader(t, i, openSection):
    label("The " & t & " section")
```

**API**

```nim
proc accordionHeader*(title: string; index: int; open: var int): bool
```

One header of an accordion (sections of which one is open at a time):
true when section `index` is the open one -- draw its contents then.
A click opens it (or closes it when it was open: `open` -1).

```nim
for i, t in ["General", "Advanced"]:
  if accordionHeader(t, i, openSection): label "..."
```

## tabStrip (document tabs)

The tabs of open documents, each with its icon and its x, and a + for a new one; tabs can be dragged to order them.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![tabStrip (document tabs), normal](../controls/tabstrip-normal.png) | ![tabStrip (document tabs), touch screen](../controls/tabstrip-touch-screen.png) | ![tabStrip (document tabs), dark scheme](../controls/tabstrip-dark-scheme.png) |

More states:

| Keyboard focus | Mouse over |
|---|---|
| ![tabStrip (document tabs), keyboard focus](../controls/tabstrip-keyboard-focus.png) | ![tabStrip (document tabs), mouse over](../controls/tabstrip-mouse-over.png) |

```nim
var docTab = 0
var docTabs = @["Report.txt", "Notes.md", "Budget.csv"]

discard tabStrip(docTabs, docTab, [pxText, pxMarkdown, pxSheet])
```

**API**

```nim
proc tabStrip*(labels: openArray[string]; sel: var int; glyphs: openArray[string] = [];
               closable = true; addButton = true; dropKind = "";
               enabled = true; look = tabLook): TabStripEvent
```

Document tabs (a browser's, a file manager's): a strip of tabs with
an x to close each and a + to add one; the page is yours to draw under
it. Tabs shrink when there are many, and scroll when they still do not
fit (arrow buttons, the wheel, a finger). With `dropKind`, a drag of
that kind resting on a tab selects it, and dropping on it is reported.
Keys: Ctrl+Tab / Ctrl+Shift+Tab anywhere; Left, Right, Home, End when
the strip has the focus. The middle button closes a tab; a right click
or a long press reports `menu` (show a menu with `contextMenu` after).

## pageView, pageHeader: pages over pages

Pages one over another, as phones go through an app (Qt's StackView, Flutter's Navigator): `push` opens a page over the one shown, sliding in, and Back goes back -- `pageHeader`'s Back, Esc, Alt+Left, the phone's Back. Pages are names, so `case nav.page` reads as the app's map.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![pageView, pageHeader: pages over pages, normal](../controls/pageview-normal.png) | ![pageView, pageHeader: pages over pages, touch screen](../controls/pageview-touch-screen.png) | ![pageView, pageHeader: pages over pages, dark scheme](../controls/pageview-dark-scheme.png) |

```nim
var pageNav = initPages("inbox")
pageNav.push("message")

pageView(pageNav):
  case pageNav.page
  of "inbox":
    pageHeader(pageNav, "Inbox")
  of "message":
    pageHeader(pageNav, "Lunch on Thursday?")
    label "From: Aisha"
    paragraph "The new place by the harbour, at one?"
```

**API**

```nim
proc pop*[T](v: PVec[T]): PVec[T]
```

A vector of `v`'s items but its last (nothing copied while its last items stay).

## listDetail

A list beside the details of what is picked in it -- side by side where the window has room, the list alone on a phone and the details over it (with Back) once one is picked. The second picture is a phone's, a person picked.

| A wide window | A phone, one picked |
|---|---|
| ![listDetail: A wide window](../controls/listdetail-a-wide-window.png) | ![listDetail: A phone, one picked](../controls/listdetail-a-phone-one-picked.png) |

```nim
var people = ["Maryam", "Salim", "Aisha", "Khalid"]
var personSel = 0
var personOpen = false

listDetail(personOpen, 140):
  if listbox(people, personSel, rows = 6):
    personOpen = true
do:
  label people[personSel], bold = true
  label "Engineer, Sohar"
  button("&Message")
```

## hoverCard

A card about the control drawn just before -- a person, a link, an avatar -- (0.99.44): shown once the pointer has rested on it half a second, kept while the pointer is on it or on the card; on a touch screen while it is held. `beginHoverCard` and `endHoverCard` are its two halves.

| Normal | Dark scheme |
|---|---|
| ![hoverCard, normal](../controls/hovercard-normal.png) | ![hoverCard, dark scheme](../controls/hovercard-dark-scheme.png) |

```nim
link("@foxoman")
hoverCard(260, 90):
  label "Sultan Al Isaiee", bold = true
  label "Retro Nim UI\'s maker"
```

**API**

```nim
template hoverCard*(w, h: int; body: untyped)
```

(0.99.44) A card about the control drawn just before -- a person's name, a link, an avatar --
shown while the pointer rests on it (half a second), on a touch screen while it is held:

```nim
link("@foxoman")
hoverCard(280, 110):
  label "Sultan Al Isaiee", bold = true
  label "Retro Nim UI's maker"
```

```nim
proc beginHoverCard*(w = 280; h = 120; delayMs = 500): bool
```

(0.99.44) Starts a card about the control drawn last (`ui.lastRect`): shown under it once
the pointer has rested on it `delayMs`, kept while the pointer is on it or on the card, on a
touch screen held. True while it shows -- draw its content, then `endHoverCard`. See
`hoverCard`.

```nim
proc endHoverCard*()
```

(0.99.44) Ends a `beginHoverCard`.

## aspectBox

A place as wide as the row that keeps its shape (0.99.44) -- 16 / 9, 4 / 3, 1 --: a picture's, a video's, a map's. `aspectBox(ratio)` gives the place to draw in; `aspectBox(ratio): ...` lays controls out in it.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![aspectBox, normal](../controls/aspectbox-normal.png) | ![aspectBox, touch screen](../controls/aspectbox-touch-screen.png) | ![aspectBox, dark scheme](../controls/aspectbox-dark-scheme.png) |

```nim
let box = aspectBox(16 / 9, w = dp(260))
roundRect(box, float(dp(10)), mixColor(ui.theme.window, ui.theme.text, 0.1))
text(box.x + dp(12), box.y + dp(10), "16 : 9", ui.theme.gray)
```

**API**

```nim
proc aspectBox*(ratio: float; w = 0): Rect
```

(0.99.44) A place as wide as the row (or `w`), as high as `ratio` says -- 16 / 9, 4 / 3, 1 --:
a picture's, a video's, a map's. Draw in it, or `pushFrame` it for controls.

```nim
template aspectBox*(ratio: float; body: untyped)
```

(0.99.44) `body` laid out in a place of the row's width that keeps `ratio`.

## carousel

Slides swiped across (0.99.44) -- a finger's swipe, the arrows at its sides, the dots under it, Left and Right with the focus --; its block draws the one shown, `c.slide`. `beginCarousel` and `endCarousel` are its two halves; `CarouselState` keeps where it is.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![carousel, normal](../controls/carousel-normal.png) | ![carousel, touch screen](../controls/carousel-touch-screen.png) | ![carousel, dark scheme](../controls/carousel-dark-scheme.png) |

```nim
var roomSlides: CarouselState
let roomPics = @[samplePicture(320, 160, 0), samplePicture(320, 160, 1),
                 samplePicture(320, 160, 2)]

carousel(roomSlides, roomPics.len, dp(160)):
  drawBitmapCover(place(0, dp(160), fill = true), roomPics[roomSlides.slide])
```

**API**

```nim
template carousel*(c: var CarouselState; count, h: int; body: untyped)
```

(0.99.44) Slides swiped across -- a finger's swipe, the arrows at its sides, the dots under it,
Left and Right --, `count` of them `h` high; `body` draws the one shown, `c.slide`:

```nim
carousel(rooms, photos.len, dp(200)):
  drawBitmapCover(place(0, dp(200), fill = true), photos[rooms.slide])
```

```nim
proc beginCarousel*(c: var CarouselState; count, h: int; key = ""): Rect
```

(0.99.44) Starts a carousel `h` high of `count` slides: the slide's place to draw it in
(`c.slide` the one shown). `endCarousel` draws its arrows and dots, takes a finger's swipe
and the arrow keys.

```nim
proc endCarousel*(c: var CarouselState; count: int)
```

(0.99.44) Ends a `beginCarousel`: the arrows at its sides (none on a touch screen), the dots
under it.

## maskedPicture

A picture cut to a shape (0.99.44): a circle, a squircle, a rounded square, a hexagon, a triangle, a star, a heart, a diamond (`MaskShape`), placed in the layout. A circle's and a rounded one's are drawn as they are; the others' a copy cut once and kept.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![maskedPicture, normal](../controls/maskedpicture-normal.png) | ![maskedPicture, touch screen](../controls/maskedpicture-touch-screen.png) | ![maskedPicture, dark scheme](../controls/maskedpicture-dark-scheme.png) |

```nim
let maskPic = samplePicture(64, 64, 3)

row:
  for shape in [mkCircle, mkSquircle, mkHexagon, mkStar, mkHeart, mkDiamond]:
    maskedPicture(maskPic, dp(52), dp(52), shape)
```

**API**

```nim
proc maskedPicture*(pic: Bitmap; w, h: int; shape = mkCircle)
```

(0.99.44) `pic` drawn `w` x `h` cut to `shape` -- a circle, a squircle, a rounded square, a
hexagon, a triangle, a star, a heart, a diamond -- placed in the layout. A circle's and a
rounded one's are drawn as they are; the others' a copy cut once and kept.

---

[The guide](../controls.md) · Before: [Progress and status](progress-and-status.md) · Next: [Menus and bars](menus-and-bars.md)
