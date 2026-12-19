## HTML read into Markdown and shown, and web pages: the kit's own reader
## on the desktop, the system's WebView on Android (here through a fake
## `systemRelays.call` that records what the app asks of it).

import std/[sequtils, os, strutils, times, monotimes]
import retroui
import std/options
import retroui/[htmlview, webnative, webbind]
import retroui/uirelays/services
import harness

fakeDriver()
startApp("html", W, H)

proc md(h: string): string = htmlToMarkdown(h)

# ---- the reader ------------------------------------------------------------------------------

block constructs:
  doAssert md("<h1>Title</h1><h3>Sub</h3>") == "# Title\n\n### Sub"
  doAssert md("<p>One</p><p>Two</p>") == "One\n\nTwo"
  doAssert md("<p>a <b>bold</b> <strong>s</strong> <i>it</i> <em>e</em></p>") ==
    "a <b>bold</b> <b>s</b> <i>it</i> <i>e</i>"
  doAssert md("<p><u>u</u><s>s</s><del>d</del><code>c</code><kbd>k</kbd><mark>m</mark></p>") ==
    "<u>u</u><s>s</s><s>d</s><code>c</code><code>k</code><mark>m</mark>"
  doAssert md("<p>x<br>y</p>") == "x<br>y"
  doAssert md("<p>a</p><hr><p>b</p>") == "a\n\n---\n\nb"
  # what Markdown would read as markup stays text
  doAssert md("<p># not a heading * not em _ [x](y) | 1. </p>") ==
    "\\# not a heading \\* not em \\_ \\[x\\]\\(y\\) \\| 1\\."
  # entities, numeric too; white space collapsed
  doAssert md("<p>&lt;b&gt; &amp; &copy; &#169; &#xA9; &nbsp;x   \n  y</p>") ==
    "\\<b\\> \\& © © ©  x y"
  doAssert decodeEntities("&#0;&#x110000;&#xD800;&bogus;&amp") == "���&bogus;&"
  # links: javascript is not a link; brackets and pipes in addresses are made harmless
  doAssert md("<a href=\"page.html\">Next</a>") == "[Next](<page.html>)"
  doAssert md("<a href=\"javascript:alert(1)\">Bad</a>") == "Bad"
  doAssert md("<a href=\" JaVa\tScRiPt:x\">Bad</a>") == "Bad"
  doAssert md("<a href=\"a(1)|b.html\">L</a>") == "[L](<a%281%29%7Cb.html>)"
  doAssert md("<a href=\"x\"></a>") == "[x](<x>)", "a link without words: its address"
  doAssert md("<img src=\"pic.png\" alt=\"A pic\">") == "![A pic](<pic.png>)"
  doAssert md("<img alt=\"no src\">") == "no src"
  # lists
  doAssert md("<ul><li>one<li>two</ul>") == "- one\n- two"
  doAssert md("<ol start=\"3\"><li>a</li><li>b</li></ol>") == "3. a\n4. b"
  doAssert md("<ul><li>a<ul><li>b</li></ul></li></ul>") == "- a\n\n  - b"
  doAssert md("<blockquote><p>q</p><p>r</p></blockquote>") == "> q\n>\n> r"
  doAssert md("<pre>a\n  b &lt;c&gt;</pre>") == "```\na\n  b <c>\n```"
  doAssert md("<pre><code class=\"language-nim\">echo 1</code></pre>") ==
    "```nim\necho 1\n```"
  doAssert md("<pre>x ``` y</pre>") == "````\nx ``` y\n````", "a longer fence"
  doAssert md("<dl><dt>Term</dt><dd>Says</dd></dl>") ==
    "<b>Term</b>\n\n\u00A0\u00A0\u00A0\u00A0\u00A0\u00A0Says"
  # tables: a header row of th, alignment, colspan, rows without th
  doAssert md("<table><tr><th>A</th><th align=right>B</th></tr>" &
              "<tr><td>1</td><td>2</td></tr><tr><td colspan=2>w</td></tr></table>") ==
    "| A | B |\n| --- | ---: |\n| 1 | 2 |\n| w |  |"
  doAssert md("<table><tr><td>1</td><td>2</td></tr></table>") ==
    "|  |  |\n| --- | --- |\n| 1 | 2 |", "no header row: an empty one"
  doAssert md("<table><caption>Cap</caption><tr><td>a<p>b</p></td></tr></table>") ==
    "<b>Cap</b>\n\n|  |\n| --- |\n| a<br>b |"
  # colors
  doAssert md("<p><span style=\"color: red\">r</span><font color=\"#00f\">b</font></p>") ==
    "<font color=\"#DC0000\">r</font><font color=\"#0000FF\">b</font>"
  # left out entirely: scripts, styles, forms, frames, the head
  doAssert md("<head><title>T</title><style>p{}</style></head><script>x<y</script>" &
              "<form>Name <input name=n><button>Go</button></form><iframe src=x>i</iframe>" &
              "<p>shown</p>") == "shown"
  doAssert htmlTitle("<html><head><title> My  &amp; page </title></head></html>") ==
    "My & page"
  # forgiving: unclosed and misnested tags, stray end tags, comments, CDATA
  doAssert md("<p>a<p>b") == "a\n\nb"
  doAssert md("<b><i>x</b></i> y</p></div>") == "<b><i>x</i></b> y"
  doAssert md("<!-- hidden --><p>v<!-- also --></p><![CDATA[<raw>]]>") == "v\n\n\\<raw\\>"
  doAssert md("a < b and c > d") == "a \\< b and c \\> d"
  doAssert md("<p>task <input type=checkbox checked> done</p>") == "task ☑ done"

