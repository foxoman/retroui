/* The GPU renderer's Metal backend (0.99.5, retroui/metal): GpuBackend written straight against
 * Metal on macOS and iOS -- the kit's shaders as MSL made ahead (retroui/gpushaders, compiled as
 * the device starts), a pipeline for each of the few ways it draws, kept in a binary archive in
 * the app's cache folder where the system has them; the frame drawn into a texture of its own kept
 * from frame to frame -- only what changed drawn again --, its rows as OpenGL keeps them, then
 * drawn onto the layer's drawable the right way up and shown. Every copy into a texture is a blit
 * encoded between the frame's render encoders, in order with them: none written while the GPU may
 * still read it. Metal 2's API: every device with Metal, the newest too.
 *
 * Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net */

#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>
#include <TargetConditionals.h>
#if TARGET_OS_IPHONE
#import <UIKit/UIKit.h>
#else
#import <Cocoa/Cocoa.h>
#endif
#include <dispatch/dispatch.h>
#include <os/lock.h>
#include <objc/message.h>
#include <stdint.h>
#include <stdbool.h>
#include <string.h>
#include <stdlib.h>
#include <stdio.h>

/* (as retroui/gpubackend has them) */
enum { KindColor, KindMask, Kind565, KindGrayAlpha, KindTarget };
enum { BlOver, BlCopy, BlKeepOut, BlAdd };
enum { PrMain, PrBlit, PrDown, PrBox, PrGlass, PrCopy, PrCut, PrLens, PrMaterial, PrCount };
/* (0.99.34: an app's effects past the kit's programs -- `retroui/effects`, one a number, 32 at most) */
enum { PrEffects = 32, PrAll = PrCount + PrEffects };
enum { PkOver, PkOverSee, PkLcd, PkCopy, PkKeepOut, PkAdd };

typedef struct { int32_t first, count; uint32_t tex; bool linear; uint32_t lcd; } RetroBatch;
typedef struct { float x, y, u, v; uint8_t col[4], mode[4]; float shape[4]; } RetroVtx;

#define QUADS 16384
#define RING (4 << 20)

@interface RetroTex : NSObject
@property (nonatomic, strong) id<MTLTexture> tex;
@property (nonatomic) int w, h, kind;
@end
@implementation RetroTex
@end

static id<MTLDevice> dev;
static id<MTLCommandQueue> queue;
static CAMetalLayer *layer;
#if TARGET_OS_IPHONE
static UIView *view;
#else
static NSView *view;
#endif
static NSMutableArray *texs;                   /* (a handle - 1 each: RetroTex, or NSNull) */
static NSMutableDictionary *pipes;
static id<MTLFunction> vfn[PrAll], ffn[PrAll];
static int paramBytes[PrAll];
static id<MTLSamplerState> nearest, linearS;
static id<MTLBuffer> quadIndex;
static id<MTLBuffer> rings[2];
/* (0.99.30: when each frame was on the glass -- the drawable's presentedTime, told on a thread of
   Metal's: macOS 10.15.4 and iOS 10.3 on) */
static int64_t glassGivenNo;                    /* (the last frame given's number) */
static struct { int64_t no; double t; } glassSeen[64];
static os_unfair_lock glassLock = OS_UNFAIR_LOCK_INIT;
static int ringSlot, ringUsed;
static dispatch_semaphore_t inFlight;
static id<MTLCommandBuffer> cmd;
static id<MTLRenderCommandEncoder> enc;
static int encTarget;
static int target, own, standIn;
static bool targetFrame = true, seeThrough, ownFresh, twoDrawables;
static int clipX, clipY, clipW, clipH;
static int calls, maxTex = 8192, started;
static char err[256], devName[160], version[32];
static id archive;                              /* (MTLBinaryArchive, where the system has it) */
static NSURL *archiveUrl;

const char *retro_mtl_error(void) { return err; }
const char *retro_mtl_device(void) { return devName; }
const char *retro_mtl_version(void) { return version; }
int retro_mtl_max_texture(void) { return maxTex; }
int retro_mtl_calls(void) { return calls; }

static RetroTex *texOf(int t) {
  if (t <= 0 || t > (int)texs.count) return nil;
  id x = texs[t - 1];
  return x == [NSNull null] ? nil : (RetroTex *)x;
}

static void endEncoder(void) {
  if (enc) { [enc endEncoding]; enc = nil; }
  encTarget = 0;
}

static void ensureCmd(void) {
  /* (the frame's commands: at most two lists in flight -- the rings they wrote, done with) */
  if (cmd) return;
  dispatch_semaphore_wait(inFlight, DISPATCH_TIME_FOREVER);
  cmd = [queue commandBuffer];
  ringSlot ^= 1;
  ringUsed = 0;
}

static void commitCmd(bool wait) {
  if (!cmd) return;
  endEncoder();
  dispatch_semaphore_t s = inFlight;
  [cmd addCompletedHandler:^(id<MTLCommandBuffer> b) { (void)b; dispatch_semaphore_signal(s); }];
  [cmd commit];
  if (wait) [cmd waitUntilCompleted];
  cmd = nil;
}

