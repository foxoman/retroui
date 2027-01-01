# (included by gfxgpu.nim) The GPU renderer's OpenGL backend (0.99.5): OpenGL ES 2 and 3,
# OpenGL 2.1 and up, WebGL -- the window's context the driver gives (`gpuRelays`), or ANGLE's
# (`gpuRendererRelays`; until 0.99.6 Vulkan's OpenGL ES, `retroui/vkgl`, too). What the renderer did with
# OpenGL before 0.99.5, behind `GpuBackend`: the same calls, the same pixels; its shaders
# `retroui/gpushaders`' (made from src/retroui/shaders).
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

from std/os import `/`, fileExists, createDir, parentDir, walkDir, removeFile, extractFilename

var
  gl: GlTable
  glsl3 = false
    ## (0.99.1: the context is OpenGL ES 3 -- the shaders compiled as GLSL ES 3.00; one it refuses
    ## is compiled as 1.00. RETRO_GLES2=1: never.)
  glEtc2 = false
  glInstOk = false                ## (0.99.23: rectangles drawn as instances -- ES 3, OpenGL 3.3)
  glInstProg: GLuint              ## (... their program: inst.vert and main.frag)
  glInstScaleLoc: GLint = -1
  glCornerVbo, glInstVbo: GLuint  ## (... the square's four corners, the frame's records)
    ## (0.99.22) the context reads ETC2 pictures as they are
  glProg, glVbo, glIbo: GLuint
  glScaleLoc: GLint = -1
  glFlat6: seq[Vtx]               ## (no drawElements: each rectangle's two triangles written out)
  glRenderer, glVersion: string
  # (0.99.24) The programs linked before, kept on the disk as the driver's binaries -- one with no
  # cache of its own links each again at every start (llvmpipe with Mesa's cache off: 3 s); the
  # driver checks a binary is its own and refuses one that is not (linked again then)
  glBinOk = false
  glBinPath = ""
  glBins: Table[uint64, tuple[format: uint32; data: string]]
  glBinsNew = false
  glBinRead, glBinMade = 0
  glSoftware: bool
  glMaxTex = 2048
  glGen = -1                      ## (the context's generation the programs were made in)
  glW, glH: int                   ## the frame's size
  glSeeThrough: bool              ## the frame is clear where nothing is drawn (`transparentFrame`)
  glScreenFb: GLint               ## the screen's framebuffer (not 0 everywhere: iOS)
  glTargetTex: Tex                ## what is drawn into (0: the screen)
  glTargetFrame = true            ## ... it is the frame (its alpha kept unless see-through)
  glTargetW, glTargetH: int
  glScaledW, glScaledH: int       ## (0.99.61) the size the programs were last told
  glClipR: Rect                   ## (the part drawn: w = 0 none)
  glTexSize: Table[uint32, (int, int, TexKind)]
  glFbos: Table[uint32, GLuint]   ## a target texture's framebuffer
  glPassProgs: array[FxPass, GLuint]
  glPassFailed: array[FxPass, bool]
  glEffectProgs: Table[int, int]    ## (0.99.34: an app's effects' programs by their number; 0 failed)
  glPassAhead: array[FxPass, GLuint]   ## (0.99.34: linked ahead by the driver's threads, not looked at yet)
  glPassLater: set[FxPass]             ## (0.99.37: asked while the driver's threads were at it: drawn the other way)
  glParallel = false              ## (0.99.34: the driver compiles on threads of its own)
  glPassVbo: GLuint
  glMaskNow, glColorNow: GLuint   ## (the atlases on units 0 and 1)

const
  GlRgb = 0x1907'u32
  GlLuminanceAlpha = 0x190A'u32
  GlShort565 = 0x8363'u32

proc shaderText(kind: GLenum; sh: GlShader; needHigh, three: bool): string =
  ## (a shader of `gpushaders` with its head -- the version, the floats' precision -- first:
  ## GLSL ES 3.00 on an ES 3 context, else 1.00; desktop OpenGL's 1.10 the 1.00 one, its
  ## precisions none. `needHigh`: a fragment shader that must have 32-bit floats -- on an ES 2 GPU
  ## without them it does not compile; else `highp` is what the GPU has)
  let frag = kind == GL_FRAGMENT_SHADER
  var full: string
  if three:
    full = "#version 300 es\n" & sh.es300
  elif gl.es:
    full = "#version 100\n" &
      (if frag and needHigh: "#ifndef GL_FRAGMENT_PRECISION_HIGH\n#error no highp floats\n#endif\n"
       elif frag: "#ifndef GL_FRAGMENT_PRECISION_HIGH\n#define highp mediump\n#endif\n"
       else: "") & sh.es100
  else:
    full = "#version 110\n#define highp\n#define mediump\n#define lowp\n"
    for line in sh.es100.splitLines:
      if not line.startsWith("precision "): full.add line & "\n"
  full

proc compileAs(kind: GLenum; sh: GlShader; needHigh, three: bool; half = false): GLuint =
  ## (a shader compiled, as `shaderText` writes it. `half` (0.99.4): its colors in 16-bit floats
  ## where the GPU has them, the places it reads -- `highp` -- in 32)
  let full = shaderText(kind, sh, needHigh, three)
  discard half          # (the source says which of its numbers are 16-bit: `main.frag`)
  result = gl.createShader(kind)
  var cs = cstring(full)
  gl.shaderSource(result, 1, addr cs, nil)
  gl.compileShader(result)
  var ok: GLint
  gl.getShaderiv(result, GL_COMPILE_STATUS, addr ok)
  if ok == 0:
    var log = newString(2048)
    var n: GLsizei
    gl.getShaderInfoLog(result, 2048, addr n, cstring(log))
    gpuDebug("shader " & sh.info.name & ": " & log[0 ..< max(0, n)])
    gl.deleteShader(result)
    result = 0

proc glSamplers(p: GLuint; fs: GlShader) =
  gl.useProgram(p)
  for (name, binding) in fs.info.textures: gl.uniform1i(gl.getUniformLocation(p, cstring(name)), GLint(binding))

const GlBinsMost = 4 * 1024 * 1024
  ## (0.99.25: the programs' file's most; past it, begun again)

