# Sound, video and the camera

Playing, streaming, recording, the camera and the microphone.

[The manual](README.md) · before: [Web and HTML](web-and-html.md) · next: [The system, the device, packages](system-and-packages.md)

On this page: [Sound and video](#sound-and-video) · [Camera and microphone](#camera-and-microphone)

## Sound and video

```nim
let ding = decodeWav(readFile("ding.wav"))       # WAV decoded by the kit
if button("&Ding"): discard playSound(ding)
discard playSound("music.mp3")                    # other formats: the system's player
tone(880, 150)                                    # a sound made on the spot
uiSound(usError)                                  # the toolkit's own sounds
let v = videoView("intro.mp4", height = dp(240))      # play / pause, position, time
audioView("https://example.com/ep12.mp3", speed = 1.5, title = "Episode 12")   # any speed
seekVideo("https://example.com/ep12.mp3", 754_000)   # where it was left (a key or the path)
discard videoView("https://example.com/live.m3u8")  # web addresses and streams (HLS)
discard videoView(url, headers = [("Referer", "https://example.com/")])   # a stream's own headers
preloadVideo(nextUrl, "next")                     # opened ahead, paused, not seen
for t in videoTracks(url): echo t.name            # its sounds and subtitles; videoCue: the words now
animation(spinner)        # spinner = loadGif(readFile("spinner.gif"))
```

**A stream's player**: `retro_exoplayer`'s `streamView(url, r)` is a stream's picture
alone in a place, for a TV's or a film's player that draws its own keys on it -- on Android
Media3's ExoPlayer with HLS, DASH and MPEG-TS, the stream's own headers, a broken stream tried
again, the sound's and the subtitles' tracks and the subtitles' words, a player opened ahead
(`streamPreload`), FFmpeg's sound decoders where the app brings them, its picture under the app's
drawing or drawn by the kit from the GPU; elsewhere the kit's `videoView`
(packages/retro_exoplayer/README.md). **Video as a picture for any player**: `videoSurface(key,
r)` (`retroui/videotexture`, Android) is the kit's texture with a Surface a player of another's
draws into (`org.retro.RetroMedia.surface(key)` in Java), drawn as the kit's own picture;
`drawPlayerVideo(key, player, r)` draws any AVPlayer's pictures on macOS and iOS.

The kit decodes WAV and makes tones itself and plays them through the
system's own audio, loaded only when the first sound plays; videos and the
other formats are played by the system's own player, and the kit draws
the video's pictures in the window itself, under its menus and dialogs:

| Platform | WAV, tones | MP3, OGG, AAC… | Video (`videoView`) |
|---|---|---|---|
| Linux, BSD, Termux:X11 | PulseAudio or ALSA | GStreamer, when installed | in the window (GStreamer) |
| Windows | waveOut | the system (MCI) | in the window (Media Foundation) |
| macOS, iOS | AudioQueue | AVAudioPlayer | in the window (AVFoundation) |
| Android | MediaPlayer | MediaPlayer | in the window (VideoView) |

Without a sound device, or a format the system cannot play, sounds are
quietly not heard; nothing waits or crashes. A sound of `audioView` plays
at any `speed` (0.5 to 3, a voice keeping its pitch: GStreamer's
scaletempo, Media Foundation, AVFoundation, Android's MediaPlayer, the
browser), and plays on when the app stops drawing it: in an Android app in
the background too, with the system's notification (a foreground service
retroapk declares for apps that use `audioView`, in the foreground from the
moment it is made, as Android 12 and later want), on iOS with
`UIBackgroundModes` audio (`retroios` adds it); `seekVideo` and
`playVideo` move and start it from the app. `videoInfo`, `videoFrameAt`
and `videoFrames` read a video's pictures; `beginVideo`, `addFrame` and
`finish` write an MP4; `videoSizeFor(900, 1800)` (0.99.63) is the largest
size of that shape the device's encoder takes, and what to give `beginVideo`
on a phone: many refuse a tall one of a size they take lying down.

On Linux a decoder that leaves its pictures in the GPU's memory (VA-API's) can hand them to the
window as they are (`setDmabufVideo()` from `retroui/videotexture`, or
`RETRO_DMABUF_VIDEO=1`): each a dma-buf read by OpenGL ES through EGL, copied by the GPU into the
picture drawn -- no copy through the processor, nothing sent to the GPU again. Opt in: it has not
run on a PC's GPU yet; a decoder that cannot, frames drawn by Vulkan or on the CPU show the
pictures GStreamer converts, as before (copied a word at a time now: a 1080p picture in a third
of the time). `dmabufPictures` counts the pictures read in place; the live check says
it with `RETRO_DMABUF_VIDEO=1` (BUILDING.md).

What the other apps play is `mediaSessions()` (`retroui/mediasession`): each
app's title, artist, album, where it is, whether it plays, and its buttons --
`pressSession(s, mkPlayPause)`, `pressSessionAction`, `sessionArt(s, 760)`, its cover as large as you show it -- and their volume
(`setSessionVolume`), the playing app's icon (`sessionAppIcon`), their own buttons' icons
(`sessionActionIcon`), the app brought up (`openSessionApp`), and where they are between reads
(`sessionPositionNow`, from their speed and when they were read). On
Android the user gives the app "Notification access" once (`canSeeSessions`,
`askToSeeSessions`; retroapk adds the listener); on Linux and BSD it reads the
MPRIS players.

**The system's media controls** (`retroui/mediasession`): what the app
plays shows on the lock screen, the notification shade, the taskbar's
media flyout, the menu bar's Now Playing or the desktop's media applet,
and their buttons and the keyboard's media keys come back to the app --
MPRIS on Linux and the BSDs, the System Media Transport Controls on
Windows, MPNowPlayingInfoCenter on macOS and iOS, a MediaSession on
Android:

