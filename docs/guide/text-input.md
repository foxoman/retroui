# Text input

[The guide](../controls.md) · Before: [Choices](choices.md) · Next: [Numbers, dates, colors](numbers-dates-colors.md)

Every text box has Cut, Copy, Paste, Undo and its menu (a right click, a
long press), selects with the mouse, the keyboard and fingers, and takes
Arabic and any text the system's input method gives. Its caret blinks for
`CaretBlinkFor` (10 seconds) after it last moved, then stays shown: a
window left with a text box focused runs no frames.

## edit

A one-line text box bound to a `string`: true when the text changed. `password` hides it, `readOnly` lets it be selected and copied only. `focusEdit(id)` gives it the focus, its caret at the end, nothing selected (the focus Tab gives selects it all); letters typed while it is drawn `inert` wait for it. A double click chooses a word (held, the choice grows by words); on a touch screen what a finger chose has a handle at each end, dragged to move that end, and a finger held on a word chooses it with its menu.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![edit, normal](../controls/edit-normal.png) | ![edit, touch screen](../controls/edit-touch-screen.png) | ![edit, dark scheme](../controls/edit-dark-scheme.png) |

More states:

| Keyboard focus | Disabled |
|---|---|
| ![edit, keyboard focus](../controls/edit-keyboard-focus.png) | ![edit, disabled](../controls/edit-disabled.png) |

```nim
var name = "Sultan"
var secret = "hunter2"

form 0:
  field "&Name:":
    edit(name)
  field "&Password:":
    edit(secret, password = true)
```

**API**

```nim
proc edit*(s: var string; w = 0; password = false;
           enabled = true; readOnly = false; invalid = false;
           h = 0; style = TextStyle(); hint = ""; maxLen = 0; autoExit = false;
           spell = false): bool {.discardable.}
```

A one-line text box bound to `s`; true when the text changed.
`readOnly`: selected and copied, not changed. `invalid`: red, what is
typed is not right yet (a form says so as it is typed). `style`: its
text's (large, bold, serif): the box grows with it; `h`: its height.
`hint`: gray words in it while it is empty ("New task"), its name for screen readers.
`maxLen`: at most that many characters (more typed or pasted are left out). `autoExit`
with it: filled, the focus goes on to the next box by itself, with what was typed past its
end -- for the parts of a fixed code (a card's groups of four, a date's day, month and
year), sparingly, as the guide says. `spell` (0.99.48): misspelled words underlined, their
corrections in its menu -- a title, a subject, not a name or a code (`import retroui/spell`).

```nim
proc editAt*(id: Id; s: var string; r: Rect; multi, pass, enabled: bool;
             allowed: set[char] = {}; right = false; frameless = false;
             wrap = false; readOnly = false; invalid = false; spell = false): bool
```

A text box at `r` (for widgets made of one: spin, number fields...).
`allowed` limits the characters typed, `right` aligns the text right,
`frameless` leaves out the border and the field's face (the widget
around draws them -- or the app's own box shows under the text: 0.99.9),
`wrap` (several lines) wraps long lines at the words, `readOnly`: the
text is selected, copied and scrolled through, not changed.
`invalid`: what is typed is not right yet (a date that is none): the
box is red until it is. `spell` (0.99.48): its misspelled words underlined in red, corrections
in its menu (`import retroui/spell`).
Its menu (a right click, a long press): Cut, Copy, Paste, Delete,
Select all. In a right-to-left interface its text keeps its own
direction (a line of Arabic at the right, of Latin at the left, an
empty box's caret at the right), not mirrored with the frame.

```nim
proc focusEdit*(id: Id; caretAtEnd = true)
```

(0.99.40, Kaff) Gives the text box `id` the focus, its caret at the end of its text (or its
start), nothing selected: typing anywhere goes on in it -- a launcher's search. (The focus
Tab gives a one-line box selects all of it, which the next letter replaced.) Its id: the
box's `ui.lastId` from a frame before.

## edit with maxLen, autoExit

A box for a few characters (`maxLen`), and with `autoExit` the focus goes on to the next box by itself once it is full -- with what was typed past its end: the parts of a fixed code, a card's groups of four. Sparingly, as the guide says.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![edit with maxLen, autoExit, normal](../controls/autoexit-normal.png) | ![edit with maxLen, autoExit, touch screen](../controls/autoexit-touch-screen.png) | ![edit with maxLen, autoExit, dark scheme](../controls/autoexit-dark-scheme.png) |

More states:

| Keyboard focus | Disabled |
|---|---|
| ![edit with maxLen, autoExit, keyboard focus](../controls/autoexit-keyboard-focus.png) | ![edit with maxLen, autoExit, disabled](../controls/autoexit-disabled.png) |

