/* The GPU renderer's Direct3D 12 backend (0.99.6, retroui/d3d12): GpuBackend written straight
 * against Direct3D 12 on Windows 10 and 11 -- the kit's shaders as HLSL made ahead
 * (retroui/gpushaders), compiled once and kept in the app's cache folder (retroui/d3dshaders); one
 * root signature for every program (its numbers as root constants, its three textures in a table,
 * the samplers fixed but the picture's); a pipeline for each of the few ways it draws, made the
 * first time; two frames in flight, each with its own allocator, ring of what is sent and run of
 * descriptors, used again once its fence says the GPU is done with them. The frame is drawn into a
 * texture of its own kept from frame to frame -- only what changed drawn again --, its rows as
 * OpenGL keeps them, then drawn onto the window's flip model swapchain the right way up. Each
 * resource's state is known and moved before it is used another way; what is let go of is kept
 * until the frame that last used it is done.
 *
 * Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net */

#define COBJMACROS
#define WIN32_LEAN_AND_MEAN
#include <initguid.h>
#include <windows.h>
#include <d3d12.h>
#include <d3d12sdklayers.h>
#include <dxgi1_5.h>
#include <stdint.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "dxgiglass.h"

enum { KindColor, KindMask, Kind565, KindGrayAlpha, KindTarget };
enum { BlOver, BlCopy, BlKeepOut, BlAdd };
enum { PrMain, PrBlit, PrDown, PrBox, PrGlass, PrCopy, PrCut, PrLens, PrMaterial, PrCount };
/* (0.99.34: an app's effects past the kit's programs -- `retroui/effects`, one a number, 32 at most) */
enum { PrEffects = 32, PrAll = PrCount + PrEffects };
enum { PkOver, PkOverSee, PkLcd, PkCopy, PkKeepOut, PkAdd, PkCount };

typedef struct { int32_t first, count; uint32_t tex; bool linear; uint32_t lcd; } RetroBatch;
typedef struct { float x, y, u, v; uint8_t col[4], mode[4]; float shape[4]; } RetroVtx;

typedef struct {
  ID3D12Resource *res;
  D3D12_RESOURCE_STATES state;
  DXGI_FORMAT format;
  UINT mapping;                  /* (how its channels are read: the mask's alpha, gray and alpha) */
  int w, h, kind, used, rtv;     /* (rtv: its render target's place in the heap + 1; 0 none) */
} XTex;

#define QUADS 16384
#define SLOTS 2
#define RING (8 << 20)
#define DESCS 32768              /* (a frame's descriptors: three a draw) */
#define RTVS 512
#define BACKS 2

typedef struct {
  ID3D12CommandAllocator *alloc;
  UINT64 fence;
  ID3D12Resource *ring;
  uint8_t *ringPtr;
  D3D12_GPU_VIRTUAL_ADDRESS ringGpu;
  int ringUsed, descUsed;
  IUnknown **garbage;            /* (let go of once this slot's frame is done) */
  int ngarbage, capgarbage;
} Slot;

static ID3D12Device *dev;
static ID3D12CommandQueue *queue;
static ID3D12GraphicsCommandList *list;
static ID3D12Fence *fence;
static HANDLE fenceEvent;
static UINT64 fenceValue;
static ID3D12InfoQueue *infoq;
static IDXGIFactory4 *factory;
static IDXGISwapChain3 *swap;
static ID3D12Resource *backs[BACKS];
static D3D12_RESOURCE_STATES backState[BACKS];
static int backRtv[BACKS];
static HWND hwnd;
static int swapW, swapH;
static ID3D12RootSignature *rootSig;
static ID3D12DescriptorHeap *srvHeap, *samplerHeap, *rtvHeap;
static UINT srvStep, rtvStep;
static bool rtvUsed[RTVS];
static ID3D12Resource *quadIndex;
static D3D12_SHADER_BYTECODE vsCode[PrAll], psCode[PrAll];
static void *codeMem[PrAll * 2];
static int paramBytes[PrAll];
static ID3D12PipelineState *pipes[PrAll][PkCount][2][2];   /* (program, blend, all four channels, the screen's) */
/* (0.99.11: the pipelines made before, kept by the app in its cache folder -- a library of them, where
 * the device has one: none made again as the first frames are drawn; a stale one the device refuses) */
typedef struct RetroPipeLib RetroPipeLib;   /* (ID3D12PipelineLibrary, Windows 10 1607 on: MinGW's d3d12.h has none) */
typedef struct {
  HRESULT (STDMETHODCALLTYPE *QueryInterface)(RetroPipeLib *, REFIID, void **);
  ULONG (STDMETHODCALLTYPE *AddRef)(RetroPipeLib *);
  ULONG (STDMETHODCALLTYPE *Release)(RetroPipeLib *);
  void *GetPrivateData, *SetPrivateData, *SetPrivateDataInterface, *SetName, *GetDevice;
  HRESULT (STDMETHODCALLTYPE *StorePipeline)(RetroPipeLib *, LPCWSTR, ID3D12PipelineState *);
  HRESULT (STDMETHODCALLTYPE *LoadGraphicsPipeline)(RetroPipeLib *, LPCWSTR, const D3D12_GRAPHICS_PIPELINE_STATE_DESC *,
                                                    REFIID, void **);
  void *LoadComputePipeline;
  SIZE_T (STDMETHODCALLTYPE *GetSerializedSize)(RetroPipeLib *);
  HRESULT (STDMETHODCALLTYPE *Serialize)(RetroPipeLib *, void *, SIZE_T);
} RetroPipeLibVtbl;
struct RetroPipeLib { const RetroPipeLibVtbl *lpVtbl; };
static const GUID RetroIidPipeLib = {0xc64226a8, 0x9201, 0x46af, {0xb4, 0xcc, 0x53, 0xfb, 0x9f, 0xf7, 0x41, 0x4f}};
static RetroPipeLib *lib;
static bool libGrew;
/* (0.99.31: the bytes a library was made from, kept as long as it is -- Direct3D 12 reads them
 * as it goes, not copied: given the Nim side's string, freed as the call returned, a second start
 * read freed memory in LoadGraphicsPipeline, and the exit's Serialize too: CI's crashes) */
static void *libBlob;

static Slot slots[SLOTS];
static int slot;
static bool open;
static XTex *texs;
static int ntex, captex;
static int target, own, standIn, bound = -1;
static bool targetFrame = true, seeThrough, has565, software;
static int clipX, clipY, clipW, clipH;
static int calls, maxTex = 16384, started, lost;
static char err[256], devName[160], version[32];

const char *retro_d3d12_error(void) { return err; }
const char *retro_d3d12_device(void) { return devName; }
const char *retro_d3d12_version(void) { return version; }
int retro_d3d12_max_texture(void) { return maxTex; }
int retro_d3d12_calls(void) { return calls; }
int retro_d3d12_software(void) { return software; }
int retro_d3d12_lost(void) { return lost; }

static void release(IUnknown **p) {
  if (*p) { IUnknown_Release(*p); *p = NULL; }
}
#define REL(p) release((IUnknown **)&(p))

static void dropLib(void) {   /* (0.99.31: the library and the bytes it was made from) */
  REL(lib);
  free(libBlob);
  libBlob = NULL;
}

static int fail(const char *what, HRESULT hr) {
  snprintf(err, sizeof err, "%s (0x%08lx)", what, (unsigned long)hr);
  return 0;
}

static void drainInfo(void) {
  if (!infoq) return;
  UINT64 n = ID3D12InfoQueue_GetNumStoredMessages(infoq);
  for (UINT64 i = 0; i < n; i++) {
    SIZE_T len = 0;
    if (FAILED(ID3D12InfoQueue_GetMessage(infoq, i, NULL, &len)) || len == 0) continue;
    D3D12_MESSAGE *m = malloc(len);
    if (!m) continue;
    if (SUCCEEDED(ID3D12InfoQueue_GetMessage(infoq, i, m, &len))) {
      const char *sev = m->Severity == D3D12_MESSAGE_SEVERITY_CORRUPTION ? "CORRUPTION"
                      : m->Severity == D3D12_MESSAGE_SEVERITY_ERROR ? "ERROR"
                      : m->Severity == D3D12_MESSAGE_SEVERITY_WARNING ? "WARNING" : NULL;
      if (sev) fprintf(stderr, "D3D12 %s: %.*s\n", sev, (int)m->DescriptionByteLength, m->pDescription);
    }
    free(m);
  }
  ID3D12InfoQueue_ClearStoredMessages(infoq);
}

static void checkLost(HRESULT hr) {
  if (hr == DXGI_ERROR_DEVICE_REMOVED || hr == DXGI_ERROR_DEVICE_RESET || hr == DXGI_ERROR_DEVICE_HUNG ||
      (dev && FAILED(ID3D12Device_GetDeviceRemovedReason(dev))))
    lost = 1;
}

/* ---- frames in flight ---------------------------------------------------------------------- */

static void waitFor(UINT64 v) {
  if (v == 0 || ID3D12Fence_GetCompletedValue(fence) >= v) return;
  if (SUCCEEDED(ID3D12Fence_SetEventOnCompletion(fence, v, fenceEvent))) WaitForSingleObject(fenceEvent, 5000);
}

static void throwAway(IUnknown *o) {
  /* (kept until the frame now recorded is done with it) */
  if (!o) return;
  Slot *s = &slots[slot];
  if (!open) {                       /* (no frame being recorded: the last ones done with first) */
    waitFor(fenceValue);
    IUnknown_Release(o);
    return;
  }
  if (s->ngarbage == s->capgarbage) {
    int cap = s->capgarbage ? s->capgarbage * 2 : 32;
    IUnknown **n = realloc(s->garbage, (size_t)cap * sizeof(IUnknown *));
    if (!n) { waitFor(fenceValue); IUnknown_Release(o); return; }
    s->garbage = n;
    s->capgarbage = cap;
  }
  s->garbage[s->ngarbage++] = o;
}

static void emptyGarbage(Slot *s) {
  for (int i = 0; i < s->ngarbage; i++) IUnknown_Release(s->garbage[i]);
  s->ngarbage = 0;
}

