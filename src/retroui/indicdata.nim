## What each letter of the scripts of India, of Khmer and of Myanmar is in its syllable, and where a
## vowel sign goes: made by tools/genindic.py from the Unicode Character Database, for
## `retroui/otshape`. Two letters a character: its kind (C a consonant, a Ra, V a vowel, M a vowel
## sign, H the virama, N a nukta, S a bindu, A an accent...), its place (a the start .. o the end).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

const
  indicRanges* = [(0x0900, 0x0D7F), (0x1000, 0x109F), (0x1780, 0x17FF), (0x1CD0, 0x1CFF), (0xA8E0, 0xA8FF), (0xA9E0, 0xA9FF), (0xAA60, 0xAA7F)]
    ## The characters told of, first and last of each part.
  indicTable* =
    "SnSnSnSnVeVeVeVeVeVeVeVeVeVeVeVeVeVeVeVeVeCeCeCeCeCeCeCeCeCeCeCe" &
    "CeCeCeCeCeCeCeCeCeCeCeCeCeCeCeCeaeCeCeCeCeCeCeCeCeCeMjMjNosnMjMc" &
    "MjMjMjMjMjMjMjMjMjMjMjMjMjHoMcMj.oAnAnSnSnMjMjMjCeCeCeCeCeCeCeCe" &
    "VeVeMjMj.o.oPePePePePePePePePePe.o.oVeVeVeVeVeVeCeCeCeCeCeCeCeCe" &
    "PeSnSnSn.oVeVeVeVeVeVeVeVe.o.oVeVe.o.oVeVeCeCeCeCeCeCeCeCeCeCeCe" &
    "CeCeCeCeCeCeCeCeCe.oCeCeCeCeCeCeae.oCe.o.o.oCeCeCeCe.o.oNosnMmMc" &
    "MmMjMjMjMj.o.oMcMc.o.oMmMmHoCe.o.o.o.o.o.o.o.oMm.o.o.o.oCeCe.oCe" &
    "VeVeMjMj.o.oPePePePePePePePePePeaeCe.o.o.o.o.o.o.o.o.o.oPe.oSn.o" &
    ".oSnSnSn.oVeVeVeVeVeVe.o.o.o.oVeVe.o.oVeVeCeCeCeCeCeCeCeCeCeCeCe" &
    "CeCeCeCeCeCeCeCeCe.oCeCeCeCeCeCeae.oCeCe.oCeCe.oCeCe.o.oNo.oMmMc" &
    "mmMmMm.o.o.o.oMmMm.o.oMmMmHo.o.o.oMi.o.o.o.o.o.o.oCeCeCeCe.oCe.o" &
    ".o.o.o.o.o.oPePePePePePePePePePeSnSnCeCe.oce.o.o.o.o.o.o.o.o.o.o" &
    ".oSnSnSn.oVeVeVeVeVeVeVeVeVe.oVeVeVe.oVeVeCeCeCeCeCeCeCeCeCeCeCe" &
    "CeCeCeCeCeCeCeCeCe.oCeCeCeCeCeCeae.oCeCe.oCeCeCeCeCe.o.oNosnMmMc" &
    "MmMmMmMmMmMj.oMjMjMm.oMmMmHo.o.o.o.o.o.o.o.o.o.o.o.o.o.o.o.o.o.o" &
    "VeVeMmMm.o.oPePePePePePePePePePe.o.o.o.o.o.o.o.o.oCeAnNoAnNoNoNo" &
    ".oShSnSn.oVeVeVeVeVeVeVeVe.o.oVeVe.o.oVeVeCeCeCeCeCeCeCeCeCeCeCe" &
    "CeCeCeCeCeCeCeCeCe.oCeCeCeCeCeCeae.oCeCe.oCeCeCeCeCe.o.oNosnMmMf" &
    "MmMjMjMjMj.o.oMcMf.o.oMmMmHo.o.o.o.o.oMfMfNoMfMm.o.o.o.oCeCe.oCe" &
    "VeVeMjMj.o.oPePePePePePePePePePe.oCe.o.o.o.o.o.o.o.o.o.o.o.o.o.o" &
    ".o.oSn.o.oVeVeVeVeVeVe.o.o.oVeVeVe.oVeVeVeCe.o.o.oCeCe.oCe.oCeCe" &
    ".o.o.oCeCe.o.o.oCeCeCe.o.o.oCeCeaeCeCeCeCeCeCeCeCeCe.o.o.o.oMmMm" &
    "MjMmMm.o.o.oMcMcMc.oMmMmMmHo.o.o.o.o.o.o.o.o.oMm.o.o.o.o.o.o.o.o" &
    ".o.o.o.o.o.oPePePePePePePePePePe.o.o.o.o.o.o.o.o.o.o.o.o.o.o.o.o" &
    "SnSnSnSnSnVeVeVeVeVeVeVeVe.oVeVeVe.oVeVeVeCeCeCeCeCeCeCeCeCeCeCe" &
    "CeCeCeCeCeCeCeCeCe.oCeCeCeCeCeCeaeCeCeCeCeCeCeCeCeCe.o.oNosnMhMh" &
    "MhMhMhMjMj.oMhMhMh.oMhMhMhHo.o.o.o.o.o.o.oMhMh.oCeCeCe.o.oCe.o.o" &
    "VeVeMhMh.o.oPePePePePePePePePePe.o.o.o.o.o.o.o.o.o.o.o.o.o.o.o.o" &
    "PeSnSnSn.oVeVeVeVeVeVeVeVe.oVeVeVe.oVeVeVeCeCeCeCeCeCeCeCeCeCeCe" &
    "CeCeCeCeCeCeCeCeCe.oCeCeCeCeCeCeaeCeCeCe.oCeCeCeCeCe.o.oNosnMhMh" &
    "MhMhMhMjMj.oMhMjMj.oMjMjMhHo.o.o.o.o.o.o.oMjMj.o.o.o.o.o.oCeCe.o" &
    "VeVeMhMh.o.oPePePePePePePePePePe.oKeKeSn.o.o.o.o.o.o.o.o.o.o.o.o" &
    "SnSnSnSnPeVeVeVeVeVeVeVeVe.oVeVeVe.oVeVeVeCeCeCeCeCeCeCeCeCeCeCe" &
    "CeCeCeCeCeCeCeCeCeCeCeCeCeCeCeCeaeCeCeCeCeCeCeCeCeCeCeMjMjsnMmMm" &
    "MmMmMmMmMm.oMcMcMc.oMmMmMmHoRo.o.o.o.o.oCeCeCeMm.o.o.o.o.o.o.oVe" &
    "VeVeMmMm.o.oPePePePePePePePePePe.o.o.o.o.o.o.o.o.o.oCeCeCeCeCeCe" &
    "CeCeCeCeaeCeCeCeCeCeCeCeCeCeCeCeCeCeCeCeCeCeCeCeCeCeCeaeCeCeCeCe" &
    "CeVeVeVeVeVeVeVeVeVeVe>o>o^o^ovovo<oAn^o^o^oAndoSnHozojoeowohoCe" &
    "PePePePePePePePePePe.oPe.o.oCe.oCeCeVeVeVeVe>o>ovovoaeCeCeCejojo" &
    "loCe>ototoCeCe>o>otototototoCeCeCe^o^o^o^oCeCeCeCeCeCeCeCeCeCeCe" &
    "CeCewo>o<o^o^oSnSnSnSnSnSnSnCeSnPePePePePePePePePePeSnSnSn^o.o.o" &
    "CeCeCeCeCeCeCeCeCeCeCeCeCeCeCeCeCeCeCeCeCeCeCeCeCeCeaeCeCeCeCeCe" &
    "CeCeCeVeVeVeVeVeVeVeVeVeVeVeVeVeVeVeVeVe.o.o>o^o^o^o^ovovovo^o>o" &
    ">o<o<o<o>o>oxoyoyoboboxoboxoxoxoxoxoHoyo.o.o.o.o.oPe.o.osnyo.o.o" &
    "PePePePePePePePePePe.o.o.o.o.o.o.o.o.o.o.o.o.o.o.o.o.o.o.o.o.o.o" &
    "AnAnAn.oAnAnAnAnAnAnAnAnAnAnAnAnAnAnAnAnAnAnAnAnAnsnsnsnsnAnsnsn" &
    "snsnCeCeAnCeCeAnAnAnPe.o.o.o.o.o" &
    "AnAnAnAnAnAnAnAnAnAnAnAnAnAnAnAnAnAnsnsnsnsnsnsn.o.o.o.o.o.oVeMj" &
    "CeCeCeCeCe^o.oCeCeCeCeCeCeCeCeCePePePePePePePePePePeCeCeCeCeCe.o" &
    "CeCeCeCeCeCeCeCeCeCeCeCeCeCeCeCe.oCeCeCePePePe.o.o.oCetoNoNoCeCe"
    ## Their kinds and places, the parts one after the other.

  useRanges* = [
    (0x0D80, 0x0DFF, "Sinh"), (0x0F00, 0x0FFF, "Tibt"), (0x1700, 0x171F, "Tglg"), (0x1720, 0x173F, "Hano"),
    (0x1740, 0x175F, "Buhd"), (0x1760, 0x177F, "Tagb"), (0x1900, 0x194F, "Limb"), (0x1A00, 0x1A1F, "Bugi"),
    (0x1A20, 0x1AAF, "Lana"), (0x1B00, 0x1B7F, "Bali"), (0x1B80, 0x1BBF, "Sund"), (0x1BC0, 0x1BFF, "Batk"),
    (0x1C00, 0x1C4F, "Lepc"), (0x1CC0, 0x1CCF, "Sund"), (0xA800, 0xA82F, "Sylo"), (0xA880, 0xA8DF, "Saur"),
    (0xA900, 0xA92F, "Kali"), (0xA930, 0xA95F, "Rjng"), (0xA980, 0xA9DF, "Java"), (0xAA00, 0xAA5F, "Cham"),
    (0xAA80, 0xAADF, "Tavt"), (0xAAE0, 0xAAFF, "Mtei"), (0xABC0, 0xABFF, "Mtei"), (0x11100, 0x1114F, "Cakm")]
    ## (0.99.54) The scripts shaped as the Universal Shaping Engine does: their characters, their names.
  useTable* =
    ".-)).BBBBBBBBBBBBBBBBBB...BBBBBBBBBBBBBBBBBBBBBBBB.BBBBBBBBB.B.." &
    "BBBBBBB...h....>>>^^v.v.><<<<<<>......BBBBBBBBBB..>>............" &
    "........................vv......BBBBBBBBBBBBBBBBBBBB.5.5.a....><" &
    "BBBBBBBB.BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB....av^^v^^^^vvvv-B" &
    "v^--v.--BBBBBSSSSSSSSSSS.SSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSS..." &
    "......5........................................................." &
    "BBBBBBBBBBBBBBBBBB^vv>.........B" &
    "BBBBBBBBBBBBBBBBBB^v>..........." &
    "BBBBBBBBBBBBBBBBBB^v............" &
    "BBBBBBBBBBBBB.BBB.^v............" &
    "BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB.^^v>>^^^^SSS....33_3333332-5...." &
    "......BBBBBBBBBB" &
    "BBBBBBBBBBBBBBBBBBBBBBB^^<>^...." &
    "BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBpwS11.SSSS." &
    "k>^>>^^^^vv^v><<<<<^------^44..5BBBBBBBBBB......BBBBBBBBBB......" &
    "................" &
    "---1)BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBa>^^vvvv^^<<" &
    "<<^^HBBBBBBBB...BBBBBBBBBB.................777777777............" &
    "-1)BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBSSS^v<>^^>ISSBBBBBBBBBBBBBBBBBB" &
    "BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBa>^^>>>^>^11xx............" &
    "BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBSS><<<>>v1111111((4b........" &
    "BBBBBBBBBB...BBB" &
    "................" &
    "BB^BBBHBBBB-BBBBBBBBBBBBBBBBBBBBBBB>>v^>....v..." &
    "))BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBr>>>>>>>>>>>" &
    ">>>>H-..........BBBBBBBBBB......" &
    "BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB^^^^^___.." &
    "BBBBBBBBBBBBBBBBBBBBBBBvvv^vvvv1113>............" &
    "--1)BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBa>>^^vv<<^wrw" &
    "H...............BBBBBBBBBB......" &
    "BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB-^^^v^<<^vrpmw........." &
    "BBB1BBBBBBBB13..BBBBBBBBBB......" &
    "BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB^B^^vBB^^BBBBB^-" &
    "B-B............................." &
    "BBBBBBBBBBB<v^<>.....)I........." &
    "BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB>>^>>v>>.)v..BBBBBBBBBB......" &
    "---BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBvvv^^<v^^v^^Ia.BBBBBBBBBB" &
    "....B>>B........"
    ## What each is in its syllable (`otuse` has the letters), the ranges one after the other.
