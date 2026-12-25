# The everyday calls

Nearly everything an app is made of, on one page. All of it comes with
`import retroui` (a few with one more import, named beside them), and **it stays
as it is**: these names, their parameters in this order and what they do. A
program that uses every one of them is built and run at each change of the kit
(`tests/test_everyday.nim`). The rest of the kit has the same shape, so once
this page is easy, so is that.

The four things to know:

1. The code under `app` runs for each frame. A control is a **call**: it draws
   itself and says what happened.
2. What a control changes is **your own variable**: `edit name`, `checkbox("&Paid",
   paid)`. Nothing to copy in or out.
3. What opens, opens by a **bool**: `dialog(open, "Title", 300): ...` shows while
   `open` is true and sets it to false as it closes.
4. `&` before a letter is its key (Alt and the letter); `&&` is a plain "&".

## The app and its frame

| Call | What it is for |
|---|---|
| `app "Name", 640, 480: ...` | the window and the code of each frame |
| `quitApp()`, `closeGuard(dirty, name, save)` | the end; the question before unsaved work is lost |
| `setTitle(title)` | the window's title |
| `wakeIn(ms)` | a frame that soon: a clock, a countdown |
| `hotkeyPressed("Ctrl+S")` | a shortcut |
| `appearanceSettings()` | the user's own look, colors, size and font: put it in a dialog |
| `setLook(lookGlass)` | the look the app starts in, light or dark as the system |

## Layout