static void *ringAlloc(int bytes, int align, id<MTLBuffer> *buf, int *off) {
  int a = align > 0 ? align : 4;
  int o = (ringUsed + a - 1) / a * a;
  if (o + bytes <= RING) {
    ringUsed = o + bytes;
    *buf = rings[ringSlot];
    *off = o;
    return (uint8_t *)[rings[ringSlot] contents] + o;
  }
  /* (more than the ring holds: a buffer of its own, kept by the command list as long as it is used) */
  id<MTLBuffer> b = [dev newBufferWithLength:(NSUInteger)bytes options:MTLResourceStorageModeShared];
  if (!b) return NULL;
  *buf = b;
  *off = 0;
  return [b contents];
}

static MTLPixelFormat formatOf(int kind) {
  switch (kind) {
    case KindMask: return MTLPixelFormatR8Unorm;
    case KindGrayAlpha: return MTLPixelFormatRG8Unorm;
    default: return MTLPixelFormatRGBA8Unorm;     /* (565 made RGBA as it is sent: not every Mac has it) */
  }
}

static int bppOf(int kind) {
  switch (kind) {
    case KindMask: return 1;
    case KindGrayAlpha: return 2;
    default: return 4;
  }
}

static int newTex(int w, int h, int kind) {
  MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:formatOf(kind)
                                                                               width:(NSUInteger)w
                                                                              height:(NSUInteger)h
                                                                           mipmapped:NO];
  d.storageMode = MTLStorageModePrivate;
  d.usage = MTLTextureUsageShaderRead | (kind == KindTarget || kind == KindColor ? MTLTextureUsageRenderTarget : 0);
  if (@available(macOS 10.15, iOS 13.0, *)) {
    if (kind == KindMask) d.swizzle = MTLTextureSwizzleChannelsMake(MTLTextureSwizzleZero, MTLTextureSwizzleZero,
                                                                    MTLTextureSwizzleZero, MTLTextureSwizzleRed);
    else if (kind == KindGrayAlpha) d.swizzle = MTLTextureSwizzleChannelsMake(MTLTextureSwizzleRed, MTLTextureSwizzleRed,
                                                                             MTLTextureSwizzleRed, MTLTextureSwizzleGreen);
  }
  id<MTLTexture> t = [dev newTextureWithDescriptor:d];
  if (!t) return 0;
  RetroTex *x = [RetroTex new];
  x.tex = t;
  x.w = w;
  x.h = h;
  x.kind = kind;
  for (NSUInteger i = 0; i < texs.count; i++)
    if (texs[i] == [NSNull null]) { texs[i] = x; return (int)i + 1; }
  [texs addObject:x];
  return (int)texs.count;
}

void retro_mtl_update_texture(int t, int kind, int x, int y, int w, int h, const void *data) {
  RetroTex *tx = texOf(t);
  if (!tx || !data || w <= 0 || h <= 0) return;
  ensureCmd();
  int bpp = bppOf(kind);
  id<MTLBuffer> buf;
  int off;
  uint8_t *p = ringAlloc(w * h * bpp, 4, &buf, &off);
  if (!p) return;
  if (kind == Kind565) {
    /* (565, red in its top bits, as 8-bit RGBA) */
    const uint16_t *s = data;
    for (int i = 0; i < w * h; i++) {
      uint16_t v = s[i];
      p[i * 4] = (uint8_t)(((v >> 11) & 31) * 255 / 31);
      p[i * 4 + 1] = (uint8_t)(((v >> 5) & 63) * 255 / 63);
      p[i * 4 + 2] = (uint8_t)((v & 31) * 255 / 31);
      p[i * 4 + 3] = 255;
    }
  } else memcpy(p, data, (size_t)(w * h * bpp));
  endEncoder();
  id<MTLBlitCommandEncoder> b = [cmd blitCommandEncoder];
  [b copyFromBuffer:buf sourceOffset:(NSUInteger)off sourceBytesPerRow:(NSUInteger)(w * bpp)
      sourceBytesPerImage:(NSUInteger)(w * h * bpp) sourceSize:MTLSizeMake((NSUInteger)w, (NSUInteger)h, 1)
                toTexture:tx.tex destinationSlice:0 destinationLevel:0
        destinationOrigin:MTLOriginMake((NSUInteger)x, (NSUInteger)y, 0)];
  [b endEncoding];
}

int retro_mtl_new_texture(int w, int h, int kind, const void *data) {
  if (!started || w <= 0 || h <= 0 || w > maxTex || h > maxTex) return 0;
  int t = newTex(w, h, kind);
  if (t && data) retro_mtl_update_texture(t, kind, 0, 0, w, h, data);
  return t;
}

void retro_mtl_free_texture(int t) {
  if (!texOf(t) || t == own || t == standIn) return;
  texs[t - 1] = [NSNull null];    /* (the command lists that use it keep it until they are done) */
  if (target == t) target = own;
}

/* (0.99.34) The programs' MSL compiled ahead, as the app starts -- before its window is made --,
   each on a thread of the system's (a dispatch group): the start of the frames on Metal then
   finds them made, not compiled one after another on the app's thread. */
static dispatch_group_t earlyGroup;
static id<MTLFunction> evfn[PrAll], effn[PrAll];

