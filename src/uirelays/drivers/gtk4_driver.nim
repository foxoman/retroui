# GTK 4 backend: thin C bindings. Sets hooks from core/input and core/screen.
#
# Build (from repo root, with nim.cfg):
#   nim c -d:gtk4 app/nimedit.nim
# Requires dev packages: gtk4, pangocairo, pangoft2, fontconfig (pkg-config names).
# Uses gtk_event_controller_key_set_im_context (GTK 4.2+). GtkDrawingArea "resize" needs GTK 4.6+.
# If pkg-config is missing, set compile-time flags manually, e.g.:
#   nim c -d:gtk4 --passC:"$(pkg-config --cflags gtk4)" --passL:"$(pkg-config --libs gtk4 pangocairo pangoft2 fontconfig)" app/nimedit.nim
# MouseMoveEvent does not set `buttons` (held buttons) yet; SDL drivers do.

{.emit: """
#include <gtk/gtk.h>
#include <gdk/gdk.h>
#ifdef GDK_WINDOWING_X11
#include <gdk/x11/gdkx.h>
#endif
#include <cairo.h>
#include <pango/pangocairo.h>
#include <pango/pangofc-fontmap.h>
#include <fontconfig/fontconfig.h>
#include <glib.h>

static inline FcPattern *nimedit_fc_font_match(FcPattern *p, void *result_out) {
  return FcFontMatch(NULL, p, (FcResult *)result_out);
}

static inline void nimedit_set_program_class(GdkDisplay *display, const char *name) {
#ifdef GDK_WINDOWING_X11
  gdk_x11_display_set_program_class(display, name);
#endif
}

static inline int nimedit_display_is_wayland(void) {
  GdkDisplay *d = gdk_display_get_default();
  return d != NULL && strstr(G_OBJECT_TYPE_NAME(d), "Wayland") != NULL;
}
""".}

import std/[dynlib, math, os, strutils]
import std/unicode except strip   # (its strip cuts a letter ending in byte 0x85 or 0xA0)
import ../coords, ../input, ../screen, ../services, ../waitinterrupt
import penaxes, gpuread, keysyms

const
  gtkCflags {.strdefine.} = staticExec("pkg-config --cflags gtk4 pangocairo pangoft2 fontconfig glib-2.0 2>/dev/null").strip
  gtkLibs {.strdefine.} = staticExec("pkg-config --libs gtk4 pangocairo pangoft2 fontconfig glib-2.0 2>/dev/null").strip

const gtkFallbackCflags =
  "-I/usr/include/gtk-4.0 -I/usr/include/glib-2.0 " &
  "-I/usr/lib/x86_64-linux-gnu/glib-2.0/include -I/usr/lib/aarch64-linux-gnu/glib-2.0/include " &
  "-I/usr/include/pango-1.0 -I/usr/include/harfbuzz -I/usr/include/freetype2 " &
  "-I/usr/include/libpng16 -I/usr/include/libmount -I/usr/include/blkid " &
  "-I/usr/include/fribidi -I/usr/include/cairo -I/usr/include/pixman-1 " &
  "-I/usr/include/gdk-pixbuf-2.0 -I/usr/include/webp -I/usr/include/graphene-1.0 " &
  "-I/usr/include/fontconfig -pthread"

const gtkFallbackLibs =
  "-lgtk-4 -lgdk-4 -lpangocairo-1.0 -lpangoft2-1.0 -lpango-1.0 -lgobject-2.0 " &
  "-lglib-2.0 -lgio-2.0 -lgmodule-2.0 -lfontconfig -lfreetype -lcairo -lharfbuzz " &
  "-lgraphene-1.0 -lfribidi -lgdk_pixbuf-2.0 -lXi -lX11 -ldl -lm"

when gtkCflags.len > 0:
  {.passC: gtkCflags.}
else:
  {.warning: "gtk4_driver: pkg-config --cflags failed; using fallback -I paths".}
  {.passC: gtkFallbackCflags.}

when gtkLibs.len > 0:
  {.passL: gtkLibs.}
else:
  {.warning: "gtk4_driver: pkg-config --libs failed; using fallback -l flags".}
  {.passL: gtkFallbackLibs.}

type
  gboolean = cint
  guint = cuint
  gint = cint
  gulong = culong
  gdouble = cdouble
  GType = csize_t
  GCallback = pointer
  GConnectFlags = cint

type
  GtkDrawingArea {.importc, header: "<gtk/gtk.h>", incompleteStruct.} = object
  cairo_t {.importc, header: "<cairo.h>", incompleteStruct.} = object
  GError {.importc, header: "<glib.h>", incompleteStruct.} = object
  GObject {.importc, header: "<glib-object.h>", incompleteStruct.} = object
  GAsyncResult {.importc, header: "<gio/gio.h>", incompleteStruct.} = object
  PangoAttrList {.importc, header: "<pango/pango.h>", incompleteStruct.} = object

const
  G_FALSE = gboolean(0)
  G_TRUE = gboolean(1)
  GDK_BUTTON_MIDDLE = 2'u32
  GDK_BUTTON_SECONDARY = 3'u32
  PANGO_SCALE = 1024
  GTK_EVENT_CONTROLLER_SCROLL_BOTH_AXES = 3
  FcMatchPattern = 0
  CAIRO_FORMAT_ARGB32 = 0 ## cairo_format_t; pixel buffer must be flushed before another cairo_t reads it
  CAIRO_ANTIALIAS_GRAY = 2 ## cairo_antialias_t
  CAIRO_FORMAT_RGB24 = 1 ## cairo_format_t; 32 bits a pixel with the top byte unused -- the word `blitRGBA` hands over

const
  FC_FILE = "file"

# --- Minimal GObject / GLib / GTK / Gdk / Cairo / Pango / Fontconfig ---

proc g_signal_connect_data(
  inst: pointer; signal: cstring; handler: GCallback;
  data, destroyData: pointer; flags: GConnectFlags
): gulong {.importc, nodecl, cdecl.}

proc g_object_unref(o: pointer) {.importc, nodecl, cdecl.}
proc g_error_free(err: ptr GError) {.importc, nodecl, cdecl.}
proc g_free(p: pointer) {.importc, nodecl, cdecl.}
proc g_get_monotonic_time(): int64 {.importc, nodecl, cdecl.}
proc g_usleep(micros: culong) {.importc, nodecl, cdecl.}
proc g_set_prgname(name: cstring) {.importc, nodecl, cdecl.}
proc g_get_prgname(): cstring {.importc, nodecl, cdecl.}
proc g_type_from_name(name: cstring): GType {.importc, nodecl, cdecl.}
proc g_type_check_instance_is_a(inst: pointer; t: GType): gboolean {.importc, nodecl, cdecl.}

proc g_main_context_iteration(ctx: pointer; mayBlock: gboolean): gboolean {.importc, nodecl, cdecl.}
proc g_timeout_add(ms: cuint; fn: proc (data: pointer): gboolean {.cdecl.};
                   data: pointer): cuint {.importc, nodecl, cdecl.}
proc g_source_remove(tag: cuint): gboolean {.importc, nodecl, cdecl.}
proc g_main_context_wakeup(ctx: pointer) {.importc, nodecl, cdecl, gcsafe.}

proc gtk_init_check(): gboolean {.importc, nodecl, cdecl.}
proc gtk_window_new(): pointer {.importc, nodecl, cdecl.}
proc gtk_window_set_title(win: pointer; title: cstring) {.importc, nodecl, cdecl.}
proc gtk_window_set_icon_name(win: pointer; name: cstring) {.importc, nodecl, cdecl.}
proc gtk_window_set_default_size(win: pointer; w, h: gint) {.importc, nodecl, cdecl.}
proc gtk_window_set_child(win: pointer; child: pointer) {.importc, nodecl, cdecl.}
proc gtk_window_destroy(win: pointer) {.importc, nodecl, cdecl.}
proc gtk_window_present(win: pointer) {.importc, nodecl, cdecl.}
proc gtk_window_maximize(win: pointer) {.importc, nodecl, cdecl.}
proc gtk_widget_queue_draw(w: pointer) {.importc, nodecl, cdecl.}
proc gtk_widget_grab_focus(w: pointer) {.importc, nodecl, cdecl.}
proc gtk_widget_set_cursor(w, cursor: pointer) {.importc, nodecl, cdecl.}
proc gtk_widget_get_width(w: pointer): gint {.importc, nodecl, cdecl.}
proc gtk_widget_get_height(w: pointer): gint {.importc, nodecl, cdecl.}
proc gtk_widget_get_scale_factor(w: pointer): gint {.importc, nodecl, cdecl.}
proc gtk_widget_set_focusable(w: pointer; focusable: gboolean) {.importc, nodecl, cdecl.}
proc gtk_widget_set_hexpand(w: pointer; expand: gboolean) {.importc, nodecl, cdecl.}
proc gtk_widget_set_vexpand(w: pointer; expand: gboolean) {.importc, nodecl, cdecl.}
proc gtk_widget_add_controller(w, ctrl: pointer) {.importc, nodecl, cdecl.}

