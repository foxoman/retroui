package org.retro;

import android.app.Activity;
import android.content.ContentResolver;
import android.content.ContentUris;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.database.Cursor;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.net.Uri;
import android.provider.CalendarContract;
import android.provider.ContactsContract;
import android.provider.MediaStore;
import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.util.HashMap;
import java.util.LinkedHashMap;

/** The user's own data for retroui/personal: contacts, calendar events, the photo library, each
 *  read once the user allowed it. Rows are apart by \u0001, fields by \u0002. Nim calls it
 *  through RetroNative (javaStatic "org.retro.RetroPersonal"). */
public final class RetroPersonal {
  private RetroPersonal() { }

  private static final HashMap<String, String> asked = new HashMap<String, String>();

  private static String[] perms(String what) {
    if (what.equals("contacts")) return new String[] { "android.permission.READ_CONTACTS" };
    if (what.equals("calendar")) return new String[] { "android.permission.READ_CALENDAR",
                                                        "android.permission.WRITE_CALENDAR" };
    if (android.os.Build.VERSION.SDK_INT >= 33) return new String[] { "android.permission.READ_MEDIA_IMAGES" };
    return new String[] { "android.permission.READ_EXTERNAL_STORAGE" };
  }

  /** "yes", "no" (asked and refused), "ask" (not asked yet) */
  public static String allowed(Activity a, String what) {
    String p = perms(what)[0];
    if (android.os.Build.VERSION.SDK_INT < 23 || a.checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED)
      return "yes";
    return asked.containsKey(what) ? "no" : "ask";
  }

  public static String ask(final Activity a, final String what) {
    if (allowed(a, what).equals("yes")) return "1";
    asked.put(what, "1");
    a.runOnUiThread(new Runnable() { public void run() {
      try { a.requestPermissions(perms(what), 7340); } catch (Throwable t) { }
    }});
    return "1";
  }

  private static String clean(String s) {
    return s == null ? "" : s.replace('\u0001', ' ').replace('\u0002', ' ');
  }

  // ---- contacts: name, phones (;), e-mails (;) ----
  public static String contacts(Activity a, int most) {
    if (!allowed(a, "contacts").equals("yes")) return "";
    ContentResolver cr = a.getContentResolver();
    LinkedHashMap<Long, String[]> got = new LinkedHashMap<Long, String[]>();
    Cursor c = null;
    try {
      c = cr.query(ContactsContract.Data.CONTENT_URI,
          new String[] { ContactsContract.Data.CONTACT_ID, ContactsContract.Data.DISPLAY_NAME,
                         ContactsContract.Data.MIMETYPE, ContactsContract.Data.DATA1 },
          ContactsContract.Data.MIMETYPE + " IN (?, ?)",
          new String[] { ContactsContract.CommonDataKinds.Phone.CONTENT_ITEM_TYPE,
                         ContactsContract.CommonDataKinds.Email.CONTENT_ITEM_TYPE },
          ContactsContract.Data.DISPLAY_NAME + " COLLATE NOCASE");
      while (c != null && c.moveToNext()) {
        long id = c.getLong(0);
        String[] e = got.get(id);
        if (e == null) {
          if (got.size() >= most) continue;
          e = new String[] { clean(c.getString(1)), "", "" };
          got.put(id, e);
        }
        String v = clean(c.getString(3)).replace(";", ",");
        int k = ContactsContract.CommonDataKinds.Phone.CONTENT_ITEM_TYPE.equals(c.getString(2)) ? 1 : 2;
        if (v.length() > 0) e[k] = e[k].length() == 0 ? v : e[k] + ";" + v;
      }
    } catch (Throwable t) {
    } finally { if (c != null) c.close(); }
    StringBuilder b = new StringBuilder();
    for (String[] e : got.values()) {
      if (b.length() > 0) b.append('\u0001');
      b.append(e[0]).append('\u0002').append(e[1]).append('\u0002').append(e[2]);
    }
    return b.toString();
  }