void retro_mtl_early(int n, const char **vsrc, const char **fsrc) {
  @autoreleasepool {
    if (earlyGroup || n <= 0 || n > PrCount) return;
    if (@available(macOS 10.15, iOS 13.0, *)) {} else return;
    if (!dev) dev = MTLCreateSystemDefaultDevice();
    if (!dev) return;
    earlyGroup = dispatch_group_create();
    id<MTLDevice> d = dev;
    for (int i = 0; i < n; i++) {
      NSString *vs = [NSString stringWithUTF8String:vsrc[i]];
      NSString *fs = [NSString stringWithUTF8String:fsrc[i]];
      dispatch_group_async(earlyGroup, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
          NSError *e = nil;
          id<MTLLibrary> vl = [d newLibraryWithSource:vs options:nil error:&e];
          id<MTLLibrary> fl = vl ? [d newLibraryWithSource:fs options:nil error:&e] : nil;
          if (vl && fl) {
            evfn[i] = [vl newFunctionWithName:@"main0"];
            effn[i] = [fl newFunctionWithName:@"main0"];
          }
        }
      });
    }
  }
}

int retro_mtl_early_finished(void) {
  return earlyGroup && dispatch_group_wait(earlyGroup, DISPATCH_TIME_NOW) == 0;
}

void retro_mtl_early_wait(void) {
  if (earlyGroup) dispatch_group_wait(earlyGroup, DISPATCH_TIME_FOREVER);
}

int retro_mtl_program(int i, const char *vsrc, const char *fsrc, int bytes) {
  if (i < 0 || i >= PrAll) return 0;
  if (earlyGroup) {
    /* (made ahead: taken -- the wait is what is left of it, if anything) */
    dispatch_group_wait(earlyGroup, DISPATCH_TIME_FOREVER);
    if (evfn[i] && effn[i]) {
      vfn[i] = evfn[i];
      ffn[i] = effn[i];
      evfn[i] = nil;
      effn[i] = nil;
      paramBytes[i] = bytes;
      return 1;
    }
  }
  NSError *e = nil;
  id<MTLLibrary> vl = [dev newLibraryWithSource:[NSString stringWithUTF8String:vsrc] options:nil error:&e];
  if (!vl) { snprintf(err, sizeof err, "a vertex shader: %s", e.localizedDescription.UTF8String); return 0; }
  id<MTLLibrary> fl = [dev newLibraryWithSource:[NSString stringWithUTF8String:fsrc] options:nil error:&e];
  if (!fl) { snprintf(err, sizeof err, "a fragment shader: %s", e.localizedDescription.UTF8String); return 0; }
  vfn[i] = [vl newFunctionWithName:@"main0"];
  ffn[i] = [fl newFunctionWithName:@"main0"];
  paramBytes[i] = bytes;
  return vfn[i] && ffn[i];
}

/* (pk: how it blends; screen: into the layer's drawable, BGRA; not "pipe": unistd.h has one) */
static id<MTLRenderPipelineState> pipeFor(int prog, int pk, bool rgba, bool screen) {
  NSNumber *key = @(prog * 256 + pk * 4 + (rgba ? 1 : 0) + (screen ? 2 : 0));
  id<MTLRenderPipelineState> p = pipes[key];
  if (p) return p;
  if (!vfn[prog] || !ffn[prog]) return nil;
  MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
  d.vertexFunction = vfn[prog];
  d.fragmentFunction = ffn[prog];
  MTLVertexDescriptor *vd = [MTLVertexDescriptor vertexDescriptor];
  if (prog == PrMain) {
    vd.attributes[0].format = MTLVertexFormatFloat2;  vd.attributes[0].offset = 0;  vd.attributes[0].bufferIndex = 1;
    vd.attributes[1].format = MTLVertexFormatFloat2;  vd.attributes[1].offset = 8;  vd.attributes[1].bufferIndex = 1;
    vd.attributes[2].format = MTLVertexFormatUChar4Normalized; vd.attributes[2].offset = 16; vd.attributes[2].bufferIndex = 1;
    vd.attributes[3].format = MTLVertexFormatUChar4Normalized; vd.attributes[3].offset = 20; vd.attributes[3].bufferIndex = 1;
    vd.attributes[4].format = MTLVertexFormatFloat4;  vd.attributes[4].offset = 24; vd.attributes[4].bufferIndex = 1;
    vd.layouts[1].stride = sizeof(RetroVtx);
  } else {
    vd.attributes[0].format = MTLVertexFormatFloat2;  vd.attributes[0].offset = 0;  vd.attributes[0].bufferIndex = 1;
    vd.layouts[1].stride = 8;
  }
  d.vertexDescriptor = vd;
  MTLRenderPipelineColorAttachmentDescriptor *c = d.colorAttachments[0];
  c.pixelFormat = screen ? MTLPixelFormatBGRA8Unorm : MTLPixelFormatRGBA8Unorm;
  c.writeMask = rgba ? MTLColorWriteMaskAll : (MTLColorWriteMaskRed | MTLColorWriteMaskGreen | MTLColorWriteMaskBlue);
  c.blendingEnabled = pk != PkCopy;
  switch (pk) {
    case PkOver:
      c.sourceRGBBlendFactor = c.sourceAlphaBlendFactor = MTLBlendFactorSourceAlpha;
      c.destinationRGBBlendFactor = c.destinationAlphaBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
      break;
    case PkOverSee:
      c.sourceRGBBlendFactor = MTLBlendFactorSourceAlpha;
      c.sourceAlphaBlendFactor = MTLBlendFactorOne;
      c.destinationRGBBlendFactor = c.destinationAlphaBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
      break;
    case PkLcd:
      c.sourceRGBBlendFactor = c.sourceAlphaBlendFactor = MTLBlendFactorBlendColor;
      c.destinationRGBBlendFactor = c.destinationAlphaBlendFactor = MTLBlendFactorOneMinusSourceColor;
      break;
    case PkKeepOut:
      c.sourceRGBBlendFactor = c.sourceAlphaBlendFactor = MTLBlendFactorZero;
      c.destinationRGBBlendFactor = c.destinationAlphaBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
      break;
    case PkAdd:
      c.sourceRGBBlendFactor = c.sourceAlphaBlendFactor = MTLBlendFactorOne;
      c.destinationRGBBlendFactor = c.destinationAlphaBlendFactor = MTLBlendFactorOne;
      break;
    default: break;
  }
  if (@available(macOS 11.0, iOS 14.0, *)) {
    if (archive) d.binaryArchives = @[archive];
  }
  NSError *e = nil;
  p = [dev newRenderPipelineStateWithDescriptor:d error:&e];
  if (!p) {
    snprintf(err, sizeof err, "a pipeline: %s", e.localizedDescription.UTF8String);
    return nil;
  }
  if (@available(macOS 11.0, iOS 14.0, *)) {
    if (archive) [(id<MTLBinaryArchive>)archive addRenderPipelineFunctionsWithDescriptor:d error:nil];
  }
  pipes[key] = p;
  return p;
}

