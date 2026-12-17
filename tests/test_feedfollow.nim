## retroui/feed held at its end (0.99.34, `follow`): a chat, a log. It starts at its last row and
## stays there as rows come; scrolled up it stays where it is, a pill says how many came and takes
## it back; older rows asked for at its top and put in above, what is in view staying.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/strutils
import retroui
import retroui/feed
import retroui/uirelays/access
import harness

fakeDriver()
startApp("Follow", W, H)
accessKeep = true

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

var
  n = 400
  chat: Feed
  rowY: seq[int]
  rowH: seq[int]
  olderSeen = false
chat.follow = true

proc message(i: int): string =
  "Message " & $i & (if i mod 3 == 0: " " & repeat("that runs on over a few lines of the window ", 4) else: "")

view = proc () =
  if rowY.len < n:
    rowY.setLen(n)
    rowH.setLen(n)
  for i in 0 ..< n: rowY[i] = -10000
  for i in feed(n, chat):
    let y0 = layoutY()
    rowY[i] = y0
    paragraph(message(i))
    rowH[i] = layoutY() - y0
  if chat.older: olderSeen = true

run(12)
check chat.atEnd and chat.last == n - 1, "it starts at its end (" & $chat.first & " .. " & $chat.last & ")"
check rowY[n - 1] + rowH[n - 1] <= H and rowY[n - 1] > H div 2, "its last row at the window's foot (" &
                                                                $rowY[n - 1] & ")"
check not olderSeen, "held at its end: no older asked for"

n += 3
run(40)
check chat.atEnd and chat.last == n - 1 and chat.newBelow == 0,
      "3 came: still at the end, the last of them in view (" & $chat.last & ")"
check rowY[n - 1] + rowH[n - 1] <= H, "...the newest whole (" & $rowY[n - 1] & ")"

scrollBy(chat, -3000)
run(12)
check not chat.atEnd, "scrolled up: not at its end"
let held = chat.first
let heldY = rowY[held]
n += 2
run(12)
check chat.first == held and rowY[held] == heldY, "2 came while scrolled up: what is in view stays (" &
                                                   $chat.first & ", " & $rowY[held] & " vs " & $heldY & ")"
check chat.newBelow == 2, "newBelow: 2 (" & $chat.newBelow & ")"
let pill = findNode(accessLast, "2 new", {arButton})
check pill > 0, "the pill: \"2 new\""
click(nodeRect(accessLast[pill]))
run(40)
check chat.atEnd and chat.last == n - 1 and chat.newBelow == 0, "the pill tapped: back at the end"
check findNode(accessLast, "new", {arButton}) == -1, "...the pill gone"

scrollTo(chat, 0)
run(40)
check olderSeen and not chat.atEnd, "at its top: older asked for"
let top = chat.first
let topY = rowY[top]
olderSeen = false
inserted(chat, 0, 20)
n += 20
run(12)
check chat.first == top + 20 and rowY[top + 20] == topY, "20 older put in above: what is in view stays (" &
                                                          $chat.first & ")"
run(5)
check not olderSeen or chat.first < 5, "older: once until rows come"

echo "test_feedfollow: ", passed, " passed"
