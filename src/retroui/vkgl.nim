# (0.99.2) The GPU renderer's OpenGL ES on Vulkan: included by vulkan.nim.
#
# `retroui/gfx`'s GPU renderer speaks the part of OpenGL ES its `GlTable` names; here each of
# those calls is done with Vulkan -- textures as images, its buffers copied into a ring the GPU
# reads, its programs SPIR-V made ahead from the very sources it gives (`vkglspv`, by
# tools/vulkan/build_glspv.py), a pipeline for each state it draws in, its framebuffers render
# passes -- and a frame drawn into an image of its own, kept from frame to frame (the renderer
# draws only what changed), put on the window's swapchain turned the right way up as it is
# shown. Images are kept as OpenGL keeps them (row 0 at the bottom): what is drawn into a
# texture and sampled again, read back, or scissored has OpenGL's numbers unchanged.
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

type
  VkExtent3 = object
    w, h, d: uint32
  VkImageCreateInfo = object
    sType: int32
    pNext: pointer
    flags: VkFlags
    imageType, format: int32
    extent: VkExtent3
    mipLevels, arrayLayers, samples: uint32
    tiling: int32
    usage: VkFlags
    sharingMode: int32
    queueFamilyIndexCount: uint32
    pQueueFamilyIndices: pointer
    initialLayout: int32
  VkComponents = object
    r, g, b, a: int32
  VkSubRange = object
    aspectMask, baseMipLevel, levelCount, baseArrayLayer, layerCount: uint32
  VkImageViewCreateInfo = object
    sType: int32
    pNext: pointer
    flags: VkFlags
    image: VkObj
    viewType, format: int32
    components: VkComponents
    subresourceRange: VkSubRange
  VkSamplerCreateInfo = object
    sType: int32
    pNext: pointer
    flags: VkFlags
    magFilter, minFilter, mipmapMode, addressModeU, addressModeV, addressModeW: int32
    mipLodBias: float32
    anisotropyEnable: uint32
    maxAnisotropy: float32
    compareEnable: uint32
    compareOp: int32
    minLod, maxLod: float32
    borderColor: int32
    unnormalizedCoordinates: uint32
  VkAttachmentDescription = object
    flags: VkFlags
    format: int32
    samples: uint32
    loadOp, storeOp, stencilLoadOp, stencilStoreOp, initialLayout, finalLayout: int32
  VkAttachmentReference = object
    attachment: uint32
    layout: int32
  VkSubpassDescription = object
    flags: VkFlags
    pipelineBindPoint: int32
    inputAttachmentCount: uint32
    pInputAttachments: pointer
    colorAttachmentCount: uint32
    pColorAttachments: ptr VkAttachmentReference
    pResolveAttachments, pDepthStencilAttachment: pointer
    preserveAttachmentCount: uint32
    pPreserveAttachments: pointer
  VkRenderPassCreateInfo = object
    sType: int32
    pNext: pointer
    flags: VkFlags
    attachmentCount: uint32
    pAttachments: ptr VkAttachmentDescription
    subpassCount: uint32
    pSubpasses: ptr VkSubpassDescription
    dependencyCount: uint32
    pDependencies: pointer
  VkFramebufferCreateInfo = object
    sType: int32
    pNext: pointer
    flags: VkFlags
    renderPass: VkObj
    attachmentCount: uint32
    pAttachments: ptr VkObj
    width, height, layers: uint32
  VkRect2 = object
    x, y: int32
    w, h: uint32
  VkRenderPassBeginInfo = object
    sType: int32
    pNext: pointer
    renderPass, framebuffer: VkObj
    renderArea: VkRect2
    clearValueCount: uint32
    pClearValues: pointer
  VkVertexBinding = object
    binding, stride: uint32
    inputRate: int32
  VkVertexAttribute = object
    location, binding: uint32
    format: int32
    offset: uint32
  VkVertexInputState = object
    sType: int32
    pNext: pointer
    flags: VkFlags
    bindingCount: uint32
    pBindings: ptr VkVertexBinding
    attributeCount: uint32
    pAttributes: ptr VkVertexAttribute
  VkInputAssemblyState = object
    sType: int32
    pNext: pointer
    flags: VkFlags
    topology: int32
    primitiveRestartEnable: uint32
  VkViewportState = object
    sType: int32
    pNext: pointer
    flags: VkFlags
    viewportCount: uint32
    pViewports: pointer
    scissorCount: uint32
    pScissors: pointer
  VkRasterizationState = object
    sType: int32
    pNext: pointer
    flags: VkFlags
    depthClampEnable, rasterizerDiscardEnable: uint32
    polygonMode: int32
    cullMode: VkFlags
    frontFace: int32
    depthBiasEnable: uint32
    depthBiasConstantFactor, depthBiasClamp, depthBiasSlopeFactor, lineWidth: float32
  VkMultisampleState = object
    sType: int32
    pNext: pointer
    flags: VkFlags
    rasterizationSamples, sampleShadingEnable: uint32
    minSampleShading: float32
    pSampleMask: pointer
    alphaToCoverageEnable, alphaToOneEnable: uint32
  VkBlendAttachment = object
    blendEnable: uint32
    srcColor, dstColor, colorOp, srcAlpha, dstAlpha, alphaOp: int32
    colorWriteMask: VkFlags
  VkColorBlendState = object
    sType: int32
    pNext: pointer
    flags: VkFlags
    logicOpEnable: uint32
    logicOp: int32
    attachmentCount: uint32
    pAttachments: ptr VkBlendAttachment
    blendConstants: array[4, float32]
  VkDynamicState = object
    sType: int32
    pNext: pointer
    flags: VkFlags
    dynamicStateCount: uint32
    pDynamicStates: ptr int32
  VkGraphicsPipelineCreateInfo = object
    sType: int32
    pNext: pointer
    flags: VkFlags
    stageCount: uint32
    pStages: ptr VkPipelineShaderStageCreateInfo
    pVertexInputState: ptr VkVertexInputState
    pInputAssemblyState: ptr VkInputAssemblyState
    pTessellationState: pointer
    pViewportState: ptr VkViewportState
    pRasterizationState: ptr VkRasterizationState
    pMultisampleState: ptr VkMultisampleState
    pDepthStencilState: pointer
    pColorBlendState: ptr VkColorBlendState
    pDynamicState: ptr VkDynamicState
    layout, renderPass: VkObj
    subpass: uint32
    basePipelineHandle: VkObj
    basePipelineIndex: int32
  VkClearAttachment = object
    aspectMask, colorAttachment: uint32
    color: array[4, float32]
  VkClearRect = object
    rect: VkRect2
    baseArrayLayer, layerCount: uint32
  VkViewport = object
    x, y, w, h, minDepth, maxDepth: float32
  VkOffset3 = object
    x, y, z: int32
  VkImageSubLayers = object
    aspectMask, mipLevel, baseArrayLayer, layerCount: uint32
  VkImageBlit = object
    srcSub: VkImageSubLayers
    srcOffsets: array[2, VkOffset3]
    dstSub: VkImageSubLayers
    dstOffsets: array[2, VkOffset3]
  VkDescriptorImageInfo = object
    sampler, view: VkObj
    layout: int32
  VkFormatProperties = object
    linearTiling, optimalTiling, buffer: VkFlags

  GlFns = object
    getFormatProperties: proc (pd: VkHandle; format: int32; p: ptr VkFormatProperties) {.vkcall.}
    createImage: proc (dev: VkHandle; info: ptr VkImageCreateInfo; alloc: pointer; i: ptr VkObj): VkResult {.vkcall.}
    destroyImage: proc (dev: VkHandle; i: VkObj; alloc: pointer) {.vkcall.}
    imageMemory: proc (dev: VkHandle; i: VkObj; req: ptr VkMemoryRequirements) {.vkcall.}
    bindImageMemory: proc (dev: VkHandle; i, m: VkObj; offset: uint64): VkResult {.vkcall.}
    createImageView: proc (dev: VkHandle; info: ptr VkImageViewCreateInfo; alloc: pointer; v: ptr VkObj): VkResult {.vkcall.}
    destroyImageView: proc (dev: VkHandle; v: VkObj; alloc: pointer) {.vkcall.}
    createSampler: proc (dev: VkHandle; info: ptr VkSamplerCreateInfo; alloc: pointer; s: ptr VkObj): VkResult {.vkcall.}
    createRenderPass: proc (dev: VkHandle; info: ptr VkRenderPassCreateInfo; alloc: pointer; p: ptr VkObj): VkResult {.vkcall.}
    createFramebuffer: proc (dev: VkHandle; info: ptr VkFramebufferCreateInfo; alloc: pointer; f: ptr VkObj): VkResult {.vkcall.}
    destroyFramebuffer: proc (dev: VkHandle; f: VkObj; alloc: pointer) {.vkcall.}
    createGraphicsPipelines: proc (dev: VkHandle; cache: VkObj; n: uint32; infos: ptr VkGraphicsPipelineCreateInfo;
                                   alloc: pointer; p: ptr VkObj): VkResult {.vkcall.}
    destroyPipeline: proc (dev: VkHandle; p: VkObj; alloc: pointer) {.vkcall.}
    destroyShaderModule: proc (dev: VkHandle; m: VkObj; alloc: pointer) {.vkcall.}
    cmdBeginRenderPass: proc (c: VkHandle; info: ptr VkRenderPassBeginInfo; contents: int32) {.vkcall.}
    cmdEndRenderPass: proc (c: VkHandle) {.vkcall.}
    cmdBindVertexBuffers: proc (c: VkHandle; first, n: uint32; bufs: ptr VkObj; offsets: ptr uint64) {.vkcall.}
    cmdBindIndexBuffer: proc (c: VkHandle; b: VkObj; offset: uint64; typ: int32) {.vkcall.}
    cmdDraw: proc (c: VkHandle; vertices, instances, first, firstInstance: uint32) {.vkcall.}
    cmdDrawIndexed: proc (c: VkHandle; indices, instances, first: uint32; vertexOffset: int32; firstInstance: uint32) {.vkcall.}
    cmdSetViewport: proc (c: VkHandle; first, n: uint32; v: ptr VkViewport) {.vkcall.}
    cmdSetScissor: proc (c: VkHandle; first, n: uint32; r: ptr VkRect2) {.vkcall.}
    cmdSetBlendConstants: proc (c: VkHandle; k: ptr array[4, float32]) {.vkcall.}
    cmdClearAttachments: proc (c: VkHandle; n: uint32; a: ptr VkClearAttachment; nr: uint32; r: ptr VkClearRect) {.vkcall.}
    cmdCopyBufferToImage: proc (c: VkHandle; buf, img: VkObj; layout: int32; n: uint32; r: ptr VkBufferImageCopy) {.vkcall.}
    cmdCopyImageToBuffer: proc (c: VkHandle; img: VkObj; layout: int32; buf: VkObj; n: uint32; r: ptr VkBufferImageCopy) {.vkcall.}
    cmdBlitImage: proc (c: VkHandle; src: VkObj; srcLayout: int32; dst: VkObj; dstLayout: int32; n: uint32;
                        r: ptr VkImageBlit; filter: int32) {.vkcall.}
    deviceWaitIdle: proc (dev: VkHandle): VkResult {.vkcall.}
    createSemaphore: proc (dev: VkHandle; info: ptr VkSemaphoreCreateInfo; alloc: pointer; s: ptr VkObj): VkResult {.vkcall.}
    surfaceCaps: proc (pd: VkHandle; s: VkObj; c: ptr VkSurfaceCaps): VkResult {.vkcall.}
    surfaceFormats: proc (pd: VkHandle; s: VkObj; n: ptr uint32; f: ptr VkSurfaceFormat): VkResult {.vkcall.}
    surfaceSupport: proc (pd: VkHandle; family: uint32; s: VkObj; ok: ptr uint32): VkResult {.vkcall.}
    destroySurface: proc (inst: VkHandle; s: VkObj; alloc: pointer) {.vkcall.}
    createSwapchain: proc (dev: VkHandle; info: ptr VkSwapchainCreateInfo; alloc: pointer; s: ptr VkObj): VkResult {.vkcall.}
    destroySwapchain: proc (dev: VkHandle; s: VkObj; alloc: pointer) {.vkcall.}
    swapchainImages: proc (dev: VkHandle; s: VkObj; n: ptr uint32; imgs: ptr VkObj): VkResult {.vkcall.}
    acquire: proc (dev: VkHandle; s: VkObj; timeout: uint64; sem, fence: VkObj; index: ptr uint32): VkResult {.vkcall.}
    present: proc (q: VkHandle; info: ptr VkPresentInfo): VkResult {.vkcall.}

  GTex = object
    used: bool
    img, mem, view, fb: VkObj
    w, h, bpp: int
    format: int32
    glFormat: GLenum
    layout: int32
    linearMin, linearMag, repeat: bool
    attach: bool                         ## (can be drawn into: RGBA)
  GShader = object
    used, ok: bool
    kind: GLenum
    src: string
    spv: int                             ## (its index in `glslShaders`, -1: none)
  GUniform = object
    name: string
    vOff, fOff, stride, count, binding: int
    sampler: bool
    unit: int
  GProgram = object
    used, linked: bool
    shaders: seq[int]
    vs, fs: int                          ## (indices in `glslShaders`)
    binds: seq[(int, string)]
    unis: seq[GUniform]
    vBlock, fBlock: seq[byte]
    loc: array[8, int]                   ## (a GL attribute's index -> its SPIR-V location; -1 none)
    setLayout, layout, vMod, fMod: VkObj
    pipes: seq[(uint64, VkObj)]
    log: string
  GBuffer = object
    used: bool
    data: seq[byte]
    version, upVersion, upFrame: int
    upBuf: VkObj
    upOff: int
  GAttr = object
    on: bool
    size, stride, offset: int
    typ: GLenum
    norm: bool
    buf: int
  GSlot = object
    cmd: VkHandle
    fence, pool, acquired, drawn: VkObj
    ring: GpuBuf
    used: int
    extra: seq[GpuBuf]
    frame: int                           ## (its commands' number, sent: `gSent`)
    busy: bool
    bars: GpuBuf                         ## (Android: the two pixels under the system's bars, read)
    barsRead: bool

