## What the web knows of the track that plays: its lyrics, line by line with
## their times (LRCLIB, lrclib.net), and its artist's songs (Apple's iTunes
## Search). Asked off the frame, only when the user turned it on: the track's
## title and artist go to those two services, nothing else.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, json, locks, algorithm]
import retroui/[http, offframe]

type
  LyricLine* = object
    ms*: int               ## when it is sung (-1: the lyrics have no times)
    text*: string

  Lyrics* = object
    key*: string           ## the track they were asked for
    found*: bool
    timed*: bool           ## the lines have their times
    lines*: seq[LyricLine]
    error*: string         ## why none came ("" when the service answered)

  Song* = object
    title*, album*, year*: string
    art*: string           ## its cover, a small picture's bytes ("" none)

  Artist* = object
    key*: string           ## the artist asked for
    found*: bool
    name*, genre*: string
    songs*: seq[Song]
    error*: string

proc tidy*(s: string): string =
  ## A title as a lookup wants it: what stands in brackets left out ("(Official Video)",
  ## "[Lyrics]"), and what follows a bar.
  var depth = 0
  var kept = newStringOfCap(s.len)
  for ch in s:
    if ch in {'(', '['}: inc depth
    elif ch in {')', ']'}: depth = max(0, depth - 1)
    elif depth == 0: kept.add ch
  let bar = kept.find('|')
  if bar > 0: kept.setLen bar
  let words = kept.splitWhitespace.join(" ")
  if words.len > 0: words else: s.strip

proc whoAndWhat*(artist, title: string): tuple[artist, title: string] =
  ## The artist and the title to look up. A video's title is often "Artist - Title", its
  ## "artist" the channel: then the title's two halves are taken.
  let t = tidy(title)
  for sep in [" - ", " – ", " — "]:
    let i = t.find(sep)
    if i > 0 and i + sep.len < t.len:
      return (t[0 ..< i].strip, t[i + sep.len .. ^1].strip)
  result = (tidy(artist), t)
  for tail in [" - Topic", "VEVO"]:
    if result.artist.endsWith(tail): result.artist.setLen result.artist.len - tail.len
  result.artist = result.artist.strip

proc parseLrc*(text: string): seq[LyricLine] =
  ## An LRC file's lines: "[mm:ss.xx] words" (several times before one line: one each).
  for raw in text.splitLines:
    var line = raw
    var times: seq[int]
    while line.len > 0 and line[0] == '[':
      let close = line.find(']')
      if close < 0: break
      let tag = line[1 ..< close]
      line = line[close + 1 .. ^1]
      let colon = tag.find(':')
      if colon <= 0 or not tag[0].isDigit: continue      # ("[ar:...]": a tag, not a time)
      try:
        let mins = parseInt(tag[0 ..< colon])
        let secs = parseFloat(tag[colon + 1 .. ^1].replace(',', '.'))
        times.add mins * 60_000 + int(secs * 1000)
      except ValueError: discard
    let words = line.strip
    for ms in times: result.add LyricLine(ms: ms, text: words)
  result.sort(proc (a, b: LyricLine): int = cmp(a.ms, b.ms))

proc lineAt*(l: Lyrics; ms: int): int =
  ## The line sung at `ms`: the last whose time has come (-1 before the first, or untimed).
  result = -1
  if not l.timed: return
  for i, ln in l.lines:
    if ln.ms <= ms: result = i
    else: break

proc lyricsFrom*(body: string; durMs: int): Lyrics =
  ## LRCLIB's answer to a search (a list of tracks): the one with timed lyrics nearest the
  ## track's length, else one with plain lyrics.
  let j = try: parseJson(body) except CatchableError: newJArray()
  if j.kind != JArray: return
  var best: JsonNode = nil
  var bestOff = int.high
  var plain: JsonNode = nil
  for item in j:
    if item.kind != JObject: continue
    let synced = item{"syncedLyrics"}.getStr
    if synced.len > 0:
      let off = if durMs > 0: abs(int(item{"duration"}.getFloat * 1000) - durMs) else: 0
      if off < bestOff:
        bestOff = off
        best = item
    elif plain == nil and item{"plainLyrics"}.getStr.len > 0: plain = item
  if best != nil and (durMs <= 0 or bestOff <= 12_000 or plain == nil):
    result.lines = parseLrc(best{"syncedLyrics"}.getStr)
    result.timed = result.lines.len > 0
  if result.lines.len == 0 and (plain != nil or best != nil):
    let src = if plain != nil: plain else: best
    for ln in src{"plainLyrics"}.getStr.splitLines: result.lines.add LyricLine(ms: -1, text: ln.strip)
  result.found = result.lines.len > 0

