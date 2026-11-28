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

---

[The guide](../controls.md) · Before: [Progress and status](progress-and-status.md) · Next: [Menus and bars](menus-and-bars.md)
