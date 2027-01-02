# (0.99.6) The Vulkan backend's plumbing, included by vulkan.nim before vkdirect: the images (as
# OpenGL keeps them: row 0 at the bottom -- what is drawn into a texture and sampled again, read
# back, or scissored has the renderer's numbers unchanged), the ring of what is sent, the two slots
# in flight and what each lets go of when its commands are done, the window's surface and
# swapchain, and the frame put on it turned the right way up as it is shown. (0.99.2 to 0.99.5 it
# carried OpenGL ES on Vulkan, `vkgl`, too: gone with 0.99.6, Vulkan draws through its backend.)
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
    pastTiming: proc (dev: VkHandle; s: VkObj; n: ptr uint32; t: ptr VkPastTiming): VkResult {.vkcall.}
    refreshCycle: proc (dev: VkHandle; s: VkObj; d: ptr uint64): VkResult {.vkcall.}
    surfaceCaps2: proc (pd: VkHandle; info: ptr VkSurfaceInfo2; c: ptr VkSurfaceCaps2): VkResult {.vkcall.}

  VkCreationFeedback = object            ## (0.99.29: VkPipelineCreationFeedback)
    flags: uint32
    duration: uint64
  VkCreationFeedbackInfo = object        ## (VkPipelineCreationFeedbackCreateInfo)
    sType: int32
    pNext: pointer
    pPipelineCreationFeedback: ptr VkCreationFeedback
    pipelineStageCreationFeedbackCount: uint32
    pPipelineStageCreationFeedbacks: ptr VkCreationFeedback
  VkSurfaceInfo2 = object                ## (0.99.29: VkPhysicalDeviceSurfaceInfo2KHR)
    sType: int32
    pNext: pointer
    surface: VkObj
  VkSharedCaps = object                  ## (VkSharedPresentSurfaceCapabilitiesKHR)
    sType: int32
    pNext: pointer
    usage: uint32
  VkSurfaceCaps2 = object                ## (VkSurfaceCapabilities2KHR)
    sType: int32
    pNext: pointer
    caps: VkSurfaceCaps

  VkPresentTime = object                 ## (0.99.26: VK_GOOGLE_display_timing's)
    presentID: uint32
    desiredPresentTime: uint64
  VkPresentTimesInfo = object
    sType: int32
    pNext: pointer
    swapchainCount: uint32
    pTimes: ptr VkPresentTime
  VkPastTiming = object
    presentID: uint32
    desiredPresentTime, actualPresentTime, earliestPresentTime, presentMargin: uint64
  GTex = object
    used: bool
    img, view, fb: VkObj
    fbView: VkObj                        ## (0.99.52: the view `fb` was made of, where `view` is another --
                                         ## a target read as the bitmaps are, blue first: `vdAsPicture`)
    mem: VkPiece                         ## (0.99.26: a piece of a block of images', or its own)
    w, h, bpp: int
    format: int32
    layout: int32
    attach: bool                         ## (can be drawn into: RGBA)
    upright: bool                        ## (0.99.12: its rows from the top -- a window's image drawn
                                         ## straight --, not as OpenGL keeps them)
    swap: bool                           ## (0.99.12: a window's image: the swapchain's, not let go of here)
    turn: int                            ## (0.99.25: upright and turned -- Android's pre-rotation -- a
                                         ## quarter (1), a half (2), three quarters (3): it lies as the
                                         ## screen does, the renderer's frame turned on it)
  GSlot = object
    cmd: VkHandle
    fence, pool, acquired: VkObj
    ring: GpuBuf
    used: int
    extra: seq[GpuBuf]
    frame: int                           ## (its commands' number, sent: `gSent`)
    busy: bool
    bars: GpuBuf                         ## (Android: the two pixels under the system's bars, read)
    barsRead: bool
    barsBgra: bool                       ## (0.99.12: read from a window's image of B, G, R, A)

const
  FmtRgba8 = 37'i32
  FmtR8 = 9'i32
  FmtRg8 = 16'i32
  FmtR5G6B5 = 4'i32
  FmtBgra8 = 44'i32
  FmtEtc2Rgb = 147'i32                   # (VK_FORMAT_ETC2_R8G8B8_UNORM_BLOCK, 0.99.22)
  FmtEtc2Rgba = 151'i32                  # (VK_FORMAT_ETC2_R8G8B8A8_UNORM_BLOCK)
  LayoutUndef = 0'i32
  LayoutColor = 2'i32
  LayoutRead = 5'i32
  LayoutSrc = 6'i32
  LayoutDst = 7'i32
  LayoutPresent = 1000001002'i32
  LayoutShared = 1000111000'i32          # (0.99.29: VK_IMAGE_LAYOUT_SHARED_PRESENT_KHR)
  PresentSharedDemand = 1000111000'i32   # (VK_PRESENT_MODE_SHARED_DEMAND_REFRESH_KHR)
  UsageTSrc = 1'u32
  UsageTDst = 2'u32
  UsageSampled = 4'u32
  UsageColor = 0x10'u32
  UsageUniform = 0x10'u32
  UsageIndex = 0x40'u32
  UsageVertex = 0x80'u32
  RingBytes = 512 shl 10                 # (0.99.10: a slot's ring to start with -- 4 MB a slot
                                         # before, 8 MB an app held at rest on a phone's GPU --,
  RingMost = 16 shl 20                   # twice as big each time a frame fills it, up to this)

