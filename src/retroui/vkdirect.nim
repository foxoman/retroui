# (0.99.5) The GPU renderer's Vulkan backend: included by vulkan.nim, after vkframes.
#
# `GpuBackend` written straight against Vulkan: the kit's shaders as SPIR-V made ahead
# (`gpushaders`, from src/retroui/shaders), a pipeline for each of the few ways it draws -- its
# program, its blending, the channels it writes: all known ahead, kept in a pipeline cache on disk
# --, the numbers each takes as push constants, its textures and samplers in a set of each draw's.
# The frame is drawn into an image of its own kept from frame to frame (only what changed is drawn
# again), its rows as OpenGL keeps them, and put on the window's swapchain turned the right way up
# as it is shown -- the images, the ring of what is sent, the slots in flight, the swapchain: the
# kit's Vulkan plumbing, `vkframes`. A render pass loads what the image holds only when it
# is drawn in part (a tile GPU, a phone's, reads nothing back for a frame drawn whole), and a copy
# is never recorded inside one.
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

type
  VkImageCopy = object
    srcSub: VkImageSubLayers
    srcOffset: VkOffset3
    dstSub: VkImageSubLayers
    dstOffset: VkOffset3
    extent: VkExtent3
  VkPipelineCacheCreateInfo = object
    sType: int32
    pNext: pointer
    flags: VkFlags
    initialDataSize: csize_t
    pInitialData: pointer
  VdFns = object
    cmdCopyImage: proc (c: VkHandle; src: VkObj; srcLayout: int32; dst: VkObj; dstLayout: int32; n: uint32;
                        r: ptr VkImageCopy) {.vkcall.}
    createPipelineCache: proc (dev: VkHandle; info: ptr VkPipelineCacheCreateInfo; alloc: pointer;
                               c: ptr VkObj): VkResult {.vkcall.}
    getPipelineCacheData: proc (dev: VkHandle; c: VkObj; size: ptr csize_t; data: pointer): VkResult {.vkcall.}
  VdProg = enum
    vpMain, vpBlit, vpDown, vpBox, vpGlass, vpCopy, vpCut, vpLens, vpMaterial,
    vpInst                             ## (0.99.23: the rectangles as records, drawn as instances)
  VdBlend = enum
    vbOver, vbOverSee, vbLcd, vbCopy, vbKeepOut, vbAdd

const
  VdQuads = 16384                      ## (rectangles a draw takes at most: 16-bit indices)
  VdPoolSets = 8192
  StPipelineCacheCreateInfo = 17'i32
  DescSampler = 0'i32
  DescSampledImage = 2'i32
  StageVertexFragment = 0x11'u32
  FmtRg32f = 103'i32
  FmtRgba8Unorm = 37'i32

var
  vd: VdFns
  vdMade = false
  vdSetLayout, vdLayout, vdCache, vdPassClear: VkObj
  vdMods: array[VdProg, tuple[v, f: VkObj]]
  vdEffectMods: Table[int, VkObj]      ## (0.99.34: an app's effects' fragment shaders by their number; 0 failed)
  vdPipes: Table[int, VkObj]
  vdWarmAt: int                   # (0.99.7: how far `vdWarm` has gone through `vdWarmList`)
  vdCacheDirty: bool              # (a pipeline made since the cache was kept on the disk)
  vdIndex: GpuBuf
  vdBack: GpuBuf                  # (0.99.37: the buffer a read back goes through, kept -- `vdBackBuf`)
  vdCorners: GpuBuf               # (0.99.23: the square's four corners, each record's instance of them)
  vdPools: array[2, VkObj]
  vdPoolEpoch: array[2, int]
  vdNearest, vdLinear: VkObj
  vdTarget = 0                         ## (what is drawn into: `gTexes` index + 1; `gOwn` the frame)
  vdTargetFrame = true
  vdClip: Rect
  vdSeeThrough = false
  vdCalls = 0
  vdOffW, vdOffH = 0                   ## (off the screen, for tests: `vulkanBackendOffscreen`)
  vdPixels = false                     ## (0.99.7: drawn off the screen, read into the driver's buffer)
  vdPixelsFresh = true                 ## (... its buffer holds nothing of ours yet: all of it read)
  vdApi = ""
  vdCachePath = ""
  vdWhy = ""

proc vdFail(why: string): bool =
  vdWhy = why
  false

let vdInfos: array[VdProg, ShaderInfo] = [mainFragInfo, blitFragInfo, downFragInfo, boxFragInfo, glassFragInfo,
                                         copyFragInfo, cutFragInfo, lensFragInfo, materialFragInfo,
                                         mainFragInfo]
  ## (each program's block, copied once: a `const` one given by a proc was copied -- its lists and
  ## names -- at each draw, 0.99.20)

template vdInfoOf(p: VdProg): untyped = vdInfos[p]

proc vdModule(words: openArray[uint32]): VkObj =
  var info = VkShaderModuleCreateInfo(sType: StShaderModuleCreateInfo, codeSize: csize_t(words.len * 4),
                                      pCode: unsafeAddr words[0])
  if vk.f.createShaderModule(vk.dev, addr info, nil, addr result) != 0: result = 0

var vdCacheHad: bool     # (0.99.16: the pipelines' cache read from the disk had something)
var vdCacheFact = ""      # (0.99.35: what the cache's reading says -- set in the report on the app's thread)
var vdEarlyPipes = 0      # (0.99.35: the pipelines the early thread made, both window formats')
var vdTurnPic = 0   # (0.99.25: the picture a turned window's part is copied into as it lies)

proc vdBytes(n: int): string =
  ## (a size for the report: under a KB in bytes -- SwiftShader's cache is a few hundred)
  if n < 1024: $n & " bytes" else: $(n div 1024) & " KB"

const VdCacheMost = 2 * 1024 * 1024
  ## (0.99.25: the pipeline cache's most -- kept from one kit's version to the next, a changed
  ## shader's old pipelines stay in it; past this, begun again. Ramsa TV's: 103 KB)

proc vdCacheLoad() =
  ## (the pipelines made before on this device by this kit, from the app's cache folder: none made
  ## again as the first frames are drawn; the driver checks what it reads is its own)
  var props: VkDeviceFacts
  vk.f.getPhysicalDeviceProperties(vk.phys, addr props)
  let (driver, vendor, device) = (props.driverVersion, props.vendorID, props.deviceID)
  var data = ""
  var dropped = 0
  if gpuCacheFolder.len > 0:
    # (0.99.25: named by the device and its driver, not the kit's version too -- every kit update was
    # a start with none cached, 241 ms of Ramsa TV's first frame of 430 on a Maleoon. The driver
    # checks the cache's header is its own; a shader changed since is not found in it and made)
    let stem = "vulkan-" & toHex(vendor, 4) & "-" & toHex(device, 4) & "-" & toHex(driver, 8)
    vdCachePath = gpuCacheFolder / (stem & ".pipelines")
    try:
      if fileExists(vdCachePath): data = readFile(vdCachePath)
      else:
        # (one named with a version by 0.99.24 or before: read once, written under the new name)
        for kind, f in walkDir(gpuCacheFolder):
          let name = extractFilename(f)
          if name.startsWith(stem & "-") and name.endsWith(".pipelines"): data = readFile(f)
    except CatchableError: data = ""
    if data.len > VdCacheMost:
      # (what versions of the kit left in it, past its room: begun again)
      dropped = data.len
      data = ""
  vdCacheHad = data.len > 0
  # (0.99.17: where it is and what was read, in the report -- Ramsa TV's tablet said "none cached"
  # on an app opened many times)
  # (0.99.35: kept, set in the report by the app's thread -- this may be the early thread)
  vdCacheFact = if vdCachePath.len == 0: "none: no folder for it (gpuCacheFolder not set when Vulkan started)"
                elif vdCacheHad: vdCachePath & ", " & vdBytes(data.len) & " read"
                elif dropped > 0: vdCachePath & ", " & vdBytes(dropped) & " there, past its room: begun again"
                else: vdCachePath & ", nothing there to read"
  var info = VkPipelineCacheCreateInfo(sType: StPipelineCacheCreateInfo, initialDataSize: csize_t(data.len),
                                       pInitialData: (if data.len > 0: addr data[0] else: nil))
  if vd.createPipelineCache(vk.dev, addr info, nil, addr vdCache) != 0:
    info.initialDataSize = 0
    info.pInitialData = nil
    if vd.createPipelineCache(vk.dev, addr info, nil, addr vdCache) != 0: vdCache = 0

proc vdCacheSave() =
  if vdCache == 0 or vdCachePath.len == 0:
    if vdCache != 0: setReportFact("Vulkan's pipeline cache written", "not: no folder for it")
    return
  var n: csize_t
  if vd.getPipelineCacheData(vk.dev, vdCache, addr n, nil) != 0 or n == 0: return
  var data = newString(int(n))
  if vd.getPipelineCacheData(vk.dev, vdCache, addr n, addr data[0]) != 0: return
  data.setLen(int(n))
  try:
    createDir(parentDir(vdCachePath))
    # (the kit's other versions' and other drivers' caches thrown away)
    for kind, f in walkDir(parentDir(vdCachePath)):
      if f != vdCachePath and extractFilename(f).startsWith("vulkan-") and f.endsWith(".pipelines"):
        try: removeFile(f) except CatchableError: discard
    writeFile(vdCachePath, data)
    setReportFact("Vulkan's pipeline cache written", vdCachePath & ", " & vdBytes(data.len))
  except CatchableError as e:
    setReportFact("Vulkan's pipeline cache written", "not: " & e.msg)