  // ---- calendar events between two times (ms): title, start, end, place, all day ----
  public static String events(Activity a, long from, long to) {
    if (!allowed(a, "calendar").equals("yes")) return "";
    Uri.Builder u = CalendarContract.Instances.CONTENT_URI.buildUpon();
    ContentUris.appendId(u, from);
    ContentUris.appendId(u, to);
    StringBuilder b = new StringBuilder();
    Cursor c = null;
    try {
      c = a.getContentResolver().query(u.build(),
          new String[] { CalendarContract.Instances.TITLE, CalendarContract.Instances.BEGIN,
                         CalendarContract.Instances.END, CalendarContract.Instances.EVENT_LOCATION,
                         CalendarContract.Instances.ALL_DAY },
          null, null, CalendarContract.Instances.BEGIN);
      while (c != null && c.moveToNext()) {
        if (b.length() > 0) b.append('\u0001');
        b.append(clean(c.getString(0))).append('\u0002').append(c.getLong(1)).append('\u0002')
         .append(c.getLong(2)).append('\u0002').append(clean(c.getString(3))).append('\u0002')
         .append(c.getInt(4));
      }
    } catch (Throwable t) {
    } finally { if (c != null) c.close(); }
    return b.toString();
  }

  /** The calendar app with a new event filled in: the user saves it (no permission). */
  public static String addEvent(final Activity a, final String title, final long from, final long to,
                                final String place, final String notes) {
    a.runOnUiThread(new Runnable() { public void run() {
      try {
        a.startActivity(new Intent(Intent.ACTION_INSERT).setData(CalendarContract.Events.CONTENT_URI)
            .putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, from)
            .putExtra(CalendarContract.EXTRA_EVENT_END_TIME, to)
            .putExtra(CalendarContract.Events.TITLE, title)
            .putExtra(CalendarContract.Events.EVENT_LOCATION, place)
            .putExtra(CalendarContract.Events.DESCRIPTION, notes));
      } catch (Throwable t) { }
    }});
    return "1";
  }

  // ---- the photo library: uri, taken (ms), width, height, name ----
  public static String photos(Activity a, int most) {
    if (!allowed(a, "photos").equals("yes")) return "";
    StringBuilder b = new StringBuilder();
    Cursor c = null;
    try {
      c = a.getContentResolver().query(MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
          new String[] { MediaStore.Images.Media._ID, MediaStore.Images.Media.DATE_TAKEN,
                         MediaStore.Images.Media.WIDTH, MediaStore.Images.Media.HEIGHT,
                         MediaStore.Images.Media.DISPLAY_NAME },
          null, null, MediaStore.Images.Media.DATE_TAKEN + " DESC");
      int n = 0;
      while (c != null && c.moveToNext() && n < most) {
        Uri u = ContentUris.withAppendedId(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, c.getLong(0));
        if (b.length() > 0) b.append('\u0001');
        b.append(u.toString()).append('\u0002').append(c.getLong(1)).append('\u0002').append(c.getInt(2))
         .append('\u0002').append(c.getInt(3)).append('\u0002').append(clean(c.getString(4)));
        n++;
      }
    } catch (Throwable t) {
    } finally { if (c != null) c.close(); }
    return b.toString();
  }

  /** A photo of the library as PNG bytes, at most `side` pixels on its long side, as base64. */
  public static String photo(Activity a, String uri, int side) {
    try {
      ContentResolver cr = a.getContentResolver();
      Uri u = Uri.parse(uri);
      BitmapFactory.Options o = new BitmapFactory.Options();
      o.inJustDecodeBounds = true;
      InputStream in = cr.openInputStream(u);
      BitmapFactory.decodeStream(in, null, o);
      in.close();
      int k = 1;
      while (Math.max(o.outWidth, o.outHeight) / (k * 2) >= side) k *= 2;
      BitmapFactory.Options o2 = new BitmapFactory.Options();
      o2.inSampleSize = k;
      in = cr.openInputStream(u);
      Bitmap bm = BitmapFactory.decodeStream(in, null, o2);
      in.close();
      if (bm == null) return "";
      float s = Math.min(1f, (float) side / Math.max(bm.getWidth(), bm.getHeight()));
      if (s < 1f) bm = Bitmap.createScaledBitmap(bm, Math.max(1, Math.round(bm.getWidth() * s)),
                                                 Math.max(1, Math.round(bm.getHeight() * s)), true);
      ByteArrayOutputStream out = new ByteArrayOutputStream();
      bm.compress(Bitmap.CompressFormat.PNG, 100, out);
      return android.util.Base64.encodeToString(out.toByteArray(), android.util.Base64.NO_WRAP);
    } catch (Throwable t) { return ""; }
  }
}