var
  gf: GlFns
  gTexes: seq[GTex]
  gPass, gCmdPool: VkObj
  gEpoch = 0                             ## (recordings begun: a buffer's copy in the ring is of one)
  gSlots: array[2, GSlot]
  gSlot = 0
  gRingNeed = 0                          ## (0.99.63: the most a frame has put in its ring since the last rest)
  gRingNext = RingBytes                  ## (... and before it: what a ring too small becomes at once)
  gSent = 0                              ## (command buffers sent: each one's number)
  gDone = 0                              ## (the last of them the GPU has finished, and all before it)
  gRecording, gInPass = false
  gPassTex = 0
  gOwn = 0                               ## (the texture the frame is drawn into: `gTexes` index + 1)
  gStandIn = 0                           ## (a 1 x 1 texture for a sampler that has none to read)
  vulkanCopiesInPass* = 0
    ## (0.99.6, for tests; 0.99.4's `vkglCopiesInPass`) Copies into a texture recorded inside a render
    ## pass -- never: Vulkan does not allow it (Mali drew them in pieces); `tests/test_vkupload.nim`
    ## holds it at 0.
  vulkanCopiesMade* = 0
    ## (0.99.51, for tests) The copies into textures recorded so far: letters sent one after another are
    ## one.
  gSlotsMade = false                     ## (the render pass, the pools, the slots: made)
  gW, gH = 0
  gTurn = 0                              ## (0.99.25: the window's images turned -- `vulkanTurn`)
  gSurface, gSwap: VkObj
  gSwapImgs: seq[VkObj]
  gSwapDrawn: seq[VkObj]                 ## (0.99.8: an image's "drawn" semaphore, one each -- a slot's,
                                         ## two for three images, was signalled again while a present still held it)
  gSwapFmt = FmtBgra8
  gSwapStale = true
  gSwapMadeFor: tuple[w, h, xform: uint32]   ## (0.99.36: the surface the swapchain was made for)
  gSuboptimalKept = 0                    ## (0.99.36: "suboptimal" said with the window as it was: kept)
  gWindowed = false
  gGraveyard: seq[tuple[frame: int; img: VkObj; mem: VkPiece; view, fb: VkObj]]
  gUboAlign = 256
  gMaxTex = 4096
  gGen = 0
  gLost = false
  gStarted = false
  gGlError = ""
  gWinKind = ""
  gWinA, gWinB: pointer                  ## (the window the surface is of)
  gSwapClear = false                     ## (0.99.10: the swapchain made see-through)
  gSeeThrough = false                    ## (0.99.10: the frame see-through where the app draws
                                         ## nothing -- a clear floating window --, `vdBeginFrame`'s:
                                         ## its swapchain composited with its alpha, pre-multiplied
                                         ## as the kit draws it, not opaque -- a black box round a
                                         ## widget where the surface offered OPAQUE too)
  # (0.99.12: frames drawn straight into the window's images, upright -- no image of the frame's
  # own, no copy of it put on the screen --, where the surface's images can be drawn into)
  gDirect = false                        ## (the swapchain's images drawn into)
  gFrame = 0                             ## (what the frame is drawn into: `gOwn`, or the window's image held)
  gSwapTex: seq[int]                     ## (the window's images as textures: `gTexes` index + 1)
  gSwapAt: seq[int]                      ## (the frame each was last shown with -- `gShown` --: its age)
  gShown = 0                             ## (frames shown)
  gPresentNo = 0'i64                     ## (0.99.26: frames shown to the window, each its number to time it by)
  gGlass: array[64, tuple[id, ns, margin: int64]]  ## (... the last ones' times on the glass, and slack)
  gGlassN = 0
  gRefreshNs = 0'i64                     ## (0.99.26: the screen's refresh, as Vulkan's display timing says)
  gOwnAt = 0                             ## (... the one the frame's own image holds)
  gHeld = -1                             ## (the window's image acquired for the frame, not shown yet)
  gHeldStale = false                     ## (... acquired, the swapchain no longer the surface's best)
  gAcqWait: VkObj                        ## (its semaphore: waited for by the next commands sent)
  gPassesB: array[2, VkObj]              ## (a window's images of B, G, R, A: their passes -- loading, clearing)

