## The GPU renderer for a driver whose screen takes pixels from memory -- the Wayland driver's
## buffers (the protocol is the kit's own: no libwayland, no EGL window), the screen driver's
## (DRM/KMS, the framebuffer) -- (0.99.3): OpenGL ES with no window (EGL's surfaceless way, the
## system's GPU), drawing into a framebuffer of its own that is kept from frame to frame (only
## what changed is drawn); the parts that changed read into the driver's buffer.
##
##   startGpu:      gpuReadStart(w, h)
##   gpuReady:      gpuReadReady(w, h)   (before each frame: at the window's size, bound)
##   swapGpuDamage: for r in gpuReadInto(px, stride, rects): (r changed in px) ... show it
##   gpuBufferAge:  gpuReadAge,  gpuProc: gpuReadProc,  stopGpu: gpuReadStop
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import ../[coords, eglload]

type
  GlGenFn = proc (n: int32; ids: ptr uint32) {.cdecl, gcsafe.}
  GlBindFn = proc (target, id: uint32) {.cdecl, gcsafe.}
  GlTexImageFn = proc (target: uint32; level, internal, w, h, border: int32; format, typ: uint32;
                       data: pointer) {.cdecl, gcsafe.}
  GlTexParamFn = proc (target, pname: uint32; v: int32) {.cdecl, gcsafe.}
  GlFbTexFn = proc (target, attach, textarget, tex: uint32; level: int32) {.cdecl, gcsafe.}
  GlStatusFn = proc (target: uint32): uint32 {.cdecl, gcsafe.}
  GlReadFn = proc (x, y, w, h: int32; format, typ: uint32; data: pointer) {.cdecl, gcsafe.}
  GlStoreFn = proc (pname: uint32; v: int32) {.cdecl, gcsafe.}

const
  GL_TEXTURE_2D = 0x0DE1'u32
  GL_FRAMEBUFFER = 0x8D40'u32
  GL_COLOR_ATTACHMENT0 = 0x8CE0'u32
  GL_FRAMEBUFFER_COMPLETE = 0x8CD5'u32
  GL_RGBA = 0x1908'u32
  GL_UNSIGNED_BYTE = 0x1401'u32
  GL_TEXTURE_MIN_FILTER = 0x2801'u32
  GL_TEXTURE_MAG_FILTER = 0x2800'u32
  GL_NEAREST = 0x2600'i32
  GL_PACK_ALIGNMENT = 0x0D05'u32

var
  egl: Egl
  on = false
  fbo, tex: uint32
  fbW, fbH: int
  fresh = true                    ## (the framebuffer holds nothing yet: drawn whole)
  rows: seq[uint32]
  parts: seq[Rect]
  genTextures, deleteTextures, genFramebuffers, deleteFramebuffers: GlGenFn
  bindTexture, bindFramebuffer: GlBindFn
  texImage2D: GlTexImageFn
  texParameteri: GlTexParamFn
  framebufferTexture2D: GlFbTexFn
  checkFramebufferStatus: GlStatusFn
  readPixels: GlReadFn
  pixelStorei: GlStoreFn

