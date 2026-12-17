/* The GPU renderer's Direct3D 11 backend (0.99.6, retroui/d3d11): GpuBackend written straight
 * against Direct3D 11 on Windows -- the kit's shaders as HLSL made ahead (retroui/gpushaders),
 * compiled once on the device and kept in the app's cache folder (retroui/d3dshaders); the few
 * ways it blends made as the device starts; the frame drawn into a texture of its own kept from
 * frame to frame -- only what changed drawn again --, its rows as OpenGL keeps them, then drawn
 * onto the window's swapchain the right way up and shown in step with the display. A flip model
 * swapchain on Windows 10 and 11; feature level 10.0 and up (WARP, Windows' own on the processor,
 * where there is no GPU: said to be one of the processor's, so the renderer passes it over).
 *
 * Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net */

#define COBJMACROS
#define WIN32_LEAN_AND_MEAN
#include <initguid.h>
#include <windows.h>
#include <d3d11.h>
#include <d3d11sdklayers.h>
#include <dxgi1_5.h>
#include <stdint.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "dxgiglass.h"

/* (as retroui/gpubackend has them) */
enum { KindColor, KindMask, Kind565, KindGrayAlpha, KindTarget };
enum { BlOver, BlCopy, BlKeepOut, BlAdd };
enum { PrMain, PrBlit, PrDown, PrBox, PrGlass, PrCopy, PrCut, PrLens, PrMaterial, PrCount };
/* (0.99.34: an app's effects past the kit's programs -- `retroui/effects`, one a number, 32 at most) */
enum { PrEffects = 32, PrAll = PrCount + PrEffects };
enum { PkOver, PkOverSee, PkLcd, PkCopy, PkKeepOut, PkAdd, PkCount };

typedef struct { int32_t first, count; uint32_t tex; bool linear; uint32_t lcd; } RetroBatch;
typedef struct { float x, y, u, v; uint8_t col[4], mode[4]; float shape[4]; } RetroVtx;

typedef struct {
  ID3D11Texture2D *tex;
  ID3D11ShaderResourceView *srv;
  ID3D11RenderTargetView *rtv;
  int w, h, kind, used;
  DXGI_FORMAT format;
} DTex;

#define QUADS 16384
#define RING (4 << 20)

static ID3D11Device *dev;
static ID3D11DeviceContext *ctx;
static ID3D11InfoQueue *infoq;
static IDXGISwapChain *swap;
static ID3D11RenderTargetView *backRtv;
static HWND hwnd;
static int swapW, swapH;
static ID3D11VertexShader *vs[PrAll];
static ID3D11PixelShader *ps[PrAll];
static ID3D11InputLayout *layoutMain, *layoutFx;
static int paramBytes[PrAll];
static ID3D11BlendState *blends[PkCount][2];
static ID3D11RasterizerState *raster;
static ID3D11SamplerState *nearest, *linearS;
static ID3D11Buffer *ring, *quadIndex, *cbuf;
static int ringUsed;
static DTex *texs;
static int ntex, captex;
static int target, own, standIn, bound = -1;   /* (bound: the texture its render target is now; 0 the screen's) */
static bool targetFrame = true, seeThrough, has565, software;
static int clipX, clipY, clipW, clipH;
static int calls, maxTex = 8192, started, lost, generation;
static D3D_FEATURE_LEVEL level;
static char err[256], devName[160], version[32];

const char *retro_d3d11_error(void) { return err; }
const char *retro_d3d11_device(void) { return devName; }
const char *retro_d3d11_version(void) { return version; }
int retro_d3d11_max_texture(void) { return maxTex; }
int retro_d3d11_calls(void) { return calls; }
int retro_d3d11_software(void) { return software; }
int retro_d3d11_level(void) { return (int)level; }
int retro_d3d11_generation(void) { return generation; }

static void release(IUnknown **p) {
  if (*p) { IUnknown_Release(*p); *p = NULL; }
}
#define REL(p) release((IUnknown **)&(p))

static int fail(const char *what, HRESULT hr) {
  snprintf(err, sizeof err, "%s (0x%08lx)", what, (unsigned long)hr);
  return 0;
}

static void drainInfo(void) {
  /* (RETRO_D3D_DEBUG: what Direct3D's debug layer said, on stderr -- its errors fail the kit's CI) */
  if (!infoq) return;
  UINT64 n = ID3D11InfoQueue_GetNumStoredMessages(infoq);
  for (UINT64 i = 0; i < n; i++) {
    SIZE_T len = 0;
    if (FAILED(ID3D11InfoQueue_GetMessage(infoq, i, NULL, &len)) || len == 0) continue;
    D3D11_MESSAGE *m = malloc(len);
    if (!m) continue;
    if (SUCCEEDED(ID3D11InfoQueue_GetMessage(infoq, i, m, &len))) {
      const char *sev = m->Severity == D3D11_MESSAGE_SEVERITY_CORRUPTION ? "CORRUPTION"
                      : m->Severity == D3D11_MESSAGE_SEVERITY_ERROR ? "ERROR"
                      : m->Severity == D3D11_MESSAGE_SEVERITY_WARNING ? "WARNING" : NULL;
      if (sev) fprintf(stderr, "D3D11 %s: %.*s\n", sev, (int)m->DescriptionByteLength, m->pDescription);
    }
    free(m);
  }
  ID3D11InfoQueue_ClearStoredMessages(infoq);
}

static DTex *texOf(int t) {
  if (t <= 0 || t > ntex || !texs[t - 1].used) return NULL;
  return &texs[t - 1];
}

static void dropTex(DTex *x) {
  REL(x->rtv);
  REL(x->srv);
  REL(x->tex);
  x->used = 0;
}

static int bppOf(int kind) {
  switch (kind) {
    case KindMask: return 1;
    case Kind565: return has565 ? 2 : 4;
    case KindGrayAlpha: return 4;           /* (made gray, gray, gray, alpha as it is sent) */
    default: return 4;
  }
}