block hostile:
  # deep nesting, a huge page, endless attributes: bounded, no crash
  let t0 = getMonoTime()
  var deep = ""
  for i in 0 ..< 20_000: deep.add "<div><b><ul><li>"
  deep.add "bottom"
  discard md(deep)
  var many = ""
  for i in 0 ..< 200_000: many.add "<b>"
  discard md(many)
  var big = newStringOfCap(5_000_000)
  while big.len < 5_000_000: big.add "<p>words &amp; <i>more</i> words</p>"
  let m = md(big)
  doAssert m.len < 7_000_000
  var attrs = "<p"
  for i in 0 ..< 10_000: attrs.add " a" & $i & "=\"" & repeat('x', 20) & "\""
  attrs.add ">ok</p>"
  doAssert md(attrs) == "ok"
  doAssert md("<p title='>unclosed") == ""
  doAssert md("<") == "\\<" and md("</") == "\\<\\/" and md("<!") == "" and
    md("&#") == "\\&\\#"
  let ms = (getMonoTime() - t0).inMilliseconds
  const slower = when defined(retroSanitized): 4 else: 1   # (the sanitizers: some 7 times slower)
  doAssert ms < 20_000 * slower, "hostile pages take " & $ms & " ms"
  # the Markdown side: thousands of unclosed tags and "<" do not make it slow
  var lt = repeat('<', 300_000)
  var tags = ""
  for i in 0 ..< 50_000: tags.add "<b>x"
  let t1 = getMonoTime()
  view = proc () =
    discard markdownView(lt, height = 200, key = "lt")
    discard markdownView(tags, height = 200, key = "tags")
  run(2)
  doAssert (getMonoTime() - t1).inMilliseconds < 20_000 * slower

# ---- shown -------------------------------------------------------------------------------------

proc px(x, y: int): uint32 = pixels[y * W + x] and 0xFFFFFF'u32

block htmlViewLinks:
  var ev: HtmlEvent
  var r: Rect
  view = proc () =
    let e = htmlView("<p><a href=\"next.html\">Next page</a> and <mark>marked</mark></p>" &
                     "<p><img src=\"missing.png\" alt=\"gone\"></p>", height = 200, key = "t")
    if e.link.len > 0: ev = e
    r = ui.lastRect
  run(3)
  # the link is the first words, at the padding
  let lx = r.x + 1 + dp(10) + 8
  let ly = r.y + 1 + dp(10) + FontH div 2
  down(lx, ly)
  run()
  up(lx, ly)
  run(2)
  doAssert ev.link == "next.html", "a link clicked: " & ev.link
  # <mark> highlights
  var yellow = false
  for y in r.y .. r.y + 60:
    for x in r.x .. r.x + r.w - 1:
      if px(x, y) == 0xFFF078: yellow = true
  doAssert yellow, "marked text has its highlight"
  # in the flow
  view = proc () =
    discard htmlBlock("<h2>Flow</h2><p>text</p>")
  run(2)

# ---- web pages on the desktop ---------------------------------------------------------------------

var opened: seq[string]
systemRelays.openUrl = proc (url: string): bool =
  opened.add url
  true

