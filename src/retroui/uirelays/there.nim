## Whether something is at a path, whatever it is.
##
## Nim's `fileExists` says yes to a plain file alone: a socket (`$XDG_RUNTIME_DIR/bus`, `pulse/native`) and a device
## (`/dev/dri/card0`, `/dev/fb0`) are no files to it, and an app that asked so went without its message bus, its sound
## and its screen (0.99.59).

when defined(posix) and not defined(wasm):
  from std/posix import access, F_OK
else:
  from std/os import fileExists, dirExists

proc isThere*(path: string): bool =
  ## A file, a folder, a socket, a pipe or a device is at `path` (a link: what it points at).
  if path.len == 0: return false
  when defined(posix) and not defined(wasm): access(path.cstring, F_OK) == 0
  else: fileExists(path) or dirExists(path)
