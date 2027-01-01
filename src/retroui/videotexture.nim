## A video drawn by the kit from the GPU (0.99.2, Android): the system's player decodes it into
## an OpenGL ES texture (a SurfaceTexture on it), and the kit draws its pictures as any picture of
## its own -- under glass that blurs it, in rounded corners, scaled, under the app's menus --
## with no copy through the CPU. With `setVulkanVideo` (0.99.12, opt in) frames drawn by Vulkan
## stay so: the decoder's pictures, HardwareBuffers, read in place by Vulkan. Only while frames are drawn with the GPU (`drawnWithGpu`); else
## `drawVideoTexture` is false and `videoView` is the way. Elsewhere (0.99.11) the system's
## player that `videoView` uses, its pictures drawn the same way, through the CPU.
##
## .. code-block:: nim
##   import retroui, retroui/videotexture
##   app "Film", 640, 400:
##     let r = rect(20, 20, 600, 340)
##     if not drawVideoTexture("intro", "/sdcard/Movies/intro.mp4", r):
##       discard videoView("/sdcard/Movies/intro.mp4")
##     backdropBlur(rect(40, 300, 200, 40), 16, color(255, 255, 255, 90), 12)  # glass over it
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[hashes, tables, strutils, math]
import gfx, glapi, core, gpubackend
import uirelays/[services, target]
when not androidApp: from imaging import thumbnail
when androidApp:
  import frameprof
  proc urHardwareBuffer(name: cstring; nn: cint; arg: cstring; na: cint): pointer
    {.importc: "uirelays_hardware_buffer", cdecl.}
else: import mediaplayer

const dmaHere = defined(linux) and not androidApp and not defined(wasm)
  ## (0.99.22: GStreamer's player, whose pictures can be dma-bufs)
when dmaHere:
  import std/os
  import mediagst

type
  TexVideo = object
    path: string
    epoch: int               # (the GPU's when its textures were made; another: made again)
    oes, tex, fbo, vbo: GLuint
    w, h, ver: int
    playing, ended: bool
    pos, dur, polledAt: int
    error: string
    vulkan: bool             # (0.99.12: the decoder's buffers read in place by Vulkan, into `btex`)
    btex: Tex
    dmaStamp: int            # (0.99.22: the dma-buf picture last drawn into `tex`)

const GL_TEXTURE_EXTERNAL_OES = 0x8D65'u32

const OesVertex = """
attribute vec2 aPos;
uniform vec4 uM0;
uniform vec4 uM1;
uniform vec4 uM2;
uniform vec4 uM3;
varying vec2 vUV;
void main() {
  vUV = (mat4(uM0, uM1, uM2, uM3) * vec4(aPos.x * 0.5 + 0.5, 0.5 - aPos.y * 0.5, 0.0, 1.0)).xy;
  gl_Position = vec4(aPos, 0.0, 1.0);
}
"""

# (the system's picture as the kit's bitmaps' textures are: blue, green, red, alpha; its rows from
# the top -- the vertex shader turns it)
const OesFragment = """#extension GL_OES_EGL_image_external : require
precision mediump float;
uniform samplerExternalOES uTex;
varying vec2 vUV;
void main() { gl_FragColor = texture2D(uTex, vUV).bgra; }
"""

var
  vids: Table[string, TexVideo]
  oesProg: GLuint
  oesEpoch = -1

when dmaHere:
  proc drawDmaFrame*(key: string; p: MediaPlayer; r: Rect): bool
  proc dmabufWanted*(): bool

when not androidApp:
  var players: Table[string, MediaPlayer]   # (0.99.11: elsewhere than Android, the system's player)

  proc drawPlayed(key, path: string; r: Rect; autoplay: bool): bool =
    ## (the system's player -- Media Foundation, AVFoundation, GStreamer, the browser's -- its
    ## newest picture drawn as any of the kit's)
    if path.len == 0 or not playerAvailable(): return false
    var v = vids.getOrDefault(key)
    if key notin players or v.path != path:
      if key in players: players[key].close()
      players.del key
      v = TexVideo(path: path)
      when dmaHere: gstDmabufNext = dmabufWanted()
      let p = openPlayer(path, video = true)
      if p == nil: v.error = "The system cannot play this video."
      else:
        players[key] = p
        if autoplay: p.play() else: p.showFirstPicture()
    if key in players:
      let p = players[key]
      discard p.poll()
      when dmaHere:
        if not drawDmaFrame("dma:" & key, p, r) and p.frame != nil: drawBitmap(r, p.frame)
      else:
        if p.frame != nil: drawBitmap(r, p.frame)
      v.ended = p.ended
      v.playing = p.playing and not p.ended
      v.pos = p.positionMs
      v.dur = p.durationMs
      if p.failed: v.error = "The system cannot play this video."
      var none = p.frame == nil
      when compiles(p.dma): none = none and p.dma.stamp == 0
      if v.playing or none: wakeIn(16)
    vids[key] = v
    v.error.len == 0