block webOnTheDesktop:
  let dir = getTempDir() / "retro-web-test"
  removeDir(dir)
  createDir(dir)
  writeFile(dir / "a.html", "<html><head><title>Page A</title></head><body>" &
            "<p><a href=\"b.html#top\">To B</a></p></body></html>")
  writeFile(dir / "b.html", "<title>Page B</title><p>B here <a href=\"https://nim-lang.org\">web</a></p>")
  var url = dir / "a.html"
  var ev: WebEvent
  var r: Rect
  view = proc () =
    ev = webView(url, height = 300, key = "desk")
    r = ui.lastRect
  run(3)
  doAssert ev.title == "Page A" and ev.url == dir / "a.html" and not ev.canGoBack
  let lx = r.x + 1 + dp(10) + 6
  let ly = r.y + 1 + dp(10) + FontH div 2
  down(lx, ly)
  run()
  up(lx, ly)
  run(3)
  doAssert ev.url == dir / "b.html", "a local link is followed: " & ev.url
  doAssert ev.title == "Page B" and ev.canGoBack
  # a link to the web goes to the browser
  let wx = r.x + 1 + dp(10) + textWidth("B here ") + 6
  down(wx, ly)
  run()
  up(wx, ly)
  run(2)
  doAssert opened == @["https://nim-lang.org"], $opened
  doAssert webGoBack("desk")
  run(2)
  doAssert ev.url == dir / "a.html" and not ev.canGoBack
  doAssert not webGoBack("desk")
  # file:// addresses, and html: text
  url = "file://" & dir / "b.html"
  run(2)
  doAssert ev.title == "Page B"
  url = "html:<title>Inline</title><p>hi</p>"
  run(2)
  doAssert ev.title == "Inline"
  # a page on the web: its address and a button for the browser
  opened.setLen(0)
  url = "https://example.com/some/page"
  run(3)
  var bx, by = -1
  # the button: the first long black line inside the frame (its top border)
  for y in r.y + 2 ..< r.y + r.h - 2:
    var run = 0
    for x in r.x + 2 ..< r.x + r.w - 2:
      if px(x, y) == 0x000000:
        inc run
        if run >= 100 and bx < 0:
          bx = x - run + 1
          by = y + 1
      else: run = 0
    if bx >= 0: break
  doAssert bx >= 0, "the button is there"
  down(bx + 20, by + 6)
  run()
  up(bx + 20, by + 6)
  run(2)
  doAssert opened == @["https://example.com/some/page"], $opened
  # a page not there
  url = dir / "nothing.html"
  run(2)
  removeDir(dir)

# ---- web pages on Android (the system's WebView, faked) ---------------------------------------------

var calls: seq[string]
var info = "https://a.example/\tA page\t40\t1\t0"
var notesOnce = ""          # (what the page posted: told once)
var backOk = "1"
systemRelays.call = proc (name, arg: string): string {.gcsafe, nimcall.} =
  {.cast(gcsafe).}:
    if name != "web.info": calls.add name & " " & arg
    case name
    of "web.info":
      let n = notesOnce
      notesOnce = ""
      if n.len > 0: info & "\t" & n else: info
    of "web.back", "web.forward": backOk
    else: ""

block webOnAndroid:
  useSystemWebView = true
  var shown = true
  var h = 200
  var dlg = false
  var ev: WebEvent
  var gotBack = false
  view = proc () =
    if shown:
      ev = webView("https://a.example/", height = h, key = "and")
      if ev.back: gotBack = true
    dialog(dlg, "Over it", 200):
      label "A dialog"
  calls.setLen(0)
  run(3)
  # (the kit's script for every page first: `retro.call`)
  doAssert calls.len == 2 and calls[0].startsWith("web.script and\t(function(){var B=window.retro"),
    $calls
  calls.delete(0)
  doAssert calls.len == 1 and calls[0].startsWith("web.show and\t"), $calls
  let p = calls[0].split('\t')
  doAssert p[^1] == "https://a.example/" and parseInt(p[3]) > 0 and parseInt(p[4]) == 200 * pxScale,
    $p
  doAssert ev.title == "A page" and ev.progress == 40 and ev.loading and ev.canGoBack
  # the same frame again: nothing to tell; a new place: moved
  calls.setLen(0)
  run(2)
  doAssert calls.len == 0, $calls
  h = 150
  run(2)
  doAssert calls.len == 1 and calls[0].startsWith("web.show and\t") and
           calls[0].split('\t')[4] == $(150 * pxScale), $calls
  # a dialog over it: hidden, then back
  calls.setLen(0)
  dlg = true
  run(3)
  doAssert "web.hide and" in calls, $calls
  calls.setLen(0)
  dlg = false
  run(3)
  doAssert calls.len >= 1 and calls[^1].startsWith("web.show and"), $calls
  # Back in the page with nowhere to go: reported once
  info = "https://a.example/b\tB\t100\t0\t1"
  ui.redraw = true
  harness.ticks += 1000
  run(2)
  doAssert ev.url == "https://a.example/b" and not ev.loading and gotBack
  # not drawn any more: hidden by the frame after
  calls.setLen(0)
  shown = false
  run(3)
  doAssert calls == @["web.hide and"], $calls
  # back and close
  shown = true
  run(2)
  calls.setLen(0)
  doAssert webGoBack("and")
  doAssert calls == @["web.back and"], $calls
  backOk = "0"
  doAssert not webGoBack("and")
  webClose("and")
  doAssert calls[^1] == "web.close and"
  # a script for every page of a view, and the engine's data cleared
  calls.setLen(0)
  webStartScript("and", "window.x = 1;\tdone()")
  webClearData()
  doAssert calls == @["web.script and\twindow.x = 1;\tdone()", "web.clear "], $calls
  useSystemWebView = false

