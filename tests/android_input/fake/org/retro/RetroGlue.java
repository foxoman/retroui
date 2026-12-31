package org.retro;
/** (what Java posts for the app, written down) */
public class RetroGlue {
  public static final java.util.ArrayList<String> posted = new java.util.ArrayList<String>();
  public static void post(String channel, String event, String data) { posted.add(channel + "|" + event + "|" + data); }
}
