/* (0.99.12, Android, the Vulkan renderer: retroui/videotexture) A video's pictures read in place,
 * as the system's decoder leaves them: AHardwareBuffers, their YUV in a format of the driver's own.
 * Each buffer is imported once (VK_ANDROID_external_memory_android_hardware_buffer) and kept while
 * an ImageReader cycles through a few; a sampler of its format's (VkSamplerYcbcrConversion,
 * immutable in a set layout of its own) turns its YUV to RGB, and a pipeline of its own draws it
 * over all of one of the kit's textures. Called by vkdirect (vulkan.nim) on the thread frames are
 * drawn on; the device's extensions and the conversion's feature asked for by vulkan.nim.
 *
 * Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
 */
#define VK_USE_PLATFORM_ANDROID_KHR 1
#define VK_NO_PROTOTYPES 1
#include <vulkan/vulkan.h>
#include <android/hardware_buffer.h>
#include <dlfcn.h>
#include <string.h>

#define KEEP 8                 /* buffers kept imported (an ImageReader's few, a size change's) */

typedef struct {
  AHardwareBuffer *buf;        /* (held: acquired) */
  VkImage img;
  VkDeviceMemory mem;
  VkImageView view;
  VkDescriptorSet set;
  uint64_t used;               /* the draw it was last in */
  int owner;                   /* the kit's texture it was drawn into */
} Entry;

static struct {
  int open;
  VkDevice dev;
  VkRenderPass pass;
  uint32_t family;
  VkPhysicalDeviceMemoryProperties memProps;
  const uint32_t *vsCode, *fsCode;
  size_t vsBytes, fsBytes;
  /* the conversion and what is made for it: made again for another format */
  uint64_t extFormat;
  VkSamplerYcbcrConversion conv;
  VkSampler sampler;
  VkDescriptorSetLayout setLayout;
  VkPipelineLayout layout;
  VkPipeline pipe;
  VkDescriptorPool pool;
  Entry e[KEEP];
  int now;
  uint64_t draws;
  void (*acquire)(AHardwareBuffer *);
  void (*release)(AHardwareBuffer *);
  void (*describe)(const AHardwareBuffer *, AHardwareBuffer_Desc *);
#define FN(n) PFN_##n n
  FN(vkGetAndroidHardwareBufferPropertiesANDROID);
  FN(vkCreateSamplerYcbcrConversion); FN(vkDestroySamplerYcbcrConversion);
  FN(vkCreateSampler); FN(vkDestroySampler);
  FN(vkCreateDescriptorSetLayout); FN(vkDestroyDescriptorSetLayout);
  FN(vkCreatePipelineLayout); FN(vkDestroyPipelineLayout);
  FN(vkCreateShaderModule); FN(vkDestroyShaderModule);
  FN(vkCreateGraphicsPipelines); FN(vkDestroyPipeline);
  FN(vkCreateDescriptorPool); FN(vkDestroyDescriptorPool);
  FN(vkAllocateDescriptorSets); FN(vkFreeDescriptorSets); FN(vkUpdateDescriptorSets);
  FN(vkCreateImage); FN(vkDestroyImage); FN(vkBindImageMemory);
  FN(vkAllocateMemory); FN(vkFreeMemory);
  FN(vkCreateImageView); FN(vkDestroyImageView);
  FN(vkCmdPipelineBarrier); FN(vkCmdBindPipeline); FN(vkCmdBindDescriptorSets);
  FN(vkCmdPushConstants); FN(vkCmdDraw);
  FN(vkDeviceWaitIdle);
#undef FN
} v;

static void dropEntry(Entry *e) {
  if (e->set) v.vkFreeDescriptorSets(v.dev, v.pool, 1, &e->set);
  if (e->view) v.vkDestroyImageView(v.dev, e->view, NULL);
  if (e->img) v.vkDestroyImage(v.dev, e->img, NULL);
  if (e->mem) v.vkFreeMemory(v.dev, e->mem, NULL);
  if (e->buf) v.release(e->buf);
  memset(e, 0, sizeof *e);
}