const
  FmtRgba8 = 37'i32
  FmtR8 = 9'i32
  FmtRg8 = 16'i32
  FmtR5G6B5 = 4'i32
  FmtBgra8 = 44'i32
  LayoutUndef = 0'i32
  LayoutColor = 2'i32
  LayoutRead = 5'i32
  LayoutSrc = 6'i32
  LayoutDst = 7'i32
  LayoutPresent = 1000001002'i32
  UsageTSrc = 1'u32
  UsageTDst = 2'u32
  UsageSampled = 4'u32
  UsageColor = 0x10'u32
  UsageUniform = 0x10'u32
  UsageIndex = 0x40'u32
  UsageVertex = 0x80'u32
  GlInfoLen = 0x8B84'u32
  RingBytes = 4 shl 20
  GlLuminance = 0x1909'u32
  GlLuminanceAlpha = 0x190A'u32
  GlRgb = 0x1907'u32
  GlUShort565 = 0x8363'u32

var
  gf: GlFns
  gTexes: seq[GTex]
  gShaders: seq[GShader]
  gProgs: seq[GProgram]
  gBufs: seq[GBuffer]
  gFbos: seq[tuple[used: bool; tex: int]]
  gAttrs: array[8, GAttr]
  gUnits: array[16, int]
  gUnit = 0
  gProg = 0
  gArrayBuf, gIndexBuf = 0
  gFbo = 0                               ## (0: the frame's own image)
  gBlend, gScissorOn = false
  gBlendF = [1'u32, 0, 1, 0]             ## (src color, dst color, src alpha, dst alpha: OpenGL's)
  gMask = 0xF'u32
  gScissor, gView: VkRect2
  gClear: array[4, float32]
  gBlendK: array[4, float32]
  gPackAlign, gUnpackAlign = 4
  gErr = 0'u32
  gSamplers: array[8, VkObj]
  gPass, gCmdPool: VkObj
  gEpoch = 0                             ## (recordings begun: a buffer's copy in the ring is of one)
  gSlots: array[2, GSlot]
  gSlot = 0
  gSent = 0                              ## (command buffers sent: each one's number)
  gDone = 0                              ## (the last of them the GPU has finished, and all before it)
  gRecording, gInPass = false
  gPassTex = 0
  gOwn = 0                               ## (the texture the frame is drawn into: `gTexes` index + 1)
  gStandIn = 0                           ## (a 1 x 1 texture for a sampler that has none to read)
  vkglCopiesInPass* = 0
    ## (0.99.4, for tests) Copies into a texture recorded inside a render pass -- never: Vulkan does
    ## not allow it (Mali drew them in pieces); `tests/test_vkupload.nim` holds it at 0.
  gSlotsMade = false                     ## (the render pass, the pools, the slots: made)
  gW, gH = 0
  gSurface, gSwap: VkObj
  gSwapImgs: seq[VkObj]
  gSwapFmt = FmtBgra8
  gSwapStale = true
  gWindowed = false
  gGraveyard: seq[tuple[frame: int; img, mem, view, fb: VkObj]]
  gUboAlign = 256
  gMaxTex = 4096
  gGen = 0
  gLost = false
  gStarted = false
  gDump = ""
  gGlError = ""
  gWinKind = ""
  gWinA, gWinB: pointer                  ## (the window the surface is of)

proc glFail(why: string): bool =
  gGlError = why
  false

proc vulkanRendererError*(): string = gGlError
  ## (0.99.2) Why the frames are not drawn with Vulkan ("" when they are, or were not asked).

# ---- the frame's commands -----------------------------------------------------------------------------

proc ringBuf(bytes: int): GpuBuf =
  ## (a buffer the CPU writes and the GPU reads as vertices, indices, uniforms or a texture's rows)
  newBuf(bytes, usage = UsageVertex or UsageIndex or UsageUniform or UsageTSrc or UsageTDst)