proc glBinsLoad() =
  ## (the programs this driver linked before for this version of the kit: from the cache folder)
  glBins.clear()
  glBinsNew = false
  glBinRead = 0
  glBinMade = 0
  glBinPath = ""
  var n: GLint
  if gl.getProgramBinary != nil and gl.programBinary != nil:
    gl.getIntegerv(GL_NUM_PROGRAM_BINARY_FORMATS, addr n)
  glBinOk = n > 0 and getEnv("RETRO_GL_PROGRAMS") != "0"
  if not glBinOk or gpuCacheFolder.len == 0: return
  let who = $gl.getString(GL_VENDOR) & "|" & glRenderer & "|" & glVersion
  # (0.99.25: named by the driver, not the kit's version too -- an update was a start with nothing
  # kept; a shader changed since has another key, and is linked. One named with a version by
  # 0.99.24 is read once, written under the new name)
  let stem = "gl-" & toHex(uint64(hash(who)), 16)
  glBinPath = gpuCacheFolder / (stem & ".programs")
  var d = ""
  try:
    if fileExists(glBinPath): d = readFile(glBinPath)
    else:
      for kind, f in walkDir(gpuCacheFolder):
        let name = extractFilename(f)
        if name.startsWith(stem & "-") and name.endsWith(".programs"): d = readFile(f)
  except CatchableError: d = ""
  if d.len > GlBinsMost: d = ""       # (what versions left in it, past its room: begun again)
  # (each: its key, its format, its length -- 8, 4 and 4 bytes, little-endian -- then the binary)
  var i = 0
  while i + 16 <= d.len:
    var key: uint64
    var fmt, len: uint32
    copyMem(addr key, addr d[i], 8)
    copyMem(addr fmt, addr d[i + 8], 4)
    copyMem(addr len, addr d[i + 12], 4)
    if int(len) > d.len - i - 16: break
    glBins[key] = (fmt, d[i + 16 ..< i + 16 + int(len)])
    i += 16 + int(len)
  setReportFact("OpenGL's programs kept",
                (if glBins.len > 0: $glBins.len & " read from " else: "none yet in ") & glBinPath)

proc glBinsSave() =
  ## (0.99.25: the programs read and those linked since -- a shader changed in an update leaves its
  ## old program in it, until the file passes `GlBinsMost`)
  if not glBinsNew or glBinPath.len == 0: return
  glBinsNew = false
  var d = ""
  for key, b in glBins:
    var k = key
    var f = b.format
    var n = uint32(b.data.len)
    let at = d.len
    d.setLen(at + 16)
    copyMem(addr d[at], addr k, 8)
    copyMem(addr d[at + 8], addr f, 4)
    copyMem(addr d[at + 12], addr n, 4)
    d.add b.data
  try:
    createDir(parentDir(glBinPath))
    for kind, f in walkDir(parentDir(glBinPath)):     # (the kit's other versions', other drivers')
      if f != glBinPath and extractFilename(f).startsWith("gl-") and f.endsWith(".programs"):
        try: removeFile(f) except CatchableError: discard
    writeFile(glBinPath, d)
    setReportFact("OpenGL's programs written", $glBins.len & " to " & glBinPath)
  except CatchableError as e:
    setReportFact("OpenGL's programs written", "not: " & e.msg)

proc linkKey(vs, fs: GlShader; needHigh, half: bool): uint64 =
  (vs.info.hash * 0x100000001B3'u64) xor fs.info.hash xor (uint64(ord(needHigh)) shl 1) xor
    (uint64(ord(half)) shl 2) xor (uint64(ord(glsl3)) shl 3)

proc glLinked(p: GLuint; fs: GlShader; key: uint64) =
  ## (a program linked: its samplers on their units, its binary kept for the next start)
  glSamplers(p, fs)
  if glBinOk:
    var n: GLint
    gl.getProgramiv(p, GL_PROGRAM_BINARY_LENGTH, addr n)
    if n > 0:
      var b = (format: 0'u32, data: newString(int(n)))
      var got: GLsizei
      var fmt: GLenum
      gl.getProgramBinary(p, GLsizei(n), addr got, addr fmt, addr b.data[0])
      if got > 0:
        b.data.setLen(int(got))
        b.format = uint32(fmt)
        glBins[key] = b
        glBinsNew = true
        inc glBinMade

proc glLink(vs, fs: GlShader; needHigh = false; half = false): GLuint =
  ## (a program of two shaders, as GLSL ES 3.00 when the context is ES 3 -- both as 1.00 when it
  ## refuses one: a program's shaders are of one version --, its inputs at their locations, each
  ## sampler on the unit of its binding)
  let key = linkKey(vs, fs, needHigh, half)
  if glBinOk:
    glBins.withValue(key, b):
      # (0.99.24: linked before by this driver: its binary given back, nothing compiled)
      let p = gl.createProgram()
      gl.programBinary(p, GLenum(b.format), (if b.data.len > 0: addr b.data[0] else: nil), GLsizei(b.data.len))
      var ok: GLint
      gl.getProgramiv(p, GL_LINK_STATUS, addr ok)
      if ok != 0:
        glSamplers(p, fs)
        inc glBinRead
        return p
      gl.deleteProgram(p)
    glBins.del key                  # (refused -- another driver's since --: linked again)
  var v, f: GLuint
  if glsl3:
    v = compileAs(GL_VERTEX_SHADER, vs, needHigh, true)
    f = compileAs(GL_FRAGMENT_SHADER, fs, needHigh, true, half)
    if v == 0 or f == 0:
      if v != 0: gl.deleteShader(v)
      if f != 0: gl.deleteShader(f)
      v = 0
      f = 0
      gpuDebug("GLSL ES 3.00 refused a shader: compiled as 1.00")
  if v == 0:
    v = compileAs(GL_VERTEX_SHADER, vs, needHigh, false)
    f = compileAs(GL_FRAGMENT_SHADER, fs, needHigh, false, half)
  if v == 0 or f == 0:
    if v != 0: gl.deleteShader(v)
    if f != 0: gl.deleteShader(f)
    return 0
  let p = gl.createProgram()
  gl.attachShader(p, v)
  gl.attachShader(p, f)
  for (name, loc) in vs.info.inputs: gl.bindAttribLocation(p, GLuint(loc), cstring(name))
  if glBinOk and gl.programParameteri != nil: gl.programParameteri(p, GL_PROGRAM_BINARY_RETRIEVABLE_HINT, 1)
  gl.linkProgram(p)
  gl.deleteShader(v)
  gl.deleteShader(f)
  var ok: GLint
  gl.getProgramiv(p, GL_LINK_STATUS, addr ok)
  if ok == 0:
    gl.deleteProgram(p)
    return 0
  glLinked(p, fs, key)
  p

proc glLinkAhead(vs, fs: GlShader; needHigh = false): GLuint =
  ## (0.99.34) A program's compile and link begun and not waited for -- nothing asked of it --: a
  ## driver with `GL_KHR_parallel_shader_compile` compiles it on its own threads as the frames go
  ## on, and its first use finds it linked. 0: one kept from before (its binary is read at its use,
  ## at once) or none.
  if glBinOk and linkKey(vs, fs, needHigh, false) in glBins: return 0
  let v = gl.createShader(GL_VERTEX_SHADER)
  let f = gl.createShader(GL_FRAGMENT_SHADER)
  for (sh, src, k) in [(v, vs, GL_VERTEX_SHADER), (f, fs, GL_FRAGMENT_SHADER)]:
    var cs = cstring(shaderText(k, src, needHigh, glsl3))
    gl.shaderSource(sh, 1, addr cs, nil)
    gl.compileShader(sh)
  result = gl.createProgram()
  gl.attachShader(result, v)
  gl.attachShader(result, f)
  for (name, loc) in vs.info.inputs: gl.bindAttribLocation(result, GLuint(loc), cstring(name))
  if glBinOk and gl.programParameteri != nil:
    gl.programParameteri(result, GL_PROGRAM_BINARY_RETRIEVABLE_HINT, 1)
  gl.linkProgram(result)
  gl.deleteShader(v)                # (they go with the program)
  gl.deleteShader(f)

proc passShaders(f: FxPass): (GlShader, GlShader) =
  case f
  of fxBlit: (blitVertGl, blitFragGl)
  of fxDown: (fxVertGl, downFragGl)
  of fxBox: (fxVertGl, boxFragGl)
  of fxGlass: (fxVertGl, glassFragGl)
  of fxCopy: (fxVertGl, copyFragGl)
  of fxCut: (fxVertGl, cutFragGl)
  of fxLens: (fxVertGl, lensFragGl)
  of fxMaterial: (fxVertGl, materialFragGl)

proc glHasExt(name: string): bool =
  ## (an extension of the context: its list, or one by one in a core context)
  let all = gl.getString(GL_EXTENSIONS)
  if all != nil: return name in ($all).split(' ')
  discard gl.getError()             # (a core context refuses GL_EXTENSIONS there)
  if gl.getStringi == nil: return false
  var n: GLint
  gl.getIntegerv(GL_NUM_EXTENSIONS, addr n)
  for i in 0 ..< int(n):
    let e = gl.getStringi(GL_EXTENSIONS, GLuint(i))
    if e != nil and $e == name: return true

proc glNearest(t: GLuint; linear = false) =
  ## (the texture bound now read the nearest pixel, or between them; its edges clamped)
  let f = if linear: GL_LINEAR else: GL_NEAREST
  gl.texParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, f)
  gl.texParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, f)
  gl.texParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE)
  gl.texParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE)