block webReadyMuteAutoplay:
  # (0.99: a page loaded said once; its sound off, kept off on its next page; its media without a tap)
  useSystemWebView = true
  var ev: WebEvent
  var readies = 0
  view = proc () =
    ev = webView("https://a.example/", height = 200, key = "rdy")
    if ev.ready: inc readies
  info = "https://a.example/\tA\t40\t1\t0"
  calls.setLen(0)
  run(3)
  doAssert readies == 0, "still loading: not ready"
  info = "https://a.example/\tA\t100\t1\t0"
  harness.ticks += 1000
  run(3)
  harness.ticks += 1000
  run(3)
  doAssert readies == 1, "loaded: ready once (" & $readies & ")"
  calls.setLen(0)
  webMute("rdy", true)
  doAssert calls.anyIt(it.startsWith("web.run rdy") and "__retroMute" in it), $calls
  calls.setLen(0)
  info = "https://a.example/b\tB\t100\t1\t0"
  harness.ticks += 1000
  run(3)
  doAssert readies == 2 and calls.anyIt(it.startsWith("web.run rdy") and "__retroMute" in it),
    "the next page: ready, muted again " & $calls
  calls.setLen(0)
  webAutoplay("rdy", true)
  doAssert calls == @["web.autoplay rdy\t1"], $calls
  webClose("rdy")
  info = "https://a.example/\tA page\t40\t1\t0"
  useSystemWebView = false

block webUnderTheDrawing:
  # (0.99: the page under the app's drawing -- told once, shown where it is, kept under a dialog)
  useSystemWebView = true
  var dlg = false
  view = proc () =
    discard webView("https://a.example/", height = 200, key = "und", under = true)
    dialog(dlg, "Over it", 200):
      label "A dialog"
  calls.setLen(0)
  run(3)
  doAssert "web.under und\t1" in calls, $calls
  doAssert calls.anyIt(it.startsWith("web.show und\t")), $calls
  calls.setLen(0)
  dlg = true
  run(3)
  doAssert not calls.anyIt(it.startsWith("web.hide und")), $calls
  dlg = false
  run(2)
  webClose("und")
  useSystemWebView = false

block pageScrollBars:
  # the page's own scroll bar drawn by the kit beside the view (3.1's): it
  # follows the page and scrolls it
  useSystemWebView = true
  webScrollBars("bars")
  var r: Rect
  view = proc () =
    discard webView("https://a.example/", height = 200, key = "bars")
    r = ui.lastRect
  calls.setLen(0)
  info = "https://a.example/\tA\t100\t1\t0\t0"
  run(3)
  doAssert calls.len > 0 and calls[0].startsWith("web.script bars\t") and
           "__retroBars" in calls[0], "the page's own scroll bars hidden: " & $calls
  let shown = calls.filterIt(it.startsWith("web.show bars"))
  doAssert shown.len == 1
  let full = parseInt(shown[0].split('\t')[3])
  # the page tells how big it is: a scroll bar at the right, the view narrower
  notesOnce = "m\7" & "0,0,500,1000,500,200"
  harness.ticks += 1000
  calls.setLen(0)
  run(3)
  let moved = calls.filterIt(it.startsWith("web.show bars"))
  doAssert moved.len == 1 and parseInt(moved[0].split('\t')[3]) == full - SbW * pxScale, $calls
  # its down arrow scrolls the page
  calls.setLen(0)
  let ax = r.x + r.w - SbW div 2
  let ay = r.y + r.h - SbW div 2
  down(ax, ay)
  run()
  up(ax, ay)
  run(2)
  doAssert "web.run bars\twindow.scrollTo(0,40)" in calls, $calls
  # the page scrolled by itself: the bar follows (no scroll sent back)
  calls.setLen(0)
  notesOnce = "m\7" & "0,600,500,1000,500,200"
  harness.ticks += 1000
  run(3)
  doAssert not calls.anyIt(it.startsWith("web.run bars")), $calls
  # a page that fits: no bar, the view whole again
  notesOnce = "m\7" & "0,0,500,200,500,200"
  harness.ticks += 1000
  calls.setLen(0)
  run(3)
  let whole = calls.filterIt(it.startsWith("web.show bars"))
  doAssert whole.len == 1 and parseInt(whole[0].split('\t')[3]) == full, $calls
  webScrollBars("bars", false)
  webClose("bars")
  useSystemWebView = false

