## The kinds of file an app says it opens, written the way each system reads them (0.99.59): the
## packagers' `--opens:TYPES`. The app is then in the file manager's "Open With", and on a phone in the
## other apps' share sheets; what was opened comes as `sharedIn` (`retroui/system`) on a phone and in a
## page, as `openedFiles` (`retroui/shell`) on a desktop.
##
## ```sh
## retrokit linux notes --opens:text/plain,.rnote      # MimeType= in its menu entry, its own kind's glob
## retrokit mac notes --opens:text/plain,.rnote        # CFBundleDocumentTypes
## retrokit msix notes.exe --opens:text/plain,.rnote   # a file type association
## retroios notes.nim --opens:image/*                  # "Open in Notes" in the share sheet
## retrokit web notes.nim --opens:.rnote --share-target:image/*,text/plain
## ```
##
## A kind is a MIME type (`application/pdf`), a family of them (`image/*`), everything (`*/*`), or an
## ending of the app's own (`.rnote`).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/strutils

type OpenKind* = object
  ## One kind of file an app opens.
  mime*: string          ## "image/png"; of the app's own: "application/x-notes-rnote"
  exts*: seq[string]     ## its endings, no dot: @["jpg", "jpeg"]
  uti*: string           ## Apple's name of it: "public.png"
  own*: bool             ## the app's own (`.rnote`): told to the system with it

const Known = [
  # (MIME type, endings, Apple's name)
  ("image/png", "png", "public.png"), ("image/jpeg", "jpg jpeg", "public.jpeg"),
  ("image/gif", "gif", "com.compuserve.gif"), ("image/webp", "webp", "org.webmproject.webp"),
  ("image/bmp", "bmp", "com.microsoft.bmp"), ("image/tiff", "tif tiff", "public.tiff"),
  ("image/heic", "heic", "public.heic"), ("image/avif", "avif", "public.avif"),
  ("image/svg+xml", "svg", "public.svg-image"), ("image/vnd.adobe.photoshop", "psd", "com.adobe.photoshop-image"),
  ("audio/mpeg", "mp3", "public.mp3"), ("audio/mp4", "m4a", "public.mpeg-4-audio"),
  ("audio/flac", "flac", "org.xiph.flac"), ("audio/ogg", "ogg oga opus", "org.xiph.ogg-audio"),
  ("audio/wav", "wav", "com.microsoft.waveform-audio"), ("audio/aac", "aac", "public.aac-audio"),
  ("audio/x-mpegurl", "m3u m3u8", "public.m3u-playlist"),
  ("video/mp4", "mp4 m4v", "public.mpeg-4"), ("video/quicktime", "mov", "com.apple.quicktime-movie"),
  ("video/x-matroska", "mkv", "org.matroska.mkv"), ("video/webm", "webm", "org.webmproject.webm"),
  ("video/x-msvideo", "avi", "public.avi"), ("video/mp2t", "ts", "public.mpeg-2-transport-stream"),
  ("text/plain", "txt", "public.plain-text"), ("text/markdown", "md markdown", "net.daringfireball.markdown"),
  ("text/csv", "csv", "public.comma-separated-values-text"), ("text/html", "html htm", "public.html"),
  ("text/calendar", "ics", "com.apple.ical.ics"), ("text/vcard", "vcf", "public.vcard"),
  ("application/pdf", "pdf", "com.adobe.pdf"), ("application/epub+zip", "epub", "org.idpf.epub-container"),
  ("application/json", "json", "public.json"), ("application/xml", "xml", "public.xml"),
  ("application/rtf", "rtf", "public.rtf"), ("application/zip", "zip", "public.zip-archive"),
  ("application/vnd.openxmlformats-officedocument.wordprocessingml.document", "docx",
   "org.openxmlformats.wordprocessingml.document"),
  ("application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", "xlsx",
   "org.openxmlformats.spreadsheetml.sheet"),
  ("application/vnd.openxmlformats-officedocument.presentationml.presentation", "pptx",
   "org.openxmlformats.presentationml.presentation"),
  ("application/vnd.oasis.opendocument.text", "odt", "org.oasis-open.opendocument.text"),
  ("application/vnd.android.package-archive", "apk", "com.android.package-archive")]

