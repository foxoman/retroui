/* dxgiglass.h -- (0.99.30) when each frame was on the glass, as DXGI says: the swapchain's
   frame statistics (the present count shown at the last refresh, and that refresh's time), read
   against each frame's own count after Present. Included by d3d11backend.c and d3d12backend.c;
   `gpuPresentId` and `gpuGlassNs` in retroui/d3d11 and retroui/d3d12 -- the frame report's
   "input to the glass". A swapchain of the older model, in a window, has no statistics: nothing
   is told, as before.

   Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net */

#ifndef RETRO_DXGI_GLASS_H
#define RETRO_DXGI_GLASS_H

typedef struct { UINT id; long long ns; } GlassSeen;
static GlassSeen glassSeen[64];
static UINT glassNewest;            /* (the newest frame DXGI said it showed) */
static UINT glassGivenNo;           /* (the last frame given's present count) */
static unsigned long long glassNsPerTick;

static void glassReset(void) {
  memset(glassSeen, 0, sizeof glassSeen);
  glassNewest = 0;
  glassGivenNo = 0;
}

static void glassGiven(IDXGISwapChain *s) {
  UINT n = 0;
  if (s && SUCCEEDED(IDXGISwapChain_GetLastPresentCount(s, &n))) glassGivenNo = n;
}

static void glassRead(IDXGISwapChain *s) {
  DXGI_FRAME_STATISTICS st;
  if (!s || FAILED(IDXGISwapChain_GetFrameStatistics(s, &st))) return;
  if (st.PresentCount == 0 || st.PresentCount == glassNewest || st.SyncQPCTime.QuadPart <= 0) return;
  if (glassNsPerTick == 0) {
    /* (Nim's MonoTime on Windows: the counter times 10^9 div its frequency, whole numbers) */
    LARGE_INTEGER f;
    QueryPerformanceFrequency(&f);
    glassNsPerTick = f.QuadPart > 0 ? 1000000000ULL / (unsigned long long)f.QuadPart : 1;
  }
  glassNewest = st.PresentCount;
  glassSeen[st.PresentCount % 64].id = st.PresentCount;
  glassSeen[st.PresentCount % 64].ns = (long long)((unsigned long long)st.SyncQPCTime.QuadPart * glassNsPerTick);
}

static long long glassNsOf(IDXGISwapChain *s, long long id) {
  /* (when frame `id` was on the glass: ns, -2 not yet, -1 never known -- shown between two reads,
     or not shown) */
  if (id <= 0 || !s) return -1;
  glassRead(s);
  if (glassSeen[id % 64].id == (UINT)id) return glassSeen[id % 64].ns;
  if (glassNewest >= (UINT)id || (long long)glassGivenNo - id > 48) return -1;
  return -2;
}

#endif
