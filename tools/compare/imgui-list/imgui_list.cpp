// Dear ImGui (0.99.25): a table of 100,000 rows in three columns (ImGuiListClipper: only the rows
// in view made), scrolled as bench.nim's "list" scene, measured as bench/native/common.h measures
// the systems' own toolkits. Immediate mode, as the kit is;
// drawn by OpenGL (ImGui has no drawing of its own on the processor: Mesa's on a machine without a
// graphics card), in a window of X11's with an EGL context, no input -- the scroll is the
// program's. Frames 16 ms apart, as bench.nim asks for them (no vsync on Xvfb).
// tools/benchnative.py fetches Dear ImGui (the tag it names) into build/bench/native/imgui-src:
// c++ -std=c++17 -O2 imgui_list.cpp $I/imgui*.cpp $I/backends/imgui_impl_opengl3.cpp -I$I
//     -I$I/backends -I../../../bench/native -lX11 -lEGL -lGL -ldl -o imgui
// Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
#include <X11/Xlib.h>
#include <EGL/egl.h>
#include <GL/gl.h>
#include <unistd.h>
#include <cstring>
#include "imgui.h"
#include "imgui_impl_opengl3.h"
#include "common.h"

int main() {
  static Bench bench;
  benchStart(&bench, "Dear ImGui");
  Display *dpy = XOpenDisplay(nullptr);
  if (!dpy) return 1;
  Window win = XCreateSimpleWindow(dpy, DefaultRootWindow(dpy), 0, 0, 800, 600, 0, 0, 0);
  XStoreName(dpy, win, "Dear ImGui");
  XMapWindow(dpy, win);
  XFlush(dpy);
  EGLDisplay ed = eglGetDisplay((EGLNativeDisplayType)dpy);
  eglInitialize(ed, nullptr, nullptr);
  eglBindAPI(EGL_OPENGL_API);
  const EGLint attrs[] = {EGL_SURFACE_TYPE, EGL_WINDOW_BIT, EGL_RED_SIZE, 8, EGL_GREEN_SIZE, 8,
                          EGL_BLUE_SIZE, 8, EGL_RENDERABLE_TYPE, EGL_OPENGL_BIT, EGL_NONE};
  EGLConfig cfg;
  EGLint n = 0;
  eglChooseConfig(ed, attrs, &cfg, 1, &n);
  const EGLint ctxAttrs[] = {EGL_CONTEXT_MAJOR_VERSION, 3, EGL_CONTEXT_MINOR_VERSION, 3, EGL_NONE};
  EGLContext ctx = eglCreateContext(ed, cfg, EGL_NO_CONTEXT, ctxAttrs);
  EGLSurface surf = eglCreateWindowSurface(ed, cfg, (EGLNativeWindowType)win, nullptr);
  eglMakeCurrent(ed, surf, surf, ctx);
  eglSwapInterval(ed, 0);
  IMGUI_CHECKVERSION();
  ImGui::CreateContext();
  ImGuiIO &io = ImGui::GetIO();
  io.IniFilename = nullptr;
  io.DisplaySize = ImVec2(800, 600);
  ImGui_ImplOpenGL3_Init("#version 330");
  float scroll = 0;
  char buf[96];
  for (;;) {
    double t = nowMs();
    while (XPending(dpy)) { XEvent e; XNextEvent(dpy, &e); }
    io.DeltaTime = 1.0f / 60;
    ImGui_ImplOpenGL3_NewFrame();
    ImGui::NewFrame();
    ImGui::SetNextWindowPos(ImVec2(0, 0));
    ImGui::SetNextWindowSize(io.DisplaySize);
    ImGui::Begin("list", nullptr, ImGuiWindowFlags_NoDecoration);
    if (ImGui::BeginTable("rows", 3, ImGuiTableFlags_ScrollY | ImGuiTableFlags_RowBg)) {
      if (benchScrolling(&bench)) {
        scroll += STEP;
        ImGui::SetScrollY(scroll);
      }
      ImGui::TableSetupScrollFreeze(0, 1);
      ImGui::TableSetupColumn("Time");
      ImGui::TableSetupColumn("Level");
      ImGui::TableSetupColumn("Message", ImGuiTableColumnFlags_WidthStretch);
      ImGui::TableHeadersRow();
      ImGuiListClipper clip;
      clip.Begin(ROWS);
      while (clip.Step())
        for (int r = clip.DisplayStart; r < clip.DisplayEnd; r++) {
          rowText(buf, sizeof buf, r);
          char *a = buf, *b = strchr(a, '\t'), *c = strchr(b + 1, '\t');
          *b = 0;
          *c = 0;
          ImGui::TableNextRow();
          ImGui::TableNextColumn(); ImGui::TextUnformatted(a);
          ImGui::TableNextColumn(); ImGui::TextUnformatted(b + 1);
          ImGui::TableNextColumn(); ImGui::TextUnformatted(c + 1);
        }
      ImGui::EndTable();
    }
    ImGui::End();
    ImGui::Render();
    glViewport(0, 0, 800, 600);
    glClearColor(0.1f, 0.1f, 0.1f, 1);
    glClear(GL_COLOR_BUFFER_BIT);
    ImGui_ImplOpenGL3_RenderDrawData(ImGui::GetDrawData());
    eglSwapBuffers(ed, surf);
    if (benchFrame(&bench)) break;
    double left = 16 - (nowMs() - t);
    if (left > 0) usleep((useconds_t)(left * 1000));
  }
  ImGui_ImplOpenGL3_Shutdown();
  ImGui::DestroyContext();
  return 0;
}