| Call | What it is for |
|---|---|
| `row: ...`, `row([120, -1, -2]): ...` | side by side; widths: a fixed 120, one share of the rest, two shares |
| `col: ...`, `col(200): ...` | one under another, in a row |
| `spring()`, `space(12)` | room that pushes the rest to the end; a gap |
| `form 90: ...` with `field "&Name:": ...` | labels at one width, boxes after them (`form 0`: as wide as the labels are) |
| `group "Title": ...`, `card "Title": ...` | a part with a frame; a part on a card |
| `panel: ...`, `panel(-1): ...` | a part that scrolls when it does not fit (-1: down to the window's foot) |
| `height = -1`, `rows = -1` | a table, a list, a chart as tall as the room left, less what is written under it |
| `tabs page, ["One", "Two"]: ...` | pages of one place |
| `split(pos, -1, 160, 240): ... do: ...` | two parts and a bar to drag, each left its least |
| `isCompact()`, `adaptive(260): ...` | a narrow window; columns as many as fit |
| `dp(13)` | a size of your own, in design pixels |
| `withId(record.id): ...` | round the controls of one row of a list, so each keeps its own state |

## Words and pictures

| Call | What it is for |
|---|---|
| `label "Text"`, `heading "Title"`, `paragraph long` | a line; a title; text that wraps |
| `link("Open the page")` | words to press |
| `badge(3)`, `pill("Paid")`, `statusPill("Ready", stGood)` | a count; a tag; a state |
| `picture("photo.jpg", w = dp(200))` (`retroui/picture`) | a picture from a file or an address, loaded off the frame |
| `label keptText(n, $n & " files")` | a text made again only when `n` changes |

## Buttons and choices

| Call | What it is for |
|---|---|
| `button("&Save")`, `button("OK", isDefault = true)` | a press; the one Enter presses |
| `toolButton("Bold", checked = bold)` | a small one for a bar, on or off |
| `checkbox("&Paid", paid)`, `toggle("&Sound", sound)` | yes or no; the same as a switch |
| `radio("&Cash", kind, 0)`, `segmented(["Day", "Week"], view)` | one of a few |
| `combo(items, sel)`, `listbox(items, sel, rows = 6)` | one of many: dropped down; always open |
| `checkList(items, checked)` | several of many |

## Typing

| Call | What it is for |
|---|---|
| `edit name`, `edit(pin, password = true)` | a line of text |
| `editArea(notes, lines = 6)` | several lines |
| `searchBox(query)` | a search, with its glass and its clear button |
| `comboEdit(city, cities)`, `autocomplete(city, cities)` | typing or picking; typing with offers |
| `intEdit count`, `numberEdit price`, `spin(count, 0, 99)`, `slider(volume, 0, 100)` | numbers |
| `datePicker day`, `timePicker(hour, minute)`, `colorPicker ink` | a day, a time, a color |
| `inputField("E-mail", mail, error = problem)` | a box with its label, a hint and what is wrong with it |

## Data

| Call | What it is for |
|---|---|
| `grid(cols, rows, cell, sel)` | a table: only the rows in view are asked for, a hundred thousand scroll as ten do |
| `openPieMenu("tools")`, `pieMenu("tools", ["Brush", "Fill"])` | commands round the pointer: a right click, a finger held |
| `tableView(v, cols, rows, cell, sel)` | ... that the user sorts, groups, filters and searches, your rows left as they are |
| `gridOf(people, sel)`, `formOf(person)` | a table and a form made from your own type |
| `tree sel, 12: ...` with `branch`, `leaf` | folders in folders |
| `chart("Sales", chBar, months, [series("2026", sales)])` | 21 kinds of chart |

## Menus and bars

| Call | What it is for |
|---|---|
| `menubar: ...`, `menu "&File": ...`, `menuItem("&Open...", "Ctrl+O")`, `submenu`, `menuSeparator()` | the menus |
| `contextMenu: ...` | the right button's, a long press's |
| `toolbar: ...`, `statusbar("Ready", "3 files")` | the bars |

## Asking and telling

| Call | What it is for |
|---|---|
| `dialog(open, "Title", 320): ...` | a window of your own over the app |
| `msgBox(open, "Title", "Delete it?", ["&Delete", "Cancel"])` | a question; gives the button, -1 meanwhile |
| `inputBox(open, "Rename", "New name:", name)` | one line asked |
| `filePicker(open, path)` | a file to open, or to save as |
| `progressBox(open, "Copying", file, done)` | work to wait for |
| `aboutBox(open, "Ledger", "2.0")` | the About box |
| `toast "Saved"` | said, and gone by itself |
| `banner("You are offline", bkWarning)` | said, and staying in the page |
| `progress(0.4)`, `spinner()` | how far; busy |
| `emptyState(nfInbox, "No mail")` | a list with nothing in it |

## A phone's page

| Call | What it is for |
|---|---|
| `navBar("Title", back = "Back", action = "Edit")` | the bar at the top |
| `bottomNav(items, tab)` | the tabs at the foot |
| `pageView(nav): ...` with `nav.push("note")` | pages over pages, Back in every way the system has it |
| `tableGroup "Account": ...` with `tableRow`, `tableSwitch` | rows on a card, as settings have them |
| `bottomSheet(open, "Filter"): ...` | a sheet from below |
| `actionSheet(open, "Photo", ["Take", "Choose"])`, `alertBox(open, "Sure?")` | a choice; a question |
| `swipeRow("Note", ["Delete"])`, `pullRefresh(loading)` | a row's actions; a page pulled down |

## Work, files, the system

| Call | What it is for |
|---|---|
| `job(proc (): T = ...)` (`retroui/jobs`) | work off the screen's thread: `done`, `value`, `error` |
| `fetch(url)` (`retroui/jobs`) | a request, the same way |
| `loadSettings("ledger")`, `saveSettings("ledger", s)` | what the app remembers |
| `putClipboardText(s)`, `getClipboardText()` | the clipboard |
| `openUrl(url)`, `openFile(path)` | the browser; the program for a file |
| `notify`, `share`, `haptic`, `systemHas`, `systemAllowed`, `askSystem` (`retroui/systemall`) | [the system's features](system.md) |
| `setUiLanguage("ar", words)`, `tr("Hello")` | the app in another language |

## Drawing your own

| Call | What it is for |
|---|---|
| `let r = canvas(200, 80)` | a place in the layout, yours to draw in |
| `fill(r, c)`, `box(r, c)`, `line(x0, y0, x1, y1, c)`, `roundRect(r, 6, c)`, `disc(x, y, 8, c)` | shapes |
| `text(x, y, "Hi", c)`, `drawBitmap(r, picture)` | words; a picture |

## Which one?

Where the kit has two calls that sound alike:

| You want | Take | Not |
|---|---|---|
| to say something happened | `toast` | `msgBox`: it stops the work for an OK |
| to say something is so | `banner`, in the page | `toast`: it goes |
| to tell someone who left the app | `notify` | `toast`: nobody sees it |
| to ask for a yes or a no | `msgBox` (a desktop), `alertBox` (a phone) | `dialog` with two buttons |
| a few settings over the page | `dialog` (a desktop), `bottomSheet` (a phone) | a new page |
| a part that scrolls | `panel` | `scrollPanel`: the same with no frame round it |
| settings in rows | `tableGroup` | `group` with check boxes, on a phone |
| one of two to five | `segmented`, `radio` | `combo`: two presses for one |
| one of many | `combo`; with typing `comboEdit` | `radio` twenty times |
| a number a person knows | `intEdit`, `numberEdit` | `slider` |
| a number a person feels | `slider` | `intEdit` |
| your bar in the title bar's place, as today's apps | `app(..., frame = wfUnified)` | a title bar drawn by hand |
| work that takes over a tenth of a second | `job` | doing it in the frame: the window stands still |

## Where to next

Each control, with pictures and all its options: [the controls guide](controls.md).
What stays, what may still move and how a change reaches you:
[stability.md](stability.md).
