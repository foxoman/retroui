## Vulkan, loaded when it is first asked for (0.99): its library found at run time -- Linux's and
## Android's `libvulkan`, Windows' `vulkan-1.dll`, macOS's loader or MoltenVK -- nothing linked,
## nothing needed to build. A device of the machine's (its best GPU; the processor's, lavapipe or
## SwiftShader, last) and compute on it: `retroui/gpucompute`'s products of matrices go there
## first, on Windows, Linux, Android and macOS alike.
##
## .. code-block:: nim
##   import retroui/vulkan
##   if vulkanReady():
##     echo vulkanDevice()                    # "AMD Radeon RX 7600", "llvmpipe (LLVM 17...)"
##     let c = vulkanMatmul(a, b, m, k, n)    # empty: it could not
##
## Any thread may ask; the work is sent to the device's queue one at a time. `RETRO_VULKAN=0`
## leaves Vulkan out (the OpenGL ES way, or the CPU).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[dynlib, locks, os, strutils, tables, atomics, exitprocs]
import threadstart
import vulkanspv, gpubackend, gpushaders, frameprof, parallel
import std/[monotimes, times]
import uirelays/[coords, screen, target]

when defined(windows):
  {.pragma: vkcall, stdcall.}
else:
  {.pragma: vkcall, cdecl.}

type
  VkHandle = pointer            ## (an instance, a physical device, a device, a queue, a command buffer)
  VkObj = uint64                ## (the others: buffers, memory, pipelines...)
  VkResult = int32
  VkFlags = uint32

  VkApplicationInfo = object
    sType: int32
    pNext: pointer
    pApplicationName: cstring
    applicationVersion: uint32
    pEngineName: cstring
    engineVersion: uint32
    apiVersion: uint32

  VkInstanceCreateInfo = object
    sType: int32
    pNext: pointer
    flags: VkFlags
    pApplicationInfo: ptr VkApplicationInfo
    enabledLayerCount: uint32
    ppEnabledLayerNames: ptr cstring
    enabledExtensionCount: uint32
    ppEnabledExtensionNames: ptr cstring

  VkExtensionProperties = object
    extensionName: array[256, char]
    specVersion: uint32

  VkQueueFamilyProperties = object
    queueFlags: VkFlags
    queueCount: uint32
    timestampValidBits: uint32
    granularity: array[3, uint32]

  VkDeviceQueueCreateInfo = object
    sType: int32
    pNext: pointer
    flags: VkFlags
    queueFamilyIndex: uint32
    queueCount: uint32
    pQueuePriorities: ptr float32

  VkDeviceCreateInfo = object
    sType: int32
    pNext: pointer
    flags: VkFlags
    queueCreateInfoCount: uint32
    pQueueCreateInfos: ptr VkDeviceQueueCreateInfo
    enabledLayerCount: uint32
    ppEnabledLayerNames: ptr cstring
    enabledExtensionCount: uint32
    ppEnabledExtensionNames: ptr cstring
    pEnabledFeatures: pointer
  VkLatestReadyFeatures = object       # (0.99.28: VkPhysicalDevicePresentModeFifoLatestReadyFeaturesEXT)
    sType: int32
    pNext: pointer
    presentModeFifoLatestReady: uint32
  VkYcbcrFeatures = object             # (0.99.12: VkPhysicalDeviceSamplerYcbcrConversionFeatures)
    sType: int32
    pNext: pointer
    samplerYcbcrConversion: uint32
  VkFeatures2 = object                 # (0.99.12: VkPhysicalDeviceFeatures2, the features not read)
    sType: int32
    pNext: pointer
    features: array[55, uint32]

  VkMemoryType = object
    propertyFlags: VkFlags
    heapIndex: uint32
  VkMemoryHeap = object
    size: uint64
    flags: VkFlags
  VkLimitsStart {.bycopy.} = object
    dim1D, maxImageDimension2D: uint32
    more: array[9, uint32]
    granularity, sparseSpace: uint64
    counts: array[39, uint32]
    maxComputeWorkGroupCount: array[3, uint32]
    counts2: array[17, uint32]
    minMemoryMapAlignment: csize_t
    minTexelBufferOffsetAlignment, minUniformBufferOffsetAlignment: uint64
    rest: array[640, uint8]           # (the rest of them and the sparse properties: room for it)
  VkDeviceFacts {.bycopy.} = object
    ## VkPhysicalDeviceProperties, as far as the kit reads it. (0.99.59: laid out by the C compiler, as
    ## the driver's is -- not read at fixed places: a 64-bit number stands at a multiple of 4 on a
    ## 32-bit Intel, and what was read there as an alignment was something else.)
    apiVersion, driverVersion, vendorID, deviceID, deviceType: uint32
    deviceName: array[256, char]
    cacheUUID: array[16, uint8]
    limits: VkLimitsStart
  VkPhysicalDeviceMemoryProperties = object
    memoryTypeCount: uint32
    memoryTypes: array[32, VkMemoryType]
    memoryHeapCount: uint32
    memoryHeaps: array[16, VkMemoryHeap]

  VkBufferCreateInfo = object
    sType: int32
    pNext: pointer
    flags: VkFlags
    size: uint64
    usage: VkFlags
    sharingMode: int32
    queueFamilyIndexCount: uint32
    pQueueFamilyIndices: ptr uint32

  VkMemoryRequirements = object
    size, alignment: uint64
    memoryTypeBits: uint32

  VkMemoryAllocateInfo = object
    sType: int32
    pNext: pointer
    allocationSize: uint64
    memoryTypeIndex: uint32

  VkShaderModuleCreateInfo = object
    sType: int32
    pNext: pointer
    flags: VkFlags
    codeSize: csize_t
    pCode: ptr uint32

  VkDescriptorSetLayoutBinding = object
    binding: uint32
    descriptorType: int32
    descriptorCount: uint32
    stageFlags: VkFlags
    pImmutableSamplers: pointer

  VkDescriptorSetLayoutCreateInfo = object
    sType: int32
    pNext: pointer
    flags: VkFlags
    bindingCount: uint32
    pBindings: ptr VkDescriptorSetLayoutBinding

  VkPushConstantRange = object
    stageFlags: VkFlags
    offset, size: uint32

  VkPipelineLayoutCreateInfo = object
    sType: int32
    pNext: pointer
    flags: VkFlags
    setLayoutCount: uint32
    pSetLayouts: ptr VkObj
    pushConstantRangeCount: uint32
    pPushConstantRanges: ptr VkPushConstantRange

  VkPipelineShaderStageCreateInfo = object
    sType: int32
    pNext: pointer
    flags: VkFlags
    stage: VkFlags
    module: VkObj
    pName: cstring
    pSpecializationInfo: pointer

  VkComputePipelineCreateInfo = object
    sType: int32
    pNext: pointer
    flags: VkFlags
    stage: VkPipelineShaderStageCreateInfo
    layout: VkObj
    basePipelineHandle: VkObj
    basePipelineIndex: int32

  VkDescriptorPoolSize = object
    typ: int32
    descriptorCount: uint32

  VkDescriptorPoolCreateInfo = object
    sType: int32
    pNext: pointer
    flags: VkFlags
    maxSets: uint32
    poolSizeCount: uint32
    pPoolSizes: ptr VkDescriptorPoolSize

  VkDescriptorSetAllocateInfo = object
    sType: int32
    pNext: pointer
    descriptorPool: VkObj
    descriptorSetCount: uint32
    pSetLayouts: ptr VkObj

  VkDescriptorBufferInfo = object
    buffer: VkObj
    offset, range: uint64

  VkWriteDescriptorSet = object
    sType: int32
    pNext: pointer
    dstSet: VkObj
    dstBinding, dstArrayElement, descriptorCount: uint32
    descriptorType: int32
    pImageInfo: pointer
    pBufferInfo: ptr VkDescriptorBufferInfo
    pTexelBufferView: pointer

  VkCommandPoolCreateInfo = object
    sType: int32
    pNext: pointer
    flags: VkFlags
    queueFamilyIndex: uint32

  VkCommandBufferAllocateInfo = object
    sType: int32
    pNext: pointer
    commandPool: VkObj
    level: int32
    commandBufferCount: uint32

  VkCommandBufferBeginInfo = object
    sType: int32
    pNext: pointer
    flags: VkFlags
    pInheritanceInfo: pointer

  VkSubmitInfo = object
    sType: int32
    pNext: pointer
    waitSemaphoreCount: uint32
    pWaitSemaphores: pointer
    pWaitDstStageMask: pointer
    commandBufferCount: uint32
    pCommandBuffers: ptr VkHandle
    signalSemaphoreCount: uint32
    pSignalSemaphores: pointer

  VkFenceCreateInfo = object
    sType: int32
    pNext: pointer
    flags: VkFlags
  VkMemoryBarrier = object
    sType: int32
    pNext: pointer
    srcAccessMask, dstAccessMask: VkFlags
  VkBufferCopy = object
    srcOffset, dstOffset, size: uint64

const
  StApplicationInfo = 0'i32
  StInstanceCreateInfo = 1'i32
  StDeviceQueueCreateInfo = 2'i32
  StDeviceCreateInfo = 3'i32
  StSubmitInfo = 4'i32
  StMemoryAllocateInfo = 5'i32
  StFenceCreateInfo = 8'i32
  StBufferCreateInfo = 12'i32
  StShaderModuleCreateInfo = 16'i32
  StPipelineShaderStageCreateInfo = 18'i32
  StComputePipelineCreateInfo = 29'i32
  StPipelineLayoutCreateInfo = 30'i32
  StDescriptorSetLayoutCreateInfo = 32'i32
  StDescriptorPoolCreateInfo = 33'i32
  StDescriptorSetAllocateInfo = 34'i32
  StWriteDescriptorSet = 35'i32
  StCommandPoolCreateInfo = 39'i32
  StCommandBufferAllocateInfo = 40'i32
  StCommandBufferBeginInfo = 42'i32
  QueueCompute = 2'u32
  StorageBuffer = 7'i32                 # VK_DESCRIPTOR_TYPE_STORAGE_BUFFER
  StageCompute = 0x20'u32
  BindCompute = 1'i32                   # VK_PIPELINE_BIND_POINT_COMPUTE
  HostVisible = 2'u32
  HostCoherent = 4'u32
  DeviceLocal = 1'u32
  UsageStorage = 0x20'u32
  UsageTransferSrc = 1'u32
  UsageTransferDst = 2'u32
  StMemoryBarrier = 46'i32
  StageTransfer = 0x1000'u32            # (pipeline stages)
  StageComputeShader = 0x800'u32
  StageHost = 0x4000'u32
  AccessShaderRead = 0x20'u32
  AccessShaderWrite = 0x40'u32
  AccessTransferRead = 0x800'u32
  AccessTransferWrite = 0x1000'u32
  AccessHostRead = 0x2000'u32
  PushBytes = 64'u32                    # (the push constants every pipeline may use)
  PortabilityEnumeration = 1'u32        # (VK_INSTANCE_CREATE_ENUMERATE_PORTABILITY_BIT_KHR: MoltenVK)

