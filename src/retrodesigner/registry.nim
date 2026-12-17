## Retro Designer's registry: every control, its parameters and a call that
## draws it; the layout templates' begin and end; the enums' values, the
## string constants; the Widget Box (the guide's examples).
##
## MADE BY tools/gendesigner.py -- DO NOT EDIT: run it again instead.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/tables
import retroui
{.push warning[UnusedImport]: off.}   # (a module whose calls were all left out)
import retroui/[textwidgets, richedit, qrcode, pdfview, tilemap, gltf, capture, mediasession, forcegraph, barcode, scanner, device, feed, picture, game, lottie, shelves, ninepatch, speedlog]
{.pop.}
import values

{.push warning[Deprecated]: off, warning[UnusedImport]: off, hint[XDeclaredButNotUsed]: off.}

type
  ParamKind* = enum
    kNone = "", kStr = "str", kInt = "int", kFloat = "float", kBool = "bool",
    kStrs = "strs", kInts = "ints", kFloats = "floats", kColor = "color", kRect = "rect",
    kEnum = "enum", kSet = "set", kVStr = "vstr", kVInt = "vint", kVFloat = "vfloat",
    kVBool = "vbool", kVStrs = "vstrs", kVInts = "vints"
  Param* = object
    name*, typ*, default*: string   ## its type and default as the source has them
    kind*: ParamKind                ## how the designer gives it (kNone: it cannot)
  Overload* = object
    params*: seq[Param]
    returns*: string
    call*: proc (a: var Args): Value {.nimcall.}   ## nil: the designer cannot call it
  Control* = object
    name*, module*, doc*: string
    overloads*: seq[Overload]
  Block* = object
    ## A template with a body (row, group, tabs, menu...): `run` uses the
    ## template itself, its body (or bodies: a split's two sides) the
    ## designer's own drawing of what the file has there.
    name*, module*, doc*: string
    params*: seq[Param]
    bodies*: int
    run*: proc (a: var Args; bodies: seq[proc () {.closure.}]) {.nimcall.}
  Example* = object
    ## One of the guide's examples: what the Widget Box offers.
    name*, title*, about*, part*: string
    w*, h*: int
    code*, decls*: string           ## what it inserts: the controls, and the variables
    imports*: seq[string]           ## the modules it needs besides `retroui`

var
  controls*: Table[string, Control]
  blocks*: Table[string, seq[Block]]
  enumValues*: Table[string, seq[string]]  ## an enum's values, by the enum's name
  stringConsts*: Table[string, string]     ## pxOpen, nfSave...: their text
  intConsts*: Table[string, int]
  widgetBox*: seq[Example]


# ---- enums ----

type FileMode = retroui.FileMode   # (not the system's own)
proc enum_AccessRole(name: string; d: AccessRole): AccessRole =
  case name
  of "arWindow": AccessRole.arWindow
  of "arPane": AccessRole.arPane
  of "arGroup": AccessRole.arGroup
  of "arLabel": AccessRole.arLabel
  of "arButton": AccessRole.arButton
  of "arToggleButton": AccessRole.arToggleButton
  of "arCheckBox": AccessRole.arCheckBox
  of "arRadioButton": AccessRole.arRadioButton
  of "arTextField": AccessRole.arTextField
  of "arTextArea": AccessRole.arTextArea
  of "arPasswordField": AccessRole.arPasswordField
  of "arComboBox": AccessRole.arComboBox
  of "arList": AccessRole.arList
  of "arListItem": AccessRole.arListItem
  of "arSlider": AccessRole.arSlider
  of "arSpinButton": AccessRole.arSpinButton
  of "arProgressBar": AccessRole.arProgressBar
  of "arScrollBar": AccessRole.arScrollBar
  of "arMenuBar": AccessRole.arMenuBar
  of "arMenu": AccessRole.arMenu
  of "arMenuItem": AccessRole.arMenuItem
  of "arToolBar": AccessRole.arToolBar
  of "arStatusBar": AccessRole.arStatusBar
  of "arTabList": AccessRole.arTabList
  of "arTab": AccessRole.arTab
  of "arTree": AccessRole.arTree
  of "arTreeItem": AccessRole.arTreeItem
  of "arTable": AccessRole.arTable
  of "arRow": AccessRole.arRow
  of "arCell": AccessRole.arCell
  of "arColumnHeader": AccessRole.arColumnHeader
  of "arDialog": AccessRole.arDialog
  of "arLink": AccessRole.arLink
  of "arImage": AccessRole.arImage
  of "arHeading": AccessRole.arHeading
  of "arSeparator": AccessRole.arSeparator
  of "arToolTip": AccessRole.arToolTip
  of "arAlert": AccessRole.arAlert
  else: d
proc set_AccessRole(names: seq[string]; d: set[AccessRole]): set[AccessRole] =
  if names.len == 0: return d
  for n in names: result.incl enum_AccessRole(n, AccessRole.low)

proc enum_Align(name: string; d: Align): Align =
  case name
  of "alLeft": Align.alLeft
  of "alCenter": Align.alCenter
  of "alRight": Align.alRight
  else: d
proc set_Align(names: seq[string]; d: set[Align]): set[Align] =
  if names.len == 0: return d
  for n in names: result.incl enum_Align(n, Align.low)

proc enum_BannerKind(name: string; d: BannerKind): BannerKind =
  case name
  of "bkInfo": BannerKind.bkInfo
  of "bkSuccess": BannerKind.bkSuccess
  of "bkWarning": BannerKind.bkWarning
  of "bkError": BannerKind.bkError
  else: d
proc set_BannerKind(names: seq[string]; d: set[BannerKind]): set[BannerKind] =
  if names.len == 0: return d
  for n in names: result.incl enum_BannerKind(n, BannerKind.low)

proc enum_BarcodeKind(name: string; d: BarcodeKind): BarcodeKind =
  case name
  of "bcEan13": BarcodeKind.bcEan13
  of "bcUpcA": BarcodeKind.bcUpcA
  of "bcEan8": BarcodeKind.bcEan8
  of "bcCode128": BarcodeKind.bcCode128
  of "bcCode39": BarcodeKind.bcCode39
  else: d
proc set_BarcodeKind(names: seq[string]; d: set[BarcodeKind]): set[BarcodeKind] =
  if names.len == 0: return d
  for n in names: result.incl enum_BarcodeKind(n, BarcodeKind.low)

proc enum_BigTone(name: string; d: BigTone): BigTone =
  case name
  of "btGray": BigTone.btGray
  of "btGreen": BigTone.btGreen
  of "btRed": BigTone.btRed
  of "btBlue": BigTone.btBlue
  else: d
proc set_BigTone(names: seq[string]; d: set[BigTone]): set[BigTone] =
  if names.len == 0: return d
  for n in names: result.incl enum_BigTone(n, BigTone.low)

proc enum_BubbleKind(name: string; d: BubbleKind): BubbleKind =
  case name
  of "bkTheirs": BubbleKind.bkTheirs
  of "bkMine": BubbleKind.bkMine
  of "bkMineText": BubbleKind.bkMineText
  else: d
proc set_BubbleKind(names: seq[string]; d: set[BubbleKind]): set[BubbleKind] =
  if names.len == 0: return d
  for n in names: result.incl enum_BubbleKind(n, BubbleKind.low)

proc enum_ButtonLook(name: string; d: ButtonLook): ButtonLook =
  case name
  of "blDefault": ButtonLook.blDefault
  of "blIconOnly": ButtonLook.blIconOnly
  of "blTextOnly": ButtonLook.blTextOnly
  of "blTextBelow": ButtonLook.blTextBelow
  of "blTextBeside": ButtonLook.blTextBeside
  else: d
proc set_ButtonLook(names: seq[string]; d: set[ButtonLook]): set[ButtonLook] =
  if names.len == 0: return d
  for n in names: result.incl enum_ButtonLook(n, ButtonLook.low)

proc enum_CameraFacing(name: string; d: CameraFacing): CameraFacing =
  case name
  of "cfAny": CameraFacing.cfAny
  of "cfBack": CameraFacing.cfBack
  of "cfFront": CameraFacing.cfFront
  of "cfExternal": CameraFacing.cfExternal
  else: d
proc set_CameraFacing(names: seq[string]; d: set[CameraFacing]): set[CameraFacing] =
  if names.len == 0: return d
  for n in names: result.incl enum_CameraFacing(n, CameraFacing.low)

proc enum_CameraFlash(name: string; d: CameraFlash): CameraFlash =
  case name
  of "cflOff": CameraFlash.cflOff
  of "cflAuto": CameraFlash.cflAuto
  of "cflOn": CameraFlash.cflOn
  of "cflTorch": CameraFlash.cflTorch
  else: d
proc set_CameraFlash(names: seq[string]; d: set[CameraFlash]): set[CameraFlash] =
  if names.len == 0: return d
  for n in names: result.incl enum_CameraFlash(n, CameraFlash.low)

proc enum_CellKind(name: string; d: CellKind): CellKind =
  case name
  of "ckText": CellKind.ckText
  of "ckNumber": CellKind.ckNumber
  of "ckCheck": CellKind.ckCheck
  of "ckColor": CellKind.ckColor
  of "ckProgress": CellKind.ckProgress
  of "ckChoice": CellKind.ckChoice
  of "ckButton": CellKind.ckButton
  of "ckLink": CellKind.ckLink
  of "ckIcon": CellKind.ckIcon
  of "ckCustom": CellKind.ckCustom
  else: d
proc set_CellKind(names: seq[string]; d: set[CellKind]): set[CellKind] =
  if names.len == 0: return d
  for n in names: result.incl enum_CellKind(n, CellKind.low)

proc enum_ChartKind(name: string; d: ChartKind): ChartKind =
  case name
  of "chBar": ChartKind.chBar
  of "chBarH": ChartKind.chBarH
  of "chStacked": ChartKind.chStacked
  of "chStacked100": ChartKind.chStacked100
  of "chLine": ChartKind.chLine
  of "chArea": ChartKind.chArea
  of "chStackedArea": ChartKind.chStackedArea
  of "chCombo": ChartKind.chCombo
  of "chPie": ChartKind.chPie
  of "chDonut": ChartKind.chDonut
  of "chScatter": ChartKind.chScatter
  of "chBubble": ChartKind.chBubble
  of "chWaterfall": ChartKind.chWaterfall
  of "chFunnel": ChartKind.chFunnel
  of "chGauge": ChartKind.chGauge
  of "chCandle": ChartKind.chCandle
  of "chHistogram": ChartKind.chHistogram
  of "chHeatmap": ChartKind.chHeatmap
  of "chRadar": ChartKind.chRadar
  of "chTreemap": ChartKind.chTreemap
  of "chBullet": ChartKind.chBullet
  else: d
proc set_ChartKind(names: seq[string]; d: set[ChartKind]): set[ChartKind] =
  if names.len == 0: return d
  for n in names: result.incl enum_ChartKind(n, ChartKind.low)

proc enum_Dir(name: string; d: Dir): Dir =
  case name
  of "dUp": Dir.dUp
  of "dDown": Dir.dDown
  of "dLeft": Dir.dLeft
  of "dRight": Dir.dRight
  else: d
proc set_Dir(names: seq[string]; d: set[Dir]): set[Dir] =
  if names.len == 0: return d
  for n in names: result.incl enum_Dir(n, Dir.low)

proc enum_Elevation(name: string; d: Elevation): Elevation =
  case name
  of "elControl": Elevation.elControl
  of "elCard": Elevation.elCard
  of "elFloat": Elevation.elFloat
  else: d
proc set_Elevation(names: seq[string]; d: set[Elevation]): set[Elevation] =
  if names.len == 0: return d
  for n in names: result.incl enum_Elevation(n, Elevation.low)

proc enum_FileGroups(name: string; d: FileGroups): FileGroups =
  case name
  of "grNone": FileGroups.grNone
  of "grKind": FileGroups.grKind
  of "grDate": FileGroups.grDate
  of "grSize": FileGroups.grSize
  of "grTag": FileGroups.grTag
  else: d
proc set_FileGroups(names: seq[string]; d: set[FileGroups]): set[FileGroups] =
  if names.len == 0: return d
  for n in names: result.incl enum_FileGroups(n, FileGroups.low)

proc enum_FileMode(name: string; d: FileMode): FileMode =
  case name
  of "fmOpen": FileMode.fmOpen
  of "fmSave": FileMode.fmSave
  of "fmFolder": FileMode.fmFolder
  else: d
proc set_FileMode(names: seq[string]; d: set[FileMode]): set[FileMode] =
  if names.len == 0: return d
  for n in names: result.incl enum_FileMode(n, FileMode.low)

proc enum_FileTag(name: string; d: FileTag): FileTag =
  case name
  of "ftRed": FileTag.ftRed
  of "ftOrange": FileTag.ftOrange
  of "ftYellow": FileTag.ftYellow
  of "ftGreen": FileTag.ftGreen
  of "ftBlue": FileTag.ftBlue
  of "ftPurple": FileTag.ftPurple
  of "ftGray": FileTag.ftGray
  else: d
proc set_FileTag(names: seq[string]; d: set[FileTag]): set[FileTag] =
  if names.len == 0: return d
  for n in names: result.incl enum_FileTag(n, FileTag.low)

proc enum_FileView(name: string; d: FileView): FileView =
  case name
  of "fvDetails": FileView.fvDetails
  of "fvIcons": FileView.fvIcons
  of "fvTiles": FileView.fvTiles
  of "fvSmallIcons": FileView.fvSmallIcons
  of "fvColumns": FileView.fvColumns
  of "fvList": FileView.fvList
  else: d
proc set_FileView(names: seq[string]; d: set[FileView]): set[FileView] =
  if names.len == 0: return d
  for n in names: result.incl enum_FileView(n, FileView.low)

proc enum_GlassShow(name: string; d: GlassShow): GlassShow =
  case name
  of "gsClear": GlassShow.gsClear
  of "gsFrosted": GlassShow.gsFrosted
  of "gsSolid": GlassShow.gsSolid
  of "gsTint": GlassShow.gsTint
  else: d
proc set_GlassShow(names: seq[string]; d: set[GlassShow]): set[GlassShow] =
  if names.len == 0: return d
  for n in names: result.incl enum_GlassShow(n, GlassShow.low)

proc enum_GroupLook(name: string; d: GroupLook): GroupLook =
  case name
  of "glEtched": GroupLook.glEtched
  of "glCaption": GroupLook.glCaption
  else: d
proc set_GroupLook(names: seq[string]; d: set[GroupLook]): set[GroupLook] =
  if names.len == 0: return d
  for n in names: result.incl enum_GroupLook(n, GroupLook.low)

proc enum_HeaderSide(name: string; d: HeaderSide): HeaderSide =
  case name
  of "hsLeft": HeaderSide.hsLeft
  of "hsCenter": HeaderSide.hsCenter
  of "hsRight": HeaderSide.hsRight
  else: d
proc set_HeaderSide(names: seq[string]; d: set[HeaderSide]): set[HeaderSide] =
  if names.len == 0: return d
  for n in names: result.incl enum_HeaderSide(n, HeaderSide.low)

proc enum_KeyCode(name: string; d: KeyCode): KeyCode =
  case name
  of "KeyNone": KeyCode.KeyNone
  of "KeyA": KeyCode.KeyA
  of "KeyB": KeyCode.KeyB
  of "KeyC": KeyCode.KeyC
  of "KeyD": KeyCode.KeyD
  of "KeyE": KeyCode.KeyE
  of "KeyF": KeyCode.KeyF
  of "KeyG": KeyCode.KeyG
  of "KeyH": KeyCode.KeyH
  of "KeyI": KeyCode.KeyI
  of "KeyJ": KeyCode.KeyJ
  of "KeyK": KeyCode.KeyK
  of "KeyL": KeyCode.KeyL
  of "KeyM": KeyCode.KeyM
  of "KeyN": KeyCode.KeyN
  of "KeyO": KeyCode.KeyO
  of "KeyP": KeyCode.KeyP
  of "KeyQ": KeyCode.KeyQ
  of "KeyR": KeyCode.KeyR
  of "KeyS": KeyCode.KeyS
  of "KeyT": KeyCode.KeyT
  of "KeyU": KeyCode.KeyU
  of "KeyV": KeyCode.KeyV
  of "KeyW": KeyCode.KeyW
  of "KeyX": KeyCode.KeyX
  of "KeyY": KeyCode.KeyY
  of "KeyZ": KeyCode.KeyZ
  of "Key0": KeyCode.Key0
  of "Key1": KeyCode.Key1
  of "Key2": KeyCode.Key2
  of "Key3": KeyCode.Key3
  of "Key4": KeyCode.Key4
  of "Key5": KeyCode.Key5
  of "Key6": KeyCode.Key6
  of "Key7": KeyCode.Key7
  of "Key8": KeyCode.Key8
  of "Key9": KeyCode.Key9
  of "KeyF1": KeyCode.KeyF1
  of "KeyF2": KeyCode.KeyF2
  of "KeyF3": KeyCode.KeyF3
  of "KeyF4": KeyCode.KeyF4
  of "KeyF5": KeyCode.KeyF5
  of "KeyF6": KeyCode.KeyF6
  of "KeyF7": KeyCode.KeyF7
  of "KeyF8": KeyCode.KeyF8
  of "KeyF9": KeyCode.KeyF9
  of "KeyF10": KeyCode.KeyF10
  of "KeyF11": KeyCode.KeyF11
  of "KeyF12": KeyCode.KeyF12
  of "KeyEnter": KeyCode.KeyEnter
  of "KeySpace": KeyCode.KeySpace
  of "KeyEsc": KeyCode.KeyEsc
  of "KeyTab": KeyCode.KeyTab
  of "KeyBackspace": KeyCode.KeyBackspace
  of "KeyDelete": KeyCode.KeyDelete
  of "KeyInsert": KeyCode.KeyInsert
  of "KeyLeft": KeyCode.KeyLeft
  of "KeyRight": KeyCode.KeyRight
  of "KeyUp": KeyCode.KeyUp
  of "KeyDown": KeyCode.KeyDown
  of "KeyPageUp": KeyCode.KeyPageUp
  of "KeyPageDown": KeyCode.KeyPageDown
  of "KeyHome": KeyCode.KeyHome
  of "KeyEnd": KeyCode.KeyEnd
  of "KeyCapslock": KeyCode.KeyCapslock
  of "KeyComma": KeyCode.KeyComma
  of "KeyPeriod": KeyCode.KeyPeriod
  of "KeySlash": KeyCode.KeySlash
  of "KeyMinus": KeyCode.KeyMinus
  of "KeyEqual": KeyCode.KeyEqual
  of "KeyPlus": KeyCode.KeyPlus
  of "KeyLeftBracket": KeyCode.KeyLeftBracket
  of "KeyRightBracket": KeyCode.KeyRightBracket
  of "KeySemicolon": KeyCode.KeySemicolon
  of "KeyQuote": KeyCode.KeyQuote
  of "KeyBackslash": KeyCode.KeyBackslash
  of "KeyBackquote": KeyCode.KeyBackquote
  of "KeyMenu": KeyCode.KeyMenu
  else: d
proc set_KeyCode(names: seq[string]; d: set[KeyCode]): set[KeyCode] =
  if names.len == 0: return d
  for n in names: result.incl enum_KeyCode(n, KeyCode.low)

proc enum_MediaKey(name: string; d: MediaKey): MediaKey =
  case name
  of "mkPlay": MediaKey.mkPlay
  of "mkPause": MediaKey.mkPause
  of "mkPlayPause": MediaKey.mkPlayPause
  of "mkStop": MediaKey.mkStop
  of "mkNext": MediaKey.mkNext
  of "mkPrevious": MediaKey.mkPrevious
  of "mkSeekTo": MediaKey.mkSeekTo
  of "mkSeekBy": MediaKey.mkSeekBy
  of "mkRaise": MediaKey.mkRaise
  else: d
proc set_MediaKey(names: seq[string]; d: set[MediaKey]): set[MediaKey] =
  if names.len == 0: return d
  for n in names: result.incl enum_MediaKey(n, MediaKey.low)

proc enum_Modifier(name: string; d: Modifier): Modifier =
  case name
  of "ShiftPressed": Modifier.ShiftPressed
  of "CtrlPressed": Modifier.CtrlPressed
  of "AltPressed": Modifier.AltPressed
  of "GuiPressed": Modifier.GuiPressed
  else: d
proc set_Modifier(names: seq[string]; d: set[Modifier]): set[Modifier] =
  if names.len == 0: return d
  for n in names: result.incl enum_Modifier(n, Modifier.low)

proc enum_MotionKind(name: string; d: MotionKind): MotionKind =
  case name
  of "mkPress": MotionKind.mkPress
  of "mkState": MotionKind.mkState
  of "mkPopover": MotionKind.mkPopover
  of "mkPage": MotionKind.mkPage
  else: d
proc set_MotionKind(names: seq[string]; d: set[MotionKind]): set[MotionKind] =
  if names.len == 0: return d
  for n in names: result.incl enum_MotionKind(n, MotionKind.low)

proc enum_MsgIcon(name: string; d: MsgIcon): MsgIcon =
  case name
  of "miNone": MsgIcon.miNone
  of "miInfo": MsgIcon.miInfo
  of "miQuestion": MsgIcon.miQuestion
  of "miWarning": MsgIcon.miWarning
  of "miStop": MsgIcon.miStop
  else: d
proc set_MsgIcon(names: seq[string]; d: set[MsgIcon]): set[MsgIcon] =
  if names.len == 0: return d
  for n in names: result.incl enum_MsgIcon(n, MsgIcon.low)

proc enum_NavTransition(name: string; d: NavTransition): NavTransition =
  case name
  of "ptNone": NavTransition.ptNone
  of "ptFade": NavTransition.ptFade
  of "ptSlide": NavTransition.ptSlide
  else: d
proc set_NavTransition(names: seq[string]; d: set[NavTransition]): set[NavTransition] =
  if names.len == 0: return d
  for n in names: result.incl enum_NavTransition(n, NavTransition.low)

proc enum_NineEdge(name: string; d: NineEdge): NineEdge =
  case name
  of "neStretch": NineEdge.neStretch
  of "neTile": NineEdge.neTile
  else: d
proc set_NineEdge(names: seq[string]; d: set[NineEdge]): set[NineEdge] =
  if names.len == 0: return d
  for n in names: result.incl enum_NineEdge(n, NineEdge.low)

proc enum_PadButton(name: string; d: PadButton): PadButton =
  case name
  of "pbA": PadButton.pbA
  of "pbB": PadButton.pbB
  of "pbX": PadButton.pbX
  of "pbY": PadButton.pbY
  of "pbLeftBumper": PadButton.pbLeftBumper
  of "pbRightBumper": PadButton.pbRightBumper
  of "pbLeftTrigger": PadButton.pbLeftTrigger
  of "pbRightTrigger": PadButton.pbRightTrigger
  of "pbBack": PadButton.pbBack
  of "pbStart": PadButton.pbStart
  of "pbLeftStick": PadButton.pbLeftStick
  of "pbRightStick": PadButton.pbRightStick
  of "pbUp": PadButton.pbUp
  of "pbDown": PadButton.pbDown
  of "pbLeft": PadButton.pbLeft
  of "pbRight": PadButton.pbRight
  of "pbGuide": PadButton.pbGuide
  else: d
proc set_PadButton(names: seq[string]; d: set[PadButton]): set[PadButton] =
  if names.len == 0: return d
  for n in names: result.incl enum_PadButton(n, PadButton.low)

proc enum_PictureFit(name: string; d: PictureFit): PictureFit =
  case name
  of "pfCover": PictureFit.pfCover
  of "pfContain": PictureFit.pfContain
  of "pfTop": PictureFit.pfTop
  else: d
proc set_PictureFit(names: seq[string]; d: set[PictureFit]): set[PictureFit] =
  if names.len == 0: return d
  for n in names: result.incl enum_PictureFit(n, PictureFit.low)

proc enum_RangePreset(name: string; d: RangePreset): RangePreset =
  case name
  of "rpCustom": RangePreset.rpCustom
  of "rpToday": RangePreset.rpToday
  of "rpYesterday": RangePreset.rpYesterday
  of "rpThisWeek": RangePreset.rpThisWeek
  of "rpLastWeek": RangePreset.rpLastWeek
  of "rpThisMonth": RangePreset.rpThisMonth
  of "rpLastMonth": RangePreset.rpLastMonth
  of "rpThisQuarter": RangePreset.rpThisQuarter
  of "rpLastQuarter": RangePreset.rpLastQuarter
  of "rpThisYear": RangePreset.rpThisYear
  of "rpLastYear": RangePreset.rpLastYear
  of "rpLast7": RangePreset.rpLast7
  of "rpLast30": RangePreset.rpLast30
  of "rpLast90": RangePreset.rpLast90
  else: d
proc set_RangePreset(names: seq[string]; d: set[RangePreset]): set[RangePreset] =
  if names.len == 0: return d
  for n in names: result.incl enum_RangePreset(n, RangePreset.low)

proc enum_RiseFrom(name: string; d: RiseFrom): RiseFrom =
  case name
  of "rfBelow": RiseFrom.rfBelow
  of "rfRight": RiseFrom.rfRight
  of "rfOpen": RiseFrom.rfOpen
  else: d
proc set_RiseFrom(names: seq[string]; d: set[RiseFrom]): set[RiseFrom] =
  if names.len == 0: return d
  for n in names: result.incl enum_RiseFrom(n, RiseFrom.low)

proc enum_RoundKind(name: string; d: RoundKind): RoundKind =
  case name
  of "rkAdd": RoundKind.rkAdd
  of "rkRemove": RoundKind.rkRemove
  of "rkDetail": RoundKind.rkDetail
  of "rkInfo": RoundKind.rkInfo
  else: d
proc set_RoundKind(names: seq[string]; d: set[RoundKind]): set[RoundKind] =
  if names.len == 0: return d
  for n in names: result.incl enum_RoundKind(n, RoundKind.low)

proc enum_ShelfShape(name: string; d: ShelfShape): ShelfShape =
  case name
  of "ssPoster": ShelfShape.ssPoster
  of "ssWide": ShelfShape.ssWide
  of "ssSquare": ShelfShape.ssSquare
  else: d
proc set_ShelfShape(names: seq[string]; d: set[ShelfShape]): set[ShelfShape] =
  if names.len == 0: return d
  for n in names: result.incl enum_ShelfShape(n, ShelfShape.low)

proc enum_TabLook(name: string; d: TabLook): TabLook =
  case name
  of "tlDocument": TabLook.tlDocument
  of "tlPalette": TabLook.tlPalette
  else: d
proc set_TabLook(names: seq[string]; d: set[TabLook]): set[TabLook] =
  if names.len == 0: return d
  for n in names: result.incl enum_TabLook(n, TabLook.low)

proc enum_TableAccessory(name: string; d: TableAccessory): TableAccessory =
  case name
  of "taNone": TableAccessory.taNone
  of "taChevron": TableAccessory.taChevron
  of "taCheck": TableAccessory.taCheck
  of "taInfo": TableAccessory.taInfo
  else: d
proc set_TableAccessory(names: seq[string]; d: set[TableAccessory]): set[TableAccessory] =
  if names.len == 0: return d
  for n in names: result.incl enum_TableAccessory(n, TableAccessory.low)

proc enum_Texture(name: string; d: Texture): Texture =
  case name
  of "txLinen": Texture.txLinen
  of "txPaper": Texture.txPaper
  of "txFelt": Texture.txFelt
  of "txLeather": Texture.txLeather
  of "txPinstripe": Texture.txPinstripe
  else: d
proc set_Texture(names: seq[string]; d: set[Texture]): set[Texture] =
  if names.len == 0: return d
  for n in names: result.incl enum_Texture(n, Texture.low)

proc enum_UiSound(name: string; d: UiSound): UiSound =
  case name
  of "usClick": UiSound.usClick
  of "usNotify": UiSound.usNotify
  of "usSuccess": UiSound.usSuccess
  of "usWarning": UiSound.usWarning
  of "usError": UiSound.usError
  else: d
proc set_UiSound(names: seq[string]; d: set[UiSound]): set[UiSound] =
  if names.len == 0: return d
  for n in names: result.incl enum_UiSound(n, UiSound.low)

proc enum_Waveform(name: string; d: Waveform): Waveform =
  case name
  of "wSine": Waveform.wSine
  of "wSquare": Waveform.wSquare
  of "wTriangle": Waveform.wTriangle
  of "wSaw": Waveform.wSaw
  else: d
proc set_Waveform(names: seq[string]; d: set[Waveform]): set[Waveform] =
  if names.len == 0: return d
  for n in names: result.incl enum_Waveform(n, Waveform.low)

proc enum_WebPermission(name: string; d: WebPermission): WebPermission =
  case name
  of "wpCamera": WebPermission.wpCamera
  of "wpMicrophone": WebPermission.wpMicrophone
  of "wpLocation": WebPermission.wpLocation
  of "wpNotifications": WebPermission.wpNotifications
  else: d
proc set_WebPermission(names: seq[string]; d: set[WebPermission]): set[WebPermission] =
  if names.len == 0: return d
  for n in names: result.incl enum_WebPermission(n, WebPermission.low)

# ---- the calls ----

proc c0_goodColor(a: var Args): Value =
  toValue(goodColor())
proc c1_warnColor(a: var Args): Value =
  toValue(warnColor())
proc c2_badColor(a: var Args): Value =
  toValue(badColor())
proc c3_infoColor(a: var Args): Value =
  toValue(infoColor())
proc c4_goodBack(a: var Args): Value =
  toValue(goodBack())
proc c5_warnBack(a: var Args): Value =
  toValue(warnBack())
proc c6_badBack(a: var Args): Value =
  toValue(badBack())
proc c7_infoBack(a: var Args): Value =
  toValue(infoBack())
proc c8_accentColor(a: var Args): Value =
  toValue(accentColor())
proc c9_accentInk(a: var Args): Value =
  toValue(accentInk())
proc c10_accentTheme(a: var Args): Value =
  toValue(accentTheme())
proc c11_onMaterialNow(a: var Args): Value =
  toValue(onMaterialNow())
proc c12_flatVeil(a: var Args): Value =
  toValue(flatVeil(pressed = a.argBool(0, false), hot = a.argBool(1, false)))
proc c13_flatInk(a: var Args): Value =
  toValue(flatInk())
proc c14_contrastOf(a: var Args): Value =
  toValue(contrastOf(a = a.argColor(0, Color()), b = a.argColor(1, Color())))
proc c15_flatChosen(a: var Args): Value =
  toValue(flatChosen())
proc c16_readableAccent(a: var Args): Value =
  toValue(readableAccent(bg = a.argColor(0, Color()), ratio = a.argFloat(1, 4.5)))
proc c17_secondaryText(a: var Args): Value =
  toValue(secondaryText())
proc c18_goodInk(a: var Args): Value =
  toValue(goodInk())
proc c19_motionMs(a: var Args): Value =
  toValue(motionMs())
proc c20_motionFor(a: var Args): Value =
  toValue(motionFor(k = enum_MotionKind(a.argIdent(0), MotionKind.low), leaving = a.argBool(1, false)))
proc c21_lookGap(a: var Args): Value =
  toValue(lookGap())
proc c22_smoothShape(a: var Args): Value =
  toValue(smoothShape(r = a.argRect(0, Rect()), rad = a.argFloat(1, 0.0)))
proc c23_liftedFace(a: var Args): Value =
  liftedFace(r = a.argRect(0, Rect()), face = a.argColor(1, Color()), radius = a.argFloat(2, -1.0), sunk = a.argBool(3, false), pressed = a.argBool(4, false), shade = a.argBool(5, true), lift = a.argBool(6, true))
  Value()
proc c24_pictureEdge(a: var Args): Value =
  pictureEdge(r = a.argRect(0, Rect()), radius = a.argFloat(1, 0.0))
  Value()
proc c25_focusHalo(a: var Args): Value =
  focusHalo(r = a.argRect(0, Rect()), radius = a.argFloat(1, -1.0), ink = a.argColor(2, Color()), gap = a.argInt(3, -1))
  Value()
proc c26_fieldRadius(a: var Args): Value =
  toValue(fieldRadius(r = a.argRect(0, Rect())))
proc c27_textInset(a: var Args): Value =
  toValue(textInset(r = a.argRect(0, Rect())))
proc c28_capPad(a: var Args): Value =
  toValue(capPad(r = a.argRect(0, Rect())))
proc c29_elevation(a: var Args): Value =
  elevation(r = a.argRect(0, Rect()), radius = a.argFloat(1, 0.0), level = enum_Elevation(a.argIdent(2), Elevation.low), hollow = a.argBool(3, true), ink = a.argColor(4, Color()))
  Value()
proc c30_pressLight(a: var Args): Value =
  pressLight(r = a.argRect(0, Rect()), radius = a.argFloat(1, 0.0), onLight = a.argBool(2, true))
  Value()
proc c31_pressShape(a: var Args): Value =
  toValue(pressShape(r = a.argRect(0, Rect()), pressed = a.argBool(1, false)))
proc c32_rimLight(a: var Args): Value =
  rimLight(r = a.argRect(0, Rect()), radius = a.argFloat(1, 0.0))
  Value()
proc c33_tabularWidth(a: var Args): Value =
  toValue(tabularWidth(s = a.argStr(0, "")))
proc c34_drawTabular(a: var Args): Value =
  drawTabular(x = a.argInt(0, 0), y = a.argInt(1, 0), s = a.argStr(2, ""), c = a.argColor(3, Color()), align = enum_Align(a.argIdent(5), Align.alLeft))
  Value()
proc c35_glossOwnScheme(a: var Args): Value =
  toValue(glossOwnScheme())
proc c36_glossDarkFace(a: var Args): Value =
  toValue(glossDarkFace())
proc c37_frosted(a: var Args): Value =
  toValue(frosted())
proc c38_glassFx(a: var Args): Value =
  toValue(glassFx())
proc c39_glassParams(a: var Args): Value =
  toValue(glassParams())
proc c40_concentric(a: var Args): Value =
  toValue(concentric(outer = a.argFloat(0, 0.0), inset = a.argInt(1, 0), least = a.argFloat(2, 0.0)))
proc c41_glassRim(a: var Args): Value =
  glassRim(r = a.argRect(0, Rect()), radius = a.argFloat(1, 0.0))
  Value()
proc c42_glassRecipe(a: var Args): Value =
  toValue(glassRecipe())
proc c43_materialRadius(a: var Args): Value =
  toValue(materialRadius())
proc c44_glassMaterial(a: var Args): Value =
  glassMaterial(r = a.argRect(0, Rect()), radius = a.argFloat(1, -1.0), accent = a.argColor(2, Color()), show = enum_GlassShow(a.argIdent(3), GlassShow.gsFrosted), lift = a.argInt(4, -1), shows = a.argFloat(5, -1.0))
  Value()
proc c45_materialBehind(a: var Args): Value =
  materialBehind(mark = a.argInt(0, 0), r = a.argRect(1, Rect()), radius = a.argFloat(2, -1.0), accent = a.argColor(3, Color()), show = enum_GlassShow(a.argIdent(4), GlassShow.gsFrosted), lift = a.argInt(5, -1))
  Value()
proc c46_materialMuted(a: var Args): Value =
  toValue(materialMuted())
proc c47_materialLabel(a: var Args): Value =
  materialLabel(label = a.argStr(0, ""), value = a.argStr(1, ""), ink = a.argColor(2, Color()), apart = a.argBool(3, false))
  Value()
proc c48_materialValue(a: var Args): Value =
  materialValue(value = a.argStr(0, ""), unit = a.argStr(1, ""), size = a.argFloat(2, 3.2), ink = a.argColor(3, Color()))
  Value()
proc c49_glassSurface(a: var Args): Value =
  glassSurface(r = a.argRect(0, Rect()), radius = a.argFloat(1, 0.0), tint = a.argColor(2, Color()), lift = a.argInt(3, 4), clear = a.argBool(4, false), material = a.argBool(5, false))
  Value()
proc c50_glassKnob(a: var Args): Value =
  glassKnob(k = a.argRect(0, Rect()), down = a.argBool(1, false), enabled = a.argBool(2, true))
  Value()
proc c51_scrollEdge(a: var Args): Value =
  scrollEdge(r = a.argRect(0, Rect()), top = a.argBool(1, false))
  Value()
proc c52_frostedFace(a: var Args): Value =
  toValue(frostedFace(r = a.argRect(0, Rect()), back = a.argColor(1, Color()), corner = a.argFloat(2, 0.0)))
proc c53_pillRadius(a: var Args): Value =
  toValue(pillRadius(inMenu = a.argBool(0, false)))
proc c54_statusBarColor(a: var Args): Value =
  toValue(statusBarColor())
proc c55_checkSize(a: var Args): Value =
  toValue(checkSize())
proc c56_checkbox(a: var Args): Value =
  checkbox(b = a.argRect(0, Rect()), checked = a.argBool(1, false), down = a.argBool(2, false), enabled = a.argBool(3, false), hot = a.argBool(4, false), mixed = a.argBool(5, false), mark = a.argFloat(6, -1.0))
  Value()
proc c57_dropKey(a: var Args): Value =
  toValue(dropKey())
proc c58_tooltip(a: var Args): Value =
  tooltip(text = a.argStr(0, ""))
  Value()
proc c59_lineStart(a: var Args): Value =
  toValue(lineStart(r = a.argRect(0, Rect()), lineW = a.argInt(1, 0), rtlText = a.argBool(2, false)))
proc c60_marqueeText(a: var Args): Value =
  marqueeText(r = a.argRect(0, Rect()), s = a.argStr(1, ""), color = a.argColor(2, Color()), speed = a.argFloat(4, 30.0), pause = a.argInt(5, 1500), key = a.argStr(6, ""), fade = a.argInt(7, 0))
  Value()
proc c61_marquee(a: var Args): Value =
  marquee(s = a.argStr(0, ""), w = a.argInt(1, 0), color = a.argColor(2, Color()), bold = a.argBool(3, false), speed = a.argFloat(4, 30.0), fade = a.argInt(5, 0))
  Value()
proc c62_label(a: var Args): Value =
  label(s = a.argStr(0, ""), bold = a.argBool(1, false), color = a.argColor(2, Color()), enabled = a.argBool(3, true), literal = a.argBool(4, false))
  Value()
proc c63_label(a: var Args): Value =
  label(s = a.argStr(0, ""), size = a.argFloat(1, 0.0), bold = a.argBool(2, false), color = a.argColor(3, Color()), enabled = a.argBool(4, true))
  Value()
proc c64_ellipsizeMiddle(a: var Args): Value =
  toValue(ellipsizeMiddle(s = a.argStr(0, ""), maxW = a.argInt(1, 0)))
proc c65_ellipsizePath(a: var Args): Value =
  toValue(ellipsizePath(path = a.argStr(0, ""), maxW = a.argInt(1, 0)))
proc c66_paragraph(a: var Args): Value =
  paragraph(s = a.argStr(0, ""), w = a.argInt(1, 0), color = a.argColor(2, Color()))
  Value()
proc c67_separator(a: var Args): Value =
  separator()
  Value()
proc c69_canvas(a: var Args): Value =
  toValue(canvas(w = a.argInt(0, 0), h = a.argInt(1, 0)))
proc c70_paint(a: var Args): Value =
  toValue(paint(c = a.argColor(0, Color())))
proc c71_paint(a: var Args): Value =
  toValue(paint(top = a.argColor(0, Color()), foot = a.argColor(1, Color())))
proc c78_control(a: var Args): Value =
  toValue(control(id = Id(a.argInt(0, 0)), r = a.argRect(1, Rect()), role = enum_AccessRole(a.argIdent(2), AccessRole.arButton), label = a.argStr(3, ""), value = a.argStr(4, ""), enabled = a.argBool(5, true), focusable = a.argBool(6, true), checked = a.argBool(7, false), chosen = a.argBool(8, false)))
proc c79_button(a: var Args): Value =
  toValue(button(label = a.argStr(0, ""), isDefault = a.argBool(1, false), enabled = a.argBool(2, true), w = a.argInt(3, 0), accent = a.argBool(4, false), h = a.argInt(6, 0)))
proc c80_unfoldButton(a: var Args): Value =
  toValue(unfoldButton(label = a.argStr(0, ""), open = a.vbool(1), enabled = a.argBool(2, true)))
proc c81_glassButton(a: var Args): Value =
  toValue(glassButton(label = a.argStr(0, ""), prominent = a.argBool(1, false), clear = a.argBool(2, false), glyph = a.argStr(3, ""), w = a.argInt(4, 0), enabled = a.argBool(5, true)))
proc c82_buttonAt(a: var Args): Value =
  toValue(buttonAt(key = a.argStr(0, ""), r = a.argRect(1, Rect()), label = a.argStr(2, ""), enabled = a.argBool(4, true), down = a.argBool(5, false)))
proc c83_checkbox(a: var Args): Value =
  toValue(checkbox(label = a.argStr(0, ""), v = a.vbool(1), enabled = a.argBool(2, true)))
proc c86_radio(a: var Args): Value =
  toValue(radio(label = a.argStr(0, ""), v = a.vint(1), value = a.argInt(2, 0), enabled = a.argBool(3, true), boxed = a.argBool(4, false)))
proc c87_fadingEdges(a: var Args): Value =
  toValue(fadingEdges())
proc c88_scrollFade(a: var Args): Value =
  scrollFade(r = a.argRect(0, Rect()), y = a.argInt(1, 0), maxY = a.argInt(2, 0), under = a.argColor(3, Color()), top = a.argBool(4, true), bottom = a.argBool(5, true), depth = a.argInt(6, -1))
  Value()
proc c89_openPopupMenu(a: var Args): Value =
  openPopupMenu(key = a.argStr(0, ""), x = a.argInt(1, 0), y = a.argInt(2, 0))
  Value()
proc c90_menuItem(a: var Args): Value =
  toValue(menuItem(label = a.argStr(0, ""), shortcut = a.argStr(1, ""), checked = a.argBool(2, false), enabled = a.argBool(3, true), hint = a.argStr(4, ""), isDefault = a.argBool(5, false)))
proc c91_menuSeparator(a: var Args): Value =
  menuSeparator()
  Value()
proc c92_editAt(a: var Args): Value =
  toValue(editAt(id = Id(a.argInt(0, 0)), s = a.vstr(1), r = a.argRect(2, Rect()), multi = a.argBool(3, false), pass = a.argBool(4, false), enabled = a.argBool(5, false), right = a.argBool(7, false), frameless = a.argBool(8, false), wrap = a.argBool(9, false), readOnly = a.argBool(10, false), invalid = a.argBool(11, false)))
proc c93_edit(a: var Args): Value =
  toValue(edit(s = a.vstr(0), w = a.argInt(1, 0), password = a.argBool(2, false), enabled = a.argBool(3, true), readOnly = a.argBool(4, false), invalid = a.argBool(5, false), h = a.argInt(6, 0), hint = a.argStr(8, ""), maxLen = a.argInt(9, 0), autoExit = a.argBool(10, false)))
proc c94_editArea(a: var Args): Value =
  toValue(editArea(s = a.vstr(0), lines = a.argInt(1, 6), w = a.argInt(2, 0), enabled = a.argBool(3, true), wrap = a.argBool(4, true), readOnly = a.argBool(5, false)))
proc c95_listbox(a: var Args): Value =
  toValue(listbox(items = a.argStrs(0, @[]), sel = a.vint(1), rows = a.argInt(2, 6), w = a.argInt(3, 0), tabs = a.argInts(4, @[]), enabled = a.argBool(5, true)))
proc c96_combo(a: var Args): Value =
  toValue(combo(items = a.argStrs(0, @[]), sel = a.vint(1), w = a.argInt(2, 0), enabled = a.argBool(3, true)))
proc c97_slider(a: var Args): Value =
  toValue(slider(v = a.vint(0), lo = a.argInt(1, 0), hi = a.argInt(2, 0), w = a.argInt(3, 0), ticks = a.argInt(4, 10), enabled = a.argBool(5, true)))
proc c98_progress(a: var Args): Value =
  progress(value = a.argFloat(0, 0.0), w = a.argInt(1, 0), showText = a.argBool(2, true))
  Value()
proc c99_evalNumber(a: var Args): Value =
  toValue(evalNumber(s = a.argStr(0, ""), v = a.vfloat(1)))
proc c100_spin(a: var Args): Value =
  toValue(spin(v = a.vint(0), lo = a.argInt(1, 0), hi = a.argInt(2, 0), w = a.argInt(3, 80), step = a.argInt(4, 1), enabled = a.argBool(5, true), h = a.argInt(6, 0), wrap = a.argBool(8, false)))
proc c101_numberSpin(a: var Args): Value =
  toValue(numberSpin(v = a.vfloat(0), lo = a.argFloat(1, 0.0), hi = a.argFloat(2, 0.0), step = a.argFloat(3, 1.0), decimals = a.argInt(4, 1), w = a.argInt(5, 90), sizes = a.argFloats(6, @[]), enabled = a.argBool(7, true), wrap = a.argBool(8, false)))
proc c102_popupSlider(a: var Args): Value =
  toValue(popupSlider(v = a.vint(0), lo = a.argInt(1, 0), hi = a.argInt(2, 0), w = a.argInt(3, 0), unit = a.argStr(4, "%"), enabled = a.argBool(5, true)))
proc c103_flatCard(a: var Args): Value =
  toValue(flatCard(nested = a.argBool(0, false)))
proc c104_raisedPanel(a: var Args): Value =
  raisedPanel(r = a.argRect(0, Rect()), c = a.argColor(1, Color()))
  Value()
proc c105_captionStrip(a: var Args): Value =
  captionStrip(r = a.argRect(0, Rect()), title = a.argStr(1, ""))
  Value()
proc c106_setTabLook(a: var Args): Value =
  setTabLook(look = enum_TabLook(a.argIdent(0), TabLook.low))
  Value()
proc c107_tabStrip(a: var Args): Value =
  toValue(tabStrip(labels = a.argStrs(0, @[]), sel = a.vint(1), glyphs = a.argStrs(2, @[]), closable = a.argBool(3, true), addButton = a.argBool(4, true), dropKind = a.argStr(5, ""), enabled = a.argBool(6, true)))
proc c108_noteEdgeDrag(a: var Args): Value =
  noteEdgeDrag()
  Value()
proc c109_edgeScroll(a: var Args): Value =
  toValue(edgeScroll(y = a.vint(0), maxY = a.argInt(1, 0), r = a.argRect(2, Rect())))
proc c110_dropLine(a: var Args): Value =
  dropLine(x = a.argInt(0, 0), y = a.argInt(1, 0), w = a.argInt(2, 0), c = a.argColor(3, Color()))
  Value()
proc c111_dashedRoundFrame(a: var Args): Value =
  dashedRoundFrame(r = a.argRect(0, Rect()), radius = a.argFloat(1, 0.0), width = a.argFloat(2, 0.0), c = a.argColor(3, Color()), dash = a.argInt(4, 0))
  Value()
proc c112_pullRefresh(a: var Args): Value =
  toValue(pullRefresh(refreshing = a.argBool(0, false)))
proc c113_revealInPanel(a: var Args): Value =
  revealInPanel(r = a.argRect(0, Rect()), glide = a.argBool(1, true))
  Value()
proc c114_showMenu(a: var Args): Value =
  toValue(showMenu(path = a.argStrs(0, @[])))
proc c116_menuHint(a: var Args): Value =
  toValue(menuHint())
proc c117_popupMenuOpen(a: var Args): Value =
  toValue(popupMenuOpen(key = a.argStr(0, "")))
proc c118_setToolbarLook(a: var Args): Value =
  setToolbarLook(look = enum_ButtonLook(a.argIdent(0), ButtonLook.low))
  Value()
proc c120_toolButton(a: var Args): Value =
  toValue(toolButton(caption = a.argStr(0, ""), tip = a.argStr(1, ""), down = a.argBool(2, false), bold = a.argBool(3, false), enabled = a.argBool(4, true), size = a.argFloat(5, 1.0)))
proc c121_glyphPic(a: var Args): Value =
  toValue(glyphPic(glyph = a.argStr(0, ""), size = a.argFloat(1, 1.25)))
proc c126_button(a: var Args): Value =
  toValue(button(label = a.argStr(0, ""), glyph = a.argStr(1, ""), look = enum_ButtonLook(a.argIdent(2), ButtonLook.blTextBeside), isDefault = a.argBool(3, false), enabled = a.argBool(4, true), w = a.argInt(5, 0), h = a.argInt(6, 0), accent = a.argBool(7, false)))
proc c127_barButton(a: var Args): Value =
  toValue(barButton(glyph = a.argStr(0, ""), label = a.argStr(1, ""), tip = a.argStr(2, ""), down = a.argBool(3, false), enabled = a.argBool(4, true), look = enum_ButtonLook(a.argIdent(5), ButtonLook.blDefault)))
proc c128_buttonAt(a: var Args): Value =
  toValue(buttonAt(key = a.argStr(0, ""), r = a.argRect(1, Rect()), label = a.argStr(2, ""), glyph = a.argStr(3, ""), look = enum_ButtonLook(a.argIdent(4), ButtonLook.blTextBeside), enabled = a.argBool(5, true), down = a.argBool(6, false)))
proc c129_toolSeparator(a: var Args): Value =
  toolSeparator(line = a.argBool(0, false))
  Value()
proc c130_toolSpace(a: var Args): Value =
  toolSpace(w = a.argInt(0, 0))
  Value()
proc c131_statusbar(a: var Args): Value =
  statusbar(parts = a.argStrs(0, @[]))
  Value()
proc c132_statusSep(a: var Args): Value =
  statusSep()
  Value()
proc c134_msgIcon(a: var Args): Value =
  msgIcon(kind = enum_MsgIcon(a.argIdent(0), MsgIcon.low))
  Value()
proc c135_captionBar(a: var Args): Value =
  captionBar()
  Value()
proc c139_calendarSize(a: var Args): Value =
  toValue(calendarSize())
proc c142_column(a: var Args): Value =
  toValue(column(title = a.argStr(0, ""), width = a.argInt(1, 100), align = enum_Align(a.argIdent(2), Align.alLeft), editable = a.argBool(3, false), kind = enum_CellKind(a.argIdent(4), CellKind.ckText), choices = a.argStrs(5, @[])))
proc c143_numberColumn(a: var Args): Value =
  toValue(numberColumn(title = a.argStr(0, ""), width = a.argInt(1, 90), editable = a.argBool(2, false)))
proc c144_checkColumn(a: var Args): Value =
  toValue(checkColumn(title = a.argStr(0, ""), width = a.argInt(1, 40), editable = a.argBool(2, true)))
proc c145_colorColumn(a: var Args): Value =
  toValue(colorColumn(title = a.argStr(0, ""), width = a.argInt(1, 34)))
proc c146_progressColumn(a: var Args): Value =
  toValue(progressColumn(title = a.argStr(0, ""), width = a.argInt(1, 100)))
proc c147_choiceColumn(a: var Args): Value =
  toValue(choiceColumn(title = a.argStr(0, ""), choices = a.argStrs(1, @[]), width = a.argInt(2, 120), editable = a.argBool(3, true)))
proc c148_buttonColumn(a: var Args): Value =
  toValue(buttonColumn(title = a.argStr(0, ""), width = a.argInt(1, 80)))
proc c149_linkColumn(a: var Args): Value =
  toValue(linkColumn(title = a.argStr(0, ""), width = a.argInt(1, 100)))
proc c150_iconColumn(a: var Args): Value =
  toValue(iconColumn(title = a.argStr(0, ""), width = a.argInt(1, 28)))
proc c152_cellStyle(a: var Args): Value =
  toValue(cellStyle(fg = a.argColor(0, Color()), bg = a.argColor(1, Color()), bold = a.argBool(2, false)))
proc c153_isChecked(a: var Args): Value =
  toValue(isChecked(s = a.argStr(0, "")))
proc c154_namedColor(a: var Args): Value =
  toValue(namedColor(s = a.argStr(0, "")))
proc c155_gridEdit(a: var Args): Value =
  gridEdit(row = a.argInt(0, 0), col = a.argInt(1, 0), selectTo = a.argInt(2, -1))
  Value()
proc c162_leaf(a: var Args): Value =
  toValue(leaf(label = a.argStr(0, ""), icon = a.argBool(1, true), id = a.argStr(3, "")))
proc c163_treeClicked(a: var Args): Value =
  toValue(treeClicked())
proc c165_breadcrumb(a: var Args): Value =
  toValue(breadcrumb(parts = a.argStrs(0, @[]), w = a.argInt(1, 0), enabled = a.argBool(2, true)))
proc c167_progressBox(a: var Args): Value =
  toValue(progressBox(open = a.vbool(0), title = a.argStr(1, ""), message = a.argStr(2, ""), value = a.argFloat(3, 0.0), detail = a.argStr(4, ""), canCancel = a.argBool(5, true)))
proc c168_splitBar(a: var Args): Value =
  toValue(splitBar())
proc c169_paneBeside(a: var Args): Value =
  toValue(paneBeside(paneW = a.argInt(0, 0), minMain = a.argInt(1, 320)))
proc c171_numberEdit(a: var Args): Value =
  toValue(numberEdit(v = a.vfloat(0), decimals = a.argInt(1, 2), w = a.argInt(2, 110), thousands = a.argBool(5, true), enabled = a.argBool(6, true), h = a.argInt(7, 0)))
proc c172_intEdit(a: var Args): Value =
  toValue(intEdit(v = a.vint(0), w = a.argInt(1, 80), thousands = a.argBool(4, false), enabled = a.argBool(5, true), h = a.argInt(6, 0)))
proc c173_comboEdit(a: var Args): Value =
  toValue(comboEdit(text = a.vstr(0), items = a.argStrs(1, @[]), w = a.argInt(2, 0), enabled = a.argBool(3, true)))
proc c174_link(a: var Args): Value =
  toValue(link(caption = a.argStr(0, ""), enabled = a.argBool(1, true)))
proc c175_buttonRow(a: var Args): Value =
  toValue(buttonRow(labels = a.argStrs(0, @[])))
proc c176_saveChangesBox(a: var Args): Value =
  toValue(saveChangesBox(open = a.vbool(0), name = a.argStr(1, "")))
proc c177_closeGuard(a: var Args): Value =
  toValue(closeGuard(dirty = a.argBool(0, false), name = a.argStr(1, "")))
proc c178_icon(a: var Args): Value =
  toValue(icon(glyph = a.argStr(0, ""), color = a.argColor(1, Color()), size = a.argFloat(2, 1.0)))
proc c179_iconLabel(a: var Args): Value =
  iconLabel(glyph = a.argStr(0, ""), s = a.argStr(1, ""), color = a.argColor(2, Color()), iconColor = a.argColor(3, Color()), bold = a.argBool(4, false))
  Value()
proc c180_heading(a: var Args): Value =
  heading(s = a.argStr(0, ""), level = a.argInt(1, 1), color = a.argColor(2, Color()))
  Value()
proc c182_searchBox(a: var Args): Value =
  toValue(searchBox(s = a.vstr(0), placeholder = a.argStr(1, "Search"), w = a.argInt(2, 0), enabled = a.argBool(3, true)))
proc c183_quietInk(a: var Args): Value =
  toValue(quietInk(bg = a.argColor(0, Color())))
proc c184_checkFields(a: var Args): Value =
  checkFields()
  Value()
proc c185_inputField(a: var Args): Value =
  toValue(inputField(label = a.argStr(0, ""), s = a.vstr(1), caption = a.argStr(2, ""), icon = a.argStr(3, ""), error = a.argStr(4, ""), hint = a.argStr(5, ""), password = a.argBool(6, false), enabled = a.argBool(7, true), w = a.argInt(8, 0), required = a.argBool(10, false)))
proc c186_codeInput(a: var Args): Value =
  toValue(codeInput(s = a.vstr(0), digits = a.argInt(1, 6), numeric = a.argBool(2, true), enabled = a.argBool(3, true), label = a.argStr(4, "Code")))
proc c187_dropZone(a: var Args): Value =
  toValue(dropZone(label = a.argStr(0, "Drop files here or browse"), hint = a.argStr(1, ""), h = a.argInt(2, 0), kind = a.argStr(3, "files"), enabled = a.argBool(4, true)))
proc c188_switchSize(a: var Args): Value =
  toValue(switchSize())
proc c190_toggle(a: var Args): Value =
  toValue(toggle(label = a.argStr(0, ""), v = a.vbool(1), enabled = a.argBool(2, true)))
proc c191_segmented(a: var Args): Value =
  toValue(segmented(options = a.argStrs(0, @[]), sel = a.vint(1), w = a.argInt(2, 0), enabled = a.argBool(3, true)))
proc c192_frostedSurface(a: var Args): Value =
  toValue(frostedSurface())
proc c194_chips(a: var Args): Value =
  toValue(chips(items = a.argStrs(0, @[]), closable = a.argBool(2, false), enabled = a.argBool(3, true)))
proc c195_badge(a: var Args): Value =
  badge(s = a.argStr(0, ""), bg = a.argColor(1, color(200, 0, 0)), fg = a.argColor(2, color(255, 255, 255)))
  Value()
proc c196_rating(a: var Args): Value =
  toValue(rating(v = a.vint(0), stars = a.argInt(1, 5), enabled = a.argBool(2, true)))
proc c197_spinner(a: var Args): Value =
  spinner(size = a.argInt(0, 0), color = a.argColor(1, Color()))
  Value()
proc c198_dismissToast(a: var Args): Value =
  dismissToast()
  Value()
proc c199_toastShown(a: var Args): Value =
  toValue(toastShown())
proc c200_toastArea(a: var Args): Value =
  toValue(toastArea())
proc c202_checkedFill(a: var Args): Value =
  checkedFill(r = a.argRect(0, Rect()), c = a.argColor(1, Color()))
  Value()
proc c203_openColorDialog(a: var Args): Value =
  openColorDialog(key = a.argStr(0, ""), c = a.argColor(1, Color()), title = a.argStr(2, "Color"), alpha = a.argBool(3, false))
  Value()
proc c206_timePicker(a: var Args): Value =
  toValue(timePicker(h = a.vint(0), m = a.vint(1), enabled = a.argBool(2, true)))
proc c209_emptyState(a: var Args): Value =
  emptyState(glyph = a.argStr(0, ""), msg = a.argStr(1, ""), h = a.argInt(2, -1), detail = a.argStr(3, ""))
  Value()
proc c210_busyState(a: var Args): Value =
  busyState(msg = a.argStr(0, ""), h = a.argInt(1, -1))
  Value()
proc c212_initialsOf(a: var Args): Value =
  toValue(initialsOf(name = a.argStr(0, "")))
proc c213_avatar(a: var Args): Value =
  toValue(avatar(name = a.argStr(0, ""), size = a.argInt(1, 0), color = a.argColor(2, Color())))
proc c214_stepper(a: var Args): Value =
  toValue(stepper(steps = a.argStrs(0, @[]), current = a.argInt(1, 0), enabled = a.argBool(2, true)))
proc c215_banner(a: var Args): Value =
  toValue(banner(msg = a.argStr(0, ""), kind = enum_BannerKind(a.argIdent(1), BannerKind.bkInfo), actions = a.argStrs(2, @[]), closable = a.argBool(3, true)))
proc c216_pager(a: var Args): Value =
  toValue(pager(page = a.vint(0), pages = a.argInt(1, 0), enabled = a.argBool(2, true)))
proc c219_fab(a: var Args): Value =
  toValue(fab(glyph = a.argStr(0, ""), tip = a.argStr(1, ""), color = a.argColor(2, Color())))
proc c220_drawMeter(a: var Args): Value =
  drawMeter(r = a.argRect(0, Rect()), frac = a.argFloat(1, 0.0), color = a.argColor(2, Color()), id = Id(a.argInt(3, 0)))
  Value()
proc c221_sparkline(a: var Args): Value =
  sparkline(values = a.argFloats(0, @[]), w = a.argInt(1, 0), h = a.argInt(2, 0), color = a.argColor(3, Color()), fillUnder = a.argBool(4, true))
  Value()
proc c222_progressRing(a: var Args): Value =
  progressRing(value = a.argFloat(0, 0.0), size = a.argInt(1, 0), color = a.argColor(2, Color()), showText = a.argBool(3, true))
  Value()
proc c223_usageBar(a: var Args): Value =
  usageBar(used = int64(a.argInt(0, 0)), total = int64(a.argInt(1, 0)), w = a.argInt(2, 0), h = a.argInt(3, 0))
  Value()
proc c224_rangeSlider(a: var Args): Value =
  toValue(rangeSlider(lo = a.vint(0), hi = a.vint(1), minV = a.argInt(2, 0), maxV = a.argInt(3, 0), w = a.argInt(4, 0), ticks = a.argInt(5, 10), enabled = a.argBool(6, true)))
proc c225_menuButton(a: var Args): Value =
  toValue(menuButton(label = a.argStr(0, ""), items = a.argStrs(1, @[]), w = a.argInt(2, 0), enabled = a.argBool(3, true)))
proc c226_splitButton(a: var Args): Value =
  toValue(splitButton(label = a.argStr(0, ""), items = a.argStrs(1, @[]), w = a.argInt(2, 0), enabled = a.argBool(3, true)))
proc c227_tagInput(a: var Args): Value =
  toValue(tagInput(tags = a.vstrs(0), text = a.vstr(1), w = a.argInt(2, 0), enabled = a.argBool(3, true), placeholder = a.argStr(4, "Add a tag")))
proc c228_autocomplete(a: var Args): Value =
  toValue(autocomplete(s = a.vstr(0), choices = a.argStrs(1, @[]), w = a.argInt(2, 0), rows = a.argInt(3, 6), enabled = a.argBool(4, true)))
proc c229_knob(a: var Args): Value =
  toValue(knob(v = a.vint(0), lo = a.argInt(1, 0), hi = a.argInt(2, 0), size = a.argInt(3, 0), label = a.argStr(4, ""), enabled = a.argBool(5, true)))
proc c230_led(a: var Args): Value =
  led(on = a.argBool(0, false), label = a.argStr(1, ""), c = a.argColor(2, Color()))
  Value()
proc c231_accordionHeader(a: var Args): Value =
  toValue(accordionHeader(title = a.argStr(0, ""), index = a.argInt(1, 0), open = a.vint(2)))
proc c233_pill(a: var Args): Value =
  pill(text = a.argStr(0, ""), c = a.argColor(1, Color()), glyph = a.argStr(2, ""))
  Value()
proc c234_showSnackbar(a: var Args): Value =
  showSnackbar(msg = a.argStr(0, ""), action = a.argStr(1, "Undo"), ms = a.argInt(2, 8000))
  Value()
proc c235_snackbar(a: var Args): Value =
  toValue(snackbar())
proc c236_maskFormat(a: var Args): Value =
  toValue(maskFormat(value = a.argStr(0, ""), mask = a.argStr(1, "")))
proc c237_maskFull(a: var Args): Value =
  toValue(maskFull(value = a.argStr(0, ""), mask = a.argStr(1, "")))
proc c238_maskRaw(a: var Args): Value =
  toValue(maskRaw(text = a.argStr(0, ""), mask = a.argStr(1, "")))
proc c239_maskedEdit(a: var Args): Value =
  toValue(maskedEdit(value = a.vstr(0), mask = a.argStr(1, ""), w = a.argInt(2, 0), enabled = a.argBool(3, true)))
proc c240_recordNav(a: var Args): Value =
  toValue(recordNav(pos = a.vint(0), count = a.argInt(1, 0), dirty = a.argBool(2, false), canAdd = a.argBool(3, true), canDelete = a.argBool(4, true), key = a.argStr(5, "")))
proc c241_dualList(a: var Args): Value =
  toValue(dualList(available = a.vstrs(0), chosen = a.vstrs(1), rows = a.argInt(2, 8), sortAvailable = a.argBool(4, true), key = a.argStr(5, "")))
proc c242_presetRange(a: var Args): Value =
  toValue(presetRange(p = enum_RangePreset(a.argIdent(0), RangePreset.low)))
proc c244_textProp(a: var Args): Value =
  toValue(textProp(name = a.argStr(0, ""), value = a.argStr(1, ""), category = a.argStr(2, ""), help = a.argStr(3, "")))
proc c245_numberProp(a: var Args): Value =
  toValue(numberProp(name = a.argStr(0, ""), value = a.argFloat(1, 0.0), decimals = a.argInt(2, 2), category = a.argStr(3, ""), help = a.argStr(4, "")))
proc c246_intProp(a: var Args): Value =
  toValue(intProp(name = a.argStr(0, ""), value = a.argInt(1, 0), category = a.argStr(2, ""), help = a.argStr(3, "")))
proc c247_boolProp(a: var Args): Value =
  toValue(boolProp(name = a.argStr(0, ""), value = a.argBool(1, false), category = a.argStr(2, ""), help = a.argStr(3, "")))
proc c248_choiceProp(a: var Args): Value =
  toValue(choiceProp(name = a.argStr(0, ""), choices = a.argStrs(1, @[]), chosen = a.argInt(2, 0), category = a.argStr(3, ""), help = a.argStr(4, "")))
proc c249_colorProp(a: var Args): Value =
  toValue(colorProp(name = a.argStr(0, ""), value = a.argColor(1, Color()), category = a.argStr(2, ""), help = a.argStr(3, "")))
proc c251_infoProp(a: var Args): Value =
  toValue(infoProp(name = a.argStr(0, ""), value = a.argStr(1, ""), category = a.argStr(2, ""), help = a.argStr(3, "")))
proc c255_stepDone(a: var Args): Value =
  stepDone(ok = a.argBool(0, false))
  Value()
proc c256_paletteTabs(a: var Args): Value =
  toValue(paletteTabs(labels = a.argStrs(0, @[]), sel = a.vint(1), menu = a.argBool(2, true)))
proc c257_mdiCascade(a: var Args): Value =
  mdiCascade(key = a.argStr(0, ""))
  Value()
proc c258_mdiTile(a: var Args): Value =
  mdiTile(key = a.argStr(0, ""))
  Value()
proc c260_mdiWindowMenu(a: var Args): Value =
  mdiWindowMenu(key = a.argStr(0, ""))
  Value()
proc c261_findIn(a: var Args): Value =
  toValue(findIn(text = a.argStr(0, ""), what = a.argStr(1, ""), start = a.argInt(2, 0), matchCase = a.argBool(3, false), wholeWord = a.argBool(4, false), backwards = a.argBool(5, false), wrap = a.argBool(6, true)))
proc c262_replaceAllIn(a: var Args): Value =
  toValue(replaceAllIn(text = a.vstr(0), what = a.argStr(1, ""), with = a.argStr(2, ""), matchCase = a.argBool(3, false), wholeWord = a.argBool(4, false)))
proc c264_hotkeyText(a: var Args): Value =
  toValue(hotkeyText(key = enum_KeyCode(a.argIdent(0), KeyCode.low), mods = set_Modifier(a.argNames(1), {})))
proc c265_parseHotkey(a: var Args): Value =
  toValue(parseHotkey(s = a.argStr(0, "")))
proc c266_hotkeyPressed(a: var Args): Value =
  toValue(hotkeyPressed(s = a.argStr(0, "")))
proc c267_hotkeyEdit(a: var Args): Value =
  toValue(hotkeyEdit(keys = a.vstr(0), w = a.argInt(1, 0), enabled = a.argBool(2, true)))
proc c270_splashBox(a: var Args): Value =
  splashBox(app = a.argStr(0, ""), version = a.argStr(1, ""), tagline = a.argStr(2, ""), lines = a.argStrs(3, @[]), iconPng = a.argStr(6, ""), glyph = a.argStr(7, ""), progress = a.argFloat(8, -1.0), note = a.argStr(9, "Starting..."), width = a.argInt(10, 460))
  Value()
proc c271_aboutBox(a: var Args): Value =
  aboutBox(open = a.vbool(0), app = a.argStr(1, ""), version = a.argStr(2, ""), lines = a.argStrs(3, @[]), glyph = a.argStr(4, ""), width = a.argInt(5, 460), tagline = a.argStr(6, ""), whatsNew = a.argStrs(7, @[]), credits = a.argStrs(8, @[]), iconPng = a.argStr(10, ""), url = a.argStr(11, ""))
  Value()
proc c272_startFresh(a: var Args): Value =
  toValue(startFresh())
proc c273_stoppedPending(a: var Args): Value =
  toValue(stoppedPending())
proc c274_showStoppedScreen(a: var Args): Value =
  showStoppedScreen(report = a.argStr(0, ""))
  Value()
proc c275_stoppedScreen(a: var Args): Value =
  toValue(stoppedScreen())
proc c276_stoppedFrame(a: var Args): Value =
  toValue(stoppedFrame())
proc c277_reportProblem(a: var Args): Value =
  reportProblem(text = a.argStr(0, ""))
  Value()
proc c278_problemBox(a: var Args): Value =
  problemBox(app = a.argStr(0, ""))
  Value()
proc c280_panelHeader(a: var Args): Value =
  toValue(panelHeader(r = a.argRect(0, Rect()), id = Id(a.argInt(1, 0)), dir = enum_Dir(a.argIdent(2), Dir.low), tip = a.argStr(3, ""), side = enum_HeaderSide(a.argIdent(4), HeaderSide.hsRight)))
proc c282_fontSample(a: var Args): Value =
  toValue(fontSample(family = a.argStr(0, ""), style = a.argStr(1, ""), text = a.argStr(2, ""), h = a.argInt(3, 0)))
proc c283_noteFontUsed(a: var Args): Value =
  noteFontUsed(family = a.argStr(0, ""))
  Value()
proc c284_fontListOrder(a: var Args): Value =
  toValue(fontListOrder())
proc c285_fontCombo(a: var Args): Value =
  toValue(fontCombo(family = a.vstr(0), w = a.argInt(1, 0), enabled = a.argBool(2, true)))
proc c286_fontStyleCombo(a: var Args): Value =
  toValue(fontStyleCombo(family = a.argStr(0, ""), style = a.vstr(1), w = a.argInt(2, 0), enabled = a.argBool(3, true)))
proc c289_pictureBox(a: var Args): Value =
  pictureBox(path = a.argStr(0, ""), w = a.argInt(1, 0), h = a.argInt(2, 0), frame = a.argBool(4, true))
  Value()
proc c296_quickLookKey(a: var Args): Value =
  toValue(quickLookKey())
proc c298_driveBar(a: var Args): Value =
  toValue(driveBar(current = a.argStr(0, ""), favorites = a.argStrs(1, @[]), key = a.argStr(3, "")))
proc c299_folderTree(a: var Args): Value =
  toValue(folderTree(selected = a.vstr(0), favorites = a.argStrs(1, @[]), showHidden = a.argBool(2, false), rows = a.argInt(3, -1), padding = a.argInt(5, 0)))
proc c300_pathBar(a: var Args): Value =
  toValue(pathBar(path = a.argStr(0, ""), key = a.argStr(1, ""), editNow = a.argBool(2, false), w = a.argInt(3, 0)))
proc c306_storageDialog(a: var Args): Value =
  storageDialog()
  Value()
proc c307_pickerFolder(a: var Args): Value =
  toValue(pickerFolder())
proc c308_filePicker(a: var Args): Value =
  toValue(filePicker(open = a.vbool(0), path = a.vstr(1), mode = enum_FileMode(a.argIdent(2), FileMode.fmOpen), patterns = a.argStrs(3, @[]), title = a.argStr(4, ""), preview = a.argBool(5, true)))
proc c309_placesView(a: var Args): Value =
  toValue(placesView(favorites = a.argStrs(0, @[]), height = a.argInt(1, -1), key = a.argStr(2, "")))
proc c311_series(a: var Args): Value =
  toValue(series(name = a.argStr(0, ""), values = a.argFloats(1, @[]), color = a.argColor(2, Color())))
proc c312_lineSeries(a: var Args): Value =
  toValue(lineSeries(name = a.argStr(0, ""), values = a.argFloats(1, @[]), color = a.argColor(2, Color())))
proc c313_xySeries(a: var Args): Value =
  toValue(xySeries(name = a.argStr(0, ""), xs = a.argFloats(1, @[]), ys = a.argFloats(2, @[]), sizes = a.argFloats(3, @[]), color = a.argColor(4, Color())))
proc c314_ohlcSeries(a: var Args): Value =
  toValue(ohlcSeries(name = a.argStr(0, ""), opens = a.argFloats(1, @[]), highs = a.argFloats(2, @[]), lows = a.argFloats(3, @[]), closes = a.argFloats(4, @[]), color = a.argColor(5, Color())))
proc c315_parseCsv(a: var Args): Value =
  toValue(parseCsv(text = a.argStr(0, ""), header = a.argBool(2, true)))
proc c316_readCsv(a: var Args): Value =
  toValue(readCsv(path = a.argStr(0, ""), header = a.argBool(2, true)))
proc c317_csvField(a: var Args): Value =
  toValue(csvField(s = a.argStr(0, "")))
proc c318_csvLine(a: var Args): Value =
  toValue(csvLine(cells = a.argStrs(0, @[])))
proc c321_exportPng(a: var Args): Value =
  exportPng(r = a.argRect(0, Rect()), path = a.argStr(1, ""))
  Value()
proc c324_gauge(a: var Args): Value =
  toValue(gauge(title = a.argStr(0, ""), value = a.argFloat(1, 0.0), lo = a.argFloat(2, 0.0), height = a.argInt(6, 0), w = a.argInt(7, 0)))
proc c327_barChart(a: var Args): Value =
  barChart(values = a.argFloats(0, @[]), labels = a.argStrs(1, @[]), title = a.argStr(2, ""), w = a.argInt(3, 0), h = a.argInt(4, 0))
  Value()
proc c329_pieChart(a: var Args): Value =
  pieChart(values = a.argFloats(0, @[]), labels = a.argStrs(1, @[]), title = a.argStr(2, ""), w = a.argInt(3, 0), h = a.argInt(4, 0))
  Value()
proc c330_liveGraph(a: var Args): Value =
  liveGraph(key = a.argStr(0, ""), values = a.argFloats(1, @[]), version = a.argInt(2, 0), maxValue = a.argFloat(3, 100.0), w = a.argInt(4, 0), h = a.argInt(5, 0), color = a.argColor(6, Color()), step = a.argInt(7, 0), label = a.argStr(8, ""), caption = a.argStr(9, ""), fillUnder = a.argBool(10, false))
  Value()
proc c337_kpiTile(a: var Args): Value =
  toValue(kpiTile(label = a.argStr(0, ""), value = a.argStr(1, ""), deltaNote = a.argStr(3, ""), lowerIsBetter = a.argBool(4, false), trend = a.argFloats(5, @[]), color = a.argColor(7, Color()), w = a.argInt(8, 0)))
proc c338_statCard(a: var Args): Value =
  toValue(statCard(glyph = a.argStr(0, ""), label = a.argStr(1, ""), value = a.argStr(2, ""), detail = a.argStr(3, ""), color = a.argColor(4, Color()), w = a.argInt(5, 0)))
proc c340_countryName(a: var Args): Value =
  toValue(countryName(code = a.argStr(0, "")))
proc c341_countryCode(a: var Args): Value =
  toValue(countryCode(name = a.argStr(0, ""), alpha3 = a.argBool(1, true)))
proc c342_latLonOf(a: var Args): Value =
  toValue(latLonOf(code = a.argStr(0, "")))
proc c343_cityMarker(a: var Args): Value =
  toValue(cityMarker(name = a.argStr(0, ""), label = a.argStr(1, "\x00"), size = a.argFloat(2, 0.0), color = a.argColor(3, Color()), info = a.argStr(4, "")))
proc c348_material3(a: var Args): Value =
  toValue(material3(name = a.argStr(0, ""), c = a.argColor(1, Color()), metallic = a.argFloat(2, 0.0), roughness = a.argFloat(3, 0.5), glow = a.argFloat(4, 0.0)))
proc c351_box(a: var Args): Value =
  toValue(box(w = a.argFloat(0, 0.0), h = a.argFloat(1, 0.0), d = a.argFloat(2, 0.0), color = a.argColor(3, color(0, 0, 160)), name = a.argStr(4, "box")))
proc c352_sphere(a: var Args): Value =
  toValue(sphere(radius = a.argFloat(0, 0.0), color = a.argColor(1, color(0, 0, 160)), segments = a.argInt(2, 24), rings = a.argInt(3, 16), name = a.argStr(4, "sphere")))
proc c353_cylinder(a: var Args): Value =
  toValue(cylinder(radius = a.argFloat(0, 0.0), height = a.argFloat(1, 0.0), color = a.argColor(2, color(0, 0, 160)), segments = a.argInt(3, 24), name = a.argStr(4, "cylinder")))
proc c354_cone(a: var Args): Value =
  toValue(cone(radius = a.argFloat(0, 0.0), height = a.argFloat(1, 0.0), color = a.argColor(2, color(0, 0, 160)), segments = a.argInt(3, 24), name = a.argStr(4, "cone")))
proc c355_plane(a: var Args): Value =
  toValue(plane(w = a.argFloat(0, 0.0), d = a.argFloat(1, 0.0), color = a.argColor(2, color(192, 192, 192)), name = a.argStr(3, "plane")))
proc c358_newNode(a: var Args): Value =
  toValue(newNode(name = a.argStr(0, ""), parent = a.argInt(1, -1)))
proc c373_loadModel(a: var Args): Value =
  toValue(loadModel(path = a.argStr(0, "")))
proc c375_camera3(a: var Args): Value =
  toValue(camera3(yaw = a.argFloat(0, 35.0), pitch = a.argFloat(1, 25.0), distance = a.argFloat(2, 6.0), fov = a.argFloat(4, 40.0)))
proc c380_view3dOnGpu(a: var Args): Value =
  toValue(view3dOnGpu(key = a.argStr(0, "")))
proc c381_view3dPicture(a: var Args): Value =
  toValue(view3dPicture(key = a.argStr(0, "")))
proc c383_htmlToMarkdown(a: var Args): Value =
  toValue(htmlToMarkdown(html = a.argStr(0, "")))
proc c384_htmlView(a: var Args): Value =
  toValue(htmlView(html = a.argStr(0, ""), baseDir = a.argStr(1, ""), height = a.argInt(2, -1), key = a.argStr(3, ""), padding = a.argInt(5, -1)))
proc c385_htmlView(a: var Args): Value =
  toValue(htmlView(html = a.argStr(0, ""), zoom = a.vfloat(1), baseDir = a.argStr(2, ""), height = a.argInt(3, -1), key = a.argStr(4, ""), padding = a.argInt(6, -1)))
proc c386_htmlBlock(a: var Args): Value =
  toValue(htmlBlock(html = a.argStr(0, ""), baseDir = a.argStr(1, ""), w = a.argInt(2, 0), zoom = a.argFloat(4, 1.0)))
proc c388_webEngineNames(a: var Args): Value =
  toValue(webEngineNames())
proc c389_webInfoState(a: var Args): Value =
  toValue(webInfoState(info = a.argStr(0, "")))
proc c390_webSuspend(a: var Args): Value =
  webSuspend(key = a.argStr(0, ""))
  Value()
proc c391_webPermit(a: var Args): Value =
  webPermit(key = a.argStr(0, ""), allowed = set_WebPermission(a.argNames(1), {}))
  Value()
proc c392_webPrint(a: var Args): Value =
  webPrint(key = a.argStr(0, ""))
  Value()
proc c393_webAppFolder(a: var Args): Value =
  webAppFolder(folder = a.argStr(0, ""))
  Value()
proc c394_webAppUrl(a: var Args): Value =
  toValue(webAppUrl(path = a.argStr(0, "index.html")))
proc c395_webMute(a: var Args): Value =
  webMute(key = a.argStr(0, ""), on = a.argBool(1, false))
  Value()
proc c396_webAutoplay(a: var Args): Value =
  webAutoplay(key = a.argStr(0, ""), on = a.argBool(1, false))
  Value()
proc c397_webFocus(a: var Args): Value =
  webFocus(key = a.argStr(0, ""))
  Value()
proc c398_webStartScript(a: var Args): Value =
  webStartScript(key = a.argStr(0, ""), js = a.argStr(1, ""))
  Value()
proc c399_webScrollBars(a: var Args): Value =
  webScrollBars(key = a.argStr(0, ""), kit = a.argBool(1, true))
  Value()
proc c400_webTrust(a: var Args): Value =
  webTrust(key = a.argStr(0, ""), origins = a.argStrs(1, @[]))
  Value()
proc c402_webEmit(a: var Args): Value =
  webEmit(key = a.argStr(0, ""), event = a.argStr(1, ""))
  Value()
proc c403_webBroadcast(a: var Args): Value =
  webBroadcast(event = a.argStr(0, ""))
  Value()
proc c404_webBlockList(a: var Args): Value =
  webBlockList(hosts = a.argStrs(0, @[]), patterns = a.argStrs(1, @[]), spared = a.argStrs(2, @[]))
  Value()
proc c405_webSnapshot(a: var Args): Value =
  toValue(webSnapshot(key = a.argStr(0, "")))
proc c406_webSnapshotNow(a: var Args): Value =
  webSnapshotNow(key = a.argStr(0, ""))
  Value()
proc c407_webClearData(a: var Args): Value =
  webClearData()
  Value()
proc c408_useWebEngine(a: var Args): Value =
  useWebEngine(name = a.argStr(0, ""))
  Value()
proc c409_webSetting(a: var Args): Value =
  webSetting(key = a.argStr(0, ""), name = a.argStr(1, ""), value = a.argStr(2, ""))
  Value()
proc c410_webUserAgent(a: var Args): Value =
  webUserAgent(key = a.argStr(0, ""), agent = a.argStr(1, ""))
  Value()
proc c411_webDesktopMode(a: var Args): Value =
  webDesktopMode(key = a.argStr(0, ""), on = a.argBool(1, false))
  Value()
proc c412_webForceDark(a: var Args): Value =
  webForceDark(key = a.argStr(0, ""), on = a.argBool(1, false))
  Value()
proc c413_webProfile(a: var Args): Value =
  webProfile(key = a.argStr(0, ""), profile = a.argStr(1, ""), private = a.argBool(2, false))
  Value()
proc c414_webAppKeysText(a: var Args): Value =
  toValue(webAppKeysText())
proc c415_webAppKeys(a: var Args): Value =
  webAppKeys(keys = a.argStrs(0, @[]))
  Value()
proc c416_webRestore(a: var Args): Value =
  webRestore(key = a.argStr(0, ""))
  Value()
proc c417_webSuspended(a: var Args): Value =
  toValue(webSuspended(key = a.argStr(0, "")))
proc c418_webFind(a: var Args): Value =
  webFind(key = a.argStr(0, ""), text = a.argStr(1, ""), forward = a.argBool(2, true))
  Value()
proc c419_webFindClear(a: var Args): Value =
  webFindClear(key = a.argStr(0, ""))
  Value()
proc c422_webCapabilities(a: var Args): Value =
  toValue(webCapabilities(engineName = a.argStr(0, "")))
proc c423_webView(a: var Args): Value =
  let first = a.argStr(0, "")
  toValue(webView(url = first, height = a.argInt(1, -1), key = a.argStr(2, ""), under = a.argBool(4, false), inFrame = a.argBool(6, false)))
proc c424_mdPlainText(a: var Args): Value =
  toValue(mdPlainText(md = a.argStr(0, "")))
proc c425_markdown(a: var Args): Value =
  toValue(markdown(md = a.argStr(0, ""), baseDir = a.argStr(1, ""), w = a.argInt(2, 0)))
proc c426_markdownJump(a: var Args): Value =
  markdownJump(key = a.argStr(0, ""), anchor = a.argStr(1, ""))
  Value()
proc c427_markdownView(a: var Args): Value =
  toValue(markdownView(md = a.argStr(0, ""), height = a.argInt(1, -1), w = a.argInt(2, 0), baseDir = a.argStr(3, ""), key = a.argStr(4, "")))
proc c432_richFromHtml(a: var Args): Value =
  toValue(richFromHtml(html = a.argStr(0, "")))
proc c436_playSound(a: var Args): Value =
  toValue(playSound(path = a.argStr(0, ""), volume = a.argFloat(1, 1.0), loop = a.argBool(2, false)))
proc c437_tone(a: var Args): Value =
  toValue(tone(hz = a.argFloat(0, 0.0), ms = a.argInt(1, 0), volume = a.argFloat(2, 0.5), wave = enum_Waveform(a.argIdent(3), Waveform.wSine)))
proc c438_uiSound(a: var Args): Value =
  uiSound(kind = enum_UiSound(a.argIdent(0), UiSound.low), volume = a.argFloat(1, 1.0))
  Value()
proc c440_videoPlayersOpen(a: var Args): Value =
  toValue(videoPlayersOpen())
proc c441_videoView(a: var Args): Value =
  toValue(videoView(path = a.argStr(0, ""), height = a.argInt(1, -1), w = a.argInt(2, 0), autoplay = a.argBool(3, false), controls = a.argBool(4, true), key = a.argStr(5, ""), audio = a.argBool(6, false), speed = a.argFloat(7, 1.0), title = a.argStr(8, ""), under = a.argBool(9, false)))
proc c442_audioView(a: var Args): Value =
  toValue(audioView(path = a.argStr(0, ""), height = a.argInt(1, -1), autoplay = a.argBool(2, false), key = a.argStr(3, ""), speed = a.argFloat(4, 1.0), title = a.argStr(5, "")))
proc c443_seekVideo(a: var Args): Value =
  seekVideo(key = a.argStr(0, ""), ms = a.argInt(1, 0))
  Value()
proc c444_playVideo(a: var Args): Value =
  playVideo(key = a.argStr(0, ""), play = a.argBool(1, true))
  Value()
proc c445_videoFullScreen(a: var Args): Value =
  videoFullScreen(key = a.argStr(0, ""), on = a.argBool(1, false))
  Value()
proc c446_preloadVideo(a: var Args): Value =
  preloadVideo(path = a.argStr(0, ""), key = a.argStr(1, ""))
  Value()
proc c447_videoTracks(a: var Args): Value =
  toValue(videoTracks(key = a.argStr(0, "")))
proc c449_videoTextOff(a: var Args): Value =
  videoTextOff(key = a.argStr(0, ""))
  Value()
proc c450_videoCue(a: var Args): Value =
  toValue(videoCue(key = a.argStr(0, "")))
proc c451_audioPlayer(a: var Args): Value =
  toValue(audioPlayer(path = a.argStr(0, ""), key = a.argStr(1, ""), autoplay = a.argBool(2, false), speed = a.argFloat(3, 1.0)))
proc c452_setPlayerVolume(a: var Args): Value =
  setPlayerVolume(key = a.argStr(0, ""), volume = a.argFloat(1, 0.0))
  Value()
proc c453_playerEqualizer(a: var Args): Value =
  toValue(playerEqualizer())
proc c454_setPlayerEqualizer(a: var Args): Value =
  setPlayerEqualizer(key = a.argStr(0, ""), gains = a.argFloats(1, @[]))
  Value()
proc c455_musicAccess(a: var Args): Value =
  toValue(musicAccess())
proc c456_askMusicAccess(a: var Args): Value =
  askMusicAccess()
  Value()
proc c457_musicFolders(a: var Args): Value =
  toValue(musicFolders())
proc c465_newCanvas2D(a: var Args): Value =
  toValue(newCanvas2D(w = a.argInt(0, 0), h = a.argInt(1, 0), pixelRatio = a.argFloat(2, 1.0)))
proc c472_newReport(a: var Args): Value =
  toValue(newReport(title = a.argStr(0, ""), author = a.argStr(1, "")))
proc c475_newTable(a: var Args): Value =
  toValue(newTable(headers = a.argStrs(0, @[]), widths = a.argFloats(1, @[]), grid = a.argBool(3, false), zebra = a.argBool(4, true)))
proc c481_printPdf(a: var Args): Value =
  toValue(printPdf(path = a.argStr(0, ""), jobName = a.argStr(1, ""), printer = a.argStr(2, ""), pages = a.argInt(3, 0)))
proc c483_reportFromHtml(a: var Args): Value =
  toValue(reportFromHtml(html = a.argStr(0, ""), baseDir = a.argStr(1, ""), title = a.argStr(2, "")))
proc c485_reportViewPage(a: var Args): Value =
  toValue(reportViewPage(key = a.argStr(0, "")))
proc c486_pdfPreview(a: var Args): Value =
  toValue(pdfPreview(path = a.argStr(0, ""), maxW = a.argInt(1, 512), maxH = a.argInt(2, 512)))
proc c487_openPdfView(a: var Args): Value =
  toValue(openPdfView(path = a.argStr(0, "")))
proc c489_osmTiles(a: var Args): Value =
  toValue(osmTiles())
proc c490_openTopoMap(a: var Args): Value =
  toValue(openTopoMap())
proc c491_cartoTiles(a: var Args): Value =
  toValue(cartoTiles(style = a.argStr(0, "light_all")))
proc c492_googleTiles(a: var Args): Value =
  toValue(googleTiles(key = a.argStr(0, ""), mapType = a.argStr(1, "roadmap"), language = a.argStr(2, "en-US"), region = a.argStr(3, "US")))
proc c493_azureTiles(a: var Args): Value =
  toValue(azureTiles(key = a.argStr(0, ""), tileset = a.argStr(1, "microsoft.base.road"), language = a.argStr(2, "")))
proc c494_mapboxTiles(a: var Args): Value =
  toValue(mapboxTiles(token = a.argStr(0, ""), style = a.argStr(1, "mapbox/streets-v12")))
proc c495_mapboxVector(a: var Args): Value =
  toValue(mapboxVector(token = a.argStr(0, "")))
proc c496_hereTiles(a: var Args): Value =
  toValue(hereTiles(key = a.argStr(0, ""), style = a.argStr(1, "explore.day")))
proc c497_mapTilerTiles(a: var Args): Value =
  toValue(mapTilerTiles(key = a.argStr(0, ""), map = a.argStr(1, "streets-v2")))
proc c498_mapTilerVector(a: var Args): Value =
  toValue(mapTilerVector(key = a.argStr(0, "")))
proc c499_protomapsVector(a: var Args): Value =
  toValue(protomapsVector(key = a.argStr(0, "")))
proc c500_esriTiles(a: var Args): Value =
  toValue(esriTiles(service = a.argStr(0, "World_Street_Map"), token = a.argStr(1, "")))
proc c501_tomTomTiles(a: var Args): Value =
  toValue(tomTomTiles(key = a.argStr(0, ""), layer = a.argStr(1, "basic"), style = a.argStr(2, "main")))
proc c502_stadiaTiles(a: var Args): Value =
  toValue(stadiaTiles(key = a.argStr(0, ""), style = a.argStr(1, "alidade_smooth")))
proc c503_amapTiles(a: var Args): Value =
  toValue(amapTiles(satellite = a.argBool(0, false), language = a.argStr(1, "zh_cn")))
proc c504_tencentTiles(a: var Args): Value =
  toValue(tencentTiles())
proc c505_tiandituTiles(a: var Args): Value =
  toValue(tiandituTiles(key = a.argStr(0, ""), layer = a.argStr(1, "vec")))
proc c506_pmtilesSource(a: var Args): Value =
  toValue(pmtilesSource(path = a.argStr(0, ""), attribution = a.argStr(2, "© OpenStreetMap contributors")))
proc c507_mbtilesSource(a: var Args): Value =
  toValue(mbtilesSource(path = a.argStr(0, ""), attribution = a.argStr(2, "© OpenStreetMap contributors")))
proc c508_folderSource(a: var Args): Value =
  toValue(folderSource(dir = a.argStr(0, ""), ext = a.argStr(1, "png"), maxZoom = a.argInt(2, 18), attribution = a.argStr(3, "")))
proc c509_tileJsonSource(a: var Args): Value =
  toValue(tileJsonSource(url = a.argStr(0, "")))
proc c510_mapKitPage(a: var Args): Value =
  toValue(mapKitPage(token = a.argStr(0, ""), lat = a.argFloat(1, 0.0), lon = a.argFloat(2, 0.0), zoomMeters = a.argFloat(3, 5000.0)))
proc c511_googleMapsPage(a: var Args): Value =
  toValue(googleMapsPage(key = a.argStr(0, ""), lat = a.argFloat(1, 0.0), lon = a.argFloat(2, 0.0), zoom = a.argInt(3, 12)))
proc c512_quadkey(a: var Args): Value =
  toValue(quadkey(z = a.argInt(0, 0), x = a.argInt(1, 0), y = a.argInt(2, 0)))
proc c514_loadingTiles(a: var Args): Value =
  toValue(loadingTiles())
proc c515_clearTileCache(a: var Args): Value =
  clearTileCache(disk = a.argBool(0, false))
  Value()
proc c522_tilesIn(a: var Args): Value =
  toValue(tilesIn(south = a.argFloat(0, 0.0), west = a.argFloat(1, 0.0), north = a.argFloat(2, 0.0), east = a.argFloat(3, 0.0), minZoom = a.argInt(4, 0), maxZoom = a.argInt(5, 0)))
proc c525_geoJsonShapes(a: var Args): Value =
  toValue(geoJsonShapes(text = a.argStr(0, ""), color = a.argColor(1, Color()), fill = a.argColor(2, Color())))
proc c526_cameras(a: var Args): Value =
  toValue(cameras())
proc c527_cameraView(a: var Args): Value =
  toValue(cameraView(key = a.argStr(0, ""), camera = a.argStr(1, ""), facing = enum_CameraFacing(a.argIdent(2), CameraFacing.cfAny), height = a.argInt(3, -1), w = a.argInt(4, 0), mirror = a.argBool(5, false), touch = a.argBool(6, true)))
proc c528_cameraPhoto(a: var Args): Value =
  cameraPhoto(key = a.argStr(0, ""), path = a.argStr(1, ""))
  Value()
proc c529_cameraCaps(a: var Args): Value =
  toValue(cameraCaps(key = a.argStr(0, "")))
proc c530_cameraZoom(a: var Args): Value =
  cameraZoom(key = a.argStr(0, ""), zoom = a.argFloat(1, 0.0))
  Value()
proc c531_cameraFlash(a: var Args): Value =
  cameraFlash(key = a.argStr(0, ""), flash = enum_CameraFlash(a.argIdent(1), CameraFlash.low))
  Value()
proc c532_cameraFocus(a: var Args): Value =
  cameraFocus(key = a.argStr(0, ""), x = a.argFloat(1, 0.0), y = a.argFloat(2, 0.0))
  Value()
proc c533_cameraExposure(a: var Args): Value =
  cameraExposure(key = a.argStr(0, ""), ev = a.argFloat(1, 0.0))
  Value()
proc c534_cameraFrame(a: var Args): Value =
  toValue(cameraFrame(key = a.argStr(0, "")))
proc c535_cameraRecord(a: var Args): Value =
  toValue(cameraRecord(key = a.argStr(0, ""), path = a.argStr(1, "")))
proc c536_cameraStop(a: var Args): Value =
  cameraStop(key = a.argStr(0, ""))
  Value()
proc c537_cameraClose(a: var Args): Value =
  cameraClose(key = a.argStr(0, ""))
  Value()
proc c538_recordSound(a: var Args): Value =
  toValue(recordSound(path = a.argStr(0, "")))
proc c539_stopRecordingSound(a: var Args): Value =
  toValue(stopRecordingSound())
proc c540_recordingSound(a: var Args): Value =
  toValue(recordingSound())
proc c541_soundLevel(a: var Args): Value =
  toValue(soundLevel())
proc c542_mediaSessionBusName(a: var Args): Value =
  toValue(mediaSessionBusName())
proc c544_mediaKeys(a: var Args): Value =
  toValue(mediaKeys())
proc c545_canSeeSessions(a: var Args): Value =
  toValue(canSeeSessions())
proc c546_askToSeeSessions(a: var Args): Value =
  askToSeeSessions()
  Value()
proc c547_mediaSessions(a: var Args): Value =
  toValue(mediaSessions())
proc c556_navBar(a: var Args): Value =
  toValue(navBar(title = a.argStr(0, ""), back = a.argStr(1, ""), action = a.argStr(2, ""), enabled = a.argBool(3, true), done = a.argBool(4, false), menu = a.argBool(5, false), cancel = a.argStr(6, ""), actionEnabled = a.argBool(7, true)))
proc c557_wheelPicker(a: var Args): Value =
  toValue(wheelPicker(items = a.argStrs(0, @[]), sel = a.vint(1), rows = a.argInt(2, 5), w = a.argInt(3, 0), enabled = a.argBool(4, true), key = a.argStr(5, ""), label = a.argStr(6, "")))
proc c560_timeWheels(a: var Args): Value =
  toValue(timeWheels(h = a.vint(0), m = a.vint(1), minuteStep = a.argInt(2, 1), hours12 = a.argBool(3, false), enabled = a.argBool(4, true)))
proc c561_quantity(a: var Args): Value =
  toValue(quantity(v = a.vint(0), lo = a.argInt(1, 0), hi = a.argInt(2, 0), step = a.argInt(3, 1), w = a.argInt(4, 0), enabled = a.argBool(5, true), label = a.argStr(6, "")))
proc c562_pageDots(a: var Args): Value =
  toValue(pageDots(page = a.vint(0), pages = a.argInt(1, 0), enabled = a.argBool(2, true), label = a.argStr(3, "Page")))
proc c563_swipeRow(a: var Args): Value =
  toValue(swipeRow(title = a.argStr(0, ""), actions = a.argStrs(1, @[]), detail = a.argStr(2, ""), glyph = a.argStr(3, ""), back = a.argColor(5, Color()), key = a.argStr(6, "")))
proc c564_actionSheet(a: var Args): Value =
  toValue(actionSheet(open = a.vbool(0), title = a.argStr(1, ""), actions = a.argStrs(2, @[]), destructive = a.argInt(3, -1), cancel = a.argStr(4, "Cancel"), message = a.argStr(5, "")))
proc c565_sideMenuBack(a: var Args): Value =
  sideMenuBack(r = a.argRect(0, Rect()))
  Value()
proc c566_sideMenuHeader(a: var Args): Value =
  sideMenuHeader(title = a.argStr(0, ""))
  Value()
proc c567_sideMenuItem(a: var Args): Value =
  toValue(sideMenuItem(title = a.argStr(0, ""), glyph = a.argStr(1, ""), detail = a.argStr(2, ""), selected = a.argBool(3, false), enabled = a.argBool(4, true), key = a.argStr(5, "")))
proc c568_navRail(a: var Args): Value =
  toValue(navRail(labels = a.argStrs(0, @[]), sel = a.vint(1), glyphs = a.argStrs(2, @[]), w = a.argInt(3, 0), badges = a.argStrs(4, @[]), key = a.argStr(5, "navrail"), transition = enum_NavTransition(a.argIdent(6), NavTransition.ptNone)))
proc c569_alertBox(a: var Args): Value =
  toValue(alertBox(open = a.vbool(0), title = a.argStr(1, ""), message = a.argStr(2, ""), buttons = a.argStrs(3, @["OK"]), cancel = a.argInt(4, -1)))
proc c570_tableRadius(a: var Args): Value =
  toValue(tableRadius())
proc c571_tableMoved(a: var Args): Value =
  toValue(tableMoved())
proc c572_tableRow(a: var Args): Value =
  toValue(tableRow(title = a.argStr(0, ""), detail = a.argStr(1, ""), accessory = enum_TableAccessory(a.argIdent(2), TableAccessory.taNone), glyph = a.argStr(3, ""), subtitle = a.argStr(4, ""), enabled = a.argBool(5, true), key = a.argStr(6, ""), tint = a.argColor(8, Color()), selected = a.argBool(9, false), count = a.argStr(10, ""), meterColor = a.argColor(12, Color())))
proc c573_checkRow(a: var Args): Value =
  toValue(checkRow(title = a.argStr(0, ""), v = a.vbool(1), detail = a.argStr(2, ""), subtitle = a.argStr(3, ""), accessory = enum_TableAccessory(a.argIdent(4), TableAccessory.taNone), flagged = a.argBool(5, false), detailColor = a.argColor(6, Color()), enabled = a.argBool(7, true), key = a.argStr(8, "")))
proc c574_tableSwitch(a: var Args): Value =
  toValue(tableSwitch(title = a.argStr(0, ""), v = a.vbool(1), glyph = a.argStr(2, ""), subtitle = a.argStr(3, ""), enabled = a.argBool(4, true), tint = a.argColor(5, Color())))
proc c575_tableButton(a: var Args): Value =
  toValue(tableButton(title = a.argStr(0, ""), destructive = a.argBool(1, false), enabled = a.argBool(2, true)))
proc c576_settingToggle(a: var Args): Value =
  toValue(settingToggle(title = a.argStr(0, ""), v = a.vbool(1), detail = a.argStr(2, ""), enabled = a.argBool(3, true)))
proc c577_settingChoice(a: var Args): Value =
  toValue(settingChoice(title = a.argStr(0, ""), options = a.argStrs(1, @[]), v = a.vint(2), detail = a.argStr(3, ""), enabled = a.argBool(4, true)))
proc c578_settingCombo(a: var Args): Value =
  toValue(settingCombo(title = a.argStr(0, ""), options = a.argStrs(1, @[]), v = a.vint(2), detail = a.argStr(3, ""), enabled = a.argBool(4, true)))
proc c579_settingSlider(a: var Args): Value =
  toValue(settingSlider(title = a.argStr(0, ""), v = a.vint(1), lo = a.argInt(2, 0), hi = a.argInt(3, 0), detail = a.argStr(4, ""), suffix = a.argStr(5, ""), enabled = a.argBool(6, true)))
proc c580_settingButtons(a: var Args): Value =
  toValue(settingButtons(title = a.argStr(0, ""), buttons = a.argStrs(1, @[]), detail = a.argStr(2, ""), enabled = a.argBool(3, true)))
proc c581_settingLink(a: var Args): Value =
  toValue(settingLink(title = a.argStr(0, ""), detail = a.argStr(1, ""), enabled = a.argBool(3, true)))
proc c582_appearanceSettings(a: var Args): Value =
  toValue(appearanceSettings())
proc c584_searchBar(a: var Args): Value =
  toValue(searchBar(s = a.vstr(0), placeholder = a.argStr(1, "Search"), cancel = a.argStr(2, "Cancel")))
proc c585_scopeBar(a: var Args): Value =
  toValue(scopeBar(scopes = a.argStrs(0, @[]), sel = a.vint(1)))
proc c587_roundButton(a: var Args): Value =
  toValue(roundButton(kind = enum_RoundKind(a.argIdent(0), RoundKind.low), label = a.argStr(1, ""), enabled = a.argBool(2, true)))
proc c588_indexBar(a: var Args): Value =
  toValue(indexBar(letters = a.argStrs(0, @[]), h = a.argInt(1, 0)))
proc c589_messageBubble(a: var Args): Value =
  messageBubble(text = a.argStr(0, ""), kind = enum_BubbleKind(a.argIdent(1), BubbleKind.bkTheirs), time = a.argStr(2, ""), maxW = a.argInt(3, 0))
  Value()
proc c590_clockFace(a: var Args): Value =
  clockFace(h = a.argInt(0, 0), m = a.argInt(1, 0), s = a.argInt(2, -1), size = a.argInt(3, 0), night = a.argBool(4, false), label = a.argStr(5, ""))
  Value()
proc c591_appIcon(a: var Args): Value =
  toValue(appIcon(glyph = a.argStr(0, ""), label = a.argStr(1, ""), tint = a.argColor(2, Color()), badge = a.argStr(3, ""), enabled = a.argBool(5, true)))
proc c592_texture(a: var Args): Value =
  texture(r = a.argRect(0, Rect()), kind = enum_Texture(a.argIdent(1), Texture.low), tint = a.argColor(2, Color()), lineH = a.argInt(3, 0))
  Value()
proc c593_slideToConfirm(a: var Args): Value =
  toValue(slideToConfirm(label = a.argStr(0, ""), key = a.argStr(1, ""), enabled = a.argBool(2, true)))
proc c594_bigButton(a: var Args): Value =
  toValue(bigButton(label = a.argStr(0, ""), tone = enum_BigTone(a.argIdent(1), BigTone.btGray), enabled = a.argBool(2, true), key = a.argStr(3, "")))
proc c595_vslider(a: var Args): Value =
  toValue(vslider(v = a.vint(0), lo = a.argInt(1, 0), hi = a.argInt(2, 0), h = a.argInt(3, 0), label = a.argStr(4, ""), enabled = a.argBool(5, true)))
proc c596_ratingStars(a: var Args): Value =
  toValue(ratingStars(v = a.vint(0), stars = a.argInt(1, 5), size = a.argInt(2, 0), enabled = a.argBool(3, true)))
proc c597_editRow(a: var Args): Value =
  toValue(editRow(title = a.argStr(0, ""), index = a.argInt(1, 0), detail = a.argStr(2, ""), subtitle = a.argStr(3, ""), glyph = a.argStr(4, ""), tint = a.argColor(5, Color()), deletable = a.argBool(7, true), movable = a.argBool(8, true), key = a.argStr(9, "")))
proc c599_largeTitle(a: var Args): Value =
  largeTitle(title = a.argStr(0, ""), subtitle = a.argStr(1, ""))
  Value()
proc c600_largeTitleShown(a: var Args): Value =
  toValue(largeTitleShown(title = a.argStr(0, "")))
proc c601_shimmer(a: var Args): Value =
  shimmer(r = a.argRect(0, Rect()), radius = a.argFloat(1, -1.0))
  Value()
proc c602_skeletonBlock(a: var Args): Value =
  skeletonBlock(w = a.argInt(0, 0), h = a.argInt(1, 0), round = a.argBool(2, false))
  Value()
proc c603_skeletonRows(a: var Args): Value =
  skeletonRows(count = a.argInt(0, 0), lines = a.argInt(1, 2), picture = a.argBool(2, true))
  Value()
proc c604_liftMenu(a: var Args): Value =
  toValue(liftMenu(r = a.argRect(0, Rect()), key = a.argStr(1, ""), actions = a.argStrs(2, @[]), destructive = a.argInt(3, -1)))
proc c605_liftedItem(a: var Args): Value =
  toValue(liftedItem())
proc c606_barcodeModules(a: var Args): Value =
  toValue(barcodeModules(kind = enum_BarcodeKind(a.argIdent(0), BarcodeKind.low), text = a.argStr(1, "")))
proc c607_barcodeBitmap(a: var Args): Value =
  toValue(barcodeBitmap(kind = enum_BarcodeKind(a.argIdent(0), BarcodeKind.low), text = a.argStr(1, ""), module = a.argInt(2, 3), height = a.argInt(3, 80), quiet = a.argInt(4, 10), dark = a.argColor(5, color(0, 0, 0)), light = a.argColor(6, color(255, 255, 255))))
proc c609_scannerView(a: var Args): Value =
  toValue(scannerView(key = a.argStr(0, ""), height = a.argInt(1, -1), qr = a.argBool(2, true), barcodes = set_BarcodeKind(a.argNames(3), {low(BarcodeKind) .. high(BarcodeKind)}), facing = enum_CameraFacing(a.argIdent(4), CameraFacing.cfBack), every = a.argInt(5, 250)))
proc c610_shelfHeading(a: var Args): Value =
  toValue(shelfHeading(title = a.argStr(0, ""), seeAll = a.argBool(1, false)))
proc c611_bigNumeral(a: var Args): Value =
  bigNumeral(r = a.argRect(0, Rect()), n = a.argInt(1, 0))
  Value()
proc c620_waitFor(a: var Args): Value =
  toValue(waitFor(key = a.argStr(0, ""), ready = a.argBool(1, false), timeoutMs = a.argInt(2, 15000), lines = a.argInt(3, 3), what = a.argStr(4, "")))
proc c621_countUpAt(a: var Args): Value =
  let first = Id(a.argInt(0, 0))
  toValue(countUpAt(id = first, value = a.argFloat(1, 0.0), ms = a.argInt(2, 700), decimals = a.argInt(3, 0), suffix = a.argStr(4, "")))
proc c622_countUp(a: var Args): Value =
  toValue(countUp(value = a.argFloat(0, 0.0), ms = a.argInt(1, 700), decimals = a.argInt(2, 0), suffix = a.argStr(3, ""), key = a.argStr(4, "")))
proc c623_beat(a: var Args): Value =
  beat(key = a.argStr(0, ""))
  Value()
proc c624_pulse(a: var Args): Value =
  toValue(pulse(key = a.argStr(0, ""), ms = a.argInt(1, 700), steps = a.argInt(2, 0)))
proc c625_cardFace(a: var Args): Value =
  cardFace(r = a.argRect(0, Rect()), radius = a.argFloat(1, -1.0), tint = a.argColor(2, Color()), elevation = a.argInt(3, 0), pressed = a.argBool(4, false))
  Value()
proc c626_cardTitleRow(a: var Args): Value =
  toValue(cardTitleRow())
proc c627_meterBar(a: var Args): Value =
  meterBar(frac = a.argFloat(0, 0.0), color = a.argColor(1, Color()), h = a.argInt(2, 0), name = a.argStr(3, ""), key = a.argStr(4, ""))
  Value()
proc c628_ringProgress(a: var Args): Value =
  toValue(ringProgress(value = a.argFloat(0, 0.0), lo = a.argFloat(1, 0.0), hi = a.argFloat(2, 1.0), size = a.argInt(3, 0), width = a.argInt(4, 0), color = a.argColor(5, Color()), innerColor = a.argColor(7, Color()), label = a.argStr(8, ""), caption = a.argStr(9, ""), name = a.argStr(10, ""), countUp = a.argBool(11, true), roundEnds = a.argBool(12, true), to = a.argColor(13, Color()), glow = a.argInt(14, 0), key = a.argStr(15, "")))
proc c629_statTile(a: var Args): Value =
  statTile(label = a.argStr(0, ""), value = a.argStr(1, ""), color = a.argColor(3, Color()), glyph = a.argStr(4, ""), key = a.argStr(5, ""))
  Value()
proc c630_statTile(a: var Args): Value =
  statTile(label = a.argStr(0, ""), value = a.argFloat(1, 0.0), decimals = a.argInt(2, 0), suffix = a.argStr(3, ""), color = a.argColor(5, Color()), glyph = a.argStr(6, ""), key = a.argStr(7, ""))
  Value()
proc c631_legendDot(a: var Args): Value =
  legendDot(color = a.argColor(0, Color()), title = a.argStr(1, ""), detail = a.argStr(2, ""), key = a.argStr(3, ""))
  Value()
proc c632_trendChart(a: var Args): Value =
  trendChart(values = a.argFloats(0, @[]), lo = a.argFloat(1, 0.0), hi = a.argFloat(2, 100.0), version = a.argInt(3, -1), h = a.argInt(4, 0), color = a.argColor(5, Color()), smooth = a.argBool(6, true), fill = a.argBool(7, true), grid = a.argInt(8, 3), points = a.argInt(9, 60), name = a.argStr(10, ""), key = a.argStr(11, ""))
  Value()
proc c633_busyBar(a: var Args): Value =
  busyBar(shown = a.argBool(0, true), h = a.argInt(1, 0), color = a.argColor(2, Color()), name = a.argStr(3, "Busy"), key = a.argStr(4, ""))
  Value()
proc c634_noticeCard(a: var Args): Value =
  noticeCard(glyph = a.argStr(0, ""), title = a.argStr(1, ""), text = a.argStr(2, ""), kind = enum_BannerKind(a.argIdent(3), BannerKind.bkInfo), key = a.argStr(4, ""))
  Value()
proc c635_sidebarRect(a: var Args): Value =
  toValue(sidebarRect())
proc c636_sidebarSwipe(a: var Args): Value =
  toValue(sidebarSwipe(page = a.vint(0), count = a.argInt(1, 0), key = a.argStr(2, "sidebar")))
proc c639_tabIndex(a: var Args): Value =
  tabIndex(n = a.argInt(0, 0))
  Value()
proc c640_accessName(a: var Args): Value =
  accessName(name = a.argStr(0, ""))
  Value()
proc c641_accessNameOr(a: var Args): Value =
  accessNameOr(name = a.argStr(0, ""))
  Value()
proc c642_space(a: var Args): Value =
  space(px = a.argInt(0, Gap), scaled = a.argBool(1, false))
  Value()
proc c643_spring(a: var Args): Value =
  spring()
  Value()
proc c644_fontSample(a: var Args): Value =
  toValue(fontSample(family = a.argStr(0, ""), style = a.argStr(1, ""), text = a.argStr(2, ""), h = a.argInt(3, 0)))
proc c645_noteFontUsed(a: var Args): Value =
  noteFontUsed(family = a.argStr(0, ""))
  Value()
proc c646_fontListOrder(a: var Args): Value =
  toValue(fontListOrder())
proc c647_fontCombo(a: var Args): Value =
  toValue(fontCombo(family = a.vstr(0), w = a.argInt(1, 0), enabled = a.argBool(2, true)))
proc c648_fontStyleCombo(a: var Args): Value =
  toValue(fontStyleCombo(family = a.argStr(0, ""), style = a.vstr(1), w = a.argInt(2, 0), enabled = a.argBool(3, true)))
proc c654_richFromHtml(a: var Args): Value =
  toValue(richFromHtml(html = a.argStr(0, "")))
proc c659_pdfPreview(a: var Args): Value =
  toValue(pdfPreview(path = a.argStr(0, ""), maxW = a.argInt(1, 512), maxH = a.argInt(2, 512)))
proc c660_openPdfView(a: var Args): Value =
  toValue(openPdfView(path = a.argStr(0, "")))
proc c662_osmTiles(a: var Args): Value =
  toValue(osmTiles())
proc c663_openTopoMap(a: var Args): Value =
  toValue(openTopoMap())
proc c664_cartoTiles(a: var Args): Value =
  toValue(cartoTiles(style = a.argStr(0, "light_all")))
proc c665_googleTiles(a: var Args): Value =
  toValue(googleTiles(key = a.argStr(0, ""), mapType = a.argStr(1, "roadmap"), language = a.argStr(2, "en-US"), region = a.argStr(3, "US")))
proc c666_azureTiles(a: var Args): Value =
  toValue(azureTiles(key = a.argStr(0, ""), tileset = a.argStr(1, "microsoft.base.road"), language = a.argStr(2, "")))
proc c667_mapboxTiles(a: var Args): Value =
  toValue(mapboxTiles(token = a.argStr(0, ""), style = a.argStr(1, "mapbox/streets-v12")))
proc c668_mapboxVector(a: var Args): Value =
  toValue(mapboxVector(token = a.argStr(0, "")))
proc c669_hereTiles(a: var Args): Value =
  toValue(hereTiles(key = a.argStr(0, ""), style = a.argStr(1, "explore.day")))
proc c670_mapTilerTiles(a: var Args): Value =
  toValue(mapTilerTiles(key = a.argStr(0, ""), map = a.argStr(1, "streets-v2")))
proc c671_mapTilerVector(a: var Args): Value =
  toValue(mapTilerVector(key = a.argStr(0, "")))
proc c672_protomapsVector(a: var Args): Value =
  toValue(protomapsVector(key = a.argStr(0, "")))
proc c673_esriTiles(a: var Args): Value =
  toValue(esriTiles(service = a.argStr(0, "World_Street_Map"), token = a.argStr(1, "")))
proc c674_tomTomTiles(a: var Args): Value =
  toValue(tomTomTiles(key = a.argStr(0, ""), layer = a.argStr(1, "basic"), style = a.argStr(2, "main")))
proc c675_stadiaTiles(a: var Args): Value =
  toValue(stadiaTiles(key = a.argStr(0, ""), style = a.argStr(1, "alidade_smooth")))
proc c676_amapTiles(a: var Args): Value =
  toValue(amapTiles(satellite = a.argBool(0, false), language = a.argStr(1, "zh_cn")))
proc c677_tencentTiles(a: var Args): Value =
  toValue(tencentTiles())
proc c678_tiandituTiles(a: var Args): Value =
  toValue(tiandituTiles(key = a.argStr(0, ""), layer = a.argStr(1, "vec")))
proc c679_pmtilesSource(a: var Args): Value =
  toValue(pmtilesSource(path = a.argStr(0, ""), attribution = a.argStr(2, "© OpenStreetMap contributors")))
proc c680_mbtilesSource(a: var Args): Value =
  toValue(mbtilesSource(path = a.argStr(0, ""), attribution = a.argStr(2, "© OpenStreetMap contributors")))
proc c681_folderSource(a: var Args): Value =
  toValue(folderSource(dir = a.argStr(0, ""), ext = a.argStr(1, "png"), maxZoom = a.argInt(2, 18), attribution = a.argStr(3, "")))
proc c682_tileJsonSource(a: var Args): Value =
  toValue(tileJsonSource(url = a.argStr(0, "")))
proc c683_mapKitPage(a: var Args): Value =
  toValue(mapKitPage(token = a.argStr(0, ""), lat = a.argFloat(1, 0.0), lon = a.argFloat(2, 0.0), zoomMeters = a.argFloat(3, 5000.0)))
proc c684_googleMapsPage(a: var Args): Value =
  toValue(googleMapsPage(key = a.argStr(0, ""), lat = a.argFloat(1, 0.0), lon = a.argFloat(2, 0.0), zoom = a.argInt(3, 12)))
proc c685_quadkey(a: var Args): Value =
  toValue(quadkey(z = a.argInt(0, 0), x = a.argInt(1, 0), y = a.argInt(2, 0)))
proc c687_loadingTiles(a: var Args): Value =
  toValue(loadingTiles())
proc c688_clearTileCache(a: var Args): Value =
  clearTileCache(disk = a.argBool(0, false))
  Value()
proc c695_tilesIn(a: var Args): Value =
  toValue(tilesIn(south = a.argFloat(0, 0.0), west = a.argFloat(1, 0.0), north = a.argFloat(2, 0.0), east = a.argFloat(3, 0.0), minZoom = a.argInt(4, 0), maxZoom = a.argInt(5, 0)))
proc c698_geoJsonShapes(a: var Args): Value =
  toValue(geoJsonShapes(text = a.argStr(0, ""), color = a.argColor(1, Color()), fill = a.argColor(2, Color())))
proc c699_readGltf(a: var Args): Value =
  toValue(readGltf(json = a.argStr(0, ""), bin = a.argStr(1, ""), baseDir = a.argStr(2, "")))
proc c700_readGlb(a: var Args): Value =
  toValue(readGlb(data = a.argStr(0, ""), baseDir = a.argStr(1, "")))
proc c701_loadGltf(a: var Args): Value =
  toValue(loadGltf(path = a.argStr(0, "")))
proc c702_blendToGlb(a: var Args): Value =
  toValue(blendToGlb(blend = a.argStr(0, ""), glb = a.argStr(1, "")))
proc c703_loadModel3(a: var Args): Value =
  toValue(loadModel3(path = a.argStr(0, "")))
proc c705_cameras(a: var Args): Value =
  toValue(cameras())
proc c706_cameraView(a: var Args): Value =
  toValue(cameraView(key = a.argStr(0, ""), camera = a.argStr(1, ""), facing = enum_CameraFacing(a.argIdent(2), CameraFacing.cfAny), height = a.argInt(3, -1), w = a.argInt(4, 0), mirror = a.argBool(5, false), touch = a.argBool(6, true)))
proc c707_cameraPhoto(a: var Args): Value =
  cameraPhoto(key = a.argStr(0, ""), path = a.argStr(1, ""))
  Value()
proc c708_cameraCaps(a: var Args): Value =
  toValue(cameraCaps(key = a.argStr(0, "")))
proc c709_cameraZoom(a: var Args): Value =
  cameraZoom(key = a.argStr(0, ""), zoom = a.argFloat(1, 0.0))
  Value()
proc c710_cameraFlash(a: var Args): Value =
  cameraFlash(key = a.argStr(0, ""), flash = enum_CameraFlash(a.argIdent(1), CameraFlash.low))
  Value()
proc c711_cameraFocus(a: var Args): Value =
  cameraFocus(key = a.argStr(0, ""), x = a.argFloat(1, 0.0), y = a.argFloat(2, 0.0))
  Value()
proc c712_cameraExposure(a: var Args): Value =
  cameraExposure(key = a.argStr(0, ""), ev = a.argFloat(1, 0.0))
  Value()
proc c713_cameraFrame(a: var Args): Value =
  toValue(cameraFrame(key = a.argStr(0, "")))
proc c714_cameraRecord(a: var Args): Value =
  toValue(cameraRecord(key = a.argStr(0, ""), path = a.argStr(1, "")))
proc c715_cameraStop(a: var Args): Value =
  cameraStop(key = a.argStr(0, ""))
  Value()
proc c716_cameraClose(a: var Args): Value =
  cameraClose(key = a.argStr(0, ""))
  Value()
proc c717_recordSound(a: var Args): Value =
  toValue(recordSound(path = a.argStr(0, "")))
proc c718_stopRecordingSound(a: var Args): Value =
  toValue(stopRecordingSound())
proc c719_recordingSound(a: var Args): Value =
  toValue(recordingSound())
proc c720_soundLevel(a: var Args): Value =
  toValue(soundLevel())
proc c721_mediaSessionBusName(a: var Args): Value =
  toValue(mediaSessionBusName())
proc c723_mediaKeys(a: var Args): Value =
  toValue(mediaKeys())
proc c724_canSeeSessions(a: var Args): Value =
  toValue(canSeeSessions())
proc c725_askToSeeSessions(a: var Args): Value =
  askToSeeSessions()
  Value()
proc c726_mediaSessions(a: var Args): Value =
  toValue(mediaSessions())
proc c738_barcodeModules(a: var Args): Value =
  toValue(barcodeModules(kind = enum_BarcodeKind(a.argIdent(0), BarcodeKind.low), text = a.argStr(1, "")))
proc c739_barcodeBitmap(a: var Args): Value =
  toValue(barcodeBitmap(kind = enum_BarcodeKind(a.argIdent(0), BarcodeKind.low), text = a.argStr(1, ""), module = a.argInt(2, 3), height = a.argInt(3, 80), quiet = a.argInt(4, 10), dark = a.argColor(5, color(0, 0, 0)), light = a.argColor(6, color(255, 255, 255))))
proc c741_scannerView(a: var Args): Value =
  toValue(scannerView(key = a.argStr(0, ""), height = a.argInt(1, -1), qr = a.argBool(2, true), barcodes = set_BarcodeKind(a.argNames(3), {low(BarcodeKind) .. high(BarcodeKind)}), facing = enum_CameraFacing(a.argIdent(4), CameraFacing.cfBack), every = a.argInt(5, 250)))
proc c742_bringForward(a: var Args): Value =
  bringForward()
  Value()
proc c743_takeLink(a: var Args): Value =
  toValue(takeLink())
proc c744_singleInstance(a: var Args): Value =
  toValue(singleInstance(id = a.argStr(0, "")))
proc c745_registerLinks(a: var Args): Value =
  toValue(registerLinks(schemes = a.argStrs(0, @[]), app = a.argStr(1, "")))
proc c746_canUnlock(a: var Args): Value =
  toValue(canUnlock())
proc c747_askUnlock(a: var Args): Value =
  toValue(askUnlock(reason = a.argStr(0, ""), title = a.argStr(1, "Confirm it is you")))
proc c748_unlockAnswer(a: var Args): Value =
  toValue(unlockAnswer())
proc c749_startMotion(a: var Args): Value =
  toValue(startMotion())
proc c750_stopMotion(a: var Args): Value =
  stopMotion()
  Value()
proc c751_motion(a: var Args): Value =
  toValue(motion())
proc c752_shaken(a: var Args): Value =
  toValue(shaken())
proc c753_pictureInPicture(a: var Args): Value =
  toValue(pictureInPicture(aspectW = a.argInt(0, 0), aspectH = a.argInt(1, 0)))
proc c754_isTv(a: var Args): Value =
  toValue(isTv())
proc c755_setAutoPip(a: var Args): Value =
  setAutoPip(on = a.argBool(0, false), aspectW = a.argInt(1, 16), aspectH = a.argInt(2, 9))
  Value()
proc c756_pipChanged(a: var Args): Value =
  toValue(pipChanged())
proc c757_inPictureInPicture(a: var Args): Value =
  toValue(inPictureInPicture())
proc c758_dragToApps(a: var Args): Value =
  toValue(dragToApps(paths = a.argStrs(0, @[]), text = a.argStr(1, "")))
proc c759_droppedFromApps(a: var Args): Value =
  toValue(droppedFromApps())
proc c760_storeStart(a: var Args): Value =
  toValue(storeStart())
proc c761_storeProducts(a: var Args): Value =
  toValue(storeProducts(ids = a.argStrs(0, @[]), subscriptions = a.argBool(1, false)))
proc c762_storeBuy(a: var Args): Value =
  toValue(storeBuy(id = a.argStr(0, "")))
proc c764_storeOwned(a: var Args): Value =
  toValue(storeOwned(subscriptions = a.argBool(0, false)))
proc c765_storeEvent(a: var Args): Value =
  toValue(storeEvent())
proc c770_picturesDecoded(a: var Args): Value =
  toValue(picturesDecoded())
proc c771_picturesFailed(a: var Args): Value =
  toValue(picturesFailed())
proc c772_picturesFailedText(a: var Args): Value =
  toValue(picturesFailedText())
proc c773_pictureError(a: var Args): Value =
  toValue(pictureError(src = a.argStr(0, "")))
proc c774_failKind(a: var Args): Value =
  toValue(failKind(why = a.argStr(0, ""), src = a.argStr(1, "")))
proc c775_keptPictureBytes(a: var Args): Value =
  toValue(keptPictureBytes())
proc c776_dropPictures(a: var Args): Value =
  dropPictures()
  Value()
proc c777_pictureBitmap(a: var Args): Value =
  toValue(pictureBitmap(src = a.argStr(0, ""), w = a.argInt(1, 0), h = a.argInt(2, 0), fit = enum_PictureFit(a.argIdent(3), PictureFit.pfCover), fullColor = a.argBool(4, false), keep = a.argBool(5, false)))
proc c778_pictureBitmap(a: var Args): Value =
  toValue(pictureBitmap(src = a.argStr(0, ""), place = a.argRect(1, Rect()), fit = enum_PictureFit(a.argIdent(2), PictureFit.pfCover), fullColor = a.argBool(3, false), keep = a.argBool(4, false)))
proc c779_pictureFailed(a: var Args): Value =
  toValue(pictureFailed(src = a.argStr(0, ""), w = a.argInt(1, 0), h = a.argInt(2, 0), fit = enum_PictureFit(a.argIdent(3), PictureFit.pfCover), fullColor = a.argBool(4, false)))
proc c780_pictureAt(a: var Args): Value =
  toValue(pictureAt(r = a.argRect(0, Rect()), src = a.argStr(1, ""), fit = enum_PictureFit(a.argIdent(2), PictureFit.pfCover), round = a.argBool(3, false), dark = a.argStr(4, ""), fullColor = a.argBool(5, false)))
proc c781_picture(a: var Args): Value =
  toValue(picture(src = a.argStr(0, ""), w = a.argInt(1, 0), h = a.argInt(2, 0), dark = a.argStr(3, ""), fit = enum_PictureFit(a.argIdent(4), PictureFit.pfCover), round = a.argBool(5, false), ratio = a.argFloat(6, 0.0), fullColor = a.argBool(7, false)))
proc c782_listVideoPlaying(a: var Args): Value =
  toValue(listVideoPlaying())
proc c783_listVideo(a: var Args): Value =
  toValue(listVideo(path = a.argStr(0, ""), h = a.argInt(1, 0), key = a.argStr(2, ""), muted = a.argBool(3, true)))
proc c784_gameView(a: var Args): Value =
  toValue(gameView())
proc c785_gameScreen(a: var Args): Value =
  toValue(gameScreen(w = a.argInt(0, 0), h = a.argInt(1, 0), bg = a.argColor(2, color(0, 0, 0)), bars = a.argColor(3, color(0, 0, 0)), fill = a.argBool(4, true)))
proc c786_gameRect(a: var Args): Value =
  toValue(gameRect(x = a.argFloat(0, 0.0), y = a.argFloat(1, 0.0), w = a.argFloat(2, 0.0), h = a.argFloat(3, 0.0), fixed = a.argBool(4, false)))
proc c787_gamePoint(a: var Args): Value =
  toValue(gamePoint(px = a.argInt(0, 0), py = a.argInt(1, 0), fixed = a.argBool(2, false)))
proc c788_follow(a: var Args): Value =
  follow(x = a.argFloat(0, 0.0), y = a.argFloat(1, 0.0), worldW = a.argFloat(2, 0.0), worldH = a.argFloat(3, 0.0), ease = a.argFloat(4, 1.0))
  Value()
proc c789_stepSeconds(a: var Args): Value =
  toValue(stepSeconds())
proc c790_animFrame(a: var Args): Value =
  toValue(animFrame(first = a.argInt(0, 0), count = a.argInt(1, 0), fps = a.argFloat(2, 0.0), loop = a.argBool(3, true), startMs = a.argFloat(4, 0.0)))
proc c791_held(a: var Args): Value =
  toValue(held(k = enum_KeyCode(a.argIdent(0), KeyCode.low)))
proc c792_pressed(a: var Args): Value =
  toValue(pressed(k = enum_KeyCode(a.argIdent(0), KeyCode.low)))
proc c798_pad(a: var Args): Value =
  toValue(pad(i = a.argInt(0, 0)))
proc c799_padPressed(a: var Args): Value =
  toValue(padPressed(b = enum_PadButton(a.argIdent(0), PadButton.low), i = a.argInt(1, 0)))
proc c805_tileLayer(a: var Args): Value =
  toValue(tileLayer(cols = a.argInt(0, 0), rows = a.argInt(1, 0), size = a.argInt(2, 0), fill = a.argInt(3, -1)))
proc c812_circlesMeet(a: var Args): Value =
  toValue(circlesMeet(ax = a.argFloat(0, 0.0), ay = a.argFloat(1, 0.0), ar = a.argFloat(2, 0.0), bx = a.argFloat(3, 0.0), by = a.argFloat(4, 0.0), br = a.argFloat(5, 0.0)))
proc c820_loadLottie(a: var Args): Value =
  toValue(loadLottie(text = a.argStr(0, "")))
proc c821_readLottie(a: var Args): Value =
  toValue(readLottie(path = a.argStr(0, "")))
proc c827_shelfHeading(a: var Args): Value =
  toValue(shelfHeading(title = a.argStr(0, ""), seeAll = a.argBool(1, false)))
proc c828_bigNumeral(a: var Args): Value =
  bigNumeral(r = a.argRect(0, Rect()), n = a.argInt(1, 0))
  Value()
proc c837_waitFor(a: var Args): Value =
  toValue(waitFor(key = a.argStr(0, ""), ready = a.argBool(1, false), timeoutMs = a.argInt(2, 15000), lines = a.argInt(3, 3), what = a.argStr(4, "")))
proc c843_speedLogRecording(a: var Args): Value =
  toValue(speedLogRecording())
proc c844_startSpeedLog(a: var Args): Value =
  startSpeedLog()
  Value()
proc c845_stopSpeedLog(a: var Args): Value =
  stopSpeedLog()
  Value()
proc c846_speedLogNote(a: var Args): Value =
  speedLogNote(line = a.argStr(0, ""))
  Value()
proc c847_speedLogText(a: var Args): Value =
  toValue(speedLogText())
proc c848_speedLog(a: var Args): Value =
  speedLog()
  Value()

# ---- the blocks ----

proc b2_onMaterial(a: var Args; bodies: seq[proc () {.closure.}]) =
  onMaterial(accent = a.argColor(0, Color())):
    bodies[0]()
proc b3_materialCard(a: var Args; bodies: seq[proc () {.closure.}]) =
  materialCard(accent = a.argColor(0, Color())):
    bodies[0]()
proc b5_group(a: var Args; bodies: seq[proc () {.closure.}]) =
  group(title = a.argStr(0, "")):
    bodies[0]()
proc b6_group(a: var Args; bodies: seq[proc () {.closure.}]) =
  group(title = a.argStr(0, ""), look = enum_GroupLook(a.argIdent(1), GroupLook.low)):
    bodies[0]()
proc b7_tabs(a: var Args; bodies: seq[proc () {.closure.}]) =
  tabs(sel = a.vint(0), labels = a.argStrs(1, @[])):
    bodies[0]()
proc b8_tabs(a: var Args; bodies: seq[proc () {.closure.}]) =
  tabs(sel = a.vint(0), labels = a.argStrs(1, @[]), sameHeight = a.argBool(2, false)):
    bodies[0]()
proc b9_scrollPanel(a: var Args; bodies: seq[proc () {.closure.}]) =
  scrollPanel(height = a.argInt(0, 0)):
    bodies[0]()
proc b10_panel(a: var Args; bodies: seq[proc () {.closure.}]) =
  panel():
    bodies[0]()
proc b11_panel(a: var Args; bodies: seq[proc () {.closure.}]) =
  panel(height = a.argInt(0, 0)):
    bodies[0]()
proc b12_pane(a: var Args; bodies: seq[proc () {.closure.}]) =
  pane(height = a.argInt(0, 0)):
    bodies[0]()
proc b13_menubar(a: var Args; bodies: seq[proc () {.closure.}]) =
  menubar():
    bodies[0]()
proc b14_menu(a: var Args; bodies: seq[proc () {.closure.}]) =
  menu(title = a.argStr(0, "")):
    bodies[0]()
proc b15_submenu(a: var Args; bodies: seq[proc () {.closure.}]) =
  submenu(label = a.argStr(0, "")):
    bodies[0]()
proc b16_contextMenu(a: var Args; bodies: seq[proc () {.closure.}]) =
  contextMenu():
    bodies[0]()
proc b17_popupMenu(a: var Args; bodies: seq[proc () {.closure.}]) =
  popupMenu(key = a.argStr(0, "")):
    bodies[0]()
proc b18_toolbar(a: var Args; bodies: seq[proc () {.closure.}]) =
  toolbar():
    bodies[0]()
proc b19_statusRow(a: var Args; bodies: seq[proc () {.closure.}]) =
  statusRow():
    bodies[0]()
proc b20_dialog(a: var Args; bodies: seq[proc () {.closure.}]) =
  dialog(open = a.vbool(0), title = a.argStr(1, ""), width = a.argInt(2, 0)):
    bodies[0]()
proc b21_window(a: var Args; bodies: seq[proc () {.closure.}]) =
  window(open = a.vbool(0), title = a.argStr(1, ""), w = a.argInt(2, 0), h = a.argInt(3, 0)):
    bodies[0]()
proc b22_tree(a: var Args; bodies: seq[proc () {.closure.}]) =
  tree(sel = a.vstr(0), rows = a.argInt(1, 0)):
    bodies[0]()
proc b23_branch(a: var Args; bodies: seq[proc () {.closure.}]) =
  branch(label = a.argStr(0, ""), expanded = a.vbool(1)):
    bodies[0]()
proc b25_split(a: var Args; bodies: seq[proc () {.closure.}]) =
  split(pos = a.vint(0), height = a.argInt(1, 0), left = (bodies[0]()), right = (bodies[1]()))
proc b26_vsplit(a: var Args; bodies: seq[proc () {.closure.}]) =
  vsplit(pos = a.vint(0), height = a.argInt(1, 0), upper = (bodies[0]()), lower = (bodies[1]()))
proc b27_sidePane(a: var Args; bodies: seq[proc () {.closure.}]) =
  sidePane(show = a.argBool(0, false), paneW = a.vint(1), paneH = a.vint(2), main = (bodies[0]()), pane = (bodies[1]()))
proc b28_field(a: var Args; bodies: seq[proc () {.closure.}]) =
  field(caption = a.argStr(0, "")):
    bodies[0]()
proc b29_form(a: var Args; bodies: seq[proc () {.closure.}]) =
  form(labelWidth = a.argInt(0, 0)):
    bodies[0]()
proc b30_expander(a: var Args; bodies: seq[proc () {.closure.}]) =
  expander(label = a.argStr(0, ""), open = a.vbool(1)):
    bodies[0]()
proc b32_card(a: var Args; bodies: seq[proc () {.closure.}]) =
  card(title = a.argStr(0, "")):
    bodies[0]()
proc b33_navPages(a: var Args; bodies: seq[proc () {.closure.}]) =
  navPages(page = a.argInt(0, 0)):
    bodies[0]()
proc b34_wizard(a: var Args; bodies: seq[proc () {.closure.}]) =
  discard wizard(open = a.vbool(0), title = a.argStr(1, ""), step = a.vint(2), steps = a.argStrs(3, @[]), width = a.argInt(4, 0)):
    bodies[0]()
proc b35_propertySheet(a: var Args; bodies: seq[proc () {.closure.}]) =
  discard propertySheet(open = a.vbool(0), title = a.argStr(1, ""), page = a.vint(2), pages = a.argStrs(3, @[]), width = a.argInt(4, 0), changed = a.vbool(5)):
    bodies[0]()
proc b36_mdiArea(a: var Args; bodies: seq[proc () {.closure.}]) =
  mdiArea(height = a.argInt(0, 0)):
    bodies[0]()
proc b37_mdiArea(a: var Args; bodies: seq[proc () {.closure.}]) =
  mdiArea(height = a.argInt(0, 0), key = a.argStr(1, "")):
    bodies[0]()
proc b39_kpiRow(a: var Args; bodies: seq[proc () {.closure.}]) =
  kpiRow(minW = a.argInt(0, 0)):
    bodies[0]()
proc b40_kpiRow(a: var Args; bodies: seq[proc () {.closure.}]) =
  kpiRow():
    bodies[0]()
proc b42_canvas2d(a: var Args; bodies: seq[proc () {.closure.}]) =
  canvas2d(ctx = ctx, w = a.argInt(1, 0), h = a.argInt(2, 0)):
    bodies[0]()
proc b44_wheelGroup(a: var Args; bodies: seq[proc () {.closure.}]) =
  wheelGroup():
    bodies[0]()
proc b45_modalSheet(a: var Args; bodies: seq[proc () {.closure.}]) =
  discard modalSheet(open = a.vbool(0), title = a.argStr(1, "")):
    bodies[0]()
proc b46_bottomSheet(a: var Args; bodies: seq[proc () {.closure.}]) =
  bottomSheet(open = a.vbool(0), title = a.argStr(1, "")):
    bodies[0]()
proc b47_popover(a: var Args; bodies: seq[proc () {.closure.}]) =
  popover(open = a.vbool(0), anchor = a.argRect(1, Rect()), width = a.argInt(2, 0)):
    bodies[0]()
proc b48_sideMenu(a: var Args; bodies: seq[proc () {.closure.}]) =
  sideMenu(open = a.vbool(0), width = a.argInt(1, 0)):
    bodies[0]()
proc b49_tableGroup(a: var Args; bodies: seq[proc () {.closure.}]) =
  tableGroup(header = a.argStr(0, ""), footer = a.argStr(1, "")):
    bodies[0]()
proc b50_tableGroup(a: var Args; bodies: seq[proc () {.closure.}]) =
  tableGroup(header = a.argStr(0, "")):
    bodies[0]()
proc b51_editTableGroup(a: var Args; bodies: seq[proc () {.closure.}]) =
  editTableGroup(header = a.argStr(0, ""), editing = a.argBool(1, false)):
    bodies[0]()
proc b52_growing(a: var Args; bodies: seq[proc () {.closure.}]) =
  growing(key = a.argStr(0, ""), src = a.argRect(1, Rect())):
    bodies[0]()
proc b53_risen(a: var Args; bodies: seq[proc () {.closure.}]) =
  risen(i = a.argInt(0, 0)):
    bodies[0]()
proc b55_surfaceCard(a: var Args; bodies: seq[proc () {.closure.}]) =
  surfaceCard():
    bodies[0]()
proc b56_surfaceCard(a: var Args; bodies: seq[proc () {.closure.}]) =
  surfaceCard(title = a.argStr(0, "")):
    bodies[0]()
proc b57_cardTrailing(a: var Args; bodies: seq[proc () {.closure.}]) =
  cardTrailing():
    bodies[0]()
proc b58_sidebar(a: var Args; bodies: seq[proc () {.closure.}]) =
  sidebar(open = a.vbool(0), width = a.vint(1)):
    bodies[0]()
proc b59_peekWindow(a: var Args; bodies: seq[proc () {.closure.}]) =
  peekWindow(open = a.vbool(0), expanded = a.vbool(1), title = a.argStr(2, "")):
    bodies[0]()
proc b60_withId(a: var Args; bodies: seq[proc () {.closure.}]) =
  withId(key = a.argStr(0, "")):
    bodies[0]()
proc b61_area(a: var Args; bodies: seq[proc () {.closure.}]) =
  area(key = a.argStr(0, "")):
    bodies[0]()
proc b62_row(a: var Args; bodies: seq[proc () {.closure.}]) =
  row():
    bodies[0]()
proc b63_row(a: var Args; bodies: seq[proc () {.closure.}]) =
  row(widths = a.argInts(0, @[])):
    bodies[0]()
proc b64_rowPx(a: var Args; bodies: seq[proc () {.closure.}]) =
  rowPx(widths = a.argInts(0, @[])):
    bodies[0]()
proc b65_col(a: var Args; bodies: seq[proc () {.closure.}]) =
  col():
    bodies[0]()
proc b66_col(a: var Args; bodies: seq[proc () {.closure.}]) =
  col(width = a.argInt(0, 0)):
    bodies[0]()
proc b67_adaptive(a: var Args; bodies: seq[proc () {.closure.}]) =
  adaptive(minW = a.argInt(0, 0)):
    bodies[0]()

proc initRegistry*() =
  ## Fills the tables (once, when the designer starts).
  if controls.len > 0: return
  controls.mgetOrPut("goodColor", Control(name: "goodColor", module: "widgets", doc: "The scheme's colour of \"all is well\" (Theme.good, else a green that shows on its window).")).overloads.add Overload(params: @[], returns: "Color", call: c0_goodColor)
  controls.mgetOrPut("warnColor", Control(name: "warnColor", module: "widgets", doc: "... of \"take care\" (Theme.warn, else an amber).")).overloads.add Overload(params: @[], returns: "Color", call: c1_warnColor)
  controls.mgetOrPut("badColor", Control(name: "badColor", module: "widgets", doc: "... of \"something is wrong\" (Theme.bad, else a red).")).overloads.add Overload(params: @[], returns: "Color", call: c2_badColor)
  controls.mgetOrPut("infoColor", Control(name: "infoColor", module: "widgets", doc: "... of \"for your information\" (Theme.info, else a blue).")).overloads.add Overload(params: @[], returns: "Color", call: c3_infoColor)
  controls.mgetOrPut("goodBack", Control(name: "goodBack", module: "widgets", doc: "The pale green behind text that says all is well: a cell, a strip (Theme.goodBack, else the window a fifth of the way to goodColor).")).overloads.add Overload(params: @[], returns: "Color", call: c4_goodBack)
  controls.mgetOrPut("warnBack", Control(name: "warnBack", module: "widgets", doc: "... behind \"take care\".")).overloads.add Overload(params: @[], returns: "Color", call: c5_warnBack)
  controls.mgetOrPut("badBack", Control(name: "badBack", module: "widgets", doc: "... behind \"something is wrong\".")).overloads.add Overload(params: @[], returns: "Color", call: c6_badBack)
  controls.mgetOrPut("infoBack", Control(name: "infoBack", module: "widgets", doc: "... behind \"for your information\".")).overloads.add Overload(params: @[], returns: "Color", call: c7_infoBack)
  controls.mgetOrPut("accentColor", Control(name: "accentColor", module: "widgets", doc: "The face of the button that matters most (Theme.accent, else the highlight's).")).overloads.add Overload(params: @[], returns: "Color", call: c8_accentColor)
  controls.mgetOrPut("accentInk", Control(name: "accentInk", module: "widgets", doc: "... and its text (Theme.accentText, else the highlight's text).")).overloads.add Overload(params: @[], returns: "Color", call: c9_accentInk)
  controls.mgetOrPut("accentTheme", Control(name: "accentTheme", module: "widgets", doc: "The scheme with a button's face, edges and text in the accent's colours: what button(accent = true) is drawn in (withTheme).")).overloads.add Overload(params: @[], returns: "Theme", call: c10_accentTheme)
  controls.mgetOrPut("onMaterialNow", Control(name: "onMaterialNow", module: "widgets", doc: "The controls drawn on a pane of the glass material now (onMaterial), in the Glass look.")).overloads.add Overload(params: @[], returns: "bool", call: c11_onMaterialNow)
  controls.mgetOrPut("flatVeil", Control(name: "flatVeil", module: "widgets", doc: "Harmony: the face of a button, a field, a track -- the text's color, a little of it, over what it is on: a gray on a light window or card, a lighter gray on a dark one; more of it under the pointer and pressed.")).overloads.add Overload(params: @[Param(name: "pressed", typ: "bool", default: "false", kind: kBool), Param(name: "hot", typ: "bool", default: "false", kind: kBool)], returns: "Color", call: c12_flatVeil)
  controls.mgetOrPut("flatInk", Control(name: "flatInk", module: "widgets", doc: "Harmony: the color of a label in the highlight -- a button's, a chosen place's: the highlight, a little lighter on a dark window so it reads there.")).overloads.add Overload(params: @[], returns: "Color", call: c13_flatInk)
  controls.mgetOrPut("contrastOf", Control(name: "contrastOf", module: "widgets", doc: "How well a reads on b: WCAG's contrast ratio, 1 (none) .. 21 (black on white); 4.5 is enough for text, 3 for large text and icons.")).overloads.add Overload(params: @[Param(name: "a", typ: "Color", default: "", kind: kColor), Param(name: "b", typ: "Color", default: "", kind: kColor)], returns: "float", call: c14_contrastOf)
  controls.mgetOrPut("flatChosen", Control(name: "flatChosen", module: "widgets", doc: "Harmony: the color of the place chosen in a tab bar or a rail -- the accent, darker on a light window (lighter on a dark one) until it reads clearly there (4.5:1), so where you are shows at a glance whatever the scheme (0.92).")).overloads.add Overload(params: @[], returns: "Color", call: c15_flatChosen)
  controls.mgetOrPut("readableAccent", Control(name: "readableAccent", module: "widgets", doc: "The accent (accentColor) as words or a glyph on bg read it: darker on a light bg, lighter on a dark one, until it reads clearly there (ratio to 1, 4.5: text's) -- a chosen chip's label, a link on a card (0.93).")).overloads.add Overload(params: @[Param(name: "bg", typ: "Color", default: "", kind: kColor), Param(name: "ratio", typ: "float", default: "4.5", kind: kFloat)], returns: "Color", call: c16_readableAccent)
  controls.mgetOrPut("secondaryText", Control(name: "secondaryText", module: "widgets", doc: "The color of secondary words -- a detail under a title, a date, a count, a hint in an empty box, an axis's name --: the text's moved toward the window only as far as reading allows, 4.5 to 1 on both the window and the fields (7 with moreContrast), in every scheme (0.95). The grayed text (Theme.gray) is for what can't be used now.")).overloads.add Overload(params: @[], returns: "Color", call: c17_secondaryText)
  controls.mgetOrPut("goodInk", Control(name: "goodInk", module: "widgets", doc: "The scheme's green as words -- \"Paid\", \"Saved\", a figure gone up --: darker on a light field, lighter on a dark one, until it reads there (4.5 to 1), 0.95.")).overloads.add Overload(params: @[], returns: "Color", call: c18_goodInk)
  controls.mgetOrPut("motionMs", Control(name: "motionMs", module: "widgets", doc: "How long a control's change takes in the phone looks -- the focus ring coming, a check box's mark, a chip chosen (MobileStyle.motion: 140 ms): 0 at once, when it is asked so or less movement is (smoothScrolling off).")).overloads.add Overload(params: @[], returns: "int", call: c19_motionMs)
  controls.mgetOrPut("motionFor", Control(name: "motionFor", module: "widgets", doc: "How long a movement of kind k takes in the phone looks, ms: a press 140, a state 200, a popover 260, a page 450 -- MobileStyle.motion scales them (it is a press's); leaving: two thirds of it, as what goes leaves faster than it came. 0: at once (less movement asked).")).overloads.add Overload(params: @[Param(name: "k", typ: "MotionKind", default: "", kind: kEnum), Param(name: "leaving", typ: "bool", default: "false", kind: kBool)], returns: "int", call: c20_motionFor)
  controls.mgetOrPut("lookGap", Control(name: "lookGap", module: "widgets", doc: "The room between a field's label, its box and its caption (MobileStyle.gap: 6 design pixels in the phone looks, 4 in the 3.1 look).")).overloads.add Overload(params: @[], returns: "int", call: c21_lookGap)
  controls.mgetOrPut("smoothShape", Control(name: "smoothShape", module: "widgets", doc: "A corner of rad as the phone looks draw it: a card's smoothed -- its curve running on into its sides, a squircle's, as round as the arc it replaces looks (MobileStyle.smoothing, 0.6) --, a capsule's ends round. Gloss keeps the arcs of its time; the 3.1 look draws none.")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "rad", typ: "float", default: "", kind: kFloat)], returns: "tuple[rad: float, smooth: bool]", call: c22_smoothShape)
  controls.mgetOrPut("liftedFace", Control(name: "liftedFace", module: "widgets", doc: "Glass: a surface drawn with shadows, not a line round it (0.93) -- a soft shadow under it, half a design pixel down (lift); face in it (shade: lit from above, a raised one); along its top inside a line of light -- of shadow on a sunk one, a field, cut in; on a dark window a soft glow, both. pressed: no shadow, the line a shadow. A light face on a light window gets a faint line round it, so it stil")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "face", typ: "Color", default: "", kind: kColor), Param(name: "radius", typ: "float", default: "-1.0", kind: kFloat), Param(name: "sunk", typ: "bool", default: "false", kind: kBool), Param(name: "pressed", typ: "bool", default: "false", kind: kBool), Param(name: "shade", typ: "bool", default: "true", kind: kBool), Param(name: "lift", typ: "bool", default: "true", kind: kBool)], returns: "", call: c23_liftedFace)
  controls.mgetOrPut("pictureEdge", Control(name: "pictureEdge", module: "widgets", doc: "A faint line just inside a picture (0.94), in the phone looks: black at a tenth on a light window, white at a tenth on a dark one -- so a photo's pale sky or dark night keeps its edge on a page of its own color. The kit's pictures have it (pictureBox, the file views' thumbnails); one an app draws itself gets it from here. The 3.1 look frames its pictures.")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "radius", typ: "float", default: "0.0", kind: kFloat)], returns: "", call: c24_pictureEdge)
  controls.mgetOrPut("focusHalo", Control(name: "focusHalo", module: "widgets", doc: "The ring round what has the keys, in the phone looks (0.93): outside it, apart from it -- 2 design pixels, 2 wide (MobileStyle.focusGap, focusWidth; gap the caller's) -- in the text's color, black on a light window and white on a dark one (Harmony and Gloss: the highlight's; MobileStyle.focusRing, ink: one of the app's), moving out to its place as the focus comes.")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "radius", typ: "float", default: "-1.0", kind: kFloat), Param(name: "ink", typ: "Color", default: "Color()", kind: kColor), Param(name: "gap", typ: "int", default: "-1", kind: kInt)], returns: "", call: c25_focusHalo)
  controls.mgetOrPut("fieldRadius", Control(name: "fieldRadius", module: "widgets", doc: "The corners of a text box, a list, a field of r as the look draws it: the phone looks' line of text a capsule (Gloss's rounded 6), a bigger one a card's; the 3.1 look's square.")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect)], returns: "float", call: c26_fieldRadius)
  controls.mgetOrPut("textInset", Control(name: "textInset", module: "widgets", doc: "How far in from its side a line of text box r starts its text (and its hint): in a phone look's capsule a third of its height (0.93), else a few pixels.")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect)], returns: "int", call: c27_textInset)
  controls.mgetOrPut("capPad", Control(name: "capPad", module: "widgets", doc: "How far in from a capsule's end its icon or text starts, in the phone looks: as far as the line of text is from its top (0.93: an icon as big as the line centred in the cap); else the 3.1 look's few pixels.")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect)], returns: "int", call: c28_capPad)
  controls.mgetOrPut("elevation", Control(name: "elevation", module: "widgets", doc: "The shadows of a surface in r standing level off what it is on, drawn before it -- in layers, as light falls: a thin, crisp ring where it touches, then a soft layer round it (0.94); a dark window's stronger, as shadows on dark need. hollow: only where they show past an opaque surface; ink: their color (black; on a dark window always black).")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "radius", typ: "float", default: "", kind: kFloat), Param(name: "level", typ: "Elevation", default: "", kind: kEnum), Param(name: "hollow", typ: "bool", default: "true", kind: kBool), Param(name: "ink", typ: "Color", default: "Color()", kind: kColor)], returns: "", call: c29_elevation)
  controls.mgetOrPut("pressLight", Control(name: "pressLight", module: "widgets", doc: "The newer looks' press, on the control drawn last (ui.lastId) -- a soft light where the finger or the pointer came down, held while it is down, and on letting go a wave of it out to the control's edge, as glass pressed would (0.94; Gloss's too). The keys' press starts in its middle. Less movement asked: the light alone, no wave. The 3.1 look sinks its buttons.")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "radius", typ: "float", default: "", kind: kFloat), Param(name: "onLight", typ: "bool", default: "true", kind: kBool)], returns: "", call: c30_pressLight)
  controls.mgetOrPut("pressShape", Control(name: "pressShape", module: "widgets", doc: "A control pressed in the newer looks -- Glass, Gloss, Harmony --: a little smaller -- 96% --, as a pressed thing feels; as it is with less movement asked, and in the 3.1 look (0.94).")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "pressed", typ: "bool", default: "", kind: kBool)], returns: "Rect", call: c31_pressShape)
  controls.mgetOrPut("rimLight", Control(name: "rimLight", module: "widgets", doc: "Glass and Gloss, with a mouse: a card catching the pointer's light, as today's glass does (0.95; a light along its rim, 0.94) -- a faint glow on its surface under the pointer, and its edge lit there, the light fading smoothly along the rim away from it: white on a dark card; on a light one, where white would not show, its edge a little firmer and the glow a breath of the accent. Not with a finger ")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "radius", typ: "float", default: "", kind: kFloat)], returns: "", call: c32_rimLight)
  controls.mgetOrPut("tabularWidth", Control(name: "tabularWidth", module: "widgets", doc: "How wide s is with its digits all as wide as the widest (drawTabular).")).overloads.add Overload(params: @[Param(name: "s", typ: "string", default: "", kind: kStr), Param(name: "st", typ: "", default: "TextStyle()", kind: kNone)], returns: "int", call: c33_tabularWidth)
  controls.mgetOrPut("drawTabular", Control(name: "drawTabular", module: "widgets", doc: "s with its digits all as wide as the widest, each in the middle of its place -- a count, a time, a percentage that changes as it is looked at does not shift what is beside it (0.94). align: x its left end, its middle or its right end (0.99.9).")).overloads.add Overload(params: @[Param(name: "x", typ: "int", default: "", kind: kInt), Param(name: "y", typ: "int", default: "", kind: kInt), Param(name: "s", typ: "string", default: "", kind: kStr), Param(name: "c", typ: "Color", default: "", kind: kColor), Param(name: "st", typ: "", default: "TextStyle()", kind: kNone), Param(name: "align", typ: "Align", default: "alLeft", kind: kEnum)], returns: "", call: c34_drawTabular)
  controls.mgetOrPut("glossOwnScheme", Control(name: "glossOwnScheme", module: "widgets", doc: "Gloss in a scheme of its own (Gloss Light, Gloss Dark, Gloss Onyx): iOS 6's steel blue and black bars. In another scheme the bars, the tab bar and the side menu take its colors.")).overloads.add Overload(params: @[], returns: "bool", call: c35_glossOwnScheme)
  controls.mgetOrPut("glossDarkFace", Control(name: "glossDarkFace", module: "widgets", doc: "Gloss: the face of its dark parts -- the tab bar, the side menu: iOS 6's black and charcoal in Gloss's own schemes, the bars' color made darker in the others.")).overloads.add Overload(params: @[], returns: "Color", call: c36_glossDarkFace)
  controls.mgetOrPut("frosted", Control(name: "frosted", module: "widgets", doc: "Menus, dialogs and dropped lists drawn as frosted glass now (frostedGlass, in the Glass look).")).overloads.add Overload(params: @[], returns: "bool", call: c37_frosted)
  controls.mgetOrPut("glassFx", Control(name: "glassFx", module: "widgets", doc: "The modern glass effect drawn now (glassEffect, in the Glass look).")).overloads.add Overload(params: @[], returns: "bool", call: c38_glassFx)
  controls.mgetOrPut("glassParams", Control(name: "glassParams", module: "widgets", doc: "How the glass effect's glass is drawn now, by glassTint: how far what is under it is blurred, how much of its own color is over it (of 255) and how far in its edge bends what is under it (backdropBlur's lens). Clear: a light blur, little color, a deep lens; tinted: frosted, more color, a shallow lens.")).overloads.add Overload(params: @[], returns: "tuple[blur, alpha, lens: int]", call: c39_glassParams)
  controls.mgetOrPut("concentric", Control(name: "concentric", module: "widgets", doc: "The corner radius of a shape inset pixels inside one rounded outer, so their curves keep one center -- a card in a sheet, a button in a bar --, never less than least: the glass effect rounds things inside each other so.")).overloads.add Overload(params: @[Param(name: "outer", typ: "float", default: "", kind: kFloat), Param(name: "inset", typ: "int", default: "", kind: kInt), Param(name: "least", typ: "float", default: "0.0", kind: kFloat)], returns: "float", call: c40_concentric)
  controls.mgetOrPut("glassRim", Control(name: "glassRim", module: "widgets", doc: "The lit edge of a pane of glass in r (glassSurface): a bright line round its top fading down its sides, a faint one at its foot where the light comes through, a second line of light just inside its top, and a faint dark hairline round it to set it off what is behind. With the glass effect, a glint where the light falls (glassLight) -- under the pointer or a finger when one is on it -- and a fainte")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "radius", typ: "float", default: "", kind: kFloat)], returns: "", call: c41_glassRim)
  controls.mgetOrPut("glassRecipe", Control(name: "glassRecipe", module: "widgets", doc: "The glass material's numbers now: the dark ones on a dark page, else the light -- their body the scheme's (glassFromScheme; Glass Light's and Glass Dark's as the material was made).")).overloads.add Overload(params: @[], returns: "GlassRecipe", call: c42_glassRecipe)
  controls.mgetOrPut("materialRadius", Control(name: "materialRadius", module: "widgets", doc: "The glass material's corners now, logical pixels (GlassRecipe.radius).")).overloads.add Overload(params: @[], returns: "float", call: c43_materialRadius)
  controls.mgetOrPut("glassMaterial", Control(name: "glassMaterial", module: "widgets", doc: "A pane of the glass material in r: a card, a panel, a sheet, a bar, a control's face -- a dark frosted card that is mostly itself (glassRecipe: one flat body, a band of light from its lower left to its upper right, accent glowing up from under its foot -- none when it has no alpha --, a fine grain that stays put, a hairline rim). show: how much of what is behind shows through it -- clear, frosted ")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "radius", typ: "float", default: "-1.0", kind: kFloat), Param(name: "accent", typ: "Color", default: "Color()", kind: kColor), Param(name: "show", typ: "GlassShow", default: "gsFrosted", kind: kEnum), Param(name: "lift", typ: "int", default: "-1", kind: kInt), Param(name: "shows", typ: "float", default: "-1.0", kind: kFloat)], returns: "", call: c44_glassMaterial)
  controls.mgetOrPut("materialBehind", Control(name: "materialBehind", module: "widgets", doc: "A pane of the glass material (glassMaterial) in r, under what was drawn since mark (cmdMark, or a slot from reserveFill): for a panel whose size is known only once what is in it is drawn -- a card, a menu.")).overloads.add Overload(params: @[Param(name: "mark", typ: "int", default: "", kind: kInt), Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "radius", typ: "float", default: "-1.0", kind: kFloat), Param(name: "accent", typ: "Color", default: "Color()", kind: kColor), Param(name: "show", typ: "GlassShow", default: "gsFrosted", kind: kEnum), Param(name: "lift", typ: "int", default: "-1", kind: kInt)], returns: "", call: c45_materialBehind)
  controls.mgetOrPut("materialMuted", Control(name: "materialMuted", module: "widgets", doc: "The muted gray of words on the glass material: its labels, a value's unit.")).overloads.add Overload(params: @[], returns: "Color", call: c46_materialMuted)
  controls.mgetOrPut("materialLabel", Control(name: "materialLabel", module: "widgets", doc: "A line on a pane of the glass material: label in small capitals of the monospaced font, muted (materialMuted) -- \"AVG. SPEED:\" --, value after it in the same letters in the text's color, or ink (the card's accent) -- \"30 KM/H\"; apart: the value at the line's far end (\"GOAL ... 2.5L\"). An empty label: the value alone.")).overloads.add Overload(params: @[Param(name: "label", typ: "string", default: "", kind: kStr), Param(name: "value", typ: "string", default: "\"\"", kind: kStr), Param(name: "ink", typ: "Color", default: "Color()", kind: kColor), Param(name: "apart", typ: "bool", default: "false", kind: kBool)], returns: "", call: c47_materialLabel)
  controls.mgetOrPut("materialValue", Control(name: "materialValue", module: "widgets", doc: "A value on a pane of the glass material: large light numerals -- \"21.8\" -- in the text's color (or ink), and unit after them, smaller and muted, on the same line -- \"km/h\". size: the numerals' size, times the UI's text.")).overloads.add Overload(params: @[Param(name: "value", typ: "string", default: "", kind: kStr), Param(name: "unit", typ: "string", default: "\"\"", kind: kStr), Param(name: "size", typ: "float", default: "3.2", kind: kFloat), Param(name: "ink", typ: "Color", default: "Color()", kind: kColor)], returns: "", call: c48_materialValue)
  controls.mgetOrPut("glassSurface", Control(name: "glassSurface", module: "widgets", doc: "A pane of the modern glass (glassEffect) in r, its corners rounded radius: a soft shadow under it (lift), what is under it blurred and seen through it -- bent at its edge as through a lens --, tint over that a little (the field's color when none), a sheen of light down from its top and its edges lit (glassRim), as glassTint sets it from clear to tinted. clear: clearer still, for glass over picture")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "radius", typ: "float", default: "", kind: kFloat), Param(name: "tint", typ: "Color", default: "Color()", kind: kColor), Param(name: "lift", typ: "int", default: "4", kind: kInt), Param(name: "clear", typ: "bool", default: "false", kind: kBool), Param(name: "material", typ: "bool", default: "false", kind: kBool)], returns: "", call: c49_glassSurface)
  controls.mgetOrPut("glassKnob", Control(name: "glassKnob", module: "widgets", doc: "The round knob of a slider or a switch in the Glass look: white; with the glass effect, held, it swells into a lens of clear glass over the track, what is under it showing bent through it -- as the glass effect's knobs do while they are dragged.")).overloads.add Overload(params: @[Param(name: "k", typ: "Rect", default: "", kind: kRect), Param(name: "down", typ: "bool", default: "", kind: kBool), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "", call: c50_glassKnob)
  controls.mgetOrPut("scrollEdge", Control(name: "scrollEdge", module: "widgets", doc: "The glass effect's soft edge in r, where content scrolls under a bar of glass: the window's color over it, strongest at the bar (top: the bar above r, else below it) and fading out across r -- words going under the bar fade before they meet it. A bar of the app's own over scrolling content draws it beside itself.")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "top", typ: "bool", default: "", kind: kBool)], returns: "", call: c51_scrollEdge)
  controls.mgetOrPut("frostedFace", Control(name: "frostedFace", module: "widgets", doc: "A face of frosted glass in r when the look draws them so (frosted): what is under it blurred, back over it most of the way, its corners rounded corner; false -- nothing drawn -- otherwise. With the modern glass effect (glassEffect) more of what is under it shows, a sheen of light down from its top and its edges lit (glassSurface).")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "back", typ: "Color", default: "", kind: kColor), Param(name: "corner", typ: "float", default: "0.0", kind: kFloat)], returns: "bool", call: c52_frostedFace)
  controls.mgetOrPut("pillRadius", Control(name: "pillRadius", module: "widgets", doc: "The corners of a row's pill in the newer looks -- the chosen row's, the one under the pointer -- in a menu (inMenu) or a list: its box's corners less the room round the pill, so the two curves run side by side, concentric (0.94: they were rounder than their box).")).overloads.add Overload(params: @[Param(name: "inMenu", typ: "bool", default: "false", kind: kBool)], returns: "float", call: c53_pillRadius)
  controls.mgetOrPut("statusBarColor", Control(name: "statusBarColor", module: "widgets", doc: "What the app draws under the system's status bar over its own bars (appNavBars): the top bar's color, darker -- as iOS 6 tinted its status bar to the navigation bar --, so the system's icons stand on the scheme's colors (MobileStyle.statusBar: that color).")).overloads.add Overload(params: @[], returns: "Color", call: c54_statusBarColor)
  controls.mgetOrPut("checkSize", Control(name: "checkSize", module: "widgets", doc: "How big a check box's square and a radio button's circle are: 13 design pixels in the 3.1 look; in the phone looks as big as the line's letters (0.93), 13 at the least.")).overloads.add Overload(params: @[], returns: "int", call: c55_checkSize)
  controls.mgetOrPut("checkbox", Control(name: "checkbox", module: "widgets", doc: "The square of a check box (pixel exact at 100%, drawn smooth when scaled). (Glass: rounded; ticked, the highlight with a white check mark.) hot: under the mouse -- the newer looks light it (3.1 did not). mixed: neither on nor off (things chosen together that differ): 3.1 fills the square with a gray check of dots, the newer looks put a dash in it. mark, 0..1: how far the phone looks' tick is in, a")).overloads.add Overload(params: @[Param(name: "b", typ: "Rect", default: "", kind: kRect), Param(name: "checked", typ: "bool", default: "", kind: kBool), Param(name: "down", typ: "bool", default: "", kind: kBool), Param(name: "enabled", typ: "bool", default: "", kind: kBool), Param(name: "hot", typ: "bool", default: "false", kind: kBool), Param(name: "mixed", typ: "bool", default: "false", kind: kBool), Param(name: "mark", typ: "float", default: "-1.0", kind: kFloat)], returns: "", call: c56_checkbox)
  controls.mgetOrPut("dropKey", Control(name: "dropKey", module: "widgets", doc: "F4 or Alt+Down was pressed (and is taken): what drops a drop-down with the focus open, or closes it, as in Windows -- combo boxes, date pickers, menu buttons, a grid's drop-down cells. (Enter opens a closed one too; Alt+Up and Esc close an open one.)")).overloads.add Overload(params: @[], returns: "bool", call: c57_dropKey)
  controls.mgetOrPut("tooltip", Control(name: "tooltip", module: "widgets", doc: "Show text when the mouse rests on the widget drawn last (never after a finger was lifted there).")).overloads.add Overload(params: @[Param(name: "text", typ: "string", default: "", kind: kStr)], returns: "", call: c58_tooltip)
  controls.mgetOrPut("lineStart", Control(name: "lineStart", module: "widgets", doc: "Where a line lineW wide starts in r: a right-to-left paragraph's (Arabic) at the right in a left-to-right interface; otherwise at the interface's start (the left, or the right in a mirrored one, setRightToLeft, where every line is set from the right).")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "lineW", typ: "int", default: "", kind: kInt), Param(name: "rtlText", typ: "bool", default: "", kind: kBool)], returns: "int", call: c59_lineStart)
  controls.mgetOrPut("marqueeText", Control(name: "marqueeText", module: "widgets", doc: "s in r on one line: when it fits, still; when it doesn't, gliding left speed logical pixels a second, round and round with a gap, resting pause ms at its start each time -- a long song title in a player. Asks for its own frames only while it moves and can be seen (wakeInShown). key tells apart two with the same text (0.87). fade (0.99.29): its ends faded over that many logical pixels while it does")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "s", typ: "string", default: "", kind: kStr), Param(name: "color", typ: "Color", default: "Color()", kind: kColor), Param(name: "st", typ: "", default: "TextStyle()", kind: kNone), Param(name: "speed", typ: "float", default: "30.0", kind: kFloat), Param(name: "pause", typ: "int", default: "1500", kind: kInt), Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "fade", typ: "int", default: "0", kind: kInt)], returns: "", call: c60_marqueeText)
  controls.mgetOrPut("marquee", Control(name: "marquee", module: "widgets", doc: "A label of one line (marqueeText) in the layout, w wide (0: the room left): it glides when it doesn't fit (0.87); fade: its ends faded (0.99.29).")).overloads.add Overload(params: @[Param(name: "s", typ: "string", default: "", kind: kStr), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "color", typ: "Color", default: "Color()", kind: kColor), Param(name: "bold", typ: "bool", default: "false", kind: kBool), Param(name: "speed", typ: "float", default: "30.0", kind: kFloat), Param(name: "fade", typ: "int", default: "0", kind: kInt)], returns: "", call: c61_marquee)
  controls.mgetOrPut("label", Control(name: "label", module: "widgets", doc: "Static text; 'n' starts a new line, '&' underlines the next letter (Alt + that letter moves the focus to the control after the label, as in a 3.1 dialog). Wider than the room it is in (a narrow dialog, a phone), it wraps, as a 3.1 static text does. In another language (setUiLanguage) the whole text is looked up before it wraps (glued from fixed parts and values -- \"Page \" & $i & \" of \" & $n -- tho")).overloads.add Overload(params: @[Param(name: "s", typ: "string", default: "", kind: kStr), Param(name: "bold", typ: "bool", default: "false", kind: kBool), Param(name: "color", typ: "Color", default: "Color()", kind: kColor), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "literal", typ: "bool", default: "false", kind: kBool)], returns: "", call: c62_label)
  controls.mgetOrPut("label", Control(name: "label", module: "widgets", doc: "A label at size times the UI's text (0.99: 1.4 a large line, 0.85 a small one); as the other label -- translated, wrapped in the room it has, each line from its own side.")).overloads.add Overload(params: @[Param(name: "s", typ: "string", default: "", kind: kStr), Param(name: "size", typ: "float", default: "", kind: kFloat), Param(name: "bold", typ: "bool", default: "false", kind: kBool), Param(name: "color", typ: "Color", default: "Color()", kind: kColor), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "", call: c63_label)
  controls.mgetOrPut("ellipsizeMiddle", Control(name: "ellipsizeMiddle", module: "widgets", doc: "s cut short in its middle to fit maxW pixels -- its start and its end kept, \"...\" between (\"Annual report 2026 u2026 final.pdf\"): for names whose ends tell them apart.")).overloads.add Overload(params: @[Param(name: "s", typ: "string", default: "", kind: kStr), Param(name: "maxW", typ: "int", default: "", kind: kInt), Param(name: "st", typ: "", default: "TextStyle()", kind: kNone)], returns: "string", call: c64_ellipsizeMiddle)
  controls.mgetOrPut("ellipsizePath", Control(name: "ellipsizePath", module: "widgets", doc: "A path cut short to fit maxW pixels as the guide has it: its first folder and as many of its last parts as fit, \"...\" for the folders between (\"/home/u2026/2026/report.pdf\", \"C:\\u2026\\Example\"); the name itself cut in its middle when even that is too long. Show the whole path as its tooltip.")).overloads.add Overload(params: @[Param(name: "path", typ: "string", default: "", kind: kStr), Param(name: "maxW", typ: "int", default: "", kind: kInt), Param(name: "st", typ: "", default: "TextStyle()", kind: kNone)], returns: "string", call: c65_ellipsizePath)
  controls.mgetOrPut("paragraph", Control(name: "paragraph", module: "widgets", doc: "Word-wrapped text as wide as the space it is in (or w), in the UI font's cut for reading (TextStyle.read); a right-to-left paragraph (Arabic) set from the right.")).overloads.add Overload(params: @[Param(name: "s", typ: "string", default: "", kind: kStr), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "color", typ: "Color", default: "Color()", kind: kColor)], returns: "", call: c66_paragraph)
  controls.mgetOrPut("separator", Control(name: "separator", module: "widgets", doc: "A horizontal etched line.")).overloads.add Overload(params: @[], returns: "", call: c67_separator)
  controls.mgetOrPut("image", Control(name: "image", module: "widgets", doc: "A picture at its own size.")).overloads.add Overload(params: @[Param(name: "ic", typ: "Icon", default: "", kind: kNone)], returns: "", call: nil)
  controls.mgetOrPut("canvas", Control(name: "canvas", module: "widgets", doc: "Room for your own drawing: draw into the returned rectangle with fill, box, hline, vline, text and image. w and h are pixels as they are (0 or less for w: all the width there is): give dp(74) for a size that follows the UI's scale, as a row's widths do by themselves.")).overloads.add Overload(params: @[Param(name: "w", typ: "int", default: "", kind: kInt), Param(name: "h", typ: "int", default: "", kind: kInt)], returns: "Rect", call: c69_canvas)
  controls.mgetOrPut("paint", Control(name: "paint", module: "widgets", doc: "A fill of one color.")).overloads.add Overload(params: @[Param(name: "c", typ: "Color", default: "", kind: kColor)], returns: "Paint", call: c70_paint)
  controls.mgetOrPut("paint", Control(name: "paint", module: "widgets", doc: "A fill shaded from top to foot.")).overloads.add Overload(params: @[Param(name: "top", typ: "Color", default: "", kind: kColor), Param(name: "foot", typ: "Color", default: "", kind: kColor)], returns: "Paint", call: c71_paint)
  controls.mgetOrPut("styleOn", Control(name: "styleOn", module: "widgets", doc: "The style is on: it draws its controls (its face has a color).")).overloads.add Overload(params: @[Param(name: "s", typ: "ControlStyle", default: "", kind: kNone)], returns: "bool", call: nil)
  controls.mgetOrPut("fillPaint", Control(name: "fillPaint", module: "widgets", doc: "r filled with p, its corners rounded radius.")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "radius", typ: "float", default: "", kind: kFloat), Param(name: "p", typ: "Paint", default: "", kind: kNone)], returns: "", call: nil)
  controls.mgetOrPut("styleRadius", Control(name: "styleRadius", module: "widgets", doc: "The corners a control drawn in s has at r.")).overloads.add Overload(params: @[Param(name: "s", typ: "ControlStyle", default: "", kind: kNone), Param(name: "r", typ: "Rect", default: "", kind: kRect)], returns: "float", call: nil)
  controls.mgetOrPut("styledFace", Control(name: "styledFace", module: "widgets", doc: "A control's face drawn in style s: its shadow, its fill as it is now -- held, under the pointer, chosen -- and the line round it.")).overloads.add Overload(params: @[Param(name: "s", typ: "ControlStyle", default: "", kind: kNone), Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "down", typ: "bool", default: "false", kind: kBool), Param(name: "hot", typ: "bool", default: "false", kind: kBool), Param(name: "chosen", typ: "bool", default: "false", kind: kBool)], returns: "", call: nil)
  controls.mgetOrPut("styledInk", Control(name: "styledInk", module: "widgets", doc: "The label's color of a control drawn in style s.")).overloads.add Overload(params: @[Param(name: "s", typ: "ControlStyle", default: "", kind: kNone), Param(name: "chosen", typ: "bool", default: "false", kind: kBool), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "Color", call: nil)
  controls.mgetOrPut("styledKnob", Control(name: "styledKnob", module: "widgets", doc: "A switch's or a slider's round knob in style s: a soft shadow, its paint.")).overloads.add Overload(params: @[Param(name: "s", typ: "ControlStyle", default: "", kind: kNone), Param(name: "cx", typ: "float", default: "", kind: kFloat), Param(name: "cy", typ: "float", default: "", kind: kFloat), Param(name: "rad", typ: "float", default: "", kind: kFloat), Param(name: "down", typ: "bool", default: "false", kind: kBool)], returns: "", call: nil)
  controls.mgetOrPut("control", Control(name: "control", module: "widgets", doc: "A control you draw yourself at r (idOf(\"dial\") its id): what happened to it this frame -- the pointer over it, held, clicked or tapped (Hit), the keyboard's focus (Tab and Shift+Tab reach it in the order the controls are drawn), Space or Enter as a click while it has it --; a screen reader reads it as role named label (its value; checked, chosen) and can press it. Draw it after, by what it says; f")).overloads.add Overload(params: @[Param(name: "id", typ: "Id", default: "", kind: kInt), Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "role", typ: "AccessRole", default: "arButton", kind: kEnum), Param(name: "label", typ: "string", default: "\"\"", kind: kStr), Param(name: "value", typ: "string", default: "\"\"", kind: kStr), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "focusable", typ: "bool", default: "true", kind: kBool), Param(name: "checked", typ: "bool", default: "false", kind: kBool), Param(name: "chosen", typ: "bool", default: "false", kind: kBool)], returns: "Hit", call: c78_control)
  controls.mgetOrPut("button", Control(name: "button", module: "widgets", doc: "A push button; true when clicked. isDefault = Enter clicks it. accent: in the scheme's accent colours -- the button that matters most, one a window. style: its label's (style(bold = true, size = 1.3)): the button grows with it; h: its height, else by its text.")).overloads.add Overload(params: @[Param(name: "label", typ: "string", default: "", kind: kStr), Param(name: "isDefault", typ: "bool", default: "false", kind: kBool), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "accent", typ: "bool", default: "false", kind: kBool), Param(name: "style", typ: "", default: "TextStyle()", kind: kNone), Param(name: "h", typ: "int", default: "0", kind: kInt)], returns: "bool", call: c79_button)
  controls.mgetOrPut("unfoldButton", Control(name: "unfoldButton", module: "widgets", doc: "A button that shows more of a dialog: \"Options >>\" while folded, \"Options <<\" unfolded; the app draws the more while open, and the dialog grows by it -- for choices most people never need, kept out of the way (the guide's unfold button). True when it flipped.")).overloads.add Overload(params: @[Param(name: "label", typ: "string", default: "", kind: kStr), Param(name: "open", typ: "var bool", default: "", kind: kVBool), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c80_unfoldButton)
  controls.mgetOrPut("glassButton", Control(name: "glassButton", module: "widgets", doc: "A button of glass: a capsule with its label (glyph: an icon before it, or alone when label is \"\"), true when clicked. prominent: tinted in the highlight -- the one action that matters on the screen (Done, Buy, Play) --; clear: clearer glass, for a button over a picture or a video. Pressed it swells a little and lights where the finger is. Without the glass effect, a usual button (prominent: the ac")).overloads.add Overload(params: @[Param(name: "label", typ: "string", default: "", kind: kStr), Param(name: "prominent", typ: "bool", default: "false", kind: kBool), Param(name: "clear", typ: "bool", default: "false", kind: kBool), Param(name: "glyph", typ: "string", default: "\"\"", kind: kStr), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c81_glassButton)
  controls.mgetOrPut("buttonAt", Control(name: "buttonAt", module: "widgets", doc: "A push button at r (for bars and overlays laid out by hand); true when clicked. down draws it held in (a toggle that is on).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "label", typ: "string", default: "", kind: kStr), Param(name: "st", typ: "", default: "TextStyle()", kind: kNone), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "down", typ: "bool", default: "false", kind: kBool)], returns: "bool", call: c82_buttonAt)
  controls.mgetOrPut("checkbox", Control(name: "checkbox", module: "widgets", doc: "A check box bound to v; true when toggled.")).overloads.add Overload(params: @[Param(name: "label", typ: "string", default: "", kind: kStr), Param(name: "v", typ: "var bool", default: "", kind: kVBool), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c83_checkbox)
  controls.mgetOrPut("checkbox", Control(name: "checkbox", module: "widgets", doc: "A check box of three states bound to v: csMixed shows what is chosen together differs. Clicked (or Space) it goes on, then off; a box that was mixed goes back to mixed after off, so what was there can be kept -- as the guide asks. True when it changed.")).overloads.add Overload(params: @[Param(name: "label", typ: "string", default: "", kind: kStr), Param(name: "v", typ: "var CheckState", default: "", kind: kNone), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: nil)
  controls.mgetOrPut("mixedOf", Control(name: "mixedOf", module: "widgets", doc: "The state a three-state box shows for values chosen together: on when all are, off when none, mixed otherwise (csOff for none at all).")).overloads.add Overload(params: @[Param(name: "values", typ: "openArray[bool]", default: "", kind: kNone)], returns: "CheckState", call: nil)
  controls.mgetOrPut("radio", Control(name: "radio", module: "widgets", doc: "One option of a group: selected when v == value; true when chosen. The options sharing v are a group: the arrow keys move the choice (and the focus) between them, as in 3.1. boxed: an option button -- the option in a box of its own as wide as its cell, all of it taking the click, the chosen one tinted with the highlight.")).overloads.add Overload(params: @[Param(name: "label", typ: "string", default: "", kind: kStr), Param(name: "v", typ: "var int", default: "", kind: kVInt), Param(name: "value", typ: "int", default: "", kind: kInt), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "boxed", typ: "bool", default: "false", kind: kBool)], returns: "bool", call: c86_radio)
  controls.mgetOrPut("fadingEdges", Control(name: "fadingEdges", module: "widgets", doc: "A scrolling view's edges fade now (fadeScrolling, in one of the newer looks).")).overloads.add Overload(params: @[], returns: "bool", call: c87_fadingEdges)
  controls.mgetOrPut("scrollFade", Control(name: "scrollFade", module: "widgets", doc: "The edges of a scrolling view r faded: its top, once its content has gone up under it (y > 0), and its foot while more of it is below (y < maxY), under -- the color the view is on -- coming over its content there, a little at first and then all of it, depth pixels deep (-1: 32 dp, or a fifth of the view when that is less). panels and the page do it in the newer looks (fadingEdges); a scroller of y")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "y", typ: "int", default: "", kind: kInt), Param(name: "maxY", typ: "int", default: "", kind: kInt), Param(name: "under", typ: "Color", default: "", kind: kColor), Param(name: "top", typ: "bool", default: "true", kind: kBool), Param(name: "bottom", typ: "bool", default: "true", kind: kBool), Param(name: "depth", typ: "int", default: "-1", kind: kInt)], returns: "", call: c88_scrollFade)
  controls.mgetOrPut("openPopupMenu", Control(name: "openPopupMenu", module: "widgets", doc: "Opens the menu key with its top left at x, y (under a button that drops it down); draw it with popupMenu(key).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "x", typ: "int", default: "", kind: kInt), Param(name: "y", typ: "int", default: "", kind: kInt)], returns: "", call: c89_openPopupMenu)
  controls.mgetOrPut("menuItem", Control(name: "menuItem", module: "widgets", doc: "An item of the open menu; true when chosen.")).overloads.add Overload(params: @[Param(name: "label", typ: "string", default: "", kind: kStr), Param(name: "shortcut", typ: "string", default: "\"\"", kind: kStr), Param(name: "checked", typ: "bool", default: "false", kind: kBool), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "hint", typ: "string", default: "\"\"", kind: kStr), Param(name: "isDefault", typ: "bool", default: "false", kind: kBool)], returns: "bool", call: c90_menuItem)
  controls.mgetOrPut("menuSeparator", Control(name: "menuSeparator", module: "widgets", doc: "A line between groups of menu items.")).overloads.add Overload(params: @[], returns: "", call: c91_menuSeparator)
  controls.mgetOrPut("editAt", Control(name: "editAt", module: "widgets", doc: "A text box at r (for widgets made of one: spin, number fields...). allowed limits the characters typed, right aligns the text right, frameless leaves out the border and the field's face (the widget around draws them -- or the app's own box shows under the text: 0.99.9), wrap (several lines) wraps long lines at the words, readOnly: the text is selected, copied and scrolled through, not changed. inv")).overloads.add Overload(params: @[Param(name: "id", typ: "Id", default: "", kind: kInt), Param(name: "s", typ: "var string", default: "", kind: kVStr), Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "multi", typ: "bool", default: "", kind: kBool), Param(name: "pass", typ: "bool", default: "", kind: kBool), Param(name: "enabled", typ: "bool", default: "", kind: kBool), Param(name: "allowed", typ: "set[char]", default: "{}", kind: kNone), Param(name: "right", typ: "bool", default: "false", kind: kBool), Param(name: "frameless", typ: "bool", default: "false", kind: kBool), Param(name: "wrap", typ: "bool", default: "false", kind: kBool), Param(name: "readOnly", typ: "bool", default: "false", kind: kBool), Param(name: "invalid", typ: "bool", default: "false", kind: kBool)], returns: "bool", call: c92_editAt)
  controls.mgetOrPut("edit", Control(name: "edit", module: "widgets", doc: "A one-line text box bound to s; true when the text changed. readOnly: selected and copied, not changed. invalid: red, what is typed is not right yet (a form says so as it is typed). style: its text's (large, bold, serif): the box grows with it; h: its height. hint: gray words in it while it is empty (\"New task\"), its name for screen readers. maxLen: at most that many characters (more typed or past")).overloads.add Overload(params: @[Param(name: "s", typ: "var string", default: "", kind: kVStr), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "password", typ: "bool", default: "false", kind: kBool), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "readOnly", typ: "bool", default: "false", kind: kBool), Param(name: "invalid", typ: "bool", default: "false", kind: kBool), Param(name: "h", typ: "int", default: "0", kind: kInt), Param(name: "style", typ: "", default: "TextStyle()", kind: kNone), Param(name: "hint", typ: "string", default: "\"\"", kind: kStr), Param(name: "maxLen", typ: "int", default: "0", kind: kInt), Param(name: "autoExit", typ: "bool", default: "false", kind: kBool)], returns: "bool", call: c93_edit)
  controls.mgetOrPut("editArea", Control(name: "editArea", module: "widgets", doc: "A multi-line text box with a scroll bar. lines < 0 fills the height left in the window. Long lines wrap at the words (wrap false: they scroll sideways). readOnly: the text can be selected, copied and scrolled through, not changed (a log, a message's source).")).overloads.add Overload(params: @[Param(name: "s", typ: "var string", default: "", kind: kVStr), Param(name: "lines", typ: "int", default: "6", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "wrap", typ: "bool", default: "true", kind: kBool), Param(name: "readOnly", typ: "bool", default: "false", kind: kBool)], returns: "bool", call: c94_editArea)
  controls.mgetOrPut("listbox", Control(name: "listbox", module: "widgets", doc: "A list bound to the selected index sel; true when it changed. Items may hold 't' columns aligned on tabs (pixels at 100%: they grow with the UI's size).")).overloads.add Overload(params: @[Param(name: "items", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "sel", typ: "var int", default: "", kind: kVInt), Param(name: "rows", typ: "int", default: "6", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "tabs", typ: "openArray[int]", default: "[]", kind: kInts), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c95_listbox)
  controls.mgetOrPut("combo", Control(name: "combo", module: "widgets", doc: "A drop-down list bound to the selected index sel; preview draws its items in the list (a font's name in the font). With the focus: Enter, Alt+Down or F4 open it (F4, Alt+Up or Enter close it on the item lit; Esc without), Up / Down / Home / End pick, letters typed pick the item that starts with them (in the open list; in the closed one when Tab brought the focus -- a list clicked leaves the letter")).overloads.add Overload(params: @[Param(name: "items", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "sel", typ: "var int", default: "", kind: kVInt), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "preview", typ: "ItemPreview", default: "nil", kind: kNone)], returns: "bool", call: c96_combo)
  controls.mgetOrPut("slider", Control(name: "slider", module: "widgets", doc: "A track bar bound to v in lo..hi; arrows, PgUp/PgDn, Home/End. On touch screens the thumb is large enough for a finger.")).overloads.add Overload(params: @[Param(name: "v", typ: "var int", default: "", kind: kVInt), Param(name: "lo", typ: "int", default: "", kind: kInt), Param(name: "hi", typ: "int", default: "", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "ticks", typ: "int", default: "10", kind: kInt), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c97_slider)
  controls.mgetOrPut("progress", Control(name: "progress", module: "widgets", doc: "A progress bar, value from 0.0 to 1.0, with the percentage.")).overloads.add Overload(params: @[Param(name: "value", typ: "float", default: "", kind: kFloat), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "showText", typ: "bool", default: "true", kind: kBool)], returns: "", call: c98_progress)
  controls.mgetOrPut("evalNumber", Control(name: "evalNumber", module: "widgets", doc: "A number typed, or a little sum that makes one -- \"1200/2\", \"40+15\", \"3(8-2)\", \"-2.5\" -- into `v` (as a photo editor's fields take them): + - * /, brackets, decimals, spaces; thousands separators (\",\") ignored. False (`v` left alone) when it is not one yet (\"12\"), divides by nothing, or is too big.")).overloads.add Overload(params: @[Param(name: "s", typ: "string", default: "", kind: kStr), Param(name: "v", typ: "var float", default: "", kind: kVFloat)], returns: "bool", call: c99_evalNumber)
  controls.mgetOrPut("spin", Control(name: "spin", module: "widgets", doc: "A number box with up and down arrows bound to v in lo..hi: type a number (or a little sum: \"1200/2\", evalNumber), click or hold the arrows, or with the focus Up / Down (step), Page Up / Page Down (ten steps) and the wheel. style: its digits' (style(size = 1.6, bold = true)); the box and its arrows grow with them, or to h. wrap: stepping past an end goes round to the other (minutes, a month's days,")).overloads.add Overload(params: @[Param(name: "v", typ: "var int", default: "", kind: kVInt), Param(name: "lo", typ: "int", default: "", kind: kInt), Param(name: "hi", typ: "int", default: "", kind: kInt), Param(name: "w", typ: "int", default: "80", kind: kInt), Param(name: "step", typ: "int", default: "1", kind: kInt), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "h", typ: "int", default: "0", kind: kInt), Param(name: "style", typ: "", default: "TextStyle()", kind: kNone), Param(name: "wrap", typ: "bool", default: "false", kind: kBool)], returns: "bool", call: c100_spin)
  controls.mgetOrPut("numberSpin", Control(name: "numberSpin", module: "widgets", doc: "A number box with up and down arrows for a number with decimals -- a type size in points, a length in millimeters -- and, with `sizes`, a list of the usual ones beside it, as a font's size box has (8, 9, 10, 12, 14, 18, 24...). Type a number (or a little sum: \"12*1.5\", `evalNumber`), click or hold the arrows (`step`), Up / Down with the focus (Page Up / Page Down: ten steps), the wheel, or pick on")).overloads.add Overload(params: @[Param(name: "v", typ: "var float", default: "", kind: kVFloat), Param(name: "lo", typ: "float", default: "", kind: kFloat), Param(name: "hi", typ: "float", default: "", kind: kFloat), Param(name: "step", typ: "float", default: "1.0", kind: kFloat), Param(name: "decimals", typ: "int", default: "1", kind: kInt), Param(name: "w", typ: "int", default: "90", kind: kInt), Param(name: "sizes", typ: "openArray[float]", default: "[]", kind: kFloats), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "wrap", typ: "bool", default: "false", kind: kBool)], returns: "bool", call: c101_numberSpin)
  controls.mgetOrPut("popupSlider", Control(name: "popupSlider", module: "widgets", doc: "A number box with a slider that drops down from its arrow, as a tool's options bar has for Opacity, Flow or Tolerance: type the number (or a sum); or press the arrow and drag (letting go closes it); or click the arrow, then click or drag on the slider (Enter, Esc or a click outside close it). Up / Down and the wheel step it when it has the focus; F4 or Alt+Down drop the slider from the keyboard (L")).overloads.add Overload(params: @[Param(name: "v", typ: "var int", default: "", kind: kVInt), Param(name: "lo", typ: "int", default: "", kind: kInt), Param(name: "hi", typ: "int", default: "", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "unit", typ: "string", default: "\"%\"", kind: kStr), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c102_popupSlider)
  controls.mgetOrPut("flatCard", Control(name: "flatCard", module: "widgets", doc: "Harmony: a card's color -- a group's, a tab's page: the scheme's field (white) on the window; on another card (nested) a shade of it toward the text, so it stands out of the one it is on; on a window as light as the field, a shade of the window.")).overloads.add Overload(params: @[Param(name: "nested", typ: "bool", default: "false", kind: kBool)], returns: "Color", call: c103_flatCard)
  controls.mgetOrPut("raisedPanel", Control(name: "raisedPanel", module: "widgets", doc: "A panel standing out of the window: c inside a gray line, lighter along its top and left, darker along its bottom and right.")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "c", typ: "Color", default: "", kind: kColor)], returns: "", call: c104_raisedPanel)
  controls.mgetOrPut("captionStrip", Control(name: "captionStrip", module: "widgets", doc: "A strip in the highlight colour with a bold title: the head of a panel (glCaption's). (Glass: rounded, lit from above.)")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "title", typ: "string", default: "", kind: kStr)], returns: "", call: c105_captionStrip)
  controls.mgetOrPut("setTabLook", Control(name: "setTabLook", module: "widgets", doc: "Every tabs and tabStrip from now on in this look (a change draws again; the same look again, nothing).")).overloads.add Overload(params: @[Param(name: "look", typ: "TabLook", default: "", kind: kEnum)], returns: "", call: c106_setTabLook)
  controls.mgetOrPut("tabStrip", Control(name: "tabStrip", module: "widgets", doc: "Document tabs (a browser's, a file manager's): a strip of tabs with an x to close each and a + to add one; the page is yours to draw under it. Tabs shrink when there are many, and scroll when they still do not fit (arrow buttons, the wheel, a finger). With dropKind, a drag of that kind resting on a tab selects it, and dropping on it is reported. Keys: Ctrl+Tab / Ctrl+Shift+Tab anywhere; Left, Righ")).overloads.add Overload(params: @[Param(name: "labels", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "sel", typ: "var int", default: "", kind: kVInt), Param(name: "glyphs", typ: "openArray[string]", default: "[]", kind: kStrs), Param(name: "closable", typ: "bool", default: "true", kind: kBool), Param(name: "addButton", typ: "bool", default: "true", kind: kBool), Param(name: "dropKind", typ: "string", default: "\"\"", kind: kStr), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "look", typ: "", default: "tabLook", kind: kNone)], returns: "TabStripEvent", call: c107_tabStrip)
  controls.mgetOrPut("noteEdgeDrag", Control(name: "noteEdgeDrag", module: "widgets", doc: "A drag of the control's own -- a row moved by its grip, a card dragged on a board -- is on this frame: a scrolling area under it scrolls as the pointer nears its top or its foot, as it does for startDrag's.")).overloads.add Overload(params: @[], returns: "", call: c108_noteEdgeDrag)
  controls.mgetOrPut("edgeScroll", Control(name: "edgeScroll", module: "widgets", doc: "While something is dragged, the scrolling area r -- its content y of maxY scrolled -- scrolls when the pointer is near its top or its foot (or past them): 48 design pixels in, faster nearer the edge, 18 a frame at the most -- the innermost area first, the ones round it when it can go no further. True when it scrolled. (beginScroll's and beginPanel's areas do it themselves.)")).overloads.add Overload(params: @[Param(name: "y", typ: "var int", default: "", kind: kVInt), Param(name: "maxY", typ: "int", default: "", kind: kInt), Param(name: "r", typ: "Rect", default: "", kind: kRect)], returns: "bool", call: c109_edgeScroll)
  controls.mgetOrPut("dropLine", Control(name: "dropLine", module: "widgets", doc: "Where a dragged thing will go between two others -- rows, cards --: a line across at y, w long, from x; in the newer looks a ring at its start, as drawing programs show it (0.93). c: its color (the accent's).")).overloads.add Overload(params: @[Param(name: "x", typ: "int", default: "", kind: kInt), Param(name: "y", typ: "int", default: "", kind: kInt), Param(name: "w", typ: "int", default: "", kind: kInt), Param(name: "c", typ: "Color", default: "Color()", kind: kColor)], returns: "", call: c110_dropLine)
  controls.mgetOrPut("dashedRoundFrame", Control(name: "dashedRoundFrame", module: "widgets", doc: "The outline of a rounded rectangle in dashes (dash long, as far apart; 0: 4 design pixels) -- where a dragged row or card will land, a place to drop files (0.93). Its corners drawn whole, its sides in dashes.")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "radius", typ: "float", default: "", kind: kFloat), Param(name: "width", typ: "float", default: "", kind: kFloat), Param(name: "c", typ: "Color", default: "", kind: kColor), Param(name: "dash", typ: "int", default: "0", kind: kInt)], returns: "", call: c111_dashedRoundFrame)
  controls.mgetOrPut("pullRefresh", Control(name: "pullRefresh", module: "widgets", doc: "Inside a panel (right after beginPanel), on a touch screen: pulling its content down from the top and letting go past a threshold asks for fresh content -- true once, with a tap felt. While refreshing is true it stays pulled open a little, a spinner turning in the room, and closes when it is false again. (Elsewhere: false, nothing drawn.)")).overloads.add Overload(params: @[Param(name: "refreshing", typ: "bool", default: "", kind: kBool)], returns: "bool", call: c112_pullRefresh)
  controls.mgetOrPut("revealInPanel", Control(name: "revealInPanel", module: "widgets", doc: "Inside a panel (or pane): scrolls it so that r (drawn this frame) comes to its top, or as near as it can: a message picked in a conversation, a heading jumped to. glide false: at once.")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "glide", typ: "bool", default: "true", kind: kBool)], returns: "", call: c113_revealInPanel)
  controls.mgetOrPut("showMenu", Control(name: "showMenu", module: "widgets", doc: "Opens the menu bar's menu path[0] -- and in it the submenu path[1] -- as if it had been clicked, for the menu bar drawn next: a designer showing the menu whose items are being set, a tour of an app. The titles are written as in menu and submenu; hideMenu puts back what was open.")).overloads.add Overload(params: @[Param(name: "path", typ: "openArray[string]", default: "", kind: kStrs)], returns: "MenuShown", call: c114_showMenu)
  controls.mgetOrPut("hideMenu", Control(name: "hideMenu", module: "widgets", doc: "What was open before showMenu open again.")).overloads.add Overload(params: @[Param(name: "s", typ: "MenuShown", default: "", kind: kNone)], returns: "", call: nil)
  controls.mgetOrPut("menuHint", Control(name: "menuHint", module: "widgets", doc: "What the menu item lit now says of itself (its hint): statusbar shows it across the whole bar while a menu is open, as the guide asks (\"Copies the selection to the Clipboard\"; for one grayed, why). Empty when no menu is open or its item has none.")).overloads.add Overload(params: @[], returns: "string", call: c116_menuHint)
  controls.mgetOrPut("popupMenuOpen", Control(name: "popupMenuOpen", module: "widgets", doc: "The menu key is open.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr)], returns: "bool", call: c117_popupMenuOpen)
  controls.mgetOrPut("setToolbarLook", Control(name: "setToolbarLook", module: "widgets", doc: "Every tool bar's buttons from now on (blDefault: icon only). Cheap to call every frame: only a change draws again.")).overloads.add Overload(params: @[Param(name: "look", typ: "ButtonLook", default: "", kind: kEnum)], returns: "", call: c118_setToolbarLook)
  controls.mgetOrPut("toolButton", Control(name: "toolButton", module: "widgets", doc: "A tool bar button with a 16x16 icon. down shows it pressed in.")).overloads.add Overload(params: @[Param(name: "ic", typ: "Icon", default: "", kind: kNone), Param(name: "tip", typ: "string", default: "\"\"", kind: kStr), Param(name: "down", typ: "bool", default: "false", kind: kBool), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: nil)
  controls.mgetOrPut("toolButton", Control(name: "toolButton", module: "widgets", doc: "A tool bar button showing a short text, or an icon of the icon font (toolButton(nfCopy, \"Copy\", size = 1.3)).")).overloads.add Overload(params: @[Param(name: "caption", typ: "string", default: "", kind: kStr), Param(name: "tip", typ: "string", default: "\"\"", kind: kStr), Param(name: "down", typ: "bool", default: "false", kind: kBool), Param(name: "bold", typ: "bool", default: "false", kind: kBool), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "size", typ: "float", default: "1.0", kind: kFloat)], returns: "bool", call: c120_toolButton)
  controls.mgetOrPut("glyphPic", Control(name: "glyphPic", module: "widgets", doc: "An icon-font glyph as a button's picture (glyphPic(nfCopy)).")).overloads.add Overload(params: @[Param(name: "glyph", typ: "string", default: "", kind: kStr), Param(name: "size", typ: "float", default: "1.25", kind: kFloat)], returns: "ButtonPic", call: c121_glyphPic)
  controls.mgetOrPut("tinted", Control(name: "tinted", module: "widgets", doc: "ic in one color: each pixel c, as see-through as it was (a glyph: in c). For a picture on a button of a ControlStyle, in its ink.")).overloads.add Overload(params: @[Param(name: "ic", typ: "Icon", default: "", kind: kNone), Param(name: "c", typ: "Color", default: "", kind: kColor)], returns: "Icon", call: nil)
  controls.mgetOrPut("button", Control(name: "button", module: "widgets", doc: "A push button with a picture: icon only (the label its tooltip), text only, the text below the icon, or beside it. True when clicked. accent and style as the plain button's: the picture of the icon font grows with the label.")).overloads.add Overload(params: @[Param(name: "label", typ: "string", default: "", kind: kStr), Param(name: "pic", typ: "ButtonPic", default: "", kind: kNone), Param(name: "look", typ: "ButtonLook", default: "blTextBeside", kind: kEnum), Param(name: "isDefault", typ: "bool", default: "false", kind: kBool), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "h", typ: "int", default: "0", kind: kInt), Param(name: "accent", typ: "bool", default: "false", kind: kBool), Param(name: "style", typ: "", default: "TextStyle()", kind: kNone)], returns: "bool", call: nil)
  controls.mgetOrPut("barButton", Control(name: "barButton", module: "widgets", doc: "A tool bar button with a picture and a label, shown as the bar's look (toolbarLook, Explorer's \"Text Labels\") or as look says.")).overloads.add Overload(params: @[Param(name: "pic", typ: "ButtonPic", default: "", kind: kNone), Param(name: "label", typ: "string", default: "", kind: kStr), Param(name: "tip", typ: "string", default: "\"\"", kind: kStr), Param(name: "down", typ: "bool", default: "false", kind: kBool), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "look", typ: "ButtonLook", default: "blDefault", kind: kEnum)], returns: "bool", call: nil)
  controls.mgetOrPut("buttonAt", Control(name: "buttonAt", module: "widgets", doc: "buttonAt with a picture, the look way.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "label", typ: "string", default: "", kind: kStr), Param(name: "pic", typ: "ButtonPic", default: "", kind: kNone), Param(name: "look", typ: "ButtonLook", default: "blTextBeside", kind: kEnum), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "down", typ: "bool", default: "false", kind: kBool)], returns: "bool", call: nil)
  controls.mgetOrPut("button", Control(name: "button", module: "widgets", doc: "button with a glyph of the icon font as its picture (pxSave, nfCopy...).")).overloads.add Overload(params: @[Param(name: "label", typ: "string", default: "", kind: kStr), Param(name: "glyph", typ: "string", default: "", kind: kStr), Param(name: "look", typ: "ButtonLook", default: "blTextBeside", kind: kEnum), Param(name: "isDefault", typ: "bool", default: "false", kind: kBool), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "h", typ: "int", default: "0", kind: kInt), Param(name: "accent", typ: "bool", default: "false", kind: kBool), Param(name: "style", typ: "", default: "TextStyle()", kind: kNone)], returns: "bool", call: c126_button)
  controls.mgetOrPut("barButton", Control(name: "barButton", module: "widgets", doc: "barButton with a glyph of the icon font as its picture.")).overloads.add Overload(params: @[Param(name: "glyph", typ: "string", default: "", kind: kStr), Param(name: "label", typ: "string", default: "", kind: kStr), Param(name: "tip", typ: "string", default: "\"\"", kind: kStr), Param(name: "down", typ: "bool", default: "false", kind: kBool), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "look", typ: "ButtonLook", default: "blDefault", kind: kEnum)], returns: "bool", call: c127_barButton)
  controls.mgetOrPut("buttonAt", Control(name: "buttonAt", module: "widgets", doc: "buttonAt with a glyph of the icon font as its picture.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "label", typ: "string", default: "", kind: kStr), Param(name: "glyph", typ: "string", default: "", kind: kStr), Param(name: "look", typ: "ButtonLook", default: "blTextBeside", kind: kEnum), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "down", typ: "bool", default: "false", kind: kBool)], returns: "bool", call: c128_buttonAt)
  controls.mgetOrPut("toolSeparator", Control(name: "toolSeparator", module: "widgets", doc: "A gap between groups of tool buttons. line: an etched line in the gap, as the tool bars after 3.1 have between their groups. With the glass effect each group is a capsule of glass of its own -- Undo and Redo in one, Bold, Italic and Underline in another --, a gap between them, no line.")).overloads.add Overload(params: @[Param(name: "line", typ: "bool", default: "false", kind: kBool)], returns: "", call: c129_toolSeparator)
  controls.mgetOrPut("toolSpace", Control(name: "toolSpace", module: "widgets", doc: "Room between tool buttons: w pixels of it, or -- 0 -- all the bar has left, so what comes after it is at the bar's right end (a search box, a Help button).")).overloads.add Overload(params: @[Param(name: "w", typ: "int", default: "0", kind: kInt)], returns: "", call: c130_toolSpace)
  controls.mgetOrPut("statusbar", Control(name: "statusbar", module: "widgets", doc: "The status bar at the bottom of the window: the first part takes the spare room. Content above it can fill down to it (rows = -1).")).overloads.add Overload(params: @[Param(name: "parts", typ: "varargs[string]", default: "", kind: kStrs)], returns: "", call: c131_statusbar)
  controls.mgetOrPut("statusSep", Control(name: "statusSep", module: "widgets", doc: "The etched line between two parts of a status bar.")).overloads.add Overload(params: @[], returns: "", call: c132_statusSep)
  controls.mgetOrPut("afterDialog", Control(name: "afterDialog", module: "widgets", doc: "Draws draw -- a dialog or a page of its own, opened from a control in a dialog (a settings row's page of choices) -- as the dialog it is called in ends, so it lies over that dialog and not under the rest of its content; outside a dialog, now.")).overloads.add Overload(params: @[Param(name: "draw", typ: "proc () {.closure.}", default: "", kind: kNone)], returns: "", call: nil)
  controls.mgetOrPut("msgIcon", Control(name: "msgIcon", module: "widgets", doc: "A 32x32 message box icon (at 100%: it grows with the UI's size).")).overloads.add Overload(params: @[Param(name: "kind", typ: "MsgIcon", default: "", kind: kEnum)], returns: "", call: c134_msgIcon)
  controls.mgetOrPut("captionBar", Control(name: "captionBar", module: "widgets", doc: "The window's 3.1 title bar where the app draws it. Phones and tablets: the system does not draw one there -- navy from the top of the screen (under the status bar, whose icons turn white over it), the control-menu box (zoom, minimize, close; also Alt+Space), the title, and the minimize button where the system has one (Android); a window besides the app's also gets the close button (captionButtons)")).overloads.add Overload(params: @[], returns: "", call: c135_captionBar)
  controls.mgetOrPut("`&lt;`", Control(name: "`&lt;`", module: "business", doc: "a is before b.")).overloads.add Overload(params: @[Param(name: "a", typ: "Date", default: "", kind: kNone), Param(name: "b", typ: "Date", default: "", kind: kNone)], returns: "bool", call: nil)
  controls.mgetOrPut("`&lt;=`", Control(name: "`&lt;=`", module: "business", doc: "a is before b or the same day.")).overloads.add Overload(params: @[Param(name: "a", typ: "Date", default: "", kind: kNone), Param(name: "b", typ: "Date", default: "", kind: kNone)], returns: "bool", call: nil)
  controls.mgetOrPut("`$`", Control(name: "`$`", module: "business", doc: "The date as dateStyle writes it (\"\" when it is not valid).")).overloads.add Overload(params: @[Param(name: "d", typ: "Date", default: "", kind: kNone)], returns: "string", call: nil)
  controls.mgetOrPut("calendarSize", Control(name: "calendarSize", module: "business", doc: "How big calendar is -- its width and height, a day's cell's -- at the sizes now (a finger's cells wider): for a pane that is to hold it whole.")).overloads.add Overload(params: @[], returns: "tuple[w, h, cw, ch: int]", call: c139_calendarSize)
  controls.mgetOrPut("calendar", Control(name: "calendar", module: "business", doc: "A month calendar bound to d: click or tap a day; the arrows move a day or a week, Page Up / Page Down a month, Home / End the first / last day; the wheel and the < > buttons show other months.")).overloads.add Overload(params: @[Param(name: "d", typ: "var Date", default: "", kind: kNone), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: nil)
  controls.mgetOrPut("datePicker", Control(name: "datePicker", module: "business", doc: "A date field (typed in dateStyle) with a drop-down calendar (its button, Enter, Alt+Down or F4; F4, Alt+Up or Esc close it). With the focus, Up / Down move a day and Page Up / Page Down a month.")).overloads.add Overload(params: @[Param(name: "d", typ: "var Date", default: "", kind: kNone), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: nil)
  controls.mgetOrPut("column", Control(name: "column", module: "business", doc: "A column of text (or of kind); the others below are short cuts.")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "width", typ: "int", default: "100", kind: kInt), Param(name: "align", typ: "Align", default: "alLeft", kind: kEnum), Param(name: "editable", typ: "bool", default: "false", kind: kBool), Param(name: "kind", typ: "CellKind", default: "ckText", kind: kEnum), Param(name: "choices", typ: "openArray[string]", default: "[]", kind: kStrs)], returns: "Column", call: c142_column)
  controls.mgetOrPut("numberColumn", Control(name: "numberColumn", module: "business", doc: "Numbers, right aligned.")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "width", typ: "int", default: "90", kind: kInt), Param(name: "editable", typ: "bool", default: "false", kind: kBool)], returns: "Column", call: c143_numberColumn)
  controls.mgetOrPut("checkColumn", Control(name: "checkColumn", module: "business", doc: "Check boxes; a click flips them.")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "width", typ: "int", default: "40", kind: kInt), Param(name: "editable", typ: "bool", default: "true", kind: kBool)], returns: "Column", call: c144_checkColumn)
  controls.mgetOrPut("colorColumn", Control(name: "colorColumn", module: "business", doc: "Blocks of color (status lights).")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "width", typ: "int", default: "34", kind: kInt)], returns: "Column", call: c145_colorColumn)
  controls.mgetOrPut("progressColumn", Control(name: "progressColumn", module: "business", doc: "Progress bars (\"0.62\" or \"62%\").")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "width", typ: "int", default: "100", kind: kInt)], returns: "Column", call: c146_progressColumn)
  controls.mgetOrPut("choiceColumn", Control(name: "choiceColumn", module: "business", doc: "Text picked from choices in a drop-down list.")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "choices", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "width", typ: "int", default: "120", kind: kInt), Param(name: "editable", typ: "bool", default: "true", kind: kBool)], returns: "Column", call: c147_choiceColumn)
  controls.mgetOrPut("buttonColumn", Control(name: "buttonColumn", module: "business", doc: "Push buttons showing the text; a click is clicked.")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "width", typ: "int", default: "80", kind: kInt)], returns: "Column", call: c148_buttonColumn)
  controls.mgetOrPut("linkColumn", Control(name: "linkColumn", module: "business", doc: "Links (blue underlined text); a click is clicked.")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "width", typ: "int", default: "100", kind: kInt)], returns: "Column", call: c149_linkColumn)
  controls.mgetOrPut("iconColumn", Control(name: "iconColumn", module: "business", doc: "Icons: the text is a pixel icon (\"Sheet\", \"pxSheet\" or pxSheet itself) or an icon-font glyph.")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "width", typ: "int", default: "28", kind: kInt)], returns: "Column", call: c150_iconColumn)
  controls.mgetOrPut("customColumn", Control(name: "customColumn", module: "business", doc: "Cells drawn by paint (a sparkline, a rating, a gauge...).")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "width", typ: "int", default: "", kind: kInt), Param(name: "paint", typ: "proc (row: int; r: Rect; selected: bool)", default: "", kind: kNone)], returns: "Column", call: nil)
  controls.mgetOrPut("cellStyle", Control(name: "cellStyle", module: "business", doc: "A cell's look for grid's style (a color left out is the grid's).")).overloads.add Overload(params: @[Param(name: "fg", typ: "Color", default: "Color()", kind: kColor), Param(name: "bg", typ: "Color", default: "Color()", kind: kColor), Param(name: "bold", typ: "bool", default: "false", kind: kBool)], returns: "CellStyle", call: c152_cellStyle)
  controls.mgetOrPut("isChecked", Control(name: "isChecked", module: "business", doc: "How a check box cell reads its text.")).overloads.add Overload(params: @[Param(name: "s", typ: "string", default: "", kind: kStr)], returns: "bool", call: c153_isChecked)
  controls.mgetOrPut("namedColor", Control(name: "namedColor", module: "business", doc: "\"#RRGGBB\", \"#RGB\" or a 3.1 palette name (\"green\", \"red\", \"navy\", \"orange\"...); alpha 0 when it is none.")).overloads.add Overload(params: @[Param(name: "s", typ: "string", default: "", kind: kStr)], returns: "Color", call: c154_namedColor)
  controls.mgetOrPut("gridEdit", Control(name: "gridEdit", module: "business", doc: "Open the editor on cell row, col of the next grid drawn (a \"Rename\" command, say). selectTo: select only the text before it (a file name without its extension); -1 selects all.")).overloads.add Overload(params: @[Param(name: "row", typ: "int", default: "", kind: kInt), Param(name: "col", typ: "int", default: "", kind: kInt), Param(name: "selectTo", typ: "int", default: "-1", kind: kInt)], returns: "", call: c155_gridEdit)
  controls.mgetOrPut("grid", Control(name: "grid", module: "business", doc: "A table of rows rows; cell(row, col) gives the text of the cells on screen (so a million rows cost what the visible ones cost). Click a header to sort, drag its edge to resize; arrows, Enter, F2 to edit an editable cell (or just type). height is in rows (-1 fills). sortColumn, sortDescending: the order the rows are in, for the arrow in the header (else the grid remembers the last header click). ic")).overloads.add Overload(params: @[Param(name: "cols", typ: "var seq[Column]", default: "", kind: kNone), Param(name: "rows", typ: "int", default: "", kind: kInt), Param(name: "cell", typ: "proc (row, col: int): string", default: "", kind: kNone), Param(name: "sel", typ: "var int", default: "", kind: kVInt), Param(name: "height", typ: "int", default: "10", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "sortColumn", typ: "int", default: "-1", kind: kInt), Param(name: "sortDescending", typ: "bool", default: "false", kind: kBool), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "icon", typ: "proc (row: int): Icon", default: "nil", kind: kNone), Param(name: "typeToEdit", typ: "bool", default: "true", kind: kBool), Param(name: "tapActivates", typ: "bool", default: "false", kind: kBool), Param(name: "style", typ: "proc (row, col: int): CellStyle", default: "nil", kind: kNone), Param(name: "rowHeaders", typ: "bool", default: "false", kind: kBool), Param(name: "footer", typ: "proc (col: int): string", default: "nil", kind: kNone), Param(name: "editText", typ: "proc (row, col: int): string", default: "nil", kind: kNone)], returns: "GridEvent", call: nil)
  controls.mgetOrPut("grid", Control(name: "grid", module: "business", doc: "A grid where many rows can be selected: marked[row]; sel is the row with the focus. Ctrl+click toggles a row, Shift+click selects a range, Ctrl+A all, dragging from below the rows draws a selection rectangle; checkboxes adds a check box to every row. On a touch screen, once a row is marked (long press, or its check box), taps mark more rows. dragRows: dragging a row reports dragStarted (call start")).overloads.add Overload(params: @[Param(name: "cols", typ: "var seq[Column]", default: "", kind: kNone), Param(name: "rows", typ: "int", default: "", kind: kInt), Param(name: "cell", typ: "proc (row, col: int): string", default: "", kind: kNone), Param(name: "sel", typ: "var int", default: "", kind: kVInt), Param(name: "marked", typ: "var seq[bool]", default: "", kind: kNone), Param(name: "height", typ: "int", default: "10", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "sortColumn", typ: "int", default: "-1", kind: kInt), Param(name: "sortDescending", typ: "bool", default: "false", kind: kBool), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "icon", typ: "proc (row: int): Icon", default: "nil", kind: kNone), Param(name: "typeToEdit", typ: "bool", default: "true", kind: kBool), Param(name: "tapActivates", typ: "bool", default: "false", kind: kBool), Param(name: "checkboxes", typ: "bool", default: "false", kind: kBool), Param(name: "dragRows", typ: "bool", default: "false", kind: kBool), Param(name: "dropOk", typ: "proc (row: int): bool", default: "nil", kind: kNone), Param(name: "style", typ: "proc (row, col: int): CellStyle", default: "nil", kind: kNone), Param(name: "rowHeaders", typ: "bool", default: "false", kind: kBool), Param(name: "footer", typ: "proc (col: int): string", default: "nil", kind: kNone), Param(name: "editText", typ: "proc (row, col: int): string", default: "nil", kind: kNone), Param(name: "badges", typ: "proc (row: int): seq[Color]", default: "nil", kind: kNone)], returns: "GridEvent", call: nil)
  controls.mgetOrPut("grid", Control(name: "grid", module: "business", doc: "(0.99.5) The same, cell(row, col, into) adding the cell's text to into (empty as it comes: into.add \"Row \"; into.addInt row) where the other gives a new string: the text made in a buffer the grid keeps, a grid of 100,000 rows scrolled allocates nothing a frame.")).overloads.add Overload(params: @[Param(name: "cols", typ: "var seq[Column]", default: "", kind: kNone), Param(name: "rows", typ: "int", default: "", kind: kInt), Param(name: "cell", typ: "proc (row, col: int; into: var string)", default: "", kind: kNone), Param(name: "sel", typ: "var int", default: "", kind: kVInt), Param(name: "height", typ: "int", default: "10", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "sortColumn", typ: "int", default: "-1", kind: kInt), Param(name: "sortDescending", typ: "bool", default: "false", kind: kBool), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "icon", typ: "proc (row: int): Icon", default: "nil", kind: kNone), Param(name: "typeToEdit", typ: "bool", default: "true", kind: kBool), Param(name: "tapActivates", typ: "bool", default: "false", kind: kBool), Param(name: "style", typ: "proc (row, col: int): CellStyle", default: "nil", kind: kNone), Param(name: "rowHeaders", typ: "bool", default: "false", kind: kBool), Param(name: "footer", typ: "proc (col: int): string", default: "nil", kind: kNone), Param(name: "editText", typ: "proc (row, col: int): string", default: "nil", kind: kNone)], returns: "GridEvent", call: nil)
  controls.mgetOrPut("grid", Control(name: "grid", module: "business", doc: "(0.99.5) A grid where many rows can be selected, its cells' text added to into.")).overloads.add Overload(params: @[Param(name: "cols", typ: "var seq[Column]", default: "", kind: kNone), Param(name: "rows", typ: "int", default: "", kind: kInt), Param(name: "cell", typ: "proc (row, col: int; into: var string)", default: "", kind: kNone), Param(name: "sel", typ: "var int", default: "", kind: kVInt), Param(name: "marked", typ: "var seq[bool]", default: "", kind: kNone), Param(name: "height", typ: "int", default: "10", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "sortColumn", typ: "int", default: "-1", kind: kInt), Param(name: "sortDescending", typ: "bool", default: "false", kind: kBool), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "icon", typ: "proc (row: int): Icon", default: "nil", kind: kNone), Param(name: "typeToEdit", typ: "bool", default: "true", kind: kBool), Param(name: "tapActivates", typ: "bool", default: "false", kind: kBool), Param(name: "checkboxes", typ: "bool", default: "false", kind: kBool), Param(name: "dragRows", typ: "bool", default: "false", kind: kBool), Param(name: "dropOk", typ: "proc (row: int): bool", default: "nil", kind: kNone), Param(name: "style", typ: "proc (row, col: int): CellStyle", default: "nil", kind: kNone), Param(name: "rowHeaders", typ: "bool", default: "false", kind: kBool), Param(name: "footer", typ: "proc (col: int): string", default: "nil", kind: kNone), Param(name: "editText", typ: "proc (row, col: int): string", default: "nil", kind: kNone), Param(name: "badges", typ: "proc (row: int): seq[Color]", default: "nil", kind: kNone)], returns: "GridEvent", call: nil)
  controls.mgetOrPut("grid", Control(name: "grid", module: "business", doc: "A table showing data (rows of cells).")).overloads.add Overload(params: @[Param(name: "cols", typ: "var seq[Column]", default: "", kind: kNone), Param(name: "data", typ: "seq[seq[string]]", default: "", kind: kNone), Param(name: "sel", typ: "var int", default: "", kind: kVInt), Param(name: "height", typ: "int", default: "10", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "sortColumn", typ: "int", default: "-1", kind: kInt), Param(name: "sortDescending", typ: "bool", default: "false", kind: kBool), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "style", typ: "proc (row, col: int): CellStyle", default: "nil", kind: kNone), Param(name: "rowHeaders", typ: "bool", default: "false", kind: kBool), Param(name: "footer", typ: "proc (col: int): string", default: "nil", kind: kNone)], returns: "GridEvent", call: nil)
  controls.mgetOrPut("sortRows", Control(name: "sortRows", module: "business", doc: "Sort table rows by column col: as numbers when every cell is one (thousands separators allowed), else alphabetically ignoring case.")).overloads.add Overload(params: @[Param(name: "data", typ: "var seq[seq[string]]", default: "", kind: kNone), Param(name: "col", typ: "int", default: "", kind: kInt), Param(name: "descending", typ: "bool", default: "false", kind: kBool)], returns: "", call: nil)
  controls.mgetOrPut("leaf", Control(name: "leaf", module: "business", doc: "A node without children; true when it was clicked.")).overloads.add Overload(params: @[Param(name: "label", typ: "string", default: "", kind: kStr), Param(name: "icon", typ: "bool", default: "true", kind: kBool), Param(name: "pic", typ: "", default: "Icon()", kind: kNone), Param(name: "id", typ: "string", default: "\"\"", kind: kStr)], returns: "bool", call: c162_leaf)
  controls.mgetOrPut("treeClicked", Control(name: "treeClicked", module: "business", doc: "Inside or right after a tree: the node clicked this frame (\"\" if none).")).overloads.add Overload(params: @[], returns: "string", call: c163_treeClicked)
  controls.mgetOrPut("iconView", Control(name: "iconView", module: "business", doc: "Items as large pictures with their names under them, in rows (the \"Large icons\" view of a file manager); with detail as tiles: the picture at the left, the name and a line or two of detail(i) beside it. picture(i, r) draws item i into r (an icon, a thumbnail with drawBitmap). With oneLine, small tiles of one line each: the picture and the name beside it (\"Small icons\"); columnWise too, the items d")).overloads.add Overload(params: @[Param(name: "count", typ: "int", default: "", kind: kInt), Param(name: "label", typ: "proc (i: int): string", default: "", kind: kNone), Param(name: "picture", typ: "proc (i: int; r: Rect)", default: "", kind: kNone), Param(name: "sel", typ: "var int", default: "", kind: kVInt), Param(name: "marked", typ: "var seq[bool]", default: "", kind: kNone), Param(name: "tile", typ: "int", default: "0", kind: kInt), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "tapActivates", typ: "bool", default: "false", kind: kBool), Param(name: "checkboxes", typ: "bool", default: "false", kind: kBool), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "picSize", typ: "int", default: "0", kind: kInt), Param(name: "detail", typ: "proc (i: int): string", default: "nil", kind: kNone), Param(name: "dragItems", typ: "bool", default: "false", kind: kBool), Param(name: "dropOk", typ: "proc (i: int): bool", default: "nil", kind: kNone), Param(name: "oneLine", typ: "bool", default: "false", kind: kBool), Param(name: "columnWise", typ: "bool", default: "false", kind: kBool)], returns: "GridEvent", call: nil)
  controls.mgetOrPut("breadcrumb", Control(name: "breadcrumb", module: "business", doc: "The parts of a path as buttons in a row (\"C: > Users > me\"); returns the index of the part clicked, -1 if none. Parts that do not fit are folded into a \"<<\" button at the start. One stop of Tab: Left and Right go along its parts, Home and End to its ends, Enter or Space opens one.")).overloads.add Overload(params: @[Param(name: "parts", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "int", call: c165_breadcrumb)
  controls.mgetOrPut("imageView", Control(name: "imageView", module: "business", doc: "A picture to look at: fitted into the view while zoom is 0, else zoom screen pixels per picture pixel (1.0: actual size). The wheel zooms about the point under the mouse (+ / - / 0 with the focus, about the middle), a double click or double tap goes between fitted and actual size, dragging (a finger, the arrow keys) moves it.")).overloads.add Overload(params: @[Param(name: "b", typ: "Bitmap", default: "", kind: kNone), Param(name: "zoom", typ: "var float", default: "", kind: kVFloat), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt)], returns: "", call: nil)
  controls.mgetOrPut("progressBox", Control(name: "progressBox", module: "business", doc: "A modal box with a progress bar while open; true (once) when the user cancels (Cancel or Esc).")).overloads.add Overload(params: @[Param(name: "open", typ: "var bool", default: "", kind: kVBool), Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "message", typ: "string", default: "", kind: kStr), Param(name: "value", typ: "float", default: "", kind: kFloat), Param(name: "detail", typ: "string", default: "\"\"", kind: kStr), Param(name: "canCancel", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c167_progressBox)
  controls.mgetOrPut("splitBar", Control(name: "splitBar", module: "business", doc: "The thickness of the bar of split and vsplit.")).overloads.add Overload(params: @[], returns: "int", call: c168_splitBar)
  controls.mgetOrPut("paneBeside", Control(name: "paneBeside", module: "business", doc: "A pane paneW logical pixels wide fits beside content that needs minMain (not on phones held upright).")).overloads.add Overload(params: @[Param(name: "paneW", typ: "int", default: "", kind: kInt), Param(name: "minMain", typ: "int", default: "320", kind: kInt)], returns: "bool", call: c169_paneBeside)
  controls.mgetOrPut("checkList", Control(name: "checkList", module: "business", doc: "A list with a check box on each item: a click, a tap or Space flips the item; Up, Down, Page Up, Page Down, Home, End move.")).overloads.add Overload(params: @[Param(name: "items", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "checked", typ: "var seq[bool]", default: "", kind: kNone), Param(name: "rows", typ: "int", default: "6", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: nil)
  controls.mgetOrPut("numberEdit", Control(name: "numberEdit", module: "business", doc: "A right-aligned number field; shows `decimals` places (0 to 12) and thousands separators when it does not have the focus. Only numbers from `lo` to `hi` are taken (true when `v` changed); a little sum typed (\"12.5*4\", `evalNumber`) is taken as the number it makes. Clicking or tabbing into it selects the number, so typing replaces it. `style`: its digits' (large, bold); the field grows with them, o")).overloads.add Overload(params: @[Param(name: "v", typ: "var float", default: "", kind: kVFloat), Param(name: "decimals", typ: "int", default: "2", kind: kInt), Param(name: "w", typ: "int", default: "110", kind: kInt), Param(name: "lo", typ: "", default: "NegInf", kind: kNone), Param(name: "hi", typ: "", default: "Inf", kind: kNone), Param(name: "thousands", typ: "bool", default: "true", kind: kBool), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "h", typ: "int", default: "0", kind: kInt), Param(name: "style", typ: "", default: "TextStyle()", kind: kNone)], returns: "bool", call: c171_numberEdit)
  controls.mgetOrPut("intEdit", Control(name: "intEdit", module: "business", doc: "A right-aligned whole-number field. Only whole numbers from lo to hi are taken (true when v changed); clicking or tabbing into it selects the number, so typing replaces it. style and h as numberEdit's.")).overloads.add Overload(params: @[Param(name: "v", typ: "var int", default: "", kind: kVInt), Param(name: "w", typ: "int", default: "80", kind: kInt), Param(name: "lo", typ: "", default: "low(int)", kind: kNone), Param(name: "hi", typ: "", default: "high(int)", kind: kNone), Param(name: "thousands", typ: "bool", default: "false", kind: kBool), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "h", typ: "int", default: "0", kind: kInt), Param(name: "style", typ: "", default: "TextStyle()", kind: kNone)], returns: "bool", call: c172_intEdit)
  controls.mgetOrPut("comboEdit", Control(name: "comboEdit", module: "business", doc: "A text field that suggests matching items as you type (or lists them all from its button, Alt+Down, F4, or Enter when no list is open; F4, Alt+Up or Esc close it). Up/Down, Enter, Esc work in the list; none is picked until Down (or the mouse) points at one, so Enter on its own keeps what was typed.")).overloads.add Overload(params: @[Param(name: "text", typ: "var string", default: "", kind: kVStr), Param(name: "items", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c173_comboEdit)
  controls.mgetOrPut("link", Control(name: "link", module: "business", doc: "Underlined clickable text; true when clicked (or Enter/Space).")).overloads.add Overload(params: @[Param(name: "caption", typ: "string", default: "", kind: kStr), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c174_link)
  controls.mgetOrPut("buttonRow", Control(name: "buttonRow", module: "business", doc: "Buttons right-aligned in a row (the first is the default); returns which was clicked (1-based), 0 if none.")).overloads.add Overload(params: @[Param(name: "labels", typ: "openArray[string]", default: "", kind: kStrs)], returns: "int", call: c175_buttonRow)
  controls.mgetOrPut("saveChangesBox", Control(name: "saveChangesBox", module: "business", doc: "The question before work is lost, while open: \"Do you want to save the changes to “Report”?\" -- Yes, No and Cancel in Classic; Save, Don't Save and Cancel, with what is at stake under it, in the newer looks. Esc is Cancel. Ask it when the document closes, the app quits or another document replaces it -- and only then: work saved by itself (on a phone) needs no question.")).overloads.add Overload(params: @[Param(name: "open", typ: "var bool", default: "", kind: kVBool), Param(name: "name", typ: "string", default: "", kind: kStr)], returns: "SaveChoice", call: c176_saveChangesBox)
  controls.mgetOrPut("closeGuard", Control(name: "closeGuard", module: "business", doc: "Call once a frame, after the window's content: when the user closes the window (its close button, Alt+F4, Exit) while dirty, the app asks saveChangesBox instead of closing. Save calls save -- true when it saved: the app closes; false (no file picked, the disk full): it stays --, Don't Save closes, Cancel stays. True in the frame the app is to close.")).overloads.add Overload(params: @[Param(name: "dirty", typ: "bool", default: "", kind: kBool), Param(name: "name", typ: "string", default: "", kind: kStr), Param(name: "save", typ: "proc (): bool {.closure.}", default: "nil", kind: kNone)], returns: "bool", call: c177_closeGuard)
  controls.mgetOrPut("icon", Control(name: "icon", module: "extras", doc: "An icon of the icon font (nfStar...) as a widget, size times the text size; returns where it is.")).overloads.add Overload(params: @[Param(name: "glyph", typ: "string", default: "", kind: kStr), Param(name: "color", typ: "Color", default: "Color()", kind: kColor), Param(name: "size", typ: "float", default: "1.0", kind: kFloat)], returns: "Rect", call: c178_icon)
  controls.mgetOrPut("iconLabel", Control(name: "iconLabel", module: "extras", doc: "An icon followed by a label: iconLabel(nfFolder, \"Documents\").")).overloads.add Overload(params: @[Param(name: "glyph", typ: "string", default: "", kind: kStr), Param(name: "s", typ: "string", default: "", kind: kStr), Param(name: "color", typ: "Color", default: "Color()", kind: kColor), Param(name: "iconColor", typ: "Color", default: "Color()", kind: kColor), Param(name: "bold", typ: "bool", default: "false", kind: kBool)], returns: "", call: c179_iconLabel)
  controls.mgetOrPut("heading", Control(name: "heading", module: "extras", doc: "A title in large bold text (level 1 largest .. 4).")).overloads.add Overload(params: @[Param(name: "s", typ: "string", default: "", kind: kStr), Param(name: "level", typ: "int", default: "1", kind: kInt), Param(name: "color", typ: "Color", default: "Color()", kind: kColor)], returns: "", call: c180_heading)
  controls.mgetOrPut("styledText", Control(name: "styledText", module: "extras", doc: "One line of text in any style (style(italic = true, size = 1.2)), taller by what its marks reach out of the line (vowelled Arabic: inkReach).")).overloads.add Overload(params: @[Param(name: "s", typ: "string", default: "", kind: kStr), Param(name: "st", typ: "TextStyle", default: "", kind: kNone), Param(name: "color", typ: "Color", default: "Color()", kind: kColor)], returns: "", call: nil)
  controls.mgetOrPut("searchBox", Control(name: "searchBox", module: "extras", doc: "A text box with a magnifier and a clear button; true when the text changed. Esc clears it. (On a phone its keyboard's Enter says Search.)")).overloads.add Overload(params: @[Param(name: "s", typ: "var string", default: "", kind: kVStr), Param(name: "placeholder", typ: "string", default: "\"Search\"", kind: kStr), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c182_searchBox)
  controls.mgetOrPut("quietInk", Control(name: "quietInk", module: "extras", doc: "Secondary words -- a field's caption, a note under a row -- quieter than the text but still read clearly on bg (the window when not given): the text's color moved toward bg only as far as 4.5 to 1 allows.")).overloads.add Overload(params: @[Param(name: "bg", typ: "Color", default: "Color()", kind: kColor)], returns: "Color", call: c183_quietInk)
  controls.mgetOrPut("checkFields", Control(name: "checkFields", module: "extras", doc: "Every inputField with a check or required shows what is wrong now, those not yet left too -- the form's Save pressed (0.94): its errors in their places, the rest kept as typed.")).overloads.add Overload(params: @[], returns: "", call: c184_checkFields)
  controls.mgetOrPut("inputField", Control(name: "inputField", module: "extras", doc: "A text box with what goes with it, as phones draw a form's field (0.93): its label over it, an icon (a glyph: nfEnvelope...) in its start, a caption under it -- a hint of what to type, in quieter words -- and error in the caption's place when what is typed is not right (the box ringed in red). The label and the caption start where the icon does, a little room between them and the box (lookGap); pa")).overloads.add Overload(params: @[Param(name: "label", typ: "string", default: "", kind: kStr), Param(name: "s", typ: "var string", default: "", kind: kVStr), Param(name: "caption", typ: "string", default: "\"\"", kind: kStr), Param(name: "icon", typ: "string", default: "\"\"", kind: kStr), Param(name: "error", typ: "string", default: "\"\"", kind: kStr), Param(name: "hint", typ: "string", default: "\"\"", kind: kStr), Param(name: "password", typ: "bool", default: "false", kind: kBool), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "check", typ: "proc (s: string): string", default: "nil", kind: kNone), Param(name: "required", typ: "bool", default: "false", kind: kBool)], returns: "bool", call: c185_inputField)
  controls.mgetOrPut("codeInput", Control(name: "codeInput", module: "extras", doc: "A one-time code's boxes (0.93): digits of them in a row, the code s a character in each -- typed, each fills the next box; Backspace empties the last; a code pasted (Ctrl+V) fills them all. numeric: digits only, and a phone's keyboard of digits. One stop for Tab; true when the code changed (it is whole when s.len == digits).")).overloads.add Overload(params: @[Param(name: "s", typ: "var string", default: "", kind: kVStr), Param(name: "digits", typ: "int", default: "6", kind: kInt), Param(name: "numeric", typ: "bool", default: "true", kind: kBool), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "label", typ: "string", default: "\"Code\"", kind: kStr)], returns: "bool", call: c186_codeInput)
  controls.mgetOrPut("dropZone", Control(name: "dropZone", module: "extras", doc: "A place to drop files (0.93): a box of dashes as wide as the row, an arrow going up in it, label and under it hint -- what files, how big. A drag of the app's own over it (one of kind) makes it solid and says \"Release to drop\"; files let go on it -- from the system's file manager too -- come back in files. Clicked or tapped: browse, for the app's file dialog. One stop for Tab.")).overloads.add Overload(params: @[Param(name: "label", typ: "string", default: "\"Drop files here or browse\"", kind: kStr), Param(name: "hint", typ: "string", default: "\"\"", kind: kStr), Param(name: "h", typ: "int", default: "0", kind: kInt), Param(name: "kind", typ: "string", default: "\"files\"", kind: kStr), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "DropZone", call: c187_dropZone)
  controls.mgetOrPut("switchSize", Control(name: "switchSize", module: "extras", doc: "The size of a switch's slot (bigger on touch screens). (Gloss: wider, room for its ON and OFF)")).overloads.add Overload(params: @[], returns: "tuple[w, h: int]", call: c188_switchSize)
  controls.mgetOrPut("switchAt", Control(name: "switchAt", module: "extras", doc: "The behavior of a slide switch at track (hit: the interaction of the widget it is part of, which may be bigger): a click or a tap flips it, the thumb can be slid with the mouse or a finger, Space flips it, Left / Right turn it off / on. Draws it; true when it changed.")).overloads.add Overload(params: @[Param(name: "id", typ: "Id", default: "", kind: kInt), Param(name: "track", typ: "Rect", default: "", kind: kRect), Param(name: "v", typ: "var bool", default: "", kind: kVBool), Param(name: "hit", typ: "var Hit", default: "", kind: kNone), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: nil)
  controls.mgetOrPut("toggle", Control(name: "toggle", module: "extras", doc: "An on/off slide switch with a label; true when flipped. Click, tap or slide it; Space, Left and Right with the focus; Alt + its letter.")).overloads.add Overload(params: @[Param(name: "label", typ: "string", default: "", kind: kStr), Param(name: "v", typ: "var bool", default: "", kind: kVBool), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c190_toggle)
  controls.mgetOrPut("segmented", Control(name: "segmented", module: "extras", doc: "Buttons joined in a row, one of them pressed in: a choice of a few. w: its width (0: its labels', in a tableGroup the row's -- 0.99.32). A click or a tap picks one; Left, Right, Home and End move the choice; Alt + a letter picks that one.")).overloads.add Overload(params: @[Param(name: "options", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "sel", typ: "var int", default: "", kind: kVInt), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c191_segmented)
  controls.mgetOrPut("frostedSurface", Control(name: "frostedSurface", module: "extras", doc: "Frosted glass: what is under it blurred, the window's color over it most of the way, rounded, a soft shadow and a hairline -- the Glass look's menus' and dialogs' face.")).overloads.add Overload(params: @[], returns: "Surface", call: c192_frostedSurface)
  controls.mgetOrPut("drawSurface", Control(name: "drawSurface", module: "extras", doc: "A surface's shadow, its blurred face and its border in r (what is drawn after it, over it).")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "s", typ: "Surface", default: "", kind: kNone)], returns: "", call: nil)
  controls.mgetOrPut("chips", Control(name: "chips", module: "extras", doc: "Rounded tags in a row that wraps: filters, labels, recipients. One stop for Tab: Left / Right move between them, Space or Enter clicks one, Delete closes it (closable).")).overloads.add Overload(params: @[Param(name: "items", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "selected", typ: "openArray[bool]", default: "[]", kind: kNone), Param(name: "closable", typ: "bool", default: "false", kind: kBool), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "ChipEvent", call: c194_chips)
  controls.mgetOrPut("badge", Control(name: "badge", module: "extras", doc: "A small rounded count or status label (\"3\", \"NEW\").")).overloads.add Overload(params: @[Param(name: "s", typ: "string", default: "", kind: kStr), Param(name: "bg", typ: "Color", default: "color(200, 0, 0)", kind: kColor), Param(name: "fg", typ: "Color", default: "color(255, 255, 255)", kind: kColor)], returns: "", call: c195_badge)
  controls.mgetOrPut("rating", Control(name: "rating", module: "extras", doc: "Stars to click or tap, 0..stars; clicking the current one clears it. With the focus: Left / Right one star less / more, Home none, End all.")).overloads.add Overload(params: @[Param(name: "v", typ: "var int", default: "", kind: kVInt), Param(name: "stars", typ: "int", default: "5", kind: kInt), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c196_rating)
  controls.mgetOrPut("spinner", Control(name: "spinner", module: "extras", doc: "A busy indicator: dots going round (animates by itself) -- Glass and Gloss: spokes, the light going round them; Harmony (0.99.32): an arc of the accent going round. A screen reader reads it as \"Busy\".")).overloads.add Overload(params: @[Param(name: "size", typ: "int", default: "0", kind: kInt), Param(name: "color", typ: "Color", default: "Color()", kind: kColor)], returns: "", call: c197_spinner)
  controls.mgetOrPut("dismissToast", Control(name: "dismissToast", module: "extras", doc: "Closes the balloon (toast) now.")).overloads.add Overload(params: @[], returns: "", call: c198_dismissToast)
  controls.mgetOrPut("toastShown", Control(name: "toastShown", module: "extras", doc: "A balloon (toast) is on screen.")).overloads.add Overload(params: @[], returns: "bool", call: c199_toastShown)
  controls.mgetOrPut("toastArea", Control(name: "toastArea", module: "extras", doc: "Where the balloon was drawn last (empty before the first one).")).overloads.add Overload(params: @[], returns: "Rect", call: c200_toastArea)
  controls.mgetOrPut("colorPicker", Control(name: "colorPicker", module: "extras", doc: "The 48 basic colors of the 3.1 color dialog to pick from (a click, a tap, or the arrow keys with the focus), a preview and a \"#RRGGBB\" box to type any color in. True when c changed.")).overloads.add Overload(params: @[Param(name: "c", typ: "var Color", default: "", kind: kNone), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: nil)
  controls.mgetOrPut("checkedFill", Control(name: "checkedFill", module: "extras", doc: "c filling r over a checkerboard where it is see-through (a color with its opacity).")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "c", typ: "Color", default: "", kind: kColor)], returns: "", call: c202_checkedFill)
  controls.mgetOrPut("openColorDialog", Control(name: "openColorDialog", module: "extras", doc: "Opens the Color dialog for key at color c; colorDialogResult(key) gives the color chosen (colorWell does both). alpha: its opacity too, to Transparent (the color chosen keeps it; else it is opaque).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "c", typ: "Color", default: "", kind: kColor), Param(name: "title", typ: "string", default: "\"Color\"", kind: kStr), Param(name: "alpha", typ: "bool", default: "false", kind: kBool)], returns: "", call: c203_openColorDialog)
  controls.mgetOrPut("colorDialogResult", Control(name: "colorDialogResult", module: "extras", doc: "True once, after OK in the Color dialog opened for key: c is set.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "c", typ: "var Color", default: "", kind: kNone)], returns: "bool", call: nil)
  controls.mgetOrPut("colorWell", Control(name: "colorWell", module: "extras", doc: "A swatch of c in a sunken frame: a click (Enter, Space) opens the Color dialog -- the basic and custom colors, the spectrum, Hue / Sat / Lum, Red / Green / Blue, \"#RRGGBB\" -- and OK sets c (true then). Use one wherever a color is chosen; key tells the wells apart. alpha: its opacity too (Opacity, Transparent, Opaque; the swatch over a checkerboard): for a color that may be see-through -- a fill, a")).overloads.add Overload(params: @[Param(name: "c", typ: "var Color", default: "", kind: kNone), Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "title", typ: "string", default: "\"Color\"", kind: kStr), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "alpha", typ: "bool", default: "false", kind: kBool)], returns: "bool", call: nil)
  controls.mgetOrPut("timePicker", Control(name: "timePicker", module: "extras", doc: "Hours (0..23) and minutes as two spin boxes.")).overloads.add Overload(params: @[Param(name: "h", typ: "var int", default: "", kind: kVInt), Param(name: "m", typ: "var int", default: "", kind: kVInt), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c206_timePicker)
  controls.mgetOrPut("lineView", Control(name: "lineView", module: "extras", doc: "A fast read-only view of count lines (only the visible ones are asked for): logs, big text files, hex dumps. A click (or the arrows) selects a line, Shift or a mouse drag extends, Ctrl+A all, Ctrl+C copies them. The wheel scrolls (Shift + the wheel sideways), a finger drags. wrap is off: long lines scroll sideways. (0.99.27) lineInto writes line i into s (emptied for it, its room kept from line to")).overloads.add Overload(params: @[Param(name: "count", typ: "int", default: "", kind: kInt), Param(name: "lineInto", typ: "proc (i: int; s: var string)", default: "", kind: kNone), Param(name: "sel", typ: "var int", default: "", kind: kVInt), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "mono", typ: "bool", default: "true", kind: kBool), Param(name: "numbers", typ: "bool", default: "false", kind: kBool), Param(name: "wrap", typ: "bool", default: "false", kind: kBool)], returns: "LineViewEvent", call: nil)
  controls.mgetOrPut("lineView", Control(name: "lineView", module: "extras", doc: "lineView with each line made by line (a text of its own each frame for each line shown).")).overloads.add Overload(params: @[Param(name: "count", typ: "int", default: "", kind: kInt), Param(name: "line", typ: "proc (i: int): string", default: "", kind: kNone), Param(name: "sel", typ: "var int", default: "", kind: kVInt), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "mono", typ: "bool", default: "true", kind: kBool), Param(name: "numbers", typ: "bool", default: "false", kind: kBool), Param(name: "wrap", typ: "bool", default: "false", kind: kBool)], returns: "LineViewEvent", call: nil)
  controls.mgetOrPut("emptyState", Control(name: "emptyState", module: "extras", doc: "A framed area with a large glyph and a message (\"This folder is empty\", \"No results\"); h -1: the room left.")).overloads.add Overload(params: @[Param(name: "glyph", typ: "string", default: "", kind: kStr), Param(name: "msg", typ: "string", default: "", kind: kStr), Param(name: "h", typ: "int", default: "-1", kind: kInt), Param(name: "detail", typ: "string", default: "\"\"", kind: kStr)], returns: "", call: c209_emptyState)
  controls.mgetOrPut("busyState", Control(name: "busyState", module: "extras", doc: "A framed area with busy dots and a message (\"Loading...\").")).overloads.add Overload(params: @[Param(name: "msg", typ: "string", default: "", kind: kStr), Param(name: "h", typ: "int", default: "-1", kind: kInt)], returns: "", call: c210_busyState)
  controls.mgetOrPut("factList", Control(name: "factList", module: "extras", doc: "Label / value lines as a widget: factList({\"Size\": \"4.5 KB\", \"Modified\": \"today\"}); long values wrap under themselves.")).overloads.add Overload(params: @[Param(name: "facts", typ: "openArray[(string, string)]", default: "", kind: kNone), Param(name: "w", typ: "int", default: "0", kind: kInt)], returns: "", call: nil)
  controls.mgetOrPut("initialsOf", Control(name: "initialsOf", module: "extras", doc: "\"Sultan Al-Said\" -> \"SA\" (the first letters of the first two words).")).overloads.add Overload(params: @[Param(name: "name", typ: "string", default: "", kind: kStr)], returns: "string", call: c212_initialsOf)
  controls.mgetOrPut("avatar", Control(name: "avatar", module: "extras", doc: "A round badge with someone's initials, in a color of their own (from the name); true when clicked.")).overloads.add Overload(params: @[Param(name: "name", typ: "string", default: "", kind: kStr), Param(name: "size", typ: "int", default: "0", kind: kInt), Param(name: "color", typ: "Color", default: "Color()", kind: kColor)], returns: "bool", call: c213_avatar)
  controls.mgetOrPut("stepper", Control(name: "stepper", module: "extras", doc: "The steps of a task (a wizard, a checkout) as numbered circles joined by a line: done ones ticked, the current one highlighted. Returns the step clicked (only steps already done can be), -1 if none.")).overloads.add Overload(params: @[Param(name: "steps", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "current", typ: "int", default: "", kind: kInt), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "int", call: c214_stepper)
  controls.mgetOrPut("banner", Control(name: "banner", module: "extras", doc: "A colored strip with an icon, a message and buttons (\"Update\", \"Undo\"): the button clicked (1-based), 0 when closed with its x, -1 if none.")).overloads.add Overload(params: @[Param(name: "msg", typ: "string", default: "", kind: kStr), Param(name: "kind", typ: "BannerKind", default: "bkInfo", kind: kEnum), Param(name: "actions", typ: "openArray[string]", default: "[]", kind: kStrs), Param(name: "closable", typ: "bool", default: "true", kind: kBool)], returns: "int", call: c215_banner)
  controls.mgetOrPut("pager", Control(name: "pager", module: "extras", doc: "Page buttons: \"< 1 ... 4 5 6 ... 20 >\"; page is 0-based. True when it changed.")).overloads.add Overload(params: @[Param(name: "page", typ: "var int", default: "", kind: kVInt), Param(name: "pages", typ: "int", default: "", kind: kInt), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c216_pager)
  controls.mgetOrPut("bottomNav", Control(name: "bottomNav", module: "extras", doc: "")).overloads.add Overload(params: @[Param(name: "items", typ: "openArray[(string, string)]", default: "", kind: kNone), Param(name: "sel", typ: "var int", default: "", kind: kVInt), Param(name: "transition", typ: "NavTransition", default: "ptNone", kind: kEnum)], returns: "bool", call: nil)
  controls.mgetOrPut("bottomNav", Control(name: "bottomNav", module: "extras", doc: "bottomNav with a badge on the places that have news: a number in a red capsule at the top of the glyph (\"3\" unread; \"\" none). Numbers only, as the guide says -- for what the user would like to know of but needn't see at once. search: the place that is search -- with the glass effect a round button of its own at the bar's end, apart from the others.")).overloads.add Overload(params: @[Param(name: "items", typ: "openArray[(string, string)]", default: "", kind: kNone), Param(name: "sel", typ: "var int", default: "", kind: kVInt), Param(name: "badges", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "search", typ: "int", default: "-1", kind: kInt), Param(name: "transition", typ: "NavTransition", default: "ptNone", kind: kEnum)], returns: "bool", call: nil)
  controls.mgetOrPut("fab", Control(name: "fab", module: "extras", doc: "The round \"floating action button\" at the bottom right, over the content (the main action of a screen: new message, add item). Call it after the status or navigation bar and before the content.")).overloads.add Overload(params: @[Param(name: "glyph", typ: "string", default: "", kind: kStr), Param(name: "tip", typ: "string", default: "\"\"", kind: kStr), Param(name: "color", typ: "Color", default: "Color()", kind: kColor)], returns: "bool", call: c219_fab)
  controls.mgetOrPut("drawMeter", Control(name: "drawMeter", module: "extras", doc: "(0.99.32) meterBar's bar in r, drawn where you put it (in a row of your own): id makes it glide to frac (0 at once).")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "frac", typ: "float", default: "", kind: kFloat), Param(name: "color", typ: "Color", default: "Color()", kind: kColor), Param(name: "id", typ: "Id", default: "0", kind: kInt)], returns: "", call: c220_drawMeter)
  controls.mgetOrPut("sparkline", Control(name: "sparkline", module: "extras", doc: "A tiny line chart without axes, for a trend next to a number.")).overloads.add Overload(params: @[Param(name: "values", typ: "openArray[float]", default: "", kind: kFloats), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "h", typ: "int", default: "0", kind: kInt), Param(name: "color", typ: "Color", default: "Color()", kind: kColor), Param(name: "fillUnder", typ: "bool", default: "true", kind: kBool)], returns: "", call: c221_sparkline)
  controls.mgetOrPut("progressRing", Control(name: "progressRing", module: "extras", doc: "A round progress indicator, value from 0.0 to 1.0.")).overloads.add Overload(params: @[Param(name: "value", typ: "float", default: "", kind: kFloat), Param(name: "size", typ: "int", default: "0", kind: kInt), Param(name: "color", typ: "Color", default: "Color()", kind: kColor), Param(name: "showText", typ: "bool", default: "true", kind: kBool)], returns: "", call: c222_progressRing)
  controls.mgetOrPut("usageBar", Control(name: "usageBar", module: "extras", doc: "How full something is (a drive): a bar, red when over 90%.")).overloads.add Overload(params: @[Param(name: "used", typ: "int64", default: "", kind: kInt), Param(name: "total", typ: "int64", default: "", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "h", typ: "int", default: "0", kind: kInt)], returns: "", call: c223_usageBar)
  controls.mgetOrPut("rangeSlider", Control(name: "rangeSlider", module: "morecontrols", doc: "A track bar with two thumbs, lo and hi (minV <= lo <= hi <= maxV): drag either (the nearer is taken), or the band between them to move both. Keys: Tab stops at each end, the left first; the arrows move the focused one (Shift+arrows the other). True when either changed.")).overloads.add Overload(params: @[Param(name: "lo", typ: "var int", default: "", kind: kVInt), Param(name: "hi", typ: "var int", default: "", kind: kVInt), Param(name: "minV", typ: "int", default: "", kind: kInt), Param(name: "maxV", typ: "int", default: "", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "ticks", typ: "int", default: "10", kind: kInt), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c224_rangeSlider)
  controls.mgetOrPut("menuButton", Control(name: "menuButton", module: "morecontrols", doc: "A button with an arrow that drops a menu of items: the index chosen, or -1. (\"-\" in items is a separator.) A click, Space, Enter, Down, Alt+Down or F4 drop it.")).overloads.add Overload(params: @[Param(name: "label", typ: "string", default: "", kind: kStr), Param(name: "items", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "int", call: c225_menuButton)
  controls.mgetOrPut("splitButton", Control(name: "splitButton", module: "morecontrols", doc: "A button whose left part does its default (clicked: a click, Space, Enter) and whose arrow part drops a menu of the other ways (chose: the index, else -1; Alt+Down or F4 drop it too).")).overloads.add Overload(params: @[Param(name: "label", typ: "string", default: "", kind: kStr), Param(name: "items", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "tuple[clicked: bool, chose: int]", call: c226_splitButton)
  controls.mgetOrPut("tagInput", Control(name: "tagInput", module: "morecontrols", doc: "Tags as chips (each with its ×) and a box to type the next: Enter, a comma or Tab adds it, Backspace in the empty box takes the last off. True when the tags changed.")).overloads.add Overload(params: @[Param(name: "tags", typ: "var seq[string]", default: "", kind: kVStrs), Param(name: "text", typ: "var string", default: "", kind: kVStr), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "placeholder", typ: "string", default: "\"Add a tag\"", kind: kStr)], returns: "bool", call: c227_tagInput)
  controls.mgetOrPut("autocomplete", Control(name: "autocomplete", module: "morecontrols", doc: "A text box whose list of choices that begin with (or hold) what is typed drops under it: Down and Up pick, Enter or Tab or a click takes one, Esc closes it. True when the text changed.")).overloads.add Overload(params: @[Param(name: "s", typ: "var string", default: "", kind: kVStr), Param(name: "choices", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "rows", typ: "int", default: "6", kind: kInt), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c228_autocomplete)
  controls.mgetOrPut("knob", Control(name: "knob", module: "morecontrols", doc: "A round knob (a volume, a pan): drag up or right to turn it up, the wheel and the arrow keys too; its value under it.")).overloads.add Overload(params: @[Param(name: "v", typ: "var int", default: "", kind: kVInt), Param(name: "lo", typ: "int", default: "", kind: kInt), Param(name: "hi", typ: "int", default: "", kind: kInt), Param(name: "size", typ: "int", default: "0", kind: kInt), Param(name: "label", typ: "string", default: "\"\"", kind: kStr), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c229_knob)
  controls.mgetOrPut("led", Control(name: "led", module: "morecontrols", doc: "A small light: lit (in c, green when not given) or dark, with a label.")).overloads.add Overload(params: @[Param(name: "on", typ: "bool", default: "", kind: kBool), Param(name: "label", typ: "string", default: "\"\"", kind: kStr), Param(name: "c", typ: "Color", default: "Color()", kind: kColor)], returns: "", call: c230_led)
  controls.mgetOrPut("accordionHeader", Control(name: "accordionHeader", module: "morecontrols", doc: "One header of an accordion (sections of which one is open at a time): true when section index is the open one -- draw its contents then. A click opens it (or closes it when it was open: open -1).for i, t in [\"General\", \"Advanced\"]: if accordionHeader(t, i, openSection): label \"...\"")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "index", typ: "int", default: "", kind: kInt), Param(name: "open", typ: "var int", default: "", kind: kVInt)], returns: "bool", call: c231_accordionHeader)
  controls.mgetOrPut("timeline", Control(name: "timeline", module: "morecontrols", doc: "Events down a line: their time, a dot (the current one filled), the title and a line of detail.")).overloads.add Overload(params: @[Param(name: "items", typ: "openArray[tuple[time, title, detail: string]]", default: "", kind: kNone), Param(name: "current", typ: "int", default: "-1", kind: kInt)], returns: "", call: nil)
  controls.mgetOrPut("pill", Control(name: "pill", module: "morecontrols", doc: "A short word in a colored, rounded tag (\"Paid\", \"Overdue\", \"New\"). glyph: an icon before the word (pill(\"Healthy range\", goodColor(), nfCheck)). In the Glass and Gloss looks a capsule (0.88).")).overloads.add Overload(params: @[Param(name: "text", typ: "string", default: "", kind: kStr), Param(name: "c", typ: "Color", default: "Color()", kind: kColor), Param(name: "glyph", typ: "string", default: "\"\"", kind: kStr)], returns: "", call: c233_pill)
  controls.mgetOrPut("showSnackbar", Control(name: "showSnackbar", module: "morecontrols", doc: "Shows a bar at the bottom of the window saying what was just done (\"3 messages deleted\") with one action (action, \"\" none) for ms milliseconds: the Undo of today's apps. snackbar draws it and says when the action was clicked.")).overloads.add Overload(params: @[Param(name: "msg", typ: "string", default: "", kind: kStr), Param(name: "action", typ: "string", default: "\"Undo\"", kind: kStr), Param(name: "ms", typ: "int", default: "8000", kind: kInt)], returns: "", call: c234_showSnackbar)
  controls.mgetOrPut("snackbar", Control(name: "snackbar", module: "morecontrols", doc: "Draws the bar showSnackbar asked for (call it once a frame, after the window's content); true the frame its action is clicked (or Ctrl+Z pressed and no text box took it), which also takes the bar away.")).overloads.add Overload(params: @[], returns: "bool", call: c235_snackbar)
  controls.mgetOrPut("maskFormat", Control(name: "maskFormat", module: "records", doc: "value (the characters typed) laid into mask: maskFormat(\"96891234567\", \"+### #### ####\") is \"+968 9123 4567\"; slots not typed yet show blank. Mask characters: # or 9 a digit, A a letter, U a letter made upper case, L lower case, X a letter or digit, * any; \\ takes the next one as it is; the rest is shown as it is.")).overloads.add Overload(params: @[Param(name: "value", typ: "string", default: "", kind: kStr), Param(name: "mask", typ: "string", default: "", kind: kStr), Param(name: "blank", typ: "", default: "'_'", kind: kNone)], returns: "string", call: c236_maskFormat)
  controls.mgetOrPut("maskFull", Control(name: "maskFull", module: "records", doc: "Every slot of mask is typed, each with what it takes.")).overloads.add Overload(params: @[Param(name: "value", typ: "string", default: "", kind: kStr), Param(name: "mask", typ: "string", default: "", kind: kStr)], returns: "bool", call: c237_maskFull)
  controls.mgetOrPut("maskRaw", Control(name: "maskRaw", module: "records", doc: "The characters typed, from a text laid out like mask (or typed loosely: what does not fit the next slot is skipped).")).overloads.add Overload(params: @[Param(name: "text", typ: "string", default: "", kind: kStr), Param(name: "mask", typ: "string", default: "", kind: kStr)], returns: "string", call: c238_maskRaw)
  controls.mgetOrPut("maskedEdit", Control(name: "maskedEdit", module: "records", doc: "A field typed into mask (see maskFormat): the literals are there already, the caret jumps over them, only what a slot takes goes in (Arabic-Indic digits become digits). value holds the characters typed, without the literals (maskFormat shows them, maskFull tells when it is complete). Left, Right, Home, End, Backspace, Delete, Ctrl+C / Ctrl+V. True when value changed.")).overloads.add Overload(params: @[Param(name: "value", typ: "var string", default: "", kind: kVStr), Param(name: "mask", typ: "string", default: "", kind: kStr), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c239_maskedEdit)
  controls.mgetOrPut("recordNav", Control(name: "recordNav", module: "records", doc: "The navigator of a form over records: first, previous, \"Record 3 of 20\" (type a number to go there), next, last, then New, Delete, Save and Cancel (Save and Cancel while the record is dirty). pos is the record shown (0-based); the moves change it. Ctrl+Home / Ctrl+End, Ctrl+PageUp / Ctrl+PageDown move too. On phones it is shorter.")).overloads.add Overload(params: @[Param(name: "pos", typ: "var int", default: "", kind: kVInt), Param(name: "count", typ: "int", default: "", kind: kInt), Param(name: "dirty", typ: "bool", default: "false", kind: kBool), Param(name: "canAdd", typ: "bool", default: "true", kind: kBool), Param(name: "canDelete", typ: "bool", default: "true", kind: kBool), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "RecordAction", call: c240_recordNav)
  controls.mgetOrPut("dualList", Control(name: "dualList", module: "records", doc: "Two lists and the buttons between them: > moves the item picked on the left to the right, >> all of them, < and << back; a double click (or Enter) moves an item across. Up / Down buttons order the chosen ones. On phones the lists are stacked. True when the lists changed.")).overloads.add Overload(params: @[Param(name: "available", typ: "var seq[string]", default: "", kind: kVStrs), Param(name: "chosen", typ: "var seq[string]", default: "", kind: kVStrs), Param(name: "rows", typ: "int", default: "8", kind: kInt), Param(name: "titles", typ: "", default: "(\"&Available:\", \"&Chosen:\")", kind: kNone), Param(name: "sortAvailable", typ: "bool", default: "true", kind: kBool), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "bool", call: c241_dualList)
  controls.mgetOrPut("presetRange", Control(name: "presetRange", module: "records", doc: "The first and last day of the period p around day (weeks start on firstWeekday).")).overloads.add Overload(params: @[Param(name: "p", typ: "RangePreset", default: "", kind: kEnum), Param(name: "day", typ: "", default: "today()", kind: kNone)], returns: "tuple[a, b: Date]", call: c242_presetRange)
  controls.mgetOrPut("dateRange", Control(name: "dateRange", module: "records", doc: "From and to dates (each with its drop-down calendar) and, with presets, a list of periods (Today, This month, Last year...) that sets both; it shows the period the dates make, else \"Custom\". The \"to\" date is never before the \"from\" one. True when they changed.")).overloads.add Overload(params: @[Param(name: "a", typ: "var Date", default: "", kind: kNone), Param(name: "b", typ: "var Date", default: "", kind: kNone), Param(name: "presets", typ: "bool", default: "true", kind: kBool), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "bool", call: nil)
  controls.mgetOrPut("textProp", Control(name: "textProp", module: "records", doc: "A line of text to edit.")).overloads.add Overload(params: @[Param(name: "name", typ: "string", default: "", kind: kStr), Param(name: "value", typ: "string", default: "", kind: kStr), Param(name: "category", typ: "string", default: "\"\"", kind: kStr), Param(name: "help", typ: "string", default: "\"\"", kind: kStr)], returns: "Prop", call: c244_textProp)
  controls.mgetOrPut("numberProp", Control(name: "numberProp", module: "records", doc: "A number to edit, shown with decimals places.")).overloads.add Overload(params: @[Param(name: "name", typ: "string", default: "", kind: kStr), Param(name: "value", typ: "float", default: "", kind: kFloat), Param(name: "decimals", typ: "int", default: "2", kind: kInt), Param(name: "category", typ: "string", default: "\"\"", kind: kStr), Param(name: "help", typ: "string", default: "\"\"", kind: kStr)], returns: "Prop", call: c245_numberProp)
  controls.mgetOrPut("intProp", Control(name: "intProp", module: "records", doc: "A whole number to edit.")).overloads.add Overload(params: @[Param(name: "name", typ: "string", default: "", kind: kStr), Param(name: "value", typ: "int", default: "", kind: kInt), Param(name: "category", typ: "string", default: "\"\"", kind: kStr), Param(name: "help", typ: "string", default: "\"\"", kind: kStr)], returns: "Prop", call: c246_intProp)
  controls.mgetOrPut("boolProp", Control(name: "boolProp", module: "records", doc: "A check box.")).overloads.add Overload(params: @[Param(name: "name", typ: "string", default: "", kind: kStr), Param(name: "value", typ: "bool", default: "", kind: kBool), Param(name: "category", typ: "string", default: "\"\"", kind: kStr), Param(name: "help", typ: "string", default: "\"\"", kind: kStr)], returns: "Prop", call: c247_boolProp)
  controls.mgetOrPut("choiceProp", Control(name: "choiceProp", module: "records", doc: "One of choices (chosen is the index of the one chosen).")).overloads.add Overload(params: @[Param(name: "name", typ: "string", default: "", kind: kStr), Param(name: "choices", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "chosen", typ: "int", default: "0", kind: kInt), Param(name: "category", typ: "string", default: "\"\"", kind: kStr), Param(name: "help", typ: "string", default: "\"\"", kind: kStr)], returns: "Prop", call: c248_choiceProp)
  controls.mgetOrPut("colorProp", Control(name: "colorProp", module: "records", doc: "A color to pick.")).overloads.add Overload(params: @[Param(name: "name", typ: "string", default: "", kind: kStr), Param(name: "value", typ: "Color", default: "", kind: kColor), Param(name: "category", typ: "string", default: "\"\"", kind: kStr), Param(name: "help", typ: "string", default: "\"\"", kind: kStr)], returns: "Prop", call: c249_colorProp)
  controls.mgetOrPut("dateProp", Control(name: "dateProp", module: "records", doc: "A date to pick.")).overloads.add Overload(params: @[Param(name: "name", typ: "string", default: "", kind: kStr), Param(name: "value", typ: "Date", default: "", kind: kNone), Param(name: "category", typ: "string", default: "\"\"", kind: kStr), Param(name: "help", typ: "string", default: "\"\"", kind: kStr)], returns: "Prop", call: nil)
  controls.mgetOrPut("infoProp", Control(name: "infoProp", module: "records", doc: "Text shown, not edited.")).overloads.add Overload(params: @[Param(name: "name", typ: "string", default: "", kind: kStr), Param(name: "value", typ: "string", default: "", kind: kStr), Param(name: "category", typ: "string", default: "\"\"", kind: kStr), Param(name: "help", typ: "string", default: "\"\"", kind: kStr)], returns: "Prop", call: c251_infoProp)
  controls.mgetOrPut("valueText", Control(name: "valueText", module: "records", doc: "A property's value as the grid shows it.")).overloads.add Overload(params: @[Param(name: "p", typ: "Prop", default: "", kind: kNone)], returns: "string", call: nil)
  controls.mgetOrPut("propertyGrid", Control(name: "propertyGrid", module: "records", doc: "Properties as names and values in two columns, by category (a category folds away with its [-] box), the chosen one edited in place: text and numbers typed, Yes / No flipped with a click or Space, choices dropped down (or flipped through with a double click), colors typed as #RRGGBB or picked, dates with their calendar. The help line under it tells what the chosen property is. Up / Down move, Ente")).overloads.add Overload(params: @[Param(name: "props", typ: "var seq[Prop]", default: "", kind: kNone), Param(name: "sel", typ: "var int", default: "", kind: kVInt), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "help", typ: "bool", default: "true", kind: kBool), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "int", call: nil)
  controls.mgetOrPut("treeGrid", Control(name: "treeGrid", module: "records", doc: "A tree whose rows have columns (accounts with their balances, parts with their quantities): rows with deeper rows after them open and close with their [+] box, a double click, Right / Left or Space; Up, Down, Page Up, Page Down, Home, End move; Enter (or a double click on a row without children) activates. Drag a header's edge to resize its column. height in rows (-1 fills). Parents are bold.")).overloads.add Overload(params: @[Param(name: "cols", typ: "var seq[Column]", default: "", kind: kNone), Param(name: "rows", typ: "var seq[TreeRow]", default: "", kind: kNone), Param(name: "sel", typ: "var int", default: "", kind: kVInt), Param(name: "height", typ: "int", default: "10", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "boldParents", typ: "bool", default: "true", kind: kBool)], returns: "TreeGridEvent", call: nil)
  controls.mgetOrPut("stepDone", Control(name: "stepDone", module: "records", doc: "In a wizard's page: Next (or Finish) is enabled only when ok (what this page asks is filled in).")).overloads.add Overload(params: @[Param(name: "ok", typ: "bool", default: "", kind: kBool)], returns: "", call: c255_stepDone)
  controls.mgetOrPut("paletteTabs", Control(name: "paletteTabs", module: "desktop", doc: "The tabs of a palette that holds several (Brushes and Options, Layers, Channels and Paths...): the one shown joined to the palette, the others behind it; with menu, the little arrow at the right that opens the palette's menu (menu reported). (The docked panels' look: paletteTabFace.)")).overloads.add Overload(params: @[Param(name: "labels", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "sel", typ: "var int", default: "", kind: kVInt), Param(name: "menu", typ: "bool", default: "true", kind: kBool)], returns: "tuple[changed, menu: bool]", call: c256_paletteTabs)
  controls.mgetOrPut("mdiCascade", Control(name: "mdiCascade", module: "desktop", doc: "Overlaps the windows of the area, each a title bar lower.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "", call: c257_mdiCascade)
  controls.mgetOrPut("mdiTile", Control(name: "mdiTile", module: "desktop", doc: "Lays the windows of the area side by side.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "", call: c258_mdiTile)
  controls.mgetOrPut("mdiActivate", Control(name: "mdiActivate", module: "desktop", doc: "Brings w to the front (restored when it was minimized).")).overloads.add Overload(params: @[Param(name: "w", typ: "var MdiWindow", default: "", kind: kNone), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "", call: nil)
  controls.mgetOrPut("mdiWindowMenu", Control(name: "mdiWindowMenu", module: "desktop", doc: "The items of a 3.1 Window menu (inside menu \"&Window\":): Cascade, Tile, then the windows, the active one checked.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "", call: c260_mdiWindowMenu)
  controls.mgetOrPut("findIn", Control(name: "findIn", module: "desktop", doc: "Where what is in text from start on (backwards: before it); it goes round the end when wrap. -1 when it is not there.")).overloads.add Overload(params: @[Param(name: "text", typ: "string", default: "", kind: kStr), Param(name: "what", typ: "string", default: "", kind: kStr), Param(name: "start", typ: "int", default: "", kind: kInt), Param(name: "matchCase", typ: "bool", default: "false", kind: kBool), Param(name: "wholeWord", typ: "bool", default: "false", kind: kBool), Param(name: "backwards", typ: "bool", default: "false", kind: kBool), Param(name: "wrap", typ: "bool", default: "true", kind: kBool)], returns: "int", call: c261_findIn)
  controls.mgetOrPut("replaceAllIn", Control(name: "replaceAllIn", module: "desktop", doc: "Replaces every match; returns how many.")).overloads.add Overload(params: @[Param(name: "text", typ: "var string", default: "", kind: kVStr), Param(name: "what", typ: "string", default: "", kind: kStr), Param(name: "with", typ: "string", default: "", kind: kStr), Param(name: "matchCase", typ: "bool", default: "false", kind: kBool), Param(name: "wholeWord", typ: "bool", default: "false", kind: kBool)], returns: "int", call: c262_replaceAllIn)
  controls.mgetOrPut("findBar", Control(name: "findBar", module: "desktop", doc: "A bar to find (and replace) text in: Enter or F3 finds the next match, Shift+Enter or Shift+F3 the previous one, Esc closes it. With replacing, a second line replaces the match or all of them. The app does the finding (findIn, replaceAllIn) on its text.")).overloads.add Overload(params: @[Param(name: "f", typ: "var FindState", default: "", kind: kNone), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "FindEvent", call: nil)
  controls.mgetOrPut("hotkeyText", Control(name: "hotkeyText", module: "desktop", doc: "\"Ctrl+Shift+S\" for Ctrl + Shift + S; on a Mac \"Cmd+Shift+S\" -- Cmd is reported as Ctrl there, the Control key as the Gui key (\"Control+\"), Option as Alt (\"Option+\") -- elsewhere the Gui key is \"Win+\".")).overloads.add Overload(params: @[Param(name: "key", typ: "KeyCode", default: "", kind: kEnum), Param(name: "mods", typ: "set[Modifier]", default: "", kind: kSet)], returns: "string", call: c264_hotkeyText)
  controls.mgetOrPut("parseHotkey", Control(name: "parseHotkey", module: "desktop", doc: "\"Ctrl+Shift+S\" -> (KeyS, {CtrlPressed, ShiftPressed}); KeyNone when it is not a shortcut. \"Cmd\" is Ctrl on every system (the key shortcuts are made with: Cmd on a Mac, Ctrl elsewhere), so a shortcut kept on one is the same on the others; \"Control\" is a Mac's Control key there (the Gui key), Ctrl elsewhere.")).overloads.add Overload(params: @[Param(name: "s", typ: "string", default: "", kind: kStr)], returns: "tuple[key: KeyCode, mods: set[Modifier]]", call: c265_parseHotkey)
  controls.mgetOrPut("hotkeyPressed", Control(name: "hotkeyPressed", module: "desktop", doc: "The shortcut s (\"Ctrl+S\") was pressed this frame (and not used yet); uses it. On a Mac \"Ctrl+S\" is Cmd+S, as s written either way.")).overloads.add Overload(params: @[Param(name: "s", typ: "string", default: "", kind: kStr)], returns: "bool", call: c266_hotkeyPressed)
  controls.mgetOrPut("hotkeyEdit", Control(name: "hotkeyEdit", module: "desktop", doc: "A box that takes the next key pressed, with its Ctrl, Alt and Shift, as a shortcut (\"Ctrl+Shift+S\"); Backspace or Delete alone clears it, Tab and Esc leave it. True when it changed.")).overloads.add Overload(params: @[Param(name: "keys", typ: "var string", default: "", kind: kVStr), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c267_hotkeyEdit)
  controls.mgetOrPut("keymapPressed", Control(name: "keymapPressed", module: "desktop", doc: "The command whose shortcut was pressed this frame (\"\" none); the key is used.")).overloads.add Overload(params: @[Param(name: "km", typ: "Keymap", default: "", kind: kNone)], returns: "string", call: nil)
  controls.mgetOrPut("keymapEditor", Control(name: "keymapEditor", module: "desktop", doc: "Rows to change the shortcuts: the commands (with theirs), the one chosen's box -- press the keys -- and Use Default. True when one changed.")).overloads.add Overload(params: @[Param(name: "km", typ: "var Keymap", default: "", kind: kNone), Param(name: "commands", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "height", typ: "int", default: "260", kind: kInt)], returns: "bool", call: nil)
  controls.mgetOrPut("splashBox", Control(name: "splashBox", module: "desktop", doc: "The box a program shows while it starts, as the About box looks: a picture (art, else the blue of a 1994 Setup screen) with the icon, the name large and the version over it, a rainbow under it; then tagline, lines, a 3.1 progress bar of blocks (progress 0 .. 1; none when less than 0) and note. Drawn over everything, in the middle of the window.")).overloads.add Overload(params: @[Param(name: "app", typ: "string", default: "", kind: kStr), Param(name: "version", typ: "string", default: "\"\"", kind: kStr), Param(name: "tagline", typ: "string", default: "\"\"", kind: kStr), Param(name: "lines", typ: "openArray[string]", default: "[]", kind: kStrs), Param(name: "art", typ: "Bitmap", default: "nil", kind: kNone), Param(name: "icon", typ: "Bitmap", default: "nil", kind: kNone), Param(name: "iconPng", typ: "string", default: "\"\"", kind: kStr), Param(name: "glyph", typ: "string", default: "\"\"", kind: kStr), Param(name: "progress", typ: "float", default: "-1.0", kind: kFloat), Param(name: "note", typ: "string", default: "\"Starting...\"", kind: kStr), Param(name: "width", typ: "int", default: "460", kind: kInt)], returns: "", call: c270_splashBox)
  controls.mgetOrPut("aboutBox", Control(name: "aboutBox", module: "desktop", doc: "The About dialog: a banner in the blue of a 1994 Setup screen with the program's icon (icon, or a PNG's bytes in iconPng, else glyph), its name, version and tagline; then pages (tabs as the docked panels'): About -- lines (what it is, copyright, licence; each wraps) and what it runs on; What's New -- whatsNew, a line each; Credits -- credits. Copy Info puts the facts on the clipboard; OK closes it")).overloads.add Overload(params: @[Param(name: "open", typ: "var bool", default: "", kind: kVBool), Param(name: "app", typ: "string", default: "", kind: kStr), Param(name: "version", typ: "string", default: "\"\"", kind: kStr), Param(name: "lines", typ: "openArray[string]", default: "[]", kind: kStrs), Param(name: "glyph", typ: "string", default: "\"\"", kind: kStr), Param(name: "width", typ: "int", default: "460", kind: kInt), Param(name: "tagline", typ: "string", default: "\"\"", kind: kStr), Param(name: "whatsNew", typ: "openArray[string]", default: "[]", kind: kStrs), Param(name: "credits", typ: "openArray[string]", default: "[]", kind: kStrs), Param(name: "icon", typ: "Bitmap", default: "nil", kind: kNone), Param(name: "iconPng", typ: "string", default: "\"\"", kind: kStr), Param(name: "url", typ: "string", default: "\"\"", kind: kStr)], returns: "", call: c271_aboutBox)
  controls.mgetOrPut("startFresh", Control(name: "startFresh", module: "desktop", doc: "The user chose, on the \"stopped\" screen, to start without what was open the last time: an app that brings back its documents, windows or folders leaves them this once.")).overloads.add Overload(params: @[], returns: "bool", call: c272_startFresh)
  controls.mgetOrPut("stoppedPending", Control(name: "stoppedPending", module: "desktop", doc: "The \"stopped\" screen is to be shown (the last run ended in a crash and Start was not pressed yet): an app with its own frame loop asks it before bringing back what was open, and at the start of each frame (stoppedFrame).")).overloads.add Overload(params: @[], returns: "bool", call: c273_stoppedPending)
  controls.mgetOrPut("showStoppedScreen", Control(name: "showStoppedScreen", module: "desktop", doc: "Opens the \"stopped\" screen with report (an app that keeps its own crash reports; a test): shown by stoppedScreen until Start.")).overloads.add Overload(params: @[Param(name: "report", typ: "string", default: "", kind: kStr)], returns: "", call: c274_showStoppedScreen)
  controls.mgetOrPut("stoppedScreen", Control(name: "stoppedScreen", module: "desktop", doc: "Called before the app's own code in every frame (app does it): when the last run ended in a crash, its report -- before anything of the app runs, so a crash at the start shows too -- with Copy, Send by Email and Start; true while it is shown (the app's frame waits).")).overloads.add Overload(params: @[], returns: "bool", call: c275_stoppedScreen)
  controls.mgetOrPut("stoppedFrame", Control(name: "stoppedFrame", module: "desktop", doc: "For an app with its own frame loop, first in each frame: the caption bar and the \"stopped\" screen when it is to be shown -- true: the frame is done (endFrame, then the next one). while beginFrame(): if stoppedFrame(): (endFrame(); continue) myFrame() endFrame()")).overloads.add Overload(params: @[], returns: "bool", call: c276_stoppedFrame)
  controls.mgetOrPut("reportProblem", Control(name: "reportProblem", module: "desktop", doc: "Opens the \"Report a Problem\" box (Help > Report a Problem; draw it with problemBox): text, else what the fault log holds (takeFaults), for the user to add what they were doing, then copy or send.")).overloads.add Overload(params: @[Param(name: "text", typ: "string", default: "\"\"", kind: kStr)], returns: "", call: c277_reportProblem)
  controls.mgetOrPut("problemBox", Control(name: "problemBox", module: "desktop", doc: "Call it every frame: the \"Report a Problem\" box when it is open -- and, the first time, opened by itself when the last run left faults (the program stopped, or guarded caught one). Copy puts the report on the clipboard; Send by Email writes it to the developer.")).overloads.add Overload(params: @[Param(name: "app", typ: "string", default: "", kind: kStr), Param(name: "version", typ: "", default: "reportedVersion", kind: kNone)], returns: "", call: c278_problemBox)
  controls.mgetOrPut("customizeToolbar", Control(name: "customizeToolbar", module: "toolcustom", doc: "The Customize Toolbar dialog while open. True when it changed the bar (keys, in order) or the look of its labels (look).")).overloads.add Overload(params: @[Param(name: "open", typ: "var bool", default: "", kind: kVBool), Param(name: "keys", typ: "var seq[string]", default: "", kind: kVStrs), Param(name: "available", typ: "openArray[ToolChoice]", default: "", kind: kNone), Param(name: "defaults", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "look", typ: "var ButtonLook", default: "", kind: kNone), Param(name: "title", typ: "string", default: "\"Customize Toolbar\"", kind: kStr)], returns: "bool", call: nil)
  controls.mgetOrPut("panelHeader", Control(name: "panelHeader", module: "dock", doc: "The strip at the top of a docked column or a toolbar, as today's Photoshop has it, in the title bar's color (navy in 3.1) with a double arrow pointing dir (white): true when the arrows are clicked (a column collapsed to icons or opened, a toolbar one column or two).")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "id", typ: "Id", default: "", kind: kInt), Param(name: "dir", typ: "Dir", default: "", kind: kEnum), Param(name: "tip", typ: "string", default: "\"\"", kind: kStr), Param(name: "side", typ: "HeaderSide", default: "hsRight", kind: kEnum)], returns: "bool", call: c280_panelHeader)
  controls.mgetOrPut("dockPanels", Control(name: "dockPanels", module: "dock", doc: "Draws the dock down the right of the mdiArea named area (call it inside, after the documents' windows), its floating palettes, and what a drag of a panel shows. body(key) draws a panel (in a column laid out as a palette's: place, row, the widgets); menu(key) its menu's items (menuItem...), Close and Close Tab Group after them. left says where the documents' room ends.")).overloads.add Overload(params: @[Param(name: "d", typ: "Dock", default: "", kind: kNone), Param(name: "area", typ: "string", default: "\"\"", kind: kStr), Param(name: "body", typ: "proc (key: string)", default: "", kind: kNone), Param(name: "menu", typ: "proc (key: string)", default: "nil", kind: kNone)], returns: "DockEvent", call: nil)
  controls.mgetOrPut("fontSample", Control(name: "fontSample", module: "textwidgets", doc: "text in a font, h screen pixels tall (kept: drawn once). A font whose file is very big (a CJK collection: tens of megabytes to read and make ready) is not read for it: the text is in the kit's letters.")).overloads.add Overload(params: @[Param(name: "family", typ: "string", default: "", kind: kStr), Param(name: "style", typ: "string", default: "", kind: kStr), Param(name: "text", typ: "string", default: "", kind: kStr), Param(name: "h", typ: "int", default: "", kind: kInt), Param(name: "color", typ: "", default: "0xFF000000'u32", kind: kNone)], returns: "Bitmap", call: c282_fontSample)
  controls.mgetOrPut("noteFontUsed", Control(name: "noteFontUsed", module: "textwidgets", doc: "family used now: the first of recentFonts.")).overloads.add Overload(params: @[Param(name: "family", typ: "string", default: "", kind: kStr)], returns: "", call: c283_noteFontUsed)
  controls.mgetOrPut("fontListOrder", Control(name: "fontListOrder", module: "textwidgets", doc: "The font families as a font list shows them: those used last (recentFonts, the ones there are), then every family from A to Z.")).overloads.add Overload(params: @[], returns: "seq[string]", call: c284_fontListOrder)
  controls.mgetOrPut("fontCombo", Control(name: "fontCombo", module: "textwidgets", doc: "A drop-down list of the font families (the system's and the built-in ones), each shown in its own letters: the ones used last first (recentFonts), then all of them from A to Z. A family picked becomes the first of the used ones.")).overloads.add Overload(params: @[Param(name: "family", typ: "var string", default: "", kind: kVStr), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c285_fontCombo)
  controls.mgetOrPut("fontStyleCombo", Control(name: "fontStyleCombo", module: "textwidgets", doc: "The styles of family (\"Regular\", \"Bold\"...), each in its letters.")).overloads.add Overload(params: @[Param(name: "family", typ: "string", default: "", kind: kStr), Param(name: "style", typ: "var string", default: "", kind: kVStr), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c286_fontStyleCombo)
  controls.mgetOrPut("glyphPicker", Control(name: "glyphPicker", module: "textwidgets", doc: "Every glyph of a font's style (fontGlyphs), each drawn in it, in a grid that scrolls (h high; 0: down to the bottom; cell: each cell's side, 0 for 32): a click on one picks it (picked, true) -- type picked.text with picked.feature on (withFeature) and the text has it, whether a character has it (U+FDF2, a logo in the private area) or the font makes it (the Allah ligature from الله, \"ffi\", a stylis")).overloads.add Overload(params: @[Param(name: "family", typ: "string", default: "", kind: kStr), Param(name: "style", typ: "string", default: "", kind: kStr), Param(name: "picked", typ: "var FontGlyph", default: "", kind: kNone), Param(name: "h", typ: "int", default: "0", kind: kInt), Param(name: "cell", typ: "int", default: "0", kind: kInt)], returns: "bool", call: nil)
  controls.mgetOrPut("fileIcon", Control(name: "fileIcon", module: "filewidgets", doc: "fileGlyph as an icon size logical pixels square.")).overloads.add Overload(params: @[Param(name: "f", typ: "FileItem", default: "", kind: kNone), Param(name: "size", typ: "int", default: "16", kind: kInt)], returns: "Icon", call: nil)
  controls.mgetOrPut("pictureBox", Control(name: "pictureBox", module: "filewidgets", doc: "A picture as a widget, w x h (0: the room there is): busy dots while it is decoded, an icon if it cannot be.")).overloads.add Overload(params: @[Param(name: "path", typ: "string", default: "", kind: kStr), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "h", typ: "int", default: "0", kind: kInt), Param(name: "stamp", typ: "", default: "0'i64", kind: kNone), Param(name: "frame", typ: "bool", default: "true", kind: kBool)], returns: "", call: c289_pictureBox)
  controls.mgetOrPut("setGroups", Control(name: "setGroups", module: "filewidgets", doc: "Puts the items in groups by kind, date, size or tag (grNone: none), each under a header in the Details view; a click on a header folds it.")).overloads.add Overload(params: @[Param(name: "m", typ: "FolderModel", default: "", kind: kNone), Param(name: "by", typ: "FileGroups", default: "", kind: kEnum)], returns: "", call: nil)
  controls.mgetOrPut("foldAllGroups", Control(name: "foldAllGroups", module: "filewidgets", doc: "Every group folded, or all open again when they all were (Ctrl+Shift+G).")).overloads.add Overload(params: @[Param(name: "m", typ: "FolderModel", default: "", kind: kNone)], returns: "", call: nil)
  controls.mgetOrPut("tagItems", Control(name: "tagItems", module: "filewidgets", doc: "tag put on each of paths (on), or taken off (setFileTags: with the file where the system keeps tags, and in the kit's list); the list shows it at once.")).overloads.add Overload(params: @[Param(name: "m", typ: "FolderModel", default: "", kind: kNone), Param(name: "paths", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "tag", typ: "FileTag", default: "", kind: kEnum), Param(name: "on", typ: "bool", default: "", kind: kBool)], returns: "", call: nil)
  controls.mgetOrPut("filePreview", Control(name: "filePreview", module: "filewidgets", doc: "The details pane of m: the item the mouse rests on (followHover), else what is selected, else the folder (see the filePreview of items for what it shows; buttons: Open / Share / Properties; height: -1 the rest of the column).")).overloads.add Overload(params: @[Param(name: "m", typ: "FolderModel", default: "", kind: kNone), Param(name: "buttons", typ: "bool", default: "true", kind: kBool), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "followHover", typ: "bool", default: "true", kind: kBool)], returns: "PreviewEvent", call: nil)
  controls.mgetOrPut("fileList", Control(name: "fileList", module: "filewidgets", doc: "The items of m as rows with columns (fvDetails), large icons (fvIcons, iconSize design pixels; pictures as thumbnails decoded in the background) or tiles. Click, Ctrl+click, Shift+click, a selection rectangle, arrows, type-ahead and (on phones) check boxes select; double click, Enter or (with tapActivates) a tap activates; headers sort; F2 or a slow second click edits a name. With dragDrop, the se")).overloads.add Overload(params: @[Param(name: "m", typ: "FolderModel", default: "", kind: kNone), Param(name: "view", typ: "FileView", default: "fvDetails", kind: kEnum), Param(name: "thumbnails", typ: "bool", default: "true", kind: kBool), Param(name: "bigIcons", typ: "bool", default: "true", kind: kBool), Param(name: "tapActivates", typ: "bool", default: "false", kind: kBool), Param(name: "checkboxes", typ: "bool", default: "false", kind: kBool), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "iconSize", typ: "int", default: "0", kind: kInt), Param(name: "dragDrop", typ: "bool", default: "true", kind: kBool)], returns: "FileListEvent", call: nil)
  controls.mgetOrPut("filePreview", Control(name: "filePreview", module: "filewidgets", doc: "The details pane: for one item its picture (decoded in the background) or the start of its text, its size (a folder's is measured as you look), dates and kind, and Open / Share / Properties; for several items their count and size; for none the folder and folderStats. Tall, the picture is above the details; wide (under a list on a phone), at their left.")).overloads.add Overload(params: @[Param(name: "items", typ: "openArray[FileItem]", default: "", kind: kNone), Param(name: "folder", typ: "string", default: "\"\"", kind: kStr), Param(name: "folderStats", typ: "", default: "(files: 0, folders: 0, bytes: 0'i64)", kind: kNone), Param(name: "buttons", typ: "bool", default: "true", kind: kBool), Param(name: "height", typ: "int", default: "-1", kind: kInt)], returns: "PreviewEvent", call: nil)
  controls.mgetOrPut("quickLookKey", Control(name: "quickLookKey", module: "filewidgets", doc: "Space pressed and not taken by anything else this frame (a text box, a list's type-ahead): what opens quickLook -- call it after the file list. Uses the key.")).overloads.add Overload(params: @[], returns: "bool", call: c296_quickLookKey)
  controls.mgetOrPut("quickLook", Control(name: "quickLook", module: "filewidgets", doc: "Quick Look (the Finder's, rustyfiles' DirectLook): while open, the current item of m large over the window -- a picture as big as the window lets it be, the start of a text, a folder measured --, with Open, Share and Properties (the event). Left and Right (Up and Down) go to the item before and after it, the selection following; Space, Esc or its close button close it. Open it with Space (quickLoo")).overloads.add Overload(params: @[Param(name: "m", typ: "FolderModel", default: "", kind: kNone), Param(name: "open", typ: "var bool", default: "", kind: kVBool), Param(name: "viewer", typ: "proc (f: FileItem; h: int): bool", default: "nil", kind: kNone)], returns: "PreviewEvent", call: nil)
  controls.mgetOrPut("driveBar", Control(name: "driveBar", module: "filewidgets", doc: "The drive bar of the 1990s file managers, for today's places: a strip of small buttons (home, documents, downloads, the disks and cards, the favorites, the extra ones such as the trash), the one holding current framed. A click goes there; files dropped on one go there. It scrolls (the wheel, a finger) when it does not fit.")).overloads.add Overload(params: @[Param(name: "current", typ: "string", default: "", kind: kStr), Param(name: "favorites", typ: "openArray[string]", default: "[]", kind: kStrs), Param(name: "extra", typ: "openArray[tuple[label, glyph, id: string]]", default: "[]", kind: kNone), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "DriveBarEvent", call: c298_driveBar)
  controls.mgetOrPut("folderTree", Control(name: "folderTree", module: "filewidgets", doc: "The places of the device (home, documents, storage, drives...) and favorites, each opening into its folders (read when opened). Files can be dragged onto its folders (a closed one opens when a drag rests on it). picked when the user picked a folder: selected. extra nodes come first ((\"This device\", nfDesktop, \"::device\")); picking one sets selected to its id. padding: room inside its frame.")).overloads.add Overload(params: @[Param(name: "selected", typ: "var string", default: "", kind: kVStr), Param(name: "favorites", typ: "openArray[string]", default: "[]", kind: kStrs), Param(name: "showHidden", typ: "bool", default: "false", kind: kBool), Param(name: "rows", typ: "int", default: "-1", kind: kInt), Param(name: "extra", typ: "openArray[tuple[label, glyph, id: string]]", default: "[]", kind: kNone), Param(name: "padding", typ: "int", default: "0", kind: kInt)], returns: "FolderTreeEvent", call: c299_folderTree)
  controls.mgetOrPut("pathBar", Control(name: "pathBar", module: "filewidgets", doc: "The folder path as a row of its folders, as in Windows Explorer: click one to go there, click the arrow after it for a menu of the folders in it, \"<<\" for the folders that do not fit, drop files on one to move them there (ev.go / ev.drop); a click on the empty part, or editNow (F4, Alt+D, Ctrl+L), turns it into a box to type a path in, with the folders that match suggested. key tells several apart")).overloads.add Overload(params: @[Param(name: "path", typ: "string", default: "", kind: kStr), Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "editNow", typ: "bool", default: "false", kind: kBool), Param(name: "w", typ: "int", default: "0", kind: kInt)], returns: "PathBarEvent", call: c300_pathBar)
  controls.mgetOrPut("textFileView", Control(name: "textFileView", module: "filewidgets", doc: "The lines of a TextFile (any size): its lines are counted a few milliseconds a frame while the first ones are shown already.")).overloads.add Overload(params: @[Param(name: "t", typ: "TextFile", default: "", kind: kNone), Param(name: "sel", typ: "var int", default: "", kind: kVInt), Param(name: "numbers", typ: "bool", default: "true", kind: kBool), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt)], returns: "LineViewEvent", call: nil)
  controls.mgetOrPut("hexFileView", Control(name: "hexFileView", module: "filewidgets", doc: "Any file as hex dump lines (read as they are shown).")).overloads.add Overload(params: @[Param(name: "h", typ: "HexFile", default: "", kind: kNone), Param(name: "sel", typ: "var int", default: "", kind: kVInt), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt)], returns: "LineViewEvent", call: nil)
  controls.mgetOrPut("runJobDialog", Control(name: "runJobDialog", module: "filewidgets", doc: "Runs job a slice a frame with a progress box (Cancel stops it) and, when a name is taken, asks \"Replace / Keep both / Skip\" (for all the others too if wanted). True once the job is over (done or cancelled).")).overloads.add Overload(params: @[Param(name: "job", typ: "FileJob", default: "", kind: kNone), Param(name: "title", typ: "string", default: "", kind: kStr)], returns: "bool", call: nil)
  controls.mgetOrPut("tagPicker", Control(name: "tagPicker", module: "filewidgets", doc: "The seven colour tags as discs in a row, each put on or taken off with a click (a ring round those on); true when one changed. fileTags, setFileTags keep them. enabled = false (0.89): shown pale, taking nothing -- nothing chosen to tag, say.")).overloads.add Overload(params: @[Param(name: "tags", typ: "var set[FileTag]", default: "", kind: kNone), Param(name: "key", typ: "string", default: "\"tags\"", kind: kStr), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: nil)
  controls.mgetOrPut("propertiesDialog", Control(name: "propertiesDialog", module: "filewidgets", doc: "The properties of items while open: location, size (folders are measured while it is open), what they contain, dates, permissions, where a link goes, its colour tags (tagPicker), and a file's checksums -- CRC-32, MD5, SHA-1, SHA-256, SHA-512, worked out on a thread (retroui/digest) -- with a box to paste one into and compare. True the frame it closes.")).overloads.add Overload(params: @[Param(name: "open", typ: "var bool", default: "", kind: kVBool), Param(name: "items", typ: "openArray[FileItem]", default: "", kind: kNone)], returns: "bool", call: nil)
  controls.mgetOrPut("storageDialog", Control(name: "storageDialog", module: "filewidgets", doc: "The dialog of askStorage (draw it every frame, with the others).")).overloads.add Overload(params: @[], returns: "", call: c306_storageDialog)
  controls.mgetOrPut("pickerFolder", Control(name: "pickerFolder", module: "filewidgets", doc: "The folder the file picker (filePicker) shows now -- or is listing, to show next; \"\" when none is open.")).overloads.add Overload(params: @[], returns: "string", call: c307_pickerFolder)
  controls.mgetOrPut("filePicker", Control(name: "filePicker", module: "filewidgets", doc: "A modern Open / Save dialog while open (the whole screen on a phone): places, a path bar, the folder as a list (listed in the background, folders first, natural order), and for saving a name. True once, with path set, when the user picks a file. patterns limits the files shown ([\"*.png\", \"*.jpg\"]). fmFolder picks a folder instead: only folders are shown, and Choose takes the one selected (or the o")).overloads.add Overload(params: @[Param(name: "open", typ: "var bool", default: "", kind: kVBool), Param(name: "path", typ: "var string", default: "", kind: kVStr), Param(name: "mode", typ: "FileMode", default: "fmOpen", kind: kEnum), Param(name: "patterns", typ: "openArray[string]", default: "[]", kind: kStrs), Param(name: "title", typ: "string", default: "\"\"", kind: kStr), Param(name: "preview", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c308_filePicker)
  controls.mgetOrPut("placesView", Control(name: "placesView", module: "filewidgets", doc: "\"This device\": the places (home, documents, storage, drives) and the favorites as tiles with how full their disks are; the folder clicked, \"\" if none.")).overloads.add Overload(params: @[Param(name: "favorites", typ: "openArray[string]", default: "[]", kind: kStrs), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "string", call: c309_placesView)
  controls.mgetOrPut("trashList", Control(name: "trashList", module: "filewidgets", doc: "The trash: its items (name, where they were, when deleted, size) with Restore, Delete forever and Empty the trash. Files dropped on it go to the trash (reported in changed).")).overloads.add Overload(params: @[Param(name: "t", typ: "TrashList", default: "", kind: kNone), Param(name: "height", typ: "int", default: "-1", kind: kInt)], returns: "TrashEvent", call: nil)
  controls.mgetOrPut("series", Control(name: "series", module: "charts", doc: "A series of values, one per label.")).overloads.add Overload(params: @[Param(name: "name", typ: "string", default: "", kind: kStr), Param(name: "values", typ: "openArray[float]", default: "", kind: kFloats), Param(name: "color", typ: "Color", default: "Color()", kind: kColor)], returns: "Series", call: c311_series)
  controls.mgetOrPut("lineSeries", Control(name: "lineSeries", module: "charts", doc: "A series a combo chart draws as a line on its right axis.")).overloads.add Overload(params: @[Param(name: "name", typ: "string", default: "", kind: kStr), Param(name: "values", typ: "openArray[float]", default: "", kind: kFloats), Param(name: "color", typ: "Color", default: "Color()", kind: kColor)], returns: "Series", call: c312_lineSeries)
  controls.mgetOrPut("xySeries", Control(name: "xySeries", module: "charts", doc: "Points for scatter and bubble charts.")).overloads.add Overload(params: @[Param(name: "name", typ: "string", default: "", kind: kStr), Param(name: "xs", typ: "openArray[float]", default: "", kind: kFloats), Param(name: "ys", typ: "openArray[float]", default: "", kind: kFloats), Param(name: "sizes", typ: "openArray[float]", default: "[]", kind: kFloats), Param(name: "color", typ: "Color", default: "Color()", kind: kColor)], returns: "Series", call: c313_xySeries)
  controls.mgetOrPut("ohlcSeries", Control(name: "ohlcSeries", module: "charts", doc: "Prices for candlesticks.")).overloads.add Overload(params: @[Param(name: "name", typ: "string", default: "", kind: kStr), Param(name: "opens", typ: "openArray[float]", default: "", kind: kFloats), Param(name: "highs", typ: "openArray[float]", default: "", kind: kFloats), Param(name: "lows", typ: "openArray[float]", default: "", kind: kFloats), Param(name: "closes", typ: "openArray[float]", default: "", kind: kFloats), Param(name: "color", typ: "Color", default: "Color()", kind: kColor)], returns: "Series", call: c314_ohlcSeries)
  controls.mgetOrPut("parseCsv", Control(name: "parseCsv", module: "charts", doc: "Reads CSV text: fields separated by sep ('\\0': ,, ; or tab, whichever the first line has most of), quoted fields with \"\" and line breaks in them, CRLF or LF lines, a byte-order mark. The first row is the header (header false, or a first row of numbers only: the columns are named \"Column 1\"...). Huge inputs are cut short.")).overloads.add Overload(params: @[Param(name: "text", typ: "string", default: "", kind: kStr), Param(name: "sep", typ: "", default: "'\\x00'", kind: kNone), Param(name: "header", typ: "bool", default: "true", kind: kBool)], returns: "DataTable", call: c315_parseCsv)
  controls.mgetOrPut("readCsv", Control(name: "readCsv", module: "charts", doc: "The CSV file path as a table (see parseCsv); error tells why when it cannot be read (it never raises).")).overloads.add Overload(params: @[Param(name: "path", typ: "string", default: "", kind: kStr), Param(name: "sep", typ: "", default: "'\\x00'", kind: kNone), Param(name: "header", typ: "bool", default: "true", kind: kBool)], returns: "DataTable", call: c316_readCsv)
  controls.mgetOrPut("csvField", Control(name: "csvField", module: "charts", doc: "s as one CSV field: in quotes (its \" doubled) when it has sep, a quote, a line break or spaces at either end; as it is otherwise.")).overloads.add Overload(params: @[Param(name: "s", typ: "string", default: "", kind: kStr), Param(name: "sep", typ: "", default: "','", kind: kNone)], returns: "string", call: c317_csvField)
  controls.mgetOrPut("csvLine", Control(name: "csvLine", module: "charts", doc: "One CSV line (no line break at its end) of cells, each quoted as csvField says.")).overloads.add Overload(params: @[Param(name: "cells", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "sep", typ: "", default: "','", kind: kNone)], returns: "string", call: c318_csvLine)
  controls.mgetOrPut("toCsv", Control(name: "toCsv", module: "charts", doc: "The table as CSV text: the headers first (header false: without them), then each row; CRLF line ends, which every spreadsheet reads. parseCsv reads it back to the same table.")).overloads.add Overload(params: @[Param(name: "t", typ: "DataTable", default: "", kind: kNone), Param(name: "sep", typ: "", default: "','", kind: kNone), Param(name: "header", typ: "bool", default: "true", kind: kBool)], returns: "string", call: nil)
  controls.mgetOrPut("writeCsv", Control(name: "writeCsv", module: "charts", doc: "Saves the table to the CSV file path (see toCsv); false when it cannot be written (it never raises).")).overloads.add Overload(params: @[Param(name: "path", typ: "string", default: "", kind: kStr), Param(name: "t", typ: "DataTable", default: "", kind: kNone), Param(name: "sep", typ: "", default: "','", kind: kNone), Param(name: "header", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: nil)
  controls.mgetOrPut("exportPng", Control(name: "exportPng", module: "charts", doc: "Saves the part r of the window -- a chart: ui.lastRect right after it -- as the PNG file path, as it is drawn on the next frame (without tooltips); exportResult tells when it is written.")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "path", typ: "string", default: "", kind: kStr)], returns: "", call: c321_exportPng)
  controls.mgetOrPut("chart", Control(name: "chart", module: "charts", doc: "A chart of series over labels, with everything a reader expects: round axis numbers, a legend (click an entry to hide that series), a tooltip (the mouse, a tap, or Left / Right once the chart has the focus), click events. height in pixels (0: a good height for the screen, -1: the room left); opts for the rest (its title is title).")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "kind", typ: "ChartKind", default: "", kind: kEnum), Param(name: "labels", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "series", typ: "openArray[Series]", default: "", kind: kNone), Param(name: "height", typ: "int", default: "0", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "opts", typ: "", default: "ChartOpts()", kind: kNone)], returns: "ChartEvent", call: nil)
  controls.mgetOrPut("chart", Control(name: "chart", module: "charts", doc: "chart with every option in opts.")).overloads.add Overload(params: @[Param(name: "kind", typ: "ChartKind", default: "", kind: kEnum), Param(name: "labels", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "series", typ: "openArray[Series]", default: "", kind: kNone), Param(name: "opts", typ: "ChartOpts", default: "", kind: kNone), Param(name: "height", typ: "int", default: "0", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt)], returns: "ChartEvent", call: nil)
  controls.mgetOrPut("gauge", Control(name: "gauge", module: "charts", doc: "A dial showing value (with a target mark) from lo to hi.")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "value", typ: "float", default: "", kind: kFloat), Param(name: "lo", typ: "float", default: "0.0", kind: kFloat), Param(name: "hi", typ: "", default: "NaN", kind: kNone), Param(name: "target", typ: "", default: "NaN", kind: kNone), Param(name: "format", typ: "", default: "NumFormat()", kind: kNone), Param(name: "height", typ: "int", default: "0", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt)], returns: "ChartEvent", call: c324_gauge)
  controls.mgetOrPut("tableSeries", Control(name: "tableSeries", module: "charts", doc: "The columns cols of a table as the series kind takes: one series per column for most kinds; x, y (and size) for scatter and bubbles; open, high, low, close for candlesticks; values and targets for bullets.")).overloads.add Overload(params: @[Param(name: "t", typ: "DataTable", default: "", kind: kNone), Param(name: "kind", typ: "ChartKind", default: "", kind: kEnum), Param(name: "cols", typ: "openArray[int]", default: "", kind: kInts)], returns: "seq[Series]", call: nil)
  controls.mgetOrPut("chart", Control(name: "chart", module: "charts", doc: "A chart of a table's columns: the labels from labelCol, the values from valueCols (see tableSeries): chart(\"Sales\", chBar, readCsv(\"sales.csv\"), \"Month\", [\"2025\", \"2026\"]). (0.99.27) Read into labels and numbers only when the table's cells change.")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "kind", typ: "ChartKind", default: "", kind: kEnum), Param(name: "t", typ: "DataTable", default: "", kind: kNone), Param(name: "labelCol", typ: "string", default: "", kind: kStr), Param(name: "valueCols", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "height", typ: "int", default: "0", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "opts", typ: "", default: "ChartOpts()", kind: kNone)], returns: "ChartEvent", call: nil)
  controls.mgetOrPut("barChart", Control(name: "barChart", module: "charts", doc: "Vertical bars, one per value, with a labeled axis (see chart for more). h: its height in pixels (dp(120): 120 design pixels); 0, 170 design pixels.")).overloads.add Overload(params: @[Param(name: "values", typ: "openArray[float]", default: "", kind: kFloats), Param(name: "labels", typ: "openArray[string]", default: "[]", kind: kStrs), Param(name: "title", typ: "string", default: "\"\"", kind: kStr), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "h", typ: "int", default: "0", kind: kInt), Param(name: "colors", typ: "openArray[Color]", default: "[]", kind: kNone)], returns: "", call: c327_barChart)
  controls.mgetOrPut("lineChart", Control(name: "lineChart", module: "charts", doc: "One line per series over the same x points (see chart for more). h: as barChart's.")).overloads.add Overload(params: @[Param(name: "series", typ: "openArray[seq[float]]", default: "", kind: kNone), Param(name: "labels", typ: "openArray[string]", default: "[]", kind: kStrs), Param(name: "names", typ: "openArray[string]", default: "[]", kind: kStrs), Param(name: "title", typ: "string", default: "\"\"", kind: kStr), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "h", typ: "int", default: "0", kind: kInt)], returns: "", call: nil)
  controls.mgetOrPut("pieChart", Control(name: "pieChart", module: "charts", doc: "Slices of a circle, with a legend of shares (see chart for more). h: as barChart's.")).overloads.add Overload(params: @[Param(name: "values", typ: "openArray[float]", default: "", kind: kFloats), Param(name: "labels", typ: "openArray[string]", default: "[]", kind: kStrs), Param(name: "title", typ: "string", default: "\"\"", kind: kStr), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "h", typ: "int", default: "0", kind: kInt)], returns: "", call: c329_pieChart)
  controls.mgetOrPut("liveGraph", Control(name: "liveGraph", module: "charts", doc: "A graph of the last values (the newest at the right) that moves left as values come, on a grid that moves with it -- the processor's graph of a task manager: black, a dark green grid, a green line (color another). key names the graph (its picture is kept); version grows by one with each new value (a sample's number): the graph is drawn whole once, then only moved a step and its new part drawn, so ")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "values", typ: "openArray[float]", default: "", kind: kFloats), Param(name: "version", typ: "int", default: "", kind: kInt), Param(name: "maxValue", typ: "float", default: "100.0", kind: kFloat), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "h", typ: "int", default: "0", kind: kInt), Param(name: "color", typ: "Color", default: "Color()", kind: kColor), Param(name: "step", typ: "int", default: "0", kind: kInt), Param(name: "label", typ: "string", default: "\"\"", kind: kStr), Param(name: "caption", typ: "string", default: "\"\"", kind: kStr), Param(name: "fillUnder", typ: "bool", default: "false", kind: kBool)], returns: "", call: c330_liveGraph)
  controls.mgetOrPut("bandOf", Control(name: "bandOf", module: "charts", doc: "The band value is in (-1: value is not a number, or there is none).")).overloads.add Overload(params: @[Param(name: "bands", typ: "openArray[Band]", default: "", kind: kNone), Param(name: "value", typ: "float", default: "", kind: kFloat)], returns: "int", call: nil)
  controls.mgetOrPut("gauge", Control(name: "gauge", module: "charts", doc: "A dial in bands: a half circle from lo to hi in the bands' colours, a needle at value (NaN: none yet; it glides when the value changes), the number under it in valueStyle and the name of the band it is in. ticks: small marks along the bands; boundLabels: the bounds' numbers round the dial. A band's sweep gives it more of the dial than its numbers would (a narrow range that matters). title names it")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "value", typ: "float", default: "", kind: kFloat), Param(name: "lo", typ: "float", default: "", kind: kFloat), Param(name: "hi", typ: "float", default: "", kind: kFloat), Param(name: "bands", typ: "openArray[Band]", default: "", kind: kNone), Param(name: "ticks", typ: "bool", default: "true", kind: kBool), Param(name: "boundLabels", typ: "bool", default: "true", kind: kBool), Param(name: "valueStyle", typ: "", default: "TextStyle()", kind: kNone), Param(name: "height", typ: "int", default: "0", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt)], returns: "ChartEvent", call: nil)
  controls.mgetOrPut("rangeBar", Control(name: "rangeBar", module: "charts", doc: "A bar of ranges: a coloured cell a band with its name and its numbers, and a marker over the one value is in (NaN: none). The cells are the bands' colours made pale, so their text reads. In the Glass look (0.88) and Harmony (0.99.32): rounded cells apart, tinted, the value's in its own colour.")).overloads.add Overload(params: @[Param(name: "bands", typ: "openArray[Band]", default: "", kind: kNone), Param(name: "value", typ: "float", default: "", kind: kFloat), Param(name: "lo", typ: "float", default: "", kind: kFloat), Param(name: "h", typ: "int", default: "0", kind: kInt)], returns: "", call: nil)
  controls.mgetOrPut("kanbanBoard", Control(name: "kanbanBoard", module: "planning", doc: "A board of lanes side by side, each a list of cards, for work that moves through stages (To do, Doing, Done). Drag a card to another place or lane (a finger: hold it, then move); Ctrl + the arrows move the chosen card too. The arrows choose, Enter or a double click opens (opened), \"+ Add card\" (or Insert) asks for a new card (added). Lanes over their limit show their count in red. Lanes scroll on ")).overloads.add Overload(params: @[Param(name: "lanes", typ: "var seq[KanbanLane]", default: "", kind: kNone), Param(name: "sel", typ: "var KanbanPos", default: "", kind: kNone), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "KanbanEvent", call: nil)
  controls.mgetOrPut("ganttView", Control(name: "ganttView", module: "planning", doc: "Tasks on a time line: their names at the left (deeper ones indented under the task they are part of, which shows as a summary bar and folds with its [-] box), their bars at the right with how much is done, the deps as arrows, milestones as diamonds, today as a red line, the weekend days (0 Sunday .. 6 Saturday) shaded. Drag a bar to move it, its ends to change its dates (whole days; a finger: hold")).overloads.add Overload(params: @[Param(name: "tasks", typ: "var seq[GanttTask]", default: "", kind: kNone), Param(name: "sel", typ: "var int", default: "", kind: kVInt), Param(name: "scale", typ: "var GanttScale", default: "", kind: kNone), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "listW", typ: "int", default: "0", kind: kInt), Param(name: "weekend", typ: "openArray[int]", default: "[0, 6]", kind: kInts), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "GanttEvent", call: nil)
  controls.mgetOrPut("agendaView", Control(name: "agendaView", module: "planning", doc: "Appointments by month (a grid of weeks with the entries of each day, \"+3 more\" when they do not fit), by week (seven days of hours, the all-day ones on top) or by day; day is the day in focus. Previous, Next and Today (also Page Up, Page Down, Home) move through time, the arrows move the day. A click on an entry opens it (opened), on an empty day or time asks for a new one (added); drag an entry t")).overloads.add Overload(params: @[Param(name: "items", typ: "var seq[Appointment]", default: "", kind: kNone), Param(name: "day", typ: "var Date", default: "", kind: kNone), Param(name: "mode", typ: "var AgendaMode", default: "", kind: kNone), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "AgendaEvent", call: nil)
  controls.mgetOrPut("kpiTile", Control(name: "kpiTile", module: "planning", doc: "A number of a dashboard: what it is, the value (big), how it moved (delta a fraction: 0.125 shows \"▲ 12.5 %\", green when that is good, red when it is not -- costs and complaints are better lower: lowerIsBetter), with a deltaNote (\"vs last month\"), the trend drawn small and how much of a target is reached (0..1). w: its width (0: the room there is; see kpiRow). True when clicked (or Enter), to show")).overloads.add Overload(params: @[Param(name: "label", typ: "string", default: "", kind: kStr), Param(name: "value", typ: "string", default: "", kind: kStr), Param(name: "delta", typ: "", default: "NaN", kind: kNone), Param(name: "deltaNote", typ: "string", default: "\"\"", kind: kStr), Param(name: "lowerIsBetter", typ: "bool", default: "false", kind: kBool), Param(name: "trend", typ: "openArray[float]", default: "[]", kind: kFloats), Param(name: "target", typ: "", default: "NaN", kind: kNone), Param(name: "color", typ: "Color", default: "Color()", kind: kColor), Param(name: "w", typ: "int", default: "0", kind: kInt)], returns: "bool", call: c337_kpiTile)
  controls.mgetOrPut("statCard", Control(name: "statCard", module: "planning", doc: "A tile with an icon (a pixel icon or an icon-font glyph) beside a label, a value and a line of detail (\"12 new today\"). True when clicked.")).overloads.add Overload(params: @[Param(name: "glyph", typ: "string", default: "", kind: kStr), Param(name: "label", typ: "string", default: "", kind: kStr), Param(name: "value", typ: "string", default: "", kind: kStr), Param(name: "detail", typ: "string", default: "\"\"", kind: kStr), Param(name: "color", typ: "Color", default: "Color()", kind: kColor), Param(name: "w", typ: "int", default: "0", kind: kInt)], returns: "bool", call: c338_statCard)
  controls.mgetOrPut("orgChart", Control(name: "orgChart", module: "planning", doc: "Who reports to whom: each node a box (name, title) under the one in its parent, joined by lines; a box with ones under it folds with the [-] box at its foot. Click to choose, double-click (or Enter) to open; Up goes to the one above, Down to the first under, Left and Right to the ones beside; Space folds. Bigger than its room, it scrolls (the bars, the wheel -- Shift for sideways --, a finger). he")).overloads.add Overload(params: @[Param(name: "nodes", typ: "var seq[OrgNode]", default: "", kind: kNone), Param(name: "sel", typ: "var int", default: "", kind: kVInt), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "OrgEvent", call: nil)
  controls.mgetOrPut("countryName", Control(name: "countryName", module: "mapview", doc: "The name of the country with this code (or other name); \"\" if none.")).overloads.add Overload(params: @[Param(name: "code", typ: "string", default: "", kind: kStr)], returns: "string", call: c340_countryName)
  controls.mgetOrPut("countryCode", Control(name: "countryCode", module: "mapview", doc: "The ISO code of the country called name (alpha-3, or alpha-2).")).overloads.add Overload(params: @[Param(name: "name", typ: "string", default: "", kind: kStr), Param(name: "alpha3", typ: "bool", default: "true", kind: kBool)], returns: "string", call: c341_countryCode)
  controls.mgetOrPut("latLonOf", Control(name: "latLonOf", module: "mapview", doc: "A point well inside the country (for its label or a marker); (0, 0) when there is no such country.")).overloads.add Overload(params: @[Param(name: "code", typ: "string", default: "", kind: kStr)], returns: "tuple[lat, lon: float]", call: c342_latLonOf)
  controls.mgetOrPut("cityMarker", Control(name: "cityMarker", module: "mapview", doc: "A marker at one of the cities the map knows (else at a country of that name or code), labeled with its name unless label is given.")).overloads.add Overload(params: @[Param(name: "name", typ: "string", default: "", kind: kStr), Param(name: "label", typ: "string", default: "\"\\x00\"", kind: kStr), Param(name: "size", typ: "float", default: "0.0", kind: kFloat), Param(name: "color", typ: "Color", default: "Color()", kind: kColor), Param(name: "info", typ: "string", default: "\"\"", kind: kStr)], returns: "MapMarker", call: c343_cityMarker)
  controls.mgetOrPut("resetView", Control(name: "resetView", module: "mapview", doc: "The whole world.")).overloads.add Overload(params: @[Param(name: "m", typ: "var MapState", default: "", kind: kNone)], returns: "", call: nil)
  controls.mgetOrPut("zoomTo", Control(name: "zoomTo", module: "mapview", doc: "Centers the view on a place at a zoom (1: the whole world).")).overloads.add Overload(params: @[Param(name: "m", typ: "var MapState", default: "", kind: kNone), Param(name: "lat", typ: "float", default: "", kind: kFloat), Param(name: "lon", typ: "float", default: "", kind: kFloat), Param(name: "zoom", typ: "float", default: "", kind: kFloat)], returns: "", call: nil)
  controls.mgetOrPut("fitTo", Control(name: "fitTo", module: "mapview", doc: "Zooms the view onto these countries (codes or names). Before the map was first drawn, it happens when it is.")).overloads.add Overload(params: @[Param(name: "m", typ: "var MapState", default: "", kind: kNone), Param(name: "codes", typ: "openArray[string]", default: "", kind: kStrs)], returns: "", call: nil)
  controls.mgetOrPut("mapView", Control(name: "mapView", module: "mapview", doc: "The world map, height pixels high (-1: the room left), as wide as the space it is in. values color the countries (ISO alpha-2 or alpha-3 codes, or names) from lowColor to highColor, with a legend; markers and routes are drawn over it. Drag to move it, the wheel, a double click, + / - (with the focus) or its buttons zoom; arrows move it and Home shows the whole world. The country and marker under t")).overloads.add Overload(params: @[Param(name: "m", typ: "var MapState", default: "", kind: kNone), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "values", typ: "openArray[(string, float)]", default: "[]", kind: kNone), Param(name: "markers", typ: "openArray[MapMarker]", default: "[]", kind: kNone), Param(name: "routes", typ: "openArray[MapRoute]", default: "[]", kind: kNone), Param(name: "legend", typ: "bool", default: "true", kind: kBool), Param(name: "legendTitle", typ: "string", default: "\"\"", kind: kStr), Param(name: "countryLabels", typ: "bool", default: "true", kind: kBool), Param(name: "markerLabels", typ: "bool", default: "true", kind: kBool), Param(name: "valueText", typ: "proc (v: float): string", default: "nil", kind: kNone), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "MapEvent", call: nil)
  controls.mgetOrPut("material3", Control(name: "material3", module: "view3d", doc: "A material of one color: paint (metallic 0), metal (1); polished (roughness 0) to chalky (1); glow 0..1, the light it gives in its own color (a gold coin that shines). Its index in scene.materials goes in a mesh's material.")).overloads.add Overload(params: @[Param(name: "name", typ: "string", default: "", kind: kStr), Param(name: "c", typ: "Color", default: "", kind: kColor), Param(name: "metallic", typ: "float", default: "0.0", kind: kFloat), Param(name: "roughness", typ: "float", default: "0.5", kind: kFloat), Param(name: "glow", typ: "float", default: "0.0", kind: kFloat)], returns: "Material3", call: c348_material3)
  controls.mgetOrPut("`*`", Control(name: "`*`", module: "view3d", doc: "b, then a.")).overloads.add Overload(params: @[Param(name: "a", typ: "Quat", default: "", kind: kNone), Param(name: "b", typ: "Quat", default: "", kind: kNone)], returns: "Quat", call: nil)
  controls.mgetOrPut("`*`", Control(name: "`*`", module: "view3d", doc: "b, then a.")).overloads.add Overload(params: @[Param(name: "a", typ: "Mat4", default: "", kind: kNone), Param(name: "b", typ: "Mat4", default: "", kind: kNone)], returns: "Mat4", call: nil)
  controls.mgetOrPut("box", Control(name: "box", module: "view3d", doc: "A box w wide (x), h high (y) and d deep (z), centered.")).overloads.add Overload(params: @[Param(name: "w", typ: "float", default: "", kind: kFloat), Param(name: "h", typ: "float", default: "", kind: kFloat), Param(name: "d", typ: "float", default: "", kind: kFloat), Param(name: "color", typ: "Color", default: "color(0, 0, 160)", kind: kColor), Param(name: "name", typ: "string", default: "\"box\"", kind: kStr)], returns: "Mesh3", call: c351_box)
  controls.mgetOrPut("sphere", Control(name: "sphere", module: "view3d", doc: "A sphere, shaded smoothly.")).overloads.add Overload(params: @[Param(name: "radius", typ: "float", default: "", kind: kFloat), Param(name: "color", typ: "Color", default: "color(0, 0, 160)", kind: kColor), Param(name: "segments", typ: "int", default: "24", kind: kInt), Param(name: "rings", typ: "int", default: "16", kind: kInt), Param(name: "name", typ: "string", default: "\"sphere\"", kind: kStr)], returns: "Mesh3", call: c352_sphere)
  controls.mgetOrPut("cylinder", Control(name: "cylinder", module: "view3d", doc: "A cylinder standing on the y axis, centered.")).overloads.add Overload(params: @[Param(name: "radius", typ: "float", default: "", kind: kFloat), Param(name: "height", typ: "float", default: "", kind: kFloat), Param(name: "color", typ: "Color", default: "color(0, 0, 160)", kind: kColor), Param(name: "segments", typ: "int", default: "24", kind: kInt), Param(name: "name", typ: "string", default: "\"cylinder\"", kind: kStr)], returns: "Mesh3", call: c353_cylinder)
  controls.mgetOrPut("cone", Control(name: "cone", module: "view3d", doc: "A cone pointing up the y axis, centered.")).overloads.add Overload(params: @[Param(name: "radius", typ: "float", default: "", kind: kFloat), Param(name: "height", typ: "float", default: "", kind: kFloat), Param(name: "color", typ: "Color", default: "color(0, 0, 160)", kind: kColor), Param(name: "segments", typ: "int", default: "24", kind: kInt), Param(name: "name", typ: "string", default: "\"cone\"", kind: kStr)], returns: "Mesh3", call: c354_cone)
  controls.mgetOrPut("plane", Control(name: "plane", module: "view3d", doc: "A flat rectangle in the x-z plane (seen from both sides).")).overloads.add Overload(params: @[Param(name: "w", typ: "float", default: "", kind: kFloat), Param(name: "d", typ: "float", default: "", kind: kFloat), Param(name: "color", typ: "Color", default: "color(192, 192, 192)", kind: kColor), Param(name: "name", typ: "string", default: "\"plane\"", kind: kStr)], returns: "Mesh3", call: c355_plane)
  controls.mgetOrPut("addGrid", Control(name: "addGrid", module: "view3d", doc: "A square grid of lines in the x-z plane, size across.")).overloads.add Overload(params: @[Param(name: "scene", typ: "var Scene3", default: "", kind: kNone), Param(name: "size", typ: "float", default: "10.0", kind: kFloat), Param(name: "divisions", typ: "int", default: "10", kind: kInt), Param(name: "y", typ: "float", default: "0.0", kind: kFloat), Param(name: "color", typ: "Color", default: "color(160, 160, 160)", kind: kColor)], returns: "", call: nil)
  controls.mgetOrPut("addAxes", Control(name: "addAxes", module: "view3d", doc: "The x (red), y (green) and z (blue) axes from the origin.")).overloads.add Overload(params: @[Param(name: "scene", typ: "var Scene3", default: "", kind: kNone), Param(name: "length", typ: "float", default: "1.0", kind: kFloat)], returns: "", call: nil)
  controls.mgetOrPut("newNode", Control(name: "newNode", module: "view3d", doc: "A part with nothing in it yet, in its place (add it with addNode).")).overloads.add Overload(params: @[Param(name: "name", typ: "string", default: "\"\"", kind: kStr), Param(name: "parent", typ: "int", default: "-1", kind: kInt)], returns: "Node3", call: c358_newNode)
  controls.mgetOrPut("addNode", Control(name: "addNode", module: "view3d", doc: "Puts n in the scene (under its parent); its index.")).overloads.add Overload(params: @[Param(name: "scene", typ: "var Scene3", default: "", kind: kNone), Param(name: "n", typ: "Node3", default: "", kind: kNone)], returns: "int", call: nil)
  controls.mgetOrPut("findNode", Control(name: "findNode", module: "view3d", doc: "The node called name (-1: none); the first of that name.")).overloads.add Overload(params: @[Param(name: "scene", typ: "Scene3", default: "", kind: kNone), Param(name: "name", typ: "string", default: "", kind: kStr)], returns: "int", call: nil)
  controls.mgetOrPut("nodeNames", Control(name: "nodeNames", module: "view3d", doc: "The names of the model's parts (to find what to move: \"Wheel_FL\"...).")).overloads.add Overload(params: @[Param(name: "scene", typ: "Scene3", default: "", kind: kNone)], returns: "seq[string]", call: nil)
  controls.mgetOrPut("setVisible", Control(name: "setVisible", module: "view3d", doc: "Shows or hides a part (with what is in it: a door, the hood, a wheel).")).overloads.add Overload(params: @[Param(name: "scene", typ: "var Scene3", default: "", kind: kNone), Param(name: "node", typ: "string", default: "", kind: kStr), Param(name: "visible", typ: "bool", default: "", kind: kBool)], returns: "", call: nil)
  controls.mgetOrPut("tint", Control(name: "tint", module: "view3d", doc: "A part (and what is in it) in color c (alpha 0: its own colors again) -- the body of the car in the customer's choice.")).overloads.add Overload(params: @[Param(name: "scene", typ: "var Scene3", default: "", kind: kNone), Param(name: "node", typ: "string", default: "", kind: kStr), Param(name: "c", typ: "Color", default: "", kind: kColor)], returns: "", call: nil)
  controls.mgetOrPut("turnNode", Control(name: "turnNode", module: "view3d", doc: "Turns a part about axis (in its parent's directions) by degrees more (a wheel rolling, a door opening).")).overloads.add Overload(params: @[Param(name: "scene", typ: "var Scene3", default: "", kind: kNone), Param(name: "node", typ: "string", default: "", kind: kStr), Param(name: "axis", typ: "Vec3", default: "", kind: kNone), Param(name: "degrees", typ: "float", default: "", kind: kFloat)], returns: "", call: nil)
  controls.mgetOrPut("moveNode", Control(name: "moveNode", module: "view3d", doc: "Moves a part by by (in its parent's directions).")).overloads.add Overload(params: @[Param(name: "scene", typ: "var Scene3", default: "", kind: kNone), Param(name: "node", typ: "string", default: "", kind: kStr), Param(name: "by", typ: "Vec3", default: "", kind: kNone)], returns: "", call: nil)
  controls.mgetOrPut("recolor", Control(name: "recolor", module: "view3d", doc: "A material's color (by its name: \"CarPaint\") changed for every part that has it.")).overloads.add Overload(params: @[Param(name: "scene", typ: "var Scene3", default: "", kind: kNone), Param(name: "material", typ: "string", default: "", kind: kStr), Param(name: "c", typ: "Color", default: "", kind: kColor)], returns: "", call: nil)
  controls.mgetOrPut("animationNames", Control(name: "animationNames", module: "view3d", doc: "The model's clips (\"DoorOpen\", \"WheelsTurn\"...).")).overloads.add Overload(params: @[Param(name: "scene", typ: "Scene3", default: "", kind: kNone)], returns: "seq[string]", call: nil)
  controls.mgetOrPut("seekAnimation", Control(name: "seekAnimation", module: "view3d", doc: "The model as clip name has it at seconds (a slider scrubbing it).")).overloads.add Overload(params: @[Param(name: "scene", typ: "var Scene3", default: "", kind: kNone), Param(name: "name", typ: "string", default: "", kind: kStr), Param(name: "seconds", typ: "float", default: "", kind: kFloat)], returns: "", call: nil)
  controls.mgetOrPut("play", Control(name: "play", module: "view3d", doc: "Plays clip name (\"\" the first) from its start, over and over with loop; animate moves it on each frame.")).overloads.add Overload(params: @[Param(name: "scene", typ: "var Scene3", default: "", kind: kNone), Param(name: "name", typ: "string", default: "\"\"", kind: kStr), Param(name: "loop", typ: "bool", default: "true", kind: kBool), Param(name: "speed", typ: "float", default: "1.0", kind: kFloat)], returns: "", call: nil)
  controls.mgetOrPut("stop", Control(name: "stop", module: "view3d", doc: "Stops clip name (every clip: \"\") where it is.")).overloads.add Overload(params: @[Param(name: "scene", typ: "var Scene3", default: "", kind: kNone), Param(name: "name", typ: "string", default: "\"\"", kind: kStr)], returns: "", call: nil)
  controls.mgetOrPut("isPlaying", Control(name: "isPlaying", module: "view3d", doc: "Clip name (any: \"\") is playing.")).overloads.add Overload(params: @[Param(name: "scene", typ: "Scene3", default: "", kind: kNone), Param(name: "name", typ: "string", default: "\"\"", kind: kStr)], returns: "bool", call: nil)
  controls.mgetOrPut("animate", Control(name: "animate", module: "view3d", doc: "Moves the clips playing on by seconds (the time since the last frame); true while one plays (keep the frames coming: wakeIn).")).overloads.add Overload(params: @[Param(name: "scene", typ: "var Scene3", default: "", kind: kNone), Param(name: "seconds", typ: "float", default: "", kind: kFloat)], returns: "bool", call: nil)
  controls.mgetOrPut("loadModel", Control(name: "loadModel", module: "view3d", doc: "An OBJ or STL file (by its extension), centered at the origin and scaled to 2 units across. Raises ValueError or IOError.")).overloads.add Overload(params: @[Param(name: "path", typ: "string", default: "", kind: kStr)], returns: "Mesh3", call: c373_loadModel)
  controls.mgetOrPut("bars3d", Control(name: "bars3d", module: "view3d", doc: "A 3D bar chart: values[row][col] stand as bars on a floor, a row of bars per series (front to back), one color per row (colors, else the kit's), labels along the sides and, with showValues, on the bars. Negative values go down. Pair it with fitView.")).overloads.add Overload(params: @[Param(name: "values", typ: "openArray[seq[float]]", default: "", kind: kNone), Param(name: "rowLabels", typ: "openArray[string]", default: "[]", kind: kStrs), Param(name: "colLabels", typ: "openArray[string]", default: "[]", kind: kStrs), Param(name: "colors", typ: "openArray[Color]", default: "[]", kind: kNone), Param(name: "showValues", typ: "bool", default: "false", kind: kBool)], returns: "Scene3", call: nil)
  controls.mgetOrPut("camera3", Control(name: "camera3", module: "view3d", doc: "A camera looking at target (see Camera3); resetView comes back to it.")).overloads.add Overload(params: @[Param(name: "yaw", typ: "float", default: "35.0", kind: kFloat), Param(name: "pitch", typ: "float", default: "25.0", kind: kFloat), Param(name: "distance", typ: "float", default: "6.0", kind: kFloat), Param(name: "target", typ: "", default: "vec3(0, 0, 0)", kind: kNone), Param(name: "fov", typ: "float", default: "40.0", kind: kFloat)], returns: "Camera3", call: c375_camera3)
  controls.mgetOrPut("resetView", Control(name: "resetView", module: "view3d", doc: "Back to where camera3 or fitView put it.")).overloads.add Overload(params: @[Param(name: "cam", typ: "var Camera3", default: "", kind: kNone)], returns: "", call: nil)
  controls.mgetOrPut("addShadow", Control(name: "addShadow", module: "view3d", doc: "A soft shadow on the ground under the scene's meshes, as a light high above casts it: the meshes seen from above, their outline blurred (softness: a share of the scene's size), laid as a see-through picture on the ground under them. Made from the scene as it is now -- a model's pose, its parts shown or hidden; after they change, call it again: it puts the new shadow in the old one's place. A flat ")).overloads.add Overload(params: @[Param(name: "scene", typ: "var Scene3", default: "", kind: kNone), Param(name: "strength", typ: "float", default: "0.5", kind: kFloat), Param(name: "softness", typ: "float", default: "0.06", kind: kFloat), Param(name: "name", typ: "string", default: "\"shadow\"", kind: kStr)], returns: "int", call: nil)
  controls.mgetOrPut("fitView", Control(name: "fitView", module: "view3d", doc: "Aims the camera at the middle of the scene, far enough to see all of it; Home (and the home button) come back to this view.")).overloads.add Overload(params: @[Param(name: "scene", typ: "Scene3", default: "", kind: kNone), Param(name: "cam", typ: "var Camera3", default: "", kind: kNone)], returns: "", call: nil)
  controls.mgetOrPut("render3d", Control(name: "render3d", module: "view3d", doc: "The scene seen by cam, w x h pixels (to save with encodePng), on background (else the scene's). Labels are not in it.")).overloads.add Overload(params: @[Param(name: "scene", typ: "Scene3", default: "", kind: kNone), Param(name: "cam", typ: "Camera3", default: "", kind: kNone), Param(name: "w", typ: "int", default: "", kind: kInt), Param(name: "h", typ: "int", default: "", kind: kInt), Param(name: "background", typ: "Color", default: "Color()", kind: kColor)], returns: "Bitmap", call: nil)
  controls.mgetOrPut("view3dOnGpu", Control(name: "view3dOnGpu", module: "view3d", doc: "The 3D view key's last picture was drawn by the GPU.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "bool", call: c380_view3dOnGpu)
  controls.mgetOrPut("view3dPicture", Control(name: "view3dPicture", module: "view3d", doc: "The last picture the 3D view key showed (device pixels), drawn by the CPU or by the GPU (read back from it): a screenshot of the model. Nil before it was shown. Call it in a frame (after the view).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "Bitmap", call: c381_view3dPicture)
  controls.mgetOrPut("view3d", Control(name: "view3d", module: "view3d", doc: "The scene seen by cam, height pixels high (-1: the room left). Drag to turn it, Shift or Ctrl + drag (or a finger held a moment, then moved) to move it, the wheel to zoom; with the focus: arrows turn,/ - zoom, Home goes back to the first view. controls: zoom and home buttons in the corner (handy for fingers). A click reports the mesh under it (picked), the mouse resting over one hovered.")).overloads.add Overload(params: @[Param(name: "scene", typ: "var Scene3", default: "", kind: kNone), Param(name: "cam", typ: "var Camera3", default: "", kind: kNone), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "controls", typ: "bool", default: "true", kind: kBool)], returns: "View3DEvent", call: nil)
  controls.mgetOrPut("htmlToMarkdown", Control(name: "htmlToMarkdown", module: "htmlview", doc: "html as Markdown the kit draws (inline styles kept as the few HTML tags markdown understands). Scripts, styles, frames and forms are left out.")).overloads.add Overload(params: @[Param(name: "html", typ: "string", default: "", kind: kStr)], returns: "string", call: c383_htmlToMarkdown)
  controls.mgetOrPut("htmlView", Control(name: "htmlView", module: "htmlview", doc: "HTML in a framed view that scrolls (wheel, finger, scroll bar, arrows, Page keys, Space, Home, End). Returns the link clicked (links to \"#a-name\" scroll there themselves) and the one under the pointer. Text is selected with the mouse (a double click: a word), Ctrl+C copies it (or all of it), Ctrl+A selects all. Pictures: data: ones from the page, others from images or files in baseDir; those it ha")).overloads.add Overload(params: @[Param(name: "html", typ: "string", default: "", kind: kStr), Param(name: "baseDir", typ: "string", default: "\"\"", kind: kStr), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "images", typ: "HtmlImageSource", default: "nil", kind: kNone), Param(name: "padding", typ: "int", default: "-1", kind: kInt), Param(name: "zoom", typ: "ptr float", default: "nil", kind: kNone)], returns: "HtmlEvent", call: c384_htmlView)
  controls.mgetOrPut("htmlView", Control(name: "htmlView", module: "htmlview", doc: "htmlView that zooms, its zoom in zoom (the app's to keep): htmlView(body, settings.mailZoom, key = \"mail\").")).overloads.add Overload(params: @[Param(name: "html", typ: "string", default: "", kind: kStr), Param(name: "zoom", typ: "var float", default: "", kind: kVFloat), Param(name: "baseDir", typ: "string", default: "\"\"", kind: kStr), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "images", typ: "HtmlImageSource", default: "nil", kind: kNone), Param(name: "padding", typ: "int", default: "-1", kind: kInt)], returns: "HtmlEvent", call: c385_htmlView)
  controls.mgetOrPut("htmlBlock", Control(name: "htmlBlock", module: "htmlview", doc: "HTML flowing in the layout at its natural height (in a page that scrolls, a card, a dialog). Pictures as in htmlView; zoom as there (1.0 normal, 0.5 .. 3.0), set by the app.")).overloads.add Overload(params: @[Param(name: "html", typ: "string", default: "", kind: kStr), Param(name: "baseDir", typ: "string", default: "\"\"", kind: kStr), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "images", typ: "HtmlImageSource", default: "nil", kind: kNone), Param(name: "zoom", typ: "float", default: "1.0", kind: kFloat)], returns: "HtmlEvent", call: c386_htmlBlock)
  controls.mgetOrPut("registerWebEngine", Control(name: "registerWebEngine", module: "htmlview", doc: "(0.99.18) e shows the webViews that ask for it by name (engineName): an engine of a package's -- CEF, WPE WebKit -- beside the system's (\"system\", the kit's). The same name again replaces it.")).overloads.add Overload(params: @[Param(name: "name", typ: "string", default: "", kind: kStr), Param(name: "e", typ: "WebEngineProcs", default: "", kind: kNone)], returns: "", call: nil)
  controls.mgetOrPut("webEngineNames", Control(name: "webEngineNames", module: "htmlview", doc: "(0.99.18) The engines registered, in order (\"system\" first), those that can show a page here.")).overloads.add Overload(params: @[], returns: "seq[string]", call: c388_webEngineNames)
  controls.mgetOrPut("webInfoState", Control(name: "webInfoState", module: "htmlview", doc: "(0.99.32) A page's state as Android's WebView glue tells it (\"web.info\": its address, title, progress, can go back, Back with no page before, can go forward, then its notes, each a letter and what it says) -- an engine of a package that answers the same way (retro_geckoview) gives its take with this.")).overloads.add Overload(params: @[Param(name: "info", typ: "string", default: "", kind: kStr)], returns: "WebNativeState", call: c389_webInfoState)
  controls.mgetOrPut("webSuspend", Control(name: "webSuspend", module: "htmlview", doc: "")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr)], returns: "", call: c390_webSuspend)
  controls.mgetOrPut("webPermit", Control(name: "webPermit", module: "htmlview", doc: "What the page of the webView with key may use when it asks: the camera, the microphone, the location, notifications (none by default). What it asks for and is not allowed comes in WebEvent.asked; the app may allow it then and reload the page. The system's engine (the app needs the system's permission too: an Android app --permission:CAMERA...).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "allowed", typ: "set[WebPermission]", default: "", kind: kSet)], returns: "", call: c391_webPermit)
  controls.mgetOrPut("webPrint", Control(name: "webPrint", module: "htmlview", doc: "Prints the page of the webView with key: the system's print dialog (the system's engine; the kit's own prints nothing here -- retroui/report prints documents).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr)], returns: "", call: c392_webPrint)
  controls.mgetOrPut("webAppFolder", Control(name: "webAppFolder", module: "htmlview", doc: "The folder of the app's own web pages (its scripts, styles, pictures), served to pages at webAppUrl: an address of their own, so they may fetch each other as a site's files do (a file:// page may not).")).overloads.add Overload(params: @[Param(name: "folder", typ: "string", default: "", kind: kStr)], returns: "", call: c393_webAppFolder)
  controls.mgetOrPut("webAppUrl", Control(name: "webAppUrl", module: "htmlview", doc: "The address of the file path of the app's folder (webAppFolder): \"app://local/PATH\" (on Windows \"https://app.local/PATH\").webAppFolder(getAppDir() / \"web\") webView(webAppUrl(\"index.html\"), key = \"ui\", engine = weSystem)")).overloads.add Overload(params: @[Param(name: "path", typ: "string", default: "\"index.html\"", kind: kStr)], returns: "string", call: c394_webAppUrl)
  controls.mgetOrPut("webMute", Control(name: "webMute", module: "htmlview", doc: "The sound of the page of the webView with key off (0.99) -- its videos and audio, those it adds later, each page it goes to -- or back on; the system's engine. 0.99.1: its frames too -- all of them where the engine mutes a page itself (WebView2, WebKitGTK), else those of its own site and those of other sites that take the message the kit's start script sends (WebKit on macOS and iOS); on Android t")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "on", typ: "bool", default: "", kind: kBool)], returns: "", call: c395_webMute)
  controls.mgetOrPut("webAutoplay", Control(name: "webAutoplay", module: "htmlview", doc: "The pages of the webView with key play their video and sound without a tap first (0.99): from the next page loaded. Android's engine (the app's own \"html:\" pages always do); 0.99.1 WebKitGTK the same; WebKit on macOS and iOS for a view made after it (asked before the view is first shown, or after a webClose); WebView2 for every page, asked before the first view is made; a browser page's iframe by ")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "on", typ: "bool", default: "", kind: kBool)], returns: "", call: c396_webAutoplay)
  controls.mgetOrPut("webFocus", Control(name: "webFocus", module: "htmlview", doc: "The keyboard to the page of the webView with key (0.99.1) -- its box takes the typing, a TV remote's arrows and middle button move in it -- as a press in it gives it. Back (Esc) gives the keyboard back to the app (Android); elsewhere a press on the app does.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr)], returns: "", call: c397_webFocus)
  controls.mgetOrPut("webStartScript", Control(name: "webStartScript", module: "htmlview", doc: "A script run in every page of the webView with key before the page's own, when the system's engine shows it: an ad blocker, a style of the app's. Set it before the view is first shown: a view keeps the script it was made with (webClose makes it again at its next drawing, the page loaded afresh). WebView2 runs it in every frame of the page, WebKit in the top one; Android's WebView as the page start")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "js", typ: "string", default: "", kind: kStr)], returns: "", call: c398_webStartScript)
  controls.mgetOrPut("webScrollBars", Control(name: "webScrollBars", module: "htmlview", doc: "The scroll bars of the pages of the webView with key drawn by the kit beside the system's view, as the window's other scroll bars are (3.1's), not the engine's. They appear where the page is bigger than the view, follow it as it scrolls, and scroll it: the arrows, the track, the thumb, the wheel over them. The page's inner boxes keep their own. Set it before the view is first shown (webClose makes")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "kit", typ: "bool", default: "true", kind: kBool)], returns: "", call: c399_webScrollBars)
  controls.mgetOrPut("webTrust", Control(name: "webTrust", module: "htmlview", doc: "The sites whose pages in the webView with key may call the app's functions (webBind) and get its events (webEmit), besides its own pages: \"https://example.com\", \"http://localhost:5173\" (a frame never may, nor any other site's page).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "origins", typ: "openArray[string]", default: "", kind: kStrs)], returns: "", call: c400_webTrust)
  controls.mgetOrPut("webHandle", Control(name: "webHandle", module: "htmlview", doc: "What the app does when its pages call name (retro.call(name, ...args) or retro.stream(name, args, onValue) in their scripts): handler gets the call, answers it then or later. A handler that raises fails the call with its message. webBind makes one of a Nim proc.")).overloads.add Overload(params: @[Param(name: "name", typ: "string", default: "", kind: kStr), Param(name: "handler", typ: "WebHandler", default: "", kind: kNone)], returns: "", call: nil)
  controls.mgetOrPut("webEmit", Control(name: "webEmit", module: "htmlview", doc: "An event to the page of the webView with key, when it is one of the app's own (or trusted, webTrust): its retro.on(event, f) calls f with value.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "event", typ: "string", default: "", kind: kStr), Param(name: "value", typ: "JsonNode", default: "newJNull()", kind: kNone)], returns: "", call: c402_webEmit)
  controls.mgetOrPut("webBroadcast", Control(name: "webBroadcast", module: "htmlview", doc: "webEmit to every webView's page.")).overloads.add Overload(params: @[Param(name: "event", typ: "string", default: "", kind: kStr), Param(name: "value", typ: "JsonNode", default: "newJNull()", kind: kNone)], returns: "", call: c403_webBroadcast)
  controls.mgetOrPut("webBlockList", Control(name: "webBlockList", module: "htmlview", doc: "What the system's engine refuses to fetch for every page, before it asks the network: the sites of `hosts` (and those under them: \"doubleclick.net\" blocks \"ad.doubleclick.net\") and the addresses `patterns` match, `*` any run of letters (\"*://*.example.com/ads/*\") -- an ad blocker's list -- but nothing on the pages of the `spared` sites (and those under them). WebView2 and Android's WebView count w")).overloads.add Overload(params: @[Param(name: "hosts", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "patterns", typ: "openArray[string]", default: "[]", kind: kStrs), Param(name: "spared", typ: "openArray[string]", default: "[]", kind: kStrs)], returns: "", call: c404_webBlockList)
  controls.mgetOrPut("webSnapshot", Control(name: "webSnapshot", module: "htmlview", doc: "The latest picture of the page of the webView with key, as the system's engine drew it (nil before the first): taken now and then while it is shown, and by webSnapshotNow.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr)], returns: "Bitmap", call: c405_webSnapshot)
  controls.mgetOrPut("webSnapshotNow", Control(name: "webSnapshotNow", module: "htmlview", doc: "A new picture of the page asked for: webSnapshot gives it once the engine has made it (a frame or a few later).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr)], returns: "", call: c406_webSnapshotNow)
  controls.mgetOrPut("webClearData", Control(name: "webClearData", module: "htmlview", doc: "Clears what the system's engine keeps of the pages it showed: cookies (the sign-ins), its cache of pages and pictures, and the sites' own storage (WebView2: cookies and the cache, through a page shown now). The kit's own engine keeps nothing.")).overloads.add Overload(params: @[], returns: "", call: c407_webClearData)
  controls.mgetOrPut("useWebEngine", Control(name: "useWebEngine", module: "htmlview", doc: "(0.99.32) The registered engine (registerWebEngine, webEngineNames) that shows every webView not given one by engineName -- \"gecko\" once retro_geckoview registered it, \"system\" (or \"\") the system's. Pick it as the app starts: pages shown already stay with theirs until webClose.")).overloads.add Overload(params: @[Param(name: "name", typ: "string", default: "", kind: kStr)], returns: "", call: c408_useWebEngine)
  controls.mgetOrPut("webSetting", Control(name: "webSetting", module: "htmlview", doc: "(0.99.32) A setting of the page of the webView with key, as its engine takes it (webUserAgent, webDesktopMode, webForceDark, webProfile are these): kept, sent each time it is made.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "name", typ: "string", default: "", kind: kStr), Param(name: "value", typ: "string", default: "", kind: kStr)], returns: "", call: c409_webSetting)
  controls.mgetOrPut("webUserAgent", Control(name: "webUserAgent", module: "htmlview", doc: "(0.99.32) What the page's engine calls itself to sites (\"\" its own).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "agent", typ: "string", default: "", kind: kStr)], returns: "", call: c410_webUserAgent)
  controls.mgetOrPut("webDesktopMode", Control(name: "webDesktopMode", module: "htmlview", doc: "(0.99.32) The page asks for sites as a computer does -- their whole page, not the phone's -- and lays it out at a computer's width (the page loaded again).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "on", typ: "bool", default: "", kind: kBool)], returns: "", call: c411_webDesktopMode)
  controls.mgetOrPut("webForceDark", Control(name: "webForceDark", module: "htmlview", doc: "(0.99.32) The page made dark where it has no dark look of its own (Android 10 and later, GeckoView).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "on", typ: "bool", default: "", kind: kBool)], returns: "", call: c412_webForceDark)
  controls.mgetOrPut("webProfile", Control(name: "webProfile", module: "htmlview", doc: "(0.99.32) The cookies and storage of the page kept with those of its profile -- a browser's space -- apart from the others'; private: none kept on the disk, gone as it closes. Before it is first shown. Where the engine can (wcProfiles, wcPrivate): GeckoView always, Android's WebView not (its cookies are the app's).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "profile", typ: "string", default: "", kind: kStr), Param(name: "private", typ: "bool", default: "false", kind: kBool)], returns: "", call: c413_webProfile)
  controls.mgetOrPut("webAppKeysText", Control(name: "webAppKeysText", module: "htmlview", doc: "(0.99.33) The app's shortcuts (webAppKeys) as an Android web view is told them: each the system's key code and its Ctrl (1), Alt (2), Shift (4) and Meta (8) -- \"46,1\" -- a tab apart.")).overloads.add Overload(params: @[], returns: "string", call: c414_webAppKeysText)
  controls.mgetOrPut("webAppKeys", Control(name: "webAppKeys", module: "htmlview", doc: "(0.99.33) Shortcuts that stay the app's while a page has the keyboard -- \"Ctrl+L\", \"F9\", \"Ctrl+K\": the engine keeps them from the page and the app has them as if it had the keys (hotkeyPressed sees them). WebKitGTK's, Android's WebView and GeckoView keep them; the others give the page every key.")).overloads.add Overload(params: @[Param(name: "keys", typ: "openArray[string]", default: "", kind: kStrs)], returns: "", call: c415_webAppKeys)
  controls.mgetOrPut("webRestore", Control(name: "webRestore", module: "htmlview", doc: "(0.99.32) A page let go of (webSuspend) brought back now, before it is drawn -- its history and place as they were. Drawing it does it too.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr)], returns: "", call: c416_webRestore)
  controls.mgetOrPut("webSuspended", Control(name: "webSuspended", module: "htmlview", doc: "(0.99.32) The page is let go of (webSuspend), not shown since.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr)], returns: "bool", call: c417_webSuspended)
  controls.mgetOrPut("webFind", Control(name: "webFind", module: "htmlview", doc: "(0.99.32) Finds text in the page, each match marked, the next one (forward; else the one before) shown: called again with the same text, it goes on. How many and which: WebEvent.findCurrent, findTotal. \"\" clears them.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "text", typ: "string", default: "", kind: kStr), Param(name: "forward", typ: "bool", default: "true", kind: kBool)], returns: "", call: c418_webFind)
  controls.mgetOrPut("webFindClear", Control(name: "webFindClear", module: "htmlview", doc: "(0.99.32) Find in page's marks taken away.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr)], returns: "", call: c419_webFindClear)
  controls.mgetOrPut("webRules", Control(name: "webRules", module: "htmlview", doc: "(0.99.32) A rule for each request every page makes, the first that matches deciding -- allowed (past the block list), blocked, or sent to another address (wrRedirect: a page's own address on Android's WebView, any request on GeckoView with its extension). With webBlockList beside it: the rules are asked first.")).overloads.add Overload(params: @[Param(name: "rules", typ: "openArray[WebRule]", default: "", kind: kNone)], returns: "", call: nil)
  controls.mgetOrPut("webInject", Control(name: "webInject", module: "htmlview", doc: "(0.99.32) Scripts and styles put in the pages of their sites -- as each page begins (atStart: before its own scripts, where the engine can) or once it has loaded --, every page.")).overloads.add Overload(params: @[Param(name: "items", typ: "openArray[WebInjection]", default: "", kind: kNone)], returns: "", call: nil)
  controls.mgetOrPut("webCapabilities", Control(name: "webCapabilities", module: "htmlview", doc: "(0.99.32) What the engine called engineName (webEngineNames; \"\": the one useWebEngine picked, else the system's) can do here, now -- a browser shows only what it has.")).overloads.add Overload(params: @[Param(name: "engineName", typ: "string", default: "\"\"", kind: kStr)], returns: "set[WebCapability]", call: c422_webCapabilities)
  controls.mgetOrPut("webView", Control(name: "webView", module: "htmlview", doc: "")).overloads.add Overload(params: @[Param(name: "url", typ: "string", default: "", kind: kStr), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "engine", typ: "", default: "webEngine", kind: kNone), Param(name: "under", typ: "bool", default: "false", kind: kBool), Param(name: "engineName", typ: "", default: "webEngineChosen", kind: kNone), Param(name: "inFrame", typ: "bool", default: "false", kind: kBool)], returns: "lent WebEvent", call: c423_webView)
  controls.mgetOrPut("mdPlainText", Control(name: "mdPlainText", module: "markdown", doc: "Markdown as it is read out: the words, without its marks (#, **, backticks, a link's address).")).overloads.add Overload(params: @[Param(name: "md", typ: "string", default: "", kind: kStr)], returns: "string", call: c424_mdPlainText)
  controls.mgetOrPut("markdown", Control(name: "markdown", module: "markdown", doc: "Markdown flowing in the layout at its natural height (in a page that scrolls, a card, a dialog). See markdownView for a framed, scrolling view.")).overloads.add Overload(params: @[Param(name: "md", typ: "string", default: "", kind: kStr), Param(name: "baseDir", typ: "string", default: "\"\"", kind: kStr), Param(name: "w", typ: "int", default: "0", kind: kInt)], returns: "MdEvent", call: c425_markdown)
  controls.mgetOrPut("markdownJump", Control(name: "markdownJump", module: "markdown", doc: "The markdownView of key shows the heading anchor (\"the-glass-look\", as in a link's \"#the-glass-look\") at its top when it is next drawn -- a link from another page to a heading of this one; \"\" its top.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "anchor", typ: "string", default: "", kind: kStr)], returns: "", call: c426_markdownJump)
  controls.mgetOrPut("markdownView", Control(name: "markdownView", module: "markdown", doc: "Markdown in a framed view that scrolls (wheel, finger, scroll bar, arrows and Page keys). Returns the link or task box clicked; links to \"#a-heading\" scroll there themselves. Pictures load from baseDir. key tells views apart (each keeps where it is scrolled to). Arabic (Hebrew...) reads right to left: a paragraph, a list item or a quote whose first words are Arabic has its bullet, number or bar at")).overloads.add Overload(params: @[Param(name: "md", typ: "string", default: "", kind: kStr), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "baseDir", typ: "string", default: "\"\"", kind: kStr), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "MdEvent", call: c427_markdownView)
  controls.mgetOrPut("`&lt;`", Control(name: "`&lt;`", module: "richedit", doc: "a comes before b.")).overloads.add Overload(params: @[Param(name: "a", typ: "RichPos", default: "", kind: kNone), Param(name: "b", typ: "RichPos", default: "", kind: kNone)], returns: "bool", call: nil)
  controls.mgetOrPut("`&lt;=`", Control(name: "`&lt;=`", module: "richedit", doc: "a comes before b or is b.")).overloads.add Overload(params: @[Param(name: "a", typ: "RichPos", default: "", kind: kNone), Param(name: "b", typ: "RichPos", default: "", kind: kNone)], returns: "bool", call: nil)
  controls.mgetOrPut("richEdit", Control(name: "richEdit", module: "richedit", doc: "The rich text editor, height pixels high (-1: the height left in the window), bound to d: true when its text (or its formatting) changed this frame. placeholder shows while it is empty; key tells editors of the same document apart. Its menu (a right click, a long press): Undo, Cut, Copy, Paste, Link, Select all. In a right-to-left interface each paragraph keeps its own direction (Arabic at the rig")).overloads.add Overload(params: @[Param(name: "d", typ: "var RichDoc", default: "", kind: kNone), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "placeholder", typ: "string", default: "\"\"", kind: kStr), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: nil)
  controls.mgetOrPut("richToolbar", Control(name: "richToolbar", module: "richedit", doc: "A row of formatting buttons for d's editor: bold, italic, underline, strikethrough, monospace, the text color and size, bullets, numbers, a quote, indents, alignment, a link (asked for in a small dialog) and plain text again; pressed for what the caret has. compact (phones): the most used ones, the rest in a \"more\" menu.")).overloads.add Overload(params: @[Param(name: "d", typ: "var RichDoc", default: "", kind: kNone), Param(name: "compact", typ: "bool", default: "false", kind: kBool)], returns: "", call: nil)
  controls.mgetOrPut("richFromHtml", Control(name: "richFromHtml", module: "richedit", doc: "A document from a mail's HTML: paragraphs (p, div, br), bold, italic, underline, strike, font and span styles (color, size, weight, family), links, lists (nested), quotes, headings, preformatted text; anything else gives its text, scripts and styles nothing. Never raises.")).overloads.add Overload(params: @[Param(name: "html", typ: "string", default: "", kind: kStr)], returns: "RichDoc", call: c432_richFromHtml)
  controls.mgetOrPut("`==`", Control(name: "`==`", module: "media", doc: "The same sound.")).overloads.add Overload(params: @[Param(name: "a", typ: "SoundId", default: "", kind: kNone), Param(name: "b", typ: "SoundId", default: "", kind: kNone)], returns: "bool", call: nil)
  controls.mgetOrPut("`$`", Control(name: "`$`", module: "media", doc: "The sound's number as text.")).overloads.add Overload(params: @[Param(name: "a", typ: "SoundId", default: "", kind: kNone)], returns: "string", call: nil)
  controls.mgetOrPut("playSound", Control(name: "playSound", module: "media", doc: "Plays s (made by decodeWav, makeTone...) over whatever else plays, at volume (1 as recorded), again and again with loop (until stopSound). NoSound when it cannot be played.")).overloads.add Overload(params: @[Param(name: "s", typ: "Sound", default: "", kind: kNone), Param(name: "volume", typ: "float", default: "1.0", kind: kFloat), Param(name: "loop", typ: "bool", default: "false", kind: kBool)], returns: "SoundId", call: nil)
  controls.mgetOrPut("playSound", Control(name: "playSound", module: "media", doc: "Plays the sound file path: WAV everywhere; MP3, OGG, AAC, FLAC and others where the system plays them (see the table above). NoSound when the file is missing or cannot be played here.")).overloads.add Overload(params: @[Param(name: "path", typ: "string", default: "", kind: kStr), Param(name: "volume", typ: "float", default: "1.0", kind: kFloat), Param(name: "loop", typ: "bool", default: "false", kind: kBool)], returns: "SoundId", call: c436_playSound)
  controls.mgetOrPut("tone", Control(name: "tone", module: "media", doc: "Plays a tone of hz hertz for ms milliseconds.")).overloads.add Overload(params: @[Param(name: "hz", typ: "float", default: "", kind: kFloat), Param(name: "ms", typ: "int", default: "", kind: kInt), Param(name: "volume", typ: "float", default: "0.5", kind: kFloat), Param(name: "wave", typ: "Waveform", default: "wSine", kind: kEnum)], returns: "SoundId", call: c437_tone)
  controls.mgetOrPut("uiSound", Control(name: "uiSound", module: "media", doc: "A short sound for the moments apps have them: a click, a new message, something done, a warning, an error. Made here, no files.")).overloads.add Overload(params: @[Param(name: "kind", typ: "UiSound", default: "", kind: kEnum), Param(name: "volume", typ: "float", default: "1.0", kind: kFloat)], returns: "", call: c438_uiSound)
  controls.mgetOrPut("animation", Control(name: "animation", module: "media", doc: "Plays the frames of loadGif round and round, each for its delay; the first frame's size (or height with its proportions kept, or w). It wakes the app only when the next frame is due. paused holds the frame shown. Returns where it is.")).overloads.add Overload(params: @[Param(name: "frames", typ: "openArray[GifFrame]", default: "", kind: kNone), Param(name: "height", typ: "int", default: "0", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "paused", typ: "bool", default: "false", kind: kBool), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "Rect", call: nil)
  controls.mgetOrPut("videoPlayersOpen", Control(name: "videoPlayersOpen", module: "media", doc: "(0.99.33) How many videoView and audioView players hold the system's player open now: a video drawn, or paused and not let go of yet -- short of memory one not drawn is (for a memory log, a test).")).overloads.add Overload(params: @[], returns: "int", call: c440_videoPlayersOpen)
  controls.mgetOrPut("videoView", Control(name: "videoView", module: "media", doc: "A video in the window, with play / pause, a position bar and the time under it (controls); Space plays and pauses, Left / Right go back and on 5 seconds, Home to the start, when it has the focus; a click on the picture plays and pauses. path is a file or a web address (http, https; HLS where the system plays it). The system's own player plays it and the kit draws its pictures in the window (under ")).overloads.add Overload(params: @[Param(name: "path", typ: "string", default: "", kind: kStr), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "autoplay", typ: "bool", default: "false", kind: kBool), Param(name: "controls", typ: "bool", default: "true", kind: kBool), Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "audio", typ: "bool", default: "false", kind: kBool), Param(name: "speed", typ: "float", default: "1.0", kind: kFloat), Param(name: "title", typ: "string", default: "\"\"", kind: kStr), Param(name: "under", typ: "bool", default: "false", kind: kBool), Param(name: "headers", typ: "openArray[(string, string)]", default: "[]", kind: kNone)], returns: "VideoEvent", call: c441_videoView)
  controls.mgetOrPut("audioView", Control(name: "audioView", module: "media", doc: "A sound file or a web address to play: a panel with a note and its name, play / pause, a position bar and the time under it (MP3, AAC, OGG, FLAC, WAV... where the system plays them: Android, GStreamer on Linux, Media Foundation on Windows, AVFoundation on macOS and iOS, the browser; elsewhere it plays from the start with playSound, without the position). speed: as videoView's. It plays on when the")).overloads.add Overload(params: @[Param(name: "path", typ: "string", default: "", kind: kStr), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "autoplay", typ: "bool", default: "false", kind: kBool), Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "speed", typ: "float", default: "1.0", kind: kFloat), Param(name: "title", typ: "string", default: "\"\"", kind: kStr)], returns: "VideoEvent", call: c442_audioView)
  controls.mgetOrPut("seekVideo", Control(name: "seekVideo", module: "media", doc: "Sends the videoView or audioView with this key (or path) to ms milliseconds, in its next frame: where a podcast was left, the media keys' seek.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "ms", typ: "int", default: "", kind: kInt)], returns: "", call: c443_seekVideo)
  controls.mgetOrPut("playVideo", Control(name: "playVideo", module: "media", doc: "Plays (or with play false pauses) the videoView or audioView with this key, in its next frame: the media keys, a Play button of the app's own.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "play", typ: "bool", default: "true", kind: kBool)], returns: "", call: c444_playVideo)
  controls.mgetOrPut("videoFullScreen", Control(name: "videoFullScreen", module: "media", doc: "The videoView of key given the whole screen by the app (its videoView drawn as big as the window): on Android the phone turned on its side and the system's bars out of the way (they come back with a swipe from the edge); on false: the phone as it was. Elsewhere nothing more is needed than the video drawn as big as the window.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "on", typ: "bool", default: "", kind: kBool)], returns: "", call: c445_videoFullScreen)
  controls.mgetOrPut("preloadVideo", Control(name: "preloadVideo", module: "media", doc: "(0.99.4) path opened ahead and held, paused and unseen, so videoView(path, key = key) shows it at once -- the next episode while this one ends, the channel after this one. Where the kit draws the pictures (macOS, iOS, Windows, Linux); on Android retro_exoplayer's streamPreload does it. closeVideo(key) lets it go.")).overloads.add Overload(params: @[Param(name: "path", typ: "string", default: "", kind: kStr), Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "headers", typ: "openArray[(string, string)]", default: "[]", kind: kNone)], returns: "", call: c446_preloadVideo)
  controls.mgetOrPut("videoTracks", Control(name: "videoTracks", module: "media", doc: "(0.99.4) The sounds and the subtitles of what the videoView of key plays -- empty until it is ready, and where the system's player does not say (AVFoundation on macOS and iOS says; on Android retro_exoplayer's streamView does).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr)], returns: "seq[VideoTrack]", call: c447_videoTracks)
  controls.mgetOrPut("chooseVideoTrack", Control(name: "chooseVideoTrack", module: "media", doc: "(0.99.4) The sound or the subtitles t (videoTracks) played by the videoView of key.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "t", typ: "VideoTrack", default: "", kind: kNone)], returns: "", call: nil)
  controls.mgetOrPut("videoTextOff", Control(name: "videoTextOff", module: "media", doc: "(0.99.4) No subtitles for the videoView of key.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr)], returns: "", call: c449_videoTextOff)
  controls.mgetOrPut("videoCue", Control(name: "videoCue", module: "media", doc: "(0.99.4) The words of the subtitles chosen for the videoView of key, shown now (\"\" none; lines apart by a new line) -- for the app to draw on the picture where it likes.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr)], returns: "string", call: c450_videoCue)
  controls.mgetOrPut("audioPlayer", Control(name: "audioPlayer", module: "media", doc: "A sound file or a web address played with nothing drawn: an app that draws its own player (a music app's Now Playing, its bar) calls it every frame for what plays, and gets where it is (VideoEvent: playing, ended -- in the frame it ended --, the position, the length, why it cannot play). key names it: playVideo, seekVideo, closeVideo, setPlayerVolume, setPlayerEqualizer take it. A new path for the")).overloads.add Overload(params: @[Param(name: "path", typ: "string", default: "", kind: kStr), Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "autoplay", typ: "bool", default: "false", kind: kBool), Param(name: "speed", typ: "float", default: "1.0", kind: kFloat)], returns: "VideoEvent", call: c451_audioPlayer)
  controls.mgetOrPut("setPlayerVolume", Control(name: "setPlayerVolume", module: "media", doc: "The volume of the audioPlayer (or audioView) with this key: 1 as recorded, 0 silent (up to 4 louder where the system's player can: GStreamer; elsewhere at most 1) -- a fade, a song's ReplayGain. Kept for the next sound of the same key.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "volume", typ: "float", default: "", kind: kFloat)], returns: "", call: c452_setPlayerVolume)
  controls.mgetOrPut("playerEqualizer", Control(name: "playerEqualizer", module: "media", doc: "setPlayerEqualizer changes the sound here: Android (its own equalizer, the device's bands taken from the 10 asked for), Linux and the like with GStreamer's equalizer-10bands.")).overloads.add Overload(params: @[], returns: "bool", call: c453_playerEqualizer)
  controls.mgetOrPut("setPlayerEqualizer", Control(name: "setPlayerEqualizer", module: "media", doc: "The equalizer of the audioPlayer with this key: a gain for each of EqualizerBands (dB,-12 .. 12; 0 as recorded; none, or all 0: off). Kept for the next sound of the same `key`. Where there is none (playerEqualizer false) it changes nothing.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "gains", typ: "openArray[float]", default: "", kind: kFloats)], returns: "", call: c454_setPlayerEqualizer)
  controls.mgetOrPut("musicAccess", Control(name: "musicAccess", module: "media", doc: "The app may read the music on the device: always but in an Android app not let yet (Android 13 on: \"Music and audio\"; before: the storage) -- askMusicAccess.")).overloads.add Overload(params: @[], returns: "bool", call: c455_musicAccess)
  controls.mgetOrPut("askMusicAccess", Control(name: "askMusicAccess", module: "media", doc: "Asks Android to let the app read the music on the device (its question, once; in an Android app only -- elsewhere it may). musicAccess says when it was let.")).overloads.add Overload(params: @[], returns: "", call: c456_askMusicAccess)
  controls.mgetOrPut("musicFolders", Control(name: "musicFolders", module: "media", doc: "Where music is kept that exists here: the phone's Music, Download and Recordings (an Android app with musicAccess), the user's Music on a desktop (else the home folder).")).overloads.add Overload(params: @[], returns: "seq[string]", call: c457_musicFolders)
  controls.mgetOrPut("`[]`", Control(name: "`[]`", module: "qrcode", doc: "The module in column x, row y is dark (outside the code: light).")).overloads.add Overload(params: @[Param(name: "q", typ: "QrCode", default: "", kind: kNone), Param(name: "x", typ: "int", default: "", kind: kInt), Param(name: "y", typ: "int", default: "", kind: kInt)], returns: "bool", call: nil)
  controls.mgetOrPut("qrBitmap", Control(name: "qrBitmap", module: "qrcode", doc: "The code as a picture: scale pixels a module, border modules of quiet zone (light) around it (4 is what the standard asks).")).overloads.add Overload(params: @[Param(name: "q", typ: "QrCode", default: "", kind: kNone), Param(name: "scale", typ: "int", default: "4", kind: kInt), Param(name: "border", typ: "int", default: "4", kind: kInt), Param(name: "dark", typ: "Color", default: "color(0, 0, 0)", kind: kColor), Param(name: "light", typ: "Color", default: "color(255, 255, 255)", kind: kColor)], returns: "Bitmap", call: nil)
  controls.mgetOrPut("qrDecodeModules", Control(name: "qrDecodeModules", module: "qrcode", doc: "The text of a QR code's modules, size x size, row by row (true: dark) -- as qrRead reads them from a picture; ok false when they don't make a code (too damaged).")).overloads.add Overload(params: @[Param(name: "dark", typ: "openArray[bool]", default: "", kind: kNone), Param(name: "size", typ: "int", default: "", kind: kInt), Param(name: "mended", typ: "var int", default: "", kind: kVInt)], returns: "tuple[ok: bool, text: string, version: int, ecc: QrEcc]", call: nil)
  controls.mgetOrPut("qrRead", Control(name: "qrRead", module: "qrcode", doc: "The QR codes in the picture b -- a camera's, a screenshot, a scan -- read: what each says, where it is. Upright or turned any way, in perspective, a little damaged (as much as its level of error correction mends). At most most of them.")).overloads.add Overload(params: @[Param(name: "b", typ: "Bitmap", default: "", kind: kNone), Param(name: "most", typ: "int", default: "4", kind: kInt)], returns: "seq[QrRead]", call: nil)
  controls.mgetOrPut("circle", Control(name: "circle", module: "canvas2d", doc: "A closed circle about cx, cy (Qt Canvas Painter's: an arc of 2 pi). 0.87.")).overloads.add Overload(params: @[Param(name: "p", typ: "Path2D", default: "", kind: kNone), Param(name: "cx", typ: "float", default: "", kind: kFloat), Param(name: "cy", typ: "float", default: "", kind: kFloat), Param(name: "r", typ: "float", default: "", kind: kFloat)], returns: "", call: nil)
  controls.mgetOrPut("ellipseRect", Control(name: "ellipseRect", module: "canvas2d", doc: "A closed ellipse filling the rectangle x, y, w x h (as Qt Quick's Canvas takes an ellipse; ellipse takes its middle and radii). 0.87.")).overloads.add Overload(params: @[Param(name: "p", typ: "Path2D", default: "", kind: kNone), Param(name: "x", typ: "float", default: "", kind: kFloat), Param(name: "y", typ: "float", default: "", kind: kFloat), Param(name: "w", typ: "float", default: "", kind: kFloat), Param(name: "h", typ: "float", default: "", kind: kFloat)], returns: "", call: nil)
  controls.mgetOrPut("addSvgPath", Control(name: "addSvgPath", module: "canvas2d", doc: "The path of SVG path data d added (\"M10 10 h 80 v 80 h -80 Z\": the letters M L H V C S Q T A Z, small for relative), as the browser's new Path2D(d) reads it; what it can't read from there on is left out. 0.87.")).overloads.add Overload(params: @[Param(name: "p", typ: "Path2D", default: "", kind: kNone), Param(name: "d", typ: "string", default: "", kind: kStr)], returns: "", call: nil)
  controls.mgetOrPut("newCanvas2D", Control(name: "newCanvas2D", module: "canvas2d", doc: "A canvas of w x h (logical pixels) without a window: draw on it, then take toBitmap, getImageData or savePng. pixelRatio: backing pixels per logical pixel (2 for a sharper picture). Sizes are capped at 8192 pixels a side.")).overloads.add Overload(params: @[Param(name: "w", typ: "int", default: "", kind: kInt), Param(name: "h", typ: "int", default: "", kind: kInt), Param(name: "pixelRatio", typ: "float", default: "1.0", kind: kFloat)], returns: "Canvas2D", call: c465_newCanvas2D)
  controls.mgetOrPut("createBoxGradient", Control(name: "createBoxGradient", module: "canvas2d", doc: "A gradient about a rectangle rounded radius: its offset 0 inside, 1 outside, the colors between them over feather across the edge -- a soft glow, a panel's inner light, a shadow (Qt Canvas Painter's and NanoVG's box gradient). 0.87.")).overloads.add Overload(params: @[Param(name: "c", typ: "Canvas2D", default: "", kind: kNone), Param(name: "x", typ: "float", default: "", kind: kFloat), Param(name: "y", typ: "float", default: "", kind: kFloat), Param(name: "w", typ: "float", default: "", kind: kFloat), Param(name: "h", typ: "float", default: "", kind: kFloat), Param(name: "radius", typ: "float", default: "", kind: kFloat), Param(name: "feather", typ: "float", default: "", kind: kFloat)], returns: "CanvasGradient", call: nil)
  controls.mgetOrPut("circle", Control(name: "circle", module: "canvas2d", doc: "A closed circle about cx, cy in the path (Qt Canvas Painter's). 0.87.")).overloads.add Overload(params: @[Param(name: "c", typ: "Canvas2D", default: "", kind: kNone), Param(name: "cx", typ: "float", default: "", kind: kFloat), Param(name: "cy", typ: "float", default: "", kind: kFloat), Param(name: "r", typ: "float", default: "", kind: kFloat)], returns: "", call: nil)
  controls.mgetOrPut("ellipseRect", Control(name: "ellipseRect", module: "canvas2d", doc: "A closed ellipse filling the rectangle x, y, w x h in the path (Qt Quick's Canvas's ellipse; ellipse takes a middle and radii). 0.87.")).overloads.add Overload(params: @[Param(name: "c", typ: "Canvas2D", default: "", kind: kNone), Param(name: "x", typ: "float", default: "", kind: kFloat), Param(name: "y", typ: "float", default: "", kind: kFloat), Param(name: "w", typ: "float", default: "", kind: kFloat), Param(name: "h", typ: "float", default: "", kind: kFloat)], returns: "", call: nil)
  controls.mgetOrPut("drawBoxShadow", Control(name: "drawBoxShadow", module: "canvas2d", doc: "The soft shadow of a rectangle rounded radius, blur wide, grown by spread and moved by offsetX, offsetY -- drawn at once as a box gradient, no pixels blurred (Qt Canvas Painter's drawBoxShadow, CSS's box-shadow): a card's, a button's, under its own fill. 0.87.")).overloads.add Overload(params: @[Param(name: "c", typ: "Canvas2D", default: "", kind: kNone), Param(name: "x", typ: "float", default: "", kind: kFloat), Param(name: "y", typ: "float", default: "", kind: kFloat), Param(name: "w", typ: "float", default: "", kind: kFloat), Param(name: "h", typ: "float", default: "", kind: kFloat), Param(name: "radius", typ: "float", default: "", kind: kFloat), Param(name: "blur", typ: "float", default: "", kind: kFloat), Param(name: "color", typ: "string", default: "", kind: kStr), Param(name: "spread", typ: "float", default: "0.0", kind: kFloat), Param(name: "offsetX", typ: "float", default: "0.0", kind: kFloat), Param(name: "offsetY", typ: "float", default: "0.0", kind: kFloat)], returns: "", call: nil)
  controls.mgetOrPut("layerCanvas", Control(name: "layerCanvas", module: "canvas2d", doc: "(layer's canvas for key: as big as c, cleared and fresh when version changed)")).overloads.add Overload(params: @[Param(name: "c", typ: "Canvas2D", default: "", kind: kNone), Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "version", typ: "int", default: "", kind: kInt)], returns: "tuple[layer: Canvas2D, fresh: bool]", call: nil)
  controls.mgetOrPut("putLayer", Control(name: "putLayer", module: "canvas2d", doc: "(layer's picture put on c one to one; made from its canvas when fresh)")).overloads.add Overload(params: @[Param(name: "c", typ: "Canvas2D", default: "", kind: kNone), Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "fresh", typ: "bool", default: "", kind: kBool)], returns: "", call: nil)
  controls.mgetOrPut("newReport", Control(name: "newReport", module: "report", doc: "An empty document with 2 cm margins and 10 pt text.")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "\"\"", kind: kStr), Param(name: "author", typ: "string", default: "\"\"", kind: kStr), Param(name: "page", typ: "", default: "A4", kind: kNone)], returns: "Report", call: c472_newReport)
  controls.mgetOrPut("header", Control(name: "header", module: "report", doc: "The text at the top of every page, at the left, middle and right. {page}, {pages}, {title} and {date} are filled in.")).overloads.add Overload(params: @[Param(name: "r", typ: "Report", default: "", kind: kNone), Param(name: "left", typ: "string", default: "\"\"", kind: kStr), Param(name: "center", typ: "string", default: "\"\"", kind: kStr), Param(name: "right", typ: "string", default: "\"\"", kind: kStr)], returns: "", call: nil)
  controls.mgetOrPut("footer", Control(name: "footer", module: "report", doc: "The text at the bottom of every page (see header): doc.footer(\"\", \"Page {page} of {pages}\", \"\").")).overloads.add Overload(params: @[Param(name: "r", typ: "Report", default: "", kind: kNone), Param(name: "left", typ: "string", default: "\"\"", kind: kStr), Param(name: "center", typ: "string", default: "\"\"", kind: kStr), Param(name: "right", typ: "string", default: "\"\"", kind: kStr)], returns: "", call: nil)
  controls.mgetOrPut("newTable", Control(name: "newTable", module: "report", doc: "A table with a header row of headers (repeated on every page; none when empty). widths: > 0 points, < 0 shares ([-3.0, -1, -1]: the first column three times as wide), aligns per column.")).overloads.add Overload(params: @[Param(name: "headers", typ: "openArray[string]", default: "[]", kind: kStrs), Param(name: "widths", typ: "openArray[float]", default: "[]", kind: kFloats), Param(name: "aligns", typ: "openArray[Align]", default: "[]", kind: kNone), Param(name: "grid", typ: "bool", default: "false", kind: kBool), Param(name: "zebra", typ: "bool", default: "true", kind: kBool)], returns: "ReportTable", call: c475_newTable)
  controls.mgetOrPut("addRow", Control(name: "addRow", module: "report", doc: "A row of plain cells.")).overloads.add Overload(params: @[Param(name: "t", typ: "var ReportTable", default: "", kind: kNone), Param(name: "cells", typ: "openArray[string]", default: "", kind: kStrs)], returns: "", call: nil)
  controls.mgetOrPut("addRow", Control(name: "addRow", module: "report", doc: "A row of cells made with cell.")).overloads.add Overload(params: @[Param(name: "t", typ: "var ReportTable", default: "", kind: kNone), Param(name: "cells", typ: "openArray[Cell]", default: "", kind: kNone)], returns: "", call: nil)
  controls.mgetOrPut("addTotals", Control(name: "addTotals", module: "report", doc: "A totals row: bold, with a line above it.")).overloads.add Overload(params: @[Param(name: "t", typ: "var ReportTable", default: "", kind: kNone), Param(name: "cells", typ: "openArray[string]", default: "", kind: kStrs)], returns: "", call: nil)
  controls.mgetOrPut("savePdf", Control(name: "savePdf", module: "report", doc: "Writes the document as a PDF file -- first to a temporary file next to it, then moved into place, so a reader never sees half a file. Raises IOError (or OSError) when it cannot.")).overloads.add Overload(params: @[Param(name: "r", typ: "Report", default: "", kind: kNone), Param(name: "path", typ: "string", default: "", kind: kStr)], returns: "", call: nil)
  controls.mgetOrPut("savePng", Control(name: "savePng", module: "report", doc: "Writes page index (from 0) as a PNG picture at dpi.")).overloads.add Overload(params: @[Param(name: "r", typ: "Report", default: "", kind: kNone), Param(name: "index", typ: "int", default: "", kind: kInt), Param(name: "path", typ: "string", default: "", kind: kStr), Param(name: "dpi", typ: "float", default: "150.0", kind: kFloat)], returns: "bool", call: nil)
  controls.mgetOrPut("printPdf", Control(name: "printPdf", module: "report", doc: "Sends the PDF file path to a printer, and says what happened (or why it could not) in message:Linux, the BSDs, macOS: through CUPS (lp) to printer, or the default one; it fails cleanly when no printer is set up. Windows: to the app that prints PDF files (the \"print\" verb), so a PDF reader must be installed (Acrobat Reader, SumatraPDF, Foxit...). Android: the system's print dialog (its printers, Sa")).overloads.add Overload(params: @[Param(name: "path", typ: "string", default: "", kind: kStr), Param(name: "jobName", typ: "string", default: "\"\"", kind: kStr), Param(name: "printer", typ: "string", default: "\"\"", kind: kStr), Param(name: "pages", typ: "int", default: "0", kind: kInt)], returns: "tuple[ok: bool, message: string]", call: c481_printPdf)
  controls.mgetOrPut("printReport", Control(name: "printReport", module: "report", doc: "Prints the document (see printPdf for each system): it is written as a PDF file in a temporary folder first.")).overloads.add Overload(params: @[Param(name: "r", typ: "Report", default: "", kind: kNone), Param(name: "jobName", typ: "string", default: "\"\"", kind: kStr), Param(name: "printer", typ: "string", default: "\"\"", kind: kStr)], returns: "tuple[ok: bool, message: string]", call: nil)
  controls.mgetOrPut("reportFromHtml", Control(name: "reportFromHtml", module: "report", doc: "A document from HTML -- typically a filled-in template (reportFromHtml(renderTemplate(tpl, data))). It reads:h1-h4 (titles), p, div, br, hr, pre, blockquote, ul / ol / li b / strong, i / em, u, code / tt / kbd, small, a href (links), span and font with style=\"color: #c00; font-weight: bold; font-style: italic; font-size: 14px\" table (border=\"1\": lines around every cell), thead / tbody / tfoot (tot")).overloads.add Overload(params: @[Param(name: "html", typ: "string", default: "", kind: kStr), Param(name: "baseDir", typ: "string", default: "\"\"", kind: kStr), Param(name: "title", typ: "string", default: "\"\"", kind: kStr)], returns: "Report", call: c483_reportFromHtml)
  controls.mgetOrPut("reportView", Control(name: "reportView", module: "report", doc: "The pages of r on a gray desk, one under the other, with page buttons and a zoom list above them (fit the width, the whole page, 50% to 200%; 100% is the paper's real size on a 96 dpi screen). The wheel and the standard scroll bars move through the pages (Shift + the wheel sideways, Ctrl + the wheel zooms); a finger or a mouse drag moves them; with the keyboard focus: arrows, Page Up / Page Down, ")).overloads.add Overload(params: @[Param(name: "r", typ: "Report", default: "", kind: kNone), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "ReportViewEvent", call: nil)
  controls.mgetOrPut("reportViewPage", Control(name: "reportViewPage", module: "report", doc: "The page the reportView with key shows (from 0).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "int", call: c485_reportViewPage)
  controls.mgetOrPut("pdfPreview", Control(name: "pdfPreview", module: "pdfview", doc: "The first page of a PDF (or an .ai) drawn to fit maxW x maxH; nil when it is not one.")).overloads.add Overload(params: @[Param(name: "path", typ: "string", default: "", kind: kStr), Param(name: "maxW", typ: "int", default: "512", kind: kInt), Param(name: "maxH", typ: "int", default: "512", kind: kInt)], returns: "Bitmap", call: c486_pdfPreview)
  controls.mgetOrPut("openPdfView", Control(name: "openPdfView", module: "pdfview", doc: "Opens the PDF path to read (its pages are drawn when shown). Raises PdfError when it is not one or is damaged past reading, IOError when it cannot be read.")).overloads.add Overload(params: @[Param(name: "path", typ: "string", default: "", kind: kStr)], returns: "PdfView", call: c487_openPdfView)
  controls.mgetOrPut("pdfView", Control(name: "pdfView", module: "pdfview", doc: "The pages of v one under another on a gray ground, each drawn at the size it is shown (while it is being drawn, the one drawn before, or a blank page). The wheel and the scroll bars (a finger) move along; Ctrl + the wheel zooms; a double click (a double tap) goes between as wide as the view and twice that. With the focus: Page Up / Down, Space, Home, End, the arrows, + / - / 0 (as wide as the view")).overloads.add Overload(params: @[Param(name: "v", typ: "PdfView", default: "", kind: kNone), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt)], returns: "PdfViewEvent", call: nil)
  controls.mgetOrPut("osmTiles", Control(name: "osmTiles", module: "tilemap", doc: "OpenStreetMap's own map (its servers are for light use; your app's name goes with each request: tileAgent).")).overloads.add Overload(params: @[], returns: "TileSource", call: c489_osmTiles)
  controls.mgetOrPut("openTopoMap", Control(name: "openTopoMap", module: "tilemap", doc: "OpenTopoMap: heights, contour lines, paths (to zoom 17).")).overloads.add Overload(params: @[], returns: "TileSource", call: c490_openTopoMap)
  controls.mgetOrPut("cartoTiles", Control(name: "cartoTiles", module: "tilemap", doc: "CARTO's basemaps: \"light_all\" (Positron), \"dark_all\" (Dark Matter), \"rastertiles/voyager\" (Voyager); their _nolabels and _only_labels.")).overloads.add Overload(params: @[Param(name: "style", typ: "string", default: "\"light_all\"", kind: kStr)], returns: "TileSource", call: c491_cartoTiles)
  controls.mgetOrPut("googleTiles", Control(name: "googleTiles", module: "tilemap", doc: "Google's Map Tiles API (2D tiles): mapType \"roadmap\", \"satellite\" or \"terrain\"; a key with the Map Tiles API enabled.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "mapType", typ: "string", default: "\"roadmap\"", kind: kStr), Param(name: "language", typ: "string", default: "\"en-US\"", kind: kStr), Param(name: "region", typ: "string", default: "\"US\"", kind: kStr)], returns: "TileSource", call: c492_googleTiles)
  controls.mgetOrPut("azureTiles", Control(name: "azureTiles", module: "tilemap", doc: "Azure Maps (Render, Get Map Tile): \"microsoft.base.road\", \"microsoft.base.darkgrey\", \"microsoft.imagery\", \"microsoft.base.hybrid.road\"...")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "tileset", typ: "string", default: "\"microsoft.base.road\"", kind: kStr), Param(name: "language", typ: "string", default: "\"\"", kind: kStr)], returns: "TileSource", call: c493_azureTiles)
  controls.mgetOrPut("mapboxTiles", Control(name: "mapboxTiles", module: "tilemap", doc: "Mapbox's styles as pictures: \"mapbox/streets-v12\", \"mapbox/outdoors-v12\", \"mapbox/light-v11\", \"mapbox/dark-v11\", \"mapbox/satellite-streets-v12\" or a style of your own (\"you/abc123\").")).overloads.add Overload(params: @[Param(name: "token", typ: "string", default: "", kind: kStr), Param(name: "style", typ: "string", default: "\"mapbox/streets-v12\"", kind: kStr)], returns: "TileSource", call: c494_mapboxTiles)
  controls.mgetOrPut("mapboxVector", Control(name: "mapboxVector", module: "tilemap", doc: "Mapbox Streets v8 as vector tiles, drawn by the kit in style.")).overloads.add Overload(params: @[Param(name: "token", typ: "string", default: "", kind: kStr), Param(name: "style", typ: "", default: "classicStyle()", kind: kNone)], returns: "TileSource", call: c495_mapboxVector)
  controls.mgetOrPut("hereTiles", Control(name: "hereTiles", module: "tilemap", doc: "HERE's Raster Tile API: \"explore.day\", \"explore.night\", \"lite.day\", \"satellite.day\", \"explore.satellite.day\", \"logistics.day\"...")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "style", typ: "string", default: "\"explore.day\"", kind: kStr)], returns: "TileSource", call: c496_hereTiles)
  controls.mgetOrPut("mapTilerTiles", Control(name: "mapTilerTiles", module: "tilemap", doc: "MapTiler's maps as pictures: \"streets-v2\", \"outdoor-v2\", \"basic-v2\", \"bright-v2\", \"satellite\", \"topo-v2\", \"dataviz\"...")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "map", typ: "string", default: "\"streets-v2\"", kind: kStr)], returns: "TileSource", call: c497_mapTilerTiles)
  controls.mgetOrPut("mapTilerVector", Control(name: "mapTilerVector", module: "tilemap", doc: "MapTiler's vector tiles (OpenMapTiles), drawn by the kit in style.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "style", typ: "", default: "classicStyle()", kind: kNone)], returns: "TileSource", call: c498_mapTilerVector)
  controls.mgetOrPut("protomapsVector", Control(name: "protomapsVector", module: "tilemap", doc: "Protomaps' basemap (its API; or a .pmtiles file of it: pmtilesSource).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "style", typ: "", default: "classicStyle()", kind: kNone)], returns: "TileSource", call: c499_protomapsVector)
  controls.mgetOrPut("esriTiles", Control(name: "esriTiles", module: "tilemap", doc: "Esri's (ArcGIS) basemaps: \"World_Street_Map\", \"World_Imagery\", \"World_Topo_Map\", \"World_Terrain_Base\"...; with a token of your ArcGIS account, through its basemap service.")).overloads.add Overload(params: @[Param(name: "service", typ: "string", default: "\"World_Street_Map\"", kind: kStr), Param(name: "token", typ: "string", default: "\"\"", kind: kStr)], returns: "TileSource", call: c500_esriTiles)
  controls.mgetOrPut("tomTomTiles", Control(name: "tomTomTiles", module: "tilemap", doc: "TomTom's Map Display API: layer \"basic\", \"hybrid\" or \"labels\", style \"main\" or \"night\".")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "layer", typ: "string", default: "\"basic\"", kind: kStr), Param(name: "style", typ: "string", default: "\"main\"", kind: kStr)], returns: "TileSource", call: c501_tomTomTiles)
  controls.mgetOrPut("stadiaTiles", Control(name: "stadiaTiles", module: "tilemap", doc: "Stadia Maps: \"alidade_smooth\", \"alidade_smooth_dark\", \"outdoors\", \"osm_bright\", \"stamen_toner\", \"stamen_terrain\" (a key, or your app's web address registered with them).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "style", typ: "string", default: "\"alidade_smooth\"", kind: kStr)], returns: "TileSource", call: c502_stadiaTiles)
  controls.mgetOrPut("amapTiles", Control(name: "amapTiles", module: "tilemap", doc: "AMap (Gaode) of China: its streets, or satellite pictures; GCJ-02.")).overloads.add Overload(params: @[Param(name: "satellite", typ: "bool", default: "false", kind: kBool), Param(name: "language", typ: "string", default: "\"zh_cn\"", kind: kStr)], returns: "TileSource", call: c503_amapTiles)
  controls.mgetOrPut("tencentTiles", Control(name: "tencentTiles", module: "tilemap", doc: "Tencent's map of China; GCJ-02.")).overloads.add Overload(params: @[], returns: "TileSource", call: c504_tencentTiles)
  controls.mgetOrPut("tiandituTiles", Control(name: "tiandituTiles", module: "tilemap", doc: "Tianditu, China's national map (CGCS2000, as GPS): layer \"vec\" (streets), \"img\" (satellite), \"ter\" (terrain); their names over them are the \"cva\", \"cia\", \"cta\" layers.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "layer", typ: "string", default: "\"vec\"", kind: kStr)], returns: "TileSource", call: c505_tiandituTiles)
  controls.mgetOrPut("pmtilesSource", Control(name: "pmtilesSource", module: "tilemap", doc: "A PMTiles archive (a file, or its web address: read in pieces), raster or vector as it holds.")).overloads.add Overload(params: @[Param(name: "path", typ: "string", default: "", kind: kStr), Param(name: "style", typ: "", default: "classicStyle()", kind: kNone), Param(name: "attribution", typ: "string", default: "\"© OpenStreetMap contributors\"", kind: kStr)], returns: "TileSource", call: c506_pmtilesSource)
  controls.mgetOrPut("mbtilesSource", Control(name: "mbtilesSource", module: "tilemap", doc: "An MBTiles file, raster or vector as it holds.")).overloads.add Overload(params: @[Param(name: "path", typ: "string", default: "", kind: kStr), Param(name: "style", typ: "", default: "classicStyle()", kind: kNone), Param(name: "attribution", typ: "string", default: "\"© OpenStreetMap contributors\"", kind: kStr)], returns: "TileSource", call: c507_mbtilesSource)
  controls.mgetOrPut("folderSource", Control(name: "folderSource", module: "tilemap", doc: "Tiles in folders of your own: dir/z/x/y.ext (what a tile tool writes; \"pbf\" for vector tiles).")).overloads.add Overload(params: @[Param(name: "dir", typ: "string", default: "", kind: kStr), Param(name: "ext", typ: "string", default: "\"png\"", kind: kStr), Param(name: "maxZoom", typ: "int", default: "18", kind: kInt), Param(name: "attribution", typ: "string", default: "\"\"", kind: kStr)], returns: "TileSource", call: c508_folderSource)
  controls.mgetOrPut("tileJsonSource", Control(name: "tileJsonSource", module: "tilemap", doc: "A TileJSON's tiles (OpenFreeMap: \"https://tiles.openfreemap.org/planet\"; a tile server's). Waits for it.")).overloads.add Overload(params: @[Param(name: "url", typ: "string", default: "", kind: kStr), Param(name: "style", typ: "", default: "classicStyle()", kind: kNone)], returns: "TileSource", call: c509_tileJsonSource)
  controls.mgetOrPut("mapKitPage", Control(name: "mapKitPage", module: "tilemap", doc: "A page with Apple's map (MapKit JS) for webView: token a MapKit JS token of your Apple developer account; the map around lat, lon, zoomMeters across.")).overloads.add Overload(params: @[Param(name: "token", typ: "string", default: "", kind: kStr), Param(name: "lat", typ: "float", default: "", kind: kFloat), Param(name: "lon", typ: "float", default: "", kind: kFloat), Param(name: "zoomMeters", typ: "float", default: "5000.0", kind: kFloat)], returns: "string", call: c510_mapKitPage)
  controls.mgetOrPut("googleMapsPage", Control(name: "googleMapsPage", module: "tilemap", doc: "A page with Google's own JavaScript map for webView (a key with the Maps JavaScript API enabled).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "lat", typ: "float", default: "", kind: kFloat), Param(name: "lon", typ: "float", default: "", kind: kFloat), Param(name: "zoom", typ: "int", default: "12", kind: kInt)], returns: "string", call: c511_googleMapsPage)
  controls.mgetOrPut("quadkey", Control(name: "quadkey", module: "tilemap", doc: "A tile's quadkey (Bing's and Azure's numbering).")).overloads.add Overload(params: @[Param(name: "z", typ: "int", default: "", kind: kInt), Param(name: "x", typ: "int", default: "", kind: kInt), Param(name: "y", typ: "int", default: "", kind: kInt)], returns: "string", call: c512_quadkey)
  controls.mgetOrPut("tileUrl", Control(name: "tileUrl", module: "tilemap", doc: "The address of tile z/x/y of s (dense: the one with twice the pixels).")).overloads.add Overload(params: @[Param(name: "s", typ: "TileSource", default: "", kind: kNone), Param(name: "z", typ: "int", default: "", kind: kInt), Param(name: "x", typ: "int", default: "", kind: kInt), Param(name: "y", typ: "int", default: "", kind: kInt), Param(name: "dense", typ: "bool", default: "false", kind: kBool)], returns: "string", call: nil)
  controls.mgetOrPut("loadingTiles", Control(name: "loadingTiles", module: "tilemap", doc: "Tiles asked for and not yet come.")).overloads.add Overload(params: @[], returns: "int", call: c514_loadingTiles)
  controls.mgetOrPut("clearTileCache", Control(name: "clearTileCache", module: "tilemap", doc: "Forgets the tiles kept in memory (and on the disk with disk).")).overloads.add Overload(params: @[Param(name: "disk", typ: "bool", default: "false", kind: kBool)], returns: "", call: c515_clearTileCache)
  controls.mgetOrPut("fitBounds", Control(name: "fitBounds", module: "tilemap", doc: "Shows the area from south, west to north, east (degrees) as large as the map shows it (done when it is next drawn).")).overloads.add Overload(params: @[Param(name: "m", typ: "var TileMapState", default: "", kind: kNone), Param(name: "south", typ: "float", default: "", kind: kFloat), Param(name: "west", typ: "float", default: "", kind: kFloat), Param(name: "north", typ: "float", default: "", kind: kFloat), Param(name: "east", typ: "float", default: "", kind: kFloat)], returns: "", call: nil)
  controls.mgetOrPut("fitPoints", Control(name: "fitPoints", module: "tilemap", doc: "Shows all of points (a route, the markers).")).overloads.add Overload(params: @[Param(name: "m", typ: "var TileMapState", default: "", kind: kNone), Param(name: "points", typ: "openArray[LatLon]", default: "", kind: kNone)], returns: "", call: nil)
  controls.mgetOrPut("centerOn", Control(name: "centerOn", module: "tilemap", doc: "Moves the view to lat, lon (and zoom when given).")).overloads.add Overload(params: @[Param(name: "m", typ: "var TileMapState", default: "", kind: kNone), Param(name: "lat", typ: "float", default: "", kind: kFloat), Param(name: "lon", typ: "float", default: "", kind: kFloat), Param(name: "zoom", typ: "float", default: "-1.0", kind: kFloat)], returns: "", call: nil)
  controls.mgetOrPut("metersPerPixel", Control(name: "metersPerPixel", module: "tilemap", doc: "How many meters a design pixel covers at the middle of the view.")).overloads.add Overload(params: @[Param(name: "m", typ: "TileMapState", default: "", kind: kNone)], returns: "float", call: nil)
  controls.mgetOrPut("tileMap", Control(name: "tileMap", module: "tilemap", doc: "The map of src, height pixels high (-1: the room left), as wide as the space it is in; overlays drawn over it (labels, sea marks, rain), shapes and markers over them. Drag to move it; the wheel, a double click, two fingers, + / - (with the focus) or its buttons zoom; arrows move it. clicked reports a click or a tap and where.")).overloads.add Overload(params: @[Param(name: "m", typ: "var TileMapState", default: "", kind: kNone), Param(name: "src", typ: "TileSource", default: "", kind: kNone), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "markers", typ: "openArray[MapMarker]", default: "[]", kind: kNone), Param(name: "shapes", typ: "openArray[MapShape]", default: "[]", kind: kNone), Param(name: "overlays", typ: "openArray[TileSource]", default: "[]", kind: kNone), Param(name: "showScale", typ: "bool", default: "true", kind: kBool), Param(name: "showZoom", typ: "bool", default: "true", kind: kBool), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "TileMapEvent", call: nil)
  controls.mgetOrPut("mapPointOf", Control(name: "mapPointOf", module: "tilemap", doc: "Where p is drawn in the last tileMap of m (logical pixels).")).overloads.add Overload(params: @[Param(name: "m", typ: "TileMapState", default: "", kind: kNone), Param(name: "src", typ: "TileSource", default: "", kind: kNone), Param(name: "p", typ: "LatLon", default: "", kind: kNone)], returns: "tuple[x, y: int]", call: nil)
  controls.mgetOrPut("tilesIn", Control(name: "tilesIn", module: "tilemap", doc: "How many tiles an area has from minZoom to maxZoom.")).overloads.add Overload(params: @[Param(name: "south", typ: "float", default: "", kind: kFloat), Param(name: "west", typ: "float", default: "", kind: kFloat), Param(name: "north", typ: "float", default: "", kind: kFloat), Param(name: "east", typ: "float", default: "", kind: kFloat), Param(name: "minZoom", typ: "int", default: "", kind: kInt), Param(name: "maxZoom", typ: "int", default: "", kind: kInt)], returns: "int", call: c522_tilesIn)
  controls.mgetOrPut("keepArea", Control(name: "keepArea", module: "tilemap", doc: "Fetches an area's tiles into the disk cache, for a map that works without the network (a car, a kiosk); \"\" when it was asked, else why not. OpenStreetMap's own servers do not allow it (their rule): take a service that does, or a .pmtiles file of the area.")).overloads.add Overload(params: @[Param(name: "src", typ: "TileSource", default: "", kind: kNone), Param(name: "south", typ: "float", default: "", kind: kFloat), Param(name: "west", typ: "float", default: "", kind: kFloat), Param(name: "north", typ: "float", default: "", kind: kFloat), Param(name: "east", typ: "float", default: "", kind: kFloat), Param(name: "minZoom", typ: "int", default: "", kind: kInt), Param(name: "maxZoom", typ: "int", default: "", kind: kInt)], returns: "string", call: nil)
  controls.mgetOrPut("routeShape", Control(name: "routeShape", module: "tilemap", doc: "A route found by geo.route as a line on the map.")).overloads.add Overload(params: @[Param(name: "r", typ: "Route", default: "", kind: kNone), Param(name: "color", typ: "Color", default: "Color()", kind: kColor), Param(name: "width", typ: "float", default: "5.0", kind: kFloat), Param(name: "label", typ: "string", default: "\"\"", kind: kStr)], returns: "MapShape", call: nil)
  controls.mgetOrPut("geoJsonShapes", Control(name: "geoJsonShapes", module: "tilemap", doc: "The lines and areas of a GeoJSON text as shapes, its points as markers.")).overloads.add Overload(params: @[Param(name: "text", typ: "string", default: "", kind: kStr), Param(name: "color", typ: "Color", default: "Color()", kind: kColor), Param(name: "fill", typ: "Color", default: "Color()", kind: kColor)], returns: "tuple[shapes: seq[MapShape], markers: seq[MapMarker]]", call: c525_geoJsonShapes)
  controls.mgetOrPut("cameras", Control(name: "cameras", module: "capture", doc: "The cameras the system has.")).overloads.add Overload(params: @[], returns: "seq[CameraInfo]", call: c526_cameras)
  controls.mgetOrPut("cameraView", Control(name: "cameraView", module: "capture", doc: "The camera's live picture, as large as fits, height pixels high (-1: the room left). camera: one of cameras() (\"\"): the first, or one that looks facing). mirror: shown as in a mirror (a front camera). The camera is on while the view is drawn, and off once it is not. touch: two fingers zoom, a tap focuses there (where the camera can: cameraCaps).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "camera", typ: "string", default: "\"\"", kind: kStr), Param(name: "facing", typ: "CameraFacing", default: "cfAny", kind: kEnum), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "mirror", typ: "bool", default: "false", kind: kBool), Param(name: "touch", typ: "bool", default: "true", kind: kBool)], returns: "CameraEvent", call: c527_cameraView)
  controls.mgetOrPut("cameraPhoto", Control(name: "cameraPhoto", module: "capture", doc: "Saves a photo to path: on a phone (Android) a JPEG at the sensor's whole size, with the flash and the zoom set; elsewhere the camera's next picture (JPEG; PNG by its extension). CameraEvent.photo says when it is there.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "path", typ: "string", default: "", kind: kStr)], returns: "", call: c528_cameraPhoto)
  controls.mgetOrPut("cameraCaps", Control(name: "cameraCaps", module: "capture", doc: "What the camera of the view key lets the app set (all 0 until it is open, and where nothing can be).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "CameraCaps", call: c529_cameraCaps)
  controls.mgetOrPut("cameraZoom", Control(name: "cameraZoom", module: "capture", doc: "Zooms the camera: 1 none, 2 twice as near; under 1 a wider lens where the phone has one (kept in cameraCaps' range).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "zoom", typ: "float", default: "", kind: kFloat)], returns: "", call: c530_cameraZoom)
  controls.mgetOrPut("cameraFlash", Control(name: "cameraFlash", module: "capture", doc: "The flash, for the photos (cflTorch: on now, as a torch).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "flash", typ: "CameraFlash", default: "", kind: kEnum)], returns: "", call: c531_cameraFlash)
  controls.mgetOrPut("cameraFocus", Control(name: "cameraFocus", module: "capture", doc: "Focuses (and measures the light) at x, y in the picture (0..1 of cameraFrame's width and height); a negative x: by itself again. (A tap on the view does it.)")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "x", typ: "float", default: "", kind: kFloat), Param(name: "y", typ: "float", default: "", kind: kFloat)], returns: "", call: c532_cameraFocus)
  controls.mgetOrPut("cameraExposure", Control(name: "cameraExposure", module: "capture", doc: "Brighter (more than 0) or darker, in EV (cameraCaps' range).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "ev", typ: "float", default: "", kind: kFloat)], returns: "", call: c533_cameraExposure)
  controls.mgetOrPut("cameraFrame", Control(name: "cameraFrame", module: "capture", doc: "The camera's latest picture (nil: none yet), to read it: a barcode, a face. Not to be changed.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "Bitmap", call: c534_cameraFrame)
  controls.mgetOrPut("cameraRecord", Control(name: "cameraRecord", module: "capture", doc: "Records the camera into the video path (MP4, H.264, 30 pictures a second, by retroui/media's writer) until cameraStop; false when the camera shows nothing yet or no writer is there.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "path", typ: "string", default: "", kind: kStr)], returns: "bool", call: c535_cameraRecord)
  controls.mgetOrPut("cameraStop", Control(name: "cameraStop", module: "capture", doc: "Ends the recording cameraRecord started; CameraEvent.saved says when the video is written.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "", call: c536_cameraStop)
  controls.mgetOrPut("cameraClose", Control(name: "cameraClose", module: "capture", doc: "Lets the camera go now (it goes by itself once its view is not drawn).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "", call: c537_cameraClose)
  controls.mgetOrPut("recordSound", Control(name: "recordSound", module: "capture", doc: "Records the microphone into path until stopRecordingSound: a WAV file (16-bit, 44.1 kHz, mono) on Linux and Windows; on Android, iOS and macOS the system's recorder writes it (AAC in an .m4a by its extension, else WAV). False when there is no microphone (or the user said no).")).overloads.add Overload(params: @[Param(name: "path", typ: "string", default: "", kind: kStr)], returns: "bool", call: c538_recordSound)
  controls.mgetOrPut("stopRecordingSound", Control(name: "stopRecordingSound", module: "capture", doc: "Ends the recording recordSound started and writes it; how long it is in milliseconds (0: not known, -1: it could not be written).")).overloads.add Overload(params: @[], returns: "int", call: c539_stopRecordingSound)
  controls.mgetOrPut("recordingSound", Control(name: "recordingSound", module: "capture", doc: "The microphone records.")).overloads.add Overload(params: @[], returns: "bool", call: c540_recordingSound)
  controls.mgetOrPut("soundLevel", Control(name: "soundLevel", module: "capture", doc: "How loud the microphone is now, 0..1 (a meter; 0 when not recording).")).overloads.add Overload(params: @[], returns: "float", call: c541_soundLevel)
  controls.mgetOrPut("mediaSessionBusName", Control(name: "mediaSessionBusName", module: "mediasession", doc: "The bus name the app's controls have on D-Bus (\"\" before setNowPlaying): playerctl -p NAME, tests.")).overloads.add Overload(params: @[], returns: "string", call: c542_mediaSessionBusName)
  controls.mgetOrPut("setNowPlaying", Control(name: "setNowPlaying", module: "mediasession", doc: "What the app plays, for the system's media controls; the controls' presses come in mediaKeys. Call it when it changes, or every frame: the system is told only what changed (a position that keeps time with the playing is not news).")).overloads.add Overload(params: @[Param(name: "np", typ: "NowPlaying", default: "", kind: kNone)], returns: "", call: nil)
  controls.mgetOrPut("mediaKeys", Control(name: "mediaKeys", module: "mediasession", doc: "What the system's media controls asked since the last frame (the lock screen, the media keys of a keyboard or a headset, the desktop's media applet). Empty (and nothing made) when nothing was pressed.")).overloads.add Overload(params: @[], returns: "seq[MediaKeyEvent]", call: c544_mediaKeys)
  controls.mgetOrPut("canSeeSessions", Control(name: "canSeeSessions", module: "mediasession", doc: "The other apps' media sessions can be read: on Android the user allowed the app \"Notification access\" (askToSeeSessions; an APK made with retroapk --media-sessions); on Linux and BSD a session bus (MPRIS); Windows 10 (1809) and later (0.99.11); elsewhere not (macOS, iOS, the web).")).overloads.add Overload(params: @[], returns: "bool", call: c545_canSeeSessions)
  controls.mgetOrPut("askToSeeSessions", Control(name: "askToSeeSessions", module: "mediasession", doc: "Android: opens the system's page where the user gives the app \"Notification access\" (it reads no notification: the system gives the media sessions only to such an app).")).overloads.add Overload(params: @[], returns: "", call: c546_askToSeeSessions)
  controls.mgetOrPut("mediaSessions", Control(name: "mediaSessions", module: "mediasession", doc: "The media sessions of the other apps now -- a music app, a podcast, a video in a browser -- each with what plays, where it is and the buttons it takes: Android (its listener, the user allowed: canSeeSessions), Linux and BSD (MPRIS players on the session bus) and Windows 10 and later (0.99.11: the system's media sessions -- no app's own buttons, no volume); empty elsewhere. It asks the system each ")).overloads.add Overload(params: @[], returns: "seq[MediaSession]", call: c547_mediaSessions)
  controls.mgetOrPut("sessionArt", Control(name: "sessionArt", module: "mediasession", doc: "The session's picture, its file's bytes (a PNG or a JPEG: pictureFromBytes of retroui/imaging, 0.99.17); \"\" when it has none or it is on the web (Linux: artUrl, for the app to fetch). Windows: read from the system each time (keep it while the title is the same).")).overloads.add Overload(params: @[Param(name: "s", typ: "MediaSession", default: "", kind: kNone)], returns: "string", call: nil)
  controls.mgetOrPut("pressSession", Control(name: "pressSession", module: "mediasession", doc: "Presses one of the session's buttons: play, pause, play or pause, stop, next, previous; mkSeekTo goes to ms, mkSeekBy on (or back) by ms.")).overloads.add Overload(params: @[Param(name: "s", typ: "MediaSession", default: "", kind: kNone), Param(name: "key", typ: "MediaKey", default: "", kind: kEnum), Param(name: "ms", typ: "int", default: "0", kind: kInt)], returns: "", call: nil)
  controls.mgetOrPut("sessionPositionNow", Control(name: "sessionPositionNow", module: "mediasession", doc: "Where the session is now: as it was read, on since then at its speed while it plays -- for a bar that moves between reads (0.87).")).overloads.add Overload(params: @[Param(name: "s", typ: "MediaSession", default: "", kind: kNone)], returns: "int", call: nil)
  controls.mgetOrPut("sessionAppIcon", Control(name: "sessionAppIcon", module: "mediasession", doc: "The playing app's icon, PNG bytes (pictureFromBytes, retroui/imaging); \"\" none (Android; 0.87).")).overloads.add Overload(params: @[Param(name: "s", typ: "MediaSession", default: "", kind: kNone)], returns: "string", call: nil)
  controls.mgetOrPut("sessionActionIcon", Control(name: "sessionActionIcon", module: "mediasession", doc: "The icon of one of the session's own buttons (MediaSession.actions: its id), PNG bytes, from the app's own pictures; \"\" none (Android; 0.87).")).overloads.add Overload(params: @[Param(name: "s", typ: "MediaSession", default: "", kind: kNone), Param(name: "action", typ: "string", default: "", kind: kStr)], returns: "string", call: nil)
  controls.mgetOrPut("openSessionApp", Control(name: "openSessionApp", module: "mediasession", doc: "Brings up the playing app -- its own page for what plays (Android), its window (Linux: MPRIS's Raise). 0.87.")).overloads.add Overload(params: @[Param(name: "s", typ: "MediaSession", default: "", kind: kNone)], returns: "bool", call: nil)
  controls.mgetOrPut("setSessionVolume", Control(name: "setSessionVolume", module: "mediasession", doc: "The session's own volume, 0 .. volumeMax (when canSetVolume). Android; 0.87.")).overloads.add Overload(params: @[Param(name: "s", typ: "MediaSession", default: "", kind: kNone), Param(name: "v", typ: "int", default: "", kind: kInt)], returns: "bool", call: nil)
  controls.mgetOrPut("pressSessionAction", Control(name: "pressSessionAction", module: "mediasession", doc: "Presses one of the session's own buttons (MediaSession.actions: its id). Android. (0.99.15) An id \"n:<i>\" is a button of the playing app's notification: its own intent sent. Another app's player, all from here (0.99.15: what Now Playing kept Java of its own for): its volume (setSessionVolume, volume, volumeMax), its app's icon (sessionAppIcon), its own buttons and its notification's (actions, pres")).overloads.add Overload(params: @[Param(name: "s", typ: "MediaSession", default: "", kind: kNone), Param(name: "action", typ: "string", default: "", kind: kStr)], returns: "", call: nil)
  controls.mgetOrPut("navBar", Control(name: "navBar", module: "mobile", doc: "A phone's navigation bar, the width of the row: the page's title in the middle, bold; a Back button before it (back: its label, a chevron before it; \"\" for none) and a button after it (action). Returns what was pressed. Alt+Left is Back too. Classic: a raised bar; Glass: the title bar's, its buttons' labels in the highlight; Gloss: the glossy blue-gray bar, white title, bordered buttons, Back with")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "back", typ: "string", default: "\"\"", kind: kStr), Param(name: "action", typ: "string", default: "\"\"", kind: kStr), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "done", typ: "bool", default: "false", kind: kBool), Param(name: "menu", typ: "bool", default: "false", kind: kBool), Param(name: "cancel", typ: "string", default: "\"\"", kind: kStr), Param(name: "actionEnabled", typ: "bool", default: "true", kind: kBool)], returns: "NavPick", call: c556_navBar)
  controls.mgetOrPut("wheelPicker", Control(name: "wheelPicker", module: "mobile", doc: "A phone's picker wheel: items round a drum, sel in the band across its middle, rows of them showing (odd). Drag it -- let go fast and it spins on, slowing, and stops on a row --, click a row to bring it to the band, turn the mouse wheel; the keys: Up and Down, Page Up and Down, Home and End, a letter (the next item that starts with it). w: its width (0: the widest item's). key: its own id (wheels ")).overloads.add Overload(params: @[Param(name: "items", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "sel", typ: "var int", default: "", kind: kVInt), Param(name: "rows", typ: "int", default: "5", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "label", typ: "string", default: "\"\"", kind: kStr)], returns: "bool", call: c557_wheelPicker)
  controls.mgetOrPut("wheelPicker", Control(name: "wheelPicker", module: "mobile", doc: "A wheel of count items made as they show (item(i)): a long list (years, numbers) needs no seq of them. As the other wheelPicker; give w (else it is measured from the first, the last and the chosen item).")).overloads.add Overload(params: @[Param(name: "count", typ: "int", default: "", kind: kInt), Param(name: "item", typ: "proc (i: int): string", default: "", kind: kNone), Param(name: "sel", typ: "var int", default: "", kind: kVInt), Param(name: "rows", typ: "int", default: "5", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "label", typ: "string", default: "\"\"", kind: kStr)], returns: "bool", call: nil)
  controls.mgetOrPut("dateWheels", Control(name: "dateWheels", module: "mobile", doc: "A day as a phone picks one: wheels for the day, the month and the year side by side, in the order dateStyle writes them. True when d changed. (A day the month has not -- 31 with April -- becomes its last.)")).overloads.add Overload(params: @[Param(name: "d", typ: "var Date", default: "", kind: kNone), Param(name: "years", typ: "", default: "1900 .. 2100", kind: kNone), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: nil)
  controls.mgetOrPut("timeWheels", Control(name: "timeWheels", module: "mobile", doc: "A time as a phone picks one: wheels for the hour (0 to 23; or 1 to 12 and AM/PM with hours12) and the minute (by minuteStep). True when it changed.")).overloads.add Overload(params: @[Param(name: "h", typ: "var int", default: "", kind: kVInt), Param(name: "m", typ: "var int", default: "", kind: kVInt), Param(name: "minuteStep", typ: "int", default: "1", kind: kInt), Param(name: "hours12", typ: "bool", default: "false", kind: kBool), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c560_timeWheels)
  controls.mgetOrPut("quantity", Control(name: "quantity", module: "mobile", doc: "A number between a - and a + (a phone's stepper: how many in a basket, a text's size). Click or tap either -- held, it goes on --; the keys: Up and Down (Right and Left too),and -, Page Up and Down (ten steps), Home and End; the mouse wheel over it. lo and hi bound it; label: the name a screen reader says. True when v changed.")).overloads.add Overload(params: @[Param(name: "v", typ: "var int", default: "", kind: kVInt), Param(name: "lo", typ: "int", default: "", kind: kInt), Param(name: "hi", typ: "int", default: "", kind: kInt), Param(name: "step", typ: "int", default: "1", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "label", typ: "string", default: "\"\"", kind: kStr)], returns: "bool", call: c561_quantity)
  controls.mgetOrPut("pageDots", Control(name: "pageDots", module: "mobile", doc: "A phone's page dots, in the middle of the row: one a page, the one shown filled. Click a dot for its page, either side of them for the page before or after; the keys: Left and Right, Home and End. page from 0. True when it changed.")).overloads.add Overload(params: @[Param(name: "page", typ: "var int", default: "", kind: kVInt), Param(name: "pages", typ: "int", default: "", kind: kInt), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "label", typ: "string", default: "\"Page\"", kind: kStr)], returns: "bool", call: c562_pageDots)
  controls.mgetOrPut("swipeRow", Control(name: "swipeRow", module: "mobile", doc: "A list's row with actions behind it, as phones have them (Archive, Delete): swiped left -- or dragged with the mouse --, the row slides aside and shows them; a tap on one picks it, a tap on the row closes them. With the keyboard: Left shows them (Right in a right-to-left interface), Left and Right go along them, Enter picks, Esc hides them; a right click (a long press) opens them as a menu too. de")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "actions", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "detail", typ: "string", default: "\"\"", kind: kStr), Param(name: "glyph", typ: "string", default: "\"\"", kind: kStr), Param(name: "colors", typ: "openArray[Color]", default: "[]", kind: kNone), Param(name: "back", typ: "Color", default: "Color()", kind: kColor), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "SwipeHit", call: c563_swipeRow)
  controls.mgetOrPut("actionSheet", Control(name: "actionSheet", module: "mobile", doc: "A phone's action sheet, shown while open: what can be done to something, a button each -- the destructive one (Delete) in red --, Cancel apart under them. On a phone it comes up from the bottom, elsewhere in the middle of the window; what is behind it dims. Returns the action picked (and closes); -1 meanwhile, or when it was cancelled -- Cancel, Esc, the phone's Back, a tap beside it. Up and Down ")).overloads.add Overload(params: @[Param(name: "open", typ: "var bool", default: "", kind: kVBool), Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "actions", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "destructive", typ: "int", default: "-1", kind: kInt), Param(name: "cancel", typ: "string", default: "\"Cancel\"", kind: kStr), Param(name: "message", typ: "string", default: "\"\"", kind: kStr), Param(name: "anchor", typ: "", default: "Rect()", kind: kNone)], returns: "int", call: c564_actionSheet)
  controls.mgetOrPut("sideMenuBack", Control(name: "sideMenuBack", module: "mobile", doc: "The face of a side menu's items drawn outside a sideMenu -- a tablet's column of them down the left: Gloss's charcoal, the window in the other looks.")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect)], returns: "", call: c565_sideMenuBack)
  controls.mgetOrPut("sideMenuHeader", Control(name: "sideMenuHeader", module: "mobile", doc: "A section's header in a side menu (or a column of its items): Gloss a lighter bar, its title gray; the other looks the title small, gray.")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr)], returns: "", call: c566_sideMenuHeader)
  controls.mgetOrPut("sideMenuItem", Control(name: "sideMenuItem", module: "mobile", doc: "An item of a side menu (or of a tablet's column of them): its icon, its title, a gray detail at its end (a count); selected: the place shown now, drawn chosen. True when clicked or tapped (Enter, Space with the focus). Gloss: white on the charcoal, a light line along its top and a dark one under it, the chosen one darker with the highlight's bar at its edge.")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "glyph", typ: "string", default: "\"\"", kind: kStr), Param(name: "detail", typ: "string", default: "\"\"", kind: kStr), Param(name: "selected", typ: "bool", default: "false", kind: kBool), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "bool", call: c567_sideMenuItem)
  controls.mgetOrPut("navRail", Control(name: "navRail", module: "mobile", doc: "A tablet's places down its side: a column of icons, each with its name under it, the one shown on a capsule of the highlight (Harmony: in the highlight's color) -- what a phone's tab bar is at its foot, on a screen wide enough to keep its height for the content (Android's navigation rail, a tablet's sidebar in the newer looks). w: its width (80 design pixels); it takes the height left. badges: a c")).overloads.add Overload(params: @[Param(name: "labels", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "sel", typ: "var int", default: "", kind: kVInt), Param(name: "glyphs", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "badges", typ: "openArray[string]", default: "[]", kind: kStrs), Param(name: "key", typ: "string", default: "\"navrail\"", kind: kStr), Param(name: "transition", typ: "NavTransition", default: "ptNone", kind: kEnum)], returns: "bool", call: c568_navRail)
  controls.mgetOrPut("alertBox", Control(name: "alertBox", module: "mobile", doc: "A phone's alert while open: a title, a message, its buttons -- two side by side, more one under another. Returns the button pressed (and closes); -1 meanwhile. Enter presses the last one (it has the keys first); Esc and the phone's Back press cancel (-1: they do nothing); a tap beside it does nothing -- it waits for an answer. Gloss: the dark blue glossy box of its time; Glass: frosted, its button")).overloads.add Overload(params: @[Param(name: "open", typ: "var bool", default: "", kind: kVBool), Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "message", typ: "string", default: "\"\"", kind: kStr), Param(name: "buttons", typ: "openArray[string]", default: "[\"OK\"]", kind: kStrs), Param(name: "cancel", typ: "int", default: "-1", kind: kInt)], returns: "int", call: c569_alertBox)
  controls.mgetOrPut("tableRadius", Control(name: "tableRadius", module: "mobile", doc: "(0.99.32) The corner of a card or a group of rows in the look now (tableGroup, surfaceCard).")).overloads.add Overload(params: @[], returns: "float", call: c570_tableRadius)
  controls.mgetOrPut("tableMoved", Control(name: "tableMoved", module: "mobile", doc: "The row dragged by its grip and let go of this frame in an editTableGroup ended before this: from row a to row b (0 the first) -- move the item in the app's list so.")).overloads.add Overload(params: @[], returns: "tuple[moved: bool, a, b: int]", call: c571_tableMoved)
  controls.mgetOrPut("tableRow", Control(name: "tableRow", module: "mobile", doc: "A row of a tableGroup: an icon (glyph, an icon font's -- Gloss and Glass draw it white on a rounded tile, gray or tint) or a picture (a cover, a face: square, its corners rounded), its title, a gray subtitle under it, a detail at its end (Gloss: in its blue-gray, as values were written), and an accessory -- a chevron (it leads to another page), a check mark (the one chosen) or an info button. A cl")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "detail", typ: "string", default: "\"\"", kind: kStr), Param(name: "accessory", typ: "TableAccessory", default: "taNone", kind: kEnum), Param(name: "glyph", typ: "string", default: "\"\"", kind: kStr), Param(name: "subtitle", typ: "string", default: "\"\"", kind: kStr), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "picture", typ: "Bitmap", default: "nil", kind: kNone), Param(name: "tint", typ: "Color", default: "Color()", kind: kColor), Param(name: "selected", typ: "bool", default: "false", kind: kBool), Param(name: "count", typ: "string", default: "\"\"", kind: kStr), Param(name: "meter", typ: "", default: "NaN", kind: kNone), Param(name: "meterColor", typ: "Color", default: "Color()", kind: kColor)], returns: "TableHit", call: c572_tableRow)
  controls.mgetOrPut("checkRow", Control(name: "checkRow", module: "mobile", doc: "A row of a tableGroup with a round check at its start -- a to-do, a reminder: a tap on the check ticks it or not (toggled; Space with the focus), a tap on the rest of the row is clicked (Enter) -- its page. Ticked, its title is gray. detail at its end (a due date; detailColor: red when it is late), subtitle under the title, flagged: an orange flag before the end, accessory as tableRow's. Gloss: th")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "v", typ: "var bool", default: "", kind: kVBool), Param(name: "detail", typ: "string", default: "\"\"", kind: kStr), Param(name: "subtitle", typ: "string", default: "\"\"", kind: kStr), Param(name: "accessory", typ: "TableAccessory", default: "taNone", kind: kEnum), Param(name: "flagged", typ: "bool", default: "false", kind: kBool), Param(name: "detailColor", typ: "Color", default: "Color()", kind: kColor), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "TableHit", call: c573_checkRow)
  controls.mgetOrPut("tableSwitch", Control(name: "tableSwitch", module: "mobile", doc: "A row of a tableGroup with a switch at its end (Wi-Fi, Airplane Mode): a click or a tap on the row or the switch flips it, Space too. True when v changed.")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "v", typ: "var bool", default: "", kind: kVBool), Param(name: "glyph", typ: "string", default: "\"\"", kind: kStr), Param(name: "subtitle", typ: "string", default: "\"\"", kind: kStr), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "tint", typ: "Color", default: "Color()", kind: kColor)], returns: "bool", call: c574_tableSwitch)
  controls.mgetOrPut("tableButton", Control(name: "tableButton", module: "mobile", doc: "A row of a tableGroup that does something at once (Sign Out, Reset): its title in the middle -- red when destructive. True when clicked.")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "destructive", typ: "bool", default: "false", kind: kBool), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c575_tableButton)
  controls.mgetOrPut("settingToggle", Control(name: "settingToggle", module: "mobile", doc: "A settings row: a title, a line or two of detail, and a switch at the right; a click anywhere on the row flips it. True when it changed. In a tableGroup: a row of it, as a phone's settings have them (tableSwitch, with the detail under the title). The row is known by its title, so v may be a local filled from the app's settings every frame.")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "v", typ: "var bool", default: "", kind: kVBool), Param(name: "detail", typ: "string", default: "\"\"", kind: kStr), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c576_settingToggle)
  controls.mgetOrPut("settingChoice", Control(name: "settingChoice", module: "mobile", doc: "A settings row with a choice of a few (segmented buttons), under the title when the row is narrow.")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "options", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "v", typ: "var int", default: "", kind: kVInt), Param(name: "detail", typ: "string", default: "\"\"", kind: kStr), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c577_settingChoice)
  controls.mgetOrPut("settingCombo", Control(name: "settingCombo", module: "mobile", doc: "A settings row with a drop-down list at the right (a choice of many). In a tableGroup: a row of it with the chosen one at its end and a chevron, as a phone's settings have them -- a tap shows the choices on a page of their own (a dialog where dialogs are windows), a check by the chosen one; \"Name (what it is)\" is shown as the name, what it is under it.")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "options", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "v", typ: "var int", default: "", kind: kVInt), Param(name: "detail", typ: "string", default: "\"\"", kind: kStr), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c578_settingCombo)
  controls.mgetOrPut("settingSlider", Control(name: "settingSlider", module: "mobile", doc: "A settings row with a slider and its value (\"120%\").")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "v", typ: "var int", default: "", kind: kVInt), Param(name: "lo", typ: "int", default: "", kind: kInt), Param(name: "hi", typ: "int", default: "", kind: kInt), Param(name: "detail", typ: "string", default: "\"\"", kind: kStr), Param(name: "suffix", typ: "string", default: "\"\"", kind: kStr), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c579_settingSlider)
  controls.mgetOrPut("settingButtons", Control(name: "settingButtons", module: "mobile", doc: "A settings row with buttons ([\"Smaller\", \"Normal\", \"Larger\"]); which was clicked (1-based), 0 if none.")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "buttons", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "detail", typ: "string", default: "\"\"", kind: kStr), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "int", call: c580_settingButtons)
  controls.mgetOrPut("settingLink", Control(name: "settingLink", module: "mobile", doc: "A settings row that leads somewhere (another page, a dialog): true when clicked. In a tableGroup: a row of it with a chevron, lit while it is pressed.")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "detail", typ: "string", default: "\"\"", kind: kStr), Param(name: "glyph", typ: "", default: "nfChevronRight", kind: kNone), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c581_settingLink)
  controls.mgetOrPut("appearanceSettings", Control(name: "appearanceSettings", module: "mobile", doc: "Settings rows for how every app looks: the color scheme, the look of the controls (uiLook: Classic, Glass or Gloss), the size of everything, the size of the text, the size of controls (for a mouse or fingers), the window's frame (on desktops: the system's or Windows 3.1's), the title bars' buttons (captionButtons) and the font. In an Android or iOS app only the look, its colors, the sizes and the ")).overloads.add Overload(params: @[], returns: "bool", call: c582_appearanceSettings)
  controls.mgetOrPut("cardShelf", Control(name: "cardShelf", module: "mobile", doc: "A shelf of cards in a row the finger slides sideways, as phone apps show \"your playlists\" or \"recently played\": each a square picture with rounded corners, its title and a gray line under it; side its width (0: about a third of a phone's). Returns the one tapped (-1: none). A wheel or Shift+wheel slides it too; the cards are read as buttons. A card with no picture: art draws card i's in r when it ")).overloads.add Overload(params: @[Param(name: "cards", typ: "openArray[ShelfCard]", default: "", kind: kNone), Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "side", typ: "int", default: "0", kind: kInt), Param(name: "art", typ: "proc (i: int; r: Rect) {.closure.}", default: "nil", kind: kNone)], returns: "int", call: nil)
  controls.mgetOrPut("searchBar", Control(name: "searchBar", module: "mobile", doc: "A phone's search bar, the width of the row: the search box on its bar, and while it has the keys or text, cancel beside it -- it empties the box and lets the keyboard go (\"\": none). True when the text changed. Gloss: the steel-blue bar, a capsule in it.")).overloads.add Overload(params: @[Param(name: "s", typ: "var string", default: "", kind: kVStr), Param(name: "placeholder", typ: "string", default: "\"Search\"", kind: kStr), Param(name: "cancel", typ: "string", default: "\"Cancel\"", kind: kStr)], returns: "bool", call: c584_searchBar)
  controls.mgetOrPut("scopeBar", Control(name: "scopeBar", module: "mobile", doc: "Under a searchBar: where to search -- All, Mail, Contacts -- two to four scopes in a segmented control the width of the row, as the guide has it. True when sel changed.")).overloads.add Overload(params: @[Param(name: "scopes", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "sel", typ: "var int", default: "", kind: kVInt)], returns: "bool", call: c585_scopeBar)
  controls.mgetOrPut("actionBar", Control(name: "actionBar", module: "mobile", doc: "The bar of a phone screen's actions along the bottom of the window (call it before the content, as bottomNav): a glyph and a label each ([(nfPlus, \"New\"), (nfTrash, \"Delete\")]), Back at its start (back: its label; \"\" none). Returns the action tapped,-2 for Back, -1 meanwhile. `signature`: the screen's main action, in the middle (Glass: a capsule of the highlight). Gloss: the steel-blue tool bar, w")).overloads.add Overload(params: @[Param(name: "actions", typ: "openArray[(string, string)]", default: "", kind: kNone), Param(name: "back", typ: "string", default: "\"\"", kind: kStr), Param(name: "signature", typ: "int", default: "-1", kind: kInt)], returns: "int", call: nil)
  controls.mgetOrPut("roundButton", Control(name: "roundButton", module: "mobile", doc: "A small round button with a sign on it, as a phone's lists have them: a green plus to add, a red minus to take away (an editing list's rows), a blue chevron for more about one, an \"i\". label: what it does, for its tooltip and screen readers (else the sign's name). True when clicked (Space and Enter with the focus). Gloss: iOS 6's -- a shining disc, a white ring round it, a shadow under it; Glass: ")).overloads.add Overload(params: @[Param(name: "kind", typ: "RoundKind", default: "", kind: kEnum), Param(name: "label", typ: "string", default: "\"\"", kind: kStr), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c587_roundButton)
  controls.mgetOrPut("indexBar", Control(name: "indexBar", module: "mobile", doc: "The letters down the side of a long list -- A to Z, a contacts list's: touch one, or drag along them, and it returns the one under the finger (or the mouse) while it is down -- -1 otherwise --, for the list to go to. h: its height (0: as the letters need); too many for it, every other one shows. Screen readers get a button each. Gloss: iOS 6's gray bold letters, a gray band behind them while they ")).overloads.add Overload(params: @[Param(name: "letters", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "h", typ: "int", default: "0", kind: kInt)], returns: "int", call: c588_indexBar)
  controls.mgetOrPut("messageBubble", Control(name: "messageBubble", module: "mobile", doc: "A message of a conversation, as a phone's messages show them: in a bubble with a tail, the other's (bkTheirs) on the left in gray, yours on the right (bkMine; bkMineText, sent as a text message: green); time (or \"Delivered\") small under it. Its text wraps at maxW pixels (0: three quarters of the row). Gloss: iOS 6's -- shining, a dark edge, the words black with a light line under them; Glass: flat")).overloads.add Overload(params: @[Param(name: "text", typ: "string", default: "", kind: kStr), Param(name: "kind", typ: "BubbleKind", default: "bkTheirs", kind: kEnum), Param(name: "time", typ: "string", default: "\"\"", kind: kStr), Param(name: "maxW", typ: "int", default: "0", kind: kInt)], returns: "", call: c589_messageBubble)
  controls.mgetOrPut("clockFace", Control(name: "clockFace", module: "mobile", doc: "A clock with hands: the hour h (0 to 23), the minute m, the second s (-1: no second hand), size pixels across (0: as a phone's world clock has it); label under it (a city). Gloss: iOS 6's world clock -- light gray (night: black), the hours' numbers, black hands, a red second hand, a shine across its top; Glass: flat, the hours as marks; Classic: 3.1's Clock -- dots for the minutes, squares for the")).overloads.add Overload(params: @[Param(name: "h", typ: "int", default: "", kind: kInt), Param(name: "m", typ: "int", default: "", kind: kInt), Param(name: "s", typ: "int", default: "-1", kind: kInt), Param(name: "size", typ: "int", default: "0", kind: kInt), Param(name: "night", typ: "bool", default: "false", kind: kBool), Param(name: "label", typ: "string", default: "\"\"", kind: kStr)], returns: "", call: c590_clockFace)
  controls.mgetOrPut("appIcon", Control(name: "appIcon", module: "mobile", doc: "An app to open, as a phone's home screen shows one: a rounded square with glyph (an icon font's) or picture on it, label under it, a red badge at its corner (\"3\"; \"\" none). True when clicked (Space and Enter with the focus). Put them in a row for a grid. Gloss: iOS 6's -- tint (else the highlight) lit as glass, a shine across its top half, a shadow under it; Glass: flat tint, white glyph; Classic:")).overloads.add Overload(params: @[Param(name: "glyph", typ: "string", default: "", kind: kStr), Param(name: "label", typ: "string", default: "", kind: kStr), Param(name: "tint", typ: "Color", default: "Color()", kind: kColor), Param(name: "badge", typ: "string", default: "\"\"", kind: kStr), Param(name: "picture", typ: "Bitmap", default: "nil", kind: kNone), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c591_appIcon)
  controls.mgetOrPut("texture", Control(name: "texture", module: "mobile", doc: "Fills r with a surface drawn in code, in every look: linen, lined paper, felt, stitched leather, pinstripes -- a page's background, a notes page, a card table, a cover. tint: its color (alpha 0: its own -- linen gray, paper pale yellow, felt green, leather brown, pinstripes the window's). lineH: paper's line spacing (0: a line of text's, FontH and a little).")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "kind", typ: "Texture", default: "", kind: kEnum), Param(name: "tint", typ: "Color", default: "Color()", kind: kColor), Param(name: "lineH", typ: "int", default: "0", kind: kInt)], returns: "", call: c592_texture)
  controls.mgetOrPut("slideToConfirm", Control(name: "slideToConfirm", module: "mobile", doc: "A track with a knob to slide to its end before something happens that should not happen by a stray tap -- \"slide to answer\", \"slide to power off\", \"slide to pay\": dragged all the way (or nearly), true once; let go before, it slides back. With the focus, Enter or Space confirms (a keyboard's press is meant); a screen reader's press too. Gloss: iOS 6's -- a dark track sunk into the window, a light g")).overloads.add Overload(params: @[Param(name: "label", typ: "string", default: "", kind: kStr), Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c593_slideToConfirm)
  controls.mgetOrPut("bigButton", Control(name: "bigButton", module: "mobile", doc: "A button as wide as the row and tall for a thumb, for the one thing a screen is for -- Start and Stop, Call, End, Pay. True when clicked (Space and Enter with the focus). Gloss: iOS 6's -- its color lit as glass in a dark frame, the label large and white; Glass: a flat capsule-cornered slab; Classic: a 3.1 push button, bold.")).overloads.add Overload(params: @[Param(name: "label", typ: "string", default: "", kind: kStr), Param(name: "tone", typ: "BigTone", default: "btGray", kind: kEnum), Param(name: "enabled", typ: "bool", default: "true", kind: kBool), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "bool", call: c594_bigButton)
  controls.mgetOrPut("vslider", Control(name: "vslider", module: "mobile", doc: "A slider standing up, bound to v in lo..hi -- hi at its top: an equalizer's band, a mixer's channel; label under it (a band's \"125\"). Drag its knob, or click along it; Up, Down, Page Up, Page Down, Home, End with the focus; the wheel while it has it. h: its height (0: 8 lines). Gloss: iOS 6's -- a track cut in, blue from its foot up to a round knob, gray to white above it; Glass and Classic their ")).overloads.add Overload(params: @[Param(name: "v", typ: "var int", default: "", kind: kVInt), Param(name: "lo", typ: "int", default: "", kind: kInt), Param(name: "hi", typ: "int", default: "", kind: kInt), Param(name: "h", typ: "int", default: "0", kind: kInt), Param(name: "label", typ: "string", default: "\"\"", kind: kStr), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c595_vslider)
  controls.mgetOrPut("ratingStars", Control(name: "ratingStars", module: "mobile", doc: "A rating of 0 to stars: a tap or a click on a star gives that many (on the one it has again: none), a drag along them follows the finger; Left and Right, 0 to 9, Home and End with the focus. size: a star's height (0: a line's and a half; a finger's on a phone). Gloss: iOS 6's -- stars of the bars' slate blue, the empty ones dots; Glass the highlight's; Classic the text's. True when v changed.")).overloads.add Overload(params: @[Param(name: "v", typ: "var int", default: "", kind: kVInt), Param(name: "stars", typ: "int", default: "5", kind: kInt), Param(name: "size", typ: "int", default: "0", kind: kInt), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c596_ratingStars)
  controls.mgetOrPut("editRow", Control(name: "editRow", module: "mobile", doc: "A row of a tableGroup while its list is edited, as a phone's: a red minus at its start -- tapped, it turns up and a Delete button comes at the row's end; tapped, the row is to be deleted --, a grip at its end to drag it up or down the list (the rows round it make way; let go, it is to be moved there). index: its place in the list, 0 at the top -- the rows in the order they are, one editRow each. I")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "index", typ: "int", default: "", kind: kInt), Param(name: "detail", typ: "string", default: "\"\"", kind: kStr), Param(name: "subtitle", typ: "string", default: "\"\"", kind: kStr), Param(name: "glyph", typ: "string", default: "\"\"", kind: kStr), Param(name: "tint", typ: "Color", default: "Color()", kind: kColor), Param(name: "picture", typ: "Bitmap", default: "nil", kind: kNone), Param(name: "deletable", typ: "bool", default: "true", kind: kBool), Param(name: "movable", typ: "bool", default: "true", kind: kBool), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "RowEdit", call: c597_editRow)
  controls.mgetOrPut("coverFlow", Control(name: "coverFlow", module: "mobile", doc: "Covers in a row, the chosen one (sel) in the middle facing you, the others turned away to its sides and shining on the floor under them -- the music player's Cover Flow: drag or flick them along, tap one at a side to bring it to the middle, Left and Right, Home and End with the focus; the middle one's title and subtitle under it. covers: the pictures (nil: a plain square). It returns the cover tap")).overloads.add Overload(params: @[Param(name: "covers", typ: "openArray[Bitmap]", default: "", kind: kNone), Param(name: "sel", typ: "var int", default: "", kind: kVInt), Param(name: "titles", typ: "openArray[string]", default: "[]", kind: kStrs), Param(name: "subtitles", typ: "openArray[string]", default: "[]", kind: kStrs), Param(name: "h", typ: "int", default: "0", kind: kInt), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "int", call: nil)
  controls.mgetOrPut("largeTitle", Control(name: "largeTitle", module: "modern", doc: "A page's title in large bold letters at the top of its content, as phones' pages have it (subtitle: a gray line under it -- a count, a date). It scrolls with the content; once it has gone up under the bars, the navBar of the same title shows its title, small, in its middle -- until then it leaves it out, the large one saying it. Put it first in the page's panel.")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "subtitle", typ: "string", default: "\"\"", kind: kStr)], returns: "", call: c599_largeTitle)
  controls.mgetOrPut("largeTitleShown", Control(name: "largeTitleShown", module: "modern", doc: "The largeTitle of these words is on the screen, out from under the bars (last frame): the bar's own title is left out meanwhile (navBar does it by itself).")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr)], returns: "bool", call: c600_largeTitleShown)
  controls.mgetOrPut("shimmer", Control(name: "shimmer", module: "modern", doc: "A gray placeholder in r where something is still coming, a band of light sweeping across it (unless motion is reduced) -- frames asked for only while it is in view (0.97: what a picture shows until it is decoded). radius -1: 6 design pixels.")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "radius", typ: "float", default: "-1.0", kind: kFloat)], returns: "", call: c601_shimmer)
  controls.mgetOrPut("skeletonBlock", Control(name: "skeletonBlock", module: "modern", doc: "A gray placeholder w x h where content is still coming (0 w: the row's width), a light sweeping over it: a picture, a paragraph, a button. round: a circle (a face).")).overloads.add Overload(params: @[Param(name: "w", typ: "int", default: "", kind: kInt), Param(name: "h", typ: "int", default: "", kind: kInt), Param(name: "round", typ: "bool", default: "false", kind: kBool)], returns: "", call: c602_skeletonBlock)
  controls.mgetOrPut("skeletonRows", Control(name: "skeletonRows", module: "modern", doc: "count placeholder rows while a list loads -- a square for its picture (picture) and lines gray bars of words, the last shorter --, where the rows will be: the page has its shape at once, and nothing jumps when they come. Show it only while the content is late (not for what comes at once), and the real rows in its place.")).overloads.add Overload(params: @[Param(name: "count", typ: "int", default: "", kind: kInt), Param(name: "lines", typ: "int", default: "2", kind: kInt), Param(name: "picture", typ: "bool", default: "true", kind: kBool)], returns: "", call: c603_skeletonRows)
  controls.mgetOrPut("liftMenu", Control(name: "liftMenu", module: "modern", doc: "A menu for the item drawn at r (call it after the item; key tells the items apart): a finger held on it -- or a right click -- lifts it out of the page, a little bigger, with its shadow, the rest dimmed and blurred behind it, and its actions in a card of glass under it (over it, near the foot of the screen); the destructive one in red. Returns the action tapped, once (the menu closing); -1 meanwhi")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "actions", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "destructive", typ: "int", default: "-1", kind: kInt)], returns: "int", call: c604_liftMenu)
  controls.mgetOrPut("liftedItem", Control(name: "liftedItem", module: "modern", doc: "The key of the item lifted with its menu now (\"\" none).")).overloads.add Overload(params: @[], returns: "string", call: c605_liftedItem)
  controls.mgetOrPut("barcodeModules", Control(name: "barcodeModules", module: "barcode", doc: "The modules of the barcode of text (true: a bar), quiet zones not included; empty when text can't be written so. EAN and UPC take their digits without the check (it is added) or with it (it is checked).")).overloads.add Overload(params: @[Param(name: "kind", typ: "BarcodeKind", default: "", kind: kEnum), Param(name: "text", typ: "string", default: "", kind: kStr)], returns: "seq[bool]", call: c606_barcodeModules)
  controls.mgetOrPut("barcodeBitmap", Control(name: "barcodeBitmap", module: "barcode", doc: "A picture of the barcode of text, module pixels a module, height high, quiet modules of light either side (nil when text can't be written so).")).overloads.add Overload(params: @[Param(name: "kind", typ: "BarcodeKind", default: "", kind: kEnum), Param(name: "text", typ: "string", default: "", kind: kStr), Param(name: "module", typ: "int", default: "3", kind: kInt), Param(name: "height", typ: "int", default: "80", kind: kInt), Param(name: "quiet", typ: "int", default: "10", kind: kInt), Param(name: "dark", typ: "Color", default: "color(0, 0, 0)", kind: kColor), Param(name: "light", typ: "Color", default: "color(255, 255, 255)", kind: kColor)], returns: "Bitmap", call: c607_barcodeBitmap)
  controls.mgetOrPut("barcodeRead", Control(name: "barcodeRead", module: "barcode", doc: "The barcodes in the picture b read: across it or down it (it is turned a quarter for those), either way round -- rows through its middle tried until one reads. Each found once.")).overloads.add Overload(params: @[Param(name: "b", typ: "Bitmap", default: "", kind: kNone), Param(name: "kinds", typ: "set[BarcodeKind]", default: "{low(BarcodeKind) .. high(BarcodeKind)}", kind: kSet)], returns: "seq[BarcodeRead]", call: nil)
  controls.mgetOrPut("scannerView", Control(name: "scannerView", module: "scanner", doc: "The camera's picture (cameraView), height pixels high (-1: the room left), a guide in its middle; its frames read every every ms on a worker for QR codes (qr) and the barcodes asked. Returns a code the frame it is read -- once: the same code again only after three seconds away --, with a tap felt (haptic) and the guide lit green a moment.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "qr", typ: "bool", default: "true", kind: kBool), Param(name: "barcodes", typ: "set[BarcodeKind]", default: "{low(BarcodeKind) .. high(BarcodeKind)}", kind: kSet), Param(name: "facing", typ: "CameraFacing", default: "cfBack", kind: kEnum), Param(name: "every", typ: "int", default: "250", kind: kInt)], returns: "ScanResult", call: c609_scannerView)
  controls.mgetOrPut("shelfHeading", Control(name: "shelfHeading", module: "shelves", doc: "A shelf's heading: its title, bold, and \"See All\" at its end -- true when that was pressed.")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "seeAll", typ: "bool", default: "false", kind: kBool)], returns: "bool", call: c610_shelfHeading)
  controls.mgetOrPut("bigNumeral", Control(name: "bigNumeral", module: "shelves", doc: "A place among the ten best: its numeral large and hollow -- an outline, the page's color in it -- at the foot of r, as the film services draw them.")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "n", typ: "int", default: "", kind: kInt)], returns: "", call: c611_bigNumeral)
  controls.mgetOrPut("shelfPicture", Control(name: "shelfPicture", module: "shelves", doc: "One of a shelf's pictures in r: its picture filling it (or its color and first letter), darkened when dim, its progress line, its badge.")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "it", typ: "ShelfItem", default: "", kind: kNone), Param(name: "corner", typ: "float", default: "", kind: kFloat)], returns: "", call: nil)
  controls.mgetOrPut("posterShelf", Control(name: "posterShelf", module: "shelves", doc: "A shelf of count pictures under title (\"\": no heading), slid sideways by a finger, the wheel or the keys; item(i) asked only for those on the screen, wantPicture(i) for the ahead past them -- their pictures fetched before they are slid to. numbered: each with its place before it, large (the ten best). width: a picture's width (0: the shape's own). snap (0.99.4): let go, it comes to rest with a pic")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "count", typ: "int", default: "", kind: kInt), Param(name: "item", typ: "proc (i: int): ShelfItem", default: "", kind: kNone), Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "shape", typ: "ShelfShape", default: "ssPoster", kind: kEnum), Param(name: "numbered", typ: "bool", default: "false", kind: kBool), Param(name: "seeAll", typ: "bool", default: "false", kind: kBool), Param(name: "width", typ: "int", default: "0", kind: kInt), Param(name: "ahead", typ: "int", default: "3", kind: kInt), Param(name: "wantPicture", typ: "proc (i: int)", default: "nil", kind: kNone), Param(name: "snap", typ: "bool", default: "false", kind: kBool)], returns: "ShelfHit", call: nil)
  controls.mgetOrPut("posterShelf", Control(name: "posterShelf", module: "shelves", doc: "A shelf of items (see the other posterShelf).")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "items", typ: "openArray[ShelfItem]", default: "", kind: kNone), Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "shape", typ: "ShelfShape", default: "ssPoster", kind: kEnum), Param(name: "numbered", typ: "bool", default: "false", kind: kBool), Param(name: "seeAll", typ: "bool", default: "false", kind: kBool), Param(name: "width", typ: "int", default: "0", kind: kInt)], returns: "ShelfHit", call: nil)
  controls.mgetOrPut("posterRow", Control(name: "posterRow", module: "shelves", doc: "The simplest shelf (0.99.1): title over pictures and their names -- the one tapped (-1 none). posterShelf for the rest (only what shows asked for, progress, held, See All).")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "pictures", typ: "openArray[(string, Bitmap)]", default: "", kind: kNone), Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "shape", typ: "ShelfShape", default: "ssPoster", kind: kEnum)], returns: "int", call: nil)
  controls.mgetOrPut("logoShelf", Control(name: "logoShelf", module: "shelves", doc: "A row of round logos, their names under them -- as many as fit: channels, people. The one tapped (-1 none). size: a logo's width (0: 62 points).")).overloads.add Overload(params: @[Param(name: "items", typ: "openArray[ShelfItem]", default: "", kind: kNone), Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "size", typ: "int", default: "0", kind: kInt)], returns: "int", call: nil)
  controls.mgetOrPut("backdropHeader", Control(name: "backdropHeader", module: "shelves", doc: "A picture across the top of a page, height high -- a film's page --, inside its panel: as the page scrolls it drifts drift times slower than the page (3: a third as fast), and its foot fades into the page. Without a picture: tint (or the page's face) shaded. Its rectangle: draw the poster, the title on it.")).overloads.add Overload(params: @[Param(name: "b", typ: "Bitmap", default: "", kind: kNone), Param(name: "height", typ: "int", default: "", kind: kInt), Param(name: "drift", typ: "int", default: "3", kind: kInt), Param(name: "tint", typ: "Color", default: "Color()", kind: kColor)], returns: "Rect", call: nil)
  controls.mgetOrPut("heroBanner", Control(name: "heroBanner", module: "shelves", doc: "A banner across the page, one title at a time -- its picture filling it, darker toward its foot under its name, a line and its key --, swiped sideways one title a swipe (scrollSnap paging), going on to the next by itself every everyMs while nobody touches it (0: never), dots under it saying which. The left and right keys with the focus on it go along (a TV's remote), Enter or a tap is hit. height ")).overloads.add Overload(params: @[Param(name: "count", typ: "int", default: "", kind: kInt), Param(name: "item", typ: "proc (i: int): HeroItem", default: "", kind: kNone), Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "height", typ: "int", default: "0", kind: kInt), Param(name: "everyMs", typ: "int", default: "7000", kind: kInt)], returns: "HeroHit", call: nil)
  controls.mgetOrPut("titleCard", Control(name: "titleCard", module: "shelves", doc: "A title's card where it is laid out -- inside a bottomSheet (retroui/mobile) as the film services show one when a poster is tapped: its picture across the top, its name, a line of what it is, plotLines of what it is about, and its keys in a row (the first the main one, Enter's). The key pressed (its place in actions; -1 none).")).overloads.add Overload(params: @[Param(name: "c", typ: "TitleCard", default: "", kind: kNone), Param(name: "plotLines", typ: "int", default: "4", kind: kInt)], returns: "int", call: nil)
  controls.mgetOrPut("waitFor", Control(name: "waitFor", module: "shelves", doc: "(0.99.4) Something asked for and not here yet -- a page's list, a guide, a search --: while it is not ready, lines pale lines a light passes along where it will be; past timeoutMs the words that it is taking long (\"what is taking long\", \"It is taking long\") and Try Again, whose press is wsRetry (the wait begun again). key names the wait.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "ready", typ: "bool", default: "", kind: kBool), Param(name: "timeoutMs", typ: "int", default: "15000", kind: kInt), Param(name: "lines", typ: "int", default: "3", kind: kInt), Param(name: "what", typ: "string", default: "\"\"", kind: kStr)], returns: "WaitState", call: c620_waitFor)
  controls.mgetOrPut("countUpAt", Control(name: "countUpAt", module: "dashboard", doc: "countUp for a number of your own id (idOf).")).overloads.add Overload(params: @[Param(name: "id", typ: "Id", default: "", kind: kInt), Param(name: "value", typ: "float", default: "", kind: kFloat), Param(name: "ms", typ: "int", default: "700", kind: kInt), Param(name: "decimals", typ: "int", default: "0", kind: kInt), Param(name: "suffix", typ: "string", default: "\"\"", kind: kStr)], returns: "lent string", call: c621_countUpAt)
  controls.mgetOrPut("countUp", Control(name: "countUp", module: "dashboard", doc: "(0.99.32) The text of value gliding to it -- from 0 the first time, then from the number shown to the new one -- with decimals and suffix (\"%\", \" GB\"): for text or drawTabular (its digits keep their places as they change). The text is kept, written only as the number shown changes: a frame at rest makes none. At once with less movement asked, and with the app left alone (liveMs). Each call is its ")).overloads.add Overload(params: @[Param(name: "value", typ: "float", default: "", kind: kFloat), Param(name: "ms", typ: "int", default: "700", kind: kInt), Param(name: "decimals", typ: "int", default: "0", kind: kInt), Param(name: "suffix", typ: "string", default: "\"\"", kind: kStr), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "untyped", call: c622_countUp)
  controls.mgetOrPut("beat", Control(name: "beat", module: "dashboard", doc: "(0.99.32) One beat of key starts now: pulse(key) goes from 1 to 0 -- a dot that beats as a value comes, a tile that flashes when its number changes.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr)], returns: "", call: c623_beat)
  controls.mgetOrPut("pulse", Control(name: "pulse", module: "dashboard", doc: "(0.99.32) The beat of key (beat) now: 1 as it starts, eased to 0 over ms -- frames asked only on its way; 0 before the first, with less movement asked and with the app left alone (liveMs). steps: in so many frames, not smoothly -- a monitor's beat each second that leaves it near rest (2: on, then half, then off).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "ms", typ: "int", default: "700", kind: kInt), Param(name: "steps", typ: "int", default: "0", kind: kInt)], returns: "float", call: c624_pulse)
  controls.mgetOrPut("cardFace", Control(name: "cardFace", module: "dashboard", doc: "(0.99.32) A card's face in r in the look now -- 3.1: white, a line round it, a shadow under it when it stands off; Gloss: off-white, a gray line round it; Glass: a card over the window, its soft shadow; Harmony: one flat color, its shadow only with an elevation (1 a card's, 2 floating). tint another face; pressed darker, as under a finger.")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "radius", typ: "float", default: "-1.0", kind: kFloat), Param(name: "tint", typ: "Color", default: "Color()", kind: kColor), Param(name: "elevation", typ: "int", default: "0", kind: kInt), Param(name: "pressed", typ: "bool", default: "false", kind: kBool)], returns: "", call: c625_cardFace)
  controls.mgetOrPut("cardTitleRow", Control(name: "cardTitleRow", module: "dashboard", doc: "(0.99.32) The line of the surfaceCard being drawn's title (cardTrailing's room).")).overloads.add Overload(params: @[], returns: "Rect", call: c626_cardTitleRow)
  controls.mgetOrPut("meterBar", Control(name: "meterBar", module: "dashboard", doc: "(0.99.32) A thin rounded bar frac (0..1) full, in color (the accent's), gliding to it when it changes: a tile's, a storage row's. h: its height (6 design pixels; 3.1's 8). name: a screen reader's (and RETRO_SCRIPT's).")).overloads.add Overload(params: @[Param(name: "frac", typ: "float", default: "", kind: kFloat), Param(name: "color", typ: "Color", default: "Color()", kind: kColor), Param(name: "h", typ: "int", default: "0", kind: kInt), Param(name: "name", typ: "string", default: "\"\"", kind: kStr), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "", call: c627_meterBar)
  controls.mgetOrPut("ringProgress", Control(name: "ringProgress", module: "dashboard", doc: "(0.99.32) A ring filled from the top as value goes from lo to hi, gliding to it; in its middle label (else the value's percent, counting up from 0 the first time: countUp) and caption under it (\"in use\"). inner: a second value, a thinner ring inside (swap beside memory), in innerColor. size: across, pixels (0: 160 design pixels); width: the ring's (0: a tenth of it). to and glow: the arc turning t")).overloads.add Overload(params: @[Param(name: "value", typ: "float", default: "", kind: kFloat), Param(name: "lo", typ: "float", default: "0.0", kind: kFloat), Param(name: "hi", typ: "float", default: "1.0", kind: kFloat), Param(name: "size", typ: "int", default: "0", kind: kInt), Param(name: "width", typ: "int", default: "0", kind: kInt), Param(name: "color", typ: "Color", default: "Color()", kind: kColor), Param(name: "inner", typ: "", default: "NaN", kind: kNone), Param(name: "innerColor", typ: "Color", default: "Color()", kind: kColor), Param(name: "label", typ: "string", default: "\"\"", kind: kStr), Param(name: "caption", typ: "string", default: "\"\"", kind: kStr), Param(name: "name", typ: "string", default: "\"\"", kind: kStr), Param(name: "countUp", typ: "bool", default: "true", kind: kBool), Param(name: "roundEnds", typ: "bool", default: "true", kind: kBool), Param(name: "to", typ: "Color", default: "Color()", kind: kColor), Param(name: "glow", typ: "int", default: "0", kind: kInt), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "Hit", call: c628_ringProgress)
  controls.mgetOrPut("statTile", Control(name: "statTile", module: "dashboard", doc: "(0.99.32) A tile of one number: label small at its top, value large under it (its digits in their places as it changes), a meterBar frac full at its foot (NaN: none) in color. As wide as its cell: three in a row([-1, -1, -1]), folding in an adaptive row.")).overloads.add Overload(params: @[Param(name: "label", typ: "string", default: "", kind: kStr), Param(name: "value", typ: "string", default: "", kind: kStr), Param(name: "frac", typ: "", default: "NaN", kind: kNone), Param(name: "color", typ: "Color", default: "Color()", kind: kColor), Param(name: "glyph", typ: "string", default: "\"\"", kind: kStr), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "", call: c629_statTile)
  controls.mgetOrPut("statTile", Control(name: "statTile", module: "dashboard", doc: "A tile of a number that glides to value as it changes (countUp), with decimals and suffix.")).overloads.add Overload(params: @[Param(name: "label", typ: "string", default: "", kind: kStr), Param(name: "value", typ: "float", default: "", kind: kFloat), Param(name: "decimals", typ: "int", default: "0", kind: kInt), Param(name: "suffix", typ: "string", default: "\"\"", kind: kStr), Param(name: "frac", typ: "", default: "NaN", kind: kNone), Param(name: "color", typ: "Color", default: "Color()", kind: kColor), Param(name: "glyph", typ: "string", default: "\"\"", kind: kStr), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "", call: c630_statTile)
  controls.mgetOrPut("legendDot", Control(name: "legendDot", module: "dashboard", doc: "(0.99.32) What a color of a chart is: a dot of color, title beside it, detail small under it -- each cut with \"...\" to its cell's width.")).overloads.add Overload(params: @[Param(name: "color", typ: "Color", default: "", kind: kColor), Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "detail", typ: "string", default: "\"\"", kind: kStr), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "", call: c631_legendDot)
  controls.mgetOrPut("trendChart", Control(name: "trendChart", module: "dashboard", doc: "(0.99.32) The last values (the newest at the right) on a fixed scale, lo to hi -- a small change stays small --: a line in color (the accent's), smooth through its points, a soft fill under it fading down (fill), grid light lines across, a dot on the newest. version grows by one with each value (a sample's number): the line glides left a step as it comes, as liveGraph's; -1 none. points: how many ")).overloads.add Overload(params: @[Param(name: "values", typ: "openArray[float]", default: "", kind: kFloats), Param(name: "lo", typ: "float", default: "0.0", kind: kFloat), Param(name: "hi", typ: "float", default: "100.0", kind: kFloat), Param(name: "version", typ: "int", default: "-1", kind: kInt), Param(name: "h", typ: "int", default: "0", kind: kInt), Param(name: "color", typ: "Color", default: "Color()", kind: kColor), Param(name: "smooth", typ: "bool", default: "true", kind: kBool), Param(name: "fill", typ: "bool", default: "true", kind: kBool), Param(name: "grid", typ: "int", default: "3", kind: kInt), Param(name: "points", typ: "int", default: "60", kind: kInt), Param(name: "name", typ: "string", default: "\"\"", kind: kStr), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "", call: c632_trendChart)
  controls.mgetOrPut("busyBar", Control(name: "busyBar", module: "dashboard", doc: "(0.99.32) An indeterminate bar while shown: a light crossing it, over and over, fading in and out as it comes and goes (it takes its room only then). 3.1: blocks crossing a sunk box; the phone looks: a capsule. Frames only while it can be seen; with less movement asked, a still part of it. name: a screen reader's.")).overloads.add Overload(params: @[Param(name: "shown", typ: "bool", default: "true", kind: kBool), Param(name: "h", typ: "int", default: "0", kind: kInt), Param(name: "color", typ: "Color", default: "Color()", kind: kColor), Param(name: "name", typ: "string", default: "\"Busy\"", kind: kStr), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "", call: c633_busyBar)
  controls.mgetOrPut("noticeCard", Control(name: "noticeCard", module: "dashboard", doc: "(0.99.32) A card that says something worth knowing: glyph in the color of its kind (info, success, warning, error), title bold beside it, text under it wrapped -- as tall as the text. Its face tinted faintly with the kind's color.")).overloads.add Overload(params: @[Param(name: "glyph", typ: "string", default: "", kind: kStr), Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "text", typ: "string", default: "", kind: kStr), Param(name: "kind", typ: "BannerKind", default: "bkInfo", kind: kEnum), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "", call: c634_noticeCard)
  controls.mgetOrPut("sidebarRect", Control(name: "sidebarRect", module: "shellparts", doc: "(0.99.32) Where the sidebar drawn last is (as it folds away: narrower, to 0) -- what is beside it starts at its right.")).overloads.add Overload(params: @[], returns: "Rect", call: c635_sidebarRect)
  controls.mgetOrPut("sidebarSwipe", Control(name: "sidebarSwipe", module: "shellparts", doc: "(0.99.32) In a sidebar, its pages -- a browser's spaces --: a finger's or the pointer's sideways swipe across it goes to the next or the one before, dots at its foot say which; true when page changed. Left and Right with Ctrl too.")).overloads.add Overload(params: @[Param(name: "page", typ: "var int", default: "", kind: kVInt), Param(name: "count", typ: "int", default: "", kind: kInt), Param(name: "key", typ: "string", default: "\"sidebar\"", kind: kStr)], returns: "bool", call: c636_sidebarSwipe)
  controls.mgetOrPut("sortableList", Control(name: "sortableList", module: "shellparts", doc: "(0.99.32) Rows in sections and folders, as a browser's tabs and an editor's files: a click or a tap chooses one (sel); a folder's chevron opens and closes it; a row dragged up or down goes there -- a folder with what is in it, into a folder when let go under an open one --; closable: a close button on the row under the pointer (and the chosen one). Up and Down move the choice with the focus; 0.99.")).overloads.add Overload(params: @[Param(name: "rows", typ: "var seq[SortRow]", default: "", kind: kNone), Param(name: "sel", typ: "var int", default: "", kind: kVInt), Param(name: "closable", typ: "bool", default: "false", kind: kBool), Param(name: "key", typ: "string", default: "\"sortable\"", kind: kStr)], returns: "SortEvent", call: nil)
  controls.mgetOrPut("commandPalette", Control(name: "commandPalette", module: "shellparts", doc: "(0.99.32) A palette over the window while open: one field, and under it what it finds of items -- tabs, history, commands, all together --, ranked by how well each matches what is typed (its letters in order, at its words' starts first) and by its weight. Up and Down move the choice, Enter or a click takes it: its index in items (and it closes); Enter with nothing found: -2, what is typed is the a")).overloads.add Overload(params: @[Param(name: "open", typ: "var bool", default: "", kind: kVBool), Param(name: "query", typ: "var string", default: "", kind: kVStr), Param(name: "items", typ: "openArray[PaletteItem]", default: "", kind: kNone), Param(name: "placeholder", typ: "string", default: "\"Search, or type an address\"", kind: kStr), Param(name: "rows", typ: "int", default: "8", kind: kInt), Param(name: "busy", typ: "bool", default: "false", kind: kBool), Param(name: "version", typ: "int", default: "0", kind: kInt)], returns: "int", call: nil)
  controls.mgetOrPut("tabIndex", Control(name: "tabIndex", module: "core", doc: "The next control's place in the order Tab goes, as HTML's tabindex: the controls given one come first, 1 before 2, then the others in the order they are drawn. For a window laid out in one order and read in another (a form in two columns read down each); Retro Designer writes them when its Tab order's numbers are dragged.row: tabIndex 1 edit first # (Tab: first, then last, then the city) tabIndex ")).overloads.add Overload(params: @[Param(name: "n", typ: "int", default: "", kind: kInt)], returns: "", call: c639_tabIndex)
  controls.mgetOrPut("accessName", Control(name: "accessName", module: "core", doc: "The name the next control is read by -- for a button with only an icon, a box with no label before it. (Labels name the control after them on their own.) (0.99.17) name is made only while a screen reader is on (accessOn): \"Line \" & $i made for each row each frame was the app's allocations at rest.")).overloads.add Overload(params: @[Param(name: "name", typ: "string", default: "", kind: kStr)], returns: "", call: c640_accessName)
  controls.mgetOrPut("accessNameOr", Control(name: "accessNameOr", module: "core", doc: "The name the next control is read by when no label before it names it (a search box by its placeholder).")).overloads.add Overload(params: @[Param(name: "name", typ: "string", default: "", kind: kStr)], returns: "", call: c641_accessNameOr)
  controls.mgetOrPut("space", Control(name: "space", module: "core", doc: "Empty space: down in a column, right in a row -- px logical pixels, or with scaled design pixels (as col's width and beginRow's widths are: space(16, scaled = true)). After a row's spring it is kept at the row's end too. In a row of widths space(0) is an empty cell: row([-1, 0]): space(0); button(\"OK\") puts OK at the row's end (as row: spring(); button(\"OK\") does).")).overloads.add Overload(params: @[Param(name: "px", typ: "int", default: "Gap", kind: kInt), Param(name: "scaled", typ: "bool", default: "false", kind: kBool)], returns: "", call: c642_space)
  controls.mgetOrPut("spring", Control(name: "spring", module: "core", doc: "In a row: the widgets after it go to the row's right end. In a column (the window, a pane, a col, a group): those after it go to the bottom of the room it has -- a button at a page's foot -- as tall as they were last frame (the first frame, a frame more).")).overloads.add Overload(params: @[], returns: "", call: c643_spring)
  controls.mgetOrPut("fontSample", Control(name: "fontSample", module: "textwidgets", doc: "text in a font, h screen pixels tall (kept: drawn once). A font whose file is very big (a CJK collection: tens of megabytes to read and make ready) is not read for it: the text is in the kit's letters.")).overloads.add Overload(params: @[Param(name: "family", typ: "string", default: "", kind: kStr), Param(name: "style", typ: "string", default: "", kind: kStr), Param(name: "text", typ: "string", default: "", kind: kStr), Param(name: "h", typ: "int", default: "", kind: kInt), Param(name: "color", typ: "", default: "0xFF000000'u32", kind: kNone)], returns: "Bitmap", call: c644_fontSample)
  controls.mgetOrPut("noteFontUsed", Control(name: "noteFontUsed", module: "textwidgets", doc: "family used now: the first of recentFonts.")).overloads.add Overload(params: @[Param(name: "family", typ: "string", default: "", kind: kStr)], returns: "", call: c645_noteFontUsed)
  controls.mgetOrPut("fontListOrder", Control(name: "fontListOrder", module: "textwidgets", doc: "The font families as a font list shows them: those used last (recentFonts, the ones there are), then every family from A to Z.")).overloads.add Overload(params: @[], returns: "seq[string]", call: c646_fontListOrder)
  controls.mgetOrPut("fontCombo", Control(name: "fontCombo", module: "textwidgets", doc: "A drop-down list of the font families (the system's and the built-in ones), each shown in its own letters: the ones used last first (recentFonts), then all of them from A to Z. A family picked becomes the first of the used ones.")).overloads.add Overload(params: @[Param(name: "family", typ: "var string", default: "", kind: kVStr), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c647_fontCombo)
  controls.mgetOrPut("fontStyleCombo", Control(name: "fontStyleCombo", module: "textwidgets", doc: "The styles of family (\"Regular\", \"Bold\"...), each in its letters.")).overloads.add Overload(params: @[Param(name: "family", typ: "string", default: "", kind: kStr), Param(name: "style", typ: "var string", default: "", kind: kVStr), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: c648_fontStyleCombo)
  controls.mgetOrPut("glyphPicker", Control(name: "glyphPicker", module: "textwidgets", doc: "Every glyph of a font's style (fontGlyphs), each drawn in it, in a grid that scrolls (h high; 0: down to the bottom; cell: each cell's side, 0 for 32): a click on one picks it (picked, true) -- type picked.text with picked.feature on (withFeature) and the text has it, whether a character has it (U+FDF2, a logo in the private area) or the font makes it (the Allah ligature from الله, \"ffi\", a stylis")).overloads.add Overload(params: @[Param(name: "family", typ: "string", default: "", kind: kStr), Param(name: "style", typ: "string", default: "", kind: kStr), Param(name: "picked", typ: "var FontGlyph", default: "", kind: kNone), Param(name: "h", typ: "int", default: "0", kind: kInt), Param(name: "cell", typ: "int", default: "0", kind: kInt)], returns: "bool", call: nil)
  controls.mgetOrPut("`&lt;`", Control(name: "`&lt;`", module: "richedit", doc: "a comes before b.")).overloads.add Overload(params: @[Param(name: "a", typ: "RichPos", default: "", kind: kNone), Param(name: "b", typ: "RichPos", default: "", kind: kNone)], returns: "bool", call: nil)
  controls.mgetOrPut("`&lt;=`", Control(name: "`&lt;=`", module: "richedit", doc: "a comes before b or is b.")).overloads.add Overload(params: @[Param(name: "a", typ: "RichPos", default: "", kind: kNone), Param(name: "b", typ: "RichPos", default: "", kind: kNone)], returns: "bool", call: nil)
  controls.mgetOrPut("richEdit", Control(name: "richEdit", module: "richedit", doc: "The rich text editor, height pixels high (-1: the height left in the window), bound to d: true when its text (or its formatting) changed this frame. placeholder shows while it is empty; key tells editors of the same document apart. Its menu (a right click, a long press): Undo, Cut, Copy, Paste, Link, Select all. In a right-to-left interface each paragraph keeps its own direction (Arabic at the rig")).overloads.add Overload(params: @[Param(name: "d", typ: "var RichDoc", default: "", kind: kNone), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "placeholder", typ: "string", default: "\"\"", kind: kStr), Param(name: "enabled", typ: "bool", default: "true", kind: kBool)], returns: "bool", call: nil)
  controls.mgetOrPut("richToolbar", Control(name: "richToolbar", module: "richedit", doc: "A row of formatting buttons for d's editor: bold, italic, underline, strikethrough, monospace, the text color and size, bullets, numbers, a quote, indents, alignment, a link (asked for in a small dialog) and plain text again; pressed for what the caret has. compact (phones): the most used ones, the rest in a \"more\" menu.")).overloads.add Overload(params: @[Param(name: "d", typ: "var RichDoc", default: "", kind: kNone), Param(name: "compact", typ: "bool", default: "false", kind: kBool)], returns: "", call: nil)
  controls.mgetOrPut("richFromHtml", Control(name: "richFromHtml", module: "richedit", doc: "A document from a mail's HTML: paragraphs (p, div, br), bold, italic, underline, strike, font and span styles (color, size, weight, family), links, lists (nested), quotes, headings, preformatted text; anything else gives its text, scripts and styles nothing. Never raises.")).overloads.add Overload(params: @[Param(name: "html", typ: "string", default: "", kind: kStr)], returns: "RichDoc", call: c654_richFromHtml)
  controls.mgetOrPut("`[]`", Control(name: "`[]`", module: "qrcode", doc: "The module in column x, row y is dark (outside the code: light).")).overloads.add Overload(params: @[Param(name: "q", typ: "QrCode", default: "", kind: kNone), Param(name: "x", typ: "int", default: "", kind: kInt), Param(name: "y", typ: "int", default: "", kind: kInt)], returns: "bool", call: nil)
  controls.mgetOrPut("qrBitmap", Control(name: "qrBitmap", module: "qrcode", doc: "The code as a picture: scale pixels a module, border modules of quiet zone (light) around it (4 is what the standard asks).")).overloads.add Overload(params: @[Param(name: "q", typ: "QrCode", default: "", kind: kNone), Param(name: "scale", typ: "int", default: "4", kind: kInt), Param(name: "border", typ: "int", default: "4", kind: kInt), Param(name: "dark", typ: "Color", default: "color(0, 0, 0)", kind: kColor), Param(name: "light", typ: "Color", default: "color(255, 255, 255)", kind: kColor)], returns: "Bitmap", call: nil)
  controls.mgetOrPut("qrDecodeModules", Control(name: "qrDecodeModules", module: "qrcode", doc: "The text of a QR code's modules, size x size, row by row (true: dark) -- as qrRead reads them from a picture; ok false when they don't make a code (too damaged).")).overloads.add Overload(params: @[Param(name: "dark", typ: "openArray[bool]", default: "", kind: kNone), Param(name: "size", typ: "int", default: "", kind: kInt), Param(name: "mended", typ: "var int", default: "", kind: kVInt)], returns: "tuple[ok: bool, text: string, version: int, ecc: QrEcc]", call: nil)
  controls.mgetOrPut("qrRead", Control(name: "qrRead", module: "qrcode", doc: "The QR codes in the picture b -- a camera's, a screenshot, a scan -- read: what each says, where it is. Upright or turned any way, in perspective, a little damaged (as much as its level of error correction mends). At most most of them.")).overloads.add Overload(params: @[Param(name: "b", typ: "Bitmap", default: "", kind: kNone), Param(name: "most", typ: "int", default: "4", kind: kInt)], returns: "seq[QrRead]", call: nil)
  controls.mgetOrPut("pdfPreview", Control(name: "pdfPreview", module: "pdfview", doc: "The first page of a PDF (or an .ai) drawn to fit maxW x maxH; nil when it is not one.")).overloads.add Overload(params: @[Param(name: "path", typ: "string", default: "", kind: kStr), Param(name: "maxW", typ: "int", default: "512", kind: kInt), Param(name: "maxH", typ: "int", default: "512", kind: kInt)], returns: "Bitmap", call: c659_pdfPreview)
  controls.mgetOrPut("openPdfView", Control(name: "openPdfView", module: "pdfview", doc: "Opens the PDF path to read (its pages are drawn when shown). Raises PdfError when it is not one or is damaged past reading, IOError when it cannot be read.")).overloads.add Overload(params: @[Param(name: "path", typ: "string", default: "", kind: kStr)], returns: "PdfView", call: c660_openPdfView)
  controls.mgetOrPut("pdfView", Control(name: "pdfView", module: "pdfview", doc: "The pages of v one under another on a gray ground, each drawn at the size it is shown (while it is being drawn, the one drawn before, or a blank page). The wheel and the scroll bars (a finger) move along; Ctrl + the wheel zooms; a double click (a double tap) goes between as wide as the view and twice that. With the focus: Page Up / Down, Space, Home, End, the arrows, + / - / 0 (as wide as the view")).overloads.add Overload(params: @[Param(name: "v", typ: "PdfView", default: "", kind: kNone), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt)], returns: "PdfViewEvent", call: nil)
  controls.mgetOrPut("osmTiles", Control(name: "osmTiles", module: "tilemap", doc: "OpenStreetMap's own map (its servers are for light use; your app's name goes with each request: tileAgent).")).overloads.add Overload(params: @[], returns: "TileSource", call: c662_osmTiles)
  controls.mgetOrPut("openTopoMap", Control(name: "openTopoMap", module: "tilemap", doc: "OpenTopoMap: heights, contour lines, paths (to zoom 17).")).overloads.add Overload(params: @[], returns: "TileSource", call: c663_openTopoMap)
  controls.mgetOrPut("cartoTiles", Control(name: "cartoTiles", module: "tilemap", doc: "CARTO's basemaps: \"light_all\" (Positron), \"dark_all\" (Dark Matter), \"rastertiles/voyager\" (Voyager); their _nolabels and _only_labels.")).overloads.add Overload(params: @[Param(name: "style", typ: "string", default: "\"light_all\"", kind: kStr)], returns: "TileSource", call: c664_cartoTiles)
  controls.mgetOrPut("googleTiles", Control(name: "googleTiles", module: "tilemap", doc: "Google's Map Tiles API (2D tiles): mapType \"roadmap\", \"satellite\" or \"terrain\"; a key with the Map Tiles API enabled.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "mapType", typ: "string", default: "\"roadmap\"", kind: kStr), Param(name: "language", typ: "string", default: "\"en-US\"", kind: kStr), Param(name: "region", typ: "string", default: "\"US\"", kind: kStr)], returns: "TileSource", call: c665_googleTiles)
  controls.mgetOrPut("azureTiles", Control(name: "azureTiles", module: "tilemap", doc: "Azure Maps (Render, Get Map Tile): \"microsoft.base.road\", \"microsoft.base.darkgrey\", \"microsoft.imagery\", \"microsoft.base.hybrid.road\"...")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "tileset", typ: "string", default: "\"microsoft.base.road\"", kind: kStr), Param(name: "language", typ: "string", default: "\"\"", kind: kStr)], returns: "TileSource", call: c666_azureTiles)
  controls.mgetOrPut("mapboxTiles", Control(name: "mapboxTiles", module: "tilemap", doc: "Mapbox's styles as pictures: \"mapbox/streets-v12\", \"mapbox/outdoors-v12\", \"mapbox/light-v11\", \"mapbox/dark-v11\", \"mapbox/satellite-streets-v12\" or a style of your own (\"you/abc123\").")).overloads.add Overload(params: @[Param(name: "token", typ: "string", default: "", kind: kStr), Param(name: "style", typ: "string", default: "\"mapbox/streets-v12\"", kind: kStr)], returns: "TileSource", call: c667_mapboxTiles)
  controls.mgetOrPut("mapboxVector", Control(name: "mapboxVector", module: "tilemap", doc: "Mapbox Streets v8 as vector tiles, drawn by the kit in style.")).overloads.add Overload(params: @[Param(name: "token", typ: "string", default: "", kind: kStr), Param(name: "style", typ: "", default: "classicStyle()", kind: kNone)], returns: "TileSource", call: c668_mapboxVector)
  controls.mgetOrPut("hereTiles", Control(name: "hereTiles", module: "tilemap", doc: "HERE's Raster Tile API: \"explore.day\", \"explore.night\", \"lite.day\", \"satellite.day\", \"explore.satellite.day\", \"logistics.day\"...")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "style", typ: "string", default: "\"explore.day\"", kind: kStr)], returns: "TileSource", call: c669_hereTiles)
  controls.mgetOrPut("mapTilerTiles", Control(name: "mapTilerTiles", module: "tilemap", doc: "MapTiler's maps as pictures: \"streets-v2\", \"outdoor-v2\", \"basic-v2\", \"bright-v2\", \"satellite\", \"topo-v2\", \"dataviz\"...")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "map", typ: "string", default: "\"streets-v2\"", kind: kStr)], returns: "TileSource", call: c670_mapTilerTiles)
  controls.mgetOrPut("mapTilerVector", Control(name: "mapTilerVector", module: "tilemap", doc: "MapTiler's vector tiles (OpenMapTiles), drawn by the kit in style.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "style", typ: "", default: "classicStyle()", kind: kNone)], returns: "TileSource", call: c671_mapTilerVector)
  controls.mgetOrPut("protomapsVector", Control(name: "protomapsVector", module: "tilemap", doc: "Protomaps' basemap (its API; or a .pmtiles file of it: pmtilesSource).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "style", typ: "", default: "classicStyle()", kind: kNone)], returns: "TileSource", call: c672_protomapsVector)
  controls.mgetOrPut("esriTiles", Control(name: "esriTiles", module: "tilemap", doc: "Esri's (ArcGIS) basemaps: \"World_Street_Map\", \"World_Imagery\", \"World_Topo_Map\", \"World_Terrain_Base\"...; with a token of your ArcGIS account, through its basemap service.")).overloads.add Overload(params: @[Param(name: "service", typ: "string", default: "\"World_Street_Map\"", kind: kStr), Param(name: "token", typ: "string", default: "\"\"", kind: kStr)], returns: "TileSource", call: c673_esriTiles)
  controls.mgetOrPut("tomTomTiles", Control(name: "tomTomTiles", module: "tilemap", doc: "TomTom's Map Display API: layer \"basic\", \"hybrid\" or \"labels\", style \"main\" or \"night\".")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "layer", typ: "string", default: "\"basic\"", kind: kStr), Param(name: "style", typ: "string", default: "\"main\"", kind: kStr)], returns: "TileSource", call: c674_tomTomTiles)
  controls.mgetOrPut("stadiaTiles", Control(name: "stadiaTiles", module: "tilemap", doc: "Stadia Maps: \"alidade_smooth\", \"alidade_smooth_dark\", \"outdoors\", \"osm_bright\", \"stamen_toner\", \"stamen_terrain\" (a key, or your app's web address registered with them).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "style", typ: "string", default: "\"alidade_smooth\"", kind: kStr)], returns: "TileSource", call: c675_stadiaTiles)
  controls.mgetOrPut("amapTiles", Control(name: "amapTiles", module: "tilemap", doc: "AMap (Gaode) of China: its streets, or satellite pictures; GCJ-02.")).overloads.add Overload(params: @[Param(name: "satellite", typ: "bool", default: "false", kind: kBool), Param(name: "language", typ: "string", default: "\"zh_cn\"", kind: kStr)], returns: "TileSource", call: c676_amapTiles)
  controls.mgetOrPut("tencentTiles", Control(name: "tencentTiles", module: "tilemap", doc: "Tencent's map of China; GCJ-02.")).overloads.add Overload(params: @[], returns: "TileSource", call: c677_tencentTiles)
  controls.mgetOrPut("tiandituTiles", Control(name: "tiandituTiles", module: "tilemap", doc: "Tianditu, China's national map (CGCS2000, as GPS): layer \"vec\" (streets), \"img\" (satellite), \"ter\" (terrain); their names over them are the \"cva\", \"cia\", \"cta\" layers.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "layer", typ: "string", default: "\"vec\"", kind: kStr)], returns: "TileSource", call: c678_tiandituTiles)
  controls.mgetOrPut("pmtilesSource", Control(name: "pmtilesSource", module: "tilemap", doc: "A PMTiles archive (a file, or its web address: read in pieces), raster or vector as it holds.")).overloads.add Overload(params: @[Param(name: "path", typ: "string", default: "", kind: kStr), Param(name: "style", typ: "", default: "classicStyle()", kind: kNone), Param(name: "attribution", typ: "string", default: "\"© OpenStreetMap contributors\"", kind: kStr)], returns: "TileSource", call: c679_pmtilesSource)
  controls.mgetOrPut("mbtilesSource", Control(name: "mbtilesSource", module: "tilemap", doc: "An MBTiles file, raster or vector as it holds.")).overloads.add Overload(params: @[Param(name: "path", typ: "string", default: "", kind: kStr), Param(name: "style", typ: "", default: "classicStyle()", kind: kNone), Param(name: "attribution", typ: "string", default: "\"© OpenStreetMap contributors\"", kind: kStr)], returns: "TileSource", call: c680_mbtilesSource)
  controls.mgetOrPut("folderSource", Control(name: "folderSource", module: "tilemap", doc: "Tiles in folders of your own: dir/z/x/y.ext (what a tile tool writes; \"pbf\" for vector tiles).")).overloads.add Overload(params: @[Param(name: "dir", typ: "string", default: "", kind: kStr), Param(name: "ext", typ: "string", default: "\"png\"", kind: kStr), Param(name: "maxZoom", typ: "int", default: "18", kind: kInt), Param(name: "attribution", typ: "string", default: "\"\"", kind: kStr)], returns: "TileSource", call: c681_folderSource)
  controls.mgetOrPut("tileJsonSource", Control(name: "tileJsonSource", module: "tilemap", doc: "A TileJSON's tiles (OpenFreeMap: \"https://tiles.openfreemap.org/planet\"; a tile server's). Waits for it.")).overloads.add Overload(params: @[Param(name: "url", typ: "string", default: "", kind: kStr), Param(name: "style", typ: "", default: "classicStyle()", kind: kNone)], returns: "TileSource", call: c682_tileJsonSource)
  controls.mgetOrPut("mapKitPage", Control(name: "mapKitPage", module: "tilemap", doc: "A page with Apple's map (MapKit JS) for webView: token a MapKit JS token of your Apple developer account; the map around lat, lon, zoomMeters across.")).overloads.add Overload(params: @[Param(name: "token", typ: "string", default: "", kind: kStr), Param(name: "lat", typ: "float", default: "", kind: kFloat), Param(name: "lon", typ: "float", default: "", kind: kFloat), Param(name: "zoomMeters", typ: "float", default: "5000.0", kind: kFloat)], returns: "string", call: c683_mapKitPage)
  controls.mgetOrPut("googleMapsPage", Control(name: "googleMapsPage", module: "tilemap", doc: "A page with Google's own JavaScript map for webView (a key with the Maps JavaScript API enabled).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "lat", typ: "float", default: "", kind: kFloat), Param(name: "lon", typ: "float", default: "", kind: kFloat), Param(name: "zoom", typ: "int", default: "12", kind: kInt)], returns: "string", call: c684_googleMapsPage)
  controls.mgetOrPut("quadkey", Control(name: "quadkey", module: "tilemap", doc: "A tile's quadkey (Bing's and Azure's numbering).")).overloads.add Overload(params: @[Param(name: "z", typ: "int", default: "", kind: kInt), Param(name: "x", typ: "int", default: "", kind: kInt), Param(name: "y", typ: "int", default: "", kind: kInt)], returns: "string", call: c685_quadkey)
  controls.mgetOrPut("tileUrl", Control(name: "tileUrl", module: "tilemap", doc: "The address of tile z/x/y of s (dense: the one with twice the pixels).")).overloads.add Overload(params: @[Param(name: "s", typ: "TileSource", default: "", kind: kNone), Param(name: "z", typ: "int", default: "", kind: kInt), Param(name: "x", typ: "int", default: "", kind: kInt), Param(name: "y", typ: "int", default: "", kind: kInt), Param(name: "dense", typ: "bool", default: "false", kind: kBool)], returns: "string", call: nil)
  controls.mgetOrPut("loadingTiles", Control(name: "loadingTiles", module: "tilemap", doc: "Tiles asked for and not yet come.")).overloads.add Overload(params: @[], returns: "int", call: c687_loadingTiles)
  controls.mgetOrPut("clearTileCache", Control(name: "clearTileCache", module: "tilemap", doc: "Forgets the tiles kept in memory (and on the disk with disk).")).overloads.add Overload(params: @[Param(name: "disk", typ: "bool", default: "false", kind: kBool)], returns: "", call: c688_clearTileCache)
  controls.mgetOrPut("fitBounds", Control(name: "fitBounds", module: "tilemap", doc: "Shows the area from south, west to north, east (degrees) as large as the map shows it (done when it is next drawn).")).overloads.add Overload(params: @[Param(name: "m", typ: "var TileMapState", default: "", kind: kNone), Param(name: "south", typ: "float", default: "", kind: kFloat), Param(name: "west", typ: "float", default: "", kind: kFloat), Param(name: "north", typ: "float", default: "", kind: kFloat), Param(name: "east", typ: "float", default: "", kind: kFloat)], returns: "", call: nil)
  controls.mgetOrPut("fitPoints", Control(name: "fitPoints", module: "tilemap", doc: "Shows all of points (a route, the markers).")).overloads.add Overload(params: @[Param(name: "m", typ: "var TileMapState", default: "", kind: kNone), Param(name: "points", typ: "openArray[LatLon]", default: "", kind: kNone)], returns: "", call: nil)
  controls.mgetOrPut("centerOn", Control(name: "centerOn", module: "tilemap", doc: "Moves the view to lat, lon (and zoom when given).")).overloads.add Overload(params: @[Param(name: "m", typ: "var TileMapState", default: "", kind: kNone), Param(name: "lat", typ: "float", default: "", kind: kFloat), Param(name: "lon", typ: "float", default: "", kind: kFloat), Param(name: "zoom", typ: "float", default: "-1.0", kind: kFloat)], returns: "", call: nil)
  controls.mgetOrPut("metersPerPixel", Control(name: "metersPerPixel", module: "tilemap", doc: "How many meters a design pixel covers at the middle of the view.")).overloads.add Overload(params: @[Param(name: "m", typ: "TileMapState", default: "", kind: kNone)], returns: "float", call: nil)
  controls.mgetOrPut("tileMap", Control(name: "tileMap", module: "tilemap", doc: "The map of src, height pixels high (-1: the room left), as wide as the space it is in; overlays drawn over it (labels, sea marks, rain), shapes and markers over them. Drag to move it; the wheel, a double click, two fingers, + / - (with the focus) or its buttons zoom; arrows move it. clicked reports a click or a tap and where.")).overloads.add Overload(params: @[Param(name: "m", typ: "var TileMapState", default: "", kind: kNone), Param(name: "src", typ: "TileSource", default: "", kind: kNone), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "markers", typ: "openArray[MapMarker]", default: "[]", kind: kNone), Param(name: "shapes", typ: "openArray[MapShape]", default: "[]", kind: kNone), Param(name: "overlays", typ: "openArray[TileSource]", default: "[]", kind: kNone), Param(name: "showScale", typ: "bool", default: "true", kind: kBool), Param(name: "showZoom", typ: "bool", default: "true", kind: kBool), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "TileMapEvent", call: nil)
  controls.mgetOrPut("mapPointOf", Control(name: "mapPointOf", module: "tilemap", doc: "Where p is drawn in the last tileMap of m (logical pixels).")).overloads.add Overload(params: @[Param(name: "m", typ: "TileMapState", default: "", kind: kNone), Param(name: "src", typ: "TileSource", default: "", kind: kNone), Param(name: "p", typ: "LatLon", default: "", kind: kNone)], returns: "tuple[x, y: int]", call: nil)
  controls.mgetOrPut("tilesIn", Control(name: "tilesIn", module: "tilemap", doc: "How many tiles an area has from minZoom to maxZoom.")).overloads.add Overload(params: @[Param(name: "south", typ: "float", default: "", kind: kFloat), Param(name: "west", typ: "float", default: "", kind: kFloat), Param(name: "north", typ: "float", default: "", kind: kFloat), Param(name: "east", typ: "float", default: "", kind: kFloat), Param(name: "minZoom", typ: "int", default: "", kind: kInt), Param(name: "maxZoom", typ: "int", default: "", kind: kInt)], returns: "int", call: c695_tilesIn)
  controls.mgetOrPut("keepArea", Control(name: "keepArea", module: "tilemap", doc: "Fetches an area's tiles into the disk cache, for a map that works without the network (a car, a kiosk); \"\" when it was asked, else why not. OpenStreetMap's own servers do not allow it (their rule): take a service that does, or a .pmtiles file of the area.")).overloads.add Overload(params: @[Param(name: "src", typ: "TileSource", default: "", kind: kNone), Param(name: "south", typ: "float", default: "", kind: kFloat), Param(name: "west", typ: "float", default: "", kind: kFloat), Param(name: "north", typ: "float", default: "", kind: kFloat), Param(name: "east", typ: "float", default: "", kind: kFloat), Param(name: "minZoom", typ: "int", default: "", kind: kInt), Param(name: "maxZoom", typ: "int", default: "", kind: kInt)], returns: "string", call: nil)
  controls.mgetOrPut("routeShape", Control(name: "routeShape", module: "tilemap", doc: "A route found by geo.route as a line on the map.")).overloads.add Overload(params: @[Param(name: "r", typ: "Route", default: "", kind: kNone), Param(name: "color", typ: "Color", default: "Color()", kind: kColor), Param(name: "width", typ: "float", default: "5.0", kind: kFloat), Param(name: "label", typ: "string", default: "\"\"", kind: kStr)], returns: "MapShape", call: nil)
  controls.mgetOrPut("geoJsonShapes", Control(name: "geoJsonShapes", module: "tilemap", doc: "The lines and areas of a GeoJSON text as shapes, its points as markers.")).overloads.add Overload(params: @[Param(name: "text", typ: "string", default: "", kind: kStr), Param(name: "color", typ: "Color", default: "Color()", kind: kColor), Param(name: "fill", typ: "Color", default: "Color()", kind: kColor)], returns: "tuple[shapes: seq[MapShape], markers: seq[MapMarker]]", call: c698_geoJsonShapes)
  controls.mgetOrPut("readGltf", Control(name: "readGltf", module: "gltf", doc: "A model from glTF's JSON text, its binary chunk (.glb) and the folder its files are in; GltfError when it cannot be read.")).overloads.add Overload(params: @[Param(name: "json", typ: "string", default: "", kind: kStr), Param(name: "bin", typ: "string", default: "\"\"", kind: kStr), Param(name: "baseDir", typ: "string", default: "\"\"", kind: kStr)], returns: "Scene3", call: c699_readGltf)
  controls.mgetOrPut("readGlb", Control(name: "readGlb", module: "gltf", doc: "A model from the bytes of a .glb file.")).overloads.add Overload(params: @[Param(name: "data", typ: "string", default: "", kind: kStr), Param(name: "baseDir", typ: "string", default: "\"\"", kind: kStr)], returns: "Scene3", call: c700_readGlb)
  controls.mgetOrPut("loadGltf", Control(name: "loadGltf", module: "gltf", doc: "The model in path (.glb or .gltf); GltfError when it cannot be read, IOError when the file cannot.")).overloads.add Overload(params: @[Param(name: "path", typ: "string", default: "", kind: kStr)], returns: "Scene3", call: c701_loadGltf)
  controls.mgetOrPut("blendToGlb", Control(name: "blendToGlb", module: "gltf", doc: "Turns a .blend into a .glb with Blender (in the background, its clips with it); the .glb's path, \"\" when Blender is not there or could not. glb \"\": beside the .blend, made again only when the .blend is newer.")).overloads.add Overload(params: @[Param(name: "blend", typ: "string", default: "", kind: kStr), Param(name: "glb", typ: "string", default: "\"\"", kind: kStr)], returns: "string", call: c702_blendToGlb)
  controls.mgetOrPut("loadModel3", Control(name: "loadModel3", module: "gltf", doc: "Any model as a scene: .glb, .gltf, .blend (through Blender), and .obj, .stl (one mesh, centered, 2 units across).")).overloads.add Overload(params: @[Param(name: "path", typ: "string", default: "", kind: kStr)], returns: "Scene3", call: c703_loadModel3)
  controls.mgetOrPut("toGlb", Control(name: "toGlb", module: "gltf", doc: "The scene as a .glb: its meshes, their materials' colors (no pictures), its nodes and clips.")).overloads.add Overload(params: @[Param(name: "scene", typ: "Scene3", default: "", kind: kNone)], returns: "string", call: nil)
  controls.mgetOrPut("cameras", Control(name: "cameras", module: "capture", doc: "The cameras the system has.")).overloads.add Overload(params: @[], returns: "seq[CameraInfo]", call: c705_cameras)
  controls.mgetOrPut("cameraView", Control(name: "cameraView", module: "capture", doc: "The camera's live picture, as large as fits, height pixels high (-1: the room left). camera: one of cameras() (\"\"): the first, or one that looks facing). mirror: shown as in a mirror (a front camera). The camera is on while the view is drawn, and off once it is not. touch: two fingers zoom, a tap focuses there (where the camera can: cameraCaps).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "camera", typ: "string", default: "\"\"", kind: kStr), Param(name: "facing", typ: "CameraFacing", default: "cfAny", kind: kEnum), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "mirror", typ: "bool", default: "false", kind: kBool), Param(name: "touch", typ: "bool", default: "true", kind: kBool)], returns: "CameraEvent", call: c706_cameraView)
  controls.mgetOrPut("cameraPhoto", Control(name: "cameraPhoto", module: "capture", doc: "Saves a photo to path: on a phone (Android) a JPEG at the sensor's whole size, with the flash and the zoom set; elsewhere the camera's next picture (JPEG; PNG by its extension). CameraEvent.photo says when it is there.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "path", typ: "string", default: "", kind: kStr)], returns: "", call: c707_cameraPhoto)
  controls.mgetOrPut("cameraCaps", Control(name: "cameraCaps", module: "capture", doc: "What the camera of the view key lets the app set (all 0 until it is open, and where nothing can be).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "CameraCaps", call: c708_cameraCaps)
  controls.mgetOrPut("cameraZoom", Control(name: "cameraZoom", module: "capture", doc: "Zooms the camera: 1 none, 2 twice as near; under 1 a wider lens where the phone has one (kept in cameraCaps' range).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "zoom", typ: "float", default: "", kind: kFloat)], returns: "", call: c709_cameraZoom)
  controls.mgetOrPut("cameraFlash", Control(name: "cameraFlash", module: "capture", doc: "The flash, for the photos (cflTorch: on now, as a torch).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "flash", typ: "CameraFlash", default: "", kind: kEnum)], returns: "", call: c710_cameraFlash)
  controls.mgetOrPut("cameraFocus", Control(name: "cameraFocus", module: "capture", doc: "Focuses (and measures the light) at x, y in the picture (0..1 of cameraFrame's width and height); a negative x: by itself again. (A tap on the view does it.)")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "x", typ: "float", default: "", kind: kFloat), Param(name: "y", typ: "float", default: "", kind: kFloat)], returns: "", call: c711_cameraFocus)
  controls.mgetOrPut("cameraExposure", Control(name: "cameraExposure", module: "capture", doc: "Brighter (more than 0) or darker, in EV (cameraCaps' range).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "ev", typ: "float", default: "", kind: kFloat)], returns: "", call: c712_cameraExposure)
  controls.mgetOrPut("cameraFrame", Control(name: "cameraFrame", module: "capture", doc: "The camera's latest picture (nil: none yet), to read it: a barcode, a face. Not to be changed.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "Bitmap", call: c713_cameraFrame)
  controls.mgetOrPut("cameraRecord", Control(name: "cameraRecord", module: "capture", doc: "Records the camera into the video path (MP4, H.264, 30 pictures a second, by retroui/media's writer) until cameraStop; false when the camera shows nothing yet or no writer is there.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "path", typ: "string", default: "", kind: kStr)], returns: "bool", call: c714_cameraRecord)
  controls.mgetOrPut("cameraStop", Control(name: "cameraStop", module: "capture", doc: "Ends the recording cameraRecord started; CameraEvent.saved says when the video is written.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "", call: c715_cameraStop)
  controls.mgetOrPut("cameraClose", Control(name: "cameraClose", module: "capture", doc: "Lets the camera go now (it goes by itself once its view is not drawn).")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "", call: c716_cameraClose)
  controls.mgetOrPut("recordSound", Control(name: "recordSound", module: "capture", doc: "Records the microphone into path until stopRecordingSound: a WAV file (16-bit, 44.1 kHz, mono) on Linux and Windows; on Android, iOS and macOS the system's recorder writes it (AAC in an .m4a by its extension, else WAV). False when there is no microphone (or the user said no).")).overloads.add Overload(params: @[Param(name: "path", typ: "string", default: "", kind: kStr)], returns: "bool", call: c717_recordSound)
  controls.mgetOrPut("stopRecordingSound", Control(name: "stopRecordingSound", module: "capture", doc: "Ends the recording recordSound started and writes it; how long it is in milliseconds (0: not known, -1: it could not be written).")).overloads.add Overload(params: @[], returns: "int", call: c718_stopRecordingSound)
  controls.mgetOrPut("recordingSound", Control(name: "recordingSound", module: "capture", doc: "The microphone records.")).overloads.add Overload(params: @[], returns: "bool", call: c719_recordingSound)
  controls.mgetOrPut("soundLevel", Control(name: "soundLevel", module: "capture", doc: "How loud the microphone is now, 0..1 (a meter; 0 when not recording).")).overloads.add Overload(params: @[], returns: "float", call: c720_soundLevel)
  controls.mgetOrPut("mediaSessionBusName", Control(name: "mediaSessionBusName", module: "mediasession", doc: "The bus name the app's controls have on D-Bus (\"\" before setNowPlaying): playerctl -p NAME, tests.")).overloads.add Overload(params: @[], returns: "string", call: c721_mediaSessionBusName)
  controls.mgetOrPut("setNowPlaying", Control(name: "setNowPlaying", module: "mediasession", doc: "What the app plays, for the system's media controls; the controls' presses come in mediaKeys. Call it when it changes, or every frame: the system is told only what changed (a position that keeps time with the playing is not news).")).overloads.add Overload(params: @[Param(name: "np", typ: "NowPlaying", default: "", kind: kNone)], returns: "", call: nil)
  controls.mgetOrPut("mediaKeys", Control(name: "mediaKeys", module: "mediasession", doc: "What the system's media controls asked since the last frame (the lock screen, the media keys of a keyboard or a headset, the desktop's media applet). Empty (and nothing made) when nothing was pressed.")).overloads.add Overload(params: @[], returns: "seq[MediaKeyEvent]", call: c723_mediaKeys)
  controls.mgetOrPut("canSeeSessions", Control(name: "canSeeSessions", module: "mediasession", doc: "The other apps' media sessions can be read: on Android the user allowed the app \"Notification access\" (askToSeeSessions; an APK made with retroapk --media-sessions); on Linux and BSD a session bus (MPRIS); Windows 10 (1809) and later (0.99.11); elsewhere not (macOS, iOS, the web).")).overloads.add Overload(params: @[], returns: "bool", call: c724_canSeeSessions)
  controls.mgetOrPut("askToSeeSessions", Control(name: "askToSeeSessions", module: "mediasession", doc: "Android: opens the system's page where the user gives the app \"Notification access\" (it reads no notification: the system gives the media sessions only to such an app).")).overloads.add Overload(params: @[], returns: "", call: c725_askToSeeSessions)
  controls.mgetOrPut("mediaSessions", Control(name: "mediaSessions", module: "mediasession", doc: "The media sessions of the other apps now -- a music app, a podcast, a video in a browser -- each with what plays, where it is and the buttons it takes: Android (its listener, the user allowed: canSeeSessions), Linux and BSD (MPRIS players on the session bus) and Windows 10 and later (0.99.11: the system's media sessions -- no app's own buttons, no volume); empty elsewhere. It asks the system each ")).overloads.add Overload(params: @[], returns: "seq[MediaSession]", call: c726_mediaSessions)
  controls.mgetOrPut("sessionArt", Control(name: "sessionArt", module: "mediasession", doc: "The session's picture, its file's bytes (a PNG or a JPEG: pictureFromBytes of retroui/imaging, 0.99.17); \"\" when it has none or it is on the web (Linux: artUrl, for the app to fetch). Windows: read from the system each time (keep it while the title is the same).")).overloads.add Overload(params: @[Param(name: "s", typ: "MediaSession", default: "", kind: kNone)], returns: "string", call: nil)
  controls.mgetOrPut("pressSession", Control(name: "pressSession", module: "mediasession", doc: "Presses one of the session's buttons: play, pause, play or pause, stop, next, previous; mkSeekTo goes to ms, mkSeekBy on (or back) by ms.")).overloads.add Overload(params: @[Param(name: "s", typ: "MediaSession", default: "", kind: kNone), Param(name: "key", typ: "MediaKey", default: "", kind: kEnum), Param(name: "ms", typ: "int", default: "0", kind: kInt)], returns: "", call: nil)
  controls.mgetOrPut("sessionPositionNow", Control(name: "sessionPositionNow", module: "mediasession", doc: "Where the session is now: as it was read, on since then at its speed while it plays -- for a bar that moves between reads (0.87).")).overloads.add Overload(params: @[Param(name: "s", typ: "MediaSession", default: "", kind: kNone)], returns: "int", call: nil)
  controls.mgetOrPut("sessionAppIcon", Control(name: "sessionAppIcon", module: "mediasession", doc: "The playing app's icon, PNG bytes (pictureFromBytes, retroui/imaging); \"\" none (Android; 0.87).")).overloads.add Overload(params: @[Param(name: "s", typ: "MediaSession", default: "", kind: kNone)], returns: "string", call: nil)
  controls.mgetOrPut("sessionActionIcon", Control(name: "sessionActionIcon", module: "mediasession", doc: "The icon of one of the session's own buttons (MediaSession.actions: its id), PNG bytes, from the app's own pictures; \"\" none (Android; 0.87).")).overloads.add Overload(params: @[Param(name: "s", typ: "MediaSession", default: "", kind: kNone), Param(name: "action", typ: "string", default: "", kind: kStr)], returns: "string", call: nil)
  controls.mgetOrPut("openSessionApp", Control(name: "openSessionApp", module: "mediasession", doc: "Brings up the playing app -- its own page for what plays (Android), its window (Linux: MPRIS's Raise). 0.87.")).overloads.add Overload(params: @[Param(name: "s", typ: "MediaSession", default: "", kind: kNone)], returns: "bool", call: nil)
  controls.mgetOrPut("setSessionVolume", Control(name: "setSessionVolume", module: "mediasession", doc: "The session's own volume, 0 .. volumeMax (when canSetVolume). Android; 0.87.")).overloads.add Overload(params: @[Param(name: "s", typ: "MediaSession", default: "", kind: kNone), Param(name: "v", typ: "int", default: "", kind: kInt)], returns: "bool", call: nil)
  controls.mgetOrPut("pressSessionAction", Control(name: "pressSessionAction", module: "mediasession", doc: "Presses one of the session's own buttons (MediaSession.actions: its id). Android. (0.99.15) An id \"n:<i>\" is a button of the playing app's notification: its own intent sent. Another app's player, all from here (0.99.15: what Now Playing kept Java of its own for): its volume (setSessionVolume, volume, volumeMax), its app's icon (sessionAppIcon), its own buttons and its notification's (actions, pres")).overloads.add Overload(params: @[Param(name: "s", typ: "MediaSession", default: "", kind: kNone), Param(name: "action", typ: "string", default: "", kind: kStr)], returns: "", call: nil)
  controls.mgetOrPut("graphViewAt", Control(name: "graphViewAt", module: "forcegraph", doc: "graphView with an id of your own (idOf).")).overloads.add Overload(params: @[Param(name: "g", typ: "var ForceGraph", default: "", kind: kNone), Param(name: "id", typ: "Id", default: "", kind: kInt), Param(name: "h", typ: "int", default: "", kind: kInt), Param(name: "sel", typ: "var int", default: "", kind: kVInt), Param(name: "look", typ: "", default: "nlDot", kind: kNone)], returns: "GraphEvent", call: nil)
  controls.mgetOrPut("graphView", Control(name: "graphView", module: "forcegraph", doc: "A graph laid out by its forces, as wide as the room and h pixels high: links as lines, nodes as dots with their labels (nlDot) or as boxes (nlBox: a mind map), the whole of it fitted in the box. It moves until it settles, frames asked for only meanwhile. A node clicked is selected (sel); dragged, it stays where it is let go while it is held and the others make room. Each call is its own view, by w")).overloads.add Overload(params: @[Param(name: "g", typ: "var ForceGraph", default: "", kind: kNone), Param(name: "h", typ: "int", default: "", kind: kInt), Param(name: "sel", typ: "var int", default: "", kind: kVInt), Param(name: "look", typ: "", default: "nlDot", kind: kNone), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "GraphEvent", call: nil)
  controls.mgetOrPut("graphView", Control(name: "graphView", module: "forcegraph", doc: "graphView without a node kept selected.")).overloads.add Overload(params: @[Param(name: "g", typ: "var ForceGraph", default: "", kind: kNone), Param(name: "h", typ: "int", default: "", kind: kInt), Param(name: "look", typ: "", default: "nlDot", kind: kNone), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "GraphEvent", call: nil)
  controls.mgetOrPut("barcodeModules", Control(name: "barcodeModules", module: "barcode", doc: "The modules of the barcode of text (true: a bar), quiet zones not included; empty when text can't be written so. EAN and UPC take their digits without the check (it is added) or with it (it is checked).")).overloads.add Overload(params: @[Param(name: "kind", typ: "BarcodeKind", default: "", kind: kEnum), Param(name: "text", typ: "string", default: "", kind: kStr)], returns: "seq[bool]", call: c738_barcodeModules)
  controls.mgetOrPut("barcodeBitmap", Control(name: "barcodeBitmap", module: "barcode", doc: "A picture of the barcode of text, module pixels a module, height high, quiet modules of light either side (nil when text can't be written so).")).overloads.add Overload(params: @[Param(name: "kind", typ: "BarcodeKind", default: "", kind: kEnum), Param(name: "text", typ: "string", default: "", kind: kStr), Param(name: "module", typ: "int", default: "3", kind: kInt), Param(name: "height", typ: "int", default: "80", kind: kInt), Param(name: "quiet", typ: "int", default: "10", kind: kInt), Param(name: "dark", typ: "Color", default: "color(0, 0, 0)", kind: kColor), Param(name: "light", typ: "Color", default: "color(255, 255, 255)", kind: kColor)], returns: "Bitmap", call: c739_barcodeBitmap)
  controls.mgetOrPut("barcodeRead", Control(name: "barcodeRead", module: "barcode", doc: "The barcodes in the picture b read: across it or down it (it is turned a quarter for those), either way round -- rows through its middle tried until one reads. Each found once.")).overloads.add Overload(params: @[Param(name: "b", typ: "Bitmap", default: "", kind: kNone), Param(name: "kinds", typ: "set[BarcodeKind]", default: "{low(BarcodeKind) .. high(BarcodeKind)}", kind: kSet)], returns: "seq[BarcodeRead]", call: nil)
  controls.mgetOrPut("scannerView", Control(name: "scannerView", module: "scanner", doc: "The camera's picture (cameraView), height pixels high (-1: the room left), a guide in its middle; its frames read every every ms on a worker for QR codes (qr) and the barcodes asked. Returns a code the frame it is read -- once: the same code again only after three seconds away --, with a tap felt (haptic) and the guide lit green a moment.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "height", typ: "int", default: "-1", kind: kInt), Param(name: "qr", typ: "bool", default: "true", kind: kBool), Param(name: "barcodes", typ: "set[BarcodeKind]", default: "{low(BarcodeKind) .. high(BarcodeKind)}", kind: kSet), Param(name: "facing", typ: "CameraFacing", default: "cfBack", kind: kEnum), Param(name: "every", typ: "int", default: "250", kind: kInt)], returns: "ScanResult", call: c741_scannerView)
  controls.mgetOrPut("bringForward", Control(name: "bringForward", module: "device", doc: "The app's window in front of the others, made whole if it was minimized, and given the keyboard: what a second copy started does to the first (singleInstance), what a link or a notification that opens the app does. Windows, macOS and X11; on Wayland the window asks for attention only as its compositor lets it, and phones bring an app forward themselves.")).overloads.add Overload(params: @[], returns: "", call: c742_bringForward)
  controls.mgetOrPut("takeLink", Control(name: "takeLink", module: "device", doc: "A link the app was opened with -- or that came to it while it ran: a link of its scheme tapped in a message, a web page, another app (myapp://song/12) --, each once, the oldest first; \"\" when there is none. Ask each frame (it is cheap).")).overloads.add Overload(params: @[], returns: "string", call: c743_takeLink)
  controls.mgetOrPut("singleInstance", Control(name: "singleInstance", module: "device", doc: "Call it first thing on Linux, Windows or macOS: true when this is the only copy of the app running (keep going); false when another one runs -- what this one was opened with (a link, files) has been handed to it, and it is brought forward: quit then. Opening the app again brings its window back instead of a second one, as the guide asks. True on phones (one copy always). id: the app's own name for")).overloads.add Overload(params: @[Param(name: "id", typ: "string", default: "\"\"", kind: kStr)], returns: "bool", call: c744_singleInstance)
  controls.mgetOrPut("registerLinks", Control(name: "registerLinks", module: "device", doc: "Makes this program the one the system opens links of these schemes with (myapp: myapp://anything) -- on Linux a desktop entry and xdg-mime, on Windows the user's classes in the registry. Once, at the first start, is enough. (Phones and Macs say it in the app's bundle: retroapk --links, retroios --links, RETRO_LINKS for tools/macapp.sh.)")).overloads.add Overload(params: @[Param(name: "schemes", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "app", typ: "string", default: "\"\"", kind: kStr)], returns: "bool", call: c745_registerLinks)
  controls.mgetOrPut("canUnlock", Control(name: "canUnlock", module: "device", doc: "The device can ask its owner -- a screen lock is set (a fingerprint, a face, a PIN).")).overloads.add Overload(params: @[], returns: "bool", call: c746_canUnlock)
  controls.mgetOrPut("askUnlock", Control(name: "askUnlock", module: "device", doc: "Asks the device's owner to prove it is them, with the system's own sheet -- a fingerprint, a face, or the PIN or pattern of the screen lock -- before something private is shown or done (reason says what: \"To show your saved passwords\"). unlockAnswer tells how it went. On Android 9 and later it is the system's biometric sheet (the PIN beside the fingerprint from Android 10), before that -- or with ")).overloads.add Overload(params: @[Param(name: "reason", typ: "string", default: "", kind: kStr), Param(name: "title", typ: "string", default: "\"Confirm it is you\"", kind: kStr)], returns: "bool", call: c747_askUnlock)
  controls.mgetOrPut("unlockAnswer", Control(name: "unlockAnswer", module: "device", doc: "What the screen lock asked by askUnlock said: laAsking while its sheet is up, then laOk or laFailed (each frame until it is asked again).")).overloads.add Overload(params: @[], returns: "LockAnswer", call: c748_unlockAnswer)
  controls.mgetOrPut("startMotion", Control(name: "startMotion", module: "device", doc: "Turns the motion sensors on (they use a little power: turn them off with stopMotion when the app no longer needs them); false when the device has none.")).overloads.add Overload(params: @[], returns: "bool", call: c749_startMotion)
  controls.mgetOrPut("stopMotion", Control(name: "stopMotion", module: "device", doc: "Turns the motion sensors off.")).overloads.add Overload(params: @[], returns: "", call: c750_stopMotion)
  controls.mgetOrPut("motion", Control(name: "motion", module: "device", doc: "How the device is held and pushed now (startMotion first). ok false where there is no way to tell (a desktop).")).overloads.add Overload(params: @[], returns: "Motion", call: c751_motion)
  controls.mgetOrPut("shaken", Control(name: "shaken", module: "device", doc: "The device was shaken since this was asked last -- shake to undo, as phones do (offer it with a question: \"Undo Typing?\"). Turns the sensors on the first time.")).overloads.add Overload(params: @[], returns: "bool", call: c752_shaken)
  controls.mgetOrPut("pictureInPicture", Control(name: "pictureInPicture", module: "device", doc: "The app goes on in a small window over the others -- a video, a call, a timer keep showing while the user is elsewhere (Android 7 and later, an APK made with retroapk --pip). False where it can't: then minimizeApp is the nearest. aspectW:aspectH (0.99): its shape (a film's 16:9; Android 8 and later). Windows, macOS and X11 (0.99.11): the app's window made a quarter of the screen wide, without its ")).overloads.add Overload(params: @[Param(name: "aspectW", typ: "int", default: "0", kind: kInt), Param(name: "aspectH", typ: "int", default: "0", kind: kInt)], returns: "bool", call: c753_pictureInPicture)
  controls.mgetOrPut("isTv", Control(name: "isTv", module: "device", doc: "The app runs on a TV -- Android TV, a box with its launcher (0.99.1): a remote's arrows, a room's distance. The kit moves the focus with the arrows there by itself (arrowFocus).")).overloads.add Overload(params: @[], returns: "bool", call: c754_isTv)
  controls.mgetOrPut("setAutoPip", Control(name: "setAutoPip", module: "device", doc: "While on, the app goes into its small window by itself as the user leaves it -- Home, the recent apps -- as a video app does while it plays (0.99; Android 8 and later, an APK made with retroapk --pip; iOS 15 and later, 0.99.12): its shape aspectW:aspectH. Off again when nothing plays.")).overloads.add Overload(params: @[Param(name: "on", typ: "bool", default: "", kind: kBool), Param(name: "aspectW", typ: "int", default: "16", kind: kInt), Param(name: "aspectH", typ: "int", default: "9", kind: kInt)], returns: "", call: c755_setAutoPip)
  controls.mgetOrPut("pipChanged", Control(name: "pipChanged", module: "device", doc: "The app went into its small window, or came out of it, since this was last asked (0.99): inPictureInPicture says which -- its video alone in it, the controls back out of it.")).overloads.add Overload(params: @[], returns: "bool", call: c756_pipChanged)
  controls.mgetOrPut("inPictureInPicture", Control(name: "inPictureInPicture", module: "device", doc: "The app is in its small window over the others now: show its video alone, no controls. (0.99.18, Android) The answer kept, asked of Java again when the system says the small window came or went (its own notice), every 2 seconds besides -- a frame's ask was 0.7 to 2.7 ms of Ramsa TV's player frames.")).overloads.add Overload(params: @[], returns: "bool", call: c757_inPictureInPicture)
  controls.mgetOrPut("dragToApps", Control(name: "dragToApps", module: "device", doc: "Starts dragging paths (files of the app's) or text out to another app -- the one beside it in split screen, a small window --, from where the finger is (Android 7 and later; call it when a drag starts: lifted). On desktops a drag of the kit's (startDrag with files) already goes out of the window by itself; there (0.99.11) this is the system's drag of paths too, while the button is down -- true whe")).overloads.add Overload(params: @[Param(name: "paths", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "text", typ: "string", default: "\"\"", kind: kStr)], returns: "bool", call: c758_dragToApps)
  controls.mgetOrPut("droppedFromApps", Control(name: "droppedFromApps", module: "device", doc: "What another app (beside it in split screen) dropped on this one this frame: files copied in, or text. (Desktops' file managers: droppedFiles.) iOS (0.99.12): its files copied into the app's temporary folder (\"dropped\"); taken once the app has asked for them a first time.")).overloads.add Overload(params: @[], returns: "AppDrop", call: c759_droppedFromApps)
  controls.mgetOrPut("storeStart", Control(name: "storeStart", module: "device", doc: "Connects to the system's store (Google Play: the app brings the Play Billing library with retroapk --java, the kit reaches it by name; the App Store: StoreKit). Ask again until ssReady.")).overloads.add Overload(params: @[], returns: "StoreState", call: c760_storeStart)
  controls.mgetOrPut("storeProducts", Control(name: "storeProducts", module: "device", doc: "Asks the store for the products ids (set up in its console): each comes as a seProduct event, its price in the user's money.")).overloads.add Overload(params: @[Param(name: "ids", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "subscriptions", typ: "bool", default: "false", kind: kBool)], returns: "bool", call: c761_storeProducts)
  controls.mgetOrPut("storeBuy", Control(name: "storeBuy", module: "device", doc: "Opens the store's own sheet to buy the product id (asked with storeProducts); the purchase comes as a sePurchase event.")).overloads.add Overload(params: @[Param(name: "id", typ: "string", default: "", kind: kStr)], returns: "bool", call: c762_storeBuy)
  controls.mgetOrPut("storeFinish", Control(name: "storeFinish", module: "device", doc: "Tells the store what was bought was given: consumable (coins, credits: bought again later) or kept for good (a pro version). Unfinished purchases are refunded after a few days.")).overloads.add Overload(params: @[Param(name: "p", typ: "Purchase", default: "", kind: kNone), Param(name: "consumable", typ: "bool", default: "", kind: kBool)], returns: "bool", call: nil)
  controls.mgetOrPut("storeOwned", Control(name: "storeOwned", module: "device", doc: "Asks for what the user owns -- bought before, on another device --: each a sePurchase.")).overloads.add Overload(params: @[Param(name: "subscriptions", typ: "bool", default: "false", kind: kBool)], returns: "bool", call: c764_storeOwned)
  controls.mgetOrPut("storeEvent", Control(name: "storeEvent", module: "device", doc: "The next thing that came from the store (seNone: nothing): call it each frame while the store is in use.")).overloads.add Overload(params: @[], returns: "StoreEvent", call: c765_storeEvent)
  controls.mgetOrPut("scrollTo", Control(name: "scrollTo", module: "feed", doc: "Row row brought to the feed's top from the next frame: gliding when it is near, at once when it is far.")).overloads.add Overload(params: @[Param(name: "f", typ: "var Feed", default: "", kind: kNone), Param(name: "row", typ: "int", default: "", kind: kInt)], returns: "", call: nil)
  controls.mgetOrPut("scrollBy", Control(name: "scrollBy", module: "feed", doc: "The feed scrolled px pixels on (less than 0: back), at once, as it is drawn next.")).overloads.add Overload(params: @[Param(name: "f", typ: "var Feed", default: "", kind: kNone), Param(name: "px", typ: "int", default: "", kind: kInt)], returns: "", call: nil)
  controls.mgetOrPut("inserted", Control(name: "inserted", module: "feed", doc: "n rows were put in before row at (fresh posts at the top: 0): what is in view stays where it is on the screen.")).overloads.add Overload(params: @[Param(name: "f", typ: "var Feed", default: "", kind: kNone), Param(name: "at", typ: "int", default: "", kind: kInt), Param(name: "n", typ: "int", default: "", kind: kInt)], returns: "", call: nil)
  controls.mgetOrPut("removed", Control(name: "removed", module: "feed", doc: "n rows from row at were taken out: what is in view stays where it is.")).overloads.add Overload(params: @[Param(name: "f", typ: "var Feed", default: "", kind: kNone), Param(name: "at", typ: "int", default: "", kind: kInt), Param(name: "n", typ: "int", default: "", kind: kInt)], returns: "", call: nil)
  controls.mgetOrPut("picturesDecoded", Control(name: "picturesDecoded", module: "picture", doc: "How many pictures picture had decoded since the program started: one scrolled back to that was kept costs none (0.97).")).overloads.add Overload(params: @[], returns: "int", call: c770_picturesDecoded)
  controls.mgetOrPut("picturesFailed", Control(name: "picturesFailed", module: "picture", doc: "(0.99.16) How many pictures could not be had since the program started (a download that failed, a file that is not a picture): pictureError says why.")).overloads.add Overload(params: @[], returns: "int", call: c771_picturesFailed)
  controls.mgetOrPut("picturesFailedText", Control(name: "picturesFailedText", module: "picture", doc: "(0.99.17) The pictures that failed since the program started, by why, the most first: 34 -- \"HTTP 404, img.example.org\": 30, \"timed out, ktv.im\": 4 -- \"\" when none did (0.99.18: by kind and server, failKind). The frame report has it as its line \"pictures that failed\" (frameReportText).")).overloads.add Overload(params: @[], returns: "string", call: c772_picturesFailedText)
  controls.mgetOrPut("pictureError", Control(name: "pictureError", module: "picture", doc: "(0.99.16) Why the picture src (a file or a web address) could not be had, at any size -- the download's own words (\"HTTP 404\", \"timed out\", \"could not write the cache\") or \"not a picture it can read\"; \"\" when it did not fail.")).overloads.add Overload(params: @[Param(name: "src", typ: "string", default: "", kind: kStr)], returns: "string", call: c773_pictureError)
  controls.mgetOrPut("failKind", Control(name: "failKind", module: "picture", doc: "(0.99.18) A failure as the report counts it: its kind and the server's name -- \"timed out, ktv.im\" -- not the download's own words, which name the ports and addresses of each try (Ramsa TV's five timeouts were five lines). Kinds: timed out, refused, no such host, TLS, HTTP N, not a picture; else the words up to their first parenthesis.")).overloads.add Overload(params: @[Param(name: "why", typ: "string", default: "", kind: kStr), Param(name: "src", typ: "string", default: "", kind: kStr)], returns: "string", call: c774_failKind)
  controls.mgetOrPut("keptPictureBytes", Control(name: "keptPictureBytes", module: "picture", doc: "The bytes of decoded pictures picture keeps now.")).overloads.add Overload(params: @[], returns: "int64", call: c775_keptPictureBytes)
  controls.mgetOrPut("dropPictures", Control(name: "dropPictures", module: "picture", doc: "Every decoded picture let go (they are decoded again as they are drawn).")).overloads.add Overload(params: @[], returns: "", call: c776_dropPictures)
  controls.mgetOrPut("pictureBitmap", Control(name: "pictureBitmap", module: "picture", doc: "(0.99.4) The picture in the file or at the web address src as picture has it for a place of w x h logical pixels -- decoded at that size on the workers, a web one downloaded once into the kit's cache folder, kept within pictureBudget --, for drawing of the app's own; nil while it comes (asked for now: call it each frame it is wanted). fullColor (0.99.9): kept in four bytes a pixel whatever compact")).overloads.add Overload(params: @[Param(name: "src", typ: "string", default: "", kind: kStr), Param(name: "w", typ: "int", default: "", kind: kInt), Param(name: "h", typ: "int", default: "", kind: kInt), Param(name: "fit", typ: "PictureFit", default: "pfCover", kind: kEnum), Param(name: "fullColor", typ: "bool", default: "false", kind: kBool), Param(name: "keep", typ: "bool", default: "false", kind: kBool)], returns: "Bitmap", call: c777_pictureBitmap)
  controls.mgetOrPut("pictureBitmap", Control(name: "pictureBitmap", module: "picture", doc: "(0.99.9) pictureBitmap for a place: its size place's.")).overloads.add Overload(params: @[Param(name: "src", typ: "string", default: "", kind: kStr), Param(name: "place", typ: "Rect", default: "", kind: kRect), Param(name: "fit", typ: "PictureFit", default: "pfCover", kind: kEnum), Param(name: "fullColor", typ: "bool", default: "false", kind: kBool), Param(name: "keep", typ: "bool", default: "false", kind: kBool)], returns: "Bitmap", call: c778_pictureBitmap)
  controls.mgetOrPut("pictureFailed", Control(name: "pictureFailed", module: "picture", doc: "(0.99.4) The picture src of pictureBitmap could not be had (no such file, not a picture, the download failed): why, pictureError.")).overloads.add Overload(params: @[Param(name: "src", typ: "string", default: "", kind: kStr), Param(name: "w", typ: "int", default: "", kind: kInt), Param(name: "h", typ: "int", default: "", kind: kInt), Param(name: "fit", typ: "PictureFit", default: "pfCover", kind: kEnum), Param(name: "fullColor", typ: "bool", default: "false", kind: kBool)], returns: "bool", call: c779_pictureFailed)
  controls.mgetOrPut("pictureAt", Control(name: "pictureAt", module: "picture", doc: "(0.99.4) picture in r, not laid out -- a poster on a shelf, a backdrop, a face in a card of the app's own: loaded when it comes near the screen, its place shimmering until it is there (a picture's sign where it cannot be had); true when it is shown. fullColor: as pictureBitmap's. (0.99.16) In a memo's code, one not come yet is drawn into its place each time the memo is drawn: the memo's code does ")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "src", typ: "string", default: "", kind: kStr), Param(name: "fit", typ: "PictureFit", default: "pfCover", kind: kEnum), Param(name: "round", typ: "bool", default: "false", kind: kBool), Param(name: "dark", typ: "string", default: "\"\"", kind: kStr), Param(name: "fullColor", typ: "bool", default: "false", kind: kBool)], returns: "bool", call: c780_pictureAt)
  controls.mgetOrPut("picture", Control(name: "picture", module: "picture", doc: "The picture in the file or at the web address src, w x h logical pixels (w 0: the column's width; h 0: w divided by ratio, else three quarters of w); where it was put. dark: the one to show under a dark color scheme. round: in a circle (a face). Not laid out -- a place of the app's own --: pictureAt; for drawing of its own: pictureBitmap.")).overloads.add Overload(params: @[Param(name: "src", typ: "string", default: "", kind: kStr), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "h", typ: "int", default: "0", kind: kInt), Param(name: "dark", typ: "string", default: "\"\"", kind: kStr), Param(name: "fit", typ: "PictureFit", default: "pfCover", kind: kEnum), Param(name: "round", typ: "bool", default: "false", kind: kBool), Param(name: "ratio", typ: "float", default: "0.0", kind: kFloat), Param(name: "fullColor", typ: "bool", default: "false", kind: kBool)], returns: "Rect", call: c781_picture)
  controls.mgetOrPut("listVideoPlaying", Control(name: "listVideoPlaying", module: "picture", doc: "The listVideo playing now (its key), \"\" none.")).overloads.add Overload(params: @[], returns: "string", call: c782_listVideoPlaying)
  controls.mgetOrPut("listVideo", Control(name: "listVideo", module: "picture", doc: "A video in a feed or a list (0.97): only the one most in view plays -- at least half of it --, muted unless the app says; the others show a still picture of it and have no player; one scrolled away stops where it is, its player let go, and goes on from there when it is the one most in view again. h 0: the column's width over ratio. key tells the same video in two places apart.")).overloads.add Overload(params: @[Param(name: "path", typ: "string", default: "", kind: kStr), Param(name: "h", typ: "int", default: "0", kind: kInt), Param(name: "key", typ: "string", default: "\"\"", kind: kStr), Param(name: "muted", typ: "bool", default: "true", kind: kBool), Param(name: "ratio", typ: "", default: "16 / 9", kind: kNone)], returns: "VideoEvent", call: c783_listVideo)
  controls.mgetOrPut("gameView", Control(name: "gameView", module: "game", doc: "The game's screen this frame or the last (gameScreen), else the window's own pixels.")).overloads.add Overload(params: @[], returns: "GameView", call: c784_gameView)
  controls.mgetOrPut("gameScreen", Control(name: "gameScreen", module: "game", doc: "The game's screen of w x h of its pixels, in the space left below what came before it: as many whole screen pixels to one of the game's as fit (crisp; when it is larger than the space, as big as fits), in the middle, bars beside it, bg under the game. fill false: only the game's own rectangle drawn (a background of the app's). Returns that rectangle. Drawn after it, sprites, tiles and particles ar")).overloads.add Overload(params: @[Param(name: "w", typ: "int", default: "", kind: kInt), Param(name: "h", typ: "int", default: "", kind: kInt), Param(name: "bg", typ: "Color", default: "color(0, 0, 0)", kind: kColor), Param(name: "bars", typ: "Color", default: "color(0, 0, 0)", kind: kColor), Param(name: "fill", typ: "bool", default: "true", kind: kBool)], returns: "Rect", call: c785_gameScreen)
  controls.mgetOrPut("gameRect", Control(name: "gameRect", module: "game", doc: "The game's rectangle (its pixels; minus the camera unless fixed) in the window's logical pixels: to draw with the kit's own (fill, text) over the game.")).overloads.add Overload(params: @[Param(name: "x", typ: "float", default: "", kind: kFloat), Param(name: "y", typ: "float", default: "", kind: kFloat), Param(name: "w", typ: "float", default: "", kind: kFloat), Param(name: "h", typ: "float", default: "", kind: kFloat), Param(name: "fixed", typ: "bool", default: "false", kind: kBool)], returns: "Rect", call: c786_gameRect)
  controls.mgetOrPut("gamePoint", Control(name: "gamePoint", module: "game", doc: "A point of the window (the pointer's: ui.mx, ui.my) in the game's pixels, plus the camera unless fixed.")).overloads.add Overload(params: @[Param(name: "px", typ: "int", default: "", kind: kInt), Param(name: "py", typ: "int", default: "", kind: kInt), Param(name: "fixed", typ: "bool", default: "false", kind: kBool)], returns: "tuple[x, y: float]", call: c787_gamePoint)
  controls.mgetOrPut("follow", Control(name: "follow", module: "game", doc: "The camera moved so the game's point x, y is in the middle of its screen -- ease of the way there each call (1: at once; 0.1: smooth, called each step) --, kept inside a world of worldW x worldH when they are given.")).overloads.add Overload(params: @[Param(name: "x", typ: "float", default: "", kind: kFloat), Param(name: "y", typ: "float", default: "", kind: kFloat), Param(name: "worldW", typ: "float", default: "0.0", kind: kFloat), Param(name: "worldH", typ: "float", default: "0.0", kind: kFloat), Param(name: "ease", typ: "float", default: "1.0", kind: kFloat)], returns: "", call: c788_follow)
  controls.mgetOrPut("stepSeconds", Control(name: "stepSeconds", module: "game", doc: "One step's length in seconds (gameSteps' hz): speeds per second times it.")).overloads.add Overload(params: @[], returns: "float", call: c789_stepSeconds)
  controls.mgetOrPut("animFrame", Control(name: "animFrame", module: "game", doc: "The frame of an animation of count frames from first, fps a second, on the game's own time (gameMs: it stops with the game) since startMs; not looping, the last stays.")).overloads.add Overload(params: @[Param(name: "first", typ: "int", default: "", kind: kInt), Param(name: "count", typ: "int", default: "", kind: kInt), Param(name: "fps", typ: "float", default: "", kind: kFloat), Param(name: "loop", typ: "bool", default: "true", kind: kBool), Param(name: "startMs", typ: "float", default: "0.0", kind: kFloat)], returns: "int", call: c790_animFrame)
  controls.mgetOrPut("held", Control(name: "held", module: "game", doc: "k is down now (pressed, not yet let go): moving while an arrow is held.")).overloads.add Overload(params: @[Param(name: "k", typ: "KeyCode", default: "", kind: kEnum)], returns: "bool", call: c791_held)
  controls.mgetOrPut("pressed", Control(name: "pressed", module: "game", doc: "k was pressed this frame (and again as it repeats): a jump, a shot, a menu's choice.")).overloads.add Overload(params: @[Param(name: "k", typ: "KeyCode", default: "", kind: kEnum)], returns: "bool", call: c792_pressed)
  controls.mgetOrPut("held", Control(name: "held", module: "game", doc: "")).overloads.add Overload(params: @[Param(name: "p", typ: "Pad", default: "", kind: kNone), Param(name: "b", typ: "PadButton", default: "", kind: kEnum)], returns: "bool", call: nil)
  controls.mgetOrPut("left", Control(name: "left", module: "game", doc: "The pad's left: its cross's, or its left stick pushed left.")).overloads.add Overload(params: @[Param(name: "p", typ: "Pad", default: "", kind: kNone)], returns: "bool", call: nil)
  controls.mgetOrPut("right", Control(name: "right", module: "game", doc: "")).overloads.add Overload(params: @[Param(name: "p", typ: "Pad", default: "", kind: kNone)], returns: "bool", call: nil)
  controls.mgetOrPut("up", Control(name: "up", module: "game", doc: "")).overloads.add Overload(params: @[Param(name: "p", typ: "Pad", default: "", kind: kNone)], returns: "bool", call: nil)
  controls.mgetOrPut("down", Control(name: "down", module: "game", doc: "")).overloads.add Overload(params: @[Param(name: "p", typ: "Pad", default: "", kind: kNone)], returns: "bool", call: nil)
  controls.mgetOrPut("pad", Control(name: "pad", module: "game", doc: "Game controller i (0..3) as it is now; connected false: none there.")).overloads.add Overload(params: @[Param(name: "i", typ: "int", default: "0", kind: kInt)], returns: "Pad", call: c798_pad)
  controls.mgetOrPut("padPressed", Control(name: "padPressed", module: "game", doc: "b of game controller i went down since the frame before: a jump, a menu's choice.")).overloads.add Overload(params: @[Param(name: "b", typ: "PadButton", default: "", kind: kEnum), Param(name: "i", typ: "int", default: "0", kind: kInt)], returns: "bool", call: c799_padPressed)
  controls.mgetOrPut("spriteSheet", Control(name: "spriteSheet", module: "game", doc: "pic cut into frames of frameW x frameH (0: all of it, one frame).")).overloads.add Overload(params: @[Param(name: "pic", typ: "Bitmap", default: "", kind: kNone), Param(name: "frameW", typ: "int", default: "0", kind: kInt), Param(name: "frameH", typ: "int", default: "0", kind: kInt), Param(name: "smooth", typ: "bool", default: "false", kind: kBool)], returns: "Sheet", call: nil)
  controls.mgetOrPut("frameRect", Control(name: "frameRect", module: "game", doc: "Frame frame's pixels in the sheet's picture.")).overloads.add Overload(params: @[Param(name: "s", typ: "Sheet", default: "", kind: kNone), Param(name: "frame", typ: "int", default: "", kind: kInt)], returns: "Rect", call: nil)
  controls.mgetOrPut("drawSprites", Control(name: "drawSprites", module: "game", doc: "The sprites, from sheet's frames, over what is drawn: by depth, else in their order; only those on the game's screen. One draw for the GPU however many there are.")).overloads.add Overload(params: @[Param(name: "sheet", typ: "Sheet", default: "", kind: kNone), Param(name: "sprites", typ: "openArray[Sprite]", default: "", kind: kNone)], returns: "", call: nil)
  controls.mgetOrPut("drawSprites", Control(name: "drawSprites", module: "game", doc: "The sprites, each all of pic (one frame).")).overloads.add Overload(params: @[Param(name: "pic", typ: "Bitmap", default: "", kind: kNone), Param(name: "sprites", typ: "openArray[Sprite]", default: "", kind: kNone)], returns: "", call: nil)
  controls.mgetOrPut("drawSprite", Control(name: "drawSprite", module: "game", doc: "One sprite (drawSprites with one).")).overloads.add Overload(params: @[Param(name: "sheet", typ: "Sheet", default: "", kind: kNone), Param(name: "s", typ: "Sprite", default: "", kind: kNone)], returns: "", call: nil)
  controls.mgetOrPut("tileLayer", Control(name: "tileLayer", module: "game", doc: "cols x rows tiles of size x size, all fill.")).overloads.add Overload(params: @[Param(name: "cols", typ: "int", default: "", kind: kInt), Param(name: "rows", typ: "int", default: "", kind: kInt), Param(name: "size", typ: "int", default: "", kind: kInt), Param(name: "fill", typ: "int", default: "-1", kind: kInt)], returns: "TileLayer", call: c805_tileLayer)
  controls.mgetOrPut("`[]`", Control(name: "`[]`", module: "game", doc: "The tile at col, row; -1 outside the layer.")).overloads.add Overload(params: @[Param(name: "l", typ: "TileLayer", default: "", kind: kNone), Param(name: "col", typ: "int", default: "", kind: kInt), Param(name: "row", typ: "int", default: "", kind: kInt)], returns: "int", call: nil)
  controls.mgetOrPut("`[]=`", Control(name: "`[]=`", module: "game", doc: "")).overloads.add Overload(params: @[Param(name: "l", typ: "var TileLayer", default: "", kind: kNone), Param(name: "col", typ: "int", default: "", kind: kInt), Param(name: "row", typ: "int", default: "", kind: kInt), Param(name: "t", typ: "int", default: "", kind: kInt)], returns: "", call: nil)
  controls.mgetOrPut("tileAt", Control(name: "tileAt", module: "game", doc: "The tile under the game's point x, y.")).overloads.add Overload(params: @[Param(name: "l", typ: "TileLayer", default: "", kind: kNone), Param(name: "x", typ: "float", default: "", kind: kFloat), Param(name: "y", typ: "float", default: "", kind: kFloat)], returns: "int", call: nil)
  controls.mgetOrPut("drawTiles", Control(name: "drawTiles", module: "game", doc: "The layer, its top left at the game's x, y, only the tiles on the screen; parallax below 1 moves it less with the camera (a far background).")).overloads.add Overload(params: @[Param(name: "sheet", typ: "Sheet", default: "", kind: kNone), Param(name: "l", typ: "TileLayer", default: "", kind: kNone), Param(name: "x", typ: "float", default: "0.0", kind: kFloat), Param(name: "y", typ: "float", default: "0.0", kind: kFloat), Param(name: "parallax", typ: "float", default: "1.0", kind: kFloat)], returns: "", call: nil)
  controls.mgetOrPut("box", Control(name: "box", module: "game", doc: "The sprite's box: where it is and its size (its frame's when it has none of its own).")).overloads.add Overload(params: @[Param(name: "s", typ: "Sprite", default: "", kind: kNone), Param(name: "sheet", typ: "Sheet", default: "", kind: kNone)], returns: "tuple[x, y, w, h: float]", call: nil)
  controls.mgetOrPut("overlaps", Control(name: "overlaps", module: "game", doc: "Two boxes meet (touching edges do not).")).overloads.add Overload(params: @[Param(name: "a", typ: "tuple[x, y, w, h: float]", default: "", kind: kNone), Param(name: "b", typ: "tuple[x, y, w, h: float]", default: "", kind: kNone)], returns: "bool", call: nil)
  controls.mgetOrPut("circlesMeet", Control(name: "circlesMeet", module: "game", doc: "Two circles -- middles and radii -- meet.")).overloads.add Overload(params: @[Param(name: "ax", typ: "float", default: "", kind: kFloat), Param(name: "ay", typ: "float", default: "", kind: kFloat), Param(name: "ar", typ: "float", default: "", kind: kFloat), Param(name: "bx", typ: "float", default: "", kind: kFloat), Param(name: "by", typ: "float", default: "", kind: kFloat), Param(name: "br", typ: "float", default: "", kind: kFloat)], returns: "bool", call: c812_circlesMeet)
  controls.mgetOrPut("solidUnder", Control(name: "solidUnder", module: "game", doc: "A tile of the layer under the box is solid: any tile there (solid empty), else those in it.")).overloads.add Overload(params: @[Param(name: "l", typ: "TileLayer", default: "", kind: kNone), Param(name: "b", typ: "tuple[x, y, w, h: float]", default: "", kind: kNone), Param(name: "solid", typ: "set[int16]", default: "{}", kind: kNone)], returns: "bool", call: nil)
  controls.mgetOrPut("moveBy", Control(name: "moveBy", module: "game", doc: "The box moved by dx, dy as far as the layer's solid tiles let it, across first, then down: stopped against a wall (hitX), landed or bumped its head (hitY). A platformer's step.")).overloads.add Overload(params: @[Param(name: "l", typ: "TileLayer", default: "", kind: kNone), Param(name: "b", typ: "var tuple[x, y, w, h: float]", default: "", kind: kNone), Param(name: "dx", typ: "float", default: "", kind: kFloat), Param(name: "dy", typ: "float", default: "", kind: kFloat), Param(name: "solid", typ: "set[int16]", default: "{}", kind: kNone)], returns: "tuple[hitX, hitY: bool]", call: nil)
  controls.mgetOrPut("clear", Control(name: "clear", module: "game", doc: "Emptied for this frame's things.")).overloads.add Overload(params: @[Param(name: "g", typ: "var SpatialGrid", default: "", kind: kNone)], returns: "", call: nil)
  controls.mgetOrPut("add", Control(name: "add", module: "game", doc: "Thing item (its index of yours) where its box is.")).overloads.add Overload(params: @[Param(name: "g", typ: "var SpatialGrid", default: "", kind: kNone), Param(name: "item", typ: "int", default: "", kind: kInt), Param(name: "b", typ: "tuple[x, y, w, h: float]", default: "", kind: kNone)], returns: "", call: nil)
  controls.mgetOrPut("burst", Control(name: "burst", module: "game", doc: "n particles from x, y, outwards at up to speed (pixels a step) within spread radians of angle (all ways by default), each living about life steps.")).overloads.add Overload(params: @[Param(name: "ps", typ: "var Particles", default: "", kind: kNone), Param(name: "x", typ: "float", default: "", kind: kFloat), Param(name: "y", typ: "float", default: "", kind: kFloat), Param(name: "n", typ: "int", default: "20", kind: kInt), Param(name: "speed", typ: "float", default: "2.0", kind: kFloat), Param(name: "life", typ: "int", default: "40", kind: kInt), Param(name: "size", typ: "float", default: "2.0", kind: kFloat), Param(name: "color", typ: "Color", default: "color(255, 220, 120)", kind: kColor), Param(name: "spread", typ: "", default: "2 * 3.141592653589793", kind: kNone), Param(name: "angle", typ: "float", default: "0.0", kind: kFloat)], returns: "", call: nil)
  controls.mgetOrPut("step", Control(name: "step", module: "game", doc: "One step: each moved, slowed, pulled; those past their life gone.")).overloads.add Overload(params: @[Param(name: "ps", typ: "var Particles", default: "", kind: kNone)], returns: "", call: nil)
  controls.mgetOrPut("drawParticles", Control(name: "drawParticles", module: "game", doc: "Each a small square fading as it ages.")).overloads.add Overload(params: @[Param(name: "ps", typ: "Particles", default: "", kind: kNone)], returns: "", call: nil)
  controls.mgetOrPut("loadLottie", Control(name: "loadLottie", module: "lottie", doc: "An animation from a Lottie file's text; nil when it is not one.")).overloads.add Overload(params: @[Param(name: "text", typ: "string", default: "", kind: kStr)], returns: "Lottie", call: c820_loadLottie)
  controls.mgetOrPut("readLottie", Control(name: "readLottie", module: "lottie", doc: "The animation in the Lottie file at path; nil when it cannot be read or is not one.")).overloads.add Overload(params: @[Param(name: "path", typ: "string", default: "", kind: kStr)], returns: "Lottie", call: c821_readLottie)
  controls.mgetOrPut("durationMs", Control(name: "durationMs", module: "lottie", doc: "How long it plays once, milliseconds.")).overloads.add Overload(params: @[Param(name: "a", typ: "Lottie", default: "", kind: kNone)], returns: "float", call: nil)
  controls.mgetOrPut("drawLottie", Control(name: "drawLottie", module: "lottie", doc: "Frame frame of a (its own frame numbers: ip ..< op) drawn on a canvas, w x h at x, y (its own size where they are -1), as big as fits, in the middle.")).overloads.add Overload(params: @[Param(name: "ctx", typ: "Canvas2D", default: "", kind: kNone), Param(name: "a", typ: "Lottie", default: "", kind: kNone), Param(name: "frame", typ: "float", default: "", kind: kFloat), Param(name: "x", typ: "float", default: "0.0", kind: kFloat), Param(name: "y", typ: "float", default: "0.0", kind: kFloat), Param(name: "w", typ: "float", default: "-1.0", kind: kFloat), Param(name: "h", typ: "float", default: "-1.0", kind: kFloat)], returns: "", call: nil)
  controls.mgetOrPut("lottieFrameAt", Control(name: "lottieFrameAt", module: "lottie", doc: "The frame lottie shows now, for an animation of your own id (idOf).")).overloads.add Overload(params: @[Param(name: "id", typ: "Id", default: "", kind: kInt), Param(name: "a", typ: "Lottie", default: "", kind: kNone), Param(name: "playing", typ: "bool", default: "true", kind: kBool), Param(name: "loop", typ: "bool", default: "true", kind: kBool), Param(name: "speed", typ: "float", default: "1.0", kind: kFloat), Param(name: "still", typ: "float", default: "-1.0", kind: kFloat)], returns: "float", call: nil)
  controls.mgetOrPut("lottieAt", Control(name: "lottieAt", module: "lottie", doc: "lottie for an animation of your own id.")).overloads.add Overload(params: @[Param(name: "id", typ: "Id", default: "", kind: kInt), Param(name: "a", typ: "Lottie", default: "", kind: kNone), Param(name: "w", typ: "int", default: "", kind: kInt), Param(name: "h", typ: "int", default: "", kind: kInt), Param(name: "playing", typ: "bool", default: "true", kind: kBool), Param(name: "loop", typ: "bool", default: "true", kind: kBool), Param(name: "speed", typ: "float", default: "1.0", kind: kFloat), Param(name: "still", typ: "float", default: "-1.0", kind: kFloat)], returns: "Rect", call: nil)
  controls.mgetOrPut("lottie", Control(name: "lottie", module: "lottie", doc: "Animation a in the layout, w x h logical pixels (0: its own size), as big as fits in them: playing from the first frame it is shown -- again and again while loop, else once to its last frame --, speed times as fast; not playing, or with less movement asked, frame still (-1: its first, or its last when it does not loop). Returns where it is.")).overloads.add Overload(params: @[Param(name: "a", typ: "Lottie", default: "", kind: kNone), Param(name: "w", typ: "int", default: "0", kind: kInt), Param(name: "h", typ: "int", default: "0", kind: kInt), Param(name: "playing", typ: "bool", default: "true", kind: kBool), Param(name: "loop", typ: "bool", default: "true", kind: kBool), Param(name: "speed", typ: "float", default: "1.0", kind: kFloat), Param(name: "still", typ: "float", default: "-1.0", kind: kFloat), Param(name: "key", typ: "string", default: "\"\"", kind: kStr)], returns: "Rect", call: nil)
  controls.mgetOrPut("shelfHeading", Control(name: "shelfHeading", module: "shelves", doc: "A shelf's heading: its title, bold, and \"See All\" at its end -- true when that was pressed.")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "seeAll", typ: "bool", default: "false", kind: kBool)], returns: "bool", call: c827_shelfHeading)
  controls.mgetOrPut("bigNumeral", Control(name: "bigNumeral", module: "shelves", doc: "A place among the ten best: its numeral large and hollow -- an outline, the page's color in it -- at the foot of r, as the film services draw them.")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "n", typ: "int", default: "", kind: kInt)], returns: "", call: c828_bigNumeral)
  controls.mgetOrPut("shelfPicture", Control(name: "shelfPicture", module: "shelves", doc: "One of a shelf's pictures in r: its picture filling it (or its color and first letter), darkened when dim, its progress line, its badge.")).overloads.add Overload(params: @[Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "it", typ: "ShelfItem", default: "", kind: kNone), Param(name: "corner", typ: "float", default: "", kind: kFloat)], returns: "", call: nil)
  controls.mgetOrPut("posterShelf", Control(name: "posterShelf", module: "shelves", doc: "A shelf of count pictures under title (\"\": no heading), slid sideways by a finger, the wheel or the keys; item(i) asked only for those on the screen, wantPicture(i) for the ahead past them -- their pictures fetched before they are slid to. numbered: each with its place before it, large (the ten best). width: a picture's width (0: the shape's own). snap (0.99.4): let go, it comes to rest with a pic")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "count", typ: "int", default: "", kind: kInt), Param(name: "item", typ: "proc (i: int): ShelfItem", default: "", kind: kNone), Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "shape", typ: "ShelfShape", default: "ssPoster", kind: kEnum), Param(name: "numbered", typ: "bool", default: "false", kind: kBool), Param(name: "seeAll", typ: "bool", default: "false", kind: kBool), Param(name: "width", typ: "int", default: "0", kind: kInt), Param(name: "ahead", typ: "int", default: "3", kind: kInt), Param(name: "wantPicture", typ: "proc (i: int)", default: "nil", kind: kNone), Param(name: "snap", typ: "bool", default: "false", kind: kBool)], returns: "ShelfHit", call: nil)
  controls.mgetOrPut("posterShelf", Control(name: "posterShelf", module: "shelves", doc: "A shelf of items (see the other posterShelf).")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "items", typ: "openArray[ShelfItem]", default: "", kind: kNone), Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "shape", typ: "ShelfShape", default: "ssPoster", kind: kEnum), Param(name: "numbered", typ: "bool", default: "false", kind: kBool), Param(name: "seeAll", typ: "bool", default: "false", kind: kBool), Param(name: "width", typ: "int", default: "0", kind: kInt)], returns: "ShelfHit", call: nil)
  controls.mgetOrPut("posterRow", Control(name: "posterRow", module: "shelves", doc: "The simplest shelf (0.99.1): title over pictures and their names -- the one tapped (-1 none). posterShelf for the rest (only what shows asked for, progress, held, See All).")).overloads.add Overload(params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "pictures", typ: "openArray[(string, Bitmap)]", default: "", kind: kNone), Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "shape", typ: "ShelfShape", default: "ssPoster", kind: kEnum)], returns: "int", call: nil)
  controls.mgetOrPut("logoShelf", Control(name: "logoShelf", module: "shelves", doc: "A row of round logos, their names under them -- as many as fit: channels, people. The one tapped (-1 none). size: a logo's width (0: 62 points).")).overloads.add Overload(params: @[Param(name: "items", typ: "openArray[ShelfItem]", default: "", kind: kNone), Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "size", typ: "int", default: "0", kind: kInt)], returns: "int", call: nil)
  controls.mgetOrPut("backdropHeader", Control(name: "backdropHeader", module: "shelves", doc: "A picture across the top of a page, height high -- a film's page --, inside its panel: as the page scrolls it drifts drift times slower than the page (3: a third as fast), and its foot fades into the page. Without a picture: tint (or the page's face) shaded. Its rectangle: draw the poster, the title on it.")).overloads.add Overload(params: @[Param(name: "b", typ: "Bitmap", default: "", kind: kNone), Param(name: "height", typ: "int", default: "", kind: kInt), Param(name: "drift", typ: "int", default: "3", kind: kInt), Param(name: "tint", typ: "Color", default: "Color()", kind: kColor)], returns: "Rect", call: nil)
  controls.mgetOrPut("heroBanner", Control(name: "heroBanner", module: "shelves", doc: "A banner across the page, one title at a time -- its picture filling it, darker toward its foot under its name, a line and its key --, swiped sideways one title a swipe (scrollSnap paging), going on to the next by itself every everyMs while nobody touches it (0: never), dots under it saying which. The left and right keys with the focus on it go along (a TV's remote), Enter or a tap is hit. height ")).overloads.add Overload(params: @[Param(name: "count", typ: "int", default: "", kind: kInt), Param(name: "item", typ: "proc (i: int): HeroItem", default: "", kind: kNone), Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "height", typ: "int", default: "0", kind: kInt), Param(name: "everyMs", typ: "int", default: "7000", kind: kInt)], returns: "HeroHit", call: nil)
  controls.mgetOrPut("titleCard", Control(name: "titleCard", module: "shelves", doc: "A title's card where it is laid out -- inside a bottomSheet (retroui/mobile) as the film services show one when a poster is tapped: its picture across the top, its name, a line of what it is, plotLines of what it is about, and its keys in a row (the first the main one, Enter's). The key pressed (its place in actions; -1 none).")).overloads.add Overload(params: @[Param(name: "c", typ: "TitleCard", default: "", kind: kNone), Param(name: "plotLines", typ: "int", default: "4", kind: kInt)], returns: "int", call: nil)
  controls.mgetOrPut("waitFor", Control(name: "waitFor", module: "shelves", doc: "(0.99.4) Something asked for and not here yet -- a page's list, a guide, a search --: while it is not ready, lines pale lines a light passes along where it will be; past timeoutMs the words that it is taking long (\"what is taking long\", \"It is taking long\") and Try Again, whose press is wsRetry (the wait begun again). key names the wait.")).overloads.add Overload(params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "ready", typ: "bool", default: "", kind: kBool), Param(name: "timeoutMs", typ: "int", default: "15000", kind: kInt), Param(name: "lines", typ: "int", default: "3", kind: kInt), Param(name: "what", typ: "string", default: "\"\"", kind: kStr)], returns: "WaitState", call: c837_waitFor)
  controls.mgetOrPut("ninePatchOf", Control(name: "ninePatchOf", module: "ninepatch", doc: "A nine-patch of pics (1x first, then 2x, 3x) cut insets in (the 1x picture's pixels).")).overloads.add Overload(params: @[Param(name: "pics", typ: "openArray[Bitmap]", default: "", kind: kNone), Param(name: "insets", typ: "NineInsets", default: "", kind: kNone), Param(name: "padding", typ: "", default: "(0, 0, 0, 0)", kind: kNone)], returns: "NinePatch", call: nil)
  controls.mgetOrPut("ninePatchOf", Control(name: "ninePatchOf", module: "ninepatch", doc: "A nine-patch from an Android .9.png, decoded (pictureFromBytes): its one-pixel border's black lines give where it stretches -- the top and the left -- and where its content goes -- the bottom and the right; the picture is what is inside the border. A border with more than one black line on a side stretches from the first to the last of them. Nil pictures when it is not one (no black on the top or ")).overloads.add Overload(params: @[Param(name: "png9", typ: "Bitmap", default: "", kind: kNone)], returns: "NinePatch", call: nil)
  controls.mgetOrPut("ninePatch", Control(name: "ninePatch", module: "ninepatch", doc: "n drawn filling r: its corners their size in design pixels, its edges and middle stretched or tiled (edge), the middle left out without fill; its colors times tint's (none when it has no alpha: as they are -- a gray picture tinted with the theme's color follows it). A room smaller than its corners takes them smaller, in proportion.")).overloads.add Overload(params: @[Param(name: "n", typ: "NinePatch", default: "", kind: kNone), Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "tint", typ: "Color", default: "Color()", kind: kColor), Param(name: "edge", typ: "NineEdge", default: "neStretch", kind: kEnum), Param(name: "fill", typ: "bool", default: "true", kind: kBool)], returns: "", call: nil)
  controls.mgetOrPut("ninePatch", Control(name: "ninePatch", module: "ninepatch", doc: "One picture (1x) drawn as a nine-patch cut insets in (ninePatch of a NinePatch).")).overloads.add Overload(params: @[Param(name: "pic", typ: "Bitmap", default: "", kind: kNone), Param(name: "r", typ: "Rect", default: "", kind: kRect), Param(name: "insets", typ: "NineInsets", default: "", kind: kNone), Param(name: "tint", typ: "Color", default: "Color()", kind: kColor), Param(name: "edge", typ: "NineEdge", default: "neStretch", kind: kEnum), Param(name: "fill", typ: "bool", default: "true", kind: kBool)], returns: "", call: nil)
  controls.mgetOrPut("ninePadding", Control(name: "ninePadding", module: "ninepatch", doc: "Where what goes in n drawn at r goes: inside its padding (a .9.png's bottom and right lines; its insets when it had none), design pixels.")).overloads.add Overload(params: @[Param(name: "n", typ: "NinePatch", default: "", kind: kNone), Param(name: "r", typ: "Rect", default: "", kind: kRect)], returns: "Rect", call: nil)
  controls.mgetOrPut("speedLogRecording", Control(name: "speedLogRecording", module: "speedlog", doc: "(0.99.15) The speed log is recording.")).overloads.add Overload(params: @[], returns: "bool", call: c843_speedLogRecording)
  controls.mgetOrPut("startSpeedLog", Control(name: "startSpeedLog", module: "speedlog", doc: "(0.99.15) The speed log from now: the frame report started (startFrameReport: what it had is let go), the memory sampled every 5 seconds, each touch and each call into the system noted.")).overloads.add Overload(params: @[], returns: "", call: c844_startSpeedLog)
  controls.mgetOrPut("stopSpeedLog", Control(name: "stopSpeedLog", module: "speedlog", doc: "(0.99.15) The log stopped, its text made (speedLogText).")).overloads.add Overload(params: @[], returns: "", call: c845_stopSpeedLog)
  controls.mgetOrPut("speedLogNote", Control(name: "speedLogNote", module: "speedlog", doc: "(0.99.16) A line of the app's own in the speed log: while it records, under NOTES with the second it was said (\"opened the dial pad\", \"call connected\"); else at the top of every log from then (its build, its server: \"Server: eu-2\").")).overloads.add Overload(params: @[Param(name: "line", typ: "string", default: "", kind: kStr)], returns: "", call: c846_speedLogNote)
  controls.mgetOrPut("speedLogText", Control(name: "speedLogText", module: "speedlog", doc: "(0.99.15) The last log's text, once stopped (\"\" before; while it records, as it is so far).")).overloads.add Overload(params: @[], returns: "string", call: c847_speedLogText)
  controls.mgetOrPut("speedLog", Control(name: "speedLog", module: "speedlog", doc: "(0.99.15) The speed log's control: Record, then Stop as the app is used, then Copy and Share the text (Share where the system has a share sheet).")).overloads.add Overload(params: @[], returns: "", call: c848_speedLog)
  blocks.mgetOrPut("onMaterial", @[]).add Block(name: "onMaterial", module: "widgets", doc: "The controls in body drawn on a pane of the glass material (glassMaterial): in the Glass look their tracks and faces see-through -- a little lighter than it on a dark page, a little darker on a light one, a hairline round them, no shadow --, and what is chosen or on in accent (none: the scheme's highlight) -- the chosen segment, a switch that is on, a slider's filled part, the default button, the ", params: @[Param(name: "accent", typ: "Color", default: "", kind: kColor)], bodies: 1, run: b2_onMaterial)
  blocks.mgetOrPut("materialCard", @[]).add Block(name: "materialCard", module: "widgets", doc: "A card of the glass material in the page's layout, as tall as what is in it: body laid out in it, its controls drawn on it (onMaterial), what is chosen and its glow in accent. (beginMaterialCard takes its width, height, corners and how much shows through it.)", params: @[Param(name: "accent", typ: "Color", default: "", kind: kColor)], bodies: 1, run: b3_materialCard)
  blocks.mgetOrPut("group", @[]).add Block(name: "group", module: "widgets", doc: "A group box: a frame with a title around body (in the look groupLook says: 3.1's etched line, or a panel with a title strip).", params: @[Param(name: "title", typ: "string", default: "", kind: kStr)], bodies: 1, run: b5_group)
  blocks.mgetOrPut("group", @[]).add Block(name: "group", module: "widgets", doc: "A group in a look of its own: group \"Your Measurements\", glCaption:.", params: @[Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "look", typ: "GroupLook", default: "", kind: kEnum)], bodies: 1, run: b6_group)
  blocks.mgetOrPut("tabs", @[]).add Block(name: "tabs", module: "widgets", doc: "Tabs bound to sel; draw the page for sel in body.", params: @[Param(name: "sel", typ: "var int", default: "", kind: kVInt), Param(name: "labels", typ: "openArray[string]", default: "", kind: kStrs)], bodies: 1, run: b7_tabs)
  blocks.mgetOrPut("tabs", @[]).add Block(name: "tabs", module: "widgets", doc: "Tabs whose page keeps the height of the tallest one shown so far (property sheets, settings dialogs).", params: @[Param(name: "sel", typ: "var int", default: "", kind: kVInt), Param(name: "labels", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "sameHeight", typ: "bool", default: "", kind: kBool)], bodies: 1, run: b8_tabs)
  blocks.mgetOrPut("scrollPanel", @[]).add Block(name: "scrollPanel", module: "widgets", doc: "A framed area of height pixels whose content scrolls (-1: down to the bottom).", params: @[Param(name: "height", typ: "int", default: "", kind: kInt)], bodies: 1, run: b9_scrollPanel)
  blocks.mgetOrPut("panel", @[]).add Block(name: "panel", module: "widgets", doc: "A framed white area down to the bottom, its content Pad in from every edge, scrolling (with a scroll bar) only when it is taller: the page of an app beside a tree or a list, as in File Manager.", params: @[], bodies: 1, run: b10_panel)
  blocks.mgetOrPut("panel", @[]).add Block(name: "panel", module: "widgets", doc: "panel height pixels high.", params: @[Param(name: "height", typ: "int", default: "", kind: kInt)], bodies: 1, run: b11_panel)
  blocks.mgetOrPut("pane", @[]).add Block(name: "pane", module: "widgets", doc: "An area height pixels high on the dialog's face (no frame) whose content scrolls when it is taller: the pages of a dialog that keeps its size (Preferences).", params: @[Param(name: "height", typ: "int", default: "", kind: kInt)], bodies: 1, run: b12_pane)
  blocks.mgetOrPut("menubar", @[]).add Block(name: "menubar", module: "widgets", doc: "The menu bar at the top of the window; call it first.", params: @[], bodies: 1, run: b13_menubar)
  blocks.mgetOrPut("menu", @[]).add Block(name: "menu", module: "widgets", doc: "A menu of the menu bar; body (its items) runs only while it is open.", params: @[Param(name: "title", typ: "string", default: "", kind: kStr)], bodies: 1, run: b14_menu)
  blocks.mgetOrPut("submenu", @[]).add Block(name: "submenu", module: "widgets", doc: "An item that opens a menu of its own -- in a menu, or in a submenu (four deep at most).", params: @[Param(name: "label", typ: "string", default: "", kind: kStr)], bodies: 1, run: b15_submenu)
  blocks.mgetOrPut("contextMenu", @[]).add Block(name: "contextMenu", module: "widgets", doc: "A menu that a right click (a long press on a touch screen) on the widget drawn last opens.", params: @[], bodies: 1, run: b16_contextMenu)
  blocks.mgetOrPut("popupMenu", @[]).add Block(name: "popupMenu", module: "widgets", doc: "The menu opened with openPopupMenu(key, x, y): menuItems in body; it closes when one is chosen, on Esc or a click outside.", params: @[Param(name: "key", typ: "string", default: "", kind: kStr)], bodies: 1, run: b17_popupMenu)
  blocks.mgetOrPut("toolbar", @[]).add Block(name: "toolbar", module: "widgets", doc: "A bar of tool buttons below the menu bar.", params: @[], bodies: 1, run: b18_toolbar)
  blocks.mgetOrPut("statusRow", @[]).add Block(name: "statusRow", module: "widgets", doc: "A status bar with controls in it (an editable zoom field, a menu arrow, texts), laid out by body -- usually one row. Separate the parts with statusSep. (statusbar is the one of texts only.)", params: @[], bodies: 1, run: b19_statusRow)
  blocks.mgetOrPut("dialog", @[]).add Block(name: "dialog", module: "widgets", doc: "A modal dialog, width pixels wide, shown while open is true. Esc, the close button (captionButtons) and the control-menu box close it; drag it by its title. Work that takes a while in it (its OK) is named by its title in the box that comes up.", params: @[Param(name: "open", typ: "var bool", default: "", kind: kVBool), Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "width", typ: "int", default: "", kind: kInt)], bodies: 1, run: b20_dialog)
  blocks.mgetOrPut("window", @[]).add Block(name: "window", module: "widgets", doc: "A window of the system's own besides the app's, w x h design pixels when it opens, shown while open is true: a tool palette, a second view for another monitor, a preview. It is laid out and drawn as the app's window is (menus, dialogs, tool bars in it are its own), at the place in the frame the app draws it; its close button sets open to false; it closes when it is no longer drawn. Where the syste", params: @[Param(name: "open", typ: "var bool", default: "", kind: kVBool), Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "w", typ: "int", default: "", kind: kInt), Param(name: "h", typ: "int", default: "", kind: kInt)], bodies: 1, run: b21_window)
  blocks.mgetOrPut("tree", @[]).add Block(name: "tree", module: "business", doc: "A tree view; sel is the path (\"Parent/Child\") of the selected node. Inside, branch and leaf make the nodes.", params: @[Param(name: "sel", typ: "var string", default: "", kind: kVStr), Param(name: "rows", typ: "int", default: "", kind: kInt)], bodies: 1, run: b22_tree)
  blocks.mgetOrPut("branch", @[]).add Block(name: "branch", module: "business", doc: "A node with children, shown in body while expanded.", params: @[Param(name: "label", typ: "string", default: "", kind: kStr), Param(name: "expanded", typ: "var bool", default: "", kind: kVBool)], bodies: 1, run: b23_branch)
  blocks.mgetOrPut("split", @[]).add Block(name: "split", module: "business", doc: "Two panes side by side; drag the bar between them (pos is its x).split(listW, 300): listbox items, sel, rows = -1 do: editArea text, lines = -1", params: @[Param(name: "pos", typ: "var int", default: "", kind: kVInt), Param(name: "height", typ: "int", default: "", kind: kInt)], bodies: 2, run: b25_split)
  blocks.mgetOrPut("vsplit", @[]).add Block(name: "vsplit", module: "business", doc: "Two panes above each other; drag the bar between them.", params: @[Param(name: "pos", typ: "var int", default: "", kind: kVInt), Param(name: "height", typ: "int", default: "", kind: kInt)], bodies: 2, run: b26_vsplit)
  blocks.mgetOrPut("sidePane", @[]).add Block(name: "sidePane", module: "business", doc: "main with a pane beside it (paneW wide, in design pixels) when there is room, else under it (paneH tall): the details pane of an explorer, the inspector of an editor. Dragging the bar between them changes paneW or paneH (keep them in the app's settings).sidePane(showDetails, detailsW, detailsH): listbox items, sel, rows = -1 do: factList(details(items[sel]))", params: @[Param(name: "show", typ: "bool", default: "", kind: kBool), Param(name: "paneW", typ: "var int", default: "", kind: kVInt), Param(name: "paneH", typ: "var int", default: "", kind: kVInt)], bodies: 2, run: b27_sidePane)
  blocks.mgetOrPut("field", @[]).add Block(name: "field", module: "business", doc: "A form row: caption in a label column, then the control(s). In a narrow space (a phone) the caption goes above the control instead.", params: @[Param(name: "caption", typ: "string", default: "", kind: kStr)], bodies: 1, run: b28_field)
  blocks.mgetOrPut("form", @[]).add Block(name: "form", module: "business", doc: "field rows with a label column labelWidth design pixels wide, or, with 0, as wide as the widest caption.", params: @[Param(name: "labelWidth", typ: "int", default: "", kind: kInt)], bodies: 1, run: b29_form)
  blocks.mgetOrPut("expander", @[]).add Block(name: "expander", module: "extras", doc: "A section that opens and closes (click its header, or Left/Right).", params: @[Param(name: "label", typ: "string", default: "", kind: kStr), Param(name: "open", typ: "var bool", default: "", kind: kVBool)], bodies: 1, run: b30_expander)
  blocks.mgetOrPut("card", @[]).add Block(name: "card", module: "extras", doc: "A panel drawn as a 3.1 group box (its title set into the top line); in an adaptive row, cards make a dashboard that reflows from one column (phone) to several.adaptive(260): card \"Sales\": label \"12,400\" card \"Orders\": label \"318\"", params: @[Param(name: "title", typ: "string", default: "", kind: kStr)], bodies: 1, run: b32_card)
  blocks.mgetOrPut("navPages", @[]).add Block(name: "navPages", module: "extras", doc: "The pages of a bottomNav or a navRail (0.99.32): body draws the page navPage -- while page changes, twice, the page going and the page coming together, as the bottomNav's or navRail's transition has them (navTransition) (faded, slid the way the places are in order) for a page's movement (motionFor, mkPage); the one going takes no input. At once with less movement asked.discard bottomNav([(nfHome, ", params: @[Param(name: "page", typ: "int", default: "", kind: kInt)], bodies: 1, run: b33_navPages)
  blocks.mgetOrPut("wizard", @[]).add Block(name: "wizard", module: "records", doc: "A dialog of steps (their names at the left, Back, Next >, Finish and Cancel at the bottom); body draws the page of step (a case step). Call stepDone(false) in a page whose fields are not filled in yet. Returns what was pressed: waFinish (then open is false), waCancel (also Esc), waNext, waBack (step already moved).", params: @[Param(name: "open", typ: "var bool", default: "", kind: kVBool), Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "step", typ: "var int", default: "", kind: kVInt), Param(name: "steps", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "width", typ: "int", default: "", kind: kInt)], bodies: 1, run: b34_wizard)
  blocks.mgetOrPut("propertySheet", @[]).add Block(name: "propertySheet", module: "records", doc: "A property sheet: the properties of something in pages of tabs (pages), OK, Cancel and Apply under them, as the guide has it. Title it \"Name Properties\". body draws the page of page (a case page) with controls bound to copies of the values -- set changed when one is changed --; on saOk and saApply put the copies into the real thing, on saCancel (and when it opens) make them again from it. Switchin", params: @[Param(name: "open", typ: "var bool", default: "", kind: kVBool), Param(name: "title", typ: "string", default: "", kind: kStr), Param(name: "page", typ: "var int", default: "", kind: kVInt), Param(name: "pages", typ: "openArray[string]", default: "", kind: kStrs), Param(name: "width", typ: "int", default: "", kind: kInt), Param(name: "changed", typ: "var bool", default: "", kind: kVBool)], bodies: 1, run: b35_propertySheet)
  blocks.mgetOrPut("mdiArea", @[]).add Block(name: "mdiArea", module: "desktop", doc: "A workspace for mdiWindows: mdiArea(-1): mdiWindow(w1): ....", params: @[Param(name: "height", typ: "int", default: "", kind: kInt)], bodies: 1, run: b36_mdiArea)
  blocks.mgetOrPut("mdiArea", @[]).add Block(name: "mdiArea", module: "desktop", doc: "An area with its own windows when there are several (key names it for mdiCascade, mdiTile and mdiWindowMenu).", params: @[Param(name: "height", typ: "int", default: "", kind: kInt), Param(name: "key", typ: "string", default: "", kind: kStr)], bodies: 1, run: b37_mdiArea)
  blocks.mgetOrPut("kpiRow", @[]).add Block(name: "kpiRow", module: "planning", doc: "Tiles side by side, as many as fit (each at least minW design pixels wide), wrapping onto more lines on phones.", params: @[Param(name: "minW", typ: "int", default: "", kind: kInt)], bodies: 1, run: b39_kpiRow)
  blocks.mgetOrPut("kpiRow", @[]).add Block(name: "kpiRow", module: "planning", doc: "Tiles side by side, as many as fit, wrapping onto more lines on phones.", params: @[], bodies: 1, run: b40_kpiRow)
  blocks.mgetOrPut("canvas2d", @[]).add Block(name: "canvas2d", module: "canvas2d", doc: "A canvas w x h (logical pixels; w <= 0: the room's width) in the layout, its context named ctx in body:canvas2d(ctx, 300, 200): ctx.fillStyle = \"navy\" ctx.fillRect(10, 10, 100, 50) if ctx.input.clicked: echo \"clicked at \", ctx.input.x, \", \", ctx.input.y", params: @[Param(name: "ctx", typ: "untyped", default: "", kind: kNone), Param(name: "w", typ: "int", default: "", kind: kInt), Param(name: "h", typ: "int", default: "", kind: kInt)], bodies: 1, run: b42_canvas2d)
  blocks.mgetOrPut("wheelGroup", @[]).add Block(name: "wheelGroup", module: "mobile", doc: "Wheels side by side as one picker, the way phones show a day or a time: one frame round them, one band across them (Classic: each in its own box).wheelGroup: wheelPicker(sizes, size, w = 110) wheelPicker(colors, color, w = 90)", params: @[], bodies: 1, run: b44_wheelGroup)
  blocks.mgetOrPut("modalSheet", @[]).add Block(name: "modalSheet", module: "mobile", doc: "A sheet for a task of its own -- a new event, a message to write, an account to add -- with Cancel and Done on a bar at its top, as the guide has it: the whole screen on a phone, sliding up from below; on a tablet or a desktop a sheet in the middle of the window, what is behind it dimmed. A tap beside it doesn't close it (the work in it would be lost); Esc and the phone's Back are Cancel, Enter is", params: @[Param(name: "open", typ: "var bool", default: "", kind: kVBool), Param(name: "title", typ: "string", default: "", kind: kStr)], bodies: 1, run: b45_modalSheet)
  blocks.mgetOrPut("bottomSheet", @[]).add Block(name: "bottomSheet", module: "mobile", doc: "A sheet that comes up from the bottom of the window while open, over the rest (dimmed), with a handle and its title at its top: filters, options, a short form. The full width on a phone, 560 pixels at most elsewhere. Esc, the phone's Back, a tap beside it or a drag of its top downward close it.", params: @[Param(name: "open", typ: "var bool", default: "", kind: kVBool), Param(name: "title", typ: "string", default: "", kind: kStr)], bodies: 1, run: b46_bottomSheet)
  blocks.mgetOrPut("popover", @[]).add Block(name: "popover", module: "mobile", doc: "A bubble with an arrow to anchor -- the button that opened it (ui.lastRect right after it) --, under it or over it as there is room, width pixels wide, while open: a few controls or a note about it. Esc or a click outside it closes it.", params: @[Param(name: "open", typ: "var bool", default: "", kind: kVBool), Param(name: "anchor", typ: "Rect", default: "", kind: kRect), Param(name: "width", typ: "int", default: "", kind: kInt)], bodies: 1, run: b47_popover)
  blocks.mgetOrPut("sideMenu", @[]).add Block(name: "sideMenu", module: "mobile", doc: "The app's places in a menu that slides out from the left edge while open (the right one in a right-to-left interface), over the page -- dimmed beside it --, as tall as the window, width pixels wide at most: its sideMenuItems and sideMenuHeaders, a search box, a panel when they are many. Esc, the phone's Back, a tap beside it close it. On a tablet the same items sit down the left of the window, alw", params: @[Param(name: "open", typ: "var bool", default: "", kind: kVBool), Param(name: "width", typ: "int", default: "", kind: kInt)], bodies: 1, run: b48_sideMenu)
  blocks.mgetOrPut("tableGroup", @[]).add Block(name: "tableGroup", module: "mobile", doc: "Rows (tableRow, tableSwitch, tableButton) in a group, as a phone's settings show them: header over it, footer (a note) under it. Gloss: a white rounded group with a gray line round it on the window, a line between its rows; Glass: a rounded card; Classic: a sunk white field.", params: @[Param(name: "header", typ: "string", default: "", kind: kStr), Param(name: "footer", typ: "string", default: "", kind: kStr)], bodies: 1, run: b49_tableGroup)
  blocks.mgetOrPut("tableGroup", @[]).add Block(name: "tableGroup", module: "mobile", doc: "A group of rows with a header and no footer (see the other tableGroup).", params: @[Param(name: "header", typ: "string", default: "", kind: kStr)], bodies: 1, run: b50_tableGroup)
  blocks.mgetOrPut("editTableGroup", @[]).add Block(name: "editTableGroup", module: "mobile", doc: "A group of rows that an Edit button puts in edit mode (editing): a red minus before each row -- tapped, a Delete button at its end; tapped, the row's deleted -- and a grip at each one's end to drag it to another place (tableMoved says where to). Out of edit mode it is a plain tableGroup. The navigation bar's Edit becomes Done while editing (navBar(..., action = if editing: \"Done\" else: \"Edit\")). I", params: @[Param(name: "header", typ: "string", default: "", kind: kStr), Param(name: "editing", typ: "bool", default: "", kind: kBool)], bodies: 1, run: b51_editTableGroup)
  blocks.mgetOrPut("growing", @[]).add Block(name: "growing", module: "modern", doc: "A page (or a panel) that grows out of the card that opened it, src -- the card's ui.lastRect kept when it was tapped -- to the whole window as it first shows, as a phone's album opens out of its cover. key tells pages apart (the album's id). Draw the page in body as always; with motion reduced it is simply there.", params: @[Param(name: "key", typ: "string", default: "", kind: kStr), Param(name: "src", typ: "Rect", default: "", kind: kRect)], bodies: 1, run: b52_growing)
  blocks.mgetOrPut("risen", @[]).add Block(name: "risen", module: "dashboard", doc: "(0.99.32) body comes in as its page opens -- up a little, from clear --, the i-th part after the ones before it (staggered): timed from the page's opening by itself (pageOpened: a bottomNav's place, a page pushed), no time of the app's to keep. It stands where it is at once with less movement asked, and while its page goes (navPages). beginRisen takes the rest: its time, its stagger, how far, from", params: @[Param(name: "i", typ: "int", default: "", kind: kInt)], bodies: 1, run: b53_risen)
  blocks.mgetOrPut("surfaceCard", @[]).add Block(name: "surfaceCard", module: "dashboard", doc: "(0.99.32) A card as tall as what is in it (a frame later, as a dialog's), in the look's face (cardFace): body laid out inside it, the look's room round it. As an expression, its Hit. beginSurfaceCard takes the rest: its room, corner, tint, a tap, a shadow.", params: @[], bodies: 1, run: b55_surfaceCard)
  blocks.mgetOrPut("surfaceCard", @[]).add Block(name: "surfaceCard", module: "dashboard", doc: "A card with title at its top (a screen reader's name for it, and RETRO_SCRIPT's); cardTrailing puts a control at the title's end.surfaceCard(\"The last minute\"): cardTrailing: pill(\"Busy\", warnColor()) trendChart(trend, 0, 100, version = sampleNo)", params: @[Param(name: "title", typ: "string", default: "", kind: kStr)], bodies: 1, run: b56_surfaceCard)
  blocks.mgetOrPut("cardTrailing", @[]).add Block(name: "cardTrailing", module: "dashboard", doc: "(0.99.32) In a surfaceCard with a title: body at the end of the title's line (a pill, a button, a switch).", params: @[], bodies: 1, run: b57_cardTrailing)
  blocks.mgetOrPut("sidebar", @[]).add Block(name: "sidebar", module: "shellparts", doc: "(0.99.32) A pane at the side of a row -- a browser's tabs, an editor's files --, width design pixels wide (dragging its edge changes it), folding away and back as open changes. Put it first in a row([0, -1]), the page after it. sidebarSwipe in it: pages swiped between. A screen reader reads it as a pane.", params: @[Param(name: "open", typ: "var bool", default: "", kind: kVBool), Param(name: "width", typ: "var int", default: "", kind: kVInt)], bodies: 1, run: b58_sidebar)
  blocks.mgetOrPut("peekWindow", @[]).add Block(name: "peekWindow", module: "shellparts", doc: "(0.99.32) A window over the page while open -- a link looked at before it is opened, a picture, a note --: title on its bar, body in it (a webView the whole of it: height = -1), what is behind it dimmed. Its bar's Expand makes it as big as the window (expanded; again: back), Close, Esc, the phone's Back or a press beside it dismiss it.", params: @[Param(name: "open", typ: "var bool", default: "", kind: kVBool), Param(name: "expanded", typ: "var bool", default: "", kind: kVBool), Param(name: "title", typ: "string", default: "", kind: kStr)], bodies: 1, run: b59_peekWindow)
  blocks.mgetOrPut("withId", @[]).add Block(name: "withId", module: "core", doc: "Give the widgets in body their own id scope (e.g. per list row).", params: @[Param(name: "key", typ: "typed", default: "", kind: kStr)], bodies: 1, run: b60_withId)
  blocks.mgetOrPut("area", @[]).add Block(name: "area", module: "core", doc: "An area F6 and Shift+F6 go to (see beginArea).", params: @[Param(name: "key", typ: "string", default: "", kind: kStr)], bodies: 1, run: b61_area)
  blocks.mgetOrPut("row", @[]).add Block(name: "row", module: "core", doc: "Widgets side by side, each at its natural width (wrapping when full).", params: @[], bodies: 1, run: b62_row)
  blocks.mgetOrPut("row", @[]).add Block(name: "row", module: "core", doc: "Widgets side by side in columns: a width > 0 is fixed, -1 shares the rest, 0 is the widget's own width. More widgets than widths wrap. The widths are design pixels, scaled as everything is: write row([80, -1]), not row([dp(80), -1]) (that scales twice: the columns too wide on a tablet or a phone); widths measured on the screen (a text's width) go to rowPx.", params: @[Param(name: "widths", typ: "openArray[int]", default: "", kind: kInts)], bodies: 1, run: b63_row)
  blocks.mgetOrPut("rowPx", @[]).add Block(name: "rowPx", module: "core", doc: "row with widths in logical pixels, as they are (measured on the screen: textWidth, dp): not scaled again.", params: @[Param(name: "widths", typ: "openArray[int]", default: "", kind: kInts)], bodies: 1, run: b64_rowPx)
  blocks.mgetOrPut("col", @[]).add Block(name: "col", module: "core", doc: "Widgets stacked top to bottom (a column inside a row).", params: @[], bodies: 1, run: b65_col)
  blocks.mgetOrPut("col", @[]).add Block(name: "col", module: "core", doc: "A column width design pixels wide.", params: @[Param(name: "width", typ: "int", default: "", kind: kInt)], bodies: 1, run: b66_col)
  blocks.mgetOrPut("adaptive", @[]).add Block(name: "adaptive", module: "core", doc: "As many equal columns as fit, each at least minW design pixels wide; the widgets (groups, cards) of body flow through them and wrap. One column on a phone, three on a desktop -- with the same code.", params: @[Param(name: "minW", typ: "int", default: "", kind: kInt)], bodies: 1, run: b67_adaptive)
  enumValues["AccessRole"] = @["arWindow", "arPane", "arGroup", "arLabel", "arButton", "arToggleButton", "arCheckBox", "arRadioButton", "arTextField", "arTextArea", "arPasswordField", "arComboBox", "arList", "arListItem", "arSlider", "arSpinButton", "arProgressBar", "arScrollBar", "arMenuBar", "arMenu", "arMenuItem", "arToolBar", "arStatusBar", "arTabList", "arTab", "arTree", "arTreeItem", "arTable", "arRow", "arCell", "arColumnHeader", "arDialog", "arLink", "arImage", "arHeading", "arSeparator", "arToolTip", "arAlert"]
  enumValues["Align"] = @["alLeft", "alCenter", "alRight"]
  enumValues["BannerKind"] = @["bkInfo", "bkSuccess", "bkWarning", "bkError"]
  enumValues["BarcodeKind"] = @["bcEan13", "bcUpcA", "bcEan8", "bcCode128", "bcCode39"]
  enumValues["BigTone"] = @["btGray", "btGreen", "btRed", "btBlue"]
  enumValues["BubbleKind"] = @["bkTheirs", "bkMine", "bkMineText"]
  enumValues["ButtonLook"] = @["blDefault", "blIconOnly", "blTextOnly", "blTextBelow", "blTextBeside"]
  enumValues["CameraFacing"] = @["cfAny", "cfBack", "cfFront", "cfExternal"]
  enumValues["CameraFlash"] = @["cflOff", "cflAuto", "cflOn", "cflTorch"]
  enumValues["CellKind"] = @["ckText", "ckNumber", "ckCheck", "ckColor", "ckProgress", "ckChoice", "ckButton", "ckLink", "ckIcon", "ckCustom"]
  enumValues["ChartKind"] = @["chBar", "chBarH", "chStacked", "chStacked100", "chLine", "chArea", "chStackedArea", "chCombo", "chPie", "chDonut", "chScatter", "chBubble", "chWaterfall", "chFunnel", "chGauge", "chCandle", "chHistogram", "chHeatmap", "chRadar", "chTreemap", "chBullet"]
  enumValues["Dir"] = @["dUp", "dDown", "dLeft", "dRight"]
  enumValues["Elevation"] = @["elControl", "elCard", "elFloat"]
  enumValues["FileGroups"] = @["grNone", "grKind", "grDate", "grSize", "grTag"]
  enumValues["FileMode"] = @["fmOpen", "fmSave", "fmFolder"]
  enumValues["FileTag"] = @["ftRed", "ftOrange", "ftYellow", "ftGreen", "ftBlue", "ftPurple", "ftGray"]
  enumValues["FileView"] = @["fvDetails", "fvIcons", "fvTiles", "fvSmallIcons", "fvColumns", "fvList"]
  enumValues["GlassShow"] = @["gsClear", "gsFrosted", "gsSolid", "gsTint"]
  enumValues["GroupLook"] = @["glEtched", "glCaption"]
  enumValues["HeaderSide"] = @["hsLeft", "hsCenter", "hsRight"]
  enumValues["KeyCode"] = @["KeyNone", "KeyA", "KeyB", "KeyC", "KeyD", "KeyE", "KeyF", "KeyG", "KeyH", "KeyI", "KeyJ", "KeyK", "KeyL", "KeyM", "KeyN", "KeyO", "KeyP", "KeyQ", "KeyR", "KeyS", "KeyT", "KeyU", "KeyV", "KeyW", "KeyX", "KeyY", "KeyZ", "Key0", "Key1", "Key2", "Key3", "Key4", "Key5", "Key6", "Key7", "Key8", "Key9", "KeyF1", "KeyF2", "KeyF3", "KeyF4", "KeyF5", "KeyF6", "KeyF7", "KeyF8", "KeyF9", "KeyF10", "KeyF11", "KeyF12", "KeyEnter", "KeySpace", "KeyEsc", "KeyTab", "KeyBackspace", "KeyDelete", "KeyInsert", "KeyLeft", "KeyRight", "KeyUp", "KeyDown", "KeyPageUp", "KeyPageDown", "KeyHome", "KeyEnd", "KeyCapslock", "KeyComma", "KeyPeriod", "KeySlash", "KeyMinus", "KeyEqual", "KeyPlus", "KeyLeftBracket", "KeyRightBracket", "KeySemicolon", "KeyQuote", "KeyBackslash", "KeyBackquote", "KeyMenu"]
  enumValues["MediaKey"] = @["mkPlay", "mkPause", "mkPlayPause", "mkStop", "mkNext", "mkPrevious", "mkSeekTo", "mkSeekBy", "mkRaise"]
  enumValues["Modifier"] = @["ShiftPressed", "CtrlPressed", "AltPressed", "GuiPressed"]
  enumValues["MotionKind"] = @["mkPress", "mkState", "mkPopover", "mkPage"]
  enumValues["MsgIcon"] = @["miNone", "miInfo", "miQuestion", "miWarning", "miStop"]
  enumValues["NavTransition"] = @["ptNone", "ptFade", "ptSlide"]
  enumValues["NineEdge"] = @["neStretch", "neTile"]
  enumValues["PadButton"] = @["pbA", "pbB", "pbX", "pbY", "pbLeftBumper", "pbRightBumper", "pbLeftTrigger", "pbRightTrigger", "pbBack", "pbStart", "pbLeftStick", "pbRightStick", "pbUp", "pbDown", "pbLeft", "pbRight", "pbGuide"]
  enumValues["PictureFit"] = @["pfCover", "pfContain", "pfTop"]
  enumValues["RangePreset"] = @["rpCustom", "rpToday", "rpYesterday", "rpThisWeek", "rpLastWeek", "rpThisMonth", "rpLastMonth", "rpThisQuarter", "rpLastQuarter", "rpThisYear", "rpLastYear", "rpLast7", "rpLast30", "rpLast90"]
  enumValues["RiseFrom"] = @["rfBelow", "rfRight", "rfOpen"]
  enumValues["RoundKind"] = @["rkAdd", "rkRemove", "rkDetail", "rkInfo"]
  enumValues["ShelfShape"] = @["ssPoster", "ssWide", "ssSquare"]
  enumValues["TabLook"] = @["tlDocument", "tlPalette"]
  enumValues["TableAccessory"] = @["taNone", "taChevron", "taCheck", "taInfo"]
  enumValues["Texture"] = @["txLinen", "txPaper", "txFelt", "txLeather", "txPinstripe"]
  enumValues["UiSound"] = @["usClick", "usNotify", "usSuccess", "usWarning", "usError"]
  enumValues["Waveform"] = @["wSine", "wSquare", "wTriangle", "wSaw"]
  enumValues["WebPermission"] = @["wpCamera", "wpMicrophone", "wpLocation", "wpNotifications"]
  stringConsts["RetroCredit"] = RetroCredit
  stringConsts["RetroDeveloper"] = RetroDeveloper
  stringConsts["RetroEmail"] = RetroEmail
  stringConsts["RetroFontCredit"] = RetroFontCredit
  stringConsts["RetroHandle"] = RetroHandle
  stringConsts["RetroVersion"] = RetroVersion
  stringConsts["RetroWebsite"] = RetroWebsite
  stringConsts["TagClose"] = TagClose
  stringConsts["TagOpen"] = TagOpen
  stringConsts["appFontKey"] = appFontKey
  stringConsts["nfAlert"] = nfAlert
  stringConsts["nfAlertCircle"] = nfAlertCircle
  stringConsts["nfAlignCenter"] = nfAlignCenter
  stringConsts["nfAlignJustify"] = nfAlignJustify
  stringConsts["nfAlignLeft"] = nfAlignLeft
  stringConsts["nfAlignRight"] = nfAlignRight
  stringConsts["nfAndroid"] = nfAndroid
  stringConsts["nfAngleDoubleLeft"] = nfAngleDoubleLeft
  stringConsts["nfAngleDoubleRight"] = nfAngleDoubleRight
  stringConsts["nfApple"] = nfApple
  stringConsts["nfApplication"] = nfApplication
  stringConsts["nfArchive"] = nfArchive
  stringConsts["nfAreaChart"] = nfAreaChart
  stringConsts["nfArrowDown"] = nfArrowDown
  stringConsts["nfArrowLeft"] = nfArrowLeft
  stringConsts["nfArrowRight"] = nfArrowRight
  stringConsts["nfArrowUp"] = nfArrowUp
  stringConsts["nfAt"] = nfAt
  stringConsts["nfBackward"] = nfBackward
  stringConsts["nfBan"] = nfBan
  stringConsts["nfBarChart"] = nfBarChart
  stringConsts["nfBars"] = nfBars
  stringConsts["nfBattery"] = nfBattery
  stringConsts["nfBell"] = nfBell
  stringConsts["nfBellSlash"] = nfBellSlash
  stringConsts["nfBluetooth"] = nfBluetooth
  stringConsts["nfBold"] = nfBold
  stringConsts["nfBolt"] = nfBolt
  stringConsts["nfBook"] = nfBook
  stringConsts["nfBookmark"] = nfBookmark
  stringConsts["nfBox"] = nfBox
  stringConsts["nfBriefcase"] = nfBriefcase
  stringConsts["nfBug"] = nfBug
  stringConsts["nfBuilding"] = nfBuilding
  stringConsts["nfC"] = nfC
  stringConsts["nfCalculator"] = nfCalculator
  stringConsts["nfCalendar"] = nfCalendar
  stringConsts["nfCalendarCheck"] = nfCalendarCheck
  stringConsts["nfCamera"] = nfCamera
  stringConsts["nfCancel"] = nfCancel
  stringConsts["nfCaretDown"] = nfCaretDown
  stringConsts["nfCaretLeft"] = nfCaretLeft
  stringConsts["nfCaretRight"] = nfCaretRight
  stringConsts["nfCaretUp"] = nfCaretUp
  stringConsts["nfCellphone"] = nfCellphone
  stringConsts["nfCheck"] = nfCheck
  stringConsts["nfCheckCircle"] = nfCheckCircle
  stringConsts["nfCheckSquare"] = nfCheckSquare
  stringConsts["nfCheckboxBlank"] = nfCheckboxBlank
  stringConsts["nfCheckboxMarked"] = nfCheckboxMarked
  stringConsts["nfCheckboxMultiple"] = nfCheckboxMultiple
  stringConsts["nfChevronDown"] = nfChevronDown
  stringConsts["nfChevronLeft"] = nfChevronLeft
  stringConsts["nfChevronRight"] = nfChevronRight
  stringConsts["nfChevronUp"] = nfChevronUp
  stringConsts["nfCircle"] = nfCircle
  stringConsts["nfCircleNotch"] = nfCircleNotch
  stringConsts["nfCircleO"] = nfCircleO
  stringConsts["nfClipboard"] = nfClipboard
  stringConsts["nfClock"] = nfClock
  stringConsts["nfCloseCircle"] = nfCloseCircle
  stringConsts["nfCloud"] = nfCloud
  stringConsts["nfCloudDownload"] = nfCloudDownload
  stringConsts["nfCloudUpload"] = nfCloudUpload
  stringConsts["nfCode"] = nfCode
  stringConsts["nfCog"] = nfCog
  stringConsts["nfCogs"] = nfCogs
  stringConsts["nfColumns"] = nfColumns
  stringConsts["nfComment"] = nfComment
  stringConsts["nfComments"] = nfComments
  stringConsts["nfCompass"] = nfCompass
  stringConsts["nfCompress"] = nfCompress
  stringConsts["nfConsole"] = nfConsole
  stringConsts["nfContentSave"] = nfContentSave
  stringConsts["nfCopy"] = nfCopy
  stringConsts["nfCpp"] = nfCpp
  stringConsts["nfCreditCard"] = nfCreditCard
  stringConsts["nfCrop"] = nfCrop
  stringConsts["nfCss"] = nfCss
  stringConsts["nfCube"] = nfCube
  stringConsts["nfCubes"] = nfCubes
  stringConsts["nfCut"] = nfCut
  stringConsts["nfDatabase"] = nfDatabase
  stringConsts["nfDesktop"] = nfDesktop
  stringConsts["nfDockLeft"] = nfDockLeft
  stringConsts["nfDotCircle"] = nfDotCircle
  stringConsts["nfDotsGrid"] = nfDotsGrid
  stringConsts["nfDownload"] = nfDownload
  stringConsts["nfEdit"] = nfEdit
  stringConsts["nfEllipsisH"] = nfEllipsisH
  stringConsts["nfEllipsisV"] = nfEllipsisV
  stringConsts["nfEnvelope"] = nfEnvelope
  stringConsts["nfEraser"] = nfEraser
  stringConsts["nfExclamation"] = nfExclamation
  stringConsts["nfExpand"] = nfExpand
  stringConsts["nfExternalLink"] = nfExternalLink
  stringConsts["nfEye"] = nfEye
  stringConsts["nfEyeSlash"] = nfEyeSlash
  stringConsts["nfFile"] = nfFile
  stringConsts["nfFileAudio"] = nfFileAudio
  stringConsts["nfFileCode"] = nfFileCode
  stringConsts["nfFileCog"] = nfFileCog
  stringConsts["nfFileCsv"] = nfFileCsv
  stringConsts["nfFileDocument"] = nfFileDocument
  stringConsts["nfFileExcel"] = nfFileExcel
  stringConsts["nfFileExport"] = nfFileExport
  stringConsts["nfFileFind"] = nfFileFind
  stringConsts["nfFileHidden"] = nfFileHidden
  stringConsts["nfFileImage"] = nfFileImage
  stringConsts["nfFileImport"] = nfFileImport
  stringConsts["nfFileMove"] = nfFileMove
  stringConsts["nfFilePdf"] = nfFilePdf
  stringConsts["nfFilePowerpoint"] = nfFilePowerpoint
  stringConsts["nfFileQuestion"] = nfFileQuestion
  stringConsts["nfFileRestore"] = nfFileRestore
  stringConsts["nfFileText"] = nfFileText
  stringConsts["nfFileTree"] = nfFileTree
  stringConsts["nfFileVideo"] = nfFileVideo
  stringConsts["nfFileWord"] = nfFileWord
  stringConsts["nfFileZip"] = nfFileZip
  stringConsts["nfFiles"] = nfFiles
  stringConsts["nfFilm"] = nfFilm
  stringConsts["nfFilter"] = nfFilter
  stringConsts["nfFire"] = nfFire
  stringConsts["nfFlag"] = nfFlag
  stringConsts["nfFolder"] = nfFolder
  stringConsts["nfFolderCog"] = nfFolderCog
  stringConsts["nfFolderDownload"] = nfFolderDownload
  stringConsts["nfFolderHome"] = nfFolderHome
  stringConsts["nfFolderImage"] = nfFolderImage
  stringConsts["nfFolderLock"] = nfFolderLock
  stringConsts["nfFolderMove"] = nfFolderMove
  stringConsts["nfFolderMusic"] = nfFolderMusic
  stringConsts["nfFolderNetwork"] = nfFolderNetwork
  stringConsts["nfFolderOpen"] = nfFolderOpen
  stringConsts["nfFolderPlus"] = nfFolderPlus
  stringConsts["nfFolderSearch"] = nfFolderSearch
  stringConsts["nfFolderStar"] = nfFolderStar
  stringConsts["nfFolderUpload"] = nfFolderUpload
  stringConsts["nfFolderZip"] = nfFolderZip
  stringConsts["nfFont"] = nfFont
  stringConsts["nfFontFile"] = nfFontFile
  stringConsts["nfFormatSize"] = nfFormatSize
  stringConsts["nfForward"] = nfForward
  stringConsts["nfGift"] = nfGift
  stringConsts["nfGit"] = nfGit
  stringConsts["nfGithub"] = nfGithub
  stringConsts["nfGlobe"] = nfGlobe
  stringConsts["nfGo"] = nfGo
  stringConsts["nfGraduation"] = nfGraduation
  stringConsts["nfGrip"] = nfGrip
  stringConsts["nfHarddisk"] = nfHarddisk
  stringConsts["nfHashtag"] = nfHashtag
  stringConsts["nfHdd"] = nfHdd
  stringConsts["nfHeader"] = nfHeader
  stringConsts["nfHeart"] = nfHeart
  stringConsts["nfHeartO"] = nfHeartO
  stringConsts["nfHelpCircle"] = nfHelpCircle
  stringConsts["nfHex"] = nfHex
  stringConsts["nfHistory"] = nfHistory
  stringConsts["nfHome"] = nfHome
  stringConsts["nfHourglass"] = nfHourglass
  stringConsts["nfHtml"] = nfHtml
  stringConsts["nfImage"] = nfImage
  stringConsts["nfImageMultiple"] = nfImageMultiple
  stringConsts["nfInbox"] = nfInbox
  stringConsts["nfIndent"] = nfIndent
  stringConsts["nfInfo"] = nfInfo
  stringConsts["nfInfoOutline"] = nfInfoOutline
  stringConsts["nfItalic"] = nfItalic
  stringConsts["nfJava"] = nfJava
  stringConsts["nfJavascript"] = nfJavascript
  stringConsts["nfJson"] = nfJson
  stringConsts["nfKey"] = nfKey
  stringConsts["nfKeyboard"] = nfKeyboard
  stringConsts["nfLanguage"] = nfLanguage
  stringConsts["nfLaptop"] = nfLaptop
  stringConsts["nfLeaf"] = nfLeaf
  stringConsts["nfLetterCase"] = nfLetterCase
  stringConsts["nfLevelUp"] = nfLevelUp
  stringConsts["nfLightbulb"] = nfLightbulb
  stringConsts["nfLineChart"] = nfLineChart
  stringConsts["nfLink"] = nfLink
  stringConsts["nfLinux"] = nfLinux
  stringConsts["nfList"] = nfList
  stringConsts["nfListOl"] = nfListOl
  stringConsts["nfListUl"] = nfListUl
  stringConsts["nfLoading"] = nfLoading
  stringConsts["nfLock"] = nfLock
  stringConsts["nfMagic"] = nfMagic
  stringConsts["nfMap"] = nfMap
  stringConsts["nfMapMarker"] = nfMapMarker
  stringConsts["nfMarkdown"] = nfMarkdown
  stringConsts["nfMicrochip"] = nfMicrochip
  stringConsts["nfMicrophone"] = nfMicrophone
  stringConsts["nfMinus"] = nfMinus
  stringConsts["nfMinusCircle"] = nfMinusCircle
  stringConsts["nfMobile"] = nfMobile
  stringConsts["nfMoney"] = nfMoney
  stringConsts["nfMoon"] = nfMoon
  stringConsts["nfMovie"] = nfMovie
  stringConsts["nfMusic"] = nfMusic
  stringConsts["nfMusicBox"] = nfMusicBox
  stringConsts["nfMusicNote"] = nfMusicNote
  stringConsts["nfNewspaper"] = nfNewspaper
  stringConsts["nfNim"] = nfNim
  stringConsts["nfOutdent"] = nfOutdent
  stringConsts["nfPackage"] = nfPackage
  stringConsts["nfPaintBrush"] = nfPaintBrush
  stringConsts["nfPalette"] = nfPalette
  stringConsts["nfPaperclip"] = nfPaperclip
  stringConsts["nfPaste"] = nfPaste
  stringConsts["nfPause"] = nfPause
  stringConsts["nfPencil"] = nfPencil
  stringConsts["nfPhone"] = nfPhone
  stringConsts["nfPieChart"] = nfPieChart
  stringConsts["nfPin"] = nfPin
  stringConsts["nfPlay"] = nfPlay
  stringConsts["nfPlug"] = nfPlug
  stringConsts["nfPlus"] = nfPlus
  stringConsts["nfPlusCircle"] = nfPlusCircle
  stringConsts["nfPower"] = nfPower
  stringConsts["nfPrint"] = nfPrint
  stringConsts["nfPython"] = nfPython
  stringConsts["nfQuestion"] = nfQuestion
  stringConsts["nfQuote"] = nfQuote
  stringConsts["nfRadioBlank"] = nfRadioBlank
  stringConsts["nfRadioMarked"] = nfRadioMarked
  stringConsts["nfRandom"] = nfRandom
  stringConsts["nfRecycle"] = nfRecycle
  stringConsts["nfRedo"] = nfRedo
  stringConsts["nfRefresh"] = nfRefresh
  stringConsts["nfRenameBox"] = nfRenameBox
  stringConsts["nfRetweet"] = nfRetweet
  stringConsts["nfRocket"] = nfRocket
  stringConsts["nfRust"] = nfRust
  stringConsts["nfSave"] = nfSave
  stringConsts["nfSdCard"] = nfSdCard
  stringConsts["nfSdCardAlt"] = nfSdCardAlt
  stringConsts["nfSearch"] = nfSearch
  stringConsts["nfSearchMinus"] = nfSearchMinus
  stringConsts["nfSearchPlus"] = nfSearchPlus
  stringConsts["nfSelectAll"] = nfSelectAll
  stringConsts["nfSelection"] = nfSelection
  stringConsts["nfSend"] = nfSend
  stringConsts["nfServer"] = nfServer
  stringConsts["nfShare"] = nfShare
  stringConsts["nfShareSquare"] = nfShareSquare
  stringConsts["nfShell"] = nfShell
  stringConsts["nfShield"] = nfShield
  stringConsts["nfShoppingCart"] = nfShoppingCart
  stringConsts["nfSignIn"] = nfSignIn
  stringConsts["nfSignOut"] = nfSignOut
  stringConsts["nfSitemap"] = nfSitemap
  stringConsts["nfSliders"] = nfSliders
  stringConsts["nfSort"] = nfSort
  stringConsts["nfSortAlpha"] = nfSortAlpha
  stringConsts["nfSortAsc"] = nfSortAsc
  stringConsts["nfSortDesc"] = nfSortDesc
  stringConsts["nfSpinner"] = nfSpinner
  stringConsts["nfSplitVertical"] = nfSplitVertical
  stringConsts["nfSquare"] = nfSquare
  stringConsts["nfStar"] = nfStar
  stringConsts["nfStarO"] = nfStarO
  stringConsts["nfStepBackward"] = nfStepBackward
  stringConsts["nfStepForward"] = nfStepForward
  stringConsts["nfStop"] = nfStop
  stringConsts["nfStrikethrough"] = nfStrikethrough
  stringConsts["nfSun"] = nfSun
  stringConsts["nfSwapVertical"] = nfSwapVertical
  stringConsts["nfSync"] = nfSync
  stringConsts["nfTable"] = nfTable
  stringConsts["nfTablet"] = nfTablet
  stringConsts["nfTag"] = nfTag
  stringConsts["nfTags"] = nfTags
  stringConsts["nfTerminal"] = nfTerminal
  stringConsts["nfTextBox"] = nfTextBox
  stringConsts["nfTextSearch"] = nfTextSearch
  stringConsts["nfTh"] = nfTh
  stringConsts["nfThLarge"] = nfThLarge
  stringConsts["nfThList"] = nfThList
  stringConsts["nfThemeLightDark"] = nfThemeLightDark
  stringConsts["nfThumbsDown"] = nfThumbsDown
  stringConsts["nfThumbsUp"] = nfThumbsUp
  stringConsts["nfThumbtack"] = nfThumbtack
  stringConsts["nfTimes"] = nfTimes
  stringConsts["nfTimesCircle"] = nfTimesCircle
  stringConsts["nfToggleOff"] = nfToggleOff
  stringConsts["nfToggleOn"] = nfToggleOn
  stringConsts["nfToggleSwitch"] = nfToggleSwitch
  stringConsts["nfToggleSwitchOff"] = nfToggleSwitchOff
  stringConsts["nfTranslate"] = nfTranslate
  stringConsts["nfTrash"] = nfTrash
  stringConsts["nfTrashCan"] = nfTrashCan
  stringConsts["nfTrophy"] = nfTrophy
  stringConsts["nfUnderline"] = nfUnderline
  stringConsts["nfUndo"] = nfUndo
  stringConsts["nfUnlink"] = nfUnlink
  stringConsts["nfUnlock"] = nfUnlock
  stringConsts["nfUpload"] = nfUpload
  stringConsts["nfUsb"] = nfUsb
  stringConsts["nfUser"] = nfUser
  stringConsts["nfUserPlus"] = nfUserPlus
  stringConsts["nfUsers"] = nfUsers
  stringConsts["nfVideo"] = nfVideo
  stringConsts["nfViewGrid"] = nfViewGrid
  stringConsts["nfViewList"] = nfViewList
  stringConsts["nfViewModule"] = nfViewModule
  stringConsts["nfVolumeOff"] = nfVolumeOff
  stringConsts["nfVolumeUp"] = nfVolumeUp
  stringConsts["nfWarning"] = nfWarning
  stringConsts["nfWifi"] = nfWifi
  stringConsts["nfWindowClose"] = nfWindowClose
  stringConsts["nfWindowMaximize"] = nfWindowMaximize
  stringConsts["nfWindowMinimize"] = nfWindowMinimize
  stringConsts["nfWindowRestore"] = nfWindowRestore
  stringConsts["nfWindows"] = nfWindows
  stringConsts["nfWrench"] = nfWrench
  stringConsts["nfXml"] = nfXml
  stringConsts["nfYaml"] = nfYaml
  stringConsts["pxActions"] = pxActions
  stringConsts["pxAdd"] = pxAdd
  stringConsts["pxAdjustBrush"] = pxAdjustBrush
  stringConsts["pxAdjustLayer"] = pxAdjustLayer
  stringConsts["pxAirbrush"] = pxAirbrush
  stringConsts["pxAlignCenter"] = pxAlignCenter
  stringConsts["pxAlignEdgeBottom"] = pxAlignEdgeBottom
  stringConsts["pxAlignEdgeHCenter"] = pxAlignEdgeHCenter
  stringConsts["pxAlignEdgeLeft"] = pxAlignEdgeLeft
  stringConsts["pxAlignEdgeRight"] = pxAlignEdgeRight
  stringConsts["pxAlignEdgeTop"] = pxAlignEdgeTop
  stringConsts["pxAlignEdgeVCenter"] = pxAlignEdgeVCenter
  stringConsts["pxAlignLeft"] = pxAlignLeft
  stringConsts["pxAlignRight"] = pxAlignRight
  stringConsts["pxAllCaps"] = pxAllCaps
  stringConsts["pxApp"] = pxApp
  stringConsts["pxArcShape"] = pxArcShape
  stringConsts["pxArchive"] = pxArchive
  stringConsts["pxAreaTool"] = pxAreaTool
  stringConsts["pxArrowTool"] = pxArrowTool
  stringConsts["pxArtHistory"] = pxArtHistory
  stringConsts["pxArtboardTool"] = pxArtboardTool
  stringConsts["pxAudio"] = pxAudio
  stringConsts["pxBack"] = pxBack
  stringConsts["pxBell"] = pxBell
  stringConsts["pxBgEraser"] = pxBgEraser
  stringConsts["pxBlendTool"] = pxBlendTool
  stringConsts["pxBloat"] = pxBloat
  stringConsts["pxBlur"] = pxBlur
  stringConsts["pxBrush"] = pxBrush
  stringConsts["pxBrushSettings"] = pxBrushSettings
  stringConsts["pxBrushVector"] = pxBrushVector
  stringConsts["pxBucket"] = pxBucket
  stringConsts["pxBurn"] = pxBurn
  stringConsts["pxCalculator"] = pxCalculator
  stringConsts["pxCalendar"] = pxCalendar
  stringConsts["pxCamera"] = pxCamera
  stringConsts["pxChannels"] = pxChannels
  stringConsts["pxCharStyle"] = pxCharStyle
  stringConsts["pxCharacter"] = pxCharacter
  stringConsts["pxChart"] = pxChart
  stringConsts["pxChartArea"] = pxChartArea
  stringConsts["pxChartBar"] = pxChartBar
  stringConsts["pxChartBarStacked"] = pxChartBarStacked
  stringConsts["pxChartLine"] = pxChartLine
  stringConsts["pxChartRadar"] = pxChartRadar
  stringConsts["pxChartScatter"] = pxChartScatter
  stringConsts["pxChartStacked"] = pxChartStacked
  stringConsts["pxCheck"] = pxCheck
  stringConsts["pxCircleThreePoints"] = pxCircleThreePoints
  stringConsts["pxClipLayer"] = pxClipLayer
  stringConsts["pxClock"] = pxClock
  stringConsts["pxCode"] = pxCode
  stringConsts["pxColorPanel"] = pxColorPanel
  stringConsts["pxColorReplace"] = pxColorReplace
  stringConsts["pxColorSamplerTool"] = pxColorSamplerTool
  stringConsts["pxColorThemes"] = pxColorThemes
  stringConsts["pxColumns"] = pxColumns
  stringConsts["pxCommands"] = pxCommands
  stringConsts["pxComputer"] = pxComputer
  stringConsts["pxContentMove"] = pxContentMove
  stringConsts["pxContentTrace"] = pxContentTrace
  stringConsts["pxContour"] = pxContour
  stringConsts["pxConvertPoint"] = pxConvertPoint
  stringConsts["pxCopy"] = pxCopy
  stringConsts["pxCornerTool"] = pxCornerTool
  stringConsts["pxCount"] = pxCount
  stringConsts["pxCrop"] = pxCrop
  stringConsts["pxCrystallize"] = pxCrystallize
  stringConsts["pxCube"] = pxCube
  stringConsts["pxCurvaturePen"] = pxCurvaturePen
  stringConsts["pxCustomShape"] = pxCustomShape
  stringConsts["pxCut"] = pxCut
  stringConsts["pxData"] = pxData
  stringConsts["pxDatabase"] = pxDatabase
  stringConsts["pxDeform"] = pxDeform
  stringConsts["pxDelete"] = pxDelete
  stringConsts["pxDesktop"] = pxDesktop
  stringConsts["pxDetails"] = pxDetails
  stringConsts["pxDimensionTool"] = pxDimensionTool
  stringConsts["pxDocument"] = pxDocument
  stringConsts["pxDocuments"] = pxDocuments
  stringConsts["pxDodge"] = pxDodge
  stringConsts["pxDownloads"] = pxDownloads
  stringConsts["pxDrive"] = pxDrive
  stringConsts["pxEllipseShape"] = pxEllipseShape
  stringConsts["pxEraser"] = pxEraser
  stringConsts["pxEraserShapes"] = pxEraserShapes
  stringConsts["pxError"] = pxError
  stringConsts["pxExtendTool"] = pxExtendTool
  stringConsts["pxEye"] = pxEye
  stringConsts["pxEyedropper"] = pxEyedropper
  stringConsts["pxFauxBold"] = pxFauxBold
  stringConsts["pxFauxItalic"] = pxFauxItalic
  stringConsts["pxFile"] = pxFile
  stringConsts["pxFillLayer"] = pxFillLayer
  stringConsts["pxFilter"] = pxFilter
  stringConsts["pxFit"] = pxFit
  stringConsts["pxFolder"] = pxFolder
  stringConsts["pxFolderOpen"] = pxFolderOpen
  stringConsts["pxFolderPlus"] = pxFolderPlus
  stringConsts["pxFolderStar"] = pxFolderStar
  stringConsts["pxFolderUp"] = pxFolderUp
  stringConsts["pxFont"] = pxFont
  stringConsts["pxForward"] = pxForward
  stringConsts["pxFrameEllipse"] = pxFrameEllipse
  stringConsts["pxFramePolygon"] = pxFramePolygon
  stringConsts["pxFrameRect"] = pxFrameRect
  stringConsts["pxFreeTransform"] = pxFreeTransform
  stringConsts["pxFreeformPen"] = pxFreeformPen
  stringConsts["pxGantt"] = pxGantt
  stringConsts["pxGauge"] = pxGauge
  stringConsts["pxGlobe"] = pxGlobe
  stringConsts["pxGlyphs"] = pxGlyphs
  stringConsts["pxGradAngle"] = pxGradAngle
  stringConsts["pxGradDiamond"] = pxGradDiamond
  stringConsts["pxGradLinear"] = pxGradLinear
  stringConsts["pxGradRadial"] = pxGradRadial
  stringConsts["pxGradReflected"] = pxGradReflected
  stringConsts["pxGradient"] = pxGradient
  stringConsts["pxGradientFeather"] = pxGradientFeather
  stringConsts["pxGrid"] = pxGrid
  stringConsts["pxGroupSelect"] = pxGroupSelect
  stringConsts["pxGuides"] = pxGuides
  stringConsts["pxHandTool"] = pxHandTool
  stringConsts["pxHeal"] = pxHeal
  stringConsts["pxHelp"] = pxHelp
  stringConsts["pxHistogram"] = pxHistogram
  stringConsts["pxHistory"] = pxHistory
  stringConsts["pxHistoryBrush"] = pxHistoryBrush
  stringConsts["pxHome"] = pxHome
  stringConsts["pxHourglass"] = pxHourglass
  stringConsts["pxHourglass2"] = pxHourglass2
  stringConsts["pxIcons"] = pxIcons
  stringConsts["pxImage"] = pxImage
  stringConsts["pxInbox"] = pxInbox
  stringConsts["pxInfo"] = pxInfo
  stringConsts["pxJoin"] = pxJoin
  stringConsts["pxJustifyAll"] = pxJustifyAll
  stringConsts["pxJustifyCenter"] = pxJustifyCenter
  stringConsts["pxJustifyLeft"] = pxJustifyLeft
  stringConsts["pxJustifyRight"] = pxJustifyRight
  stringConsts["pxKanban"] = pxKanban
  stringConsts["pxKey"] = pxKey
  stringConsts["pxKnifeTool"] = pxKnifeTool
  stringConsts["pxLanguage"] = pxLanguage
  stringConsts["pxLasso"] = pxLasso
  stringConsts["pxLassoPoints"] = pxLassoPoints
  stringConsts["pxLayerComps"] = pxLayerComps
  stringConsts["pxLayerMask"] = pxLayerMask
  stringConsts["pxLayerStyle"] = pxLayerStyle
  stringConsts["pxLayers"] = pxLayers
  stringConsts["pxLibraries"] = pxLibraries
  stringConsts["pxLineTool"] = pxLineTool
  stringConsts["pxLivePaintBucket"] = pxLivePaintBucket
  stringConsts["pxLivePaintSelect"] = pxLivePaintSelect
  stringConsts["pxLock"] = pxLock
  stringConsts["pxMagicEraser"] = pxMagicEraser
  stringConsts["pxMagicWand"] = pxMagicWand
  stringConsts["pxMagicWandShapes"] = pxMagicWandShapes
  stringConsts["pxMagneticLasso"] = pxMagneticLasso
  stringConsts["pxMail"] = pxMail
  stringConsts["pxMap"] = pxMap
  stringConsts["pxMarkdown"] = pxMarkdown
  stringConsts["pxMarqueeColumn"] = pxMarqueeColumn
  stringConsts["pxMarqueeEllipse"] = pxMarqueeEllipse
  stringConsts["pxMarqueeRect"] = pxMarqueeRect
  stringConsts["pxMarqueeRow"] = pxMarqueeRow
  stringConsts["pxMedianBrush"] = pxMedianBrush
  stringConsts["pxMeshTool"] = pxMeshTool
  stringConsts["pxMeshWarp"] = pxMeshWarp
  stringConsts["pxMixerBrush"] = pxMixerBrush
  stringConsts["pxMoreTools"] = pxMoreTools
  stringConsts["pxMoveTool"] = pxMoveTool
  stringConsts["pxMusic"] = pxMusic
  stringConsts["pxNavigator"] = pxNavigator
  stringConsts["pxNew"] = pxNew
  stringConsts["pxNote"] = pxNote
  stringConsts["pxObjectSelect"] = pxObjectSelect
  stringConsts["pxOpen"] = pxOpen
  stringConsts["pxOpenType"] = pxOpenType
  stringConsts["pxOpenWith"] = pxOpenWith
  stringConsts["pxOrgChart"] = pxOrgChart
  stringConsts["pxPageTool"] = pxPageTool
  stringConsts["pxPaint"] = pxPaint
  stringConsts["pxParaStyle"] = pxParaStyle
  stringConsts["pxParagraph"] = pxParagraph
  stringConsts["pxPaste"] = pxPaste
  stringConsts["pxPatch"] = pxPatch
  stringConsts["pxPathArrow"] = pxPathArrow
  stringConsts["pxPathEraser"] = pxPathEraser
  stringConsts["pxPathSelect"] = pxPathSelect
  stringConsts["pxPatternStamp"] = pxPatternStamp
  stringConsts["pxPatterns"] = pxPatterns
  stringConsts["pxPause"] = pxPause
  stringConsts["pxPdf"] = pxPdf
  stringConsts["pxPen"] = pxPen
  stringConsts["pxPenAdd"] = pxPenAdd
  stringConsts["pxPenRemove"] = pxPenRemove
  stringConsts["pxPencil"] = pxPencil
  stringConsts["pxPerspCrop"] = pxPerspCrop
  stringConsts["pxPerspSelect"] = pxPerspSelect
  stringConsts["pxPhone"] = pxPhone
  stringConsts["pxPictures"] = pxPictures
  stringConsts["pxPieChart"] = pxPieChart
  stringConsts["pxPin"] = pxPin
  stringConsts["pxPlay"] = pxPlay
  stringConsts["pxPlugin"] = pxPlugin
  stringConsts["pxPointTransform"] = pxPointTransform
  stringConsts["pxPolarGrid"] = pxPolarGrid
  stringConsts["pxPolyLasso"] = pxPolyLasso
  stringConsts["pxPolygonShape"] = pxPolygonShape
  stringConsts["pxPreview"] = pxPreview
  stringConsts["pxPrint"] = pxPrint
  stringConsts["pxProofColors"] = pxProofColors
  stringConsts["pxProperties"] = pxProperties
  stringConsts["pxPuppetWarp"] = pxPuppetWarp
  stringConsts["pxQuestion"] = pxQuestion
  stringConsts["pxQuickActions"] = pxQuickActions
  stringConsts["pxQuickMask"] = pxQuickMask
  stringConsts["pxQuickSelect"] = pxQuickSelect
  stringConsts["pxRecord"] = pxRecord
  stringConsts["pxRectShape"] = pxRectShape
  stringConsts["pxRedEye"] = pxRedEye
  stringConsts["pxRedo"] = pxRedo
  stringConsts["pxRefresh"] = pxRefresh
  stringConsts["pxRemove"] = pxRemove
  stringConsts["pxRemoveTool"] = pxRemoveTool
  stringConsts["pxRename"] = pxRename
  stringConsts["pxReport"] = pxReport
  stringConsts["pxReshape"] = pxReshape
  stringConsts["pxRotateTool"] = pxRotateTool
  stringConsts["pxRotateView"] = pxRotateView
  stringConsts["pxRoundRectShape"] = pxRoundRectShape
  stringConsts["pxSave"] = pxSave
  stringConsts["pxScaleTool"] = pxScaleTool
  stringConsts["pxScallop"] = pxScallop
  stringConsts["pxScratch"] = pxScratch
  stringConsts["pxScreenFull"] = pxScreenFull
  stringConsts["pxScreenFullMenu"] = pxScreenFullMenu
  stringConsts["pxScreenWindow"] = pxScreenWindow
  stringConsts["pxScript"] = pxScript
  stringConsts["pxScriptEdit"] = pxScriptEdit
  stringConsts["pxSdCard"] = pxSdCard
  stringConsts["pxSearch"] = pxSearch
  stringConsts["pxSelAdd"] = pxSelAdd
  stringConsts["pxSelIntersect"] = pxSelIntersect
  stringConsts["pxSelNew"] = pxSelNew
  stringConsts["pxSelSubtract"] = pxSelSubtract
  stringConsts["pxSelect"] = pxSelect
  stringConsts["pxSelectionBrush"] = pxSelectionBrush
  stringConsts["pxSettings"] = pxSettings
  stringConsts["pxShapeBuilder"] = pxShapeBuilder
  stringConsts["pxShapeLayer"] = pxShapeLayer
  stringConsts["pxShaper"] = pxShaper
  stringConsts["pxShare"] = pxShare
  stringConsts["pxSharpen"] = pxSharpen
  stringConsts["pxShearTool"] = pxShearTool
  stringConsts["pxSheet"] = pxSheet
  stringConsts["pxSky"] = pxSky
  stringConsts["pxSlice"] = pxSlice
  stringConsts["pxSliceSelect"] = pxSliceSelect
  stringConsts["pxSlides"] = pxSlides
  stringConsts["pxSmallCaps"] = pxSmallCaps
  stringConsts["pxSmartObject"] = pxSmartObject
  stringConsts["pxSmooth"] = pxSmooth
  stringConsts["pxSmudge"] = pxSmudge
  stringConsts["pxSnapshot"] = pxSnapshot
  stringConsts["pxSort"] = pxSort
  stringConsts["pxSpeaker"] = pxSpeaker
  stringConsts["pxSpiral"] = pxSpiral
  stringConsts["pxSponge"] = pxSponge
  stringConsts["pxSpotHeal"] = pxSpotHeal
  stringConsts["pxStamp"] = pxStamp
  stringConsts["pxStandardMode"] = pxStandardMode
  stringConsts["pxStar"] = pxStar
  stringConsts["pxStarShape"] = pxStarShape
  stringConsts["pxStop"] = pxStop
  stringConsts["pxStrikethrough"] = pxStrikethrough
  stringConsts["pxSubscript"] = pxSubscript
  stringConsts["pxSuperscript"] = pxSuperscript
  stringConsts["pxSwatches"] = pxSwatches
  stringConsts["pxSymbolScruncher"] = pxSymbolScruncher
  stringConsts["pxSymbolShifter"] = pxSymbolShifter
  stringConsts["pxSymbolSizer"] = pxSymbolSizer
  stringConsts["pxSymbolSpinner"] = pxSymbolSpinner
  stringConsts["pxSymbolSprayer"] = pxSymbolSprayer
  stringConsts["pxSymbolStainer"] = pxSymbolStainer
  stringConsts["pxSymmetry"] = pxSymmetry
  stringConsts["pxTangentArc"] = pxTangentArc
  stringConsts["pxTerminal"] = pxTerminal
  stringConsts["pxText"] = pxText
  stringConsts["pxTiles"] = pxTiles
  stringConsts["pxTimeline"] = pxTimeline
  stringConsts["pxToneBrush"] = pxToneBrush
  stringConsts["pxToolPresets"] = pxToolPresets
  stringConsts["pxTouchType"] = pxTouchType
  stringConsts["pxTrash"] = pxTrash
  stringConsts["pxTrashFull"] = pxTrashFull
  stringConsts["pxTree"] = pxTree
  stringConsts["pxTriangleShape"] = pxTriangleShape
  stringConsts["pxTrimTool"] = pxTrimTool
  stringConsts["pxTwirl"] = pxTwirl
  stringConsts["pxTwoPanes"] = pxTwoPanes
  stringConsts["pxTypeArea"] = pxTypeArea
  stringConsts["pxTypeAreaVertical"] = pxTypeAreaVertical
  stringConsts["pxTypeMask"] = pxTypeMask
  stringConsts["pxTypeMaskVertical"] = pxTypeMaskVertical
  stringConsts["pxTypePath"] = pxTypePath
  stringConsts["pxTypePathVertical"] = pxTypePathVertical
  stringConsts["pxTypeTool"] = pxTypeTool
  stringConsts["pxTypeVertical"] = pxTypeVertical
  stringConsts["pxUnderline"] = pxUnderline
  stringConsts["pxUndo"] = pxUndo
  stringConsts["pxUp"] = pxUp
  stringConsts["pxUser"] = pxUser
  stringConsts["pxVectorCrop"] = pxVectorCrop
  stringConsts["pxVideo"] = pxVideo
  stringConsts["pxVideos"] = pxVideos
  stringConsts["pxWarning"] = pxWarning
  stringConsts["pxWarp"] = pxWarp
  stringConsts["pxWarpText"] = pxWarpText
  stringConsts["pxWeb"] = pxWeb
  stringConsts["pxWidthTool"] = pxWidthTool
  stringConsts["pxWindow"] = pxWindow
  stringConsts["pxWrinkle"] = pxWrinkle
  stringConsts["pxZoomIn"] = pxZoomIn
  stringConsts["pxZoomOut"] = pxZoomOut
  stringConsts["pxZoomTool"] = pxZoomTool
  stringConsts["toolSeparatorKey"] = toolSeparatorKey
  intConsts["CaretBlinkFor"] = int(CaretBlinkFor)
  intConsts["LayerBase"] = int(LayerBase)
  intConsts["LayerDialog"] = int(LayerDialog)
  intConsts["LayerPopup"] = int(LayerPopup)
  intConsts["LayerTip"] = int(LayerTip)
  intConsts["MaxGifFrames"] = int(MaxGifFrames)
  intConsts["MaxGifPixels"] = int(MaxGifPixels)
  intConsts["MaxGifSide"] = int(MaxGifSide)
  intConsts["MaxLayers"] = int(MaxLayers)
  intConsts["MaxModelBytes"] = int(MaxModelBytes)
  intConsts["MaxPoints"] = int(MaxPoints)
  intConsts["MaxTriangles"] = int(MaxTriangles)
  intConsts["MaxWavBytes"] = int(MaxWavBytes)
  intConsts["NoSound"] = int(NoSound)
  intConsts["OutRate"] = int(OutRate)
  intConsts["TouchSlop"] = int(TouchSlop)
  intConsts["TouchTarget"] = int(TouchTarget)
  intConsts["thumbMaxSide"] = int(thumbMaxSide)
  widgetBox.add Example(name: "rows", title: "Rows and columns", about: "`row` puts controls side by side at their own widths; when the row is full they wrap. A label that ends in ':' wraps with the control after it, never alone at the end of a line (`keepWithNext` for any other pair). `col` makes a column inside a row.", part: "Layout", w: 360, h: 110, code: "row:\n  button \"One\"\n  button \"Two\"\n  button \"Three\"\nrow:\n  col:\n    label \"A column\"\n    checkbox(\"in a row\", colA)\n  col:\n    label \"Another one\"\n    checkbox(\"beside it\", colB)", decls: "var colA = true\nvar colB = false", imports: @[])
  widgetBox.add Example(name: "rowwidths", title: "Widths in a row", about: "`row([widths])` gives each control its width: a number is fixed, -1 shares the room left, -2 takes two shares, 0 is the control's own width.", part: "Layout", w: 380, h: 100, code: "row([80, -1]):\n  label \"Name:\"\n  edit firstName\nrow([80, -1, -2]):\n  label \"Shares:\"\n  edit firstName\n  edit lastName\nrow([80, 0, -1]):\n  label \"Own width:\"\n  button \"Browse...\"\n  edit docPath", decls: "var firstName = \"Sultan\"\nvar lastName = \"Al Isaiee\"\nvar docPath = \"Documents/Budget.csv\"", imports: @[])
  widgetBox.add Example(name: "spring", title: "spring and space", about: "`spring()` pushes what comes after it to the row's right end: the place for OK and Cancel. In a column it pushes it to the bottom of the room there is: a button at a page's foot. `space(px)` leaves room, down in a column or right in a row.", part: "Layout", w: 380, h: 90, code: "row:\n  label \"Total: 120.000\"\n  spring()\n  button(\"OK\", isDefault = true)\n  button \"Cancel\"\nspace(12)\nrow:\n  button \"Left\"\n  space(40)\n  button \"After a space\"", decls: "", imports: @[])
  widgetBox.add Example(name: "barewindow", title: "setBareWindow, a look of your own: setLook", about: "`setBareWindow(true)`: no title bar of the kit's (a phone's caption, the 3.1 frame's, none kept for one), no padding round the content (`Pad` 0) and `remainingH` the height that is truly left, however little -- for a widget-like app, a floating window, a canvas that fills the window; switchable at any time (`bareWindow`). An app's own frame loop that never calls `captionBar` gets no room for a title bar either. Sizes the app sets in `ui.m` stay set when the window's size changes. `setLook(lookGlass)` switches the look and its colors together (as light or dark as before, or as the system with `systemColors`); `setLook(lookGlass, dark = true)` keeps them dark whatever the system says. In a row, `space` after a `spring` is kept at the row's end, several springs share the room (two round a label put it in the middle), and `space(16, scaled = true)` counts in design pixels as `col` does.", part: "Layout", w: 360, h: 80, code: "row:\n  spring()\n  label \"In the middle\"\n  spring()", decls: "", imports: @[])
  widgetBox.add Example(name: "floating", title: "setFloatingWindow, setTransparentWindow", about: "`retroui/floating`: the app's window floats over the other apps -- on Android a window over them (the user allows \"Display over other apps\" once: `canFloat`, `askToFloat`; `retroapk --overlay`, added by itself), its activity behind; on a desktop kept above the others without a frame (`setWindowAbove`). A press beside the app's controls drags it; where it is is kept. `setFloatingSize` changes the floating window's size without its picture's: nothing is shown stretched while the app draws the new size. `setFloatOnly` keeps the app a floating window when it is opened again (`retroapk --float-only`: an activity no one sees). `setTransparentWindow`: the window clear where the app draws nothing, see-through as much as what it draws has alpha -- the GPU keeps the frame's alpha, the CPU makes it; on Linux X11 a compositor must run and it is asked before the window opens.", part: "Layout", w: 360, h: 80, code: "if not floatingWindow() and canFloat(): discard", decls: "", imports: @["retroui/floating"])
  widgetBox.add Example(name: "group", title: "Groups, cards and separators", about: "A group box frames controls that belong together, as a 3.1 dialog does. A card is a raised panel with a title: the tiles of a dashboard. `separator` draws an etched line.", part: "Layout", w: 380, h: 130, code: "row([-1, -1]):\n  group(\"Group box\"):\n    label \"In a 3.1 group box\"\n  card(\"Card\"):\n    label \"A raised panel\"\nseparator()\nlabel \"Under a separator\"", decls: "", imports: @[])
  widgetBox.add Example(name: "surface", title: "Surfaces: frosted glass, shadows, masks", about: "A surface is a panel drawn as you say: what is under it blurred -- real frosted glass, on the CPU and the GPU alike, kept while what is under it does not change -- a face over the blur, its corners rounded (what is put in it kept inside them), a soft shadow under it, a hairline round it (`Surface`: `blur`, `face`, `corner`, `shadow`, `border`, `pad`). `masked` keeps what is drawn in it inside rounded corners: a picture in a circle. In the Glass look the menus, the dialogs and the lists a combo box drops down are frosted glass themselves (`frostedGlass`; the user turns it off with \"See-through menus and dialogs\" in `appearanceSettings`).", part: "Layout", w: 380, h: 170, code: "let area = place(0, dp(150))\nfor i in 0 ..< area.w div dp(16) + 1:\n  fill(rect(area.x + i * dp(16), area.y, dp(8), area.h),\n       if i mod 2 == 0: color(230, 120, 60) else: color(60, 150, 220))\nlet glass = rect(area.x + dp(12), area.y + dp(14), dp(190), dp(110))\ndrawSurface(glass, frostedSurface())\ntext(glass.x + dp(16), glass.y + dp(16), \"Frosted glass\", ui.theme.text, style(bold = true))\nlet card = rect(area.x + dp(222), area.y + dp(14), dp(130), dp(56))\ndrawSurface(card, Surface(face: ui.theme.face, corner: float(dp(8)), shadow: dp(8), border: ui.theme.shadow))\ntext(card.x + dp(12), card.y + dp(18), \"A floating card\", ui.theme.text)\nlet ring = rect(area.x + dp(258), area.y + dp(84), dp(56), dp(56))\nmasked(ring, float(ring.w) / 2):\n  fill(ring, color(40, 160, 110))\n  text(ring.x + dp(9), ring.y + dp(20), \"circle\", color(255, 255, 255))", decls: "let i = findNode(accessLast, \"Save\", {arButton})    # -1: none", imports: @[])
  widgetBox.add Example(name: "glass", title: "The modern glass: glassSurface", about: "With the modern glass effect (`glassEffect`, on in the Glass look; \"Glass effect\" in `appearanceSettings`) Glass is glass everywhere: the tab bar a capsule floating over the content, which shows through it blurred and scrolls its end out from under it (`ui.floatInset`); the navigation bar, a search bar under it and the status bar one band of glass, what scrolls up under them seen through it blurred, their buttons capsules of glass; menus, dialogs, sheets, alerts and the side menu glass with their edges lit. `glassSurface(r, radius, tint)` draws a pane of it of your own -- what is under it blurred and seen through it, a sheen of light down from its top, its edges lit (`glassRim`); `glassFx()` says whether the effect is on.", part: "Layout", w: 380, h: 170, code: "let area = place(0, dp(150))\nfor i in 0 ..< area.w div dp(16) + 1:\n  fill(rect(area.x + i * dp(16), area.y, dp(8), area.h),\n       if i mod 2 == 0: color(230, 120, 60) else: color(60, 150, 220))\nlet pane = rect(area.x + dp(14), area.y + dp(16), dp(220), dp(56))\nglassSurface(pane, float(pane.h) / 2)\ntext(pane.x + dp(22), pane.y + (pane.h - FontH) div 2, \"A capsule of glass\", ui.theme.text, style(bold = true))\nlet card = rect(area.x + dp(40), area.y + dp(86), dp(180), dp(52))\nglassSurface(card, float(dp(14)), ui.theme.window)\ntext(card.x + dp(14), card.y + (card.h - FontH) div 2, \"A card, its edge lit\", ui.theme.text)", decls: "let i = findNode(accessLast, \"Save\", {arButton})    # -1: none", imports: @[])
  widgetBox.add Example(name: "liquidglass", title: "The glass effect: lens, light, clear or tinted", about: "The glass bends what is under it at its edge as a lens's thick rim does (`backdropBlur`'s `lens`), its light glints where it falls (`glassLight`; under the pointer or a finger; the phone's tilt with `glassTilt`), and `glassTint` takes it from clear (0.0: what is under it shows most) to tinted (1.0: frosted, easiest to read); `glassSolid` (reduce transparency, followed from the system) makes it solid. `glassParams` says how it is drawn now; `concentric` rounds a shape inside another round the same center; `scrollEdge` fades content going under a bar of the app's own; `glassKnob` the knob of a slider or switch that swells into clear glass while dragged. Tool bars group their buttons in capsules of glass between `toolSeparator`s; menus grow out of where they hang from.", part: "Layout", w: 380, h: 170, code: "let area = place(0, dp(150))\nfor i in 0 ..< area.w div dp(16) + 1:\n  fill(rect(area.x + i * dp(16), area.y, dp(8), area.h),\n       if i mod 2 == 0: color(230, 120, 60) else: color(60, 150, 220))\nlet clearPane = rect(area.x + dp(14), area.y + dp(14), dp(160), dp(54))\nglassSurface(clearPane, float(clearPane.h) / 2, clear = true)\ntext(clearPane.x + dp(20), clearPane.y + (clearPane.h - FontH) div 2, \"Clear\", ui.theme.text, style(bold = true))\nlet tinted = rect(area.x + dp(190), area.y + dp(14), dp(160), dp(54))\nglassSurface(tinted, float(tinted.h) / 2)\ntext(tinted.x + dp(20), tinted.y + (tinted.h - FontH) div 2, \"Regular\", ui.theme.text, style(bold = true))\nlet card = rect(area.x + dp(14), area.y + dp(84), dp(336), dp(56))\nglassSurface(card, float(dp(20)))\nlet inner = rect(card.x + dp(8), card.y + dp(8), dp(120), card.h - dp(16))\nroundRect(inner, concentric(float(dp(20)), dp(8)), withAlpha(accentColor(), 120))", decls: "let i = findNode(accessLast, \"Save\", {arButton})    # -1: none", imports: @[])
  widgetBox.add Example(name: "glassmaterial", title: "The glass material: glassMaterial", about: "A pane of the glass material: a dark frosted card that is mostly itself -- one flat body, a band of light along it from its lower left to its upper right, the accent glowing up from under its foot, a fine grain that stays put, a hairline rim lit at its upper left and lower right, the corners a squircle's. `show` says how much of what is behind it shows through: `gsClear` (a quarter to a third, hardly blurred), `gsFrosted` (about half, blurred), `gsSolid` (none; also with `glassSolid`, and where nothing can be blurred), `gsTint` (as clear, over a picture the app blurred itself: nothing blurred again, 0.99.10). A picture in its shape: `let (c, sq) = glassCorner(r)`, then `drawBitmap(r, b, c, sq)` or `beginMask(r, c, sq)`. On a light page it is milky, so dark words read on it over a dark picture too, with a soft shadow under it. Its numbers are `glassRecipeDark` and `glassRecipeLight` (`GlassRecipe`: body, band, glow, grain, rim, radius, how much shows, blur, shadow), `glassRecipe()` the one in use; the Glass look's cards, groups, sheets, menus and bars are made of it with the glass effect. What goes on it -- words, pictures, controls -- is drawn after it, solid.", part: "Layout", w: 380, h: 210, code: "let area = place(0, dp(190))\nfill(area, if lumaOfColor(ui.theme.window) < 128: color(26, 26, 26) else: color(214, 216, 220))\nlet ink = if lumaOfColor(ui.theme.window) < 128: color(255, 255, 255) else: color(40, 42, 46)\nring(float(area.x + dp(60)), float(area.y + dp(150)), float(dp(70)), float(dp(4)), ink)\nthickLine(float(area.x + dp(250)), float(area.y + dp(10)), float(area.x + dp(350)), float(area.y + dp(170)),\n          float(dp(4)), ink)\nlet card = rect(area.x + dp(40), area.y + dp(14), dp(300), dp(160))\nglassMaterial(card, float(dp(30)), accent = color(46, 209, 106))\ntext(card.x + dp(24), card.y + dp(18), \"21.8\", ui.theme.text, style(light = true, size = 3.0))\ntext(card.x + dp(24), card.y + dp(96), \"AVG. SPEED:\", materialMuted(), style(mono = true, bold = true))\ntext(card.x + dp(150), card.y + dp(96), \"30 KM/H\", ui.theme.text, style(mono = true, bold = true))\nfor i in 0 ..< 22:\n  let h = dp(6) + int(float(dp(26)) * abs(sin(float(i) * 0.5)))\n  fill(rect(card.x + dp(24) + i * dp(11), card.y + dp(146) - h, dp(6), h), color(46, 209, 106))", decls: "var\n  H = 120\nlet i = findNode(accessLast, \"Save\", {arButton})    # -1: none", imports: @["std/math"])
  widgetBox.add Example(name: "materialcard", title: "materialCard, materialLabel, materialValue, onMaterial", about: "A card of the glass material in the page's layout, as tall as what is in it (`materialCard(accent): ...`; `beginMaterialCard` takes its width, least height, corners, padding and how much shows through). Its controls are drawn on it (`onMaterial(accent): ...` for a pane of your own): in the Glass look their tracks and faces see-through, a hairline round them, and what is chosen or on in the card's accent -- the chosen segment, a switch that is on, a slider's filled part, the default button. `materialValue` writes a value in large numerals (`style(light = true)`) with its unit smaller and muted; `materialLabel` a label in small capitals of the monospaced font, muted, its value after it or at the line's far end (`apart`); `materialMuted` is that gray.", part: "Layout", w: 380, h: 260, code: "materialCard(color(10, 132, 255)):\n  row:\n    materialValue(\"1.9\", \"L today\")\n    spring()\n    segmented([\"Day\", \"Week\"], cardSeg)\n  materialLabel(\"Goal\", \"2.5L\", apart = true)\n  row:\n    toggle(\"Alerts\", cardAlerts)\n    slider(cardLevel, 0, 100, w = dp(120))\n  row:\n    discard button(\"Save\", isDefault = true)\n    discard button(\"Later\")", decls: "var cardSeg = 1\nvar cardAlerts = true\nvar cardLevel = 60", imports: @[])
  widgetBox.add Example(name: "harmony", title: "The Harmony look: flat, quick, in the scheme's colors", about: "`setLook(lookHarmony)` (or `uiLook = lookHarmony` before the app starts): each face one plain color -- no outline, light, shine or shadow, nothing blurred. Buttons are gray pills, their labels in the highlight (the default one the highlight, its label white); cards of rows are white on a light gray window; a switch, a check box, a radio button are the highlight when on, a ring when off; a chosen row a pale wash of the highlight; a page's bar its window's color, Back an arrow, the title after it. The newer looks' shapes and sizes, so an app changes look without anything moving -- and the quickest of the rounded looks to draw (docs/benchmarks.md). Its schemes are `HarmonyLight` and `HarmonyDark`; in any other scheme it takes that scheme's colors. A control of one's own: `flatLook()` says the look is on, `flatVeil()` is a button's or a field's face (the text's color, a little of it, over what is under it), `flatCard()` a card's, `flatInk()` a label in the highlight (lighter on a dark window). The tab bar's and the side rail's chosen place is a soft pill of the highlight, its icon and name in `flatChosen()` -- the highlight made dark enough to read on the bar, 4.5 to 1 at least by `contrastOf(a, b)` -- and its name bold.", part: "Layout", w: 380, h: 330, code: "discard searchBar(hFind, \"Search\", cancel = \"\")\nsegmented([\"Recent\", \"Browse\", \"Me\"], hSeg)\ntableGroup \"Downloads and updates\":\n  discard tableRow(\"Auto-update apps\", \"Wi-Fi only\", taChevron)\n  discard tableSwitch(\"Sync apps\", hSync, subtitle = \"Apps you install elsewhere, here too\")\n  discard tableSwitch(\"Wi-Fi\", hWifi)\nrow:\n  discard button(\"Open\", isDefault = true)\n  discard button(\"Install\")", decls: "var hWifi = true\nvar hSync = false\nvar hSeg = 0\nvar hFind = \"\"", imports: @[])
  widgetBox.add Example(name: "fadingedges", title: "Fading edges: what scrolls out of sight", about: "In the Glass, Gloss and Harmony looks what scrolls out of sight at a page's or a list's top and foot fades into what is under it, as HarmonyOS's lists do, instead of being cut off in a line (0.92); at the very top only the foot fades. `fadeScrolling` (true as it comes; the user's \"Fading edges\" in the Appearance settings, kept with the look) turns it off. A scrolling control of one's own asks `fadingEdges()` and draws `scrollFade(r, scrolled, most, under)` over its edges, `under` the flat color its content is on.", part: "Layout", w: 360, h: 220, code: "# (scrolled a little, for the picture: both edges fade)\nlet pid = peekId(fnv(\"panel\" & \"fadecities\"))\nif state(pid).aux != 0: state(pid).scrollY = dp(56)\nbeginPanel(-1, \"fadecities\", plain = true)\ntableGroup \"Cities\":\n  for c in [\"Muscat\", \"Sohar\", \"Nizwa\", \"Salalah\", \"Sur\", \"Ibri\", \"Rustaq\", \"Bahla\", \"Khasab\"]:\n    discard tableRow(c, \"\", taChevron)\nendPanel()", decls: "discard", imports: @["retroui/picture"])
  widgetBox.add Example(name: "form", title: "Forms and fields", about: "`form` lines up labels and their controls in two columns (0: the labels as wide as the longest). On a phone the label goes above its control.", part: "Layout", w: 340, h: 120, code: "form 0:\n  field \"&Customer:\": edit customer\n  field \"&Amount:\": numberEdit invoiceAmount\n  field \"\": checkbox(\"&Paid\", paid)", decls: "var customer = \"Al Noor Trading\"\nvar invoiceAmount = 1234.5\nvar paid = true", imports: @[])
  widgetBox.add Example(name: "adaptive", title: "adaptive, and the window's size", about: "`adaptive(minW)` makes as many equal columns as fit, each at least `minW` wide, and its cards flow through them. Three columns on a desktop, one on a phone, from the same code. `isCompact`, `sizeClass` and `responsive` tell the code how much room there is.", part: "Layout", w: 520, h: 130, code: "adaptive(140):\n  card(\"Sales\"): label \"OMR 1,240\"\n  card(\"Stock\"): label \"312 items\"\n  card(\"Orders\"): label \"18 open\"", decls: "", imports: @[])
  widgetBox.add Example(name: "scroll", title: "Scrolling: scrollPanel, panel, pane", about: "The window's page scrolls by itself. `scrollPanel(height)` scrolls a part of it, in a frame; `panel` is a framed white page down to the bottom (a page beside a tree, as in File Manager); `pane` scrolls on the dialog's face. `withId` gives the rows drawn by a loop ids of their own. Rows you draw yourself cost on every frame, each one: `visibleRows` draws only those in view and keeps the others' room, so a list of thousands costs what fits on the screen. Scrolling areas inside one another pass a swipe on at their ends, as on Android: a list in a panel swiped down at its top moves the panel; the scroller a swipe began with keeps it (`panShare`, for a scroller of your own).", part: "Layout", w: 340, h: 140, code: "label \"Twenty rows in 100 pixels:\"\nscrollPanel 100:\n  for i in visibleRows(scrollChecks.len):\n    withId(i):\n      checkbox(\"Item \" & $(i + 1), scrollChecks[i])", decls: "let i = findNode(accessLast, \"Save\", {arButton})    # -1: none\nvar scrollChecks = newSeq[bool](20)", imports: @[])
  widgetBox.add Example(name: "tabs", title: "Tabs", about: "Pages of a dialog. `sel` is the page shown; Ctrl+Tab and the arrows move between them. `sameHeight` keeps the pages one height, so the dialog does not jump.", part: "Layout", w: 340, h: 110, code: "tabs(tabSel, [\"&General\", \"&Look\", \"&Advanced\"], sameHeight = true):\n  label(\"The page of tab \" & $(tabSel + 1))", decls: "var tabSel = 0", imports: @[])
  widgetBox.add Example(name: "split", title: "Splitters: split, vsplit", about: "Two panes with a bar between them to drag: side by side (`split`) or one above the other (`vsplit`). `pos` is where the bar is; keep it in your settings.", part: "Layout", w: 360, h: 110, code: "split(split1, 100):\n  listbox(splitFruits, splitFruit, rows = -1)\ndo:\n  paragraph(\"Drag the bar between the panes.\")", decls: "var split1 = 140\nvar splitFruits = @[\"Apple\", \"Banana\", \"Cherry\", \"Dates\", \"Figs\", \"Grapes\"]\nvar splitFruit = 1", imports: @["std/strutils"])
  widgetBox.add Example(name: "sidepane", title: "sidePane", about: "Content with a details pane beside it when there is room, and under it on a phone held upright: the details pane of an explorer, the inspector of an editor.", part: "Layout", w: 400, h: 110, code: "sidePane(true, paneW, paneH):\n  listbox(paneFruits, paneFruit, rows = -1)\ndo:\n  factList({\"Name\": paneFruits[paneFruit], \"Kind\": \"Fruit\"})", decls: "var paneW = 150\nvar paneH = 100\nvar paneFruits = @[\"Apple\", \"Banana\", \"Cherry\", \"Dates\"]\nvar paneFruit = 0", imports: @[])
  widgetBox.add Example(name: "label", title: "label, paragraph, heading", about: "Static text. A `&` before a letter underlines it, and Alt with that letter moves the focus to the control after the label. Ending in ':', it names that control: in a row that wraps, the two go to the next line together. A paragraph is in the UI's font. A right-to-left paragraph -- Arabic -- in a left-to-right interface sets its lines from the right (`lineStart` tells where a line starts); text whose marks reach out of its line -- fully vowelled Arabic in large text -- is as tall as they reach (`inkReach`).", part: "Text", w: 360, h: 150, code: "heading(\"Quarterly report\", 2)\nlabel \"&Name: (a label with a mnemonic)\"\nparagraph(\"A paragraph wraps to the room it has, as 3.1's static text did.\")\nparagraph(\"صحار مدينة على ساحل الباطنة، ومنها أبحر السندباد.\")", decls: "", imports: @[])
  widgetBox.add Example(name: "styledtext", title: "styledText, link, badge", about: "Text in a style of its own (bold, italic, mono, underlined, larger), a link that is true when clicked, and a small count in a colored badge.", part: "Text", w: 360, h: 90, code: "styledText(\"Bold, italic and mono\", style(bold = true))\nstyledText(\"Italic, underlined\", style(italic = true, underline = true))\nrow:\n  if link(\"Open the website\"): discard\n  badge(\"3\")\n  badge(\"NEW\", color(0, 128, 0))", decls: "", imports: @[])
  widgetBox.add Example(name: "icons", title: "icon, iconLabel, image", about: "The 109 pixel icons of the 3.1 manner (`px...`) and the Nerd Fonts symbols (`nf...`) are text: `icon` draws one, `iconLabel` one with a label. `image` draws an `Icon` at its size.", part: "Text", w: 360, h: 110, code: "row:\n  for g in [pxFolder, pxComputer, pxTrashFull, pxWarning, pxPrint, pxSave]: icon(g, size = 2.0)\niconLabel(pxDocuments, \"Documents\")\niconLabel(nfGithub, \"Nerd Fonts icons too\", iconColor = color(0, 0, 128))\nimage(glyphIcon(nfFolderOpen, color(222, 170, 40), 32))", decls: "", imports: @[])
  widgetBox.add Example(name: "tooltip", title: "tooltip", about: "A tip for the control drawn last, shown when the mouse rests on it. Fingers have no hover, so a touch screen shows none.", part: "Text", w: 320, h: 80, code: "if button(\"&Save\"): discard\ntooltip \"Save the document (Ctrl+S)\"", decls: "", imports: @[])
  widgetBox.add Example(name: "whatsthis", title: "helpText, What's This?", about: "What a control is for, a sentence or two, for the guide's context help: `helpText` after it. Shift+F1 (or `startHelpMode`, a Help menu's What's This? item) puts a question mark by the pointer: the next click on a control shows its help in a pop-up and works nothing; F1 with the focus on it shows it too. A control with only a `tooltip` shows its tooltip there. `helpMode` says whether the question mark is up.", part: "Buttons", w: 340, h: 130, code: "if not helpAsked:           # (the pictures: What's This?, then a click on Print)\n  startHelpMode()\n  helpAsked = true\nrow:\n  if button(\"&Print\"): discard\n  helpText \"Prints the document on the printer you chose.\"\n  if button(\"Pre&view\"): discard\n  tooltip \"Shows the pages as they will print\"", decls: "var\n  view: proc ()\nvar helpAsked = false", imports: @[])
  widgetBox.add Example(name: "ellipsize", title: "ellipsize, ellipsizeMiddle, ellipsizePath", about: "Words cut short to fit: `ellipsize` at their end, `ellipsizeMiddle` in their middle (names whose ends tell them apart), `ellipsizePath` a path as the guide has it -- its first folder and its name kept, \"...\" for the folders between. Show the whole as the tooltip.", part: "Buttons", w: 380, h: 90, code: "label ellipsizePath(\"/home/sultan/Documents/Reports/2026/November/annual-report-final.pdf\", dp(300))\nlabel ellipsizeMiddle(\"annual-report-final-version-three.pdf\", dp(220))\nlabel ellipsize(\"A long title that does not fit in the room it has\", dp(220))", decls: "", imports: @[])
  widgetBox.add Example(name: "button", title: "button", about: "A push button: true in the frame it is clicked. `isDefault` gives it the 3.1 default ring, and Enter clicks it.", part: "Buttons", w: 300, h: 60, code: "row:\n  if button(\"&OK\", isDefault = true): inc okClicks\n  button(\"Cancel\")", decls: "var okClicks = 0", imports: @[])
  widgetBox.add Example(name: "unfold", title: "unfoldButton", about: "A button that shows more of a dialog -- \"Options >>\" folded, \"Options <<\" unfolded --: the choices most people never need, kept out of the way; the dialog grows by what the app draws while it is open.", part: "Buttons", w: 320, h: 110, code: "unfoldButton(\"&Options\", moreOptions)\nif moreOptions: checkbox(\"Match &case\", matchCase)", decls: "var moreOptions = true\nvar matchCase = false", imports: @[])
  widgetBox.add Example(name: "glassbutton", title: "glassButton", about: "A button of glass: a capsule with its label or an icon, `prominent` tinted in the highlight for the one action that matters on the screen, `clear` for one over a picture. Pressed it swells a little, the light where the finger is. Without the glass effect it is a usual button (the accent one when prominent).", part: "Buttons", w: 360, h: 80, code: "row:\n  glassButton(\"Cancel\")\n  glassButton(\"Done\", prominent = true)\n  glassButton(\"\", glyph = nfShare)", decls: "", imports: @[])
  widgetBox.add Example(name: "picbuttons", title: "Buttons with a picture", about: "A button with an icon shows it four ways: the text beside it, below it, the icon only (the text becomes its tooltip), or the text only. `glyphPic` makes a Nerd Fonts symbol the picture.", part: "Buttons", w: 420, h: 80, code: "row:\n  button(\"Open\", pxOpen, blTextBeside)\n  button(\"Print\", pxPrint, blTextBelow)\n  button(\"Save\", glyphPic(nfContentSave), blIconOnly)\n  button(\"Text only\", pxSave, blTextOnly)", decls: "", imports: @[])
  widgetBox.add Example(name: "segmented", title: "segmented", about: "A row of joined buttons of which one is down: Day, Week, Month.", part: "Buttons", w: 300, h: 60, code: "segmented([\"Day\", \"Week\", \"Month\"], view2)", decls: "var view2 = 1", imports: @[])
  widgetBox.add Example(name: "styled", title: "Control styles: ControlStyle, styled", about: "A kind of control drawn your way instead of the look's: its face (`Paint`: one color or shaded from top to foot), under the pointer, held, chosen or on (`selected`: none, the accent), its knob, its label's color and style, a line round it, its corners (999: a capsule) and a soft shadow. App-wide in `buttonStyle`, `segmentStyle`, `switchStyle` and `sliderStyle`; for the controls of a block with `styled(buttonStyle, pill): ...`. A style whose face has no color is off: the look draws. `styledFace`, `styledInk` and `styledKnob` draw a face of your own control in a style.", part: "Buttons", w: 380, h: 130, code: "styled(buttonStyle, pill):\n  row:\n    discard button(\"Play\", isDefault = true)\n    discard button(\"Queue\")\nstyled(segmentStyle, pill):\n  segmented([\"Songs\", \"Albums\", \"Radio\"], styledPick)\nstyled(switchStyle, pill):\n  styled(sliderStyle, pill):\n    row:\n      toggle(\"Shuffle\", styledOn)\n      slider(styledLevel, 0, 100, w = dp(150))", decls: "let pill = ControlStyle(face: paint(color(52, 54, 60), color(36, 38, 42)), ink: color(240, 240, 242),\n                        selected: paint(color(255, 92, 70)), radius: 999, shadow: 4,\n                        border: color(90, 92, 98), text: style(bold = true))\nvar styledOn = true\nvar styledPick = 0\nvar styledLevel = 40", imports: @[])
  widgetBox.add Example(name: "control", title: "control: a control of your own", about: "For a control you draw yourself: `control(id, r, role, label)` gives what happened to it this frame -- the pointer over it, held, clicked or tapped, the keyboard's focus (Tab and Shift+Tab reach it in the order controls are drawn), Space or Enter as a click while it has it -- and a screen reader reads it as `role` named `label` (its `value`, `checked`, `chosen`) and can press it. Draw it by what it says; `focusDots` round it shows the focus.", part: "Buttons", w: 320, h: 90, code: "let r = place(dp(64), dp(64))\nlet hit = control(idOf(\"dial\"), r, arToggleButton, \"Power\", checked = dialOn)\nif hit.clicked: dialOn = not dialOn\ndisc(float(r.x + r.w div 2), float(r.y + r.h div 2), float(r.w div 2),\n     if hit.down: mixColor(ui.theme.face, ui.theme.text, 0.2) else: ui.theme.face)\nring(float(r.x + r.w div 2), float(r.y + r.h div 2), float(r.w div 2) - 1, 2,\n     if dialOn: accentColor() else: ui.theme.gray)\ntext(r.x + r.w div 2 - textWidth(nfPower) div 2, r.y + (r.h - FontH) div 2, nfPower,\n     if dialOn: accentColor() else: ui.theme.text)\nif hit.focused: focusDots(inset(r, -2))", decls: "var dialOn = false", imports: @["retroui/game"])
  widgetBox.add Example(name: "menubutton", title: "menuButton, splitButton", about: "A button that drops a menu (`menuButton`: the index chosen, else -1), and a button with two parts (`splitButton`): the left one does the usual thing, the arrow offers the others.", part: "Buttons", w: 340, h: 140, code: "row:\n  let pick = menuButton(\"&Export\", [\"PNG\", \"JPEG\", \"-\", \"PDF\"])\n  if pick >= 0: discard\n  let sb = splitButton(\"&Save\", [\"Save As...\", \"Save a Copy...\"])\n  if sb.clicked: discard", decls: "", imports: @[])
  widgetBox.add Example(name: "buttonrow", title: "buttonRow", about: "The buttons at the foot of a dialog, right-aligned, the first the default: the number clicked (from 1), else 0.", part: "Buttons", w: 340, h: 60, code: "case buttonRow([\"OK\", \"Cancel\", \"Help\"])\nof 1: discard\nof 2: discard\nelse: discard", decls: "", imports: @[])
  widgetBox.add Example(name: "buttonat", title: "buttonAt", about: "A button at a place of your own: over a picture, on a bar you lay out yourself. `down` draws it held in.", part: "Buttons", w: 300, h: 90, code: "let r = canvas(220, 60)\nfill(r, color(0, 96, 128))\nif buttonAt(\"zoom-in\", rect(r.x + 8, r.y + 8, 30, 24), \"+\"): inc mapZoom\nif buttonAt(\"zoom-out\", rect(r.x + 42, r.y + 8, 30, 24), \"-\"): dec mapZoom\ndiscard buttonAt(\"layers\", rect(r.x + 76, r.y + 8, 30, 24), \"\", pxPictures, blIconOnly, down = true)", decls: "var mapZoom = 3", imports: @["retroui/game"])
  widgetBox.add Example(name: "checkbox", title: "checkbox", about: "A yes or no, bound to a `bool`: the 3.1 box with its X. True when it flips.", part: "Choices", w: 300, h: 70, code: "checkbox(\"&Auto save\", autoSave)\ncheckbox(\"Keep &backups\", backups)", decls: "var autoSave = true\nvar backups = false", imports: @[])
  widgetBox.add Example(name: "checkbox3", title: "checkbox of three states, mixedOf", about: "A check box bound to a `CheckState`: `csMixed` shows that what is chosen together differs (some bold, some not) -- 3.1 fills it with gray dots, the newer looks put a dash in it. Clicked it goes on, then off, and back to mixed when it began mixed. `mixedOf` gives the state of several values.", part: "Choices", w: 320, h: 80, code: "checkbox(\"&Bold\", boldState)\ncheckbox(\"&Italic\", italicState)", decls: "var boldState = csMixed\nvar italicState = mixedOf([false, false])", imports: @[])
  widgetBox.add Example(name: "radio", title: "radio", about: "One of several: each radio button sets the `int` to its value when clicked.", part: "Choices", w: 300, h: 90, code: "radio(\"&Small\", size, 0)\nradio(\"&Medium\", size, 1)\nradio(\"&Large\", size, 2)", decls: "var size = 1", imports: @[])
  widgetBox.add Example(name: "toggle", title: "toggle (a switch)", about: "An on/off switch in the manner of 3.1's slide switches. Click, tap or slide it; Space, Left and Right with the focus. `switchAt` is its behavior at a place of your own.", part: "Choices", w: 300, h: 60, code: "toggle(\"&Wi-Fi\", wifi)", decls: "var wifi = true", imports: @[])
  widgetBox.add Example(name: "chips", title: "chips", about: "Words to turn on and off (filters), each with its x when `closable`: `ev.clicked` and `ev.closed` say which.", part: "Choices", w: 340, h: 60, code: "let ev = chips(tags, tagOn, closable = true)\nif ev.clicked >= 0: tagOn[ev.clicked] = not tagOn[ev.clicked]", decls: "var tags = @[\"nim\", \"retro\", \"ui\"]\nvar tagOn = @[true, false, false]", imports: @[])
  widgetBox.add Example(name: "taginput", title: "tagInput", about: "Tags as chips and a box to type the next one: Enter, a comma or Tab adds it, Backspace in the empty box takes the last one off.", part: "Choices", w: 340, h: 60, code: "tagInput(tagList, tagText)", decls: "var tagList = @[\"invoice\", \"paid\"]\nvar tagText = \"\"", imports: @[])
  widgetBox.add Example(name: "rating", title: "rating", about: "Stars, one to five: click one, or use the arrows.", part: "Choices", w: 300, h: 60, code: "rating(stars)", decls: "var stars = 3", imports: @[])
  widgetBox.add Example(name: "edit", title: "edit", about: "A one-line text box bound to a `string`: true when the text changed. `password` hides it, `readOnly` lets it be selected and copied only. A double click chooses a word (held, the choice grows by words); on a touch screen what a finger chose has a handle at each end, dragged to move that end, and a finger held on a word chooses it with its menu.", part: "Text input", w: 320, h: 90, code: "form 0:\n  field \"&Name:\": edit(name)\n  field \"&Password:\": edit(secret, password = true)", decls: "var name = \"Sultan\"\nvar secret = \"hunter2\"", imports: @[])
  widgetBox.add Example(name: "autoexit", title: "edit with maxLen, autoExit", about: "A box for a few characters (`maxLen`), and with `autoExit` the focus goes on to the next box by itself once it is full -- with what was typed past its end: the parts of a fixed code, a card's groups of four. Sparingly, as the guide says.", part: "Text input", w: 320, h: 60, code: "row:\n  edit(part1, w = dp(56), maxLen = 4, autoExit = true)\n  edit(part2, w = dp(56), maxLen = 4, autoExit = true)\n  edit(part3, w = dp(56), maxLen = 4)", decls: "var part1 = \"4111\"\nvar part2 = \"1111\"\nvar part3 = \"\"", imports: @[])
  widgetBox.add Example(name: "editarea", title: "editArea", about: "Text of several lines, `lines` high (-1: down to the bottom), with its scroll bars.", part: "Text input", w: 320, h: 110, code: "editArea(notes, lines = 4)", decls: "var notes = \"Line one\\nLine two\\nLine three\"", imports: @[])
  widgetBox.add Example(name: "searchbox", title: "searchBox", about: "A box with a magnifier, its hint while empty, and an x that clears it.", part: "Text input", w: 320, h: 60, code: "searchBox(query, \"Search invoices\")", decls: "var query = \"invoices\"", imports: @[])
  widgetBox.add Example(name: "autocomplete", title: "autocomplete", about: "A text box whose choices that match drop under it as you type: Down and Up pick, Enter or a click takes one.", part: "Text input", w: 320, h: 170, code: "autocomplete(acCity, [\"Muscat\", \"Muttrah\", \"Sohar\", \"Salalah\", \"Nizwa\", \"Sur\"], w = 200)", decls: "var acCity = \"\"", imports: @[])
  widgetBox.add Example(name: "maskededit", title: "maskedEdit", about: "Typing into a mask: `#` a digit, `A` a letter, `U` an upper-case letter, `X` a letter or digit, `*` anything. `maskRaw` gives what was typed without the mask.", part: "Text input", w: 320, h: 60, code: "row:\n  label \"&Phone:\"\n  maskedEdit(phone, \"+### #### ####\")", decls: "var phone = \"96891234\"", imports: @[])
  widgetBox.add Example(name: "comboedit", title: "comboEdit", about: "A text box with a list beside it: type anything, or drop the list (Alt+Down, F4, the arrow) and pick. It suggests what begins with what is typed.", part: "Text input", w: 320, h: 170, code: "comboEdit(city, [\"Berlin\", \"Bern\", \"Beirut\", \"Muscat\", \"Sohar\"], w = 180)", decls: "var city = \"Ber\"", imports: @[])
  widgetBox.add Example(name: "hotkeyedit", title: "hotkeyEdit", about: "A box that takes the next key pressed, with Ctrl, Alt and Shift, as a shortcut (\"Ctrl+Shift+S\"). `hotkeyPressed` tells when that shortcut is pressed.", part: "Text input", w: 320, h: 60, code: "row:\n  label \"&Save as:\"\n  hotkeyEdit(hotkey)", decls: "var hotkey = \"Ctrl+Shift+S\"", imports: @[])
  widgetBox.add Example(name: "codeedit", title: "codeEdit", about: "A code editor: Nim, Python, C, JSON or shell colored as you type (the colors follow the scheme, dark ones too), line numbers, Tab and Shift+Tab indent the lines picked, Enter keeps the indent (and adds one after `:` or `=`), Ctrl+/ comments lines, its own undo, and what `find` names shown and found with F3. `readOnly` for code to read and copy (the Gallery's View, This Page's Code).", part: "Text input", w: 420, h: 190, code: "codeEdit(source, lines = 9, lang = clNim, find = \"count\", readOnly = not shotEnabled)", decls: "var\n  shotEnabled = true          ## false while the Disabled picture is drawn\nvar source = \"import retroui\\n\\n# a counter\\nvar count = 0\\napp \\\"Counter\\\", 240, 90:\\n  if button(\\\"&Add\\\"): inc count\\n  label \\\"Count: \\\" & $count\\n\"", imports: @["retroui/picture"])
  widgetBox.add Example(name: "numbers", title: "spin, intEdit, numberEdit", about: "Numbers to type: `spin` with its arrows (the wheel and Up/Down too), `intEdit` whole numbers, `numberEdit` decimals with `lo`, `hi` and `decimals`. Each takes a little sum too (\"1200/2\", \"40+15\"): `evalNumber` works one out, for a field of your own.", part: "Numbers, dates, colors", w: 340, h: 100, code: "form 0:\n  field \"&Copies:\": spin(copies, 1, 99)\n  field \"&Quantity:\": intEdit(qty)\n  field \"&Amount:\": numberEdit(amount)", decls: "var copies = 2\nvar qty = 12\nvar amount = 1234.5", imports: @[])
  widgetBox.add Example(name: "numberspin", title: "numberSpin, spin with wrap", about: "`numberSpin` a number with decimals -- a type size in points, a length in millimeters -- with arrows, and with `sizes` a list of the usual ones beside it, as a font's size box has; it shows no more decimals than it needs. `wrap` (on `spin` too): stepping past an end goes round to the other, as a clock's minutes.", part: "Numbers, dates, colors", w: 340, h: 80, code: "form 0:\n  field \"&Size:\": numberSpin(typeSize, 1, 999, step = 1, decimals = 1, w = dp(110),\n                             sizes = [8.0, 9, 10, 11, 12, 14, 18, 24, 36, 48, 72])\n  field \"&Minutes:\": spin(minutes, 0, 59, wrap = true)", decls: "var typeSize = 12.0\nvar minutes = 59", imports: @["retroui/game"])
  widgetBox.add Example(name: "slider", title: "slider, progress", about: "A track bar for a value between two ends, and a 3.1 progress bar (0.0 to 1.0).", part: "Numbers, dates, colors", w: 340, h: 80, code: "slider(volume, 0, 100)\nprogress(0.62)", decls: "var volume = 40", imports: @[])
  widgetBox.add Example(name: "rangeslider", title: "rangeSlider", about: "A track bar with two thumbs: a range from `lo` to `hi`. Drag either, or the band between them to move both.", part: "Numbers, dates, colors", w: 340, h: 60, code: "rangeSlider(priceLo, priceHi, 0, 500)", decls: "var priceLo = 120\nvar priceHi = 380", imports: @[])
  widgetBox.add Example(name: "popupslider", title: "popupSlider", about: "A number box with a slider that drops from its arrow, as a tool's options bar has for Opacity: type the number, or press the arrow and drag.", part: "Numbers, dates, colors", w: 280, h: 110, code: "row:\n  label \"Opacity:\"\n  popupSlider(opacity, 0, 100, w = 60)", decls: "var opacity = 80", imports: @[])
  widgetBox.add Example(name: "knob", title: "knob", about: "A round knob (a volume, a balance): drag up or right to turn it up; the wheel and the arrows too. Its value shows under it.", part: "Numbers, dates, colors", w: 200, h: 110, code: "row:\n  knob(knobVolume, 0, 100, size = 56, label = \"Vol\")\n  knob(knobBass, 0, 100, size = 56, label = \"Bass\")", decls: "var knobVolume = 65\nvar knobBass = 30", imports: @[])
  widgetBox.add Example(name: "datepicker", title: "datePicker", about: "A date field with a calendar that drops down (Alt+Down or F4). Type the date, or pick it.", part: "Numbers, dates, colors", w: 320, h: 230, code: "datePicker(day)", decls: "var day = date(2026, 10, 27)", imports: @[])
  widgetBox.add Example(name: "calendar", title: "calendar", about: "A month to pick a day from: the arrows move the day, Page Up and Page Down the month. `calendarSize()` tells how big it is at the sizes now -- a finger's cells are wider --, for a pane to hold it whole.", part: "Numbers, dates, colors", w: 300, h: 210, code: "calendar(calDay)", decls: "var calDay = date(2026, 10, 27)", imports: @[])
  widgetBox.add Example(name: "daterange", title: "dateRange, presetRange", about: "From and to, with the ranges people ask for most (This month, Last year...) in a list.", part: "Numbers, dates, colors", w: 460, h: 60, code: "dateRange(fromDay, toDay)", decls: "var fromDay = date(2026, 10, 1)\nvar toDay = date(2026, 10, 31)", imports: @[])
  widgetBox.add Example(name: "timepicker", title: "timePicker", about: "Hours and minutes, each with its spin arrows.", part: "Numbers, dates, colors", w: 300, h: 60, code: "timePicker(hh, mm)", decls: "var hh = 9\nvar mm = 30", imports: @[])
  widgetBox.add Example(name: "colorpicker", title: "colorPicker", about: "The 48 basic colors of the 3.1 Color dialog, a preview and a box for \"#RRGGBB\".", part: "Numbers, dates, colors", w: 320, h: 180, code: "colorPicker(pick)", decls: "var pick = color(0, 128, 128)", imports: @[])
  widgetBox.add Example(name: "colorwell", title: "colorWell and the Color dialog", about: "A swatch of a color: a click opens the Color dialog -- the basic and custom colors, the spectrum, Hue, Sat, Lum, Red, Green, Blue and \"#RRGGBB\". OK sets the color. The pictures show the dialog after a click.", part: "Numbers, dates, colors", w: 560, h: 400, code: "row:\n  label \"Color:\"\n  colorWell(wellColor, \"label-color\", w = 60)", decls: "var wellColor = color(30, 120, 200)", imports: @[])
  widgetBox.add Example(name: "listbox", title: "listbox", about: "A list to pick one item from: `sel` is its index. `rows` is its height in items (-1: down to the bottom).", part: "Lists and data", w: 260, h: 130, code: "listbox(fruits, fruit, rows = 5)", decls: "var fruits = @[\"Apple\", \"Banana\", \"Cherry\", \"Dates\", \"Figs\", \"Grapes\"]\nvar fruit = 1", imports: @[])
  widgetBox.add Example(name: "combo", title: "combo", about: "A drop-down list: one item shown, the list under it when it is opened (a click, Enter, Alt+Down, F4 -- `dropKey` is that key for a control of your own). Typing a letter picks the next item that begins with it.", part: "Lists and data", w: 260, h: 190, code: "combo(comboFruits, fruitCombo, w = 160)", decls: "var comboFruits = @[\"Apple\", \"Banana\", \"Cherry\", \"Dates\", \"Figs\", \"Grapes\"]\nvar fruitCombo = 2", imports: @[])
  widgetBox.add Example(name: "checklist", title: "checkList", about: "A list whose items each have a check box.", part: "Lists and data", w: 260, h: 110, code: "checkList([\"Cash\", \"Bank\", \"Cards\", \"Vouchers\"], checks, rows = 4)", decls: "var checks = @[true, false, true, false]", imports: @[])
  widgetBox.add Example(name: "fontcombo", title: "fontCombo, fontStyleCombo", about: "Drop-down lists of the font families (the built-in ones and the system's) and of a family's styles, each shown in its own letters. From `retroui/textwidgets`.", part: "Lists and data", w: 300, h: 260, code: "row:\n  fontCombo(fontFamily, w = 160)\n  fontStyleCombo(fontFamily, fontStyle, w = 100)", decls: "var fontFamily = \"FreeSerif\"\nvar fontStyle = \"Bold\"", imports: @["retroui/textwidgets"])
  widgetBox.add Example(name: "glyphpicker", title: "glyphPicker", about: "Every glyph of a font, each drawn in it, in a grid that scrolls (only the rows in view are drawn: a font of tens of thousands costs what one of a hundred does). A click picks one: what to type for it -- its character, or the characters the font makes it of (the Allah ligature from الله, \"ffi\", a stylistic set's form) with the OpenType feature to turn on. One nothing types is gray. The pointer on one tells its character (U+FDF2) or what makes it. From `retroui/textwidgets`; Retro Atelier's Glyphs panel (Show: Entire Font).", part: "Lists and data", w: 340, h: 200, code: "if glyphPicker(\"Scheherazade New\", \"Regular\", glyphPicked, h = 170):\n  discard                     # (type glyphPicked.text, with its feature on: `withFeature`)", decls: "var glyphPicked: FontGlyph", imports: @["retroui/textwidgets", "retroui/textengine"])
  widgetBox.add Example(name: "grid", title: "grid", about: "Rows and columns, the rows from a `seq` or from a proc (so a million cost what twenty do). Click a header to sort, drag its edge to size it; F2 or typing edits an `editable` cell.", part: "Lists and data", w: 300, h: 120, code: "grid(cols, @[@[\"Paper\", \"10\", \"4.50\"], @[\"Ink\", \"2\", \"21.00\"], @[\"Pens\", \"40\", \"0.80\"]],\n     gridSel, height = 4)", decls: "var cols = @[column(\"Item\", 130), numberColumn(\"Qty\", 50), numberColumn(\"Price\", 70)]\nvar gridSel = 1", imports: @[])
  widgetBox.add Example(name: "datagrid", title: "grid with cell kinds", about: "The columns of a business screen: numbers, check boxes, status colors, drop-down choices, buttons, bars, links, icons and cells you draw. `style` colors a cell, `rowHeaders` adds the record indicator, `footer` a totals row.", part: "Lists and data", w: 600, h: 150, code: "grid(orderCols, orders.len, proc (r, c: int): string = orders[r][c], orderSel,\n     height = 3, rowHeaders = true,\n     style = proc (r, c: int): CellStyle =\n       (if c == 1 and r == 0: cellStyle(fg = color(200, 0, 0), bold = true) else: CellStyle()),\n     footer = proc (c: int): string =\n       (if c == 0: \"Total\" elif c == 1: \"175.955\" else: \"\"))", decls: "var orderCols = @[column(\"Order\", 120), numberColumn(\"Amount\", 70), colorColumn(\"DA\", 30),\n                  colorColumn(\"PD\", 30), checkColumn(\"S\", 28),\n                  choiceColumn(\"Store\", [\"Engineering\", \"Kitchen\", \"Cafeteria\"], 100),\n                  buttonColumn(\"\", 56)]\nvar orders = @[@[\"Pool glass door\", \"70.000\", \"green\", \"green\", \"1\", \"Engineering\", \"Open\"],\n               @[\"Stewarding\", \"51.800\", \"green\", \"blue\", \"0\", \"Kitchen\", \"Open\"],\n               @[\"Bread for canteen\", \"54.155\", \"orange\", \"green\", \"0\", \"Cafeteria\", \"Open\"]]\nvar orderSel = 0", imports: @[])
  widgetBox.add Example(name: "tree", title: "tree, branch, leaf", about: "A tree view: `sel` is the path of the node picked (\"My computer/Documents\"). A `branch` shows its children while its `bool` is true, so they can be read only when it is opened.", part: "Lists and data", w: 260, h: 150, code: "tree(treeSel, 7):\n  branch(\"My computer\", treeOpen):\n    leaf(\"Documents\")\n    branch(\"Pictures\", treeOpen2):\n      leaf(\"Holidays\")\n    leaf(\"Music\")", decls: "var treeSel = \"My computer/Documents\"\nvar treeOpen = true\nvar treeOpen2 = false", imports: @[])
  widgetBox.add Example(name: "treegrid", title: "treeGrid", about: "A tree with columns: a chart of accounts, a bill of materials.", part: "Lists and data", w: 300, h: 130, code: "treeGrid(accCols, accRows, accSel, height = 4)", decls: "var accCols = @[column(\"Account\", 170), numberColumn(\"Balance\", 90)]\nvar accRows = @[TreeRow(level: 0, cells: @[\"Assets\", \"15,000.00\"], open: true),\n                TreeRow(level: 1, cells: @[\"Cash\", \"5,000.00\"]),\n                TreeRow(level: 1, cells: @[\"Bank\", \"10,000.00\"]),\n                TreeRow(level: 0, cells: @[\"Liabilities\", \"4,000.00\"])]\nvar accSel = 1", imports: @[])
  widgetBox.add Example(name: "iconview", title: "iconView", about: "Items as large pictures with their names under them (the Large icons view), as tiles with a detail line, or as small icons. You draw each picture.", part: "Lists and data", w: 360, h: 150, code: "iconView(6, proc (i: int): string = [\"Reports\", \"Budget\", \"Photos\", \"Music\", \"Notes\", \"Setup\"][i],\n         proc (i: int; r: Rect) =\n           let g = [pxFolder, pxSheet, pxPictures, pxMusic, pxText, pxApp][i]\n           image(r.x + (r.w - 32) div 2, r.y + (r.h - 32) div 2, glyphIcon(g, ui.theme.text, 32)),\n         iconSel, iconMarked, height = 130)", decls: "let i = findNode(accessLast, \"Save\", {arButton})    # -1: none\nvar iconSel = 0\nvar iconMarked: seq[bool]", imports: @[])
  widgetBox.add Example(name: "lineview", title: "lineView", about: "Lines of text from a proc, any number of them: a log, a huge file. Only the lines in view are asked for.", part: "Lists and data", w: 340, h: 110, code: "lineView(100000, proc (i: int): string = \"2026-10-27 10:\" & $(i mod 60) & \" request \" & $i & \" ok\",\n         logSel, height = 100, numbers = true)", decls: "let i = findNode(accessLast, \"Save\", {arButton})    # -1: none\nvar logSel = 3", imports: @[])
  widgetBox.add Example(name: "duallist", title: "dualList", about: "Two lists to move items between (the buttons, a double click, Enter), and to order the chosen ones.", part: "Lists and data", w: 640, h: 200, code: "dualList(avail, chosen, rows = 5)", decls: "var avail = @[\"Cash\", \"Bank\", \"Sales\"]\nvar chosen = @[\"Rent\", \"Salaries\"]", imports: @[])
  widgetBox.add Example(name: "propertygrid", title: "propertyGrid", about: "Properties by category: text, numbers, yes/no, choices, colors and dates, with a help line for the one picked.", part: "Lists and data", w: 320, h: 250, code: "propertyGrid(props, propSel, height = 220)", decls: "var props = @[textProp(\"Name\", \"Main store\", \"General\", \"What the store is called\"),\n              boolProp(\"Active\", true, \"General\"),\n              choiceProp(\"Region\", [\"North\", \"South\", \"East\"], 1, \"General\"),\n              numberProp(\"Budget\", 1500.5, 2, \"Money\"),\n              colorProp(\"Label\", color(0, 128, 0), \"Look\")]\nvar propSel = 0", imports: @[])
  widgetBox.add Example(name: "formof", title: "formOf, gridOf: forms and grids from your types", about: "A form made from an object's fields -- a text box for a string, a check box for a bool, a number field, a list of an enum's values, a date, a color -- with captions from the fields' names, and pragmas for the rest: `caption`, `help` (a line under it), `required`, `limits`, `maxLen`, `multiline`, `decimals`, `readonly`, `noForm`. What is wrong is said under the field; `formValid` and `formErrors` say it to the app. `gridOf` shows a seq of them, a column a field, sorted by a header's click.", part: "Lists and data", w: 440, h: 330, code: "formOf(staff, labelW = 90)\ngridOf(staffRows, staffSel, height = 3)", decls: "type\n  ShiftKind = enum Morning, Evening, Night\n  Staff = object\n    fullName {.required, maxLen: 40.}: string\n    age {.limits: (16, 70).}: int\n    shift: ShiftKind\n    remote {.caption: \"Works from home\".}: bool\n    remarks {.multiline: 2, help: \"Anything the manager should know\".}: string\nvar staff = Staff(fullName: \"Maryam Al Balushi\", age: 15, shift: Evening)\nvar staffRows = @[Staff(fullName: \"Salim\", age: 41), Staff(fullName: \"Aisha\", age: 35, shift: Night, remote: true)]\nvar staffSel = 0", imports: @[])
  widgetBox.add Example(name: "imageview", title: "imageView", about: "A picture to look at: fitted while `zoom` is 0, else that many screen pixels per picture pixel. The wheel zooms, a double click goes between fitted and actual size, a drag moves it.", part: "Lists and data", w: 340, h: 200, code: "imageView(beach, picZoom, height = 180)", decls: "var beach = loadPicture(getHomeDir() / \"Pictures\" / \"Beach.png\")\nvar picZoom = 0.0", imports: @["std/os"])
  widgetBox.add Example(name: "status", title: "progressRing, spinner, sparkline, usageBar", about: "A ring of progress, a busy spinner, a small line of numbers, and a bar of how full something is.", part: "Progress and status", w: 360, h: 100, code: "row:\n  progressRing(0.62)\n  spinner()\n  col:\n    sparkline([3.0, 5, 4, 7, 6, 9, 8, 11], w = 140, h = 30)\n    usageBar(62, 100, w = 140)", decls: "", imports: @[])
  widgetBox.add Example(name: "banner", title: "banner", about: "A message across the page, with its buttons (the index clicked, or 0 for its x).", part: "Progress and status", w: 420, h: 90, code: "discard banner(\"A new version is ready.\", bkInfo, [\"Update\"])\ndiscard banner(\"Low on storage: 300 MB left.\", bkWarning, closable = false)", decls: "", imports: @["retroui/game"])
  widgetBox.add Example(name: "toast", title: "toast", about: "A balloon in the style of Windows 95 and 98: pale yellow, with its tail, an icon and a title. It goes away by itself. The pictures show it after the button was clicked.", part: "Progress and status", w: 420, h: 150, code: "if button(\"&Save\"):\n  toast(\"Saved \\\"Budget.csv\\\" to Documents.\", glyph = pxCheck, title = \"Ledger\")", decls: "", imports: @[])
  widgetBox.add Example(name: "snackbar", title: "showSnackbar, snackbar", about: "A bar at the bottom that says what was just done, with one action: the Undo of today's apps. `showSnackbar` asks for it; `snackbar()`, once a frame, draws it and is true when its action is clicked.", part: "Progress and status", w: 420, h: 120, code: "if button(\"&Delete 3 messages\"):\n  showSnackbar(\"3 messages deleted\")\nif snackbar(): discard", decls: "", imports: @[])
  widgetBox.add Example(name: "ledpill", title: "led, pill", about: "A small light, lit or dark, with its label; and a word in a colored tag (\"Paid\", \"Overdue\").", part: "Progress and status", w: 300, h: 70, code: "row:\n  led(true, \"Online\")\n  led(false, \"Syncing\", color(255, 160, 0))\n  pill(\"Paid\", color(0, 140, 0))\n  pill(\"Overdue\", color(200, 0, 0))", decls: "", imports: @[])
  widgetBox.add Example(name: "timeline", title: "timeline", about: "Events down a line: the time, a dot (the current one filled), a title and a line of detail.", part: "Progress and status", w: 320, h: 140, code: "timeline([(\"09:00\", \"Order placed\", \"Al Noor Trading\"), (\"11:30\", \"Packed\", \"\"),\n          (\"14:10\", \"Shipped\", \"by courier\")], current = 1)", decls: "", imports: @[])
  widgetBox.add Example(name: "emptystate", title: "emptyState, busyState", about: "What a list shows when it has nothing (an icon, a line, what to do), and while it is loading.", part: "Progress and status", w: 360, h: 110, code: "row([-1, -1]):\n  emptyState(pxInbox, \"No messages\", 100)\n  busyState(\"Loading...\", 100)", decls: "", imports: @[])
  widgetBox.add Example(name: "statusbar", title: "statusbar", about: "The bar at the bottom of the window, of texts: the first takes the spare room. Content above it can fill down to it (`rows = -1`).", part: "Progress and status", w: 420, h: 60, code: "statusbar(\"Ready\", \"NUM\", \"12:30\")", decls: "", imports: @[])
  widgetBox.add Example(name: "statusrow", title: "statusRow, statusSep", about: "A status bar with controls in it (a zoom field, a menu arrow, texts), its parts parted by `statusSep`.", part: "Progress and status", w: 420, h: 60, code: "statusRow:\n  row:\n    label \"Page 3 of 12\"\n    statusSep()\n    label \"Zoom:\"\n    spin(zoomPct, 10, 400, w = 70)", decls: "var zoomPct = 100", imports: @[])
  widgetBox.add Example(name: "expander", title: "expander", about: "A header that folds away what most people do not need.", part: "Containers", w: 300, h: 90, code: "expander(\"Advanced settings\", more):\n  label \"Hidden until it is opened\"", decls: "var more = true", imports: @[])
  widgetBox.add Example(name: "accordion", title: "accordionHeader", about: "Sections of which one is open at a time: true for the open one, so draw its content then.", part: "Containers", w: 300, h: 130, code: "for i, t in [\"General\", \"Advanced\", \"About\"]:\n  if accordionHeader(t, i, openSection):\n    label(\"The \" & t & \" section\")", decls: "let i = findNode(accessLast, \"Save\", {arButton})    # -1: none\nvar openSection = 0", imports: @[])
  widgetBox.add Example(name: "tabstrip", title: "tabStrip (document tabs)", about: "The tabs of open documents, each with its icon and its x, and a + for a new one; tabs can be dragged to order them.", part: "Containers", w: 400, h: 60, code: "discard tabStrip(docTabs, docTab, [pxText, pxMarkdown, pxSheet])", decls: "var docTab = 0\nvar docTabs = @[\"Report.txt\", \"Notes.md\", \"Budget.csv\"]", imports: @[])
  widgetBox.add Example(name: "pageview", title: "pageView, pageHeader: pages over pages", about: "Pages one over another, as phones go through an app (Qt's StackView, Flutter's Navigator): `push` opens a page over the one shown, sliding in, and Back goes back -- `pageHeader`'s Back, Esc, Alt+Left, the phone's Back. Pages are names, so `case nav.page` reads as the app's map.", part: "Containers", w: 360, h: 150, code: "pageView(pageNav):\n  case pageNav.page\n  of \"inbox\":\n    pageHeader(pageNav, \"Inbox\")\n  of \"message\":\n    pageHeader(pageNav, \"Lunch on Thursday?\")\n    label \"From: Aisha\"\n    paragraph \"The new place by the harbour, at one?\"", decls: "var pageNav = initPages(\"inbox\")\npageNav.push(\"message\")", imports: @[])
  widgetBox.add Example(name: "listdetail", title: "listDetail", about: "A list beside the details of what is picked in it -- side by side where the window has room, the list alone on a phone and the details over it (with Back) once one is picked. The second picture is a phone's, a person picked.", part: "Containers", w: 440, h: 150, code: "listDetail(personOpen, 140):\n  if listbox(people, personSel, rows = 6): personOpen = true\ndo:\n  label people[personSel], bold = true\n  label \"Engineer, Sohar\"\n  button(\"&Message\")", decls: "var people = [\"Maryam\", \"Salim\", \"Aisha\", \"Khalid\"]\nvar personSel = 0\nvar personOpen = false", imports: @[])
  widgetBox.add Example(name: "menu", title: "menubar, menu, menuItem, submenu", about: "The window's menu bar: `menuItem` is true when chosen, with its shortcut, a check mark or disabled. Alt, F10 and the letters work as in 3.1. Menus that do not fit in the window's width go onto a second row (a phone held upright).", part: "Menus and bars", w: 320, h: 180, code: "menubar:\n  menu \"&File\":\n    discard menuItem(\"&New\", \"Ctrl+N\")\n    discard menuItem(\"&Open...\", \"Ctrl+O\")\n    menuSeparator()\n    discard menuItem(\"&Save\", \"Ctrl+S\", enabled = false)\n    discard menuItem(\"&Word wrap\", checked = true)\n  menu \"&Edit\":\n    discard menuItem(\"&Undo\", \"Ctrl+Z\")", decls: "", imports: @[])
  widgetBox.add Example(name: "undo", title: "UndoStack, undoMenuItems, undoKeys", about: "Undo and redo for the app's own changes, as FOX's undo list and Qt's undo stack keep them: `record` keeps a value before and after a change (`did` takes procs that undo and redo it, for a big document), the Edit menu says what Undo will take back (\"Undo Typing\"), keystrokes in a row are one step (`merge`), and `changed` says whether there is work not saved. The last picture shows the Edit menu open.", part: "Menus and bars", w: 320, h: 120, code: "menubar:\n  menu \"&Edit\":\n    undoMenuItems(history)\nundoKeys(history)", decls: "var docTitle = \"Quarterly report\"\nvar history: UndoStack\nblock:\n  let before = docTitle\n  docTitle = \"Quarterly report 2026\"\n  history.record(\"Typing\", docTitle, before)", imports: @[])
  widgetBox.add Example(name: "menuhints", title: "menuItem's hint and default, menuHint, the keys' sheet", about: "A menu item's `hint` -- what it does, or, grayed, why it can't now -- shows across the `statusbar` while it is lit (`menuHint`). `isDefault` draws the item a double click does bolder. With the glass effect the usual commands (Cut, Copy, Paste, Undo...) show their icons by themselves. Hold Ctrl (Command on a Mac) alone for a moment: a sheet of every key shortcut of the menus comes up, menu by menu (`shortcutSheet`).", part: "Menus and bars", w: 380, h: 120, code: "menubar:\n  menu \"&Edit\":\n    if menuItem(\"&Copy\", \"Ctrl+C\", hint = \"Copies the selection to the Clipboard\"): discard\n    if menuItem(\"&Paste\", \"Ctrl+V\", enabled = false, hint = \"Nothing to paste: copy something first\"): discard\n    menuSeparator()\n    if menuItem(\"&Open\", isDefault = true, hint = \"Opens the file\"): discard\nlabel \"A document\"\nstatusbar(\"Ready\")", decls: "", imports: @[])
  widgetBox.add Example(name: "contextmenu", title: "contextMenu", about: "A menu for the control drawn last, opened by a right click, a long press or the menu key. The pictures show it open.", part: "Menus and bars", w: 320, h: 150, code: "label \"Right click here, or hold a finger on it\"\ncontextMenu:\n  discard menuItem(\"&Copy\", \"Ctrl+C\")\n  discard menuItem(\"&Paste\", \"Ctrl+V\")\n  menuSeparator()\n  discard menuItem(\"P&roperties\")", decls: "", imports: @[])
  widgetBox.add Example(name: "popupmenu", title: "popupMenu, openPopupMenu", about: "A menu dropped where you say: under a button, at the mouse. `openPopupMenu(key, x, y)` opens it, `popupMenu(key)` draws its items.", part: "Menus and bars", w: 300, h: 140, code: "if button(\"&Sort by\"):\n  openPopupMenu(\"sort\", ui.lastRect.x, ui.lastRect.y + ui.lastRect.h)\npopupMenu(\"sort\"):\n  if menuItem(\"&Name\", checked = sortBy == 0): sortBy = 0\n  if menuItem(\"&Date\", checked = sortBy == 1): sortBy = 1\n  if menuItem(\"&Size\", checked = sortBy == 2): sortBy = 2", decls: "var sortBy = 0", imports: @["std/algorithm"])
  widgetBox.add Example(name: "breadcrumb", title: "breadcrumb", about: "Where the user is, each part a link back: the index clicked, else -1.", part: "Menus and bars", w: 380, h: 60, code: "breadcrumb([\"C:\", \"Users\", \"Foxoman\", \"Documents\"])", decls: "", imports: @[])
  widgetBox.add Example(name: "pager", title: "pager, stepper", about: "Pages to go through (|< < 3 of 12 > >|), and the steps of a task (Cart, Address, Payment) with the one reached.", part: "Menus and bars", w: 380, h: 100, code: "pager(page, 12)\ndiscard stepper([\"Cart\", \"Address\", \"Payment\"], stepAt)", decls: "var page = 3\nvar stepAt = 1", imports: @[])
  widgetBox.add Example(name: "recordnav", title: "recordNav", about: "The record navigator of a form: first, previous, \"3 of 20\", next, last, New, Delete and Save (`raNew`, `raSave`...).", part: "Menus and bars", w: 640, h: 60, code: "discard recordNav(recPos, 20, dirty = true)", decls: "var recPos = 2", imports: @[])
  widgetBox.add Example(name: "findbar", title: "findBar, findIn, replaceAllIn", about: "A bar to find and replace text in: Enter or F3 the next match, Shift+F3 the one before, Esc closes it. The app does the finding with `findIn` and `replaceAllIn`.", part: "Menus and bars", w: 760, h: 80, code: "discard findBar(findState)", decls: "var findState = FindState(open: true, what: \"cat\", replacing: true)", imports: @[])
  widgetBox.add Example(name: "msgbox", title: "msgBox", about: "A message with its icon and buttons: the button clicked (from 1) in the frame it closes, else 0.", part: "Dialogs", w: 400, h: 170, code: "discard msgBox(msgOpen, \"Retro Files\", \"Delete \\\"Budget.csv\\\" for good?\\nThis cannot be undone.\",\n               [\"&Delete\", \"Cancel\"], miWarning)", decls: "var msgOpen = true", imports: @[])
  widgetBox.add Example(name: "dontask", title: "msgBox with Don't show this again", about: "A message box with a check box under its words bound to a `bool` the app keeps with its settings: while it is true the box isn't shown -- opened, it answers its first button at once. For a tip or a warning the user knows by heart; never for one about losing work.", part: "Dialogs", w: 400, h: 170, code: "discard msgBox(tipOpen, \"Retro Paint\", \"Hold Shift while you draw for straight lines.\", [\"OK\"], miInfo, tipNoMore)", decls: "var tipOpen = true\nvar tipNoMore = false", imports: @[])
  widgetBox.add Example(name: "savechanges", title: "saveChangesBox, closeGuard", about: "The question before work is lost: Yes, No and Cancel in Classic; Save, Don't Save and Cancel with what is at stake under it in the newer looks. `closeGuard(dirty, name, save)` once a frame does it all: the window closed with changes asks first, Save calls `save` (closing when it saved), Don't Save closes, Cancel stays.", part: "Dialogs", w: 420, h: 170, code: "discard saveChangesBox(saveAskOpen, \"Report.txt\")", decls: "var saveAskOpen = true", imports: @[])
  widgetBox.add Example(name: "propertysheet", title: "propertySheet", about: "The properties of something in pages of tabs, OK, Cancel and Apply under them, as the guide has it: title it \"Name Properties\"; draw the page of `page` with controls bound to copies of the values and set `changed` when one changes. `saOk` and `saApply`: put the copies in the real thing; `saCancel`: make them again from it. Apply is grayed until something changed; switching pages takes nothing; closed with changes not applied, it asks whether to apply them.", part: "Dialogs", w: 420, h: 230, code: "discard propertySheet(sheetOpen, \"Report Properties\", sheetPage, [\"General\", \"Summary\"], 380, sheetChanged):\n  case sheetPage\n  of 0:\n    form 0:\n      field \"&Title:\":\n        if edit(reportTitle): sheetChanged = true\n      field \"\":\n        if checkbox(\"&Read-only\", reportReadOnly): sheetChanged = true\n  else: label \"Pages: 12\"", decls: "var sheetOpen = true\nvar sheetPage = 0\nvar sheetChanged = false\nvar reportTitle = \"Annual Report\"\nvar reportReadOnly = false", imports: @[])
  widgetBox.add Example(name: "inputbox", title: "inputBox", about: "A question with a text box: true once, when OK is clicked.", part: "Dialogs", w: 400, h: 160, code: "discard inputBox(inputOpen, \"Save as\", \"&File name:\", inputText)", decls: "var inputOpen = true\nvar inputText = \"Untitled\"", imports: @[])
  widgetBox.add Example(name: "dialog", title: "dialog", about: "A dialog of your own: any controls in its body. Esc closes it. Something a control in it opens over it -- a page of choices, a dialog of its own -- is drawn as the dialog ends with `afterDialog(proc () = ...)`, so it lies over the dialog and not under the rest of its content (a settings row's page of choices does it by itself).", part: "Dialogs", w: 400, h: 180, code: "dialog(dlgOpen, \"Page setup\", 300):\n  form 0:\n    field \"&Copies:\": spin(dlgCopies, 1, 99)\n    field \"\": checkbox(\"&Collate\", collate)\n  row:\n    spring()\n    if button(\"OK\", isDefault = true): dlgOpen = false\n    if button(\"Cancel\"): dlgOpen = false", decls: "var dlgOpen = true\nvar dlgCopies = 2\nvar collate = true", imports: @[])
  widgetBox.add Example(name: "progressbox", title: "progressBox", about: "A modal box with a progress bar while work goes on: true once when the user cancels.", part: "Dialogs", w: 420, h: 170, code: "if progressBox(copying, \"Copying\", \"Copying 12 files to Backup...\", 0.45,\n               detail = \"Budget 2026.csv\"):\n  discard", decls: "var copying = true", imports: @[])
  widgetBox.add Example(name: "wizard", title: "wizard, stepDone", about: "A dialog of steps with Back, Next and Finish. `stepDone(false)` keeps Next disabled until the step is filled in.", part: "Dialogs", w: 700, h: 260, code: "discard wizard(wizOpen, \"New company\", wizStep, [\"Name\", \"Address\", \"Bank\", \"Done\"], 480):\n  label \"&Street:\"\n  edit street", decls: "var wizOpen = true\nvar wizStep = 1\nvar street = \"Al Khuwair Street\"", imports: @[])
  widgetBox.add Example(name: "aboutbox", title: "aboutBox", about: "The About dialog: a banner in the blue of a 1994 Setup screen with the icon, name and version; pages About, What's New and Credits; Copy Info for a report of a fault. With touch sizes in Glass and Gloss it is a phone's page (on Android and iOS the whole screen, Close on its bar): the icon large over the name and the version, then groups -- the version, who made it, the website and the e-mail to tap, what it is, What's New, Credits, This Device -- and Copy Info.", part: "Dialogs", w: 500, h: 400, code: "aboutBox(aboutOpen, \"Ledger\", \"2.0\", [\"(c) 2026 Foxoman. Small business accounts.\"],\n         glyph = pxSheet, tagline = \"Small business accounts\",\n         whatsNew = [\"Invoices in PDF\", \"Bank files read\"], credits = [RetroFontCredit])", decls: "var aboutOpen = true", imports: @[])
  widgetBox.add Example(name: "splashbox", title: "splashBox", about: "The box a program shows while it starts, as the About box looks, with a progress bar of blocks.", part: "Dialogs", w: 560, h: 380, code: "splashBox(\"Ledger\", \"2.0\", \"Small business accounts\", glyph = pxSheet, progress = 0.4,\n          note = \"Reading the accounts...\")", decls: "", imports: @[])
  widgetBox.add Example(name: "problembox", title: "problemBox, reportProblem", about: "Report a Problem: the fault log (or your text) for the user to add what they were doing, then Copy or Send by Email. `problemBox` every frame also opens it by itself after a run that ended in a fault.", part: "Dialogs", w: 520, h: 360, code: "if button(\"&Report a Problem...\"):\n  reportProblem(\"The total was wrong after the bank file was read.\")\nproblemBox(\"Ledger\", \"2.0\")", decls: "", imports: @[])
  widgetBox.add Example(name: "stoppedscreen", title: "stoppedScreen, stoppedFrame, stoppedPending, startFresh, showStoppedScreen", about: "What a run that ended in a crash wrote down -- an error nothing caught, a fault of the native code, Java's on Android -- shown when the app starts again, before any of its own code runs (`app` does it; an app with its own frame loop calls `stoppedFrame` first in each frame, and asks `stoppedPending` before bringing back what was open): Copy, Send by Email, Start. `startFresh` is true when the user chose to start without what was open the last time.", part: "Dialogs", w: 520, h: 360, code: "discard stoppedScreen()", decls: "const report = \"--- the app stopped\\nSIGSEGV: memory that is not the program's (signal 11) at address 0x0\\n\" &\n               \"  #00 0x7a1c2e4b10 libmain.so+0x14fb10\\n  #01 0x7a1c2e3f2c libmain.so+0x14ef2c\\n\"\nshowStoppedScreen(report)", imports: @[])
  widgetBox.add Example(name: "filedialog", title: "fileDialog (3.1)", about: "The Windows 3.1 Open and Save As dialog: the file name with its list, the folders, the drives and the file types. True once, with `path` set.", part: "Dialogs", w: 520, h: 380, code: "if fileDialog(openOld, oldPath, fmOpen, [\"Text files (*.txt)\", \"All Files (*.*)\"]):\n  discard", decls: "var openOld = true\nvar oldPath = getHomeDir() / \"Documents\"", imports: @["std/os"])
  widgetBox.add Example(name: "toolbar", title: "toolbar, toolButton, toolSeparator, toolSpace", about: "A tool bar of small buttons; those that do not fit go into a \"more\" menu. `down` shows a button held in. `toolSeparator()` is a gap between groups, `toolSeparator(line = true)` an etched line in it; `toolSpace(20)` is room of your own, and `toolSpace()` all the room the bar has left -- what follows it is at the bar's right end. Its buttons are one stop of Tab, as in Windows: the arrows go along them, Home and End to the ends, Space or Enter presses the one lit (any run of tool buttons is so: a palette's tools); a window starts at its first box, not at its tool bar. F6 goes to it from the other parts of the window.", part: "App parts", w: 360, h: 70, code: "toolbar:\n  toolButton(pxNew, \"New\")\n  toolButton(pxOpen, \"Open\")\n  toolButton(pxSave, \"Save\")\n  toolSeparator(line = true)\n  toolButton(pxCut, \"Cut\")\n  toolButton(pxCopy, \"Copy\")\n  toolButton(pxPaste, \"Paste\", down = true)\n  toolSpace()\n  toolButton(pxHelp, \"Help\")", decls: "", imports: @["retroui/game"])
  widgetBox.add Example(name: "window", title: "window", about: "A window of the system's own beside the app's: a tool palette, a second view for another monitor, a preview. It is laid out and drawn as the app's window is, with its own menus and dialogs, at the place in the frame the app draws it; its close button sets the `bool` to false, and it closes when it is no longer drawn. X11, Wayland, Windows and macOS open real windows; on phones, in the browser and on a screen without a desktop it is a dialog over the app.", part: "App parts", w: 380, h: 120, code: "if button(\"&Tools...\"): toolsOpen = true\nwindow(toolsOpen, \"Tools\", 240, 160):\n  checkbox(\"&Bold\", bold)", decls: "var toolsOpen = true\nvar bold = false", imports: @[])
  widgetBox.add Example(name: "barbutton", title: "barButton, setToolbarLook", about: "Tool bar buttons with a picture and a label, shown as the bar's look says: icons only, or the text below or beside them (Explorer's \"Text Labels\"). An app can offer it as a setting.", part: "App parts", w: 380, h: 80, code: "setToolbarLook(blTextBelow)\ntoolbar:\n  if barButton(pxBack, \"Back\"): discard\n  if barButton(pxForward, \"Forward\"): discard\n  toolSeparator()\n  if barButton(pxCopy, \"Copy\", tip = \"Copy (Ctrl+C)\"): discard\n  if barButton(pxDelete, \"Delete\"): discard", decls: "", imports: @[])
  widgetBox.add Example(name: "customizetoolbar", title: "customizeToolbar", about: "The Customize Toolbar dialog of Windows 95: the buttons the bar can have, the ones it has, their order, and how labels show. The app keeps the bar as a list of keys (`toolKeys`, `toolKeysText`).", part: "App parts", w: 620, h: 420, code: "if customizeToolbar(customizing, barKeys, toolChoices, [\"new\", \"open\", \"-\", \"print\"], barLook):\n  discard", decls: "var customizing = true\nvar barKeys = @[\"new\", \"open\", \"-\", \"print\"]\nvar barLook = blTextBelow\nlet toolChoices = [ToolChoice(key: \"new\", label: \"New\", glyph: pxNew),\n                   ToolChoice(key: \"open\", label: \"Open\", glyph: pxOpen),\n                   ToolChoice(key: \"save\", label: \"Save\", glyph: pxSave),\n                   ToolChoice(key: \"print\", label: \"Print\", glyph: pxPrint),\n                   ToolChoice(key: \"mail\", label: \"Mail\", glyph: pxMail)]", imports: @[])
  widgetBox.add Example(name: "mdi", title: "mdiArea, mdiWindow, mdiWindowMenu", about: "Windows in the window, as in Program Manager: the 3.1 frame, moved by their title bars, sized by their edges, minimized to icons, maximized, Ctrl+F6 to the next. Keep each `MdiWindow` in a global. `mdiWindowMenu` fills a Window menu: Cascade, Tile and the windows.", part: "App parts", w: 380, h: 240, code: "mdiArea(-1):\n  mdiWindow(mdi1):\n    label \"Cash   5,000\"\n    label \"Bank  10,000\"\n  mdiWindow(mdi2):\n    label \"Invoice 42\"\n  mdiWindow(mdi3):\n    label \"Notes\"", decls: "var mdi1 = MdiWindow(title: \"Accounts\", r: rect(8, 8, 200, 110), open: true)\nvar mdi2 = MdiWindow(title: \"Invoices\", r: rect(120, 50, 200, 110), open: true)\nvar mdi3 = MdiWindow(title: \"Notes\", open: true, minimized: true)", imports: @[])
  widgetBox.add Example(name: "dock", title: "dockPanels: docked panels", about: "Panels as today's Photoshop docks them, drawn as 1994 drew its palettes: columns of tabbed groups down the right of an `mdiArea`, a column folded to icons, panels dragged between groups or out into floating palettes. The `Dock` keeps where they are (`toJson`, `loadDock`).", part: "App parts", w: 620, h: 300, code: "mdiArea(-1, \"work\"):\n  mdiWindow(docWin):\n    label \"The document\"\n  discard dockPanels(docDock, \"work\", proc (key: string) =\n    case key\n    of \"props\":\n      label \"Opacity:\"\n      slider(dockOpacity, 0, 100)\n    of \"layers\":\n      for i, n in [\"Text\", \"Shapes\", \"Background\"]:\n        checkbox(n, layerOn[i])\n    else: label(\"The \" & key & \" panel\"))", decls: "let i = findNode(accessLast, \"Save\", {arButton})    # -1: none\nvar docDock = block:\n  var dk = newDock()\n  discard dk.addColumn()\n  discard dk.addGroup(0, [dockPanel(\"props\", \"Properties\", nfSliders),\n                          dockPanel(\"info\", \"Info\", nfInfo)], share = 45)\n  discard dk.addGroup(0, [dockPanel(\"layers\", \"Layers\", nfImageMultiple)], share = 55)\n  discard dk.addColumn(iconic = true)\n  discard dk.addGroup(1, [dockPanel(\"history\", \"History\", nfHistory),\n                          dockPanel(\"swatches\", \"Swatches\", nfPalette)])\n  dk\nvar docWin = MdiWindow(title: \"Untitled-1\", r: rect(10, 10, 220, 150), open: true)\nvar dockOpacity = 80\nvar layerOn = [true, true, false]", imports: @["retroui/system"])
  widgetBox.add Example(name: "palettetabs", title: "paletteTabs", about: "The tabs of a palette that holds several (Layers, Channels, Paths): the one shown joined to the palette, the others behind it, and the arrow of the palette's menu.", part: "App parts", w: 320, h: 70, code: "discard paletteTabs([\"Layers\", \"Channels\", \"Paths\"], palTab)", decls: "var palTab = 0", imports: @[])
  widgetBox.add Example(name: "keymap", title: "keymapEditor, keymapPressed", about: "Shortcuts the user picks: a `Keymap` holds the app's defaults and the user's changes; `keymapEditor` lets them change them; `keymapPressed` says which command's keys were pressed.", part: "App parts", w: 380, h: 230, code: "keymapEditor(keys, [\"New\", \"Open\", \"Save\", \"Save As\", \"Print\"], height = 120)\ncase keymapPressed(keys)\nof \"Save\": discard\nelse: discard", decls: "var keys = Keymap(defaults: @[(\"Ctrl+N\", \"New\"), (\"Ctrl+O\", \"Open\"), (\"Ctrl+S\", \"Save\"),\n                              (\"Ctrl+P\", \"Print\")])", imports: @[])
  widgetBox.add Example(name: "settings", title: "settingToggle, settingChoice, settingSlider, settingCombo, settingButtons, settingLink", about: "The rows of a settings page, as a phone's or the 3.1 Control Panel's: a title, a line under it and its control at the right.", part: "App parts", w: 420, h: 260, code: "settingToggle(\"Notifications\", setOn, \"For new messages\")\ndiscard settingChoice(\"Sync\", [\"Hourly\", \"Daily\", \"Never\"], setChoice)\ndiscard settingSlider(\"Brightness\", setLevel, 0, 100, suffix = \"%\")\ndiscard settingCombo(\"Color scheme\", [\"Classic\", \"Ocean\", \"Desert\"], setCombo)\ndiscard settingButtons(\"Cache\", [\"Clear\"], \"12 MB\")", decls: "var setOn = true\nvar setChoice = 1\nvar setLevel = 60\nvar setCombo = 0", imports: @[])
  widgetBox.add Example(name: "settingsgroup", title: "Settings rows in a tableGroup", about: "The same rows in a `tableGroup`, as a phone's settings are: a switch's row, a choice's row with the chosen one at its end and a chevron -- a tap shows the choices on a page of their own (a dialog where dialogs are windows), a check by the chosen one --, a row that leads somewhere; the details gray under the titles. `appearanceSettings` puts its rows in groups by itself with touch sizes in Glass and Gloss, the sizes with - and +.", part: "App parts", w: 360, h: 230, code: "tableGroup(\"New Mail\", \"Kept as they are changed.\"):\n  settingToggle(\"Notifications\", mailOn, \"For new messages\")\n  discard settingCombo(\"Check every\", [\"1 minute\", \"5 minutes\", \"15 minutes\"], checkEvery)\n  discard settingLink(\"Signature\", \"Sent from my phone\")", decls: "var mailOn = true\nvar checkEvery = 1", imports: @[])
  widgetBox.add Example(name: "animated", title: "animated", about: "A number that glides to where it is asked to be: when `target` changes, the value goes from where it was to it in `ms` (fast, then slowing), a frame at a time -- a panel sliding in, a bar growing, a glow fading; `start` makes it glide from there the first time (a total counting up as its page opens). At once when the user asked for less movement. Each call is its own value, by where it is in the code (`key` for one in a loop). `easedSince(start, ms, delay)` is a timeline of a page's own: things that follow one another, each with its delay.", part: "App parts", w: 320, h: 60, code: "if button(if barOn: \"&Narrow\" else: \"&Widen\"): barOn = not barOn\nlet r = place(0, 14)\nfill(rect(r.x, r.y, int(r.w.float * animated(if barOn: 0.8 else: 0.2, 300)), r.h), ui.theme.select)", decls: "var barOn = true", imports: @[])
  widgetBox.add Example(name: "motion", title: "sprung, presence, glided, dragSnap, staggered, fixedSteps", about: "Movement as a thing moves (`retroui/motion`). `sprung` reaches its target as a spring does: sent somewhere else half way, it turns with the speed it has (`springSmooth`, `springSnappy`, `springBouncy`). `presence` is a box that comes in and goes out -- still drawn while it goes. `glided` draws a box the layout moved gliding there from where it was (a scroll moves it at once). `dragSnap` follows the pointer and, let go, springs with its throw to the nearest point. `staggered` brings a list's rows in one after another; `fixedSteps` counts a simulation's steps whatever the frame rate. Each keeps its state by where it is in the code (`key` in a loop); frames come only while something moves, and with less movement asked each is at its end at once. The gallery's Forms & Code > Motion page has them all.", part: "App parts", w: 360, h: 150, code: "let x = sprung(if noteOn: 200.0 else: 0.0, springBouncy)\nlet lane = place(0, 24)\nfill(rect(lane.x + int(x), lane.y, 40, 24), ui.theme.select)\nlet p = presence(noteOn)\nif p.present: label(\"Saved\", color = ui.theme.text)\nfor name in apps:\n  let r = glided(place(0, 20), key = name)\n  fill(r, ui.theme.face2)\n  text(r.x + 4, r.y + 3, name, ui.theme.text)", decls: "var name = \"World\"\nvar noteOn = true\nvar apps = @[\"Mail\", \"Files\", \"Atelier\"]", imports: @["retroui/motion"])
  widgetBox.add Example(name: "easedto", title: "easedTo, movingAt", about: "A value that goes to its target in `ms` along a `Curve` (`cvCubic`, `cvBack`, `cvBounce`...), from where it is when the target changes: frames are asked for only while it moves, and with less movement asked (`reducedMotion`) it is there at once. `easedToAt` takes an id of your own -- the same id from anywhere is the same value; `movingAt(id)` says whether a value (`easedToAt`, `sprungAt` or `animatedAt`) is still on its way: draw again what moves with it, keep what does not.", part: "App parts", w: 320, h: 60, code: "if button(if easedOpen: \"&Close\" else: \"&Open\"): easedOpen = not easedOpen\nlet w = easedTo(if easedOpen: 1.0 else: 0.15, 400, cvBack)\nlet r = place(0, 14)\nfill(rect(r.x, r.y, int(float(r.w) * clamp(w, 0.0, 1.2)), r.h), ui.theme.select)", decls: "var easedOpen = true", imports: @[])
  widgetBox.add Example(name: "appearance", title: "appearanceSettings", about: "The look of every app in a few rows: the color scheme, the size of everything, the size of the text -- the system's to begin with, marked so, A- and A+ smaller and larger from there, A back to it --, controls for a mouse or fingers, the window's frame, the title bars' buttons and the font. `app`'s `look` keeps the user's choice by itself (the text's as a step from the system's, followed as the system's changes).", part: "App parts", w: 460, h: 610, code: "appearanceSettings()", decls: "", imports: @[])
  widgetBox.add Example(name: "avatar", title: "avatar, factList", about: "A person's initials in a colored circle (true when clicked), and facts as name and value lines.", part: "App parts", w: 360, h: 100, code: "row:\n  avatar(\"Sultan Al-Said\")\n  avatar(\"Maryam Ali\")\n  col:\n    factList({\"Orders\": \"10\", \"Best month\": \"May\"})", decls: "", imports: @[])
  widgetBox.add Example(name: "bottomnav", title: "bottomNav, fab", about: "The parts of a phone app: the navigation bar at the bottom and the round floating button. `bottomNav(..., transition = ptSlide)` with `navPages(page): body` (0.99.32) draws the page going and the page coming together as the place changes, slid or faded.", part: "App parts", w: 360, h: 160, code: "label \"Content\"\ndiscard bottomNav([(pxHome, \"Home\"), (pxSearch, \"Search\"), (pxUser, \"Me\")], nav)\ndiscard fab(nfPlus, \"New\")", decls: "var nav = 0", imports: @[])
  widgetBox.add Example(name: "bottomnavbadges", title: "bottomNav with badges and a search place", about: "`bottomNav(items, sel, badges, search)`: a number in a red capsule on the places that have news (numbers only), and the search place -- with the glass effect -- a round button of its own at the bar's end. `tabBarMinimizes`: the floating bar shrinks to the chosen place while the page scrolls down.", part: "App parts", w: 380, h: 120, code: "bottomNav([(nfHome, \"Home\"), (nfEnvelope, \"Mail\"), (nfCog, \"Settings\"), (nfSearch, \"Search\")], navPlace,\n          [\"\", \"3\", \"\", \"\"], search = 3)\nlabel \"Inbox\"", decls: "var navPlace = 0", imports: @[])
  widgetBox.add Example(name: "captionbar", title: "captionBar", about: "The window's 3.1 title bar where the app draws it: on phones and tablets, and on desktops with the 3.1 frame. `app` calls it every frame, so an app has nothing to do. See [The window's frame](#the-windows-frame).", part: "App parts", w: 360, h: 60, code: "captionBar()", decls: "", imports: @[])
  widgetBox.add Example(name: "phonepage", title: "A phone's page: navBar, searchBar, tableGroup, bottomNav", about: "The phone controls together, as an app's page is made of them: `bottomNav` first -- the places at the window's foot --, then `navBar` (here with the side menu's button, `menu = true`, and Edit), `searchBar`, and `tableGroup`s of `tableRow`s (an icon on its tile, a count, a chevron: it leads to a page) and a `tableSwitch`. On a tablet the rows go down the left and the page chosen beside them (`tableRow(selected = true)`). Gloss in Dusk shows a scheme that is not Gloss's own coloring its bars and tab bar.", part: "Phone controls", w: 360, h: 560, code: "discard bottomNav([(nfInbox, \"Mail\"), (nfSearch, \"Search\"), (nfCog, \"Settings\")], pageTab)\ncase navBar(\"Mailboxes\", menu = true, action = \"Edit\")\nof npBack: discard            # (the side menu's button: open it)\nof npAction: discard          # (Edit)\nof npNone: discard\nsearchBar(pageFind, \"Search mail\")\ntableGroup(\"Inboxes\"):\n  if tableRow(\"All Inboxes\", \"\", taChevron, glyph = nfInbox, tint = color(38, 110, 220), count = \"3\").clicked:\n    discard                   # (its page)\n  discard tableRow(\"Flagged\", \"\", taChevron, glyph = nfFlag, tint = color(236, 136, 24))\ntableGroup(\"Settings\", \"Kept as they are changed.\"):\n  tableSwitch(\"New Mail Alerts\", pageAlerts, glyph = nfBell, tint = color(220, 60, 50))\n  discard tableRow(\"Signature\", \"Sent from my phone\", taChevron)", decls: "var pageFind = \"\"\nvar pageTab = 0\nvar pageAlerts = true", imports: @[])
  widgetBox.add Example(name: "navbar", title: "navBar", about: "A phone's navigation bar: the page's title in the middle, Back before it, a button after it. Alt+Left is Back too. In Gloss the glossy blue-gray bar with bordered buttons; in Glass the buttons are their labels in the highlight. With Glass's modern glass effect the bar, a `searchBar` under it and the status bar are one band of glass over the content: a plain panel or a `pageView` right under it runs on up under it, and what scrolls up there shows through it blurred (`glassBandAbove`, `glassBandFace`); its buttons are glass, and what is under it takes no tap there.", part: "Phone controls", w: 420, h: 50, code: "case navBar(\"Order 1042\", back = \"Orders\", action = \"Edit\")\nof npBack: discard            # (back a page)\nof npAction: discard          # (edit it)\nof npNone: discard", decls: "", imports: @[])
  widgetBox.add Example(name: "wheelpicker", title: "wheelPicker", about: "A phone's picker wheel: the items round a drum, the one chosen in the band across its middle. Drag it -- let go fast and it spins on, slowing, and stops on a row --, click a row, turn the mouse wheel; Up and Down, Page Up and Down, Home and End, a letter. A long list (years, numbers) is made as it shows: `wheelPicker(count, proc (i: int): string = ..., sel)`.", part: "Phone controls", w: 200, h: 150, code: "wheelPicker([\"Small\", \"Medium\", \"Large\", \"Family\", \"Party\"], portion, label = \"Size\")", decls: "var portion = 1", imports: @[])
  widgetBox.add Example(name: "datewheels", title: "dateWheels, timeWheels", about: "A day and a time as a phone picks them: wheels side by side -- the day, the month and the year in the order `dateStyle` writes them (a day the month has not becomes its last); the hour and the minute (by a step; 1 to 12 and AM/PM with `hours12`).", part: "Phone controls", w: 600, h: 150, code: "row:\n  dateWheels(trip)\n  timeWheels(tripHour, tripMinute, minuteStep = 5)", decls: "var trip = date(2026, 11, 25)\nvar tripHour = 9\nvar tripMinute = 30", imports: @[])
  widgetBox.add Example(name: "quantity", title: "quantity", about: "A number between a - and a +, as a phone's stepper: how many in a basket, a text's size. Held, a button goes on; the arrow keys, + and -, Page Up and Down, Home and End; the wheel over it.", part: "Phone controls", w: 220, h: 50, code: "row:\n  label \"Cups:\"\n  quantity(basket, 1, 12, label = \"Cups\")", decls: "var basket = 3", imports: @[])
  widgetBox.add Example(name: "pagedots", title: "pageDots", about: "A phone's page dots: one a page, the one shown filled. Click a dot, or either side of them for the page before or after; Left and Right, Home and End.", part: "Phone controls", w: 220, h: 40, code: "pageDots(shownPage, 5)", decls: "var shownPage = 1", imports: @[])
  widgetBox.add Example(name: "cardshelf", title: "cardShelf", about: "A shelf of cards in a row the finger slides sideways, as phone apps show your playlists or what you played lately: a square picture with rounded corners each (or a glyph on a tint), its title and a gray line under it. Returns the one tapped; the wheel slides it too.", part: "Phone controls", w: 420, h: 210, code: "let tapped = cardShelf(shelf, \"playlists\")\nif tapped >= 0: discard          # (open shelf[tapped])", decls: "var shelf: seq[ShelfCard] = @[(\"Morning Mix\", \"Playlist\", Bitmap(nil), nfMusic),\n                              (\"Oud\", \"Playlist\", Bitmap(nil), nfHeart),\n                              (\"Focus\", \"Playlist\", Bitmap(nil), nfBook),\n                              (\"Sohar Nights\", \"Playlist\", Bitmap(nil), nfMoon)]", imports: @[])
  widgetBox.add Example(name: "pullrefresh", title: "pullRefresh", about: "On a touch screen a page pulled down past its top, and let go, asks for fresh content: true once, a tap felt; while `refreshing` it stays open a little with a spinner turning. Its ends stretch under the finger and spring back, the thin scroll line flashes when it comes up with more than shows, and a hairline shows under its top once its content has gone up under it (`scrollHint`). Call it right after `beginPanel`.", part: "Phone controls", w: 360, h: 160, code: "beginPanel(-1, \"inbox\")\nif pullRefresh(inboxLoading): inboxLoading = true      # (fetch the mail; false when it came)\nfor m in [\"Al Noor Trading\", \"Sohar Port\", \"Nizwa Dates\"]: label m\nendPanel()", decls: "var inboxLoading = true          # (the mail being fetched: the spinner in the room it opened)", imports: @[])
  widgetBox.add Example(name: "swiperow", title: "swipeRow", about: "A list's row with actions behind it: swiped left (or dragged with the mouse) it slides aside and shows them; a tap on one picks it. Left, Right and Enter with the keys; a right click opens them as a menu. One row's actions show at a time. In an `editTableGroup` being edited it is edited as `tableRow`'s are: its minus, its Delete (`deleted`), its grip.", part: "Phone controls", w: 360, h: 130, code: "for i in countdown(inbox.high, 0):\n  let hit = swipeRow(inbox[i], [\"Archive\", \"Delete\"], detail = \"Invoice 104\" & $i,\n                     glyph = nfEnvelope, key = inbox[i])\n  if hit.action == 1: inbox.delete(i)", decls: "let i = findNode(accessLast, \"Save\", {arButton})    # -1: none\nvar inbox = @[\"Al Noor Trading\", \"Sohar Port\"]", imports: @[])
  widgetBox.add Example(name: "actionsheet", title: "actionSheet", about: "A phone's action sheet: what can be done to something, a button each -- the destructive one in red --, Cancel apart. On a phone it comes up from the bottom, elsewhere in the middle of the window; what is behind it dims. Esc, the phone's Back or a tap beside it cancel it.", part: "Phone controls", w: 420, h: 280, code: "case actionSheet(shareOpen, \"Order 1042\", [\"Send by mail\", \"Print\", \"Delete order\"], destructive = 2)\nof 0: discard                 # (mail it)\nof 2: discard                 # (delete it)\nelse: discard", decls: "var shareOpen = true", imports: @[])
  widgetBox.add Example(name: "bottomsheet", title: "bottomSheet", about: "A sheet that comes up from the bottom of the window, over the rest, with a handle and a title: filters, options, a short form. Esc, Back, a tap beside it or a drag of its top downward close it.", part: "Phone controls", w: 420, h: 280, code: "# (the page under the sheet, dimmed while it is up)\nlabel(\"Coffee near you\", bold = true)\nlabel \"Al Mouj Roastery -- 0.4 km\"\nlabel \"Bait Al Luban -- 1.2 km\"\nlabel \"Dukkan Coffee -- 2.0 km\"\nbottomSheet(filtersOpen, \"Filters\"):\n  checkbox \"&Paid only\", paidOnly\n  row:\n    label \"Cups:\"\n    quantity(filterCups, 1, 12)\n  if button(\"&Apply\", isDefault = true): filtersOpen = false", decls: "var filtersOpen = true\nvar paidOnly = true\nvar filterCups = 2", imports: @["retroui/game"])
  widgetBox.add Example(name: "popover", title: "popover", about: "A bubble with an arrow to the control it is for, under it or over it as there is room: a few controls, a note. Esc or a click outside it closes it.", part: "Phone controls", w: 320, h: 150, code: "if button(\"Saved\"): infoOpen = true\ninfoAt = ui.lastRect\npopover(infoOpen, infoAt, 220):\n  label \"Saved two minutes ago\"\n  button(\"Copy link\")", decls: "var infoOpen = true\nvar infoAt: Rect", imports: @[])
  widgetBox.add Example(name: "alertbox", title: "alertBox", about: "A phone's alert: a title, a message, its buttons -- two side by side, more one under another. It waits for an answer: Enter presses the last button, Esc and Back its `cancel`; a tap beside it does nothing. Gloss: the dark blue glossy box of its time.", part: "Phone controls", w: 360, h: 220, code: "case alertBox(askOpen, \"Delete this order?\", \"It can't be brought back.\", [\"Cancel\", \"Delete\"], cancel = 0)\nof 1: discard                 # (delete it)\nelse: discard", decls: "var askOpen = true", imports: @[])
  widgetBox.add Example(name: "tablegroup", title: "tableGroup, tableRow, tableSwitch, tableButton", about: "Rows in groups, as a phone's settings: a header over a group and a note under it; a row's icon, title, gray subtitle, a value at its end, a count in a capsule (`count`) and a chevron (it leads to a page), a check mark (the one chosen) or an info button of its own; a switch's row; a button's row (red: destructive). Gloss: white rounded groups, the values in the scheme's hue, the chosen row blue; Glass: rounded cards.", part: "Phone controls", w: 360, h: 370, code: "tableGroup \"\":\n  tableSwitch(\"Airplane Mode\", airplane, glyph = nfBolt)\n  discard tableRow(\"Wi-Fi\", \"Home\", taChevron, glyph = nfWifi)\n  discard tableRow(\"Messages\", \"\", taChevron, glyph = nfEnvelope, count = \"3\")\ntableGroup(\"DNS\", \"Lookups go to the server chosen.\"):\n  discard tableRow(\"Cloudflare\", \"12 ms\", taCheck)\n  discard tableRow(\"AdGuard\", \"\", taInfo, subtitle = \"Blocks ads\")\ntableGroup \"\":\n  discard tableButton(\"Reset Settings\", destructive = true)", decls: "var airplane = false", imports: @[])
  widgetBox.add Example(name: "edittable", title: "editTableGroup, tableMoved", about: "A list an Edit button puts in edit mode: a red minus before each row -- tapped, a Delete button at its end, tapped, the row's `deleted` --, and a grip at its end to drag it to another place (`tableMoved` says from where to where). The bar's Edit becomes Done. Its rows: `tableRow`, `checkRow`, `swipeRow`.", part: "Phone controls", w: 360, h: 230, code: "if navBar(\"Groceries\", action = if editingList: \"Done\" else: \"Edit\") == npAction:\n  editingList = not editingList\neditTableGroup(\"Today\", editingList):\n  var gone = -1\n  for i, it in groceries:\n    if tableRow(it, accessory = taChevron).deleted: gone = i\n  if gone >= 0: groceries.delete(gone)", decls: "let i = findNode(accessLast, \"Save\", {arButton})    # -1: none\nvar groceries = @[\"Milk\", \"Bread\", \"Eggs\"]\nvar editingList = true", imports: @[])
  widgetBox.add Example(name: "scopebar", title: "scopeBar", about: "Under a `searchBar`: where to search, two to four scopes in a segmented control the width of the row.", part: "Phone controls", w: 360, h: 110, code: "searchBar(searchText)\nscopeBar([\"All\", \"Mail\", \"Contacts\"], searchScope)", decls: "var searchText = \"\"\nvar searchScope = 0", imports: @[])
  widgetBox.add Example(name: "modalsheet", title: "modalSheet", about: "A sheet for a task of its own -- a new event, a message --, Cancel and Done on a bar at its top: the whole screen on a phone, sliding up; a sheet in the middle of a tablet's or a desktop's window. A tap beside it doesn't close it; Esc and Back are Cancel, Enter is Done. Returns `shDone` or `shCancel` once, as it closes. `beginModalSheet` names the buttons and grays Done until the form is filled.", part: "Phone controls", w: 420, h: 300, code: "label \"Calendar\"\ndiscard modalSheet(eventOpen, \"New Event\"):\n  edit(eventTitle, hint = \"Title\")", decls: "var eventOpen = true\nvar eventTitle = \"Lunch with Sami\"", imports: @[])
  widgetBox.add Example(name: "largetitle", title: "largeTitle, skeletonRows, skeletonBlock", about: "A page's title in large letters at the top of its content: it scrolls with it, and once it has gone up under the bars the `navBar` of the same title shows its own (until then it leaves it out). Gray placeholders where content is still coming -- `skeletonRows` for a list, `skeletonBlock` for a picture --, a light sweeping over them: the page has its shape at once.", part: "Phone controls", w: 360, h: 260, code: "discard navBar(\"Library\")\nlargeTitle(\"Library\", \"12 albums\")\nskeletonRows(3)", decls: "", imports: @[])
  widgetBox.add Example(name: "liftmenu", title: "liftMenu, growing", about: "A finger held on an item -- or a right click -- lifts it out of the page with its actions in a card under it, the rest dimmed and blurred (`liftMenu`: call it after the item). `growing(key, cardRect)` makes a page grow out of the card that opened it as it first shows.", part: "Phone controls", w: 360, h: 120, code: "let song = place(0, dp(48), fill = true)\nroundRect(song, float(dp(10)), ui.theme.field)\ntext(song.x + dp(14), song.y + (song.h - FontH) div 2, \"Harbour Lights\", ui.theme.text)\ndiscard liftMenu(song, \"song1\", [\"Play Next\", \"Add to Library\", \"Delete\"], destructive = 2)", decls: "", imports: @[])
  widgetBox.add Example(name: "mobilestyle", title: "MobileStyle, withMobileStyle", about: "The phone controls in colors and sizes of the app's own, past the scheme and the look, as `withTheme` does for every control: the bars at the top and the status bar over them, the tab bar, the side menu, a group's face and corners, the lines between its rows, a row's words, its value and its height (`MobileStyle`; a color with alpha 0, a size 0: the look's own). `mobileStyle` for the whole app, `withMobileStyle` for a part of it. Without one, Gloss's bars, tab bar and side menu take the scheme's colors -- iOS 6's steel blue and black in Gloss's own schemes (`glossOwnScheme`) -- and the status bar the top bar's, darker (`statusBarColor`, `glossDarkFace`).", part: "Phone controls", w: 360, h: 200, code: "withMobileStyle(MobileStyle(bar: color(150, 30, 60), group: color(255, 248, 240), rowText: color(60, 20, 30),\n                            rowDetail: color(150, 30, 60), groupCorner: 14)):\n  discard navBar(\"Settings\", back = \"Back\")\n  tableGroup \"\":\n    tableSwitch(\"Wi-Fi\", wifiOn)\n    discard tableRow(\"Bluetooth\", \"On\", taChevron)", decls: "var wifiOn = true", imports: @[])
  widgetBox.add Example(name: "phoneshapes", title: "Shadows, not lines: the phone looks' shapes", about: "In Glass, Gloss and Harmony (0.93) a surface has no line round it: a soft shadow half a design pixel under it and a line of light along its top inside -- a field's a shadow, cut in; on a dark window both softer (`liftedFace`). A control is a capsule, a line's text a third of its height in from its ends (`textInset`), an icon in the middle of the capsule's round end (`capPad`); a card's corners smoothed into its sides (`smoothShape`). The ring round what has the keys is outside it, apart from it -- black on a light window, white on a dark one, the highlight in Harmony and Gloss (`focusHalo`). Check boxes and radio buttons are as big as the letters (`checkSize`), their marks coming in over a short movement; a chosen chip a tint of the accent with a line of it (`readableAccent`). Each is `MobileStyle`'s to change: `corner`, `cardCorner`, `smoothing`, `gap`, `shadow`, `edge`, `focusRing`, `focusGap`, `focusWidth`, `motion` (`motionMs`, `lookGap`); `softRoundRect` draws a soft shadow in one shape, `fadeToTheme` sets a scheme with its colors cross-fading over `themeFade` ms.", part: "Phone controls", w: 360, h: 300, code: "searchBox(shapeFind)\nui.focus = idOf(shapeName, \"edit\")\nedit(shapeName)\ncheckbox(\"Keep me signed in\", shapeKeep)\ndiscard chips([\"Small\", \"Medium\", \"Large\"], [shapeSize == 0, shapeSize == 1, shapeSize == 2])\nrow([-1, -1]):\n  discard button(\"Cancel\")\n  discard button(\"Save\", isDefault = true)", decls: "var shapeName = \"Sultan\"\nvar shapeFind = \"\"\nvar shapeKeep = true\nvar shapeSize = 1", imports: @[])
  widgetBox.add Example(name: "inputfield", title: "inputField", about: "A form's field as phones draw it (0.93): its label over it, an icon in its start, a caption under it in quieter words that still read (`quietInk`: 4.5 to 1) -- and what is wrong in the caption's place, the box ringed in red. The label and the caption start where the icon does, a little room between them and the box (`lookGap`). `password`: dots, and an eye at its end to show what is typed. True when the text changed.", part: "Phone controls", w: 360, h: 230, code: "inputField(\"Email\", formMail, caption = \"We never share it\", icon = nfEnvelope,\n           error = (if '.' notin formMail: \"Add the part after the @\" else: \"\"))\ninputField(\"Password\", formPass, caption = \"8 letters or more\", icon = nfLock, password = true)", decls: "var formMail = \"sultan@\"\nvar formPass = \"secret\"", imports: @["retroui/system"])
  widgetBox.add Example(name: "codeinput", title: "codeInput", about: "A one-time code's boxes (0.93): each character typed fills the next box, Backspace empties the last, a code pasted (Ctrl+V) fills them all; `numeric` takes digits only and asks a phone for its keyboard of digits. One stop for Tab; true when the code changed -- whole when it is `digits` long.", part: "Phone controls", w: 360, h: 90, code: "codeInput(otp, 6)", decls: "var otp = \"472\"", imports: @[])
  widgetBox.add Example(name: "dropzone", title: "dropZone", about: "A place to drop files (0.93): a box of dashes, an arrow going up in it, what to drop and a hint. A drag of the app's own over it (`startDrag` of its `kind`) turns it solid and says \"Release to drop\"; the files let go on it -- from the system's file manager too -- come back in `files`; clicked or tapped, `browse` (show `openFileDialog`). `dashedRoundFrame` is its outline, for a place of your own; `dropHighlight` lights a place a drag is over, `dropLine` shows where a row or a card will go between two others.", part: "Phone controls", w: 360, h: 170, code: "let dz = dropZone(hint = \"PNG, JPG or PDF, up to 20 MB\")\nif dz.browse: discard", decls: "discard", imports: @["retroui/game"])
  widgetBox.add Example(name: "formchecks", title: "A form's checks: checkFields", about: "What is wrong with a field, said where it is (0.94). `inputField(check = ...)` says it for what is typed -- not while the first characters go in, but once the box is left, then at every change, gone as soon as it is right; `required = true` puts a star by the label and says \"Required\" when it is left empty. A screen reader hears each message as it comes. `checkFields()` -- the form's Save pressed -- shows every box's message at once, the boxes not visited yet too, what was typed kept as it is. Save is never grayed: pressed, it says what is wrong.", part: "Phone controls", w: 360, h: 250, code: "inputField(\"Name\", chkName, icon = nfUser, required = true)\ninputField(\"Phone\", chkPhone, caption = \"8 digits\", icon = nfPhone,\n           check = proc (s: string): string = (if s.len != 8: \"8 digits, please\" else: \"\"))\nif button(\"Save\", isDefault = true): checkFields()\ncheckFields()                # (the picture: as after Save)", decls: "var chkName = \"\"\nvar chkPhone = \"968\"", imports: @["retroui/picture"])
  widgetBox.add Example(name: "feel", title: "A press, shadows in layers, digits as wide: the newer looks' feel", about: "What makes a control of your own feel as the kit's do in Glass, Gloss and Harmony (0.94; Gloss's press and rim light 0.95). Its shadows in layers, close and crisp then wider and fainter, drawn before it: `elevation(r, radius, elControl | elCard | elFloat)` -- stronger on a dark window; Glass's and Gloss's cards catch the pointer's light (`rimLight`): a faint glow under it, the rim lit there and fading along it. Pressed, it is drawn 96% of its size (`pressShape`) and a soft light comes where the press did, a wave of it out to its edge on letting go (`pressLight`). Its movements timed by what they are (`motionFor`: `mkPress` 140 ms, `mkState` 200, `mkPopover` 260, `mkPage` 450; what goes leaves in two thirds of the time), so `MobileStyle.motion` scales them with the kit's -- none with less movement asked. A pill inside a rounded box has the box's corners less the room round it (`pillRadius`); a number that changes as it is looked at keeps its digits as wide as each other (`drawTabular`, `tabularWidth`); a picture has a faint line just inside it, so a pale one doesn't run into the page (`pictureEdge`). None of it in the 3.1 look.", part: "Phone controls", w: 360, h: 250, code: "let card = place(0, dp(64), fill = true)\nelevation(card, 18, elCard)\nroundRect(card, 18, ui.theme.field, smoothCorners)\ntext(card.x + dp(16), card.y + dp(12), \"Mornings\", ui.theme.fieldText, true)\ndrawTabular(card.x + dp(16), card.y + dp(12) + FontH + dp(4), \"1,280 steps\", quietInk(ui.theme.field))\nlet pic = rect(card.x + card.w - dp(56), card.y + dp(8), dp(48), dp(48))\nroundRectShaded(pic, 10, color(214, 232, 250), color(252, 252, 255))   # (a pale sky)\npictureEdge(pic, 10)\nprogress(0.42)\nquantity(feelCount, 0, 99)", decls: "var feelCount = 12", imports: @[])
  widgetBox.add Example(name: "readable", title: "Words that read: secondaryText, goodInk, More contrast", about: "Secondary words -- a detail under a title, a date, a count, a hint -- in `secondaryText()`: the text's color moved toward the window only as far as 4.5 to 1 allows, on the window and the fields, in every scheme (0.95); `Theme.gray` is for what can't be used now. Green words in `goodInk()`, readable on the scheme's fields. Small words in `style(size = smallText(0.75))`: never under 10 points on a desktop, 11 with a finger. `moreContrast` -- More contrast in Appearance, and what a Mac's Increase Contrast and iOS's Darker Colors give -- keeps the look and firms it: secondary words at 7 to 1, the edges round fields and cards stronger.", part: "Phone controls", w: 360, h: 200, code: "label(\"Invoice 1042\", bold = true)\nlabel(\"Due 12 December -- 3 items\", color = secondaryText())\nlabel(\"Paid\", color = goodInk(), bold = true)\nedit(rdHint, hint = \"Search the invoices\")\ntext(ui.lastRect.x, ui.lastRect.y + ui.lastRect.h + dp(6), \"Updated a minute ago\", secondaryText(),\n     style(size = smallText(0.75)))", decls: "var rdHint = \"\"", imports: @[])
  widgetBox.add Example(name: "searchbar", title: "searchBar", about: "A phone's search bar the width of the window: the search box on its bar, and while it has the keys or text, Cancel beside it (it empties it and lets the keyboard go).", part: "Phone controls", w: 360, h: 60, code: "searchBar(findText, \"Search servers\")", decls: "var findText = \"\"", imports: @[])
  widgetBox.add Example(name: "actionbar", title: "actionBar", about: "The bar of a phone screen's actions along the bottom of the window, called before the content: a glyph and a label each, Back at its start; -2 is Back. `signature`: the screen's main action. Gloss: the steel-blue tool bar.", part: "Phone controls", w: 360, h: 110, code: "case actionBar([(nfPlus, \"New\"), (nfShare, \"Share\"), (nfTrash, \"Delete\")], back = \"Back\", signature = 1)\nof -2: discard                # (back)\nof 1: discard                 # (share)\nelse: discard\nlabel \"The page's content\"", decls: "discard", imports: @["retroui/system"])
  widgetBox.add Example(name: "roundbutton", title: "roundButton", about: "A small round button with a sign on it, as a phone's lists have them: a green plus to add, a red minus to take away (an editing list's rows), a blue chevron for more about one, an \"i\". Gloss: shining discs with a white ring round them.", part: "Phone controls", w: 260, h: 50, code: "row:\n  if roundButton(rkRemove, \"Remove the row\"): discard\n  if roundButton(rkAdd, \"Add a row\"): discard\n  if roundButton(rkDetail, \"More about it\"): discard\n  if roundButton(rkInfo, \"About\"): discard", decls: "discard", imports: @[])
  widgetBox.add Example(name: "indexbar", title: "indexBar", about: "The letters down the side of a long list: touch one, or drag along them, and it returns the one under the finger while it is down, for the list to go to. Too many for its height, every other one shows.", part: "Phone controls", w: 200, h: 300, code: "var letters: seq[string]\nfor c in 'A' .. 'Z': letters.add $c\nrow([-1, 0]):\n  col:\n    for n in contacts: label n\n  let at = indexBar(letters, h = 260)\n  if at >= 0: discard         # (the list goes to the first name with letters[at])", decls: "var name = \"World\"\nvar contacts = @[\"Aisha\", \"Badr\", \"Fatma\", \"Hamad\", \"Khalid\", \"Maryam\", \"Salim\", \"Zainab\"]", imports: @[])
  widgetBox.add Example(name: "messagebubble", title: "messageBubble", about: "A message of a conversation in a bubble with a tail: the other's on the left in gray, yours on the right -- `bkMineText`, sent as a text message, green --, a time or \"Delivered\" small under it. Gloss: iOS 6's shining bubbles on the window's blue-gray.", part: "Phone controls", w: 360, h: 120, code: "messageBubble(\"Are we still on for Thursday?\", bkTheirs)\nmessageBubble(\"Yes -- the meeting room at ten.\", bkMine, time = \"Delivered\")\nmessageBubble(\"I'll bring the reports.\", bkMineText)", decls: "discard", imports: @[])
  widgetBox.add Example(name: "clockface", title: "clockFace", about: "A clock with hands -- the hour, the minute, a red second hand --, a city under it. Gloss: a world clock of its time, light by day, black by night (`night`); Classic: 3.1's Clock, dots for the minutes.", part: "Phone controls", w: 300, h: 90, code: "row:\n  clockFace(10, 9, 30, label = \"Muscat\")\n  clockFace(22, 41, 12, night = true, label = \"Tokyo\")", decls: "discard", imports: @[])
  widgetBox.add Example(name: "appicon", title: "appIcon", about: "An app to open, as a phone's home screen shows one: a rounded square with a glyph or a picture on it, its name under it, a red badge at its corner. Put them in a `row` for a grid. Classic: Program Manager's, the name chosen while it has the focus.", part: "Phone controls", w: 400, h: 70, code: "row:\n  if appIcon(nfEnvelope, \"Mail\", tint = color(36, 112, 216), badge = \"3\"): discard\n  if appIcon(nfCalendar, \"Calendar\", tint = color(200, 40, 40)): discard\n  if appIcon(nfMusic, \"Music\", tint = color(240, 120, 20)): discard\n  if appIcon(nfCog, \"Settings\", tint = color(120, 124, 132)): discard", decls: "discard", imports: @[])
  widgetBox.add Example(name: "slidetoconfirm", title: "slideToConfirm", about: "A track with a knob to slide to its end before something happens that should not happen by a stray tap: dragged all the way, true once; let go before, it slides back. Enter or Space confirms with the focus. Gloss: a dark track, a light knob with an arrow, the words lit by a shine crossing them.", part: "Phone controls", w: 360, h: 70, code: "if slideToConfirm(\"slide to pay 12.500 OMR\"): discard", decls: "discard", imports: @[])
  widgetBox.add Example(name: "bigbutton", title: "bigButton", about: "A button as wide as the row and tall for a thumb, for the one thing a screen is for -- Start and Stop, Call, End, Pay -- gray, green, red or blue (`BigTone`). Gloss: its color lit as glass in a dark frame.", part: "Phone controls", w: 360, h: 130, code: "row([-1, -1]):\n  if bigButton(\"Start\", btGreen): discard\n  if bigButton(\"Stop\", btRed): discard\nif bigButton(\"Lap\"): discard", decls: "discard", imports: @[])
  widgetBox.add Example(name: "texture", title: "texture", about: "A surface drawn in code, in every look: linen, lined paper, felt, stitched leather, pinstripes -- a page's background, a notes page, a card table, a cover. `tint` changes its color.", part: "Phone controls", w: 420, h: 140, code: "let r = canvas(0, dp(120))\nlet w = (r.w - 4 * dp(6)) div 5\nfor i, k in [txLinen, txPaper, txFelt, txLeather, txPinstripe]:\n  texture(rect(r.x + i * (w + dp(6)), r.y, w, r.h), k,\n          tint = if k == txPinstripe: color(197, 204, 212) else: Color())", decls: "let i = findNode(accessLast, \"Save\", {arButton})    # -1: none\ndiscard", imports: @[])
  widgetBox.add Example(name: "vslider", title: "vslider", about: "A slider standing up, its highest value at its top: an equalizer's bands, a mixer's channels -- a label under each. Drag the knob or click along it; Up, Down, Page Up, Page Down, Home and End with the focus. Gloss: blue from its foot up to a round knob, as the sliders of then.", part: "Phone controls", w: 360, h: 230, code: "row:\n  for i, name in [\"31\", \"125\", \"500\", \"2k\", \"8k\", \"16k\"]:\n    if vslider(eqDemo[i], -12, 12, h = dp(150), label = name): discard", decls: "var\n  eqDemo = [6, 4, 0, -2, 3, 5]\nlet i = findNode(accessLast, \"Save\", {arButton})    # -1: none\nvar name = \"World\"\ndiscard", imports: @[])
  widgetBox.add Example(name: "ratingstars", title: "ratingStars", about: "A rating of 0 to 5 stars (or as many as asked): a tap on a star gives that many, on the one it has again none, a drag follows the finger; Left and Right, the digits, Home and End with the focus. Gloss: stars in the bars' slate blue, the missing ones dots, as the music player of then rated songs.", part: "Phone controls", w: 300, h: 70, code: "if ratingStars(starsDemo): discard", decls: "var\n  starsDemo = 4\ndiscard", imports: @[])
  widgetBox.add Example(name: "checkrow", title: "checkRow", about: "A to-do's row: a round check at its start -- a tap on it ticks the task or not (`toggled`; Space with the focus) --, the rest of the row its page (`clicked`; Enter). Ticked, its title is gray. A due date at its end (`detailColor` red when it is late), a flag, a chevron.", part: "Phone controls", w: 360, h: 200, code: "tableGroup \"Reminders\":\n  for i in 0 ..< todoDemo.len:\n    discard checkRow(todoDemo[i][0], todoDemo[i][1], detail = todoDemo[i][2], accessory = taChevron,\n                     flagged = i == 1, detailColor = (if i == 2: color(220, 40, 40) else: Color()),\n                     key = \"todo\" & $i)", decls: "let i = findNode(accessLast, \"Save\", {arButton})    # -1: none\nvar\n  todoDemo = @[(\"Call the bank\", true, \"Today 10:00\"), (\"Book the hall\", false, \"Thu\"),\n               (\"Send the training plan\", false, \"Yesterday\")]\ndiscard", imports: @[])
  widgetBox.add Example(name: "editrow", title: "editRow", about: "A list being edited, as a phone's: a red minus at each row's start -- tapped, it turns up and a Delete button comes at the row's end -- and a grip at its end to drag the row up or down (the others make way). It returns what was done (`RowEdit`: `reDelete`, `reMove` with `index` and `to`); the app changes its list. With the focus, Delete deletes and Alt+Up, Alt+Down move.", part: "Phone controls", w: 360, h: 260, code: "tableGroup \"Up Next\":\n  for i, t in editDemo:\n    let e = editRow(t[0], i, detail = t[1])\n    case e.kind\n    of reDelete: editDemo.delete(e.index)\n    of reMove:\n      let x = editDemo[e.index]\n      editDemo.delete(e.index)\n      editDemo.insert(x, e.to)\n    of reNone: discard", decls: "var\n  editDemo = @[(\"Morning Tide\", \"4:12\"), (\"Desert Roads\", \"3:48\"), (\"Old Harbour\", \"5:02\"), (\"Night Market\", \"2:57\")]\nlet i = findNode(accessLast, \"Save\", {arButton})    # -1: none\ndiscard", imports: @[])
  widgetBox.add Example(name: "sidemenu", title: "sideMenu", about: "The app's places in a menu that slides out from the left over the page -- the page dimmed beside it --, as the music apps of 2012 had it: `sideMenuItem`s (an icon, a title, a count, the place shown drawn chosen) under `sideMenuHeader`s. `navBar(title, menu = true)` puts its three lines at the bar's start; Esc, the phone's Back or a tap beside the menu close it. On a tablet the same items sit down the left of the window, always there: `sideMenuItem` outside a `sideMenu`, `sideMenuBack` under them. Gloss: the charcoal menu, its headers in lighter bars.", part: "Phone controls", w: 320, h: 420, code: "let places = [(\"Home\", nfHome), (\"Radio\", nfWifi), (\"Library\", nfList), (\"Settings\", nfCog)]\nif navBar(places[menuPlace][0], menu = true) == npBack: menuShown = true\nlabel(\"Your stations, the top ones, a genre's...\")\nsideMenu(menuShown, 240):\n  sideMenuHeader(\"Listen\")\n  for i in 0 .. 2:\n    if sideMenuItem(places[i][0], places[i][1], if i == 1: \"4\" else: \"\", selected = menuPlace == i):\n      menuPlace = i\n      menuShown = false\n  sideMenuHeader(\"Options\")\n  if sideMenuItem(\"Settings\", nfCog, selected = menuPlace == 3):\n    menuPlace = 3\n    menuShown = false", decls: "let i = findNode(accessLast, \"Save\", {arButton})    # -1: none\nvar menuShown = true\nvar menuPlace = 1", imports: @[])
  widgetBox.add Example(name: "navrail", title: "navRail", about: "A tablet's places down its side: an icon each with its name under it, the place shown on a capsule of the highlight -- what a phone's tab bar is at its foot, on a screen wide enough to keep its height for the page. `badges`: a count, or a dot (\"u2022\"), on an icon. Up and Down move along it with the focus; Enter or Space chooses. True when the choice changed.", part: "Phone controls", w: 360, h: 300, code: "row([dp(84), -1]):\n  navRail([\"Home\", \"Search\", \"Library\", \"Settings\"], railAt, [nfHome, nfSearch, nfList, nfCog],\n          badges = [\"\", \"\", \"3\", \"\\u2022\"])\n  col:\n    heading([\"Home\", \"Search\", \"Library\", \"Settings\"][railAt])\n    label(\"The page of the place chosen.\")", decls: "var railAt = 0", imports: @[])
  widgetBox.add Example(name: "waitfor", title: "waitFor", about: "Something asked for and not here yet -- a page's list, a guide, a search (0.99.4): pale lines a light passes along where it will be; past `timeoutMs` the words that it is taking long, and Try Again, whose press is `wsRetry` (ask for it again). Nothing once it is `ready`.", part: "Phone controls", w: 340, h: 120, code: "case waitFor(\"guide\", guideReady, timeoutMs = 15_000, what = \"The guide\")\nof wsRetry: guideReady = false\nelse: discard", decls: "var guideReady = false", imports: @["retroui/shelves"])
  widgetBox.add Example(name: "filelist", title: "fileList", about: "The items of a `FolderModel` as rows with columns (`fvDetails`), large icons (`fvIcons`, pictures as thumbnails) or tiles. Selecting, sorting, renaming (F2), type-ahead and drag and drop come with it.", part: "Files", w: 640, h: 200, code: "let ev = fileList(folder, fvDetails, height = 180)\nif ev.activated:\n  if ev.item.isDir: folder.open(ev.item.path)\n  else: discard openFile(ev.item.path)", decls: "var folder = newFolderModel(getHomeDir() / \"Documents\")", imports: @["std/os"])
  widgetBox.add Example(name: "fileicons", title: "fileList: large icons", about: "The same list as icons; pictures show as thumbnails, decoded in the background.", part: "Files", w: 480, h: 200, code: "discard fileList(pics, fvIcons, height = 180)", decls: "var pics = newFolderModel(getHomeDir() / \"Pictures\")", imports: @["std/os"])
  widgetBox.add Example(name: "foldertree", title: "folderTree", about: "The places of the device (home, documents, drives) and your favorites, each opening into its folders. Files can be dragged onto them.", part: "Files", w: 280, h: 220, code: "let ev = folderTree(treeFolder, [getHomeDir() / \"Documents\" / \"Invoices\"], rows = 10)\nif ev.picked: discard", decls: "var treeFolder = getHomeDir() / \"Documents\"", imports: @["std/os"])
  widgetBox.add Example(name: "placesview", title: "placesView", about: "\"This device\": the places and your favorites as tiles with how full their disks are. The folder clicked, else \"\".", part: "Files", w: 480, h: 260, code: "let f = placesView([getHomeDir() / \"Documents\" / \"Invoices\"])\nif f.len > 0: discard", decls: "", imports: @["std/os"])
  widgetBox.add Example(name: "filepreview", title: "filePreview", about: "The details pane: the file the mouse rests on, else the one selected, else the folder -- its picture or the start of its text, its size and dates, Open, Share and Properties.", part: "Files", w: 300, h: 400, code: "discard filePreview(preview)", decls: "var preview = newFolderModel(getHomeDir() / \"Pictures\")\npreview.selectAfterLoad([getHomeDir() / \"Pictures\" / \"Beach.png\"])", imports: @["std/os"])
  widgetBox.add Example(name: "pathbar", title: "pathBar", about: "The folder as a row of its folders, as in Explorer: click one to go there, the arrow after it for its folders; a click on the empty part turns it into a box to type a path.", part: "Files", w: 480, h: 50, code: "discard pathBar(\"/home/sultan/Documents/Reports/2026\")", decls: "", imports: @[])
  widgetBox.add Example(name: "drivebar", title: "driveBar", about: "The drive buttons of File Manager: the places, and your favorites.", part: "Files", w: 480, h: 50, code: "discard driveBar(getHomeDir(), [getHomeDir() / \"Documents\"])", decls: "", imports: @["std/os"])
  widgetBox.add Example(name: "filepicker", title: "filePicker", about: "A modern Open and Save dialog (the whole screen on a phone): places, a path bar, the folder, a preview of the file, and for saving a name. `patterns` limits the files shown; `fmFolder` picks a folder.", part: "Files", w: 780, h: 540, code: "if filePicker(pickOpen, picked, fmOpen, [\"*.png\", \"*.jpg\"]):\n  discard", decls: "var pickOpen = true\nvar picked = getHomeDir() / \"Pictures\"", imports: @["std/os"])
  widgetBox.add Example(name: "trashlist", title: "trashList", about: "The system's trash: what was deleted, from where and when, with Restore, Delete forever and Empty the trash.", part: "Files", w: 680, h: 200, code: "let te = trashList(trashBin, height = 180)\nif te.changed: discard", decls: "var trashBin = block:\n  var t = newTrashList()\n  t.reload()\n  t", imports: @[])
  widgetBox.add Example(name: "properties", title: "propertiesDialog", about: "The properties of files and folders: where they are, their size (folders are measured while it is open), dates, permissions, a file's colour tags and its checksums (CRC-32, MD5, SHA-1, SHA-256, SHA-512: `retroui/digest`, worked out on a thread when asked, with a box to compare one pasted).", part: "Files", w: 460, h: 420, code: "propertiesDialog(propsOpen, budget)", decls: "var propsOpen = true\nlet budget = listFolder(getHomeDir() / \"Documents\").filterIt(it.name == \"Budget 2026.csv\")", imports: @["std/os", "std/sequtils"])
  widgetBox.add Example(name: "quicklook", title: "quickLook", about: "Quick Look, as the Finder has it (rustyfiles' DirectLook): Space (`quickLookKey`) opens the current item large over the window -- a picture as big as the window lets it be, the start of a text, a folder measured --; Left and Right go to the one before or after it, the selection following; Space or Esc closes it.", part: "Files", w: 640, h: 460, code: "discard fileList(qlFolder, fvDetails)\nif quickLookKey(): qlOpen = not qlOpen\ndiscard quickLook(qlFolder, qlOpen)", decls: "var qlFolder = newFolderModel(getHomeDir() / \"Pictures\")\nqlFolder.selectAfterLoad([getHomeDir() / \"Pictures\" / \"Beach.png\"])\nvar qlOpen = true", imports: @["std/os"])
  widgetBox.add Example(name: "runjob", title: "runJobDialog", about: "Runs a copy, move, delete or zip job a slice a frame with a progress box, and asks Replace, Keep both or Skip when a name is taken (as in the pictures).", part: "Files", w: 480, h: 240, code: "if copyJob != nil and runJobDialog(copyJob, \"Copying\"):\n  copyJob = nil", decls: "var copyJob = newJob(jkCopy, [getHomeDir() / \"Documents\" / \"Letter.txt\"],\n                     getHomeDir() / \"Documents\" / \"Projects\")", imports: @["std/os"])
  widgetBox.add Example(name: "textfileview", title: "textFileView, hexFileView", about: "A text file of any size, its lines counted a few milliseconds a frame while the first are shown; and any file as hex, read as it is shown.", part: "Files", w: 500, h: 260, code: "textFileView(letter, lineSel, height = 110)\nhexFileView(letterHex, hexSel, height = 110)", decls: "var letter = openTextFile(getHomeDir() / \"Documents\" / \"Letter.txt\")\nvar letterHex = openHexFile(getHomeDir() / \"Documents\" / \"Letter.txt\")\nvar lineSel = 0\nvar hexSel = 0", imports: @["std/os"])
  widgetBox.add Example(name: "picturebox", title: "pictureBox", about: "A picture file as a control: busy dots while it is decoded, an icon if it cannot be.", part: "Files", w: 340, h: 130, code: "row:\n  pictureBox(getHomeDir() / \"Pictures\" / \"Beach.png\", w = 140, h = 100)\n  pictureBox(getHomeDir() / \"Pictures\" / \"Sunset.png\", w = 140, h = 100)", decls: "", imports: @["std/os"])
  widgetBox.add Example(name: "storagedialog", title: "storageDialog", about: "On Android, the dialog that asks the user to let the app reach the shared storage (`askStorage`). Draw it every frame with the other dialogs; elsewhere it draws nothing.", part: "Files", w: 300, h: 60, code: "storageDialog()", decls: "", imports: @[])
  widgetBox.add Example(name: "chart", title: "chart", about: "A chart of series over labels. `ev.clicked` and `ev.index` tell which bar, point or slice was clicked (or picked with Enter).", part: "Charts", w: 440, h: 240, code: "chart(\"Sales by month\", chBar, chMonths,\n      [series(\"2025\", [120.0, 150, 90, 180, 210, 250]),\n       series(\"2026\", [140.0, 170, 130, 190, 240, 280])], height = 220)", decls: "var chMonths = [\"Jan\", \"Feb\", \"Mar\", \"Apr\", \"May\", \"Jun\"]", imports: @[])
  widgetBox.add Example(name: "chartcombo", title: "A combo chart", about: "Bars, and a line on a second axis with its own number format. `ChartOpts` sets the titles, axis names, legend, data labels, ranges, bands and colors.", part: "Charts", w: 440, h: 240, code: "chart(chCombo, chMonths,\n      [series(\"Revenue\", [120.0, 150, 90, 180, 210, 250]),\n       lineSeries(\"Margin\", [0.21, 0.25, 0.18, 0.27, 0.3, 0.33])],\n      ChartOpts(title: \"Revenue and margin\", format: NumFormat(prefix: \"$\", suffix: \"K\"),\n                format2: NumFormat(percent: true), dataLabels: false), height = 220)", decls: "var chMonths = [\"Jan\", \"Feb\", \"Mar\", \"Apr\", \"May\", \"Jun\"]", imports: @[])
  widgetBox.add Example(name: "gaugebands", title: "gauge in bands, rangeBar", about: "A dial in bands of your own, each with its name: the needle at the value, the number and the band it is in under it. The bands take the scheme's state colours by turn unless they name their own; `sweep` gives a band more of the dial than its numbers would. `rangeBar` is the same bands as a bar of cells, a marker over the value's; `bandOf` says which band a value is in.", part: "Charts", w: 400, h: 300, code: "let air = [Band(upTo: 50, label: \"Good\"), Band(upTo: 100, label: \"Moderate\"),\n           Band(upTo: 150, label: \"Poor\"), Band(upTo: 300, label: \"Bad\", sweep: 30)]\ngauge(\"Air quality\", 72, 0, 300, air, height = 200)\nrangeBar(air, 72, 0)", decls: "", imports: @[])
  widgetBox.add Example(name: "simplecharts", title: "barChart, lineChart, pieChart", about: "The quick ones: a list of numbers as bars, lines or slices, in one call.", part: "Charts", w: 620, h: 200, code: "row([-1, -1, -1]):\n  barChart([12.0, 18, 9, 22], [\"Q1\", \"Q2\", \"Q3\", \"Q4\"], title = \"Orders\")\n  lineChart([@[3.0, 5, 4, 7, 6], @[2.0, 3, 5, 4, 6]], [\"M\", \"T\", \"W\", \"T\", \"F\"],\n            [\"Sohar\", \"Muscat\"], title = \"Guests\")\n  pieChart([45.0, 30, 25], [\"Rooms\", \"Food\", \"Spa\"], title = \"Revenue\")", decls: "var\n  W = 360", imports: @[])
  widgetBox.add Example(name: "livegraph", title: "liveGraph", about: "A task manager's graph: the last values, the newest at the right, on a grid that moves with them. Give it a number that grows by one with each new value: the picture is kept and moved a step, only the new part drawn -- a frame costs a copy, however many values (retroui/sysmon reads the numbers).", part: "Charts", w: 440, h: 120, code: "liveGraph(\"guide\", lgValues, 60, h = 100, label = \"% Utilization\", caption = \"60 seconds\")", decls: "let i = findNode(accessLast, \"Save\", {arButton})    # -1: none\nvar lgValues: seq[float]\nfor i in 0 ..< 60: lgValues.add 35 + 25 * sin(i.float / 4) + float((i * 37) mod 11)", imports: @["std/math"])
  widgetBox.add Example(name: "kanban", title: "kanbanBoard", about: "Lanes of cards: drag a card to another lane (a finger: hold, then move), or Ctrl and the arrows; Enter opens it. A lane can have a work limit.", part: "Planning and dashboards", w: 640, h: 260, code: "kanbanBoard(kanbanLanes, kanbanSel)", decls: "var kanbanLanes = @[\n  KanbanLane(title: \"To do\", cards: @[\n    KanbanCard(title: \"Price list\", detail: \"For the new menu\", tag: color(219, 68, 55),\n               who: \"Sultan Al-Said\", due: date(2026, 10, 30)),\n    KanbanCard(title: \"Staff rota\", who: \"Amal Z\")]),\n  KanbanLane(title: \"Doing\", limit: 2, cards: @[\n    KanbanCard(title: \"Pool repair\", detail: \"Pump and filter\", tag: color(66, 133, 244))]),\n  KanbanLane(title: \"Done\", cards: @[KanbanCard(title: \"Fire drill\")])]\nvar kanbanSel: KanbanPos = (0, 0)", imports: @[])
  widgetBox.add Example(name: "gantt", title: "ganttView", about: "Tasks on a day, week or month scale, with weekends and today marked, parts that fold and links between tasks. Drag a bar to move it, its ends to change its dates.", part: "Planning and dashboards", w: 680, h: 200, code: "ganttView(ganttTasks, taskSel, ganttScale)", decls: "var ganttTasks = @[\n  GanttTask(name: \"Opening\", start: date(2026, 10, 20), finish: date(2026, 11, 12)),\n  GanttTask(name: \"Kitchen\", start: date(2026, 10, 20), finish: date(2026, 10, 28),\n            progress: 0.7, level: 1, color: color(219, 68, 55)),\n  GanttTask(name: \"Rooms\", start: date(2026, 10, 25), finish: date(2026, 11, 4),\n            progress: 0.3, level: 1, deps: @[1]),\n  GanttTask(name: \"Soft opening\", start: date(2026, 11, 10), finish: date(2026, 11, 10),\n            level: 1, milestone: true, deps: @[2])]\nvar taskSel = 1\nvar ganttScale = gsDay", imports: @[])
  widgetBox.add Example(name: "agenda", title: "agendaView", about: "Appointments by month, week or day; drag one to move it, its edge to make it longer.", part: "Planning and dashboards", w: 600, h: 330, code: "agendaView(agendaItems, agendaDay, agendaMode)", decls: "var agendaItems = @[\n  Appointment(title: \"Audit\", day: date(2026, 10, 27), start: 9 * 60, finish: 11 * 60),\n  Appointment(title: \"Holiday\", day: date(2026, 10, 29), allDay: true, color: color(15, 157, 88)),\n  Appointment(title: \"Review\", day: date(2026, 10, 28), start: 14 * 60, finish: 15 * 60 + 30)]\nvar agendaDay = date(2026, 10, 27)\nvar agendaMode = amMonth", imports: @[])
  widgetBox.add Example(name: "orgchart", title: "orgChart", about: "Who reports to whom, as boxes and lines; branches fold.", part: "Planning and dashboards", w: 560, h: 240, code: "orgChart(orgStaff, orgSel)", decls: "var orgStaff = @[\n  OrgNode(name: \"Amal Al-Harthy\", title: \"General manager\", parent: -1),\n  OrgNode(name: \"Badr Al-Kindi\", title: \"Rooms\", parent: 0, color: color(66, 133, 244)),\n  OrgNode(name: \"Dana Al-Said\", title: \"Food & beverage\", parent: 0, color: color(219, 68, 55)),\n  OrgNode(name: \"Eid Saleh\", title: \"Front office\", parent: 1),\n  OrgNode(name: \"Huda Nasser\", title: \"Restaurant\", parent: 2)]\nvar orgSel = 0", imports: @[])
  widgetBox.add Example(name: "dashboard", title: "surfaceCard, ringProgress, statTile, legendDot, meterBar, trendChart, busyBar, noticeCard", about: "A dashboard's parts (0.99.32, `retroui/dashboard`), in every look, light and dark: `surfaceCard` a card as tall as what is in it (a title, `cardTrailing` a control at its end, a tap with `beginSurfaceCard(onTap = true)`); `ringProgress` a ring filled to its value, a second one inside, its number counting up the first time (`countUp`), tapped as a button; `statTile` a tile of one number with a meter; `legendDot` what a color is; `meterBar` a thin bar gliding to its value (and `tableRow(meter = ...)`); `trendChart` the last values on a fixed scale, smooth, its fill fading, gliding left as each value comes (`version`) -- the GPU's shapes, no picture kept; `busyBar` and `spinner` busy with no end known; `noticeCard` something worth knowing, as tall as its words. Parts rise in as their page opens (`risen`), numbers count up (`countUp`), a dot beats (`beat`, `pulse`).", part: "Planning and dashboards", w: 620, h: 560, code: "row([-1, -1]):\n  surfaceCard(\"Memory\"):\n    cardTrailing: pill(\"Busy\", warnColor())\n    discard ringProgress(63, 0, 100, size = dp(120), inner = 20, caption = \"in use\", name = \"Memory in use\")\n    row([-1, -1]):\n      legendDot(accentColor(), \"Memory\", \"5.1 GB of 8 GB\")\n      legendDot(warnColor(), \"Swap\", \"0.4 GB of 2 GB\")\n  col:\n    row([-1, -1]):\n      statTile(\"Available\", \"2.9 GB\", 0.36, goodColor())\n      statTile(\"Cached\", \"1.2 GB\", 0.15, infoColor())\n    surfaceCard(\"The last minute\"):\n      trendChart(dashTrend, 0, 100, h = dp(64), points = dashTrend.len, name = \"Memory over the last minute\")\n    meterBar(0.72, name = \"Storage\")\n    busyBar(name = \"Making swap\")\nnoticeCard(nfShield, \"No app can add swap without root\",\n           \"Turning swap on is the kernel's swapon call; Android gives it to root alone.\", bkWarning)", decls: "var dashTrend = @[52.0, 55, 54, 58, 61, 60, 63, 62, 66, 64, 63, 65]", imports: @[])
  widgetBox.add Example(name: "shellparts", title: "sidebar, sortableList, commandPalette, peekWindow", about: "A browser's parts (0.99.32, `retroui/shellparts`), in every look, light and dark: `sidebar` a pane that folds away, takes the width it is dragged to and swipes between its pages (`sidebarSwipe`); `sortableList` rows in sections and folders dragged into another order, a close button on the row under the pointer; `commandPalette` one field finding tabs, history and commands together, ranked; `peekWindow` a window over the page, made whole or dismissed. Two panes with a bar between them are `split`.", part: "Planning and dashboards", w: 620, h: 300, code: "row([0, -1]):\n  sidebar(shellOpen, shellW):\n    discard sortableList(shellRows, shellSel, closable = true)\n    sidebarSwipe(shellPage, 2)\n  surfaceCard(\"The page\"):\n    paragraph(\"What the chosen tab shows. Drag a row to reorder it; drop it under an open folder to put it in.\")", decls: "var shellOpen = true\nvar shellW = 220\nvar shellPage = 0\nvar shellRows = @[SortRow(title: \"Today\", section: true),\n                  SortRow(title: \"Retro Nim UI\", glyph: nfGlobe, detail: \"2\"),\n                  SortRow(title: \"Work\", folder: true, open: true),\n                  SortRow(title: \"Invoices\", glyph: nfGlobe, depth: 1),\n                  SortRow(title: \"Calendar\", glyph: nfGlobe, depth: 1),\n                  SortRow(title: \"Pinned\", section: true),\n                  SortRow(title: \"Mail\", glyph: nfGlobe)]\nvar shellSel = 1", imports: @[])
  widgetBox.add Example(name: "mapview", title: "mapView", about: "A world map with values by country (colored), markers and routes; it pans, zooms (the wheel, a pinch) and says which country is under the mouse. The map is built in: no tiles, no network.", part: "Maps and 3D", w: 600, h: 320, code: "mapView(worldMap, height = 300,\n        values = [(\"OM\", 120.0), (\"AE\", 340.0), (\"SA\", 510.0), (\"IN\", 800.0),\n                  (\"GB\", 380.0), (\"US\", 950.0)],\n        markers = [cityMarker(\"Muscat\", size = 6), cityMarker(\"London\")],\n        routes = [MapRoute(fromLat: 23.59, fromLon: 58.41, toLat: 51.51, toLon: -0.13)],\n        legendTitle = \"Sales\")", decls: "var worldMap = MapState()", imports: @[])
  widgetBox.add Example(name: "view3d", title: "view3d", about: "A 3D view of meshes and models (OBJ, STL): boxes, spheres, cylinders, cones and planes, a grid and axes. Drag to turn it, the wheel to zoom.", part: "Maps and 3D", w: 380, h: 260, code: "view3d(modelScene, modelCam, height = 240)", decls: "var\n  modelCam = camera3()\nvar\n  modelScene = Scene3()", imports: @[])
  widgetBox.add Example(name: "bars3d", title: "bars3d", about: "A 3D bar chart, shown in a `view3d`.", part: "Maps and 3D", w: 380, h: 260, code: "view3d(barsScene, barsCam, height = 240)", decls: "var\n  barsCam = camera3(yaw = 30, pitch = 28)\nvar\n  barsScene = bars3d(@[@[12.0, 18, 9, 22], @[8.0, 14, 16, 11]], [\"North\", \"South\"],\n                [\"Q1\", \"Q2\", \"Q3\", \"Q4\"], showValues = true)", imports: @[])
  widgetBox.add Example(name: "htmlview", title: "htmlView, htmlBlock", about: "HTML: headings, paragraphs, bold, colors, tables, lists, pictures and links (reported when clicked). `htmlBlock` is the same without its own scroll bar, as a part of a page.", part: "HTML, Markdown and rich text", w: 420, h: 230, code: "htmlView(\"<h3>Sales <u>report</u></h3><p>Up <b>12%</b>, costs \" &\n         \"<span style=\\\"color:#c00\\\">down</span>, <mark>new store</mark> open.</p>\" &\n         \"<table><tr><th>Month</th><th align=right>Sales</th></tr>\" &\n         \"<tr><td>August</td><td align=right>1,020</td></tr>\" &\n         \"<tr><td>September</td><td align=right>980</td></tr></table>\" &\n         \"<ul><li>North<li>South</ul>\", height = 210)", decls: "", imports: @["retroui/game", "std/strutils"])
  widgetBox.add Example(name: "webview", title: "webView, webRun, webPost", about: "A web page in the window. With the system's engine (`engine = weSystem`; the default in an Android app) the page is the system's browser placed over the widget: scripts, forms, video, its own Back and Forward. Its scripts talk to the app: `retro.post(text)` in the page comes in `messages`, `webPost` sends a `retro` event to the page, `webRun` runs a script and its answer comes in `results`. `webAllow` keeps it to the hosts you trust, `webZoom` sizes it, `webMute` and `webAutoplay` take its sound away (its frames' too) and let its media play without a tap (`ready` says a page has loaded), `webFocus` gives its page the keyboard (a TV remote's arrows then move in it), `webStartScript` puts a script of yours in every page before its own (an ad blocker), `webBlockList` keeps the engine from fetching an ad blocker's list (`kept` counts it), `webScrollBars` draws the page's scroll bars as the kit's own beside it, `webClearData` clears the cookies and caches. `registerWebEngine` (0.99.18) adds an engine of your own -- a package's CEF, WPE WebKit --, `webView(engineName = \"name\")` picks it. On Android the page lies under the app's picture (0.99.3): its place left clear, the app's menus and dialogs are drawn over the live page; `under = true` puts it under the app's drawing, the app's own controls on it. `inFrame = true` (0.99.19) draws the page in the app's frame: the engine renders it off the screen (WebKitGTK on Linux) or under the app's picture (Android 8 and later), and the kit draws its pictures as its own -- under glass, clipped by a panel that scrolls, moved by an animation --, the presses, the wheel, the typing over it given to it; on macOS and Windows with `webFramesBySnapshot = true` (0.99.20) by the system's snapshots of it, about ten a second; where the engine cannot, the page is shown as without it. `fullscreen` says the engine shows a video of the page full screen; `webSnapshot` is the page's last picture (`webSnapshotNow` asks for one). The app's own pages call its procs: `webHandle` (or `webBind`, typed, in `retroui/webbind`) answers `retro.call(name, ...args)`, `webEmit` and `webBroadcast` send events (`retro.on`), `webTrust` lets another site's pages call too. A browser (0.99.32): `webSuspend` lets a page go and keeps its history and place (drawn again, or `webRestore`, it wakes), `webFind` finds in it (`findCurrent` of `findTotal`), `windows` the new windows it asked for, `menu` a long press or a right click in it, `favicon` and `security`; `webRules` allows, blocks or sends elsewhere each request, `webInject` puts scripts and styles in each site's pages, `webUserAgent`, `webDesktopMode`, `webForceDark` and `webProfile` are a page's own settings (`webSetting`); `webCapabilities` says what the engine here has; `useWebEngine` picks the engine of every page (a package's: `retro_geckoview`'s GeckoView), whose news `webInfoState` reads. The picture is the kit's own engine (the system's view is drawn by the system, not here).", part: "HTML, Markdown and rich text", w: 420, h: 220, code: "let ev = webView(\"html:<title>Order 1042</title><h3>Order 1042</h3>\" &\n                 \"<p>Ready to <b>ship</b> on Sunday.</p><ul><li>12 chairs<li>2 tables</ul>\",\n                 height = 150, key = \"order\", engine = weSystem)\nrow([70, 70, -1]):\n  if button(\"&Back\", enabled = ev.canGoBack): webGoBack(\"order\")\n  if button(\"&Ask\"): webRun(\"order\", \"document.title\")\n  label ev.title                # (an answer of webRun: ev.results)", decls: "", imports: @[])
  widgetBox.add Example(name: "markdownview", title: "markdownView, markdown", about: "Markdown: headings, emphasis, code, lists, task lists (a click ticks them: `toggleTask`), tables, quotes and links -- right to left where they are in Arabic. Screen readers read its words (`mdPlainText`). A link to a heading of the page (\"#the-heading\", as GitHub names headings) glides there; another link is returned, for the app to follow -- `markdownJump(key, anchor)` shows a heading of the page next drawn (a link from another page): the kit's own site (`examples/site.nim`) is pages read so.", part: "HTML, Markdown and rich text", w: 420, h: 230, code: "markdownView(\"# Notes\\n\\nSome **bold**, *italic* and `code`.\\n\\n\" &\n             \"- [x] Invoices sent\\n- [ ] Stock count\\n\\n\" &\n             \"| Item | Qty |\\n|---|--:|\\n| Paper | 10 |\\n| Ink | 2 |\\n\", height = 210)", decls: "", imports: @[])
  widgetBox.add Example(name: "richedit", title: "richEdit, richToolbar", about: "A rich text editor (bold, italic, colors, sizes, lists, quotes, links, alignment) with its tool bar; it reads and writes HTML (`richFromHtml`, `toHtml`) and checks spelling where the system can. From `retroui/richedit`.", part: "HTML, Markdown and rich text", w: 640, h: 280, code: "richToolbar(letterDoc)\nrichEdit(letterDoc, height = 180)", decls: "let i = findNode(accessLast, \"Save\", {arButton})    # -1: none\nvar letterDoc = richFromHtml(\"<p>Dear <b>Maryam</b>,</p><p>The new <i>price list</i> is \" &\n                             \"<span style=\\\"color:#c00000\\\">ready</span>:</p>\" &\n                             \"<ul><li>Rooms</li><li>Food</li></ul><p>Sultan</p>\")", imports: @["retroui/richedit"])
  widgetBox.add Example(name: "canvas", title: "canvas: your own drawing", about: "Room for your own drawing: draw into the rectangle it returns with `fill`, `box`, `line`, `text`, `image`, `drawBitmap`, and the smooth `disc`, `ring`, `roundRect`, `polygon`, `thickLine`, `pieSlice`.", part: "Canvas and reports", w: 320, h: 140, code: "let r = canvas(280, 110)\nfill(r, color(255, 255, 240))\nbox(r, ui.theme.frame)\nroundRect(rect(r.x + 12, r.y + 12, 100, 40), 8, color(0, 0, 128))\ntext(r.x + 26, r.y + 24, \"Drawn\", color(255, 255, 255), true)\ndisc(float(r.x + 180), float(r.y + 55), 30, color(200, 0, 0))\nline(r.x + 12, r.y + 90, r.x + 268, r.y + 70, color(0, 128, 0))", decls: "", imports: @[])
  widgetBox.add Example(name: "ninepatch", title: "ninePatch: a picture stretched by its middle", about: "A picture drawn to any size with its corners kept as they are and its edges and middle stretched (`neStretch`) or tiled (`neTile`): a chat bubble, a game's panel, a control in the user's own art. `ninePatchOf(pics, insets)` -- the insets in the 1x picture's pixels, a 2x and 3x picture beside it drawn at those scales -- or `ninePatchOf(png9)` for Android's .9.png (its black guides read, its padding with them: `ninePadding`). A gray picture drawn in a color (`tint`); `fill = false` leaves the middle out (a frame round what the app draws). On the GPU all its parts are one draw.", part: "Canvas and reports", w: 360, h: 150, code: "let r = place(320, 52)\nninePatch(bubble, r, tint = color(10, 132, 255))\nlet inner = ninePadding(bubble, r)\ntext(inner.x, inner.y, \"Stretched to any width\", color(255, 255, 255))\nlet r2 = place(180, 44)\nninePatch(bubble, r2, tint = ui.theme.face, edge = neTile)\nlet in2 = ninePadding(bubble, r2)\ntext(in2.x, in2.y, \"Its edges tiled\", ui.theme.text)", decls: "var bubble: NinePatch\nblock:\n  # (a small bubble of 24 x 24: its 8-pixel corners rounded, its middle plain)\n  var b = newBitmap(24, 24)\n  for y in 0 ..< 24:\n    for x in 0 ..< 24:\n      let dx = max(0, max(8 - x, x - 15))\n      let dy = max(0, max(8 - y, y - 15))\n      if dx * dx + dy * dy <= 64: b.px[y * 24 + x] = 0xFFB0B0B0'u32\n  b.changed()\n  bubble = ninePatchOf([b], (8, 8, 8, 8), (10, 6, 10, 6))", imports: @["retroui/ninepatch"])
  widgetBox.add Example(name: "canvas2d", title: "canvas2d (the HTML5 Canvas 2D API)", about: "The whole HTML5 Canvas 2D API in Nim: paths, curves, gradients, patterns, shadows, text, pictures, transforms and compositing, as on the web. `newCanvas2D` draws off screen (`toBitmap`, `savePng`).", part: "Canvas and reports", w: 380, h: 230, code: "canvas2d(ctx, 360, 210):\n  let sky = ctx.createLinearGradient(0, 0, 0, 210)\n  sky.addColorStop(0, \"#000080\")\n  sky.addColorStop(1, \"#1084d0\")\n  ctx.fillStyle = sky\n  ctx.fillRect(0, 0, 360, 210)\n  ctx.fillStyle = \"#2e7d32\"\n  ctx.beginPath()\n  ctx.moveTo(0, 210)\n  ctx.bezierCurveTo(110, 100, 220, 220, 360, 130)\n  ctx.lineTo(360, 210)\n  ctx.closePath()\n  ctx.fill()\n  ctx.shadowColor = \"rgba(0, 0, 0, 0.5)\"\n  ctx.shadowBlur = 8\n  ctx.shadowOffsetX = 4\n  ctx.shadowOffsetY = 4\n  ctx.fillStyle = \"gold\"\n  ctx.beginPath()\n  ctx.arc(270, 60, 34, 0, 2 * PI)\n  ctx.fill()\n  ctx.shadowColor = \"transparent\"\n  ctx.font = \"bold 20px sans-serif\"\n  ctx.fillStyle = \"white\"\n  ctx.fillText(\"Retro canvas\", 16, 34)", decls: "", imports: @["std/math"])
  widgetBox.add Example(name: "canvas2dpainter", title: "circle, ellipseRect, createBoxGradient, drawBoxShadow, newPath2D(svg)", about: "What Qt's Canvas Painter has beyond the browser's canvas: `drawBoxShadow(x, y, w, h, radius, blur, color)` a card's soft shadow drawn at once -- no pixels blurred --, `createBoxGradient(x, y, w, h, radius, feather)` a rounded rectangle's soft edge (a glow, a panel's light), `circle` and `ellipseRect` in a path, and `newPath2D(d)` a path from SVG path data, as the browser's `new Path2D(d)`.", part: "Canvas and reports", w: 380, h: 200, code: "canvas2d(ctx, 360, 180):\n  ctx.fillStyle = \"#eef1f6\"\n  ctx.fillRect(0, 0, 360, 180)\n  ctx.drawBoxShadow(24, 30, 140, 110, 14, 18, \"rgba(20, 30, 60, 0.45)\", offsetY = 8)\n  ctx.fillStyle = \"white\"\n  ctx.beginPath()\n  ctx.roundRect(24, 30, 140, 110, 14)\n  ctx.fill()\n  let glow = ctx.createBoxGradient(200, 40, 130, 90, 20, 36)\n  glow.addColorStop(0, \"#ff8a3d\")\n  glow.addColorStop(1, \"rgba(255, 138, 61, 0)\")\n  ctx.fillStyle = glow\n  ctx.fillRect(170, 10, 190, 160)\n  ctx.fillStyle = \"#1f6feb\"\n  ctx.beginPath()\n  ctx.circle(70, 85, 26)\n  ctx.ellipseRect(102, 66, 46, 38)\n  ctx.fill()\n  ctx.fillStyle = \"white\"\n  ctx.fill(newPath2D(\"M246 70 l20 20 l40 -40 l10 10 l-50 50 l-30 -30 z\"))", decls: "", imports: @[])
  widgetBox.add Example(name: "canvaslayer", title: "A canvas's still layer: layer", about: "A part of the canvas that changes seldom -- a background, a dial's face -- drawn once into a picture of its own and put back one to one each frame (a copy, not a drawing again: `drawImage` of a picture one to one on whole pixels is copied straight in, fast at any size); its block runs again only when `version` changes. What moves is drawn after it: a frame costs what moves.", part: "Canvas and reports", w: 380, h: 150, code: "canvas2d(ctx, 360, 130):\n  ctx.layer(\"face\", faceVersion, back):\n    back.fillStyle = \"#14161a\"\n    back.fillRect(0, 0, 360, 130)\n    back.strokeStyle = \"#8a8f98\"\n    back.lineWidth = 2\n    for i in 0 .. 10:\n      back.beginPath()\n      back.moveTo(30 + float(i) * 30, 100)\n      back.lineTo(30 + float(i) * 30, if i mod 5 == 0: 70.0 else: 84.0)\n      back.stroke()\n  ctx.fillStyle = \"#ff5c46\"\n  ctx.fillRect(30 + needle * 300 - 2, 40, 4, 64)", decls: "let i = findNode(accessLast, \"Save\", {arButton})    # -1: none\nvar faceVersion = 1\nvar needle = 0.6", imports: @[])
  widgetBox.add Example(name: "turned", title: "drawBitmapTurned", about: "A picture drawn turned and scaled: `drawBitmapTurned(b, cx, cy, w, h, angle, alpha)` -- its middle at `cx`, `cy`, `w` x `h` logical pixels, turned `angle` radians, `alpha` of it showing --, smooth at any size and angle with soft edges, drawn by the GPU where it draws the window: a record that spins, a needle, a picture growing as it opens.", part: "Canvas and reports", w: 320, h: 130, code: "let r = place(0, dp(110))\nfor i in 0 .. 2:\n  drawBitmapTurned(disc8, float(r.x + dp(60) + i * dp(100)), float(r.y + r.h div 2),\n                   float(dp(50 + i * 15)), float(dp(50 + i * 15)), float(i) * 0.7)", decls: "let i = findNode(accessLast, \"Save\", {arButton})    # -1: none\nlet disc8 = block:\n  var b = newBitmap(64, 64)\n  for y in 0 ..< 64:\n    for x in 0 ..< 64:\n      let d = sqrt(float((x - 32) * (x - 32) + (y - 32) * (y - 32)))\n      b.px[y * 64 + x] = if d > 31: 0'u32 elif d < 6: 0xFFE8E2D0'u32\n                         elif x < 32: 0xFF202226'u32 else: 0xFF3A3D44'u32\n  b", imports: @["std/math"])
  widgetBox.add Example(name: "mesh", title: "drawBitmapMesh", about: "A picture drawn over a mesh (0.99.31): `drawBitmapMesh(b, cols, rows, pos, tex, tints)` -- a grid of `cols` x `rows` cells whose corners are `pos`, each cell two triangles of the picture --, so it bends, curls, wraps round a cylinder or leans in perspective as the points do; each corner's tint mixed across the cells (a shade where it bends away). One draw on the GPU, the same pixels on the CPU.", part: "Canvas and reports", w: 340, h: 140, code: "let r = place(0, dp(120))\nvar pos: seq[(float, float)]\nvar tints: seq[uint32]\nlet cx = float(r.x + r.w div 2)\nfor j in 0 .. 1:\n  for i in 0 .. 12:\n    let a = (i / 12 - 0.5) * PI * 0.8           # (round a cylinder: its sides further, darker)\n    pos.add (cx + sin(a) * float(dp(150)), float(r.y + dp(10) + j * dp(96)) + (1 - cos(a)) * float(dp(14)) * float(1 - 2 * j))\n    let k = uint32(255 - int(abs(i / 12 - 0.5) * 260))\n    tints.add 0xFF000000'u32 or k shl 16 or k shl 8 or k\ndrawBitmapMesh(strip8, 12, 1, pos, tints = tints)", decls: "let i = findNode(accessLast, \"Save\", {arButton})    # -1: none\nlet strip8 = block:\n  var b = newBitmap(96, 64)\n  for y in 0 ..< 64:\n    for x in 0 ..< 96:\n      let band = (x div 12 + y div 16) mod 2\n      b.px[y * 96 + x] = if band == 0: 0xFF3A6EA5'u32 else: 0xFFE8D27A'u32\n  b", imports: @["std/math"])
  widgetBox.add Example(name: "marquee", title: "marqueeText, marquee, drawBitmapRound, tinted", about: "A line that glides when it doesn't fit: `marqueeText(r, text)` -- still when it fits; when it doesn't, it glides left (`speed` pixels a second), round and round with a gap, resting at its start (`pause` ms), asking for its own frames only while it can be seen. `marquee(text)` is one in the layout. `drawBitmapRound(b, cx, cy, r, angle)` draws a picture cut into a disc -- its middle filling it, the edge soft -- turned: made once for the picture and its size, then only drawn (a record's label, a round avatar). `tinted(icon, color)` makes an icon one color: a picture on a styled button is drawn so.", part: "Canvas and reports", w: 340, h: 120, code: "let r = place(0, dp(96))\ndrawBitmapRound(swatch8, float(r.x + dp(48)), float(r.y + dp(48)), float(dp(44)), angle = 0.4)\nmarqueeText(rect(r.x + dp(110), r.y + dp(20), dp(180), lineHeight()), \"Ruwi to Mutrah Corniche, the 7:40 train\",\n            key = \"guide\")\nmarqueeText(rect(r.x + dp(110), r.y + dp(52), dp(180), lineHeight()), \"Fits: still\", key = \"guide2\")", decls: "let swatch8 = block:\n  var b = newBitmap(48, 48)\n  for y in 0 ..< 48:\n    for x in 0 ..< 48:\n      b.px[y * 48 + x] = 0xFF000000'u32 or (uint32(x * 4 + 40) shl 16) or (uint32(y * 3 + 60) shl 8) or 0x90'u32\n  b", imports: @[])
  widgetBox.add Example(name: "offscreen", title: "pictureOf, offscreen", about: "What some drawing would put in `r` -- kit controls laid out there, text, shapes -- made into a picture of its own instead of shown: controls inside a picture of your own, an effect over them, a canvas's still layer. Where nothing is drawn it is clear (or `back`). Controls in it take the pointer and the keys at `r` as usual: draw the picture where they are.", part: "Canvas and reports", w: 360, h: 90, code: "let r = place(0, dp(70))\nlet half = rect(r.x, r.y, r.w div 2, r.h)\nlet pic = offscreen(half):\n  pushFrame(rect(half.x + dp(8), half.y + dp(8), half.w - dp(16), 0))\n  discard button(\"Inside a picture\")\n  discard popFrame()\ndrawBitmapTurned(pic, float(r.x + r.w * 3 div 4), float(r.y + r.h div 2), float(half.w) * 0.8,\n                 float(half.h) * 0.8, -0.12, 220)", decls: "discard", imports: @["retroui/picture"])
  widgetBox.add Example(name: "reportview", title: "reportView (an HTML template: PDF, printing)", about: "Reports, invoices and lists laid out on pages, from an HTML template and data or from Nim code; shown on a gray desk with page buttons and zoom, saved as PDF or PNG, or printed.", part: "Canvas and reports", w: 520, h: 380, code: "reportView(shotReport, height = 360)", decls: "var name = \"World\"\nconst shotTemplate = \"\"\"\n<header><span>Gulf Print House</span><span>Quote {{number}}</span></header>\n<footer><span></span><span>Page {page} of {pages}</span></footer>\n<h1>Quote {{number}}</h1><p>For <b>{{customer}}</b>:</p>\n<table><thead><tr><th width=\"60%\">Item</th><th align=\"right\">Qty</th><th align=\"right\">Amount</th></tr></thead>\n<tbody>{{#lines}}<tr><td>{{name}}</td><td>{{qty}}</td><td>{{amount|n3}}</td></tr>{{/lines}}</tbody>\n<tfoot><tr><td colspan=\"2\" align=\"right\">Total (OMR)</td><td>{{total|n3}}</td></tr></tfoot></table>\"\"\"\nlet shotReport = reportFromHtml(renderTemplate(shotTemplate, %*{\"number\": \"Q-118\",\n  \"customer\": \"Al Noor Trading\", \"total\": 268.5,\n  \"lines\": [{\"name\": \"Business cards\", \"qty\": 2, \"amount\": 25.0},\n            {\"name\": \"Letterheads\", \"qty\": 3, \"amount\": 76.5},\n            {\"name\": \"Roll-up banner\", \"qty\": 1, \"amount\": 167.0}]}))", imports: @["retroui/game", "std/strutils", "std/json"])
  widgetBox.add Example(name: "pdfview", title: "pdfView", about: "A PDF file's pages one under another, each drawn at the size it is shown; the wheel, the scroll bars and a finger move along, Ctrl and the wheel zoom. Call `addPdfPreviews()` once at the start: it teaches the toolkit to draw PDF pages (and the file controls to show them). `pdfPreview` gives a file's first page as a picture. From `retroui/pdfview`.", part: "Canvas and reports", w: 440, h: 320, code: "pdfView(quotePdf, height = 300)", decls: "addPdfPreviews()\nvar quotePdf = openPdfView(getHomeDir() / \"Documents\" / \"Quote Q-118.pdf\")", imports: @["retroui/pdfview", "std/os"])
  widgetBox.add Example(name: "qrcode", title: "QR codes", about: "`qrEncode` makes the QR code of a text, `qrBitmap` its picture, to draw with `drawBitmap` (or put in a report). From `retroui/qrcode`.", part: "Canvas and reports", w: 240, h: 160, code: "drawBitmap(canvas(qr.w, qr.h), qr)\nlabel \"www.foxoman.net\"", decls: "let qr = qrBitmap(qrEncode(\"https://www.foxoman.net\"), scale = 4)", imports: @["retroui/qrcode"])
  widgetBox.add Example(name: "feed", title: "feed: thousands of rows", about: "Rows of any height -- posts, messages, a store's items -- of which only those near the screen run, each measured once and kept; the first on the screen stays put while the rows above it change size; pull to refresh, more near the end, its loading, empty and error states; `scrollTo`, `scrollBy`, `inserted`, `removed`. On a phone, a row a finger taps is at least 44 points tall.", part: "Feeds, games and animation", w: 320, h: 220, code: "for i in feed(5000, shotFeed, height = 200):\n  label [\"Amal\", \"Badr\", \"Huda\"][i mod 3] & \" · \" & $(i + 1) & \"m\", bold = true\n  paragraph(if i mod 2 == 0: \"The sea was calm this morning.\" else: \"Three photos from the trip, and the boats coming in at noon.\")", decls: "let i = findNode(accessLast, \"Save\", {arButton})    # -1: none\nvar shotFeed: Feed", imports: @["retroui/feed"])
  widgetBox.add Example(name: "memo", title: "memo: a part kept", about: "A part of the window whose code runs again only when `inputs` change -- or the pointer or a key is in it --, drawn from what it kept in between, its controls' ids the same: a dashboard's still half, a long form beside a spinner.", part: "Feeds, games and animation", w: 320, h: 110, code: "memo(\"summary\", shotTotal):\n  label \"Orders today: \" & $shotTotal, bold = true\n  label \"Kept: drawn again only when the total changes\"\nspinner()", decls: "var shotTotal = 12", imports: @[])
  widgetBox.add Example(name: "animate", title: "animate, animateChanges, keyframes", about: "`animate(target, how)` takes a number, a color or a box where it is sent -- a spring (`springBouncy`) or a timed curve (`ease(300, cvBack)`); `animateChanges(how): body` makes every control in it glide when the layout moves it (a row added above, a list sorted), each known by its `withId`; `keyframes` plays a line of values (a hop, a pulse). With less movement asked, each is at its end at once.", part: "Feeds, games and animation", w: 320, h: 120, code: "fill(place(240, 24), animate(if shotOn: color(40, 140, 90) else: color(200, 60, 60), ease(200)))\nanimateChanges(springSmooth):\n  for t in [\"Milk\", \"Bread\", \"Eggs\"]:\n    withId(t): label t\nlabel \"A hop: \" & $int(keyframes([(0, 0.0), (300, -24.0), (600, 0.0)], playing = false))", decls: "var shotOn = true", imports: @["retroui/motion"])
  widgetBox.add Example(name: "lottie", title: "lottie: After Effects' animations", about: "A Lottie animation -- After Effects' through Bodymovin, LottieFiles' -- played in the layout, drawn crisp at any size: shape layers, gradients, precompositions, parents, eased and held keyframes, masks, track mattes and trim paths. `readLottie` reads a file, `drawLottie` draws a frame on a canvas; with less movement asked, a still frame.", part: "Feeds, games and animation", w: 200, h: 140, code: "lottie(shotLottieAnim, 120, 120, playing = false)", decls: "const shotLottie = \"\"\"{\"v\":\"5.7.0\",\"fr\":30,\"ip\":0,\"op\":60,\"w\":100,\"h\":100,\"layers\":[\n {\"ty\":4,\"ind\":1,\"ip\":0,\"op\":60,\"st\":0,\"sr\":1,\"ks\":{\"p\":{\"a\":0,\"k\":[50,50]},\"a\":{\"a\":0,\"k\":[0,0]},\n  \"s\":{\"a\":0,\"k\":[100,100]},\"r\":{\"a\":0,\"k\":20},\"o\":{\"a\":0,\"k\":100}},\n  \"shapes\":[{\"ty\":\"rc\",\"p\":{\"a\":0,\"k\":[0,0]},\"s\":{\"a\":0,\"k\":[50,50]},\"r\":{\"a\":0,\"k\":10}},\n   {\"ty\":\"gf\",\"o\":{\"a\":0,\"k\":100},\"r\":1,\"t\":1,\"s\":{\"a\":0,\"k\":[-25,0]},\"e\":{\"a\":0,\"k\":[25,0]},\n    \"g\":{\"p\":2,\"k\":{\"a\":0,\"k\":[0,1,0.4,0.2,1,0.3,0.2,0.9]}}}]},\n {\"ty\":4,\"ind\":2,\"ip\":0,\"op\":60,\"st\":0,\"sr\":1,\"ks\":{\"p\":{\"a\":0,\"k\":[50,50]},\"a\":{\"a\":0,\"k\":[0,0]},\n  \"s\":{\"a\":0,\"k\":[100,100]},\"r\":{\"a\":0,\"k\":0},\"o\":{\"a\":0,\"k\":100}},\n  \"shapes\":[{\"ty\":\"el\",\"p\":{\"a\":0,\"k\":[0,0]},\"s\":{\"a\":0,\"k\":[86,86]}},\n   {\"ty\":\"st\",\"c\":{\"a\":0,\"k\":[0.2,0.5,0.9,1]},\"o\":{\"a\":0,\"k\":100},\"w\":{\"a\":0,\"k\":4},\"lc\":2,\"lj\":2}]}]}\"\"\"\nlet shotLottieAnim = loadLottie(shotLottie)\ndiscard", imports: @["retroui/lottie"])
  widgetBox.add Example(name: "sprites", title: "game: sprites, a game's screen", about: "`gameScreen(w, h)` is a game's own pixels made as big as whole pixels allow; `gameSteps()` its logic 60 times a second whatever the display; `held`, `pressed` and `pad()` the keys and game controllers; `drawSprites` a sheet's frames -- turned, mirrored, tinted, faded, by depth -- in one batch; `drawTiles`, `moveBy`, `Particles`, `follow`.", part: "Feeds, games and animation", w: 320, h: 190, code: "discard gameScreen(80, 45, color(16, 20, 36))\ndrawSprites(shotSheet, [Sprite(x: 10, y: 15), Sprite(x: 32, y: 10, frame: 1, angle: 0.5),\n                        Sprite(x: 54, y: 18, tint: color(255, 120, 120, 255))])", decls: "let shotSheet = block:\n  let b = newBitmap(32, 16)\n  for y in 0 ..< 16:\n    for x in 0 ..< 32:\n      let dx = float(x mod 16) - 7.5\n      let dy = float(y) - 7.5\n      if dx * dx + dy * dy < 49: b.px[y * 32 + x] = if x < 16: 0xFFF0C040'u32 else: 0xFF50A0F0'u32\n  changed(b)\n  spriteSheet(b, 16, 16)", imports: @["retroui/game"])
  widgetBox.add Example(name: "codesread", title: "qrRead, barcodeRead, barcodeBitmap, scannerView", about: "Codes read from a picture: `qrRead` the QR codes in it (turned, in perspective, a little damaged: mended by their error correction), `barcodeRead` barcodes -- EAN-13, UPC-A, EAN-8, Code 128, Code 39 -- across it, down it or upside down (`retroui/barcode`, which makes them too: `barcodeBitmap`). `scannerView` (`retroui/scanner`) is the camera with a guide, reading both a few times a second on a worker and handing back each code once.", part: "Sound and video", w: 320, h: 130, code: "drawBitmap(canvas(ean.w, ean.h), ean)\nlabel eanRead", decls: "let ean = barcodeBitmap(bcEan13, \"4006381333931\", module = 2, height = 60)\nlet eanRead = \"Read: \" & barcodeRead(ean)[0].text    # (read once: not every frame)", imports: @["retroui/barcode"])
  widgetBox.add Example(name: "animation", title: "animation (animated GIFs)", about: "The frames of `loadGif` played round and round, each for its delay. The app wakes only when the next frame is due.", part: "Sound and video", w: 300, h: 70, code: "row:\n  animation(gifFrames, height = 48)\n  label \"An animated GIF\"", decls: "let gifFrames = loadGif(readFile(\"examples/assets/pattern.gif\"))", imports: @[])
  widgetBox.add Example(name: "videoview", title: "videoView", about: "A video with play, pause, a position bar and the time: a file or a web address (HLS where the system plays it), played by the system's own player and drawn by the kit in the window -- Media Foundation on Windows, AVFoundation on macOS and iOS, GStreamer on Linux, Android's VideoView. Space plays and pauses. `videoFullScreen(key, true)` gives it the whole screen: on Android the phone turned on its side, the system's bars out of the way. On Android the player lies under the app's picture (0.99.3): shown over the app's drawing its place is left clear and the app's menus and dialogs are drawn over it, it stays playing; `under = true` puts it under the drawing -- a caption, a play button, a fade of the app's drawn on it -- the same player, going from one to the other. A stream's own `headers` (User-Agent, Referer) go with each request; `preloadVideo` opens one ahead, paused and unseen; `videoTracks`, `chooseVideoTrack`, `videoTextOff` and `videoCue` -- its sounds and subtitles, and the subtitles' words now -- where the system's player says (AVFoundation on macOS and iOS; on Android `retro_exoplayer`'s `streamView`) (0.99.4).", part: "Sound and video", w: 420, h: 280, code: "videoView(movie, height = 260)", decls: "let movie = getHomeDir() / \"Videos\" / \"Harbour.avi\"", imports: @["std/os"])
  widgetBox.add Example(name: "cameraview", title: "cameraView", about: "The camera's live picture in the window, drawn by the kit under its menus and dialogs, through the system's own API (Video4Linux, Media Foundation, AVFoundation, Camera2; getUserMedia in a web page): photos, videos of it, and sound recorded from the microphone. On an Android phone the picture stands up as the phone is held, a photo is the sensor's whole size, two fingers zoom and a tap focuses; `cameraCaps` says what the camera lets the app set.", part: "Sound and video", w: 420, h: 300, code: "let cam = cameraView(height = 240)\nrow:\n  if button(\"&Photo\"): cameraPhoto(\"\", \"photo.jpg\")\n  if button(if cam.recording: \"&Stop\" else: \"&Record\"):\n    if cam.recording: cameraStop() else: cameraRecord(\"\", \"clip.mp4\")", decls: "var\n  clip = \"\"", imports: @["retroui/capture"])
  widgetBox.add Example(name: "nowplaying", title: "setNowPlaying, mediaKeys", about: "What the app plays, shown where the system shows it -- the lock screen, the notification shade, the taskbar's media flyout, the menu bar's Now Playing, the desktop's media applet, the browser's media hub -- and what the user presses there and on media keys, handed to the app (MPRIS, the System Media Transport Controls, MPNowPlayingInfoCenter, a MediaSession, the browser's Media Session). Call it every frame: the system is told only what changed.", part: "Sound and video", w: 420, h: 80, code: "setNowPlaying(NowPlaying(title: \"Morning bell\", artist: \"Retro\", playing: true,\n                         positionMs: 12_000, durationMs: 95_000, canNext: true))\nfor k in mediaKeys():\n  if k.key == mkPlayPause: discard", decls: "", imports: @["retroui/mediasession"])
  widgetBox.add Example(name: "othersessions", title: "mediaSessions: what the other apps play", about: "The media sessions of the other apps -- a music app, a podcast, a video in a browser -- each with what plays (`title`, `artist`, `album`), where it is, whether it plays and the buttons it takes: `pressSession(s, mkPlayPause)` presses one, `pressSessionAction` one of its own (a like, a shuffle), `sessionArt` gives its picture's bytes (from an address, or the notification's, when the session gives none). Its own volume: `volume`, `volumeMax`, `setSessionVolume`; the playing app's icon: `sessionAppIcon`; its own buttons' icons: `sessionActionIcon`; the app brought up: `openSessionApp`; where it is between reads: `sessionPositionNow` (from its `speed` and `readAt`). Android: the user gives the app \"Notification access\" (`canSeeSessions`, `askToSeeSessions`; `retroapk --media-sessions`, added by itself); Linux and BSD: the MPRIS players on the session bus. Ask once a second: a position goes on by itself while it plays.", part: "Sound and video", w: 420, h: 80, code: "for s in mediaSessions():\n  if s.playing and s.canPause: pressSession(s, mkPause)\n  discard sessionPositionNow(s)", decls: "", imports: @["retroui/mediasession"])
  widgetBox.add Example(name: "audioview", title: "audioView", about: "A sound file or a web address to play: its name (or `title`), play and pause, a position bar and the time (MP3, AAC, OGG, FLAC, WAV where the system plays them), at any `speed` (0.5 to 3, a voice keeping its pitch). `seekVideo` and `playVideo` move and start it from the app -- where a podcast was left, the media keys. It plays on when the app stops drawing it, and on Android and iOS with the app in the background.", part: "Sound and video", w: 420, h: 140, code: "audioView(song, height = 120, speed = 1.5, title = \"Morning bell\")", decls: "let song = getHomeDir() / \"Music\" / \"Morning bell.ogg\"", imports: @["std/os"])
  widgetBox.add Example(name: "audioplayer", title: "audioPlayer", about: "A sound played with nothing drawn, for an app that draws its own player (a music app's Now Playing): called every frame for what plays, it returns where it is -- playing, `ended` in the frame it ended, the position, the length, why it cannot play. `playVideo`, `seekVideo` and `closeVideo` take its `key`; a new path for the same key plays the next song. `setPlayerVolume` sets its volume (a fade, a song's ReplayGain); `setPlayerEqualizer` its 10 bands (`EqualizerBands`, dB), where `playerEqualizer()` says there is one (Android, GStreamer). It plays on in the background as `audioView` does; with `setNowPlaying` and `mediaKeys` the lock screen shows it and works it. `musicAccess` and `askMusicAccess`: an Android app asks the user for the music on the phone; `musicFolders`: where music is kept. Each file's title, artist, album, cover and length: `retroui/audiotags`.", part: "Sound and video", w: 420, h: 60, code: "let ev = audioPlayer(getHomeDir() / \"Music\" / \"Morning bell.ogg\", \"music\")\nsetPlayerVolume(\"music\", 0.8)\nsetPlayerEqualizer(\"music\", [4.0, 3, 0, 0, 0, 0, 0, 2, 3, 4])\nlabel(if ev.playing: \"playing\" else: \"paused\")", decls: "discard", imports: @["std/os"])
  widgetBox.add Example(name: "speedlog", title: "speedLog: how the app runs, in one text to send", about: "`speedLog()` (`retroui/speedlog`): Record, use the app, Stop, then Copy or Share one text -- the device and how it draws, the memory as it went, each page's frames at rest, with a finger down and gliding, each touch, the kit's calls into the system (how many a second), the allocations, and FINDINGS in plain words (SLOW, STUTTERS, GOOD). `speedLogNote(line)` puts the app's own lines in it -- at its top, or as it records with the second; `startSpeedLog`, `stopSpeedLog` and `speedLogText` make a control of the app's own; `speedLogGesture` opens the log's control over any page (two fingers held still two seconds, or Ctrl+Alt+Shift+L).", part: "The system's features", w: 420, h: 60, code: "speedLog()", decls: "", imports: @["retroui/speedlog"])
  widgetBox.add Example(name: "notify", title: "notify, share, haptic", about: "Tell the user outside the window (`notify`: the system's notification; `setBadge`: the count on the app's icon), offer something to other apps (`share`: a share sheet, a share menu, Web Share), a tap felt (`haptic`), a buzz (`vibrate`). False where the system has none: the example falls back to a toast and the clipboard.", part: "The system's features", w: 420, h: 70, code: "row:\n  if button(\"&Notify\"):\n    if not notify(\"Order 1042\", \"Ready at the counter\", tag = \"orders\"):\n      toast(\"Order 1042 is ready\")\n  if button(\"&Share\"):\n    if not share(text = \"Order 1042\", url = \"https://example.com/o/1042\"):\n      putClipboardText(\"https://example.com/o/1042\")\n  if button(\"&Tap\"): haptic(hSuccess)\n  if button(\"&Attention\"): requestAttention()", decls: "", imports: @["retroui/system"])
  widgetBox.add Example(name: "device", title: "takeLink, askUnlock, motion, pictureInPicture, the store", about: "The device past the window (`retroui/device`): `takeLink` the link that opened the app (`retroapk --links:myapp`, `retroios --links`), `singleInstance` one copy at a time on desktops (another hands it what it was opened with), `registerLinks` on Linux and Windows; `askUnlock` and `unlockAnswer` the system's fingerprint, face or PIN sheet; `motion`, `shaken` and `glassTilt` the motion sensors; `pictureInPicture` (`retroapk --pip`); `dragToApps` and `droppedFromApps` drag and drop with the app beside it; `storeStart`, `storeProducts`, `storeBuy`, `storeEvent`, `storeFinish`, `storeOwned` purchases (Google Play's billing library the app brings, StoreKit). examples/androidapis.nim tries each.", part: "The system's features", w: 380, h: 90, code: "if button(\"Show the &Secret\"): discard askUnlock(\"To show the secret\")\nif unlockAnswer() == laOk: label \"The secret: 42\"", decls: "", imports: @["retroui/device"])
  widgetBox.add Example(name: "appstate", title: "keepState, restoreState, NIF, persistent collections", about: "An app's state kept across its ends (`retroui/appstate`): `restoreState(name, default)` at the start, `keepState(name, v)` in the frame -- written as NIF when the app goes to the background or ends, so a phone that ended it meanwhile brings the user back where they were. `toNif`, `fromNif`, `saveNif`, `loadNif` (`retroui/nif`) write and read any value as NIF, Nim's own format. `PVec`, `PMap`, `PSet`, `Rope`, `PBox` (`retroui/persist`): collections whose versions share what they didn't change -- undo steps, last frame's list -- and `diff` finds what changed in a few steps.", part: "The system's features", w: 380, h: 90, code: "label \"(nothing to see: the state is kept as NIF)\"", decls: "", imports: @[])
  widgetBox.add Example(name: "location", title: "location, speak", about: "Where the device is (`location`: `psWaiting` until the first fix, the user asked the first time; `stopLocation` when done) and words said aloud with the system's voice (`speak`, `stopSpeaking`, `speaking`).", part: "The system's features", w: 420, h: 90, code: "row:\n  if button(\"&Where am I?\"): sysPlace = true\n  if button(\"S&peak\"): speak(\"Your order is ready\")\n  if button(\"Sto&p\"): stopSpeaking()\nif sysPlace:\n  let p = location()\n  label(case p.state\n        of psOk: \"At \" & $p.lat & \", \" & $p.lon\n        of psWaiting: \"Looking...\"\n        of psDenied: \"The place was not allowed.\"\n        of psNone: \"No place on this device.\")", decls: "var sysPlace = false", imports: @["retroui/system"])
  widgetBox.add Example(name: "deviceinfo", title: "deviceInfo, setOpenAtLogin", about: "The device in one call (`deviceInfo`: its name, system, language, battery, dark look, network, cores), the app started with the computer (`setOpenAtLogin`: Windows' Run key, a launch agent, an autostart entry), `online`, `systemLanguage`, `battery`, `revealFile`.", part: "The system's features", w: 420, h: 160, code: "let d = deviceInfo()\nfactList({\"Device\": d.name, \"System\": d.system, \"Language\": d.language,\n          \"Network\": (if d.online: \"connected\" else: \"offline\")})\nvar atLogin = openAtLogin(\"Shop\")\nif toggle(\"Start with the &computer\", atLogin): setOpenAtLogin(atLogin, \"Shop\")", decls: "", imports: @["retroui/system"])
  widgetBox.add Example(name: "secrets", title: "saveSecret, loadSecret", about: "Small secrets -- a sign-in's tokens, an API's key -- kept where other users and programs cannot read them: DPAPI on Windows, the keychain on macOS, the desktop's keyring on Linux, a sealed file on phones, WebCrypto in a web page.", part: "The system's features", w: 420, h: 70, code: "row:\n  if button(\"&Keep the key\"): sysSaid = $saveSecret(\"Shop\", \"api key\", \"k-1042\")\n  if button(\"&Read it\"): sysSaid = loadSecret(\"Shop\", \"api key\")\n  if button(\"&Forget it\"): deleteSecret(\"Shop\", \"api key\")\nlabel sysSaid", decls: "var sysSaid = \"\"", imports: @["retroui/secrets"])
  widgetBox.add Example(name: "updates", title: "checkForUpdate, downloadUpdate, installUpdate", about: "Updates inside the app: the update file you publish, its signature checked (Ed25519) with the public key built into the app, the file for this system downloaded and its SHA-256 checked, then installed (`restartApp`). `retrokit update-key` makes the key, `retrokit update-sign update.json` signs each release. It waits for the network: on a thread of its own, or at a moment the app may wait.", part: "The system's features", w: 420, h: 70, code: "if button(\"Check for &updates\"):\n  let u = checkForUpdate(\"https://example.com/shop/update.json\", \"01VFThQl2gEEkWYqnvsvw+bbRTD59hQ2SAdg6kBwDjU=\", \"1.2.0\")\n  if u.available:\n    let file = downloadUpdate(u)\n    if installUpdate(file): restartApp()\n  else: updateSaid = if u.error.len > 0: u.error else: \"This is the newest.\"\nlabel updateSaid", decls: "var updateSaid = \"\"", imports: @["retroui/update"])

{.pop.}
