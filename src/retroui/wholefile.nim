## A file written whole, or not at all, and told when it could not be (0.99.59).
##
## Nim's `writeFile` empties the old file before it writes, and what a full disk says as the file is closed is heard by
## nobody: a small file comes out empty and no error with it. (From Naqra, Ramsa TV and the rest: settings lost on a full
## phone while `saveSettings` answered true.)
##
## .. code-block:: nim
##   import retroui/wholefile
##
##   writeWhole(path, text)                  # the user's: on the disk before it takes the old one's place
##   writeWhole(path, text, sync = false)    # what is written often -- settings, a cache --: not waited for
##   writeFully(path, data)                  # straight into the file, an error when not all of it went in
##   copyFully(a, b); moveFully(a, b)        # the same of a copy, and of a move to another disk
##   closeFully(f)                           # a file of your own, written to: closed, an error the same way
##
## All raise `IOError`. `import retroui` has them (through `retroui/docfs`).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/os
when defined(posix) and not defined(wasm):
  from std/posix import Stat, stat, geteuid, fsync, errno, ENOSPC, EIO, EDQUOT, EXDEV, EACCES, S_ISREG

const FullDisk = "the disk is full"

proc isPlain(path: string): bool =
  ## (a file, not a device or a pipe: it has the size of what was written to it)
  when defined(posix) and not defined(wasm):
    var st: Stat
    stat(path.cstring, st) == 0 and S_ISREG(st.st_mode)
  else: fileExists(path)

proc tookAll(path: string; n: int): bool =
  ## (all `n` bytes are in the file: what is still in the program's buffer when a disk is full is lost as it is closed,
  ## without a word)
  try: getFileSize(path) == n or not isPlain(path) except OSError: false

proc put(path: string; data: pointer; n: int) =
  var f: File
  if not open(f, path, fmWrite): raise newException(IOError, "cannot write " & path.extractFilename)
  let all = n == 0 or writeBuffer(f, data, n) == n
  f.close()
  if not all or not tookAll(path, n): raise newException(IOError, "cannot write " & path.extractFilename & ": " & FullDisk)

template at0(data: untyped): pointer = (if data.len > 0: unsafeAddr data[0] else: nil)

proc writeFully*(path, data: string) =
  ## `data` written over the file `path`, as `writeFile` does -- and `IOError` when not all of it went in. The old words
  ## are gone by then: for a new file, or one beside the old; else `writeWhole`.
  put(path, at0(data), data.len)

proc writeFully*(path: string; data: openArray[byte]) = put(path, at0(data), data.len)
  ## The same of bytes.

proc putWhole(path: string; data: pointer; n: int; sync: bool) =
  var target = path
  for _ in 0 ..< 8:                              # (a link: what it points at)
    if not symlinkExists(target): break
    target = try: expandSymlink(target).absolutePath(target.absolutePath.parentDir) except OSError: break
  let there = fileExists(target)
  # (its own name for each program and thread: two that write one file at once each write a whole one)
  let own = "." & target.extractFilename & "." & $getCurrentProcessId() &
            (when compileOption("threads"): "-" & $getThreadId() else: "") & ".new"
  let beside = if target.parentDir.len == 0: own else: target.parentDir / own
  var inPlace = false
  when defined(posix) and not defined(wasm):
    # (a device or a pipe -- /dev/null, /dev/stdout -- is written to, never put another file in the place of)
    var st: Stat
    if stat(target.cstring, st) == 0 and (not S_ISREG(st.st_mode) or st.st_uid != geteuid() or st.st_nlink > 1):
      inPlace = true
  var f: File
  if inPlace or not open(f, beside, fmWrite):
    put(target, data, n)
    return
  var why = ""
  try:
    if n > 0 and writeBuffer(f, data, n) != n: why = FullDisk
    if why.len == 0 and sync:
      flushFile(f)
      when defined(posix) and not defined(wasm):
        # (on the disk before it takes the old one's place: a rename may be kept and the words not)
        if fsync(getFileHandle(f)) != 0 and errno in [ENOSPC, EDQUOT, EIO]: why = FullDisk
  except IOError as e: why = e.msg
  finally: f.close()
  if why.len == 0 and not tookAll(beside, n): why = FullDisk
  if why.len > 0:
    try: removeFile(beside) except OSError: discard
    raise newException(IOError, "cannot write " & target.extractFilename & ": " & why)
  try:
    if there:
      try: setFilePermissions(beside, getFilePermissions(target)) except OSError: discard
    moveFile(beside, target)
  except OSError as e:
    # (Windows: another program has the file open and lets it be written, not taken away -- a sync, a viewer: in place, as
    # `writeFile` did, and what is beside it goes when that is done)
    try:
      if not there: raise newException(IOError, "cannot write " & target.extractFilename & ": " & e.msg)
      put(target, data, n)
    finally:
      try: removeFile(beside) except OSError: discard