proc glFormat(kind: TexKind): (GLenum, GLenum, GLint) =
  ## (a kind's format, type and rows' alignment)
  case kind
  of tkColor, tkTarget: (GL_RGBA, GL_UNSIGNED_BYTE, 4'i32)
  of tkMask: (GL_ALPHA, GL_UNSIGNED_BYTE, 1'i32)
  of tkRgb565: (GlRgb, GlShort565, 2'i32)
  of tkGrayAlpha: (GlLuminanceAlpha, GL_UNSIGNED_BYTE, 2'i32)
  of tkEtc2, tkEtc2Alpha: (GL_RGBA, GL_UNSIGNED_BYTE, 4'i32)   # (made by `glNewEtc2`)

proc newTexture(w, h: int; fmt: GLenum; filter = GL_NEAREST; data: pointer = nil): GLuint =
  ## (a texture of OpenGL's own: the filters' and the ink's, off the frame -- on the unit bound now)
  gl.genTextures(1, addr result)
  gl.bindTexture(GL_TEXTURE_2D, result)
  glNearest(result, filter == GL_LINEAR)
  gl.texImage2D(GL_TEXTURE_2D, 0, GLint(fmt), GLsizei(w), GLsizei(h), 0, fmt, GL_UNSIGNED_BYTE, data)

proc glDropState() =
  ## (all made in the context forgotten: a lost one is gone)
  glProg = 0
  glVbo = 0
  glIbo = 0
  glScaleLoc = -1
  glInstProg = 0
  glInstScaleLoc = -1
  glCornerVbo = 0
  glInstVbo = 0
  glTexSize.clear()
  glFbos.clear()
  for p in glPassProgs.mitems: p = 0
  for f in glPassFailed.mitems: f = false
  for p in glPassAhead.mitems: p = 0
  glPassLater = {}
  gpuPassesComing = false
  glEffectProgs.clear()
  glPassVbo = 0
  glMaskNow = 0
  glColorNow = 0
  glTargetTex = Tex(0)

proc glMakeProgram(): bool =
  glProg = glLink(mainVertGl, mainFragGl, half = true)
  if glProg == 0: return false
  glScaleLoc = gl.getUniformLocation(glProg, "uScale")
  gl.genBuffers(1, addr glVbo)
  # (0.99.23: the rectangles as instances, where the context has them -- else corners, as before)
  if glInstOk:
    glInstProg = glLink(instVertGl, mainFragGl, half = true)
    if glInstProg != 0:
      glInstScaleLoc = gl.getUniformLocation(glInstProg, "uScale")
      gl.genBuffers(1, addr glInstVbo)
      gl.genBuffers(1, addr glCornerVbo)
      var corners = [0'f32, 0, 1, 0, 1, 1, 0, 1]
      gl.bindBuffer(GL_ARRAY_BUFFER, glCornerVbo)
      gl.bufferData(GL_ARRAY_BUFFER, sizeof(corners), addr corners[0], GL_STATIC_DRAW)
      gl.useProgram(glProg)
    else: gpuDebug("the instances' program did not link: rectangles as corners")
  true

proc glBlendOver() =
  ## (what is drawn over what is there by its alpha; a clear window's frame keeps its alpha too,
  ## premultiplied)
  if glSeeThrough and gl.blendFuncSeparate != nil:
    gl.blendFuncSeparate(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA, GL_ONE, GL_ONE_MINUS_SRC_ALPHA)
  else: gl.blendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA)

proc glMaskAlpha() =
  ## (the frame's alpha left as it is -- written for a clear window's frame, and a texture's)
  gl.colorMask(1, 1, 1, if not glTargetFrame or (glSeeThrough and gl.blendFuncSeparate != nil): 1 else: 0)

proc glBlend(b: Blend) =
  case b
  of blOver:
    gl.enable(GL_BLEND)
    glBlendOver()
  of blCopy: gl.disable(GL_BLEND)
  of blKeepOut:
    gl.enable(GL_BLEND)
    gl.blendFunc(GL_ZERO, GL_ONE_MINUS_SRC_ALPHA)
  of blAdd:
    gl.enable(GL_BLEND)
    gl.blendFunc(GL_ONE, GL_ONE)

proc glScissor() =
  if glClipR.w > 0 and glClipR.h > 0:
    gl.enable(GL_SCISSOR_TEST)
    gl.scissor(GLint(glClipR.x), GLint(glTargetH - glClipR.y - glClipR.h), GLsizei(glClipR.w),
               GLsizei(glClipR.h))
  else: gl.disable(GL_SCISSOR_TEST)

proc glFbo(t: Tex): GLuint =
  ## (a target texture's framebuffer, made the first time; 0 when the driver cannot draw into it)
  if t == Tex(0): return GLuint(glScreenFb)
  result = glFbos.getOrDefault(uint32(t))
  if result != 0 or gl.genFramebuffers == nil: return
  gl.genFramebuffers(1, addr result)
  gl.bindFramebuffer(GL_FRAMEBUFFER, result)
  gl.framebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, GLuint(t), 0)
  if gl.checkFramebufferStatus(GL_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE:
    gl.deleteFramebuffers(1, addr result)
    result = 0
  else: glFbos[uint32(t)] = result
  gl.bindFramebuffer(GL_FRAMEBUFFER, glFbo(glTargetTex))

proc glSetTarget(t: Tex; frame: bool) =
  glTargetTex = t
  glTargetFrame = frame
  if t == Tex(0):
    glTargetW = glW
    glTargetH = glH
  else:
    let s = glTexSize.getOrDefault(uint32(t))
    glTargetW = s[0]
    glTargetH = s[1]
  if gl.bindFramebuffer != nil: gl.bindFramebuffer(GL_FRAMEBUFFER, glFbo(t))
  gl.viewport(0, 0, GLsizei(glTargetW), GLsizei(glTargetH))
  glMaskAlpha()
  glScissor()

proc glSayScale() =
  ## (0.99.61) The size of what is drawn into, told to the programs of the frame's rectangles where it changed: the
  ## frame's own was, and a picture of another size (`pictureOnGpu`'s) had all in its corner. `glProg` in use, and left so.
  if glTargetW == glScaledW and glTargetH == glScaledH: return
  glScaledW = glTargetW
  glScaledH = glTargetH
  let (sx, sy) = (2'f32 / float32(max(1, glTargetW)), 2'f32 / float32(max(1, glTargetH)))
  gl.uniform2f(glScaleLoc, sx, sy)
  if glInstProg != 0:
    gl.useProgram(glInstProg)
    gl.uniform2f(glInstScaleLoc, sx, sy)
    gl.useProgram(glProg)

# ---- the backend's procs ----------------------------------------------------------------------------

when androidApp:
  # (0.99.26: when each frame was on the glass -- the glue's EGL_ANDROID_get_frame_timestamps)
  proc glueGlFrameId(): int64 {.importc: "uirelays_gl_frame_id", cdecl.}
  proc glueGlGlassNs(id: int64): int64 {.importc: "uirelays_gl_glass_ns", cdecl.}

proc glStart(why: var string): bool {.nimcall.} =
  if gpuRelays.startGpu == nil or gpuRelays.gpuProc == nil or not gpuRelays.startGpu():
    why = "no OpenGL context on the window"
    return false
  let es = gpuRelays.gpuIsEs == nil or gpuRelays.gpuIsEs()
  if not gl.loadGl(gpuRelays.gpuProc, es):
    why = "the driver's OpenGL lacks functions the kit needs"
    if gpuRelays.stopGpu != nil: gpuRelays.stopGpu()
    return false
  glRenderer = $gl.getString(GL_RENDERER)
  glVersion = $gl.getString(GL_VERSION)
  if glVersion.endsWith("(Vulkan)"): glRenderer.add " (Vulkan)"   # (0.99.3: which way it draws)
  glsl3 = es and glVersion.startsWith("OpenGL ES 3") and getEnv("RETRO_GLES2") != "1"
  gpuDebug("version: " & glVersion & (if glsl3: " (GLSL ES 3.00)" else: ""))
  let lr = glRenderer.toLowerAscii
  glSoftware = "llvmpipe" in lr or "softpipe" in lr or "swiftshader" in lr or "software" in lr or
               "swrast" in lr
  var mt: GLint
  gl.getIntegerv(GL_MAX_TEXTURE_SIZE, addr mt)
  glMaxTex = clamp(int(mt), 256, 8192)
  # (0.99.22: ETC2 read as it is -- OpenGL ES 3 has it, OpenGL from 4.3 too; the channels swapped
  # by the texture -- 3.3 and ES 3 -- for the kit's shader, which reads its pictures blue first)
  let ver = glVersion.split(' ')
  let num = if es: (if ver.len > 2: ver[2] else: "") else: (if ver.len > 0: ver[0] else: "")
  let major = (try: parseInt(num.split('.')[0]) except ValueError: 0)
  let minor = (try: parseInt(num.split('.')[1]) except ValueError, IndexDefect: 0)
  glEtc2 = gl.compressedTexImage2D != nil and getEnv("RETRO_ETC2") != "0" and
           (if es: major >= 3 else: major > 4 or (major == 4 and minor >= 3))
  # (0.99.23: a rectangle a record, drawn as an instance -- ES 3, OpenGL 3.3)
  glInstOk = gl.vertexAttribDivisor != nil and gl.drawElementsInstanced != nil and gl.drawElements != nil and
             (if es: major >= 3 else: major > 3 or (major == 3 and minor >= 3))
  glGen = -1
  glDropState()
  glBinsLoad()
  # (0.99.34: where the driver compiles on threads of its own, every effect's program begun now --
  # the frosted glass, the blurs, the lens --, not on the frame that first draws one)
  glParallel = gl.maxShaderCompilerThreads != nil and getEnv("RETRO_GL_AHEAD") != "0" and
               (glHasExt("GL_KHR_parallel_shader_compile") or glHasExt("GL_ARB_parallel_shader_compile"))
  if glParallel:
    gl.maxShaderCompilerThreads(0xFFFF_FFFF'u32)   # (as many as the driver likes)
    for f in FxPass:
      let (vs, fs) = passShaders(f)
      glPassAhead[f] = glLinkAhead(vs, fs, needHigh = true)
    gpuDebug("programs compiled ahead by the driver's threads (GL_KHR_parallel_shader_compile)")
  when androidApp:
    # (0.99.26: the window's own EGL surface tells when its frames were on the glass: asked)
    if glueGlFrameId() >= 0:
      gpuPresentId = proc (): int64 {.nimcall.} = max(0'i64, glueGlFrameId())
      gpuGlassNs = proc (id: int64): int64 {.nimcall.} = glueGlGlassNs(id)
  true

proc glStop() {.nimcall.} =
  glBinsSave()
  gpuPresentId = nil
  gpuGlassNs = nil
  if gl.ok and glGen >= 0:
    if glVbo != 0: gl.deleteBuffers(1, addr glVbo)
    if glIbo != 0: gl.deleteBuffers(1, addr glIbo)
    if glProg != 0: gl.deleteProgram(glProg)
    # (0.99.60: the instances' too: left in a context that lives on -- a web page's --, at each change of who draws)
    if glInstVbo != 0: gl.deleteBuffers(1, addr glInstVbo)
    if glCornerVbo != 0: gl.deleteBuffers(1, addr glCornerVbo)
    if glInstProg != 0: gl.deleteProgram(glInstProg)
    if glPassVbo != 0: gl.deleteBuffers(1, addr glPassVbo)
    for p in glPassProgs:
      if p != 0: gl.deleteProgram(p)
    for _, p in glEffectProgs:
      if p > 0: gl.deleteProgram(GLuint(p))
    for p in glPassAhead:
      if p != 0: gl.deleteProgram(p)
    for fb in glFbos.values:
      var id = fb
      gl.deleteFramebuffers(1, addr id)
  glDropState()
  glGen = -1
  if gpuRelays.stopGpu != nil: gpuRelays.stopGpu()

proc glTargets(): bool =
  gl.genFramebuffers != nil and gl.bindFramebuffer != nil and gl.framebufferTexture2D != nil and
    gl.checkFramebufferStatus != nil and gl.deleteFramebuffers != nil and gl.disableVertexAttribArray != nil

proc glInfo(): GpuInfo {.nimcall.} =
  GpuInfo(api: gaGl, renderer: glRenderer, version: glVersion, software: glSoftware, maxTexture: glMaxTex,
          shaders: (if glsl3: "GLSL ES 3.00" elif gl.es: "GLSL ES 1.00" else: "GLSL 1.10"),
          instances: glInstOk,
          targets: glTargets(),
          copies: glTargets() and gl.copyTexSubImage2D != nil,
          blendColor: gl.blendColor != nil, etc2: glEtc2)

proc glReady(): bool {.nimcall.} = gpuRelays.gpuReady == nil or gpuRelays.gpuReady()

proc glGeneration(): int {.nimcall.} =
  if gpuRelays.gpuGeneration != nil: gpuRelays.gpuGeneration() else: 0

proc glBufferAge(): int {.nimcall.} =
  if gpuRelays.gpuBufferAge != nil: gpuRelays.gpuBufferAge() else: 0

proc glBegin(w, h: int; seeThrough: bool): bool {.nimcall.} =
  ## (a frame begins: the programs made in a new context; the state frames are drawn in)
  let g = glGeneration()
  if g != glGen:
    glDropState()
    glGen = g
    if not glMakeProgram(): return false
  glW = w
  glH = h
  glSeeThrough = seeThrough
  if gl.genFramebuffers != nil and gl.bindFramebuffer != nil:
    var bound: GLint
    gl.getIntegerv(GL_FRAMEBUFFER_BINDING, addr bound)
    var ours = false
    for fb in glFbos.values:
      if GLint(fb) == bound: ours = true
    if not ours: glScreenFb = bound
  gl.useProgram(glProg)
  gl.disable(GL_DEPTH_TEST)
  gl.disable(GL_CULL_FACE)
  gl.disable(GL_DITHER)
  gl.enable(GL_BLEND)
  glBlendOver()
  glClipR = Rect()
  glSetTarget(Tex(0), true)
  glScaledW = 0
  glSayScale()
  glMaskNow = 0
  glColorNow = 0
  true

proc glNewEtc2(w, h: int; kind: TexKind; data: pointer): Tex =
  ## (0.99.22: an ETC2 picture as it is -- red and blue swapped as it is read, as the kit's own
  ## pictures are kept blue first)
  if not glEtc2 or data == nil: return Tex(0)
  const
    SwizzleR = 0x8E42'u32
    SwizzleB = 0x8E44'u32
    GlRed = 0x1903'i32
    GlBlue = 0x1905'i32
  let alpha = kind == tkEtc2Alpha
  let size = ((w + 3) div 4) * ((h + 3) div 4) * (if alpha: 16 else: 8)
  var id: GLuint
  gl.activeTexture(GL_TEXTURE0 + 3)
  gl.genTextures(1, addr id)
  gl.bindTexture(GL_TEXTURE_2D, id)
  glNearest(id)
  gl.texParameteri(GL_TEXTURE_2D, SwizzleR, GlBlue)
  gl.texParameteri(GL_TEXTURE_2D, SwizzleB, GlRed)
  discard gl.getError()
  gl.compressedTexImage2D(GL_TEXTURE_2D, 0, (if alpha: 0x9278'u32 else: 0x9274'u32), GLsizei(w),
                          GLsizei(h), 0, GLsizei(size), data)
  let err = gl.getError()
  gl.bindTexture(GL_TEXTURE_2D, 0)
  if err != 0:
    gl.deleteTextures(1, addr id)
    glEtc2 = false                     # (the driver said it had it, and refused it: not asked again)
    gpuDebug("ETC2 refused (" & $err & "): pictures unpacked for the GPU")
    return Tex(0)
  result = Tex(id)
  glTexSize[id] = (w, h, kind)

proc glNewTexture(w, h: int; kind: TexKind; data: pointer): Tex {.nimcall.} =
  if kind in {tkEtc2, tkEtc2Alpha}: return glNewEtc2(w, h, kind, data)
  let (fmt, typ, align) = glFormat(kind)
  var id: GLuint
  gl.activeTexture(GL_TEXTURE0 + 3)
  gl.genTextures(1, addr id)
  gl.bindTexture(GL_TEXTURE_2D, id)
  glNearest(id)
  gl.pixelStorei(GL_UNPACK_ALIGNMENT, align)
  # (0.99.56: a big empty one -- an atlas grown -- asked whether there was room for it, as the other backends say:
  # it was taken for made, and what went into it was never seen. Not each picture: the question waits for the GPU)
  let big = data == nil and w * h >= 2048 * 2048
  if big: discard gl.getError()
  gl.texImage2D(GL_TEXTURE_2D, 0, GLint(fmt), GLsizei(w), GLsizei(h), 0, fmt, typ, data)
  let full = big and gl.getError() == GL_OUT_OF_MEMORY
  gl.pixelStorei(GL_UNPACK_ALIGNMENT, 4)
  gl.bindTexture(GL_TEXTURE_2D, 0)
  if full:
    gl.deleteTextures(1, addr id)
    return Tex(0)
  result = Tex(id)
  glTexSize[id] = (w, h, kind)
  if kind == tkTarget and glFbo(result) == 0:
    gl.deleteTextures(1, addr id)
    glTexSize.del uint32(result)
    result = Tex(0)

proc glUpdateTexture(t: Tex; kind: TexKind; x, y, w, h: int; data: pointer) {.nimcall.} =
  if kind in {tkEtc2, tkEtc2Alpha}: return        # (made whole only)
  let (fmt, typ, align) = glFormat(kind)
  gl.activeTexture(GL_TEXTURE0 + 3)
  gl.bindTexture(GL_TEXTURE_2D, GLuint(t))
  gl.pixelStorei(GL_UNPACK_ALIGNMENT, align)
  gl.texSubImage2D(GL_TEXTURE_2D, 0, GLint(x), GLint(y), GLsizei(w), GLsizei(h), fmt, typ, data)
  gl.pixelStorei(GL_UNPACK_ALIGNMENT, 4)
  gl.bindTexture(GL_TEXTURE_2D, 0)

proc glAsPicture(t: Tex): bool {.nimcall.} =
  ## (0.99.52) A target read as the bitmaps are, blue first: the texture says so to who reads it
  ## (OpenGL ES 3, OpenGL 3.3); what draws into it does not see it.
  if not glsl3 or GLuint(t) == 0: return false
  gl.activeTexture(GL_TEXTURE0 + 3)
  gl.bindTexture(GL_TEXTURE_2D, GLuint(t))
  gl.texParameteri(GL_TEXTURE_2D, GLenum(0x8E42), GLint(0x1905))     # (SWIZZLE_R: BLUE)
  gl.texParameteri(GL_TEXTURE_2D, GLenum(0x8E44), GLint(0x1903))     # (SWIZZLE_B: RED)
  gl.bindTexture(GL_TEXTURE_2D, 0)
  true

proc glFreeTexture(t: Tex) {.nimcall.} =
  var id = GLuint(t)
  if id == 0: return
  glFbos.withValue(id, fb):
    var f = fb[]
    gl.deleteFramebuffers(1, addr f)
  glFbos.del id
  glTexSize.del id
  if glMaskNow == id: glMaskNow = 0
  if glColorNow == id: glColorNow = 0
  gl.deleteTextures(1, addr id)

proc glTarget(t: Tex; frame: bool) {.nimcall.} = glSetTarget(t, frame)

proc glClip(r: Rect) {.nimcall.} =
  glClipR = r
  glScissor()

proc glClear(color: uint32; alpha: uint8) {.nimcall.} =
  gl.colorMask(1, 1, 1, 1)
  gl.clearColor(float32((color shr 16) and 255) / 255, float32((color shr 8) and 255) / 255,
                float32(color and 255) / 255, float32(alpha) / 255)
  gl.clear(GL_COLOR_BUFFER_BIT)
  glMaskAlpha()

proc glQuadIndices(): bool =
  ## (the rectangles' indices bound -- each rectangle's four corners as two triangles, 0 1 2 and
  ## 0 2 3 --, made the first time; false: the GPU has no drawElements, the triangles are written
  ## out)
  if gl.drawElements == nil: return false
  if glIbo == 0:
    gl.genBuffers(1, addr glIbo)
    if glIbo == 0: return false
    var idx = newSeq[uint16](QuadsPerDraw * 6)
    for q in 0 ..< QuadsPerDraw:
      let b = uint16(q * 4)
      idx[q * 6] = b
      idx[q * 6 + 1] = b + 1
      idx[q * 6 + 2] = b + 2
      idx[q * 6 + 3] = b
      idx[q * 6 + 4] = b + 2
      idx[q * 6 + 5] = b + 3
    gl.bindBuffer(GL_ELEMENT_ARRAY_BUFFER, glIbo)
    gl.bufferData(GL_ELEMENT_ARRAY_BUFFER, idx.len * sizeof(uint16), addr idx[0], GL_STATIC_DRAW)
  else:
    gl.bindBuffer(GL_ELEMENT_ARRAY_BUFFER, glIbo)   # (other code may have bound its own)
  true

var glCalls = 0   ## (the draw calls of the last `draw`)

proc glDrawAll(v: openArray[Vtx]; r: openArray[Inst]; b: openArray[Batch]; mask, color: Tex;
               blend: Blend) =
  ## The rectangles: their corners sent once each (four a rectangle, the indices kept on the
  ## GPU), drawn in as few calls as their textures and blending allow. (0.99.23) A batch of
  ## records (`Batch.inst`): each rectangle an instance of the square's four corners.
  glCalls = 0
  if v.len == 0 and r.len == 0: return
  gl.useProgram(glProg)
  glSayScale()
  if GLuint(mask) != glMaskNow:
    gl.activeTexture(GL_TEXTURE0)
    gl.bindTexture(GL_TEXTURE_2D, GLuint(mask))
    glMaskNow = GLuint(mask)
  if GLuint(color) != glColorNow:
    gl.activeTexture(GL_TEXTURE0 + 1)
    gl.bindTexture(GL_TEXTURE_2D, GLuint(color))
    glColorNow = GLuint(color)
  glBlend(blend)
  let indexed = glQuadIndices()
  if r.len > 0:
    gl.bindBuffer(GL_ARRAY_BUFFER, glInstVbo)
    gl.bufferData(GL_ARRAY_BUFFER, r.len * sizeof(Inst), unsafeAddr r[0], GL_STREAM_DRAW)
  gl.bindBuffer(GL_ARRAY_BUFFER, glVbo)
  if v.len == 0: discard
  elif indexed:
    gl.bufferData(GL_ARRAY_BUFFER, v.len * sizeof(Vtx), unsafeAddr v[0], GL_STREAM_DRAW)
  else:
    glFlat6.setLen(v.len div 4 * 6)
    for q in 0 ..< v.len div 4:
      glFlat6[q * 6] = v[q * 4]
      glFlat6[q * 6 + 1] = v[q * 4 + 1]
      glFlat6[q * 6 + 2] = v[q * 4 + 2]
      glFlat6[q * 6 + 3] = v[q * 4]
      glFlat6[q * 6 + 4] = v[q * 4 + 2]
      glFlat6[q * 6 + 5] = v[q * 4 + 3]
    gl.bufferData(GL_ARRAY_BUFFER, glFlat6.len * sizeof(Vtx), addr glFlat6[0], GL_STREAM_DRAW)
  let st = GLsizei(sizeof(Vtx))
  var window = -1                       # (the 16,384 rectangles the attributes point at)
  var instNow = false                   # (0.99.23: the instances' program and attributes on)
  template pointAt(w: int) =
    if w != window:
      window = w
      gl.bindBuffer(GL_ARRAY_BUFFER, glVbo)
      let off = w * QuadsPerDraw * 4 * sizeof(Vtx)
      gl.vertexAttribPointer(0, 2, GL_FLOAT, 0, st, cast[pointer](off))
      gl.vertexAttribPointer(1, 2, GL_FLOAT, 0, st, cast[pointer](off + 8))
      gl.vertexAttribPointer(2, 4, GL_UNSIGNED_BYTE, 1, st, cast[pointer](off + 16))
      gl.vertexAttribPointer(3, 4, GL_UNSIGNED_BYTE, 1, st, cast[pointer](off + 20))
      gl.vertexAttribPointer(4, 4, GL_FLOAT, 0, st, cast[pointer](off + 24))
  template cornersOn() =
    # (back from records: the corners' program, its attributes one a vertex again)
    if instNow:
      instNow = false
      gl.useProgram(glProg)
      for i in 1'u32 .. 6'u32: gl.vertexAttribDivisor(i, 0)
      if gl.disableVertexAttribArray != nil:
        gl.disableVertexAttribArray(5)
        gl.disableVertexAttribArray(6)
      window = -1
  template recordsAt(first: int32) =
    # (a batch of records: the square's corners one a vertex, the records one an instance, from
    # the batch's first -- no base instance in OpenGL ES 3: its attributes pointed there)
    if not instNow:
      instNow = true
      gl.useProgram(glInstProg)
      gl.bindBuffer(GL_ARRAY_BUFFER, glCornerVbo)
      gl.vertexAttribPointer(0, 2, GL_FLOAT, 0, 8, nil)
      gl.vertexAttribDivisor(0, 0)
      for i in 1'u32 .. 6'u32:
        gl.enableVertexAttribArray(i)
        gl.vertexAttribDivisor(i, 1)
    gl.bindBuffer(GL_ARRAY_BUFFER, glInstVbo)
    let ist = GLsizei(sizeof(Inst))
    let off = int(first) * sizeof(Inst)
    gl.vertexAttribPointer(1, 4, GL_FLOAT, 0, ist, cast[pointer](off))
    gl.vertexAttribPointer(2, 4, GL_FLOAT, 0, ist, cast[pointer](off + 16))
    gl.vertexAttribPointer(3, 4, GL_UNSIGNED_BYTE, 1, ist, cast[pointer](off + 32))
    gl.vertexAttribPointer(4, 4, GL_UNSIGNED_BYTE, 1, ist, cast[pointer](off + 36))
    gl.vertexAttribPointer(5, 4, GL_UNSIGNED_BYTE, 1, ist, cast[pointer](off + 40))
    gl.vertexAttribPointer(6, 4, GL_FLOAT, 0, ist, cast[pointer](off + 48))
  if v.len > 0: pointAt(0)
  for i in 0'u32 .. 4'u32: gl.enableVertexAttribArray(i)
  gl.activeTexture(GL_TEXTURE0 + 2)
  var lcdNow = 0'u32
  var texNow = GLuint(0)
  var linearNow = -1
  for bt in b:
    if bt.count <= 0: continue
    if bt.lcd != lcdNow and blend == blOver:
      # (strips: the text's color times each strip's coverage, over what is
      # there times the rest -- one pass, the color the blend constant)
      if bt.lcd != 0:
        gl.blendFunc(GL_CONSTANT_COLOR, GL_ONE_MINUS_SRC_COLOR)
        gl.blendColor(GLf32((bt.lcd shr 16) and 255) / 255, GLf32((bt.lcd shr 8) and 255) / 255,
                      GLf32(bt.lcd and 255) / 255, 1)
      else:
        glBlendOver()
      lcdNow = bt.lcd
    if bt.tex != Tex(0) and (GLuint(bt.tex) != texNow or ord(bt.linear) != linearNow):
      # (a picture's texture: bound and its filter set only when another)
      gl.bindTexture(GL_TEXTURE_2D, GLuint(bt.tex))
      let f = if bt.linear: GL_LINEAR else: GL_NEAREST
      gl.texParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, f)
      gl.texParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, f)
      texNow = GLuint(bt.tex)
      linearNow = ord(bt.linear)
    if bt.inst:
      if glInstProg == 0 or not indexed: continue      # (not asked for: `drawInst` is nil then)
      recordsAt(bt.first)
      gl.drawElementsInstanced(GL_TRIANGLES, 6, GL_UNSIGNED_SHORT, nil, GLsizei(bt.count))
      inc glCalls
      continue
    cornersOn()
    if indexed:
      var q = bt.first div 4
      let qEnd = (bt.first + bt.count) div 4
      while q < qEnd:
        let w = q div QuadsPerDraw
        pointAt(w)
        let n = min(qEnd, (w + 1) * QuadsPerDraw) - q
        gl.drawElements(GL_TRIANGLES, GLsizei(n * 6), GL_UNSIGNED_SHORT,
                        cast[pointer]((q - w * QuadsPerDraw) * 6 * sizeof(uint16)))
        inc glCalls
        q += n
    else:
      gl.drawArrays(GL_TRIANGLES, GLint(bt.first div 4 * 6), GLsizei(bt.count div 4 * 6))
      inc glCalls
  cornersOn()
  if lcdNow != 0: glBlendOver()
  if blend != blOver: glBlend(blOver)

proc glDraw(v: openArray[Vtx]; b: openArray[Batch]; mask, color: Tex; blend: Blend) {.nimcall.} =
  glDrawAll(v, [], b, mask, color, blend)

var
  glSpareV: seq[Vtx]
  glSpareB: seq[Batch]              ## (records drawn as corners after all: lists kept)

proc glDrawInst(v: openArray[Vtx]; r: openArray[Inst]; b: openArray[Batch]; mask, color: Tex;
                blend: Blend) {.nimcall.} =
  ## (0.99.23) `glDraw`, its batches of records drawn as instances -- as corners where their
  ## program did not link)
  if r.len == 0 or (glInstProg != 0 and glQuadIndices()):
    glDrawAll(v, r, b, mask, color, blend)
    return
  glSpareV.setLen(0)
  glSpareB.setLen(0)
  for bt in b:
    var c = bt
    c.first = int32(glSpareV.len)
    if bt.inst:
      for k in bt.first ..< bt.first + bt.count: glSpareV.addCorners(r[k])
      c.count = bt.count * 4
      c.inst = false
    else:
      for k in bt.first ..< bt.first + bt.count: glSpareV.add v[k]
    glSpareB.add c
  glDrawAll(glSpareV, [], glSpareB, mask, color, blend)

proc glCopyOut(src: Rect; dst: Tex): bool {.nimcall.} =
  if gl.copyTexSubImage2D == nil or src.w <= 0 or src.h <= 0: return false
  gl.activeTexture(GL_TEXTURE0 + 3)
  gl.bindTexture(GL_TEXTURE_2D, GLuint(dst))
  gl.copyTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, GLint(src.x), GLint(glTargetH - src.y - src.h), GLsizei(src.w),
                       GLsizei(src.h))
  gl.bindTexture(GL_TEXTURE_2D, 0)
  true

proc glLinkDone(p: GLuint): bool =
  ## (0.99.37: the driver's threads done with a program linked ahead -- GL_COMPLETION_STATUS_KHR --:
  ## asking its link status before would wait for them)
  var done: GLint = 1
  gl.getProgramiv(p, GLenum(0x91B1), addr done)
  discard gl.getError()                # (a driver that does not know it: done)
  done != 0

proc glPassProgram(f: FxPass): GLuint =
  if glPassProgs[f] != 0 or glPassFailed[f]: return glPassProgs[f]
  # (frosted glass's sums of whole levels, the copies' places want 32-bit floats: without them, the CPU)
  let (vs, fs) = passShaders(f)
  var p: GLuint
  if glPassAhead[f] != 0 and not gpuPassesWait and f != fxBlit and not glLinkDone(glPassAhead[f]):
    # (0.99.37: still compiling -- not waited for: this frame draws it the other way)
    glPassLater.incl f
    gpuPassesComing = true
    return 0
  if glPassAhead[f] != 0:
    # (0.99.34: linked ahead -- asked now, waited for only if the driver is not done)
    p = glPassAhead[f]
    glPassAhead[f] = 0
    var ok: GLint
    gl.getProgramiv(p, GL_LINK_STATUS, addr ok)
    if ok != 0: glLinked(p, fs, linkKey(vs, fs, true, false))
    else:
      gl.deleteProgram(p)
      p = 0
  if p == 0: p = glLink(vs, fs, needHigh = true)   # (as GLSL ES 1.00 too, if 3.00 was refused)
  if p == 0: glPassFailed[f] = true
  glPassProgs[f] = p
  if f in glPassLater:
    glPassLater.excl f
    gpuPassesComing = glPassLater != {}
    gpuPassesCame = true
  p

proc glParams(p: GLuint; sh: GlShader; params: openArray[float32]) =
  ## (a pass's numbers set, as its shader names them)
  var i = 0
  for (name, n, _) in sh.info.params:
    let loc = gl.getUniformLocation(p, cstring(name))
    if i + n > params.len: break
    case n
    of 1: gl.uniform1f(loc, params[i])
    of 2: gl.uniform2f(loc, params[i], params[i + 1])
    of 3:
      if gl.uniform3f != nil: gl.uniform3f(loc, params[i], params[i + 1], params[i + 2])
    of 4: gl.uniform4f(loc, params[i], params[i + 1], params[i + 2], params[i + 3])
    else: discard
    i += n

proc glQuad(p: GLuint; sh: GlShader; blit: bool; src, dst: Tex; area: Rect; params: openArray[float32];
            blend: Blend): bool =
  ## (a pass's square drawn with program `p` -- the kit's passes, an app's effect)
  let into = dst != Tex(0)
  var tw = glTargetW
  var th = glTargetH
  if into:
    let s = glTexSize.getOrDefault(uint32(dst))
    tw = s[0]
    th = s[1]
    let fb = glFbo(dst)
    if fb == 0: return false
    gl.bindFramebuffer(GL_FRAMEBUFFER, fb)
    gl.viewport(0, 0, GLsizei(tw), GLsizei(th))
    gl.disable(GL_SCISSOR_TEST)
    gl.colorMask(1, 1, 1, 1)
  let a = if area.w > 0 and area.h > 0: area else: rect(0, 0, tw, th)
  var v: array[12, float32]
  if blit:
    # (its square in 0..1: the kept frame's place where it is drawn, rows from the bottom)
    let x0 = float32(a.x) / float32(tw)
    let x1 = float32(a.x + a.w) / float32(tw)
    let y0 = float32(th - a.y - a.h) / float32(th)
    let y1 = float32(th - a.y) / float32(th)
    v = [x0, y0, x1, y0, x1, y1, x0, y0, x1, y1, x0, y1]
  else:
    let x0 = float32(a.x) / float32(tw) * 2 - 1
    let x1 = float32(a.x + a.w) / float32(tw) * 2 - 1
    let y0 = 1 - float32(a.y) / float32(th) * 2
    let y1 = 1 - float32(a.y + a.h) / float32(th) * 2
    v = [x0, y1, x1, y1, x0, y0, x0, y0, x1, y1, x1, y0]
  if glPassVbo == 0: gl.genBuffers(1, addr glPassVbo)
  gl.bindBuffer(GL_ARRAY_BUFFER, glPassVbo)
  gl.bufferData(GL_ARRAY_BUFFER, sizeof(v), addr v[0], GL_STREAM_DRAW)
  for i in 1'u32 .. 3'u32: gl.disableVertexAttribArray(i)
  gl.vertexAttribPointer(0, 2, GL_FLOAT, 0, 8, nil)
  gl.enableVertexAttribArray(0)
  gl.useProgram(p)
  glParams(p, sh, params)
  gl.activeTexture(GL_TEXTURE0)
  gl.bindTexture(GL_TEXTURE_2D, GLuint(src))
  glMaskNow = GLuint(src)            # (unit 0 holds it now: the mask atlas bound again at the next draw)
  glBlend(blend)
  if blit: gl.colorMask(1, 1, 1, 1)    # (the screen's alpha written: whole, or a clear frame's)
  gl.drawArrays(GL_TRIANGLES, 0, 6)
  result = gl.getError() == GL_NO_ERROR
  gl.bindTexture(GL_TEXTURE_2D, 0)
  glMaskNow = 0
  glBlend(blOver)
  gl.useProgram(glProg)
  if into: glSetTarget(glTargetTex, glTargetFrame)
  else: glMaskAlpha()

proc glFx(f: FxPass; src, dst: Tex; area: Rect; params: openArray[float32]; blend: Blend): bool {.nimcall.} =
  let p = glPassProgram(f)
  if p == 0: return false
  let sh = case f
           of fxBlit: blitFragGl
           of fxDown: downFragGl
           of fxBox: boxFragGl
           of fxGlass: glassFragGl
           of fxCopy: copyFragGl
           of fxCut: cutFragGl
           of fxLens: lensFragGl
           of fxMaterial: materialFragGl
  glQuad(p, sh, f == fxBlit, src, dst, area, params, blend)

proc glCanPass(f: FxPass): bool {.nimcall.} = glPassProgram(f) != 0

proc glEffect(e: GpuEffect; src, dst: Tex; params: openArray[float32]): bool {.nimcall.} =
  ## (0.99.34) An app's effect over all of `dst`: its program linked the first time (none: false, the
  ## processor's proc then), its block's numbers set as its uniforms are named
  let sh = GlShader(info: e.info, es100: e.es100, es300: e.es300)
  var p = glEffectProgs.getOrDefault(e.id, -1)
  if p < 0:
    p = int(glLink(fxVertGl, sh, needHigh = true))
    if p == 0: gpuDebug("an effect's program not linked: " & e.info.name)
    glEffectProgs[e.id] = p
  if p == 0: return false
  var ordered: seq[float32]
  for (name, n, off) in e.info.params:
    for k in 0 ..< n: ordered.add (if off div 4 + k < params.len: params[off div 4 + k] else: 0'f32)
  glQuad(GLuint(p), sh, false, src, dst, Rect(), ordered, blCopy)

proc glReadBack(r: Rect; into: var seq[uint32]) {.nimcall.} =
  if r.w <= 0 or r.h <= 0: return
  var raw = newSeq[uint8](r.w * r.h * 4)
  gl.pixelStorei(GL_PACK_ALIGNMENT, 4)
  gl.readPixels(GLint(r.x), GLint(glTargetH - r.y - r.h), GLsizei(r.w), GLsizei(r.h), GL_RGBA,
                GL_UNSIGNED_BYTE, addr raw[0])
  for y in 0 ..< r.h:
    let s0 = (r.h - 1 - y) * r.w * 4
    for x in 0 ..< r.w:
      let i = s0 + x * 4
      into.add (uint32(raw[i + 3]) shl 24) or (uint32(raw[i]) shl 16) or (uint32(raw[i + 1]) shl 8) or
               uint32(raw[i + 2])

proc glPresent(damage: openArray[Rect]): bool {.nimcall.} =
  if glsl3 and gl.invalidateFramebuffer != nil:
    # (0.99.1: the screen's depth and stencil not kept past the frame -- a tile-based GPU, a
    # phone's, writes none of them back to memory; its colors are kept, drawn in part next time)
    # (GL_DEPTH, GL_STENCIL of the system's framebuffer; an iOS one is the app's own: its attachments)
    var gone = if glScreenFb == 0: [0x1801'u32, 0x1802'u32] else: [0x8D00'u32, 0x8D20'u32]
    gl.bindFramebuffer(GL_FRAMEBUFFER, GLuint(glScreenFb))
    gl.invalidateFramebuffer(GL_FRAMEBUFFER, 2, addr gone[0])
  if damage.len > 0 and gpuRelays.swapGpuDamage != nil: gpuRelays.swapGpuDamage(damage)
  else: gpuRelays.swapGpu == nil or gpuRelays.swapGpu()

proc glWarm(): bool {.nimcall.} =
  ## (0.99.37) One more pass's program linked while nothing moves -- the frosted glass, the blurs, the
  ## rows moved: linked at its first use, it stopped that frame --, one the driver's threads still
  ## compile left to them; then the programs linked kept on the disk. False when nothing is left.
  if glGen < 0 or glProg == 0: return false
  for f in FxPass:
    if glPassProgs[f] != 0 or glPassFailed[f]: continue
    if glPassAhead[f] != 0 and not glLinkDone(glPassAhead[f]): continue
    discard glPassProgram(f)
    return true
  if glBinsNew:
    glBinsSave()
    return true
  false

proc glTrim() {.nimcall.} =
  ## (0.99.24: short of memory, in the background, at rest -- the programs linked since kept on the
  ## disk; Android may end the app without `stop`)
  glBinsSave()

proc glBackend(): GpuBackend {.nimcall.} =
  GpuBackend(api: gaGl, start: glStart, stop: glStop, info: glInfo, ready: glReady, generation: glGeneration,
             bufferAge: glBufferAge, begin: glBegin, newTexture: glNewTexture, updateTexture: glUpdateTexture,
             freeTexture: glFreeTexture, target: glTarget, clip: glClip, clear: glClear, draw: glDraw,
             drawInst: glDrawInst,
             copyOut: glCopyOut, fx: glFx, effect: glEffect, asPicture: glAsPicture, canPass: glCanPass, readBack: glReadBack, present: glPresent, trim: glTrim,
             drawCalls: proc (): int {.nimcall.} = glCalls, warm: glWarm)

when not tinyNoGl: gpuBackendMakers[gaGl] = glBackend   # (0.99.47: not in a tiny program, unless it asks)
