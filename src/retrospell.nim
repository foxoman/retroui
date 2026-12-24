## `retrokit spell LANG...`: spelling dictionaries for an app, put in its folder `dict` -- for a web
## page and for systems with no checker of their own (`retroui/spell`, 0.99.48).
##
##   retrokit spell                 the languages there are
##   retrokit spell en ar           dict/en_US.aff, dict/en_US.dic, dict/ar.aff, dict/ar.dic
##   retrokit spell en_GB --out:app/dict
##
## They are LibreOffice's (github.com/LibreOffice/dictionaries), a few of github.com/wooorm/
## dictionaries, each under its own free licence; `dict/README.txt` says where each came from.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, osproc, strutils]

const
  Lo = "https://raw.githubusercontent.com/LibreOffice/dictionaries/master/"
  Wo = "https://raw.githubusercontent.com/wooorm/dictionaries/main/dictionaries/"
  spellFiles*: seq[tuple[lang, file, url: string]] = @[
    # (what is asked for, the file it becomes, where it is without its ending)
    ("ar", "ar", Lo & "ar/ar"), ("bg", "bg_BG", Lo & "bg_BG/bg_BG"), ("bn", "bn_BD", Lo & "bn_BD/bn_BD"),
    ("ca", "ca", Lo & "ca/dictionaries/ca"), ("cs", "cs_CZ", Lo & "cs_CZ/cs_CZ"),
    ("da", "da_DK", Lo & "da_DK/da_DK"), ("de", "de_DE", Lo & "de/de_DE_frami"),
    ("de_AT", "de_AT", Lo & "de/de_AT_frami"), ("de_CH", "de_CH", Lo & "de/de_CH_frami"),
    ("el", "el_GR", Lo & "el_GR/el_GR"), ("en", "en_US", Lo & "en/en_US"),
    ("en_GB", "en_GB", Lo & "en/en_GB"), ("en_AU", "en_AU", Lo & "en/en_AU"),
    ("en_CA", "en_CA", Lo & "en/en_CA"), ("en_ZA", "en_ZA", Lo & "en/en_ZA"),
    ("es", "es_ES", Lo & "es/es_ES"), ("es_MX", "es_MX", Lo & "es/es_MX"),
    ("et", "et_EE", Lo & "et_EE/et_EE"), ("fa", "fa_IR", Lo & "fa_IR/fa-IR"),
    ("fr", "fr", Lo & "fr_FR/dictionaries/fr"), ("gl", "gl_ES", Lo & "gl/gl_ES"),
    ("gu", "gu_IN", Lo & "gu_IN/gu_IN"), ("he", "he_IL", Lo & "he_IL/he_IL"),
    ("hi", "hi_IN", Lo & "hi_IN/hi_IN"), ("hr", "hr_HR", Lo & "hr_HR/hr_HR"),
    ("hu", "hu_HU", Lo & "hu_HU/hu_HU"), ("id", "id_ID", Lo & "id/id_ID"), ("is", "is", Lo & "is/is"),
    ("it", "it_IT", Lo & "it_IT/it_IT"), ("ko", "ko_KR", Lo & "ko_KR/ko_KR"),
    ("lt", "lt_LT", Lo & "lt_LT/lt"), ("lv", "lv_LV", Lo & "lv_LV/lv_LV"),
    ("mr", "mr_IN", Lo & "mr_IN/mr_IN"), ("nb", "nb_NO", Lo & "no/nb_NO"),
    ("ne", "ne_NP", Lo & "ne_NP/ne_NP"), ("nl", "nl_NL", Lo & "nl_NL/nl_NL"),
    ("nn", "nn_NO", Lo & "no/nn_NO"), ("pl", "pl_PL", Lo & "pl_PL/pl_PL"),
    ("pt", "pt_PT", Lo & "pt_PT/pt_PT"), ("pt_BR", "pt_BR", Lo & "pt_BR/pt_BR"),
    ("ro", "ro_RO", Lo & "ro/ro_RO"), ("ru", "ru_RU", Lo & "ru_RU/ru_RU"),
    ("sk", "sk_SK", Lo & "sk_SK/sk_SK"), ("sl", "sl_SI", Lo & "sl_SI/sl_SI"),
    ("sq", "sq_AL", Lo & "sq_AL/sq_AL"), ("sr", "sr", Lo & "sr/sr"), ("sv", "sv_SE", Wo & "sv/index"),
    ("sw", "sw_TZ", Lo & "sw_TZ/sw_TZ"), ("ta", "ta_IN", Lo & "ta_IN/ta_IN"),
    ("te", "te_IN", Lo & "te_IN/te_IN"), ("th", "th_TH", Lo & "th_TH/th_TH"),
    ("tr", "tr_TR", Lo & "tr_TR/tr_TR"), ("uk", "uk_UA", Lo & "uk_UA/uk_UA"),
    ("vi", "vi_VN", Lo & "vi/vi_VN")]

proc got(url, file: string): bool =
  ## (with what the system has: curl -- Windows 10, macOS and Linux have it --, else wget)
  let tmp = file & ".part"
  let args = if findExe("curl").len > 0: @["curl", "-fsSL", "--retry", "2", "-o", tmp, url]
             elif findExe("wget").len > 0: @["wget", "-q", "-O", tmp, url]
             else: @[]
  if args.len == 0:
    echo "retrokit: curl or wget is needed to fetch a dictionary"
    return false
  let p = startProcess(args[0], args = args[1 .. ^1], options = {poUsePath, poParentStreams})
  result = p.waitForExit == 0 and fileExists(tmp) and getFileSize(tmp) > 40
  p.close()
  if result: moveFile(tmp, file)
  else: removeFile(tmp)

proc spellCmd*(args: seq[string]): int =
  ## `retrokit spell [LANG...] [--out:DIR]`.
  var dir = "dict"
  var want: seq[string]
  for a in args:
    if a.startsWith("--out:"): dir = a[6 .. ^1]
    elif a.startsWith("-"):
      echo "retrokit: spell has no option ", a
      return 2
    else: want.add a.replace('-', '_')
  if want.len == 0:
    echo "Dictionaries for retroui/spell, put in the folder dict beside your app:"
    var line = " "
    for f in spellFiles:
      if line.len + f.lang.len > 74: (echo line; line = " ")
      line.add " " & f.lang
    echo line
    echo "retrokit spell en ar"
    return 0
  createDir(dir)
  let notes = dir / "README.txt"
  var said = if fileExists(notes): readFile(notes)
             else: "Spelling dictionaries, each under its own free licence -- its first lines say which;\n" &
                   "hand that out with the app.\n\n"
  for w in want:
    var at = -1
    for i, f in spellFiles:
      if cmpIgnoreCase(f.lang, w) == 0 or cmpIgnoreCase(f.file, w) == 0: at = i
    if at < 0:
      echo "retrokit: no dictionary for \"", w, "\" (`retrokit spell` lists them)"
      return 1
    let f = spellFiles[at]
    for ext in [".aff", ".dic"]:
      if not got(f.url & ext, dir / f.file & ext):
        echo "retrokit: ", f.url, ext, " could not be fetched"
        return 1
    let size = getFileSize(dir / f.file & ".aff") + getFileSize(dir / f.file & ".dic")
    echo dir / f.file, ": ", size div 1024, " KB"
    if f.url notin said: said.add f.file & "  " & f.url & "\n"
  writeFile(notes, said)
  0

when isMainModule: quit spellCmd(commandLineParams())