static void dropFormat(void) {
  /* (all made for the conversion -- and the buffers imported with it -- let go, the device idle) */
  if (!v.extFormat && !v.conv) return;
  v.vkDeviceWaitIdle(v.dev);
  for (int i = 0; i < KEEP; i++) dropEntry(&v.e[i]);
  if (v.pipe) v.vkDestroyPipeline(v.dev, v.pipe, NULL);
  if (v.layout) v.vkDestroyPipelineLayout(v.dev, v.layout, NULL);
  if (v.pool) v.vkDestroyDescriptorPool(v.dev, v.pool, NULL);
  if (v.setLayout) v.vkDestroyDescriptorSetLayout(v.dev, v.setLayout, NULL);
  if (v.sampler) v.vkDestroySampler(v.dev, v.sampler, NULL);
  if (v.conv) v.vkDestroySamplerYcbcrConversion(v.dev, v.conv, NULL);
  v.pipe = 0; v.layout = 0; v.pool = 0; v.setLayout = 0; v.sampler = 0; v.conv = 0;
  v.extFormat = 0;
  v.now = -1;
}

/* The device the renderer drew with, its render pass (the kit's textures'), its queue's family,
 * the shaders (video.vert, video.frag): 1 when all it needs is there. */
int retro_vkv_open(VkInstance inst, PFN_vkGetInstanceProcAddr gipa, VkPhysicalDevice phys, VkDevice dev,
                   VkRenderPass pass, uint32_t family, const uint32_t *vs, size_t vsBytes,
                   const uint32_t *fs, size_t fsBytes) {
  if (v.open) return 1;
  memset(&v, 0, sizeof v);
  v.now = -1;
  void *lib = dlopen("libandroid.so", RTLD_NOW);   /* (Android 8 and later: not linked, for 7) */
  if (!lib) return 0;
  v.acquire = (void (*)(AHardwareBuffer *))dlsym(lib, "AHardwareBuffer_acquire");
  v.release = (void (*)(AHardwareBuffer *))dlsym(lib, "AHardwareBuffer_release");
  v.describe = (void (*)(const AHardwareBuffer *, AHardwareBuffer_Desc *))dlsym(lib, "AHardwareBuffer_describe");
  PFN_vkGetDeviceProcAddr gdpa = (PFN_vkGetDeviceProcAddr)gipa(inst, "vkGetDeviceProcAddr");
  PFN_vkGetPhysicalDeviceMemoryProperties memProps =
      (PFN_vkGetPhysicalDeviceMemoryProperties)gipa(inst, "vkGetPhysicalDeviceMemoryProperties");
  if (!v.acquire || !v.release || !v.describe || !gdpa || !memProps) return 0;
  memProps(phys, &v.memProps);
  int ok = 1;
#define LOAD(n) if (!(v.n = (PFN_##n)gdpa(dev, #n))) ok = 0
  LOAD(vkGetAndroidHardwareBufferPropertiesANDROID);
  LOAD(vkCreateSamplerYcbcrConversion); LOAD(vkDestroySamplerYcbcrConversion);
  LOAD(vkCreateSampler); LOAD(vkDestroySampler);
  LOAD(vkCreateDescriptorSetLayout); LOAD(vkDestroyDescriptorSetLayout);
  LOAD(vkCreatePipelineLayout); LOAD(vkDestroyPipelineLayout);
  LOAD(vkCreateShaderModule); LOAD(vkDestroyShaderModule);
  LOAD(vkCreateGraphicsPipelines); LOAD(vkDestroyPipeline);
  LOAD(vkCreateDescriptorPool); LOAD(vkDestroyDescriptorPool);
  LOAD(vkAllocateDescriptorSets); LOAD(vkFreeDescriptorSets); LOAD(vkUpdateDescriptorSets);
  LOAD(vkCreateImage); LOAD(vkDestroyImage); LOAD(vkBindImageMemory);
  LOAD(vkAllocateMemory); LOAD(vkFreeMemory);
  LOAD(vkCreateImageView); LOAD(vkDestroyImageView);
  LOAD(vkCmdPipelineBarrier); LOAD(vkCmdBindPipeline); LOAD(vkCmdBindDescriptorSets);
  LOAD(vkCmdPushConstants); LOAD(vkCmdDraw);
  LOAD(vkDeviceWaitIdle);
#undef LOAD
  if (!ok) return 0;
  v.dev = dev;
  v.pass = pass;
  v.family = family;
  v.vsCode = vs; v.vsBytes = vsBytes;
  v.fsCode = fs; v.fsBytes = fsBytes;
  v.open = 1;
  return 1;
}