static bool archiveAllowed(void) {
  /* (0.99.18: the Simulator's Metal and a virtual machine's -- "Apple Paravirtual device" --
     stop the program in serializeToURL (MTLReportFailure, not an error returned): no archive
     there, the pipelines made as before) */
#if TARGET_OS_SIMULATOR
  return false;
#else
  return [dev.name rangeOfString:@"Paravirtual"].location == NSNotFound;
#endif
}

static void archiveOpen(const char *path) {
  if (@available(macOS 11.0, iOS 14.0, *)) {
    if (!path || !path[0] || !archiveAllowed()) return;
    archiveUrl = [NSURL fileURLWithPath:[NSString stringWithUTF8String:path]];
    MTLBinaryArchiveDescriptor *d = [MTLBinaryArchiveDescriptor new];
    if ([[NSFileManager defaultManager] fileExistsAtPath:archiveUrl.path]) d.url = archiveUrl;
    NSError *e = nil;
    archive = [dev newBinaryArchiveWithDescriptor:d error:&e];
    if (!archive && d.url) {                    /* (another system's, or broken: made again) */
      [[NSFileManager defaultManager] removeItemAtURL:archiveUrl error:nil];
      d.url = nil;
      archive = [dev newBinaryArchiveWithDescriptor:d error:&e];
    }
  }
}

void retro_mtl_archive_save(void) {
  if (@available(macOS 11.0, iOS 14.0, *)) {
    if (archive && archiveUrl) {
      [[NSFileManager defaultManager] createDirectoryAtURL:[archiveUrl URLByDeletingLastPathComponent]
                               withIntermediateDirectories:YES attributes:nil error:nil];
      [(id<MTLBinaryArchive>)archive serializeToURL:archiveUrl error:nil];
    }
  }
}