proc plain(s: string): string =
  ## (an app's id as a part of a name: small letters and digits)
  for c in s.toLowerAscii:
    if c in {'a'..'z', '0'..'9'}: result.add c
  if result.len == 0: result = "app"

proc xml(s: string): string =
  s.multiReplace(("&", "&amp;"), ("<", "&lt;"), (">", "&gt;"), ("\"", "&quot;"))

proc openKinds*(list, id: string): seq[OpenKind] =
  ## The kinds `list` names ("image/*,application/pdf,.rnote"), a family as each of its own; `id`: the
  ## app's, for the names of its own kinds. Raises `ValueError` for what is no kind.
  proc add(all: var seq[OpenKind]; k: OpenKind) =
    for a in all:
      if a.mime == k.mime: return
    system.add(all, k)
  for part in list.split(','):
    let t = part.strip.toLowerAscii
    if t.len == 0: continue
    if t[0] == '.':
      let e = t[1 .. ^1]
      if e.len == 0 or not e.allCharsInSet({'a'..'z', '0'..'9', '-', '_', '+'}):
        raise newException(ValueError, "\"" & part.strip & "\" is no ending: .rnote, small letters and digits")
      result.add OpenKind(mime: "application/x-" & id.plain & "-" & e, exts: @[e], uti: "org.retroui." & id.plain & "." & e,
                          own: true)
    elif t in ["*/*", "application/octet-stream"]:
      result.add OpenKind(mime: "application/octet-stream", uti: "public.data")
    elif t.count('/') != 1 or t.startsWith("/") or t.endsWith("/"):
      raise newException(ValueError, "\"" & part.strip & "\" is no kind of file: application/pdf, image/*, .rnote")
    elif t.endsWith("/*"):
      for (m, e, u) in Known:
        if m.startsWith(t[0 .. ^2]): result.add OpenKind(mime: m, exts: e.splitWhitespace, uti: u)
    else:
      var k = OpenKind(mime: t)
      for (m, e, u) in Known:
        if m == t: k = OpenKind(mime: m, exts: e.splitWhitespace, uti: u)
      result.add k

proc macDocTypes*(kinds: openArray[OpenKind]; name: string): string =
  ## An Info.plist's lines (macOS, iOS): `CFBundleDocumentTypes`, and the app's own kinds told to the
  ## system (`UTExportedTypeDeclarations`). Kinds Apple has no name for are left out.
  var types, own = ""
  proc one(utis: seq[string]; rank: string): string =
    if utis.len == 0: return
    result = "\t\t<dict>\n\t\t\t<key>CFBundleTypeName</key><string>" & xml(name) & "</string>\n" &
      "\t\t\t<key>CFBundleTypeRole</key><string>Editor</string>\n" &
      "\t\t\t<key>LSHandlerRank</key><string>" & rank & "</string>\n\t\t\t<key>LSItemContentTypes</key>\n\t\t\t<array>"
    for u in utis: result.add "<string>" & xml(u) & "</string>"
    result.add "</array>\n\t\t</dict>\n"
  var ours, others: seq[string]
  for k in kinds:
    if k.uti.len == 0: continue
    if k.own:
      ours.add k.uti
      own.add "\t\t<dict>\n\t\t\t<key>UTTypeIdentifier</key><string>" & xml(k.uti) & "</string>\n" &
        "\t\t\t<key>UTTypeDescription</key><string>" & xml(name) & "</string>\n" &
        "\t\t\t<key>UTTypeConformsTo</key><array><string>public.data</string><string>public.content</string></array>\n" &
        "\t\t\t<key>UTTypeTagSpecification</key><dict><key>public.filename-extension</key><array><string>" &
        k.exts.join("</string><string>") & "</string></array></dict>\n\t\t</dict>\n"
    else: others.add k.uti
  types = one(ours, "Owner") & one(others, "Alternate")
  if types.len > 0: result = "\t<key>CFBundleDocumentTypes</key>\n\t<array>\n" & types & "\t</array>\n"
  if own.len > 0: result.add "\t<key>UTExportedTypeDeclarations</key>\n\t<array>\n" & own & "\t</array>\n"