block webTalksToThePage:
  # the page's scripts and the app: messages, a script's answer, an address
  # kept from it, the hosts it may open, its zoom, Forward
  useSystemWebView = true
  var messages: seq[string]
  var results: seq[WebResult]
  var blocked: seq[string]
  var fwd = false
  view = proc () =
    let ev = webView("https://a.example/", height = 200, key = "talk")
    messages.add ev.messages
    results.add ev.results
    blocked.add ev.blocked
    fwd = ev.canGoForward
  calls.setLen(0)
  webAllow("talk", ["a.example"])
  let id = webRun("talk", "1+2")
  webPost("talk", "hi \"there\"")
  webZoom("talk", 1.5)
  info = "https://a.example/\tA\t100\t1\t0\t1"
  notesOnce = "mready\2m\1" & $id & "\1{\"ok\":3}\2m\1" & $(id + 99) &
              "\1{\"error\":\"ReferenceError: x\"}\2bhttps://b.example/\2"
  harness.ticks += 1000
  run(3)
  doAssert calls.anyIt(it.startsWith("web.show talk\t")), $calls
  doAssert "web.zoom talk\t150" in calls, $calls
  doAssert "web.allow talk\ta.example" in calls, $calls
  let runs = calls.filterIt(it.startsWith("web.run talk\t"))
  doAssert runs.len == 2 and "eval" in runs[0] and "1+2" in runs[0] and
           "CustomEvent('retro'" in runs[1] and "hi \\\"there\\\"" in runs[1], $runs
  doAssert messages == @["ready"], $messages
  doAssert results.len == 2 and results[0].id == id and results[0].value == "3" and
           results[0].error == "" and results[1].error == "ReferenceError: x", $results
  doAssert blocked == @["https://b.example/"], $blocked
  backOk = "1"
  doAssert fwd and webGoForward("talk") and calls[^1] == "web.forward talk"
  # the same hosts asked every frame are sent once; others again
  calls.setLen(0)
  for _ in 0 ..< 3:
    webAllow("talk", ["a.example"])
    harness.ticks += 200
    run(1)
  doAssert calls.filterIt(it.startsWith("web.allow")).len == 0, $calls
  webAllow("talk", ["a.example", "c.example"])
  run(1)
  doAssert "web.allow talk\ta.example\tc.example" in calls, $calls
  webClose("talk")
  useSystemWebView = false
  # a local path is given to the system's view whole
  useSystemWebView = true
  view = proc () = discard webView("./help/index.html", height = 100, key = "path")
  calls.setLen(0)
  run(2)
  let shows = calls.filterIt(it.startsWith("web.show path\t"))
  doAssert shows.len >= 1 and shows[0].endsWith("\t" & absolutePath("help/index.html")), $shows
  webClose("path")
  useSystemWebView = false
  # back to the kit's engine: the page asked, not the address the system's
  # engine went on to
  useSystemWebView = true
  var shownUrl = ""
  view = proc () = shownUrl = webView("html:<p>Hi</p>", height = 100, key = "swap").url
  info = "about:blank\t\t100\t0\t0\t0"
  harness.ticks += 1000
  run(3)
  doAssert shownUrl == "about:blank", shownUrl
  useSystemWebView = false
  run(2)
  doAssert shownUrl == "html:<p>Hi</p>", shownUrl
  webClose("swap")