proc keyOf(key: string): uint64 = uint64(hash("videotexture:" & key)) or 1'u64 shl 63

proc compileOes(gl: ptr GlTable): GLuint =
  ## (the program that draws the system's texture into one of the kit's: GLSL ES 1.00 with the
  ## external texture's extension, compiled here -- the kit's own heads would come before it)
  proc one(kind: GLenum; src: string): GLuint =
    result = gl.createShader(kind)
    var s = cstring(src)
    gl.shaderSource(result, 1, addr s, nil)
    gl.compileShader(result)
    var ok: GLint
    gl.getShaderiv(result, GL_COMPILE_STATUS, addr ok)
    if ok == 0:
      gl.deleteShader(result)
      result = 0
  let vs = one(GL_VERTEX_SHADER, OesVertex)
  let fs = one(GL_FRAGMENT_SHADER, OesFragment)
  if vs == 0 or fs == 0:
    if vs != 0: gl.deleteShader(vs)
    if fs != 0: gl.deleteShader(fs)
    return 0
  result = gl.createProgram()
  gl.attachShader(result, vs)
  gl.attachShader(result, fs)
  gl.bindAttribLocation(result, 0, "aPos")
  gl.linkProgram(result)
  gl.deleteShader(vs)
  gl.deleteShader(fs)
  var ok: GLint
  gl.getProgramiv(result, GL_LINK_STATUS, addr ok)
  if ok == 0:
    gl.deleteProgram(result)
    result = 0

proc makeTextures(gl: ptr GlTable; v: var TexVideo) =
  ## (the external texture the system's player draws into)
  gl.genTextures(1, addr v.oes)
  gl.activeTexture(GL_TEXTURE0 + 3)
  gl.bindTexture(GL_TEXTURE_EXTERNAL_OES, v.oes)
  gl.texParameteri(GL_TEXTURE_EXTERNAL_OES, GL_TEXTURE_MIN_FILTER, GL_LINEAR)
  gl.texParameteri(GL_TEXTURE_EXTERNAL_OES, GL_TEXTURE_MAG_FILTER, GL_LINEAR)
  gl.texParameteri(GL_TEXTURE_EXTERNAL_OES, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE)
  gl.texParameteri(GL_TEXTURE_EXTERNAL_OES, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE)
  gl.bindTexture(GL_TEXTURE_EXTERNAL_OES, 0)
  gl.activeTexture(GL_TEXTURE0)
  v.tex = 0
  v.fbo = 0
  v.vbo = 0
  v.w = 0
  v.h = 0
  v.epoch = gpuEpoch()