proc vdMake(): bool =
  ## (made once with the device: the functions of its own, the shaders, the set's and the
  ## pipelines' layouts, the samplers, the pools, the rectangles' indices, the clearing pass)
  if vdMade: return true
  template dev(field: untyped; name: string) =
    vd.field = cast[typeof(vd.field)](vk.f.getDeviceProc(vk.dev, name))
    if vd.field == nil: return vdFail(name & " missing")
  dev(cmdCopyImage, "vkCmdCopyImage")
  dev(createPipelineCache, "vkCreatePipelineCache")
  dev(getPipelineCacheData, "vkGetPipelineCacheData")
  for p in VdProg:
    let (v, f) = case p
      of vpMain: (vdModule(mainVertSpirv), vdModule(mainFragSpirv))
      of vpBlit: (vdModule(blitVertSpirv), vdModule(blitFragSpirv))
      of vpDown: (vdModule(fxVertSpirv), vdModule(downFragSpirv))
      of vpBox: (vdModule(fxVertSpirv), vdModule(boxFragSpirv))
      of vpGlass: (vdModule(fxVertSpirv), vdModule(glassFragSpirv))
      of vpCopy: (vdModule(fxVertSpirv), vdModule(copyFragSpirv))
      of vpCut: (vdModule(fxVertSpirv), vdModule(cutFragSpirv))
      of vpLens: (vdModule(fxVertSpirv), vdModule(lensFragSpirv))
      of vpMaterial: (vdModule(fxVertSpirv), vdModule(materialFragSpirv))
      of vpInst: (vdModule(instVertSpirv), vdModule(mainFragSpirv))
    if v == 0 or f == 0: return vdFail("a shader module not made")
    vdMods[p] = (v, f)
  # (every program's set: textures at 0..2, their samplers at 4..6)
  var binds: seq[VkDescriptorSetLayoutBinding]
  for i in 0'u32 .. 2'u32:
    binds.add VkDescriptorSetLayoutBinding(binding: i, descriptorType: DescSampledImage, descriptorCount: 1,
                                           stageFlags: 0x10)
    binds.add VkDescriptorSetLayoutBinding(binding: i + 4, descriptorType: DescSampler, descriptorCount: 1,
                                           stageFlags: 0x10)
  var sl = VkDescriptorSetLayoutCreateInfo(sType: StDescriptorSetLayoutCreateInfo, bindingCount: uint32(binds.len),
                                           pBindings: addr binds[0])
  if vk.f.createDescriptorSetLayout(vk.dev, addr sl, nil, addr vdSetLayout) != 0: return vdFail("no set layout")
  var pc = VkPushConstantRange(stageFlags: StageVertexFragment, offset: 0, size: 128)
  var pl = VkPipelineLayoutCreateInfo(sType: StPipelineLayoutCreateInfo, setLayoutCount: 1, pSetLayouts: addr vdSetLayout,
                                      pushConstantRangeCount: 1, pPushConstantRanges: addr pc)
  if vk.f.createPipelineLayout(vk.dev, addr pl, nil, addr vdLayout) != 0: return vdFail("no pipeline layout")
  for lin in [false, true]:
    let f = int32(ord(lin))
    var info = VkSamplerCreateInfo(sType: 31, magFilter: f, minFilter: f, addressModeU: 2, addressModeV: 2,
                                   addressModeW: 2, maxAnisotropy: 1, maxLod: 0.25)
    var s: VkObj
    if gf.createSampler(vk.dev, addr info, nil, addr s) != 0: return vdFail("no sampler")
    if lin: vdLinear = s else: vdNearest = s
  var sizes = [VkDescriptorPoolSize(typ: DescSampledImage, descriptorCount: 3 * VdPoolSets),
               VkDescriptorPoolSize(typ: DescSampler, descriptorCount: 3 * VdPoolSets)]
  for p in vdPools.mitems:
    var pinfo = VkDescriptorPoolCreateInfo(sType: StDescriptorPoolCreateInfo, maxSets: VdPoolSets, poolSizeCount: 2,
                                           pPoolSizes: addr sizes[0])
    if vk.f.createDescriptorPool(vk.dev, addr pinfo, nil, addr p) != 0: return vdFail("no descriptor pool")
  vdIndex = newBuf(VdQuads * 6 * 2, usage = UsageIndex)
  if vdIndex.buf == 0 or vdIndex.data == nil: return vdFail("no index buffer")
  vdCorners = newBuf(8 * sizeof(float32), usage = UsageVertex)
  if vdCorners.buf == 0 or vdCorners.data == nil: return vdFail("no corners' buffer")
  let cs = cast[ptr UncheckedArray[float32]](vdCorners.data)
  for i, c in [0'f32, 0, 1, 0, 1, 1, 0, 1]: cs[i] = c
  let idx = cast[ptr UncheckedArray[uint16]](vdIndex.data)
  for q in 0 ..< VdQuads:
    let b = uint16(q * 4)
    idx[q * 6] = b
    idx[q * 6 + 1] = b + 1
    idx[q * 6 + 2] = b + 2
    idx[q * 6 + 3] = b
    idx[q * 6 + 4] = b + 2
    idx[q * 6 + 5] = b + 3
  # (the pass that clears what it draws into, all of it: nothing loaded -- a frame drawn whole)
  var att = VkAttachmentDescription(format: FmtRgba8, samples: 1, loadOp: 1, storeOp: 0, stencilLoadOp: 2,
                                    stencilStoreOp: 1, initialLayout: LayoutColor, finalLayout: LayoutColor)
  var aref = VkAttachmentReference(attachment: 0, layout: LayoutColor)
  var sub = VkSubpassDescription(pipelineBindPoint: 0, colorAttachmentCount: 1, pColorAttachments: addr aref)
  var rinfo = VkRenderPassCreateInfo(sType: 38, attachmentCount: 1, pAttachments: addr att, subpassCount: 1,
                                     pSubpasses: addr sub)
  if gf.createRenderPass(vk.dev, addr rinfo, nil, addr vdPassClear) != 0: return vdFail("no clearing render pass")
  let tCache = profBegin("screen: Vulkan's pipeline cache read")   # (0.99.25: named)
  vdCacheLoad()
  profEnd("screen: Vulkan's pipeline cache read", tCache)
  vdMade = true
  true

proc vdKey(p: VdProg; b: VdBlend; rgba, bgra: bool; turn = 0): int =
  ord(p) * 64 + ord(b) * 2 + ord(rgba) + ord(bgra) * 4096 + turn * 8192

type
  VkSpecMapEntry = object
    constantID, offset: uint32
    size: csize_t
  VkSpecInfo = object
    mapEntryCount: uint32
    pMapEntries: ptr VkSpecMapEntry
    dataSize: csize_t
    pData: pointer

type VdPipeBuild = object
  ## (what a pipeline is made from, in one place -- its parts point at each other, so it stays where
  ## it was filled: 0.99.18, several made at once on the cores)
  stages: array[2, VkPipelineShaderStageCreateInfo]
  bindings: array[2, VkVertexBinding]
  attrs: array[7, VkVertexAttribute]
  vi: VkVertexInputState
  ia: VkInputAssemblyState
  vp: VkViewportState
  rs: VkRasterizationState
  ms: VkMultisampleState
  ba: VkBlendAttachment
  cb: VkColorBlendState
  dyn: array[3, int32]
  ds: VkDynamicState
  info: VkGraphicsPipelineCreateInfo
  key: int
  made: VkObj
  turn: int32                  ## (0.99.25: the shaders' TURN, constant 0 -- a window's image turned)
  specEntry: VkSpecMapEntry
  spec: VkSpecInfo
  fb: VkCreationFeedback                 ## (0.99.29: whether the cache had it -- `vk.feedback`)
  fbStages: array[2, VkCreationFeedback]
  fbInfo: VkCreationFeedbackInfo

var vdFromCache, vdCompiled: int         ## (0.99.29: the pipelines made, found in the cache or not)

var   # (0.99.37: a pass's pipelines made on a thread of their own -- `vdSoonStart`)
  vdSoonBox = create(typeof(@[(ref VdPipeBuild)(nil)]))
    # (the batch the thread makes: not touched here while it runs. On the heap and never freed, 0.99.60: Nim lets go of
    # a module's own lists as the program ends, before its exit procs -- the one that waits for the thread among them)
  vdSoonFinished: Atomic[bool]
when compileOption("threads"):
  var vdSoonThread: Thread[void]
  var vdSoonThreaded = false          # (0.99.59: it runs there -- not here, the system refusing a thread)
var
  vdSoonRunning = false                  # (a batch given to the thread, not taken back yet)
  vdSoonAsked: set[VdProg]               # (asked while one ran: the next batch)
  vdSoonMade: int                        # (pipelines made on the thread this run)

proc vdCounted(x: VdPipeBuild) =
  ## (a pipeline made: counted as found in the cache or made anew, where the device says)
  if x.made == 0 or (x.fb.flags and 1'u32) == 0: return      # (VALID: said)
  if (x.fb.flags and 2'u32) != 0: inc vdFromCache            # (APPLICATION_PIPELINE_CACHE_HIT)
  else: inc vdCompiled

proc vdFill(x: var VdPipeBuild; p: VdProg; b: VdBlend; rgba, bgra: bool; turn = 0) =
  ## (the pipeline for a program, a way of blending and the channels written, described in `x` --
  ## 0.99.12: `bgra`, for a window's image of B, G, R, A drawn straight; `x.info.renderPass` 0:
  ## none yet for it; 0.99.25: `turn`, for a window's image turned -- the shaders' constant TURN,
  ## a pipeline of its own: one drawn upright made as before)
  x.key = vdKey(p, b, rgba, bgra, turn)
  x.stages = [
    VkPipelineShaderStageCreateInfo(sType: StPipelineShaderStageCreateInfo, stage: 1, module: vdMods[p].v, pName: "main"),
    VkPipelineShaderStageCreateInfo(sType: StPipelineShaderStageCreateInfo, stage: 0x10, module: vdMods[p].f, pName: "main")]
  if turn != 0:
    x.turn = int32(turn)
    x.specEntry = VkSpecMapEntry(constantID: 0, offset: 0, size: 4)
    x.spec = VkSpecInfo(mapEntryCount: 1, pMapEntries: addr x.specEntry, dataSize: 4, pData: addr x.turn)
    x.stages[0].pSpecializationInfo = addr x.spec
    x.stages[1].pSpecializationInfo = addr x.spec
  var n = 0
  var nb = 1
  if p == vpInst:
    # (0.99.23: the square's corners one a vertex, the records one an instance -- `Inst`)
    x.bindings[0] = VkVertexBinding(binding: 0, stride: 8)
    x.bindings[1] = VkVertexBinding(binding: 1, stride: uint32(sizeof(Inst)), inputRate: 1)
    x.attrs[0] = VkVertexAttribute(location: 0, binding: 0, format: FmtRg32f, offset: 0)
    x.attrs[1] = VkVertexAttribute(location: 1, binding: 1, format: 109'i32, offset: 0)
    x.attrs[2] = VkVertexAttribute(location: 2, binding: 1, format: 109'i32, offset: 16)
    x.attrs[3] = VkVertexAttribute(location: 3, binding: 1, format: FmtRgba8Unorm, offset: 32)
    x.attrs[4] = VkVertexAttribute(location: 4, binding: 1, format: FmtRgba8Unorm, offset: 36)
    x.attrs[5] = VkVertexAttribute(location: 5, binding: 1, format: FmtRgba8Unorm, offset: 40)
    x.attrs[6] = VkVertexAttribute(location: 6, binding: 1, format: 109'i32, offset: 48)
    n = 7
    nb = 2
  elif p == vpMain:
    x.bindings[0] = VkVertexBinding(binding: 0, stride: uint32(sizeof(Vtx)))
    x.attrs[0] = VkVertexAttribute(location: 0, binding: 0, format: FmtRg32f, offset: 0)
    x.attrs[1] = VkVertexAttribute(location: 1, binding: 0, format: FmtRg32f, offset: 8)
    x.attrs[2] = VkVertexAttribute(location: 2, binding: 0, format: FmtRgba8Unorm, offset: 16)
    x.attrs[3] = VkVertexAttribute(location: 3, binding: 0, format: FmtRgba8Unorm, offset: 20)
    x.attrs[4] = VkVertexAttribute(location: 4, binding: 0, format: 109'i32, offset: 24)   # (R32G32B32A32_SFLOAT: `shape`)
    n = 5
  else:
    x.bindings[0] = VkVertexBinding(binding: 0, stride: 8)
    x.attrs[0] = VkVertexAttribute(location: 0, binding: 0, format: FmtRg32f, offset: 0)
    n = 1
  x.vi = VkVertexInputState(sType: 19, bindingCount: uint32(nb), pBindings: addr x.bindings[0],
                            attributeCount: uint32(n), pAttributes: addr x.attrs[0])
  x.ia = VkInputAssemblyState(sType: 20, topology: 3)
  x.vp = VkViewportState(sType: 22, viewportCount: 1, scissorCount: 1)
  x.rs = VkRasterizationState(sType: 23, polygonMode: 0, cullMode: 0, frontFace: 0, lineWidth: 1)
  x.ms = VkMultisampleState(sType: 24, rasterizationSamples: 1)
  # (Vulkan's factors: 0 zero, 1 one, 3 1 - the source's color, 6 its alpha, 7 1 - its alpha, 10 the constant)
  x.ba = case b
    of vbOver: VkBlendAttachment(blendEnable: 1, srcColor: 6, dstColor: 7, srcAlpha: 6, dstAlpha: 7)
    of vbOverSee: VkBlendAttachment(blendEnable: 1, srcColor: 6, dstColor: 7, srcAlpha: 1, dstAlpha: 7)
    of vbLcd: VkBlendAttachment(blendEnable: 1, srcColor: 10, dstColor: 3, srcAlpha: 10, dstAlpha: 3)
    of vbCopy: VkBlendAttachment(blendEnable: 0, srcColor: 1, dstColor: 0, srcAlpha: 1, dstAlpha: 0)
    of vbKeepOut: VkBlendAttachment(blendEnable: 1, srcColor: 0, dstColor: 7, srcAlpha: 0, dstAlpha: 7)
    of vbAdd: VkBlendAttachment(blendEnable: 1, srcColor: 1, dstColor: 1, srcAlpha: 1, dstAlpha: 1)
  x.ba.colorWriteMask = if rgba: 0xF'u32 else: 0x7'u32
  x.cb = VkColorBlendState(sType: 26, attachmentCount: 1, pAttachments: addr x.ba)
  x.dyn = [0'i32, 1, 4]                   # (the viewport, the scissor, the blend's color)
  x.ds = VkDynamicState(sType: 27, dynamicStateCount: 3, pDynamicStates: addr x.dyn[0])
  x.info = VkGraphicsPipelineCreateInfo(sType: 28, stageCount: 2, pStages: addr x.stages[0], pVertexInputState: addr x.vi,
    pInputAssemblyState: addr x.ia, pViewportState: addr x.vp, pRasterizationState: addr x.rs, pMultisampleState: addr x.ms,
    pColorBlendState: addr x.cb, pDynamicState: addr x.ds, layout: vdLayout,
    renderPass: (if bgra: gPassesB[0] else: gPass), basePipelineIndex: -1)
  if vk.feedback:
    x.fbInfo = VkCreationFeedbackInfo(sType: 1000192000, pPipelineCreationFeedback: addr x.fb,
                                      pipelineStageCreationFeedbackCount: 2,
                                      pPipelineStageCreationFeedbacks: addr x.fbStages[0])
    x.info.pNext = addr x.fbInfo

proc vdPipe(p: VdProg; b: VdBlend; rgba: bool; bgra = false; turn = 0): VkObj =
  ## (the pipeline for a program, a way of blending and the channels written: made the first time,
  ## from the cache; 0.99.25: `turn`, for a window's image turned)
  result = vdPipes.getOrDefault(vdKey(p, b, rgba, bgra, turn))
  if result != 0: return
  var x: VdPipeBuild
  x.vdFill(p, b, rgba, bgra, turn)
  if x.info.renderPass == 0: return             # (none yet for a window's B, G, R, A image: 0)
  # (0.99.44, Ramsa TV's 4: named in the frame report -- a pipeline not in the cache is 20 to 70 ms
  # of a Maleoon's, the thread waiting on the driver's compiler: "not running", in no system call)
  let t0 = profBegin("gpu: a pipeline made")
  if gf.createGraphicsPipelines(vk.dev, vdCache, 1, addr x.info, nil, addr result) != 0: result = 0
  profEnd("gpu: a pipeline made (" & $p & ", " & $b & ")", t0)
  if result != 0:
    vdPipes[x.key] = result
    vdCacheDirty = true
    x.made = result
    vdCounted(x)

proc vdPipesAtOnce(want: openArray[tuple[p: VdProg; b: VdBlend; rgba: bool]]; bgra = false) =
  ## (0.99.18: the pipelines a frame is drawn with made on the cores at once, into the one cache --
  ## Vulkan lets several threads make pipelines with it. Ramsa TV's tablet with nothing cached:
  ## 243 ms of a first frame of 450 made them one after another. 0.99.35, `bgra`: those of a window's
  ## image of B, G, R, A)
  var n = 0
  for w in want:
    if vdPipes.getOrDefault(vdKey(w.p, w.b, w.rgba, bgra)) == 0: inc n
  if n == 0: return
  var xs = newSeq[VdPipeBuild](n)                # (made at its length: nothing in it moves)
  var k = 0
  for w in want:
    if vdPipes.getOrDefault(vdKey(w.p, w.b, w.rgba, bgra)) == 0:
      xs[k].vdFill(w.p, w.b, w.rgba, bgra)
      inc k
  let dev = vk.dev
  let cache = vdCache
  let make = gf.createGraphicsPipelines
  let at = cast[ptr UncheckedArray[VdPipeBuild]](addr xs[0])
  parallelFor(xs.len, proc (lo, hi: int) =
    for i in lo ..< hi:
      if at[i].info.renderPass == 0: continue
      if make(dev, cache, 1, addr at[i].info, nil, addr at[i].made) != 0: at[i].made = 0,
    keepAlive = false)
  for x in xs:
    if x.made != 0 and vdPipes.getOrDefault(x.key) == 0:
      vdPipes[x.key] = x.made
      vdCacheDirty = true
      vdCounted(x)

proc vdEnsure(): bool =
  ## (the frame's commands begun -- its slot's set pool emptied when the slot comes round again)
  if not ensureCmd(): return false
  if vdPoolEpoch[gSlot] != gEpoch:
    discard vk.f.resetDescriptorPool(vk.dev, vdPools[gSlot], 0)
    vdPoolEpoch[gSlot] = gEpoch
  true

proc vdSize(t: int): (int, int) =
  ## (its size as the renderer draws it -- 0.99.25: a window's image turned a quarter lies the other way)
  if t > 0 and t <= gTexes.len: texSize(gTexes[t - 1]) else: (0, 0)

proc vdImg(t: int): (int, int) =
  ## (0.99.25: its size as it lies)
  if t > 0 and t <= gTexes.len: (gTexes[t - 1].w, gTexes[t - 1].h) else: (0, 0)

proc vdTurn(t: int): int = (if t > 0 and t <= gTexes.len and gTexes[t - 1].upright: gTexes[t - 1].turn else: 0)
  ## (0.99.25: how a window's image drawn straight is turned -- Android's pre-rotation --, 0 not)

proc vdBegin(clear: ptr array[4, float32] = nil): bool =
  ## (the render pass on the target, begun if it is not: loading what it holds -- or, `clear`,
  ## clearing all of it, nothing loaded)
  let t = vdTarget
  if t <= 0 or t > gTexes.len or gTexes[t - 1].fb == 0: return false
  if gInPass and gPassTex == t and clear == nil: return true
  endPass()
  toLayout(t, LayoutColor)
  let (w, h) = vdImg(t)
  let bgra = gTexes[t - 1].format == FmtBgra8           # (0.99.12: a window's image, drawn straight)
  var info = VkRenderPassBeginInfo(sType: 43, renderPass: (if bgra: gPassesB[ord(clear != nil)]
                                                           elif clear != nil: vdPassClear else: gPass),
                                   framebuffer: gTexes[t - 1].fb, renderArea: VkRect2(w: uint32(w), h: uint32(h)),
                                   clearValueCount: (if clear != nil: 1'u32 else: 0'u32), pClearValues: clear)
  sendCopies()
  gf.cmdBeginRenderPass(gSlots[gSlot].cmd, addr info, 0)
  gInPass = true
  gPassTex = t
  true

proc vdUpright(t: int): bool = t > 0 and t <= gTexes.len and gTexes[t - 1].upright
  ## (0.99.12: the target's rows from the top -- a window's image drawn straight --, not OpenGL's)

proc vdBgra(): bool = vdTarget > 0 and vdTarget <= gTexes.len and gTexes[vdTarget - 1].format == FmtBgra8
  ## (0.99.12: the target a window's image of B, G, R, A: its passes' pipelines)

proc vdPlace(t: int; r: Rect): VkRect2 =
  ## (0.99.12: the renderer's rectangle -- its rows from the top -- clamped to the target `t`, in the
  ## image's numbers: from its bottom as OpenGL keeps them, from its top where it is upright; 0.99.25:
  ## turned as a window's image turned lies)
  let (tw, th) = vdSize(t)
  let x0 = clamp(r.x, 0, tw)
  let x1 = clamp(r.x + r.w, x0, tw)
  let y0 = clamp(r.y, 0, th)
  let y1 = clamp(r.y + r.h, y0, th)
  let q = imageRect(gTexes[t - 1], rect(x0, y0, x1 - x0, y1 - y0))
  VkRect2(x: int32(q.x), y: int32(q.y), w: uint32(q.w), h: uint32(q.h))

proc vdScissor(full: bool) =
  ## (the viewport all of the target; the scissor its part -- in its rows, from the bottom; 0.99.12:
  ## an upright target's viewport turned over, the renderer's numbers the same; 0.99.25: a turned
  ## one's as it lies, the shaders turning what they draw -- `uTurn`)
  let (iw, ih) = vdImg(gPassTex)
  var v = if vdUpright(gPassTex): VkViewport(y: float32(ih), w: float32(iw), h: -float32(ih), maxDepth: 1)
          else: VkViewport(w: float32(iw), h: float32(ih), maxDepth: 1)
  gf.cmdSetViewport(gSlots[gSlot].cmd, 0, 1, addr v)
  var s = VkRect2(w: uint32(iw), h: uint32(ih))
  if not full and vdClip.w > 0 and vdClip.h > 0: s = vdPlace(gPassTex, vdClip)
  gf.cmdSetScissor(gSlots[gSlot].cmd, 0, 1, addr s)

proc vdReadable(t: int): int =
  ## (a texture a draw samples: made readable, outside the pass -- one being drawn into, or none,
  ## the stand-in)
  if t <= 0 or t > gTexes.len or gTexes[t - 1].img == 0 or t == vdTarget: return standIn()
  if gTexes[t - 1].layout != LayoutRead: toLayout(t, LayoutRead)
  t

var vdSetsNow, vdSetsLast: int   # (0.99.15: the sets the frame took -- `vulkanFacts`)

proc vdSet(texs: array[3, int]; linear: array[3, bool]): VkObj =
  ## (a draw's set: its three textures and their samplers; 0: none to be had, nothing is drawn)
  for t in texs:
    if t <= 0 or t > gTexes.len or gTexes[t - 1].view == 0: return 0     # (0.99.61: no memory, for the stand-in neither)
  var ainfo = VkDescriptorSetAllocateInfo(sType: StDescriptorSetAllocateInfo, descriptorPool: vdPools[gSlot],
                                          descriptorSetCount: 1, pSetLayouts: addr vdSetLayout)
  if vk.f.allocateDescriptorSets(vk.dev, addr ainfo, addr result) != 0: return 0
  inc vdSetsNow
  var imgs: array[6, VkDescriptorImageInfo]
  var writes: array[6, VkWriteDescriptorSet]
  for i in 0 .. 2:
    let t = texs[i]
    imgs[i] = VkDescriptorImageInfo(view: gTexes[t - 1].view, layout: LayoutRead)
    imgs[i + 3] = VkDescriptorImageInfo(sampler: (if linear[i]: vdLinear else: vdNearest))
    writes[i] = VkWriteDescriptorSet(sType: StWriteDescriptorSet, dstSet: result, dstBinding: uint32(i),
                                     descriptorCount: 1, descriptorType: DescSampledImage, pImageInfo: addr imgs[i])
    writes[i + 3] = VkWriteDescriptorSet(sType: StWriteDescriptorSet, dstSet: result, dstBinding: uint32(i + 4),
                                         descriptorCount: 1, descriptorType: DescSampler, pImageInfo: addr imgs[i + 3])
  vk.f.updateDescriptorSets(vk.dev, 6, addr writes[0], 0, nil)

proc vdFrameRgba(): bool = not vdTargetFrame or vdSeeThrough
  ## (the channels a draw writes: all of them, but the frame's alpha unless it is clear)

# ---- the backend's procs ----------------------------------------------------------------------------

proc vdFirstPipes(): seq[tuple[p: VdProg; b: VdBlend; rgba: bool]] =
  ## (the pipelines a first frame is drawn with -- 0.99.25: a see-through window's and subpixel
  ## text's, neither the default, made while nothing moves (`vdWarmList`), or when first drawn
  ## with: a Maleoon made the 17 one at a time whatever the cores, 241 ms of a first frame with none
  ## cached)
  for bl in [vbOver, vbCopy]:
    for rgba in [false, true]:
      result.add (vpMain, bl, rgba)
      if getEnv("RETRO_INSTANCING") != "0": result.add (vpInst, bl, rgba)   # (0.99.23)
  result.add (vpBlit, vbCopy, true)

proc vdPassed(): bool =
  ## (0.99.51, Qaws': Android's emulator gives Vulkan on the processor -- SwiftShader, which ended an app as its
  ## shaders were made on Android 11 -- beside an OpenGL of the computer's own GPU: OpenGL there, unless
  ## $RETRO_GPU_API asks for Vulkan. 0.99.52: seen on that emulator -- it calls itself a virtual GPU, and was not
  ## passed over)
  when defined(android): vk.ok and vk.kind == 4 and getEnv("RETRO_GPU_API").len == 0 else: false

proc vdEarly() {.gcsafe.} =
  ## (0.99.35, on the early thread, with the device just made: the shaders, the layouts, the cache
  ## read, the render passes of both images a window may have -- R, G, B, A and B, G, R, A -- and
  ## the first frame's pipelines for each, while the app makes its window and its fonts. Ramsa TV's
  ## first start made them in its first frame: some 200 ms of a Maleoon's. The app's thread waits
  ## for this thread before it draws with Vulkan, as for the device)
  {.cast(gcsafe).}:
    if not vk.ok or not vk.graphics or vdPassed() or getEnv("RETRO_VULKAN_EARLY_PIPES") == "0": return
    if not loadGlFns(): return
    if gPass == 0:
      var att = VkAttachmentDescription(format: FmtRgba8, samples: 1, loadOp: 0, storeOp: 0, stencilLoadOp: 2,
                                        stencilStoreOp: 1, initialLayout: LayoutColor, finalLayout: LayoutColor)
      var aref = VkAttachmentReference(attachment: 0, layout: LayoutColor)
      var sub = VkSubpassDescription(pipelineBindPoint: 0, colorAttachmentCount: 1, pColorAttachments: addr aref)
      var rinfo = VkRenderPassCreateInfo(sType: 38, attachmentCount: 1, pAttachments: addr att, subpassCount: 1,
                                         pSubpasses: addr sub)
      if gf.createRenderPass(vk.dev, addr rinfo, nil, addr gPass) != 0: return
    if gPassesB[0] == 0:
      for c in 0 .. 1:
        var att = VkAttachmentDescription(format: FmtBgra8, samples: 1, loadOp: int32(c), storeOp: 0,
                                          stencilLoadOp: 2, stencilStoreOp: 1, initialLayout: LayoutColor,
                                          finalLayout: LayoutColor)
        var aref = VkAttachmentReference(attachment: 0, layout: LayoutColor)
        var sub = VkSubpassDescription(pipelineBindPoint: 0, colorAttachmentCount: 1, pColorAttachments: addr aref)
        var rinfo = VkRenderPassCreateInfo(sType: 38, attachmentCount: 1, pAttachments: addr att, subpassCount: 1,
                                           pSubpasses: addr sub)
        if gf.createRenderPass(vk.dev, addr rinfo, nil, addr gPassesB[c]) != 0: return
    if not vdMake(): return
    let first = vdFirstPipes()
    let before = vdPipes.len
    vdPipesAtOnce(first)
    # (a window's image of B, G, R, A drawn straight: the frame's own rectangles into it)
    var straight: seq[tuple[p: VdProg; b: VdBlend; rgba: bool]]
    for f in first:
      if not f.rgba and f.p in {vpMain, vpInst}: straight.add f
    vdPipesAtOnce(straight, bgra = true)
    vdEarlyPipes = vdPipes.len - before

proc vdStart(why: var string): bool {.nimcall.} =
  vdWhy = ""
  if vulkanReady() and vdPassed():
    why = "Vulkan is the processor's here (" & vk.name & ")"
    return false
  var kind = ""
  var a, b: pointer = nil
  var w = vdOffW
  var h = vdOffH
  vdPixels = false
  if vdOffW <= 0:
    if windowRelays.nativeWindow != nil: (kind, a, b) = windowRelays.nativeWindow()
    if kind.len == 0 and gpuRelays.gpuPixels != nil and gpuRelays.gpuPixelsSize != nil:
      # (0.99.7: a driver whose screen takes pixels from memory -- the Wayland driver, the screen
      # driver --: drawn off the screen, what changed read into its buffer at each frame)
      (w, h) = gpuRelays.gpuPixelsSize()
      if w <= 0 or h <= 0:
        why = "the driver has no buffer to read the frame into yet"
        return false
      vdPixels = true
      vdPixelsFresh = true
    elif windowRelays.nativeWindow == nil:
      why = "the driver does not say what its window is"
      return false
    elif kind.len == 0:
      why = "the window is not one Vulkan draws on"
      return false
    else:
      let l = if windowRelays.getWindowLayout != nil: windowRelays.getWindowLayout() else: ScreenLayout()
      w = l.width
      h = l.height
  if not vgStart(kind, a, b, max(1, w), max(1, h)):
    why = vulkanRendererError()
    vgStop()                             # (0.99.50: the window let go of, for who draws instead)
    return false
  let tMake = profBegin("screen: Vulkan's shaders and layouts made")   # (0.99.25: named)
  let made = vdMake()
  profEnd("screen: Vulkan's shaders and layouts made", tMake)
  if not made:
    why = vdWhy
    vgStop()
    return false
  var props: VkDeviceFacts
  vk.f.getPhysicalDeviceProperties(vk.phys, addr props)
  let v = props.apiVersion
  vdApi = $(v shr 22) & "." & $((v shr 12) and 0x3FF)
  # (the pipelines a frame is drawn with made now, from the cache: none in the middle of the first
  # frames; the glass's and the masks' passes as they are first asked for -- `canPass`. 0.99.16: a
  # span of the frame that made them, and whether the cache on the disk had them)
  if vdCacheFact.len > 0: setReportFact("Vulkan's pipeline cache", vdCacheFact)
  if vdEarlyPipes > 0:
    setReportFact("Vulkan's pipelines made early", $vdEarlyPipes & ", with the device on its thread, " &
                  "for both a window's images (R, G, B, A and B, G, R, A)")
  let t0 = profBegin("screen: Vulkan's pipelines made")
  let first = vdFirstPipes()
  vdPipesAtOnce(first)
  for f in first: discard vdPipe(f.p, f.b, f.rgba)      # (any the cores could not make: here)
  # (0.99.29: where the device says, whether they were in it -- a kit's new pipelines are made anew
  # once, then kept: Ramsa TV's first start on 0.99.28 read 0.99.24's cache, half of them in it)
  profEnd(if not vdCacheHad: "screen: Vulkan's pipelines made (none cached)"
          elif vk.feedback and vdCompiled > 0 and vdFromCache == 0: "screen: Vulkan's pipelines made (none in the cache)"
          elif vk.feedback and vdCompiled > 0: "screen: Vulkan's pipelines made (some not in the cache)"
          else: "screen: Vulkan's pipelines made (from the cache)", t0)
  if vk.feedback:
    setReportFact("Vulkan's pipelines at the start", $vdFromCache & " found in the cache, " & $vdCompiled &
                  " made anew (kept in it for the next start)")
  vdCacheSave()
  vdCacheDirty = false
  vdWarmAt = 0
  if vk.timing and gWindowed:
    # (0.99.26: each frame's time on the glass, where the device tells it)
    gpuPresentId = vkPresentId
    gpuGlassNs = vkGlassNs
  if vk.shared and gWindowed: gpuFrontBuffer = vulkanFrontBuffer   # (0.99.29: front-buffer ink)
  true

when androidApp:
  # (0.99.12: a video decoder's buffers read in place -- vkvideo_android.c)
  {.compile: "vkvideo_android.c".}
  proc retroVkvOpen(inst: VkHandle; gipa: pointer; phys, dev: VkHandle; pass: VkObj; family: uint32;
                    vs: ptr uint32; vsBytes: csize_t; fs: ptr uint32; fsBytes: csize_t): cint {.importc: "retro_vkv_open".}
  proc retroVkvClose() {.importc: "retro_vkv_close".}
  proc retroVkvForget(owner: cint) {.importc: "retro_vkv_forget".}
  proc retroVkvTake(cmd: VkHandle; buf: pointer; owner: cint): cint {.importc: "retro_vkv_take".}
  proc retroVkvDraw(cmd: VkHandle; uv: ptr float32) {.importc: "retro_vkv_draw".}
  proc retroVkvGive(cmd: VkHandle) {.importc: "retro_vkv_give".}
  var
    vdVideoOpen = false
    vdVideoVs = videoVertSpirv   # (the shaders' words where the C side may keep pointing)
    vdVideoFs = videoFragSpirv

proc vdSoonTake(wait = false)
  ## (0.99.37: the batch of passes' pipelines the thread made, once it is done, put with the others)

proc vdForgetDevice() =
  ## (0.99.29: the device lost -- a GPU reset, a driver's: VK_ERROR_DEVICE_LOST --, its frames' things
  ## let go of: the window's swapchain and surface destroyed -- a window has one swapchain, the new
  ## device's needs it gone --, the rest left with the lost device; the next start makes a new
  ## instance and device, and the GPU draws again, the CPU meanwhile)
  # shortcut: the images, pipelines and pools of the lost device are not destroyed one by one -- left
  # with it, the kit trying three times a run (`gpuLosses`); destroyed one by one if a driver keeps much
  vdSoonTake(wait = true)
  if vk.dev != nil and gSwap != 0 and gf.destroySwapchain != nil: gf.destroySwapchain(vk.dev, gSwap, nil)
  if vk.inst != nil and gSurface != 0 and gf.destroySurface != nil: gf.destroySurface(vk.inst, gSurface, nil)
  gf = GlFns()
  gCopyRegions.setLen(0)
  gTexes.setLen(0)
  gPass = 0
  gCmdPool = 0
  gSlots = default(typeof(gSlots))
  gSlot = 0
  gSent = 0
  gDone = 0
  gRecording = false
  gInPass = false
  gPassTex = 0
  gOwn = 0
  gStandIn = 0
  gSlotsMade = false
  gSurface = 0
  gSwap = 0
  gSwapImgs.setLen(0)
  gSwapDrawn.setLen(0)
  gSwapTex.setLen(0)
  gSwapAt.setLen(0)
  gSwapStale = true
  gGraveyard.setLen(0)
  gLost = false
  gStarted = false
  gWinA = nil
  gWinB = nil
  gHeld = -1
  gAcqWait = 0
  gPassesB = default(typeof(gPassesB))
  gFrame = 0
  gGlassN = 0
  gShared = false
  gSharedHeld = false
  vd = VdFns()
  vdMade = false
  vdSetLayout = 0
  vdLayout = 0
  vdCache = 0
  vdPassClear = 0
  vdMods = default(typeof(vdMods))
  vdEffectMods.clear()
  vdPipes.clear()
  vdWarmAt = 0
  vdIndex = GpuBuf()
  vdBack = GpuBuf()
  vdCorners = GpuBuf()
  vdPools = default(typeof(vdPools))
  vdNearest = 0
  vdLinear = 0
  vdTarget = 0
  vdTurnPic = 0
  vdFromCache = 0
  vdCompiled = 0
  slots = default(typeof(slots))
  keptMats.setLen(0)
  keptBytes = 0
  vk = VkState()
  inc gLosses
  setReportFact("Vulkan's device", "lost " & $gLosses & (if gLosses == 1: " time" else: " times") &
                " (a GPU reset): made again, the processor drawing meanwhile")

proc vdStop() {.nimcall.} =
  vdSoonTake(wait = true)
  vdSoonAsked = {}
  gpuPassesComing = false
  if not gLost: vdCacheSave()           # (0.99.29: a lost device's pipelines not kept)
  gpuPresentId = nil
  gpuGlassNs = nil
  gpuFrontBuffer = nil
  when androidApp:
    if vdVideoOpen: retroVkvClose()
    vdVideoOpen = false
  vgStop()
  if gLost and not frOn: vdForgetDevice()

proc vulkanDeviceLosses*(): int = gLosses
  ## (0.99.29) How many times Vulkan's device was lost this run (a GPU reset) and made again.

const vdWarmList = block:
  ## (0.99.7: the passes' pipelines a frame may ask for, the most asked first -- a scrolled view's
  ## rows moved on the window's frame, then the glass's and the masks' passes, on the frame and on a
  ## texture, as their blends ask)
  var l: seq[(VdProg, VdBlend, bool)]
  for rgba in [false, true]: l.add (vpCopy, vbCopy, rgba)
  for p in [vpDown, vpBox]: l.add (p, vbCopy, true)
  for p in [vpGlass, vpCut, vpLens]:
    for b in [vbCopy, vbOver, vbKeepOut, vbAdd]:
      for rgba in [false, true]: l.add (p, b, rgba)
  # (0.99.25: the rectangles' for a see-through window and subpixel text, left out of the first
  # frame's)
  for b in [vbOverSee, vbLcd]:
    for rgba in [false, true]:
      l.add (vpMain, b, rgba)
      l.add (vpInst, b, rgba)
  l

# ---- (0.99.37) a pass's pipelines made on a thread of their own ---------------------------------------
# With no pipeline cache read (the first start, a new device), a pass asked for before its pipelines are
# made says it cannot this frame -- the kit draws it the other way: the glass in its cheaper form or from
# the frame read back, the rows drawn again, no lens -- and they are made on a thread, not in the frame:
# a pipeline not in the cache took 20-70 ms of a Maleoon's frame. `gpuPassesWait` waits as before.

proc vdSoonWork() {.thread.} =
  {.cast(gcsafe).}:
    let make = gf.createGraphicsPipelines
    for x in vdSoonBox[]:
      if x.info.renderPass == 0: continue
      if make(vk.dev, vdCache, 1, addr x.info, nil, addr x.made) != 0: x.made = 0
    vdSoonFinished.store(true)

proc vdSoonTake(wait = false) =
  ## (`wait`: waited for)
  if not vdSoonRunning or (not wait and not vdSoonFinished.load): return
  when compileOption("threads"):
    if vdSoonThreaded: joinThread(vdSoonThread)
  vdSoonRunning = false
  for x in vdSoonBox[]:
    if x.made == 0: continue
    if vdPipes.getOrDefault(x.key) == 0:
      vdPipes[x.key] = x.made
      vdCacheDirty = true
      vdCounted(x[])
      inc vdSoonMade
    elif gf.destroyPipeline != nil: gf.destroyPipeline(vk.dev, x.made, nil)   # (made here meanwhile)
  vdSoonBox[].setLen(0)
  gpuPassesComing = vdSoonAsked != {}
  gpuPassesCame = true

addExitProc(proc () =
  # (the program ended -- an exception, `quit` -- with the thread still making: it ends first, the device
  # not let go of under it)
  when compileOption("threads"):
    if vdSoonRunning and vdSoonThreaded: joinThread(vdSoonThread))

proc vulkanPassPipesApart*(): int = vdSoonMade
  ## (0.99.37) The passes' pipelines made on their own thread this run -- a pass asked for before they
  ## were made, drawn the other way that frame (`gpuPassesWait` false).

proc vdSoonStart() =
  ## (the passes asked for, each with the ways it is drawn -- `vdWarmList`'s --, given to the thread)
  if vdSoonRunning or vdSoonAsked == {}: return
  for p in vdSoonAsked:
    var want = @[(p, vbCopy, true)]
    for w in vdWarmList:
      if w[0] == p and w notin want: want.add w
    for (wp, b, rgba) in want:
      let bgra = not rgba and gDirect and gSwapFmt == FmtBgra8
      if vdPipes.getOrDefault(vdKey(wp, b, rgba, bgra)) != 0: continue
      let x = new VdPipeBuild
      x[].vdFill(wp, b, rgba, bgra)
      vdSoonBox[].add x
  vdSoonAsked = {}
  if vdSoonBox[].len == 0: return
  vdSoonFinished.store(false)
  vdSoonRunning = true
  gpuPassesComing = true
  # (0.99.40: a build without threads -- the web's warnings check builds every module so -- makes
  # them here)
  # (0.99.59: and where the system gives no thread)
  when compileOption("threads"):
    vdSoonThreaded = startThread(vdSoonThread, vdSoonWork, wait = false)
    if not vdSoonThreaded: vdSoonWork()
  else: vdSoonWork()

proc vdWarm(): bool {.nimcall.} =
  ## (0.99.7) One more pass's pipeline made while nothing moves -- made at its first use, it stopped a
  ## frame (a scrolled view's first move: 69 ms on a Maleoon tablet) --; then the pipelines made kept
  ## on the disk (Android may end the app without `stop`). False when there is nothing left to do.
  if not vdMade or not gStarted: return false
  vdSoonTake()
  vdSoonStart()
  while vdWarmAt < vdWarmList.len:
    let (p, b, rgba) = vdWarmList[vdWarmAt]
    inc vdWarmAt
    # (0.99.12: the frame's passes for the window's image of B, G, R, A where it is drawn straight)
    let bgra = not rgba and gDirect and gSwapFmt == FmtBgra8
    if vdPipes.getOrDefault(vdKey(p, b, rgba, bgra)) != 0: continue
    discard vdPipe(p, b, rgba, bgra)
    return true
  if vdSoonRunning: return true          # (the cache kept once the thread is done with it)
  if vdCacheDirty:
    vdCacheDirty = false
    vdCacheSave()
    return true
  false

proc vdInfo(): GpuInfo {.nimcall.} =
  GpuInfo(api: gaVulkan, renderer: vk.name, version: vdApi, software: vulkanSoftware(), maxTexture: gMaxTex,
          shaders: "SPIR-V", targets: true, copies: true, blendColor: true, etc2: vk.etc2,
          instances: vdMods[vpInst].v != 0)

proc vdReady(): bool {.nimcall.} =
  if vdPixels: gStarted and not gLost and gpuRelays.gpuPixelsSize != nil and gpuRelays.gpuPixelsSize().w > 0
  else: gStarted and vgWindowOk()
proc vdGeneration(): int {.nimcall.} = gGen
proc vdBufferAge(): int {.nimcall.} =
  ## (the frame's image is kept: only what changed is drawn -- all of it when it was made new for
  ## this frame, 0.99.11: let go of at rest. 0.99.12: drawn straight into the window's image, the
  ## frames since it was last shown; 0 one never shown, or made again)
  if gFrame > 0 and gFrame != gOwn and gHeld >= 0:
    let at = gSwapAt[gHeld]
    if at == 0: 0 else: gShown + 1 - at
  elif gOwnFresh or gOwnAt == 0: 0
  else: gShown + 1 - gOwnAt

proc vdBeginFrame(w, h: int; seeThrough: bool): bool {.nimcall.} =
  if not gStarted or gLost: return false
  if not vdEnsure(): return false
  gOwnFresh = false
  vdSeeThrough = seeThrough
  gSeeThrough = seeThrough             # (the swapchain's alpha: `vgSwap` makes it again as it changes)
  gFrame = 0
  if gDirect and gWindowed and not vdPixels:
    # (0.99.12: straight into the window's next image, where it is the frame's size -- else, a size
    # changing, into the frame's own image this once)
    gW = max(1, w)
    gH = max(1, h)
    for again in 0 .. 1:
      if gSwapStale: discard makeGlSwapchain()
      if not (gDirect and gSwap != 0 and vgAcquire()): break
      let t = gSwapTex[gHeld]
      # (its size as the frame lies on it: an image turned a quarter is as high as the frame is wide)
      if texSize(gTexes[t - 1]) == (w, h):
        gFrame = t
        break
      gSwapStale = true                  # (the window's size changed: its images made again, once, now)
  elif gWindowed and gSwap != 0 and gSwapTex.len > 0 and texSize(gTexes[gSwapTex[0] - 1]) != (max(1, w), max(1, h)):
    # (0.99.52: the frame's own image, put on the window's: those of the window's size first -- it was cut to the
    # size before, and stayed so in a window at rest)
    gW = max(1, w)
    gH = max(1, h)
    discard makeGlSwapchain("the window's size changed")
  if gFrame == 0:
    if not ownImage(max(1, w), max(1, h)): return false
    gFrame = gOwn
  vdTarget = gFrame
  vdTargetFrame = true
  vdClip = Rect()
  true

proc vdKind(kind: TexKind): (int32, int, VkComponents) =
  ## (a kind's Vulkan format, bytes a pixel, how its channels are read)
  case kind
  of tkColor, tkTarget: (FmtRgba8, 4, VkComponents())
  of tkMask: (FmtR8, 1, VkComponents(r: 1, g: 1, b: 1, a: 3))
  of tkRgb565: (FmtR5G6B5, 2, VkComponents())
  of tkGrayAlpha: (FmtRg8, 2, VkComponents(r: 3, g: 3, b: 3, a: 4))
  # (0.99.22: ETC2 as it is, red and blue swapped as it is read -- the kit's pictures are kept blue
  # first; its block's bytes, negative)
  of tkEtc2: (FmtEtc2Rgb, -8, VkComponents(r: 5, g: 4, b: 3, a: 6))
  of tkEtc2Alpha: (FmtEtc2Rgba, -16, VkComponents(r: 5, g: 4, b: 3, a: 6))

proc vdUpdate(t: Tex; kind: TexKind; x, y, w, h: int; data: pointer) {.nimcall.} =
  let i = int(uint32(t))
  if i <= 0 or i > gTexes.len or gTexes[i - 1].img == 0 or data == nil: return
  if not vdEnsure(): return
  upload(i, x, y, w, h, data)

proc vdNewTexture(w, h: int; kind: TexKind; data: pointer): Tex {.nimcall.} =
  if w <= 0 or h <= 0 or w > gMaxTex or h > gMaxTex or not vdEnsure(): return Tex(0)
  var found = -1
  for k in 0 ..< gTexes.len:
    if not gTexes[k].used and gTexes[k].img == 0 and k + 1 != gOwn and k + 1 != gStandIn:
      found = k
      break
  if found < 0:
    gTexes.add GTex()
    found = gTexes.high
  gTexes[found] = GTex(used: true)
  let (fmt, bpp, sw) = vdKind(kind)
  if not makeImage(gTexes[found], w, h, fmt, sw):
    dropTex(gTexes[found])
    gTexes[found].used = false
    return Tex(0)
  gTexes[found].bpp = bpp
  result = Tex(uint32(found + 1))
  if data != nil: vdUpdate(result, kind, 0, 0, w, h, data)

proc vdAsPicture(t: Tex): bool {.nimcall.} =
  ## (0.99.52) A target read as the bitmaps are, blue first: another view of it for that; the one it
  ## is drawn into through stays its framebuffer's.
  let i = int(uint32(t))
  if i <= 0 or i > gTexes.len or gTexes[i - 1].img == 0 or not gTexes[i - 1].attach: return false
  if gTexes[i - 1].fbView != 0: return true
  var vinfo = VkImageViewCreateInfo(sType: 15, image: gTexes[i - 1].img, viewType: 1, format: gTexes[i - 1].format,
                                    components: VkComponents(r: 5, g: 4, b: 3, a: 6),
                                    subresourceRange: VkSubRange(aspectMask: 1, levelCount: 1, layerCount: 1))
  var view: VkObj
  if gf.createImageView(vk.dev, addr vinfo, nil, addr view) != 0: return false
  gTexes[i - 1].fbView = gTexes[i - 1].view
  gTexes[i - 1].view = view
  true

proc vdFreeTexture(t: Tex) {.nimcall.} =
  let i = int(uint32(t))
  if i <= 0 or i > gTexes.len or not gTexes[i - 1].used or i == gOwn or i == gStandIn or gTexes[i - 1].swap: return
  when androidApp:
    if vdVideoOpen: retroVkvForget(cint(i))   # (0.99.12: a video's buffers drawn into it)
  dropTex(gTexes[i - 1])
  gTexes[i - 1].used = false
  if vdTarget == i: vdTarget = gFrame

proc vdSetTarget(t: Tex; frame: bool) {.nimcall.} =
  let i = if t == Tex(0): gFrame else: int(uint32(t))
  if i != vdTarget: endPass()
  vdTarget = i
  vdTargetFrame = frame

proc vdSetClip(r: Rect) {.nimcall.} = vdClip = r

proc vdClear(color: uint32; alpha: uint8) {.nimcall.} =
  if not vdEnsure(): return
  var c = [float32((color shr 16) and 255) / 255, float32((color shr 8) and 255) / 255,
           float32(color and 255) / 255, float32(alpha) / 255]
  let (tw, th) = vdSize(vdTarget)
  let whole = vdClip.w <= 0 or vdClip.h <= 0 or (vdClip.x <= 0 and vdClip.y <= 0 and
              vdClip.x + vdClip.w >= tw and vdClip.y + vdClip.h >= th)
  if whole and not (gInPass and gPassTex == vdTarget):
    discard vdBegin(addr c)              # (all of it cleared as the pass begins: nothing loaded)
    return
  if not vdBegin(): return
  let (iw, ih) = vdImg(vdTarget)
  var r = VkRect2(w: uint32(iw), h: uint32(ih))
  if not whole:
    r = vdPlace(vdTarget, vdClip)
    if r.w == 0 or r.h == 0: return
  var a = VkClearAttachment(aspectMask: 1, colorAttachment: 0, color: c)
  var cr = VkClearRect(rect: r, layerCount: 1)
  gf.cmdClearAttachments(gSlots[gSlot].cmd, 1, addr a, 1, addr cr)

proc vdDrawAll(v: openArray[Vtx]; r: openArray[Inst]; b: openArray[Batch]; mask, color: Tex; blend: Blend) =
  ## (the rectangles, by their batches: corners -- four each, their indices kept --, or 0.99.23's
  ## records, each an instance of the square's four corners)
  vdCalls = 0
  if (v.len == 0 and r.len == 0) or not vdEnsure(): return
  # (what it samples made readable first: outside the render pass)
  let mt = vdReadable(int(uint32(mask)))
  let ct = vdReadable(int(uint32(color)))
  var bt {.global.}: seq[int]           # (0.99.21: kept, not made each draw)
  bt.setLen(b.len)
  for i, x in b: bt[i] = vdReadable(int(uint32(x.tex)))
  var (vb, voff) = (VkObj(0), 0)
  if v.len > 0:
    let (b0, o0, p0) = ringAlloc(v.len * sizeof(Vtx), 16)
    if p0 == nil: return
    copyMem(p0, unsafeAddr v[0], v.len * sizeof(Vtx))
    (vb, voff) = (b0, o0)
  var (ib, ioff) = (VkObj(0), 0)
  if r.len > 0:
    let (b1, o1, p1) = ringAlloc(r.len * sizeof(Inst), 16)
    if p1 == nil: return
    copyMem(p1, unsafeAddr r[0], r.len * sizeof(Inst))
    (ib, ioff) = (b1, o1)
  if not vdBegin(): return
  let cmd = gSlots[gSlot].cmd
  vdScissor(false)
  let (tw, th) = vdSize(vdTarget)
  var scale = [2'f32 / float32(tw), 2'f32 / float32(th)]
  vk.f.cmdPushConstants(cmd, vdLayout, StageVertexFragment, 0, 8, addr scale[0])
  let turn = vdTurn(vdTarget)          # (0.99.25: the pipelines of a turned window's image)
  var bound = -1                        # (0.99.23: the buffers bound -- 0 the corners', 1 the records')
  template cornersBound() =
    if bound != 0 and vb != 0:
      var vbuf = vb
      var vo = uint64(voff)
      gf.cmdBindVertexBuffers(cmd, 0, 1, addr vbuf, addr vo)
      bound = 0
  template recordsBound() =
    if bound != 1:
      var bufs = [vdCorners.buf, ib]
      var offs = [0'u64, uint64(ioff)]
      gf.cmdBindVertexBuffers(cmd, 0, 2, addr bufs[0], addr offs[0])
      bound = 1
  gf.cmdBindIndexBuffer(cmd, vdIndex.buf, 0, 0)
  let rgba = vdFrameRgba()
  let bgra = vdBgra()
  var pipeNow: VkObj = 0
  for i, x in b:
    if x.count <= 0: continue
    let kind = if blend == blCopy: vbCopy
               elif blend == blKeepOut: vbKeepOut
               elif blend == blAdd: vbAdd
               elif x.lcd != 0: vbLcd
               elif vdSeeThrough: vbOverSee
               else: vbOver
    let p = vdPipe(if x.inst: vpInst else: vpMain, kind, rgba, bgra, turn)
    if p == 0: continue
    if p != pipeNow:
      vk.f.cmdBindPipeline(cmd, 0, p)
      pipeNow = p
    if kind == vbLcd:
      var k = [float32((x.lcd shr 16) and 255) / 255, float32((x.lcd shr 8) and 255) / 255,
               float32(x.lcd and 255) / 255, 1'f32]
      gf.cmdSetBlendConstants(cmd, addr k)
    var set = vdSet([mt, ct, bt[i]], [false, false, x.linear])
    if set == 0: continue
    vk.f.cmdBindDescriptorSets(cmd, 0, vdLayout, 0, 1, addr set, 0, nil)
    if x.inst:
      recordsBound()
      gf.cmdDrawIndexed(cmd, 6, uint32(x.count), 0, 0, uint32(x.first))
      inc vdCalls
      continue
    cornersBound()
    var q = int(x.first) div 4
    let qEnd = int(x.first + x.count) div 4
    while q < qEnd:
      let w = q div VdQuads
      let n = min(qEnd, (w + 1) * VdQuads) - q
      gf.cmdDrawIndexed(cmd, uint32(n * 6), 1, uint32((q - w * VdQuads) * 6), int32(w * VdQuads * 4), 0)
      inc vdCalls
      q += n

proc vdDraw(v: openArray[Vtx]; b: openArray[Batch]; mask, color: Tex; blend: Blend) {.nimcall.} =
  vdDrawAll(v, [], b, mask, color, blend)

proc vdDrawInst(v: openArray[Vtx]; r: openArray[Inst]; b: openArray[Batch]; mask, color: Tex;
                blend: Blend) {.nimcall.} =
  vdDrawAll(v, r, b, mask, color, blend)


proc vdCopyTurned(s, d: int; r: Rect): bool =
  ## (0.99.25: the part `r` -- the renderer's, rows from the top -- of a window's image turned, into
  ## the texture `d` at its corner as OpenGL keeps rows: copied as it lies into a picture of its own,
  ## then drawn into `d` turned back -- a copy cannot turn)
  let q = imageRect(gTexes[s - 1], r)
  let fmt = gTexes[s - 1].format
  if vdTurnPic == 0 or vdTurnPic > gTexes.len:
    gTexes.add GTex(used: true)
    vdTurnPic = gTexes.len
  template p: untyped = gTexes[vdTurnPic - 1]
  if p.img == 0 or p.w < q.w or p.h < q.h or p.format != fmt:
    # (its channels read B, G, R, A -- as the kit's textures hold them, `main.frag` reading those)
    if not makeImage(p, max(q.w, p.w), max(q.h, p.h), fmt, VkComponents(r: 5, g: 4, b: 3, a: 6)): return false
    p.format = fmt
    p.bpp = 4
  toLayout(vdTurnPic, LayoutDst)
  var c = VkImageCopy(srcSub: VkImageSubLayers(aspectMask: 1, layerCount: 1), srcOffset: VkOffset3(x: int32(q.x), y: int32(q.y)),
                      dstSub: VkImageSubLayers(aspectMask: 1, layerCount: 1),
                      extent: VkExtent3(w: uint32(q.w), h: uint32(q.h), d: 1))
  sendCopies()
  vd.cmdCopyImage(gSlots[gSlot].cmd, gTexes[s - 1].img, LayoutSrc, p.img, LayoutDst, 1, addr c)
  # (its square drawn where the part goes in `d`, each corner reading the picture where it lies)
  let (_, dh) = vdSize(d)
  let (pw, ph) = (float32(p.w), float32(p.h))
  let (w, h) = (r.w, r.h)
  let turn = gTexes[s - 1].turn
  var v: array[4, Vtx]
  let corners = [(0, 0), (w, 0), (w, h), (0, h)]
  for i, (px, py) in corners:
    let (ix, iy) = case turn
                   of 1: (h - py, px)
                   of 2: (w - px, h - py)
                   else: (py, w - px)
    v[i] = Vtx(x: float32(px), y: float32(dh - h + py), u: float32(ix) / pw, v: float32(iy) / ph,
               col: [255'u8, 255, 255, 255], mode: [2'u8, 0, 0, 0])
  let back = vdTarget
  let backFrame = vdTargetFrame
  let clip = vdClip
  let calls = vdCalls
  vdSetTarget(Tex(uint32(d)), false)
  vdClip = Rect()
  vdDrawAll(v, [], [Batch(first: 0, count: 4)], Tex(0), Tex(uint32(vdTurnPic)), blCopy)
  endPass()
  vdClip = clip
  vdCalls = calls
  vdTarget = back
  vdTargetFrame = backFrame
  true

proc vdCopyOut(src: Rect; dst: Tex): bool {.nimcall.} =
  let d = int(uint32(dst))
  let s = vdTarget
  if src.w <= 0 or src.h <= 0 or d <= 0 or d > gTexes.len or gTexes[d - 1].img == 0 or s == d or
     not vdEnsure():
    return false
  let (sw, sh) = vdSize(s)
  let (dw, dh) = vdSize(d)
  let x = clamp(src.x, 0, sw)
  let y = clamp(sh - src.y - src.h, 0, sh)
  let w = min(min(src.w, sw - x), dw)
  let h = min(min(src.h, sh - y), dh)
  if w <= 0 or h <= 0: return false
  endPass()
  toLayout(s, LayoutSrc)
  if vdTurn(s) != 0: return vdCopyTurned(s, d, rect(x, clamp(src.y, 0, sh), w, h))
  toLayout(d, LayoutDst)
  if vdUpright(s) or gTexes[s - 1].format != gTexes[d - 1].format:
    # (0.99.12: from a window's image drawn straight -- upright, maybe B, G, R, A --: blitted, its
    # rows turned to OpenGL's, its channels to the texture's; the same rows of the renderer's)
    let top = int32(clamp(src.y, 0, sh))
    let ys = if vdUpright(s): [top, top + int32(h)] else: [int32(y), int32(y + h)]
    let yd = if vdUpright(s): [int32(h), 0'i32] else: [0'i32, int32(h)]
    var b = VkImageBlit(srcSub: VkImageSubLayers(aspectMask: 1, layerCount: 1),
                        srcOffsets: [VkOffset3(x: int32(x), y: ys[0]), VkOffset3(x: int32(x + w), y: ys[1], z: 1)],
                        dstSub: VkImageSubLayers(aspectMask: 1, layerCount: 1),
                        dstOffsets: [VkOffset3(y: yd[0]), VkOffset3(x: int32(w), y: yd[1], z: 1)])
    sendCopies()
    gf.cmdBlitImage(gSlots[gSlot].cmd, gTexes[s - 1].img, LayoutSrc, gTexes[d - 1].img, LayoutDst, 1, addr b, 0)
    return true
  # (both in OpenGL's rows: copied as they lie)
  var r = VkImageCopy(srcSub: VkImageSubLayers(aspectMask: 1, layerCount: 1), srcOffset: VkOffset3(x: int32(x), y: int32(y)),
                      dstSub: VkImageSubLayers(aspectMask: 1, layerCount: 1),
                      extent: VkExtent3(w: uint32(w), h: uint32(h), d: 1))
  sendCopies()
  vd.cmdCopyImage(gSlots[gSlot].cmd, gTexes[s - 1].img, LayoutSrc, gTexes[d - 1].img, LayoutDst, 1, addr r)
  true

proc vdProgOf(f: FxPass): VdProg =
  case f
  of fxBlit: vpBlit
  of fxDown: vpDown
  of fxBox: vpBox
  of fxGlass: vpGlass
  of fxCopy: vpCopy
  of fxCut: vpCut
  of fxLens: vpLens
  of fxMaterial: vpMaterial

proc vdFx(f: FxPass; src, dst: Tex; area: Rect; params: openArray[float32]; blend: Blend): bool {.nimcall.} =
  if not vdEnsure(): return false
  let into = dst != Tex(0)
  let back = vdTarget
  let backFrame = vdTargetFrame
  if into:
    let d = int(uint32(dst))
    if d <= 0 or d > gTexes.len or gTexes[d - 1].fb == 0: return false
    vdSetTarget(dst, false)
  let st = vdReadable(int(uint32(src)))
  let spare = standIn()                  # (0.99.51: before the pass: made within one, its layout's barrier ends it)
  let (tw, th) = vdSize(vdTarget)
  let a = if area.w > 0 and area.h > 0: area else: rect(0, 0, tw, th)
  var quad: array[12, float32]
  if f == fxBlit:
    # (its square in 0..1: the frame's place, rows from the bottom)
    let x0 = float32(a.x) / float32(tw)
    let x1 = float32(a.x + a.w) / float32(tw)
    let y0 = float32(th - a.y - a.h) / float32(th)
    let y1 = float32(th - a.y) / float32(th)
    quad = [x0, y0, x1, y0, x1, y1, x0, y0, x1, y1, x0, y1]
  else:
    let x0 = float32(a.x) / float32(tw) * 2 - 1
    let x1 = float32(a.x + a.w) / float32(tw) * 2 - 1
    let y0 = 1 - float32(a.y) / float32(th) * 2
    let y1 = 1 - float32(a.y + a.h) / float32(th) * 2
    quad = [x0, y1, x1, y1, x0, y0, x0, y0, x1, y1, x1, y0]
  let (vb, voff, vp) = ringAlloc(sizeof(quad), 16)
  if vp == nil:
    if into: vdSetTarget(Tex(uint32(back)), backFrame)
    return false
  copyMem(vp, addr quad[0], sizeof(quad))
  let prog = vdProgOf(f)
  let kind = case blend
    of blCopy: vbCopy
    of blKeepOut: vbKeepOut
    of blAdd: vbAdd
    of blOver: (if vdSeeThrough: vbOverSee else: vbOver)
  let p = vdPipe(prog, kind, (if f == fxBlit: true else: vdFrameRgba()), vdBgra(), vdTurn(vdTarget))
  if p != 0 and vdBegin():
    let cmd = gSlots[gSlot].cmd
    vdScissor(into)
    vk.f.cmdBindPipeline(cmd, 0, p)
    # (its numbers where its block has them)
    var pblock: array[32, float32]
    var i = 0
    for pi in 0 ..< vdInfoOf(prog).params.len:     # (read in place: a tuple taken apart copies its name)
      let n = vdInfoOf(prog).params[pi][1]
      let off = vdInfoOf(prog).params[pi][2]
      for k in 0 ..< n:
        if i < params.len and off div 4 + k < pblock.len: pblock[off div 4 + k] = params[i]
        inc i
    if vdUpright(vdTarget):
      # (0.99.12: drawn upright -- a window's image drawn straight --: the pass told its height, the
      # rows it reads where it is counted from the bottom again -- Vulkan's SPIR-V only, at 124;
      # 0.99.25: its width as it lies at 120, for one turned)
      let (iw, ih) = vdImg(vdTarget)
      pblock[30] = float32(iw)
      pblock[31] = float32(ih)
    # (0.99.59, Qaws' issue 1: all of them, whatever it draws into. The shaders read those two always: not given where
    # the image is not upright, they were what the chip had there -- the pass before's --, and a view that scrolled
    # read its rows from the wrong end)
    vk.f.cmdPushConstants(cmd, vdLayout, StageVertexFragment, 0, 128, addr pblock[0])
    var set = vdSet([st, spare, spare], [false, false, false])
    if set != 0:
      vk.f.cmdBindDescriptorSets(cmd, 0, vdLayout, 0, 1, addr set, 0, nil)
      var vbuf = vb
      var vo = uint64(voff)
      gf.cmdBindVertexBuffers(cmd, 0, 1, addr vbuf, addr vo)
      gf.cmdDraw(cmd, 6, 1, 0, 0)
      result = true
  if into:
    endPass()
    vdTarget = back
    vdTargetFrame = backFrame

proc vdEffect(e: GpuEffect; src, dst: Tex; params: openArray[float32]): bool {.nimcall.} =
  ## (0.99.34) An app's effect over all of `dst`, put in place: its shader module and pipeline made the
  ## first time -- the passes' square and layout, its own fragment shader --, its block pushed as it is
  if not vdMade or e.spirv.len == 0 or not vdEnsure(): return false
  let d = int(uint32(dst))
  if d <= 0 or d > gTexes.len or gTexes[d - 1].fb == 0: return false
  var fm = vdEffectMods.getOrDefault(e.id, VkObj(1))
  if fm == VkObj(1):
    fm = vdModule(e.spirv)
    vdEffectMods[e.id] = fm
  if fm == 0: return false
  let key = (1 shl 40) + e.id
  var pipe = vdPipes.getOrDefault(key)
  if pipe == 0:
    var x: VdPipeBuild
    x.vdFill(vpCopy, vbCopy, true, false)
    x.key = key
    x.stages[1].module = fm
    if gf.createGraphicsPipelines(vk.dev, vdCache, 1, addr x.info, nil, addr pipe) != 0: pipe = 0
    if pipe == 0: return false
    vdPipes[key] = pipe
    vdCacheDirty = true
    x.made = pipe
    vdCounted(x)
  let back = vdTarget
  let backFrame = vdTargetFrame
  let spare = standIn()                  # (before the pass, as in vdFx)
  let st = if src == Tex(0): spare else: vdReadable(int(uint32(src)))
  vdSetTarget(dst, false)
  var quad = [-1'f32, -1, 1, -1, -1, 1, -1, 1, 1, -1, 1, 1]
  let (vb, voff, vp) = ringAlloc(sizeof(quad), 16)
  if vp != nil and vdBegin():
    copyMem(vp, addr quad[0], sizeof(quad))
    let cmd = gSlots[gSlot].cmd
    vdScissor(true)
    vk.f.cmdBindPipeline(cmd, 0, pipe)
    var pblock: array[32, float32]
    for i in 0 ..< min(params.len, pblock.len): pblock[i] = params[i]
    vk.f.cmdPushConstants(cmd, vdLayout, StageVertexFragment, 0, 128, addr pblock[0])
    var set = vdSet([st, spare, spare], [false, false, false])
    if set != 0:
      vk.f.cmdBindDescriptorSets(cmd, 0, vdLayout, 0, 1, addr set, 0, nil)
      var vbuf = vb
      var vo = uint64(voff)
      gf.cmdBindVertexBuffers(cmd, 0, 1, addr vbuf, addr vo)
      gf.cmdDraw(cmd, 6, 1, 0, 0)
      result = true
  endPass()
  vdTarget = back
  vdTargetFrame = backFrame

proc vdCanPass(f: FxPass): bool {.nimcall.} =
  if not vdMade: return false
  let p = vdProgOf(f)
  if vdPipes.getOrDefault(vdKey(p, vbCopy, true, false)) != 0: return true
  # (a cache read from the disk: most likely in it -- made from it in a millisecond, as before; none, the
  # first start or a new device: compiled, 20-70 ms a pipeline on a Maleoon -- made apart)
  if f == fxBlit or gpuPassesWait or vdCacheHad: return vdPipe(p, vbCopy, true) != 0
  # (0.99.37: not made yet -- on the thread, this frame drawn the other way)
  vdSoonTake()
  if vdPipes.getOrDefault(vdKey(p, vbCopy, true, false)) != 0: return true
  vdSoonAsked.incl p                     # (given to the thread as the frame ends: all it asked for at once)
  gpuPassesComing = true
  if profOn: profCount("GPU passes drawn the other way, their pipelines being made", 1)
  false

proc vdBackBuf(bytes: int): ptr GpuBuf =
  ## (0.99.37) The kept buffer for a read back of `bytes`: one made and let go of at each read -- a
  ## frosted glass read back, the frame read into a driver's buffer each frame -- asked the driver for
  ## memory each time
  if vdBack.buf == 0 or vdBack.cap < bytes:
    let cap = max(bytes, vdBack.cap * 3 div 2)
    if vdBack.buf != 0: freeBuf(vdBack)
    vdBack = newBuf(cap)
  addr vdBack

proc vdReadTurned(t: int; r: Rect; into: var seq[uint32]) =
  ## (0.99.25: the part `r` -- within the target, rows from the top -- of a window's image turned, read
  ## as it lies and turned back: its rows from the top, A, R, G, B)
  if not vdEnsure(): return            # (the commands begun again after a read before it waited)
  let q = imageRect(gTexes[t - 1], r)
  let back = vdBackBuf(q.w * q.h * 4)
  if back.buf == 0: return
  let old = gTexes[t - 1].layout
  toLayout(t, LayoutSrc)
  var region = VkBufferImageCopy(aspectMask: 1, layerCount: 1, x: int32(q.x), y: int32(q.y), w: uint32(q.w),
                                 h: uint32(q.h), d: 1)
  gf.cmdCopyImageToBuffer(gSlots[gSlot].cmd, gTexes[t - 1].img, LayoutSrc, back.buf, 1, addr region)
  if old != LayoutUndef: toLayout(t, old)
  let (rc, bc) = if gTexes[t - 1].format == FmtBgra8: (2, 0) else: (0, 2)
  let turn = gTexes[t - 1].turn
  if flushWait():
    let p = cast[ptr UncheckedArray[byte]](back.data)
    for j in 0 ..< r.h:
      for i in 0 ..< r.w:
        let (ix, iy) = case turn
                       of 1: (r.h - 1 - j, i)
                       of 2: (r.w - 1 - i, r.h - 1 - j)
                       else: (j, r.w - 1 - i)
        let k = (iy * q.w + ix) * 4
        into.add (uint32(p[k + 3]) shl 24) or (uint32(p[k + rc]) shl 16) or (uint32(p[k + 1]) shl 8) or
                 uint32(p[k + bc])

proc vdReadBack(r: Rect; into: var seq[uint32]) {.nimcall.} =
  let t = vdTarget
  if r.w <= 0 or r.h <= 0 or t <= 0 or t > gTexes.len or gTexes[t - 1].img == 0 or not vdEnsure(): return
  let (tw, th) = vdSize(t)
  if vdTurn(t) != 0:
    let x0 = clamp(r.x, 0, tw)
    let y0 = clamp(r.y, 0, th)
    let q = rect(x0, y0, min(r.w, tw - x0), min(r.h, th - y0))
    if q.w > 0 and q.h > 0: vdReadTurned(t, q, into)
    return
  let x = clamp(r.x, 0, tw)
  let up = vdUpright(t)
  let y = if up: clamp(r.y, 0, th) else: clamp(th - r.y - r.h, 0, th)
  let w = min(r.w, tw - x)
  let h = min(r.h, th - y)
  if w <= 0 or h <= 0: return
  let back = vdBackBuf(w * h * 4)
  if back.buf == 0: return
  let old = gTexes[t - 1].layout
  toLayout(t, LayoutSrc)
  var region = VkBufferImageCopy(aspectMask: 1, layerCount: 1, x: int32(x), y: int32(y), w: uint32(w),
                                 h: uint32(h), d: 1)
  gf.cmdCopyImageToBuffer(gSlots[gSlot].cmd, gTexes[t - 1].img, LayoutSrc, back.buf, 1, addr region)
  if old != LayoutUndef: toLayout(t, old)
  # (0.99.12: a window's image drawn straight -- upright, maybe B, G, R, A -- read as it lies)
  let (rc, bc) = if gTexes[t - 1].format == FmtBgra8: (2, 0) else: (0, 2)
  if flushWait():
    let p = cast[ptr UncheckedArray[byte]](back.data)
    for j in 0 ..< h:
      let row = (if up: j else: h - 1 - j) * w * 4         # (its rows from the bottom: the top one first)
      for i in 0 ..< w:
        let k = row + i * 4
        into.add (uint32(p[k + 3]) shl 24) or (uint32(p[k + rc]) shl 16) or (uint32(p[k + 1]) shl 8) or
                 uint32(p[k + bc])

proc vdReadInto(px: ptr UncheckedArray[uint32]; stride, pw, ph: int; rects: openArray[Rect]): seq[Rect] =
  ## (0.99.7: the frame's parts `rects` -- all of it, none given or the buffer new -- read into a
  ## driver's buffer `px`: one copy for all of them, one wait; the parts read)
  let t = gOwn
  if px == nil or t <= 0 or t > gTexes.len or gTexes[t - 1].img == 0 or not vdEnsure(): return
  let (tw, th) = vdSize(t)
  let bw = min(tw, pw)
  let bh = min(th, ph)
  var parts: seq[Rect]
  if rects.len == 0 or vdPixelsFresh: parts.add rect(0, 0, bw, bh)
  else:
    for r in rects:
      let x0 = clamp(r.x, 0, bw)
      let y0 = clamp(r.y, 0, bh)
      let q = rect(x0, y0, clamp(r.x + r.w, 0, bw) - x0, clamp(r.y + r.h, 0, bh) - y0)
      if q.w > 0 and q.h > 0: parts.add q
  if parts.len == 0: return
  if vdTurn(t) != 0:
    # (0.99.25, tests: the frame's own image turned -- read part by part, turned back)
    for r in parts:
      var got: seq[uint32]
      vdReadTurned(t, r, got)
      if got.len != r.w * r.h: return
      for j in 0 ..< r.h:
        for i in 0 ..< r.w:
          let v = got[j * r.w + i]               # (A, R, G, B: the screen's B G R A in memory)
          px[(r.y + j) * stride + r.x + i] = v
    vdPixelsFresh = false
    return parts
  var total = 0
  var regions: seq[VkBufferImageCopy]
  let up = vdUpright(t)
  for r in parts:
    # (the image's rows as OpenGL keeps them: from the bottom -- 0.99.12: upright, for tests, from the top)
    regions.add VkBufferImageCopy(bufferOffset: uint64(total), aspectMask: 1, layerCount: 1, x: int32(r.x),
                                  y: (if up: int32(r.y) else: int32(th - r.y - r.h)), w: uint32(r.w), h: uint32(r.h),
                                  d: 1)
    total += r.w * r.h * 4
  let back = vdBackBuf(total)
  if back.buf == 0: return
  let old = gTexes[t - 1].layout
  toLayout(t, LayoutSrc)
  gf.cmdCopyImageToBuffer(gSlots[gSlot].cmd, gTexes[t - 1].img, LayoutSrc, back.buf, uint32(regions.len),
                          addr regions[0])
  if old != LayoutUndef: toLayout(t, old)
  if flushWait():
    let p = cast[ptr UncheckedArray[uint32]](back.data)
    var at = 0
    for r in parts:
      for j in 0 ..< r.h:
        let src = at + (if up: j else: r.h - 1 - j) * r.w
        let dst = (r.y + j) * stride + r.x
        for i in 0 ..< r.w:
          let v = p[src + i]                     # (bytes R G B A: the screen's B G R A)
          px[dst + i] = (v and 0xFF00FF00'u32) or ((v and 0xFF'u32) shl 16) or ((v shr 16) and 0xFF'u32)
      at += r.w * r.h
    result = parts
    vdPixelsFresh = false

proc vdPresent(damage: openArray[Rect]): bool {.nimcall.} =
  endPass()
  vdSoonStart()                          # (0.99.37: the passes the frame asked for and did not have)
  vdSetsLast = vdSetsNow
  vdSetsNow = 0
  vdTarget = gFrame
  if vdPixels:
    # (0.99.7: read into the driver's buffer, the parts that changed, and shown by it)
    if not gpuRelays.gpuPixels(damage, proc (px: ptr UncheckedArray[uint32]; stride, w, h: int;
                                                rects: openArray[Rect]): seq[Rect] =
                                  vdReadInto(px, stride, w, h, rects)):
      return false
  vgSwap(damage)

proc vdTrim() {.nimcall.} =
  ## (short of memory, in the background, at rest -- 0.99.11 --: what is done with freed, and the
  ## frame's own image where the window's swapchain holds what is shown: a screen's worth)
  dropOwnImage()
  if vdBack.buf != 0: freeBuf(vdBack)      # (0.99.37: made again at the next read back)
  if vdTurnPic > 0 and vdTurnPic <= gTexes.len: dropTex(gTexes[vdTurnPic - 1])   # (0.99.25: made again when needed)
  restRings()
  vkTrimBlocks()                 # (0.99.26: the blocks left empty)

proc vdRest() {.nimcall.} =
  ## (0.99.63: the light rest)
  restRings()
  vkTrimBlocks()

proc vdVideo(buf: pointer; into: Tex; uv: array[6, float32]): bool {.nimcall.} =
  ## (0.99.12, Android: `gpuVulkanVideo` and a device with all it needs) A video decoder's buffer
  ## drawn over all of `into`: taken from the decoder, read through its format's conversion, given
  ## back -- the barriers outside the render pass, the draw in it.
  when androidApp:
    if not vk.ahb: return false
    if buf == nil: return true
    let d = int(uint32(into))
    if d <= 0 or d > gTexes.len or gTexes[d - 1].fb == 0 or not vdEnsure(): return false
    if not vdVideoOpen:
      vdVideoOpen = retroVkvOpen(vk.inst, cast[pointer](vk.f.getInstanceProc), vk.phys, vk.dev, gPass, vk.family,
                                 addr vdVideoVs[0], csize_t(sizeof(vdVideoVs)), addr vdVideoFs[0],
                                 csize_t(sizeof(vdVideoFs))) != 0
      if not vdVideoOpen:
        vk.ahb = false
        return false
    endPass()
    let cmd = gSlots[gSlot].cmd
    if retroVkvTake(cmd, buf, cint(d)) == 0: return false
    let back = vdTarget
    let backFrame = vdTargetFrame
    vdSetTarget(into, false)
    var clear = [0'f32, 0, 0, 1]
    if vdBegin(addr clear):
      vdScissor(true)
      var u = uv
      retroVkvDraw(cmd, addr u[0])
      result = true
    endPass()
    retroVkvGive(cmd)
    vdTarget = back
    vdTargetFrame = backFrame
  else:
    discard (buf, into, uv)
    false

proc vulkanBackend*(): GpuBackend {.nimcall.} =
  ## (0.99.5) The GPU renderer's Vulkan backend (`gpubackend`): frames drawn by Vulkan on the window
  ## the driver says it has, written straight against it.
  GpuBackend(api: gaVulkan, start: vdStart, stop: vdStop, info: vdInfo, ready: vdReady, generation: vdGeneration,
             bufferAge: vdBufferAge, begin: vdBeginFrame, newTexture: vdNewTexture, updateTexture: vdUpdate,
             freeTexture: vdFreeTexture, target: vdSetTarget, clip: vdSetClip, clear: vdClear, draw: vdDraw,
             drawInst: vdDrawInst,
             copyOut: vdCopyOut, fx: vdFx, effect: vdEffect, asPicture: vdAsPicture, canPass: vdCanPass, readBack: vdReadBack, present: vdPresent,
             trim: vdTrim, rest: vdRest, drawCalls: proc (): int {.nimcall.} = vdCalls, warm: vdWarm, video: vdVideo)

proc vulkanBackendOffscreen*(w, h: int) =
  ## (0.99.5, for tests and pictures made off the screen) The Vulkan backend draws into an image
  ## `w` x `h` of its own, no window (0: the window's again).
  vdOffW = w
  vdOffH = h

proc vulkanFacts(): seq[(string, string)] {.nimcall.} =
  ## (0.99.15, `memwatch.memoryFacts`) What Vulkan's backend holds: its textures (not the
  ## window's images), its buffers, what was let go of and waits for the GPU, the sets a frame takes.
  if not gStarted: return
  proc mb(b: int64): string = formatFloat(float(b) / 1048576, ffDecimal, 1) & " MB"
  var n = 0
  var bytes = 0'i64
  for t in gTexes:
    if t.used and not t.swap and t.img != 0:
      inc n
      bytes += (if t.bpp < 0: int64((t.w + 3) div 4) * int64((t.h + 3) div 4) * int64(-t.bpp)
                else: int64(t.w) * int64(t.h) * int64(max(1, t.bpp)))
  var bufs = 0
  var bufBytes = 0'i64
  for s in gSlots:
    if s.ring.cap > 0:
      inc bufs
      bufBytes += int64(s.ring.cap)
    for b in s.extra:
      inc bufs
      bufBytes += int64(b.cap)
  result.add ("Vulkan textures", $n & ", " & mb(bytes))
  result.add ("Vulkan buffers", $bufs & ", " & mb(bufBytes))
  # (0.99.23: all the device memory the kit asked for -- beside the memory the system names no one:
  # what of that is the kit's, the rest the driver's)
  result.add ("Vulkan memory the kit allocated (vkAllocateMemory)", mb(vkMemBytes) & " in " &
              vkBlockFacts() & "; " & mb(vkPieceBytes) & " of it used")
  result.add ("Vulkan let go of, not yet destroyed", $gGraveyard.len)
  result.add ("Vulkan sets the last frame took", $vdSetsLast)

gpuBackendMakers[gaVulkan] = vulkanBackend
gpuEarly[gaVulkan] = (vulkanStartEarly, vulkanEarlyEnd, vulkanEarlyFinished)
gpuBackendFacts = vulkanFacts
gpuMemoryAsked = proc (): int64 {.nimcall.} = (if gStarted: vkMemBytes else: 0)