static bool ensureCmd(void) {
  /* (the frame's commands begun: its slot's last frame done with -- its allocator, its ring and
   * descriptors used again) */
  if (open) return true;
  if (lost) return false;
  Slot *s = &slots[slot];
  waitFor(s->fence);
  emptyGarbage(s);
  HRESULT hr = ID3D12CommandAllocator_Reset(s->alloc);
  if (SUCCEEDED(hr)) hr = ID3D12GraphicsCommandList_Reset(list, s->alloc, NULL);
  if (FAILED(hr)) { checkLost(hr); fail("the command list not begun", hr); return false; }
  s->ringUsed = 0;
  s->descUsed = 0;
  ID3D12DescriptorHeap *heaps[2] = {srvHeap, samplerHeap};
  ID3D12GraphicsCommandList_SetDescriptorHeaps(list, 2, heaps);
  open = true;
  bound = -1;
  return true;
}

static bool submit(bool wait) {
  if (!open) {
    if (wait) waitFor(fenceValue);
    return true;
  }
  open = false;
  HRESULT hr = ID3D12GraphicsCommandList_Close(list);
  if (FAILED(hr)) { checkLost(hr); return fail("the command list not ended", hr); }
  ID3D12CommandList *l = (ID3D12CommandList *)list;
  ID3D12CommandQueue_ExecuteCommandLists(queue, 1, &l);
  hr = ID3D12CommandQueue_Signal(queue, fence, ++fenceValue);
  if (FAILED(hr)) { checkLost(hr); return fail("the fence not signalled", hr); }
  slots[slot].fence = fenceValue;
  slot = (slot + 1) % SLOTS;
  if (wait) waitFor(fenceValue);
  return true;
}

static void *ringAlloc(int bytes, int align, ID3D12Resource **res, UINT64 *off, D3D12_GPU_VIRTUAL_ADDRESS *gpu) {
  /* (in the slot's ring of what is sent; more than it holds: a buffer of its own, thrown away
   * with the frame) */
  Slot *s = &slots[slot];
  int a = align > 0 ? align : 4;
  int o = (s->ringUsed + a - 1) / a * a;
  if (o + bytes <= RING) {
    s->ringUsed = o + bytes;
    *res = s->ring;
    *off = (UINT64)o;
    if (gpu) *gpu = s->ringGpu + (UINT64)o;
    return s->ringPtr + o;
  }
  D3D12_HEAP_PROPERTIES hp = {D3D12_HEAP_TYPE_UPLOAD, D3D12_CPU_PAGE_PROPERTY_UNKNOWN, D3D12_MEMORY_POOL_UNKNOWN, 1, 1};
  D3D12_RESOURCE_DESC d;
  memset(&d, 0, sizeof d);
  d.Dimension = D3D12_RESOURCE_DIMENSION_BUFFER;
  d.Width = (UINT64)bytes;
  d.Height = 1;
  d.DepthOrArraySize = 1;
  d.MipLevels = 1;
  d.SampleDesc.Count = 1;
  d.Layout = D3D12_TEXTURE_LAYOUT_ROW_MAJOR;
  ID3D12Resource *b = NULL;
  if (FAILED(ID3D12Device_CreateCommittedResource(dev, &hp, D3D12_HEAP_FLAG_NONE, &d, D3D12_RESOURCE_STATE_GENERIC_READ,
                                                  NULL, &IID_ID3D12Resource, (void **)&b))) return NULL;
  void *p = NULL;
  D3D12_RANGE none = {0, 0};
  if (FAILED(ID3D12Resource_Map(b, 0, &none, &p))) { ID3D12Resource_Release(b); return NULL; }
  throwAway((IUnknown *)b);
  *res = b;
  *off = 0;
  if (gpu) *gpu = ID3D12Resource_GetGPUVirtualAddress(b);
  return p;
}

/* ---- textures ------------------------------------------------------------------------------- */

static XTex *texOf(int t) {
  if (t <= 0 || t > ntex || !texs[t - 1].used) return NULL;
  return &texs[t - 1];
}

/* (a heap's first place: through its table, the place it is written to given -- as MinGW's headers
 * and the Windows SDK's since 10.0.22000 both declare it) */
static D3D12_CPU_DESCRIPTOR_HANDLE cpuStart(ID3D12DescriptorHeap *heap) {
  D3D12_CPU_DESCRIPTOR_HANDLE h;
  heap->lpVtbl->GetCPUDescriptorHandleForHeapStart(heap, &h);
  return h;
}

static D3D12_GPU_DESCRIPTOR_HANDLE gpuStart(ID3D12DescriptorHeap *heap) {
  D3D12_GPU_DESCRIPTOR_HANDLE h;
  heap->lpVtbl->GetGPUDescriptorHandleForHeapStart(heap, &h);
  return h;
}

static D3D12_CPU_DESCRIPTOR_HANDLE rtvAt(int i) {
  D3D12_CPU_DESCRIPTOR_HANDLE h = cpuStart(rtvHeap);
  h.ptr += (SIZE_T)i * rtvStep;
  return h;
}

static int rtvTake(void) {
  for (int i = 0; i < RTVS; i++) if (!rtvUsed[i]) { rtvUsed[i] = true; return i + 1; }
  return 0;
}

static void moveTo(ID3D12Resource *r, D3D12_RESOURCE_STATES *now, D3D12_RESOURCE_STATES want) {
  if (*now == want) return;
  D3D12_RESOURCE_BARRIER b;
  memset(&b, 0, sizeof b);
  b.Type = D3D12_RESOURCE_BARRIER_TYPE_TRANSITION;
  b.Transition.pResource = r;
  b.Transition.Subresource = D3D12_RESOURCE_BARRIER_ALL_SUBRESOURCES;
  b.Transition.StateBefore = *now;
  b.Transition.StateAfter = want;
  ID3D12GraphicsCommandList_ResourceBarrier(list, 1, &b);
  *now = want;
}

static void dropTex(XTex *x) {
  if (x->rtv) rtvUsed[x->rtv - 1] = false;   /* (a view's place: nothing the GPU reads later) */
  throwAway((IUnknown *)x->res);
  x->res = NULL;
  x->used = 0;
  x->rtv = 0;
}

#define MAP4(a, b, c, d) D3D12_ENCODE_SHADER_4_COMPONENT_MAPPING(a, b, c, d)

static int newTex(int w, int h, int kind) {
  if (!ensureCmd()) return 0;
  D3D12_RESOURCE_DESC d;
  memset(&d, 0, sizeof d);
  d.Dimension = D3D12_RESOURCE_DIMENSION_TEXTURE2D;
  d.Width = (UINT64)w;
  d.Height = (UINT)h;
  d.DepthOrArraySize = 1;
  d.MipLevels = 1;
  d.SampleDesc.Count = 1;
  d.Layout = D3D12_TEXTURE_LAYOUT_UNKNOWN;
  UINT mapping = D3D12_DEFAULT_SHADER_4_COMPONENT_MAPPING;
  switch (kind) {
    case KindMask:
      d.Format = DXGI_FORMAT_R8_UNORM;
      mapping = MAP4(D3D12_SHADER_COMPONENT_MAPPING_FORCE_VALUE_0, D3D12_SHADER_COMPONENT_MAPPING_FORCE_VALUE_0,
                     D3D12_SHADER_COMPONENT_MAPPING_FORCE_VALUE_0, D3D12_SHADER_COMPONENT_MAPPING_FROM_MEMORY_COMPONENT_0);
      break;
    case KindGrayAlpha:
      d.Format = DXGI_FORMAT_R8G8_UNORM;
      mapping = MAP4(D3D12_SHADER_COMPONENT_MAPPING_FROM_MEMORY_COMPONENT_0, D3D12_SHADER_COMPONENT_MAPPING_FROM_MEMORY_COMPONENT_0,
                     D3D12_SHADER_COMPONENT_MAPPING_FROM_MEMORY_COMPONENT_0, D3D12_SHADER_COMPONENT_MAPPING_FROM_MEMORY_COMPONENT_1);
      break;
    case Kind565: d.Format = has565 ? DXGI_FORMAT_B5G6R5_UNORM : DXGI_FORMAT_R8G8B8A8_UNORM; break;
    default: d.Format = DXGI_FORMAT_R8G8B8A8_UNORM; break;
  }
  bool rt = kind == KindTarget || kind == KindColor;
  if (rt) d.Flags = D3D12_RESOURCE_FLAG_ALLOW_RENDER_TARGET;
  int slotI = -1;
  for (int i = 0; i < ntex; i++)
    if (!texs[i].used && i + 1 != own && i + 1 != standIn) { slotI = i; break; }
  if (slotI < 0) {
    if (ntex == captex) {
      int cap = captex ? captex * 2 : 64;
      XTex *n = realloc(texs, (size_t)cap * sizeof(XTex));
      if (!n) return 0;
      memset(n + captex, 0, (size_t)(cap - captex) * sizeof(XTex));
      texs = n;
      captex = cap;
    }
    slotI = ntex++;
  }
  XTex *x = &texs[slotI];
  memset(x, 0, sizeof *x);
  D3D12_HEAP_PROPERTIES hp = {D3D12_HEAP_TYPE_DEFAULT, D3D12_CPU_PAGE_PROPERTY_UNKNOWN, D3D12_MEMORY_POOL_UNKNOWN, 1, 1};
  D3D12_RESOURCE_STATES first = rt ? D3D12_RESOURCE_STATE_RENDER_TARGET : D3D12_RESOURCE_STATE_COPY_DEST;
  HRESULT hr = ID3D12Device_CreateCommittedResource(dev, &hp, D3D12_HEAP_FLAG_NONE, &d, first, NULL,
                                                     &IID_ID3D12Resource, (void **)&x->res);
  if (FAILED(hr)) { checkLost(hr); return 0; }
  x->state = first;
  if (rt) {
    x->rtv = rtvTake();
    if (!x->rtv) { ID3D12Resource_Release(x->res); x->res = NULL; return 0; }
    ID3D12Device_CreateRenderTargetView(dev, x->res, NULL, rtvAt(x->rtv - 1));
    float zero[4] = {0, 0, 0, 0};
    ID3D12GraphicsCommandList_ClearRenderTargetView(list, rtvAt(x->rtv - 1), zero, 0, NULL);  /* (holds nothing) */
  }
  x->w = w;
  x->h = h;
  x->kind = kind;
  x->format = d.Format;
  x->mapping = mapping;
  x->used = 1;
  return slotI + 1;
}