type
  VkFns = object
    getInstanceProc: proc (inst: VkHandle; name: cstring): pointer {.vkcall.}
    createInstance: proc (info: ptr VkInstanceCreateInfo; alloc: pointer; inst: ptr VkHandle): VkResult {.vkcall.}
    destroyInstance: proc (inst: VkHandle; alloc: pointer) {.vkcall.}
    enumerateInstanceExtensionProperties: proc (layer: cstring; count: ptr uint32;
                                                props: ptr VkExtensionProperties): VkResult {.vkcall.}
    enumeratePhysicalDevices: proc (inst: VkHandle; count: ptr uint32; devs: ptr VkHandle): VkResult {.vkcall.}
    getPhysicalDeviceProperties: proc (pd: VkHandle; props: ptr VkDeviceFacts) {.vkcall.}
    getPhysicalDeviceQueueFamilyProperties: proc (pd: VkHandle; count: ptr uint32;
                                                  props: ptr VkQueueFamilyProperties) {.vkcall.}
    getPhysicalDeviceMemoryProperties: proc (pd: VkHandle; props: ptr VkPhysicalDeviceMemoryProperties) {.vkcall.}
    enumerateDeviceExtensionProperties: proc (pd: VkHandle; layer: cstring; count: ptr uint32;
                                              props: ptr VkExtensionProperties): VkResult {.vkcall.}
    createDevice: proc (pd: VkHandle; info: ptr VkDeviceCreateInfo; alloc: pointer; dev: ptr VkHandle): VkResult {.vkcall.}
    getDeviceProc: proc (dev: VkHandle; name: cstring): pointer {.vkcall.}
    # (the device's)
    getDeviceQueue: proc (dev: VkHandle; family, index: uint32; q: ptr VkHandle) {.vkcall.}
    createBuffer: proc (dev: VkHandle; info: ptr VkBufferCreateInfo; alloc: pointer; b: ptr VkObj): VkResult {.vkcall.}
    destroyBuffer: proc (dev: VkHandle; b: VkObj; alloc: pointer) {.vkcall.}
    getBufferMemoryRequirements: proc (dev: VkHandle; b: VkObj; req: ptr VkMemoryRequirements) {.vkcall.}
    allocateMemory: proc (dev: VkHandle; info: ptr VkMemoryAllocateInfo; alloc: pointer; m: ptr VkObj): VkResult {.vkcall.}
    freeMemory: proc (dev: VkHandle; m: VkObj; alloc: pointer) {.vkcall.}
    bindBufferMemory: proc (dev: VkHandle; b, m: VkObj; offset: uint64): VkResult {.vkcall.}
    mapMemory: proc (dev: VkHandle; m: VkObj; offset, size: uint64; flags: VkFlags; data: ptr pointer): VkResult {.vkcall.}
    unmapMemory: proc (dev: VkHandle; m: VkObj) {.vkcall.}
    createShaderModule: proc (dev: VkHandle; info: ptr VkShaderModuleCreateInfo; alloc: pointer; m: ptr VkObj): VkResult {.vkcall.}
    createDescriptorSetLayout: proc (dev: VkHandle; info: ptr VkDescriptorSetLayoutCreateInfo; alloc: pointer;
                                     l: ptr VkObj): VkResult {.vkcall.}
    createPipelineLayout: proc (dev: VkHandle; info: ptr VkPipelineLayoutCreateInfo; alloc: pointer; l: ptr VkObj): VkResult {.vkcall.}
    createComputePipelines: proc (dev: VkHandle; cache: VkObj; count: uint32; infos: ptr VkComputePipelineCreateInfo;
                                  alloc: pointer; p: ptr VkObj): VkResult {.vkcall.}
    createDescriptorPool: proc (dev: VkHandle; info: ptr VkDescriptorPoolCreateInfo; alloc: pointer; p: ptr VkObj): VkResult {.vkcall.}
    resetDescriptorPool: proc (dev: VkHandle; p: VkObj; flags: VkFlags): VkResult {.vkcall.}
    allocateDescriptorSets: proc (dev: VkHandle; info: ptr VkDescriptorSetAllocateInfo; s: ptr VkObj): VkResult {.vkcall.}
    updateDescriptorSets: proc (dev: VkHandle; n: uint32; w: ptr VkWriteDescriptorSet; nc: uint32; c: pointer) {.vkcall.}
    createCommandPool: proc (dev: VkHandle; info: ptr VkCommandPoolCreateInfo; alloc: pointer; p: ptr VkObj): VkResult {.vkcall.}
    allocateCommandBuffers: proc (dev: VkHandle; info: ptr VkCommandBufferAllocateInfo; c: ptr VkHandle): VkResult {.vkcall.}
    resetCommandBuffer: proc (c: VkHandle; flags: VkFlags): VkResult {.vkcall.}
    beginCommandBuffer: proc (c: VkHandle; info: ptr VkCommandBufferBeginInfo): VkResult {.vkcall.}
    endCommandBuffer: proc (c: VkHandle): VkResult {.vkcall.}
    cmdBindPipeline: proc (c: VkHandle; point: int32; p: VkObj) {.vkcall.}
    cmdBindDescriptorSets: proc (c: VkHandle; point: int32; layout: VkObj; first, n: uint32; sets: ptr VkObj;
                                 nd: uint32; dyn: pointer) {.vkcall.}
    cmdPushConstants: proc (c: VkHandle; layout: VkObj; stages: VkFlags; offset, size: uint32; data: pointer) {.vkcall.}
    cmdDispatch: proc (c: VkHandle; x, y, z: uint32) {.vkcall.}
    queueSubmit: proc (q: VkHandle; n: uint32; info: ptr VkSubmitInfo; fence: VkObj): VkResult {.vkcall.}
    createFence: proc (dev: VkHandle; info: ptr VkFenceCreateInfo; alloc: pointer; f: ptr VkObj): VkResult {.vkcall.}
    waitForFences: proc (dev: VkHandle; n: uint32; f: ptr VkObj; all: uint32; timeout: uint64): VkResult {.vkcall.}
    resetFences: proc (dev: VkHandle; n: uint32; f: ptr VkObj): VkResult {.vkcall.}
    cmdCopyBuffer: proc (c: VkHandle; src, dst: VkObj; n: uint32; regions: ptr VkBufferCopy) {.vkcall.}
    cmdPipelineBarrier: proc (c: VkHandle; srcStage, dstStage, deps: VkFlags; nm: uint32; m: ptr VkMemoryBarrier;
                              nb: uint32; b: pointer; ni: uint32; i: pointer) {.vkcall.}

  VkState = object
    tried, ok: bool
    lib: LibHandle
    f: VkFns
    inst, phys, dev, queue: VkHandle
    family: uint32
    name: string
    kind: uint32                  ## (VkPhysicalDeviceType: 1 integrated, 2 discrete, 3 virtual, 4 the CPU)
    mem: VkPhysicalDeviceMemoryProperties
    setLayout, pipeLayout, pipe, pool, cmdPool, fence: VkObj
    softmaxPipe, convPipe: VkObj       ## (0.99.1)
    cmd: VkHandle
    maxGroups: uint32
    error: string
    staged: bool                       ## (0.99.1: a GPU of its own memory -- the numbers copied
                                       ## there through buffers the CPU sees, and back)
    surfaceExts: seq[string]           ## (0.99.1: the windows' surfaces the instance has)
    graphics: bool                     ## (0.99.2: its queue draws too)
    swapchainOk: bool
    incremental: bool       ## (0.99.24) VK_KHR_incremental_present: what changed told with each frame shown
    api: uint32                        ## (0.99.12: the device's Vulkan version)
    ahb: bool                          ## (0.99.12, Android: a video decoder's buffers read in place)
    etc2: bool                         ## (0.99.22: the device reads ETC2 pictures -- turned on)
    timing: bool                       ## (0.99.26) VK_GOOGLE_display_timing: when each frame was on the glass
    latestReady: bool                  ## (0.99.28) FIFO_LATEST_READY asked for (`setLowLatency`)
    caps2: bool                        ## (0.99.29) VK_KHR_get_surface_capabilities2 on (RETRO_FRONT_BUFFER=1)
    shared: bool                       ## (0.99.29) VK_KHR_shared_presentable_image on: front-buffer ink
    feedback: bool                     ## (0.99.29) VK_EXT_pipeline_creation_feedback: a pipeline found in the cache, said

var
  vk: VkState
  vkEarly = false              # (0.99.26: the device being made by the early thread)
  vkEarlyMs = 0.0
  vkEarlyPipesMs = 0.0         # (0.99.35: ... and the renderer's pipelines after it)

var
  vkMemHeld: Table[VkObj, int64]
  vkMemBytes*: int64
    ## (0.99.23) What the kit asked Vulkan for (`vkAllocateMemory`), in bytes, not freed yet: on a
    ## phone, the part of the memory the system names no one (the driver maps it unnamed) that is
    ## the kit's -- the rest of it is the driver's own, or another's (Dial's tablet: 37.7 MB unnamed)
  vkLock: Lock
initLock(vkLock)

type
  VkBlock = object
    mem: VkObj
    size: uint64
    typ: int                      ## (its memory type)
    image: bool                   ## (a block of images', else of buffers')
    mapped: pointer               ## (the CPU's view of all of it: a buffers' block it sees; else nil)
    free: seq[tuple[at, size: uint64]]   ## (its free ranges, by where they start)
    pieces: int
  VkPiece = object
    mem: VkObj                    ## (the memory it is in)
    offset, size: uint64
    blk: int                      ## (its block in `vkBlocks`; -1 an allocation of its own)
    data: pointer                 ## (the CPU's view of it, where its block is mapped)

var
  vkBlocks: seq[VkBlock]
  vkPiecesNow, vkPieceBytes: int64        ## (pieces held, and their bytes)
  vkBlockLock: Lock                       ## (compute threads make buffers, the frame thread images)
  VkBlockBytes* = 0'u64
    ## (0.99.26) The device memory a block holds; 0 (the default): every image and buffer an
    ## allocation of its own. $RETRO_VULKAN_BLOCK_MB sets it as the device is made -- for a driver
    ## that limits how many allocations there are: the kit already packs small pictures into
    ## atlases, so blocks saved few allocations and set aside up to a block a kind more (a phone's
    ## driver gives all of a block at once).
  VkPieceMost* = 1'u64 shl 20
    ## (0.99.26) A piece bigger than this is an allocation of its own (a frame's image, an atlas).
initLock(vkBlockLock)

