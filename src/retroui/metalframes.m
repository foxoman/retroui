/* Frames shown through Metal on macOS (0.99.1, used by retroui/gpuframes): the frame the CPU
 * drew kept in a texture on the GPU -- its changed rows only written --, copied into the
 * window's CAMetalLayer drawable by the GPU and shown in step with the display. The layer lies
 * over the window's view; a frame the driver shows (the system's own text in it) hides it.
 *
 * Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net */

#import <Cocoa/Cocoa.h>
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>
#include <stdlib.h>
#include <string.h>

static id<MTLDevice> mDevice;
static id<MTLCommandQueue> mQueue;
static id<MTLTexture> mTexture;
static CAMetalLayer *mLayer;
static __weak NSView *mView;
static int mW, mH, mShown;
static BOOL mTwo;                /* (RETRO_LOW_LATENCY: two drawables) */
static char mError[160];

const char *retro_metal_error(void) { return mError; }
int retro_metal_shown(void) { return mShown; }

int retro_metal_frames(void *view) {
  @autoreleasepool {
    NSView *v = (__bridge NSView *)view;
    mView = v;
    mDevice = MTLCreateSystemDefaultDevice();
    if (!mDevice) { snprintf(mError, sizeof mError, "no Metal device"); return 0; }
    mQueue = [mDevice newCommandQueue];
    mLayer = [CAMetalLayer layer];
    mLayer.device = mDevice;
    mLayer.pixelFormat = MTLPixelFormatBGRA8Unorm;
    mLayer.framebufferOnly = NO;              /* (copied into: not only drawn on) */
    mLayer.opaque = YES;
    {
      /* (0.99.28, RETRO_LOW_LATENCY=1: two drawables -- one frame queued at most) */
      const char *ll = getenv("RETRO_LOW_LATENCY");
      if (ll && strcmp(ll, "1") == 0) {
        if (@available(macOS 10.13.2, *)) mLayer.maximumDrawableCount = 2;
        mTwo = YES;
      }
    }
    mLayer.frame = v.bounds;
    mLayer.contentsScale = v.window ? v.window.backingScaleFactor : 1.0;
    mLayer.autoresizingMask = kCALayerWidthSizable | kCALayerHeightSizable;
    mLayer.hidden = YES;
    [v setWantsLayer:YES];
    [v.layer addSublayer:mLayer];
    mW = mH = 0;
    mError[0] = 0;
    return 1;
  }
}

int retro_metal_present(const uint32_t *px, int w, int h, const int *rows, int nrows, int whole) {
  if (!mLayer) return 0;
  @autoreleasepool {
    if (!px) { mLayer.hidden = YES; return 0; }   /* (the driver shows this frame) */
    if (w != mW || h != mH) {
      MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm
                                                                                   width:w height:h mipmapped:NO];
      d.usage = MTLTextureUsageShaderRead;
      d.storageMode = MTLStorageModeManaged;
      mTexture = [mDevice newTextureWithDescriptor:d];
      if (!mTexture) { snprintf(mError, sizeof mError, "no texture %dx%d", w, h); return 0; }
      mLayer.drawableSize = CGSizeMake(w, h);
      mW = w; mH = h;
      whole = 1;
    }
    if (whole) [mTexture replaceRegion:MTLRegionMake2D(0, 0, w, h) mipmapLevel:0 withBytes:px bytesPerRow:w * 4];
    else
      for (int i = 0; i < nrows; i++) {
        int a = rows[2 * i] < 0 ? 0 : rows[2 * i] > h ? h : rows[2 * i];
        int b = rows[2 * i + 1] < a ? a : rows[2 * i + 1] > h ? h : rows[2 * i + 1];
        if (b > a)
          [mTexture replaceRegion:MTLRegionMake2D(0, a, w, b - a) mipmapLevel:0
                        withBytes:px + (size_t)a * w bytesPerRow:w * 4];
      }
    /* (0.99.48: three while the window is being resized: metalbackend.m) */
    if (mTwo) {
      if (@available(macOS 10.13.2, *)) {
        NSUInteger n = mView.inLiveResize ? 3 : 2;
        if (mLayer.maximumDrawableCount != n) mLayer.maximumDrawableCount = n;
      }
    }
    id<CAMetalDrawable> drawable = [mLayer nextDrawable];
    if (!drawable) { snprintf(mError, sizeof mError, "no drawable"); return 0; }
    id<MTLCommandBuffer> cb = [mQueue commandBuffer];
    id<MTLBlitCommandEncoder> blit = [cb blitCommandEncoder];
    [blit copyFromTexture:mTexture sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0)
               sourceSize:MTLSizeMake(w, h, 1) toTexture:drawable.texture destinationSlice:0
         destinationLevel:0 destinationOrigin:MTLOriginMake(0, 0, 0)];
    [blit endEncoding];
    [cb presentDrawable:drawable];
    [cb commit];
    /* (the texture written again by the next frame: after the GPU has read it) */
    [cb waitUntilCompleted];
    mLayer.hidden = NO;
    mShown++;
    return 1;
  }
}

void retro_metal_frames_off(void) {
  @autoreleasepool {
    [mLayer removeFromSuperlayer];
    mLayer = nil;
    mTexture = nil;
    mQueue = nil;
    mDevice = nil;
  }
}
