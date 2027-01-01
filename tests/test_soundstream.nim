## (0.99.62) Sound as it comes and goes, `retroui/soundstream`: samples written and read whole, a reader that is late, a hole
## in what is written, closing while it runs. Through ALSA's own devices made of a few lines ("null", a file), so no sound
## card is needed; where the system has no ALSA, a stream that says why it has no sound.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, monotimes, times]
when defined(linux) and not defined(android):
  # (before ALSA is loaded: its devices for this test)
  let dir = getTempDir() / "retro-soundstream"
  createDir(dir)
  let conf = dir / "asound.conf"
  let heard = dir / "heard.raw"
  let spoken = dir / "spoken.raw"
  block:
    var s = newString(48000 * 2 * 4)
    for i in 0 ..< s.len div 2:
      let v = int16((i mod 2000) - 1000)
      copyMem(addr s[i * 2], unsafeAddr v, 2)
    writeFile(spoken, s)
    writeFile(heard, "")
    writeFile(conf, "pcm.test {\n  type file\n  slave.pcm { type null }\n  file \"" & heard &
      "\"\n  format \"raw\"\n}\npcm.spoken {\n  type file\n  slave.pcm { type null }\n  file \"/dev/null\"\n  infile \"" & spoken &
      "\"\n  format \"raw\"\n}\n")
  putEnv("ALSA_CONFIG_PATH", conf)
  putEnv("RETRO_SOUND_STREAM", "alsa")
  putEnv("RETRO_ALSA_DEVICE", "spoken")
import retroui/soundstream

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

let none: SoundStream = nil
var few: array[480, int16]
check none.read(few) == 0 and none.write(few) == 0 and none.available == 0 and not none.ready, "no stream at all: nothing, no fault"
none.close()

let mic = openMicrophone(48000, 1)
if mic.error.len > 0:
  check mic.read(few) == 0 and not mic.ready, "no microphone here: it says so (" & mic.error & ")"
  mic.close()
  let sp = openSpeaker()
  if sp.error.len > 0:
    check sp.write(few) in 0 .. 480 and not sp.ready, "... nor speakers"
  sp.close()
  sp.close()
else:
  check mic.ready and mic.device.len > 0, "a microphone: " & mic.device
  check mic.write(few) == 0, "... is not written to"
  check mic.waitFor(480, 3000), "its sound comes"
  doAssert mic.read(few) == 480
  when defined(linux) and not defined(android):
    # (the file's own saw: each sample one more than the last; at the file's end ALSA gives its last piece twice)
    var steps = 0
    for i in 1 ..< few.len:
      if few[i] == few[i - 1] + 1 or few[i] == few[i - 1] - 1999 or few[i - 1] == 999: inc steps
    check steps == few.len - 1, "... sample by sample as it was spoken"
  check mic.level in 0.0 .. 1.0 and mic.frames >= 480, "... its level, its clock"
  var f: array[480, float32]
  doAssert mic.waitFor(480, 3000)
  check mic.read(f) == 480 and max(f) <= 1 and min(f) >= -1, "... as numbers from -1 to 1"
  # a reader that is late: on from what is still kept, and told how much went
  for _ in 1 .. 150:
    if mic.frames <= 200_000: sleep(10)
  if mic.frames > 200_000:          # (the "null" device runs as fast as it can)
    doAssert mic.read(few) == 480
    check mic.lost > 0, "read late: what was too old let go of: " & $mic.lost & " frames"
  mic.close()
  mic.close()
  check not mic.ready and mic.read(few) == 0, "closed: silent, twice is once"

  when defined(linux) and not defined(android): putEnv("RETRO_ALSA_DEVICE", "test")
  let sp = openSpeaker(48000, 2, latencyMs = 40)
  if sp.error.len == 0:
    var tone: array[2 * 4800, int16]
    for i in 0 ..< 4800:
      tone[i * 2] = int16(i mod 1000 + 1)
      tone[i * 2 + 1] = -int16(i mod 1000 + 1)
    check sp.write(tone) == 4800 and sp.read(few) == 0, "speakers take what is written"
    let t0 = getMonoTime()
    while sp.queued > 0 and (getMonoTime() - t0).inMilliseconds < 3000: sleep(1)
    check sp.queued == 0, "... and play it"
    for _ in 1 .. 1000:
      if sp.lost == 0: sleep(1)
    check sp.lost > 0, "nothing more written: silence, counted"
    var loud = [2'f32, -3, NaN.float32, 0.5]
    check sp.write(loud) == 2, "too loud a number is cut, one that is none silence"
    sp.close()
    when defined(linux) and not defined(android):
      let raw = readFile(heard)
      var at = -1
      for i in 0 ..< raw.len div 4:
        var l, r: int16
        copyMem(addr l, unsafeAddr raw[i * 4], 2)
        copyMem(addr r, unsafeAddr raw[i * 4 + 2], 2)
        if l == 1 and r == -1:
          at = i
          break
      doAssert at >= 0, "the sound did not reach the device"
      for k in 0 ..< 4800:
        var l, r: int16
        copyMem(addr l, unsafeAddr raw[(at + k) * 4], 2)
        copyMem(addr r, unsafeAddr raw[(at + k) * 4 + 2], 2)
        doAssert l == int16(k mod 1000 + 1) and r == -l, "frame " & $k
      check true, "the device was given every sample, in order"
  when defined(linux) and not defined(android): putEnv("RETRO_ALSA_DEVICE", "spoken")
  # opened and closed while they run, many times
  for _ in 1 .. 20:
    let a = openMicrophone(16000, 1, latencyMs = 10)
    let b = openSpeaker(16000, 1, latencyMs = 10)
    discard b.write(few)
    discard a.read(few)
    a.close()
    b.close()
  check true, "opened and closed twenty times"

when defined(linux) and not defined(android): removeDir(dir)
echo "test_soundstream: ", passed, " ok"