int retro_mtl_start(void *v, const char *archivePath) {
  @autoreleasepool {
    err[0] = 0;
    if (@available(macOS 10.15, iOS 13.0, *)) {} else {
      snprintf(err, sizeof err, "Metal's textures read in any channel order need macOS 10.15 or iOS 13");
      return 0;
    }
    if (!dev) dev = MTLCreateSystemDefaultDevice();
    if (!dev) { snprintf(err, sizeof err, "no Metal device"); return 0; }
    snprintf(devName, sizeof devName, "%s", dev.name.UTF8String);
    snprintf(version, sizeof version, "2");
    maxTex = 8192;
    if (@available(macOS 10.15, iOS 13.0, *)) {
      if ([dev supportsFamily:MTLGPUFamilyApple3] || [dev supportsFamily:MTLGPUFamilyMac2]) maxTex = 16384;
    }
    if (@available(macOS 13.0, iOS 16.0, *)) {
      if ([dev supportsFamily:MTLGPUFamilyMetal3]) snprintf(version, sizeof version, "3");
    }
    if (!queue) queue = [dev newCommandQueue];
    if (!texs) texs = [NSMutableArray array];
    if (!pipes) pipes = [NSMutableDictionary dictionary];
    if (!inFlight) inFlight = dispatch_semaphore_create(2);
    if (!nearest) {
      MTLSamplerDescriptor *s = [MTLSamplerDescriptor new];
      s.sAddressMode = s.tAddressMode = MTLSamplerAddressModeClampToEdge;
      s.minFilter = s.magFilter = MTLSamplerMinMagFilterNearest;
      nearest = [dev newSamplerStateWithDescriptor:s];
      s.minFilter = s.magFilter = MTLSamplerMinMagFilterLinear;
      linearS = [dev newSamplerStateWithDescriptor:s];
    }
    if (!quadIndex) {
      quadIndex = [dev newBufferWithLength:QUADS * 6 * sizeof(uint16_t) options:MTLResourceStorageModeShared];
      uint16_t *ix = [quadIndex contents];
      for (int q = 0; q < QUADS; q++) {
        uint16_t b = (uint16_t)(q * 4);
        ix[q * 6] = b; ix[q * 6 + 1] = b + 1; ix[q * 6 + 2] = b + 2;
        ix[q * 6 + 3] = b; ix[q * 6 + 4] = b + 2; ix[q * 6 + 5] = b + 3;
      }
    }
    for (int i = 0; i < 2; i++)
      if (!rings[i]) rings[i] = [dev newBufferWithLength:RING options:MTLResourceStorageModeShared];
    if (!quadIndex || !rings[0] || !rings[1] || !nearest) { snprintf(err, sizeof err, "no buffers"); return 0; }
    if (!archive) archiveOpen(archivePath);
    if (v && !layer) {
#if TARGET_OS_IPHONE
      view = (__bridge UIView *)v;
#else
      view = (__bridge NSView *)v;
      [view setWantsLayer:YES];
#endif
      layer = [CAMetalLayer layer];
      layer.device = dev;
      layer.pixelFormat = MTLPixelFormatBGRA8Unorm;
      layer.framebufferOnly = YES;
      layer.opaque = YES;
      layer.frame = view.bounds;
      {
        /* (0.99.28, RETRO_LOW_LATENCY=1: two drawables, not three -- one frame queued for the screen
           at most) */
        const char *ll = getenv("RETRO_LOW_LATENCY");
        if (ll && strcmp(ll, "1") == 0) {
          if (@available(macOS 10.13.2, iOS 11.2, *)) layer.maximumDrawableCount = 2;
          twoDrawables = true;
        }
      }
#if TARGET_OS_IPHONE
      layer.contentsScale = view.contentScaleFactor;
#else
      layer.contentsScale = view.window ? view.window.backingScaleFactor : 1.0;
      layer.autoresizingMask = kCALayerWidthSizable | kCALayerHeightSizable;
#endif
      [view.layer addSublayer:layer];
    }
    /* (a texture for a sampler with nothing to read: 1 x 1) */
    if (!standIn) {
      standIn = newTex(1, 1, KindColor);
      uint32_t zero = 0;
      retro_mtl_update_texture(standIn, KindColor, 0, 0, 1, 1, &zero);
    }
    started = 1;
    return 1;
  }
}

void retro_mtl_stop(void) {
  @autoreleasepool {
    commitCmd(true);
    retro_mtl_archive_save();
    if (layer) { [layer removeFromSuperlayer]; layer = nil; }
    view = nil;
    started = 0;
  }
}

int retro_mtl_begin(int w, int h, int clear) {
  if (!started) return 0;
  @autoreleasepool {
    seeThrough = clear != 0;
    if (layer) {
      layer.opaque = !seeThrough;
      if (layer.drawableSize.width != w || layer.drawableSize.height != h) {
        layer.frame = view.bounds;
        layer.drawableSize = CGSizeMake(w, h);
      }
    }
    RetroTex *o = texOf(own);
    if (!o || o.w != w || o.h != h) {
      if (o) texs[own - 1] = [NSNull null];
      own = newTex(w, h, KindTarget);
      if (!own) { snprintf(err, sizeof err, "no texture for the frame %dx%d", w, h); return 0; }
      ownFresh = true;
    }
    ensureCmd();
    target = own;
    targetFrame = true;
    clipW = clipH = 0;
    return 1;
  }
}

void retro_mtl_target(int t, int frame) {
  int n = t ? t : own;
  if (n != encTarget) endEncoder();
  target = n;
  targetFrame = frame != 0;
}

void retro_mtl_clip(int x, int y, int w, int h) { clipX = x; clipY = y; clipW = w; clipH = h; }

static bool beginEncoder(const float *clearColor) {
  RetroTex *t = texOf(target);
  if (!t) return false;
  if (enc && encTarget == target && !clearColor) return true;
  endEncoder();
  ensureCmd();
  MTLRenderPassDescriptor *d = [MTLRenderPassDescriptor renderPassDescriptor];
  d.colorAttachments[0].texture = t.tex;
  d.colorAttachments[0].storeAction = MTLStoreActionStore;
  if (clearColor || (target == own && ownFresh)) {
    d.colorAttachments[0].loadAction = MTLLoadActionClear;
    d.colorAttachments[0].clearColor = clearColor ? MTLClearColorMake(clearColor[0], clearColor[1], clearColor[2], clearColor[3])
                                                  : MTLClearColorMake(0, 0, 0, 0);
    if (target == own) ownFresh = false;
  } else d.colorAttachments[0].loadAction = MTLLoadActionLoad;
  enc = [cmd renderCommandEncoderWithDescriptor:d];
  encTarget = target;
  return enc != nil;
}

