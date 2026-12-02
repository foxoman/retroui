## A Retro package for tests/web/webcheck.nim: its script (js/webglue.js) put in the page by
## retroweb because the app imports it -- what `glueCall` calls, what `onGlue` hears, the
## element `glueView` shows.

{.used.}                    # (imported for its script alone)
import retroui/glue

retroGlue(web = "js")