/* All of it let go of (the renderer stops: before its device goes). */
void retro_vkv_close(void) {
  if (!v.open) return;
  dropFormat();
  v.open = 0;
}

/* What was kept of the buffers drawn into the kit's texture `owner` let go of (it goes). */
void retro_vkv_forget(int owner) {
  if (!v.open) return;
  int any = 0;
  for (int i = 0; i < KEEP; i++) any |= v.e[i].buf && v.e[i].owner == owner;
  if (!any) return;
  v.vkDeviceWaitIdle(v.dev);   /* shortcut: idle once as a video closes, not a fence of each frame's */
  for (int i = 0; i < KEEP; i++)
    if (v.e[i].buf && v.e[i].owner == owner) dropEntry(&v.e[i]);
  v.now = -1;
}

static int makeFormat(const VkAndroidHardwareBufferFormatPropertiesANDROID *f) {
  /* (the conversion of the buffers' format, its sampler, the set layout that holds it, the
   * pipeline that draws with it) */
  VkFilter filter = (f->formatFeatures & VK_FORMAT_FEATURE_SAMPLED_IMAGE_YCBCR_CONVERSION_LINEAR_FILTER_BIT)
                        ? VK_FILTER_LINEAR : VK_FILTER_NEAREST;
  VkExternalFormatANDROID ext = { VK_STRUCTURE_TYPE_EXTERNAL_FORMAT_ANDROID, NULL, f->externalFormat };
  VkSamplerYcbcrConversionCreateInfo ci = { VK_STRUCTURE_TYPE_SAMPLER_YCBCR_CONVERSION_CREATE_INFO, &ext };
  ci.format = VK_FORMAT_UNDEFINED;
  ci.ycbcrModel = f->suggestedYcbcrModel;
  ci.ycbcrRange = f->suggestedYcbcrRange;
  ci.components = f->samplerYcbcrConversionComponents;
  ci.xChromaOffset = f->suggestedXChromaOffset;
  ci.yChromaOffset = f->suggestedYChromaOffset;
  ci.chromaFilter = filter;
  if (v.vkCreateSamplerYcbcrConversion(v.dev, &ci, NULL, &v.conv) != VK_SUCCESS) return 0;
  v.extFormat = f->externalFormat;
  VkSamplerYcbcrConversionInfo convInfo = { VK_STRUCTURE_TYPE_SAMPLER_YCBCR_CONVERSION_INFO, NULL, v.conv };
  VkSamplerCreateInfo si = { VK_STRUCTURE_TYPE_SAMPLER_CREATE_INFO, &convInfo };
  si.magFilter = si.minFilter = filter;   /* (a format without its own filter for chroma: the same) */
  si.mipmapMode = VK_SAMPLER_MIPMAP_MODE_NEAREST;
  si.addressModeU = si.addressModeV = si.addressModeW = VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE;
  si.maxLod = 0;
  if (v.vkCreateSampler(v.dev, &si, NULL, &v.sampler) != VK_SUCCESS) return 0;
  VkDescriptorSetLayoutBinding b = { 0, VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, 1, VK_SHADER_STAGE_FRAGMENT_BIT,
                                     &v.sampler };
  VkDescriptorSetLayoutCreateInfo li = { VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO, NULL, 0, 1, &b };
  if (v.vkCreateDescriptorSetLayout(v.dev, &li, NULL, &v.setLayout) != VK_SUCCESS) return 0;
  /* (a YUV format's picture may take more than one descriptor: room for three each) */
  VkDescriptorPoolSize ps = { VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, KEEP * 3 };
  VkDescriptorPoolCreateInfo pi = { VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO, NULL,
                                    VK_DESCRIPTOR_POOL_CREATE_FREE_DESCRIPTOR_SET_BIT, KEEP, 1, &ps };
  if (v.vkCreateDescriptorPool(v.dev, &pi, NULL, &v.pool) != VK_SUCCESS) return 0;
  VkPushConstantRange push = { VK_SHADER_STAGE_VERTEX_BIT, 0, 32 };
  VkPipelineLayoutCreateInfo pli = { VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO, NULL, 0, 1, &v.setLayout, 1, &push };
  if (v.vkCreatePipelineLayout(v.dev, &pli, NULL, &v.layout) != VK_SUCCESS) return 0;
  VkShaderModule mods[2] = { 0, 0 };
  VkShaderModuleCreateInfo mi = { VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO, NULL, 0, v.vsBytes, v.vsCode };
  int ok = v.vkCreateShaderModule(v.dev, &mi, NULL, &mods[0]) == VK_SUCCESS;
  mi.codeSize = v.fsBytes;
  mi.pCode = v.fsCode;
  ok = ok && v.vkCreateShaderModule(v.dev, &mi, NULL, &mods[1]) == VK_SUCCESS;
  if (ok) {
    VkPipelineShaderStageCreateInfo st[2] = {
      { VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO, NULL, 0, VK_SHADER_STAGE_VERTEX_BIT, mods[0], "main" },
      { VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO, NULL, 0, VK_SHADER_STAGE_FRAGMENT_BIT, mods[1], "main" },
    };
    VkPipelineVertexInputStateCreateInfo vi = { VK_STRUCTURE_TYPE_PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO };
    VkPipelineInputAssemblyStateCreateInfo ia = { VK_STRUCTURE_TYPE_PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO };
    ia.topology = VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST;
    VkPipelineViewportStateCreateInfo vp = { VK_STRUCTURE_TYPE_PIPELINE_VIEWPORT_STATE_CREATE_INFO };
    vp.viewportCount = 1;
    vp.scissorCount = 1;
    VkPipelineRasterizationStateCreateInfo rs = { VK_STRUCTURE_TYPE_PIPELINE_RASTERIZATION_STATE_CREATE_INFO };
    rs.polygonMode = VK_POLYGON_MODE_FILL;
    rs.cullMode = VK_CULL_MODE_NONE;
    rs.lineWidth = 1;
    VkPipelineMultisampleStateCreateInfo ms = { VK_STRUCTURE_TYPE_PIPELINE_MULTISAMPLE_STATE_CREATE_INFO };
    ms.rasterizationSamples = VK_SAMPLE_COUNT_1_BIT;
    VkPipelineColorBlendAttachmentState att = { 0 };
    att.colorWriteMask = 0xF;
    VkPipelineColorBlendStateCreateInfo cb = { VK_STRUCTURE_TYPE_PIPELINE_COLOR_BLEND_STATE_CREATE_INFO };
    cb.attachmentCount = 1;
    cb.pAttachments = &att;
    VkDynamicState dyn[2] = { VK_DYNAMIC_STATE_VIEWPORT, VK_DYNAMIC_STATE_SCISSOR };
    VkPipelineDynamicStateCreateInfo ds = { VK_STRUCTURE_TYPE_PIPELINE_DYNAMIC_STATE_CREATE_INFO, NULL, 0, 2, dyn };
    VkGraphicsPipelineCreateInfo gi = { VK_STRUCTURE_TYPE_GRAPHICS_PIPELINE_CREATE_INFO };
    gi.stageCount = 2;
    gi.pStages = st;
    gi.pVertexInputState = &vi;
    gi.pInputAssemblyState = &ia;
    gi.pViewportState = &vp;
    gi.pRasterizationState = &rs;
    gi.pMultisampleState = &ms;
    gi.pColorBlendState = &cb;
    gi.pDynamicState = &ds;
    gi.layout = v.layout;
    gi.renderPass = v.pass;
    gi.basePipelineIndex = -1;
    ok = v.vkCreateGraphicsPipelines(v.dev, VK_NULL_HANDLE, 1, &gi, NULL, &v.pipe) == VK_SUCCESS;
  }
  for (int i = 0; i < 2; i++) if (mods[i]) v.vkDestroyShaderModule(v.dev, mods[i], NULL);
  return ok;
}

