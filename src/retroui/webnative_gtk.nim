## (included by webnative) Linux and BSD: WebKitGTK, loaded when the first
## page is shown. GTK runs in a thread of its own with its own connection to
## the X server; each page is a GTK window of WebKit's put inside the app's
## window (reparented) where the widget is. The app's thread sends it orders
## (`g_idle_add`, which GTK's thread runs) and reads what it reports under a
## lock: nothing of GTK is touched from the app's thread.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[locks, dynlib, os, osproc, streams, tables, exitprocs, times]
import threadstart
from std/unicode import runes, toUTF8
from std/posix import exitnow, kill, Pid, SIGTERM
import uirelays/drivers/x11_driver
import uirelays/drivers/keysyms   # (0.99.33: a page's key as the kit's: `webAppKeys`)

proc c_atexit(f: proc () {.noconv.}): cint {.importc: "atexit", header: "<stdlib.h>".}

var teardownSkipped = false

proc skipWebKitTeardown() {.noconv.} =
  ## (WebKitGTK's own teardown at the program's end runs on the program's
  ## main thread, not on the thread WebKit lives on, and stops the program
  ## with SIGABRT once a video played too: the program ends here, its work
  ## done, with its own exit code)
  try:
    flushFile(stdout)
    flushFile(stderr)
  except IOError: discard
  exitnow(cint(getProgramResult()))

type
  GtkCmdKind = enum gcCut, gcShow, gcHide, gcClose, gcNav, gcRun, gcAllow, gcQuit, gcPermit, gcClear,
                    gcBlock, gcSnap, gcMute, gcAutoplay, gcFocus, gcFrame, gcInput, gcSleep, gcAgent
  GtkCmd = object
    kind: GtkCmdKind
    key: string
    x, y, w, h: int
    parent: uint
    text: string
    start: string             ## (gcShow: the page's start script, for a view made now)
    nav: WebNav
    hosts: seq[string]
    zoom: float
    permit: set[WebPermission]
    input: WebInput           ## (gcInput)
    holes: seq[Rect]          ## (gcCut)
  GtkView = object
    win, wv, ucm: pointer
    xid: culong
    loaded: string
    hosts: seq[string]
    zoom: float
    permit: set[WebPermission]
    framed: bool              ## (0.99.19) in an off-screen window: its pictures drawn in the app's frame
    fw, fh: int               ## ... its size
  GCallback = proc () {.cdecl.}

var
  gtkLock: Lock
  gtkCmds: seq[GtkCmd]                       # (under the lock)
  gtkShared: Table[string, WebNativeState]   # (under the lock)
  gtkState = 0                               # 0 not started, 1 starting, 2 ready, -1 none,
                                             # 3 ended
  gtkThread: Thread[void]
  gtkViews: Table[string, GtkView]           # (GTK's thread only)
  gtkKeyOf: Table[pointer, string]           # (GTK's thread only) a view's or manager's key
  gtkXDpy: pointer                           # (GTK's thread only) GTK's X connection
  gtkDownloads: Table[pointer, string]       # (GTK's thread only) a download's page
  gtkPermits: Table[string, set[WebPermission]]   # (under the lock) what the app allows
  gtkAgents: Table[string, string]           # (under the lock; 0.99.61) what each page's view calls itself
  gtkOwnAgent: string                        # (under the lock) what WebKitGTK calls itself, once asked
  gtkFilter: pointer                         # (GTK's thread only) the block list, compiled
  gtkBlockSent = 0                           # (the app's thread) the block list given GTK
  gtkFrames: Table[string, tuple[pic: Bitmap; ver: int]]   # (under the lock, 0.99.19) a framed
                                             # page's newest picture
  gtkFramesNew: int                          # (under the lock) pictures made, all pages
  gtkCapture: seq[string]                    # (GTK's thread only) pages drawn into: their pictures next
  gtkSeen: Table[string, int]                # (the app's thread) the picture of each page taken last

  # GTK, GDK, GLib, GObject
  gtk_init_check: proc (argc, argv: pointer): cint {.cdecl, gcsafe.}
  gtk_main: proc () {.cdecl, gcsafe.}
  gtk_main_quit: proc () {.cdecl, gcsafe.}
  gtk_window_new: proc (kind: cint): pointer {.cdecl, gcsafe.}
  gtk_window_set_default_size: proc (w: pointer; width, height: cint) {.cdecl, gcsafe.}
  gtk_window_move: proc (w: pointer; x, y: cint) {.cdecl, gcsafe.}
  gtk_window_resize: proc (w: pointer; width, height: cint) {.cdecl, gcsafe.}
  gtk_container_add: proc (c, w: pointer) {.cdecl, gcsafe.}
  gtk_widget_show_all: proc (w: pointer) {.cdecl, gcsafe.}
  gtk_widget_show: proc (w: pointer) {.cdecl, gcsafe.}
  gtk_widget_hide: proc (w: pointer) {.cdecl, gcsafe.}
  gtk_widget_destroy: proc (w: pointer) {.cdecl, gcsafe.}
  gtk_widget_grab_focus: proc (w: pointer) {.cdecl, gcsafe.}
  gtk_widget_get_window: proc (w: pointer): pointer {.cdecl, gcsafe.}
  gdk_x11_window_get_xid: proc (w: pointer): culong {.cdecl, gcsafe.}
  gdk_display_get_default: proc (): pointer {.cdecl, gcsafe.}
  gdk_x11_display_get_xdisplay: proc (d: pointer): pointer {.cdecl, gcsafe.}
  g_idle_add: proc (f: proc (data: pointer): cint {.cdecl, gcsafe.}; data: pointer): cuint {.cdecl, gcsafe.}
  g_free: proc (p: pointer) {.cdecl, gcsafe.}
  g_signal_connect_data: proc (inst: pointer; signal: cstring; handler: GCallback;
                               data, destroy: pointer; flags: cint): culong {.cdecl, gcsafe.}
  XReparentWindow: proc (dpy: pointer; w, parent: culong; x, y: cint): cint {.cdecl, gcsafe.}
  XSetInputFocus: proc (dpy: pointer; w: culong; revert: cint; time: culong): cint {.cdecl, gcsafe.}
  XFlush: proc (dpy: pointer): cint {.cdecl, gcsafe.}
  # (0.99.48: the window's shape, its holes)
  XShapeCombineRectangles: proc (dpy: pointer; w: culong; kind, x, y: cint; rects: pointer; n, op,
                                 order: cint) {.cdecl, gcsafe.}
  XShapeCombineMask: proc (dpy: pointer; w: culong; kind, x, y: cint; mask: culong; op: cint) {.cdecl, gcsafe.}
  # (0.99.19) a page in an off-screen window, its pictures and the input made for it
  gtk_offscreen_window_new: proc (): pointer {.cdecl, gcsafe.}
  gtk_offscreen_window_get_pixbuf: proc (w: pointer): pointer {.cdecl, gcsafe.}
  gdk_pixbuf_get_pixels: proc (p: pointer): ptr UncheckedArray[uint8] {.cdecl, gcsafe.}
  gdk_pixbuf_get_rowstride: proc (p: pointer): cint {.cdecl, gcsafe.}
  gdk_pixbuf_get_n_channels: proc (p: pointer): cint {.cdecl, gcsafe.}
  gdk_pixbuf_get_width: proc (p: pointer): cint {.cdecl, gcsafe.}
  gdk_pixbuf_get_height: proc (p: pointer): cint {.cdecl, gcsafe.}
  gdk_event_new: proc (kind: cint): pointer {.cdecl, gcsafe.}
  gdk_event_free: proc (e: pointer) {.cdecl, gcsafe.}
  gdk_event_set_device: proc (e, d: pointer) {.cdecl, gcsafe.}
  gdk_display_get_default_seat: proc (d: pointer): pointer {.cdecl, gcsafe.}
  gdk_seat_get_pointer: proc (s: pointer): pointer {.cdecl, gcsafe.}
  gdk_seat_get_keyboard: proc (s: pointer): pointer {.cdecl, gcsafe.}
  gdk_unicode_to_keyval: proc (c: uint32): cuint {.cdecl, gcsafe.}
  gdk_keymap_get_for_display: proc (d: pointer): pointer {.cdecl, gcsafe.}
  gdk_keymap_get_entries_for_keyval: proc (m: pointer; keyval: cuint; keys: ptr pointer;
                                           n: ptr cint): cint {.cdecl, gcsafe.}
  gtk_main_do_event: proc (e: pointer) {.cdecl, gcsafe.}
  gtk_widget_send_focus_change: proc (w, e: pointer): cint {.cdecl, gcsafe.}
  g_object_ref: proc (o: pointer): pointer {.cdecl, gcsafe.}
  g_get_monotonic_time: proc (): int64 {.cdecl, gcsafe.}
  gdk_x11_display_error_trap_push: proc (d: pointer) {.cdecl, gcsafe.}
  gdk_x11_display_error_trap_pop_ignored: proc (d: pointer) {.cdecl, gcsafe.}
  # WebKit
  webkit_user_content_manager_new: proc (): pointer {.cdecl, gcsafe.}
  webkit_user_content_manager_register_script_message_handler: proc (m: pointer; name: cstring): cint {.cdecl, gcsafe.}
  webkit_user_script_new: proc (src: cstring; frames, time: cint; allow, deny: pointer): pointer {.cdecl, gcsafe.}
  webkit_user_content_manager_add_script: proc (m, s: pointer) {.cdecl, gcsafe.}
  webkit_user_script_unref: proc (s: pointer) {.cdecl, gcsafe.}
  webkit_web_view_new_with_user_content_manager: proc (m: pointer): pointer {.cdecl, gcsafe.}
  webkit_web_view_get_settings: proc (v: pointer): pointer {.cdecl, gcsafe.}
  webkit_settings_set_enable_developer_extras: proc (s: pointer; on: cint) {.cdecl, gcsafe.}
  webkit_settings_set_media_playback_requires_user_gesture: proc (s: pointer; on: cint) {.cdecl, gcsafe.}
  webkit_settings_set_user_agent: proc (s: pointer; name: cstring) {.cdecl, gcsafe.}
  webkit_settings_get_user_agent: proc (s: pointer): cstring {.cdecl, gcsafe.}
  webkit_settings_new: proc (): pointer {.cdecl, gcsafe.}
  webkit_web_view_set_is_muted: proc (v: pointer; on: cint) {.cdecl, gcsafe.}   # (2.30 and later)
  webkit_web_view_load_uri: proc (v: pointer; uri: cstring) {.cdecl, gcsafe.}
  webkit_web_view_load_html: proc (v: pointer; html, base: cstring) {.cdecl, gcsafe.}
  webkit_web_view_get_uri: proc (v: pointer): cstring {.cdecl, gcsafe.}
  webkit_web_view_get_title: proc (v: pointer): cstring {.cdecl, gcsafe.}
  webkit_web_view_get_estimated_load_progress: proc (v: pointer): cdouble {.cdecl, gcsafe.}
  webkit_web_view_can_go_back: proc (v: pointer): cint {.cdecl, gcsafe.}
  webkit_web_view_can_go_forward: proc (v: pointer): cint {.cdecl, gcsafe.}
  webkit_web_view_go_back: proc (v: pointer) {.cdecl, gcsafe.}
  webkit_web_view_go_forward: proc (v: pointer) {.cdecl, gcsafe.}
  webkit_web_view_reload: proc (v: pointer) {.cdecl, gcsafe.}
  webkit_web_view_stop_loading: proc (v: pointer) {.cdecl, gcsafe.}
  webkit_web_view_set_zoom_level: proc (v: pointer; z: cdouble) {.cdecl, gcsafe.}
  webkit_web_view_evaluate_javascript: proc (v: pointer; js: cstring; length: int;
      world, source, cancel, cb, data: pointer) {.cdecl, gcsafe.}
  webkit_web_view_run_javascript: proc (v: pointer; js: cstring; cancel, cb, data: pointer) {.cdecl, gcsafe.}
  webkit_navigation_policy_decision_get_navigation_action: proc (d: pointer): pointer {.cdecl, gcsafe.}
  webkit_navigation_action_get_request: proc (a: pointer): pointer {.cdecl, gcsafe.}
  webkit_uri_request_get_uri: proc (r: pointer): cstring {.cdecl, gcsafe.}
  webkit_policy_decision_ignore: proc (d: pointer) {.cdecl, gcsafe.}
  webkit_javascript_result_get_js_value: proc (r: pointer): pointer {.cdecl, gcsafe.}
  jsc_value_to_string: proc (v: pointer): cstring {.cdecl, gcsafe.}
  # pictures of a page (WebKit draws them: X11, XWayland, any scale)
  webkit_web_view_get_snapshot: proc (v: pointer; region, options: cint; cancel, cb, data: pointer) {.cdecl, gcsafe.}
  # (0.99.33: a page asleep -- its history and place kept, its view and its process let go)
  webkit_web_view_get_session_state: proc (v: pointer): pointer {.cdecl, gcsafe.}
  webkit_web_view_restore_session_state: proc (v, state: pointer) {.cdecl, gcsafe.}
  webkit_web_view_session_state_unref: proc (state: pointer) {.cdecl, gcsafe.}
  webkit_web_view_get_back_forward_list: proc (v: pointer): pointer {.cdecl, gcsafe.}
  webkit_back_forward_list_get_current_item: proc (list: pointer): pointer {.cdecl, gcsafe.}
  webkit_web_view_go_to_back_forward_list_item: proc (v, item: pointer) {.cdecl, gcsafe.}
  webkit_web_view_get_snapshot_finish: proc (v, res: pointer; err: ptr pointer): pointer {.cdecl, gcsafe.}
  cairo_surface_flush: proc (s: pointer) {.cdecl, gcsafe.}
  cairo_surface_destroy: proc (s: pointer) {.cdecl, gcsafe.}
  cairo_image_surface_get_data: proc (s: pointer): ptr UncheckedArray[uint8] {.cdecl, gcsafe.}
  cairo_image_surface_get_width: proc (s: pointer): cint {.cdecl, gcsafe.}
  cairo_image_surface_get_height: proc (s: pointer): cint {.cdecl, gcsafe.}
  cairo_image_surface_get_stride: proc (s: pointer): cint {.cdecl, gcsafe.}
  # the app's own address (app://local/...)
  g_malloc: proc (n: csize_t): pointer {.cdecl, gcsafe.}
  g_object_unref: proc (o: pointer) {.cdecl, gcsafe.}
  g_object_new: proc (t: csize_t; first: cstring): pointer {.cdecl, varargs, gcsafe.}
  webkit_web_view_get_type: proc (): csize_t {.cdecl, gcsafe.}
  g_quark_from_static_string: proc (s: cstring): uint32 {.cdecl, gcsafe.}
  g_error_new_literal: proc (domain: uint32; code: cint; msg: cstring): pointer {.cdecl, gcsafe.}
  g_error_free: proc (e: pointer) {.cdecl, gcsafe.}
  g_memory_input_stream_new_from_data: proc (data: pointer; n: int; free: pointer): pointer {.cdecl, gcsafe.}
  g_type_check_instance_is_a: proc (inst: pointer; t: csize_t): cint {.cdecl, gcsafe.}
  webkit_web_context_get_default: proc (): pointer {.cdecl, gcsafe.}
  webkit_web_context_prewarm: proc (ctx: pointer) {.cdecl, gcsafe.}    # (0.99.35; 2.24 and later)
  webkit_web_context_get_website_data_manager: proc (c: pointer): pointer {.cdecl, gcsafe.}
  webkit_website_data_manager_clear: proc (m: pointer; types: cint; timespan: int64;
      cancel, cb, data: pointer) {.cdecl, gcsafe.}
  malloc_trim: proc (pad: csize_t): cint {.cdecl, gcsafe.}    # (0.99.42; glibc's, not musl's)
  # the block list (2.24 and later): WebKit's content rules, compiled once
  g_bytes_new: proc (data: pointer; n: csize_t): pointer {.cdecl, gcsafe.}
  g_bytes_unref: proc (b: pointer) {.cdecl, gcsafe.}
  webkit_user_content_filter_store_new: proc (path: cstring): pointer {.cdecl, gcsafe.}
  webkit_user_content_filter_store_save: proc (st: pointer; id: cstring; source: pointer;
      cancel, cb, data: pointer) {.cdecl, gcsafe.}
  webkit_user_content_filter_store_save_finish: proc (st, res: pointer; err: ptr pointer): pointer {.cdecl, gcsafe.}
  webkit_user_content_manager_add_filter: proc (m, f: pointer) {.cdecl, gcsafe.}
  webkit_user_content_manager_remove_all_filters: proc (m: pointer) {.cdecl, gcsafe.}
  webkit_user_content_filter_unref: proc (f: pointer) {.cdecl, gcsafe.}
  webkit_web_context_register_uri_scheme: proc (c: pointer; scheme: cstring; cb, data, destroy: pointer) {.cdecl, gcsafe.}
  webkit_web_context_get_security_manager: proc (c: pointer): pointer {.cdecl, gcsafe.}
  webkit_security_manager_register_uri_scheme_as_secure: proc (m: pointer; s: cstring) {.cdecl, gcsafe.}
  webkit_security_manager_register_uri_scheme_as_cors_enabled: proc (m: pointer; s: cstring) {.cdecl, gcsafe.}
  webkit_uri_scheme_request_get_path: proc (r: pointer): cstring {.cdecl, gcsafe.}
  webkit_uri_scheme_request_finish: proc (r, stream: pointer; n: int64; mime: cstring) {.cdecl, gcsafe.}
  webkit_uri_scheme_request_finish_error: proc (r, err: pointer) {.cdecl, gcsafe.}
  # what a page asks to use
  webkit_permission_request_allow: proc (r: pointer) {.cdecl, gcsafe.}
  webkit_permission_request_deny: proc (r: pointer) {.cdecl, gcsafe.}
  webkit_user_media_permission_request_get_type: proc (): csize_t {.cdecl, gcsafe.}
  webkit_geolocation_permission_request_get_type: proc (): csize_t {.cdecl, gcsafe.}
  webkit_notification_permission_request_get_type: proc (): csize_t {.cdecl, gcsafe.}
  webkit_user_media_permission_is_for_audio_device: proc (r: pointer): cint {.cdecl, gcsafe.}
  webkit_user_media_permission_is_for_video_device: proc (r: pointer): cint {.cdecl, gcsafe.}
  # printing, downloads
  webkit_print_operation_new: proc (v: pointer): pointer {.cdecl, gcsafe.}
  webkit_print_operation_run_dialog: proc (op, parent: pointer): cint {.cdecl, gcsafe.}
  webkit_download_get_request: proc (d: pointer): pointer {.cdecl, gcsafe.}
  webkit_download_get_web_view: proc (d: pointer): pointer {.cdecl, gcsafe.}
  webkit_download_set_destination: proc (d: pointer; uri: cstring) {.cdecl, gcsafe.}
  webkit_download_get_estimated_progress: proc (d: pointer): cdouble {.cdecl, gcsafe.}
  webkit_response_policy_decision_is_mime_type_supported: proc (d: pointer): cint {.cdecl, gcsafe.}
  webkit_policy_decision_download: proc (d: pointer) {.cdecl, gcsafe.}

