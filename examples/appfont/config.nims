# (0.99.42) One font the app carries -- Dastkhat, Arabic and Latin -- and none of the kit's
# FreeFont: what letters it has not come from the system's fonts (`setFontFallback`).
switch("path", "$projectDir/../../src")
switch("define", "retroFonts=none")
switch("define", "retroAppFontDastkhat")
# (the system's malloc: memory let go of goes back to the system -- see retroui/memwatch)
switch("define", "useMalloc")
when defined(windows): switch("app", "gui")