proc gtk_drawing_area_new(): pointer {.importc, nodecl, cdecl.}
proc gtk_drawing_area_set_content_width(area: ptr GtkDrawingArea; width: gint) {.importc, nodecl, cdecl.}
proc gtk_drawing_area_set_content_height(area: ptr GtkDrawingArea; height: gint) {.importc, nodecl, cdecl.}
proc gtk_drawing_area_get_content_width(area: ptr GtkDrawingArea): gint {.importc, nodecl, cdecl.}
proc gtk_drawing_area_get_content_height(area: ptr GtkDrawingArea): gint {.importc, nodecl, cdecl.}
proc gtk_drawing_area_set_draw_func(
  area: pointer;
  drawFunc: proc (area: ptr GtkDrawingArea; cr: ptr cairo_t; w, h: gint;
      data: pointer) {.cdecl.};
  data: pointer; destroyNotify: pointer
) {.importc, nodecl, cdecl.}

proc gtk_event_controller_key_new(): pointer {.importc, nodecl, cdecl.}
proc gtk_event_controller_key_set_im_context(KeyCtrl, im: pointer) {.importc, nodecl, cdecl.}
proc gtk_event_controller_get_current_event(ctrl: pointer): pointer {.importc, nodecl, cdecl.}
proc gtk_event_controller_motion_new(): pointer {.importc, nodecl, cdecl.}
proc gtk_event_controller_scroll_new(flags: guint): pointer {.importc, nodecl, cdecl.}
proc gtk_event_controller_focus_new(): pointer {.importc, nodecl, cdecl.}
proc gtk_gesture_click_new(): pointer {.importc, nodecl, cdecl.}
proc gtk_gesture_single_set_button(gesture: pointer; button: gint) {.importc, nodecl, cdecl.}
proc gtk_gesture_single_get_current_button(gesture: pointer): guint {.importc, nodecl, cdecl.}

proc gtk_im_multicontext_new(): pointer {.importc, nodecl, cdecl.}
proc gtk_im_context_set_client_widget(im, widget: pointer) {.importc, nodecl, cdecl.}
proc gtk_im_context_focus_in(im: pointer) {.importc, nodecl, cdecl.}

proc gdk_event_get_modifier_state(ev: pointer): guint {.importc, nodecl, cdecl.}
proc gdk_keyval_to_lower(k: guint): guint {.importc, nodecl, cdecl.}
proc gdk_cursor_new_from_name(name: cstring; fallback: pointer): pointer {.importc, nodecl, cdecl.}
proc gdk_x11_display_set_program_class(disp: pointer; name: cstring)
  {.importc: "nimedit_set_program_class", nodecl, cdecl.}
proc gdk_display_get_default(): pointer {.importc, nodecl, cdecl.}
proc gdk_display_get_clipboard(disp: pointer): pointer {.importc, nodecl, cdecl.}
proc gdk_clipboard_set_text(clip: pointer; text: cstring) {.importc, nodecl, cdecl.}

proc gdk_clipboard_read_text_async(
  clip: pointer; cancellable: pointer;
  callback: proc (sourceObj: ptr GObject; res: ptr GAsyncResult; data: pointer) {.cdecl.};
  data: pointer
) {.importc, nodecl, cdecl.}

proc gdk_clipboard_read_text_finish(clip: pointer; res: pointer; err: ptr ptr GError): cstring {.importc, nodecl, cdecl.}

proc cairo_create(surface: pointer): pointer {.importc, nodecl, cdecl.}
proc cairo_destroy(cr: pointer) {.importc, nodecl, cdecl.}
proc cairo_surface_destroy(surf: pointer) {.importc, nodecl, cdecl.}
proc cairo_surface_flush(surf: pointer) {.importc, nodecl, cdecl.}
proc cairo_surface_mark_dirty(surf: pointer) {.importc, nodecl, cdecl.}
proc cairo_image_surface_create(fmt, w, h: gint): pointer {.importc, nodecl, cdecl.}
proc cairo_image_surface_get_data(surf: pointer): pointer {.importc, nodecl, cdecl.}
proc cairo_image_surface_get_stride(surf: pointer): gint {.importc, nodecl, cdecl.}
proc cairo_font_options_create(): pointer {.importc, nodecl, cdecl.}
proc cairo_font_options_destroy(opts: pointer) {.importc, nodecl, cdecl.}
proc cairo_font_options_set_antialias(opts: pointer; aa: gint) {.importc, nodecl, cdecl.}
proc cairo_set_font_options(cr, opts: pointer) {.importc, nodecl, cdecl.}
proc cairo_image_surface_create_for_data(data: pointer; fmt, w, h, stride: gint):
  pointer {.importc, nodecl, cdecl.}
proc cairo_save(cr: pointer) {.importc, nodecl, cdecl.}
proc cairo_restore(cr: pointer) {.importc, nodecl, cdecl.}
proc cairo_reset_clip(cr: pointer) {.importc, nodecl, cdecl.}
proc cairo_rectangle(cr: pointer; x, y, w, h: gdouble) {.importc, nodecl, cdecl.}
proc cairo_clip(cr: pointer) {.importc, nodecl, cdecl.}
proc cairo_set_source_rgba(cr: pointer; r, g, b, a: gdouble) {.importc, nodecl, cdecl.}
proc cairo_set_source_surface(cr, surf: pointer; x, y: gdouble) {.importc, nodecl, cdecl.}
proc cairo_paint(cr: pointer) {.importc, nodecl, cdecl.}
proc cairo_fill(cr: pointer) {.importc, nodecl, cdecl.}
proc cairo_stroke(cr: pointer) {.importc, nodecl, cdecl.}
proc cairo_move_to(cr: pointer; x, y: gdouble) {.importc, nodecl, cdecl.}
proc cairo_line_to(cr: pointer; x, y: gdouble) {.importc, nodecl, cdecl.}
proc cairo_set_line_width(cr: pointer; w: gdouble) {.importc, nodecl, cdecl.}
proc cairo_scale(cr: pointer; sx, sy: gdouble) {.importc, nodecl, cdecl.}
const cairoRgbaHeader = currentSourcePath().parentDir / "cairo_rgba.h"
proc drawCairoRGBA(cr, surf: pointer; w, h, x, y, dstW, dstH: cint)
  {.importc: "uirelays_draw_cairo_rgba", header: cairoRgbaHeader, cdecl.}

proc pango_cairo_create_layout(cr: pointer): pointer {.importc, nodecl, cdecl.}
proc pango_cairo_update_layout(cr, layout: pointer) {.importc, nodecl, cdecl.}
proc pango_cairo_show_layout(cr, layout: pointer) {.importc, nodecl, cdecl.}
proc g_object_unref_layout(o: pointer) {.importc: "g_object_unref", nodecl, cdecl.}

proc pango_layout_set_text(layout: pointer; text: cstring; len: gint) {.importc, nodecl, cdecl.}
proc pango_layout_set_font_description(layout, desc: pointer) {.importc, nodecl, cdecl.}
proc pango_layout_get_pixel_size(layout: pointer; w, h: ptr gint) {.importc, nodecl, cdecl.}

proc pango_font_description_free(desc: pointer) {.importc, nodecl, cdecl.}
proc pango_font_description_set_absolute_size(desc: pointer; size: gint) {.importc, nodecl, cdecl.}
proc pango_font_description_set_weight(desc: pointer; weight: cint) {.importc, nodecl, cdecl.}
proc pango_font_description_set_style(desc: pointer; style: cint) {.importc, nodecl, cdecl.}

proc pango_fc_font_description_from_pattern(pat: pointer; includeSize: gboolean): pointer {.importc, nodecl, cdecl.}

proc pango_font_metrics_unref(m: pointer) {.importc, nodecl, cdecl.}
proc pango_layout_get_context(layout: pointer): pointer {.importc, nodecl, cdecl.}
proc pango_context_get_font_map(ctx: pointer): pointer {.importc, nodecl, cdecl.}
proc pango_font_map_load_font(map, ctx, desc: pointer): pointer {.importc, nodecl, cdecl.}
proc pango_font_get_metrics(font, lang: pointer): pointer {.importc, nodecl, cdecl.}
proc pango_font_metrics_get_ascent(m: pointer): gint {.importc, nodecl, cdecl.}
proc pango_font_metrics_get_descent(m: pointer): gint {.importc, nodecl, cdecl.}
proc pango_font_metrics_get_height(m: pointer): gint {.importc, nodecl, cdecl.}

proc FcInit(): gboolean {.importc, nodecl, cdecl.}
proc FcPatternCreate(): pointer {.importc, nodecl, cdecl.}
proc FcPatternDestroy(p: pointer) {.importc, nodecl, cdecl.}
proc FcPatternAddString(p: pointer; obj: cstring; s: cstring): gboolean {.importc, nodecl, cdecl.}
proc FcConfigSubstitute(cfg, p: pointer; kind: gint): gboolean {.importc, nodecl, cdecl.}
proc FcDefaultSubstitute(p: pointer) {.importc, nodecl, cdecl.}
proc nimedit_fc_font_match(p, resultOut: pointer): pointer {.importc: "nimedit_fc_font_match", nodecl, cdecl.}

# --- Font slots ---

type
  FontSlot = object
    desc: pointer ## PangoFontDescription*
    metrics: FontMetrics

var fonts: seq[FontSlot]

proc getDesc(f: Font): pointer =
  let idx = f.int - 1
  if idx >= 0 and idx < fonts.len: fonts[idx].desc
  else: nil