initLock gtkLock

const
  GtkWindowPopup = 1.cint
  InjectTopFrame = 1.cint
  InjectAtStart = 0.cint
  PolicyNavigation = 0.cint
  PolicyNewWindow = 1.cint
  PolicyResponse = 2.cint
  RevertToParent = 2.cint

proc loadGtk(): bool =
  ## GTK 3, WebKitGTK and the libraries they come with; false when one is
  ## not on this system.
  template lib(names: openArray[string]): LibHandle =
    var h: LibHandle = nil
    for n in names:
      h = loadLib(n)
      if h != nil: break
    if h == nil: return false
    h
  template get(h: LibHandle; v: untyped; name: string; needed = true) =
    v = cast[typeof(v)](h.symAddr(name))
    if v == nil and needed: return false
  let gtk = lib(["libgtk-3.so.0", "libgtk-3.so"])
  let gdk = lib(["libgdk-3.so.0", "libgdk-3.so"])
  let glib = lib(["libglib-2.0.so.0", "libglib-2.0.so"])
  let gobj = lib(["libgobject-2.0.so.0", "libgobject-2.0.so"])
  let x11 = lib(["libX11.so.6", "libX11.so"])
  let wk = lib(["libwebkit2gtk-4.1.so.0", "libwebkit2gtk-4.1.so", "libwebkit2gtk-4.0.so.37",
                 "libwebkit2gtk-4.0.so"])
  gtk.get(gtk_init_check, "gtk_init_check")
  gtk.get(gtk_main, "gtk_main")
  gtk.get(gtk_main_quit, "gtk_main_quit")
  gtk.get(gtk_window_new, "gtk_window_new")
  gtk.get(gtk_window_set_default_size, "gtk_window_set_default_size")
  gtk.get(gtk_window_move, "gtk_window_move")
  gtk.get(gtk_window_resize, "gtk_window_resize")
  gtk.get(gtk_container_add, "gtk_container_add")
  gtk.get(gtk_widget_show_all, "gtk_widget_show_all")
  gtk.get(gtk_widget_show, "gtk_widget_show")
  gtk.get(gtk_widget_hide, "gtk_widget_hide")
  gtk.get(gtk_widget_destroy, "gtk_widget_destroy")
  gtk.get(gtk_widget_grab_focus, "gtk_widget_grab_focus")
  gtk.get(gtk_widget_get_window, "gtk_widget_get_window")
  gdk.get(gdk_x11_window_get_xid, "gdk_x11_window_get_xid")
  gdk.get(gdk_display_get_default, "gdk_display_get_default")
  gdk.get(gdk_x11_display_get_xdisplay, "gdk_x11_display_get_xdisplay")
  glib.get(g_idle_add, "g_idle_add")
  glib.get(g_free, "g_free")
  gobj.get(g_signal_connect_data, "g_signal_connect_data")
  x11.get(XReparentWindow, "XReparentWindow")
  x11.get(XSetInputFocus, "XSetInputFocus")
  x11.get(XFlush, "XFlush")
  let xext = loadLib("libXext.so.6")
  if xext != nil:
    xext.get(XShapeCombineRectangles, "XShapeCombineRectangles", false)
    xext.get(XShapeCombineMask, "XShapeCombineMask", false)
  # (0.99.19: pages drawn in the app's frame -- each of these, or none)
  gtk.get(gtk_offscreen_window_new, "gtk_offscreen_window_new", false)
  gtk.get(gtk_offscreen_window_get_pixbuf, "gtk_offscreen_window_get_pixbuf", false)
  gtk.get(gtk_main_do_event, "gtk_main_do_event", false)
  gtk.get(gtk_widget_send_focus_change, "gtk_widget_send_focus_change", false)
  gdk.get(gdk_event_new, "gdk_event_new", false)
  gdk.get(gdk_event_free, "gdk_event_free", false)
  gdk.get(gdk_event_set_device, "gdk_event_set_device", false)
  gdk.get(gdk_display_get_default_seat, "gdk_display_get_default_seat", false)
  gdk.get(gdk_seat_get_pointer, "gdk_seat_get_pointer", false)
  gdk.get(gdk_seat_get_keyboard, "gdk_seat_get_keyboard", false)
  gdk.get(gdk_unicode_to_keyval, "gdk_unicode_to_keyval", false)
  gdk.get(gdk_keymap_get_for_display, "gdk_keymap_get_for_display", false)
  gdk.get(gdk_keymap_get_entries_for_keyval, "gdk_keymap_get_entries_for_keyval", false)
  glib.get(g_get_monotonic_time, "g_get_monotonic_time", false)
  gdk.get(gdk_x11_display_error_trap_push, "gdk_x11_display_error_trap_push", false)
  gdk.get(gdk_x11_display_error_trap_pop_ignored, "gdk_x11_display_error_trap_pop_ignored", false)
  let pixbuf = loadLib("libgdk_pixbuf-2.0.so.0")
  if pixbuf != nil:
    pixbuf.get(gdk_pixbuf_get_pixels, "gdk_pixbuf_get_pixels", false)
    pixbuf.get(gdk_pixbuf_get_rowstride, "gdk_pixbuf_get_rowstride", false)
    pixbuf.get(gdk_pixbuf_get_n_channels, "gdk_pixbuf_get_n_channels", false)
    pixbuf.get(gdk_pixbuf_get_width, "gdk_pixbuf_get_width", false)
    pixbuf.get(gdk_pixbuf_get_height, "gdk_pixbuf_get_height", false)
  wk.get(webkit_web_view_get_snapshot, "webkit_web_view_get_snapshot", false)
  wk.get(webkit_web_view_get_snapshot_finish, "webkit_web_view_get_snapshot_finish", false)
  let libc = loadLib("libc.so.6")
  if libc != nil: libc.get(malloc_trim, "malloc_trim", false)
  let cairo = loadLib("libcairo.so.2")
  if cairo != nil:
    cairo.get(cairo_surface_flush, "cairo_surface_flush", false)
    cairo.get(cairo_surface_destroy, "cairo_surface_destroy", false)
    cairo.get(cairo_image_surface_get_data, "cairo_image_surface_get_data", false)
    cairo.get(cairo_image_surface_get_width, "cairo_image_surface_get_width", false)
    cairo.get(cairo_image_surface_get_height, "cairo_image_surface_get_height", false)
    cairo.get(cairo_image_surface_get_stride, "cairo_image_surface_get_stride", false)
  let gio = lib(["libgio-2.0.so.0", "libgio-2.0.so"])
  glib.get(g_malloc, "g_malloc")
  glib.get(g_quark_from_static_string, "g_quark_from_static_string")
  glib.get(g_error_new_literal, "g_error_new_literal")
  glib.get(g_error_free, "g_error_free")
  gobj.get(g_object_unref, "g_object_unref")
  gobj.get(g_object_new, "g_object_new", false)
  gobj.get(g_object_ref, "g_object_ref", false)
  gobj.get(g_type_check_instance_is_a, "g_type_check_instance_is_a")
  gio.get(g_memory_input_stream_new_from_data, "g_memory_input_stream_new_from_data")
  glib.get(g_bytes_new, "g_bytes_new")
  glib.get(g_bytes_unref, "g_bytes_unref")
  wk.get(webkit_user_content_filter_store_new, "webkit_user_content_filter_store_new", false)
  wk.get(webkit_user_content_filter_store_save, "webkit_user_content_filter_store_save", false)
  wk.get(webkit_user_content_filter_store_save_finish, "webkit_user_content_filter_store_save_finish", false)
  wk.get(webkit_user_content_manager_add_filter, "webkit_user_content_manager_add_filter", false)
  wk.get(webkit_user_content_manager_remove_all_filters,
         "webkit_user_content_manager_remove_all_filters", false)
  wk.get(webkit_user_content_filter_unref, "webkit_user_content_filter_unref", false)
  wk.get(webkit_user_content_manager_new, "webkit_user_content_manager_new")
  wk.get(webkit_user_content_manager_register_script_message_handler,
         "webkit_user_content_manager_register_script_message_handler")
  wk.get(webkit_user_script_new, "webkit_user_script_new")
  wk.get(webkit_user_content_manager_add_script, "webkit_user_content_manager_add_script")
  wk.get(webkit_user_script_unref, "webkit_user_script_unref", false)
  wk.get(webkit_web_view_new_with_user_content_manager, "webkit_web_view_new_with_user_content_manager")
  wk.get(webkit_web_view_get_type, "webkit_web_view_get_type", false)
  wk.get(webkit_web_view_get_settings, "webkit_web_view_get_settings")
  wk.get(webkit_settings_set_enable_developer_extras, "webkit_settings_set_enable_developer_extras")
  wk.get(webkit_settings_set_media_playback_requires_user_gesture,
         "webkit_settings_set_media_playback_requires_user_gesture", false)
  wk.get(webkit_settings_set_user_agent, "webkit_settings_set_user_agent", false)
  wk.get(webkit_settings_get_user_agent, "webkit_settings_get_user_agent", false)
  wk.get(webkit_settings_new, "webkit_settings_new", false)
  wk.get(webkit_web_view_set_is_muted, "webkit_web_view_set_is_muted", false)
  wk.get(webkit_web_view_load_uri, "webkit_web_view_load_uri")
  wk.get(webkit_web_view_load_html, "webkit_web_view_load_html")
  wk.get(webkit_web_view_get_uri, "webkit_web_view_get_uri")
  wk.get(webkit_web_view_get_title, "webkit_web_view_get_title")
  wk.get(webkit_web_view_get_estimated_load_progress, "webkit_web_view_get_estimated_load_progress")
  wk.get(webkit_web_view_can_go_back, "webkit_web_view_can_go_back")
  wk.get(webkit_web_view_can_go_forward, "webkit_web_view_can_go_forward")
  wk.get(webkit_web_view_go_back, "webkit_web_view_go_back")
  wk.get(webkit_web_view_go_forward, "webkit_web_view_go_forward")
  wk.get(webkit_web_view_reload, "webkit_web_view_reload")
  wk.get(webkit_web_view_stop_loading, "webkit_web_view_stop_loading")
  wk.get(webkit_web_view_set_zoom_level, "webkit_web_view_set_zoom_level")
  wk.get(webkit_web_view_get_session_state, "webkit_web_view_get_session_state", false)
  wk.get(webkit_web_view_restore_session_state, "webkit_web_view_restore_session_state", false)
  wk.get(webkit_web_view_session_state_unref, "webkit_web_view_session_state_unref", false)
  wk.get(webkit_web_view_get_back_forward_list, "webkit_web_view_get_back_forward_list", false)
  wk.get(webkit_back_forward_list_get_current_item, "webkit_back_forward_list_get_current_item", false)
  wk.get(webkit_web_view_go_to_back_forward_list_item, "webkit_web_view_go_to_back_forward_list_item", false)
  # (2.40 and later; older ones have run_javascript)
  wk.get(webkit_web_view_evaluate_javascript, "webkit_web_view_evaluate_javascript", false)
  wk.get(webkit_web_view_run_javascript, "webkit_web_view_run_javascript", false)
  if webkit_web_view_evaluate_javascript == nil and webkit_web_view_run_javascript == nil:
    return false
  wk.get(webkit_navigation_policy_decision_get_navigation_action,
         "webkit_navigation_policy_decision_get_navigation_action")
  wk.get(webkit_navigation_action_get_request, "webkit_navigation_action_get_request")
  wk.get(webkit_uri_request_get_uri, "webkit_uri_request_get_uri")
  wk.get(webkit_policy_decision_ignore, "webkit_policy_decision_ignore")
  wk.get(webkit_javascript_result_get_js_value, "webkit_javascript_result_get_js_value")
  wk.get(webkit_web_context_get_default, "webkit_web_context_get_default")
  wk.get(webkit_web_context_prewarm, "webkit_web_context_prewarm", needed = false)
  wk.get(webkit_web_context_get_website_data_manager, "webkit_web_context_get_website_data_manager",
         needed = false)
  wk.get(webkit_website_data_manager_clear, "webkit_website_data_manager_clear", needed = false)
  wk.get(webkit_web_context_register_uri_scheme, "webkit_web_context_register_uri_scheme")
  wk.get(webkit_web_context_get_security_manager, "webkit_web_context_get_security_manager")
  wk.get(webkit_security_manager_register_uri_scheme_as_secure,
         "webkit_security_manager_register_uri_scheme_as_secure")
  wk.get(webkit_security_manager_register_uri_scheme_as_cors_enabled,
         "webkit_security_manager_register_uri_scheme_as_cors_enabled", false)
  wk.get(webkit_uri_scheme_request_get_path, "webkit_uri_scheme_request_get_path")
  wk.get(webkit_uri_scheme_request_finish, "webkit_uri_scheme_request_finish")
  wk.get(webkit_uri_scheme_request_finish_error, "webkit_uri_scheme_request_finish_error")
  wk.get(webkit_permission_request_allow, "webkit_permission_request_allow")
  wk.get(webkit_permission_request_deny, "webkit_permission_request_deny")
  wk.get(webkit_user_media_permission_request_get_type, "webkit_user_media_permission_request_get_type")
  wk.get(webkit_geolocation_permission_request_get_type, "webkit_geolocation_permission_request_get_type")
  wk.get(webkit_notification_permission_request_get_type, "webkit_notification_permission_request_get_type")
  wk.get(webkit_user_media_permission_is_for_audio_device, "webkit_user_media_permission_is_for_audio_device")
  wk.get(webkit_user_media_permission_is_for_video_device, "webkit_user_media_permission_is_for_video_device")
  wk.get(webkit_print_operation_new, "webkit_print_operation_new")
  wk.get(webkit_print_operation_run_dialog, "webkit_print_operation_run_dialog")
  wk.get(webkit_download_get_request, "webkit_download_get_request")
  wk.get(webkit_download_get_web_view, "webkit_download_get_web_view")
  wk.get(webkit_download_set_destination, "webkit_download_set_destination")
  wk.get(webkit_download_get_estimated_progress, "webkit_download_get_estimated_progress")
  wk.get(webkit_response_policy_decision_is_mime_type_supported,
         "webkit_response_policy_decision_is_mime_type_supported")
  wk.get(webkit_policy_decision_download, "webkit_policy_decision_download")
  # (JavaScriptCore comes with WebKit)
  wk.get(jsc_value_to_string, "jsc_value_to_string", false)
  if jsc_value_to_string == nil:
    let jsc = lib(["libjavascriptcoregtk-4.1.so.0", "libjavascriptcoregtk-4.1.so",
                   "libjavascriptcoregtk-4.0.so.18", "libjavascriptcoregtk-4.0.so"])
    jsc.get(jsc_value_to_string, "jsc_value_to_string")
  true

