# Looks, colors and the window's frame

The six looks, light and dark, color schemes, a scheme of your own, and 3.1's frame or the system's.

[The manual](README.md) · before: [The basics](basics.md) · next: [Text, icons and languages](text-and-languages.md)

On this page: [The looks](#the-looks) · [The window's frame](#the-windows-frame)

## The looks

Six, and an app changes from one to another without a line of its own: Classic, Glass, Gloss, Harmony,
Web and Lumen. What the five newer ones share: a list, a table, a tree, a chart, a page of code stand
in the same rounded frame, cut in the color of what they are on; a table's titles start where its
columns' words do; the letter Alt presses is underlined while Alt is held, or while a menu opened by the
keys is open (Classic underlines it always, as 3.1 did; `accessLetters = alAlways` or `alNever` for an
app that wants it so in every look, and a person who asks Windows for them always gets them); a slider has no marks
unless you ask for them (`slider(v, 0, 100, ticks = 5)`); a scroll bar is within the frame of what it scrolls, its thumb alone, as
long as the part in view.

**The Glass look.** `uiLook = lookGlass` (or **Look: Glass** in
`appearanceSettings`, kept with the look) draws the controls as frosted
glass instead of 3.1's raised gray: capsule buttons with the light on
their upper half, a hairline round them and a soft shadow under them;
rounded check boxes, radio buttons and switches in the scheme's
highlight when on; a slim scroll bar thumb; menus with a soft shadow and
the chosen item a rounded pill; group boxes and tabs with rounded
corners. The sizes are 3.1's, so nothing moves. It goes with every color
scheme -- its own Glass Light and Glass Dark, made for it, or any other
-- but the high-contrast ones, which keep their clear black and white
edges. Its menus, dialogs and the lists a combo box drops down are real
frosted glass: what is under them shows through, blurred ("See-through
menus and dialogs" in the Appearance settings turns it off). Its own
schemes are a light blue-white with white cards standing on it in a soft
shadow, and a deep blue-black with smoked cards lighter than it; the
highlight's blue is lit from above and glows on the window -- the default
button, a chosen row (a pill in its card), the chosen segment, a switch
on. On a phone or a tablet its navigation bar's buttons are pills of glass,
its tab bar a capsule floating over the window's foot, its side menu a card
of frosted glass over the page, its sheets and alerts white or smoked glass
as the scheme is. On Android and iOS, where it is the default, a tablet gets touch sizes
too and dialogs are pages.

Its controls are Liquid Glass's: buttons capsules of clear glass lit along their rims
(the main one of the accent's glass), icon buttons round; a switch green when on with an oblong
white knob that swells into a lens of clear glass while it is held, a slider's thumb the same on
a slim track; a segmented choice a white capsule on a quiet gray trough, a stepper a gray capsule
with "-" and "+", the page dots on a glass platter, chips of glass, text boxes the quiet gray, a
slim progress bar; the tab bar's chosen place a gray pill, its glyph and name in the highlight.
`liquidLook()`, `liquidFace`, `liquidFill`, `liquidChosen` and `liquidOn` draw a control of your
own so.

**The modern glass effect.** In Glass, `glassEffect` (on by default; "Glass
effect" in Appearance, kept with the look) makes it glass everywhere, as
2026's phones draw it: the tab bar is a capsule of glass floating over the
content, which runs on under it and shows through it blurred -- the page and
the panels scroll their end out from under it, and what is under it takes no
tap there (a page its panel fills doesn't scroll for it); the navigation bar,
a search bar under it and the status bar over them are one band of glass:
the window's own face while nothing is under it, and what scrolls up under it
-- a plain panel or a `pageView` right under the bars runs on up there --
blurred and seen through it, as through a menu, a hairline at its foot; its
buttons (Back too) are capsules of glass, and what is under the bars takes no
tap there. Menus, dialogs, sheets, alerts, toasts and the side menu are glass
with more of what is under them showing, a sheen of light down from the top
and their edges lit. `glassSurface(r, radius)` draws a pane of it for an
app's own parts (`glassRim` its lit edge; `glassFx()`: the effect is on;
`glassBandFace(r)` the bars' glass, `glassBandAbove(r)` how far a view right
under them runs on up). The bars float on the dialogs' layer, their buttons
taking input with the window's (`inputAs`). Off, Glass is drawn plain, nothing
floating or blurred under the bars.

**The default look.** `uiLook` is Classic (Windows 3.1's) on Windows, macOS,
Linux and the web, and Glass on Android and iOS, in Glass Light or Glass Dark
(Gloss, iOS 6's, before -- one choice away in Appearance); an app sets
its own before it starts (`uiLook = lookClassic`:
Retro Atelier and BMI Studio keep their own looks on a tablet too), and the
user's choice in Appearance wins.

**Light or dark as the system.** On Android and iOS the look's own colors
follow the phone's dark theme by themselves, changing over when it does
(`systemColors`; "Light or dark as the system" in Appearance -- picking a
scheme turns it off). An app's own theme stays as it is. `RETRO_SYSTEM_DARK=1` (or `0`)
says the system is dark (or light) on any system, for a test or a screenshot.

**A scheme of the app's own from three colours**: `harmonyScheme(accent, paper, ink,
dark)` works out the rest -- fields, faces, lines, the hover, the gray, the tips, the state
colours --, each readable on the window; `schemePair(light, dark)` gives the app both, following
the system. `schemeEditor(colors, "key")` lets a person choose them: three wells, Dark (the other
made from it), six ready schemes, how well each reads, Copy as code, a card drawn in it
(`SchemeColors`, `schemeOf`, `schemeCode`, `darkOf`). Retro Designer has it as its Colors tab.
A scheme is a file too: `saveScheme(path, colors, "Dusk")` writes it as JSON,
`loadScheme(path, colors)` reads it back ("" or why not), `schemeJson` and `parseScheme` with
text of your own; [docs/scheme.schema.json](../scheme.schema.json) is its schema for an editor.
The scheme editor has Save... and Open....

```nim
schemePair(harmonyScheme(color(0, 128, 114), color(244, 241, 234), color(22, 34, 36), false),
           harmonyScheme(color(52, 211, 178), color(9, 14, 15), color(226, 236, 233), true))
```

**Appearance as a phone's settings.** With touch sizes in Glass or
Gloss, `appearanceSettings` draws its rows in groups, as phones had their
settings: Look, Color scheme and Light or dark as the system; the sizes with -
and +; the font. A choice is a row with the chosen one at its end; a tap shows
the choices on a page of their own, a check by the chosen one -- over the
dialog when Appearance is in one (`afterDialog`). The settings rows
(`settingToggle`, `settingCombo`, `settingLink`...) do the same in a
`tableGroup` of an app's own.

**The phone controls in the scheme's colors, or the app's.** In Gloss a
scheme of its own keeps iOS 6's steel blue and black bars; any other scheme
colors the bars, the tab bar and the side menu (Dusk's in its purples), and the
status bar over the app's bars is the top bar's color, darker, in every look
(`statusBarColor`). `MobileStyle` -- set `mobileStyle`, or `withMobileStyle`
for a part of the window -- gives the bars, the status bar, the tab bar, the
side menu, a group's face, corners and lines, a row's words, value and height
colors and sizes of the app's own; what is left out stays the look's.

**Gloss.** One more look, at the same sizes. `lookGloss` is glossy, as phones drew their controls in
2012 -- iOS 6's parts measured one by one and drawn in code: light gray
buttons with a shine on their top half (the default one blue), fields cut
into the window, navigation and tool bars in steel blue with their
bordered buttons (steel, blue for Done, red for Delete), a black tab bar,
a switch that says ON and OFF, the alert in dark blue glass, the action
sheet's buttons in their wells, the wheels' drums under a lavender band,
chips as tokens, the window's pinstripes if you want them (`glossPinstripes`), a thin
progress bar, the stepper in one piece, popovers in a dark frame, menus
that open as popover lists -- its bars and blue parts in the hue of
whatever color scheme you pick. It has a light and a dark scheme of its own
(Gloss Light, Gloss Dark), and a third:
Gloss Onyx, black with a crimson highlight, its tab bar a capsule of black
gloss floating over the window and its buttons pills of black gloss; a
control of your own asks `glossLook()` or `glossOnyx()`.

**Harmony.** A flat look, at the same sizes again, and the quickest of the rounded ones to
draw. `lookHarmony` gives every face one plain color -- no outline, light, shine or shadow,
nothing blurred: buttons are gray pills with their labels in the text's color (the
default one the text's color, its label the window's -- black on a light window), fields and tracks a veil of the text's color over whatever is
under them, groups and tables white cards on a light gray window (a card on a card a shade
grayer), a switch, a check box and a radio button the highlight when on and a ring when off, a
chosen row a pale wash of the highlight, a page's bar the window's own color with Back an arrow
and the title after it, the tab bar and the navigation rail the chosen place in the highlight,
menus and dialogs round cards with a hairline round them. It has a light and a dark scheme
(Harmony Light, Harmony Dark) and takes any other scheme's colors as they are; a control of
your own asks `flatLook()` and draws with `flatVeil()`, `flatCard()` and `flatInk()`. It redraws a window
of controls in about the time the 3.1 look takes and is quicker than it when only a part
changes (docs/benchmarks.md).

**Web.** The controls as today's web apps draw theirs -- shadcn/ui's way: flat faces
with a hairline, round corners, the main button filled, a muted trough with the chosen tab a card
in it, a ring round what has the keys, the sizes of a web page's controls. `lookWeb` puts a style
of its own on every kind of control each frame, so a style the app sets itself (`buttonStyle`,
`styleAll`) still wins. One color makes all of it -- `useWebAccent(color(232, 155, 60))`: the
grays lean to its hue, the words on it are dark or light as it is bright -- or shadcn/ui's tokens
do (`useWebTokens(webTokens(wbSlate, wcBlue), webTokens(wbSlate, wcBlue, dark = true))`, any
token changed). `RETRO_LOOK=web RETRO_ACCENT=e89b3c ./app` tries it on any app.

**Lumen.** Windows 11's own look: a button near white with a darker line along its foot,
a text box whose foot line turns to the accent with the keys, a switch of 40 by 20, a slider's
white knob with the accent in it, the chosen row marked by a short bar, a drop-down's list opening
over its box, tabs with a line under the chosen one, a dialog with its title large in it and its
buttons in equal widths on a strip at its foot, corners of 4 and of 8 for what floats, thin scroll
bars, controls 32 high and text of 14 -- each drawn beside WinUI's until they agreed, light and
dark. `uiLook = lookLumen` (or the user, in `appearanceSettings`); `useLumenAccent(color(16, 137,
62))` takes the accent a person picks in Windows' settings, a shade deeper on the light scheme and a
tint of it on the dark; an app's own style still wins, as in the Web look. A control of your own is
drawn in it with `lumenButton`, `lumenField`, `lumenCard`, `lumenRow`. On Windows it writes in Segoe
UI, its titles in the semibold. `RETRO_LOOK=lumen RETRO_ACCENT=108943 ./app` tries it on any app.

**A design from a DESIGN.md.** The design systems of well-known products, written as
DESIGN.md files for coding agents -- github.com/VoltAgent/awesome-design-md has Linear's,
Stripe's, Claude's, Notion's and a hundred more -- are the Web look's in one call:
`useDesignMd(staticRead("DESIGN.md"))` takes its colors (`canvas`, `ink`, `primary`, `hairline`,
a `surface`...) and its corners, light or dark as it is, the other scheme made from its primary;
`readDesignMd` hands them over to change first. `RETRO_DESIGN=DESIGN.md ./app` tries one. The
retroui skill offers the collection whenever an app's look is open.

**Surfaces: frosted glass, shadows, masks.** `surface frostedSurface(): ...`
is a panel of frosted glass over whatever is under it -- a photo, a map --
blurred on the CPU or the GPU alike, and kept while what is under it does
not change; `Surface(blur, face, corner, shadow, border)` says how one is
drawn (a card that floats, a rounded panel), what is put in it kept in its
rounded corners. `backdropBlur(r, radius, tint, corner)` blurs what is
drawn so far under a rectangle of your own, and `masked(r, corner): ...`
keeps what is drawn in it inside rounded corners -- a picture in a
circle.

## The window's frame

A desktop app has the system's own frame, or the one Windows 3.1 had: the
gray sizing border with dark lines at its corners, the navy title bar (white
while another window is in front) with the control-menu box at its left and
the minimize, maximize and close buttons at its right. The app draws that one
itself, in a window without the system's frame, and the system still does
the rest: drag the title bar to move the window (Aero Snap on Windows), the
border or a corner to size it; a double click or the maximize button
maximizes it, down to the taskbar; Alt+Space opens the control menu
(Restore, Move, Size, Minimize, Maximize, Close, the UI's size). The menu bar,
tool bars and the content move down under it as under a phone's title bar,
so an app needs no change. A **size grip** sits in the bottom right corner
inside the frame (in the status bar's end when there is one; the bottom
left, right to left): drag it to size the window, with the mouse or a
finger, on every platform the 3.1 frame is drawn. The frame takes the
theme's colors, and follows when the user picks another theme.

**The title bars' buttons** are Windows 95's, _ □ X: minimize, maximize
(restore) and close, the close button a little apart so a slip off
maximize doesn't close. The 3.1 frame, every dialog, the windows in an
`mdiArea` and a window besides the app's with no frame of the system's have
them; X does what Alt+F4 does (the app is asked first, so it can still say
"Save changes?"), a dialog's what Esc does, an inner window's what Ctrl+F4
does. A message box whose last button is not Cancel, Close or OK (Yes and
No, Abort, Retry and Ignore) has its close button grayed, as Windows has
it: the question has to be answered (Esc still counts as its last button).
`captionButtons = cbWin31` (before `startApp`) gives every title bar
Windows 3.1's two triangles instead, with no close button: the control-menu
box closes, as in 3.1. The user picks either as **Title bar buttons** in
`appearanceSettings`, or with **Windows 3.1 Buttons** (**Windows 95
Buttons**) in the 3.1 frame's window menu; it is kept with the look. On
Windows 11 the 3.1 frame's maximize button shows Windows' snap layouts when
the mouse rests on it, as Windows' own does (the kit tells Windows where it
is: `wpMaxButton`, and still takes its clicks). A phone's caption bar has no
close button in either (Back closes the app), and a title bar the system
draws keeps the system's buttons.

**A window that keeps its size:** `app "Calculator", 260, 320, resizable = false:`
(or `setResizable(false)`). The 3.1 frame then has no sizing border to drag,
no maximize button and no grip (its border is the plain band 3.1's dialogs
had), and the system's frame is told the same: Windows drops the sizing
border and the maximize box, macOS the resize edges and the zoom button,
X11 window managers get the same least and largest size, GTK 4 and SDL
make the window fixed.

```sh
RETRO_FRAME=classic nimble mailexe    # Retro Mail for Windows with the 3.1 frame
RETRO_FRAME=classic nimble apps       # every example (exes and appimages the same way)
nim c -d:retroFrame=classic app.nim   # by hand (unified; system: the default)
RETRO_FRAME=system ./app              # when it starts: the system's frame after all
```

### The app's own bar as the title bar

`frame = wfUnified`: the window has no title bar of its own. The first bar of the app -- its
menu bar, its tool bar, a `navBar`, an `appBar` -- goes up into that place, with the window's
buttons on it, as today's apps look on each system:

| | What it is there | The window's buttons | The borders, the shadow, snapping |
|---|---|---|---|
| macOS | a unified title bar: the content view is full size, the title bar clear | the Mac's own, in the middle of your bar | the Mac's |
| Windows | an extended title bar: the client area goes up over it | drawn by the kit as Windows 11's, snap layouts over the maximize button | Windows' |
| Linux, the BSDs | client-side decorations | drawn by the kit, round, in the order and at the side the desktop has them (GNOME's, Cinnamon's and MATE's setting) | the window is sized by its edges; the window manager still moves and snaps it |

It is **off** unless the app asks for it, or its user does:

```nim
app "Notes", 900, 600, frame = wfUnified:            # on every desktop
  menubar: ...
app "Notes", 900, 600, frame = wfUnified, unifiedOn = {dsMacos, dsWindows}:
  toolbar: ...                                       # Linux keeps the system's title bar

setUnifiedTitleBar(true)      # while the app runs; false: the system's title bar
if unifiedTitleBar(): ...     # is it on?   canUnifiedTitleBar(): can it be, here?
```

Nothing else changes in the app. The bar's controls stop where the window's buttons begin; a
press on an empty part of the bar moves the window, a double click there maximizes it, a right
click opens the window's menu (Restore, Move, Size, Minimize, Maximize, **System Title Bar**,
Close). The menu bar shows the window's title in its middle. Two panes side by side, each with
its own bar, share the place. A page with no bar at its top gets a plain title bar in the look.
Full screen, the buttons are gone and the bar has its whole width.

A bar you draw yourself says where it is, each frame, and is told what to leave free:

```nim
let bar = rect(0, 0, ui.w, dp(48))
let room = titleBarRoom(bar, ink = ui.theme.text)    # .left, .right: the window's buttons
```

`titleButtons = titleButtonsOf("close,minimize,maximize:")` puts the buttons the kit draws at the
start instead. The user finds the choice in `appearanceSettings` ("Window: The app's bar as the
title bar") and it is kept, as below; `RETRO_FRAME=unified` tries it on any app.

### Which frame, and who chooses

**The user can always switch.** In every app, with nothing to write: the
3.1 frame's control menu has **Windows' Own Frame** (elsewhere **Desktop's
Own Frame**); on Windows the system's frame gets **Windows 3.1 Frame** in
its system menu (the title bar's icon, Alt+Space), and on macOS the menu
bar gets it in a **Window** menu (checked while that frame is on). The
choice is kept for the app (`window.ini` in its data folder) and wins over
the frame it was built with at the next start; `appearanceSettings` offers
it too, as **Window**. On X11 and Wayland the window manager keeps its menu
(Alt+Space, a right click on the title bar) to itself: there
`appearanceSettings` is the way back to the 3.1 frame, so offer it.

**Where:** every desktop. Windows; macOS; Linux and the BSDs on X11, with
any window manager (EWMH: GNOME, KDE, Xfce, openbox... -- snapping and
tiling as for other windows) or none (an X server that shows one app: the
app's window is then moved, sized and maximized by the driver); Wayland
desktops with the kit's own Wayland driver (the default build takes it when
there is no X11, `RETRO_DRIVER=wayland` asks for it: the system's frame
where the compositor draws one, else one of the kit's by itself -- 3.1's in Classic, the app's
bar as the title bar in the newer looks), through
XWayland, or with `-d:gtk4` or `-d:sdl3`. The other drivers have it too: GTK 4, SDL 3
and SDL 2 (where a double click on the title bar maximizes on Windows only,
and the control menu's Move and Size do nothing), Siwin (not on macOS; on
Windows the frame chosen is the next window's). Only the phones keep their
own.

**For the developer:** `app`'s `frame` (`wfAsBuilt`, `wfSystem`,
`wfClassic`, `wfUnified`) is the frame the window opens with, `userFrame = false` takes
the user's choice away; `setWindowFrame(f)` changes it while the app runs,
`chooseWindowFrame(f)` changes it as the user would (and keeps it),
`windowFrame()` says which one is on (`setClassicFrame(on)`, `chooseClassicFrame(on)` and
`classicFrame()`: the same for 3.1's alone). A window manager's own keys stay its
own: openbox, say, opens its window menu for Alt+Space before the app sees
it (the control-menu box still opens the app's).