# --- GTK state ---

var
  win: pointer
  drawingArea: pointer
  backingSurf: pointer
  backingCr: pointer
  backingW, backingH: int      ## logical size, the unit the app draws in
  backingPixW, backingPixH: int ## device pixels the surface really holds
  backingScale: int = 1
  imContext: pointer
  eventQueue: seq[Event]
  modState: set[Modifier]
  clipboardBuf: string
  clipboardLoop: pointer ## GMainLoop* — set during sync read

proc pushEvent(e: Event) =
  eventQueue.add e

proc gdkModsToSet(st: guint): set[Modifier] =
  if (st and (1'u32 shl 0)) != 0: result.incl ShiftPressed
  if (st and (1'u32 shl 2)) != 0: result.incl CtrlPressed
  if (st and (1'u32 shl 3)) != 0: result.incl AltPressed
  if (st and (1'u32 shl 26)) != 0: result.incl GuiPressed
  if (st and (1'u32 shl 28)) != 0: result.incl GuiPressed

proc syncModsFromController(ctrl: pointer) =
  let ev = gtk_event_controller_get_current_event(ctrl)
  if ev != nil:
    modState = gdkModsToSet(gdk_event_get_modifier_state(ev))

proc translateKeyval(kv: guint): KeyCode =
  let k = gdk_keyval_to_lower(kv)
  template ck(c: char, key: KeyCode): untyped =
    if k == cast[guint](ord(c)): return key
  ck('a', KeyA); ck('b', KeyB); ck('c', KeyC); ck('d', KeyD); ck('e', KeyE)
  ck('f', KeyF); ck('g', KeyG); ck('h', KeyH); ck('i', KeyI); ck('j', KeyJ)
  ck('k', KeyK); ck('l', KeyL); ck('m', KeyM); ck('n', KeyN); ck('o', KeyO)
  ck('p', KeyP); ck('q', KeyQ); ck('r', KeyR); ck('s', KeyS); ck('t', KeyT)
  ck('u', KeyU); ck('v', KeyV); ck('w', KeyW); ck('x', KeyX); ck('y', KeyY)
  ck('z', KeyZ)
  ck('0', Key0); ck('1', Key1); ck('2', Key2); ck('3', Key3); ck('4', Key4)
  ck('5', Key5); ck('6', Key6); ck('7', Key7); ck('8', Key8); ck('9', Key9)
  case k
  of 0xff1b: KeyEsc
  of 0xff09: KeyTab
  of 0xff0d: KeyEnter
  of 0x020: KeySpace
  of 0xff08: KeyBackspace
  of 0xffff: KeyDelete
  of 0xff63: KeyInsert
  of 0xff51: KeyLeft
  of 0xff53: KeyRight
  of 0xff52: KeyUp
  of 0xff54: KeyDown
  of 0xff55: KeyPageUp
  of 0xff56: KeyPageDown
  of 0xff50: KeyHome
  of 0xff57: KeyEnd
  of 0xffe5: KeyCapslock
  of 0x02b: KeyPlus
  of 0x02c: KeyComma
  of 0x02e: KeyPeriod
  of 0x02f: KeySlash
  of 0x02d: KeyMinus
  of 0x05b, 0x07b: KeyLeftBracket
  of 0x05d, 0x07d: KeyRightBracket
  of 0x03b, 0x03a: KeySemicolon
  of 0x027, 0x022: KeyQuote
  of 0x05c, 0x07c: KeyBackslash
  of 0x060, 0x07e: KeyBackquote
  of 0x03d: KeyEqual
  of 0xffbe: KeyF1
  of 0xffbf: KeyF2
  of 0xffc0: KeyF3
  of 0xffc1: KeyF4
  of 0xffc2: KeyF5
  of 0xffc3: KeyF6
  of 0xffc4: KeyF7
  of 0xffc5: KeyF8
  of 0xffc6: KeyF9
  of 0xffc7: KeyF10
  of 0xffc8: KeyF11
  of 0xffc9: KeyF12
  else: KeyNone

proc enqueueTextFromUtf8(s: string) =
  for ch in s.toRunes:
    var ev = Event(kind: TextInputEvent)
    let u = toUtf8(ch)
    for i in 0 ..< min(4, u.len):
      ev.text[i] = u[i]
    for i in u.len .. 3:
      ev.text[i] = '\0'
    pushEvent ev

proc currentScaleFactor(): int {.inline.} =
  if drawingArea != nil: max(1, gtk_widget_get_scale_factor(drawingArea).int)
  else: 1

proc windowMetricsEvent(width, height: int): Event {.inline.} =
  ## GTK works in logical pixels and scales the frame itself, so an app never
  ## has to enlarge anything: `uiScale` stays 100 on every display.
  let scale = currentScaleFactor()
  Event(kind: WindowMetricsEvent, x: width, y: height,
        scaleX: scale, scaleY: scale, uiScale: 100)

proc recreateBacking(w, h: int) =
  ## GTK can emit resize with a transient 0 width or height; do not destroy a good buffer then bail.
  if w <= 0 or h <= 0:
    return
  let scale = currentScaleFactor()
  if backingCr != nil:
    cairo_destroy(backingCr)
    backingCr = nil
  if backingSurf != nil:
    cairo_surface_destroy(backingSurf)
    backingSurf = nil
  backingW = w
  backingH = h
  backingScale = scale
  backingPixW = w * scale
  backingPixH = h * scale
  # The surface holds device pixels while the app keeps drawing in logical
  # ones, so glyphs are rasterized at the display's real resolution instead of
  # being blitted up from a 1x raster.
  backingSurf = cairo_image_surface_create(gint(CAIRO_FORMAT_ARGB32),
    gint(backingPixW), gint(backingPixH))
  backingCr = cairo_create(backingSurf)
  cairo_scale(backingCr, gdouble(scale), gdouble(scale))
  cairo_set_source_rgba(backingCr, 1, 1, 1, 1)
  cairo_rectangle(backingCr, 0, 0, gdouble(w), gdouble(h))
  cairo_fill(backingCr)
  cairo_surface_flush(backingSurf)

proc syncBackingScale() =
  ## Dragging the window to a monitor of another density changes the scale
  ## factor without any resize, so the surface has to be rebuilt here.
  if drawingArea == nil: return
  let scale = currentScaleFactor()
  if scale == backingScale: return
  let width = max(1, gtk_widget_get_width(drawingArea).int)
  let height = max(1, gtk_widget_get_height(drawingArea).int)
  recreateBacking(width, height)
  pushEvent(windowMetricsEvent(width, height))

proc ensureBackingCr() =
  syncBackingScale()
  if backingCr == nil and win != nil and drawingArea != nil:
    let w = gtk_widget_get_width(drawingArea).int
    let h = gtk_widget_get_height(drawingArea).int
    if w > 0 and h > 0:
      recreateBacking(w, h)

# --- Signal callbacks (cdecl) ---

proc onCloseRequest(self: pointer; data: pointer): gboolean {.cdecl.} =
  pushEvent(Event(kind: WindowCloseEvent))
  G_TRUE

proc onResize(area: pointer; width, height: gint; data: pointer) {.cdecl.} =
  recreateBacking(width.int, height.int)
  pushEvent(windowMetricsEvent(width.int, height.int))

proc onDraw(area: ptr GtkDrawingArea; cr: ptr cairo_t; width, height: gint;
    data: pointer) {.cdecl.} =
  ## Blit only. Never call recreateBacking here: it clears the image surface and
  ## drops NimEdit's pixels when the main loop skips redraws (events.len==0 &&
  ## doRedraw==false). Resize/`createWindow`/GtkDrawingArea::resize already size
  ## the backing; if GTK reports a transient mismatch, scale the blit.
  let w = width.int
  let h = height.int
  if w <= 0 or h <= 0 or backingSurf == nil:
    return
  cairo_surface_flush(backingSurf)
  let crp = cast[pointer](cr)
  cairo_save(crp)
  # `w`/`h` are logical while the surface is in device pixels, so at scale 2
  # this maps it down by 1/2 -- GTK's own scale on `cr` then brings it back to
  # an exact 1:1 pixel blit.
  if backingPixW != w or backingPixH != h:
    cairo_scale(crp, gdouble(w) / gdouble(max(1, backingPixW)),
      gdouble(h) / gdouble(max(1, backingPixH)))
  cairo_set_source_surface(crp, backingSurf, 0, 0)
  cairo_paint(crp)
  cairo_restore(crp)

proc heldAfter(k: ModKey; down: bool) =
  ## (GTK says the modifiers as they were before a key; for a modifier's own, what they are after it)
  let m = case k
          of modShift, modShiftRight: ShiftPressed
          of modCtrl, modCtrlRight: CtrlPressed
          of modAlt: AltPressed
          of modGui, modGuiRight: GuiPressed
          of modNone, modAltRight: return
  if down: modState.incl m else: modState.excl m

proc onKeyPressed(ctrl: pointer; keyval, keycode: guint; state: guint;
    data: pointer): gboolean {.cdecl.} =
  modState = gdkModsToSet(state)
  let modKey = modOfSym(keyval.uint)
  heldAfter(modKey, true)
  var ev = Event(kind: KeyDownEvent, key: translateKeyval(keyval), modKey: modKey, mods: modState)
  pushEvent ev
  G_FALSE

proc onKeyReleased(ctrl: pointer; keyval, keycode: guint; state: guint;
    data: pointer): gboolean {.cdecl.} =
  modState = gdkModsToSet(state)
  let modKey = modOfSym(keyval.uint)
  heldAfter(modKey, false)
  var ev = Event(kind: KeyUpEvent, key: translateKeyval(keyval), modKey: modKey, mods: modState)
  pushEvent ev
  G_FALSE

proc onImCommit(ctx: pointer; str: cstring; data: pointer) {.cdecl.} =
  if str != nil:
    enqueueTextFromUtf8($str)

# (typed as GTK's header has them: GCC 14 and later stop on a pointer of another type)
proc gtk_im_context_get_preedit_string(im: pointer; str: ptr cstring; attrs: ptr ptr PangoAttrList;
                                       cursor: ptr cint) {.importc, nodecl, cdecl.}
proc pango_attr_list_unref(l: ptr PangoAttrList) {.importc, nodecl, cdecl.}

proc onImPreedit(ctx: pointer; data: pointer) {.cdecl.} =
  ## What the input method composes changed: the app draws it in the text box.
  var str: cstring
  var attrs: ptr PangoAttrList
  var cursor: cint
  gtk_im_context_get_preedit_string(ctx, addr str, addr attrs, addr cursor)
  var e = Event(kind: TextEditingEvent)
  if str != nil:
    e.composing = $str
    g_free(cast[pointer](str))
  if attrs != nil: pango_attr_list_unref(attrs)
  # (its caret: characters into it, made bytes)
  var b = 0
  var k = 0
  while b < e.composing.len and k < cursor:
    let c = uint8(e.composing[b])
    b += (if c < 0x80: 1 elif c < 0xE0: 2 elif c < 0xF0: 3 else: 4)
    inc k
  e.x = min(b, e.composing.len)
  pushEvent(e)

proc gdk_event_get_device_tool(ev: pointer): pointer {.importc, nodecl, cdecl.}
proc gdk_device_tool_get_tool_type(tool: pointer): cint {.importc, nodecl, cdecl.}
proc gdk_event_get_axis(ev: pointer; axis: cint; value: ptr gdouble): gboolean
  {.importc, nodecl, cdecl.}
proc displayIsWayland(): cint {.importc: "nimedit_display_is_wayland", nodecl, cdecl.}
var
  GDK_AXIS_PRESSURE {.importc, nodecl.}: cint
  GDK_AXIS_XTILT {.importc, nodecl.}: cint
  GDK_AXIS_YTILT {.importc, nodecl.}: cint
  GDK_AXIS_ROTATION {.importc, nodecl.}: cint
  GDK_DEVICE_TOOL_TYPE_ERASER {.importc, nodecl.}: cint
  GDK_DEVICE_TOOL_TYPE_MOUSE {.importc, nodecl.}: cint
  GDK_DEVICE_TOOL_TYPE_LENS {.importc, nodecl.}: cint

proc penFrom(ctrl: pointer; e: var Event) =
  ## A pointer event a tablet's pen made: how the pen is held. GDK gives its
  ## pressure 0 .. 1, each tilt -1 .. 1 (of +-90 degrees on Wayland, of the
  ## tablet's own range -- about +-64 -- on X11) and, on Wayland, its turn
  ## 0 .. 1. A mouse or a finger has no tool, and a tablet's puck is no pen.
  let gev = gtk_event_controller_get_current_event(ctrl)
  if gev == nil: return
  let tool = gdk_event_get_device_tool(gev)
  if tool == nil: return
  let kind = gdk_device_tool_get_tool_type(tool)
  if kind == GDK_DEVICE_TOOL_TYPE_MOUSE or kind == GDK_DEVICE_TOOL_TYPE_LENS: return
  var p, tx, ty, turn: gdouble
  if gdk_event_get_axis(gev, GDK_AXIS_PRESSURE, addr p) == 0: p = 1
  if gdk_event_get_axis(gev, GDK_AXIS_XTILT, addr tx) == 0: tx = 0
  if gdk_event_get_axis(gev, GDK_AXIS_YTILT, addr ty) == 0: ty = 0
  if gdk_event_get_axis(gev, GDK_AXIS_ROTATION, addr turn) == 0: turn = 0
  let degrees = if displayIsWayland() != 0: 90.0 else: 64.0
  let held = gdk_event_get_modifier_state(gev)    # (GDK_BUTTON2_MASK, GDK_BUTTON3_MASK: the buttons on its side)
  setPen(e, p, tx * degrees, ty * degrees, turn * 360, kind == GDK_DEVICE_TOOL_TYPE_ERASER,
         if (held and (1'u32 shl 9)) != 0: 1 elif (held and (1'u32 shl 10)) != 0: 2 else: 0)

proc onMotion(ctrl: pointer; x, y: gdouble; data: pointer) {.cdecl.} =
  syncModsFromController(ctrl)
  var ev = Event(kind: MouseMoveEvent, x: int(x), y: int(y), mods: modState)
  penFrom(ctrl, ev)
  pushEvent ev

type ScrollUnitProc = proc (ctrl: pointer): cint {.cdecl, gcsafe.}
var
  scrollAcc: array[2, float]     # (a touch pad's parts of a notch, kept)
  scrollUnit: ScrollUnitProc     # (GTK 4.8's; nil before it)
  scrollByPad = false            # (the last scroll was a pad's: its end is told)

proc onScroll(ctrl: pointer; dx, dy: gdouble; data: pointer): gboolean {.cdecl.} =
  syncModsFromController(ctrl)
  # (GTK's dy > 0 is down, ours up; its dx > 0 is right, as ours)
  # (0.99.48: a touch pad's fingers come as parts of a line, or in pixels -- GTK 4.8 --: what is
  # short of a notch was lost)
  var ev = Event(kind: MouseWheelEvent, mods: modState)
  let inPixels = scrollUnit != nil and scrollUnit(ctrl) == 1       # GDK_SCROLL_UNIT_SURFACE
  scrollByPad = inPixels or dx != trunc(dx) or dy != trunc(dy)
  if scrollByPad:
    let k = if inPixels: 1.0 else: PadNotch
    ev.addPadScroll(scrollAcc, dx * k, -dy * k, PadNotch)
  else:
    ev.x = int(dx)
    ev.y = int(-dy)
  pushEvent ev
  G_TRUE

proc onScrollEnd(ctrl: pointer; data: pointer) {.cdecl.} =
  # (the fingers left the pad: a flick is the kit's to go on with)
  if scrollByPad: pushEvent Event(kind: MouseWheelEvent, mods: modState, phase: gsEnd)
  scrollByPad = false

proc onFocusEnter(ctrl: pointer; data: pointer) {.cdecl.} =
  pushEvent(Event(kind: WindowFocusGainedEvent))

proc onFocusLeave(ctrl: pointer; data: pointer) {.cdecl.} =
  pushEvent(Event(kind: WindowFocusLostEvent))

# --- The window's frame ---
#
# Without the system's frame the window is undecorated (no title bar of
# GTK's own on Wayland, none of the window manager's on X11). The app's own
# title bar and border hand the left button's press to the system:
# `gdk_toplevel_begin_move` and `begin_resize`, the compositor's
# `xdg_toplevel.move` / `resize` on Wayland and `_NET_WM_MOVERESIZE` on X11
# (GDK does the moving itself where there is no window manager for it), so
# the system's snapping and tiling come with them. The arrow keys' move and
# sizing are X11's only (a button of 0 to GDK); Wayland has none.

proc gtk_window_set_decorated(win: pointer; setting: gboolean) {.importc, nodecl, cdecl.}
proc gtk_window_set_resizable(win: pointer; setting: gboolean) {.importc, nodecl, cdecl.}
proc gtk_window_unmaximize(win: pointer) {.importc, nodecl, cdecl.}
proc gtk_window_fullscreen(win: pointer) {.importc, nodecl, cdecl.}
proc gtk_window_unfullscreen(win: pointer) {.importc, nodecl, cdecl.}
proc gtk_window_minimize(win: pointer) {.importc, nodecl, cdecl.}
proc gtk_window_is_maximized(win: pointer): gboolean {.importc, nodecl, cdecl.}
proc gtk_window_is_active(win: pointer): gboolean {.importc, nodecl, cdecl.}
proc gtk_native_get_surface(native: pointer): pointer {.importc, nodecl, cdecl.}
proc gdk_toplevel_begin_move(toplevel, device: pointer; button: gint;
    x, y: gdouble; timestamp: uint32) {.importc, nodecl, cdecl.}
proc gdk_toplevel_begin_resize(toplevel: pointer; edge: gint; device: pointer;
    button: gint; x, y: gdouble; timestamp: uint32) {.importc, nodecl, cdecl.}
proc gdk_event_get_device(ev: pointer): pointer {.importc, nodecl, cdecl.}
proc gdk_event_get_time(ev: pointer): uint32 {.importc, nodecl, cdecl.}
proc gdk_event_get_position(ev: pointer; x, y: ptr gdouble): gboolean {.importc, nodecl, cdecl.}
proc gdk_display_get_default_seat(disp: pointer): pointer {.importc, nodecl, cdecl.}
proc gdk_seat_get_pointer(seat: pointer): pointer {.importc, nodecl, cdecl.}
proc gdk_surface_get_device_position(surface, device: pointer; x, y: ptr gdouble;
    mask: pointer): gboolean {.importc, nodecl, cdecl.}

const GDK_BUTTON_PRIMARY = 1'u32

var
  systemFrame = true   ## the system draws the frame (else the app does)
  leftPress: tuple[down: bool; device: pointer; time: uint32; x, y: gdouble]
    ## the left button's last press: down still, by which device, when, where
    ## in the window's surface -- what a move or a sizing starts from

proc edgeOf(part: WindowPart): gint =
  ## (GdkSurfaceEdge)
  case part
  of wpTopLeft: 0
  of wpTop: 1
  of wpTopRight: 2
  of wpLeft: 3
  of wpRight: 4
  of wpBottomLeft: 5
  of wpBottom: 6
  else: 7              # wpBottomRight

proc gtkSetSystemFrame(on: bool): bool =
  systemFrame = on
  if win != nil: gtk_window_set_decorated(win, if on: G_TRUE else: G_FALSE)
  true

var resizable = true   ## the user may size the window

proc gtkSetResizable(on: bool) =
  resizable = on
  if win != nil: gtk_window_set_resizable(win, if on: G_TRUE else: G_FALSE)

proc gtkDragWindow(part: WindowPart; keyboard: bool): bool =
  if win == nil or part == wpClient: return false
  let surface = gtk_native_get_surface(win)
  if surface == nil: return false
  if keyboard:
    if displayIsWayland() != 0: return false
    let seat = gdk_display_get_default_seat(gdk_display_get_default())
    let device = if seat != nil: gdk_seat_get_pointer(seat) else: nil
    if device == nil: return false
    # (from where the pointer is: the window manager measures from there)
    var px, py: gdouble
    discard gdk_surface_get_device_position(surface, device, addr px, addr py, nil)
    if part == wpCaption: gdk_toplevel_begin_move(surface, device, 0, px, py, 0)
    else: gdk_toplevel_begin_resize(surface, edgeOf(part), device, 0, px, py, 0)
    return true
  # (let go already: nothing to drag)
  if not leftPress.down or leftPress.device == nil: return false
  if part == wpCaption:
    gdk_toplevel_begin_move(surface, leftPress.device, gint(GDK_BUTTON_PRIMARY),
                            leftPress.x, leftPress.y, leftPress.time)
  else:
    gdk_toplevel_begin_resize(surface, edgeOf(part), leftPress.device,
                              gint(GDK_BUTTON_PRIMARY), leftPress.x, leftPress.y,
                              leftPress.time)
  # (the system takes the release: it is reported here)
  leftPress.down = false
  pushEvent(Event(kind: MouseUpEvent, x: int(leftPress.x), y: int(leftPress.y),
                  button: LeftButton))
  true

proc gtkSetMaximized(on: bool) =
  if win != nil:
    if on: gtk_window_maximize(win) else: gtk_window_unmaximize(win)

proc gtkMaximized(): bool = win != nil and gtk_window_is_maximized(win) != G_FALSE

proc gtkSetFullScreen(on: bool) =
  if win != nil:
    if on: gtk_window_fullscreen(win) else: gtk_window_unfullscreen(win)

proc gtkActive(): bool = win == nil or gtk_window_is_active(win) != G_FALSE

proc onMaximizedChanged(self, pspec, data: pointer) {.cdecl.} =
  # (maximized or restored: the app lays its frame out again)
  if drawingArea != nil:
    pushEvent(windowMetricsEvent(gtk_widget_get_width(drawingArea).int,
                                 gtk_widget_get_height(drawingArea).int))

proc onActiveChanged(self, pspec, data: pointer) {.cdecl.} =
  pushEvent(Event(kind: if gtkActive(): WindowFocusGainedEvent else: WindowFocusLostEvent))

proc onClickPressed(gesture: pointer; nPress: gint; x, y: gdouble; data: pointer) {.cdecl.} =
  let btn = gtk_gesture_single_get_current_button(gesture)
  var b = LeftButton
  if btn == GDK_BUTTON_SECONDARY: b = RightButton
  elif btn == GDK_BUTTON_MIDDLE: b = MiddleButton
  elif btn == GDK_BUTTON_PRIMARY:
    let gev = gtk_event_controller_get_current_event(gesture)
    if gev != nil:
      var sx, sy: gdouble
      if gdk_event_get_position(gev, addr sx, addr sy) == G_FALSE:
        sx = x
        sy = y
      leftPress = (true, gdk_event_get_device(gev), gdk_event_get_time(gev), sx, sy)
  var ev = Event(kind: MouseDownEvent, x: int(x), y: int(y), button: b,
                 clicks: nPress.int)
  penFrom(gesture, ev)
  pushEvent ev

proc onClickReleased(gesture: pointer; nPress: gint; x, y: gdouble; data: pointer) {.cdecl.} =
  let btn = gtk_gesture_single_get_current_button(gesture)
  var b = LeftButton
  if btn == GDK_BUTTON_SECONDARY: b = RightButton
  elif btn == GDK_BUTTON_MIDDLE: b = MiddleButton
  elif btn == GDK_BUTTON_PRIMARY: leftPress.down = false
  var ev = Event(kind: MouseUpEvent, x: int(x), y: int(y), button: b)
  penFrom(gesture, ev)
  pushEvent ev

proc g_main_loop_new(ctx: pointer, isRunning: gboolean): pointer {.importc, nodecl, cdecl.}
proc g_main_loop_run(loop: pointer) {.importc, nodecl, cdecl.}
proc g_main_loop_quit(loop: pointer) {.importc, nodecl, cdecl.}
proc g_main_loop_unref(loop: pointer) {.importc, nodecl, cdecl.}

proc clipboardReadCb(sourceObj: ptr GObject; res: ptr GAsyncResult; user: pointer) {.cdecl.} =
  var err: ptr GError
  let clip = cast[pointer](sourceObj)
  let tres = cast[pointer](res)
  let t = gdk_clipboard_read_text_finish(clip, tres, addr err)
  clipboardBuf = if t != nil: $t else: ""
  if t != nil:
    g_free(cast[pointer](t))
  if err != nil:
    g_error_free(err)
  if clipboardLoop != nil:
    g_main_loop_quit(clipboardLoop)

proc readClipboardSync(): string =
  let disp = gdk_display_get_default()
  if disp == nil: return ""
  let clip = gdk_display_get_clipboard(disp)
  if clip == nil: return ""
  clipboardBuf = ""
  let loop = g_main_loop_new(nil, G_FALSE)
  clipboardLoop = loop
  gdk_clipboard_read_text_async(clip, nil, clipboardReadCb, nil)
  g_main_loop_run(loop)
  g_main_loop_unref(loop)
  clipboardLoop = nil
  result = clipboardBuf

# (pictures: as PNG bytes, GTK's content of "image/png"; taken back as a
#  texture made PNG)
proc g_bytes_new(data: pointer; size: csize_t): pointer {.importc, nodecl, cdecl.}
proc g_bytes_unref(b: pointer) {.importc, nodecl, cdecl.}
proc g_bytes_get_data(b: pointer; size: ptr csize_t): pointer {.importc, nodecl, cdecl.}
proc gdk_content_provider_new_for_bytes(mime: cstring; bytes: pointer): pointer {.importc, nodecl, cdecl.}
proc gdk_clipboard_set_content(clip, provider: pointer): cint {.importc, nodecl, cdecl.}
proc gdk_clipboard_read_texture_async(clip, cancel: pointer;
  cb: proc (s: ptr GObject; r: ptr GAsyncResult; u: pointer) {.cdecl.}; user: pointer) {.importc, nodecl, cdecl.}
proc gdk_clipboard_read_texture_finish(clip, res: pointer; err: ptr ptr GError): pointer {.importc, nodecl, cdecl.}
proc gdk_texture_save_to_png_bytes(t: pointer): pointer {.importc, nodecl, cdecl.}

var clipboardPng: string

proc clipboardTextureCb(sourceObj: ptr GObject; res: ptr GAsyncResult; user: pointer) {.cdecl.} =
  var err: ptr GError
  let tex = gdk_clipboard_read_texture_finish(cast[pointer](sourceObj), cast[pointer](res), addr err)
  clipboardPng = ""
  if tex != nil:
    let b = gdk_texture_save_to_png_bytes(tex)
    if b != nil:
      var n: csize_t
      let p = g_bytes_get_data(b, addr n)
      if p != nil and n > 0:
        clipboardPng = newString(n.int)
        copyMem(addr clipboardPng[0], p, n.int)
      g_bytes_unref(b)
    g_object_unref(tex)
  if err != nil: g_error_free(err)
  if clipboardLoop != nil: g_main_loop_quit(clipboardLoop)

proc gtkGetClipboardImage(): ClipImage =
  let disp = gdk_display_get_default()
  if disp == nil: return
  let clip = gdk_display_get_clipboard(disp)
  if clip == nil: return
  let loop = g_main_loop_new(nil, G_FALSE)
  clipboardLoop = loop
  gdk_clipboard_read_texture_async(clip, nil, clipboardTextureCb, nil)
  g_main_loop_run(loop)
  g_main_loop_unref(loop)
  clipboardLoop = nil
  result.png = clipboardPng

proc gtkPutClipboardImage(png: string; w, h: int; px: seq[uint32]): bool =
  let disp = gdk_display_get_default()
  if disp == nil or png.len == 0: return false
  let clip = gdk_display_get_clipboard(disp)
  if clip == nil: return false
  let b = g_bytes_new(unsafeAddr png[0], csize_t(png.len))
  let provider = gdk_content_provider_new_for_bytes("image/png", b)
  g_bytes_unref(b)
  result = gdk_clipboard_set_content(clip, provider) != 0
  g_object_unref(provider)

# --- Screen hooks ---

proc gtkCreateWindow(layout: var ScreenLayout; icon: pointer; iconLen: int) =
  if win != nil:
    let da = cast[ptr GtkDrawingArea](drawingArea)
    layout.width = max(1, gtk_drawing_area_get_content_width(da).int)
    layout.height = max(1, gtk_drawing_area_get_content_height(da).int)
    return
  if gtk_init_check() == G_FALSE:
    quit("GTK4 init failed")
  win = gtk_window_new()
  # Who this window belongs to: the name of the executable, which is what a
  # `.desktop` file's StartupWMClass matches and what GTK then looks the icon
  # up by in the icon theme. Not the title -- that changes while it runs.
  var instName = getAppFilename().extractFilename.changeFileExt("")
  var className = instName
  if className.len > 0: className[0] = className[0].toUpperAscii
  g_set_prgname(instName.cstring)
  # X11 only: the class half of WM_CLASS. GTK4 would otherwise take it from
  # RESOURCE_NAME when that is set, so say it outright. Wayland has no such
  # property -- there the app id is the prgname above. The type check keeps
  # this off a Wayland display, where the cast inside GTK would be a critical;
  # an unregistered type name yields 0, which matches nothing.
  let disp = gdk_display_get_default()
  if disp != nil and
      g_type_check_instance_is_a(disp, g_type_from_name("GdkX11Display")) == G_TRUE:
    gdk_x11_display_set_program_class(disp, className.cstring)
  gtk_window_set_title(win, instName.cstring)
  # GTK takes the icon from the icon theme, by this name -- `icon` holds X11
  # cardinals, which it has no use for. An installed `.desktop` entry and its
  # hicolor PNGs are what put a picture there.
  gtk_window_set_icon_name(win, instName.cstring)
  # (without the system's frame: asked for before the window is shown)
  if not systemFrame: gtk_window_set_decorated(win, G_FALSE)
  if not resizable: gtk_window_set_resizable(win, G_FALSE)
  discard g_signal_connect_data(win, "notify::maximized",
    cast[GCallback](onMaximizedChanged), nil, nil, 0)
  discard g_signal_connect_data(win, "notify::is-active",
    cast[GCallback](onActiveChanged), nil, nil, 0)
  # A negative dimension is MaxWindowWidth/MaxWindowHeight: ask the window
  # manager to maximize, which leaves panels and docks visible (unlike
  # gtk_window_fullscreen). The default size is what unmaximizing returns to.
  let maximized = layout.width < 0 or layout.height < 0
  gtk_window_set_default_size(win,
    gint(if layout.width < 0: 1024 else: layout.width),
    gint(if layout.height < 0: 768 else: layout.height))
  if maximized: gtk_window_maximize(win)
  drawingArea = gtk_drawing_area_new()
  gtk_window_set_child(win, drawingArea)
  let da = cast[ptr GtkDrawingArea](drawingArea)
  ## GtkDrawingArea content size defaults to 0; draw/blit is a no-op until set.
  gtk_drawing_area_set_content_width(da, gint(layout.width))
  gtk_drawing_area_set_content_height(da, gint(layout.height))
  gtk_widget_set_hexpand(drawingArea, G_TRUE)
  gtk_widget_set_vexpand(drawingArea, G_TRUE)
  gtk_drawing_area_set_draw_func(drawingArea, onDraw, nil, nil)
  discard g_signal_connect_data(drawingArea, "resize",
    cast[GCallback](onResize), nil, nil, 0)
  discard g_signal_connect_data(win, "close-request",
    cast[GCallback](onCloseRequest), nil, nil, 0)
  let keyc = gtk_event_controller_key_new()
  gtk_widget_add_controller(drawingArea, keyc)
  discard g_signal_connect_data(keyc, "key-pressed",
    cast[GCallback](onKeyPressed), nil, nil, 0)
  discard g_signal_connect_data(keyc, "key-released",
    cast[GCallback](onKeyReleased), nil, nil, 0)
  imContext = gtk_im_multicontext_new()
  gtk_im_context_set_client_widget(imContext, drawingArea)
  gtk_event_controller_key_set_im_context(keyc, imContext)
  discard g_signal_connect_data(imContext, "commit",
    cast[GCallback](onImCommit), nil, nil, 0)
  discard g_signal_connect_data(imContext, "preedit-changed",
    cast[GCallback](onImPreedit), nil, nil, 0)
  let motion = gtk_event_controller_motion_new()
  gtk_widget_add_controller(drawingArea, motion)
  discard g_signal_connect_data(motion, "motion",
    cast[GCallback](onMotion), nil, nil, 0)
  let scroll = gtk_event_controller_scroll_new(GTK_EVENT_CONTROLLER_SCROLL_BOTH_AXES)
  gtk_widget_add_controller(drawingArea, scroll)
  discard g_signal_connect_data(scroll, "scroll",
    cast[GCallback](onScroll), nil, nil, 0)
  discard g_signal_connect_data(scroll, "scroll-end",
    cast[GCallback](onScrollEnd), nil, nil, 0)
  let own = loadLib()
  if own != nil:
    scrollUnit = cast[ScrollUnitProc](own.symAddr("gtk_event_controller_scroll_get_unit"))
  let focusc = gtk_event_controller_focus_new()
  gtk_widget_add_controller(drawingArea, focusc)
  discard g_signal_connect_data(focusc, "enter",
    cast[GCallback](onFocusEnter), nil, nil, 0)
  discard g_signal_connect_data(focusc, "leave",
    cast[GCallback](onFocusLeave), nil, nil, 0)
  let click = gtk_gesture_click_new()
  gtk_gesture_single_set_button(click, 0)
  gtk_widget_add_controller(drawingArea, click)
  discard g_signal_connect_data(click, "pressed",
    cast[GCallback](onClickPressed), nil, nil, 0)
  discard g_signal_connect_data(click, "released",
    cast[GCallback](onClickReleased), nil, nil, 0)
  gtk_window_present(win)
  var guard = 0
  while gtk_drawing_area_get_content_width(da) <= 0 and guard < 5000:
    discard g_main_context_iteration(nil, G_FALSE)
    inc guard
  layout.width = max(1, gtk_drawing_area_get_content_width(da).int)
  layout.height = max(1, gtk_drawing_area_get_content_height(da).int)
  let scale = currentScaleFactor()
  layout.scaleX = scale
  layout.scaleY = scale
  layout.uiScale = 100
  recreateBacking(layout.width, layout.height)
  gtk_widget_set_focusable(drawingArea, G_TRUE)
  gtk_widget_grab_focus(drawingArea)
  gtk_im_context_focus_in(imContext)

proc gtkGetWindowLayout(): ScreenLayout =
  let scale = currentScaleFactor()
  ScreenLayout(
    width: if drawingArea != nil: max(1, gtk_widget_get_width(drawingArea).int) else: 0,
    height: if drawingArea != nil: max(1, gtk_widget_get_height(drawingArea).int) else: 0,
    scaleX: scale, scaleY: scale, uiScale: 100)

proc gtkRefresh() =
  if backingSurf != nil:
    cairo_surface_flush(backingSurf)
  if drawingArea != nil:
    gtk_widget_queue_draw(drawingArea)

proc gtkSaveState() =
  ensureBackingCr()
  if backingCr != nil: cairo_save(backingCr)

proc gtkRestoreState() =
  if backingCr != nil: cairo_restore(backingCr)

proc gtkSetClipRect(r: coords.Rect) =
  ensureBackingCr()
  if backingCr == nil: return
  cairo_reset_clip(backingCr)
  cairo_rectangle(backingCr, gdouble(r.x), gdouble(r.y), gdouble(r.w), gdouble(r.h))
  cairo_clip(backingCr)

const
  PangoStyleItalic = 2'i32   ## PANGO_STYLE_ITALIC
  PangoWeightBold = 700'i32  ## PANGO_WEIGHT_BOLD

proc gtkOpenFont(path: string; size: int; style: FontStyles;
                 metrics: var FontMetrics): Font =
  discard FcInit()
  var pat = FcPatternCreate()
  if pat == nil:
    return Font(0)
  if FcPatternAddString(pat, FC_FILE, cstring(path)) == G_FALSE:
    FcPatternDestroy(pat)
    return Font(0)
  discard FcConfigSubstitute(nil, pat, FcMatchPattern)
  FcDefaultSubstitute(pat)
  var fcRes: cint
  let matched = nimedit_fc_font_match(pat, addr fcRes)
  FcPatternDestroy(pat)
  if matched == nil:
    return Font(0)
  let desc = pango_fc_font_description_from_pattern(matched, G_TRUE)
  FcPatternDestroy(matched)
  if desc == nil:
    return Font(0)
  pango_font_description_set_absolute_size(desc, gint(size * PANGO_SCALE))
  # Pango picks the face out of the family, and synthesizes an oblique one
  # when the family has no italic of its own.
  if FontStyle.bold in style:
    pango_font_description_set_weight(desc, PangoWeightBold)
  if FontStyle.italics in style:
    pango_font_description_set_style(desc, PangoStyleItalic)
  let surf = cairo_image_surface_create(0, 8, 8)
  let cr = cairo_create(surf)
  let layout = pango_cairo_create_layout(cr)
  pango_layout_set_font_description(layout, desc)
  pango_layout_set_text(layout, "Mg", -1)
  let pctx = pango_layout_get_context(layout)
  let fmap = pango_context_get_font_map(pctx)
  let font = pango_font_map_load_font(fmap, pctx, desc)
  if font != nil:
    let m = pango_font_get_metrics(font, nil)
    if m != nil:
      metrics.ascent = pango_font_metrics_get_ascent(m) div PANGO_SCALE
      metrics.descent = pango_font_metrics_get_descent(m) div PANGO_SCALE
      metrics.lineHeight = pango_font_metrics_get_height(m) div PANGO_SCALE
      pango_font_metrics_unref(m)
    g_object_unref(font)
  if metrics.lineHeight <= 0:
    var tw, th: gint
    pango_layout_get_pixel_size(layout, addr tw, addr th)
    metrics.lineHeight = th.int
    metrics.ascent = int(th.float64 * 0.75)
    metrics.descent = th.int - metrics.ascent
  g_object_unref_layout(layout)
  cairo_destroy(cr)
  cairo_surface_destroy(surf)
  fonts.add FontSlot(desc: desc, metrics: metrics)
  result = Font(fonts.len)

proc gtkCloseFont(f: Font) =
  let idx = f.int - 1
  if idx >= 0 and idx < fonts.len and fonts[idx].desc != nil:
    pango_font_description_free(fonts[idx].desc)
    fonts[idx].desc = nil

var textSurf, textCr: pointer

proc measuringCr(): pointer =
  ## The back buffer once there is a window. Fonts are measured before one,
  ## and without one by a renderer that draws in a window of its own.
  ensureBackingCr()
  if backingCr != nil: return backingCr
  if textCr == nil:
    textSurf = cairo_image_surface_create(gint(CAIRO_FORMAT_ARGB32), 1, 1)
    textCr = cairo_create(textSurf)
  textCr

proc gtkMeasureText(f: Font; text: string): TextExtent =
  let desc = getDesc(f)
  if desc == nil or text.len == 0:
    return TextExtent()
  let cr = measuringCr()
  let layout = pango_cairo_create_layout(cr)
  pango_layout_set_font_description(layout, desc)
  pango_layout_set_text(layout, cstring(text), -1)
  var w, h: gint
  pango_layout_get_pixel_size(layout, addr w, addr h)
  g_object_unref_layout(layout)
  result = TextExtent(w: w.int, h: h.int)

proc paintText(desc: pointer; x, y: int; text: string;
               fg, bg: screen.Color; size: TextExtent) =
  ## The drawing both entry points below share, once the extent is known --
  ## by measuring, or because the caller said so. A measurement here is a
  ## Pango layout of its own, so the one that is spared is worth sparing.
  cairo_save(backingCr)
  cairo_set_source_rgba(backingCr,
    gdouble(bg.r) / 255.0, gdouble(bg.g) / 255.0, gdouble(bg.b) / 255.0,
    gdouble(bg.a) / 255.0)
  cairo_rectangle(backingCr, gdouble(x), gdouble(y),
                  gdouble(size.w), gdouble(size.h))
  cairo_fill(backingCr)
  let layout = pango_cairo_create_layout(backingCr)
  pango_layout_set_font_description(layout, desc)
  pango_layout_set_text(layout, cstring(text), -1)
  cairo_set_source_rgba(backingCr,
    gdouble(fg.r) / 255.0, gdouble(fg.g) / 255.0, gdouble(fg.b) / 255.0,
    gdouble(fg.a) / 255.0)
  pango_cairo_update_layout(backingCr, layout)
  cairo_move_to(backingCr, gdouble(x), gdouble(y))
  pango_cairo_show_layout(backingCr, layout)
  g_object_unref_layout(layout)
  cairo_restore(backingCr)

proc gtkDrawText(f: Font; x, y: int; text: string; fg, bg: screen.Color): TextExtent =
  ensureBackingCr()
  let desc = getDesc(f)
  if desc == nil or text.len == 0 or backingCr == nil:
    return
  result = gtkMeasureText(f, text)
  paintText(desc, x, y, text, fg, bg, result)

proc gtkDrawMeasuredText(f: Font; x, y: int; text: string;
                         fg, bg: screen.Color; size: TextExtent) =
  ## What the caller measured is what gets drawn: no layout is built here to
  ## ask Pango what it already knows.
  ensureBackingCr()
  let desc = getDesc(f)
  if desc == nil or text.len == 0 or backingCr == nil:
    return
  paintText(desc, x, y, text, fg, bg, size)

proc gtkRenderText(f: Font; text: string; fg: screen.Color;
                   pixels: var seq[uint32]): TextExtent =
  ## Pango draws the run into an ARGB32 surface of its own, which cairo keeps
  ## premultiplied already -- the very pixels `renderText` hands out.
  pixels.setLen 0
  let desc = getDesc(f)
  if desc == nil or text.len == 0:
    return
  let size = gtkMeasureText(f, text)
  if size.w <= 0 or size.h <= 0:
    return
  let surf = cairo_image_surface_create(gint(CAIRO_FORMAT_ARGB32),
    gint(size.w), gint(size.h))
  let cr = cairo_create(surf)
  # Grayscale: subpixel coverage differs per channel, which a texture blended
  # anywhere, over anything, cannot use -- and fontconfig may well ask for it.
  let options = cairo_font_options_create()
  cairo_font_options_set_antialias(options, CAIRO_ANTIALIAS_GRAY)
  cairo_set_font_options(cr, options)
  cairo_font_options_destroy(options)
  let layout = pango_cairo_create_layout(cr)
  pango_layout_set_font_description(layout, desc)
  pango_layout_set_text(layout, cstring(text), -1)
  cairo_set_source_rgba(cr,
    gdouble(fg.r) / 255.0, gdouble(fg.g) / 255.0, gdouble(fg.b) / 255.0,
    gdouble(fg.a) / 255.0)
  cairo_move_to(cr, 0, 0)
  pango_cairo_show_layout(cr, layout)
  g_object_unref_layout(layout)
  cairo_destroy(cr)
  cairo_surface_flush(surf)
  let data = cast[ptr UncheckedArray[uint8]](cairo_image_surface_get_data(surf))
  let stride = cairo_image_surface_get_stride(surf).int
  if data != nil:
    pixels.setLen size.w * size.h
    for y in 0 ..< size.h:
      copyMem(addr pixels[y * size.w], addr data[y * stride], size.w * 4)
    result = size
  cairo_surface_destroy(surf)

proc gtkGetFontMetrics(f: Font): FontMetrics =
  let idx = f.int - 1
  if idx >= 0 and idx < fonts.len: fonts[idx].metrics
  else: FontMetrics()

proc gtkFillRect(r: coords.Rect; color: screen.Color) =
  ensureBackingCr()
  if backingCr == nil: return
  cairo_save(backingCr)
  cairo_set_source_rgba(backingCr,
    gdouble(color.r) / 255.0, gdouble(color.g) / 255.0, gdouble(color.b) / 255.0,
    gdouble(color.a) / 255.0)
  cairo_rectangle(backingCr, gdouble(r.x), gdouble(r.y), gdouble(r.w), gdouble(r.h))
  cairo_fill(backingCr)
  cairo_restore(backingCr)

proc gtkDrawLine(x1, y1, x2, y2: int; color: screen.Color) =
  ensureBackingCr()
  if backingCr == nil: return
  cairo_save(backingCr)
  cairo_set_source_rgba(backingCr,
    gdouble(color.r) / 255.0, gdouble(color.g) / 255.0, gdouble(color.b) / 255.0,
    gdouble(color.a) / 255.0)
  cairo_set_line_width(backingCr, 1)
  cairo_move_to(backingCr, gdouble(x1), gdouble(y1))
  cairo_line_to(backingCr, gdouble(x2), gdouble(y2))
  cairo_stroke(backingCr)
  cairo_restore(backingCr)

proc gtkDrawPoint(x, y: int; color: screen.Color) =
  gtkFillRect(rect(x, y, 1, 1), color)

proc gtkPutRGBA(pixels: ptr UncheckedArray[uint32]; w, h: int;
                dst: coords.Rect; scaleImage: bool; format: RGBAFormat): bool =
  ## This driver decodes no pictures, so it fills in none of the image
  ## relays. What it can do is take finished pixels from whoever does.
  ensureBackingCr()
  if backingCr == nil or pixels == nil: return false
  if w <= 0 or h <= 0 or dst.w <= 0 or dst.h <= 0: return false
  # No copy: cairo reads the caller's rows straight through, and it has read
  # all of them by the time `cairo_paint` returns -- which is before this
  # does, and so before the caller may touch them again.
  let surf = cairo_image_surface_create_for_data(cast[pointer](pixels),
    gint(if format == RGBAFormat.argbPremultiplied: CAIRO_FORMAT_ARGB32 else: CAIRO_FORMAT_RGB24), gint(w), gint(h), gint(w * 4))
  if surf == nil: return false
  if scaleImage:
    drawCairoRGBA(backingCr, surf, w.cint, h.cint, dst.x.cint, dst.y.cint,
                  dst.w.cint, dst.h.cint)
  else:
    # Preserve the clipping-only behavior of the original blit relay.
    cairo_save(backingCr)
    cairo_rectangle(backingCr, gdouble(dst.x), gdouble(dst.y),
                    gdouble(min(w, dst.w)), gdouble(min(h, dst.h)))
    cairo_clip(backingCr)
    cairo_set_source_surface(backingCr, surf, gdouble(dst.x), gdouble(dst.y))
    cairo_paint(backingCr)
    cairo_restore(backingCr)
  cairo_surface_destroy(surf)
  result = true

proc gtkBlitRGBA(pixels: ptr UncheckedArray[uint32]; w, h: int;
                 dst: coords.Rect; format: RGBAFormat): bool =
  gtkPutRGBA(pixels, w, h, dst, false, format)

proc gtkDrawRGBA(pixels: ptr UncheckedArray[uint32]; w, h: int;
                 dst: coords.Rect; format: RGBAFormat): bool =
  gtkPutRGBA(pixels, w, h, dst, true, format)

proc gtkSetCursor(c: CursorKind) =
  if drawingArea == nil: return
  let name = case c
    of curDefault, curArrow: "default"
    of curIbeam: "text"
    of curWait: "wait"
    of curCrosshair: "crosshair"
    of curHand: "pointer"
    of curSizeNS: "ns-resize"
    of curSizeWE: "ew-resize"
    of curSizeNWSE: "nwse-resize"
    of curSizeNESW: "nesw-resize"
    of curMove: "move"
  let cur = gdk_cursor_new_from_name(cstring(name), nil)
  if cur != nil:
    gtk_widget_set_cursor(drawingArea, cur)
    g_object_unref(cur)

proc gtkSetWindowTitle(title: string) =
  if win != nil:
    gtk_window_set_title(win, cstring(title))

# --- Input hooks ---

proc pumpGtk() =
  while g_main_context_iteration(nil, G_FALSE) != G_FALSE:
    discard

proc gtkPollEvent(e: var Event; flags: set[InputFlag]): bool =
  pumpGtk()
  if eventQueue.len > 0:
    e = eventQueue[0]
    eventQueue.delete(0)
    return true
  false

proc gtkWaitEvent(e: var Event; timeoutMs: int;
                  flags: set[InputFlag]): bool =
  # Return already-queued events before pumping the GTK main context again;
  # otherwise every frame drains more pointer-motion events into eventQueue
  # and input lags behind. Matches x11/winapi waitEvent ordering.
  if eventQueue.len > 0:
    e = eventQueue[0]
    eventQueue.delete(0)
    return true
  if gtkPollEvent(e, flags):
    return true
  if takeInterrupt():
    return false
  if timeoutMs < 0:
    while true:
      # g_main_context_wakeup (interruptWaitEvent) ends a blocking iteration.
      discard g_main_context_iteration(nil, G_TRUE)
      if gtkPollEvent(e, flags):
        return true
      if takeInterrupt():
        return false
  elif timeoutMs == 0:
    return false
  else:
    # (GLib's own wait, a timer of its own ending it: no waking every few
    # milliseconds to look)
    let t0 = g_get_monotonic_time() div 1000
    var due = false
    let tag = g_timeout_add(cuint(timeoutMs), proc (data: pointer): gboolean {.cdecl.} =
      cast[ptr bool](data)[] = true
      G_FALSE, addr due)
    while not due and g_get_monotonic_time() div 1000 - t0 < timeoutMs + 50:
      discard g_main_context_iteration(nil, G_TRUE)
      if gtkPollEvent(e, flags):
        if not due: discard g_source_remove(tag)
        return true
      if takeInterrupt():
        # (g_main_context_wakeup, interruptWaitEvent, ended the iteration)
        if not due: discard g_source_remove(tag)
        return false
    if not due: discard g_source_remove(tag)
    return gtkPollEvent(e, flags)

proc gtkInterruptWaitEvent() {.gcsafe.} =
  # Thread-safe; wakes the default context out of a blocking iteration.
  if raiseInterrupt(): g_main_context_wakeup(nil)

proc gtkGetClipboardText(): string =
  readClipboardSync()

proc gtkPutClipboardText(text: string) =
  let disp = gdk_display_get_default()
  if disp == nil: return
  let clip = gdk_display_get_clipboard(disp)
  if clip != nil:
    gdk_clipboard_set_text(clip, cstring(text))

proc gtkGetTicks(): int =
  int(g_get_monotonic_time() div 1000)

proc gtkDelay(ms: int) =
  g_usleep(culong(ms) * 1000)

proc gtkQuitRequest() =
  if win != nil:
    gtk_window_destroy(win)
    win = nil
    drawingArea = nil
  if backingCr != nil:
    cairo_destroy(backingCr)
    backingCr = nil
  if backingSurf != nil:
    cairo_surface_destroy(backingSurf)
    backingSurf = nil
  if imContext != nil:
    g_object_unref(imContext)
    imContext = nil

# ---- the GPU renderer (0.99.3) ------------------------------------------------------------------
# As the Wayland driver's: the kit's GPU renderer draws with OpenGL ES (EGL with no window) into a
# framebuffer of its own (`gpuread`); what changed is read into the surface GTK paints.

proc gtkGpuStart(): bool =
  backingSurf != nil and gpuReadStart(backingPixW, backingPixH)

proc gtkGpuReady(): bool =
  ## (before each frame: the framebuffer at the surface's size, bound -- the kit's "screen")
  gpuReadOn() and backingSurf != nil and gpuReadReady(backingPixW, backingPixH)

proc gtkGpuShow(rects: openArray[Rect]): bool =
  ## (the frame drawn: the parts that changed -- all of it, none given -- read into the surface,
  ## opaque, and painted)
  if not gpuReadOn() or backingSurf == nil: return false
  if gpuReadSize().w != backingPixW or gpuReadSize().h != backingPixH: return true
  cairo_surface_flush(backingSurf)
  let px = cast[ptr UncheckedArray[uint32]](cairo_image_surface_get_data(backingSurf))
  let stride = int(cairo_image_surface_get_stride(backingSurf)) div 4
  for r in gpuReadInto(px, stride, rects):
    for y in r.y ..< r.y + r.h:
      for x in r.x ..< r.x + r.w: px[y * stride + x] = px[y * stride + x] or 0xFF000000'u32
  cairo_surface_mark_dirty(backingSurf)
  if drawingArea != nil: gtk_widget_queue_draw(drawingArea)
  true

proc initGtk4Driver*() =
  gpuRelays = GpuRelays(
    startGpu: gtkGpuStart, stopGpu: gpuReadStop,
    swapGpu: proc (): bool = gtkGpuShow([]),
    swapGpuDamage: proc (rects: openArray[Rect]): bool = gtkGpuShow(rects),
    gpuProc: gpuReadProc,
    gpuIsEs: proc (): bool = true,
    gpuGeneration: proc (): int = 0,
    gpuReady: gtkGpuReady,
    gpuBufferAge: gpuReadAge)
  windowRelays = WindowRelays(
    createWindow: gtkCreateWindow, getWindowLayout: gtkGetWindowLayout,
    refresh: gtkRefresh,
    saveState: gtkSaveState, restoreState: gtkRestoreState,
    setClipRect: gtkSetClipRect, setCursor: gtkSetCursor,
    setWindowTitle: gtkSetWindowTitle)
  fontRelays = FontRelays(
    openFont: gtkOpenFont, closeFont: gtkCloseFont,
    getFontMetrics: gtkGetFontMetrics, measureText: gtkMeasureText,
    drawText: gtkDrawText, drawMeasuredText: gtkDrawMeasuredText,
    renderText: gtkRenderText)
  drawRelays = DrawRelays(
    fillRect: gtkFillRect, drawLine: gtkDrawLine, drawPoint: gtkDrawPoint,
    blitRGBA: gtkBlitRGBA, drawRGBA: gtkDrawRGBA)
  inputRelays = InputRelays(
    pollEvent: gtkPollEvent, waitEvent: gtkWaitEvent,
    interruptWaitEvent: gtkInterruptWaitEvent,
    getTicks: gtkGetTicks, sleep: gtkDelay,
    shutdown: gtkQuitRequest)
  clipboardRelays = ClipboardRelays(
    getText: gtkGetClipboardText, putText: gtkPutClipboardText,
    getImage: gtkGetClipboardImage, putImage: gtkPutClipboardImage)
  frameRelays = FrameRelays(
    setSystemFrame: gtkSetSystemFrame, dragWindow: gtkDragWindow,
    setMaximized: gtkSetMaximized, maximized: gtkMaximized, active: gtkActive,
    setFullScreen: gtkSetFullScreen, setResizable: gtkSetResizable)
  systemRelays.minimize = proc (): bool =
    if win == nil: return false
    gtk_window_minimize(win)
    true