static int bppOf(int kind) {
  switch (kind) {
    case KindMask: return 1;
    case KindGrayAlpha: return 2;
    case Kind565: return has565 ? 2 : 4;
    default: return 4;
  }
}

void retro_d3d12_update_texture(int t, int kind, int x, int y, int w, int h, const void *data) {
  XTex *tx = texOf(t);
  if (!tx || !data || w <= 0 || h <= 0 || x < 0 || y < 0 || x + w > tx->w || y + h > tx->h || !ensureCmd()) return;
  int bpp = bppOf(kind);
  UINT pitch = (UINT)((w * bpp + 255) / 256 * 256);
  ID3D12Resource *res;
  UINT64 off;
  uint8_t *p = ringAlloc((int)pitch * h, 512, &res, &off, NULL);
  if (!p) return;
  if (kind == Kind565 && !has565) {
    const uint16_t *s = data;
    for (int j = 0; j < h; j++)
      for (int i = 0; i < w; i++) {
        uint16_t v = s[j * w + i];
        uint8_t *q = p + (size_t)j * pitch + (size_t)i * 4;
        q[0] = (uint8_t)(((v >> 11) & 31) * 255 / 31);
        q[1] = (uint8_t)(((v >> 5) & 63) * 255 / 63);
        q[2] = (uint8_t)((v & 31) * 255 / 31);
        q[3] = 255;
      }
  } else {
    for (int j = 0; j < h; j++)
      memcpy(p + (size_t)j * pitch, (const uint8_t *)data + (size_t)j * (size_t)(w * bpp), (size_t)(w * bpp));
  }
  if (bound == t) {                      /* (never written while it is the target) */
    ID3D12GraphicsCommandList_OMSetRenderTargets(list, 0, NULL, FALSE, NULL);
    bound = -1;
  }
  moveTo(tx->res, &tx->state, D3D12_RESOURCE_STATE_COPY_DEST);
  D3D12_TEXTURE_COPY_LOCATION dst, src;
  memset(&dst, 0, sizeof dst);
  memset(&src, 0, sizeof src);
  dst.pResource = tx->res;
  dst.Type = D3D12_TEXTURE_COPY_TYPE_SUBRESOURCE_INDEX;
  src.pResource = res;
  src.Type = D3D12_TEXTURE_COPY_TYPE_PLACED_FOOTPRINT;
  src.PlacedFootprint.Offset = off;
  src.PlacedFootprint.Footprint.Format = tx->format;
  src.PlacedFootprint.Footprint.Width = (UINT)w;
  src.PlacedFootprint.Footprint.Height = (UINT)h;
  src.PlacedFootprint.Footprint.Depth = 1;
  src.PlacedFootprint.Footprint.RowPitch = pitch;
  ID3D12GraphicsCommandList_CopyTextureRegion(list, &dst, (UINT)x, (UINT)y, 0, &src, NULL);
}

int retro_d3d12_new_texture(int w, int h, int kind, const void *data) {
  if (!started || lost || w <= 0 || h <= 0 || w > maxTex || h > maxTex) return 0;
  int t = newTex(w, h, kind);
  if (t && data) retro_d3d12_update_texture(t, kind, 0, 0, w, h, data);
  return t;
}

void retro_d3d12_free_texture(int t) {
  XTex *x = texOf(t);
  if (!x || t == own || t == standIn) return;
  if (bound == t && open) {
    ID3D12GraphicsCommandList_OMSetRenderTargets(list, 0, NULL, FALSE, NULL);
    bound = -1;
  }
  dropTex(x);
  if (target == t) target = own;
}

/* ---- programs, pipelines -------------------------------------------------------------------- */

static int keepCode(D3D12_SHADER_BYTECODE *c, void **mem, const void *code, int len) {
  free(*mem);
  *mem = malloc((size_t)len);
  if (!*mem) return 0;
  memcpy(*mem, code, (size_t)len);
  c->pShaderBytecode = *mem;
  c->BytecodeLength = (SIZE_T)len;
  return 1;
}

static ID3D12PipelineState *pipe(int prog, int pk, bool rgba, bool screen);

int retro_d3d12_program(int i, const void *vcode, int vlen, const void *fcode, int flen, int bytes) {
  if (i < 0 || i >= PrAll || !dev) return 0;
  for (int a = 0; a < PkCount; a++)
    for (int b = 0; b < 2; b++)
      for (int c = 0; c < 2; c++) REL(pipes[i][a][b][c]);
  if (!keepCode(&vsCode[i], &codeMem[i * 2], vcode, vlen) || !keepCode(&psCode[i], &codeMem[i * 2 + 1], fcode, flen))
    return fail("no memory", 0);
  paramBytes[i] = bytes;
  /* (a pipeline made now: a shader the device does not take said here, its kept one compiled again) */
  if (!pipe(i, PkCopy, true, false)) return 0;
  return 1;
}

static ID3D12PipelineState *pipe(int prog, int pk, bool rgba, bool screen) {
  ID3D12PipelineState **p = &pipes[prog][pk][rgba ? 1 : 0][screen ? 1 : 0];
  if (*p) return *p;
  if (!vsCode[prog].pShaderBytecode) return NULL;
  D3D12_INPUT_ELEMENT_DESC mainIn[5] = {
    {"TEXCOORD", 0, DXGI_FORMAT_R32G32_FLOAT, 0, 0, D3D12_INPUT_CLASSIFICATION_PER_VERTEX_DATA, 0},
    {"TEXCOORD", 1, DXGI_FORMAT_R32G32_FLOAT, 0, 8, D3D12_INPUT_CLASSIFICATION_PER_VERTEX_DATA, 0},
    {"TEXCOORD", 2, DXGI_FORMAT_R8G8B8A8_UNORM, 0, 16, D3D12_INPUT_CLASSIFICATION_PER_VERTEX_DATA, 0},
    {"TEXCOORD", 3, DXGI_FORMAT_R8G8B8A8_UNORM, 0, 20, D3D12_INPUT_CLASSIFICATION_PER_VERTEX_DATA, 0},
    {"TEXCOORD", 4, DXGI_FORMAT_R32G32B32A32_FLOAT, 0, 24, D3D12_INPUT_CLASSIFICATION_PER_VERTEX_DATA, 0}};
  D3D12_INPUT_ELEMENT_DESC fxIn[1] = {
    {"TEXCOORD", 0, DXGI_FORMAT_R32G32_FLOAT, 0, 0, D3D12_INPUT_CLASSIFICATION_PER_VERTEX_DATA, 0}};
  D3D12_GRAPHICS_PIPELINE_STATE_DESC d;
  memset(&d, 0, sizeof d);
  d.pRootSignature = rootSig;
  d.VS = vsCode[prog];
  d.PS = psCode[prog];
  d.InputLayout.pInputElementDescs = prog == PrMain ? mainIn : fxIn;
  d.InputLayout.NumElements = prog == PrMain ? 5 : 1;
  d.PrimitiveTopologyType = D3D12_PRIMITIVE_TOPOLOGY_TYPE_TRIANGLE;
  d.NumRenderTargets = 1;
  d.RTVFormats[0] = screen ? DXGI_FORMAT_B8G8R8A8_UNORM : DXGI_FORMAT_R8G8B8A8_UNORM;
  d.SampleDesc.Count = 1;
  d.SampleMask = 0xffffffff;
  d.RasterizerState.FillMode = D3D12_FILL_MODE_SOLID;
  d.RasterizerState.CullMode = D3D12_CULL_MODE_NONE;
  d.RasterizerState.DepthClipEnable = TRUE;
  D3D12_RENDER_TARGET_BLEND_DESC *r = &d.BlendState.RenderTarget[0];
  r->BlendEnable = pk != PkCopy;
  r->LogicOp = D3D12_LOGIC_OP_NOOP;
  r->BlendOp = r->BlendOpAlpha = D3D12_BLEND_OP_ADD;
  r->SrcBlend = r->SrcBlendAlpha = D3D12_BLEND_ONE;
  r->DestBlend = r->DestBlendAlpha = D3D12_BLEND_ZERO;
  switch (pk) {
    case PkOver:
      r->SrcBlend = r->SrcBlendAlpha = D3D12_BLEND_SRC_ALPHA;
      r->DestBlend = r->DestBlendAlpha = D3D12_BLEND_INV_SRC_ALPHA;
      break;
    case PkOverSee:
      r->SrcBlend = D3D12_BLEND_SRC_ALPHA;
      r->SrcBlendAlpha = D3D12_BLEND_ONE;
      r->DestBlend = r->DestBlendAlpha = D3D12_BLEND_INV_SRC_ALPHA;
      break;
    case PkLcd:
      r->SrcBlend = r->SrcBlendAlpha = D3D12_BLEND_BLEND_FACTOR;
      r->DestBlend = D3D12_BLEND_INV_SRC_COLOR;
      r->DestBlendAlpha = D3D12_BLEND_INV_SRC_ALPHA;
      break;
    case PkKeepOut:
      r->SrcBlend = r->SrcBlendAlpha = D3D12_BLEND_ZERO;
      r->DestBlend = r->DestBlendAlpha = D3D12_BLEND_INV_SRC_ALPHA;
      break;
    case PkAdd:
      r->SrcBlend = r->SrcBlendAlpha = D3D12_BLEND_ONE;
      r->DestBlend = r->DestBlendAlpha = D3D12_BLEND_ONE;
      break;
    default: break;
  }
  r->RenderTargetWriteMask = rgba ? D3D12_COLOR_WRITE_ENABLE_ALL
                                  : (D3D12_COLOR_WRITE_ENABLE_RED | D3D12_COLOR_WRITE_ENABLE_GREEN | D3D12_COLOR_WRITE_ENABLE_BLUE);
  WCHAR name[32];
  swprintf(name, 32, L"retro-%d-%d-%d-%d", prog, pk, rgba ? 1 : 0, screen ? 1 : 0);
  if (lib && SUCCEEDED(lib->lpVtbl->LoadGraphicsPipeline(lib, name, &d, &IID_ID3D12PipelineState, (void **)p)))
    return *p;
  *p = NULL;
  HRESULT hr = ID3D12Device_CreateGraphicsPipelineState(dev, &d, &IID_ID3D12PipelineState, (void **)p);
  if (FAILED(hr)) {
    *p = NULL;
    checkLost(hr);
    fail("a pipeline not made", hr);
  } else if (lib && SUCCEEDED(lib->lpVtbl->StorePipeline(lib, name, *p))) libGrew = true;
  return *p;
}