proc writeWhole*(path, data: string; sync = true) =
  ## (0.99.59) `data` as the file `path`, whole or not at all: written beside it first and put in its place when all
  ## of it is there, so a disk that fills up, a battery that ends or an app that is stopped in the
  ## middle leaves the file as it was -- `writeFile` empties it before it writes. Raises `IOError` when it cannot be
  ## written: the old one is there still. `sync` false: the disk not waited for (some milliseconds, more on a
  ## phone), for what is written often and may be a moment old after the power fails. Its permissions stay; a link's
  ## file is the one written. Where nothing can be put beside it (a file of another user's you may write, a folder you may
  ## not) it is written in place.
  putWhole(path, at0(data), data.len, sync)

proc writeWhole*(path: string; data: openArray[byte]; sync = true) = putWhole(path, at0(data), data.len, sync)
  ## The same of bytes.

proc cFlush(f: File): cint {.importc: "fflush", header: "<stdio.h>".}

proc flushFully*(f: File) =
  ## What was written to `f` given to the system, `IOError` when it does not take it (`flushFile` says nothing).
  if cFlush(f) != 0: raise newException(IOError, FullDisk)

proc closeFully*(f: File) =
  ## `f`, written to, closed -- and `IOError` when what was still in the program's buffer did not get to the file:
  ## `close` says nothing of it, and the last words of a copy, all of a small one's, are missing on a full disk.
  try: flushFully(f)
  finally: f.close()

proc copyFully*(source, dest: string) =
  ## `source`'s bytes as the new file `dest`, `IOError` when not all of them went in (`copyFile` says nothing of the
  ## last ones on a full disk). `dest` the same file as `source`, by its name or by a link: left as it is
  ## (`copyFile` empties it before it reads it).
  if (fileExists(dest) or symlinkExists(dest)) and (try: sameFile(source, dest) except OSError: false): return
  copyFile(source, dest)
  if not tookAll(dest, int(getFileSize(source))):
    raise newException(IOError, "cannot write " & dest.extractFilename & ": " & FullDisk)

when defined(posix) and not defined(wasm):
  proc cRename(a, b: cstring): cint {.importc: "rename", header: "<stdio.h>".}

  proc takeAlong(source, dest: string) =
    ## (`source` -- a file, a link, a folder with all in it -- copied to `dest` as it is)
    if symlinkExists(source): createSymlink(expandSymlink(source), dest)
    elif dirExists(source):
      createDir(dest)
      for _, p in walkDir(source): takeAlong(p, dest / p.extractFilename)
      setFilePermissions(dest, getFilePermissions(source))
    elif not isPlain(source): raise newException(IOError, source.extractFilename & " is no file that can be copied")
    else:
      copyFully(source, dest)
      setFilePermissions(dest, getFilePermissions(source))
      try: setLastModificationTime(dest, getLastModificationTime(source)) except OSError: discard

proc moveFully*(source, dest: string) =
  ## `source` -- a file, or a folder with all in it -- moved to `dest`, from one disk to another too: copied there, each
  ## file told to be whole, and only then taken away here. `IOError` or `OSError`: it is where it was, and nothing of
  ## it at `dest`. (`moveFile` and `moveDir` take the first away though the copy is short, on a disk that is full.)
  when defined(posix) and not defined(wasm):
    if cRename(source.cstring, dest.cstring) == 0: return
    if errno notin [EXDEV, EACCES]: raiseOSError(osLastError(), $(source, dest))
    let new = not (fileExists(dest) or dirExists(dest) or symlinkExists(dest))
    try: takeAlong(source, dest)
    except CatchableError:
      if new:
        try:
          if dirExists(dest) and not symlinkExists(dest): removeDir(dest) else: removeFile(dest)
        except OSError: discard
      raise
    if dirExists(source) and not symlinkExists(source): removeDir(source) else: removeFile(source)
  else:
    if dirExists(source): moveDir(source, dest) else: moveFile(source, dest)
