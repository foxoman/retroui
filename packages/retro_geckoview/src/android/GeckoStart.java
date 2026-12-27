package org.retro.gecko;

import android.app.ActivityManager;
import android.content.ContentProvider;
import android.content.ContentValues;
import android.content.Context;
import android.database.Cursor;
import android.net.Uri;

/** (0.99.52, Qaws') Begins the engine as the app's process begins -- Android makes a process's providers before
 *  anything else of it --: its libraries load on their own threads while the window is made, and the first page
 *  asks the network sooner. Only where the last run showed a page in its first moments (RetroGecko.early): an
 *  app that opens one now and then holds nothing for it. It provides nothing.
 *
 *  Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net */
public final class GeckoStart extends ContentProvider {
  @Override public boolean onCreate() {
    try {
      // (for someone who opens the app: not when a widget or another app only asks something of it)
      ActivityManager.RunningAppProcessInfo now = new ActivityManager.RunningAppProcessInfo();
      ActivityManager.getMyMemoryState(now);
      Context c = getContext(), a = c.getApplicationContext();
      if (now.importance <= ActivityManager.RunningAppProcessInfo.IMPORTANCE_FOREGROUND) RetroGecko.early(a == null ? c : a);
    } catch (Throwable x) { }
    return true;
  }

  @Override public Cursor query(Uri u, String[] p, String s, String[] a, String o) { return null; }
  @Override public String getType(Uri u) { return null; }
  @Override public Uri insert(Uri u, ContentValues v) { return null; }
  @Override public int delete(Uri u, String s, String[] a) { return 0; }
  @Override public int update(Uri u, ContentValues v, String s, String[] a) { return 0; }
}