proc ringAlloc(bytes, align: int): tuple[buf: VkObj; off: int; p: ptr UncheckedArray[byte]] =
  template s: untyped = gSlots[gSlot]
  let a = max(1, align)
  let off = (s.used + a - 1) div a * a
  if s.ring.buf != 0 and off + bytes <= s.ring.cap:
    s.used = off + bytes
    return (s.ring.buf, off, cast[ptr UncheckedArray[byte]](cast[uint](s.ring.data) + uint(off)))
  var b = ringBuf(max(bytes, RingBytes))
  if b.buf == 0: return (0'u64, 0, nil)
  s.extra.add b
  (b.buf, 0, cast[ptr UncheckedArray[byte]](b.data))

proc layoutStage(layout: int32; src: bool): tuple[access, stage: uint32] =
  case layout
  of LayoutUndef: (0'u32, 1'u32)
  of LayoutDst: (0x1000'u32, 0x1000'u32)
  of LayoutSrc: ((if src: 0'u32 else: 0x800'u32), 0x1000'u32)
  of LayoutColor: (0x100'u32 or 0x80'u32, 0x400'u32)
  of LayoutRead: ((if src: 0'u32 else: 0x20'u32), 0x80'u32)
  of LayoutPresent: (0'u32, (if src: 0x2000'u32 else: 1'u32))
  else: (0'u32, 0x10000'u32)

proc barrier(img: VkObj; old, new: int32) =
  let (sa, ss) = layoutStage(old, true)
  let (da, ds) = layoutStage(new, false)
  var b = VkImageBarrier(sType: 45, srcAccessMask: sa, dstAccessMask: da, oldLayout: old, newLayout: new,
                         srcQueueFamilyIndex: not 0'u32, dstQueueFamilyIndex: not 0'u32, image: img,
                         aspectMask: 1, levelCount: 1, layerCount: 1)
  vk.f.cmdPipelineBarrier(gSlots[gSlot].cmd, ss, ds, 0, 0, nil, 0, nil, 1, addr b)

proc endPass() =
  if gInPass:
    gf.cmdEndRenderPass(gSlots[gSlot].cmd)
    gInPass = false

proc toLayout(t: int; layout: int32) =
  ## (texture `t` -- an index + 1 -- made `layout`, outside a render pass)
  template x: untyped = gTexes[t - 1]
  if x.layout == layout and layout != LayoutColor: return
  endPass()
  barrier(x.img, x.layout, layout)
  x.layout = layout

proc collect() =
  ## (what was let go of and the GPU has finished with, destroyed)
  var keep: seq[tuple[frame: int; img, mem, view, fb: VkObj]]
  for g in gGraveyard:
    if g.frame <= gDone:
      if g.fb != 0: gf.destroyFramebuffer(vk.dev, g.fb, nil)
      if g.view != 0: gf.destroyImageView(vk.dev, g.view, nil)
      if g.img != 0: gf.destroyImage(vk.dev, g.img, nil)
      if g.mem != 0: vk.f.freeMemory(vk.dev, g.mem, nil)
    else: keep.add g
  gGraveyard = keep

when androidApp:
  proc uirelays_bar_rows(h: cint; yt, yb: ptr cint) {.importc, cdecl.}
  proc uirelays_system_bars(top, bottom: uint32) {.importc, cdecl.}

proc barsAsk(s: var GSlot) =
  ## (0.99.4, Android: the frame about to be shown -- the kit's own, in GL's rows -- its two pixels
  ## under the status bar and the navigation bar copied out, read when the slot comes round again:
  ## the system's bars colored as with OpenGL, nothing waited for)
  when androidApp:
    if gOwn <= 0: return
    let h = gTexes[gOwn - 1].h
    let w = gTexes[gOwn - 1].w
    if w < 2 or h < 2: return
    if s.bars.buf == 0: s.bars = newBuf(8)
    if s.bars.data == nil: return
    var yt, yb: cint
    uirelays_bar_rows(cint(h), addr yt, addr yb)
    var rs = [VkBufferImageCopy(bufferOffset: 0, aspectMask: 1, layerCount: 1, x: int32(w div 2),
                                y: int32(h - 1 - yt), w: 1, h: 1, d: 1),
              VkBufferImageCopy(bufferOffset: 4, aspectMask: 1, layerCount: 1, x: int32(w div 2),
                                y: int32(h - 1 - yb), w: 1, h: 1, d: 1)]
    gf.cmdCopyImageToBuffer(s.cmd, gTexes[gOwn - 1].img, LayoutSrc, s.bars.buf, 2, addr rs[0])
    s.barsRead = true
  else: discard s

proc barsSay(s: var GSlot) =
  ## (the slot's frame done: the colors it read said to the system's bars)
  when androidApp:
    if not s.barsRead or s.bars.data == nil: return
    s.barsRead = false
    let p = cast[ptr UncheckedArray[byte]](s.bars.data)
    uirelays_system_bars((uint32(p[0]) shl 16) or (uint32(p[1]) shl 8) or uint32(p[2]),
                         (uint32(p[4]) shl 16) or (uint32(p[5]) shl 8) or uint32(p[6]))
  else: discard s

proc waitSlot(i: int): bool =
  ## (the slot's last commands done -- only then is what they use let go of, its command buffer
  ## begun again: a slow GPU, or lavapipe on a busy machine, can take more than one wait (0.99.3:
  ## a wait that ran out let go of them as they ran). A minute with no end: the GPU lost)
  template s: untyped = gSlots[i]
  if s.busy:
    var r = VkResult(2)
    for k in 0 ..< 12:
      r = vk.f.waitForFences(vk.dev, 1, addr s.fence, 1, 5_000_000_000'u64)
      if r != 2: break                  # (2: VK_TIMEOUT)
    if r != 0:
      gLost = true
      return false
    s.busy = false
    gDone = max(gDone, s.frame)
    barsSay(s)
  true

proc ensureCmd(): bool =
  ## (the frame's command buffer, begun: its slot's last frame waited for first)
  if gLost: return false
  if gRecording: return true
  if not waitSlot(gSlot): return false
  template s: untyped = gSlots[gSlot]
  for b in s.extra.mitems: freeBuf(b)
  s.extra.setLen 0
  s.used = 0
  discard vk.f.resetDescriptorPool(vk.dev, s.pool, 0)
  collect()
  if vk.f.resetCommandBuffer(s.cmd, 0) != 0: return false
  var begin = VkCommandBufferBeginInfo(sType: StCommandBufferBeginInfo, flags: 1)
  if vk.f.beginCommandBuffer(s.cmd, addr begin) != 0: return false
  gRecording = true
  inc gEpoch
  true

proc submit(wait, signal: VkObj; waitStage: uint32): bool =
  ## (the commands so far sent; the slot's fence says when they are done)
  template s: untyped = gSlots[gSlot]
  endPass()
  gRecording = false
  if vk.f.endCommandBuffer(s.cmd) != 0: return false
  var cmd = s.cmd
  var w = wait
  var sg = signal
  var stage = waitStage
  var info = VkSubmitInfo(sType: StSubmitInfo, commandBufferCount: 1, pCommandBuffers: addr cmd)
  if w != 0:
    info.waitSemaphoreCount = 1
    info.pWaitSemaphores = addr w
    info.pWaitDstStageMask = addr stage
  if sg != 0:
    info.signalSemaphoreCount = 1
    info.pSignalSemaphores = addr sg
  if vk.f.resetFences(vk.dev, 1, addr s.fence) != 0: return false
  var r: VkResult
  withLock vkLock:
    r = vk.f.queueSubmit(vk.queue, 1, addr info, s.fence)
  if r != 0:
    gLost = true
    return false
  s.busy = true
  inc gSent
  s.frame = gSent
  true

proc flushWait(): bool =
  ## (everything so far done by the GPU, waited for: before what is read back)
  if not gRecording: return true
  if not submit(0, 0, 0): return false
  waitSlot(gSlot)

# ---- textures ---------------------------------------------------------------------------------------------

proc dropTex(t: var GTex) =
  if t.img != 0 or t.mem != 0:
    # (0.99.3: by the commands sent next -- what is being recorded now may use it; a frame's
    # number freed it with them in flight once a read back mid-frame had waited for that frame)
    gGraveyard.add (gSent + 1, t.img, t.mem, t.view, t.fb)
  t.img = 0
  t.mem = 0
  t.view = 0
  t.fb = 0
  t.w = 0
  t.h = 0

proc makeImage(t: var GTex; w, h: int; format: int32; swizzle: VkComponents): bool =
  dropTex(t)
  let attach = format == FmtRgba8
  var info = VkImageCreateInfo(sType: 14, imageType: 1, format: format,
    extent: VkExtent3(w: uint32(w), h: uint32(h), d: 1), mipLevels: 1, arrayLayers: 1, samples: 1,
    tiling: 0, usage: UsageSampled or UsageTDst or UsageTSrc or (if attach: UsageColor else: 0'u32),
    initialLayout: LayoutUndef)
  if gf.createImage(vk.dev, addr info, nil, addr t.img) != 0: return false
  var req: VkMemoryRequirements
  gf.imageMemory(vk.dev, t.img, addr req)
  let mt = memoryType(req.memoryTypeBits, true)
  if mt < 0: return false
  var ainfo = VkMemoryAllocateInfo(sType: StMemoryAllocateInfo, allocationSize: req.size, memoryTypeIndex: uint32(mt))
  if vk.f.allocateMemory(vk.dev, addr ainfo, nil, addr t.mem) != 0: return false
  if gf.bindImageMemory(vk.dev, t.img, t.mem, 0) != 0: return false
  var vinfo = VkImageViewCreateInfo(sType: 15, image: t.img, viewType: 1, format: format, components: swizzle,
                                    subresourceRange: VkSubRange(aspectMask: 1, levelCount: 1, layerCount: 1))
  if gf.createImageView(vk.dev, addr vinfo, nil, addr t.view) != 0: return false
  if attach:
    var view = t.view
    var finfo = VkFramebufferCreateInfo(sType: 37, renderPass: gPass, attachmentCount: 1, pAttachments: addr view,
                                        width: uint32(w), height: uint32(h), layers: 1)
    if gf.createFramebuffer(vk.dev, addr finfo, nil, addr t.fb) != 0: return false
  t.w = w
  t.h = h
  t.format = format
  t.layout = LayoutUndef
  t.attach = attach
  true

proc samplerFor(t: GTex): VkObj =
  let k = ord(t.linearMin) or (ord(t.linearMag) shl 1) or (ord(t.repeat) shl 2)
  if gSamplers[k] == 0:
    let wrap = if t.repeat: 0'i32 else: 2'i32
    var info = VkSamplerCreateInfo(sType: 31, magFilter: int32(ord(t.linearMag)), minFilter: int32(ord(t.linearMin)),
      addressModeU: wrap, addressModeV: wrap, addressModeW: wrap, maxAnisotropy: 1, maxLod: 0.25)
    discard gf.createSampler(vk.dev, addr info, nil, addr gSamplers[k])
  gSamplers[k]

proc upload(t: int; x, y, w, h: int; format, typ: GLenum; data: pointer) =
  ## (rows of `data` into texture `t` at `x`, `y`: through the ring, as OpenGL takes them)
  if data == nil or w <= 0 or h <= 0 or not ensureCmd(): return
  template x0: untyped = gTexes[t - 1]
  let srcBpp = if typ == GlUShort565: 2
               elif format == GL_RGBA: 4
               elif format == GlLuminanceAlpha: 2
               elif format == GlRgb: 3
               else: 1
  let rowIn = (w * srcBpp + gUnpackAlign - 1) div gUnpackAlign * gUnpackAlign
  let rowOut = w * x0.bpp
  let (buf, off, p) = ringAlloc(rowOut * h, 4)
  if p == nil: return
  let src = cast[ptr UncheckedArray[byte]](data)
  if format == GlRgb and typ != GlUShort565:
    for j in 0 ..< h:                          # (RGB bytes made RGBA: Vulkan has no 3-byte format to count on)
      for i in 0 ..< w:
        let s = j * rowIn + i * 3
        let d = j * rowOut + i * 4
        p[d] = src[s]; p[d + 1] = src[s + 1]; p[d + 2] = src[s + 2]; p[d + 3] = 255
  elif rowIn == rowOut: copyMem(p, src, rowOut * h)
  else:
    for j in 0 ..< h: copyMem(addr p[j * rowOut], addr src[j * rowIn], rowOut)
  # (0.99.4: a copy is never recorded inside a render pass -- `toLayout` ends the pass only when the
  # layout changes, and a texture written twice with other drawing between stays in `LayoutDst`:
  # Mali drew such letters and corners in pieces)
  endPass()
  toLayout(t, LayoutDst)
  if gInPass: inc vkglCopiesInPass
  var region = VkBufferImageCopy(bufferOffset: uint64(off), aspectMask: 1, layerCount: 1, x: int32(x), y: int32(y),
                                 w: uint32(w), h: uint32(h), d: 1)
  gf.cmdCopyBufferToImage(gSlots[gSlot].cmd, buf, x0.img, LayoutDst, 1, addr region)

# ---- the GL calls -------------------------------------------------------------------------------------------

proc boundTex(): int = gUnits[gUnit]

proc vgGetString(name: GLenum): cstring {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    case name
    of GL_VENDOR: cstring"Retro Nim UI"
    of GL_RENDERER: cstring(vk.name)
    of GL_VERSION: cstring"OpenGL ES 3.0 (Vulkan)"
    else: cstring""

proc vgGetIntegerv(name: GLenum; v: ptr GLint) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    let a = cast[ptr UncheckedArray[GLint]](v)
    case name
    of GL_MAX_TEXTURE_SIZE: a[0] = GLint(gMaxTex)
    of GL_MAX_TEXTURE_IMAGE_UNITS: a[0] = 8
    of GL_FRAMEBUFFER_BINDING: a[0] = GLint(gFbo)
    of GL_VIEWPORT:
      a[0] = gView.x; a[1] = gView.y; a[2] = GLint(gView.w); a[3] = GLint(gView.h)
    of GL_CURRENT_PROGRAM: a[0] = GLint(gProg)
    of GL_TEXTURE_BINDING_2D: a[0] = GLint(boundTex())
    of GL_ACTIVE_TEXTURE: a[0] = GLint(GL_TEXTURE0 + uint32(gUnit))
    of GL_ARRAY_BUFFER_BINDING: a[0] = GLint(gArrayBuf)
    else: a[0] = 0

proc vgGetError(): GLenum {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    result = gErr
    gErr = 0

proc vgViewport(x, y: GLint; w, h: GLsizei) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}: gView = VkRect2(x: x, y: y, w: uint32(max(0, w)), h: uint32(max(0, h)))
proc vgClearColor(r, g, b, a: GLf32) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}: gClear = [r, g, b, a]
proc vgScissor(x, y: GLint; w, h: GLsizei) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}: gScissor = VkRect2(x: x, y: y, w: uint32(max(0, w)), h: uint32(max(0, h)))
proc vgEnable(cap: GLenum) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    if cap == GL_BLEND: gBlend = true
    elif cap == GL_SCISSOR_TEST: gScissorOn = true
proc vgDisable(cap: GLenum) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    if cap == GL_BLEND: gBlend = false
    elif cap == GL_SCISSOR_TEST: gScissorOn = false
proc vgBlendFunc(s, d: GLenum) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}: gBlendF = [s, d, s, d]
proc vgBlendFuncSeparate(sRgb, dRgb, sA, dA: GLenum) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}: gBlendF = [sRgb, dRgb, sA, dA]
proc vgColorMask(r, g, b, a: GLboolean) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}: gMask = uint32(r != 0) or (uint32(g != 0) shl 1) or (uint32(b != 0) shl 2) or (uint32(a != 0) shl 3)
proc vgBlendColor(r, g, b, a: GLf32) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}: gBlendK = [r, g, b, a]

proc vgGenTextures(n: GLsizei; t: ptr GLuint) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    let a = cast[ptr UncheckedArray[GLuint]](t)
    for i in 0 ..< n:
      var found = -1
      for k in 0 ..< gTexes.len:
        if not gTexes[k].used and gTexes[k].img == 0 and k + 1 != gOwn:
          found = k
          break
      if found < 0:
        gTexes.add GTex()
        found = gTexes.high
      gTexes[found] = GTex(used: true, linearMin: true, linearMag: true)
      a[i] = GLuint(found + 1)

proc vgDeleteTextures(n: GLsizei; t: ptr GLuint) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    let a = cast[ptr UncheckedArray[GLuint]](t)
    for i in 0 ..< n:
      let k = int(a[i]) - 1
      if k < 0 or k >= gTexes.len or not gTexes[k].used: continue
      dropTex(gTexes[k])
      gTexes[k].used = false
      for u in gUnits.mitems:
        if u == k + 1: u = 0

proc vgBindTexture(target: GLenum; t: GLuint) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}: gUnits[gUnit] = int(t)
proc vgActiveTexture(unit: GLenum) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}: gUnit = clamp(int(unit - GL_TEXTURE0), 0, gUnits.high)

