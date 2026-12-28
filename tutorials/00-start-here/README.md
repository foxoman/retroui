# Start here

**Level:** everyone · **Time:** 10 minutes · **You need:** a computer, and nothing on it yet

From an empty machine to an app of your own that you can hand to someone. Each command and the program below are
run as they stand on this page, on a machine with nothing installed, at every change of the kit
(`tests/first/guide.sh`).

## 1. Nim and a C compiler

You need **Nim 2.4.4 or newer**. A Linux distribution's own `nim` is often older: `nim --version` says.

| System | Do this |
|---|---|
| Windows | get the zip from [nim-lang.org](https://nim-lang.org/install_windows.html), unpack it where it can stay and run `finish.exe` in it: it fetches the C compiler and sets the PATH |
| macOS | `xcode-select --install`, then `brew install nim` |
| Linux | the commands below |
| An Android phone or tablet | in Termux: `pkg install nim clang ndk-sysroot git` |

<!-- guide: linux -->
```sh
sudo apt-get install -y gcc git curl xz-utils      # Fedora: sudo dnf install gcc git curl xz
curl https://nim-lang.org/choosenim/init.sh -sSf | sh -s -- -y
export PATH=$HOME/.nimble/bin:$PATH                 # and this line in ~/.profile, for the next time
```

## 2. The kit

<!-- guide: run -->
```sh
nimble install -y retroui
retrokit doctor                 # what your machine has, and how to fix what it lacks
```

Nothing else is installed: the kit brings its own fonts, icons, PDF writer and picture decoders. A line of
`retrokit doctor` about Android or the web only matters when you go there.

## 3. An app

<!-- guide: run -->
```sh
retrokit new shopping           # a folder with shopping.nim, shopping.nimble and an icon
cd shopping
nimble build                    # the first build takes a minute, the next ones seconds
```

`nimble run` builds and opens it: a window that greets you. Now make it yours. This is a whole program: put it in
`shopping.nim` in place of what is there, and `nimble run` again.

<!-- guide: shopping.nim -->
```nim
import std/sequtils
import retroui

var items = @["Dates", "Coffee", "Cardamom"]
var bought = @[false, false, false]
var more = ""

app "Shopping", 300, 240:
  row([-1, 0]):
    edit more, hint = "What else?"
    if button("&Add", isDefault = true) and more.len > 0:
      items.add more
      bought.add false
      more = ""
  checkList items, bought
  label $bought.count(true) & " of " & $items.len & " bought"
```

The code under `app` runs for each frame. A control is a call that draws itself and says what happened: `button` is
true when it is pressed, `edit more` edits your variable, `checkList` ticks yours. There is nothing else to keep.

## 4. See each save at once

```sh
retrokit run shopping.nim --watch
```

Change a word, save, and the window is built again where it was. Keep it open beside your editor through the lessons.
`--size:360x640` shows the app at a phone's size, `--theme:Dark` in another color scheme, `--touch` with
finger-sized controls. What you typed into the app starts fresh with each build; `keep more` (from `retroui/keep`)
under the variable brings it back.

`retrokit designer shopping.nim` draws the same file's window with the real controls: drop, drag, set, and the file
is written.

## 5. Hand it to someone

<!-- guide: run -->
```sh
retrokit check shopping.nim     # looked over, as on a desktop and a phone: words cut or pale, sizes, names
retrokit small shopping.nim     # one small program: that file is the app, nothing to install with it
```

`retrokit apk shopping.nim` makes an Android app of the same file, from any system, with no Android tools
installed; `retrokit web shopping.nim` a page that works offline. [Lesson 16](../16-shipping/) has the stores.

## Where to go next

| Level | Lessons |
|---|---|
| Easy | [1 Hello](../01-hello/) · [2 A to-do list](../02-todo/) · [3 A tip calculator](../03-tip-calculator/) · [4 Notepad](../04-notepad/) |
| Intermediate | [5 Contacts](../05-contacts/) · [6 A news reader](../06-news-reader/) · [7 A dashboard](../07-dashboard/) · [8 Other languages](../08-translate/) |
| Mobile | [9 Phone layouts](../09-phone-layouts/) · [10 Android and iOS](../10-android-ios/) |
| Web | [11 The app as a web page](../11-web/) |
| Advanced | [12 Your own control](../12-own-control/) · [13 Your own loop, and threads](../13-own-loop-threads/) · [14 The system's own APIs](../14-system-apis/) · [15 Testing](../15-testing/) · [16 Shipping](../16-shipping/) |
