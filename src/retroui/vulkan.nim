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

import std/[dynlib, locks, os, strutils]
import vulkanspv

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

  VkMemoryType = object
    propertyFlags: VkFlags
    heapIndex: uint32
  VkMemoryHeap = object
    size: uint64
    flags: VkFlags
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
  UsageStorage = 0x20'u32
  PortabilityEnumeration = 1'u32        # (VK_INSTANCE_CREATE_ENUMERATE_PORTABILITY_BIT_KHR: MoltenVK)

type
  VkFns = object
    getInstanceProc: proc (inst: VkHandle; name: cstring): pointer {.vkcall.}
    createInstance: proc (info: ptr VkInstanceCreateInfo; alloc: pointer; inst: ptr VkHandle): VkResult {.vkcall.}
    enumerateInstanceExtensionProperties: proc (layer: cstring; count: ptr uint32;
                                                props: ptr VkExtensionProperties): VkResult {.vkcall.}
    enumeratePhysicalDevices: proc (inst: VkHandle; count: ptr uint32; devs: ptr VkHandle): VkResult {.vkcall.}
    getPhysicalDeviceProperties: proc (pd: VkHandle; props: pointer) {.vkcall.}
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
    cmd: VkHandle
    maxGroups: uint32
    error: string

var
  vk: VkState
  vkLock: Lock
initLock(vkLock)

proc libNames(): seq[string] =
  when defined(windows): @["vulkan-1.dll"]
  elif defined(macosx): @["libvulkan.1.dylib", "libvulkan.dylib", "libMoltenVK.dylib"]
  elif defined(android): @["libvulkan.so"]
  else: @["libvulkan.so.1", "libvulkan.so"]

proc fail(why: string): bool =
  vk.error = why
  false

proc open(): bool =
  ## (the library, an instance, the best device with compute, the matrices' pipeline)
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
        if $cast[cstring](unsafeAddr p.extensionName[0]) == "VK_KHR_portability_enumeration":
          exts.add "VK_KHR_portability_enumeration"
          flags = PortabilityEnumeration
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
  var props: array[1024, byte]               # (VkPhysicalDeviceProperties: what is read of it)
  for i, d in devs:
    vk.f.getPhysicalDeviceProperties(d, addr props[0])
    let kind = cast[ptr uint32](addr props[16])[]
    var fams = 0'u32
    vk.f.getPhysicalDeviceQueueFamilyProperties(d, addr fams, nil)
    if fams == 0: continue
    var fp = newSeq[VkQueueFamilyProperties](fams)
    vk.f.getPhysicalDeviceQueueFamilyProperties(d, addr fams, addr fp[0])
    var family = -1
    for j, f in fp:
      if (f.queueFlags and QueueCompute) != 0 and f.queueCount > 0:
        family = j
        break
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
      vk.kind = kind
      vk.name = $cast[cstring](addr props[20])
      vk.maxGroups = cast[ptr uint32](addr props[296 + 220])[]   # (limits.maxComputeWorkGroupCount[0])
  if best < 0: return fail("no Vulkan device that computes")
  vk.phys = devs[best]
  vk.f.getPhysicalDeviceMemoryProperties(vk.phys, addr vk.mem)
  var devExts: seq[cstring]
  block:
    var m = 0'u32
    if vk.f.enumerateDeviceExtensionProperties(vk.phys, nil, addr m, nil) == 0 and m > 0:
      var ps = newSeq[VkExtensionProperties](m)
      discard vk.f.enumerateDeviceExtensionProperties(vk.phys, nil, addr m, addr ps[0])
      for p in ps:
        if $cast[cstring](unsafeAddr p.extensionName[0]) == "VK_KHR_portability_subset":
          devExts.add "VK_KHR_portability_subset"   # (MoltenVK: asked for when there)
  var prio = 1'f32
  var qinfo = VkDeviceQueueCreateInfo(sType: StDeviceQueueCreateInfo, queueFamilyIndex: vk.family,
                                      queueCount: 1, pQueuePriorities: addr prio)
  var dinfo = VkDeviceCreateInfo(sType: StDeviceCreateInfo, queueCreateInfoCount: 1, pQueueCreateInfos: addr qinfo,
                                 enabledExtensionCount: uint32(devExts.len),
                                 ppEnabledExtensionNames: if devExts.len > 0: addr devExts[0] else: nil)
  if vk.f.createDevice(vk.phys, addr dinfo, nil, addr vk.dev) != 0 or vk.dev == nil:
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
  var push = VkPushConstantRange(stageFlags: StageCompute, offset: 0, size: 12)
  var plinfo = VkPipelineLayoutCreateInfo(sType: StPipelineLayoutCreateInfo, setLayoutCount: 1,
                                          pSetLayouts: addr vk.setLayout, pushConstantRangeCount: 1,
                                          pPushConstantRanges: addr push)
  if vk.f.createPipelineLayout(vk.dev, addr plinfo, nil, addr vk.pipeLayout) != 0:
    return fail("vkCreatePipelineLayout failed")
  var code = matmulSpv
  var sinfo = VkShaderModuleCreateInfo(sType: StShaderModuleCreateInfo, codeSize: csize_t(code.len * 4),
                                       pCode: addr code[0])
  var module: VkObj
  if vk.f.createShaderModule(vk.dev, addr sinfo, nil, addr module) != 0: return fail("the shader was refused")
  var cinfo = VkComputePipelineCreateInfo(sType: StComputePipelineCreateInfo,
    stage: VkPipelineShaderStageCreateInfo(sType: StPipelineShaderStageCreateInfo, stage: StageCompute,
                                           module: module, pName: "main"),
    layout: vk.pipeLayout, basePipelineIndex: -1)
  if vk.f.createComputePipelines(vk.dev, 0, 1, addr cinfo, nil, addr vk.pipe) != 0:
    return fail("vkCreateComputePipelines failed")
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

