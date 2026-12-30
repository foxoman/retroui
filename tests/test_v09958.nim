## 0.99.58: a value kept to know whether something changed sees every fraction change where an `int` has 32 bits -- the
## browser, an older phone, `tests/run32.sh` --: `memo`'s inputs, `keptText`'s key, whatever `hashOf` is asked of. Nim's own
## hash of a float keeps its low half there, the same for 10.0 and 10.5. And a number in a page's text longer than an
## `int` there (found by the nightly's fuzzing, 32 bits): "&#xFFFFFFFF;" stopped an app.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[hashes, strutils, options, tables, times]
import retroui, retroui/htmldom
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

type
  Celsius = distinct float
  Reading = object
    name: string
    at: float32
    parts: seq[tuple[x, y: float]]
  Kind = enum kA, kB
  Part = object
    case kind: Kind
    of kA: wide: float
    of kB: words: string
proc hash(c: Celsius): Hash = hash(float(c))

template apart(a, b: untyped; what: string) =
  check hashOf(a) != hashOf(b) and hashWhole(a) != hashWhole(b) and hashOf(a) == hashOf(a) and hashWhole(b) == hashWhole(b), what

apart 10.0, 10.5, "two numbers"
apart 1'f32, 1.5'f32, "two short ones"
apart (3, 1.0), (3, 2.0), "in a tuple"
apart @[1.0, 2.0], @[1.0, 4.0], "in a list"
apart Celsius(20), Celsius(20.5), "a type of the app's own"
apart Reading(name: "a", at: 1, parts: @[(0.0, 1.0)]), Reading(name: "a", at: 1, parts: @[(0.0, 1.5)]), "deep in an object"
apart (kA, "x", @["a", "b"], 1), (kB, "x", @["a", "b"], 1), "what has no fraction, as before"
apart some(1.5), some(2.5), "one that may be there"
apart Part(kind: kA, wide: 1), Part(kind: kA, wide: 2), "an object of several kinds"
apart Part(kind: kB, words: "x"), Part(kind: kB, words: "y"), "... its other kind"
apart {"a": 1.0}.toTable, {"a": 1.5}.toTable, "a table's values"
apart ({1'u8, 2}, 'c', cstring("s"), 10.seconds, [[1.0, 2.0], [3.0, 4.0]]), ({1'u8, 2}, 'c', cstring("s"), 10.seconds, [[1.0, 2.0], [3.0, 5.0]]),
      "all that Nim can hash is taken"
check hashWhole(("a", 5, @[1, 2])) == hash(("a", 5, @[1, 2])), "with none in it, Nim's own"

check decodeEntities("&#xFFFFFFFF;&#99999999999999999999;x") == "\uFFFD\uFFFDx", "a character past the last: the sign for it"
check decodeEntities("&#000000000065;&#x0000000000042;") == "AB", "all its digits read, as browsers do"

fakeDriver()
startApp("Whole", W, H)
var
  price = 10.0
  runs = 0
  made = 0
  shown = ""
proc money(v: float): string =
  inc made
  formatFloat(v, ffDecimal, 2)
view = proc () =
  memo("price", (price, "OMR")):
    inc runs
    label "Price"
  label keptText(price, money(price))
  shown = keptText(price, money(price))
run(3)
let (ran, was) = (runs, made)
run(3)
check runs == ran and made == was, "at rest: neither made again"
price = 10.5
run(2)
check runs > ran and shown == "10.50", "10.5 in place of 10: the part runs, the text is the new one (" & shown & ")"
echo "0.99.58: ", passed, " checks passed"
