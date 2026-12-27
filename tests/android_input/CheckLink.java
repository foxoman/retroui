package org.retro;

import android.content.Intent;

/** (0.99.51) A link another app opens the app with: `takeLink` has it, once, and it is no file "opened with". */
public final class CheckLink {
  static int passed;

  static void check(boolean ok, String what) {
    if (!ok) throw new AssertionError(what);
    passed++;
    System.out.println("  ok   " + what);
  }

  static Intent view(String data) {
    Intent i = new Intent(Intent.ACTION_VIEW);
    i.dataString = data;
    return i;
  }

  public static void main(String[] args) {
    Intent link = view("https://example.org/a?b=1");
    check("https://example.org/a?b=1".equals(RetroDevice.linkOf(link)), "a link is one before it is taken");
    RetroDevice.takeLink(link);
    check("https://example.org/a?b=1".equals(RetroDevice.takeLink()), "taken, it is the app's");
    check("".equals(RetroDevice.takeLink()), "... once");
    RetroDevice.takeLink(link);
    check("".equals(RetroDevice.takeLink()), "... not again when the activity is made again");
    for (String d : new String[] { "content://files/1", "file:///sdcard/a.txt", null })
      check(RetroDevice.linkOf(view(d)) == null, "no link, left to sharedIn: " + d);
    Intent send = view("https://example.org/");
    send.setAction(Intent.ACTION_SEND);
    check(RetroDevice.linkOf(send) == null, "a share is no link");
    Intent old = view("https://example.org/old");
    old.flags = Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY | 0x10000000;
    RetroDevice.takeLink(old);
    check("".equals(RetroDevice.takeLink()) && RetroDevice.fromRecents(old), "opened from the recent apps: its old link is none now");
    System.out.println("android_input: " + passed + " checks of links passed");
  }
}
