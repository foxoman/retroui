# (0.99.18: an example in a folder of its own -- the kit's src beside it, as examples/config.nims
# gives the others; the kit's packages too)
switch("path", "$projectDir/../../src")
switch("path", "$projectDir/../../packages/retro_exoplayer/src")
# (the system's malloc: memory let go of goes back to the system -- see retroui/memwatch)
switch("define", "useMalloc")
when defined(windows): switch("app", "gui")