block webInsideTheApp:
  # what a page asks to use, its downloads, its picture under a menu,
  # printing, the app's own folder -- through the Android protocol
  useSystemWebView = true
  var ev: WebEvent
  var asked: seq[WebPermission]
  var downloads: seq[WebDownload]
  view = proc () =
    ev = webView("https://a.example/", height = 200, key = "inside")
    asked.add ev.asked
    downloads.add ev.downloads
  calls.setLen(0)
  webPermit("inside", {wpCamera, wpLocation})
  info = "https://a.example/\tA\t100\t1\t0\t0"
  notesOnce = "pmicrophone\2dhttps://a.example/f.zip\3/sdcard/Download/f.zip\3" & "50\3" & "0\2"
  harness.ticks += 1000
  run(3)
  doAssert calls.anyIt(it == "web.permit inside\tcamera,location"), $calls
  doAssert asked == @[wpMicrophone], $asked
  doAssert downloads.len == 1 and downloads[0].url == "https://a.example/f.zip" and
           downloads[0].file == "/sdcard/Download/f.zip" and downloads[0].progress == 50 and
           not downloads[0].done
  notesOnce = "dhttps://a.example/f.zip\3/sdcard/Download/f.zip\3" & "100\3" & "1\2"
  harness.ticks += 1000
  run(2)
  doAssert downloads.len == 2 and downloads[1].done and downloads[1].progress == 100
  # the same permission asked again: sent once
  calls.setLen(0)
  webPermit("inside", {wpCamera, wpLocation})
  run(2)
  doAssert not calls.anyIt(it.startsWith("web.permit")), $calls
  # printing
  webPrint("inside")
  doAssert calls[^1] == "web.print inside", $calls
  # a dialog over it: a picture asked first, then hidden
  calls.setLen(0)
  var open = true
  view = proc () =
    ev = webView("https://a.example/", height = 200, key = "inside")
    dialog(open, "Over", 200):
      label "a dialog"
  run(3)
  let snap = calls.filterIt(it.startsWith("web.snap inside\t"))
  doAssert snap.len == 1, $calls
  doAssert calls.find(snap[0]) < calls.find("web.hide inside"), $calls
  webClose("inside")
  useSystemWebView = false
  # the app's own folder (Linux: app://local/; a web page: the page's own address)
  when not defined(windows) and not defined(wasm):
    doAssert webAppUrl("index.html") == "app://local/index.html"
    doAssert webAppUrl("/css/a.css") == "app://local/css/a.css"
    doAssert allowedBy(["nim-lang.org"], webAppUrl("x.html"))

block webNativeAllowedHosts:
  # which addresses a page that is allowed some hosts may open
  doAssert allowedBy([], "https://any.example/")
  doAssert allowedBy(["nim-lang.org"], "https://forum.nim-lang.org/t/1")
  doAssert allowedBy(["nim-lang.org"], "https://nim-lang.org/")
  doAssert not allowedBy(["nim-lang.org"], "https://evilnim-lang.org/")
  doAssert not allowedBy(["nim-lang.org"], "https://example.com/")
  doAssert allowedBy(["nim-lang.org"], "file:///home/a.html")
  doAssert fileUrl("/tmp/a b.html") == "file:///tmp/a%20b.html"
  doAssert fileUrl("C:\\x\\y.html") == "file:///C:/x/y.html"

# ---- the app's functions for its pages (webBind) ------------------------------------------------

type
  Mood = enum mHappy = "happy", mSad = "sad"
  Note = object
    title: string
    stars: int
    mood: Mood
    tags: seq[string]

var notesKept: seq[Note]
var streamCall: WebCall

proc addNote(n: Note; times = 1): int =
  ## Keeps a note; how many there are.
  for _ in 1 .. times: notesKept.add n
  notesKept.len
proc findNote(title: string): Option[Note] =
  for n in notesKept:
    if n.title == title: return some(n)
proc fails(why: string) = raise newException(IOError, why)
proc ticker(c: WebCall) = streamCall = c

webBind addNote
webBind findNote
webBind fails, "mustFail"
webBind ticker

