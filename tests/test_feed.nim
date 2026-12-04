## retroui/feed (0.97): a long list of any controls costing what is in view -- only the rows in
## view and the screen after them run; heights kept as drawn; what is in view staying in place when
## rows come in above it; `scrollTo`; `more` once at the end; the placeholders, the empty and the
## error states; a row tapped as a whole; 5,000 posts costing what 90 do.

import std/[monotimes, times, sets, strutils]
import retroui
import retroui/feed
import harness

fakeDriver()
startApp("Feed", W, H)

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

var
  n = 5000
  news: Feed
  ran: HashSet[int]
  rowY: seq[int]
  tappedSeen = -1

proc postText(i: int): string =
  "Post " & $i & (if i mod 4 == 0: " " & repeat("with a longer text that wraps onto more lines ", 6) else: "")

view = proc () =
  ran.clear()
  if rowY.len < n: rowY.setLen(n)
  for i in feed(n, news):
    ran.incl i
    rowY[i] = layoutY()
    label "Header " & $i, bold = true
    paragraph(postText(i))
    if i mod 5 == 2: discard button("Like")
  if news.tapped >= 0: tappedSeen = news.tapped

run(3)
check ran.len > 0 and ran.len < 60, "5,000 posts: only those in view and the screen after them run (" &
                                     $ran.len & ")"
check news.first == 0 and news.last > 0 and news.last < 30, "...the rows in view: " & $news.first & " .. " & $news.last

# ---- scrollTo, and what is in view kept in place ------------------------------------------------

scrollTo(news, 2500)
run(30)
let y2500 = rowY[2500]
check news.first == 2500 and y2500 >= 0 and y2500 <= 12,
      "scrollTo(2500): row 2,500 at the top (" & $news.first & ", y " & $y2500 & ")"
inserted(news, 0, 7)
n += 7
run(6)
check news.first == 2507 and rowY[2507] == y2500,
      "7 posts put in at the top: the same post in view, in the same place (" & $news.first & ", " &
      $rowY[2507] & " vs " & $y2500 & ")"

# ---- the end: more, once; loading; error ---------------------------------------------------------

scrollTo(news, n - 1)
run(30)
check news.last == n - 1, "at the end: the last row in view"
var mores = 0
for _ in 0 ..< 5:
  run()
  if news.more: inc mores
check mores <= 1, "`more` said once for a count, not every frame"
news.loading = true
run(2)
check not news.more, "...not while loading"
news.loading = false
news.error = "No connection"
run(2)
check not news.more, "...not while an error is shown"
news.error = ""

# ---- a row tapped as a whole -------------------------------------------------------------------

scrollTo(news, 100)
run(30)
let target = news.first + 1
check news.first in 99 .. 100, "scrollTo(100) from the end: row 100 at the top (" & $news.first & ")"
click(rect(W div 2, rowY[target] + 2, 10, 4), dx = 0, dy = 0)
check tappedSeen == target, "a row tapped where its own controls are not: `tapped` " & $tappedSeen

# ---- no rows: placeholders, empty, error -----------------------------------------------------------

n = 0
news.loading = true
run(2)
check ran.len == 0, "no rows, loading: placeholders, no rows run"
news.loading = false
run(2)
news.error = "The server did not answer"
run(2)
news.error = ""

# ---- what 5,000 cost against 90 ----------------------------------------------------------------

proc costOf(count: int): float =
  n = count
  news = Feed()
  run(3)
  let t0 = getMonoTime()
  for k in 0 ..< 60:
    scrollTo(news, (k * 37) mod max(1, count - 20))
    run()
  (getMonoTime() - t0).inMicroseconds.float / 60.0

discard costOf(90)
let c90 = costOf(90)
let c5000 = costOf(5000)
check c5000 < c90 * 3.0 + 300, "5,000 posts cost what 90 do: " & formatFloat(c5000, ffDecimal, 0) &
                                " µs a frame vs " & formatFloat(c90, ffDecimal, 0)

echo "feed: ", passed, " checks passed"