```nim
var part1 = "4111"
var part2 = "1111"
var part3 = ""

row:
  edit(part1, w = dp(56), maxLen = 4, autoExit = true)
  edit(part2, w = dp(56), maxLen = 4, autoExit = true)
  edit(part3, w = dp(56), maxLen = 4)
```

**API**

```nim
proc edit*(s: var string; w = 0; password = false;
           enabled = true; readOnly = false; invalid = false;
           h = 0; style = TextStyle(); hint = ""; maxLen = 0; autoExit = false;
           spell = false): bool {.discardable.}
```

A one-line text box bound to `s`; true when the text changed.
`readOnly`: selected and copied, not changed. `invalid`: red, what is
typed is not right yet (a form says so as it is typed). `style`: its
text's (large, bold, serif): the box grows with it; `h`: its height.
`hint`: gray words in it while it is empty ("New task"), its name for screen readers.
`maxLen`: at most that many characters (more typed or pasted are left out). `autoExit`
with it: filled, the focus goes on to the next box by itself, with what was typed past its
end -- for the parts of a fixed code (a card's groups of four, a date's day, month and
year), sparingly, as the guide says. `spell` (0.99.48): misspelled words underlined, their
corrections in its menu -- a title, a subject, not a name or a code (`import retroui/spell`).

## editArea

Text of several lines, `lines` high (-1: down to the bottom), with its scroll bars.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![editArea, normal](../controls/editarea-normal.png) | ![editArea, touch screen](../controls/editarea-touch-screen.png) | ![editArea, dark scheme](../controls/editarea-dark-scheme.png) |

More states:

| Keyboard focus | Disabled |
|---|---|
| ![editArea, keyboard focus](../controls/editarea-keyboard-focus.png) | ![editArea, disabled](../controls/editarea-disabled.png) |

```nim
var notes = "Line one\nLine two\nLine three"

editArea(notes, lines = 4)
```

**API**

```nim
proc editArea*(s: var string; lines = 6; w = 0;
               enabled = true; wrap = true; readOnly = false; spell = false; h = 0;
               style = TextStyle()): bool {.discardable.}
```

