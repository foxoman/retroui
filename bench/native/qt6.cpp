// Qt 6 Widgets: a QTableView of 100,000 rows in three columns (a model that makes each row's
// text when it is drawn), scrolled as bench.nim's "list" scene (common.h).
// c++ -std=c++17 -fPIC qt6.cpp $(pkg-config --cflags --libs Qt6Widgets) -O2 -o qt6
#include <QApplication>
#include <QTableView>
#include <QAbstractTableModel>
#include <QScrollBar>
#include <QHeaderView>
#include <QTimer>
#include <QEvent>
#include <cstring>
#include "common.h"

static Bench bench;

class Rows : public QAbstractTableModel {
public:
  int rowCount(const QModelIndex &) const override { return ROWS; }
  int columnCount(const QModelIndex &) const override { return 3; }
  QVariant data(const QModelIndex &i, int role) const override {
    if (role != Qt::DisplayRole) return {};
    char buf[96];
    rowText(buf, sizeof buf, i.row());
    char *part = buf;
    for (int c = 0; c < i.column(); c++) part = strchr(part, '\t') + 1;
    char *end = strchr(part, '\t');
    if (end) *end = 0;
    return QString::fromLatin1(part);
  }
};

// (each frame painted: counted, the next scroll asked)
class Painted : public QObject {
public:
  QTableView *view;
  bool eventFilter(QObject *o, QEvent *e) override {
    if (e->type() == QEvent::Paint) QTimer::singleShot(0, [this] { frame(); });
    return QObject::eventFilter(o, e);
  }
  bool queued = false;
  void frame() {
    if (benchFrame(&bench)) QApplication::exit(0);
    if (benchScrolling(&bench)) {
      auto *b = view->verticalScrollBar();
      b->setValue(b->value() + STEP);
    } else {
      QTimer::singleShot(16, [this] { view->viewport()->update(); });
    }
  }
};

int main(int argc, char **argv) {
  benchStart(&bench, "Qt 6");
  QApplication app(argc, argv);
  Rows rows;
  QTableView view;
  view.setModel(&rows);
  view.setVerticalScrollMode(QAbstractItemView::ScrollPerPixel);
  view.verticalHeader()->setVisible(false);
  view.verticalHeader()->setDefaultSectionSize(20);
  view.horizontalHeader()->setStretchLastSection(true);
  view.resize(800, 600);
  Painted p;
  p.view = &view;
  view.viewport()->installEventFilter(&p);
  view.show();
  return app.exec();
}