proc vgTexImage2D(target: GLenum; level, internal: GLint; w, h: GLsizei; border: GLint;
                  format, typ: GLenum; data: pointer) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    let t = boundTex()
    if t <= 0 or t > gTexes.len or level != 0 or w <= 0 or h <= 0: return
    let (fmt, bpp, sw) =
      if typ == GlUShort565: (FmtR5G6B5, 2, VkComponents())
      elif format == GL_ALPHA: (FmtR8, 1, VkComponents(r: 1, g: 1, b: 1, a: 3))
      elif format == GlLuminance: (FmtR8, 1, VkComponents(r: 3, g: 3, b: 3, a: 2))
      elif format == GlLuminanceAlpha: (FmtRg8, 2, VkComponents(r: 3, g: 3, b: 3, a: 4))
      else: (FmtRgba8, 4, VkComponents())
    template x: untyped = gTexes[t - 1]
    if x.img == 0 or x.w != w or x.h != h or x.format != fmt:
      if not ensureCmd(): return
      if not makeImage(x, w, h, fmt, sw):
        gErr = GL_OUT_OF_MEMORY
        return
    x.bpp = bpp
    x.glFormat = format
    if data != nil: upload(t, 0, 0, w, h, format, typ, data)

proc vgTexSubImage2D(target: GLenum; level, x, y: GLint; w, h: GLsizei; format, typ: GLenum;
                     data: pointer) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    let t = boundTex()
    if t <= 0 or t > gTexes.len or gTexes[t - 1].img == 0: return
    upload(t, x, y, w, h, format, typ, data)

proc vgTexParameteri(target, name: GLenum; v: GLint) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    let t = boundTex()
    if t <= 0 or t > gTexes.len: return
    case name
    of GL_TEXTURE_MIN_FILTER: gTexes[t - 1].linearMin = v != GL_NEAREST
    of GL_TEXTURE_MAG_FILTER: gTexes[t - 1].linearMag = v != GL_NEAREST
    of GL_TEXTURE_WRAP_S, GL_TEXTURE_WRAP_T: gTexes[t - 1].repeat = v == GLint(GL_REPEAT)
    else: discard

proc vgPixelStorei(name: GLenum; v: GLint) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    if name == GL_UNPACK_ALIGNMENT: gUnpackAlign = max(1, int(v))
    elif name == GL_PACK_ALIGNMENT: gPackAlign = max(1, int(v))

proc targetTex(): int =
  if gFbo == 0: gOwn
  elif gFbo <= gFbos.len: gFbos[gFbo - 1].tex
  else: 0

proc vgReadPixels(x, y: GLint; w, h: GLsizei; format, typ: GLenum; data: pointer) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    let t = targetTex()
    if t <= 0 or t > gTexes.len or w <= 0 or h <= 0 or data == nil or not ensureCmd(): return
    template x0: untyped = gTexes[t - 1]
    if x0.img == 0: return
    let x1 = clamp(int(x), 0, x0.w)
    let y1 = clamp(int(y), 0, x0.h)
    let cw = min(int(w), x0.w - x1)
    let ch = min(int(h), x0.h - y1)
    if cw <= 0 or ch <= 0: return
    var back = newBuf(cw * ch * 4)
    if back.buf == 0: return
    let old = x0.layout
    toLayout(t, LayoutSrc)
    var region = VkBufferImageCopy(aspectMask: 1, layerCount: 1, x: int32(x1), y: int32(y1),
                                   w: uint32(cw), h: uint32(ch), d: 1)
    gf.cmdCopyImageToBuffer(gSlots[gSlot].cmd, x0.img, LayoutSrc, back.buf, 1, addr region)
    if old != LayoutUndef: toLayout(t, old)
    if flushWait():
      let rowOut = (int(w) * 4 + gPackAlign - 1) div gPackAlign * gPackAlign
      let src = cast[ptr UncheckedArray[byte]](back.data)
      let dst = cast[ptr UncheckedArray[byte]](data)
      for j in 0 ..< ch: copyMem(addr dst[j * rowOut], addr src[j * cw * 4], cw * 4)
    freeBuf(back)

proc vgCopyTexSubImage2D(target: GLenum; level, xoff, yoff, x, y: GLint; w, h: GLsizei) {.cdecl, gcsafe.} =
  ## (0.99.2: the frame drawn so far copied into a texture -- frosted glass: on the GPU, nothing
  ## read back -- both in GL's rows, so as they are)
  {.cast(gcsafe).}:
    let src = targetTex()
    let dst = boundTex()
    if src <= 0 or src > gTexes.len or dst <= 0 or dst > gTexes.len or src == dst: return
    if x < 0 or y < 0 or xoff < 0 or yoff < 0 or gTexes[src - 1].img == 0 or gTexes[dst - 1].img == 0: return
    let cw = min(int(w), min(gTexes[src - 1].w - int(x), gTexes[dst - 1].w - int(xoff)))
    let ch = min(int(h), min(gTexes[src - 1].h - int(y), gTexes[dst - 1].h - int(yoff)))
    if cw <= 0 or ch <= 0 or not ensureCmd(): return
    let old = gTexes[src - 1].layout
    toLayout(src, LayoutSrc)
    toLayout(dst, LayoutDst)
    var blit = VkImageBlit(srcSub: VkImageSubLayers(aspectMask: 1, layerCount: 1),
                           srcOffsets: [VkOffset3(x: x, y: y), VkOffset3(x: x + int32(cw), y: y + int32(ch), z: 1)],
                           dstSub: VkImageSubLayers(aspectMask: 1, layerCount: 1),
                           dstOffsets: [VkOffset3(x: xoff, y: yoff),
                                        VkOffset3(x: xoff + int32(cw), y: yoff + int32(ch), z: 1)])
    gf.cmdBlitImage(gSlots[gSlot].cmd, gTexes[src - 1].img, LayoutSrc, gTexes[dst - 1].img, LayoutDst, 1,
                    addr blit, 0)
    if old != LayoutUndef: toLayout(src, old)
    toLayout(dst, LayoutRead)