/* (0.99.11) The pipeline library from what the app kept (`len` 0: a new one): where the device has none,
 * nothing kept. Then, when it grew, its bytes for the app to keep. */
int retro_d3d12_cache(const void *data, int len) {
  if (!dev) return 0;
  dropLib();
  ID3D12Device1 *d1 = NULL;
  if (FAILED(ID3D12Device_QueryInterface(dev, &IID_ID3D12Device1, (void **)&d1)) || !d1) return 0;
  if (len > 0 && data) {
    libBlob = malloc((size_t)len);
    if (libBlob) memcpy(libBlob, data, (size_t)len);
  }
  HRESULT hr = libBlob ? ID3D12Device1_CreatePipelineLibrary(d1, libBlob, (SIZE_T)len, &RetroIidPipeLib, (void **)&lib)
                       : E_FAIL;
  if (FAILED(hr)) {                              /* (none kept, another driver's, another kit's: a new one) */
    lib = NULL;
    free(libBlob);
    libBlob = NULL;
    hr = ID3D12Device1_CreatePipelineLibrary(d1, NULL, 0, &RetroIidPipeLib, (void **)&lib);
  }
  ID3D12Device1_Release(d1);
  if (FAILED(hr)) lib = NULL;
  libGrew = false;
  return lib != NULL;
}

int retro_d3d12_cache_size(void) {
  return lib && libGrew ? (int)lib->lpVtbl->GetSerializedSize(lib) : 0;
}

int retro_d3d12_cache_get(void *buf, int len) {
  if (!lib || len <= 0 || FAILED(lib->lpVtbl->Serialize(lib, buf, (SIZE_T)len))) return 0;
  libGrew = false;
  return 1;
}

/* ---- starting, stopping ------------------------------------------------------------------------- */

static int makeRoot(void) {
  /* (every program's: 32 numbers as root constants at b0, textures t0..t2 in a table, s4 and s5
   * nearest, s6 -- the picture's -- from a table: nearest or between its pixels) */
  D3D12_DESCRIPTOR_RANGE srvs = {D3D12_DESCRIPTOR_RANGE_TYPE_SRV, 3, 0, 0, D3D12_DESCRIPTOR_RANGE_OFFSET_APPEND};
  D3D12_DESCRIPTOR_RANGE smp = {D3D12_DESCRIPTOR_RANGE_TYPE_SAMPLER, 1, 6, 0, D3D12_DESCRIPTOR_RANGE_OFFSET_APPEND};
  D3D12_ROOT_PARAMETER ps[3];
  memset(ps, 0, sizeof ps);
  ps[0].ParameterType = D3D12_ROOT_PARAMETER_TYPE_32BIT_CONSTANTS;
  ps[0].Constants.ShaderRegister = 0;
  ps[0].Constants.Num32BitValues = 32;
  ps[0].ShaderVisibility = D3D12_SHADER_VISIBILITY_ALL;
  ps[1].ParameterType = D3D12_ROOT_PARAMETER_TYPE_DESCRIPTOR_TABLE;
  ps[1].DescriptorTable.NumDescriptorRanges = 1;
  ps[1].DescriptorTable.pDescriptorRanges = &srvs;
  ps[1].ShaderVisibility = D3D12_SHADER_VISIBILITY_PIXEL;
  ps[2].ParameterType = D3D12_ROOT_PARAMETER_TYPE_DESCRIPTOR_TABLE;
  ps[2].DescriptorTable.NumDescriptorRanges = 1;
  ps[2].DescriptorTable.pDescriptorRanges = &smp;
  ps[2].ShaderVisibility = D3D12_SHADER_VISIBILITY_PIXEL;
  D3D12_STATIC_SAMPLER_DESC fixed[2];
  memset(fixed, 0, sizeof fixed);
  for (int i = 0; i < 2; i++) {
    fixed[i].Filter = D3D12_FILTER_MIN_MAG_MIP_POINT;
    fixed[i].AddressU = fixed[i].AddressV = fixed[i].AddressW = D3D12_TEXTURE_ADDRESS_MODE_CLAMP;
    fixed[i].MaxAnisotropy = 1;
    fixed[i].ComparisonFunc = D3D12_COMPARISON_FUNC_NEVER;
    fixed[i].MaxLOD = D3D12_FLOAT32_MAX;
    fixed[i].ShaderRegister = 4 + (UINT)i;
    fixed[i].ShaderVisibility = D3D12_SHADER_VISIBILITY_PIXEL;
  }
  D3D12_ROOT_SIGNATURE_DESC rd = {3, ps, 2, fixed, D3D12_ROOT_SIGNATURE_FLAG_ALLOW_INPUT_ASSEMBLER_INPUT_LAYOUT};
  ID3DBlob *blob = NULL, *errs = NULL;
  HRESULT hr = D3D12SerializeRootSignature(&rd, D3D_ROOT_SIGNATURE_VERSION_1, &blob, &errs);
  if (errs) ID3D10Blob_Release(errs);
  if (FAILED(hr)) return fail("the root signature not made", hr);
  hr = ID3D12Device_CreateRootSignature(dev, 0, ID3D10Blob_GetBufferPointer(blob), ID3D10Blob_GetBufferSize(blob),
                                        &IID_ID3D12RootSignature, (void **)&rootSig);
  ID3D10Blob_Release(blob);
  if (FAILED(hr)) return fail("the root signature not made", hr);
  return 1;
}

static void dropBacks(void) {
  for (int i = 0; i < BACKS; i++) {
    REL(backs[i]);
    if (backRtv[i]) rtvUsed[backRtv[i] - 1] = false;
    backRtv[i] = 0;
  }
}

static int getBacks(void) {
  for (int i = 0; i < BACKS; i++) {
    HRESULT hr = IDXGISwapChain3_GetBuffer(swap, (UINT)i, &IID_ID3D12Resource, (void **)&backs[i]);
    if (FAILED(hr)) return fail("the swapchain's buffers", hr);
    backRtv[i] = rtvTake();
    if (!backRtv[i]) return fail("no render target views", 0);
    ID3D12Device_CreateRenderTargetView(dev, backs[i], NULL, rtvAt(backRtv[i] - 1));
    backState[i] = D3D12_RESOURCE_STATE_PRESENT;
  }
  return 1;
}

/* (0.99.28, RETRO_LOW_LATENCY=1: a waitable swapchain, one frame queued at most -- a frame begins once
   the screen has taken the one before, not three behind it) */
static HANDLE latencyWait;
static UINT swapFlags;
/* (0.99.29, RETRO_TEARING=1: frames shown at once, tearing where they meet the refresh, where the
   system lets a window) */
static int tearing;

static int makeSwapchain(int w, int h) {
  const char *ll = getenv("RETRO_LOW_LATENCY"), *te = getenv("RETRO_TEARING");
  swapFlags = ll && strcmp(ll, "1") == 0 ? DXGI_SWAP_CHAIN_FLAG_FRAME_LATENCY_WAITABLE_OBJECT : 0;
  tearing = 0;
  if (te && strcmp(te, "1") == 0) {
    IDXGIFactory5 *f5 = NULL;
    BOOL allow = FALSE;
    if (SUCCEEDED(IDXGIFactory4_QueryInterface(factory, &IID_IDXGIFactory5, (void **)&f5))) {
      if (FAILED(IDXGIFactory5_CheckFeatureSupport(f5, DXGI_FEATURE_PRESENT_ALLOW_TEARING, &allow, sizeof allow)))
        allow = FALSE;
      IDXGIFactory5_Release(f5);
    }
    tearing = allow != FALSE;
    if (tearing) swapFlags |= DXGI_SWAP_CHAIN_FLAG_ALLOW_TEARING;
  }
  DXGI_SWAP_CHAIN_DESC1 d;
  memset(&d, 0, sizeof d);
  d.Width = (UINT)w;
  d.Height = (UINT)h;
  d.Format = DXGI_FORMAT_B8G8R8A8_UNORM;
  d.SampleDesc.Count = 1;
  d.BufferUsage = DXGI_USAGE_RENDER_TARGET_OUTPUT;
  d.BufferCount = BACKS;
  d.Scaling = DXGI_SCALING_STRETCH;
  d.SwapEffect = DXGI_SWAP_EFFECT_FLIP_DISCARD;
  d.AlphaMode = DXGI_ALPHA_MODE_UNSPECIFIED;
  d.Flags = swapFlags;
  IDXGISwapChain1 *s1 = NULL;
  HRESULT hr = IDXGIFactory4_CreateSwapChainForHwnd(factory, (IUnknown *)queue, hwnd, &d, NULL, NULL, &s1);
  if (FAILED(hr) && swapFlags) {
    swapFlags = 0;                                  /* (a system that will not: as before) */
    tearing = 0;
    d.Flags = 0;
    hr = IDXGIFactory4_CreateSwapChainForHwnd(factory, (IUnknown *)queue, hwnd, &d, NULL, NULL, &s1);
  }
  if (FAILED(hr)) return fail("no swapchain for the window", hr);
  hr = IDXGISwapChain1_QueryInterface(s1, &IID_IDXGISwapChain3, (void **)&swap);
  IDXGISwapChain1_Release(s1);
  if (FAILED(hr)) return fail("no DXGI 1.4 swapchain", hr);
  latencyWait = NULL;
  if ((swapFlags & DXGI_SWAP_CHAIN_FLAG_FRAME_LATENCY_WAITABLE_OBJECT) &&
      SUCCEEDED(IDXGISwapChain3_SetMaximumFrameLatency(swap, 1)))
    latencyWait = IDXGISwapChain3_GetFrameLatencyWaitableObject(swap);
  IDXGIFactory4_MakeWindowAssociation(factory, hwnd, DXGI_MWA_NO_ALT_ENTER);
  swapW = w;
  swapH = h;
  return getBacks();
}