static int newTex(int w, int h, int kind) {
  D3D11_TEXTURE2D_DESC d;
  memset(&d, 0, sizeof d);
  d.Width = (UINT)w;
  d.Height = (UINT)h;
  d.MipLevels = 1;
  d.ArraySize = 1;
  d.SampleDesc.Count = 1;
  d.Usage = D3D11_USAGE_DEFAULT;
  d.BindFlags = D3D11_BIND_SHADER_RESOURCE;
  switch (kind) {
    case KindMask: d.Format = DXGI_FORMAT_A8_UNORM; break;          /* (read as alpha: what the shader takes) */
    case Kind565: d.Format = has565 ? DXGI_FORMAT_B5G6R5_UNORM : DXGI_FORMAT_R8G8B8A8_UNORM; break;
    default: d.Format = DXGI_FORMAT_R8G8B8A8_UNORM; break;
  }
  if (kind == KindTarget || kind == KindColor) d.BindFlags |= D3D11_BIND_RENDER_TARGET;
  int slot = -1;
  for (int i = 0; i < ntex; i++)
    if (!texs[i].used && i + 1 != own && i + 1 != standIn) { slot = i; break; }
  if (slot < 0) {
    if (ntex == captex) {
      int cap = captex ? captex * 2 : 64;
      DTex *n = realloc(texs, (size_t)cap * sizeof(DTex));
      if (!n) return 0;
      memset(n + captex, 0, (size_t)(cap - captex) * sizeof(DTex));
      texs = n;
      captex = cap;
    }
    slot = ntex++;
  }
  DTex *x = &texs[slot];
  memset(x, 0, sizeof *x);
  if (FAILED(ID3D11Device_CreateTexture2D(dev, &d, NULL, &x->tex))) return 0;
  if (FAILED(ID3D11Device_CreateShaderResourceView(dev, (ID3D11Resource *)x->tex, NULL, &x->srv))) {
    dropTex(x);
    return 0;
  }
  if (d.BindFlags & D3D11_BIND_RENDER_TARGET) {
    if (FAILED(ID3D11Device_CreateRenderTargetView(dev, (ID3D11Resource *)x->tex, NULL, &x->rtv))) {
      dropTex(x);
      return 0;
    }
    float zero[4] = {0, 0, 0, 0};
    ID3D11DeviceContext_ClearRenderTargetView(ctx, x->rtv, zero);   /* (a new one holds nothing) */
  }
  x->w = w;
  x->h = h;
  x->kind = kind;
  x->format = d.Format;
  x->used = 1;
  return slot + 1;
}

void retro_d3d11_update_texture(int t, int kind, int x, int y, int w, int h, const void *data) {
  DTex *tx = texOf(t);
  if (!tx || !data || w <= 0 || h <= 0 || x < 0 || y < 0 || x + w > tx->w || y + h > tx->h) return;
  D3D11_BOX box = {(UINT)x, (UINT)y, 0, (UINT)(x + w), (UINT)(y + h), 1};
  if ((kind == Kind565 && !has565) || kind == KindGrayAlpha) {
    /* (565 without B5G6R5 on this device, gray and alpha: as 8-bit RGBA) */
    uint8_t *p = malloc((size_t)w * (size_t)h * 4);
    if (!p) return;
    if (kind == Kind565) {
      const uint16_t *s = data;
      for (int i = 0; i < w * h; i++) {
        uint16_t v = s[i];
        p[i * 4] = (uint8_t)(((v >> 11) & 31) * 255 / 31);
        p[i * 4 + 1] = (uint8_t)(((v >> 5) & 63) * 255 / 63);
        p[i * 4 + 2] = (uint8_t)((v & 31) * 255 / 31);
        p[i * 4 + 3] = 255;
      }
    } else {
      const uint8_t *s = data;
      for (int i = 0; i < w * h; i++) {
        p[i * 4] = p[i * 4 + 1] = p[i * 4 + 2] = s[i * 2];
        p[i * 4 + 3] = s[i * 2 + 1];
      }
    }
    ID3D11DeviceContext_UpdateSubresource(ctx, (ID3D11Resource *)tx->tex, 0, &box, p, (UINT)(w * 4), 0);
    free(p);
    return;
  }
  ID3D11DeviceContext_UpdateSubresource(ctx, (ID3D11Resource *)tx->tex, 0, &box, data, (UINT)(w * bppOf(kind)), 0);
}

int retro_d3d11_new_texture(int w, int h, int kind, const void *data) {
  if (!started || lost || w <= 0 || h <= 0 || w > maxTex || h > maxTex) return 0;
  int t = newTex(w, h, kind);
  if (t && data) retro_d3d11_update_texture(t, kind, 0, 0, w, h, data);
  return t;
}

void retro_d3d11_free_texture(int t) {
  DTex *x = texOf(t);
  if (!x || t == own || t == standIn) return;
  if (bound == t) {
    ID3D11DeviceContext_OMSetRenderTargets(ctx, 0, NULL, NULL);
    bound = -1;
  }
  dropTex(x);              /* (the GPU's work that reads it keeps it until it is done) */
  if (target == t) target = own;
}

/* ---- the programs, the ways it blends ----------------------------------------------------- */

int retro_d3d11_program(int i, const void *vcode, int vlen, const void *fcode, int flen, int bytes) {
  if (i < 0 || i >= PrAll || !dev) return 0;
  REL(vs[i]);
  REL(ps[i]);
  HRESULT hr = ID3D11Device_CreateVertexShader(dev, vcode, (SIZE_T)vlen, NULL, &vs[i]);
  if (FAILED(hr)) return fail("a vertex shader not made", hr);
  hr = ID3D11Device_CreatePixelShader(dev, fcode, (SIZE_T)flen, NULL, &ps[i]);
  if (FAILED(hr)) return fail("a pixel shader not made", hr);
  paramBytes[i] = bytes;
  if (i == PrMain && !layoutMain) {
    D3D11_INPUT_ELEMENT_DESC e[5] = {
      {"TEXCOORD", 0, DXGI_FORMAT_R32G32_FLOAT, 0, 0, D3D11_INPUT_PER_VERTEX_DATA, 0},
      {"TEXCOORD", 1, DXGI_FORMAT_R32G32_FLOAT, 0, 8, D3D11_INPUT_PER_VERTEX_DATA, 0},
      {"TEXCOORD", 2, DXGI_FORMAT_R8G8B8A8_UNORM, 0, 16, D3D11_INPUT_PER_VERTEX_DATA, 0},
      {"TEXCOORD", 3, DXGI_FORMAT_R8G8B8A8_UNORM, 0, 20, D3D11_INPUT_PER_VERTEX_DATA, 0},
      {"TEXCOORD", 4, DXGI_FORMAT_R32G32B32A32_FLOAT, 0, 24, D3D11_INPUT_PER_VERTEX_DATA, 0}};
    hr = ID3D11Device_CreateInputLayout(dev, e, 5, vcode, (SIZE_T)vlen, &layoutMain);
    if (FAILED(hr)) return fail("the rectangles' input layout not made", hr);
  } else if (i != PrMain && !layoutFx) {
    D3D11_INPUT_ELEMENT_DESC e[1] = {{"TEXCOORD", 0, DXGI_FORMAT_R32G32_FLOAT, 0, 0, D3D11_INPUT_PER_VERTEX_DATA, 0}};
    hr = ID3D11Device_CreateInputLayout(dev, e, 1, vcode, (SIZE_T)vlen, &layoutFx);
    if (FAILED(hr)) return fail("the passes' input layout not made", hr);
  }
  return 1;
}