A multi-line text box with a scroll bar. `lines` < 0 fills the
height left in the window; `h` (0.99.62): its height in pixels, `lines` not asked. Long lines wrap at the words (`wrap`
false: they scroll sideways). `readOnly`: the text can be selected,
copied and scrolled through, not changed (a log, a message's source). `spell` (0.99.48): the
misspelled words underlined in red, a right click on one offers its corrections, Ignore All and
Add to Dictionary (`import retroui/spell`; for every such box: `setSpellBoxes()`). `style` (0.99.62): its
text's -- larger, serif, a font of the app's own (`style(font = appFont(...))`). `editLetterAt`: the letter
under a point of it; `selectInEdit`: words chosen in it by the program.

```nim
proc editLetterAt*(s: string; x, y: int; id = Id(0)): int
```

(0.99.62) The place in `s`, in bytes, of the letter boundary nearest to the point `x`, `y` in the text box that shows
it -- `edit`, `editArea`, `editAt` --, drawn this frame: `id`'s, or the one drawn last. A point outside the box: the
nearest one in it (ask `mouseIn(ui.lastRect)` first when that matters). -1: no such box.

```nim
proc editLetterPlace*(s: string; at: int; id = Id(0)): Rect
```

(0.99.62) Where the caret stands before the letter at byte `at` of `s`, in the text box that shows it
(`editLetterAt`): as tall as a line, one pixel wide, in the window's pixels -- outside the box when it is scrolled out
of sight. Empty: no such box.

```nim
proc editSelection*(id: Id): tuple[anchor, caret: int]
```

(0.99.62) What is chosen in the text box `id` (its `ui.lastId`), in bytes of its text: from where it began to the
caret -- the two the same: nothing, the caret alone.

```nim
proc selectInEdit*(id: Id; anchor, caret: int; focus = true)
```

(0.99.62) Chooses from outside what is selected in the text box `id`: from byte `anchor` of its text to `caret`, where
the caret is then (the same twice: the caret alone); past its end is its end. The box scrolls to the caret, and with
`focus` has the keys: a selection shows in the box that has them.

## Spelling: spell = true, setSpellBoxes

With `import retroui/spell`: a red line under a misspelled word; a right click on it (a long press) for the corrections, Ignore All and Add to Dictionary. `setSpellBoxes()`: every box of several lines. Your own text: `squiggle` in `spellRed()`. The checker is the system's, or the dictionaries in `dict/` (`retrokit spell en ar`).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![Spelling: spell = true, setSpellBoxes, normal](../controls/spelling-normal.png) | ![Spelling: spell = true, setSpellBoxes, touch screen](../controls/spelling-touch-screen.png) | ![Spelling: spell = true, setSpellBoxes, dark scheme](../controls/spelling-dark-scheme.png) |

```nim
var subject = "Your order"
var reply = "Dear Salim, we recieved your order and will sned it on Monday."

edit(subject, spell = true)
editArea(reply, spell = true, lines = 4)
```

**API**

```nim
proc squiggle*(x, y, w: int; c: Color; clip: Rect)
```

A misspelled word's wavy line, `w` pixels wide from `x`, its top at `y`, inside `clip`; the
waves keep their places on the screen, so pieces of a word join up. (Before 0.99.48:
`retroui/richedit`'s.)

```nim
proc spellRed*(): Color
```

The red of a misspelled word's line, on the fields' color now.

```nim
proc setSpellBoxes*(on = true)
```

(0.99.48) Every text box of several lines checks its spelling, as a browser's do -- not only
those given `spell = true`. The checker: `import retroui/spell`.

## searchBox

A box with a magnifier, its hint while empty, and an x that clears it. `entered()` (0.99.38) is true the frame Enter is pressed in the text box drawn just before -- a search box, an `edit`: the search made then, not at every letter; `typing()` says a text box has the keys, so the app's one-letter shortcuts wait.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![searchBox, normal](../controls/searchbox-normal.png) | ![searchBox, touch screen](../controls/searchbox-touch-screen.png) | ![searchBox, dark scheme](../controls/searchbox-dark-scheme.png) |

More states:

| Keyboard focus | Disabled |
|---|---|
| ![searchBox, keyboard focus](../controls/searchbox-keyboard-focus.png) | ![searchBox, disabled](../controls/searchbox-disabled.png) |

```nim
var query = "invoices"

searchBox(query, "Search invoices")
```

**API**

```nim
proc searchBox*(s: var string; placeholder = "Search"; w = 0;
                enabled = true): bool {.discardable.}
```

A text box with a magnifier and a clear button; true when the text
changed. Esc clears it. (On a phone its keyboard's Enter says Search. 0.99.59: true too when the word its keyboard still
holds did: look for `withWord(s)`, as one types.)

```nim
proc entered*(): bool
```

(0.99.38) Enter was pressed this frame in the one-line text box drawn last -- `edit`,
`searchBox`, a combo box's, a form's: its submit, asked right after it (Jamra's search read
the key itself with `keyHit`, or put a default button beside it). The key is left for a
default button.

```nim
searchBox(query)
if entered(): runSearch(query)
```

## autocomplete

A text box whose choices that match drop under it as you type: Down and Up pick, Enter or a click takes one.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![autocomplete, normal](../controls/autocomplete-normal.png) | ![autocomplete, touch screen](../controls/autocomplete-touch-screen.png) | ![autocomplete, dark scheme](../controls/autocomplete-dark-scheme.png) |

```nim
var acCity = ""

autocomplete(acCity, ["Muscat", "Muttrah", "Sohar", "Salalah", "Nizwa", "Sur"],
             w = 200)
```

**API**

```nim
proc autocomplete*(s: var string; choices: openArray[string]; w = 0; rows = 6;
                   enabled = true): bool {.discardable.}
```

A text box whose list of `choices` that begin with (or hold) what is
typed drops under it: Down and Up pick, Enter or Tab or a click takes
one, Esc closes it. True when the text changed.

## maskedEdit

Typing into a mask: `#` a digit, `A` a letter, `U` an upper-case letter, `X` a letter or digit, `*` anything. `maskRaw` gives what was typed without the mask.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![maskedEdit, normal](../controls/maskededit-normal.png) | ![maskedEdit, touch screen](../controls/maskededit-touch-screen.png) | ![maskedEdit, dark scheme](../controls/maskededit-dark-scheme.png) |

More states:

| Keyboard focus | Disabled |
|---|---|
| ![maskedEdit, keyboard focus](../controls/maskededit-keyboard-focus.png) | ![maskedEdit, disabled](../controls/maskededit-disabled.png) |

```nim
var phone = "96891234"

row:
  label "&Phone:"
  maskedEdit(phone, "+### #### ####")
```

**API**

```nim
proc maskedEdit*(value: var string; mask: string; w = 0;
                 enabled = true): bool {.discardable.}
```

A field typed into `mask` (see `maskFormat`): the literals are there
already, the caret jumps over them, only what a slot takes goes in
(Arabic-Indic digits become digits). `value` holds the characters
typed, without the literals (`maskFormat` shows them, `maskFull`
tells when it is complete). Left, Right, Home, End, Backspace,
Delete, Ctrl+C / Ctrl+V. True when `value` changed.

```nim
proc maskFormat*(value, mask: string; blank = '_'): string
```

`value` (the characters typed) laid into `mask`:
`maskFormat("96891234567", "+### #### ####")` is "+968 9123 4567";
slots not typed yet show `blank`. Mask characters: `#` or `9` a
digit, `A` a letter, `U` a letter made upper case, `L` lower case,
`X` a letter or digit, `*` any; ``\`` takes the next one as it is; the
rest is shown as it is.

```nim
proc maskFull*(value, mask: string): bool
```

Every slot of `mask` is typed, each with what it takes.

```nim
proc maskRaw*(text, mask: string): string
```

The characters typed, from a text laid out like `mask` (or typed
loosely: what does not fit the next slot is skipped).

## comboEdit

A text box with a list beside it: type anything, or drop the list (Alt+Down, F4, the arrow) and pick. It suggests what begins with what is typed.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![comboEdit, normal](../controls/comboedit-normal.png) | ![comboEdit, touch screen](../controls/comboedit-touch-screen.png) | ![comboEdit, dark scheme](../controls/comboedit-dark-scheme.png) |

More states:

| Clicked / open |
|---|
| ![comboEdit, clicked / open](../controls/comboedit-clicked-open.png) |

```nim
var city = "Ber"

comboEdit(city, ["Berlin", "Bern", "Beirut", "Muscat", "Sohar"], w = dp(180),
          )
```

**API**

```nim
proc comboEdit*(text: var string; items: openArray[string]; w = 0;
                enabled = true): bool {.discardable.}
```

A text field that suggests matching `items` as you type (or lists
them all from its button, Alt+Down, F4, or Enter when nothing was
typed; F4, Alt+Up or Esc close it). Up/Down, Enter, Esc work in the
list; none is picked until Down (or the mouse) points at one, so Enter
on its own keeps what was typed -- and is then the app's or the default
button's, as in any text box (0.99.50).

## hotkeyEdit

A box that takes the next key pressed, with Ctrl, Alt and Shift, as a shortcut ("Ctrl+Shift+S"). `hotkeyPressed` tells when that shortcut is pressed.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![hotkeyEdit, normal](../controls/hotkeyedit-normal.png) | ![hotkeyEdit, touch screen](../controls/hotkeyedit-touch-screen.png) | ![hotkeyEdit, dark scheme](../controls/hotkeyedit-dark-scheme.png) |

More states:

| Keyboard focus | Disabled |
|---|---|
| ![hotkeyEdit, keyboard focus](../controls/hotkeyedit-keyboard-focus.png) | ![hotkeyEdit, disabled](../controls/hotkeyedit-disabled.png) |

```nim
var hotkey = "Ctrl+Shift+S"

row:
  label "&Save as:"
  hotkeyEdit(hotkey)
```

**API**

```nim
proc hotkeyEdit*(keys: var string; w = 0; enabled = true): bool {.discardable.}
```

A box that takes the next key pressed, with its Ctrl, Alt and Shift,
as a shortcut ("Ctrl+Shift+S"); Backspace or Delete alone clears it,
Tab and Esc leave it. True when it changed.

```nim
proc hotkeyText*(key: KeyCode; mods: set[Modifier]): string
```

"Ctrl+Shift+S" for Ctrl + Shift + S; on a Mac "Cmd+Shift+S" -- Cmd is
reported as Ctrl there, the Control key as the Gui key ("Control+"),
Option as Alt ("Option+") -- elsewhere the Gui key is "Win+".

```nim
proc parseHotkey*(s: string): tuple[key: KeyCode; mods: set[Modifier]]
```

"Ctrl+Shift+S" -> (KeyS, {CtrlPressed, ShiftPressed}); KeyNone when it
is not a shortcut. "Cmd" is Ctrl on every system (the key shortcuts
are made with: Cmd on a Mac, Ctrl elsewhere), so a shortcut kept on one
is the same on the others; "Control" is a Mac's Control key there (the
Gui key), Ctrl elsewhere.

```nim
proc hotkeyPressed*(s: string): bool
```

The shortcut `s` ("Ctrl+S") was pressed this frame (and not used yet);
uses it. On a Mac "Ctrl+S" is Cmd+S, as `s` written either way.

## codeEdit

A code editor: Nim, Python, C, JSON or shell colored as you type (the colors follow the scheme, dark ones too), line numbers, Tab and Shift+Tab indent the lines picked, Enter keeps the indent (and adds one after `:` or `=`), Ctrl+/ comments lines, its own undo, and what `find` names shown and found with F3. `readOnly` for code to read and copy (the Gallery's View, This Page's Code).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![codeEdit, normal](../controls/codeedit-normal.png) | ![codeEdit, touch screen](../controls/codeedit-touch-screen.png) | ![codeEdit, dark scheme](../controls/codeedit-dark-scheme.png) |

More states:

| Keyboard focus | Disabled |
|---|---|
| ![codeEdit, keyboard focus](../controls/codeedit-keyboard-focus.png) | ![codeEdit, disabled](../controls/codeedit-disabled.png) |

```nim
var source = "import retroui\n\n# a counter\nvar count = 0\napp \"Counter\", 240, 90:\n  if button(\"&Add\"): inc count\n  label \"Count: \" & $count\n"

codeEdit(source, lines = 9, lang = clNim, find = "count",
         readOnly = not shotEnabled)
```

## terminalView (retroui/terminal)

A terminal (`import retroui/terminal`): the user's shell, or any program that runs in one (`top`, `vim`, `htop`, a build), through a pseudo-terminal on Linux, macOS, the BSDs and Android, and Windows 10's pseudo-console, drawn as xterm draws it -- the 16 colors, the 256 and every RGB, bold, italic, underlined, inverse; the cursor; the lines that scrolled off kept to scroll back to; the screen a full-screen program draws on and leaves; lines and boxes drawn whole from cell to cell. The mouse chooses text (a double click a word, three a line), Ctrl+Shift+C copies it (Cmd+C on a Mac), Ctrl+Shift+V or Shift+Insert pastes, a right click has the same in a menu -- and the app's own items (`menu`), and the terminal's (Clear Scrollback, Reset); `terminalEditItems`, `terminalViewItems` and `terminalItems` put them in the app's menu bar. Ctrl+Shift+= and Ctrl+Shift+- make its text bigger and smaller (`zoomText`), `findText` finds in all it kept, Shift+Page Up and Page Down scroll back a screen at a time. Arabic and Hebrew are shown as they are read -- a row in the order Unicode's bidirectional algorithm gives, its direction its first strong letter's, Arabic's letters joined (`bidi`; `shownText`) -- the mouse choosing and the cursor where the letters are; a screen reader reads the screen as text. `boldBright` shows bold text in the bright eight of the 16 colors, as a PC did, `boldText` every letter bold; `terminalKeysFirst` before an app's menu bar gives the program Alt and a letter and F10. A program that asks for the mouse gets its clicks and the wheel; one that asks for kitty's keyboard protocol gets its keys as kitty sends them (Esc and Ctrl+I told from Tab, keys let go, every key as an escape: `kbFlags`), and the pictures a program sends by kitty's graphics protocol are shown in their cells and scroll with the text (`showPicture`: one of the app's own). `term.spawn()` starts the user's shell (`running`, `exitCode`, `title`); without a program a terminal shows what the app `feed`s it -- a build's output in its colors -- and what is typed goes to `onInput`.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![terminalView (retroui/terminal), normal](../controls/terminal-normal.png) | ![terminalView (retroui/terminal), touch screen](../controls/terminal-touch-screen.png) | ![terminalView (retroui/terminal), dark scheme](../controls/terminal-dark-scheme.png) |