block webCallsTheApp:
  useSystemWebView = true
  info = "about:blank\tApp\t100\t0\t0\t0"
  view = proc () = discard webView("html:<p>app</p>", height = 100, key = "calls")
  calls.setLen(0)
  run(2)
  let script = calls.filterIt(it.startsWith("web.script calls\t"))
  doAssert script.len == 1, $calls
  let at = script[0].find("\\u0006")
  doAssert at > 0, script[0]
  let token = script[0][at + 6 ..< at + 6 + 32]
  doAssert token.len == 32 and token.allCharsInSet(HexDigits), token
  proc ask(json: string; tok = token) =
    calls.setLen(0)
    notesOnce = "m\6" & tok & json
    harness.ticks += 1000
    run(2)
  proc answers(): seq[string] =
    for c in calls:
      if c.startsWith("web.run calls\t"): result.add c["web.run calls\t".len .. ^1]
  ask("""{"c":"addNote","i":1,"a":[{"title":"A","stars":3,"mood":"sad","tags":["x"]},2]}""")
  doAssert answers() == @["window.retro&&window.retro.__r&&window.retro.__r(1,0,2)"], $calls
  doAssert notesKept.len == 2 and notesKept[0].mood == mSad and notesKept[0].tags == @["x"]
  ask("""{"c":"addNote","i":2,"a":[{"title":"B"}]}""")         # (a default, a field left out)
  doAssert answers() == @["window.retro&&window.retro.__r&&window.retro.__r(2,0,3)"], $calls
  ask("""{"c":"findNote","i":3,"a":["A"]}""")
  doAssert answers()[0].endsWith("(3,0,{\"title\":\"A\",\"stars\":3,\"mood\":\"sad\",\"tags\":[\"x\"]})"),
    $answers()
  ask("""{"c":"findNote","i":4,"a":["none"]}""")
  doAssert answers()[0].endsWith("(4,0,null)"), $answers()
  ask("""{"c":"mustFail","i":5,"a":["disk full"]}""")
  doAssert answers()[0].endsWith("(5,1,\"disk full\")"), $answers()
  ask("""{"c":"addNote","i":6,"a":[]}""")
  doAssert answers()[0].endsWith("(6,1,\"the argument \\\"n\\\" is missing\")"), $answers()
  ask("""{"c":"nothing","i":7,"a":[]}""")
  doAssert answers()[0].endsWith("(7,1,\"the app has no function \\\"nothing\\\"\")"), $answers()
  # a stream: values, then its end; nothing after
  ask("""{"c":"ticker","i":8,"a":[],"s":1}""")
  doAssert answers().len == 0 and streamCall != nil and streamCall.name == "ticker"
  calls.setLen(0)
  streamCall.send(%1)
  streamCall.send(%*{"n": 2})
  streamCall.finish()
  streamCall.send(%3)
  doAssert answers() == @["window.retro&&window.retro.__r&&window.retro.__r(8,2,1)",
    "window.retro&&window.retro.__r&&window.retro.__r(8,2,{\"n\":2})",
    "window.retro&&window.retro.__r&&window.retro.__r(8,0,null)"], $answers()
  # without the token (a frame of another site): nothing; events to the app's page
  ask("""{"c":"addNote","i":9,"a":[{"title":"C"}]}""", "0123456789abcdef0123456789abcdef")
  doAssert answers().len == 0 and notesKept.len == 3, $calls
  calls.setLen(0)
  webEmit("calls", "saved", %*{"n": 3})
  doAssert answers() == @["window.retro&&window.retro.__e&&window.retro.__e(\"saved\",{\"n\":3})"]
  # a site's page: refused, and no events; one the app trusts may
  info = "https://evil.example/x\tEvil\t100\t0\t0\t0"
  ask("""{"c":"addNote","i":10,"a":[{"title":"D"}]}""")
  doAssert answers()[0].endsWith("(10,1,\"this page may not call the app: https://evil.example\")") and
           notesKept.len == 3, $answers()
  calls.setLen(0)
  webEmit("calls", "saved")
  doAssert answers().len == 0
  webTrust("calls", ["https://evil.example"])
  ask("""{"c":"addNote","i":11,"a":[{"title":"D"}]}""")
  doAssert answers()[0].endsWith("(11,0,4)"), $answers()
  webClose("calls")
  useSystemWebView = false
  # the TypeScript the pages are checked with
  let ts = webClientTs()
  for want in ["declare global { interface Window { retro: RetroBridge } }",
               "/** Keeps a note; how many there are. */",
               "addNote: (n: { title: string; stars: number; mood: \"happy\" | \"sad\"; tags: Array<string> }, times?: number): Promise<number>",
               "findNote: (title: string): Promise<{ title: string; stars: number; mood: \"happy\" | \"sad\"; tags: Array<string> } | null>",
               "mustFail: (why: string): Promise<null>",
               "window.retro.stream(\"ticker\", args, onValue)", "export function isCallError"]:
    doAssert want in ts, want & "\n---\n" & ts