static ID3D11BlendState *blendOf(int pk, bool rgba) {
  ID3D11BlendState **b = &blends[pk][rgba ? 1 : 0];
  if (*b) return *b;
  D3D11_BLEND_DESC d;
  memset(&d, 0, sizeof d);
  D3D11_RENDER_TARGET_BLEND_DESC *r = &d.RenderTarget[0];
  r->BlendEnable = pk != PkCopy;
  r->BlendOp = r->BlendOpAlpha = D3D11_BLEND_OP_ADD;
  r->SrcBlend = r->SrcBlendAlpha = D3D11_BLEND_ONE;
  r->DestBlend = r->DestBlendAlpha = D3D11_BLEND_ZERO;
  switch (pk) {
    case PkOver:
      r->SrcBlend = r->SrcBlendAlpha = D3D11_BLEND_SRC_ALPHA;
      r->DestBlend = r->DestBlendAlpha = D3D11_BLEND_INV_SRC_ALPHA;
      break;
    case PkOverSee:
      r->SrcBlend = D3D11_BLEND_SRC_ALPHA;
      r->SrcBlendAlpha = D3D11_BLEND_ONE;
      r->DestBlend = r->DestBlendAlpha = D3D11_BLEND_INV_SRC_ALPHA;
      break;
    case PkLcd:
      /* (text in the screen's colour strips: its colour the blend's, each strip's coverage the source's) */
      r->SrcBlend = r->SrcBlendAlpha = D3D11_BLEND_BLEND_FACTOR;
      r->DestBlend = D3D11_BLEND_INV_SRC_COLOR;
      r->DestBlendAlpha = D3D11_BLEND_INV_SRC_ALPHA;
      break;
    case PkKeepOut:
      r->SrcBlend = r->SrcBlendAlpha = D3D11_BLEND_ZERO;
      r->DestBlend = r->DestBlendAlpha = D3D11_BLEND_INV_SRC_ALPHA;
      break;
    case PkAdd:
      r->SrcBlend = r->SrcBlendAlpha = D3D11_BLEND_ONE;
      r->DestBlend = r->DestBlendAlpha = D3D11_BLEND_ONE;
      break;
    default: break;
  }
  r->RenderTargetWriteMask = rgba ? D3D11_COLOR_WRITE_ENABLE_ALL
                                  : (D3D11_COLOR_WRITE_ENABLE_RED | D3D11_COLOR_WRITE_ENABLE_GREEN | D3D11_COLOR_WRITE_ENABLE_BLUE);
  if (FAILED(ID3D11Device_CreateBlendState(dev, &d, b))) *b = NULL;
  return *b;
}

/* ---- starting, stopping ----------------------------------------------------------------------- */

static int backBuffer(void) {
  if (backRtv) return 1;
  ID3D11Texture2D *b = NULL;
  HRESULT hr = IDXGISwapChain_GetBuffer(swap, 0, &IID_ID3D11Texture2D, (void **)&b);
  if (FAILED(hr) || !b) return fail("the swapchain's buffer", hr);
  hr = ID3D11Device_CreateRenderTargetView(dev, (ID3D11Resource *)b, NULL, &backRtv);
  ID3D11Texture2D_Release(b);
  if (FAILED(hr)) return fail("the swapchain's render target", hr);
  return 1;
}

/* (0.99.29: with RETRO_LOW_LATENCY=1 a waitable swapchain, one frame queued at most -- a frame begins
   once the screen has taken the one before, as Direct3D 12's; with RETRO_TEARING=1 frames shown at
   once, tearing where they meet the refresh, where the system lets a window -- flip model only) */
static UINT swapFlags;
static HANDLE latencyWait;
static int tearing;

static int tearingAllowed(IDXGIFactory1 *f1) {
  IDXGIFactory5 *f5 = NULL;
  BOOL allow = FALSE;
  if (SUCCEEDED(IDXGIFactory1_QueryInterface(f1, &IID_IDXGIFactory5, (void **)&f5))) {
    if (FAILED(IDXGIFactory5_CheckFeatureSupport(f5, DXGI_FEATURE_PRESENT_ALLOW_TEARING, &allow, sizeof allow)))
      allow = FALSE;
    IDXGIFactory5_Release(f5);
  }
  return allow != FALSE;
}

