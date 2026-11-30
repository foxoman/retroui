/* A small .8bf filter plug-in, the kit's own, to try retroui/pshost with: it inverts the
   picture, adding its one setting (kept between runs) to each channel, in two bands -- the
   host asked for the second as the first is done. Built with MinGW by tests/pshost/run.sh. */
#include <stdint.h>
#include <string.h>

#pragma pack(push, 4)
typedef struct { int16_t v, h; } Point16;
typedef struct { int16_t top, left, bottom, right; } Rect16;
typedef struct { uint16_t r, g, b; } RGBColor;
typedef void *Handle;
#pragma pack(pop)

/* (the tables of procs are not packed: a pointer after the two 2-byte numbers goes 8 bytes in) */
typedef struct {
  int16_t handleProcsVersion, numHandleProcs;
  Handle (*newProc)(int32_t);
  void (*disposeProc)(Handle);
  int32_t (*getSizeProc)(Handle);
  int16_t (*setSizeProc)(Handle, int32_t);
  void *(*lockProc)(Handle, uint8_t);
  void (*unlockProc)(Handle);
  void (*recoverSpaceProc)(int32_t);
  void (*disposeRegularHandleProc)(Handle);
} HandleProcs;

#pragma pack(push, 4)
typedef struct {
  int32_t serial; void *abortProc; void *progressProc; Handle parameters; Point16 imageSize; int16_t planes;
  Rect16 filterRect; RGBColor background, foreground; int32_t maxSpace, bufferSpace; Rect16 inRect;
  int16_t inLoPlane, inHiPlane; Rect16 outRect; int16_t outLoPlane, outHiPlane; void *inData; int32_t inRowBytes;
  void *outData; int32_t outRowBytes; uint8_t isFloating, haveMask, autoMask; Rect16 maskRect; void *maskData;
  int32_t maskRowBytes; uint8_t backColor[4], foreColor[4]; uint32_t hostSig; void *hostProc; int16_t imageMode;
  int32_t imageHRes, imageVRes; Point16 floatCoord, wholeSize; int32_t monitor[10]; void *platformData;
  void *bufferProcs; void *resourceProcs; void *processEvent; void *displayPixels; HandleProcs *handleProcs;
  uint8_t supportsDummyChannels, supportsAlternateLayouts; int16_t wantLayout, filterCase, dummyPlaneValue;
  void *premiereHook; int16_t (*advanceState)(void); uint8_t supportsAbsolute, wantsAbsolute;
  void *getPropertyObsolete; uint8_t cannotUndo, supportsPadding; int16_t inputPadding, outputPadding, maskPadding;
  char samplingSupport, reservedByte; int32_t inputRate, maskRate; void *colorServices;
  int16_t planesInfo[19]; int32_t inColumnBytes, inPlaneBytes, outColumnBytes, outPlaneBytes;
  void *imageServicesProcs; void *propertyProcs; int16_t tiles[16]; void *descriptorParameters;
  void *errorString; void *channelPortProcs; void *documentInfo; void *sSPBasic; void *plugInRef; int32_t depth;
  Handle iCCprofileData; int32_t iCCprofileSize, canUseICCProfiles; char reserved[54];
} FilterRecord;
#pragma pack(pop)

__declspec(dllexport) void PluginMain(int16_t selector, FilterRecord *fr, intptr_t *data, int16_t *result) {
  *result = 0;
  switch (selector) {
  case 1: /* Parameters: its setting, 10, kept in its handle */
    if (fr->parameters == NULL) fr->parameters = fr->handleProcs->newProc(4);
    { int32_t *p = (int32_t *)fr->handleProcs->lockProc(fr->parameters, 0); *p = 10; fr->handleProcs->unlockProc(fr->parameters); }
    break;
  case 2: fr->bufferSpace = 0; break;
  case 3: { /* Start: the top half */
    int16_t h = fr->filterRect.bottom, w = fr->filterRect.right;
    Rect16 r = {0, 0, (int16_t)(h / 2), w};
    fr->inRect = r; fr->outRect = r; fr->inLoPlane = fr->outLoPlane = 0; fr->inHiPlane = fr->outHiPlane = 2;
    *data = 1;
    break; }
  case 4: { /* Continue: the band asked for, then the next */
    int32_t add = 0;
    if (fr->parameters) { int32_t *p = (int32_t *)fr->handleProcs->lockProc(fr->parameters, 0); add = *p; }
    int h = fr->outRect.bottom - fr->outRect.top, w = fr->outRect.right - fr->outRect.left;
    for (int y = 0; y < h; y++)
      for (int x = 0; x < w * 3; x++) {
        int v = 255 - ((uint8_t *)fr->inData)[y * fr->inRowBytes + x] + add;
        ((uint8_t *)fr->outData)[y * fr->outRowBytes + x] = (uint8_t)(v > 255 ? 255 : v);
      }
    if (*data == 1) {
      Rect16 r = {(int16_t)(fr->filterRect.bottom / 2), 0, fr->filterRect.bottom, fr->filterRect.right};
      fr->inRect = r; fr->outRect = r; *data = 2;
    } else {
      Rect16 z = {0, 0, 0, 0};
      fr->inRect = z; fr->outRect = z;
    }
    break; }
  case 5: break;
  }
}