block blockLists:
  # the block list as WebKit's content rules and the patterns as expressions
  doAssert wildRegex("*://*.example.com/ads/*") == "^.*://.*\\.example\\.com/ads/.*"
  doAssert hostRegex("ads.example.com") == "^[a-z]+://([a-z0-9_-]+\\.)*ads\\.example\\.com[:/]"
  let rules = parseJson(contentRules(["ads.example.com"], ["*://*/pagead/*"], ["news.org"]))
  doAssert rules.len == 2 and rules[0]["action"]["type"].getStr == "block" and
           rules[1]["trigger"]["url-filter"].getStr == "^.*://.*/pagead/.*" and
           rules[0]["trigger"]["unless-top-url"][0].getStr == hostRegex("news.org"), $rules
  doAssert parseJson(contentRules([], [])).len == 0
  doAssert isUnder("www.News.org", ["news.org"]) and not isUnder("oldnews.org", ["news.org"])
  # Android's list: hosts, patterns as Java's expressions, sites spared
  useSystemWebView = true
  calls.setLen(0)
  webBlockList(["Ads.Example.com", "bad host!"], ["*://*/pagead/*"], ["news.org"])
  doAssert calls == @["web.block Ads.Example.com\nbad host!\t^.*://.*/pagead/.*\tnews.org"], $calls
  useSystemWebView = false
  webBlockList([])

block jamraFindings:
  # (0.99.38) the space before an italic or bold word as wide as any other (Jamra's: a gap before
  # each styled run) -- a lone space measured in a slanted or bold font had its last letter's room
  for z in [1.0, 2.5]:
    let info = htmlPageInfo("<p>on a <i>very</i> deep <b>bold</b> model <a href='x'>link</a>.</p>", 900, zoom = z)
    var gaps: seq[int]
    for k in 1 ..< info.words.len - 1:
      gaps.add info.words[k].r.x - (info.words[k - 1].r.x + info.words[k - 1].r.w)
    doAssert gaps.len == 5 and max(gaps) - min(gaps) <= 1, "spaces before styled words, zoom " & $z & ": " & $gaps
  # an htmlBlock in a right-to-left interface keeps its own sides, as htmlView does (Jamra's: it
  # came out right-aligned, its runs in reverse)
  ui.rtl = true
  var r: Rect
  view = proc () =
    htmlBlock("<p>Hello <b>world</b> again</p>", w = 300)
    r = ui.lastRect
  run(2)
  let sr = rect(W - r.x - r.w, r.y, r.w, r.h)     # (where the screen shows it)
  var first = W
  for y in sr.y ..< sr.y + min(sr.h, 30):
    for x in sr.x ..< sr.x + sr.w:
      if ((pixels[y * W + x] shr 8) and 255) < 100:
        first = min(first, x)
        break
  ui.rtl = false
  doAssert first - sr.x < 12, "htmlBlock right to left: its text from its left (" & $(first - sr.x) & " px in)"
  view = proc () = discard
  run(2)

block jamraSizedGaps:
  # (0.99.39, Jamra 0.8.7's: with a font-size, after a long plain run, the space before a styled
  # word was two -- the run drawn as one piece, its own spaces narrower than the layout's whole
  # pixels, ended short of the word laid out after it) -- the gap before "very" as wide as the
  # same text's with no tags, at 16 and 20 pixels
  var src = ""
  var at: Rect
  view = proc () =
    fill(rect(0, 0, W, H), color(255, 255, 255))
    htmlBlock(src, w = 630)
    at = ui.lastRect
  proc widestGap(px: string; styled: bool): int =
    # (the widest run of empty columns between the line's letters: a space, the widest of them)
    let v = if styled: "<i>very</i>" else: "very"
    src = "<div style=\"font-size:" & px & ";line-height:150%\"><p>this is the long run of plain words in front " &
          v & " after</p></div>"
    run(3)
    let line = htmlPageInfo(src, 630).words[0].r
    var last = -1
    for x in at.x ..< at.x + at.w:
      var ink = false
      for y in at.y + line.y ..< at.y + line.y + line.h:
        if (pixels[y * W + x] and 0xFF) < 128: ink = true
      if ink:
        if last >= 0: result = max(result, x - last - 1)
        last = x
  for px in ["16px", "20px"]:
    let plain = widestGap(px, false)
    let styled = widestGap(px, true)
    doAssert styled <= plain + 2, "a styled word after a long run, " & px & ": a gap of " & $styled &
             " pixels where the plain text has " & $plain
  view = proc () = discard
  run(2)

echo "html view tests passed"