# ---- in GTK's thread ------------------------------------------------------------------------------

proc keyOf(p: pointer): string =
  {.cast(gcsafe).}: gtkKeyOf.getOrDefault(p, "")

template shared(key: string; body: untyped) =
  ## `it`: the page's state, under the lock.
  {.cast(gcsafe).}:
    withLock gtkLock:
      if gtkShared.hasKey(key):
        var it {.inject.} = addr gtkShared[key]
        body
    webNativeChanged()               # (0.99.33: the app told -- it takes the page now)

proc onChange(wv, a, b: pointer) {.cdecl, gcsafe.} =
  ## The page's address, title, loading or history changed.
  let key = keyOf(wv)
  if key.len == 0: return
  let u = webkit_web_view_get_uri(wv)
  let t = webkit_web_view_get_title(wv)
  let p = int(webkit_web_view_get_estimated_load_progress(wv) * 100)
  let back = webkit_web_view_can_go_back(wv) != 0
  let fwd = webkit_web_view_can_go_forward(wv) != 0
  shared(key):
    it.url = if u == nil: "" else: $u
    it.title = if t == nil: "" else: $t
    it.progress = clamp(p, 0, 100)
    it.canBack = back
    it.canForward = fwd

proc onMessage(ucm, res, data: pointer) {.cdecl, gcsafe.} =
  ## `retro.post(text)` in the page.
  let key = keyOf(ucm)
  if key.len == 0 or res == nil: return
  let v = webkit_javascript_result_get_js_value(res)
  if v == nil: return
  let s = jsc_value_to_string(v)
  if s == nil: return
  let text = $s
  g_free(s)
  shared(key): it.notes.add text