static int import(AHardwareBuffer *buf, const VkAndroidHardwareBufferPropertiesANDROID *p, Entry *e) {
  /* (the buffer's memory bound to an image of its external format, a view through the conversion,
   * its set) */
  AHardwareBuffer_Desc d;
  v.describe(buf, &d);
  VkExternalFormatANDROID ext = { VK_STRUCTURE_TYPE_EXTERNAL_FORMAT_ANDROID, NULL, v.extFormat };
  VkExternalMemoryImageCreateInfo emi = { VK_STRUCTURE_TYPE_EXTERNAL_MEMORY_IMAGE_CREATE_INFO, &ext,
                                          VK_EXTERNAL_MEMORY_HANDLE_TYPE_ANDROID_HARDWARE_BUFFER_BIT_ANDROID };
  VkImageCreateInfo ii = { VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO, &emi };
  ii.imageType = VK_IMAGE_TYPE_2D;
  ii.format = VK_FORMAT_UNDEFINED;
  ii.extent.width = d.width;
  ii.extent.height = d.height;
  ii.extent.depth = 1;
  ii.mipLevels = 1;
  ii.arrayLayers = d.layers ? d.layers : 1;
  ii.samples = VK_SAMPLE_COUNT_1_BIT;
  ii.tiling = VK_IMAGE_TILING_OPTIMAL;
  ii.usage = VK_IMAGE_USAGE_SAMPLED_BIT;
  ii.sharingMode = VK_SHARING_MODE_EXCLUSIVE;
  ii.initialLayout = VK_IMAGE_LAYOUT_UNDEFINED;
  if (v.vkCreateImage(v.dev, &ii, NULL, &e->img) != VK_SUCCESS) return 0;
  uint32_t type = 0;
  while (type < v.memProps.memoryTypeCount && !(p->memoryTypeBits & (1u << type))) type++;
  if (type >= v.memProps.memoryTypeCount) return 0;
  VkImportAndroidHardwareBufferInfoANDROID imp = { VK_STRUCTURE_TYPE_IMPORT_ANDROID_HARDWARE_BUFFER_INFO_ANDROID,
                                                   NULL, buf };
  VkMemoryDedicatedAllocateInfo ded = { VK_STRUCTURE_TYPE_MEMORY_DEDICATED_ALLOCATE_INFO, &imp, e->img, VK_NULL_HANDLE };
  VkMemoryAllocateInfo ai = { VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO, &ded, p->allocationSize, type };
  if (v.vkAllocateMemory(v.dev, &ai, NULL, &e->mem) != VK_SUCCESS) return 0;
  if (v.vkBindImageMemory(v.dev, e->img, e->mem, 0) != VK_SUCCESS) return 0;
  VkSamplerYcbcrConversionInfo convInfo = { VK_STRUCTURE_TYPE_SAMPLER_YCBCR_CONVERSION_INFO, NULL, v.conv };
  VkImageViewCreateInfo vi = { VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO, &convInfo };
  vi.image = e->img;
  vi.viewType = VK_IMAGE_VIEW_TYPE_2D;
  vi.format = VK_FORMAT_UNDEFINED;
  vi.subresourceRange.aspectMask = VK_IMAGE_ASPECT_COLOR_BIT;
  vi.subresourceRange.levelCount = 1;
  vi.subresourceRange.layerCount = 1;
  if (v.vkCreateImageView(v.dev, &vi, NULL, &e->view) != VK_SUCCESS) return 0;
  VkDescriptorSetAllocateInfo sa = { VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO, NULL, v.pool, 1, &v.setLayout };
  if (v.vkAllocateDescriptorSets(v.dev, &sa, &e->set) != VK_SUCCESS) return 0;
  VkDescriptorImageInfo info = { v.sampler, e->view, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL };
  VkWriteDescriptorSet w = { VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, NULL, e->set, 0, 0, 1,
                             VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, &info };
  v.vkUpdateDescriptorSets(v.dev, 1, &w, 0, NULL);
  v.acquire(buf);
  e->buf = buf;
  return 1;
}

