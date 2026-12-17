package org.retro;

import android.content.ComponentName;
import android.content.Context;
import android.content.SharedPreferences;
import android.content.pm.ServiceInfo;
import android.os.Bundle;
import android.service.quicksettings.Tile;
import android.service.quicksettings.TileService;

/** (0.99.34) The app's tiles in Quick Settings (`retroapk --tile:"Label=action"`, up to three: T0,
 *  T1, T2, each with its action in its manifest entry): a press runs the app's onTile with the
 *  action, on a thread, the app's window open or not (RetroBackground.run); the app sets the tile
 *  on or off and its second line (tileState), kept in its settings and shown whenever the panel
 *  is opened.
 *
 *  Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net */
public class RetroTile extends TileService {
  public static class T0 extends RetroTile { }
  public static class T1 extends RetroTile { }
  public static class T2 extends RetroTile { }
  static final Class<?>[] Tiles = { T0.class, T1.class, T2.class };

  String action() {
    try {
      ServiceInfo si = getPackageManager().getServiceInfo(new ComponentName(this, getClass()), 128);  // GET_META_DATA
      Bundle m = si.metaData;
      return m == null ? "" : m.getString("org.retro.tileAction", "");
    } catch (Throwable t) {
      return "";
    }
  }

  static SharedPreferences prefs(Context c) {
    return c.getSharedPreferences("org.retro.tiles", Context.MODE_PRIVATE);
  }

  void show() {
    Tile t = getQsTile();
    if (t == null) return;
    String a = action();
    SharedPreferences p = prefs(this);
    t.setState(p.getBoolean(a + ".on", false) ? Tile.STATE_ACTIVE : Tile.STATE_INACTIVE);
    if (android.os.Build.VERSION.SDK_INT >= 29) {
      try {
        Tile.class.getMethod("setSubtitle", CharSequence.class).invoke(t, p.getString(a + ".text", ""));
      } catch (Throwable e) { }
    }
    t.updateTile();
  }

  @Override public void onStartListening() { show(); }

  @Override
  public void onClick() {
    RetroBackground.run(this, "tile", action(), null);
  }

  /** The tile of `action` on or off, its second line `text`: kept, and the tile asked to show
   *  it. False when the APK has no tile of that action. */
  public static boolean state(Context c, String action, boolean on, String text) {
    prefs(c).edit().putBoolean(action + ".on", on).putString(action + ".text", text).commit();
    boolean found = false;
    for (Class<?> k : Tiles) {
      try {
        ComponentName n = new ComponentName(c, k);
        ServiceInfo si = c.getPackageManager().getServiceInfo(n, 128);
        if (si.metaData == null || !action.equals(si.metaData.getString("org.retro.tileAction", ""))) continue;
        found = true;
        TileService.requestListeningState(c, n);
      } catch (Throwable t) { }
    }
    return found;
  }
}