static void dropDevice(void) {
  if (queue && fence) {
    submit(true);
    waitFor(fenceValue);
  }
  dropLib();
  for (int s = 0; s < SLOTS; s++) {
    emptyGarbage(&slots[s]);
    free(slots[s].garbage);
    slots[s].garbage = NULL;
    slots[s].capgarbage = 0;
    REL(slots[s].ring);
    REL(slots[s].alloc);
    slots[s].fence = 0;
  }
  open = false;
  for (int i = 0; i < ntex; i++) REL(texs[i].res);
  ntex = 0;
  own = standIn = target = 0;
  bound = -1;
  dropBacks();
  memset(rtvUsed, 0, sizeof rtvUsed);
  for (int i = 0; i < PrAll; i++)
    for (int a = 0; a < PkCount; a++)
      for (int b = 0; b < 2; b++)
        for (int c = 0; c < 2; c++) REL(pipes[i][a][b][c]);
  REL(quadIndex);
  REL(rootSig);
  REL(srvHeap);
  REL(samplerHeap);
  REL(rtvHeap);
  REL(swap);
  if (latencyWait) { CloseHandle(latencyWait); latencyWait = NULL; }
  REL(list);
  REL(fence);
  REL(queue);
  REL(infoq);
  REL(factory);
  REL(dev);
  if (fenceEvent) { CloseHandle(fenceEvent); fenceEvent = NULL; }
  started = 0;
}

static void utf8Of(const WCHAR *w, char *out, int n) {
  if (WideCharToMultiByte(CP_UTF8, 0, w, -1, out, n, NULL, NULL) <= 0) out[0] = 0;
}

static int makeDevice(void) {
  const char *dbg = getenv("RETRO_D3D_DEBUG");
  bool debug = dbg && dbg[0] && dbg[0] != '0';
  if (debug) {
    ID3D12Debug *d = NULL;
    if (SUCCEEDED(D3D12GetDebugInterface(&IID_ID3D12Debug, (void **)&d))) {
      ID3D12Debug_EnableDebugLayer(d);
      ID3D12Debug_Release(d);
    } else return fail("no Direct3D 12 debug layer (Windows' Graphics Tools)", 0);
  }
  HRESULT hr = CreateDXGIFactory1(&IID_IDXGIFactory4, (void **)&factory);
  if (FAILED(hr)) return fail("no DXGI 1.4 factory", hr);
  /* (the first GPU that makes a device -- WARP, Windows' own on the processor, last) */
  const char *warp = getenv("RETRO_D3D_WARP");
  IDXGIAdapter1 *ad = NULL;
  DXGI_ADAPTER_DESC1 ds;
  memset(&ds, 0, sizeof ds);
  if (!(warp && warp[0] == '1')) {
    for (UINT i = 0; IDXGIFactory4_EnumAdapters1(factory, i, &ad) != DXGI_ERROR_NOT_FOUND; i++) {
      IDXGIAdapter1_GetDesc1(ad, &ds);
      if (!(ds.Flags & DXGI_ADAPTER_FLAG_SOFTWARE) &&
          SUCCEEDED(D3D12CreateDevice((IUnknown *)ad, D3D_FEATURE_LEVEL_11_0, &IID_ID3D12Device, (void **)&dev))) break;
      REL(ad);
    }
  }
  if (!dev) {
    REL(ad);
    if (SUCCEEDED(IDXGIFactory4_EnumWarpAdapter(factory, &IID_IDXGIAdapter1, (void **)&ad))) {
      IDXGIAdapter1_GetDesc1(ad, &ds);
      hr = D3D12CreateDevice((IUnknown *)ad, D3D_FEATURE_LEVEL_11_0, &IID_ID3D12Device, (void **)&dev);
    }
  }
  if (!dev) {
    REL(ad);
    return fail("no Direct3D 12 device", hr);
  }
  utf8Of(ds.Description, devName, sizeof devName);
  software = (ds.Flags & DXGI_ADAPTER_FLAG_SOFTWARE) || (ds.VendorId == 0x1414 && ds.DeviceId == 0x8c);
  REL(ad);
  if (strstr(devName, "llvmpipe") || strstr(devName, "SwiftShader") || strstr(devName, "Basic Render")) software = true;
  if (!devName[0]) snprintf(devName, sizeof devName, "Direct3D 12 device");
  if (debug) ID3D12Device_QueryInterface(dev, &IID_ID3D12InfoQueue, (void **)&infoq);
  /* (its highest feature level, for the version said) */
  D3D_FEATURE_LEVEL want[4] = {D3D_FEATURE_LEVEL_12_1, D3D_FEATURE_LEVEL_12_0, D3D_FEATURE_LEVEL_11_1, D3D_FEATURE_LEVEL_11_0};
  D3D12_FEATURE_DATA_FEATURE_LEVELS fl = {4, want, D3D_FEATURE_LEVEL_11_0};
  ID3D12Device_CheckFeatureSupport(dev, D3D12_FEATURE_FEATURE_LEVELS, &fl, sizeof fl);
  snprintf(version, sizeof version, "%d.%d", (int)(fl.MaxSupportedFeatureLevel >> 12) & 15,
           (int)(fl.MaxSupportedFeatureLevel >> 8) & 15);
  D3D12_FEATURE_DATA_FORMAT_SUPPORT f565 = {DXGI_FORMAT_B5G6R5_UNORM, 0, 0};
  has565 = SUCCEEDED(ID3D12Device_CheckFeatureSupport(dev, D3D12_FEATURE_FORMAT_SUPPORT, &f565, sizeof f565)) &&
           (f565.Support1 & D3D12_FORMAT_SUPPORT1_TEXTURE2D) && (f565.Support1 & D3D12_FORMAT_SUPPORT1_SHADER_SAMPLE);
  D3D12_COMMAND_QUEUE_DESC qd = {D3D12_COMMAND_LIST_TYPE_DIRECT, 0, D3D12_COMMAND_QUEUE_FLAG_NONE, 0};
  if (FAILED(hr = ID3D12Device_CreateCommandQueue(dev, &qd, &IID_ID3D12CommandQueue, (void **)&queue)))
    return fail("no command queue", hr);
  if (FAILED(hr = ID3D12Device_CreateFence(dev, 0, D3D12_FENCE_FLAG_NONE, &IID_ID3D12Fence, (void **)&fence)))
    return fail("no fence", hr);
  fenceEvent = CreateEventW(NULL, FALSE, FALSE, NULL);
  fenceValue = 0;
  D3D12_HEAP_PROPERTIES up = {D3D12_HEAP_TYPE_UPLOAD, D3D12_CPU_PAGE_PROPERTY_UNKNOWN, D3D12_MEMORY_POOL_UNKNOWN, 1, 1};
  D3D12_RESOURCE_DESC bd;
  memset(&bd, 0, sizeof bd);
  bd.Dimension = D3D12_RESOURCE_DIMENSION_BUFFER;
  bd.Height = 1;
  bd.DepthOrArraySize = 1;
  bd.MipLevels = 1;
  bd.SampleDesc.Count = 1;
  bd.Layout = D3D12_TEXTURE_LAYOUT_ROW_MAJOR;
  for (int s = 0; s < SLOTS; s++) {
    if (FAILED(hr = ID3D12Device_CreateCommandAllocator(dev, D3D12_COMMAND_LIST_TYPE_DIRECT, &IID_ID3D12CommandAllocator,
                                                        (void **)&slots[s].alloc))) return fail("no command allocator", hr);
    bd.Width = RING;
    if (FAILED(hr = ID3D12Device_CreateCommittedResource(dev, &up, D3D12_HEAP_FLAG_NONE, &bd, D3D12_RESOURCE_STATE_GENERIC_READ,
                                                         NULL, &IID_ID3D12Resource, (void **)&slots[s].ring)))
      return fail("no upload ring", hr);
    D3D12_RANGE none = {0, 0};
    void *p = NULL;
    if (FAILED(hr = ID3D12Resource_Map(slots[s].ring, 0, &none, &p))) return fail("the upload ring not mapped", hr);
    slots[s].ringPtr = p;
    slots[s].ringGpu = ID3D12Resource_GetGPUVirtualAddress(slots[s].ring);
  }
  if (FAILED(hr = ID3D12Device_CreateCommandList(dev, 0, D3D12_COMMAND_LIST_TYPE_DIRECT, slots[0].alloc, NULL,
                                                 &IID_ID3D12GraphicsCommandList, (void **)&list)))
    return fail("no command list", hr);
  ID3D12GraphicsCommandList_Close(list);
  D3D12_DESCRIPTOR_HEAP_DESC hd = {D3D12_DESCRIPTOR_HEAP_TYPE_CBV_SRV_UAV, DESCS * SLOTS, D3D12_DESCRIPTOR_HEAP_FLAG_SHADER_VISIBLE, 0};
  if (FAILED(hr = ID3D12Device_CreateDescriptorHeap(dev, &hd, &IID_ID3D12DescriptorHeap, (void **)&srvHeap)))
    return fail("no descriptor heap", hr);
  hd.Type = D3D12_DESCRIPTOR_HEAP_TYPE_SAMPLER;
  hd.NumDescriptors = 2;
  if (FAILED(hr = ID3D12Device_CreateDescriptorHeap(dev, &hd, &IID_ID3D12DescriptorHeap, (void **)&samplerHeap)))
    return fail("no sampler heap", hr);
  hd.Type = D3D12_DESCRIPTOR_HEAP_TYPE_RTV;
  hd.NumDescriptors = RTVS;
  hd.Flags = D3D12_DESCRIPTOR_HEAP_FLAG_NONE;
  if (FAILED(hr = ID3D12Device_CreateDescriptorHeap(dev, &hd, &IID_ID3D12DescriptorHeap, (void **)&rtvHeap)))
    return fail("no render target heap", hr);
  srvStep = ID3D12Device_GetDescriptorHandleIncrementSize(dev, D3D12_DESCRIPTOR_HEAP_TYPE_CBV_SRV_UAV);
  rtvStep = ID3D12Device_GetDescriptorHandleIncrementSize(dev, D3D12_DESCRIPTOR_HEAP_TYPE_RTV);
  UINT smpStep = ID3D12Device_GetDescriptorHandleIncrementSize(dev, D3D12_DESCRIPTOR_HEAP_TYPE_SAMPLER);
  D3D12_CPU_DESCRIPTOR_HANDLE sh = cpuStart(samplerHeap);
  for (int i = 0; i < 2; i++) {
    D3D12_SAMPLER_DESC s;
    memset(&s, 0, sizeof s);
    s.Filter = i ? D3D12_FILTER_MIN_MAG_MIP_LINEAR : D3D12_FILTER_MIN_MAG_MIP_POINT;
    s.AddressU = s.AddressV = s.AddressW = D3D12_TEXTURE_ADDRESS_MODE_CLAMP;
    s.MaxAnisotropy = 1;
    s.ComparisonFunc = D3D12_COMPARISON_FUNC_NEVER;
    s.MaxLOD = D3D12_FLOAT32_MAX;
    D3D12_CPU_DESCRIPTOR_HANDLE h = sh;
    h.ptr += (SIZE_T)i * smpStep;
    ID3D12Device_CreateSampler(dev, &s, h);
  }
  if (!makeRoot()) return 0;
  /* (the rectangles' indices: sent once, through the first frame's ring) */
  D3D12_HEAP_PROPERTIES def = {D3D12_HEAP_TYPE_DEFAULT, D3D12_CPU_PAGE_PROPERTY_UNKNOWN, D3D12_MEMORY_POOL_UNKNOWN, 1, 1};
  bd.Width = QUADS * 6 * sizeof(uint16_t);
  if (FAILED(hr = ID3D12Device_CreateCommittedResource(dev, &def, D3D12_HEAP_FLAG_NONE, &bd, D3D12_RESOURCE_STATE_COPY_DEST,
                                                       NULL, &IID_ID3D12Resource, (void **)&quadIndex)))
    return fail("no index buffer", hr);
  if (!ensureCmd()) return 0;
  ID3D12Resource *res;
  UINT64 off;
  uint16_t *ix = ringAlloc(QUADS * 6 * (int)sizeof(uint16_t), 16, &res, &off, NULL);
  if (!ix) return fail("no memory", 0);
  for (int q = 0; q < QUADS; q++) {
    uint16_t b = (uint16_t)(q * 4);
    ix[q * 6] = b; ix[q * 6 + 1] = b + 1; ix[q * 6 + 2] = b + 2;
    ix[q * 6 + 3] = b; ix[q * 6 + 4] = b + 2; ix[q * 6 + 5] = b + 3;
  }
  ID3D12GraphicsCommandList_CopyBufferRegion(list, quadIndex, 0, res, off, QUADS * 6 * sizeof(uint16_t));
  D3D12_RESOURCE_STATES st = D3D12_RESOURCE_STATE_COPY_DEST;
  moveTo(quadIndex, &st, D3D12_RESOURCE_STATE_INDEX_BUFFER);
  return 1;
}