```nim
setNowPlaying(NowPlaying(title: song.title, artist: song.artist, playing: playing,
                         positionMs: pos, durationMs: dur, canNext: true))
for k in mediaKeys():
  case k.key
  of mkPlayPause: playing = not playing
  of mkNext: nextSong()
  else: discard
```

A film that moves as a picture (`animation`): GIF, WebP or PNG. A long one (0.99.62):
`let a = openAnimated(readFile("long.gif"))` and `animation(a)` decode a picture at a time, the
memory of two and not of all; `next(a)`, `a.picture`, `a.delayMs` are for an app's own timing.
`videoPicture(key)` is what a video shows now, as pixels: a still for a list, a page's `drawImage`.

## Camera and microphone

`retroui/capture` takes the camera and the microphone through each
system's own API, loaded when first used: a live picture in the window
(drawn by the kit, under its menus and dialogs), photos, videos of the
camera, sound recorded to a file.

```nim
let cam = cameraView(height = dp(420))                  # cameras() lists them
if button("&Photo"): cameraPhoto("", "photo.jpg")
if button(if cam.recording: "&Stop" else: "&Record"):
  if cam.recording: cameraStop() else: cameraRecord("", "clip.mp4")
if button("&Voice"):
  if recordingSound(): discard stopRecordingSound() else: discard recordSound("note.wav")
progress(soundLevel())
```

| Platform | Camera | Microphone |
|---|---|---|
| Linux, BSD | Video4Linux (YUYV, MJPEG) | PulseAudio (or PipeWire's), else ALSA |
| Windows | Media Foundation | waveIn |
| macOS, iOS | AVFoundation | AVAudioRecorder |
| Android app | Camera2, its preview over the widget | MediaRecorder |
| Termux | Termux:API (photos) | Termux:API |

Phones ask the user the first time: an Android app needs `retroapk
--permission:CAMERA --permission:RECORD_AUDIO`; `retroios` and `retrokit
mac` put the usage texts in Info.plist.

On Android the picture stands up as the phone is held, `cameraPhoto` takes
a JPEG at the sensor's whole size, two fingers on the view zoom and a tap
focuses there. `cameraCaps` says what the camera has, and the app sets it:

```nim
let caps = cameraCaps()
if caps.zoomMax > 1: cameraZoom("", 2.0)    # under 1: the wide lens, where there is one
if caps.flash: cameraFlash("", cflAuto)     # cflOff, cflAuto, cflOn, cflTorch
cameraExposure("", -0.7)                    # EV
cameraFocus("", 0.5)                   # a point of the picture, 0..1
```

The same calls set a webcam on Linux (zoom, exposure, its lamp), on Windows (zoom, exposure) and, in a page, what the
browser gives (0.99.59): ask `cameraCaps`, and show only what is there.

### Sound and pictures as they come (0.99.62)

For a call, a tuner, an instrument, a browser: the samples and the camera's pictures themselves, as they come.

```nim
import retroui, retroui/[soundstream, capture]

let mic = openMicrophone(call = true)             # 48,000 samples a second, one channel; `call`: echo taken out where the system can
let voice = openSpeaker(call = true)
var piece: array[960, int16]                      # 20 ms of it
while mic.read(piece) > 0: send(piece)            # what there is now: 0 when there is none yet
discard voice.write(cameFromThere)
if mic.error.len > 0: label mic.error             # no microphone, or not allowed; `mic.waiting`: the user is being asked

cameraStream("call", facing = cfFront, onPicture = proc (picture: Bitmap) = send(picture))
cameraClose("call")
```

`available`, `queued` and `lost` say how much waits and what was not read in time; `level` how loud
it is. A thread of the app's own may read or write. Linux by PulseAudio or ALSA, Windows, macOS and
iOS, Android 8 and later, web pages (0.99.63: the microphone there too, over https). `retroapk` adds the
permissions for an app that names these.

### Live video from a socket (0.99.63)

A computer's screen far away, a phone's screen on a computer, a camera over the network: a picture
a tenth of a second late is late. `videoView` keeps seconds ready; this keeps nothing.

```nim
import retroui, retroui/livevideo

let screen = openLiveVideo(lcH264)                       # lcH265 where liveVideoReady(lcH265)
screen.onNeedKey = proc () {.gcsafe.} = askForKeyFrame()   # your protocol's: a picture that stands by itself

# in the thread that reads the socket, one picture a packet (NAL units after start codes, Annex B)
screen.feed(packet, tag = number)
if lostOne: screen.waitForKey()                          # nothing wrong is drawn until the next key picture

app "Far away", 1280, 800:
  let r = liveView(screen)                               # fitted into the room left; returns where it is
  if ui.pressed and hover(r):                            # a click, in the far screen's own pixels
    click((ui.mx - r.x) * screen.width div max(1, r.w), (ui.my - r.y) * screen.height div max(1, r.h))
```

The system's decoder does it, the graphics chip's where there is one: MediaCodec in its
low-latency mode on Android, into the GPU's texture; Media Foundation on Windows, VideoToolbox on
macOS and iOS, GStreamer on Linux, WebCodecs in a page. Nothing is linked for it. Only the newest
picture is drawn: when more than `screen.behind` packets wait, the rest are let go of until the next key
picture, and `onNeedKey` asks for one. `screen.stats` has what came, what was shown, what was let go of and
the time from a packet to its picture; `screen.error` why nothing shows; `screen.decoder` what decodes.
The quickest sender holds no picture back: x264's `tune=zerolatency`, no B-pictures, a key picture when asked.