proc copyPicture(gl: ptr GlTable; v: var TexVideo; w, h: int; m: openArray[float32]): bool =
  ## (the system's new picture drawn into the kit's texture of it, `w` x `h`)
  if v.tex == 0 or v.w != w or v.h != h:
    if v.tex != 0: gl.deleteTextures(1, addr v.tex)
    if v.fbo != 0: gl.deleteFramebuffers(1, addr v.fbo)
    gl.genTextures(1, addr v.tex)
    gl.activeTexture(GL_TEXTURE0 + 3)
    gl.bindTexture(GL_TEXTURE_2D, v.tex)
    gl.texParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR)
    gl.texParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR)
    gl.texParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE)
    gl.texParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE)
    gl.texImage2D(GL_TEXTURE_2D, 0, GLint(GL_RGBA), GLsizei(w), GLsizei(h), 0, GL_RGBA, GL_UNSIGNED_BYTE, nil)
    gl.bindTexture(GL_TEXTURE_2D, 0)
    gl.genFramebuffers(1, addr v.fbo)
    v.w = w
    v.h = h
  if v.vbo == 0:
    gl.genBuffers(1, addr v.vbo)
  let old = gpuBeginOffscreen()
  gl.bindFramebuffer(GL_FRAMEBUFFER, v.fbo)
  gl.framebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, v.tex, 0)
  if gl.checkFramebufferStatus(GL_FRAMEBUFFER) == GL_FRAMEBUFFER_COMPLETE:
    var quad = [-1'f32, -1, 1, -1, -1, 1, -1, 1, 1, -1, 1, 1]
    gl.bindBuffer(GL_ARRAY_BUFFER, v.vbo)
    gl.bufferData(GL_ARRAY_BUFFER, sizeof(quad), addr quad[0], GL_STREAM_DRAW)
    gl.vertexAttribPointer(0, 2, GL_FLOAT, 0, 8, nil)
    gl.enableVertexAttribArray(0)
    gl.viewport(0, 0, GLsizei(w), GLsizei(h))
    gl.useProgram(oesProg)
    gl.uniform1i(gl.getUniformLocation(oesProg, "uTex"), 3)
    for c in 0 .. 3:
      gl.uniform4f(gl.getUniformLocation(oesProg, cstring("uM" & $c)), m[4 * c], m[4 * c + 1], m[4 * c + 2],
                   m[4 * c + 3])
    gl.activeTexture(GL_TEXTURE0 + 3)
    gl.bindTexture(GL_TEXTURE_EXTERNAL_OES, v.oes)
    gl.drawArrays(GL_TRIANGLES, 0, 6)
    gl.bindTexture(GL_TEXTURE_EXTERNAL_OES, 0)
    result = true
  gpuEndOffscreen(old)

var dmabufVideo = -1        # (`setDmabufVideo`; -1: $RETRO_DMABUF_VIDEO, read as the first video opens)
var dmabufPictures* = 0
  ## (0.99.23) How many of a video's pictures were read from dma-bufs in place (`setDmabufVideo`):
  ## 0 while the decoder gives its own -- the live check says it.

proc setDmabufVideo*(on = true) =
  ## (0.99.22, Linux) A video in the window (`videoView`, `drawVideoTexture`) whose decoder can
  ## leave its pictures in the GPU's memory -- VA-API's, through GStreamer -- drawn from there:
  ## each picture a dma-buf read by OpenGL ES in place, as Android's are, never copied through the
  ## CPU nor sent to the GPU again. Only while frames are drawn by OpenGL through EGL (the X11,
  ## Wayland and framebuffer windows); a decoder that cannot, a Vulkan frame, frames drawn on the
  ## CPU: its pictures as before. Opt in, called before the video opens: it has not run on a GPU
  ## of a PC yet. $RETRO_DMABUF_VIDEO=1 asks the same.
  dmabufVideo = ord(on)

when dmaHere:
  import std/dynlib

  proc dmabufOn(): bool =
    if dmabufVideo < 0: dmabufVideo = ord(getEnv("RETRO_DMABUF_VIDEO") == "1")
    dmabufVideo == 1

  proc dmaAttrs*(f: DmaFrame; into: var array[64, int32]): int =
    ## (0.99.22) `f`'s planes as EGL_EXT_image_dma_buf_import's numbers, ended by EGL_NONE: how many.
    ## A YUV picture's colors BT.709's from 720 rows, else BT.601's, in TV's range.
    const
      FdAt = [0x3272'i32, 0x3275, 0x3278, 0x3440]
      OffsetAt = [0x3273'i32, 0x3276, 0x3279, 0x3441]
      PitchAt = [0x3274'i32, 0x3277, 0x327A, 0x3442]
      ModLoAt = [0x3443'i32, 0x3445, 0x3447, 0x3449]
      ModHiAt = [0x3444'i32, 0x3446, 0x3448, 0x344A]
    var n = 0
    template put(a, b: int32) =
      into[n] = a
      into[n + 1] = b
      n += 2
    put(0x3057, int32(f.w))                  # EGL_WIDTH
    put(0x3056, int32(f.h))                  # EGL_HEIGHT
    put(0x3271, cast[int32](f.fourcc))       # EGL_LINUX_DRM_FOURCC_EXT
    for i in 0 ..< clamp(f.planes, 0, 4):
      put(FdAt[i], f.fd[i])
      put(OffsetAt[i], int32(f.offset[i]))
      put(PitchAt[i], int32(f.pitch[i]))
      if f.hasModifier:
        put(ModLoAt[i], cast[int32](uint32(f.modifier and 0xFFFFFFFF'u64)))
        put(ModHiAt[i], cast[int32](uint32(f.modifier shr 32)))
    let c = [char(f.fourcc and 255), char((f.fourcc shr 8) and 255)]
    if (c[0] == 'N' and c[1] == 'V') or c[0] == 'P' or (c[0] == 'Y' and c[1] in {'U', 'V'}):
      put(0x327B, if f.h >= 720: 0x3280 else: 0x327F)   # (BT.709, BT.601)
      put(0x327C, 0x3283)                                # (TV's range)
    into[n] = 0x3038                                     # EGL_NONE
    n + 1

  var
    eglTried = false
    eglCurrentDisplay: proc (): pointer {.cdecl, gcsafe.}
    eglQueryStr: proc (d: pointer; name: int32): cstring {.cdecl, gcsafe.}
    eglCreateImage: proc (d, ctx: pointer; target: uint32; buf: pointer; attrs: ptr int32): pointer {.cdecl, gcsafe.}
    eglDestroyImage: proc (d, img: pointer): uint32 {.cdecl, gcsafe.}
    imageTarget: proc (target: uint32; img: pointer) {.cdecl, gcsafe.}
    dmaCan = (epoch: -1, ok: false)

  proc eglFns(): bool =
    if not eglTried:
      eglTried = true
      let lib = loadLib("libEGL.so.1")
      if lib != nil:
        let gpa = cast[proc (name: cstring): pointer {.cdecl, gcsafe.}](lib.symAddr("eglGetProcAddress"))
        eglCurrentDisplay = cast[typeof(eglCurrentDisplay)](lib.symAddr("eglGetCurrentDisplay"))
        eglQueryStr = cast[typeof(eglQueryStr)](lib.symAddr("eglQueryString"))
        if gpa != nil:
          eglCreateImage = cast[typeof(eglCreateImage)](gpa("eglCreateImageKHR"))
          eglDestroyImage = cast[typeof(eglDestroyImage)](gpa("eglDestroyImageKHR"))
          imageTarget = cast[typeof(imageTarget)](gpa("glEGLImageTargetTexture2DOES"))
    eglCurrentDisplay != nil and eglQueryStr != nil and eglCreateImage != nil and
      eglDestroyImage != nil and imageTarget != nil

  proc dmaReady(gl: ptr GlTable): bool =
    ## (frames drawn by OpenGL ES through EGL, which takes dma-bufs; the program that copies them)
    if not (drawnWithGpu() and gpuApi() == gaGl and gpuFiltersReady() and eglFns()): return false
    if dmaCan.epoch != gpuEpoch():
      let d = eglCurrentDisplay()
      let ext = if d != nil: eglQueryStr(d, 0x3055) else: nil      # EGL_EXTENSIONS
      dmaCan = (gpuEpoch(), ext != nil and "EGL_EXT_image_dma_buf_import" in $ext and gl.uniform4f != nil)
    if not dmaCan.ok: return false
    if oesProg == 0 or oesEpoch != gpuEpoch():
      oesProg = compileOes(gl)
      oesEpoch = gpuEpoch()
    oesProg != 0

  proc imageInto(gl: ptr GlTable; key: string; img: pointer; w, h: int): bool =
    ## (an EGL image -- a dma-buf picture -- copied by the GPU into the kit's texture of `key`)
    var v = vids.getOrDefault(key)
    if v.oes == 0 or v.epoch != gpuEpoch(): makeTextures(gl, v)
    gl.activeTexture(GL_TEXTURE0 + 3)
    gl.bindTexture(GL_TEXTURE_EXTERNAL_OES, v.oes)
    imageTarget(GL_TEXTURE_EXTERNAL_OES, img)
    gl.bindTexture(GL_TEXTURE_EXTERNAL_OES, 0)
    gl.activeTexture(GL_TEXTURE0)
    # (its rows from the top, as the kit's textures are: the shader's turn undone)
    const Flip = [1'f32, 0, 0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 0, 1, 0, 1]
    result = copyPicture(gl, v, w, h, Flip)
    if result:
      inc v.ver
      gpuShowTexture(keyOf(key), v.tex, w, h)
    vids[key] = v

  proc drawDmaFrame*(key: string; p: MediaPlayer; r: Rect): bool =
    ## (0.99.22) `p`'s newest dma-buf picture (`setDmabufVideo`) drawn in `r` as the kit's own: false
    ## when it has none, or it cannot be drawn so (draw `p.frame` then).
    if not dmabufOn() or p == nil or p.dma.stamp == 0: return false
    let gl = gpuGl()
    if not dmaReady(gl): return false
    var v = vids.getOrDefault(key)
    if v.dmaStamp != p.dma.stamp or v.epoch != gpuEpoch() or v.tex == 0:
      var attrs: array[64, int32]
      discard dmaAttrs(p.dma, attrs)
      let d = eglCurrentDisplay()
      let img = eglCreateImage(d, nil, 0x3270, nil, addr attrs[0])   # EGL_LINUX_DMA_BUF_EXT
      if img == nil:
        # (this driver takes no such picture: the next videos ask GStreamer for its own pictures)
        dmaCan = (gpuEpoch(), false)
        return false
      let ok = imageInto(gl, key, img, p.dma.w, p.dma.h)
      discard eglDestroyImage(d, img)
      if not ok: return false
      v = vids[key]
      v.dmaStamp = p.dma.stamp
      vids[key] = v
      inc dmabufPictures
    drawGpuImage(keyOf(key), rect(r.x * pxScale, r.y * pxScale, r.w * pxScale, r.h * pxScale), v.ver,
                 smooth = true)
    true

  proc dmabufWanted*(): bool =
    ## (0.99.22) A video opened now asks for dma-bufs: `setDmabufVideo`, frames drawn by OpenGL ES
    ## through EGL that takes them.
    dmabufOn() and gstDmabufReady() and dmaReady(gpuGl())

  proc imageCopyCheck*(img: pointer; w, h: int; key = "dmacheck"): bool =
    ## (tests: an EGL image drawn as `drawDmaFrame` draws one -- its texture `key`)
    let gl = gpuGl()
    if not (drawnWithGpu() and gpuApi() == gaGl and gpuFiltersReady() and eglFns()): return false
    if oesProg == 0 or oesEpoch != gpuEpoch():
      oesProg = compileOes(gl)
      oesEpoch = gpuEpoch()
    oesProg != 0 and imageInto(gl, key, img, w, h)

proc pollState(key: string; v: var TexVideo) =
  ## (where the system's player is: every quarter of a second)
  when androidApp:
    if v.path.len > 0 and (ui.now - v.polledAt >= 250 or ui.now < v.polledAt):
      v.polledAt = ui.now
      let s = systemCall("media.texState", key).split('\t')
      if s.len >= 5:
        v.playing = s[0] == "1"
        v.pos = (try: parseInt(s[1]) except ValueError: v.pos)
        v.dur = (try: parseInt(s[2]) except ValueError: v.dur)
        v.ended = s[3] == "1"
        v.error = s[4]

proc closeVideoTexture*(key: string)

when androidApp:
  var glWhy = ""   # (0.99.12: why OpenGL draws a video's pictures, for the frame report)

proc setVulkanVideo*(on = true) =
  ## (0.99.12, Android) Videos drawn as the kit's textures (`drawVideoTexture`, `videoSurface`,
  ## `streamView(texture = true)`) keep frames drawn by Vulkan: the decoder's pictures read in
  ## place, as HardwareBuffers (Android 10 and later; a device with
  ## VK_ANDROID_external_memory_android_hardware_buffer, VK_EXT_queue_family_foreign and a YCbCr
  ## sampler), not frames drawn by OpenGL from the first video on. Opt in, called before the app's
  ## window opens (its device is made with them): it has not run on a phone yet. Where a step is
  ## missing, OpenGL as before; the frame report's "video:" line says which. $RETRO_VULKAN_VIDEO=1
  ## asks the same. Elsewhere nothing.
  gpuVulkanVideo = on

when androidApp:
  proc vulkanWay(): bool =
    ## (0.99.12: `setVulkanVideo` and frames drawn by a Vulkan that reads a decoder's buffers)
    let be = gpuBackend()
    gpuApi() == gaVulkan and be.video != nil and be.video(nil, Tex(0), default(array[6, float32]))

proc drawVulkan(key, path: string; r: Rect; autoplay: bool): bool =
  ## (0.99.12, Android: the system's player's pictures as HardwareBuffers, read in place by Vulkan
  ## and drawn into a texture of the backend's -- no OpenGL)
  when androidApp:
    let be = gpuBackend()
    var v = vids.getOrDefault(key)
    if key notin vids or v.path != path or not v.vulkan:
      if key in vids: closeVideoTexture(key)
      v = TexVideo(path: path, vulkan: true, epoch: gpuEpoch())
      let (sw, sh) = (max(1, r.w * pxScale), max(1, r.h * pxScale))
      if systemCall("media.texOpen", key & "\t" & path & "\thb\t" & (if autoplay: "1" else: "0") & "\t" & $sw & "\t" &
                    $sh) != "1":
        v.error = if path.len > 0: "The system cannot play this video." else: "No surface here."
      v.playing = autoplay
    elif v.epoch != gpuEpoch():
      # (the backend made again: its textures gone with it)
      v.btex = Tex(0)
      v.w = 0
      v.h = 0
      v.epoch = gpuEpoch()
    let f = systemCall("media.texFrame", key).split('\t')
    if f.len >= 4 and f[0] == "1":
      let w = (try: parseInt(f[1]) except ValueError: 0)
      let h = (try: parseInt(f[2]) except ValueError: 0)
      let parts = f[3].split(',')
      var uv: array[6, float32]
      if parts.len == 6 and w > 0 and h > 0:
        for i in 0 .. 5: uv[i] = float32(try: parseFloat(parts[i]) except ValueError: 0.0)
        let buf = urHardwareBuffer("media.texBuffer", cint(15), cstring(key), cint(key.len))
        if buf != nil:
          if v.btex == Tex(0) or v.w != w or v.h != h:
            if v.btex != Tex(0): be.freeTexture(v.btex)
            v.btex = be.newTexture(w, h, tkTarget, nil)
            v.w = w
            v.h = h
          if v.btex != Tex(0) and be.video(buf, v.btex, uv):
            inc v.ver
            gpuShowBackendTexture(keyOf(key), v.btex, w, h)
    pollState(key, v)
    vids[key] = v
    if v.btex != Tex(0) and v.ver > 0:
      drawGpuImage(keyOf(key), rect(r.x * pxScale, r.y * pxScale, r.w * pxScale, r.h * pxScale), v.ver, smooth = true)
    if v.playing or v.ver == 0 or path.len == 0: wakeIn(16)
    v.error.len == 0
  else:
    discard (key, path, r, autoplay)
    false

proc drawTexture(key, path: string; r: Rect; autoplay: bool): bool =
  ## (`drawVideoTexture`, and with no `path` `videoSurface`: the texture's Surface alone)
  when not androidApp:
    drawPlayed(key, path, r, autoplay)
  else:
    if not drawnWithGpu(): return false
    if vulkanWay():
      setReportFact("video", "Vulkan, the decoder's pictures read in place")
      return drawVulkan(key, path, r, autoplay)
    if gpuApi() != gaGl:
      # (0.99.5: the system's video pictures reach the kit's textures through OpenGL ES's external
      # textures; frames drawn by the Vulkan backend are drawn by OpenGL from the next one --
      # 0.99.12: unless `setVulkanVideo` and the device can read the decoder's buffers)
      glWhy = if not gpuVulkanVideo: " (Vulkan's way not asked for: setVulkanVideo)"
              else: " (this device's Vulkan cannot read a decoder's pictures)"
      setGpuApis([gaGl])
      wakeIn(16)
      return false
    setReportFact("video", "OpenGL ES" & glWhy)
    if not gpuFiltersReady(): return false
    let gl = gpuGl()
    if gl.uniform4f == nil: return false
    if oesProg == 0 or oesEpoch != gpuEpoch():
      oesProg = compileOes(gl)
      oesEpoch = gpuEpoch()
    if oesProg == 0: return false
    var v = vids.getOrDefault(key)
    if key notin vids or v.path != path or v.vulkan:
      if v.vulkan: closeVideoTexture(key)
      elif v.path.len > 0: discard systemCall("media.texClose", key)
      v = TexVideo(path: path)
      makeTextures(gl, v)
      if systemCall("media.texOpen", key & "\t" & path & "\t" & $v.oes & "\t" & (if autoplay: "1" else: "0")) != "1":
        v.error = if path.len > 0: "The system cannot play this video." else: "No surface here."
      v.playing = autoplay
    elif v.epoch != gpuEpoch():
      # (the context was made again: its textures with it -- the player's pictures into the new one)
      makeTextures(gl, v)
      discard systemCall("media.texAttach", key & "\t" & $v.oes)
    let f = systemCall("media.texFrame", key).split('\t')
    if f.len >= 4 and f[0] == "1":
      var w = (try: parseInt(f[1]) except ValueError: 0)
      var h = (try: parseInt(f[2]) except ValueError: 0)
      if w <= 0 or h <= 0:
        # (a player of another's that did not say its pictures' size: the place's, in pixels)
        w = max(1, r.w * pxScale)
        h = max(1, r.h * pxScale)
      var m: array[16, float32]
      let parts = f[3].split(',')
      if parts.len == 16:
        for i in 0 .. 15: m[i] = float32(try: parseFloat(parts[i]) except ValueError: 0.0)
        if w > 0 and h > 0 and copyPicture(gl, v, w, h, m):
          inc v.ver
          gpuShowTexture(keyOf(key), v.tex, w, h)
    pollState(key, v)
    vids[key] = v
    if v.tex != 0:
      drawGpuImage(keyOf(key), rect(r.x * pxScale, r.y * pxScale, r.w * pxScale, r.h * pxScale), v.ver,
                   smooth = true)
    if v.playing or v.tex == 0 or path.len == 0: wakeIn(16)
    v.error.len == 0

proc drawVideoTexture*(key, path: string; r: Rect; autoplay = true): bool =
  ## The video `path` drawn in `r` this frame (Android, frames drawn with the GPU): opened the
  ## first time -- playing at once with `autoplay` --, its newest picture taken from the
  ## system's player into a texture and drawn as the kit's own. Windows, macOS, iOS, Linux and
  ## the web (0.99.11): the system's player `videoView` uses -- Media Foundation, AVFoundation,
  ## GStreamer, the browser's --, its newest picture drawn as any of the kit's, on the GPU or the
  ## CPU. False where it cannot be: Android with frames drawn on the CPU or no external textures,
  ## no player in the system (draw `videoView` then).
  drawTexture(key, path, r, autoplay)

proc videoSurface*(key: string; r: Rect): bool =
  ## (0.99.4) Video as a texture for any player: the kit's texture `key`, with a Surface that a
  ## player of a package's or the app's own draws its pictures into, drawn in `r` this frame as
  ## the kit's own picture -- under glass, rounded, scaled, under the app's menus -- with no copy
  ## through the CPU (Android, frames drawn with the GPU). The player's Java takes the Surface
  ## with `org.retro.RetroMedia.surface(key)` (null until this has drawn it once) and is told when
  ## it is made again, with a new GPU context (`RetroMedia.onSurface(key, runnable)`: give it to
  ## the player again then); `RetroMedia.surfaceSize(key, w, h)` says its pictures' size (else
  ## `r`'s). `retro_exoplayer`'s `streamView(texture = true)` draws so. False where it cannot be:
  ## off Android, frames drawn on the CPU (draw the player's own view then: `glueView`).
  ## `closeVideoTexture(key)` lets it go -- after the player has let go of the Surface.
  drawTexture(key, "", r, false)

proc videoTextureState*(key: string): tuple[playing, ended: bool; positionMs, durationMs: int; error: string] =
  ## Where the video `key` of `drawVideoTexture` is (read every quarter of a second).
  let v = vids.getOrDefault(key)
  (v.playing, v.ended, v.pos, v.dur, v.error)

proc videoPicture*(key: string; w = 0; h = 0): Bitmap =
  ## (0.99.62) The picture the video `key` of `drawVideoTexture` or `videoSurface` shows now, as pixels: a frame to
  ## save, a page's `drawImage` of a video, a still for a list. As big as the video, or as fits in `w` x `h` with its
  ## shape kept (0: that way as it may be), never larger. On Android it is read back from the GPU, some milliseconds:
  ## when it is wanted, not in every frame. nil while there is none yet, and for a film the system keeps to itself (DRM).
  template fitted(vw, vh: int): (int, int) =
    (block:
      let k = min(1.0, min((if w > 0: w / max(1, vw) else: 1.0), (if h > 0: h / max(1, vh) else: 1.0)))
      (max(1, int(round(float(vw) * k))), max(1, int(round(float(vh) * k)))))
  template onGpu(name: string): untyped =
    if name in vids and vids[name].w > 0 and vids[name].ver > 0:
      let (tw, th) = fitted(vids[name].w, vids[name].h)
      result = gpuImagePixels(keyOf(name), tw, th)
  when androidApp: onGpu(key)
  else:
    let p = players.getOrDefault(key)
    if p == nil: return nil
    if p.frame != nil and p.frame.w > 0 and p.frame.h > 0:
      let (tw, th) = fitted(p.frame.w, p.frame.h)
      # (the player writes its next picture into the one it has: this is the caller's own)
      if tw == p.frame.w and th == p.frame.h:
        let own = newBitmap(tw, th)
        own.px = p.frame.px
        own.opaque = p.frame.opaque
        own.changed()
        return own
      return thumbnail(p.frame, tw, th)
    onGpu("dma:" & key)

proc playVideoTexture*(key: string; play = true) =
  ## The video `key` played, or paused.
  if key in vids:
    when not androidApp:
      if key in players:
        let p = players[key]
        if play and p.ended:
          p.seekMs(0)                 # (played to its end: from its start again)
          p.ended = false
        if play: p.play() else: p.pause()
    else: discard systemCall(if play: "media.texPlay" else: "media.texPause", key)
    vids[key].playing = play
    invalidate()

proc seekVideoTexture*(key: string; ms: int) =
  ## The video `key` taken to `ms` milliseconds from its start.
  when not androidApp:
    if key in players: players[key].seekMs(ms)
  else:
    if key in vids: discard systemCall("media.texSeek", key & "\t" & $ms)

proc closeVideoTexture*(key: string) =
  ## The video `key` stopped and let go of (its player, its textures).
  when not androidApp:
    if key in players:
      players[key].close()
      players.del key
    if not key.startsWith("dma:") and ("dma:" & key) in vids: closeVideoTexture("dma:" & key)
  if key notin vids: return
  discard systemCall("media.texClose", key)
  let v = vids[key]
  vids.del key
  if v.vulkan:
    # (0.99.12: the backend's texture, and the buffers it kept of the decoder's with it)
    if v.btex != Tex(0) and v.epoch == gpuEpoch() and drawnWithGpu(): gpuBackend().freeTexture(v.btex)
  elif v.epoch == gpuEpoch() and drawnWithGpu() and gpuFiltersReady():
    let gl = gpuGl()
    for t in [v.oes, v.tex]:
      if t != 0:
        var id = t
        gl.deleteTextures(1, addr id)
    if v.fbo != 0:
      var id = v.fbo
      gl.deleteFramebuffers(1, addr id)
    if v.vbo != 0:
      var id = v.vbo
      gl.deleteBuffers(1, addr id)

when (defined(macosx) or defined(ios)) and not androidApp:
  var others: Table[string, tuple[id: pointer; p: MediaPlayer]]

proc drawPlayerVideo*(key: string; player: pointer; r: Rect): bool =
  ## (0.99.4, macOS and iOS) Video as a picture for any player: the AVPlayer `player` (its id) of
  ## a package's or the app's own, its pictures taken as it plays and drawn in `r` this frame as
  ## the kit's own -- on the CPU or the GPU, under the app's menus, scaled. What it plays and how
  ## is its owner's; `closePlayerVideo(key)` lets go of the kit's hold. False elsewhere, or with no
  ## AVFoundation.
  when (defined(macosx) or defined(ios)) and not androidApp:
    var o = others.getOrDefault(key)
    if o.id != player:
      if o.p != nil: o.p.close()
      o = (player, wrapPlayer(player))
      others[key] = o
    if o.p == nil: return false
    discard o.p.poll()
    if o.p.frame != nil: drawBitmap(r, o.p.frame)
    wakeIn(16)
    not o.p.failed
  else:
    discard (key, player, r)
    false

proc closePlayerVideo*(key: string) =
  ## (0.99.4) The kit's hold of the pictures of the player of `drawPlayerVideo(key)` let go.
  when (defined(macosx) or defined(ios)) and not androidApp:
    if key in others:
      let o = others[key]
      others.del key
      if o.p != nil: o.p.close()
  else: discard key
