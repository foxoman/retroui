# (tests/test_hotreload.nim's app: its line says which code draws it, in which process, at which
# of the kit's frames)
import std/os
import retroui

app "hot", 320, 160:
  label "version 1"
  writeFile(getEnv("HOT_OUT"), "version 1 " & $getCurrentProcessId() & " " & $ui.frameNo)
