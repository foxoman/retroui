## Two Scripts -- a card in Arabic and English drawn in one font the app carries, and none of the
## kit's: the example of an app built with `-d:retroFonts=none` and its own font
## (`-d:retroAppFontDastkhat`, in this folder's config.nims):
##
## - every word in the app's font from the first frame -- a test's run and RETRO_SCRIPT's too;
##   Arabic joined and right to left, a long name cut with "…" at its end (`elided`);
## - letters the font has not -- a symbol, another script -- from the system's fonts
##   (`setFontFallback([ffSystem])`), not from a FreeFont the app does not carry;
## - "&" in a label is the word when a space follows it ("Hotels & resorts");
## - the fields in the app's own way (`fieldStyle`), a menu button in its `buttonStyle`, the card
##   with a line of its own (`beginSurfaceCard(border = ...)`);
## - Save picture: the card drawn into a picture of its own size (`offscreen(w, h)`) and put
##   where the user finds it -- the phone's Pictures, the desktop's (`copyToShared`).
##
##   nim c -r -d:release examples/appfont/appfont.nim
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/os
import retroui
import retroui/dashboard

const
  Kinds = ["Hotels & resorts", "Cafés", "Parks"]
  Places = [
    ["فندق الشاطئ الذهبي على طريق الكورنيش القديم", "مقهى الواحة", "حديقة القرم الطبيعية"],
    ["The Golden Beach Hotel on the old Corniche road", "Oasis Café", "Qurum Natural Park"]]

var
  kind = 0
  arabic = true
  note = "بيت من الشعر"
  day = today()
  saidAt = ""

proc card(key = "") =
  ## The card: what the user picked, in the language chosen.
  let lang = if arabic: 0 else: 1
  beginSurfaceCard(if arabic: "المكان" else: "The place", key = key, border = accentColor(),
                   borderWidth = 1.5)
  label elided(Places[lang][kind], dp(260))
  label note
  label $day
  discard endSurfaceCard()

proc frame*() =
  ## One frame of the window (a test runs it without one).
  setRightToLeft(arabic)
  heading(if arabic: "نصّان" else: "Two Scripts")
  segmented(Kinds, kind)
  row:
    if checkbox(if arabic: "العربية" else: "Arabic", arabic): discard
    case menuButton(if arabic: "المزيد" else: "More", ["Today", "-", "Clear the note"])
    of 0: day = today()
    of 2: note = ""
    else: discard
  edit(note, w = dp(260))
  datePicker(day)
  card()
  if button(if arabic: "احفظ صورة" else: "Save picture"):
    let pic = offscreen(dp(320), dp(220)):
      card("picture")
    let file = dataDir("twoscripts") / "card.png"
    saidAt = if savePng(pic, file): copyToShared(file, sfPictures) else: ""
    toast(if saidAt.len > 0: saidAt else: "Not saved")

when isMainModule:
  setFontFallback([ffSystem])
  fieldStyle = ControlStyle(face: paint(color(250, 248, 243)), border: color(0, 128, 114),
                            borderWidth: 1.5, radius: 8)
  buttonStyle = ControlStyle(face: paint(color(0, 128, 114)), ink: color(255, 255, 255), radius: 8)
  app "Two Scripts", 420, 560, id = "twoscripts":
    frame()