proc artistFrom*(body: string; most = 5): Artist =
  ## iTunes Search's answer (songs by an artist): the artist's name and kind of music, and
  ## its songs, each title once.
  let j = try: parseJson(body) except CatchableError: newJObject()
  var seen: seq[string]
  let list = j{"results"}
  if list == nil or list.kind != JArray: return
  for item in list:
    if item.kind != JObject or item{"kind"}.getStr != "song": continue
    let title = item{"trackName"}.getStr
    let low = tidy(title).toLowerAscii
    if title.len == 0 or low in seen: continue
    seen.add low
    if result.name.len == 0:
      result.name = item{"artistName"}.getStr
      result.genre = item{"primaryGenreName"}.getStr
    let date = item{"releaseDate"}.getStr
    result.songs.add Song(title: title, album: item{"collectionName"}.getStr,
                          year: (if date.len >= 4: date[0 .. 3] else: ""),
                          art: item{"artworkUrl100"}.getStr)       # (its address, until fetched)
    if result.songs.len >= most: break
  result.found = result.songs.len > 0

# ---- asked off the frame, taken when they come ------------------------------------------------

var
  lock: Lock
  lyricsCame: seq[Lyrics]
  artistsCame: seq[Artist]
initLock(lock)

const Agent = {"User-Agent": "NowPlaying"}

proc askLyrics*(key, artist, title: string; durMs: int) =
  ## The lyrics of a track, asked for: `takeLyrics` gives them (found or not) under `key`.
  let who = whoAndWhat(artist, title)
  offFrame("web: lyrics", proc () =
    {.cast(gcsafe).}:
      var res = Lyrics(key: key)
      var r = httpRequest("GET", "https://lrclib.net/api/search?track_name=" & urlEncode(who.title) &
                          "&artist_name=" & urlEncode(who.artist), Agent, timeoutSec = 12)
      if r.ok:
        res = lyricsFrom(r.body, durMs)
        if not res.found:
          # (the artist's name may be the channel's: the two together, as words)
          r = httpRequest("GET", "https://lrclib.net/api/search?q=" &
                          urlEncode(who.artist & " " & who.title), Agent, timeoutSec = 12)
          if r.ok: res = lyricsFrom(r.body, durMs)
        res.key = key
      if not r.ok: res.error = if r.status == 0: "No answer from lrclib.net" else: "lrclib.net: " & $r.status
      withLock lock: lyricsCame.add move(res))

proc askArtist*(key, artist, title: string) =
  ## An artist's songs, asked for: `takeArtists` gives them under `key`.
  let who = whoAndWhat(artist, title)
  offFrame("web: artist", proc () =
    {.cast(gcsafe).}:
      var res = Artist(key: key)
      let r = httpRequest("GET", "https://itunes.apple.com/search?media=music&entity=song" &
                          "&attribute=artistTerm&limit=25&term=" & urlEncode(who.artist), Agent,
                          timeoutSec = 12)
      if r.ok:
        res = artistFrom(r.body)
        res.key = key
        for s in res.songs.mitems:
          # (each song's cover: a small picture)
          let url = s.art
          s.art = ""
          if url.startsWith("https://"):
            let p = httpRequest("GET", url, Agent, timeoutSec = 8)
            if p.ok: s.art = p.body
      else:
        res.error = if r.status == 0: "No answer from Apple" else: "iTunes Search: " & $r.status
      withLock lock: artistsCame.add move(res))

proc takeLyrics*(): seq[Lyrics] =
  withLock lock: swap(result, lyricsCame)

proc takeArtists*(): seq[Artist] =
  withLock lock: swap(result, artistsCame)