proc vulkanReady*(): bool =
  ## Vulkan is here, with a device that computes (made the first time it is asked).
  withLock vkLock:
    {.cast(gcsafe).}:
      if not vk.tried: discard open()
      result = vk.ok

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

proc memoryType(bits: uint32): int =
  ## (memory the CPU sees and writes straight into: host-visible and coherent)
  for i in 0 ..< int(vk.mem.memoryTypeCount):
    if (bits and (1'u32 shl i)) != 0 and
       (vk.mem.memoryTypes[i].propertyFlags and (HostVisible or HostCoherent)) == (HostVisible or HostCoherent):
      return i
  -1

type GpuBuf = object
  buf, mem: VkObj
  data: pointer

proc newBuf(bytes: int): GpuBuf =
  var info = VkBufferCreateInfo(sType: StBufferCreateInfo, size: uint64(max(4, bytes)), usage: UsageStorage)
  if vk.f.createBuffer(vk.dev, addr info, nil, addr result.buf) != 0: return
  var req: VkMemoryRequirements
  vk.f.getBufferMemoryRequirements(vk.dev, result.buf, addr req)
  let t = memoryType(req.memoryTypeBits)
  if t < 0: return
  var ainfo = VkMemoryAllocateInfo(sType: StMemoryAllocateInfo, allocationSize: req.size, memoryTypeIndex: uint32(t))
  if vk.f.allocateMemory(vk.dev, addr ainfo, nil, addr result.mem) != 0: return
  if vk.f.bindBufferMemory(vk.dev, result.buf, result.mem, 0) != 0: return
  if vk.f.mapMemory(vk.dev, result.mem, 0, not 0'u64, 0, addr result.data) != 0: result.data = nil

proc freeBuf(b: GpuBuf) =
  if b.data != nil: vk.f.unmapMemory(vk.dev, b.mem)
  if b.buf != 0: vk.f.destroyBuffer(vk.dev, b.buf, nil)
  if b.mem != 0: vk.f.freeMemory(vk.dev, b.mem, nil)

proc vulkanMatmul*(a, b: openArray[float32]; m, k, n: int): seq[float32] =
  ## `a` (`m` x `k`) times `b` (`k` x `n`), both row by row, on the Vulkan device: `m` x `n`, row
  ## by row -- within rounding of the CPU's (the sums in another order). Empty when it cannot.
  result = @[]
  if m <= 0 or n <= 0 or k <= 0 or a.len < m * k or b.len < k * n: return
  if not vulkanReady(): return
  if (n + 15) div 16 > int(vk.maxGroups) or (m + 15) div 16 > int(vk.maxGroups): return
  withLock vkLock:
    {.cast(gcsafe).}:
      let ba = newBuf(m * k * 4)
      let bb = newBuf(k * n * 4)
      let bc = newBuf(m * n * 4)
      defer:
        freeBuf(ba)
        freeBuf(bb)
        freeBuf(bc)
      if ba.data == nil or bb.data == nil or bc.data == nil: return
      copyMem(ba.data, unsafeAddr a[0], m * k * 4)
      copyMem(bb.data, unsafeAddr b[0], k * n * 4)
      if vk.f.resetDescriptorPool(vk.dev, vk.pool, 0) != 0: return
      var set: VkObj
      var ainfo = VkDescriptorSetAllocateInfo(sType: StDescriptorSetAllocateInfo, descriptorPool: vk.pool,
                                              descriptorSetCount: 1, pSetLayouts: addr vk.setLayout)
      if vk.f.allocateDescriptorSets(vk.dev, addr ainfo, addr set) != 0: return
      var infos = [VkDescriptorBufferInfo(buffer: ba.buf, range: not 0'u64),
                   VkDescriptorBufferInfo(buffer: bb.buf, range: not 0'u64),
                   VkDescriptorBufferInfo(buffer: bc.buf, range: not 0'u64)]
      var writes: array[3, VkWriteDescriptorSet]
      for i in 0 .. 2:
        writes[i] = VkWriteDescriptorSet(sType: StWriteDescriptorSet, dstSet: set, dstBinding: uint32(i),
                                         descriptorCount: 1, descriptorType: StorageBuffer,
                                         pBufferInfo: addr infos[i])
      vk.f.updateDescriptorSets(vk.dev, 3, addr writes[0], 0, nil)
      if vk.f.resetCommandBuffer(vk.cmd, 0) != 0: return
      var begin = VkCommandBufferBeginInfo(sType: StCommandBufferBeginInfo, flags: 1)   # (one time)
      if vk.f.beginCommandBuffer(vk.cmd, addr begin) != 0: return
      vk.f.cmdBindPipeline(vk.cmd, BindCompute, vk.pipe)
      vk.f.cmdBindDescriptorSets(vk.cmd, BindCompute, vk.pipeLayout, 0, 1, addr set, 0, nil)
      var sizes = [uint32(m), uint32(k), uint32(n)]
      vk.f.cmdPushConstants(vk.cmd, vk.pipeLayout, StageCompute, 0, 12, addr sizes[0])
      vk.f.cmdDispatch(vk.cmd, uint32((n + 15) div 16), uint32((m + 15) div 16), 1)
      if vk.f.endCommandBuffer(vk.cmd) != 0: return
      var cmd = vk.cmd
      var submit = VkSubmitInfo(sType: StSubmitInfo, commandBufferCount: 1, pCommandBuffers: addr cmd)
      if vk.f.resetFences(vk.dev, 1, addr vk.fence) != 0: return
      if vk.f.queueSubmit(vk.queue, 1, addr submit, vk.fence) != 0: return
      # (a minute at most: a device that hangs gives the CPU the work back)
      if vk.f.waitForFences(vk.dev, 1, addr vk.fence, 1, 60_000_000_000'u64) != 0: return
      result = newSeq[float32](m * n)
      copyMem(addr result[0], bc.data, m * n * 4)
