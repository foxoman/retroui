## A question put to a program of the system's -- `gsettings`, `fc-match`, `xdg-open` -- through the
## shell, and its answer (0.99.48): waited for, or taken in a later frame when it has come. The C
## library's `popen` alone: `std/osproc` and its streams are 9 KB of a small program that only asks
## its desktop's font.
##
## .. code-block:: nim
##   let (words, code) = askShell("fc-match sans")       # waited for
##   var ask = startAsk("gsettings get org.gnome.desktop.interface color-scheme")
##   ...
##   if ask.answered(words, code): echo words            # (in a later frame: never waits)
##
## Not on Windows (nothing the kit needs is asked that way there) and not on iOS (it starts no
## programs).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

when not defined(windows) and not defined(ios) and not defined(js):
  import std/posix

  proc c_popen(cmd, mode: cstring): File {.importc: "popen", header: "<stdio.h>".}
  proc c_pclose(f: File): cint {.importc: "pclose", header: "<stdio.h>".}

  type ShellAsk* = object
    ## A question under way (`startAsk`).
    f: File
    got: string

  proc quoted*(s: string): string =
    ## `s` as one word for the shell, whatever is in it.
    result = "'"
    for c in s:
      if c == '\'': result.add "'\\''"
      elif c != '\0': result.add c
    result.add '\''

  proc exitCode(st: cint): int = (if st == -1: -1 else: int((st shr 8) and 0xff))

  proc askShell*(cmd: string): tuple[output: string; code: int] =
    ## Runs `cmd` in the shell and waits: what it printed, and its exit code (-1: not started).
    let f = c_popen(cstring(cmd), "r")
    if f == nil: return ("", -1)
    var buf {.noinit.}: array[1024, char]
    while true:
      let n = readBuffer(f, addr buf[0], buf.len)
      if n <= 0: break
      let at = result.output.len
      result.output.setLen at + n
      copyMem(addr result.output[at], addr buf[0], n)
    result.code = exitCode(c_pclose(f))

  proc startAsk*(cmd: string): ShellAsk =
    ## Starts `cmd` and comes back at once; `answered` says when it is done.
    result.f = c_popen(cstring(cmd), "r")
    if result.f != nil:
      let fd = getFileHandle(result.f)
      discard fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) or O_NONBLOCK)

  proc asking*(a: ShellAsk): bool {.inline.} = a.f != nil
    ## A question was started and its answer not taken yet.

  proc answered*(a: var ShellAsk; output: var string; code: var int): bool =
    ## Whether `a` is done: then what it printed and its exit code. Never waits.
    if a.f == nil: return false
    var buf {.noinit.}: array[1024, char]
    while true:
      let n = read(getFileHandle(a.f), addr buf[0], buf.len)
      if n > 0:
        let at = a.got.len
        a.got.setLen at + n
        copyMem(addr a.got[at], addr buf[0], n)
      elif n < 0 and errno == EINTR: continue
      elif n < 0 and (errno == EAGAIN or errno == EWOULDBLOCK): return false
      else: break
    code = exitCode(c_pclose(a.f))
    a.f = nil
    output = move a.got
    true