static void setRects(bool full) {
  RetroTex *t = texOf(target);
  [enc setViewport:(MTLViewport){0, 0, (double)t.w, (double)t.h, 0, 1}];
  MTLScissorRect s = {0, 0, (NSUInteger)t.w, (NSUInteger)t.h};
  if (!full && clipW > 0 && clipH > 0) {
    /* (in its rows, from the bottom: as OpenGL keeps them) */
    int x0 = clipX < 0 ? 0 : (clipX > t.w ? t.w : clipX);
    int x1 = clipX + clipW > t.w ? t.w : (clipX + clipW < x0 ? x0 : clipX + clipW);
    int yb = t.h - clipY - clipH;
    int y0 = yb < 0 ? 0 : (yb > t.h ? t.h : yb);
    int y1 = t.h - clipY > t.h ? t.h : (t.h - clipY < y0 ? y0 : t.h - clipY);
    s = (MTLScissorRect){(NSUInteger)x0, (NSUInteger)y0, (NSUInteger)(x1 - x0), (NSUInteger)(y1 - y0)};
  }
  [enc setScissorRect:s];
}

static id<MTLTexture> sampled(int t) {
  RetroTex *x = texOf(t);
  if (!x || t == target) x = texOf(standIn);
  return x.tex;
}

static bool frameRgba(void) { return !targetFrame || seeThrough; }

void retro_mtl_draw(const RetroVtx *v, int n, const RetroBatch *b, int nb, int mask, int color, int blend);

void retro_mtl_clear(uint32_t color, uint8_t alpha) {
  if (!started) return;
  @autoreleasepool {
    float c[4] = {((color >> 16) & 255) / 255.0f, ((color >> 8) & 255) / 255.0f, (color & 255) / 255.0f, alpha / 255.0f};
    RetroTex *t = texOf(target);
    if (!t) return;
    bool whole = clipW <= 0 || clipH <= 0 || (clipX <= 0 && clipY <= 0 && clipX + clipW >= t.w && clipY + clipH >= t.h);
    if (whole && !(enc && encTarget == target)) { beginEncoder(c); return; }
    /* (Metal clears a part by drawing it: its color put in place, its alpha too) */
    int x0 = whole ? 0 : clipX, y0 = whole ? 0 : clipY;
    int x1 = whole ? t.w : clipX + clipW, y1 = whole ? t.h : clipY + clipH;
    uint8_t col[4] = {(uint8_t)((color >> 16) & 255), (uint8_t)((color >> 8) & 255), (uint8_t)(color & 255), alpha};
    RetroVtx q[4];
    memset(q, 0, sizeof q);
    float xs[4] = {(float)x0, (float)x1, (float)x1, (float)x0};
    float ys[4] = {(float)y0, (float)y0, (float)y1, (float)y1};
    for (int i = 0; i < 4; i++) { q[i].x = xs[i]; q[i].y = ys[i]; memcpy(q[i].col, col, 4); }
    RetroBatch bt = {0, 4, 0, false, 0};
    bool keep = targetFrame;
    targetFrame = false;                       /* (all four channels written) */
    retro_mtl_draw(q, 4, &bt, 1, standIn, standIn, BlCopy);
    targetFrame = keep;
  }
}

void retro_mtl_draw(const RetroVtx *v, int n, const RetroBatch *b, int nb, int mask, int color, int blend) {
  calls = 0;
  if (!started || n <= 0) return;
  @autoreleasepool {
    id<MTLBuffer> vb;
    int voff;
    void *p = ringAlloc(n * (int)sizeof(RetroVtx), 16, &vb, &voff);
    if (!p) return;
    memcpy(p, v, (size_t)n * sizeof(RetroVtx));
    if (!beginEncoder(NULL)) return;
    setRects(false);
    RetroTex *t = texOf(target);
    float scale[2] = {2.0f / t.w, 2.0f / t.h};
    [enc setVertexBytes:scale length:sizeof scale atIndex:0];
    [enc setVertexBuffer:vb offset:(NSUInteger)voff atIndex:1];
    [enc setFragmentTexture:sampled(mask) atIndex:0];
    [enc setFragmentTexture:sampled(color) atIndex:1];
    [enc setFragmentSamplerState:nearest atIndex:4];
    [enc setFragmentSamplerState:nearest atIndex:5];
    bool rgba = frameRgba();
    for (int i = 0; i < nb; i++) {
      if (b[i].count <= 0) continue;
      int pk = blend == BlCopy ? PkCopy : blend == BlKeepOut ? PkKeepOut : blend == BlAdd ? PkAdd
             : b[i].lcd ? PkLcd : seeThrough ? PkOverSee : PkOver;
      id<MTLRenderPipelineState> ps = pipeFor(PrMain, pk, rgba, false);
      if (!ps) continue;
      [enc setRenderPipelineState:ps];
      if (pk == PkLcd)
        [enc setBlendColorRed:((b[i].lcd >> 16) & 255) / 255.0f green:((b[i].lcd >> 8) & 255) / 255.0f
                         blue:(b[i].lcd & 255) / 255.0f alpha:1];
      [enc setFragmentTexture:sampled((int)b[i].tex) atIndex:2];
      [enc setFragmentSamplerState:(b[i].linear ? linearS : nearest) atIndex:6];
      int q = b[i].first / 4, qEnd = (b[i].first + b[i].count) / 4;
      while (q < qEnd) {
        int w = q / QUADS;
        int m = (qEnd < (w + 1) * QUADS ? qEnd : (w + 1) * QUADS) - q;
        [enc drawIndexedPrimitives:MTLPrimitiveTypeTriangle indexCount:(NSUInteger)(m * 6) indexType:MTLIndexTypeUInt16
                       indexBuffer:quadIndex indexBufferOffset:(NSUInteger)((q - w * QUADS) * 6 * 2)
                     instanceCount:1 baseVertex:w * QUADS * 4 baseInstance:0];
        calls++;
        q += m;
      }
    }
  }
}