```nim
var term = newTerminal()
term.feed("\e[1;32msultan@desk\e[0m:\e[1;34m~/retro\e[0m$ ls\r\n" &
    "\e[1;34mdocs\e[0m  \e[1;34mexamples\e[0m  README.md  \e[1;32mretrokit\e[0m\r\n" &
    "\e[1;32msultan@desk\e[0m:\e[1;34m~/retro\e[0m$ git log --oneline -1\r\n" &
    "\e[33mcd4ebc6\e[0m 0.72.0: the Glass look\r\n" &
    "\e[1;32msultan@desk\e[0m:\e[1;34m~/retro\e[0m$ echo مرحبا Retro\r\n" &
    "مرحبا Retro\r\n" &
    "\e[1;32msultan@desk\e[0m:\e[1;34m~/retro\e[0m$ ")

terminalView(term, lines = 7)
```

**API**

```nim
proc newTerminal*(cols = 80; rows = 24; scrollback = 10_000): Terminal
```

A terminal of `cols` x `rows` cells (the view sizes it to its box), keeping `scrollback`
lines that scrolled off.

```nim
proc spawn*(t: Terminal; command: seq[string] = @[]; cwd = ""; env: openArray[(string, string)] = []): bool
```

Runs `command` (the user's shell when empty: `defaultShell`) in the terminal, in `cwd`,
with `env` added to its environment (TERM is xterm-256color); false, and why in `error`,
when it cannot. What it writes is shown as it comes, what is typed goes to it; `running`
while it goes on, `exitCode` once it ended.

```nim
proc terminalView*(t: Terminal; w = 0; lines = 24; focusFirst = false; menu: proc () = nil)
```

The terminal in a box `w` wide (0: the row's width) and `lines` rows of its text high (-1:
the height left) -- its size in cells made to fit it, the program told. Takes the keys
while it has the focus (Tab and the arrows too) -- as kitty sends them to a program that
asks (`kbFlags`) -- the wheel scrolls back through what scrolled off; the mouse chooses
text (double-click a word, triple a line), Ctrl+Shift+C copies it, Ctrl+Shift+V and
Shift+Insert paste, Ctrl+Shift+= and Ctrl+Shift+- make its text bigger and smaller
(Ctrl+Shift+0: back). The pictures a program sends by kitty's graphics protocol are shown
in their cells. A right click has a menu: Copy, Paste, Select All, then what `menu` adds
(its `menuItem`s: the app's own), then the terminal's own (`terminalItems`). For the
app's menu bar: `terminalEditItems`, `terminalViewItems`, `terminalItems`.

```nim
proc feed*(t: Terminal; data: string)
```

`data` written to the terminal, as a program writes it: text, and the escape sequences
that move the cursor, color, erase, scroll.

```nim
proc showPicture*(t: Terminal; png: string; cols = 0; rows = 0)
```

A picture (a PNG file's bytes) shown at the cursor as a program shows one by kitty's
graphics protocol -- `cols` x `rows` cells (0: as big as it is), the cursor moved past it,
scrolled with the text: what an app shows of its own in the terminal it writes to (`feed`).

```nim
proc send*(t: Terminal; data: string)
```

`data` to the program, as if typed (to `onInput` when there is none).

```nim
proc paste*(t: Terminal; text: string)
```

`text` given to the program as pasted (marked so for one that asks: a shell then takes it
as text, not as commands typed).

```nim
proc update*(t: Terminal): bool {.discardable.}
```

What the program wrote since, taken and shown; the terminal's answers sent to it. The view
does it each frame; a terminal not drawn can be kept going with it. True when something
came.

```nim
proc stop*(t: Terminal; signal = 1)
```

The program told to end (SIGHUP by default: as when a terminal is closed; on Windows it is
ended).

```nim
proc close*(t: Terminal)
```

The program ended and the terminal let go of it.

```nim
proc resize*(t: Terminal; cols, rows: int)
```

The screen made `cols` x `rows` cells (the view does it as its box changes): lines cut or
made longer; fewer rows, the top ones scroll off -- the cursor's row stays in sight; the
program is told (SIGWINCH).

```nim
proc screenText*(t: Terminal): string
```

The screen's text, a line a row (the blanks at their ends left out).

```nim
proc selectionText*(t: Terminal): string
```

The text chosen with the mouse ("" when none): a line a row, rows the text wrapped across
joined.

```nim
proc selectNone*(t: Terminal)
```

Nothing chosen (a find starts again from the bottom).

```nim
proc findText*(t: Terminal; text: string; back = true; matchCase = false): bool
```

The next `text` in what scrolled off and the screen -- before the text chosen (`back`) or
after it, from the bottom (or the top) when none is -- chosen, and the view scrolled to it;
false when there is no more.

```nim
proc zoomText*(t: Terminal; steps: int)
```

The terminal's text bigger (`steps` > 0) or smaller by a tenth a step, between half and
three times the UI's; 0: as big as the UI's.

```nim
proc reset*(t: Terminal; clear = false)
```

The terminal as it starts: the modes, the colors, the character sets, the pictures and the
keys' flags back, the screen blank; `clear`: what scrolled off forgotten too. The program
goes on.

```nim
proc terminalEditItems*(t: Terminal)
```

The terminal's Copy, Paste and Select All as items of a menu of the app's own (its menu
bar's Edit menu), with their keys.

```nim
proc terminalViewItems*(t: Terminal)
```

The terminal's text bigger, smaller and back to its size, as items of a menu of the app's
own (View), with their keys.

```nim
proc terminalItems*(t: Terminal)
```

The terminal's own commands as items of a menu of the app's own (Terminal): Clear
Scrollback, Reset, Reset and Clear.

```nim
proc kbFlags*(t: Terminal): int
```

The kitty keyboard protocol's flags the program asked for on the screen shown now (0: keys
as xterm sends them): 1 Esc and modified keys told apart, 2 releases too, 4 the shifted
key too, 8 every key as an escape, 16 the text with it.

```nim
proc kittyKeyBytes*(t: Terminal; key: KeyCode; mods: set[Modifier]; release = false): string
```

What a key sends a program that turned the kitty keyboard protocol on (`kbFlags`): Esc and
Ctrl, Alt and Super with any key told apart from what typing makes (CSI code;mods u); with
flag 2 the key let go (`release`) too; with 4 the shifted key; with 8 every key, text too,
as an escape, and with 16 the text it types. "" for a key the text it types says enough
(or a release not asked for).

```nim
proc pictureCount*(t: Terminal): int
```

How many pictures are placed in the screen and what scrolled off (the kitty graphics
protocol's placements).

```nim
proc imageCount*(t: Terminal): int
```

How many pictures the program sent are kept (placed or not).

```nim
proc waitOutput*(t: Terminal; text: string; ms = 5000): bool
```

Updates the terminal until `text` is on its screen (true) or `ms` went by (false): for
tests and scripts.

```nim
proc defaultShell*(): seq[string]
```

The user's shell: $SHELL, else /bin/sh (/system/bin/sh on Android); on Windows %COMSPEC%
(cmd.exe).

```nim
proc terminalKeysFirst*(t: Terminal)
```

The keys an app's menu bar would take -- Alt and a letter, F10 -- given to the program in
the terminal while it has the focus (bash's Alt+B and Alt+F, Midnight Commander's and
htop's F10): call it before the menu bar. Alt pressed and let go alone still opens the
menu bar, and so does the mouse.

```nim
proc shownText*(t: Terminal; row: int): string
```

The text of row `row` of the screen as it is shown, its cells from left to right: a row
with right-to-left letters (Arabic, Hebrew) in the order it is read (`bidi`), else as
`text`.

## inputGroup

A text box with parts in it (0.99.44): `lead` before the text ("https://", a glyph), `trail` after it (".com", "OMR") and a button at its end (`action`). `ev.changed` when the text changed, `ev.acted` when the button was pressed or Enter typed in it.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![inputGroup, normal](../controls/inputgroup-normal.png) | ![inputGroup, touch screen](../controls/inputgroup-touch-screen.png) | ![inputGroup, dark scheme](../controls/inputgroup-dark-scheme.png) |

More states:

| Keyboard focus | Disabled |
|---|---|
| ![inputGroup, keyboard focus](../controls/inputgroup-keyboard-focus.png) | ![inputGroup, disabled](../controls/inputgroup-disabled.png) |

```nim
var siteName = "foxoman"

let ev = inputGroup(siteName, lead = "https://", trail = ".net", action = "Go",
                    )
if ev.acted:
  discard
```

**API**

```nim
proc inputGroup*(s: var string; lead = ""; trail = ""; action = ""; placeholder = ""; w = 0;
                 enabled = true; key = ""): InputGroupEvent {.discardable.}
```

(0.99.44) A text box with parts in it: `lead` before the text ("https://", a glyph `nfSearch`),
`trail` after it (".com", "OMR"), and a button at its end (`action`: "Go", a glyph). The text
typed is `s`. `w` its width (0: the row's).

## composer

The box a message is written in, as today's chat apps have it (0.99.45): one line 44 points high, growing a line at a time as the words wrap, to `maxLines` (then it scrolls); a + at its start (`attach`: `ev.attach`), the send button at its end, filled when there is something to send. Enter sends -- `ev.sent`, the words in `ev.text`, the box emptied --, Shift+Enter starts a line, a phone's keyboard says Send. `busy`: the send button stops (`ev.stop`). From `retroui/parts`.

| Web | Harmony |
|---|---|
| ![composer: Web](../controls/composer-web.png) | ![composer: Harmony](../controls/composer-harmony.png) |

| Glass, dark |
|---|
| ![composer: Glass, dark](../controls/composer-glass-dark.png) |

```nim
var composerDraft = "Rewrite the homepage hero"

let ev = composer(composerDraft, "Ask anything")
if ev.sent:
  discard
```

**API**

```nim
proc composer*(s: var string; placeholder = "Message"; maxLines = 6; busy = false; attach = true;
               w = 0; enabled = true; key = ""): ComposerEvent {.discardable.}
```

(0.99.45) The box a message is written in, as today's chat apps have it: one line 44 points
high -- not a tall box waiting --, growing a line at a time as the words wrap, to `maxLines`
(then it scrolls); a + at its start (`attach`), the send button at its end, filled when
there is something to send; Enter sends, Shift+Enter starts a line, a phone's keyboard says
Send. `busy` (an answer coming): the send button is a stop button. The text sent comes in
`text`, the box emptied.

```nim
let e = composer(draft, "Ask anything", busy = chat.busy)
if e.sent: chat.send(e.text)
if e.stop: chat.stop()
```

## workingDots

Something at work -- an answer being written, a page loading --: three dots that brighten in turn and a word after them, in a line of their own ("••• Working"). They move only while drawn, and not at all when less movement is asked (0.99.45). From `retroui/parts`; `typingBubble` is the same in a message's bubble.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![workingDots, normal](../controls/workingdots-normal.png) | ![workingDots, touch screen](../controls/workingdots-touch-screen.png) | ![workingDots, dark scheme](../controls/workingdots-dark-scheme.png) |

```nim
workingDots("Working")
```

**API**

```nim
proc workingDots*(label = "Working"; small = true)
```

(0.99.45) Something at work -- an answer being written, a page loading --: three dots that
brighten in turn and `label` after them, in a line of its own (a chat's "••• Working"). It
moves only while it is drawn, and not at all when less movement is asked.

## otpEdit

A one-time code's boxes (0.99.44): a digit each, the next box taken as one is typed, Backspace goes back, a code pasted fills them all; the number keyboard on a phone. True when all are filled. `secret`: dots in place of the digits.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![otpEdit, normal](../controls/otpedit-normal.png) | ![otpEdit, touch screen](../controls/otpedit-touch-screen.png) | ![otpEdit, dark scheme](../controls/otpedit-dark-scheme.png) |

More states:

| Keyboard focus | Disabled |
|---|---|
| ![otpEdit, keyboard focus](../controls/otpedit-keyboard-focus.png) | ![otpEdit, disabled](../controls/otpedit-disabled.png) |

```nim
var otpCode = "4831"

if otpEdit(otpCode, 6):
  discard
```

**API**

```nim
proc otpEdit*(code: var string; digits = 6; enabled = true; key = ""; secret = false): bool {.discardable.}
```

(0.99.44) A one-time code's boxes, `digits` of them: digits typed fill them in turn (a code
pasted, all at once), Backspace takes the last back; a phone's keyboard of digits comes up.
True when the code was just completed -- `code.len == digits` -- so the app checks it then.
`secret` shows dots.

## phoneEdit, phoneNumber

A phone number with its country (0.99.44): the country's flag and code in a list, the number typed beside it with the phone keyboard. `phoneNumber(country, number)` the whole number, +968 and its digits; `phoneCountries` the list.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![phoneEdit, phoneNumber, normal](../controls/phoneedit-normal.png) | ![phoneEdit, phoneNumber, touch screen](../controls/phoneedit-touch-screen.png) | ![phoneEdit, phoneNumber, dark scheme](../controls/phoneedit-dark-scheme.png) |

More states:

| Keyboard focus | Disabled |
|---|---|
| ![phoneEdit, phoneNumber, keyboard focus](../controls/phoneedit-keyboard-focus.png) | ![phoneEdit, phoneNumber, disabled](../controls/phoneedit-disabled.png) |

```nim
var phoneCountry = 0
var phoneDigits = "9123 4567"

discard phoneEdit(phoneCountry, phoneDigits)
```

**API**

```nim
proc phoneEdit*(country: var int; number: var string; w = 0; enabled = true; key = ""): bool {.discardable.}
```

(0.99.44) A phone number with its country: the country picked from a list of them by its
code ("+968 OM"), the number typed after it, a phone's keyboard for it. True when either
changed. The whole number: `phoneNumber(country, number)`.

```nim
proc phoneNumber*(country: int; number: string): string
```

(0.99.44) The whole number of a `phoneEdit` -- its country's code and the digits typed:
"+96891234567".

## multiSelect

A choice of several shown as chips (0.99.44): each with an x to take it out; a click on the box opens the list of them all, a check box each. `chosen` the indexes chosen, in the order they were; true when it changed.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![multiSelect, normal](../controls/multiselect-normal.png) | ![multiSelect, touch screen](../controls/multiselect-touch-screen.png) | ![multiSelect, dark scheme](../controls/multiselect-dark-scheme.png) |

More states:

| Keyboard focus | Disabled | Clicked / open |
|---|---|---|
| ![multiSelect, keyboard focus](../controls/multiselect-keyboard-focus.png) | ![multiSelect, disabled](../controls/multiselect-disabled.png) | ![multiSelect, clicked / open](../controls/multiselect-clicked-open.png) |

```nim
var wantedExtras = @[0, 2]

discard multiSelect(["Breakfast", "Parking", "Pool", "Late check-out"],
                    wantedExtras)
```

**API**

```nim
proc multiSelect*(options: openArray[string]; chosen: var seq[int]; placeholder = "Choose...";
                  w = 0; enabled = true; key = ""): bool {.discardable.}
```

(0.99.44) A box of the options chosen, each a chip with an x to take it out; a click on the
box opens the list of them all, a check box each. `chosen` the indexes chosen, in the
order they were. True when it changed.

---

[The guide](../controls.md) · Before: [Choices](choices.md) · Next: [Numbers, dates, colors](numbers-dates-colors.md)