proc onPolicy(wv, decision: pointer; kind: cint; data: pointer): cint {.cdecl, gcsafe.} =
  ## Where the page goes: an address it is not allowed is kept from it (the
  ## app is told); a new window opens in the same view.
  if kind == PolicyResponse:
    # (what the page cannot show -- an archive, a program -- is downloaded)
    if webkit_response_policy_decision_is_mime_type_supported(decision) == 0:
      webkit_policy_decision_download(decision)
      return 1
    return 0
  if kind != PolicyNavigation and kind != PolicyNewWindow: return 0
  let key = keyOf(wv)
  let action = webkit_navigation_policy_decision_get_navigation_action(decision)
  if action == nil: return 0
  let req = webkit_navigation_action_get_request(action)
  let u = if req == nil: nil else: webkit_uri_request_get_uri(req)
  if u == nil: return 0
  let url = $u
  var hosts: seq[string]
  {.cast(gcsafe).}:
    if gtkViews.hasKey(key): hosts = gtkViews[key].hosts
  if not allowedBy(hosts, url):
    webkit_policy_decision_ignore(decision)
    shared(key): it.blocked.add url
    return 1
  if kind == PolicyNewWindow:
    webkit_policy_decision_ignore(decision)
    webkit_web_view_load_uri(wv, url.cstring)
    return 1
  0

proc onPermission(wv, req, data: pointer): cint {.cdecl, gcsafe.} =
  ## A page asks to use the camera, the microphone, the location or
  ## notifications: allowed only what the app allowed (`webPermit`); the
  ## rest is refused and the app told.
  let key = keyOf(wv)
  var wanted: set[WebPermission]
  if g_type_check_instance_is_a(req, webkit_user_media_permission_request_get_type()) != 0:
    if webkit_user_media_permission_is_for_video_device(req) != 0: wanted.incl wpCamera
    if webkit_user_media_permission_is_for_audio_device(req) != 0: wanted.incl wpMicrophone
  elif g_type_check_instance_is_a(req, webkit_geolocation_permission_request_get_type()) != 0:
    wanted.incl wpLocation
  elif g_type_check_instance_is_a(req, webkit_notification_permission_request_get_type()) != 0:
    wanted.incl wpNotifications
  var permit: set[WebPermission]
  {.cast(gcsafe).}:
    if gtkViews.hasKey(key): permit = gtkViews[key].permit
  if wanted.len > 0 and wanted <= permit:
    webkit_permission_request_allow(req)
  else:
    webkit_permission_request_deny(req)
    shared(key):
      for p in wanted - permit:
        if p notin it.asked: it.asked.add p
  1

proc onAppScheme(req, data: pointer) {.cdecl, gcsafe.} =
  ## app://local/PATH: a file of the app's folder (`webNativeAppFolder`).
  let p = webkit_uri_scheme_request_get_path(req)
  let file = appFile(if p == nil: "" else: $p)
  var body = ""
  if file.len > 0:
    try: body = readFile(file) except IOError, OSError: discard
  if file.len == 0 or (body.len == 0 and getFileSize(file) > 0):
    let e = g_error_new_literal(g_quark_from_static_string("retro"), 404, "Not in the app's folder")
    webkit_uri_scheme_request_finish_error(req, e)
    g_error_free(e)
    return
  let mem = g_malloc(csize_t(max(1, body.len)))
  if body.len > 0: copyMem(mem, addr body[0], body.len)
  let stream = g_memory_input_stream_new_from_data(mem, body.len, cast[pointer](g_free))
  webkit_uri_scheme_request_finish(req, stream, int64(body.len), mimeOf(file).cstring)
  g_object_unref(stream)

proc dlKey(dl: pointer): string =
  {.cast(gcsafe).}: gtkDownloads.getOrDefault(dl, "")

proc onDownloadDest(dl: pointer; name: cstring; data: pointer): cint {.cdecl, gcsafe.} =
  ## Where a download goes: the user's Downloads folder, a free name there.
  let base = downloadsFolder()
  try: createDir(base) except OSError: discard
  var file = base / (if name == nil or name[0] == '\0': "download" else: extractFilename($name))
  var n = 1
  let (dir, stem, ext) = file.splitFile
  while fileExists(file):
    file = dir / stem & " (" & $n & ")" & ext
    inc n
  webkit_download_set_destination(dl, fileUrl(file).cstring)
  let key = dlKey(dl)
  shared(key):
    for d in it.downloads.mitems:
      if d.file.len == 0 and not d.done: d.file = file
  1

proc onDownloadProgress(dl, spec, data: pointer) {.cdecl, gcsafe.} =
  let key = dlKey(dl)
  let p = int(webkit_download_get_estimated_progress(dl) * 100)
  shared(key):
    if it.downloads.len > 0: it.downloads[^1].progress = clamp(p, 0, 100)

proc onDownloadDone(dl, data: pointer) {.cdecl, gcsafe.} =
  let key = dlKey(dl)
  shared(key):
    for d in it.downloads.mitems:
      if not d.done and not d.failed:
        d.done = true
        d.progress = 100
        break

proc onDownloadFailed(dl, err, data: pointer) {.cdecl, gcsafe.} =
  let key = dlKey(dl)
  shared(key):
    for d in it.downloads.mitems:
      if not d.done and not d.failed:
        d.failed = true
        break

proc onDownload(ctx, dl, data: pointer) {.cdecl, gcsafe.} =
  ## A page starts a download: into the Downloads folder, the app told.
  let key = keyOf(webkit_download_get_web_view(dl))
  let req = webkit_download_get_request(dl)
  let u = if req == nil: nil else: webkit_uri_request_get_uri(req)
  {.cast(gcsafe).}: gtkDownloads[dl] = key
  shared(key): it.downloads.add WebDownload(url: if u == nil: "" else: $u)
  discard g_signal_connect_data(dl, "decide-destination", cast[GCallback](onDownloadDest), nil, nil, 0)
  discard g_signal_connect_data(dl, "notify::estimated-progress", cast[GCallback](onDownloadProgress),
                                nil, nil, 0)
  discard g_signal_connect_data(dl, "finished", cast[GCallback](onDownloadDone), nil, nil, 0)
  discard g_signal_connect_data(dl, "failed", cast[GCallback](onDownloadFailed), nil, nil, 0)

proc onPress(widget, event, data: pointer): cint {.cdecl, gcsafe.} =
  ## A press in the page: the keyboard goes to it.
  let key = keyOf(widget)
  {.cast(gcsafe).}:
    if gtkViews.hasKey(key):
      let v = gtkViews[key]
      discard XSetInputFocus(gtkXDpy, v.xid, RevertToParent, 0)
      discard XFlush(gtkXDpy)
      gtk_widget_grab_focus(v.wv)
  0

type GdkEventKeyHead = object
  ## (the start of GTK 3's GdkEventKey: what a key press says)
  kind: cint
  window: pointer
  sendEvent: int8
  time: uint32
  state: uint32
  keyval: uint32

