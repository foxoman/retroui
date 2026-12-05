package org.retro;

import android.app.Activity;
import android.app.UiModeManager;
import android.content.Context;
import android.content.res.Configuration;

/** A TV (0.99.1): Android TV's own mode, or a box with the leanback launcher's feature -- where
 *  the arrows of a remote move the focus from control to control (`arrowFocus`). */
final class RetroTv {
  public static String call(Activity a, String what, String[] args) {
    if (what.equals("is")) {
      try {
        UiModeManager m = (UiModeManager) a.getSystemService(Context.UI_MODE_SERVICE);
        if (m != null && m.getCurrentModeType() == Configuration.UI_MODE_TYPE_TELEVISION) return "1";
        if (a.getPackageManager().hasSystemFeature("android.software.leanback")) return "1";
      } catch (Throwable t) { }
      return "0";
    }
    return null;
  }
}