int retro_d3d12_start(void *window) {
  err[0] = 0;
  hwnd = (HWND)window;
  if (hwnd && (GetWindowLongPtrW(hwnd, GWL_EXSTYLE) & WS_EX_LAYERED)) {
    snprintf(err, sizeof err, "a see-through window: drawn by the CPU");
    return 0;
  }
  if (!dev && !makeDevice()) {
    dropDevice();
    return 0;
  }
  if (hwnd && !swap) {
    RECT rc;
    GetClientRect(hwnd, &rc);
    int w = rc.right - rc.left, h = rc.bottom - rc.top;
    if (!makeSwapchain(w > 0 ? w : 1, h > 0 ? h : 1)) {
      dropDevice();
      return 0;
    }
  }
  if (!standIn) {
    standIn = newTex(1, 1, KindColor);
    uint32_t zero = 0;
    if (standIn) retro_d3d12_update_texture(standIn, KindColor, 0, 0, 1, 1, &zero);
  }
  if (!standIn) {
    dropDevice();
    return fail("no texture", 0);
  }
  started = 1;
  lost = 0;
  return 1;
}

void retro_d3d12_stop(void) {
  drainInfo();
  dropDevice();
  hwnd = NULL;
  glassReset();
}

/* (0.99.30: `gpuPresentId` and `gpuGlassNs` -- dxgiglass.h) */
long long retro_d3d12_present_id(void) { return started && swap ? (long long)glassGivenNo : 0; }
long long retro_d3d12_glass_ns(long long id) { return started ? glassNsOf((IDXGISwapChain *)swap, id) : -1; }

int retro_d3d12_ready(void) {
  if (!started || lost) return 0;
  return !hwnd || !IsIconic(hwnd);
}

/* ---- a frame --------------------------------------------------------------------------------- */

int retro_d3d12_begin(int w, int h, int clear) {
  if (!started || lost) return 0;
  seeThrough = clear != 0;
  if (swap && (w != swapW || h != swapH)) {
    submit(true);
    dropBacks();
    HRESULT hr = IDXGISwapChain3_ResizeBuffers(swap, 0, (UINT)w, (UINT)h, DXGI_FORMAT_UNKNOWN, swapFlags);
    if (FAILED(hr)) { checkLost(hr); return fail("the swapchain not sized", hr); }
    swapW = w;
    swapH = h;
    if (!getBacks()) return 0;
  }
  /* (0.99.28: the screen has taken the frame before -- a second at most) */
  if (latencyWait) WaitForSingleObjectEx(latencyWait, 1000, TRUE);
  if (!ensureCmd()) return 0;
  XTex *o = texOf(own);
  if (!o || o->w != w || o->h != h) {
    if (o) {
      if (bound == own) { ID3D12GraphicsCommandList_OMSetRenderTargets(list, 0, NULL, FALSE, NULL); bound = -1; }
      dropTex(o);
      own = 0;
    }
    own = newTex(w, h, KindTarget);
    if (!own) {
      snprintf(err, sizeof err, "no texture for the frame %dx%d", w, h);
      return 0;
    }
  }
  target = own;
  targetFrame = true;
  clipW = clipH = 0;
  return 1;
}

void retro_d3d12_target(int t, int frame) {
  target = t ? t : own;
  targetFrame = frame != 0;
}

void retro_d3d12_clip(int x, int y, int w, int h) { clipX = x; clipY = y; clipW = w; clipH = h; }

static int readable(int t) {
  /* (a texture a draw samples, ready to be read -- one being drawn into, or none: the stand-in) */
  XTex *x = texOf(t);
  if (!x || t == target) { t = standIn; x = texOf(t); }
  if (x) moveTo(x->res, &x->state, D3D12_RESOURCE_STATE_PIXEL_SHADER_RESOURCE);
  return t;
}

static bool bindTarget(void) {
  XTex *t = texOf(target);
  if (!t || !t->rtv || !ensureCmd()) return false;
  moveTo(t->res, &t->state, D3D12_RESOURCE_STATE_RENDER_TARGET);
  if (bound != target) {
    D3D12_CPU_DESCRIPTOR_HANDLE h = rtvAt(t->rtv - 1);
    ID3D12GraphicsCommandList_OMSetRenderTargets(list, 1, &h, FALSE, NULL);
    bound = target;
  }
  return true;
}

static void setRects(bool full) {
  XTex *t = texOf(target);
  D3D12_VIEWPORT v = {0, 0, (float)t->w, (float)t->h, 0, 1};
  ID3D12GraphicsCommandList_RSSetViewports(list, 1, &v);
  D3D12_RECT s = {0, 0, t->w, t->h};
  if (!full && clipW > 0 && clipH > 0) {
    /* (in its rows, from the bottom: as OpenGL keeps them) */
    int x0 = clipX < 0 ? 0 : (clipX > t->w ? t->w : clipX);
    int x1 = clipX + clipW > t->w ? t->w : (clipX + clipW < x0 ? x0 : clipX + clipW);
    int yb = t->h - clipY - clipH;
    int y0 = yb < 0 ? 0 : (yb > t->h ? t->h : yb);
    int y1 = t->h - clipY > t->h ? t->h : (t->h - clipY < y0 ? y0 : t->h - clipY);
    s.left = x0; s.top = y0; s.right = x1; s.bottom = y1;
  }
  ID3D12GraphicsCommandList_RSSetScissorRects(list, 1, &s);
}

static bool frameRgba(void) { return !targetFrame || seeThrough; }

static bool room(int n) {
  /* (the frame's run of descriptors has room for `n` more, else what is recorded is sent first) */
  if (slots[slot].descUsed + n <= DESCS) return true;
  return submit(true) && ensureCmd();
}

static void textures(int a, int b, int c) {
  /* (a draw's three textures: their views made in the frame's run of descriptors -- `room` asked
   * first --, the table set) */
  Slot *s = &slots[slot];
  int at = slot * DESCS + s->descUsed;
  s->descUsed += 3;
  D3D12_CPU_DESCRIPTOR_HANDLE ch = cpuStart(srvHeap);
  D3D12_GPU_DESCRIPTOR_HANDLE gh = gpuStart(srvHeap);
  ch.ptr += (SIZE_T)at * srvStep;
  gh.ptr += (UINT64)at * srvStep;
  int ts[3] = {a, b, c};
  for (int i = 0; i < 3; i++) {
    XTex *x = texOf(ts[i]);
    D3D12_SHADER_RESOURCE_VIEW_DESC v;
    memset(&v, 0, sizeof v);
    v.Format = x->format;
    v.ViewDimension = D3D12_SRV_DIMENSION_TEXTURE2D;
    v.Shader4ComponentMapping = x->mapping;
    v.Texture2D.MipLevels = 1;
    D3D12_CPU_DESCRIPTOR_HANDLE h = ch;
    h.ptr += (SIZE_T)i * srvStep;
    ID3D12Device_CreateShaderResourceView(dev, x->res, &v, h);
  }
  ID3D12GraphicsCommandList_SetGraphicsRootDescriptorTable(list, 1, gh);
}