int retro_mtl_copy_out(int x, int y, int w, int h, int dst) {
  RetroTex *s = texOf(target), *d = texOf(dst);
  if (!s || !d || w <= 0 || h <= 0 || dst == target) return 0;
  @autoreleasepool {
    int sx = x < 0 ? 0 : x;
    int sy = s.h - y - h;
    if (sy < 0) sy = 0;
    int cw = w > s.w - sx ? s.w - sx : w;
    int ch = h > s.h - sy ? s.h - sy : h;
    if (cw > d.w) cw = d.w;
    if (ch > d.h) ch = d.h;
    if (cw <= 0 || ch <= 0) return 0;
    ensureCmd();
    endEncoder();
    id<MTLBlitCommandEncoder> b = [cmd blitCommandEncoder];
    [b copyFromTexture:s.tex sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake((NSUInteger)sx, (NSUInteger)sy, 0)
            sourceSize:MTLSizeMake((NSUInteger)cw, (NSUInteger)ch, 1) toTexture:d.tex destinationSlice:0
      destinationLevel:0 destinationOrigin:MTLOriginMake(0, 0, 0)];
    [b endEncoding];
    return 1;
  }
}

int retro_mtl_fx(int prog, int src, int dst, int ax, int ay, int aw, int ah, const float *params, int np, int blend) {
  if (!started || prog < 0 || prog >= PrAll) return 0;
  @autoreleasepool {
    int back = target;
    bool backFrame = targetFrame;
    if (dst) {
      if (!texOf(dst)) return 0;
      retro_mtl_target(dst, 0);
    }
    RetroTex *t = texOf(target);
    int tw = t.w, th = t.h;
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
    id<MTLBuffer> vb;
    int voff;
    void *p = ringAlloc(sizeof q, 16, &vb, &voff);
    int ok = 0;
    int pk = blend == BlCopy ? PkCopy : blend == BlKeepOut ? PkKeepOut : blend == BlAdd ? PkAdd
           : seeThrough ? PkOverSee : PkOver;
    id<MTLRenderPipelineState> ps = pipeFor(prog, pk, prog == PrBlit ? true : frameRgba(), false);
    if (p && ps && beginEncoder(NULL)) {
      memcpy(p, q, sizeof q);
      setRects(dst != 0);
      [enc setRenderPipelineState:ps];
      float block[32];
      memset(block, 0, sizeof block);
      memcpy(block, params, (size_t)(np < 32 ? np : 32) * sizeof(float));
      int bytes = paramBytes[prog] > 0 ? paramBytes[prog] : 4;
      /* (0.99.9: as long as the shader's struct, which Metal rounds up to its alignment -- 20
         bytes asked for 24; the block is zeros past the params) */
      bytes = (bytes + 15) & ~15;
      [enc setFragmentBytes:block length:(NSUInteger)bytes atIndex:0];
      [enc setVertexBuffer:vb offset:(NSUInteger)voff atIndex:1];
      [enc setFragmentTexture:sampled(src) atIndex:0];
      [enc setFragmentSamplerState:nearest atIndex:4];
      [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:6];
      ok = 1;
    }
    if (dst) {
      endEncoder();
      target = back;
      targetFrame = backFrame;
    }
    return ok;
  }
}

void retro_mtl_read_back(int x, int y, int w, int h, uint32_t *out) {
  RetroTex *t = texOf(target);
  if (!t || w <= 0 || h <= 0 || !out) return;
  @autoreleasepool {
    ensureCmd();
    endEncoder();
    id<MTLBuffer> buf = [dev newBufferWithLength:(NSUInteger)(w * h * 4) options:MTLResourceStorageModeShared];
    id<MTLBlitCommandEncoder> b = [cmd blitCommandEncoder];
    [b copyFromTexture:t.tex sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake((NSUInteger)x, (NSUInteger)(t.h - y - h), 0)
            sourceSize:MTLSizeMake((NSUInteger)w, (NSUInteger)h, 1) toBuffer:buf destinationOffset:0
    destinationBytesPerRow:(NSUInteger)(w * 4) destinationBytesPerImage:(NSUInteger)(w * h * 4)];
    [b endEncoding];
    commitCmd(true);
    const uint8_t *p = [buf contents];
    for (int j = 0; j < h; j++) {
      const uint8_t *row = p + (size_t)(h - 1 - j) * (size_t)w * 4;     /* (its rows from the bottom: the top one first) */
      for (int i = 0; i < w; i++)
        out[j * w + i] = ((uint32_t)row[i * 4 + 3] << 24) | ((uint32_t)row[i * 4] << 16) |
                         ((uint32_t)row[i * 4 + 1] << 8) | (uint32_t)row[i * 4 + 2];
    }
  }
}

