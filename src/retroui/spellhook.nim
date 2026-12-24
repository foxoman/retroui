## What a text box asks a spelling checker: filled by `retroui/spell` as a program imports it, so a
## program that does not carries none of it (0.99.48).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

type Speller* = object
  ## A checker for the kit's text boxes (`edit(spell = true)`, `editArea(spell = true)`).
  marks*: proc (text: openArray[char]; into: var seq[tuple[a, b: int]]) {.nimcall.}
    ## the misspelled words of `text`, as byte ranges, added to `into`
  suggest*: proc (word: string): seq[string] {.nimcall.}   ## what was meant, the likeliest first
  ignore*: proc (word: string) {.nimcall.}                 ## not marked again in this session
  learn*: proc (word: string) {.nimcall.}                  ## in the user's own dictionary
  generation*: proc (): int {.nimcall.}                    ## another number once verdicts change

var
  speller*: Speller
    ## The checker the text boxes ask; empty until `retroui/spell` is imported.
  spellBoxes* = false
    ## Every box of several lines checks its spelling, not only those with `spell = true`
    ## (`setSpellBoxes`).