proc vgCreateShader(kind: GLenum): GLuint {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    gShaders.add GShader(used: true, kind: kind, spv: -1)
    GLuint(gShaders.len)

proc vgShaderSource(s: GLuint; n: GLsizei; src: ptr cstring; lens: ptr GLint) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    let k = int(s) - 1
    if k < 0 or k >= gShaders.len: return
    let a = cast[ptr UncheckedArray[cstring]](src)
    var text = ""
    for i in 0 ..< n:
      if lens != nil and cast[ptr UncheckedArray[GLint]](lens)[i] >= 0:
        let l = cast[ptr UncheckedArray[GLint]](lens)[i]
        let p = cast[ptr UncheckedArray[char]](a[i])
        for j in 0 ..< l: text.add p[j]
      else: text.add $a[i]
    gShaders[k].src = text

proc fnvHash(s: string): uint64 =
  result = 0xcbf29ce484222325'u64
  for c in s: result = (result xor uint64(ord(c))) * 0x100000001b3'u64

proc vgCompileShader(s: GLuint) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    let k = int(s) - 1
    if k < 0 or k >= gShaders.len: return
    let h = fnvHash(gShaders[k].src)
    let frag = gShaders[k].kind == GL_FRAGMENT_SHADER
    gShaders[k].spv = -1
    for i, x in glslShaders:
      if x.hash == h and x.frag == frag:
        gShaders[k].spv = i
        break
    gShaders[k].ok = gShaders[k].spv >= 0
    if not gShaders[k].ok and gDump.len > 0:
      # (tools/vulkan/build_glspv.py makes it SPIR-V: RETRO_VKGL_DUMP=tools/vulkan/gl)
      let name = gDump / (toHex(h).toLowerAscii & (if frag: ".frag" else: ".vert"))
      try: writeFile(name, gShaders[k].src) except IOError, OSError: discard

proc vgGetShaderiv(s: GLuint; name: GLenum; v: ptr GLint) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    let k = int(s) - 1
    if k < 0 or k >= gShaders.len: v[] = 0
    elif name == GL_COMPILE_STATUS: v[] = GLint(ord(gShaders[k].ok))
    elif name == GlInfoLen: v[] = 64
    else: v[] = 0

proc vgGetShaderInfoLog(s: GLuint; n: GLsizei; len: ptr GLsizei; log: cstring) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    let msg = "no SPIR-V made for this shader (tools/vulkan/build_glspv.py)"
    let m = min(int(n) - 1, msg.len)
    if m > 0: copyMem(log, unsafeAddr msg[0], m)
    if n > 0: cast[ptr UncheckedArray[char]](log)[max(0, m)] = '\0'
    if len != nil: len[] = GLsizei(max(0, m))

proc vgDeleteShader(s: GLuint) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    let k = int(s) - 1
    if k >= 0 and k < gShaders.len: gShaders[k].used = false

proc vgCreateProgram(): GLuint {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    var p = GProgram(used: true, vs: -1, fs: -1)
    for l in p.loc.mitems: l = -1
    gProgs.add p
    GLuint(gProgs.len)

proc vgAttachShader(p, s: GLuint) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    let k = int(p) - 1
    let j = int(s) - 1
    if k < 0 or k >= gProgs.len or j < 0 or j >= gShaders.len: return
    if gShaders[j].kind == GL_FRAGMENT_SHADER: gProgs[k].fs = gShaders[j].spv
    else: gProgs[k].vs = gShaders[j].spv

proc vgBindAttribLocation(p, i: GLuint; name: cstring) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    let k = int(p) - 1
    if k >= 0 and k < gProgs.len: gProgs[k].binds.add (int(i), $name)

proc module(words: seq[uint32]): VkObj =
  var info = VkShaderModuleCreateInfo(sType: StShaderModuleCreateInfo, codeSize: csize_t(words.len * 4),
                                      pCode: unsafeAddr words[0])
  if vk.f.createShaderModule(vk.dev, addr info, nil, addr result) != 0: result = 0

proc vgLinkProgram(p: GLuint) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    let k = int(p) - 1
    if k < 0 or k >= gProgs.len: return
    template g: untyped = gProgs[k]
    g.linked = false
    if g.vs < 0 or g.fs < 0:
      g.log = "a shader without SPIR-V"
      return
    let v = glslShaders[g.vs]
    let f = glslShaders[g.fs]
    g.vBlock = newSeq[byte](max(16, v.blockSize))
    g.fBlock = newSeq[byte](max(16, f.blockSize))
    g.unis.setLen 0
    proc find(g: var GProgram; name: string): int =
      for i, u in g.unis:
        if u.name == name: return i
      g.unis.add GUniform(name: name, vOff: -1, fOff: -1, binding: -1)
      g.unis.high
    for (u, frag) in [(v, false), (f, true)]:
      for x in u.uniforms:
        let i = g.find(x.name)
        g.unis[i].count = max(g.unis[i].count, x.size)
        g.unis[i].stride = max(g.unis[i].stride, x.stride)
        if x.sampler:
          g.unis[i].sampler = true
          g.unis[i].binding = x.binding
        elif frag: g.unis[i].fOff = x.offset
        else: g.unis[i].vOff = x.offset
    for l in g.loc.mitems: l = -1
    for (i, name) in g.binds:
      for (n, l) in v.inputs:
        if n == name and i < g.loc.len: g.loc[i] = l
    # (its descriptors: the two blocks, then each sampler)
    var binds = @[VkDescriptorSetLayoutBinding(binding: 0, descriptorType: 8, descriptorCount: 1, stageFlags: 1),
                  VkDescriptorSetLayoutBinding(binding: 1, descriptorType: 8, descriptorCount: 1, stageFlags: 0x10)]
    for u in g.unis:
      if u.sampler:
        binds.add VkDescriptorSetLayoutBinding(binding: uint32(u.binding), descriptorType: 1, descriptorCount: 1,
                                               stageFlags: 0x11)
    var linfo = VkDescriptorSetLayoutCreateInfo(sType: StDescriptorSetLayoutCreateInfo, bindingCount: uint32(binds.len),
                                                pBindings: addr binds[0])
    if vk.f.createDescriptorSetLayout(vk.dev, addr linfo, nil, addr g.setLayout) != 0: return
    var pinfo = VkPipelineLayoutCreateInfo(sType: StPipelineLayoutCreateInfo, setLayoutCount: 1,
                                           pSetLayouts: addr g.setLayout)
    if vk.f.createPipelineLayout(vk.dev, addr pinfo, nil, addr g.layout) != 0: return
    g.vMod = module(v.words)
    g.fMod = module(f.words)
    g.linked = g.vMod != 0 and g.fMod != 0

proc vgGetProgramiv(p: GLuint; name: GLenum; v: ptr GLint) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    let k = int(p) - 1
    if k < 0 or k >= gProgs.len: v[] = 0
    elif name == GL_LINK_STATUS: v[] = GLint(ord(gProgs[k].linked))
    elif name == GlInfoLen: v[] = 64
    else: v[] = 0

proc vgGetProgramInfoLog(p: GLuint; n: GLsizei; len: ptr GLsizei; log: cstring) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    let k = int(p) - 1
    let msg = if k >= 0 and k < gProgs.len: gProgs[k].log else: ""
    let m = min(int(n) - 1, msg.len)
    if m > 0: copyMem(log, unsafeAddr msg[0], m)
    if n > 0: cast[ptr UncheckedArray[char]](log)[max(0, m)] = '\0'
    if len != nil: len[] = GLsizei(max(0, m))

proc vgUseProgram(p: GLuint) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}: gProg = int(p)

proc vgDeleteProgram(p: GLuint) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    let k = int(p) - 1
    if k < 0 or k >= gProgs.len or not gProgs[k].used: return
    gProgs[k].used = false
    # (its pipelines kept until the device goes: a frame in flight may use them)

proc vgGetUniformLocation(p: GLuint; name: cstring): GLint {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    let k = int(p) - 1
    if k < 0 or k >= gProgs.len: return -1
    var n = $name
    if n.endsWith("[0]"): n.setLen(n.len - 3)
    for i, u in gProgs[k].unis:
      if u.name == n: return GLint(i)
    -1

template withUniform(loc: GLint; body: untyped) =
  let k = gProg - 1
  if k >= 0 and k < gProgs.len and loc >= 0 and loc < GLint(gProgs[k].unis.len):
    template u: untyped {.inject.} = gProgs[k].unis[loc]
    template prog: untyped {.inject.} = gProgs[k]
    body

proc putFloats(loc: GLint; vals: openArray[float32]; stride = 0; count = 1) =
  withUniform(loc):
    let each = vals.len div max(1, count)
    for (off, blk) in [(u.vOff, 0), (u.fOff, 1)]:
      if off < 0: continue
      for c in 0 ..< min(count, max(1, u.count)):
        let at = off + c * max(stride, u.stride)
        for i in 0 ..< each:
          if blk == 0:
            if at + i * 4 + 4 <= prog.vBlock.len: copyMem(addr prog.vBlock[at + i * 4], unsafeAddr vals[c * each + i], 4)
          elif at + i * 4 + 4 <= prog.fBlock.len: copyMem(addr prog.fBlock[at + i * 4], unsafeAddr vals[c * each + i], 4)

proc vgUniform1i(loc: GLint; v: GLint) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    withUniform(loc):
      if u.sampler: u.unit = int(v)
      else:
        var x = v
        if u.vOff >= 0: copyMem(addr prog.vBlock[u.vOff], addr x, 4)
        if u.fOff >= 0: copyMem(addr prog.fBlock[u.fOff], addr x, 4)
proc vgUniform1f(loc: GLint; v: GLf32) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}: putFloats(loc, [v])
proc vgUniform2f(loc: GLint; a, b: GLf32) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}: putFloats(loc, [a, b])
proc vgUniform3f(loc: GLint; a, b, c: GLf32) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}: putFloats(loc, [a, b, c])
proc vgUniform4f(loc: GLint; a, b, c, d: GLf32) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}: putFloats(loc, [a, b, c, d])
proc vgUniform1fv(loc: GLint; n: GLsizei; v: ptr GLf32) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    let a = cast[ptr UncheckedArray[float32]](v)
    putFloats(loc, toOpenArray(a, 0, int(n) - 1), 16, int(n))

proc vgGenBuffers(n: GLsizei; b: ptr GLuint) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    let a = cast[ptr UncheckedArray[GLuint]](b)
    for i in 0 ..< n:
      gBufs.add GBuffer(used: true, upFrame: -1)
      a[i] = GLuint(gBufs.len)
proc vgDeleteBuffers(n: GLsizei; b: ptr GLuint) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    let a = cast[ptr UncheckedArray[GLuint]](b)
    for i in 0 ..< n:
      let k = int(a[i]) - 1
      if k >= 0 and k < gBufs.len:
        gBufs[k].used = false
        gBufs[k].data = @[]
proc vgBindBuffer(target: GLenum; b: GLuint) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    if target == GL_ELEMENT_ARRAY_BUFFER: gIndexBuf = int(b) else: gArrayBuf = int(b)
proc vgBufferData(target: GLenum; size: int; data: pointer; usage: GLenum) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    let k = (if target == GL_ELEMENT_ARRAY_BUFFER: gIndexBuf else: gArrayBuf) - 1
    if k < 0 or k >= gBufs.len: return
    gBufs[k].data.setLen(size)
    if data != nil and size > 0: copyMem(addr gBufs[k].data[0], data, size)
    inc gBufs[k].version
proc vgVertexAttribPointer(i: GLuint; size: GLint; typ: GLenum; normalized: GLboolean; stride: GLsizei;
                           offset: pointer) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    if int(i) >= gAttrs.len: return
    gAttrs[i].size = int(size)
    gAttrs[i].typ = typ
    gAttrs[i].norm = normalized != 0
    gAttrs[i].stride = int(stride)
    gAttrs[i].offset = cast[int](offset)
    gAttrs[i].buf = gArrayBuf
proc vgEnableVertexAttribArray(i: GLuint) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    if int(i) < gAttrs.len: gAttrs[i].on = true
proc vgDisableVertexAttribArray(i: GLuint) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    if int(i) < gAttrs.len: gAttrs[i].on = false

proc vgGenFramebuffers(n: GLsizei; f: ptr GLuint) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    let a = cast[ptr UncheckedArray[GLuint]](f)
    for i in 0 ..< n:
      gFbos.add (true, 0)
      a[i] = GLuint(gFbos.len)
proc vgDeleteFramebuffers(n: GLsizei; f: ptr GLuint) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    let a = cast[ptr UncheckedArray[GLuint]](f)
    for i in 0 ..< n:
      let k = int(a[i]) - 1
      if k >= 0 and k < gFbos.len: gFbos[k] = (false, 0)
      if int(a[i]) == gFbo:
        endPass()
        gFbo = 0
proc vgBindFramebuffer(target: GLenum; f: GLuint) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    if int(f) != gFbo: endPass()
    gFbo = int(f)
proc vgFramebufferTexture2D(target, attach, textarget: GLenum; tex: GLuint; level: GLint) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    if gFbo > 0 and gFbo <= gFbos.len:
      endPass()
      gFbos[gFbo - 1].tex = int(tex)
