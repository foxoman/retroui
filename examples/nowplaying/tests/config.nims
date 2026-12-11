# (0.99.18: the app's tests in the kit's examples -- the kit's src two folders up from the app,
# as the app's own config.nims gives it: `sh build.sh test` and `nim c -r tests/...` find it)
switch("path", "$projectDir/../../../src")
switch("path", "$projectDir/../../../packages/retro_exoplayer/src")
switch("define", "useMalloc")
