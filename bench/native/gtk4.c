/* GTK 4: a GtkColumnView of 100,000 rows in three columns, scrolled as bench.nim's "list" scene
 * (common.h). cc gtk4.c $(pkg-config --cflags --libs gtk4) -O2 -o gtk4 */
#include <gtk/gtk.h>
#include <string.h>
#include "common.h"

static Bench bench;
static GtkAdjustment *adj;

static void setup(GtkSignalListItemFactory *f, GtkListItem *item, gpointer col) {
  (void)f; (void)col;
  GtkWidget *l = gtk_label_new("");
  gtk_label_set_xalign(GTK_LABEL(l), 0);
  gtk_list_item_set_child(item, l);
}

static void bind(GtkSignalListItemFactory *f, GtkListItem *item, gpointer col) {
  (void)f;
  char buf[96];
  rowText(buf, sizeof buf, (int)gtk_list_item_get_position(item));
  char *part = buf;
  for (int c = 0; c < GPOINTER_TO_INT(col); c++) part = strchr(part, '\t') + 1;
  char *end = strchr(part, '\t');
  if (end) *end = 0;
  gtk_label_set_text(GTK_LABEL(gtk_list_item_get_child(item)), part);
}

static gboolean tick(GtkWidget *w, GdkFrameClock *clock, gpointer d) {
  (void)w; (void)clock; (void)d;
  if (benchScrolling(&bench)) gtk_adjustment_set_value(adj, gtk_adjustment_get_value(adj) + STEP);
  if (benchFrame(&bench)) exit(0);
  return G_SOURCE_CONTINUE;
}

static void activate(GtkApplication *app, gpointer d) {
  (void)d;
  GtkWidget *win = gtk_application_window_new(app);
  gtk_window_set_default_size(GTK_WINDOW(win), 800, 600);
  GtkStringList *rows = gtk_string_list_new(NULL);
  for (int i = 0; i < ROWS; i++) gtk_string_list_append(rows, "");
  GtkColumnView *view = GTK_COLUMN_VIEW(gtk_column_view_new(
      GTK_SELECTION_MODEL(gtk_single_selection_new(G_LIST_MODEL(rows)))));
  const char *names[] = {"Time", "Level", "Message"};
  for (int c = 0; c < 3; c++) {
    GtkListItemFactory *f = gtk_signal_list_item_factory_new();
    g_signal_connect(f, "setup", G_CALLBACK(setup), GINT_TO_POINTER(c));
    g_signal_connect(f, "bind", G_CALLBACK(bind), GINT_TO_POINTER(c));
    GtkColumnViewColumn *col = gtk_column_view_column_new(names[c], f);
    if (c == 2) gtk_column_view_column_set_expand(col, TRUE);
    gtk_column_view_append_column(view, col);
  }
  GtkWidget *scroll = gtk_scrolled_window_new();
  gtk_scrolled_window_set_child(GTK_SCROLLED_WINDOW(scroll), GTK_WIDGET(view));
  adj = gtk_scrolled_window_get_vadjustment(GTK_SCROLLED_WINDOW(scroll));
  gtk_window_set_child(GTK_WINDOW(win), scroll);
  gtk_widget_add_tick_callback(scroll, tick, NULL, NULL);
  gtk_window_present(GTK_WINDOW(win));
}

int main(int argc, char **argv) {
  benchStart(&bench, "GTK 4");
  GtkApplication *app = gtk_application_new("net.foxoman.retroui.benchgtk", G_APPLICATION_NON_UNIQUE);
  g_signal_connect(app, "activate", G_CALLBACK(activate), NULL);
  return g_application_run(G_APPLICATION(app), argc, argv);
}
