package org.retro;

import android.app.Activity;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.Context;
import android.net.Uri;
import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;

/** retroui/imaging's pictures on the clipboard (0.99.11): "copy" path -- the app's PNG file put
 *  on the clipboard, through the app's own files provider (content://<app>.files/...), which the
 *  system lets the app that pastes it read --; "paste" path -- the clipboard's picture (any
 *  app's, an image/... address) written to path: "1", or "" when there is none.
 *
 *  Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net */
public class RetroClip {
  public static String call(Activity a, String what, String[] args) {
    if (args.length < 1) return "";
    try {
      ClipboardManager cm = (ClipboardManager) a.getSystemService(Context.CLIPBOARD_SERVICE);
      if (cm == null) return "";
      if (what.equals("copy")) {
        Uri u = Uri.parse("content://" + a.getPackageName() + ".files" +
                          new File(args[0]).getAbsolutePath());
        cm.setPrimaryClip(ClipData.newUri(a.getContentResolver(), "picture", u));
        return "1";
      }
      if (!what.equals("paste")) return "";
      ClipData c = cm.getPrimaryClip();
      if (c == null) return "";
      for (int i = 0; i < c.getItemCount(); i++) {
        Uri u = c.getItemAt(i).getUri();
        if (u == null) continue;
        String type = a.getContentResolver().getType(u);
        if (type == null || !type.startsWith("image/")) continue;
        InputStream in = a.getContentResolver().openInputStream(u);
        if (in == null) continue;
        FileOutputStream out = new FileOutputStream(args[0]);
        byte[] buf = new byte[65536];
        long total = 0;
        int n;
        while ((n = in.read(buf)) > 0 && total < 64L * 1024 * 1024) {
          out.write(buf, 0, n);
          total += n;
        }
        out.close();
        in.close();
        return "1";
      }
    } catch (Exception e) {
      // (no clipboard, the picture's app gone: none)
    }
    return "";
  }
}