proc vgCheckFramebufferStatus(target: GLenum): GLenum {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    let t = targetTex()
    if t > 0 and t <= gTexes.len and gTexes[t - 1].attach: GL_FRAMEBUFFER_COMPLETE else: 0x8CD6'u32

# ---- drawing ------------------------------------------------------------------------------------------------

proc beginPass(): bool =
  let t = targetTex()
  if t <= 0 or t > gTexes.len or gTexes[t - 1].fb == 0: return false
  if gInPass and gPassTex == t: return true
  endPass()
  toLayout(t, LayoutColor)
  template x: untyped = gTexes[t - 1]
  var info = VkRenderPassBeginInfo(sType: 43, renderPass: gPass, framebuffer: x.fb,
                                   renderArea: VkRect2(w: uint32(x.w), h: uint32(x.h)))
  gf.cmdBeginRenderPass(gSlots[gSlot].cmd, addr info, 0)
  gInPass = true
  gPassTex = t
  true

proc setRects() =
  ## (the viewport and the scissor, as OpenGL has them: row 0 of the image is OpenGL's bottom)
  let t = targetTex()
  let tw = gTexes[t - 1].w
  let th = gTexes[t - 1].h
  var v = VkViewport(x: float32(gView.x), y: float32(gView.y), w: float32(gView.w), h: float32(gView.h), maxDepth: 1)
  gf.cmdSetViewport(gSlots[gSlot].cmd, 0, 1, addr v)
  var s = if gScissorOn: gScissor else: VkRect2(w: uint32(tw), h: uint32(th))
  let x0 = clamp(int(s.x), 0, tw)
  let y0 = clamp(int(s.y), 0, th)
  let x1 = clamp(int(s.x) + int(s.w), x0, tw)
  let y1 = clamp(int(s.y) + int(s.h), y0, th)
  s = VkRect2(x: int32(x0), y: int32(y0), w: uint32(x1 - x0), h: uint32(y1 - y0))
  gf.cmdSetScissor(gSlots[gSlot].cmd, 0, 1, addr s)

proc vgClear(mask: GLbitfield) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    if (mask and GL_COLOR_BUFFER_BIT) == 0 or not ensureCmd() or not beginPass(): return
    let t = targetTex()
    var a = VkClearAttachment(aspectMask: 1, colorAttachment: 0, color: gClear)
    let tw = gTexes[t - 1].w
    let th = gTexes[t - 1].h
    var r = if gScissorOn: gScissor else: VkRect2(w: uint32(tw), h: uint32(th))
    let x0 = clamp(int(r.x), 0, tw)
    let y0 = clamp(int(r.y), 0, th)
    let x1 = clamp(int(r.x) + int(r.w), x0, tw)
    let y1 = clamp(int(r.y) + int(r.h), y0, th)
    if x1 <= x0 or y1 <= y0: return
    var cr = VkClearRect(rect: VkRect2(x: int32(x0), y: int32(y0), w: uint32(x1 - x0), h: uint32(y1 - y0)), layerCount: 1)
    gf.cmdClearAttachments(gSlots[gSlot].cmd, 1, addr a, 1, addr cr)

proc blendFactor(e: GLenum): int32 =
  case e
  of 0: 0
  of 1: 1
  of 0x300: 2
  of 0x301: 3
  of 0x302: 6
  of 0x303: 7
  of 0x304: 8
  of 0x305: 9
  of 0x306: 4
  of 0x307: 5
  of 0x308: 14
  of 0x8001: 10
  of 0x8002: 11
  of 0x8003: 12
  of 0x8004: 13
  else: 1

proc attrFormat(a: GAttr): int32 =
  if a.typ == GL_FLOAT: [100'i32, 103, 106, 109][clamp(a.size, 1, 4) - 1]
  elif a.typ == GL_UNSIGNED_BYTE:
    if a.norm: [9'i32, 16, 23, 37][clamp(a.size, 1, 4) - 1]
    else: [11'i32, 18, 25, 39][clamp(a.size, 1, 4) - 1]          # (USCALED: 0..255 as floats)
  else: 109

proc pipeFor(k: int; topology: int32): VkObj =
  template g: untyped = gProgs[k]
  var key = uint64(topology) or (uint64(ord(gBlend)) shl 4) or (uint64(gMask) shl 5)
  for i in 0 ..< 4: key = key * 0x100000001b3'u64 xor uint64(gBlendF[i])
  for i in 0 ..< gAttrs.len:
    let a = gAttrs[i]
    if a.on and g.loc[i] >= 0:
      key = key * 0x100000001b3'u64 xor (uint64(i) or (uint64(a.size) shl 4) or (uint64(a.typ) shl 8) or
            (uint64(ord(a.norm)) shl 24) or (uint64(a.stride) shl 32))
  for (kk, p) in g.pipes:
    if kk == key: return p
  var bindings: seq[VkVertexBinding]
  var attrs: seq[VkVertexAttribute]
  for i in 0 ..< gAttrs.len:
    let a = gAttrs[i]
    if not a.on or g.loc[i] < 0: continue
    let stride = if a.stride > 0: a.stride
                 elif a.typ == GL_FLOAT: 4 * a.size
                 else: a.size
    bindings.add VkVertexBinding(binding: uint32(i), stride: uint32(stride))
    attrs.add VkVertexAttribute(location: uint32(g.loc[i]), binding: uint32(i), format: attrFormat(a))
  var stages = [
    VkPipelineShaderStageCreateInfo(sType: StPipelineShaderStageCreateInfo, stage: 1, module: g.vMod, pName: "main"),
    VkPipelineShaderStageCreateInfo(sType: StPipelineShaderStageCreateInfo, stage: 0x10, module: g.fMod, pName: "main")]
  var vi = VkVertexInputState(sType: 19, bindingCount: uint32(bindings.len),
                              pBindings: (if bindings.len > 0: addr bindings[0] else: nil),
                              attributeCount: uint32(attrs.len), pAttributes: (if attrs.len > 0: addr attrs[0] else: nil))
  var ia = VkInputAssemblyState(sType: 20, topology: topology)
  var vp = VkViewportState(sType: 22, viewportCount: 1, scissorCount: 1)
  var rs = VkRasterizationState(sType: 23, polygonMode: 0, cullMode: 0, frontFace: 0, lineWidth: 1)
  var ms = VkMultisampleState(sType: 24, rasterizationSamples: 1)
  var ba = VkBlendAttachment(blendEnable: uint32(ord(gBlend)), srcColor: blendFactor(gBlendF[0]),
    dstColor: blendFactor(gBlendF[1]), srcAlpha: blendFactor(gBlendF[2]), dstAlpha: blendFactor(gBlendF[3]),
    colorWriteMask: gMask)
  var cb = VkColorBlendState(sType: 26, attachmentCount: 1, pAttachments: addr ba)
  var dyn = [0'i32, 1, 4]                   # (the viewport, the scissor, the blend's color)
  var ds = VkDynamicState(sType: 27, dynamicStateCount: 3, pDynamicStates: addr dyn[0])
  var info = VkGraphicsPipelineCreateInfo(sType: 28, stageCount: 2, pStages: addr stages[0], pVertexInputState: addr vi,
    pInputAssemblyState: addr ia, pViewportState: addr vp, pRasterizationState: addr rs, pMultisampleState: addr ms,
    pColorBlendState: addr cb, pDynamicState: addr ds, layout: g.layout, renderPass: gPass, basePipelineIndex: -1)
  var p: VkObj
  if gf.createGraphicsPipelines(vk.dev, 0, 1, addr info, nil, addr p) != 0: return 0
  g.pipes.add (key, p)
  p

proc bufferAt(k: int): tuple[buf: VkObj; off: int] =
  ## (GL buffer `k`'s data in this frame's ring: copied once each time it changed)
  template b: untyped = gBufs[k - 1]
  if b.upFrame != gEpoch or b.upVersion != b.version or b.upBuf == 0:
    let (buf, off, p) = ringAlloc(max(4, b.data.len), 16)
    if p == nil: return (0'u64, 0)
    if b.data.len > 0: copyMem(p, addr b.data[0], b.data.len)
    b.upBuf = buf
    b.upOff = off
    b.upFrame = gEpoch
    b.upVersion = b.version
  (b.upBuf, b.upOff)

proc standIn(): int =
  ## (0.99.3: the texture a sampler is given with none bound, or with the image being drawn into
  ## bound -- a loop GL leaves undefined and Vulkan forbids: 1 x 1, made once, readable)
  if gStandIn == 0:
    gTexes.add GTex(used: true, linearMin: false, linearMag: false)
    gStandIn = gTexes.len
  if gTexes[gStandIn - 1].img == 0 and not makeImage(gTexes[gStandIn - 1], 1, 1, FmtRgba8, VkComponents()):
    return gOwn
  if gTexes[gStandIn - 1].layout != LayoutRead: toLayout(gStandIn, LayoutRead)
  gStandIn

proc sampled(unit: int): int =
  ## (the texture a sampler on `unit` reads this draw)
  result = gUnits[clamp(unit, 0, gUnits.high)]
  if result <= 0 or result > gTexes.len or gTexes[result - 1].img == 0 or result == targetTex():
    result = standIn()

proc prepDraw(topology: int32): bool =
  let k = gProg - 1
  if k < 0 or k >= gProgs.len or not gProgs[k].linked or not ensureCmd(): return false
  template g: untyped = gProgs[k]
  # (what it samples made readable first: outside the render pass)
  for u in g.unis:
    if u.sampler:
      let t = sampled(u.unit)
      if t > 0 and t <= gTexes.len and gTexes[t - 1].img != 0 and gTexes[t - 1].layout != LayoutRead:
        toLayout(t, LayoutRead)
  if not beginPass(): return false
  let p = pipeFor(k, topology)
  if p == 0: return false
  let cmd = gSlots[gSlot].cmd
  vk.f.cmdBindPipeline(cmd, 0, p)
  # (its uniforms, into the ring)
  let (vb, voff, vp) = ringAlloc(g.vBlock.len, gUboAlign)
  let (fb, foff, fp) = ringAlloc(g.fBlock.len, gUboAlign)
  if vp == nil or fp == nil: return false
  copyMem(vp, addr g.vBlock[0], g.vBlock.len)
  copyMem(fp, addr g.fBlock[0], g.fBlock.len)
  var set: VkObj
  var ainfo = VkDescriptorSetAllocateInfo(sType: StDescriptorSetAllocateInfo, descriptorPool: gSlots[gSlot].pool,
                                          descriptorSetCount: 1, pSetLayouts: addr g.setLayout)
  if vk.f.allocateDescriptorSets(vk.dev, addr ainfo, addr set) != 0: return false
  var bufs = [VkDescriptorBufferInfo(buffer: vb, offset: 0, range: uint64(g.vBlock.len)),
              VkDescriptorBufferInfo(buffer: fb, offset: 0, range: uint64(g.fBlock.len))]
  var imgs: array[8, VkDescriptorImageInfo]
  var writes = @[VkWriteDescriptorSet(sType: StWriteDescriptorSet, dstSet: set, dstBinding: 0, descriptorCount: 1,
                                      descriptorType: 8, pBufferInfo: addr bufs[0]),
                 VkWriteDescriptorSet(sType: StWriteDescriptorSet, dstSet: set, dstBinding: 1, descriptorCount: 1,
                                      descriptorType: 8, pBufferInfo: addr bufs[1])]
  var n = 0
  for u in g.unis:
    if not u.sampler or n >= imgs.len: continue
    let t = sampled(u.unit)
    imgs[n] = VkDescriptorImageInfo(sampler: samplerFor(gTexes[t - 1]), view: gTexes[t - 1].view,
                                    layout: (if t == gPassTex: LayoutColor else: LayoutRead))
    writes.add VkWriteDescriptorSet(sType: StWriteDescriptorSet, dstSet: set, dstBinding: uint32(u.binding),
                                    descriptorCount: 1, descriptorType: 1, pImageInfo: addr imgs[n])
    inc n
  vk.f.updateDescriptorSets(vk.dev, uint32(writes.len), addr writes[0], 0, nil)
  var dynOffs = [uint32(voff), uint32(foff)]
  vk.f.cmdBindDescriptorSets(cmd, 0, g.layout, 0, 1, addr set, 2, addr dynOffs[0])
  # (its vertices: each attribute's buffer, from where its data is in the ring)
  for i in 0 ..< gAttrs.len:
    let a = gAttrs[i]
    if not a.on or g.loc[i] < 0 or a.buf <= 0 or a.buf > gBufs.len: continue
    let (b, off) = bufferAt(a.buf)
    if b == 0: return false
    var bb = b
    var o = uint64(off + a.offset)
    gf.cmdBindVertexBuffers(cmd, uint32(i), 1, addr bb, addr o)
  setRects()
  gf.cmdSetBlendConstants(cmd, addr gBlendK)
  true

proc topologyOf(mode: GLenum): int32 =
  case mode
  of GL_LINES: 1
  of 5: 4                                   # (GL_TRIANGLE_STRIP)
  of 6: 5                                   # (GL_TRIANGLE_FAN)
  else: 3

proc vgDrawArrays(mode: GLenum; first: GLint; count: GLsizei) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    if count <= 0 or not prepDraw(topologyOf(mode)): return
    gf.cmdDraw(gSlots[gSlot].cmd, uint32(count), 1, uint32(first), 0)

proc vgDrawElements(mode: GLenum; count: GLsizei; typ: GLenum; offset: pointer) {.cdecl, gcsafe.} =
  {.cast(gcsafe).}:
    if count <= 0 or gIndexBuf <= 0 or gIndexBuf > gBufs.len or not prepDraw(topologyOf(mode)): return
    let (b, off) = bufferAt(gIndexBuf)
    if b == 0: return
    gf.cmdBindIndexBuffer(gSlots[gSlot].cmd, b, uint64(off + cast[int](offset)), (if typ == GL_UNSIGNED_INT: 1'i32 else: 0'i32))
    gf.cmdDrawIndexed(gSlots[gSlot].cmd, uint32(count), 1, 0, 0, 0)

proc vgFinish() {.cdecl, gcsafe.} =
  {.cast(gcsafe).}: discard flushWait()
proc vgFlush() {.cdecl, gcsafe.} = discard

proc vgProc(name: cstring): pointer {.nimcall.} =
  case $name
  of "glGetString": cast[pointer](vgGetString)
  of "glGetIntegerv": cast[pointer](vgGetIntegerv)
  of "glGetError": cast[pointer](vgGetError)
  of "glViewport": cast[pointer](vgViewport)
  of "glClearColor": cast[pointer](vgClearColor)
  of "glClear": cast[pointer](vgClear)
  of "glEnable": cast[pointer](vgEnable)
  of "glDisable": cast[pointer](vgDisable)
  of "glBlendFunc": cast[pointer](vgBlendFunc)
  of "glColorMask": cast[pointer](vgColorMask)
  of "glScissor": cast[pointer](vgScissor)
  of "glGenTextures": cast[pointer](vgGenTextures)
  of "glDeleteTextures": cast[pointer](vgDeleteTextures)
  of "glBindTexture": cast[pointer](vgBindTexture)
  of "glActiveTexture": cast[pointer](vgActiveTexture)
  of "glTexImage2D": cast[pointer](vgTexImage2D)
  of "glTexSubImage2D": cast[pointer](vgTexSubImage2D)
  of "glTexParameteri": cast[pointer](vgTexParameteri)
  of "glPixelStorei": cast[pointer](vgPixelStorei)
  of "glReadPixels": cast[pointer](vgReadPixels)
  of "glCopyTexSubImage2D": cast[pointer](vgCopyTexSubImage2D)
  of "glCreateShader": cast[pointer](vgCreateShader)
  of "glShaderSource": cast[pointer](vgShaderSource)
  of "glCompileShader": cast[pointer](vgCompileShader)
  of "glGetShaderiv": cast[pointer](vgGetShaderiv)
  of "glGetShaderInfoLog": cast[pointer](vgGetShaderInfoLog)
  of "glDeleteShader": cast[pointer](vgDeleteShader)
  of "glCreateProgram": cast[pointer](vgCreateProgram)
  of "glAttachShader": cast[pointer](vgAttachShader)
  of "glBindAttribLocation": cast[pointer](vgBindAttribLocation)
  of "glLinkProgram": cast[pointer](vgLinkProgram)
  of "glGetProgramiv": cast[pointer](vgGetProgramiv)
  of "glGetProgramInfoLog": cast[pointer](vgGetProgramInfoLog)
  of "glUseProgram": cast[pointer](vgUseProgram)
  of "glDeleteProgram": cast[pointer](vgDeleteProgram)
  of "glGetUniformLocation": cast[pointer](vgGetUniformLocation)
  of "glUniform1i": cast[pointer](vgUniform1i)
  of "glUniform2f": cast[pointer](vgUniform2f)
  of "glUniform1f": cast[pointer](vgUniform1f)
  of "glUniform1fv": cast[pointer](vgUniform1fv)
  of "glUniform3f": cast[pointer](vgUniform3f)
  of "glUniform4f": cast[pointer](vgUniform4f)
  of "glGenBuffers": cast[pointer](vgGenBuffers)
  of "glDeleteBuffers": cast[pointer](vgDeleteBuffers)
  of "glBindBuffer": cast[pointer](vgBindBuffer)
  of "glBufferData": cast[pointer](vgBufferData)
  of "glVertexAttribPointer": cast[pointer](vgVertexAttribPointer)
  of "glEnableVertexAttribArray": cast[pointer](vgEnableVertexAttribArray)
  of "glDisableVertexAttribArray": cast[pointer](vgDisableVertexAttribArray)
  of "glDrawArrays": cast[pointer](vgDrawArrays)
  of "glDrawElements": cast[pointer](vgDrawElements)
  of "glFinish": cast[pointer](vgFinish)
  of "glFlush": cast[pointer](vgFlush)
  of "glBlendFuncSeparate": cast[pointer](vgBlendFuncSeparate)
  of "glBlendColor": cast[pointer](vgBlendColor)
  of "glGenFramebuffers": cast[pointer](vgGenFramebuffers)
  of "glDeleteFramebuffers": cast[pointer](vgDeleteFramebuffers)
  of "glBindFramebuffer": cast[pointer](vgBindFramebuffer)
  of "glFramebufferTexture2D": cast[pointer](vgFramebufferTexture2D)
  of "glCheckFramebufferStatus": cast[pointer](vgCheckFramebufferStatus)
  else: nil                                 # (depth, renderbuffers, mapped buffers, fences: none here)

# ---- starting, the swapchain, a frame shown ------------------------------------------------------------------

proc loadGlFns(): bool =
  template inst(field: untyped; name: string) =
    gf.field = cast[typeof(gf.field)](vk.f.getInstanceProc(vk.inst, name))
    if gf.field == nil: return glFail(name & " missing")
  template dev(field: untyped; name: string) =
    gf.field = cast[typeof(gf.field)](vk.f.getDeviceProc(vk.dev, name))
    if gf.field == nil: return glFail(name & " missing")
  inst(getFormatProperties, "vkGetPhysicalDeviceFormatProperties")
  dev(createImage, "vkCreateImage")
  dev(destroyImage, "vkDestroyImage")
  dev(imageMemory, "vkGetImageMemoryRequirements")
  dev(bindImageMemory, "vkBindImageMemory")
  dev(createImageView, "vkCreateImageView")
  dev(destroyImageView, "vkDestroyImageView")
  dev(createSampler, "vkCreateSampler")
  dev(createRenderPass, "vkCreateRenderPass")
  dev(createFramebuffer, "vkCreateFramebuffer")
  dev(destroyFramebuffer, "vkDestroyFramebuffer")
  dev(createGraphicsPipelines, "vkCreateGraphicsPipelines")
  dev(destroyPipeline, "vkDestroyPipeline")
  dev(destroyShaderModule, "vkDestroyShaderModule")
  dev(cmdBeginRenderPass, "vkCmdBeginRenderPass")
  dev(cmdEndRenderPass, "vkCmdEndRenderPass")
  dev(cmdBindVertexBuffers, "vkCmdBindVertexBuffers")
  dev(cmdBindIndexBuffer, "vkCmdBindIndexBuffer")
  dev(cmdDraw, "vkCmdDraw")
  dev(cmdDrawIndexed, "vkCmdDrawIndexed")
  dev(cmdSetViewport, "vkCmdSetViewport")
  dev(cmdSetScissor, "vkCmdSetScissor")
  dev(cmdSetBlendConstants, "vkCmdSetBlendConstants")
  dev(cmdClearAttachments, "vkCmdClearAttachments")
  dev(cmdCopyBufferToImage, "vkCmdCopyBufferToImage")
  dev(cmdCopyImageToBuffer, "vkCmdCopyImageToBuffer")
  dev(cmdBlitImage, "vkCmdBlitImage")
  dev(deviceWaitIdle, "vkDeviceWaitIdle")
  dev(createSemaphore, "vkCreateSemaphore")
  if gWindowed:
    inst(surfaceCaps, "vkGetPhysicalDeviceSurfaceCapabilitiesKHR")
    inst(surfaceFormats, "vkGetPhysicalDeviceSurfaceFormatsKHR")
    inst(surfaceSupport, "vkGetPhysicalDeviceSurfaceSupportKHR")
    inst(destroySurface, "vkDestroySurfaceKHR")
    dev(createSwapchain, "vkCreateSwapchainKHR")
    dev(destroySwapchain, "vkDestroySwapchainKHR")
    dev(swapchainImages, "vkGetSwapchainImagesKHR")
    dev(acquire, "vkAcquireNextImageKHR")
    dev(present, "vkQueuePresentKHR")
  true

proc ownImage(w, h: int): bool =
  ## (the image the frame is drawn into, `w` x `h`: kept from frame to frame)
  if gOwn == 0:
    gTexes.add GTex(used: true, linearMin: false, linearMag: false)
    gOwn = gTexes.len
  if gTexes[gOwn - 1].w == w and gTexes[gOwn - 1].h == h: return true
  if not ensureCmd(): return false
  if not makeImage(gTexes[gOwn - 1], w, h, FmtRgba8, VkComponents()): return glFail("no image for the frame")
  gTexes[gOwn - 1].bpp = 4
  gW = w
  gH = h
  # (clear at first: the renderer may draw only what changed)
  let keep = gFbo
  gFbo = 0
  if beginPass():
    var a = VkClearAttachment(aspectMask: 1)
    var cr = VkClearRect(rect: VkRect2(w: uint32(w), h: uint32(h)), layerCount: 1)
    gf.cmdClearAttachments(gSlots[gSlot].cmd, 1, addr a, 1, addr cr)
  gFbo = keep
  true

proc makeGlSwapchain(): bool =
  var caps: VkSurfaceCaps
  if gf.surfaceCaps(vk.phys, gSurface, addr caps) != 0: return glFail("the surface's sizes not read")
  if caps.currentW == 0 or caps.currentH == 0: return false        # (minimized)
  var n = 0'u32
  discard gf.surfaceFormats(vk.phys, gSurface, addr n, nil)
  if n == 0: return glFail("the surface has no formats")
  var fmts = newSeq[VkSurfaceFormat](n)
  discard gf.surfaceFormats(vk.phys, gSurface, addr n, addr fmts[0])
  var pick = -1
  for i, f in fmts:
    if f.format == FmtBgra8 or f.format == FmtRgba8:
      var fp: VkFormatProperties
      gf.getFormatProperties(vk.phys, f.format, addr fp)
      if (fp.optimalTiling and 0x800'u32) != 0:                       # (BLIT_DST)
        pick = i
        if f.format == FmtBgra8: break
  if pick < 0: return glFail("the surface takes no picture blitted into it")
  if (caps.supportedUsageFlags and UsageTDst) == 0: return glFail("the surface's images cannot be copied into")
  let mode = presentModeFor(gSurface)
  let w = if caps.currentW == 0xFFFFFFFF'u32: uint32(max(1, gW)) else: caps.currentW
  let h = if caps.currentH == 0xFFFFFFFF'u32: uint32(max(1, gH)) else: caps.currentH
  var count = max(2'u32, caps.minImageCount)
  if caps.maxImageCount > 0: count = min(count, caps.maxImageCount)
  let alpha = if (caps.supportedCompositeAlpha and 1) != 0: 1'u32
              else: caps.supportedCompositeAlpha and (not (caps.supportedCompositeAlpha - 1))
  discard gf.deviceWaitIdle(vk.dev)
  let old = gSwap
  var info = VkSwapchainCreateInfo(sType: 1000001000, surface: gSurface, minImageCount: count,
    imageFormat: fmts[pick].format, imageColorSpace: fmts[pick].colorSpace, imageW: w, imageH: h,
    imageArrayLayers: 1, imageUsage: UsageTDst, preTransform: upright(caps), compositeAlpha: alpha,
    presentMode: mode, clipped: 1, oldSwapchain: old)
  if gf.createSwapchain(vk.dev, addr info, nil, addr gSwap) != 0:
    gSwap = old
    return glFail("vkCreateSwapchainKHR failed")
  if old != 0: gf.destroySwapchain(vk.dev, old, nil)
  var k = 0'u32
  discard gf.swapchainImages(vk.dev, gSwap, addr k, nil)
  gSwapImgs.setLen(k)
  if k > 0: discard gf.swapchainImages(vk.dev, gSwap, addr k, addr gSwapImgs[0])
  gSwapFmt = fmts[pick].format
  gSwapStale = false
  ownImage(int(w), int(h))

proc vgStart(kind: string; a, b: pointer; w, h: int): bool =
  ## (the device, the render pass, the slots; the window's swapchain, or `w` x `h` off the screen)
  if not vulkanReady(): return glFail("no Vulkan: " & vulkanError())
  if not vk.graphics: return glFail("the device does not draw (no graphics queue)")
  gWindowed = kind.len > 0
  if gWindowed and not vk.swapchainOk: return glFail("the device shows no windows")
  if not loadGlFns(): return false
  var props: array[1024, byte]
  vk.f.getPhysicalDeviceProperties(vk.phys, addr props[0])
  gMaxTex = clamp(int(cast[ptr uint32](addr props[296 + 4])[]), 1024, 16384)
  gUboAlign = max(16, int(cast[ptr uint64](addr props[296 + 320])[]))
  if not gSlotsMade:
    # (made once, 0.99.3: a start after a stop -- the CPU drew a while -- keeps them, its slots
    # idle; made again they were a render pass, pools, fences and rings more each time)
    var att = VkAttachmentDescription(format: FmtRgba8, samples: 1, loadOp: 0, storeOp: 0, stencilLoadOp: 2,
                                      stencilStoreOp: 1, initialLayout: LayoutColor, finalLayout: LayoutColor)
    var aref = VkAttachmentReference(attachment: 0, layout: LayoutColor)
    var sub = VkSubpassDescription(pipelineBindPoint: 0, colorAttachmentCount: 1, pColorAttachments: addr aref)
    var rinfo = VkRenderPassCreateInfo(sType: 38, attachmentCount: 1, pAttachments: addr att, subpassCount: 1,
                                       pSubpasses: addr sub)
    if gf.createRenderPass(vk.dev, addr rinfo, nil, addr gPass) != 0: return glFail("vkCreateRenderPass failed")
    # (a command pool of its own: the compute calls record into theirs from any thread)
    var cpinfo = VkCommandPoolCreateInfo(sType: StCommandPoolCreateInfo, flags: 2, queueFamilyIndex: vk.family)
    if vk.f.createCommandPool(vk.dev, addr cpinfo, nil, addr gCmdPool) != 0: return glFail("no command pool")
    var sizes = [VkDescriptorPoolSize(typ: 8, descriptorCount: 8192), VkDescriptorPoolSize(typ: 1, descriptorCount: 8192)]
    for s in gSlots.mitems:
      var pinfo = VkDescriptorPoolCreateInfo(sType: StDescriptorPoolCreateInfo, maxSets: 4096, poolSizeCount: 2,
                                             pPoolSizes: addr sizes[0])
      if vk.f.createDescriptorPool(vk.dev, addr pinfo, nil, addr s.pool) != 0: return glFail("no descriptor pool")
      var cbinfo = VkCommandBufferAllocateInfo(sType: StCommandBufferAllocateInfo, commandPool: gCmdPool,
                                               level: 0, commandBufferCount: 1)
      if vk.f.allocateCommandBuffers(vk.dev, addr cbinfo, addr s.cmd) != 0: return glFail("no command buffer")
      var finfo = VkFenceCreateInfo(sType: StFenceCreateInfo)
      if vk.f.createFence(vk.dev, addr finfo, nil, addr s.fence) != 0: return glFail("no fence")
      var sinfo = VkSemaphoreCreateInfo(sType: 9)
      if gf.createSemaphore(vk.dev, addr sinfo, nil, addr s.acquired) != 0 or
         gf.createSemaphore(vk.dev, addr sinfo, nil, addr s.drawn) != 0: return glFail("no semaphores")
      s.ring = ringBuf(RingBytes)
      if s.ring.buf == 0: return glFail("no ring buffer")
    gSlotsMade = true
  if gWindowed:
    let (s, why) = makeSurface(kind, a, b)
    if s == 0: return glFail(why)
    gSurface = s
    gWinKind = kind
    gWinA = a
    gWinB = b
    var ok = 0'u32
    if gf.surfaceSupport(vk.phys, vk.family, gSurface, addr ok) != 0 or ok == 0:
      return glFail("the device's queue does not show on this window")
    gW = w
    gH = h
    if not makeGlSwapchain(): return gGlError.len == 0 and ownImage(max(1, w), max(1, h))
  elif not ownImage(w, h): return false
  gStarted = true
  inc gGen
  true

proc vgSwap(): bool =
  ## (the frame drawn: turned the right way up into the swapchain's next image and shown)
  if gLost or not gStarted: return false
  if not ensureCmd(): return false
  endPass()
  if not gWindowed or gSwap == 0:
    result = submit(0, 0, 0)
    gSlot = (gSlot + 1) mod gSlots.len
    if gWindowed and gSwapStale: discard makeGlSwapchain()
    return
  template s: untyped = gSlots[gSlot]
  var index = 0'u32
  let r = gf.acquire(vk.dev, gSwap, 1_000_000_000'u64, s.acquired, 0, addr index)
  if r == ErrorOutOfDate or (r != 0 and r != Suboptimal):
    discard submit(0, 0, 0)
    gSlot = (gSlot + 1) mod gSlots.len
    gSwapStale = true
    discard makeGlSwapchain()
    return true
  let img = gSwapImgs[int(index)]
  toLayout(gOwn, LayoutSrc)
  barsAsk(gSlots[gSlot])
  barrier(img, LayoutUndef, LayoutDst)
  let ow = int32(gTexes[gOwn - 1].w)
  let oh = int32(gTexes[gOwn - 1].h)
  var blit = VkImageBlit(srcSub: VkImageSubLayers(aspectMask: 1, layerCount: 1),
                         srcOffsets: [VkOffset3(), VkOffset3(x: ow, y: oh, z: 1)],
                         dstSub: VkImageSubLayers(aspectMask: 1, layerCount: 1),
                         dstOffsets: [VkOffset3(y: oh), VkOffset3(x: ow, y: 0, z: 1)])
  gf.cmdBlitImage(s.cmd, gTexes[gOwn - 1].img, LayoutSrc, img, LayoutDst, 1, addr blit, 0)
  barrier(img, LayoutDst, LayoutPresent)
  if not submit(s.acquired, s.drawn, 0x1000): return false
  var sc = gSwap
  var drawn = s.drawn
  var pinfo = VkPresentInfo(sType: 1000001001, waitSemaphoreCount: 1, pWaitSemaphores: addr drawn,
                            swapchainCount: 1, pSwapchains: addr sc, pImageIndices: addr index)
  var pr: VkResult
  withLock vkLock:
    pr = gf.present(vk.queue, addr pinfo)
  gSlot = (gSlot + 1) mod gSlots.len
  if pr == ErrorOutOfDate or pr == Suboptimal or r == Suboptimal:
    gSwapStale = true
    discard makeGlSwapchain()
  true

proc vgWindowOk(): bool =
  ## (the window still there -- a phone's goes while the app is in the background, and comes back
  ## another: the surface and the swapchain made again on it)
  if not gWindowed or windowRelays.nativeWindow == nil: return not gLost
  let (kind, a, b) = windowRelays.nativeWindow()
  if kind.len == 0 or a == nil: return false
  if a == gWinA and b == gWinB: return not gLost
  discard flushWait()
  discard gf.deviceWaitIdle(vk.dev)
  if gSwap != 0: gf.destroySwapchain(vk.dev, gSwap, nil)
  if gSurface != 0: gf.destroySurface(vk.inst, gSurface, nil)
  gSwap = 0
  gSurface = 0
  let (s, why) = makeSurface(kind, a, b)
  if s == 0:
    discard glFail(why)
    return false
  gSurface = s
  gWinKind = kind
  gWinA = a
  gWinB = b
  gSwapStale = true
  discard makeGlSwapchain()
  not gLost

proc vgStop() =
  if not gStarted: return
  discard gf.deviceWaitIdle(vk.dev)
  # (0.99.3: all sent is done -- a slot left marked busy waited, after a start, for a fence no
  # longer signalled: five seconds each time, then what it used let go of as if done)
  for s in gSlots.mitems: s.busy = false
  gDone = gSent
  gStarted = false

var vgWindowW, vgWindowH: int

proc vulkanRendererRelays*(w = 0, h = 0): GpuRelays =
  ## (0.99.2) The GPU renderer's relays on Vulkan: its frames drawn by Vulkan on the window the
  ## driver says it has (`windowRelays.nativeWindow`) -- or, given `w` x `h` and no window (tests,
  ## pictures made off the screen), into an image of that size read back with `gpuSnapshot`.
  ## `gpuRelays = vulkanRendererRelays()` before the first frame (`retroui/gpuframes`'
  ## `drawWithVulkan` does it); a device that cannot draw leaves the renderer to OpenGL or the CPU.
  vgWindowW = w
  vgWindowH = h
  gDump = getEnv("RETRO_VKGL_DUMP")
  GpuRelays(
    startGpu: proc (): bool =
      {.cast(gcsafe).}:
        if gStarted: return true
        var kind = ""
        var a, b: pointer = nil
        if vgWindowW <= 0 and windowRelays.nativeWindow != nil:
          (kind, a, b) = windowRelays.nativeWindow()
          if kind.len == 0: return false
        let l = if windowRelays.getWindowLayout != nil: windowRelays.getWindowLayout() else: ScreenLayout()
        vgStart(kind, a, b, (if vgWindowW > 0: vgWindowW else: l.width), (if vgWindowH > 0: vgWindowH else: l.height)),
    stopGpu: proc () =
      {.cast(gcsafe).}: vgStop(),
    swapGpu: proc (): bool =
      {.cast(gcsafe).}: vgSwap(),
    gpuProc: vgProc,
    gpuIsEs: proc (): bool = true,
    gpuGeneration: proc (): int =
      {.cast(gcsafe).}: gGen,
    gpuReady: proc (): bool =
      {.cast(gcsafe).}: vgWindowOk(),
    gpuBufferAge: proc (): int = 1)       # (the frame's image is kept: only what changed is drawn)

proc vulkanRendererOn*(): bool = gStarted and not gLost
  ## (0.99.2) Frames are drawn by Vulkan.