static int makeSwapchain(int w, int h) {
  /* (a flip model swapchain -- Windows 10's, then 8's --, else the blt model's: the window's alone) */
  IDXGIDevice *dd = NULL;
  IDXGIAdapter *ad = NULL;
  IDXGIFactory1 *f1 = NULL;
  IDXGIFactory2 *f2 = NULL;
  HRESULT hr = ID3D11Device_QueryInterface(dev, &IID_IDXGIDevice, (void **)&dd);
  {
    /* (0.99.28, RETRO_LOW_LATENCY=1: one frame queued for the screen at most, not DXGI's three --
       a frame shows the input it began with a refresh or two sooner) */
    const char *ll = getenv("RETRO_LOW_LATENCY");
    IDXGIDevice1 *dd1 = NULL;
    if (ll && strcmp(ll, "1") == 0 && SUCCEEDED(hr) &&
        SUCCEEDED(IDXGIDevice_QueryInterface(dd, &IID_IDXGIDevice1, (void **)&dd1))) {
      IDXGIDevice1_SetMaximumFrameLatency(dd1, 1);
      IDXGIDevice1_Release(dd1);
    }
  }
  if (SUCCEEDED(hr)) hr = IDXGIDevice_GetAdapter(dd, &ad);
  if (SUCCEEDED(hr)) hr = IDXGIAdapter_GetParent(ad, &IID_IDXGIFactory1, (void **)&f1);
  if (FAILED(hr)) {
    REL(ad);
    REL(dd);
    return fail("no DXGI factory", hr);
  }
  swapFlags = 0;
  latencyWait = NULL;
  tearing = 0;
  if (SUCCEEDED(IDXGIFactory1_QueryInterface(f1, &IID_IDXGIFactory2, (void **)&f2))) {
    const char *ll = getenv("RETRO_LOW_LATENCY"), *te = getenv("RETRO_TEARING");
    tearing = te && strcmp(te, "1") == 0 && tearingAllowed(f1);
    UINT asked = (ll && strcmp(ll, "1") == 0 ? DXGI_SWAP_CHAIN_FLAG_FRAME_LATENCY_WAITABLE_OBJECT : 0) |
                 (tearing ? DXGI_SWAP_CHAIN_FLAG_ALLOW_TEARING : 0);
    DXGI_SWAP_EFFECT effects[2] = {DXGI_SWAP_EFFECT_FLIP_DISCARD, DXGI_SWAP_EFFECT_FLIP_SEQUENTIAL};
    /* (each effect with the flags asked, then without: a system that will not, as before) */
    for (int i = 0; i < 4 && !swap; i++) {
      UINT flags = i % 2 == 0 ? asked : 0;
      if (i % 2 == 1 && asked == 0) continue;
      DXGI_SWAP_CHAIN_DESC1 d;
      memset(&d, 0, sizeof d);
      d.Width = (UINT)w;
      d.Height = (UINT)h;
      d.Format = DXGI_FORMAT_B8G8R8A8_UNORM;
      d.SampleDesc.Count = 1;
      d.BufferUsage = DXGI_USAGE_RENDER_TARGET_OUTPUT;
      d.BufferCount = 2;
      d.Scaling = DXGI_SCALING_STRETCH;
      d.SwapEffect = effects[i / 2];
      d.AlphaMode = DXGI_ALPHA_MODE_UNSPECIFIED;
      d.Flags = flags;
      IDXGISwapChain1 *s1 = NULL;
      if (SUCCEEDED(IDXGIFactory2_CreateSwapChainForHwnd(f2, (IUnknown *)dev, hwnd, &d, NULL, NULL, &s1))) {
        swap = (IDXGISwapChain *)s1;
        swapFlags = flags;
      }
    }
    if (!(swapFlags & DXGI_SWAP_CHAIN_FLAG_ALLOW_TEARING)) tearing = 0;
    IDXGISwapChain2 *s2 = NULL;
    if (swap && (swapFlags & DXGI_SWAP_CHAIN_FLAG_FRAME_LATENCY_WAITABLE_OBJECT) &&
        SUCCEEDED(IDXGISwapChain_QueryInterface(swap, &IID_IDXGISwapChain2, (void **)&s2))) {
      if (SUCCEEDED(IDXGISwapChain2_SetMaximumFrameLatency(s2, 1)))
        latencyWait = IDXGISwapChain2_GetFrameLatencyWaitableObject(s2);
      IDXGISwapChain2_Release(s2);
    }
  }
  if (!swap) {
    DXGI_SWAP_CHAIN_DESC d;
    memset(&d, 0, sizeof d);
    d.BufferDesc.Width = (UINT)w;
    d.BufferDesc.Height = (UINT)h;
    d.BufferDesc.Format = DXGI_FORMAT_B8G8R8A8_UNORM;
    d.SampleDesc.Count = 1;
    d.BufferUsage = DXGI_USAGE_RENDER_TARGET_OUTPUT;
    d.BufferCount = 1;
    d.OutputWindow = hwnd;
    d.Windowed = TRUE;
    d.SwapEffect = DXGI_SWAP_EFFECT_DISCARD;
    hr = IDXGIFactory1_CreateSwapChain(f1, (IUnknown *)dev, &d, &swap);
  }
  /* (Alt+Enter is the app's: not DXGI's full screen) */
  if (swap) IDXGIFactory1_MakeWindowAssociation(f1, hwnd, DXGI_MWA_NO_ALT_ENTER);
  REL(f2);
  REL(f1);
  REL(ad);
  REL(dd);
  if (!swap) return fail("no swapchain for the window", hr);
  swapW = w;
  swapH = h;
  return backBuffer();
}

static void dropDevice(void) {
  if (ctx) {
    ID3D11DeviceContext_ClearState(ctx);
    ID3D11DeviceContext_Flush(ctx);
  }
  for (int i = 0; i < ntex; i++) dropTex(&texs[i]);
  ntex = 0;
  own = standIn = 0;
  target = 0;
  bound = -1;
  for (int i = 0; i < PrAll; i++) { REL(vs[i]); REL(ps[i]); }
  for (int i = 0; i < PkCount; i++) { REL(blends[i][0]); REL(blends[i][1]); }
  REL(layoutMain);
  REL(layoutFx);
  REL(raster);
  REL(nearest);
  REL(linearS);
  REL(ring);
  REL(quadIndex);
  REL(cbuf);
  REL(backRtv);
  if (latencyWait) { CloseHandle(latencyWait); latencyWait = NULL; }
  REL(swap);
  REL(infoq);
  REL(ctx);
  REL(dev);
  started = 0;
}

static void utf8Of(const WCHAR *w, char *out, int n) {
  if (WideCharToMultiByte(CP_UTF8, 0, w, -1, out, n, NULL, NULL) <= 0) out[0] = 0;
}

