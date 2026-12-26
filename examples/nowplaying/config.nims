# How Now Playing is built, however it is (nim c, build.sh, retroapk):
switch("define", "retroFonts=none")   # the system's fonts: none of the kit's carried (the icons' stay)
switch("define", "retroLean")         # no inspector, no script driver in the program

# (0.99.18: an example in a folder of its own -- the kit's src beside it, as examples/config.nims
# gives the others; the kit's packages too)
switch("path", "$projectDir/../../src")
switch("path", "$projectDir/../../packages/retro_exoplayer/src")
# (the system's malloc: memory let go of goes back to the system -- see retroui/memwatch)
switch("define", "useMalloc")
when defined(windows): switch("app", "gui")
