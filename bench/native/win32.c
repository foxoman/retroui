/* Win32: a ListView control (a virtual one: each row's text asked when it is drawn) of 100,000
 * rows in three columns, scrolled as bench.nim's "list" scene (common.h).
 * x86_64-w64-mingw32-gcc win32.c -O2 -mwindows -lcomctl32 -lpsapi -o win32.exe  (or cl) */
#include <windows.h>
#include <commctrl.h>
#include <string.h>
#include "common.h"

static Bench bench;
static HWND list;
static char texts[3][64];

static LRESULT CALLBACK wndProc(HWND w, UINT m, WPARAM wp, LPARAM lp) {
  switch (m) {
  case WM_SIZE:
    MoveWindow(list, 0, 0, LOWORD(lp), HIWORD(lp), TRUE);
    return 0;
  case WM_NOTIFY: {
    NMLVDISPINFOA *d = (NMLVDISPINFOA *)lp;
    if (d->hdr.code == LVN_GETDISPINFOA && (d->item.mask & LVIF_TEXT)) {
      char buf[96];
      rowText(buf, sizeof buf, d->item.iItem);
      char *part = buf;
      for (int c = 0; c < d->item.iSubItem; c++) part = strchr(part, '\t') + 1;
      char *end = strchr(part, '\t');
      int n = end ? (int)(end - part) : (int)strlen(part);
      if (n > 63) n = 63;
      memcpy(texts[d->item.iSubItem], part, n);
      texts[d->item.iSubItem][n] = 0;
      d->item.pszText = texts[d->item.iSubItem];
    }
    return 0;
  }
  case WM_DESTROY:
    PostQuitMessage(0);
    return 0;
  }
  return DefWindowProcA(w, m, wp, lp);
}

int WINAPI WinMain(HINSTANCE inst, HINSTANCE prev, LPSTR cmd, int show) {
  (void)prev; (void)cmd;
  benchStart(&bench, "Win32");
  InitCommonControls();
  WNDCLASSA wc = {0};
  wc.lpfnWndProc = wndProc;
  wc.hInstance = inst;
  wc.lpszClassName = "RetroBenchWin32";
  wc.hCursor = LoadCursor(NULL, IDC_ARROW);
  RegisterClassA(&wc);
  HWND win = CreateWindowA("RetroBenchWin32", "Win32 list", WS_OVERLAPPEDWINDOW, CW_USEDEFAULT,
                           CW_USEDEFAULT, 800, 600, NULL, NULL, inst, NULL);
  list = CreateWindowA(WC_LISTVIEWA, "", WS_CHILD | WS_VISIBLE | LVS_REPORT | LVS_OWNERDATA, 0, 0,
                       800, 600, win, NULL, inst, NULL);
  const char *names[] = {"Time", "Level", "Message"};
  int widths[] = {90, 60, 600};
  for (int c = 0; c < 3; c++) {
    LVCOLUMNA col = {0};
    col.mask = LVCF_TEXT | LVCF_WIDTH;
    col.pszText = (char *)names[c];
    col.cx = widths[c];
    SendMessageA(list, LVM_INSERTCOLUMNA, c, (LPARAM)&col);
  }
  SendMessageA(list, LVM_SETITEMCOUNT, ROWS, 0);
  ShowWindow(win, show);
  UpdateWindow(win);
  /* (a frame each time the display has one: DwmFlush waits for it, then the list scrolls and
     is painted) */
  HMODULE dwm = LoadLibraryA("dwmapi.dll");
  HRESULT (WINAPI *flush)(void) = dwm ? (HRESULT (WINAPI *)(void))GetProcAddress(dwm, "DwmFlush") : NULL;
  MSG msg;
  for (;;) {
    while (PeekMessageA(&msg, NULL, 0, 0, PM_REMOVE)) {
      if (msg.message == WM_QUIT) return 0;
      TranslateMessage(&msg);
      DispatchMessageA(&msg);
    }
    if (benchScrolling(&bench)) SendMessageA(list, LVM_SCROLL, 0, STEP);
    UpdateWindow(list);
    if (benchFrame(&bench)) return 0;
    if (!flush || FAILED(flush())) Sleep(16);
  }
}
