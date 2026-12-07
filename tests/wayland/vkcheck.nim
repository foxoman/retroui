## Vulkan on the Wayland driver and the screen driver (0.99.7): a window drawn by the GPU's API
## asked for (RETRO_GPU_API), its frames read into the driver's buffers; it says what drew it and
## ends. CI runs it on weston (headless) and on the screen driver drawing into a file
## (tests/wayland/vkcheck.sh), the screen driver's file compared with the CPU's.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/os
import retroui

var frames = 0
app "Vulkan check", 400, 300:
  label "Drawn on " & (if getEnv("WAYLAND_DISPLAY").len > 0: "Wayland" else: "the screen")
  roundRect(rect(20, 60, 200, 80), 14, color(40, 120, 220))
  inc frames
  if frames == 20:
    echo "drawn by: ", gpuDescription()
    quitApp()
  wakeIn(16)