static int makeDevice(void) {
  D3D_FEATURE_LEVEL levels[4] = {D3D_FEATURE_LEVEL_11_1, D3D_FEATURE_LEVEL_11_0, D3D_FEATURE_LEVEL_10_1,
                                 D3D_FEATURE_LEVEL_10_0};
  UINT flags = D3D11_CREATE_DEVICE_BGRA_SUPPORT;
  const char *dbg = getenv("RETRO_D3D_DEBUG");
  bool debug = dbg && dbg[0] && dbg[0] != '0';
  if (debug) flags |= D3D11_CREATE_DEVICE_DEBUG;
  const char *warp = getenv("RETRO_D3D_WARP");
  D3D_DRIVER_TYPE drivers[2] = {D3D_DRIVER_TYPE_HARDWARE, D3D_DRIVER_TYPE_WARP};
  HRESULT hr = E_FAIL;
  for (int i = (warp && warp[0] == '1') ? 1 : 0; i < 2 && !dev; i++) {
    hr = D3D11CreateDevice(NULL, drivers[i], NULL, flags, levels, 4, D3D11_SDK_VERSION, &dev, &level, &ctx);
    if (hr == E_INVALIDARG)        /* (no 11.1 on this system: asked again without it) */
      hr = D3D11CreateDevice(NULL, drivers[i], NULL, flags, levels + 1, 3, D3D11_SDK_VERSION, &dev, &level, &ctx);
  }
  if (FAILED(hr) || !dev) {
    if (debug) return fail("no Direct3D 11 device with the debug layer (Windows' Graphics Tools)", hr);
    return fail("no Direct3D 11 device", hr);
  }
  if (debug) ID3D11Device_QueryInterface(dev, &IID_ID3D11InfoQueue, (void **)&infoq);
  /* (the GPU's name; Microsoft's Basic Render Driver -- WARP -- is the processor's) */
  IDXGIDevice *dd = NULL;
  IDXGIAdapter *ad = NULL;
  devName[0] = 0;
  software = false;
  if (SUCCEEDED(ID3D11Device_QueryInterface(dev, &IID_IDXGIDevice, (void **)&dd)) &&
      SUCCEEDED(IDXGIDevice_GetAdapter(dd, &ad))) {
    DXGI_ADAPTER_DESC ds;
    if (SUCCEEDED(IDXGIAdapter_GetDesc(ad, &ds))) {
      utf8Of(ds.Description, devName, sizeof devName);
      software = ds.VendorId == 0x1414 && ds.DeviceId == 0x8c;
    }
  }
  REL(ad);
  REL(dd);
  if (strstr(devName, "llvmpipe") || strstr(devName, "SwiftShader") || strstr(devName, "Basic Render")) software = true;
  if (!devName[0]) snprintf(devName, sizeof devName, "Direct3D 11 device");
  snprintf(version, sizeof version, "%d.%d", (int)(level >> 12) & 15, (int)(level >> 8) & 15);
  maxTex = level >= D3D_FEATURE_LEVEL_11_0 ? 16384 : 8192;
  UINT support = 0;
  has565 = SUCCEEDED(ID3D11Device_CheckFormatSupport(dev, DXGI_FORMAT_B5G6R5_UNORM, &support)) &&
           (support & D3D11_FORMAT_SUPPORT_TEXTURE2D) && (support & D3D11_FORMAT_SUPPORT_SHADER_SAMPLE);
  /* (what every frame uses: the ring of what is sent, the rectangles' indices, the numbers' block,
   * the samplers, the rasterizer's state) */
  D3D11_BUFFER_DESC bd;
  memset(&bd, 0, sizeof bd);
  bd.ByteWidth = RING;
  bd.Usage = D3D11_USAGE_DYNAMIC;
  bd.BindFlags = D3D11_BIND_VERTEX_BUFFER;
  bd.CPUAccessFlags = D3D11_CPU_ACCESS_WRITE;
  if (FAILED(hr = ID3D11Device_CreateBuffer(dev, &bd, NULL, &ring))) return fail("no vertex ring", hr);
  ringUsed = RING;                          /* (discarded at its first use) */
  uint16_t *ix = malloc(QUADS * 6 * sizeof(uint16_t));
  if (!ix) return fail("no memory", 0);
  for (int q = 0; q < QUADS; q++) {
    uint16_t b = (uint16_t)(q * 4);
    ix[q * 6] = b; ix[q * 6 + 1] = b + 1; ix[q * 6 + 2] = b + 2;
    ix[q * 6 + 3] = b; ix[q * 6 + 4] = b + 2; ix[q * 6 + 5] = b + 3;
  }
  memset(&bd, 0, sizeof bd);
  bd.ByteWidth = QUADS * 6 * sizeof(uint16_t);
  bd.Usage = D3D11_USAGE_IMMUTABLE;
  bd.BindFlags = D3D11_BIND_INDEX_BUFFER;
  D3D11_SUBRESOURCE_DATA sd = {ix, 0, 0};
  hr = ID3D11Device_CreateBuffer(dev, &bd, &sd, &quadIndex);
  free(ix);
  if (FAILED(hr)) return fail("no index buffer", hr);
  memset(&bd, 0, sizeof bd);
  bd.ByteWidth = 128;
  bd.Usage = D3D11_USAGE_DYNAMIC;
  bd.BindFlags = D3D11_BIND_CONSTANT_BUFFER;
  bd.CPUAccessFlags = D3D11_CPU_ACCESS_WRITE;
  if (FAILED(hr = ID3D11Device_CreateBuffer(dev, &bd, NULL, &cbuf))) return fail("no constant buffer", hr);
  D3D11_SAMPLER_DESC s;
  memset(&s, 0, sizeof s);
  s.AddressU = s.AddressV = s.AddressW = D3D11_TEXTURE_ADDRESS_CLAMP;
  s.ComparisonFunc = D3D11_COMPARISON_NEVER;
  s.MaxAnisotropy = 1;
  s.Filter = D3D11_FILTER_MIN_MAG_MIP_POINT;
  if (FAILED(hr = ID3D11Device_CreateSamplerState(dev, &s, &nearest))) return fail("no sampler", hr);
  s.Filter = D3D11_FILTER_MIN_MAG_MIP_LINEAR;
  if (FAILED(hr = ID3D11Device_CreateSamplerState(dev, &s, &linearS))) return fail("no sampler", hr);
  D3D11_RASTERIZER_DESC r;
  memset(&r, 0, sizeof r);
  r.FillMode = D3D11_FILL_SOLID;
  r.CullMode = D3D11_CULL_NONE;
  r.DepthClipEnable = TRUE;
  r.ScissorEnable = TRUE;
  if (FAILED(hr = ID3D11Device_CreateRasterizerState(dev, &r, &raster))) return fail("no rasterizer state", hr);
  return 1;
}

int retro_d3d11_start(void *window) {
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
    if (standIn) retro_d3d11_update_texture(standIn, KindColor, 0, 0, 1, 1, &zero);
  }
  if (!standIn) {
    dropDevice();
    return fail("no texture", 0);
  }
  started = 1;
  lost = 0;
  return 1;
}

void retro_d3d11_stop(void) {
  drainInfo();
  dropDevice();
  hwnd = NULL;
  glassReset();
}

/* (0.99.30: `gpuPresentId` and `gpuGlassNs` -- dxgiglass.h) */
long long retro_d3d11_present_id(void) { return started && swap ? (long long)glassGivenNo : 0; }
long long retro_d3d11_glass_ns(long long id) { return started ? glassNsOf(swap, id) : -1; }

int retro_d3d11_lost(void) { return lost; }

int retro_d3d11_ready(void) {
  if (!started || lost) return 0;
  return !hwnd || !IsIconic(hwnd);
}