static void barrier(VkCommandBuffer cmd, Entry *e, int take) {
  /* (taken from the decoder -- a foreign queue's -- to be read, and given back once read: its
   * contents kept, GENERAL as what the system's side left it in) */
  VkImageMemoryBarrier b = { VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER };
  b.srcAccessMask = take ? 0 : VK_ACCESS_SHADER_READ_BIT;
  b.dstAccessMask = take ? VK_ACCESS_SHADER_READ_BIT : 0;
  b.oldLayout = take ? VK_IMAGE_LAYOUT_GENERAL : VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL;
  b.newLayout = take ? VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL : VK_IMAGE_LAYOUT_GENERAL;
  b.srcQueueFamilyIndex = take ? VK_QUEUE_FAMILY_FOREIGN_EXT : v.family;
  b.dstQueueFamilyIndex = take ? v.family : VK_QUEUE_FAMILY_FOREIGN_EXT;
  b.image = e->img;
  b.subresourceRange.aspectMask = VK_IMAGE_ASPECT_COLOR_BIT;
  b.subresourceRange.levelCount = 1;
  b.subresourceRange.layerCount = 1;
  v.vkCmdPipelineBarrier(cmd, take ? VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT : VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT,
                         take ? VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT : VK_PIPELINE_STAGE_BOTTOM_OF_PIPE_BIT,
                         0, 0, NULL, 0, NULL, 1, &b);
}