proc compositeFor(supported: uint32; clear: bool): uint32 =
  ## (the swapchain's compositeAlpha: OPAQUE for a window whole; for a see-through one
  ## PRE_MULTIPLIED, POST_MULTIPLIED, then INHERIT -- the system's own; else what there is)
  let order = if clear: [2'u32, 4, 8, 1] else: [1'u32, 2, 4, 8]
  for bit in order:
    if (supported and bit) != 0: return bit
  supported and (not (supported - 1))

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
  if bytes > RingMost or s.ring.cap >= RingMost:
    # (more than a ring holds: a buffer of its own for this frame)
    var b = ringBuf(max(bytes, RingBytes))
    if b.buf == 0: return (0'u64, 0, nil)
    s.extra.add b
    return (b.buf, 0, cast[ptr UncheckedArray[byte]](b.data))
  # (0.99.10: the ring full -- a frame asking more than it held --: one twice as big from here on,
  # the full one kept until the GPU is done with this frame; 0.99.63: as big at once as the frames before the last
  # rest needed, not by five steps in the first frame that moves)
  var b = ringBuf(min(RingMost, max(max(bytes, RingBytes), max(s.ring.cap * 2, gRingNext))))
  if b.buf == 0: return (0'u64, 0, nil)
  if s.ring.buf != 0: s.extra.add s.ring
  s.ring = b
  s.used = bytes
  (b.buf, 0, cast[ptr UncheckedArray[byte]](b.data))

proc layoutStage(layout: int32; src: bool): tuple[access, stage: uint32] =
  case layout
  of LayoutUndef: (0'u32, 1'u32)
  of LayoutDst: (0x1000'u32, 0x1000'u32)
  of LayoutSrc: ((if src: 0'u32 else: 0x800'u32), 0x1000'u32)
  of LayoutColor: (0x100'u32 or 0x80'u32, 0x400'u32)
  of LayoutRead: ((if src: 0'u32 else: 0x20'u32), 0x80'u32)
  of LayoutPresent: (0'u32, (if src: 0x2000'u32 else: 1'u32))
  of LayoutShared: (0x1000'u32, 0x1000'u32)      # (0.99.29: only ever copied into)
  else: (0'u32, 0x10000'u32)

# (0.99.51, Ramsa TV's 5: letters sent to the atlas one after another -- 101 in a frame of a page that
# glides -- are one copy of as many regions, recorded once something needs them: a hundred commands were
# most of what sending them took a tile-based GPU's driver)
var
  gCopyTex = 0                           ## (the texture the regions waiting are for: an index + 1)
  gCopyBuf: VkObj
  gCopyRegions: seq[VkBufferImageCopy]

proc sendCopies() =
  ## (the regions waiting recorded: before a barrier, a pass, another copy, the commands' end)
  if gCopyRegions.len == 0: return
  let n = gCopyRegions.len
  if gTexes[gCopyTex - 1].img != 0:
    gf.cmdCopyBufferToImage(gSlots[gSlot].cmd, gCopyBuf, gTexes[gCopyTex - 1].img, LayoutDst, uint32(n),
                            addr gCopyRegions[0])
    inc vulkanCopiesMade
    if profOn: profCount("GPU copies recorded", 1)
  gCopyRegions.setLen(0)

proc barrier(img: VkObj; old, new: int32) =
  sendCopies()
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
  var keep: seq[tuple[frame: int; img: VkObj; mem: VkPiece; view, fb: VkObj]]
  for g in gGraveyard:
    if g.frame <= gDone:
      if g.fb != 0: gf.destroyFramebuffer(vk.dev, g.fb, nil)
      if g.view != 0: gf.destroyImageView(vk.dev, g.view, nil)
      if g.img != 0: gf.destroyImage(vk.dev, g.img, nil)
      var p = g.mem
      vkGive(p)
    else: keep.add g
  gGraveyard = keep

proc texSize(x: GTex): (int, int) =
  ## (0.99.25: its size as the renderer draws it -- a window's image turned a quarter lies the other
  ## way)
  if x.turn == 1 or x.turn == 3: (x.h, x.w) else: (x.w, x.h)

proc imageRect(x: GTex; r: Rect): Rect =
  ## (0.99.25: the renderer's rectangle `r` -- its rows from the top, within `texSize` -- in the
  ## image's own numbers: its rows from the bottom as OpenGL keeps them; from the top where it is
  ## upright, turned as the image lies where it is turned)
  if not x.upright: return rect(r.x, x.h - r.y - r.h, r.w, r.h)
  case x.turn
  of 1: rect(x.w - r.y - r.h, r.x, r.h, r.w)
  of 2: rect(x.w - r.x - r.w, x.h - r.y - r.h, r.w, r.h)
  of 3: rect(r.y, x.h - r.x - r.w, r.h, r.w)
  else: r

when androidApp:
  proc uirelays_bar_rows(h: cint; yt, yb: ptr cint) {.importc, cdecl.}
  proc uirelays_system_bars(top, bottom: uint32) {.importc, cdecl.}

proc barsAsk(s: var GSlot) =
  ## (0.99.4, Android: the frame about to be shown -- the kit's own, in GL's rows -- its two pixels
  ## under the status bar and the navigation bar copied out, read when the slot comes round again:
  ## the system's bars colored as with OpenGL, nothing waited for)
  when androidApp:
    # (0.99.12: the frame's image -- its own, or the window's drawn straight, upright)
    let f = gFrame
    if f <= 0: return
    let (w, h) = texSize(gTexes[f - 1])
    if w < 2 or h < 2: return
    if s.bars.buf == 0: s.bars = newBuf(8)
    if s.bars.data == nil: return
    var yt, yb: cint
    uirelays_bar_rows(cint(h), addr yt, addr yb)
    # (0.99.25: where the image lies turned, its pixels there)
    let a = imageRect(gTexes[f - 1], rect(w div 2, int(yt), 1, 1))
    let b = imageRect(gTexes[f - 1], rect(w div 2, int(yb), 1, 1))
    var rs = [VkBufferImageCopy(bufferOffset: 0, aspectMask: 1, layerCount: 1, x: int32(a.x), y: int32(a.y),
                                w: 1, h: 1, d: 1),
              VkBufferImageCopy(bufferOffset: 4, aspectMask: 1, layerCount: 1, x: int32(b.x), y: int32(b.y),
                                w: 1, h: 1, d: 1)]
    toLayout(f, LayoutSrc)
    gf.cmdCopyImageToBuffer(s.cmd, gTexes[f - 1].img, LayoutSrc, s.bars.buf, 2, addr rs[0])
    s.barsRead = true
    s.barsBgra = gTexes[f - 1].format == FmtBgra8
  else: discard s

proc barsSay(s: var GSlot) =
  ## (the slot's frame done: the colors it read said to the system's bars)
  when androidApp:
    if not s.barsRead or s.bars.data == nil: return
    s.barsRead = false
    let p = cast[ptr UncheckedArray[byte]](s.bars.data)
    let (r, b) = if s.barsBgra: (2, 0) else: (0, 2)
    uirelays_system_bars((uint32(p[r]) shl 16) or (uint32(p[1]) shl 8) or uint32(p[b]),
                         (uint32(p[4 + r]) shl 16) or (uint32(p[5]) shl 8) or uint32(p[4 + b]))
  else: discard s

proc waitSlot(i: int): bool =
  ## (the slot's last commands done -- only then is what they use let go of, its command buffer
  ## begun again: a slow GPU, or lavapipe on a busy machine, can take more than one wait (0.99.3:
  ## a wait that ran out let go of them as they ran). A minute with no end: the GPU lost)
  template s: untyped = gSlots[i]
  if s.busy:
    var r = VkResult(2)
    # (0.99.15: the wait named in the frame's spans, and counted as the screen's, not as work)
    let t0 = profBegin("screen: the frame before done")
    let w0 = getMonoTime()
    for k in 0 ..< 12:
      r = vk.f.waitForFences(vk.dev, 1, addr s.fence, 1, 5_000_000_000'u64)
      if r != 2: break                  # (2: VK_TIMEOUT)
    gpuScreenWait += float((getMonoTime() - w0).inMicroseconds) / 1000
    profEnd("screen: the frame before done", t0)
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
  sendCopies()
  endPass()
  gRecording = false
  if vk.f.endCommandBuffer(s.cmd) != 0: return false
  var cmd = s.cmd
  var w = wait
  var sg = signal
  var stage = waitStage
  var info = VkSubmitInfo(sType: StSubmitInfo, commandBufferCount: 1, pCommandBuffers: addr cmd)
  if w == 0 and gAcqWait != 0:
    # (0.99.12: the window's image acquired for the frame: these commands wait until it is free)
    w = gAcqWait
    stage = 0x10000'u32                  # (all of them)
    gAcqWait = 0
  if w != 0:
    info.waitSemaphoreCount = 1
    info.pWaitSemaphores = addr w
    info.pWaitDstStageMask = addr stage
  if sg != 0:
    info.signalSemaphoreCount = 1
    info.pSignalSemaphores = addr sg
  if vk.f.resetFences(vk.dev, 1, addr s.fence) != 0: return false
  var r: VkResult
  let tSub = profBegin("screen: the commands sent")       # (0.99.25: named -- a first one is slow)
  withLock vkLock:
    r = vk.f.queueSubmit(vk.queue, 1, addr info, s.fence)
  profEnd("screen: the commands sent", tSub)
  if r != 0:
    gLost = true
    return false
  s.busy = true
  inc gSent
  s.frame = gSent
  var took = s.used
  for b in s.extra: took += b.cap
  gRingNeed = max(gRingNeed, took)
  true

proc flushWait(): bool =
  ## (everything so far done by the GPU, waited for: before what is read back)
  if not gRecording: return true
  if not submit(0, 0, 0): return false
  waitSlot(gSlot)

proc restRings() =
  ## (0.99.63, from Daftar: the app resting) The rings of what is sent back to their first size: a heavy frame made them up
  ## to 16 MB each, and they stayed so while nothing was drawn. Only where the GPU is done with them, asked, not waited for.
  if not gSlotsMade or gLost: return
  if gRecording and not flushWait(): return        # (what was sent between frames -- letters made ahead: done first)
  for i in 0 ..< gSlots.len:
    template s: untyped = gSlots[i]
    if s.busy and (vk.f.waitForFences(vk.dev, 1, addr s.fence, 1, 0'u64) != 0 or not waitSlot(i)): continue
    for b in s.extra.mitems: freeBuf(b)
    s.extra.setLen 0
    if s.ring.cap > RingBytes:
      freeBuf(s.ring)
      s.ring = ringBuf(RingBytes)
      s.used = 0
  if gRingNeed > 0:
    gRingNext = RingBytes
    while gRingNext < gRingNeed and gRingNext < RingMost: gRingNext *= 2
  gRingNeed = 0
  collect()

# ---- textures ---------------------------------------------------------------------------------------------

proc dropTex(t: var GTex) =
  if gCopyRegions.len > 0 and addr(t) == addr(gTexes[gCopyTex - 1]): sendCopies()
  if t.img != 0 or t.mem.mem != 0:
    # (0.99.3: by the commands sent next -- what is being recorded now may use it; a frame's
    # number freed it with them in flight once a read back mid-frame had waited for that frame)
    # (0.99.63: none being recorded -- the app at rest --, by the last sent: freed there and then, not at the next
    # frame, which may be hours away)
    let by = gSent + ord(gRecording)
    gGraveyard.add (by, t.img, t.mem, t.view, t.fb)
    if t.fbView != 0: gGraveyard.add (by, VkObj(0), VkPiece(blk: -1), t.fbView, VkObj(0))
  t.fbView = 0
  t.img = 0
  t.mem = VkPiece(blk: -1)
  t.view = 0
  t.fb = 0
  t.w = 0
  t.h = 0

proc makeImage(t: var GTex; w, h: int; format: int32; swizzle: VkComponents): bool =
  dropTex(t)
  # (an ETC2 picture's: sampled and sent, no more; 0.99.25: a view turned round -- swizzled -- too)
  let attach = format == FmtRgba8 and swizzle == VkComponents()
  var info = VkImageCreateInfo(sType: 14, imageType: 1, format: format,
    extent: VkExtent3(w: uint32(w), h: uint32(h), d: 1), mipLevels: 1, arrayLayers: 1, samples: 1,
    tiling: 0, usage: UsageSampled or UsageTDst or
      (if format in [FmtEtc2Rgb, FmtEtc2Rgba]: 0'u32 else: UsageTSrc) or (if attach: UsageColor else: 0'u32),
    initialLayout: LayoutUndef)
  if gf.createImage(vk.dev, addr info, nil, addr t.img) != 0: return false
  var req: VkMemoryRequirements
  gf.imageMemory(vk.dev, t.img, addr req)
  let mt = memoryType(req.memoryTypeBits, true)
  if mt < 0: return false
  t.mem = vkTake(req, mt, image = true)
  if t.mem.mem == 0: return false
  if gf.bindImageMemory(vk.dev, t.img, t.mem.mem, t.mem.offset) != 0: return false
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


proc upload(t: int; x, y, w, h: int; data: pointer) =
  ## (rows of `data` -- tightly packed, the texture's bytes a pixel -- into texture `t` at `x`, `y`,
  ## through the ring)
  if data == nil or w <= 0 or h <= 0 or not ensureCmd(): return
  template x0: untyped = gTexes[t - 1]
  # (an ETC2 picture's `bpp` is its block's bytes, negative: sent whole, block by block)
  let bytes = if x0.bpp < 0: ((w + 3) div 4) * ((h + 3) div 4) * -x0.bpp else: w * x0.bpp * h
  let (buf, off, p) = ringAlloc(bytes, 4)
  if p == nil: return
  copyMem(p, data, bytes)
  # (0.99.4: a copy is never recorded inside a render pass -- `toLayout` ends the pass only when the
  # layout changes, and a texture written twice with other drawing between stays in `LayoutDst`:
  # Mali drew such letters and corners in pieces)
  endPass()
  toLayout(t, LayoutDst)
  if gInPass: inc vulkanCopiesInPass
  # (with those waiting for the same texture, from the same buffer: none may lie on another of one copy)
  var joins = gCopyRegions.len in 1 .. 255 and gCopyTex == t and gCopyBuf == buf
  if joins:
    for r in gCopyRegions:
      if x < int(r.x) + int(r.w) and int(r.x) < x + w and y < int(r.y) + int(r.h) and int(r.y) < y + h:
        barrier(x0.img, LayoutDst, LayoutDst)          # (those first, then this one over them)
        joins = false
        break
  if not joins:
    sendCopies()
    gCopyTex = t
    gCopyBuf = buf
  gCopyRegions.add VkBufferImageCopy(bufferOffset: uint64(off), aspectMask: 1, layerCount: 1, x: int32(x), y: int32(y),
                                     w: uint32(w), h: uint32(h), d: 1)

# ---- the stand-in a draw samples with none -------------------------------------------------------------

proc standIn(): int =
  ## (0.99.3: the texture a sampler is given with none bound, or with the image being drawn into
  ## bound -- a loop GL leaves undefined and Vulkan forbids: 1 x 1, made once, readable)
  if gStandIn == 0:
    gTexes.add GTex(used: true)
    gStandIn = gTexes.len
  if gTexes[gStandIn - 1].img == 0 and not makeImage(gTexes[gStandIn - 1], 1, 1, FmtRgba8, VkComponents()):
    return gOwn
  if gTexes[gStandIn - 1].layout != LayoutRead: toLayout(gStandIn, LayoutRead)
  gStandIn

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
    if vk.shared:
      # (0.99.29: front-buffer ink's -- what the surface lets a shared image be used for)
      gf.surfaceCaps2 = cast[typeof(gf.surfaceCaps2)](vk.f.getInstanceProc(vk.inst,
                          "vkGetPhysicalDeviceSurfaceCapabilities2KHR"))
      if gf.surfaceCaps2 == nil: vk.shared = false
    if vk.timing:
      # (0.99.26: asked for where the device has them; none: not timed)
      gf.pastTiming = cast[typeof(gf.pastTiming)](vk.f.getDeviceProc(vk.dev, "vkGetPastPresentationTimingGOOGLE"))
      gf.refreshCycle = cast[typeof(gf.refreshCycle)](vk.f.getDeviceProc(vk.dev, "vkGetRefreshCycleDurationGOOGLE"))
      if gf.pastTiming == nil: vk.timing = false
  true

var gOwnFresh = false   ## (0.99.11: the frame's image made new for this frame: nothing of the last in it)

proc dropOwnImage() =
  ## (0.99.11: the frame's own image let go of -- the app at rest, or in the background -- where a
  ## window's swapchain holds what is shown: made again with the next frame, drawn whole then)
  if gOwn <= 0 or not gWindowed or gSwap == 0 or gTexes[gOwn - 1].img == 0: return
  endPass()
  dropTex(gTexes[gOwn - 1])

proc ownImage(w, h: int): bool =
  ## (the image the frame is drawn into, `w` x `h`: kept from frame to frame)
  if gOwn == 0:
    gTexes.add GTex(used: true)
    gOwn = gTexes.len
  # (0.99.25, for tests: off the screen, drawn turned as a window's image turned is -- RETRO_VULKAN_TURN
  # 1, 2, 3: a quarter, a half, three quarters)
  let turn = if gWindowed: 0 else: max(0, "0123".find((getEnv("RETRO_VULKAN_TURN") & "0")[0]))
  if texSize(gTexes[gOwn - 1]) == (w, h) and gTexes[gOwn - 1].turn == turn: return true
  gOwnFresh = true
  if not ensureCmd(): return false
  let (iw, ih) = if turn == 1 or turn == 3: (h, w) else: (w, h)
  if not makeImage(gTexes[gOwn - 1], iw, ih, FmtRgba8, VkComponents()): return glFail("no image for the frame")
  gTexes[gOwn - 1].bpp = 4
  # (0.99.12, for tests: drawn upright as a window's image is drawn straight -- its numbers turned
  # the same way, the passes told the same -- off the screen)
  gTexes[gOwn - 1].upright = getEnv("RETRO_VULKAN_UPRIGHT") == "1" or turn > 0
  gTexes[gOwn - 1].turn = turn
  gW = w
  gH = h
  # (cleared at first: the renderer may draw only what changed)
  endPass()
  toLayout(gOwn, LayoutColor)
  var info = VkRenderPassBeginInfo(sType: 43, renderPass: gPass, framebuffer: gTexes[gOwn - 1].fb,
                                   renderArea: VkRect2(w: uint32(iw), h: uint32(ih)))
  sendCopies()
  gf.cmdBeginRenderPass(gSlots[gSlot].cmd, addr info, 0)
  gInPass = true
  gPassTex = gOwn
  var a = VkClearAttachment(aspectMask: 1)
  var cr = VkClearRect(rect: VkRect2(w: uint32(iw), h: uint32(ih)), layerCount: 1)
  gf.cmdClearAttachments(gSlots[gSlot].cmd, 1, addr a, 1, addr cr)
  true

proc dropSwapViews() =
  ## (0.99.12: the window's images' views and framebuffers let go of -- the device idle -- before
  ## their swapchain goes)
  for t in gSwapTex:
    if gTexes[t - 1].fb != 0: gf.destroyFramebuffer(vk.dev, gTexes[t - 1].fb, nil)
    if gTexes[t - 1].view != 0: gf.destroyImageView(vk.dev, gTexes[t - 1].view, nil)
    gTexes[t - 1] = GTex()

proc settleAcquire() =
  ## (0.99.12: a window's image held, its semaphore not waited for yet: waited for now -- before the
  ## swapchain goes, or the device stops)
  if gAcqWait != 0 and ensureCmd(): discard flushWait()

var
  gInk = false          ## (0.99.29: front-buffer ink asked for -- `vulkanFrontBuffer`)
  gShared = false       ## (... the window's swapchain is one image the screen shows as it is drawn)
  gSharedHeld = false   ## (... and that image acquired: once, it stays the app's)

proc letWindowGo() =
  ## (0.99.50) The window's swapchain and surface destroyed -- the device idle --: another may draw in
  ## it then. Android's window has one producer at a time: while Vulkan held it, the processor's frames
  ## and OpenGL's were refused ("already connected"), a black window (Naqra's 3).
  gHeld = -1
  gSharedHeld = false
  dropSwapViews()
  if vk.dev != nil and gSwap != 0: gf.destroySwapchain(vk.dev, gSwap, nil)
  if vk.inst != nil and gSurface != 0: gf.destroySurface(vk.inst, gSurface, nil)
  gSwap = 0
  gSurface = 0
  gSwapStale = true

proc surfaceModes(s: VkObj): seq[int32] =
  let f = cast[proc (pd: VkHandle; s: VkObj; n: ptr uint32; m: ptr int32): VkResult {.vkcall.}](
    vk.f.getInstanceProc(vk.inst, "vkGetPhysicalDeviceSurfacePresentModesKHR"))
  if f == nil: return
  var n = 0'u32
  discard f(vk.phys, s, addr n, nil)
  result = newSeq[int32](n)
  if n > 0: discard f(vk.phys, s, addr n, addr result[0])

proc sharedInkOk(): bool =
  ## (0.99.29: the window's surface can be one image shown as it is drawn -- a shared presentable
  ## image refreshed when asked -- copied into)
  if not vk.shared or gf.surfaceCaps2 == nil or gSurface == 0: return false
  var sc = VkSharedCaps(sType: 1000111000)
  var c2 = VkSurfaceCaps2(sType: 1000119001, pNext: addr sc)
  var si = VkSurfaceInfo2(sType: 1000119000, surface: gSurface)
  if gf.surfaceCaps2(vk.phys, addr si, addr c2) != 0: return false
  (sc.usage and UsageTDst) != 0 and PresentSharedDemand in surfaceModes(gSurface)

proc makeGlSwapchainImpl(): bool =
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
  # (0.99.12: drawn straight into, where its images can be -- drawn into, read back, blitted from
  # and into --, R, G, B, A first: the kit's passes and pipelines as they are; B, G, R, A: their own;
  # RETRO_VULKAN_DIRECT=0 leaves it as before, the frame's own image put on it)
  var usage = UsageTDst
  gDirect = false
  if getEnv("RETRO_VULKAN_DIRECT") != "0" and vk.api >= ((1'u32 shl 22) or (1'u32 shl 12)) and
     (caps.supportedUsageFlags and (UsageColor or UsageTSrc)) == (UsageColor or UsageTSrc):
    # (Vulkan 1.1: a viewport turned over -- the frame upright, the renderer's numbers as they are)
    var best = -1
    for i, f in fmts:
      if f.format == FmtBgra8 or f.format == FmtRgba8:
        var fp: VkFormatProperties
        gf.getFormatProperties(vk.phys, f.format, addr fp)
        # (COLOR_ATTACHMENT, BLIT_SRC, BLIT_DST)
        if (fp.optimalTiling and 0xC80'u32) == 0xC80'u32 and (best < 0 or f.format == FmtRgba8): best = i
    if best >= 0:
      pick = best
      usage = UsageTDst or UsageTSrc or UsageColor
      gDirect = true
  # (0.99.29: front-buffer ink -- `vulkanFrontBuffer` --: one image the screen shows as it is drawn,
  # the frame drawn in its own image and copied into it, a refresh asked for with each)
  let ink = gInk and sharedInkOk()
  if ink:
    gDirect = false
    usage = UsageTDst
  let mode = if ink: PresentSharedDemand else: presentModeFor(gSurface)
  if ink: setReportFact("Vulkan's present mode", "SHARED_DEMAND_REFRESH, one image shown as it is drawn (front-buffer ink)")
  let w = if caps.currentW == 0xFFFFFFFF'u32: uint32(max(1, gW)) else: caps.currentW
  let h = if caps.currentH == 0xFFFFFFFF'u32: uint32(max(1, gH)) else: caps.currentH
  # (0.99.25: the window turned from the screen's own way -- a phone on its side --: its images made
  # as the screen lies and drawn turned, Android's pre-rotation, so the system turns no frame (on a
  # Pixel 4 its compositor's turns took 1 to 3 ms of the GPU a frame); drawn straight only.
  # RETRO_VULKAN_PREROTATE=0: the images upright, the system turns them as before)
  var turn = 0
  if gDirect and getEnv("RETRO_VULKAN_PREROTATE") != "0" and
     (caps.supportedTransforms and caps.currentTransform) != 0:
    turn = case caps.currentTransform
           of 2'u32: 1
           of 4'u32: 2
           of 8'u32: 3
           else: 0
  if turn != gTurn or turn > 0:
    setReportFact("Vulkan's window", ["as the screen lies", "turned a quarter", "turned a half",
                  "turned three quarters"][turn] & (if turn > 0: ", drawn so (pre-rotation)" else: ""))
  gTurn = turn
  let (iw, ih) = if turn == 1 or turn == 3: (h, w) else: (w, h)
  var count = max(2'u32, caps.minImageCount)
  if caps.maxImageCount > 0: count = min(count, caps.maxImageCount)
  if ink: count = 1
  let clear = gSeeThrough
  let alpha = compositeFor(caps.supportedCompositeAlpha, clear)
  settleAcquire()
  discard gf.deviceWaitIdle(vk.dev)
  gHeld = -1
  dropSwapViews()
  let old = gSwap
  # (0.99.12: drawn straight, every pixel kept -- `clipped` off --: what an image holds is the frame
  # it was shown with, all of it, and only what changed since is drawn into it)
  var info = VkSwapchainCreateInfo(sType: 1000001000, surface: gSurface, minImageCount: count,
    imageFormat: fmts[pick].format, imageColorSpace: fmts[pick].colorSpace, imageW: iw, imageH: ih,
    imageArrayLayers: 1, imageUsage: usage,
    preTransform: (if turn > 0: caps.currentTransform else: upright(caps)), compositeAlpha: alpha,
    presentMode: mode, clipped: (if gDirect: 0'u32 else: 1'u32), oldSwapchain: old)
  if gf.createSwapchain(vk.dev, addr info, nil, addr gSwap) != 0:
    gSwap = old
    return glFail("vkCreateSwapchainKHR failed")
  gSwapMadeFor = (caps.currentW, caps.currentH, caps.currentTransform)
  if old != 0: gf.destroySwapchain(vk.dev, old, nil)
  gShared = ink
  gSharedHeld = false
  var k = 0'u32
  discard gf.swapchainImages(vk.dev, gSwap, addr k, nil)
  gSwapImgs.setLen(k)
  if k > 0: discard gf.swapchainImages(vk.dev, gSwap, addr k, addr gSwapImgs[0])
  # (0.99.49, Ramsa TV's 2: a queue can hold all but the one shown and the one drawn)
  setReportFact("Vulkan's window images", $count & " asked for, the least the window allows; the system made " & $k &
                (if ink: "" else: ": at most " & $max(0, int(k) - 2) & " wait behind the one shown"))
  # (0.99.12: the images as the kit's textures -- drawn into straight, a view and a framebuffer each;
  # else only their layouts kept)
  let fmt = fmts[pick].format
  if gDirect and fmt == FmtBgra8 and gPassesB[0] == 0:
    for c in 0 .. 1:
      var att = VkAttachmentDescription(format: FmtBgra8, samples: 1, loadOp: int32(c), storeOp: 0, stencilLoadOp: 2,
                                        stencilStoreOp: 1, initialLayout: LayoutColor, finalLayout: LayoutColor)
      var aref = VkAttachmentReference(attachment: 0, layout: LayoutColor)
      var sub = VkSubpassDescription(pipelineBindPoint: 0, colorAttachmentCount: 1, pColorAttachments: addr aref)
      var rinfo = VkRenderPassCreateInfo(sType: 38, attachmentCount: 1, pAttachments: addr att, subpassCount: 1,
                                         pSubpasses: addr sub)
      if gf.createRenderPass(vk.dev, addr rinfo, nil, addr gPassesB[c]) != 0: return glFail("vkCreateRenderPass failed")
  var at = 0
  var made: seq[int]
  for i in 0 ..< int(k):
    while at < gSwapTex.len and gTexes[gSwapTex[at] - 1].used: inc at
    var slot = if at < gSwapTex.len: gSwapTex[at] else: 0
    if slot == 0:
      gTexes.add GTex()
      slot = gTexes.len
    inc at
    made.add slot
    template x: untyped = gTexes[slot - 1]
    x = GTex(used: true, swap: true, upright: true, img: gSwapImgs[i], w: int(iw), h: int(ih), bpp: 4, format: fmt,
             layout: LayoutUndef, attach: gDirect, turn: turn)
    if gDirect:
      var vinfo = VkImageViewCreateInfo(sType: 15, image: x.img, viewType: 1, format: fmt,
                                        subresourceRange: VkSubRange(aspectMask: 1, levelCount: 1, layerCount: 1))
      if gf.createImageView(vk.dev, addr vinfo, nil, addr x.view) != 0: return glFail("no view of the window's image")
      var view = x.view
      var finfo = VkFramebufferCreateInfo(sType: 37, renderPass: (if fmt == FmtBgra8: gPassesB[0] else: gPass),
                                          attachmentCount: 1, pAttachments: addr view, width: iw, height: ih, layers: 1)
      if gf.createFramebuffer(vk.dev, addr finfo, nil, addr x.fb) != 0: return glFail("no framebuffer of the window's image")
  for t in gSwapTex:
    if t notin made: gTexes[t - 1] = GTex()   # (free for a texture of the kit's)
  gSwapTex = made
  gSwapAt = newSeq[int](k)
  # (kept from one swapchain to the next: the device is idle here, none of them is held)
  while gSwapDrawn.len < int(k):
    var sinfo = VkSemaphoreCreateInfo(sType: 9)
    var sem: VkObj
    if gf.createSemaphore(vk.dev, addr sinfo, nil, addr sem) != 0: return glFail("no semaphores")
    gSwapDrawn.add sem
  gSwapFmt = fmts[pick].format
  gSwapStale = false
  gSwapClear = clear
  if gDirect:
    gW = int(w)
    gH = int(h)
    dropOwnImage()                       # (0.99.12: made again only for a frame not drawn straight)
    return true
  ownImage(int(w), int(h))


proc makeGlSwapchain(why = ""): bool =
  # (0.99.16: a span of the frame that made it -- the first, a resize -- for the report: Ramsa TV's
  # first frame waited 250-350 ms in "present" on a Maleoon; 0.99.36: why, in its name)
  let name = if why.len > 0: "screen: the window's images made (" & why & ")"
             else: "screen: the window's images made"
  let t0 = profBegin(name)
  result = makeGlSwapchainImpl()
  profEnd(name, t0)

proc swapStillFits(): bool =
  ## (0.99.36) The system said the swapchain is suboptimal: true when the surface is still as it was
  ## made for -- its size, its way round --, the swapchain kept (Vulkan allows it: a suboptimal one
  ## still shows). Ramsa TV's Maleoon said so as its screen went from 60 to 120 Hz at rest, and the
  ## window's images were made again each time, 18 to 22 ms.
  var caps: VkSurfaceCaps
  if gf.surfaceCaps(vk.phys, gSurface, addr caps) != 0: return false
  (caps.currentW, caps.currentH, caps.currentTransform) == gSwapMadeFor

proc readGlass() =
  ## (0.99.26) The frames' times on the glass the system has for us now -- each told once --, kept
  ## for `vkGlassNs`; the screen's refresh once.
  if gf.pastTiming == nil or gSwap == 0: return
  var past: array[16, VkPastTiming]
  var n = uint32(past.len)
  if gf.pastTiming(vk.dev, gSwap, addr n, addr past[0]) < 0: return
  for i in 0 ..< int(min(n, uint32(past.len))):
    # (the 32-bit number back to ours: the latest one with those low bits)
    let low = int64(past[i].presentID)
    var id = (gPresentNo and not 0xFFFF_FFFF'i64) or low
    if id > gPresentNo: id -= 0x1_0000_0000'i64
    # (a driver may say "not known" with a number past int64's -- a Maleoon 920 does, and the
    # conversion raised RangeDefect in the middle of a frame: -1 never, no margin)
    let shownAt = if past[i].actualPresentTime > uint64(high(int64)): -1'i64 else: int64(past[i].actualPresentTime)
    let margin = if past[i].presentMargin > uint64(high(int64)): 0'i64 else: int64(past[i].presentMargin)
    gGlass[gGlassN mod gGlass.len] = (id, shownAt, margin)
    inc gGlassN
  if gRefreshNs == 0 and gf.refreshCycle != nil:
    var d = 0'u64
    if gf.refreshCycle(vk.dev, gSwap, addr d) == 0 and d > 0 and d < 1_000_000_000'u64:
      gRefreshNs = int64(d)
      # (0.99.34: the driver's own number -- an Adreno 610 said 30 Hz of a 60 Hz screen --: said
      # beside the system's when the two differ; the frames are paced by the screen, not by it)
      let vkHz = 1e9 / float(d)
      let sysHz = if systemRefreshHz != nil: systemRefreshHz() else: 0
      setReportFact("the screen's refresh (Vulkan's display timing)",
                    formatFloat(vkHz, ffDecimal, 1) & " Hz" &
                    (if sysHz > 0 and abs(float(sysHz) - vkHz) > 0.1 * float(sysHz):
                       " -- the driver's own number; the system says " & $sysHz & " Hz"
                     else: ""))

proc vkPresentId(): int64 {.nimcall.} =
  ## (0.99.26: `gpuPresentId`'s) The last frame shown's number; 0 where it is not timed.
  if vk.timing and gWindowed and gSwap != 0: gPresentNo else: 0

proc vkGlassNs(id: int64): int64 {.nimcall.} =
  ## (0.99.26: `gpuGlassNs`'s) When frame `id` was on the glass: ns, -2 not yet, -1 never.
  if not vk.timing or id <= 0: return -1
  readGlass()
  for i in 0 ..< min(gGlassN, gGlass.len):
    if gGlass[i].id == id: return (if gGlass[i].ns > 0: gGlass[i].ns else: -1)
  if gPresentNo - id > 48: -1 else: -2

proc vkGlassMargin*(id: int64): int64 =
  ## (0.99.26) How early frame `id` was given to the system for the refresh it was shown at, ns
  ## (VK_GOOGLE_display_timing's presentMargin); -1 not known.
  for i in 0 ..< min(gGlassN, gGlass.len):
    if gGlass[i].id == id: return gGlass[i].margin
  -1

proc vgAcquire(): bool =
  ## (0.99.12) The window's next image, held for the frame -- drawn straight into it, or the frame's
  ## own image put on it --: its semaphore waited for by the next commands sent.
  if gHeld >= 0: return true
  if gSwap == 0 or not ensureCmd(): return false
  if gShared and gSharedHeld:
    # (0.99.29: front-buffer ink's one image, acquired once: the app's from then on)
    gHeld = 0
    gHeldStale = false
    gAcqWait = 0
    return true
  var index = 0'u32
  let t0 = profBegin("screen: the window's image")
  let w0 = getMonoTime()
  let r = gf.acquire(vk.dev, gSwap, 1_000_000_000'u64, gSlots[gSlot].acquired, 0, addr index)
  gpuScreenWait += float((getMonoTime() - w0).inMicroseconds) / 1000
  profEnd("screen: the window's image", t0)
  if r == ErrorOutOfDate or (r != 0 and r != Suboptimal):
    if r == ErrorOutOfDate: gSwapStale = true
    return false
  gHeld = int(index)
  gHeldStale = r == Suboptimal
  gAcqWait = gSlots[gSlot].acquired
  if gShared: gSharedHeld = true
  true

proc vgStart(kind: string; a, b: pointer; w, h: int): bool =
  ## (the device, the render pass, the slots; the window's swapchain, or `w` x `h` off the screen)
  # (0.99.25: the first frame's parts named -- Ramsa TV's first frame on a Maleoon had 147 ms of
  # its 184 in "present" in none of them)
  let tDev = profBegin("screen: Vulkan's device")
  let ready = vulkanReady()
  profEnd("screen: Vulkan's device", tDev)
  if not ready: return glFail("no Vulkan: " & vulkanError())
  if gpuSeeThroughFirst: gSeeThrough = true        # (0.99.51: its first images so, not made twice)
  if not vk.graphics: return glFail("the device does not draw (no graphics queue)")
  gWindowed = kind.len > 0
  if gWindowed and not vk.swapchainOk: return glFail("the device shows no windows")
  if not loadGlFns(): return false
  var props: VkDeviceFacts
  vk.f.getPhysicalDeviceProperties(vk.phys, addr props)
  gMaxTex = int(clamp(props.limits.maxImageDimension2D, 1024'u32, 16384'u32))
  gUboAlign = int(clamp(props.limits.minUniformBufferOffsetAlignment, 16'u64, 65536'u64))
  if not gSlotsMade:
    # (made once, 0.99.3: a start after a stop -- the CPU drew a while -- keeps them, its slots
    # idle; made again they were a render pass, pools, fences and rings more each time)
    var att = VkAttachmentDescription(format: FmtRgba8, samples: 1, loadOp: 0, storeOp: 0, stencilLoadOp: 2,
                                      stencilStoreOp: 1, initialLayout: LayoutColor, finalLayout: LayoutColor)
    var aref = VkAttachmentReference(attachment: 0, layout: LayoutColor)
    var sub = VkSubpassDescription(pipelineBindPoint: 0, colorAttachmentCount: 1, pColorAttachments: addr aref)
    var rinfo = VkRenderPassCreateInfo(sType: 38, attachmentCount: 1, pAttachments: addr att, subpassCount: 1,
                                       pSubpasses: addr sub)
    # (0.99.35: made already where the early thread made the pipelines -- `vdEarly`)
    if gPass == 0 and gf.createRenderPass(vk.dev, addr rinfo, nil, addr gPass) != 0:
      return glFail("vkCreateRenderPass failed")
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
      if gf.createSemaphore(vk.dev, addr sinfo, nil, addr s.acquired) != 0: return glFail("no semaphores")
      s.ring = ringBuf(RingBytes)
      if s.ring.buf == 0: return glFail("no ring buffer")
    gSlotsMade = true
  if gWindowed:
    let tSurf = profBegin("screen: the window's surface made")
    let (s, why) = makeSurface(kind, a, b)
    profEnd("screen: the window's surface made", tSurf)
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

var
  gLoseAt = 0                            ## (0.99.29, for tests: `vulkanLoseDeviceAt`)
  gLosses = 0                            ## (0.99.29: the devices lost, made again)

proc vulkanLoseDeviceAt*(shown: int) =
  ## (0.99.29, for tests) Vulkan's device taken as lost -- as VK_ERROR_DEVICE_LOST, a GPU reset --
  ## as the frame numbered `shown` (frames shown since the start) is shown; once. 0: never.
  gLoseAt = shown

proc vgSwap(damage: openArray[Rect] = []): bool =
  ## (the frame drawn: turned the right way up into the swapchain's next image and shown -- 0.99.24:
  ## `damage`, what changed since the frame before, told with it where the device can)
  if gLost or not gStarted: return false
  if gLoseAt > 0 and gShown + 1 >= gLoseAt:
    gLoseAt = 0
    gLost = true
    return false
  if not ensureCmd(): return false
  endPass()
  if not gWindowed or gSwap == 0:
    result = submit(0, 0, 0)
    inc gShown
    if gFrame == gOwn: gOwnAt = gShown
    gSlot = (gSlot + 1) mod gSlots.len
    if gWindowed and gSwapStale: discard makeGlSwapchain()
    return
  template s: untyped = gSlots[gSlot]
  if not vgAcquire():
    discard submit(0, 0, 0)
    gSlot = (gSlot + 1) mod gSlots.len
    gSwapStale = true
    discard makeGlSwapchain("no image given: out of date")
    return true
  var index = uint32(gHeld)
  let t = gSwapTex[gHeld]
  let stale = gHeldStale
  if gFrame != t:
    # (the frame drawn into its own image: put on the window's turned the right way up -- 0.99.12:
    # one drawn upright, for tests, as it lies)
    toLayout(gOwn, LayoutSrc)
    barsAsk(gSlots[gSlot])
    if gShared:
      # (0.99.29: front-buffer ink's image -- the screen reads it as it is written -- made shared
      # once, kept so; each copy into it after the one before)
      if gTexes[t - 1].layout == LayoutShared: barrier(gTexes[t - 1].img, LayoutShared, LayoutShared)
      else: toLayout(t, LayoutShared)
    else:
      gTexes[t - 1].layout = LayoutUndef     # (all of it written again: nothing of it kept)
      toLayout(t, LayoutDst)
    # (no more than both hold: the window's image may be of the size before)
    let ow = int32(min(gTexes[gOwn - 1].w, gTexes[t - 1].w))
    let oh = int32(min(gTexes[gOwn - 1].h, gTexes[t - 1].h))
    let up = gTexes[gOwn - 1].upright
    let top = if up: 0'i32 else: int32(gTexes[gOwn - 1].h) - oh
    var blit = VkImageBlit(srcSub: VkImageSubLayers(aspectMask: 1, layerCount: 1),
                           srcOffsets: [VkOffset3(y: top), VkOffset3(x: ow, y: top + oh, z: 1)],
                           dstSub: VkImageSubLayers(aspectMask: 1, layerCount: 1),
                           dstOffsets: [VkOffset3(y: (if up: 0'i32 else: oh)), VkOffset3(x: ow, y: (if up: oh else: 0'i32), z: 1)])
    sendCopies()
    gf.cmdBlitImage(s.cmd, gTexes[gOwn - 1].img, LayoutSrc, gTexes[t - 1].img,
                    (if gShared: LayoutShared else: LayoutDst), 1, addr blit, 0)
  else:
    barsAsk(gSlots[gSlot])                 # (0.99.12: drawn straight into it)
  if not gShared: toLayout(t, LayoutPresent)
  var drawn = gSwapDrawn[int(index)]
  # (the image waited for by the copy alone when the frame was drawn in its own -- its drawing goes
  # on meanwhile --, by all of it when drawn straight into it)
  let w = gAcqWait
  gAcqWait = 0
  if not submit(w, drawn, (if gFrame != t: 0x1000'u32 else: 0x10000'u32)): return false
  gHeld = -1
  inc gShown
  gSwapAt[int(index)] = gShown
  if gFrame == gOwn: gOwnAt = gShown
  var sc = gSwap
  var pinfo = VkPresentInfo(sType: 1000001001, waitSemaphoreCount: 1, pWaitSemaphores: addr drawn,
                            swapchainCount: 1, pSwapchains: addr sc, pImageIndices: addr index)
  # (0.99.24: what changed, where the image showed the frame before -- the system composes that
  # alone; an image that is new, or showed an older frame, all of it, as before)
  var rects: array[64, VkRectLayer]
  var region: VkPresentRegion
  var regions: VkPresentRegions
  if vk.incremental and damage.len in 1 .. rects.len and not stale and not gShared:
    var n = 0
    for d in damage:
      let x0 = max(0, d.x)
      let y0 = max(0, d.y)
      let x1 = min(gW, d.x + d.w)
      let y1 = min(gH, d.y + d.h)
      if x1 > x0 and y1 > y0:
        # (0.99.25: in the image's numbers -- where it is turned, as it lies)
        let q = imageRect(gTexes[t - 1], rect(x0, y0, x1 - x0, y1 - y0))
        rects[n] = VkRectLayer(x: int32(q.x), y: int32(q.y), w: uint32(q.w), h: uint32(q.h))
        inc n
    if n > 0:
      region = VkPresentRegion(rectangleCount: uint32(n), pRectangles: addr rects[0])
      regions = VkPresentRegions(sType: 1000084000, swapchainCount: 1, pRegions: addr region)
      pinfo.pNext = addr regions
  # (0.99.26: the frame numbered, so the system tells when it was on the glass)
  var ptime: VkPresentTime
  var ptimes: VkPresentTimesInfo
  if vk.timing and not gShared:
    inc gPresentNo
    ptime = VkPresentTime(presentID: uint32(gPresentNo and 0xFFFF_FFFF))
    ptimes = VkPresentTimesInfo(sType: 1000092000, pNext: pinfo.pNext, swapchainCount: 1, pTimes: addr ptime)
    pinfo.pNext = addr ptimes
  var pr: VkResult
  let t0 = profBegin("screen: shown")
  withLock vkLock:
    pr = gf.present(vk.queue, addr pinfo)
  profEnd("screen: shown", t0)
  if vk.timing: readGlass()
  gSlot = (gSlot + 1) mod gSlots.len
  if pr == ErrorOutOfDate or gSwapClear != gSeeThrough or ((pr == Suboptimal or stale) and not swapStillFits()):
    # (0.99.10: also the window made see-through, or whole again: composited so from the next)
    gSwapStale = true
    discard makeGlSwapchain(if pr == ErrorOutOfDate: "out of date"
                            elif gSwapClear != gSeeThrough: "see-through, or whole again"
                            else: "suboptimal, the window changed")
  elif pr == Suboptimal or stale:
    inc gSuboptimalKept
    if profOn: profCount("screen: suboptimal, the swapchain kept (the window as it was)", 1)
  true

proc vulkanFrontBuffer*(on: bool): bool =
  ## (0.99.29) The window's frames drawn on the one image the screen shows (`on`) -- a pen's stroke on
  ## the glass a refresh or two sooner, what changes seen as it is drawn (a big change may tear) --,
  ## or as before; from the next frame shown (VK_KHR_shared_presentable_image). Only where the app
  ## started with RETRO_FRONT_BUFFER=1 and the device and the window's surface can: true then.
  if not gStarted or not gWindowed or not sharedInkOk(): return false
  if gInk != on or gShared != on:
    gInk = on
    gSwapStale = true
  true

proc vgWindowOk(): bool =
  ## (the window still there -- a phone's goes while the app is in the background, and comes back
  ## another: the surface and the swapchain made again on it)
  if not gWindowed or windowRelays.nativeWindow == nil: return not gLost
  let (kind, a, b) = windowRelays.nativeWindow()
  if kind.len == 0 or a == nil: return false
  if a == gWinA and b == gWinB: return not gLost
  settleAcquire()
  discard flushWait()
  discard gf.deviceWaitIdle(vk.dev)
  letWindowGo()
  let (s, why) = makeSurface(kind, a, b)
  if s == 0:
    discard glFail(why)
    return false
  gSurface = s
  gWinKind = kind
  gWinA = a
  gWinB = b
  gSwapStale = true
  discard makeGlSwapchain("a new window")
  not gLost

proc vulkanHoldsWindow*(): bool = gSurface != 0
  ## (0.99.50) The window is Vulkan's: nothing else can draw in it on Android (for tests).

proc vgStop() =
  if not gStarted:
    # (a start that went wrong half way may hold the window already)
    if gSurface != 0:
      if gf.deviceWaitIdle != nil: discard gf.deviceWaitIdle(vk.dev)
      letWindowGo()
    return
  settleAcquire()
  discard gf.deviceWaitIdle(vk.dev)
  # (0.99.3: all sent is done -- a slot left marked busy waited, after a start, for a fence no
  # longer signalled: five seconds each time, then what it used let go of as if done)
  for s in gSlots.mitems: s.busy = false
  gDone = gSent
  gStarted = false
  letWindowGo()

proc vulkanTurn*(): int = gTurn
  ## (0.99.25) How the window's images are turned -- Android's pre-rotation: the screen held other
  ## than its own way, the frames drawn turned on them so the system need not turn each --: 0 not,
  ## 1 a quarter, 2 a half, 3 three quarters (`RETRO_VULKAN_PREROTATE=0`: never).

proc vulkanSuboptimalKept*(): int = gSuboptimalKept
  ## (0.99.37) How many times the system said the swapchain was suboptimal with the window as it
  ## was -- its size and its way round the same --, and the swapchain was kept, not made again (a
  ## Maleoon said it as its screen went from 60 to 120 Hz).

proc vulkanIncremental*(): bool = vk.incremental
  ## (0.99.25) Vulkan tells the system what changed with each frame it shows
  ## (VK_KHR_incremental_present: the device has it and `setVulkanIncremental` left it on; 0.99.59: not on Android).

proc vulkanRendererOn*(): bool = gStarted and not gLost
  ## (0.99.2) Frames are drawn by Vulkan.

