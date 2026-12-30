## The Android libraries `retroapk`'s own files link since 0.99.58 -- EGL, OpenGL ES 2 and 3, OpenSL ES, AAudio, zlib, a
## bitmap's pixels, Vulkan's loader, the codecs, hardware buffers --, each called once: what an app with a C library of its own
## wants of them. `tests/test_apkclang.nim` builds it without the NDK; in the emulator its line says which answered:
##
##   retroapk tests/android/libscheck.nim --toolchain:clang --min-sdk:26 --abi:x86_64 --id:org.retro.libscheck -o:build/libscheck.apk
##   sh tests/android/libscheck.sh        LIBS PASS, or LIBS FAIL and the ones that did not
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import retroui

{.passL: "-lEGL -lGLESv2 -lGLESv3 -lOpenSLES -lz -ljnigraphics -lvulkan -lmediandk -laaudio -lnativewindow".}

{.emit: """
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <GLES2/gl2.h>
#include <GLES2/gl2ext.h>
#include <GLES3/gl3.h>
#include <GLES3/gl31.h>
#include <GLES3/gl32.h>
#include <SLES/OpenSLES.h>
#include <SLES/OpenSLES_Android.h>
#include <SLES/OpenSLES_AndroidConfiguration.h>
#include <zlib.h>
#include <android/bitmap.h>
#include <vulkan/vulkan.h>
#include <media/NdkMediaCodec.h>
#include <media/NdkMediaExtractor.h>
#include <media/NdkImageReader.h>
#include <aaudio/AAudio.h>
#include <android/hardware_buffer.h>
int libsTry(void) {
  int good = 0;
  EGLDisplay d = eglGetDisplay(EGL_DEFAULT_DISPLAY);
  if (d != EGL_NO_DISPLAY) good |= 1;
  SLObjectItf o = 0;
  if (slCreateEngine(&o, 0, 0, 0, 0, 0) == SL_RESULT_SUCCESS && (*o)->Realize(o, SL_BOOLEAN_FALSE) == SL_RESULT_SUCCESS) {
    SLEngineItf e;
    if ((*o)->GetInterface(o, SL_IID_ENGINE, &e) == SL_RESULT_SUCCESS) good |= 2;
    (*o)->Destroy(o);
  }
  unsigned char in[64] = "the same words the same words the same words", out[200], back[64];
  uLongf m = sizeof(out), k = sizeof(back);
  if (compress(out, &m, in, 64) == Z_OK && uncompress(back, &k, out, m) == Z_OK && k == 64) good |= 4;
  AAudioStreamBuilder *b = 0;
  if (AAudio_createStreamBuilder(&b) == AAUDIO_OK) { good |= 8; AAudioStreamBuilder_delete(b); }
  uint32_t c = 0;
  if (vkEnumerateInstanceExtensionProperties(0, &c, 0) == VK_SUCCESS) good |= 16;
  AMediaCodec *mc = AMediaCodec_createDecoderByType("video/avc");
  if (mc) { good |= 32; AMediaCodec_delete(mc); }
  AHardwareBuffer_Desc hd = { 64, 64, 1, AHARDWAREBUFFER_FORMAT_R8G8B8A8_UNORM, AHARDWAREBUFFER_USAGE_CPU_READ_OFTEN, 0, 0, 0 };
  AHardwareBuffer *hb = 0;
  if (AHardwareBuffer_allocate(&hd, &hb) == 0) { good |= 64; AHardwareBuffer_release(hb); }
  AndroidBitmapInfo bi; (void)bi; (void)glGetString; (void)glDrawArraysInstanced; (void)glDispatchCompute; (void)AndroidBitmap_getInfo;
  return good;
}
""".}
proc libsTry(): cint {.importc, nodecl.}

const names = ["EGL", "OpenSL ES", "zlib", "AAudio", "Vulkan", "a codec", "a hardware buffer"]
let good = libsTry()
var silent = ""
for i, name in names:
  if (good shr i and 1) == 0: silent.add " " & name & ";"
echo if silent.len == 0: "LIBS PASS" else: "LIBS FAIL" & silent

app "Libscheck", 300, 200:
  label if silent.len == 0: "All answered" else: "Silent:" & silent