proc blocksAsked() =
  ## (as the device is made: $RETRO_VULKAN_BLOCK_MB's size, else none)
  VkBlockBytes = 0
  VkPieceMost = 1'u64 shl 20
  let mbEnv = getEnv("RETRO_VULKAN_BLOCK_MB")
  if mbEnv.len > 0:
    try:
      let m = parseInt(mbEnv)
      if m <= 0: VkBlockBytes = 0
      else:
        VkBlockBytes = uint64(m) shl 20
        VkPieceMost = max(64'u64 shl 10, VkBlockBytes div 4)
    except ValueError: discard


proc libNames(): seq[string] =
  when defined(windows): @["vulkan-1.dll"]
  elif defined(macosx): @["libvulkan.1.dylib", "libvulkan.dylib", "libMoltenVK.dylib"]
  elif defined(android): @["libvulkan.so"]
  else: @["libvulkan.so.1", "libvulkan.so"]

proc fail(why: string): bool =
  vk.error = why
  false

const SurfaceExts = ["VK_KHR_surface", "VK_KHR_xlib_surface", "VK_KHR_win32_surface",
                     "VK_KHR_wayland_surface", "VK_KHR_android_surface"]

when defined(linux) and not defined(android):
  proc driverGlobs(): string =
    ## (0.99.21) The Vulkan drivers of this computer's graphics cards, as the loader's patterns of
    ## their files' names (VK_LOADER_DRIVERS_SELECT): the loader loads only those -- it loaded every
    ## driver installed (Intel's, AMD's, NVIDIA's, the software one with LLVM: some 6 MB and the time
    ## to load them, and more with LLVM's) to ask each. "": every driver -- a card of another maker,
    ## none (a server, Xvfb: the software one is the one), or patterns set already
    ## (VK_LOADER_DRIVERS_SELECT, VK_ICD_FILENAMES, VK_DRIVER_FILES; RETRO_VULKAN_ALL=1).
    if existsEnv("VK_LOADER_DRIVERS_SELECT") or existsEnv("VK_ICD_FILENAMES") or
       existsEnv("VK_DRIVER_FILES") or getEnv("RETRO_VULKAN_ALL") == "1": return ""
    var globs: seq[string]
    try:
      for kind, p in walkDir("/sys/class/drm"):
        let name = p.extractFilename
        if not name.startsWith("card") or '-' in name: continue
        let v = (try: readFile(p / "device" / "vendor").strip.toLowerAscii except IOError, OSError: "")
        case v
        of "0x8086": globs.add "*intel*"
        of "0x1002": globs.add ["*radeon*", "*amd*"]
        of "0x10de": globs.add ["*nvidia*", "*nouveau*"]
        of "0x1af4": globs.add "*virtio*"
        else: return ""                        # (another maker's card: every driver, as before)
    except OSError: return ""
    var kept: seq[string]
    for g in globs:
      if g notin kept: kept.add g
    kept.join(",")

proc softDevice*(name: string): bool =
  ## (0.99.52) A Vulkan device drawn by the processor, by its name, whatever kind it says it is.
  for soft in ["swiftshader", "llvmpipe", "lavapipe"]:
    if soft in name.toLowerAscii: return true

proc open(globs: string): bool =
  ## (the library, an instance, the best device with compute, the matrices' pipeline; `globs` the
  ## drivers the loader was told to load -- $VK_LOADER_DRIVERS_SELECT set by the caller)
  vk.tried = true
  if getEnv("RETRO_VULKAN") == "0": return fail("RETRO_VULKAN=0")
  for n in libNames():
    vk.lib = loadLib(n)
    if vk.lib != nil: break
  if vk.lib == nil: return fail("no Vulkan library here")
  vk.f.getInstanceProc = cast[typeof(vk.f.getInstanceProc)](vk.lib.symAddr("vkGetInstanceProcAddr"))
  if vk.f.getInstanceProc == nil: return fail("the Vulkan library has no vkGetInstanceProcAddr")
  template global(field, name: untyped) =
    vk.f.field = cast[typeof(vk.f.field)](vk.f.getInstanceProc(nil, name))
  global(createInstance, "vkCreateInstance")
  global(enumerateInstanceExtensionProperties, "vkEnumerateInstanceExtensionProperties")
  if vk.f.createInstance == nil: return fail("vkCreateInstance missing")
  # (MoltenVK and other drivers that are not all of Vulkan: asked for by name, on macOS)
  var exts: seq[cstring]
  var flags = 0'u32
  if vk.f.enumerateInstanceExtensionProperties != nil:
    var n = 0'u32
    if vk.f.enumerateInstanceExtensionProperties(nil, addr n, nil) == 0 and n > 0:
      var props = newSeq[VkExtensionProperties](n)
      discard vk.f.enumerateInstanceExtensionProperties(nil, addr n, addr props[0])
      for p in props:
        let name = $cast[cstring](unsafeAddr p.extensionName[0])
        if name == "VK_KHR_portability_enumeration":
          exts.add "VK_KHR_portability_enumeration"
          flags = PortabilityEnumeration
        # (0.99.1: a window's surface, for frames shown through Vulkan -- `vulkanFrames`)
        elif name in SurfaceExts:
          exts.add cstring(SurfaceExts[SurfaceExts.find(name)])
          vk.surfaceExts.add name
        # (0.99.29, RETRO_FRONT_BUFFER=1: what a shared presentable image needs -- front-buffer ink)
        elif name == "VK_KHR_get_surface_capabilities2" and getEnv("RETRO_FRONT_BUFFER") == "1":
          exts.add "VK_KHR_get_surface_capabilities2"
          vk.caps2 = true
        elif name == "VK_KHR_get_physical_device_properties2" and getEnv("RETRO_FRONT_BUFFER") == "1":
          exts.add "VK_KHR_get_physical_device_properties2"
  var app = VkApplicationInfo(sType: StApplicationInfo, pApplicationName: "Retro Nim UI",
                              pEngineName: "Retro Nim UI", apiVersion: (1'u32 shl 22) or (1'u32 shl 12))
  var info = VkInstanceCreateInfo(sType: StInstanceCreateInfo, flags: flags, pApplicationInfo: addr app,
                                  enabledExtensionCount: uint32(exts.len),
                                  ppEnabledExtensionNames: if exts.len > 0: addr exts[0] else: nil)
  if vk.f.createInstance(addr info, nil, addr vk.inst) != 0 or vk.inst == nil:
    return fail("vkCreateInstance failed")
  template inst(field, name: untyped) =
    vk.f.field = cast[typeof(vk.f.field)](vk.f.getInstanceProc(vk.inst, name))
    if vk.f.field == nil: return fail(name & " missing")
  inst(enumeratePhysicalDevices, "vkEnumeratePhysicalDevices")
  when defined(linux) and not defined(android):
    if globs.len > 0:
      # (the cards' own drivers gave no device: every driver, as before)
      var n0 = 0'u32
      if vk.f.enumeratePhysicalDevices(vk.inst, addr n0, nil) != 0 or n0 == 0:
        let destroy = cast[typeof(vk.f.destroyInstance)](vk.f.getInstanceProc(vk.inst, "vkDestroyInstance"))
        if destroy != nil: destroy(vk.inst, nil)
        vk.inst = nil
        if vkEarly:
          # (0.99.26: not on the early thread -- the app's thread reads the environment --: it is
          # asked again there, `vulkanReady`)
          vk.tried = false
          return fail("the cards' drivers gave no device")
        delEnv("VK_LOADER_DRIVERS_SELECT")
        if vk.f.createInstance(addr info, nil, addr vk.inst) != 0 or vk.inst == nil:
          return fail("vkCreateInstance failed")
        inst(enumeratePhysicalDevices, "vkEnumeratePhysicalDevices")
  inst(getPhysicalDeviceProperties, "vkGetPhysicalDeviceProperties")
  inst(getPhysicalDeviceQueueFamilyProperties, "vkGetPhysicalDeviceQueueFamilyProperties")
  inst(getPhysicalDeviceMemoryProperties, "vkGetPhysicalDeviceMemoryProperties")
  inst(enumerateDeviceExtensionProperties, "vkEnumerateDeviceExtensionProperties")
  inst(createDevice, "vkCreateDevice")
  inst(getDeviceProc, "vkGetDeviceProcAddr")
  # the device: a discrete GPU first, then an integrated one, a virtual one, the CPU last
  var n = 0'u32
  if vk.f.enumeratePhysicalDevices(vk.inst, addr n, nil) != 0 or n == 0: return fail("no Vulkan device")
  var devs = newSeq[VkHandle](n)
  discard vk.f.enumeratePhysicalDevices(vk.inst, addr n, addr devs[0])
  var best = -1
  var bestRank = -1
  var props: VkDeviceFacts
  for i, d in devs:
    vk.f.getPhysicalDeviceProperties(d, addr props)
    var kind = props.deviceType
    # (0.99.52: Android 11's emulator passes the computer's SwiftShader on as a virtual GPU: known by its name)
    if softDevice($cast[cstring](addr props.deviceName[0])): kind = 4
    var fams = 0'u32
    vk.f.getPhysicalDeviceQueueFamilyProperties(d, addr fams, nil)
    if fams == 0: continue
    var fp = newSeq[VkQueueFamilyProperties](fams)
    vk.f.getPhysicalDeviceQueueFamilyProperties(d, addr fams, addr fp[0])
    var family = -1
    var graphics = false
    for j, f in fp:
      # (0.99.2: a queue that draws too where there is one -- the renderer's Vulkan way)
      if (f.queueFlags and QueueCompute) != 0 and f.queueCount > 0 and
         (family < 0 or (not graphics and (f.queueFlags and 1'u32) != 0)):
        family = j
        graphics = (f.queueFlags and 1'u32) != 0
    if family < 0: continue
    let rank = case kind
      of 2: 4                                  # discrete
      of 1: 3                                  # integrated
      of 3: 2                                  # virtual
      of 4: 1                                  # the CPU
      else: 0
    if rank > bestRank:
      bestRank = rank
      best = i
      vk.family = uint32(family)
      vk.graphics = graphics
      vk.kind = kind
      vk.name = $cast[cstring](addr props.deviceName[0])
      vk.api = props.apiVersion
      vk.maxGroups = props.limits.maxComputeWorkGroupCount[0]
  if best < 0: return fail("no Vulkan device that computes")
  vk.phys = devs[best]
  vk.f.getPhysicalDeviceMemoryProperties(vk.phys, addr vk.mem)
  var devExts: seq[cstring]
  var has: seq[string]
  block:
    var m = 0'u32
    if vk.f.enumerateDeviceExtensionProperties(vk.phys, nil, addr m, nil) == 0 and m > 0:
      var ps = newSeq[VkExtensionProperties](m)
      discard vk.f.enumerateDeviceExtensionProperties(vk.phys, nil, addr m, addr ps[0])
      for p in ps:
        let name = $cast[cstring](unsafeAddr p.extensionName[0])
        has.add name
        if name == "VK_KHR_portability_subset":
          devExts.add "VK_KHR_portability_subset"   # (MoltenVK: asked for when there)
        elif name == "VK_KHR_swapchain" and "VK_KHR_surface" in vk.surfaceExts:
          devExts.add "VK_KHR_swapchain"            # (0.99.1: frames shown)
          vk.swapchainOk = true
      # (0.99.24: what changed told to the system with each frame -- it composes only that -- where
      # the device can; after the swapchain's, which it needs. 0.99.59, Qaws' issue 1: not on Android, whose Vulkan
      # hands the rows on as if they were counted from the bottom, and turns them itself where the screen is turned: a
      # screen that takes only what changed refreshed the mirrored part, and lists flickered)
      if not defined(android) and vk.swapchainOk and "VK_KHR_incremental_present" in has and
         getEnv("RETRO_VULKAN_INCREMENTAL") != "0":
        devExts.add "VK_KHR_incremental_present"
        vk.incremental = true
      # (0.99.26: when each frame's light left the screen, where the device tells -- Android's -- for
      # an input's time to the glass and frames paced to the screen)
      vk.timing = false
      if vk.swapchainOk and "VK_GOOGLE_display_timing" in has and getEnv("RETRO_VULKAN_TIMING") != "0":
        devExts.add "VK_GOOGLE_display_timing"
        vk.timing = true
      # (0.99.28, `setLowLatency`: FIFO_LATEST_READY -- in step with the display, never tearing, but
      # the newest frame ready shown at each refresh, none queued behind another --, where the
      # device has it: its extension and its feature)
      vk.latestReady = false
      if vk.swapchainOk and getEnv("RETRO_LOW_LATENCY") == "1":
        if "VK_KHR_present_mode_fifo_latest_ready" in has:
          devExts.add "VK_KHR_present_mode_fifo_latest_ready"
          vk.latestReady = true
        elif "VK_EXT_present_mode_fifo_latest_ready" in has:
          devExts.add "VK_EXT_present_mode_fifo_latest_ready"
          vk.latestReady = true
      # (0.99.29: each pipeline made says whether the cache had it -- the report's "from the cache"
      # was the file's being there, not the pipelines' being in it)
      vk.feedback = false
      if "VK_EXT_pipeline_creation_feedback" in has:
        devExts.add "VK_EXT_pipeline_creation_feedback"
        vk.feedback = true
      # (0.99.29, RETRO_FRONT_BUFFER=1: a window's single image the screen shows as it is drawn --
      # `frontBufferInk` --, where the device has it)
      vk.shared = false
      if vk.swapchainOk and vk.caps2 and "VK_KHR_shared_presentable_image" in has:
        devExts.add "VK_KHR_shared_presentable_image"
        vk.shared = true
  var prio = 1'f32
  var qinfo = VkDeviceQueueCreateInfo(sType: StDeviceQueueCreateInfo, queueFamilyIndex: vk.family,
                                      queueCount: 1, pQueuePriorities: addr prio)
  # (0.99.12, Android, asked for: a video decoder's buffers read in place -- their memory taken
  # from the system's, their YUV turned to RGB by a sampler: two extensions and a feature, where
  # the device has all of them and Vulkan 1.1)
  var ycbcr = VkYcbcrFeatures(sType: 1000156004)             # (VkPhysicalDeviceSamplerYcbcrConversionFeatures)
  when androidApp:
    if (gpuVulkanVideo or getEnv("RETRO_VULKAN_VIDEO") == "1") and vk.api >= ((1'u32 shl 22) or (1'u32 shl 12)) and
       "VK_ANDROID_external_memory_android_hardware_buffer" in has and "VK_EXT_queue_family_foreign" in has:
      let features2 = cast[proc (d: VkHandle; f: ptr VkFeatures2) {.vkcall.}](
        vk.f.getInstanceProc(vk.inst, "vkGetPhysicalDeviceFeatures2"))
      if features2 != nil:
        var f2 = VkFeatures2(sType: 1000059000, pNext: addr ycbcr)   # (VkPhysicalDeviceFeatures2)
        features2(vk.phys, addr f2)
        if ycbcr.samplerYcbcrConversion != 0:
          devExts.add "VK_ANDROID_external_memory_android_hardware_buffer"
          devExts.add "VK_EXT_queue_family_foreign"
          ycbcr = VkYcbcrFeatures(sType: 1000156004, samplerYcbcrConversion: 1)
          vk.ahb = true
  # (0.99.22: ETC2 pictures read as they are, where the device has them: a feature to turn on)
  var feats: array[55, uint32]
  var asked: array[55, uint32]
  let getFeats = cast[proc (d: VkHandle; f: ptr array[55, uint32]) {.vkcall.}](
    vk.f.getInstanceProc(vk.inst, "vkGetPhysicalDeviceFeatures"))
  vk.etc2 = false
  if getFeats != nil and getEnv("RETRO_ETC2") != "0":
    getFeats(vk.phys, addr feats)
    if feats[20] != 0:                     # (textureCompressionETC2)
      asked[20] = 1
      vk.etc2 = true
  var latest = VkLatestReadyFeatures(sType: 1000361000, presentModeFifoLatestReady: 1,
                                     pNext: (if vk.ahb: pointer(addr ycbcr) else: nil))
  var dinfo = VkDeviceCreateInfo(sType: StDeviceCreateInfo,
                                 pNext: (if vk.latestReady: pointer(addr latest)
                                         elif vk.ahb: pointer(addr ycbcr) else: nil),
                                 queueCreateInfoCount: 1, pQueueCreateInfos: addr qinfo,
                                 enabledExtensionCount: uint32(devExts.len),
                                 ppEnabledExtensionNames: if devExts.len > 0: addr devExts[0] else: nil,
                                 pEnabledFeatures: (if vk.etc2: addr asked else: nil))
  vk.dev = nil
  vkMemHeld.clear()               # (0.99.23: a new device's memory counted from nothing)
  vkMemBytes = 0
  vkBlocks.setLen(0)              # (0.99.26: and its blocks)
  blocksAsked()
  vkPiecesNow = 0
  vkPieceBytes = 0
  if vk.ahb and (vk.f.createDevice(vk.phys, addr dinfo, nil, addr vk.dev) != 0 or vk.dev == nil):
    # (a driver that lists them and refuses them: the device as before, videos through OpenGL)
    vk.ahb = false
    devExts.setLen(devExts.len - 2)
    latest.pNext = nil
    dinfo.pNext = if vk.latestReady: pointer(addr latest) else: nil
    dinfo.enabledExtensionCount = uint32(devExts.len)
    vk.dev = nil
  if vk.dev == nil and (vk.f.createDevice(vk.phys, addr dinfo, nil, addr vk.dev) != 0 or vk.dev == nil):
    return fail("vkCreateDevice failed")
  template dev(field, name: untyped) =
    vk.f.field = cast[typeof(vk.f.field)](vk.f.getDeviceProc(vk.dev, name))
    if vk.f.field == nil: return fail(name & " missing")
  dev(getDeviceQueue, "vkGetDeviceQueue")
  dev(createBuffer, "vkCreateBuffer")
  dev(destroyBuffer, "vkDestroyBuffer")
  dev(getBufferMemoryRequirements, "vkGetBufferMemoryRequirements")
  dev(allocateMemory, "vkAllocateMemory")
  dev(freeMemory, "vkFreeMemory")
  dev(bindBufferMemory, "vkBindBufferMemory")
  dev(mapMemory, "vkMapMemory")
  dev(unmapMemory, "vkUnmapMemory")
  dev(createShaderModule, "vkCreateShaderModule")
  dev(createDescriptorSetLayout, "vkCreateDescriptorSetLayout")
  dev(createPipelineLayout, "vkCreatePipelineLayout")
  dev(createComputePipelines, "vkCreateComputePipelines")
  dev(createDescriptorPool, "vkCreateDescriptorPool")
  dev(resetDescriptorPool, "vkResetDescriptorPool")
  dev(allocateDescriptorSets, "vkAllocateDescriptorSets")
  dev(updateDescriptorSets, "vkUpdateDescriptorSets")
  dev(createCommandPool, "vkCreateCommandPool")
  dev(allocateCommandBuffers, "vkAllocateCommandBuffers")
  dev(resetCommandBuffer, "vkResetCommandBuffer")
  dev(beginCommandBuffer, "vkBeginCommandBuffer")
  dev(endCommandBuffer, "vkEndCommandBuffer")
  dev(cmdBindPipeline, "vkCmdBindPipeline")
  dev(cmdBindDescriptorSets, "vkCmdBindDescriptorSets")
  dev(cmdPushConstants, "vkCmdPushConstants")
  dev(cmdDispatch, "vkCmdDispatch")
  dev(queueSubmit, "vkQueueSubmit")
  dev(createFence, "vkCreateFence")
  dev(waitForFences, "vkWaitForFences")
  dev(resetFences, "vkResetFences")
  dev(cmdCopyBuffer, "vkCmdCopyBuffer")
  dev(cmdPipelineBarrier, "vkCmdPipelineBarrier")
  vk.f.getDeviceQueue(vk.dev, vk.family, 0, addr vk.queue)
  # the products' pipeline: three storage buffers, m, k and n pushed
  var binds: array[3, VkDescriptorSetLayoutBinding]
  for i in 0 .. 2:
    binds[i] = VkDescriptorSetLayoutBinding(binding: uint32(i), descriptorType: StorageBuffer,
                                            descriptorCount: 1, stageFlags: StageCompute)
  var linfo = VkDescriptorSetLayoutCreateInfo(sType: StDescriptorSetLayoutCreateInfo, bindingCount: 3,
                                              pBindings: addr binds[0])
  if vk.f.createDescriptorSetLayout(vk.dev, addr linfo, nil, addr vk.setLayout) != 0:
    return fail("vkCreateDescriptorSetLayout failed")
  var push = VkPushConstantRange(stageFlags: StageCompute, offset: 0, size: PushBytes)
  var plinfo = VkPipelineLayoutCreateInfo(sType: StPipelineLayoutCreateInfo, setLayoutCount: 1,
                                          pSetLayouts: addr vk.setLayout, pushConstantRangeCount: 1,
                                          pPushConstantRanges: addr push)
  if vk.f.createPipelineLayout(vk.dev, addr plinfo, nil, addr vk.pipeLayout) != 0:
    return fail("vkCreatePipelineLayout failed")
  proc pipeline(words: openArray[uint32]; into: var VkObj): bool =
    var code = @words
    var sinfo = VkShaderModuleCreateInfo(sType: StShaderModuleCreateInfo, codeSize: csize_t(code.len * 4),
                                         pCode: addr code[0])
    var module: VkObj
    if vk.f.createShaderModule(vk.dev, addr sinfo, nil, addr module) != 0: return false
    var cinfo = VkComputePipelineCreateInfo(sType: StComputePipelineCreateInfo,
      stage: VkPipelineShaderStageCreateInfo(sType: StPipelineShaderStageCreateInfo, stage: StageCompute,
                                             module: module, pName: "main"),
      layout: vk.pipeLayout, basePipelineIndex: -1)
    vk.f.createComputePipelines(vk.dev, 0, 1, addr cinfo, nil, addr into) == 0
  if not pipeline(matmulSpv, vk.pipe): return fail("the products' shader was refused")
  # (0.99.1: softmax and convolutions; without them the CPU does those)
  if not pipeline(softmaxSpv, vk.softmaxPipe): vk.softmaxPipe = 0
  if not pipeline(convSpv, vk.convPipe): vk.convPipe = 0
  # (0.99.1: a GPU with memory of its own -- device-local memory the CPU cannot see -- is given
  # the numbers through staging buffers; one whose memory the CPU sees uses it as it is)
  if vk.kind == 2:
    for i in 0 ..< int(vk.mem.memoryTypeCount):
      let f = vk.mem.memoryTypes[i].propertyFlags
      if (f and DeviceLocal) != 0 and (f and HostVisible) == 0: vk.staged = true
  if getEnv("RETRO_VULKAN_STAGED") == "1": vk.staged = true    # (the tests: that way on any device)
  var size = VkDescriptorPoolSize(typ: StorageBuffer, descriptorCount: 3)
  var poolInfo = VkDescriptorPoolCreateInfo(sType: StDescriptorPoolCreateInfo, maxSets: 1, poolSizeCount: 1,
                                            pPoolSizes: addr size)
  if vk.f.createDescriptorPool(vk.dev, addr poolInfo, nil, addr vk.pool) != 0:
    return fail("vkCreateDescriptorPool failed")
  var cpinfo = VkCommandPoolCreateInfo(sType: StCommandPoolCreateInfo, flags: 2,   # (reset each buffer)
                                       queueFamilyIndex: vk.family)
  if vk.f.createCommandPool(vk.dev, addr cpinfo, nil, addr vk.cmdPool) != 0:
    return fail("vkCreateCommandPool failed")
  var cbinfo = VkCommandBufferAllocateInfo(sType: StCommandBufferAllocateInfo, commandPool: vk.cmdPool,
                                           level: 0, commandBufferCount: 1)
  if vk.f.allocateCommandBuffers(vk.dev, addr cbinfo, addr vk.cmd) != 0: return fail("no command buffer")
  var finfo = VkFenceCreateInfo(sType: StFenceCreateInfo)
  if vk.f.createFence(vk.dev, addr finfo, nil, addr vk.fence) != 0: return fail("vkCreateFence failed")
  if vk.maxGroups == 0: vk.maxGroups = 65535
  vk.ok = true
  true

proc openHere(): bool =
  ## (0.99.21, Linux: only the drivers of the cards there are loaded -- `driverGlobs`; none found
  ## with them: every driver, as before)
  when defined(linux) and not defined(android):
    let globs = driverGlobs()
    if globs.len > 0: putEnv("VK_LOADER_DRIVERS_SELECT", globs)
    defer:
      if globs.len > 0: delEnv("VK_LOADER_DRIVERS_SELECT")   # (not handed to programs it starts)
    open(globs)
  else:
    open("")

var vkEarlyRunning: Atomic[bool]   # (0.99.26: the early thread making the device now)

proc vulkanReady*(): bool =
  ## Vulkan is here, with a device that computes (made the first time it is asked; 0.99.26: by
  ## `vulkanStartEarly`'s thread as the app starts, waited for here).
  while vkEarlyRunning.load: sleep(1)    # (its thread may not have taken the lock yet)
  withLock vkLock:
    {.cast(gcsafe).}:
      if not vk.tried: discard openHere()
      result = vk.ok

var
  vkEarlyGlobsKept = create(string)   # (the drivers the early thread's loader was told: cleared after;
                               # 0.99.47: behind a pointer, the hook at exit reads it)
  vkEarlyStarted = false
when compileOption("threads"):
  var vkEarlyThread: Thread[string]

var vkEarlyMore: proc () {.nimcall, gcsafe.}
  ## (0.99.35: what the early thread does after the device -- the renderer's pipelines, `vdEarly`)

template vkEarlyGlobs: untyped = vkEarlyGlobsKept[]

proc earlyOpen(globs: string) {.thread.} =
  {.cast(gcsafe).}:
    withLock vkLock:
      if not vk.tried:
        vkEarly = true
        let t0 = getMonoTime()
        discard open(globs)
        vkEarly = false
        vkEarlyMs = float((getMonoTime() - t0).inMicroseconds) / 1000
        if vk.ok and vkEarlyMore != nil:
          let t1 = getMonoTime()
          vkEarlyMore()
          vkEarlyPipesMs = float((getMonoTime() - t1).inMicroseconds) / 1000
    vkEarlyRunning.store(false)

proc vulkanStartEarly*() =
  ## (0.99.26) The instance and the device made on a thread of their own while the app starts --
  ## its window, its fonts, its first frame laid out --, not after: Ramsa TV's first frame waited
  ## 52.7 ms for Vulkan's device. `vulkanReady` waits for it. Once. (Without threads: made when
  ## first asked, as before.)
  when compileOption("threads"):
    if vkEarlyStarted or vk.tried: return
    vkEarlyStarted = true
    when defined(linux) and not defined(android):
      # (the loader's drivers told here, on the app's thread: the early thread reads the environment)
      vkEarlyGlobs = driverGlobs()
      if vkEarlyGlobs.len > 0: putEnv("VK_LOADER_DRIVERS_SELECT", vkEarlyGlobs)
    vkEarlyRunning.store(true)
    if not startThread(vkEarlyThread, earlyOpen, vkEarlyGlobs, wait = false):
      # (0.99.59: no thread: made when first asked)
      vkEarlyRunning.store(false)
      vkEarlyStarted = false
      if vkEarlyGlobs.len > 0: delEnv("VK_LOADER_DRIVERS_SELECT")

proc vulkanEarlyEnd*() =
  ## (0.99.26) The early thread done with: waited for, and the loader's drivers taken out of the
  ## environment (not handed to programs the app starts). From the app's thread.
  if not vkEarlyStarted: return
  when compileOption("threads"): joinThread(vkEarlyThread)
  vkEarlyStarted = false
  if vkEarlyGlobs.len > 0:
    delEnv("VK_LOADER_DRIVERS_SELECT")
    vkEarlyGlobs = ""

when compileOption("threads"):
  addExitProc(proc () =
    # (0.99.38: a program that ends while the early thread is still in the driver -- a test over in
    # a moment -- waits for it, five seconds at most: the driver's own code torn down under it
    # aborted the program, "pure virtual method called", the nightly's test_ninepatch)
    var waited = 0
    while vkEarlyRunning.load and waited < 5000:
      sleep(5)
      waited += 5
    if vkEarlyStarted and not vkEarlyRunning.load: vulkanEarlyEnd())

proc vulkanEarlyFinished*(): bool = not vkEarlyRunning.load
  ## (0.99.26) The early thread has ended (or none was started).

proc vulkanEarlyMs*(): float = vkEarlyMs
  ## (0.99.26) How long the early thread took to make the device, ms (0: not made so).

proc vulkanEarlyPipesMs*(): float = vkEarlyPipesMs
  ## (0.99.35) How long the early thread then took to make the renderer's first pipelines -- both a
  ## window's image formats' --, ms (0: not made so).

proc vulkanDevice*(): string =
  ## The device's name ("" without one).
  if vulkanReady(): vk.name else: ""

proc vulkanSoftware*(): bool =
  ## The device is the processor (lavapipe, SwiftShader): slower than the CPU's own vectors.
  vulkanReady() and vk.kind == 4

proc vulkanError*(): string =
  ## Why Vulkan is not here ("" when it is).
  discard vulkanReady()
  vk.error

proc memoryType(bits: uint32; local: bool): int =
  ## (memory the CPU sees and writes straight into -- host-visible and coherent --, or with
  ## `local` the device's own)
  for i in 0 ..< int(vk.mem.memoryTypeCount):
    if (bits and (1'u32 shl i)) == 0: continue
    let f = vk.mem.memoryTypes[i].propertyFlags
    if local:
      if (f and DeviceLocal) != 0: return i
    elif (f and (HostVisible or HostCoherent)) == (HostVisible or HostCoherent): return i
  -1

# ---- (0.99.26) the device's memory in blocks: images and buffers each a piece of one, not an
# allocation of its own -- a phone's driver rounds each allocation up and counts how many there are.
# Images and buffers in blocks apart (no bufferImageGranularity between them); a piece past
# `VkPieceMost` an allocation of its own, as before; a block the CPU sees mapped once, whole.

proc vkAlloc(info: var VkMemoryAllocateInfo; mem: ptr VkObj): bool =
  ## (memory of the device, counted in `vkMemBytes`)
  if vk.f.allocateMemory(vk.dev, addr info, nil, mem) != 0: return false
  vkMemHeld[mem[]] = int64(info.allocationSize)
  vkMemBytes += int64(info.allocationSize)
  true

proc vkFree(mem: VkObj) =
  if mem == 0: return
  vk.f.freeMemory(vk.dev, mem, nil)
  var n: int64
  if vkMemHeld.pop(mem, n): vkMemBytes -= n

proc takeRange(b: var VkBlock; size, align: uint64): int64 =
  ## (the first free range of `b` that holds `size` bytes at `align`: its offset, -1 none)
  let a = max(1'u64, align)
  for i in 0 ..< b.free.len:
    let (at, n) = b.free[i]
    let off = (at + a - 1) div a * a
    if off + size > at + n: continue
    # (what is left before and after the piece stays free -- in place: nothing made)
    let before = off - at
    let after = at + n - off - size
    if before > 0 and after > 0:
      b.free[i] = (at, before)
      b.free.insert((off + size, after), i + 1)
    elif before > 0: b.free[i] = (at, before)
    elif after > 0: b.free[i] = (off + size, after)
    else: b.free.delete(i)
    return int64(off)
  -1

proc giveRange(b: var VkBlock; at, size: uint64) =
  ## (a piece's range free again, joined to the free ranges beside it)
  var i = 0
  while i < b.free.len and b.free[i].at < at: inc i
  b.free.insert((at, size), i)
  if i + 1 < b.free.len and b.free[i].at + b.free[i].size == b.free[i + 1].at:
    b.free[i].size += b.free[i + 1].size
    b.free.delete(i + 1)
  if i > 0 and b.free[i - 1].at + b.free[i - 1].size == b.free[i].at:
    b.free[i - 1].size += b.free[i].size
    b.free.delete(i)

proc vkBlockRangesCheck*(): bool =
  ## (0.99.26, for tests) A block's ranges taken and given back in a shuffled order, aligned: no
  ## two pieces overlap, and all of it is one free range again at the end. No Vulkan needed.
  var b = VkBlock(size: 1 shl 20, free: @[(0'u64, 1'u64 shl 20)])
  var held: seq[tuple[at, size: uint64]]
  var seed = 12345'u32
  for round in 0 ..< 400:
    seed = seed * 1664525 + 1013904223
    if held.len > 0 and (seed shr 28) < 6:
      let k = int(seed shr 8) mod held.len
      giveRange(b, held[k].at, held[k].size)
      held.del(k)
    else:
      let size = uint64(1 + int(seed shr 12) mod 20000)
      let align = [1'u64, 16, 256, 4096][int(seed shr 4) mod 4]
      let off = takeRange(b, size, align)
      if off < 0: continue
      if uint64(off) mod align != 0: return false
      for h in held:
        if uint64(off) < h.at + h.size and h.at < uint64(off) + size: return false
      held.add (uint64(off), size)
  for h in held: giveRange(b, h.at, h.size)
  b.free.len == 1 and b.free[0] == (0'u64, 1'u64 shl 20)

proc vkTake(req: VkMemoryRequirements; typ: int; image: bool): VkPiece =
  ## (0.99.26) Device memory for an image or a buffer: a piece of a block of its memory type and
  ## kind, or an allocation of its own when it is big (or blocks are off). `mem` 0: none.
  let mapIt = not image and (vk.mem.memoryTypes[typ].propertyFlags and HostVisible) != 0
  if VkBlockBytes == 0 or req.size > VkPieceMost:
    var own = VkPiece(blk: -1, size: req.size)
    var ainfo = VkMemoryAllocateInfo(sType: StMemoryAllocateInfo, allocationSize: req.size,
                                     memoryTypeIndex: uint32(typ))
    withLock vkBlockLock:
      if not vkAlloc(ainfo, addr own.mem): return VkPiece(blk: -1)
      if mapIt and vk.f.mapMemory(vk.dev, own.mem, 0, not 0'u64, 0, addr own.data) != 0:
        vkFree(own.mem)
        return VkPiece(blk: -1)
      inc vkPiecesNow
      vkPieceBytes += int64(req.size)
    return own
  withLock vkBlockLock:
    for i in 0 ..< vkBlocks.len:
      template b: untyped = vkBlocks[i]
      if b.mem == 0 or b.typ != typ or b.image != image: continue
      let off = takeRange(b, req.size, req.alignment)
      if off < 0: continue
      inc b.pieces
      inc vkPiecesNow
      vkPieceBytes += int64(req.size)
      return VkPiece(mem: b.mem, offset: uint64(off), size: req.size, blk: i,
                     data: (if b.mapped != nil: cast[pointer](cast[uint](b.mapped) + uint(off)) else: nil))
    # (none with room: a new block, in a place an empty one left if there is one)
    var nb = VkBlock(size: VkBlockBytes, typ: typ, image: image, free: @[(0'u64, VkBlockBytes)])
    var ainfo = VkMemoryAllocateInfo(sType: StMemoryAllocateInfo, allocationSize: VkBlockBytes,
                                     memoryTypeIndex: uint32(typ))
    if not vkAlloc(ainfo, addr nb.mem): return VkPiece(blk: -1)
    if mapIt and vk.f.mapMemory(vk.dev, nb.mem, 0, not 0'u64, 0, addr nb.mapped) != 0:
      vkFree(nb.mem)
      return VkPiece(blk: -1)
    var i = vkBlocks.find(VkBlock())
    if i < 0:
      i = vkBlocks.len
      vkBlocks.add nb
    else: vkBlocks[i] = nb
    let off = takeRange(vkBlocks[i], req.size, req.alignment)
    inc vkBlocks[i].pieces
    inc vkPiecesNow
    vkPieceBytes += int64(req.size)
    return VkPiece(mem: nb.mem, offset: uint64(off), size: req.size, blk: i,
                     data: (if nb.mapped != nil: cast[pointer](cast[uint](nb.mapped) + uint(off)) else: nil))

proc vkGive(p: var VkPiece) =
  ## (0.99.26) A piece let go of (the GPU done with it): its range free again; a block left empty
  ## let go of when another of its kind is empty too (one kept for the next).
  if p.mem == 0: return
  withLock vkBlockLock:
    dec vkPiecesNow
    vkPieceBytes -= int64(p.size)
    if p.blk < 0:
      if p.data != nil: vk.f.unmapMemory(vk.dev, p.mem)
      vkFree(p.mem)
    elif p.blk < vkBlocks.len and vkBlocks[p.blk].mem == p.mem:
      template b: untyped = vkBlocks[p.blk]
      giveRange(b, p.offset, p.size)
      dec b.pieces
      if b.pieces == 0:
        var another = false
        for j, o in vkBlocks:
          if j != p.blk and o.mem != 0 and o.pieces == 0 and o.typ == b.typ and o.image == b.image:
            another = true
        if another:
          if b.mapped != nil: vk.f.unmapMemory(vk.dev, b.mem)
          vkFree(b.mem)
          b = VkBlock()
  p = VkPiece(blk: -1)

proc vkTrimBlocks() =
  ## (0.99.26: at rest, short of memory) The empty blocks let go of.
  withLock vkBlockLock:
    for b in vkBlocks.mitems:
      if b.mem != 0 and b.pieces == 0:
        if b.mapped != nil: vk.f.unmapMemory(vk.dev, b.mem)
        vkFree(b.mem)
        b = VkBlock()

proc vkBlockFacts(): string =
  ## ("12 blocks of 4 MB, 340 pieces in them, 6 of their own")
  var blocks = 0
  var own = vkPiecesNow
  withLock vkBlockLock:
    for b in vkBlocks:
      if b.mem != 0:
        inc blocks
        own -= int64(b.pieces)
  if VkBlockBytes == 0: return $vkMemHeld.len & " allocations, an image or a buffer each"
  $vkMemHeld.len & " allocations: " & $blocks & " blocks of " & $(VkBlockBytes shr 20) & " MB, " &
    $(vkPiecesNow - own) & " images and buffers in them, " & $own & " of their own"

type GpuBuf = object
  buf: VkObj
  mem: VkPiece
  data: pointer                 ## (mapped: what the CPU writes and reads; nil for the device's own)
  cap: int                      ## (its bytes)
  local: bool

proc freeBuf(b: var GpuBuf) =
  if b.buf != 0: vk.f.destroyBuffer(vk.dev, b.buf, nil)
  vkGive(b.mem)
  b = GpuBuf()

proc newBuf(bytes: int; local = false; usage = UsageStorage or UsageTransferSrc or UsageTransferDst): GpuBuf =
  result.cap = max(4, bytes)
  result.local = local
  var info = VkBufferCreateInfo(sType: StBufferCreateInfo, size: uint64(result.cap), usage: usage)
  if vk.f.createBuffer(vk.dev, addr info, nil, addr result.buf) != 0:
    result = GpuBuf()
    return
  var req: VkMemoryRequirements
  vk.f.getBufferMemoryRequirements(vk.dev, result.buf, addr req)
  let t = memoryType(req.memoryTypeBits, local)
  if t < 0:
    freeBuf(result)
    return
  result.mem = vkTake(req, t, image = false)
  if result.mem.mem == 0 or vk.f.bindBufferMemory(vk.dev, result.buf, result.mem.mem, result.mem.offset) != 0:
    freeBuf(result)
    return
  if not local:
    result.data = result.mem.data
    if result.data == nil: freeBuf(result)

# ---- (0.99.1) kept buffers: made once, grown as the work grows, used again by each call; the
# device's own beside each where the GPU has memory of its own (`staged`); and matrices kept there
# whole -- a network's weights, sent once and found again by what they hold

var
  slots: array[4, tuple[host, dev: GpuBuf]]
  keptMats: seq[tuple[key: uint64; bytes: int; buf: GpuBuf; used: int]]
  keptBytes = 0
  keptTick = 0
  keptBudget* = 256 shl 20
    ## (0.99.1) how much of the device's memory matrices kept there (`keep`) may take: the ones
    ## used least lately let go past it.

proc slot(i, bytes: int): bool =
  ## (slot `i` at least `bytes` big: grown -- half again more -- when it is smaller)
  if slots[i].host.buf != 0 and slots[i].host.cap >= bytes: return true
  let want = max(bytes, slots[i].host.cap + slots[i].host.cap div 2)
  freeBuf(slots[i].host)
  freeBuf(slots[i].dev)
  slots[i].host = newBuf(want)
  if slots[i].host.data == nil: return false
  if vk.staged:
    slots[i].dev = newBuf(want, local = true)
    if slots[i].dev.buf == 0: return false
  true

template gpuSide(i: int): GpuBuf =
  (if vk.staged: slots[i].dev else: slots[i].host)

proc contentKey(p: pointer; bytes: int): uint64 =
  ## (a matrix found again by what it holds: FNV-1a of its words, and its size)
  result = 0xcbf29ce484222325'u64 xor uint64(bytes)
  let w = cast[ptr UncheckedArray[uint32]](p)
  for i in 0 ..< bytes div 4: result = (result xor w[i]) * 0x100000001B3'u64

proc keptBuf(p: pointer; bytes: int; fresh: var bool): ptr GpuBuf =
  ## (the device's copy of a matrix kept there: found by its content, else made -- `fresh`: its
  ## numbers still to be sent)
  let key = contentKey(p, bytes)
  inc keptTick
  for i in 0 ..< keptMats.len:
    if keptMats[i].key == key and keptMats[i].bytes == bytes:
      keptMats[i].used = keptTick
      fresh = false
      return addr keptMats[i].buf
  while keptBytes + bytes > keptBudget and keptMats.len > 0:
    var old = 0
    for i in 1 ..< keptMats.len:
      if keptMats[i].used < keptMats[old].used: old = i
    keptBytes -= keptMats[old].bytes
    freeBuf(keptMats[old].buf)
    keptMats.del old
  var b = newBuf(bytes, local = vk.staged)
  if b.buf == 0: return nil
  if not vk.staged: copyMem(b.data, p, bytes)
  keptMats.add (key, bytes, b, keptTick)
  keptBytes += bytes
  fresh = vk.staged
  addr keptMats[^1].buf

proc vulkanKeptBytes*(): int = keptBytes
  ## (0.99.1) The bytes of matrices kept on the device now.

proc barrier(srcStage, dstStage, srcAccess, dstAccess: uint32) =
  var mb = VkMemoryBarrier(sType: StMemoryBarrier, srcAccessMask: srcAccess, dstAccessMask: dstAccess)
  vk.f.cmdPipelineBarrier(vk.cmd, srcStage, dstStage, 0, 1, addr mb, 0, nil, 0, nil)

proc copyBuf(src, dst: GpuBuf; bytes: int) =
  var r = VkBufferCopy(size: uint64(bytes))
  vk.f.cmdCopyBuffer(vk.cmd, src.buf, dst.buf, 1, addr r)

type Upload = tuple[host, dev: GpuBuf; bytes: int]

proc run(pipe: VkObj; bufs: array[3, GpuBuf]; push: openArray[uint32]; gx, gy: int;
         ups: openArray[Upload]; down: Upload): bool =
  ## (one piece of work: its numbers sent -- copies to the device's own memory first when it has
  ## its own --, the shader run on `gx` x `gy` workgroups, its answer brought back; waited for)
  if vk.f.resetDescriptorPool(vk.dev, vk.pool, 0) != 0: return false
  var set: VkObj
  var ainfo = VkDescriptorSetAllocateInfo(sType: StDescriptorSetAllocateInfo, descriptorPool: vk.pool,
                                          descriptorSetCount: 1, pSetLayouts: addr vk.setLayout)
  if vk.f.allocateDescriptorSets(vk.dev, addr ainfo, addr set) != 0: return false
  var infos: array[3, VkDescriptorBufferInfo]
  var writes: array[3, VkWriteDescriptorSet]
  for i in 0 .. 2:
    infos[i] = VkDescriptorBufferInfo(buffer: bufs[i].buf, range: not 0'u64)
    writes[i] = VkWriteDescriptorSet(sType: StWriteDescriptorSet, dstSet: set, dstBinding: uint32(i),
                                     descriptorCount: 1, descriptorType: StorageBuffer,
                                     pBufferInfo: addr infos[i])
  vk.f.updateDescriptorSets(vk.dev, 3, addr writes[0], 0, nil)
  if vk.f.resetCommandBuffer(vk.cmd, 0) != 0: return false
  var begin = VkCommandBufferBeginInfo(sType: StCommandBufferBeginInfo, flags: 1)   # (one time)
  if vk.f.beginCommandBuffer(vk.cmd, addr begin) != 0: return false
  var copied = false
  for u in ups:
    if u.dev.buf != 0 and u.dev.buf != u.host.buf and u.bytes > 0:
      copyBuf(u.host, u.dev, u.bytes)
      copied = true
  if copied: barrier(StageTransfer, StageComputeShader, AccessTransferWrite, AccessShaderRead)
  vk.f.cmdBindPipeline(vk.cmd, BindCompute, pipe)
  vk.f.cmdBindDescriptorSets(vk.cmd, BindCompute, vk.pipeLayout, 0, 1, addr set, 0, nil)
  var words: array[16, uint32]
  for i in 0 ..< min(16, push.len): words[i] = push[i]
  vk.f.cmdPushConstants(vk.cmd, vk.pipeLayout, StageCompute, 0, uint32(push.len * 4), addr words[0])
  vk.f.cmdDispatch(vk.cmd, uint32(gx), uint32(gy), 1)
  if down.dev.buf != 0 and down.dev.buf != down.host.buf:
    barrier(StageComputeShader, StageTransfer, AccessShaderWrite, AccessTransferRead)
    copyBuf(down.dev, down.host, down.bytes)
    barrier(StageTransfer, StageHost, AccessTransferWrite, AccessHostRead)
  else: barrier(StageComputeShader, StageHost, AccessShaderWrite, AccessHostRead)
  if vk.f.endCommandBuffer(vk.cmd) != 0: return false
  var cmd = vk.cmd
  var submit = VkSubmitInfo(sType: StSubmitInfo, commandBufferCount: 1, pCommandBuffers: addr cmd)
  if vk.f.resetFences(vk.dev, 1, addr vk.fence) != 0: return false
  if vk.f.queueSubmit(vk.queue, 1, addr submit, vk.fence) != 0: return false
  # (a minute at most: a device that hangs gives the CPU the work back)
  vk.f.waitForFences(vk.dev, 1, addr vk.fence, 1, 60_000_000_000'u64) == 0

proc send(i: int; p: pointer; bytes: int): Upload =
  ## (numbers into slot `i`: the buffer the CPU sees, and what the shader reads)
  copyMem(slots[i].host.data, p, bytes)
  (slots[i].host, gpuSide(i), bytes)

proc vulkanMatmul*(a, b: openArray[float32]; m, k, n: int; keepA = false; keepB = false): seq[float32] =
  ## `a` (`m` x `k`) times `b` (`k` x `n`), both row by row, on the Vulkan device: `m` x `n`, row
  ## by row -- within rounding of the CPU's (the sums in another order). Empty when it cannot.
  ## 0.99.1: `keepA`, `keepB`: that matrix kept on the device -- a network's weights --, found
  ## again by what it holds the next time and not sent again; the buffers kept between calls.
  result = @[]
  if m <= 0 or n <= 0 or k <= 0 or a.len < m * k or b.len < k * n: return
  if not vulkanReady(): return
  if (n + 15) div 16 > int(vk.maxGroups) or (m + 15) div 16 > int(vk.maxGroups): return
  withLock vkLock:
    {.cast(gcsafe).}:
      if not slot(0, m * k * 4) or not slot(1, k * n * 4) or not slot(2, m * n * 4): return
      var ups: seq[Upload]
      var bufs: array[3, GpuBuf]
      for (i, p, bytes, keep) in [(0, unsafeAddr a[0], m * k * 4, keepA), (1, unsafeAddr b[0], k * n * 4, keepB)]:
        if keep:
          var fresh = false
          let kb = keptBuf(p, bytes, fresh)
          if kb != nil:
            bufs[i] = kb[]
            if fresh:
              copyMem(slots[i].host.data, p, bytes)
              ups.add (slots[i].host, kb[], bytes)
            continue
        let u = send(i, p, bytes)
        ups.add u
        bufs[i] = u.dev
      bufs[2] = gpuSide(2)
      if not run(vk.pipe, bufs, [uint32(m), uint32(k), uint32(n)], (n + 15) div 16, (m + 15) div 16,
                 ups, (slots[2].host, gpuSide(2), m * n * 4)): return
      result = newSeq[float32](m * n)
      copyMem(addr result[0], slots[2].host.data, m * n * 4)

proc vulkanSoftmax*(x: var openArray[float32]; rows, n: int): bool =
  ## (0.99.1) Softmax of each of `rows` rows of `n` numbers of `x`, in place, on the device; false
  ## when it cannot (the CPU then).
  if rows <= 0 or n <= 0 or x.len < rows * n or not vulkanReady() or vk.softmaxPipe == 0: return false
  withLock vkLock:
    {.cast(gcsafe).}:
      if not slot(3, rows * n * 4): return false
      let u = send(3, addr x[0], rows * n * 4)
      let perY = min(rows, int(vk.maxGroups))
      let gy = (rows + perY - 1) div perY
      if gy > int(vk.maxGroups): return false
      if not run(vk.softmaxPipe, [u.dev, u.dev, u.dev], [uint32(n), uint32(rows), uint32(perY)], perY, gy,
                 [u], u): return false
      copyMem(addr x[0], slots[3].host.data, rows * n * 4)
      result = true

proc vulkanConv*(x, w: openArray[float32]; icg, h, wd, ocg, kh, kw, sh, sw, pt, pl, dh, dw, oh, ow: int):
                 seq[float32] =
  ## (0.99.1) A convolution of one group, straight from the picture on the device: `x` its `icg`
  ## channels of `h` x `wd`, `w` its `ocg` x `icg` x `kh` x `kw` weights (kept on the device: found
  ## again by what they hold), strides, paddings (top, left), dilations and the answer's size
  ## `oh` x `ow` as ONNX's Conv has them; the `ocg` channels of the answer, row by row. Empty when
  ## it cannot.
  result = @[]
  if icg <= 0 or ocg <= 0 or kh <= 0 or kw <= 0 or x.len < icg * h * wd or w.len < ocg * icg * kh * kw: return
  if not vulkanReady() or vk.convPipe == 0: return
  let places = oh * ow
  if places <= 0 or (places + 63) div 64 > int(vk.maxGroups) or ocg > int(vk.maxGroups): return
  withLock vkLock:
    {.cast(gcsafe).}:
      if not slot(0, icg * h * wd * 4) or not slot(1, w.len * 4) or not slot(2, ocg * places * 4): return
      var ups = @[send(0, unsafeAddr x[0], icg * h * wd * 4)]
      var fresh = false
      let kb = keptBuf(unsafeAddr w[0], ocg * icg * kh * kw * 4, fresh)
      var wb: GpuBuf
      if kb != nil:
        wb = kb[]
        if fresh:
          copyMem(slots[1].host.data, unsafeAddr w[0], ocg * icg * kh * kw * 4)
          ups.add (slots[1].host, wb, ocg * icg * kh * kw * 4)
      else:
        let u = send(1, unsafeAddr w[0], ocg * icg * kh * kw * 4)
        ups.add u
        wb = u.dev
      let push = [uint32(icg), uint32(h), uint32(wd), uint32(kh), uint32(kw), uint32(sh), uint32(sw),
                  cast[uint32](int32(pt)), cast[uint32](int32(pl)), uint32(dh), uint32(dw), uint32(oh),
                  uint32(ow), uint32(ocg)]
      if not run(vk.convPipe, [ups[0].dev, wb, gpuSide(2)], push, (places + 63) div 64, ocg, ups,
                 (slots[2].host, gpuSide(2), ocg * places * 4)): return
      result = newSeq[float32](ocg * places)
      copyMem(addr result[0], slots[2].host.data, ocg * places * 4)

# ---- (0.99.1) frames shown through Vulkan: a window's swapchain ---------------------------------------
#
# The frame the CPU drew, put on the window by the GPU: its changed rows written into a buffer the
# GPU reads (kept whole between frames), copied into the swapchain's image and presented -- in
# step with the display (FIFO), the copy the GPU's, the window system given a finished image.
# `vulkanFrames` makes the window's surface from what the driver says it is (X11, Windows,
# Wayland, Android).

type
  VkSurfaceCaps = object
    minImageCount, maxImageCount: uint32
    currentW, currentH, minW, minH, maxW, maxH: uint32
    maxImageArrayLayers, supportedTransforms, currentTransform, supportedCompositeAlpha,
      supportedUsageFlags: uint32
  VkSurfaceFormat = object
    format, colorSpace: int32
  VkSwapchainCreateInfo = object
    sType: int32
    pNext: pointer
    flags: VkFlags
    surface: VkObj
    minImageCount: uint32
    imageFormat, imageColorSpace: int32
    imageW, imageH: uint32
    imageArrayLayers, imageUsage: uint32
    imageSharingMode: int32
    queueFamilyIndexCount: uint32
    pQueueFamilyIndices: pointer
    preTransform, compositeAlpha: uint32
    presentMode: int32
    clipped: uint32
    oldSwapchain: VkObj
  VkPresentInfo = object
    sType: int32
    pNext: pointer
    waitSemaphoreCount: uint32
    pWaitSemaphores: ptr VkObj
    swapchainCount: uint32
    pSwapchains: ptr VkObj
    pImageIndices: ptr uint32
    pResults: pointer
  VkRectLayer = object                       # (VK_KHR_incremental_present's)
    x, y: int32
    w, h: uint32
    layer: uint32
  VkPresentRegion = object
    rectangleCount: uint32
    pRectangles: ptr VkRectLayer
  VkPresentRegions = object
    sType: int32
    pNext: pointer
    swapchainCount: uint32
    pRegions: ptr VkPresentRegion
  VkSemaphoreCreateInfo = object
    sType: int32
    pNext: pointer
    flags: VkFlags
  VkImageBarrier = object
    sType: int32
    pNext: pointer
    srcAccessMask, dstAccessMask: uint32
    oldLayout, newLayout: int32
    srcQueueFamilyIndex, dstQueueFamilyIndex: uint32
    image: VkObj
    aspectMask, baseMipLevel, levelCount, baseArrayLayer, layerCount: uint32
  VkBufferImageCopy = object
    bufferOffset: uint64
    bufferRowLength, bufferImageHeight: uint32
    aspectMask, mipLevel, baseArrayLayer, layerCount: uint32
    x, y, z: int32
    w, h, d: uint32
  VkPlatformSurfaceInfo = object
    sType: int32
    pNext: pointer
    flags: VkFlags
    a, b: pointer                 ## (Xlib: Display, Window; Win32: HINSTANCE, HWND; Wayland:
                                  ## wl_display, wl_surface; Android: ANativeWindow, unused)

  FrameFns = object
    surfaceSupport: proc (pd: VkHandle; family: uint32; s: VkObj; ok: ptr uint32): VkResult {.vkcall.}
    surfaceCaps: proc (pd: VkHandle; s: VkObj; c: ptr VkSurfaceCaps): VkResult {.vkcall.}
    surfaceFormats: proc (pd: VkHandle; s: VkObj; n: ptr uint32; f: ptr VkSurfaceFormat): VkResult {.vkcall.}
    destroySurface: proc (inst: VkHandle; s: VkObj; alloc: pointer) {.vkcall.}
    createSwapchain: proc (dev: VkHandle; info: ptr VkSwapchainCreateInfo; alloc: pointer; s: ptr VkObj): VkResult {.vkcall.}
    destroySwapchain: proc (dev: VkHandle; s: VkObj; alloc: pointer) {.vkcall.}
    swapchainImages: proc (dev: VkHandle; s: VkObj; n: ptr uint32; imgs: ptr VkObj): VkResult {.vkcall.}
    acquire: proc (dev: VkHandle; s: VkObj; timeout: uint64; sem, fence: VkObj; index: ptr uint32): VkResult {.vkcall.}
    present: proc (q: VkHandle; info: ptr VkPresentInfo): VkResult {.vkcall.}
    createSemaphore: proc (dev: VkHandle; info: ptr VkSemaphoreCreateInfo; alloc: pointer; s: ptr VkObj): VkResult {.vkcall.}
    copyBufferToImage: proc (c: VkHandle; buf, img: VkObj; layout: int32; n: uint32; r: ptr VkBufferImageCopy) {.vkcall.}
    deviceWaitIdle: proc (dev: VkHandle): VkResult {.vkcall.}

const
  LayoutUndefined = 0'i32
  LayoutTransferDst = 7'i32
  LayoutPresentSrc = 1000001002'i32
  FormatB8G8R8A8Unorm = 44'i32
  PresentFifo = 2'i32
  UsageImageTransferDst = 1'u32
  AspectColor = 1'u32
  ErrorOutOfDate = -1000001004'i32
  Suboptimal = 1000001003'i32

var
  fr: FrameFns
  frSurface, frSwapchain, frAcquired, frDrawn, frFence: VkObj
  frCmd: VkHandle
  frImages: seq[VkObj]
  frW, frH: int
  frStage: GpuBuf
  frStale = true                ## (the swapchain to be made again: sized, or out of date)
  frOn = false
  frError = ""
  frShown = 0

proc makeSurface(kind: string; a, b: pointer): (VkObj, string) =
  ## (the window's surface: "x11" a Display and a Window, "win32" an HINSTANCE and an HWND,
  ## "wayland" a wl_display and a wl_surface, "android" an ANativeWindow)
  let (ext, fnName, sType) = case kind
    of "x11": ("VK_KHR_xlib_surface", "vkCreateXlibSurfaceKHR", 1000004000'i32)
    of "win32": ("VK_KHR_win32_surface", "vkCreateWin32SurfaceKHR", 1000009000'i32)
    of "wayland": ("VK_KHR_wayland_surface", "vkCreateWaylandSurfaceKHR", 1000006000'i32)
    of "android": ("VK_KHR_android_surface", "vkCreateAndroidSurfaceKHR", 1000008000'i32)
    else: ("", "", 0'i32)
  if ext.len == 0 or ext notin vk.surfaceExts: return (0'u64, "no " & kind & " surface here")
  let create = cast[proc (inst: VkHandle; info: ptr VkPlatformSurfaceInfo; alloc: pointer;
                          s: ptr VkObj): VkResult {.vkcall.}](vk.f.getInstanceProc(vk.inst, cstring(fnName)))
  if create == nil: return (0'u64, fnName & " missing")
  var info = if kind == "android": VkPlatformSurfaceInfo(sType: sType, a: a)
             else: VkPlatformSurfaceInfo(sType: sType, a: a, b: b)
  var s: VkObj
  if create(vk.inst, addr info, nil, addr s) != 0 or s == 0: return (0'u64, "the window's surface was refused")
  (s, "")

proc frameFail(why: string): bool =
  frError = why
  false

proc vulkanFramesError*(): string = frError
  ## (0.99.1) Why frames are not shown through Vulkan ("" when they are).

proc vulkanFrames*(kind: string; a, b: pointer): bool =
  ## (0.99.1) The window `kind` ("x11": `a` its Display, `b` its Window; "win32": its HINSTANCE and
  ## HWND; "wayland": its wl_display and wl_surface; "android": its ANativeWindow) shown through
  ## Vulkan from now on: false when it cannot be (no Vulkan, its device not able to show on that
  ## window) -- `vulkanFramesError` says why.
  if not vulkanReady(): return frameFail("no Vulkan: " & vulkanError())
  withLock vkLock:
    {.cast(gcsafe).}:
      if not vk.swapchainOk: return frameFail("the device shows no windows (VK_KHR_swapchain)")
      template inst(field: untyped; name: string) =
        fr.field = cast[typeof(fr.field)](vk.f.getInstanceProc(vk.inst, name))
        if fr.field == nil: return frameFail(name & " missing")
      template dev(field: untyped; name: string) =
        fr.field = cast[typeof(fr.field)](vk.f.getDeviceProc(vk.dev, name))
        if fr.field == nil: return frameFail(name & " missing")
      inst(surfaceSupport, "vkGetPhysicalDeviceSurfaceSupportKHR")
      inst(surfaceCaps, "vkGetPhysicalDeviceSurfaceCapabilitiesKHR")
      inst(surfaceFormats, "vkGetPhysicalDeviceSurfaceFormatsKHR")
      inst(destroySurface, "vkDestroySurfaceKHR")
      dev(createSwapchain, "vkCreateSwapchainKHR")
      dev(destroySwapchain, "vkDestroySwapchainKHR")
      dev(swapchainImages, "vkGetSwapchainImagesKHR")
      dev(acquire, "vkAcquireNextImageKHR")
      dev(present, "vkQueuePresentKHR")
      dev(createSemaphore, "vkCreateSemaphore")
      dev(copyBufferToImage, "vkCmdCopyBufferToImage")
      dev(deviceWaitIdle, "vkDeviceWaitIdle")
      let (s, why) = makeSurface(kind, a, b)
      if s == 0: return frameFail(why)
      frSurface = s
      var ok = 0'u32
      if fr.surfaceSupport(vk.phys, vk.family, frSurface, addr ok) != 0 or ok == 0:
        fr.destroySurface(vk.inst, frSurface, nil)
        frSurface = 0
        return frameFail("the device's queue does not show on this window")
      var sinfo = VkSemaphoreCreateInfo(sType: 9)
      if fr.createSemaphore(vk.dev, addr sinfo, nil, addr frAcquired) != 0 or
         fr.createSemaphore(vk.dev, addr sinfo, nil, addr frDrawn) != 0:
        return frameFail("vkCreateSemaphore failed")
      var finfo = VkFenceCreateInfo(sType: StFenceCreateInfo)
      if vk.f.createFence(vk.dev, addr finfo, nil, addr frFence) != 0: return frameFail("vkCreateFence failed")
      var cbinfo = VkCommandBufferAllocateInfo(sType: StCommandBufferAllocateInfo, commandPool: vk.cmdPool,
                                               level: 0, commandBufferCount: 1)
      if vk.f.allocateCommandBuffers(vk.dev, addr cbinfo, addr frCmd) != 0: return frameFail("no command buffer")
      frOn = true
      frStale = true
      frError = ""
      result = true

const PresentLatestReady* = 1000361000'i32
  ## (0.99.28) VK_PRESENT_MODE_FIFO_LATEST_READY: in step with the display, the newest frame ready.

proc pickPresentMode*(modes: openArray[int32]; tearing, mailbox, latestReady: bool): int32 =
  ## (0.99.28) The present mode a window's frames go with, of those its surface has (`modes`):
  ## `tearing` (RETRO_TEARING=1, a game's) IMMEDIATE -- at once, tearing where it meets the
  ## refresh --, else MAILBOX; `mailbox` (RETRO_VULKAN_MAILBOX=1) MAILBOX; `latestReady` (the
  ## extension on, `setLowLatency`) FIFO_LATEST_READY; FIFO, in step with the display, else.
  if tearing and 0'i32 in modes: return 0
  if (tearing or mailbox) and 1'i32 in modes: return 1
  if latestReady and PresentLatestReady in modes: return PresentLatestReady
  PresentFifo

proc presentModeFor(s: VkObj): int32 =
  ## (FIFO, in step with the display; with RETRO_VULKAN_MAILBOX=1, MAILBOX where the surface has
  ## it: the newest frame shown at the next refresh, none waited for. 0.99.28: FIFO_LATEST_READY with
  ## `setLowLatency`, IMMEDIATE with `setTearing` -- `pickPresentMode`)
  result = PresentFifo
  defer:
    # (0.99.15: at the top of the frame report and the speed log)
    setReportFact("Vulkan's present mode",
                  case result
                  of 0: "IMMEDIATE, tearing (RETRO_TEARING=1)"
                  of 1: "MAILBOX (RETRO_VULKAN_MAILBOX=1" & (if getEnv("RETRO_TEARING") == "1": ", RETRO_TEARING=1)" else: ")")
                  of PresentLatestReady: "FIFO_LATEST_READY, the newest frame at each refresh (RETRO_LOW_LATENCY=1)"
                  else: "FIFO, in step with the display")
  let tearing = getEnv("RETRO_TEARING") == "1"
  let mailbox = getEnv("RETRO_VULKAN_MAILBOX") == "1"
  if not (tearing or mailbox or vk.latestReady): return
  let f = cast[proc (pd: VkHandle; s: VkObj; n: ptr uint32; m: ptr int32): VkResult {.vkcall.}](
    vk.f.getInstanceProc(vk.inst, "vkGetPhysicalDeviceSurfacePresentModesKHR"))
  if f == nil: return
  var n = 0'u32
  discard f(vk.phys, s, addr n, nil)
  var modes = newSeq[int32](n)
  if n > 0: discard f(vk.phys, s, addr n, addr modes[0])
  result = pickPresentMode(modes, tearing, mailbox, vk.latestReady)

proc upright(caps: VkSurfaceCaps): uint32 =
  ## (the swapchain's images shown as they are -- the system turns them for a phone held
  ## sideways -- where it may; else as the screen is now)
  if (caps.supportedTransforms and 1) != 0: 1'u32 else: caps.currentTransform

proc makeSwapchain(w, h: int): bool =
  ## (the swapchain for a frame `w` x `h`, and the buffer its pixels go through)
  var caps: VkSurfaceCaps
  if fr.surfaceCaps(vk.phys, frSurface, addr caps) != 0: return frameFail("the surface's sizes not read")
  var n = 0'u32
  discard fr.surfaceFormats(vk.phys, frSurface, addr n, nil)
  if n == 0: return frameFail("the surface has no formats")
  var fmts = newSeq[VkSurfaceFormat](n)
  discard fr.surfaceFormats(vk.phys, frSurface, addr n, addr fmts[0])
  var fmt = -1
  for i, f in fmts:
    if f.format == FormatB8G8R8A8Unorm: fmt = i         # (the kit's own pixels: B, G, R, A in memory)
  if fmt < 0: return frameFail("the surface takes no B8G8R8A8 pixels")
  if (caps.supportedUsageFlags and UsageImageTransferDst) == 0:
    return frameFail("the surface's images cannot be copied into")
  let iw = if caps.currentW == 0xFFFFFFFF'u32: uint32(w) else: caps.currentW
  let ih = if caps.currentH == 0xFFFFFFFF'u32: uint32(h) else: caps.currentH
  if int(iw) != w or int(ih) != h: return frameFail("the window is " & $iw & "x" & $ih & ", the frame " & $w & "x" & $h)
  var count = max(2'u32, caps.minImageCount)
  if caps.maxImageCount > 0: count = min(count, caps.maxImageCount)
  let alpha = if (caps.supportedCompositeAlpha and 1) != 0: 1'u32 else: caps.supportedCompositeAlpha and (not (caps.supportedCompositeAlpha - 1))
  discard fr.deviceWaitIdle(vk.dev)
  let old = frSwapchain
  var info = VkSwapchainCreateInfo(sType: 1000001000, surface: frSurface, minImageCount: count,
    imageFormat: fmts[fmt].format, imageColorSpace: fmts[fmt].colorSpace, imageW: iw, imageH: ih,
    imageArrayLayers: 1, imageUsage: UsageImageTransferDst, preTransform: upright(caps),
    compositeAlpha: alpha, presentMode: presentModeFor(frSurface), clipped: 1, oldSwapchain: old)
  if fr.createSwapchain(vk.dev, addr info, nil, addr frSwapchain) != 0:
    frSwapchain = old
    return frameFail("vkCreateSwapchainKHR failed")
  if old != 0: fr.destroySwapchain(vk.dev, old, nil)
  var k = 0'u32
  discard fr.swapchainImages(vk.dev, frSwapchain, addr k, nil)
  frImages.setLen(k)
  if k > 0: discard fr.swapchainImages(vk.dev, frSwapchain, addr k, addr frImages[0])
  if frStage.cap < w * h * 4:
    freeBuf(frStage)
    frStage = newBuf(w * h * 4)
    if frStage.data == nil: return frameFail("no buffer for the frame")
  frW = w
  frH = h
  frStale = false
  true

proc imageBarrier(img: VkObj; src, dst: uint32; oldL, newL: int32; srcStage, dstStage: uint32) =
  var b = VkImageBarrier(sType: 45, srcAccessMask: src, dstAccessMask: dst, oldLayout: oldL, newLayout: newL,
                         srcQueueFamilyIndex: not 0'u32, dstQueueFamilyIndex: not 0'u32, image: img,
                         aspectMask: AspectColor, levelCount: 1, layerCount: 1)
  vk.f.cmdPipelineBarrier(frCmd, srcStage, dstStage, 0, 0, nil, 0, nil, 1, addr b)

proc vulkanFramePresent*(px: ptr UncheckedArray[uint32]; w, h: int; rows: openArray[tuple[y0, y1: int]];
                         whole: bool): bool =
  ## (0.99.1) The frame `px` (`w` x `h`, 0x00RRGGBB) shown on the window `vulkanFrames` was given:
  ## the rows changed (`rows`; `whole`: all of it) written into its buffer, the buffer copied into
  ## the swapchain's next image and presented. False when it could not be (the caller shows it
  ## its own way).
  if not frOn or w <= 0 or h <= 0: return false
  withLock vkLock:
    {.cast(gcsafe).}:
      var all = whole
      if frStale or w != frW or h != frH:
        if not makeSwapchain(w, h): return false
        all = true
      let dst = cast[ptr UncheckedArray[uint32]](frStage.data)
      if all: copyMem(dst, px, w * h * 4)
      else:
        for (y0, y1) in rows:
          let a = clamp(y0, 0, h)
          let b = clamp(y1, a, h)
          if b > a: copyMem(addr dst[a * w], addr px[a * w], (b - a) * w * 4)
      var index = 0'u32
      let r = fr.acquire(vk.dev, frSwapchain, 1_000_000_000'u64, frAcquired, 0, addr index)
      if r == ErrorOutOfDate:
        frStale = true
        return false
      if r != 0 and r != Suboptimal: return frameFail("vkAcquireNextImageKHR: " & $r)
      if vk.f.resetCommandBuffer(frCmd, 0) != 0: return false
      var begin = VkCommandBufferBeginInfo(sType: StCommandBufferBeginInfo, flags: 1)
      if vk.f.beginCommandBuffer(frCmd, addr begin) != 0: return false
      let img = frImages[int(index)]
      imageBarrier(img, 0, AccessTransferWrite, LayoutUndefined, LayoutTransferDst, StageTransfer, StageTransfer)
      var region = VkBufferImageCopy(bufferRowLength: uint32(w), bufferImageHeight: uint32(h),
                                     aspectMask: AspectColor, layerCount: 1, w: uint32(w), h: uint32(h), d: 1)
      fr.copyBufferToImage(frCmd, frStage.buf, img, LayoutTransferDst, 1, addr region)
      imageBarrier(img, AccessTransferWrite, 0, LayoutTransferDst, LayoutPresentSrc, StageTransfer, 0x2000'u32)
      if vk.f.endCommandBuffer(frCmd) != 0: return false
      var cmd = frCmd
      var waitStage = StageTransfer
      var submit = VkSubmitInfo(sType: StSubmitInfo, waitSemaphoreCount: 1, pWaitSemaphores: addr frAcquired,
                                pWaitDstStageMask: addr waitStage, commandBufferCount: 1, pCommandBuffers: addr cmd,
                                signalSemaphoreCount: 1, pSignalSemaphores: addr frDrawn)
      if vk.f.resetFences(vk.dev, 1, addr frFence) != 0: return false
      if vk.f.queueSubmit(vk.queue, 1, addr submit, frFence) != 0: return frameFail("vkQueueSubmit failed")
      var sc = frSwapchain
      var pinfo = VkPresentInfo(sType: 1000001001, waitSemaphoreCount: 1, pWaitSemaphores: addr frDrawn,
                                swapchainCount: 1, pSwapchains: addr sc, pImageIndices: addr index)
      let pr = fr.present(vk.queue, addr pinfo)
      # (its buffer read before the next frame writes it)
      discard vk.f.waitForFences(vk.dev, 1, addr frFence, 1, 1_000_000_000'u64)
      if pr == ErrorOutOfDate or pr == Suboptimal: frStale = true
      result = pr == 0 or pr == Suboptimal
      if result: inc frShown

proc vulkanFramesShown*(): int = frShown
  ## (0.99.1) How many frames Vulkan has shown.

proc vulkanFramesOn*(): bool = frOn
  ## (0.99.1) Frames are shown through Vulkan.

proc setVulkanFrames*(on: bool) =
  ## (0.99.1) False: frames shown the driver's way again, the swapchain let go (true: nothing --
  ## `vulkanFrames` starts them). 0.99.37: `vulkanFramesOff()` before.
  if on or not frOn: return
  withLock vkLock:
    {.cast(gcsafe).}:
      discard fr.deviceWaitIdle(vk.dev)
      if frSwapchain != 0: fr.destroySwapchain(vk.dev, frSwapchain, nil)
      if frSurface != 0: fr.destroySurface(vk.inst, frSurface, nil)
      frSwapchain = 0
      frSurface = 0
      frOn = false

include vkframes
include vkdirect
vkEarlyMore = vdEarly           # (0.99.35: the pipelines made on the early thread too)