proc framebuffer(w, h: int): bool =
  ## (the framebuffer the kit draws in, at the screen's size -- made again when it changed)
  if fbo != 0 and fbW == w and fbH == h: return true
  if fbo != 0: deleteFramebuffers(1, addr fbo)
  if tex != 0: deleteTextures(1, addr tex)
  fbo = 0
  tex = 0
  if w <= 0 or h <= 0: return false
  genTextures(1, addr tex)
  bindTexture(GL_TEXTURE_2D, tex)
  texImage2D(GL_TEXTURE_2D, 0, int32(GL_RGBA), int32(w), int32(h), 0, GL_RGBA, GL_UNSIGNED_BYTE, nil)
  texParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST)
  texParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST)
  bindTexture(GL_TEXTURE_2D, 0)
  genFramebuffers(1, addr fbo)
  bindFramebuffer(GL_FRAMEBUFFER, fbo)
  framebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, tex, 0)
  if checkFramebufferStatus(GL_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE:
    bindFramebuffer(GL_FRAMEBUFFER, 0)
    return false
  fbW = w
  fbH = h
  fresh = true
  true

proc gpuReadOn*(): bool = on
  ## The GPU renderer draws through here now.

proc gpuReadSize*(): tuple[w, h: int] = (fbW, fbH)
  ## The framebuffer's size (the screen's, as last made).

proc gpuReadStart*(w, h: int): bool =
  ## A context with no window (OpenGL ES 3, else 2) and its framebuffer at `w` x `h`; false where
  ## there is no EGL, no GPU (a software one counts: the kit's own check of it decides).
  if on: return true
  if w <= 0 or h <= 0: return false
  if not egl.openOffscreen(16, 16, 3) and not egl.openOffscreen(16, 16, 2): return false
  eglload.current = egl
  template fn(v: untyped; name: string) =
    v = cast[typeof(v)](egl.glProc(name))
    if v == nil:
      egl.close()
      return false
  fn(genTextures, "glGenTextures")
  fn(deleteTextures, "glDeleteTextures")
  fn(genFramebuffers, "glGenFramebuffers")
  fn(deleteFramebuffers, "glDeleteFramebuffers")
  fn(bindTexture, "glBindTexture")
  fn(bindFramebuffer, "glBindFramebuffer")
  fn(texImage2D, "glTexImage2D")
  fn(texParameteri, "glTexParameteri")
  fn(framebufferTexture2D, "glFramebufferTexture2D")
  fn(checkFramebufferStatus, "glCheckFramebufferStatus")
  fn(readPixels, "glReadPixels")
  fn(pixelStorei, "glPixelStorei")
  if not framebuffer(w, h):
    egl.close()
    return false
  on = true
  true

proc gpuReadStop*() =
  ## The context and its framebuffer let go of.
  if on:
    if fbo != 0: deleteFramebuffers(1, addr fbo)
    if tex != 0: deleteTextures(1, addr tex)
    egl.close()
  fbo = 0
  tex = 0
  on = false
  fresh = true

proc gpuReadReady*(w, h: int): bool =
  ## Before each frame: the framebuffer at `w` x `h` (made again when the screen's size changed),
  ## bound -- the kit's "screen".
  if not on or not egl.makeCurrentHere() or not framebuffer(w, h): return false
  bindFramebuffer(GL_FRAMEBUFFER, fbo)
  true

proc gpuReadAge*(): int = (if fresh: 0 else: 1)
  ## The framebuffer holds the last frame (1), or nothing yet (0).

proc gpuReadProc*(name: cstring): pointer = egl.glProc(name)
  ## An OpenGL function, by name.

proc gpuReadInto*(px: ptr UncheckedArray[uint32]; stride: int; rects: openArray[Rect]): lent seq[Rect] =
  ## The frame drawn: the parts `rects` that changed -- all of it, none given or the framebuffer
  ## new -- read into `px` (0xAARRGGBB, `stride` pixels a row, the framebuffer's size); the parts
  ## read.
  parts.setLen(0)
  if on and px != nil:
    bindFramebuffer(GL_FRAMEBUFFER, fbo)
    pixelStorei(GL_PACK_ALIGNMENT, 4)
    template readPart(r0: Rect) =
      let x0 = max(r0.x, 0)
      let y0 = max(r0.y, 0)
      let r = Rect(x: x0, y: y0, w: max(0, min(r0.x + r0.w, fbW) - x0),
                   h: max(0, min(r0.y + r0.h, fbH) - y0))
      if r.w > 0 and r.h > 0:
        rows.setLen(r.w * r.h)
        readPixels(int32(r.x), int32(fbH - r.y - r.h), int32(r.w), int32(r.h), GL_RGBA,
                   GL_UNSIGNED_BYTE, addr rows[0])
        # (GL's rows from the bottom, its bytes R G B A: the screen's from the top, B G R A)
        for j in 0 ..< r.h:
          let src = (r.h - 1 - j) * r.w
          let dst = (r.y + j) * stride + r.x
          for i in 0 ..< r.w:
            let p = rows[src + i]
            px[dst + i] = (p and 0xFF00FF00'u32) or ((p and 0xFF'u32) shl 16) or ((p shr 16) and 0xFF'u32)
        parts.add r
    if rects.len == 0 or fresh: readPart(Rect(x: 0, y: 0, w: fbW, h: fbH))
    else:
      for r in rects: readPart(r)
    fresh = false
  parts