int retro_mtl_present(void) {
  if (!started) return 0;
  @autoreleasepool {
    ensureCmd();
    endEncoder();
    if (layer) {
#if !TARGET_OS_IPHONE
      /* (0.99.48: three while the window is being resized -- the window server holds one of them then,
         and with two nextDrawable waited up to its second for it) */
      if (twoDrawables) {
        if (@available(macOS 10.13.2, *)) {
          NSUInteger n = view.inLiveResize ? 3 : 2;
          if (layer.maximumDrawableCount != n) layer.maximumDrawableCount = n;
        }
      }
#endif
      id<CAMetalDrawable> d = [layer nextDrawable];
      if (d) {
        /* (the frame onto the drawable the right way up: the blit pass, its rows turned) */
        MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
        rp.colorAttachments[0].texture = d.texture;
        rp.colorAttachments[0].loadAction = MTLLoadActionDontCare;
        rp.colorAttachments[0].storeAction = MTLStoreActionStore;
        id<MTLRenderPipelineState> ps = pipeFor(PrBlit, PkCopy, true, true);
        id<MTLRenderCommandEncoder> e = [cmd renderCommandEncoderWithDescriptor:rp];
        if (ps && e) {
          float q[12] = {0, 0, 1, 0, 1, 1, 0, 0, 1, 1, 0, 1};
          float k[2] = {seeThrough ? 1.0f : 0.0f, 1.0f};
          [e setRenderPipelineState:ps];
          [e setVertexBytes:q length:sizeof q atIndex:1];
          [e setFragmentBytes:k length:sizeof k atIndex:0];
          [e setFragmentTexture:texOf(own).tex atIndex:0];
          [e setFragmentSamplerState:nearest atIndex:4];
          [e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:6];
        }
        [e endEncoding];
        /* (0.99.30: its number; told when it was on the glass -- 0 not shown, a newer one in place.
           0.99.31: asked of the drawable as it runs -- iOS's SDK in Xcode 26 does not declare
           addPresentedHandler: and presentedTime to code built for it, which then did not build) */
        SEL addSel = NSSelectorFromString(@"addPresentedHandler:");
        if ([(id)d respondsToSelector:addSel]) {
          int64_t no = ++glassGivenNo;
          void (^told)(id) = ^(id shown) {
            double t = ((double (*)(id, SEL))objc_msgSend)(shown, NSSelectorFromString(@"presentedTime"));
            os_unfair_lock_lock(&glassLock);
            glassSeen[no % 64].no = no;
            glassSeen[no % 64].t = t;
            os_unfair_lock_unlock(&glassLock);
          };
          ((void (*)(id, SEL, void (^)(id)))objc_msgSend)((id)d, addSel, told);
        }
        [cmd presentDrawable:d];
      }
    }
    commitCmd(false);
    return 1;
  }
}

/* (0.99.30: `gpuPresentId` and `gpuGlassNs` -- retroui/metal) */
long long retro_mtl_present_id(void) { return started && layer ? glassGivenNo : 0; }

double retro_mtl_glass(long long no) {
  /* (when frame `no` was on the glass, s on CACurrentMediaTime's clock: 0 not yet, -1 never) */
  double r;
  if (no <= 0) return -1;
  os_unfair_lock_lock(&glassLock);
  if (glassSeen[no % 64].no == no) r = glassSeen[no % 64].t > 0 ? glassSeen[no % 64].t : -1;
  else r = glassGivenNo - no > 48 ? -1 : 0;
  os_unfair_lock_unlock(&glassLock);
  return r;
}

double retro_mtl_media_now(void) { return CACurrentMediaTime(); }

int retro_mtl_ready(void) {
  if (!started) return 0;
#if TARGET_OS_IPHONE
  return view && view.window && [UIApplication sharedApplication].applicationState != UIApplicationStateBackground;
#else
  return view == nil || view.window != nil;
#endif
}

void retro_mtl_warm(void) {
  /* (the pipelines a frame is drawn with made as the device starts: none in the first frames) */
  @autoreleasepool {
    int kinds[4] = {PkOver, PkOverSee, PkLcd, PkCopy};
    for (int i = 0; i < 4; i++) {
      pipeFor(PrMain, kinds[i], false, false);
      pipeFor(PrMain, kinds[i], true, false);
    }
    pipeFor(PrBlit, PkCopy, true, true);
    retro_mtl_archive_save();
  }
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
  {PrMaterial, PkCopy, 1}, {PrMaterial, PkOver, 0}, {PrMaterial, PkOver, 1}};

int retro_mtl_warm_step(int i) {
  if (!started) return -1;
  int n = (int)(sizeof warmList / sizeof warmList[0]);
  @autoreleasepool {
    for (; i >= 0 && i < n; i++) {
      NSNumber *key = @(warmList[i].prog * 256 + warmList[i].pk * 4 + (warmList[i].rgba ? 1 : 0));
      if (pipes[key]) continue;
      pipeFor(warmList[i].prog, warmList[i].pk, warmList[i].rgba != 0, false);
      return i + 1;
    }
  }
  return -1;
}

int retro_mtl_can_pass(int prog) {
  @autoreleasepool { return pipeFor(prog, PkCopy, true, false) != nil; }
}
