## The calendar's days that cannot be picked, its months side by side, its months and years views
## (0.99.35).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import retroui
import retroui/business
import retroui/uirelays/[input, access]
import harness

fakeDriver()
startApp("Calendar", W, H)
accessKeep = true

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

var
  d = date(2026, 12, 18)          # (a Friday)
  two = date(2026, 12, 18)
  holiday = proc (t: Date): bool = t.month == 12 and t.day == 25

view = proc () =
  calendar(d, noWeekends = true, minDate = date(2026, 12, 3), maxDate = date(2027, 1, 20),
           disabled = holiday)
  calendar(two, months = 2)

run(3)
check calendarSize(2).w > 2 * calendarSize().w - 8, "two months: twice as wide"
let first = findNode(accessLast, "18 December 2026", {arCell})
check first > 0 and asSelected in accessLast[first].states, "the day picked, selected"
check asDisabled in accessLast[findNode(accessLast, "19 December 2026", {arCell})].states,
      "a Saturday cannot be picked (noWeekends)"
check asDisabled in accessLast[findNode(accessLast, "2 December 2026", {arCell})].states,
      "a day before minDate cannot be picked"
check asDisabled in accessLast[findNode(accessLast, "25 December 2026", {arCell})].states,
      "a day `disabled` says cannot be picked"
check asDisabled notin accessLast[findNode(accessLast, "21 December 2026", {arCell})].states,
      "a Monday can"

click(nodeRect(accessLast[first]))
key(KeyRight)
run(2)
check d == date(2026, 12, 21), "Right from a Friday: the Monday after the weekend (" & $d & ")"
key(KeyUp)
key(KeyUp)
key(KeyUp)
run(2)
check d == date(2026, 12, 7), "Up a week, twice; the third would be before minDate: kept (" & $d & ")"
click(nodeRect(accessLast[findNode(accessLast, "13 December 2026", {arCell})]))
run(2)
check d == date(2026, 12, 7), "a click on a Sunday: nothing picked (" & $d & ")"

# (two months side by side: a day of the second picked)
let jan = findNode(accessLast, "14 January 2027", {arCell})
check jan > 0, "the second month's days shown"
click(nodeRect(accessLast[jan]))
run(2)
check two == date(2027, 1, 14), "a day of the second month picked (" & $two & ")"

# (the title: the year's months, then a dozen years)
let titles = block:
  var s: seq[int]
  for k in 0 ..< accessLast.len:
    if accessLast[k].role == arButton and accessLast[k].name == "Choose the month": s.add k
  s
check titles.len == 2, "each calendar's title a button: choose the month"
click(nodeRect(accessLast[titles[0]]))
run(2)
let mar = findNode(accessLast, "March", {arButton})
check mar > 0, "the year's months shown"
click(nodeRect(accessLast[mar]))
run(2)
check findNode(accessLast, "1 March 2026", {arCell}) > 0, "a month chosen: its days"
click(nodeRect(accessLast[findNode(accessLast, "Choose the month", {arButton})]))
run(2)
click(nodeRect(accessLast[findNode(accessLast, "Choose the year", {arButton})]))
run(2)
let y = findNode(accessLast, "2030", {arButton})
check y > 0, "a dozen years shown"
click(nodeRect(accessLast[y]))
run(2)
let may = findNode(accessLast, "May", {arButton})
check may > 0, "a year chosen: its months"
click(nodeRect(accessLast[may]))
run(2)
check findNode(accessLast, "1 May 2030", {arCell}) > 0, "then a month: May 2030's days"
check d == date(2026, 12, 7), "...the day picked kept"

echo "calendarmore: ", passed, " checks passed"