/* ---- a frame ------------------------------------------------------------------------------------- */

int retro_d3d11_begin(int w, int h, int clear) {
  if (!started || lost) return 0;
  seeThrough = clear != 0;
  if (swap && (w != swapW || h != swapH)) {
    ID3D11DeviceContext_OMSetRenderTargets(ctx, 0, NULL, NULL);
    bound = -1;
    REL(backRtv);
    HRESULT hr = IDXGISwapChain_ResizeBuffers(swap, 0, (UINT)w, (UINT)h, DXGI_FORMAT_UNKNOWN, swapFlags);
    if (FAILED(hr)) return fail("the swapchain not sized", hr);
    swapW = w;
    swapH = h;
    if (!backBuffer()) return 0;
  }
  if (latencyWait) WaitForSingleObjectEx(latencyWait, 1000, TRUE);
  DTex *o = texOf(own);
  if (!o || o->w != w || o->h != h) {
    if (o) {
      if (bound == own) { ID3D11DeviceContext_OMSetRenderTargets(ctx, 0, NULL, NULL); bound = -1; }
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

void retro_d3d11_target(int t, int frame) {
  target = t ? t : own;
  targetFrame = frame != 0;
}

void retro_d3d11_clip(int x, int y, int w, int h) { clipX = x; clipY = y; clipW = w; clipH = h; }

static ID3D11ShaderResourceView *sampled(int t) {
  DTex *x = texOf(t);
  if (!x || t == target) x = texOf(standIn);
  return x ? x->srv : NULL;
}

static bool bindTarget(void) {
  /* (the target drawn into: what is read is let go of first -- never read and drawn into at once) */
  DTex *t = texOf(target);
  if (!t || !t->rtv) return false;
  if (bound != target) {
    ID3D11ShaderResourceView *none[3] = {NULL, NULL, NULL};
    ID3D11DeviceContext_PSSetShaderResources(ctx, 0, 3, none);
    ID3D11DeviceContext_OMSetRenderTargets(ctx, 1, &t->rtv, NULL);
    bound = target;
  }
  return true;
}

static void setRects(bool full) {
  DTex *t = texOf(target);
  D3D11_VIEWPORT v = {0, 0, (float)t->w, (float)t->h, 0, 1};
  ID3D11DeviceContext_RSSetViewports(ctx, 1, &v);
  D3D11_RECT s = {0, 0, t->w, t->h};
  if (!full && clipW > 0 && clipH > 0) {
    /* (in its rows, from the bottom: as OpenGL keeps them) */
    int x0 = clipX < 0 ? 0 : (clipX > t->w ? t->w : clipX);
    int x1 = clipX + clipW > t->w ? t->w : (clipX + clipW < x0 ? x0 : clipX + clipW);
    int yb = t->h - clipY - clipH;
    int y0 = yb < 0 ? 0 : (yb > t->h ? t->h : yb);
    int y1 = t->h - clipY > t->h ? t->h : (t->h - clipY < y0 ? y0 : t->h - clipY);
    s.left = x0; s.top = y0; s.right = x1; s.bottom = y1;
  }
  ID3D11DeviceContext_RSSetScissorRects(ctx, 1, &s);
}

static bool frameRgba(void) { return !targetFrame || seeThrough; }

static bool sendVertices(const void *v, int bytes, ID3D11Buffer **vb, UINT *off, ID3D11Buffer **own) {
  /* (into the ring -- written after what the GPU may still read, the whole ring let go of when it is
   * full --; more than it holds: a buffer of its own, kept by the draw as long as it reads it) */
  *own = NULL;
  if (bytes > RING) {
    D3D11_BUFFER_DESC bd;
    memset(&bd, 0, sizeof bd);
    bd.ByteWidth = (UINT)bytes;
    bd.Usage = D3D11_USAGE_IMMUTABLE;
    bd.BindFlags = D3D11_BIND_VERTEX_BUFFER;
    D3D11_SUBRESOURCE_DATA sd = {v, 0, 0};
    if (FAILED(ID3D11Device_CreateBuffer(dev, &bd, &sd, own))) return false;
    *vb = *own;
    *off = 0;
    return true;
  }
  int o = (ringUsed + 15) / 16 * 16;
  D3D11_MAP how = D3D11_MAP_WRITE_NO_OVERWRITE;
  if (o + bytes > RING) {
    o = 0;
    how = D3D11_MAP_WRITE_DISCARD;
  }
  D3D11_MAPPED_SUBRESOURCE m;
  if (FAILED(ID3D11DeviceContext_Map(ctx, (ID3D11Resource *)ring, 0, how, 0, &m))) return false;
  memcpy((uint8_t *)m.pData + o, v, (size_t)bytes);
  ID3D11DeviceContext_Unmap(ctx, (ID3D11Resource *)ring, 0);
  ringUsed = o + bytes;
  *vb = ring;
  *off = (UINT)o;
  return true;
}

static void setNumbers(const float *block, int bytes) {
  D3D11_MAPPED_SUBRESOURCE m;
  if (FAILED(ID3D11DeviceContext_Map(ctx, (ID3D11Resource *)cbuf, 0, D3D11_MAP_WRITE_DISCARD, 0, &m))) return;
  memset(m.pData, 0, 128);
  memcpy(m.pData, block, (size_t)(bytes < 128 ? bytes : 128));
  ID3D11DeviceContext_Unmap(ctx, (ID3D11Resource *)cbuf, 0);
  ID3D11DeviceContext_VSSetConstantBuffers(ctx, 0, 1, &cbuf);
  ID3D11DeviceContext_PSSetConstantBuffers(ctx, 0, 1, &cbuf);
}

void retro_d3d11_draw(const RetroVtx *v, int n, const RetroBatch *b, int nb, int mask, int color, int blend) {
  calls = 0;
  if (!started || lost || n <= 0) return;
  ID3D11Buffer *vb, *mine;
  UINT off, stride = sizeof(RetroVtx);
  if (!sendVertices(v, n * (int)sizeof(RetroVtx), &vb, &off, &mine)) return;
  if (bindTarget()) {
    setRects(false);
    DTex *t = texOf(target);
    float scale[2] = {2.0f / t->w, 2.0f / t->h};
    setNumbers(scale, sizeof scale);
    ID3D11DeviceContext_IASetInputLayout(ctx, layoutMain);
    ID3D11DeviceContext_IASetVertexBuffers(ctx, 0, 1, &vb, &stride, &off);
    ID3D11DeviceContext_IASetIndexBuffer(ctx, quadIndex, DXGI_FORMAT_R16_UINT, 0);
    ID3D11DeviceContext_IASetPrimitiveTopology(ctx, D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
    ID3D11DeviceContext_RSSetState(ctx, raster);
    ID3D11DeviceContext_VSSetShader(ctx, vs[PrMain], NULL, 0);
    ID3D11DeviceContext_PSSetShader(ctx, ps[PrMain], NULL, 0);
    bool rgba = frameRgba();
    for (int i = 0; i < nb; i++) {
      if (b[i].count <= 0) continue;
      int pk = blend == BlCopy ? PkCopy : blend == BlKeepOut ? PkKeepOut : blend == BlAdd ? PkAdd
             : b[i].lcd ? PkLcd : seeThrough ? PkOverSee : PkOver;
      ID3D11BlendState *bs = blendOf(pk, rgba);
      if (!bs) continue;
      float k[4] = {0, 0, 0, 0};
      if (pk == PkLcd) {
        k[0] = ((b[i].lcd >> 16) & 255) / 255.0f;
        k[1] = ((b[i].lcd >> 8) & 255) / 255.0f;
        k[2] = (b[i].lcd & 255) / 255.0f;
        k[3] = 1;
      }
      ID3D11DeviceContext_OMSetBlendState(ctx, bs, k, 0xffffffff);
      ID3D11ShaderResourceView *srv[3] = {sampled(mask), sampled(color), sampled((int)b[i].tex)};
      ID3D11SamplerState *smp[3] = {nearest, nearest, b[i].linear ? linearS : nearest};
      ID3D11DeviceContext_PSSetShaderResources(ctx, 0, 3, srv);
      ID3D11DeviceContext_PSSetSamplers(ctx, 4, 3, smp);
      int q = b[i].first / 4, qEnd = (b[i].first + b[i].count) / 4;
      while (q < qEnd) {
        int w = q / QUADS;
        int m = (qEnd < (w + 1) * QUADS ? qEnd : (w + 1) * QUADS) - q;
        ID3D11DeviceContext_DrawIndexed(ctx, (UINT)(m * 6), (UINT)((q - w * QUADS) * 6), w * QUADS * 4);
        calls++;
        q += m;
      }
    }
  }
  if (mine) ID3D11Buffer_Release(mine);
}

void retro_d3d11_clear(uint32_t color, uint8_t alpha) {
  if (!started || lost) return;
  DTex *t = texOf(target);
  if (!t || !t->rtv) return;
  bool whole = clipW <= 0 || clipH <= 0 || (clipX <= 0 && clipY <= 0 && clipX + clipW >= t->w && clipY + clipH >= t->h);
  if (whole) {
    float c[4] = {((color >> 16) & 255) / 255.0f, ((color >> 8) & 255) / 255.0f, (color & 255) / 255.0f, alpha / 255.0f};
    ID3D11DeviceContext_ClearRenderTargetView(ctx, t->rtv, c);
    return;
  }
  /* (a part: drawn, its color put in place, its alpha too) */
  uint8_t col[4] = {(uint8_t)((color >> 16) & 255), (uint8_t)((color >> 8) & 255), (uint8_t)(color & 255), alpha};
  RetroVtx q[4];
  memset(q, 0, sizeof q);
  float xs[4] = {(float)clipX, (float)(clipX + clipW), (float)(clipX + clipW), (float)clipX};
  float ys[4] = {(float)clipY, (float)clipY, (float)(clipY + clipH), (float)(clipY + clipH)};
  for (int i = 0; i < 4; i++) { q[i].x = xs[i]; q[i].y = ys[i]; memcpy(q[i].col, col, 4); }
  RetroBatch bt = {0, 4, 0, false, 0};
  bool keep = targetFrame;
  targetFrame = false;                       /* (all four channels written) */
  retro_d3d11_draw(q, 4, &bt, 1, standIn, standIn, BlCopy);
  targetFrame = keep;
}

int retro_d3d11_copy_out(int x, int y, int w, int h, int dst) {
  DTex *s = texOf(target), *d = texOf(dst);
  if (!started || lost || !s || !d || w <= 0 || h <= 0 || dst == target) return 0;
  int sx = x < 0 ? 0 : x;
  int sy = s->h - y - h;
  if (sy < 0) sy = 0;
  int cw = w > s->w - sx ? s->w - sx : w;
  int ch = h > s->h - sy ? s->h - sy : h;
  if (cw > d->w) cw = d->w;
  if (ch > d->h) ch = d->h;
  if (cw <= 0 || ch <= 0 || s->format != d->format) return 0;
  /* (both in OpenGL's rows: copied as they lie) */
  D3D11_BOX box = {(UINT)sx, (UINT)sy, 0, (UINT)(sx + cw), (UINT)(sy + ch), 1};
  ID3D11DeviceContext_CopySubresourceRegion(ctx, (ID3D11Resource *)d->tex, 0, 0, 0, 0, (ID3D11Resource *)s->tex, 0, &box);
  return 1;
}

int retro_d3d11_fx(int prog, int src, int dst, int ax, int ay, int aw, int ah, const float *params, int np, int blend) {
  if (!started || lost || prog < 0 || prog >= PrAll || !vs[prog] || !ps[prog]) return 0;
  int back = target;
  bool backFrame = targetFrame;
  if (dst) {
    if (!texOf(dst)) return 0;
    retro_d3d11_target(dst, 0);
  }
  DTex *t = texOf(target);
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
  ID3D11BlendState *bs = blendOf(pk, prog == PrBlit ? true : frameRgba());
  ID3D11Buffer *vb, *mine = NULL;
  UINT off, stride = 8;
  if (bs && sendVertices(q, sizeof q, &vb, &off, &mine) && bindTarget()) {
    setRects(dst != 0);
    float block[32];
    memset(block, 0, sizeof block);
    memcpy(block, params, (size_t)(np < 32 ? np : 32) * sizeof(float));
    setNumbers(block, paramBytes[prog] > 0 ? paramBytes[prog] : 4);
    float k[4] = {0, 0, 0, 0};
    ID3D11DeviceContext_OMSetBlendState(ctx, bs, k, 0xffffffff);
    ID3D11DeviceContext_IASetInputLayout(ctx, layoutFx);
    ID3D11DeviceContext_IASetVertexBuffers(ctx, 0, 1, &vb, &stride, &off);
    ID3D11DeviceContext_IASetPrimitiveTopology(ctx, D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
    ID3D11DeviceContext_RSSetState(ctx, raster);
    ID3D11DeviceContext_VSSetShader(ctx, vs[prog], NULL, 0);
    ID3D11DeviceContext_PSSetShader(ctx, ps[prog], NULL, 0);
    ID3D11ShaderResourceView *srv[3] = {sampled(src), NULL, NULL};
    ID3D11DeviceContext_PSSetShaderResources(ctx, 0, 3, srv);
    ID3D11DeviceContext_PSSetSamplers(ctx, 4, 1, &nearest);
    ID3D11DeviceContext_Draw(ctx, 6, 0);
    ok = 1;
  }
  if (mine) ID3D11Buffer_Release(mine);
  if (dst) {
    target = back;
    targetFrame = backFrame;
  }
  return ok;
}

int retro_d3d11_can_pass(int prog) {
  return started && prog >= 0 && prog < PrAll && vs[prog] && ps[prog] && blendOf(PkCopy, true) != NULL;
}

void retro_d3d11_read_back(int x, int y, int w, int h, uint32_t *out) {
  DTex *t = texOf(target);
  if (!started || lost || !t || w <= 0 || h <= 0 || !out) return;
  int sy = t->h - y - h;
  if (x < 0 || sy < 0 || x + w > t->w || sy + h > t->h) return;
  D3D11_TEXTURE2D_DESC d;
  memset(&d, 0, sizeof d);
  d.Width = (UINT)w;
  d.Height = (UINT)h;
  d.MipLevels = 1;
  d.ArraySize = 1;
  d.Format = t->format;
  d.SampleDesc.Count = 1;
  d.Usage = D3D11_USAGE_STAGING;
  d.CPUAccessFlags = D3D11_CPU_ACCESS_READ;
  ID3D11Texture2D *st = NULL;
  if (FAILED(ID3D11Device_CreateTexture2D(dev, &d, NULL, &st))) return;
  D3D11_BOX box = {(UINT)x, (UINT)sy, 0, (UINT)(x + w), (UINT)(sy + h), 1};
  ID3D11DeviceContext_CopySubresourceRegion(ctx, (ID3D11Resource *)st, 0, 0, 0, 0, (ID3D11Resource *)t->tex, 0, &box);
  D3D11_MAPPED_SUBRESOURCE m;
  if (SUCCEEDED(ID3D11DeviceContext_Map(ctx, (ID3D11Resource *)st, 0, D3D11_MAP_READ, 0, &m))) {
    for (int j = 0; j < h; j++) {
      const uint8_t *row = (const uint8_t *)m.pData + (size_t)(h - 1 - j) * m.RowPitch;  /* (from the bottom: the top one first) */
      for (int i = 0; i < w; i++)
        out[j * w + i] = ((uint32_t)row[i * 4 + 3] << 24) | ((uint32_t)row[i * 4] << 16) |
                         ((uint32_t)row[i * 4 + 1] << 8) | (uint32_t)row[i * 4 + 2];
    }
    ID3D11DeviceContext_Unmap(ctx, (ID3D11Resource *)st, 0);
  }
  ID3D11Texture2D_Release(st);
  drainInfo();
}

int retro_d3d11_present(void) {
  if (!started || lost) return 0;
  if (swap && backBuffer()) {
    /* (the frame onto the swapchain's buffer the right way up: the blit pass, its rows turned) */
    DTex *o = texOf(own);
    ID3D11ShaderResourceView *none[3] = {NULL, NULL, NULL};
    ID3D11DeviceContext_PSSetShaderResources(ctx, 0, 3, none);
    ID3D11DeviceContext_OMSetRenderTargets(ctx, 1, &backRtv, NULL);
    bound = 0;
    float q[12] = {0, 0, 1, 0, 1, 1, 0, 0, 1, 1, 0, 1};
    float k[2] = {seeThrough ? 1.0f : 0.0f, 1.0f};
    ID3D11Buffer *vb, *mine = NULL;
    UINT off, stride = 8;
    ID3D11BlendState *bs = blendOf(PkCopy, true);
    if (o && bs && vs[PrBlit] && sendVertices(q, sizeof q, &vb, &off, &mine)) {
      D3D11_VIEWPORT v = {0, 0, (float)swapW, (float)swapH, 0, 1};
      D3D11_RECT s = {0, 0, swapW, swapH};
      ID3D11DeviceContext_RSSetViewports(ctx, 1, &v);
      ID3D11DeviceContext_RSSetScissorRects(ctx, 1, &s);
      setNumbers(k, sizeof k);
      float f[4] = {0, 0, 0, 0};
      ID3D11DeviceContext_OMSetBlendState(ctx, bs, f, 0xffffffff);
      ID3D11DeviceContext_IASetInputLayout(ctx, layoutFx);
      ID3D11DeviceContext_IASetVertexBuffers(ctx, 0, 1, &vb, &stride, &off);
      ID3D11DeviceContext_IASetPrimitiveTopology(ctx, D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
      ID3D11DeviceContext_RSSetState(ctx, raster);
      ID3D11DeviceContext_VSSetShader(ctx, vs[PrBlit], NULL, 0);
      ID3D11DeviceContext_PSSetShader(ctx, ps[PrBlit], NULL, 0);
      ID3D11DeviceContext_PSSetShaderResources(ctx, 0, 1, &o->srv);
      ID3D11DeviceContext_PSSetSamplers(ctx, 4, 1, &nearest);
      ID3D11DeviceContext_Draw(ctx, 6, 0);
    }
    if (mine) ID3D11Buffer_Release(mine);
    ID3D11DeviceContext_PSSetShaderResources(ctx, 0, 3, none);
    HRESULT hr = IDXGISwapChain_Present(swap, tearing ? 0 : 1, tearing ? DXGI_PRESENT_ALLOW_TEARING : 0);
    drainInfo();
    if (hr == DXGI_ERROR_DEVICE_REMOVED || hr == DXGI_ERROR_DEVICE_RESET) {
      lost = 1;           /* (the device gone: made again at the next start -- `retroui/d3d11`) */
      return 0;
    }
    glassGiven(swap);     /* (0.99.30: its number, for when it is on the glass) */
    return 1;
  }
  ID3D11DeviceContext_Flush(ctx);
  drainInfo();
  return 1;
}

void retro_d3d11_trim(void) {
  if (ctx) ID3D11DeviceContext_Flush(ctx);
}