static void pictureSampler(bool linear) {
  D3D12_GPU_DESCRIPTOR_HANDLE h = gpuStart(samplerHeap);
  if (linear) h.ptr += ID3D12Device_GetDescriptorHandleIncrementSize(dev, D3D12_DESCRIPTOR_HEAP_TYPE_SAMPLER);
  ID3D12GraphicsCommandList_SetGraphicsRootDescriptorTable(list, 2, h);
}

void retro_d3d12_draw(const RetroVtx *v, int n, const RetroBatch *b, int nb, int mask, int color, int blend) {
  calls = 0;
  if (!started || lost || n <= 0 || !ensureCmd()) return;
  int *bt = malloc((size_t)(nb > 0 ? nb : 1) * sizeof(int));
  if (!bt) return;
  int i = 0;
  while (i < nb) {
    /* (a run of batches in one frame's commands: its vertices sent, all it uses set) */
    int mt = readable(mask), ct = readable(color);
    for (int k = i; k < nb; k++) bt[k] = readable((int)b[k].tex);
    ID3D12Resource *res;
    UINT64 off;
    D3D12_GPU_VIRTUAL_ADDRESS gpu;
    void *p = ringAlloc(n * (int)sizeof(RetroVtx), 16, &res, &off, &gpu);
    if (!p || !bindTarget()) break;
    memcpy(p, v, (size_t)n * sizeof(RetroVtx));
    setRects(false);
    XTex *t = texOf(target);
    float scale[2] = {2.0f / t->w, 2.0f / t->h};
    ID3D12GraphicsCommandList_SetGraphicsRootSignature(list, rootSig);
    ID3D12GraphicsCommandList_SetGraphicsRoot32BitConstants(list, 0, 2, scale, 0);
    D3D12_VERTEX_BUFFER_VIEW vv = {gpu, (UINT)(n * (int)sizeof(RetroVtx)), sizeof(RetroVtx)};
    ID3D12GraphicsCommandList_IASetVertexBuffers(list, 0, 1, &vv);
    D3D12_INDEX_BUFFER_VIEW iv = {ID3D12Resource_GetGPUVirtualAddress(quadIndex), QUADS * 6 * sizeof(uint16_t), DXGI_FORMAT_R16_UINT};
    ID3D12GraphicsCommandList_IASetIndexBuffer(list, &iv);
    ID3D12GraphicsCommandList_IASetPrimitiveTopology(list, D3D_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
    bool rgba = frameRgba();
    ID3D12PipelineState *now = NULL;
    for (; i < nb; i++) {
      if (b[i].count <= 0) continue;
      if (slots[slot].descUsed + 3 > DESCS) break;          /* (the run used up: a new one) */
      int pk = blend == BlCopy ? PkCopy : blend == BlKeepOut ? PkKeepOut : blend == BlAdd ? PkAdd
             : b[i].lcd ? PkLcd : seeThrough ? PkOverSee : PkOver;
      ID3D12PipelineState *ps = pipe(PrMain, pk, rgba, false);
      if (!ps) continue;
      if (ps != now) {
        ID3D12GraphicsCommandList_SetPipelineState(list, ps);
        now = ps;
      }
      if (pk == PkLcd) {
        float k[4] = {((b[i].lcd >> 16) & 255) / 255.0f, ((b[i].lcd >> 8) & 255) / 255.0f, (b[i].lcd & 255) / 255.0f, 1};
        ID3D12GraphicsCommandList_OMSetBlendFactor(list, k);
      }
      textures(mt, ct, bt[i]);
      pictureSampler(b[i].linear);
      int q = b[i].first / 4, qEnd = (b[i].first + b[i].count) / 4;
      while (q < qEnd) {
        int w = q / QUADS;
        int m = (qEnd < (w + 1) * QUADS ? qEnd : (w + 1) * QUADS) - q;
        ID3D12GraphicsCommandList_DrawIndexedInstanced(list, (UINT)(m * 6), 1, (UINT)((q - w * QUADS) * 6), w * QUADS * 4, 0);
        calls++;
        q += m;
      }
    }
    if (i < nb && !room(DESCS)) break;
  }
  free(bt);
}

void retro_d3d12_clear(uint32_t color, uint8_t alpha) {
  if (!started || lost || !bindTarget()) return;
  XTex *t = texOf(target);
  float c[4] = {((color >> 16) & 255) / 255.0f, ((color >> 8) & 255) / 255.0f, (color & 255) / 255.0f, alpha / 255.0f};
  bool whole = clipW <= 0 || clipH <= 0 || (clipX <= 0 && clipY <= 0 && clipX + clipW >= t->w && clipY + clipH >= t->h);
  D3D12_RECT r = {0, 0, t->w, t->h};
  if (!whole) {
    int x0 = clipX < 0 ? 0 : (clipX > t->w ? t->w : clipX);
    int x1 = clipX + clipW > t->w ? t->w : (clipX + clipW < x0 ? x0 : clipX + clipW);
    int yb = t->h - clipY - clipH;
    int y0 = yb < 0 ? 0 : (yb > t->h ? t->h : yb);
    int y1 = t->h - clipY > t->h ? t->h : (t->h - clipY < y0 ? y0 : t->h - clipY);
    if (x1 <= x0 || y1 <= y0) return;
    r.left = x0; r.top = y0; r.right = x1; r.bottom = y1;
  }
  ID3D12GraphicsCommandList_ClearRenderTargetView(list, rtvAt(t->rtv - 1), c, 1, &r);
}

int retro_d3d12_copy_out(int x, int y, int w, int h, int dst) {
  XTex *s = texOf(target), *d = texOf(dst);
  if (!started || lost || !s || !d || w <= 0 || h <= 0 || dst == target || !ensureCmd()) return 0;
  int sx = x < 0 ? 0 : x;
  int sy = s->h - y - h;
  if (sy < 0) sy = 0;
  int cw = w > s->w - sx ? s->w - sx : w;
  int ch = h > s->h - sy ? s->h - sy : h;
  if (cw > d->w) cw = d->w;
  if (ch > d->h) ch = d->h;
  if (cw <= 0 || ch <= 0 || s->format != d->format) return 0;
  if (bound == dst) { ID3D12GraphicsCommandList_OMSetRenderTargets(list, 0, NULL, FALSE, NULL); bound = -1; }
  moveTo(s->res, &s->state, D3D12_RESOURCE_STATE_COPY_SOURCE);
  moveTo(d->res, &d->state, D3D12_RESOURCE_STATE_COPY_DEST);
  D3D12_TEXTURE_COPY_LOCATION to = {d->res, D3D12_TEXTURE_COPY_TYPE_SUBRESOURCE_INDEX, {0}};
  D3D12_TEXTURE_COPY_LOCATION from = {s->res, D3D12_TEXTURE_COPY_TYPE_SUBRESOURCE_INDEX, {0}};
  D3D12_BOX box = {(UINT)sx, (UINT)sy, 0, (UINT)(sx + cw), (UINT)(sy + ch), 1};
  ID3D12GraphicsCommandList_CopyTextureRegion(list, &to, 0, 0, 0, &from, &box);
  return 1;
}

int retro_d3d12_fx(int prog, int src, int dst, int ax, int ay, int aw, int ah, const float *params, int np, int blend) {
  if (!started || lost || prog < 0 || prog >= PrAll || !vsCode[prog].pShaderBytecode || !ensureCmd() || !room(3))
    return 0;
  int back = target;
  bool backFrame = targetFrame;
  if (dst) {
    if (!texOf(dst)) return 0;
    retro_d3d12_target(dst, 0);
  }
  XTex *t = texOf(target);
  if (!t) { target = back; targetFrame = backFrame; return 0; }
  int tw = t->w, th = t->h;
  if (aw <= 0 || ah <= 0) { ax = 0; ay = 0; aw = tw; ah = th; }
  float q[12];
  if (prog == PrBlit) {
    float x0 = (float)ax / tw, x1 = (float)(ax + aw) / tw;
    float y0 = (float)(th - ay - ah) / th, y1 = (float)(th - ay) / th;
    float v[12] = {x0, y0, x1, y0, x1, y1, x0, y0, x1, y1, x0, y1};
    memcpy(q, v, sizeof q);
  } else {
    float x0 = (float)ax / tw * 2 - 1, x1 = (float)(ax + aw) / tw * 2 - 1;
    float y0 = 1 - (float)ay / th * 2, y1 = 1 - (float)(ay + ah) / th * 2;
    float v[12] = {x0, y1, x1, y1, x0, y0, x0, y0, x1, y1, x1, y0};
    memcpy(q, v, sizeof q);
  }
  int ok = 0;
  int pk = blend == BlCopy ? PkCopy : blend == BlKeepOut ? PkKeepOut : blend == BlAdd ? PkAdd
         : seeThrough ? PkOverSee : PkOver;
  ID3D12PipelineState *ps = pipe(prog, pk, prog == PrBlit ? true : frameRgba(), false);
  int st = readable(src);
  readable(standIn);
  ID3D12Resource *res;
  UINT64 off;
  D3D12_GPU_VIRTUAL_ADDRESS gpu;
  void *p = ps ? ringAlloc(sizeof q, 16, &res, &off, &gpu) : NULL;
  if (p && bindTarget()) {
    memcpy(p, q, sizeof q);
    setRects(dst != 0);
    float block[32];
    memset(block, 0, sizeof block);
    memcpy(block, params, (size_t)(np < 32 ? np : 32) * sizeof(float));
    int words = ((paramBytes[prog] > 0 ? paramBytes[prog] : 4) + 3) / 4;
    ID3D12GraphicsCommandList_SetGraphicsRootSignature(list, rootSig);
    ID3D12GraphicsCommandList_SetPipelineState(list, ps);
    textures(st, standIn, standIn);
    ID3D12GraphicsCommandList_SetGraphicsRoot32BitConstants(list, 0, (UINT)words, block, 0);
    pictureSampler(false);
    D3D12_VERTEX_BUFFER_VIEW vv = {gpu, sizeof q, 8};
    ID3D12GraphicsCommandList_IASetVertexBuffers(list, 0, 1, &vv);
    ID3D12GraphicsCommandList_IASetPrimitiveTopology(list, D3D_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
    ID3D12GraphicsCommandList_DrawInstanced(list, 6, 1, 0, 0);
    ok = 1;
  }
  if (dst) {
    target = back;
    targetFrame = backFrame;
  }
  return ok;
}

/* (0.99.37) One more pipeline a frame may ask for made while nothing moves -- made at its first use it
   stopped that frame: the passes' and the rectangles' other blends, as Vulkan's warm list has them.
   `i` the next to look at; gives the one after the one made, or -1 when every one is made. */
static const struct { int prog, pk, rgba; } warmList[] = {
  {PrCopy, PkCopy, 0}, {PrCopy, PkCopy, 1}, {PrDown, PkCopy, 1}, {PrBox, PkCopy, 1},
  {PrGlass, PkCopy, 0}, {PrGlass, PkCopy, 1}, {PrGlass, PkOver, 0}, {PrGlass, PkOver, 1},
  {PrGlass, PkKeepOut, 0}, {PrGlass, PkKeepOut, 1}, {PrGlass, PkAdd, 0}, {PrGlass, PkAdd, 1},
  {PrCut, PkCopy, 0}, {PrCut, PkCopy, 1}, {PrCut, PkOver, 0}, {PrCut, PkOver, 1},
  {PrCut, PkKeepOut, 0}, {PrCut, PkKeepOut, 1}, {PrCut, PkAdd, 0}, {PrCut, PkAdd, 1},
  {PrLens, PkCopy, 0}, {PrLens, PkCopy, 1}, {PrLens, PkOver, 0}, {PrLens, PkOver, 1},
  {PrMaterial, PkCopy, 1}, {PrMaterial, PkOver, 0}, {PrMaterial, PkOver, 1},
  {PrMain, PkOverSee, 0}, {PrMain, PkOverSee, 1}, {PrMain, PkLcd, 0}, {PrMain, PkLcd, 1}};

int retro_d3d12_warm(int i) {
  if (!started || lost) return -1;
  int n = (int)(sizeof warmList / sizeof warmList[0]);
  for (; i >= 0 && i < n; i++) {
    if (pipes[warmList[i].prog][warmList[i].pk][warmList[i].rgba][0]) continue;
    pipe(warmList[i].prog, warmList[i].pk, warmList[i].rgba != 0, false);
    return i + 1;
  }
  return -1;
}

int retro_d3d12_can_pass(int prog) {
  return started && prog >= 0 && prog < PrAll && pipe(prog, PkCopy, true, false) != NULL;
}

void retro_d3d12_read_back(int x, int y, int w, int h, uint32_t *out) {
  XTex *t = texOf(target);
  if (!started || lost || !t || w <= 0 || h <= 0 || !out || !ensureCmd()) return;
  int sy = t->h - y - h;
  if (x < 0 || sy < 0 || x + w > t->w || sy + h > t->h) return;
  UINT pitch = (UINT)((w * 4 + 255) / 256 * 256);
  D3D12_HEAP_PROPERTIES hp = {D3D12_HEAP_TYPE_READBACK, D3D12_CPU_PAGE_PROPERTY_UNKNOWN, D3D12_MEMORY_POOL_UNKNOWN, 1, 1};
  D3D12_RESOURCE_DESC d;
  memset(&d, 0, sizeof d);
  d.Dimension = D3D12_RESOURCE_DIMENSION_BUFFER;
  d.Width = (UINT64)pitch * (UINT64)h;
  d.Height = 1;
  d.DepthOrArraySize = 1;
  d.MipLevels = 1;
  d.SampleDesc.Count = 1;
  d.Layout = D3D12_TEXTURE_LAYOUT_ROW_MAJOR;
  ID3D12Resource *rb = NULL;
  if (FAILED(ID3D12Device_CreateCommittedResource(dev, &hp, D3D12_HEAP_FLAG_NONE, &d, D3D12_RESOURCE_STATE_COPY_DEST, NULL,
                                                  &IID_ID3D12Resource, (void **)&rb))) return;
  if (bound == target) { ID3D12GraphicsCommandList_OMSetRenderTargets(list, 0, NULL, FALSE, NULL); bound = -1; }
  moveTo(t->res, &t->state, D3D12_RESOURCE_STATE_COPY_SOURCE);
  D3D12_TEXTURE_COPY_LOCATION to, from = {t->res, D3D12_TEXTURE_COPY_TYPE_SUBRESOURCE_INDEX, {0}};
  memset(&to, 0, sizeof to);
  to.pResource = rb;
  to.Type = D3D12_TEXTURE_COPY_TYPE_PLACED_FOOTPRINT;
  to.PlacedFootprint.Footprint.Format = t->format;
  to.PlacedFootprint.Footprint.Width = (UINT)w;
  to.PlacedFootprint.Footprint.Height = (UINT)h;
  to.PlacedFootprint.Footprint.Depth = 1;
  to.PlacedFootprint.Footprint.RowPitch = pitch;
  D3D12_BOX box = {(UINT)x, (UINT)sy, 0, (UINT)(x + w), (UINT)(sy + h), 1};
  ID3D12GraphicsCommandList_CopyTextureRegion(list, &to, 0, 0, 0, &from, &box);
  if (submit(true)) {
    void *p = NULL;
    D3D12_RANGE all = {0, (SIZE_T)d.Width};
    if (SUCCEEDED(ID3D12Resource_Map(rb, 0, &all, &p))) {
      for (int j = 0; j < h; j++) {
        const uint8_t *row = (const uint8_t *)p + (size_t)(h - 1 - j) * pitch;   /* (from the bottom: the top one first) */
        for (int i = 0; i < w; i++)
          out[j * w + i] = ((uint32_t)row[i * 4 + 3] << 24) | ((uint32_t)row[i * 4] << 16) |
                           ((uint32_t)row[i * 4 + 1] << 8) | (uint32_t)row[i * 4 + 2];
      }
      D3D12_RANGE none = {0, 0};
      ID3D12Resource_Unmap(rb, 0, &none);
    }
  }
  ID3D12Resource_Release(rb);
  drainInfo();
}

int retro_d3d12_present(void) {
  if (!started || lost) return 0;
  if (swap && ensureCmd() && room(3)) {
    /* (the frame onto the swapchain's buffer the right way up: the blit pass, its rows turned) */
    int bi = (int)IDXGISwapChain3_GetCurrentBackBufferIndex(swap);
    target = 0;                          /* (the frame is read now, not drawn into) */
    int src = readable(own);
    readable(standIn);
    target = own;
    XTex *o = texOf(src);
    moveTo(backs[bi], &backState[bi], D3D12_RESOURCE_STATE_RENDER_TARGET);
    D3D12_CPU_DESCRIPTOR_HANDLE h = rtvAt(backRtv[bi] - 1);
    ID3D12GraphicsCommandList_OMSetRenderTargets(list, 1, &h, FALSE, NULL);
    bound = -1;
    ID3D12PipelineState *ps = pipe(PrBlit, PkCopy, true, true);
    float q[12] = {0, 0, 1, 0, 1, 1, 0, 0, 1, 1, 0, 1};
    float k[2] = {seeThrough ? 1.0f : 0.0f, 1.0f};
    ID3D12Resource *res;
    UINT64 off;
    D3D12_GPU_VIRTUAL_ADDRESS gpu;
    void *p = ps && o ? ringAlloc(sizeof q, 16, &res, &off, &gpu) : NULL;
    if (p) {
      memcpy(p, q, sizeof q);
      D3D12_VIEWPORT v = {0, 0, (float)swapW, (float)swapH, 0, 1};
      D3D12_RECT s = {0, 0, swapW, swapH};
      ID3D12GraphicsCommandList_RSSetViewports(list, 1, &v);
      ID3D12GraphicsCommandList_RSSetScissorRects(list, 1, &s);
      ID3D12GraphicsCommandList_SetGraphicsRootSignature(list, rootSig);
      ID3D12GraphicsCommandList_SetPipelineState(list, ps);
      textures(src, standIn, standIn);
      ID3D12GraphicsCommandList_SetGraphicsRoot32BitConstants(list, 0, 2, k, 0);
      pictureSampler(false);
      D3D12_VERTEX_BUFFER_VIEW vv = {gpu, sizeof q, 8};
      ID3D12GraphicsCommandList_IASetVertexBuffers(list, 0, 1, &vv);
      ID3D12GraphicsCommandList_IASetPrimitiveTopology(list, D3D_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
      ID3D12GraphicsCommandList_DrawInstanced(list, 6, 1, 0, 0);
    }
    moveTo(backs[bi], &backState[bi], D3D12_RESOURCE_STATE_PRESENT);
    bound = -1;
    if (!submit(false)) return 0;
    HRESULT hr = IDXGISwapChain3_Present(swap, tearing ? 0 : 1, tearing ? DXGI_PRESENT_ALLOW_TEARING : 0);
    drainInfo();
    if (FAILED(hr)) {
      checkLost(hr);
      return lost ? 0 : 1;
    }
    glassGiven((IDXGISwapChain *)swap);   /* (0.99.30: its number, for when it is on the glass) */
    return 1;
  }
  if (!submit(false)) return 0;
  drainInfo();
  return 1;
}

void retro_d3d12_trim(void) {
  if (started && !lost) submit(true);
}