proc onKey(wv, event, data: pointer): cint {.cdecl, gcsafe.} =
  ## (0.99.33) A key pressed in the page: one of the app's shortcuts (`webAppKeys`) kept from it,
  ## its index told -- the app's Ctrl+L, its F9, as when the app has the keyboard.
  if event == nil: return 0
  let e = cast[ptr GdkEventKeyHead](event)
  var mods: set[Modifier]
  if (e.state and 1) != 0: mods.incl ShiftPressed
  if (e.state and 4) != 0: mods.incl CtrlPressed
  if (e.state and 8) != 0: mods.incl AltPressed
  if (e.state and (1'u32 shl 26)) != 0: mods.incl GuiPressed
  var k = keyOfSym(uint(e.keyval))
  if k == KeyNone and e.keyval >= 0x61 and e.keyval <= 0x7a: k = keyOfSym(uint(e.keyval - 0x20))
  let at = webAppKeyOf(k, mods)
  if at < 0: return 0
  shared(keyOf(wv)): it.appKeys.add at
  1

proc onFocus(win, event, data: pointer): cint {.cdecl, gcsafe.} =
  let key = keyOf(win)
  shared(key): it.focused = true
  0

proc onFullOn(wv, data: pointer): cint {.cdecl, gcsafe.} =
  ## An element of the page goes full screen (WebKit goes on with it).
  shared(keyOf(wv)): it.fullscreen = true
  0

proc onFullOff(wv, data: pointer): cint {.cdecl, gcsafe.} =
  shared(keyOf(wv)): it.fullscreen = false
  0

proc onBlur(win, event, data: pointer): cint {.cdecl, gcsafe.} =
  let key = keyOf(win)
  shared(key): it.focused = false
  0

proc connect(inst: pointer; signal: string; handler: pointer) =
  discard g_signal_connect_data(inst, signal.cstring, cast[GCallback](handler), nil, nil, 0)

const ReadMark = '\1'    # (0.99.44: the first letter of a page `webRead` makes: no window, no pictures)

proc onLoadFailed(wv: pointer; event: cint; uri: cstring; error, data: pointer): cint {.cdecl, gcsafe.} =
  ## (0.99.44) A read's page that did not come: why, told to the thread that waits for it (as
  ## Android's `onReceivedError`, for the page asked for itself -- not a part of it, not a load
  ## stopped for another).
  {.cast(gcsafe).}:
    let key = gtkKeyOf.getOrDefault(wv)
    if key.len == 0 or key[0] != ReadMark or error == nil: return 0
    let e = cast[ptr tuple[domain: uint32; code: cint; message: cstring]](error)
    if e.code == 302: return 0                     # (WEBKIT_NETWORK_ERROR_CANCELLED: another load)
    let why = if e.message == nil: "the page did not come" else: $e.message
    shared(key): it.notes.add "\2fail" & why
  0

var gtkAsleep: Table[string, pointer]   # (GTK's thread only) a page asleep: its session state

proc canSleep(): bool =
  webkit_web_view_get_session_state != nil and webkit_web_view_restore_session_state != nil and
    webkit_web_view_session_state_unref != nil and webkit_web_view_get_back_forward_list != nil and
    webkit_back_forward_list_get_current_item != nil and webkit_web_view_go_to_back_forward_list_item != nil

proc load(v: var GtkView; url: string) =
  v.loaded = url
  {.cast(gcsafe).}:
    let k = gtkKeyOf.getOrDefault(v.wv)
    if k.len > 0 and gtkAsleep.hasKey(k):
      # (0.99.33: a page woken: its history back, the page it was on -- not the app's address again)
      let st = gtkAsleep[k]
      gtkAsleep.del k
      webkit_web_view_restore_session_state(v.wv, st)
      webkit_web_view_session_state_unref(st)
      let item = webkit_back_forward_list_get_current_item(webkit_web_view_get_back_forward_list(v.wv))
      if item != nil:
        webkit_web_view_go_to_back_forward_list_item(v.wv, item)
        return
  if url.startsWith("html:"): webkit_web_view_load_html(v.wv, url[5 .. ^1].cstring, nil)
  elif url.len > 0 and url[0] == '/': webkit_web_view_load_uri(v.wv, fileUrl(url).cstring)
  else: webkit_web_view_load_uri(v.wv, url.cstring)

proc runJs(wv: pointer; js: string) =
  if webkit_web_view_evaluate_javascript != nil:
    webkit_web_view_evaluate_javascript(wv, js.cstring, -1, nil, nil, nil, nil, nil)
  else:
    webkit_web_view_run_javascript(wv, js.cstring, nil, nil, nil)

proc onFilter(store, res, data: pointer) {.cdecl, gcsafe.} =
  ## (the block list compiled: given to every view, and to those made after)
  {.cast(gcsafe).}:
    var err: pointer
    let f = webkit_user_content_filter_store_save_finish(store, res, addr err)
    g_object_unref(store)
    if f == nil:
      if err != nil:
        stderr.writeLine "retroui: WebKit refused the block list"
        g_error_free(err)
      return
    if gtkFilter != nil: webkit_user_content_filter_unref(gtkFilter)
    gtkFilter = f
    for v in gtkViews.values:
      webkit_user_content_manager_remove_all_filters(v.ucm)
      webkit_user_content_manager_add_filter(v.ucm, f)

proc onSnap(view, res, data: pointer) {.cdecl, gcsafe.} =
  ## (WebKit's picture of the page: for the app's next look)
  {.cast(gcsafe).}:
    var err: pointer
    let surface = webkit_web_view_get_snapshot_finish(view, res, addr err)
    if err != nil: g_error_free(err)
    if surface == nil: return
    cairo_surface_flush(surface)
    let w = int(cairo_image_surface_get_width(surface))
    let h = int(cairo_image_surface_get_height(surface))
    let stride = int(cairo_image_surface_get_stride(surface))
    let data = cairo_image_surface_get_data(surface)
    let key = gtkKeyOf.getOrDefault(view)
    if data != nil and w > 0 and h > 0 and key.len > 0:
      # (cairo's ARGB32 is the kit's 0xAARRGGBB; a page is opaque)
      let pic = newBitmap(w, h)
      for y in 0 ..< h:
        let row = cast[ptr UncheckedArray[uint32]](addr data[y * stride])
        for x in 0 ..< w: pic.px[y * w + x] = row[x] or 0xFF000000'u32
      pic.opaque = true
      withLock gtkLock:
        if gtkShared.hasKey(key): gtkShared[key].snapshot = pic
      webNativeChanged()
    cairo_surface_destroy(surface)

# ---- (0.99.19) a page in an off-screen window: its pictures and the input made for it ----------------

type
  # (GDK 3's events, as gdkevents.h lays them out)
  GdkEvButton {.bycopy.} = object
    kind: cint
    window: pointer
    sendEvent: int8
    time: uint32
    x, y: cdouble
    axes: pointer
    state, button: cuint
    device: pointer
    xRoot, yRoot: cdouble
  GdkEvMotion {.bycopy.} = object
    kind: cint
    window: pointer
    sendEvent: int8
    time: uint32
    x, y: cdouble
    axes: pointer
    state: cuint
    isHint: int16
    device: pointer
    xRoot, yRoot: cdouble
  GdkEvScroll {.bycopy.} = object
    kind: cint
    window: pointer
    sendEvent: int8
    time: uint32
    x, y: cdouble
    state, direction: cuint
    device: pointer
    xRoot, yRoot: cdouble
    deltaX, deltaY: cdouble
    isStop: cuint
  GdkEvKey {.bycopy.} = object
    kind: cint
    window: pointer
    sendEvent: int8
    time: uint32
    state, keyval: cuint
    length: cint
    str: cstring
    hardwareKeycode: uint16
    group: uint8
    isModifier: cuint
  GdkEvFocus {.bycopy.} = object
    kind: cint
    window: pointer
    sendEvent: int8
    inside: int16
  GdkEvCrossing {.bycopy.} = object
    kind: cint
    window: pointer
    sendEvent: int8
    subwindow: pointer
    time: uint32
    x, y, xRoot, yRoot: cdouble
    mode, detail: cint
    focus: cint
    state: cuint
  GdkKeymapKey {.bycopy.} = object
    keycode: cuint
    group, level: cint

const
  GdkMotionNotify = 3.cint
  GdkButtonPress = 4.cint
  GdkButtonRelease = 7.cint
  GdkKeyPress = 8.cint
  GdkKeyRelease = 9.cint
  GdkLeaveNotify = 11.cint
  GdkFocusChange = 12.cint
  GdkScroll = 31.cint
  GdkScrollSmooth = 4.cuint
  GdkShiftMask = 1'u32
  GdkControlMask = 4'u32
  GdkMod1Mask = 8'u32
  GdkButton1Mask = 256'u32

proc framesLoaded(): bool =
  gtk_offscreen_window_new != nil and gtk_offscreen_window_get_pixbuf != nil and
    gdk_pixbuf_get_pixels != nil and gdk_pixbuf_get_rowstride != nil and
    gdk_pixbuf_get_n_channels != nil and gdk_pixbuf_get_width != nil and gdk_pixbuf_get_height != nil and
    gdk_event_new != nil and gdk_event_free != nil and gtk_main_do_event != nil and g_object_ref != nil and
    gdk_event_set_device != nil and gdk_display_get_default_seat != nil and gdk_seat_get_pointer != nil and
    gdk_seat_get_keyboard != nil and gdk_unicode_to_keyval != nil and gtk_widget_send_focus_change != nil and
    g_get_monotonic_time != nil and gdk_x11_display_error_trap_push != nil and
    gdk_x11_display_error_trap_pop_ignored != nil

proc capturePages(data: pointer): cint {.cdecl, gcsafe.} =
  ## (the pages drawn into since the last: each one's picture, for the app's next frame)
  {.cast(gcsafe).}:
    var keys: seq[string]
    swap(keys, gtkCapture)
    var made = 0
    for key in keys:
      if not gtkViews.hasKey(key) or not gtkViews[key].framed: continue
      let pb = gtk_offscreen_window_get_pixbuf(gtkViews[key].win)
      if pb == nil: continue
      let w = int(gdk_pixbuf_get_width(pb))
      let h = int(gdk_pixbuf_get_height(pb))
      let n = int(gdk_pixbuf_get_n_channels(pb))
      let stride = int(gdk_pixbuf_get_rowstride(pb))
      let data = gdk_pixbuf_get_pixels(pb)
      if w > 0 and h > 0 and n >= 3 and data != nil:
        # (GdkPixbuf's R, G, B, [A] bytes as the kit's 0xAARRGGBB; a page is opaque)
        let pic = newBitmap(w, h)
        for y in 0 ..< h:
          var o = y * stride
          for x in 0 ..< w:
            pic.px[y * w + x] = 0xFF000000'u32 or (uint32(data[o]) shl 16) or
                                (uint32(data[o + 1]) shl 8) or uint32(data[o + 2])
            o += n
        pic.opaque = true
        withLock gtkLock:
          let ver = gtkFrames.getOrDefault(key).ver + 1
          gtkFrames[key] = (pic, ver)
          inc gtkFramesNew
        inc made
      g_object_unref(pb)
    # (the app's wait for input ended: it draws the picture now)
    if made > 0: interruptWaitEvent()
  0

proc onDamage(win, event, data: pointer): cint {.cdecl, gcsafe.} =
  ## (a framed page's window was drawn into: its picture taken once GTK is done drawing)
  {.cast(gcsafe).}:
    let key = gtkKeyOf.getOrDefault(win)
    if key.len > 0 and key[0] != ReadMark and key notin gtkCapture:
      if gtkCapture.len == 0: discard g_idle_add(capturePages, nil)
      gtkCapture.add key
  0

proc keyvalOf(k: KeyCode): cuint =
  ## (a key that types nothing, as GDK names it; 0: one that types, sent as text)
  case k
  of KeyEnter: 0xff0d
  of KeyBackspace: 0xff08
  of KeyTab: 0xff09
  of KeyEsc: 0xff1b
  of KeyDelete: 0xffff
  of KeyLeft: 0xff51
  of KeyUp: 0xff52
  of KeyRight: 0xff53
  of KeyDown: 0xff54
  of KeyHome: 0xff50
  of KeyEnd: 0xff57
  of KeyPageUp: 0xff55
  of KeyPageDown: 0xff56
  of KeyInsert: 0xff63
  of KeyF1 .. KeyF12: cuint(0xffbe + (ord(k) - ord(KeyF1)))
  else: 0

proc gdkState(m: set[Modifier]; buttonHeld = false): cuint =
  if ShiftPressed in m: result = result or GdkShiftMask
  if CtrlPressed in m: result = result or GdkControlMask
  if AltPressed in m: result = result or GdkMod1Mask
  if buttonHeld: result = result or GdkButton1Mask

proc sendKey(v: GtkView; keyval: cuint; text: string; state: cuint) =
  ## (a key pressed and let go in the page: WebKit's input method types `text`)
  let target = gtk_widget_get_window(v.wv)
  if target == nil: return
  var code = 0'u16
  let km = gdk_keymap_get_for_display(gdk_display_get_default())
  if km != nil and gdk_keymap_get_entries_for_keyval != nil:
    var keys: pointer
    var n: cint
    if gdk_keymap_get_entries_for_keyval(km, keyval, addr keys, addr n) != 0 and n > 0 and keys != nil:
      code = uint16(cast[ptr GdkKeymapKey](keys).keycode)
      g_free(keys)
  let kb = gdk_seat_get_keyboard(gdk_display_get_default_seat(gdk_display_get_default()))
  for kind in [GdkKeyPress, GdkKeyRelease]:
    let ev = gdk_event_new(kind)
    let k = cast[ptr GdkEvKey](ev)
    k.window = g_object_ref(target)
    k.sendEvent = 1
    k.time = uint32(g_get_monotonic_time() div 1000)
    k.state = state
    k.keyval = keyval
    k.hardwareKeycode = code
    if text.len > 0:
      # (GDK frees it with the event)
      let p = cast[cstring](g_malloc(csize_t(text.len + 1)))
      copyMem(p, unsafeAddr text[0], text.len)
      cast[ptr UncheckedArray[char]](p)[text.len] = '\0'
      k.str = p
      k.length = cint(text.len)
    if kb != nil: gdk_event_set_device(ev, kb)
    gtk_main_do_event(ev)
    gdk_event_free(ev)

proc sendInput(v: GtkView; e: WebInput) =
  ## (what the user did to the page in the app's frame, made a GDK event of the page's window)
  let target = gtk_widget_get_window(v.wv)
  if target == nil: return
  let seat = gdk_display_get_default_seat(gdk_display_get_default())
  let pointer = if seat == nil: nil else: gdk_seat_get_pointer(seat)
  let time = uint32(g_get_monotonic_time() div 1000)
  case e.kind
  of wiMove:
    let ev = gdk_event_new(GdkMotionNotify)
    let m = cast[ptr GdkEvMotion](ev)
    m.window = g_object_ref(target)
    m.sendEvent = 1
    m.time = time
    m.x = cdouble(e.x)
    m.y = cdouble(e.y)
    m.xRoot = m.x
    m.yRoot = m.y
    m.state = gdkState(e.mods, e.button == 1)
    if pointer != nil: gdk_event_set_device(ev, pointer)
    gtk_main_do_event(ev)
    gdk_event_free(ev)
  of wiDown, wiUp:
    let ev = gdk_event_new(if e.kind == wiDown: GdkButtonPress else: GdkButtonRelease)
    let b = cast[ptr GdkEvButton](ev)
    b.window = g_object_ref(target)
    b.sendEvent = 1
    b.time = time
    b.x = cdouble(e.x)
    b.y = cdouble(e.y)
    b.xRoot = b.x
    b.yRoot = b.y
    b.button = cuint(max(1, e.button))
    b.state = gdkState(e.mods, e.kind == wiUp and e.button == 1)
    if pointer != nil: gdk_event_set_device(ev, pointer)
    gtk_main_do_event(ev)
    gdk_event_free(ev)
  of wiWheel:
    let ev = gdk_event_new(GdkScroll)
    let w = cast[ptr GdkEvScroll](ev)
    w.window = g_object_ref(target)
    w.sendEvent = 1
    w.time = time
    w.x = cdouble(e.x)
    w.y = cdouble(e.y)
    w.xRoot = w.x
    w.yRoot = w.y
    w.direction = GdkScrollSmooth
    w.deltaX = cdouble(e.dx)
    w.deltaY = cdouble(e.dy)
    w.state = gdkState(e.mods)
    if pointer != nil: gdk_event_set_device(ev, pointer)
    gtk_main_do_event(ev)
    gdk_event_free(ev)
  of wiLeave:
    let ev = gdk_event_new(GdkLeaveNotify)
    let c = cast[ptr GdkEvCrossing](ev)
    c.window = g_object_ref(target)
    c.sendEvent = 1
    c.time = time
    c.x = cdouble(e.x)
    c.y = cdouble(e.y)
    if pointer != nil: gdk_event_set_device(ev, pointer)
    gtk_main_do_event(ev)
    gdk_event_free(ev)
  of wiFocus, wiBlur:
    # (the off-screen window has the keyboard, as a window shown would: WebKit's page is told)
    let top = gtk_widget_get_window(v.win)
    if top != nil:
      let ev = gdk_event_new(GdkFocusChange)
      let f = cast[ptr GdkEvFocus](ev)
      f.window = g_object_ref(top)
      f.sendEvent = 1
      f.inside = int16(ord(e.kind == wiFocus))
      discard gtk_widget_send_focus_change(v.win, ev)
      gdk_event_free(ev)
    if e.kind == wiFocus: gtk_widget_grab_focus(v.wv)
  of wiKey:
    let kv = keyvalOf(e.key)
    if kv != 0: v.sendKey(kv, "", gdkState(e.mods))
    elif CtrlPressed in e.mods or AltPressed in e.mods:
      # (Ctrl + a letter: a shortcut of the page's -- Ctrl+A, Ctrl+C)
      let c = ord(e.key) - ord(KeyA)
      if c >= 0 and c < 26: v.sendKey(cuint(ord('a') + c), "", gdkState(e.mods))
  of wiText:
    for r in e.text.runes:
      let kv = gdk_unicode_to_keyval(uint32(r))
      v.sendKey(kv, r.toUTF8, gdkState(e.mods - {CtrlPressed, AltPressed}))

proc makeView(c: GtkCmd): GtkView =
  ## (WebKit's view of a page, its handlers and its start script: in a window of its own next)
  {.cast(gcsafe).}:
    var v: GtkView
    v.ucm = webkit_user_content_manager_new()
    gtkKeyOf[v.ucm] = c.key
    connect(v.ucm, "script-message-received::retro", onMessage)
    discard webkit_user_content_manager_register_script_message_handler(v.ucm, "retro")
    let script = webkit_user_script_new(
      (shimFor("window.webkit.messageHandlers.retro.postMessage") & c.start).cstring,
      InjectTopFrame, InjectAtStart, nil, nil)
    webkit_user_content_manager_add_script(v.ucm, script)
    # (the manager keeps the script, the view the manager: each was kept
    # once more here, and stayed when the page was closed -- a tab's
    # script and manager each time one closed)
    if webkit_user_script_unref != nil: webkit_user_script_unref(script)
    if gtkFilter != nil: webkit_user_content_manager_add_filter(v.ucm, gtkFilter)
    # (0.99.34: a page made beside one open shares its web process -- some 70 MB a page less --,
    # unless `webShareProcess` is off: a page that brings its process down then brings down the
    # others with it)
    var related: pointer = nil
    if webShareProcess and g_object_new != nil and webkit_web_view_get_type != nil:
      for o in gtkViews.values:
        if o.wv != nil:
          related = o.wv
          break
    v.wv = if related != nil:
             g_object_new(webkit_web_view_get_type(), "user-content-manager", v.ucm, "related-view",
                          related, nil)
           else: webkit_web_view_new_with_user_content_manager(v.ucm)
    g_object_unref(v.ucm)
    gtkKeyOf[v.wv] = c.key
    if not teardownSkipped:
      # (after WebKit registered its own end: this one runs before it)
      teardownSkipped = true
      discard c_atexit(skipWebKitTeardown)
    # (Inspect Element in the page's menu only when asked for)
    webkit_settings_set_enable_developer_extras(webkit_web_view_get_settings(v.wv),
                                                cint(webToolsWanted()))
    # (0.99.61, Rate Monitor's 42: the name the app gave it, `webUserAgent`, before its first request)
    var name = ""
    withLock gtkLock: name = gtkAgents.getOrDefault(c.key)
    if name.len > 0 and webkit_settings_set_user_agent != nil:
      webkit_settings_set_user_agent(webkit_web_view_get_settings(v.wv), name.cstring)
    for s in ["notify::uri", "notify::title", "notify::estimated-load-progress",
              "load-changed"]:
      connect(v.wv, s, onChange)
    connect(v.wv, "decide-policy", onPolicy)
    if c.key.len > 0 and c.key[0] == ReadMark: connect(v.wv, "load-failed", onLoadFailed)
    connect(v.wv, "permission-request", onPermission)
    connect(v.wv, "button-press-event", onPress)
    connect(v.wv, "key-press-event", onKey)            # (0.99.33: the app's shortcuts kept for it)
    connect(v.wv, "enter-fullscreen", onFullOn)
    connect(v.wv, "leave-fullscreen", onFullOff)
    v

proc dropView(key: string) =
  {.cast(gcsafe).}:
    if gtkViews.hasKey(key):
      let v = gtkViews[key]
      gtkKeyOf.del v.wv
      gtkKeyOf.del v.ucm
      gtkKeyOf.del v.win
      gtk_widget_destroy(v.win)
      gtkViews.del key

proc exec(c: GtkCmd) =
  {.cast(gcsafe).}:
    case c.kind
    of gcFrame:
      # (0.99.19: the page in an off-screen window of its size: its pictures drawn by the app)
      if gtkViews.hasKey(c.key) and not gtkViews[c.key].framed: dropView(c.key)
      var v = gtkViews.getOrDefault(c.key)
      if v.wv == nil:
        v = makeView(c)
        v.framed = true
        v.win = gtk_offscreen_window_new()
        gtkKeyOf[v.win] = c.key
        connect(v.win, "damage-event", onDamage)
        gtk_window_set_default_size(v.win, cint(max(1, c.w)), cint(max(1, c.h)))
        gtk_container_add(v.win, v.wv)
        gtk_widget_show_all(v.win)
      if c.w != v.fw or c.h != v.fh:
        v.fw = c.w
        v.fh = c.h
        gtk_window_resize(v.win, cint(max(1, c.w)), cint(max(1, c.h)))
      if c.zoom > 0 and c.zoom != v.zoom:
        v.zoom = c.zoom
        webkit_web_view_set_zoom_level(v.wv, c.zoom)
      if c.text != v.loaded: v.load(c.text)
      v.permit = c.permit
      gtkViews[c.key] = v
    of gcInput:
      if gtkViews.hasKey(c.key) and gtkViews[c.key].framed:
        # (GTK asks X where the pointer is over a window that is not on the screen -- a focus
        # given, a press: X's answer, an error, ignored, not the end of the program)
        let d = gdk_display_get_default()
        gdk_x11_display_error_trap_push(d)
        gtkViews[c.key].sendInput(c.input)
        gdk_x11_display_error_trap_pop_ignored(d)
    of gcShow:
      if gtkViews.hasKey(c.key) and gtkViews[c.key].framed: dropView(c.key)
      var v = gtkViews.getOrDefault(c.key)
      if v.wv == nil:
        v = makeView(c)
        v.win = gtk_window_new(GtkWindowPopup)
        gtkKeyOf[v.win] = c.key
        connect(v.win, "focus-in-event", onFocus)
        connect(v.win, "focus-out-event", onBlur)
        gtk_window_set_default_size(v.win, cint(max(1, c.w)), cint(max(1, c.h)))
        gtk_container_add(v.win, v.wv)
        gtk_widget_show_all(v.win)
        v.xid = gdk_x11_window_get_xid(gtk_widget_get_window(v.win))
        discard XReparentWindow(gtkXDpy, v.xid, culong(c.parent), cint(c.x), cint(c.y))
        discard XFlush(gtkXDpy)
      else:
        gtk_widget_show(v.win)
      gtk_window_move(v.win, cint(c.x), cint(c.y))
      gtk_window_resize(v.win, cint(max(1, c.w)), cint(max(1, c.h)))
      if c.zoom > 0 and c.zoom != v.zoom:
        v.zoom = c.zoom
        webkit_web_view_set_zoom_level(v.wv, c.zoom)
      if c.text != v.loaded: v.load(c.text)
      v.permit = c.permit
      gtkViews[c.key] = v
    of gcCut:
      # (0.99.48: what lies over the page -- a menu -- left open in its window's shape: the app's own
      # drawing shows there, and a press there is the app's)
      if gtkViews.hasKey(c.key) and gtkViews[c.key].xid != 0 and XShapeCombineRectangles != nil and
         XShapeCombineMask != nil:
        type XRect = object
          x, y: int16
          w, h: uint16
        proc xr(r: Rect): XRect = XRect(x: int16(clamp(r.x, -32000, 32000)), y: int16(clamp(r.y, -32000, 32000)),
                                        w: uint16(clamp(r.w, 0, 65000)), h: uint16(clamp(r.h, 0, 65000)))
        let id = gtkViews[c.key].xid
        if c.holes.len == 0: XShapeCombineMask(gtkXDpy, id, 0, 0, 0, 0, 0)      # (bounding, none, set)
        else:
          var whole = xr(rect(0, 0, c.w, c.h))
          XShapeCombineRectangles(gtkXDpy, id, 0, 0, 0, addr whole, 1, 0, 0)        # (set)
          var open: seq[XRect]
          for r in c.holes: open.add xr(r)
          XShapeCombineRectangles(gtkXDpy, id, 0, 0, 0, addr open[0], cint(open.len), 3, 0)   # (subtract)
        discard XFlush(gtkXDpy)
    of gcHide:
      if gtkViews.hasKey(c.key): gtk_widget_hide(gtkViews[c.key].win)
    of gcSleep:
      # (0.99.33: its history and place kept, its view let go -- and with it its web process,
      # some 100 MB a page)
      if gtkViews.hasKey(c.key) and canSleep():
        let st = webkit_web_view_get_session_state(gtkViews[c.key].wv)
        if st != nil:
          if gtkAsleep.hasKey(c.key): webkit_web_view_session_state_unref(gtkAsleep[c.key])
          gtkAsleep[c.key] = st
          dropView(c.key)
    of gcSnap:
      # (the part of the page on screen, as WebKit draws it; it comes a moment later)
      if gtkViews.hasKey(c.key) and webkit_web_view_get_snapshot != nil and
         cairo_image_surface_get_data != nil:
        webkit_web_view_get_snapshot(gtkViews[c.key].wv, 0, 0, nil, cast[pointer](onSnap), nil)
    of gcClose:
      dropView(c.key)
      if gtkAsleep.hasKey(c.key):
        webkit_web_view_session_state_unref(gtkAsleep[c.key])
        gtkAsleep.del c.key
      withLock gtkLock: gtkFrames.del c.key
      if gtkViews.len == 0 and gtkAsleep.len == 0:
        # (0.99.42) the last page gone: WebKit's memory cache let go and the freed heap given
        # back; WebKit's and GTK's code stay loaded, a cost paid once
        if webkit_web_context_get_website_data_manager != nil and
           webkit_website_data_manager_clear != nil:
          let m = webkit_web_context_get_website_data_manager(webkit_web_context_get_default())
          if m != nil: webkit_website_data_manager_clear(m, 1, 0, nil, nil, nil)   # memory cache
        if malloc_trim != nil: discard malloc_trim(0)
    of gcNav:
      if gtkViews.hasKey(c.key):
        let wv = gtkViews[c.key].wv
        case c.nav
        of wnBack: webkit_web_view_go_back(wv)
        of wnForward: webkit_web_view_go_forward(wv)
        of wnReload: webkit_web_view_reload(wv)
        of wnStop: webkit_web_view_stop_loading(wv)
        of wnPrint:
          let op = webkit_print_operation_new(wv)
          discard webkit_print_operation_run_dialog(op, nil)
          g_object_unref(op)
    of gcRun:
      if gtkViews.hasKey(c.key): runJs(gtkViews[c.key].wv, c.text)
    of gcMute:
      # (0.99.1: the whole page, its frames of other sites too)
      if gtkViews.hasKey(c.key) and webkit_web_view_set_is_muted != nil:
        webkit_web_view_set_is_muted(gtkViews[c.key].wv, cint(c.x))
    of gcAutoplay:
      if gtkViews.hasKey(c.key) and webkit_settings_set_media_playback_requires_user_gesture != nil:
        webkit_settings_set_media_playback_requires_user_gesture(
          webkit_web_view_get_settings(gtkViews[c.key].wv), cint(1 - c.x))
    of gcAgent:
      if c.key.len == 0:
        # (its own name, asked: `webDefaultAgent`)
        if webkit_settings_new != nil and webkit_settings_get_user_agent != nil:
          let s = webkit_settings_new()
          let own = $webkit_settings_get_user_agent(s)
          g_object_unref(s)
          withLock gtkLock: gtkOwnAgent = if own.len > 0: own else: " "
        else:
          withLock gtkLock: gtkOwnAgent = " "
      elif gtkViews.hasKey(c.key) and webkit_settings_set_user_agent != nil:
        let wv = gtkViews[c.key].wv
        webkit_settings_set_user_agent(webkit_web_view_get_settings(wv), (if c.text.len > 0: c.text.cstring else: nil))
        webkit_web_view_reload(wv)
    of gcFocus:
      if gtkViews.hasKey(c.key):
        let v = gtkViews[c.key]
        discard XSetInputFocus(gtkXDpy, v.xid, RevertToParent, 0)
        discard XFlush(gtkXDpy)
        gtk_widget_grab_focus(v.wv)
    of gcAllow:
      if gtkViews.hasKey(c.key): gtkViews[c.key].hosts = c.hosts
    of gcPermit:
      if gtkViews.hasKey(c.key): gtkViews[c.key].permit = c.permit
    of gcBlock:
      # (the block list as WebKit's content rules: compiled, kept on disk)
      if webkit_user_content_filter_store_save == nil: return
      if c.text == "[]":
        if gtkFilter != nil:
          for v in gtkViews.values: webkit_user_content_manager_remove_all_filters(v.ucm)
          webkit_user_content_filter_unref(gtkFilter)
          gtkFilter = nil
        return
      let dir = getCacheDir() / "retroui" / "webfilters"
      try: createDir(dir) except OSError: discard
      let store = webkit_user_content_filter_store_new(dir.cstring)
      let bytes = g_bytes_new(unsafeAddr c.text[0], csize_t(c.text.len))
      webkit_user_content_filter_store_save(store, "retro-blocked", bytes, nil,
                                            cast[pointer](onFilter), nil)
      g_bytes_unref(bytes)
    of gcClear:
      # (cookies, caches, the sites' storage: every kind WebKit keeps -- the
      #  bits of WebKitWebsiteDataTypes up to DOM_CACHE -- of all time)
      if webkit_web_context_get_website_data_manager != nil and
         webkit_website_data_manager_clear != nil:
        let m = webkit_web_context_get_website_data_manager(webkit_web_context_get_default())
        if m != nil: webkit_website_data_manager_clear(m, 0x3FFF, 0, nil, nil, nil)
    of gcQuit:
      # (every page let go, then GTK's loop ends: before the app's own end,
      #  which frees what this thread uses)
      for k, v in gtkViews: gtk_widget_destroy(v.win)
      gtkViews.clear()
      gtkKeyOf.clear()
      gtk_main_quit()

proc drain(data: pointer): cint {.cdecl, gcsafe.} =
  ## The app's orders, run in GTK's thread.
  var cmds: seq[GtkCmd]
  {.cast(gcsafe).}:
    withLock gtkLock: swap(cmds, gtkCmds)
  for c in cmds: exec(c)
  0

var gtkWarmAsked = false      # (0.99.35: `gtkWarm` asked for a web process ahead)

proc webkitLoop() {.thread.} =
  {.cast(gcsafe).}:
    if gtk_init_check(nil, nil) == 0:
      withLock gtkLock: gtkState = -1
      return
    gtkXDpy = gdk_x11_display_get_xdisplay(gdk_display_get_default())
    # the app's own address, and downloads, for every page
    let ctx = webkit_web_context_get_default()
    webkit_web_context_register_uri_scheme(ctx, "app", cast[pointer](onAppScheme), nil, nil)
    let sm = webkit_web_context_get_security_manager(ctx)
    webkit_security_manager_register_uri_scheme_as_secure(sm, "app")
    if webkit_security_manager_register_uri_scheme_as_cors_enabled != nil:
      webkit_security_manager_register_uri_scheme_as_cors_enabled(sm, "app")
    discard g_signal_connect_data(ctx, "download-started", cast[GCallback](onDownload), nil, nil, 0)
    # (0.99.35: a web process started ahead, while the app's window opens -- `webNativeWarm` --:
    # the first page's process is there when it comes, not started then)
    if gtkWarmAsked and webkit_web_context_prewarm != nil: webkit_web_context_prewarm(ctx)
    withLock gtkLock: gtkState = 2
    gtk_main()
    withLock gtkLock: gtkState = 3

# ---- in the app's thread --------------------------------------------------------------------------

proc gtkWarm() =
  ## (0.99.35) WebKitGTK loaded and its thread started now, not waited for, a web process
  ## started in it: what the first page waited for -- Retro Navigator's cold first frame, 3.9 s
  ## once -- done while the window opens.
  if gtkState != 0 or getEnv("DISPLAY").len == 0: return
  gtkState = 1
  if not loadGtk():
    gtkState = -1
    return
  gtkWarmAsked = true
  putEnv("GDK_BACKEND", "x11")
  if not startThread(gtkThread, webkitLoop, wait = false):
    gtkWarmAsked = false
    gtkState = 0                      # (asked again by the first page)

proc gtkStarted(): bool =
  ## (WebKitGTK loaded and its thread started -- the first call starts it, a second or so)
  if gtkState == 0:
    gtkState = 1
    if not loadGtk():
      gtkState = -1
      return false
    putEnv("GDK_BACKEND", "x11")      # (its windows go inside an X11 window)
    if not startThread(gtkThread, webkitLoop):
      gtkState = 0
      return false
  var waited = 0
  while true:
    var s: int
    withLock gtkLock: s = gtkState
    if s != 1 or waited >= 5000: break
    sleep(10)
    waited += 10
  var s: int
  withLock gtkLock: s = gtkState
  s == 2

webNativeTells = true                # (0.99.33: every change of a page told -- `shared`)

var
  displayKnown, displayOn: bool  # (an X server for WebKitGTK: asked once -- getEnv each frame, a copy)
  ownX: Process                  # (0.99.43: the run's own Xvfb)
  ownXPid: Pid                   # (... its number: what the end of the program goes by, below)

proc ownXServer(): bool =
  ## (0.99.43) A run with no screen and no X server -- RETRO_SNAPSHOT's, a script's in a
  ## sandbox -- has an Xvfb of its own for its pages where one is installed: WebKitGTK draws
  ## through X. Rate Monitor's 25: such a run's pages were the kit's own, its `webRun`s never
  ## answered. Xvfb's -terminate ends it with the program's last connection, killed or not.
  let exe = findExe("Xvfb")
  if exe.len == 0: return false
  # (-displayfd: it takes a free display itself and says its number when it takes connections --
  # a number chosen here and its socket waited for was too slow under load, and left servers)
  var n = ""
  try:
    ownX = startProcess(exe, args = ["-displayfd", "1", "-screen", "0", "1280x800x24", "-nolisten",
                                     "tcp", "-terminate"], options = {poStdErrToStdOut})
    var line = ""
    while n.len == 0 and ownX.outputStream.readLine(line):
      let t = line.strip
      if t.len > 0 and t.allCharsInSet(Digits): n = t
  except OSError, IOError:
    discard
  if n.len == 0:
    if ownX != nil:
      if ownX.running: ownX.terminate()
      ownX.close()
      ownX = nil
    return false
  putEnv("DISPLAY", ":" & n)
  # (0.99.47: by its number alone. The program's variables are let go of before the procs it asked
  # to run at its end: `ownX` asked there whether it ran read memory already freed)
  ownXPid = Pid(ownX.processID)
  addExitProc(proc () =
    if ownXPid > 0: discard kill(ownXPid, SIGTERM))
  true

proc webNativeFrames*(): bool =
  ## (0.99.19) Whether pages can be drawn in the app's frame (`webNativeFrame`): WebKitGTK in
  ## off-screen windows -- an X server is all it needs, not the X11 driver's window. (0.99.43) A
  ## run with no window of its own and no X server starts an Xvfb of its own (`ownXServer`).
  if not displayKnown:
    displayKnown = true
    displayOn = getEnv("DISPLAY").len > 0 or (headlessFrames and ownXServer())
  displayOn and gtkStarted() and framesLoaded()

proc webNativeAvailable*(): bool =
  ## Whether the system has a browser engine the kit can show pages in
  ## (WebKitGTK here, with the X11 driver's window). The first call starts
  ## it (a second or so). Not with the Wayland driver: there is no X11
  ## window to put pages in. (0.99.42) A run with no window of its own -- RETRO_SNAPSHOT's, the
  ## headless driver's -- has its pages drawn in its frame (`webNativeFrames`) where an X server
  ## is: a page's flow checked by a script, its picture in the snapshot.
  (x11Window() != 0 and gtkStarted()) or (headlessFrames and webNativeFrames())

proc send(c: sink GtkCmd) =
  if not gtkStarted(): return
  withLock gtkLock:
    if c.kind in {gcShow, gcFrame} and not gtkShared.hasKey(c.key):
      gtkShared[c.key] = WebNativeState(progress: 0)
    gtkCmds.add c
  discard g_idle_add(drain, nil)

proc webNativeShow*(key: string; r: Rect; url: string; zoom: float) =
  ## The page `key` placed at `r` (window pixels), showing `url`; `zoom`
  ## (> 0) the size of its text and pictures.
  var permit: set[WebPermission]
  withLock gtkLock: permit = gtkPermits.getOrDefault(key)
  let blocks = blockListNow()
  if blocks.gen != gtkBlockSent:
    # (the block list first: views made from here on get it once it is compiled)
    gtkBlockSent = blocks.gen
    send GtkCmd(kind: gcBlock, text: contentRules(blocks.hosts, blocks.patterns, blocks.spared))
  send GtkCmd(kind: gcShow, key: key, x: r.x, y: r.y, w: r.w, h: r.h, parent: x11Window(),
              text: url, zoom: zoom, permit: permit, start: startScriptOf(key))

proc webNativeCut*(key: string; w, h: int; holes: openArray[Rect]): bool =
  ## (0.99.48) The view of page `key`, `w` x `h` pixels, with `holes` (its own pixels) left open: the
  ## app's menu over it shows there, the page alive round it. None: whole again. False: it cannot.
  if XShapeCombineRectangles == nil or XShapeCombineMask == nil: return false
  send GtkCmd(kind: gcCut, key: key, w: w, h: h, holes: @holes)
  true

proc webNativeFrame*(key: string; w, h: int; url: string; zoom: float) =
  ## (0.99.19) The page `key` in a window of its own off the screen, `w` x `h` pixels, showing
  ## `url`: its pictures come through `webNativePicture`, what the user does to it through
  ## `webNativeInput`. The page's other calls -- `webNativeRun`, `webNativeTake`... -- as for a
  ## page shown (`webNativeShow`, the other way: shown again so, the off-screen window goes).
  var permit: set[WebPermission]
  withLock gtkLock: permit = gtkPermits.getOrDefault(key)
  let blocks = blockListNow()
  if blocks.gen != gtkBlockSent:
    gtkBlockSent = blocks.gen
    send GtkCmd(kind: gcBlock, text: contentRules(blocks.hosts, blocks.patterns, blocks.spared))
  send GtkCmd(kind: gcFrame, key: key, w: w, h: h, text: url, zoom: zoom, permit: permit,
              start: startScriptOf(key))

proc webNativePicture*(key: string; into: var Bitmap): bool =
  ## (0.99.19) The framed page's newest picture copied into `into` (made, or made again at its
  ## size) when it is newer than the one taken last: true then, `into` marked changed.
  if gtkState != 2: return false
  var pic: Bitmap
  var ver: int
  withLock gtkLock:
    let f = gtkFrames.getOrDefault(key)
    if f.pic != nil and f.ver != gtkSeen.getOrDefault(key):
      pic = f.pic
      ver = f.ver
  if pic == nil: return false
  gtkSeen[key] = ver
  if into == nil or into.w != pic.w or into.h != pic.h:
    into = newBitmap(pic.w, pic.h)
    into.opaque = true
  copyMem(addr into.px[0], unsafeAddr pic.px[0], pic.px.len * 4)
  changed(into)
  true

proc webNativeInput*(key: string; e: WebInput) =
  ## (0.99.19) What the user did to the framed page `key`, given to it as GTK's events.
  if gtkState == 2: send GtkCmd(kind: gcInput, key: key, input: e)

var gtkReads = 0     # (under the lock, 0.99.44) the pages `webRead` made: each one's key

proc webNativeSetting*(key, name, value: string) =
  ## (0.99.61) A page's own setting (`webSetting`): "ua", what its view calls itself ("" its own name), loaded again
  ## where it is open. (WebKitGTK asks as a computer already: "desktop" needs nothing.)
  if name != "ua": return
  withLock gtkLock:
    if value.len > 0: gtkAgents[key] = value.multiReplace(("\n", " "), ("\r", " ")) else: gtkAgents.del key
  if gtkState == 2: send GtkCmd(kind: gcAgent, key: key, text: value.multiReplace(("\n", " "), ("\r", " ")))

proc gtkAgentName(): string =
  ## (`webDefaultAgent` here: asked of WebKitGTK on its thread, once)
  withLock gtkLock: result = gtkOwnAgent
  if result.len == 0:
    if not displayKnown or not displayOn:
      displayKnown = true
      displayOn = getEnv("DISPLAY").len > 0 or ownXServer()
    if not displayOn or not gtkStarted(): return ""
    send GtkCmd(kind: gcAgent)
    for _ in 0 ..< 600:
      withLock gtkLock: result = gtkOwnAgent
      if result.len > 0: break
      sleep(5)
  result = result.strip

proc gtkRead(url, script, ready: string; timeoutMs: int; agent = ""): tuple[answer, error: string] =
  ## (0.99.44) `webRead` here: the page in an off-screen window of its own (an X server is all it
  ## needs -- the run's own Xvfb where there is none, as `webNativeFrames`'), `ready` asked every half
  ## second once it has loaded, `script` run, what it gave posted back as JSON; the page let go.
  ## The thread that asks waits; GTK's own does the work.
  {.cast(gcsafe).}:
    if not displayKnown or not displayOn:
      displayKnown = true
      displayOn = getEnv("DISPLAY").len > 0 or ownXServer()
    if not displayOn: return ("", "no X server for WebKitGTK (Xvfb is not installed)")
    if not gtkStarted() or not framesLoaded():
      return ("", "WebKitGTK is not there (libwebkit2gtk-4.1 or 4.0)")
    var key: string
    withLock gtkLock:
      inc gtkReads
      key = ReadMark & "read" & $gtkReads
      if agent.len > 0: gtkAgents[key] = agent.multiReplace(("\n", " "), ("\r", " "))
    send GtkCmd(kind: gcFrame, key: key, w: 1280, h: 900, text: url, zoom: 1.0)
    # (as Android's: `ready` that throws is not ready; the script's value or its error as JSON)
    let js = "(function(){if(window.__retroRead)return;try{if(!(" &
             (if ready.len > 0: ready else: "true") & "))return;}catch(e){return;}" &
             "window.__retroRead=1;var m;try{m=JSON.stringify({ok:(0,eval)(" & escapeJson(script) &
             ")});}catch(e){m=JSON.stringify({error:String(e)});}retro.post('\u0002read'+m);})()"
    let start = epochTime()
    var asked = -1.0
    result = ("", "took longer than " & $(timeoutMs div 1000) & " s")
    block waiting:
      while (epochTime() - start) * 1000 < float(timeoutMs):
        sleep(40)
        var notes: seq[string]
        var progress = 0
        withLock gtkLock:
          if gtkShared.hasKey(key):
            progress = gtkShared[key].progress
            swap(notes, gtkShared[key].notes)
        for n in notes:
          if n.startsWith("\2fail"):
            result = ("", n[5 .. ^1])
            break waiting
          if n.startsWith("\2read"):
            result = (n[5 .. ^1], "")
            break waiting
        if progress >= 100 and epochTime() - asked >= 0.5:
          asked = epochTime()
          send GtkCmd(kind: gcRun, key: key, text: js)
      if ready.len > 0: result = ("", "not ready in time")
    send GtkCmd(kind: gcClose, key: key)
    withLock gtkLock:
      gtkShared.del key
      gtkFrames.del key
      gtkAgents.del key

proc webNativeSnap*(key: string) =
  ## A picture of the page as it is on the screen now (WebKit's): in a
  ## later `webNativeTake`'s `snapshot`.
  if gtkState == 2: send GtkCmd(kind: gcSnap, key: key)

proc webNativePermit*(key: string; allowed: set[WebPermission]) =
  ## What the page may use when it asks (the rest is refused).
  withLock gtkLock: gtkPermits[key] = allowed
  if gtkState == 2: send GtkCmd(kind: gcPermit, key: key, permit: allowed)

proc webNativeAppUrl*(path: string): string =
  ## The address of the file `path` of the app's folder (`webNativeAppFolder`).
  "app://local/" & path.strip(chars = {'/'})

proc webNativeShutdown*() =
  ## Every page let go and the engine stopped, before the app ends (GTK's
  ## thread would go on using what the app's end frees).
  if gtkState != 2: return
  send GtkCmd(kind: gcQuit)
  var waited = 0
  while waited < 3000:
    var s: int
    withLock gtkLock: s = gtkState
    if s != 2: break
    sleep(5)
    waited += 5
  # (0.99.43: its loop ended, its pages let go -- what the app's end frees is no longer used --, the
  # thread not waited for: WebKit's own end of the thread it lives on waited, at times for good, on
  # a run loop already gone -- a scripted run with pages hung at its end. The program's end,
  # `skipWebKitTeardown`, takes it with the rest)

proc webNativeClearData*() =
  ## Clears what WebKit keeps of the pages: cookies, its caches, the sites'
  ## storage.
  if gtkState == 2: send GtkCmd(kind: gcClear)

proc webNativeSuspend*(key: string) = discard
  ## (WebKit slows a hidden page's timers by itself)

proc webNativeSleep*(key: string) = send GtkCmd(kind: gcSleep, key: key)
  ## (0.99.33) The page asleep (`webSuspend`): its history and place kept, its view and its web
  ## process let go -- some 100 MB a page; shown again, it comes back where it was.

proc webNativeHide*(key: string) = send GtkCmd(kind: gcHide, key: key)
  ## Hides the page (kept with its place in history).

proc webNativeClose*(key: string) =
  ## Lets the page go.
  send GtkCmd(kind: gcClose, key: key)
  gtkSeen.del key
  if gtkState == 2:
    withLock gtkLock: gtkShared.del key

proc webNativeNav*(key: string; what: WebNav) = send GtkCmd(kind: gcNav, key: key, nav: what)
  ## Back, Forward, Reload or Stop in the page.

proc webNativeRun*(key: string; js: string) = send GtkCmd(kind: gcRun, key: key, text: js)
  ## Runs `js` in the page (what it posts comes as notes).

proc webNativeAllow*(key: string; hosts: seq[string]) =
  ## The hosts the page may open (none: any).
  send GtkCmd(kind: gcAllow, key: key, hosts: hosts)

proc webNativeMute*(key: string; on: bool): bool =
  ## The page's sound off or back, all of it -- its frames of other sites too (WebKitGTK 2.30
  ## and later); false where the engine cannot (the page's script does what it can then).
  if gtkState != 2 or webkit_web_view_set_is_muted == nil: return false
  send GtkCmd(kind: gcMute, key: key, x: ord(on))
  true

proc webNativeAutoplay*(key: string; on: bool) =
  ## The page's video and sound play without a tap first, or not (from its next play).
  if gtkState == 2: send GtkCmd(kind: gcAutoplay, key: key, x: ord(on))

proc webNativeFocus*(key: string) =
  ## The keyboard to the page, as a press in it gives it.
  if gtkState == 2: send GtkCmd(kind: gcFocus, key: key)

proc webNativeTake*(key: string): WebNativeState =
  ## The page now, and what it posted since the last look.
  if gtkState != 2: return
  withLock gtkLock:
    if gtkShared.hasKey(key):
      # (0.99.21: the address and the title given once after they changed -- `onChange` sets
      # them --, not copied at each look: "" both while they stay the same)
      var u, t: string
      swap(u, gtkShared[key].url)
      swap(t, gtkShared[key].title)
      result = gtkShared[key]
      result.url = move u
      result.title = move t
      gtkShared[key].notes.setLen(0)
      gtkShared[key].appKeys.setLen(0)
      gtkShared[key].blocked.setLen(0)
      gtkShared[key].asked.setLen(0)
      gtkShared[key].snapshot = nil
      # (a download finished or failed is told once)
      var keep: seq[WebDownload]
      for d in gtkShared[key].downloads:
        if not (d.done or d.failed): keep.add d
      gtkShared[key].downloads = keep