/* The buffer `buf` (borrowed: the caller's side keeps it while frames may read it) made ready to be
 * drawn into the kit's texture `owner`: imported if it is new, taken from the decoder -- recorded
 * into `cmd`, outside a render pass. 0 when it cannot (its format's conversion refused...). */
int retro_vkv_take(VkCommandBuffer cmd, AHardwareBuffer *buf, int owner) {
  if (!v.open || !buf) return 0;
  v.now = -1;
  v.draws++;
  int at = -1;
  for (int i = 0; i < KEEP; i++) if (v.e[i].buf == buf) at = i;
  if (at < 0) {
    VkAndroidHardwareBufferFormatPropertiesANDROID f = { VK_STRUCTURE_TYPE_ANDROID_HARDWARE_BUFFER_FORMAT_PROPERTIES_ANDROID };
    VkAndroidHardwareBufferPropertiesANDROID p = { VK_STRUCTURE_TYPE_ANDROID_HARDWARE_BUFFER_PROPERTIES_ANDROID, &f };
    if (v.vkGetAndroidHardwareBufferPropertiesANDROID(v.dev, buf, &p) != VK_SUCCESS || !f.externalFormat) return 0;
    if (f.externalFormat != v.extFormat) {
      dropFormat();
      if (!makeFormat(&f)) { dropFormat(); return 0; }
    }
    /* (room: a free slot, else the one drawn longest ago -- the device idle first) */
    for (int i = 0; i < KEEP && at < 0; i++) if (!v.e[i].buf) at = i;
    if (at < 0) {
      at = 0;
      for (int i = 1; i < KEEP; i++) if (v.e[i].used < v.e[at].used) at = i;
      v.vkDeviceWaitIdle(v.dev);   /* shortcut: rare (a size change's new buffers), not a fence each */
      dropEntry(&v.e[at]);
    }
    if (!import(buf, &p, &v.e[at])) { dropEntry(&v.e[at]); return 0; }
  }
  v.e[at].used = v.draws;
  v.e[at].owner = owner;
  barrier(cmd, &v.e[at], 1);
  v.now = at;
  return 1;
}

/* The buffer taken drawn over all of the render pass begun (its viewport and scissor set): `uv` its
 * top left in the buffer, its top side, its left side (0..1). */
void retro_vkv_draw(VkCommandBuffer cmd, const float *uv) {
  if (!v.open || v.now < 0) return;
  float push[8] = { uv[0], uv[1], 0, 0, uv[2], uv[3], uv[4], uv[5] };
  v.vkCmdBindPipeline(cmd, VK_PIPELINE_BIND_POINT_GRAPHICS, v.pipe);
  v.vkCmdBindDescriptorSets(cmd, VK_PIPELINE_BIND_POINT_GRAPHICS, v.layout, 0, 1, &v.e[v.now].set, 0, NULL);
  v.vkCmdPushConstants(cmd, v.layout, VK_SHADER_STAGE_VERTEX_BIT, 0, sizeof push, push);
  v.vkCmdDraw(cmd, 3, 1, 0, 0);
}

/* The buffer taken given back to the decoder's side (outside the render pass, after it). */
void retro_vkv_give(VkCommandBuffer cmd) {
  if (!v.open || v.now < 0) return;
  barrier(cmd, &v.e[v.now], 0);
  v.now = -1;
}
