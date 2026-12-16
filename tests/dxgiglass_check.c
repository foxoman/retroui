/* dxgiglass_check.c -- (0.99.30) dxgiglass.h's reading of DXGI's frame statistics, against a
   swapchain of the test's own: no Windows needed. Its frames given (`dg_present`), what DXGI says
   it showed (`dg_shown`), and when frame `id` was on the glass as the backends tell it.
   For tests/test_v09930.nim.

   Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net */

#include <string.h>

typedef unsigned int UINT;
typedef long HRESULT;
typedef union { long long QuadPart; } LARGE_INTEGER;
typedef struct {
  UINT PresentCount, PresentRefreshCount, SyncRefreshCount;
  LARGE_INTEGER SyncQPCTime, SyncGPUTime;
} DXGI_FRAME_STATISTICS;
typedef struct { UINT presents; int hasStats; DXGI_FRAME_STATISTICS st; } IDXGISwapChain;
#define SUCCEEDED(h) ((h) >= 0)
#define FAILED(h) ((h) < 0)

static long long fakeFreq = 10000000;
static int QueryPerformanceFrequency(LARGE_INTEGER *f) { f->QuadPart = fakeFreq; return 1; }
static HRESULT IDXGISwapChain_GetLastPresentCount(IDXGISwapChain *s, UINT *n) { *n = s->presents; return 0; }
static HRESULT IDXGISwapChain_GetFrameStatistics(IDXGISwapChain *s, DXGI_FRAME_STATISTICS *st) {
  if (!s->hasStats) return -1;          /* (an older swapchain in a window: no statistics) */
  *st = s->st;
  return 0;
}

#include "../src/retroui/dxgiglass.h"

static IDXGISwapChain sw;

void dg_reset(void) { memset(&sw, 0, sizeof sw); glassReset(); glassNsPerTick = 0; }
void dg_freq(long long f) { fakeFreq = f; glassNsPerTick = 0; }
void dg_present(void) { sw.presents++; glassGiven(&sw); }
void dg_shown(unsigned n, long long qpc) { sw.hasStats = 1; sw.st.PresentCount = n; sw.st.SyncQPCTime.QuadPart = qpc; }
long long dg_glass(long long id) { return glassNsOf(&sw, id); }
long long dg_given(void) { return glassGivenNo; }