proc desktopMimes*(kinds: openArray[OpenKind]): string =
  ## A Linux menu entry's `MimeType` line ("" for no kinds).
  if kinds.len == 0: return ""
  result = "MimeType="
  for k in kinds: result.add k.mime & ";"
  result.add "\n"

proc mimePackage*(kinds: openArray[OpenKind]; name: string): string =
  ## What a Linux desktop is told of the app's own kinds (/usr/share/mime/packages/ID.xml); "" when it
  ## has none.
  var own = ""
  for k in kinds:
    if not k.own: continue
    own.add "  <mime-type type=\"" & k.mime & "\">\n    <comment>" & xml(name) & "</comment>\n"
    for e in k.exts: own.add "    <glob pattern=\"*." & e & "\"/>\n"
    own.add "  </mime-type>\n"
  if own.len == 0: return ""
  "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n" &
    "<mime-info xmlns=\"http://www.freedesktop.org/standards/shared-mime-info\">\n" & own & "</mime-info>\n"

proc msixAssociation*(kinds: openArray[OpenKind]; id: string): string =
  ## A Windows package's file type association (an `Extension` of its manifest's `uap` names); "" for
  ## kinds without an ending.
  var exts: seq[string]
  for k in kinds:
    for e in k.exts:
      if e notin exts: exts.add e
  if exts.len == 0: return ""
  result = "<uap:Extension Category=\"windows.fileTypeAssociation\"><uap:FileTypeAssociation Name=\"" & id.plain &
    "\"><uap:SupportedFileTypes>"
  for e in exts: result.add "<uap:FileType>." & e & "</uap:FileType>"
  result.add "</uap:SupportedFileTypes></uap:FileTypeAssociation></uap:Extension>"

proc webOpens*(opens: openArray[OpenKind]; shares: string; id: string): string =
  ## A web app's manifest entries: `file_handlers` for `opens` (Chrome and Edge, the app installed) and
  ## `share_target` for `shares`, a list as `openKinds` takes (Chrome on Android, Edge); "" for none of both.
  var accept = ""
  for k in opens:
    if k.exts.len > 0:
      accept.add (if accept.len > 0: ", " else: "") & "\"" & k.mime & "\": [\"." & k.exts.join("\", \".") & "\"]"
  if accept.len > 0:
    result = ",\n  \"file_handlers\": [{ \"action\": \"./\", \"accept\": { " & accept & " } }]"
  if shares.strip.len > 0:
    var kinds: seq[string]
    for part in shares.split(','):
      let t = part.strip.toLowerAscii
      if t.len == 0: continue
      if t in ["*/*", "application/octet-stream"]: kinds.add "*/*"
      elif t.endsWith("/*"): kinds.add t
      else:
        for k in openKinds(t, id):
          if not k.own: kinds.add k.mime
          for e in k.exts: kinds.add "." & e
    # (a text or a link always; the files' form is read by the service worker, `sw.js`)
    result.add ",\n  \"share_target\": { \"action\": \"./shared\", \"method\": \"POST\", \"enctype\": \"multipart/form-data\"," &
      "\n    \"params\": { \"title\": \"title\", \"text\": \"text\", \"url\": \"url\", \"files\": [{ \"name\": \"files\", \"accept\": [\"" &
      kinds.join("\", \"") & "\"] }] } }"
