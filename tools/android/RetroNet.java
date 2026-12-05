package org.retro;

import android.app.Activity;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.lang.reflect.Field;
import java.net.HttpURLConnection;
import java.net.InetSocketAddress;
import java.net.ProtocolException;
import java.net.Socket;
import java.net.SocketTimeoutException;
import java.net.URL;
import java.security.cert.X509Certificate;
import java.util.HashMap;
import javax.net.ssl.HttpsURLConnection;
import javax.net.ssl.SSLContext;
import javax.net.ssl.SSLSocket;
import javax.net.ssl.SSLSocketFactory;
import javax.net.ssl.TrustManager;
import javax.net.ssl.X509TrustManager;

/** Downloads for retro's asset store (src/retro/assetfetch.nim) and web
 *  requests for retro/http. The native side calls "net.what" with
 *  tab-separated arguments, from any thread (its download workers):
 *  "net.download" url, dest, user agent, timeout in ms[, headers[, "r"]]
 *  downloads url into the file dest (through dest + ".part", renamed when
 *  whole) and answers "1", or "e" and what went wrong. With "r" a part
 *  there already is gone on with (a Range request; from the start when the
 *  server does not take one); the file dest + ".stop" there ends it
 *  ("estopped"), the part kept. Headers ("Name: value", split
 *  by "\r": an API's key) go only to the address's own host. Redirects are followed by hand, also
 *  from http to https and back, which HttpURLConnection does not do; an
 *  http address the app may not use (Android 9 and later, unless the APK
 *  was made with --cleartext) is asked for as https.
 *  "net.request" method, url, headers, timeout in ms, body file, answer
 *  file, follow ("1"/"0") sends one request of any method (PATCH too) with
 *  the bytes of the body file ("": none), writes the answer's body into the
 *  answer file and answers the status and the headers ("200\nname: value\n
 *  ..."), or "e" and why no answer came. Redirects are followed by hand
 *  when asked; Authorization and Cookie go only to the first host.
 *  "net.available" answers "1".
 *  "net.tls.open" host, port, tls ("1"/"0"), insecure, timeout in ms opens
 *  a connection (retro/netconn: IMAP, SMTP), encrypted at once when tls:
 *  "o" and its number, or "e" and why not. "net.tls.start" number, host,
 *  insecure encrypts it from there (STARTTLS); "net.tls.write" number,
 *  base64 sends; "net.tls.read" number, most reads what came: "d" and
 *  base64, "c" closed, "t" no answer in the timeout; "net.tls.close"
 *  number. The certificate is checked against Android's authorities and
 *  for the host's name, unless insecure. */
public class RetroNet {
  static final HashMap<Integer, Socket> socks = new HashMap<Integer, Socket>();
  static int nextSock = 1;

  public static String call(Activity a, String what, String[] args) {
    if (what.equals("available")) return "1";
    if (what.startsWith("tls.")) {
      try {
        return tls(what.substring(4), args);
      } catch (SocketTimeoutException e) {
        return "t";
      } catch (Throwable t) {
        String m = t.getMessage();
        return "e" + (m != null ? m : t.getClass().getSimpleName());
      }
    }
    if (what.equals("request")) {
      if (args.length < 7) return "emissing arguments";
      int ms = 60000;
      try { ms = Math.max(1000, Integer.parseInt(args[3].trim())); } catch (Throwable t) { }
      boolean keep = args.length > 7 && args[7].equals("1");
      return request(args[0], args[1], args[2], ms, args[4], args[5], args[6].equals("1"), keep);
    }
    if (what.equals("read")) {
      // (0.99.1: a kept answer's next piece to a file, its size back; 0 at its end)
      if (args.length < 3) return "emissing arguments";
      return readKept(args[0], args[1], args[2]);
    }
    if (what.equals("close")) {
      if (args.length > 0) closeKept(args[0]);
      return "";
    }
    if (what.equals("download")) {
      if (args.length < 2) return "eno address";
      String ua = args.length > 2 && args[2].length() > 0 ? args[2] : "RetroApp";
      int ms = 60000;
      if (args.length > 3) {
        try { ms = Math.max(1000, Integer.parseInt(args[3].trim())); } catch (Throwable t) { }
      }
      String hs = args.length > 4 ? args[4] : "";
      boolean resume = args.length > 5 && args[5].equals("r");
      return download(args[0], args[1], ua, ms, hs, resume);
    }
    return null;
  }

  /** Whether the app may use plain http to host (null: any): Android 9 and
   *  later say no unless the manifest allows it (retroapk --cleartext). */
  static boolean cleartextAllowed(String host) {
    try {
      android.security.NetworkSecurityPolicy p = android.security.NetworkSecurityPolicy.getInstance();
      if (host == null) return p.isCleartextTrafficPermitted();
      // (by host from Android 7: by reflection, the stubs the dex is built with are older)
      return (Boolean) p.getClass().getMethod("isCleartextTrafficPermitted", String.class).invoke(p, host);
    } catch (Throwable t) { return true; }
  }

  /** u, or its https twin where plain http is not allowed: most servers
   *  answer both, and a redirect to http would otherwise end the download. */
  static URL secure(URL u) {
    if (!u.getProtocol().equals("http") || cleartextAllowed(u.getHost())) return u;
    try {
      return new URL("https", u.getHost(), u.getPort() == 80 ? -1 : u.getPort(), u.getFile());
    } catch (Throwable t) { return u; }
  }

  /** The address url's redirects end at (HEAD requests, followed by hand,
   *  http asked for as https where it is not allowed): for the system's
   *  player, which cannot change http to https itself. url as it was when
   *  a server does not answer. Not on the UI thread. */
  static String finalAddress(String url, String ua, int ms) {
    try {
      URL u = secure(new URL(url));
      boolean head = true;
      for (int hops = 0; hops < 12; hops++) {
        HttpURLConnection c = (HttpURLConnection) u.openConnection();
        try {
          c.setInstanceFollowRedirects(false);
          c.setConnectTimeout(ms);
          c.setReadTimeout(ms);
          c.setRequestProperty("User-Agent", ua);
          // (HEAD, or the first two bytes where a server will not answer HEAD)
          if (head) c.setRequestMethod("HEAD"); else c.setRequestProperty("Range", "bytes=0-1");
          int code = c.getResponseCode();
          if (head && (code == 405 || code == 501 || code == 403)) { head = false; continue; }
          String loc = c.getHeaderField("Location");
          if (code < 300 || code >= 400 || loc == null || loc.length() == 0) break;
          u = secure(new URL(u, loc));
        } finally { c.disconnect(); }
      }
      return u.toString();
    } catch (Throwable t) { return url; }
  }

  static String download(String url, String dest, String ua, int ms, String headers, boolean resume) {
    File out = new File(dest);
    File part = new File(dest + ".part");
    File stop = new File(dest + ".stop");
    long from = resume && part.isFile() ? part.length() : 0;
    boolean kept = false;
    HttpURLConnection c = null;
    try {
      File dir = out.getParentFile();
      if (dir != null && !dir.isDirectory()) dir.mkdirs();
      URL u = new URL(url);
      String home = u.getHost();
      for (int hops = 0; ; hops++) {
        if (hops > 10) return "etoo many redirects";
        u = secure(u);
        String p = u.getProtocol();
        if (!p.equals("http") && !p.equals("https")) return "eunsupported address: " + u;
        c = (HttpURLConnection) u.openConnection();
        c.setInstanceFollowRedirects(false);
        c.setConnectTimeout(ms);
        c.setReadTimeout(ms);
        c.setUseCaches(false);
        c.setRequestProperty("User-Agent", ua);
        if (from > 0) c.setRequestProperty("Range", "bytes=" + from + "-");
        if (headers != null && headers.length() > 0 && u.getHost().equalsIgnoreCase(home)) {
          for (String h : headers.split("\r")) {
            int k = h.indexOf(':');
            if (k > 0) c.setRequestProperty(h.substring(0, k).trim(), h.substring(k + 1).trim());
          }
        }
        int code = c.getResponseCode();
        if (code >= 300 && code < 400 && code != 304) {
          String loc = c.getHeaderField("Location");
          c.disconnect();
          c = null;
          if (loc == null || loc.length() == 0)
            return "ethe server answered " + code + " without a new address";
          u = new URL(u, loc);
          continue;
        }
        if (code == 416 && from > 0) {
          // (the part is whole already, or longer than the file: from the start)
          c.disconnect();
          c = null;
          part.delete();
          from = 0;
          u = new URL(url);
          continue;
        }
        if (code == 200) from = 0;          // (no Range taken: from the start)
        else if (code != 206) return "ethe server answered " + code;
        break;
      }
      long want = -1;
      try {
        String len = c.getHeaderField("Content-Length");
        // (a gzip answer HttpURLConnection unpacks has another length)
        String enc = c.getContentEncoding();
        if (len != null && (enc == null || enc.equals("identity"))) want = Long.parseLong(len.trim());
      } catch (Throwable t) { }
      long got = 0;
      InputStream in = c.getInputStream();
      OutputStream os = new FileOutputStream(part, from > 0);
      try {
        byte[] buf = new byte[65536];
        int n;
        long looked = 0;
        while ((n = in.read(buf)) > 0) {
          os.write(buf, 0, n);
          got += n;
          if (got - looked >= (1 << 20)) {
            looked = got;
            if (stop.exists()) {
              kept = true;
              return "estopped";
            }
          }
        }
      } finally {
        try { os.close(); } catch (Throwable t) { }
        try { in.close(); } catch (Throwable t) { }
      }
      if (want >= 0 && got != want) {
        if (!resume) part.delete();
        return "ethe download was cut off (" + got + " of " + want + " bytes)";
      }
      if (out.exists()) out.delete();
      if (!part.renameTo(out)) {
        part.delete();
        return "ecannot write " + dest;
      }
      return "1";
    } catch (Throwable t) {
      if (!resume) part.delete();
      String m = t.getMessage();
      return "e" + (m != null && m.length() > 0 ? m : t.toString());
    } finally {
      if (c != null) c.disconnect();
      if (!kept && !resume && part.isFile() && !out.isFile()) part.delete();
    }
  }

  /** HttpURLConnection refuses the methods it does not know -- PATCH,
   *  which Microsoft Graph needs. Then the method goes into its field by
   *  reflection, and into the field of the connection an https one hands
   *  its work to (its "delegate"); false when it could not be set. */
  static boolean setMethod(HttpURLConnection c, String m) {
    try {
      c.setRequestMethod(m);
      return true;
    } catch (ProtocolException e) {
      // (refused: by hand below)
    }
    try {
      Field f = HttpURLConnection.class.getDeclaredField("method");
      f.setAccessible(true);
      f.set(c, m);
      for (Class<?> k = c.getClass(); k != null && k != HttpURLConnection.class; k = k.getSuperclass()) {
        Field d;
        try {
          d = k.getDeclaredField("delegate");
        } catch (NoSuchFieldException e) {
          continue;
        }
        d.setAccessible(true);
        Object o = d.get(c);
        if (o instanceof HttpURLConnection) f.set(o, m);
        break;
      }
    } catch (Throwable t) {
      return false;
    }
    return m.equals(c.getRequestMethod());
  }

  /** An answer read as it comes (`keep`): its connection, its body and how much of it is wanted. */
  static final class Kept {
    HttpURLConnection c;
    InputStream in;
    long want, got;
  }
  static final HashMap<Integer, Kept> kept = new HashMap<Integer, Kept>();
  static int nextKept = 1;

  static String readKept(String id, String path, String most) {
    Kept k;
    synchronized (kept) { k = kept.get(Integer.parseInt(id.trim())); }
    if (k == null) return "ethe answer is closed";
    int cap = 262144;
    try { cap = Math.max(4096, Integer.parseInt(most.trim())); } catch (Throwable t) { }
    byte[] buf = new byte[cap];
    int n = 0;
    try {
      // (a few reads to fill it: fewer calls from Nim; one that gives nothing is the end)
      while (n < cap) {
        int r = k.in == null ? -1 : k.in.read(buf, n, cap - n);
        if (r <= 0) break;
        n += r;
        if (k.in.available() <= 0) break;
      }
      k.got += n;
      if (n == 0 && k.want >= 0 && k.got != k.want)
        return "ethe answer was cut off (" + k.got + " of " + k.want + " bytes)";
      OutputStream os = new FileOutputStream(path);
      try { os.write(buf, 0, n); } finally { os.close(); }
      return Integer.toString(n);
    } catch (java.net.SocketTimeoutException t) {
      return "eno answer from the server in time";
    } catch (Throwable t) {
      String m = t.getMessage();
      return "e" + (m != null && m.length() > 0 ? m : t.toString());
    }
  }

  static void closeKept(String id) {
    Kept k;
    synchronized (kept) { k = kept.remove(Integer.parseInt(id.trim())); }
    if (k == null) return;
    if (k.in != null) try { k.in.close(); } catch (Throwable t) { }
    k.c.disconnect();
  }

  static String request(String method, String url, String headers, int ms,
                        String bodyPath, String outPath, boolean follow, boolean keep) {
    HttpURLConnection c = null;
    File body = bodyPath.length() > 0 ? new File(bodyPath) : null;
    boolean dropType = false;
    try {
      URL u = new URL(url);
      String home = u.getHost();
      for (int hops = 0; ; hops++) {
        if (hops > 10) return "etoo many redirects";
        u = secure(u);
        String p = u.getProtocol();
        if (!p.equals("http") && !p.equals("https")) return "eunsupported address: " + u;
        c = (HttpURLConnection) u.openConnection();
        c.setInstanceFollowRedirects(false);
        c.setConnectTimeout(ms);
        c.setReadTimeout(ms);
        c.setUseCaches(false);
        boolean sameHost = u.getHost().equalsIgnoreCase(home);
        boolean agent = false;
        if (headers.length() > 0) {
          for (String h : headers.split("\r")) {
            int k = h.indexOf(':');
            if (k <= 0) continue;
            String name = h.substring(0, k).trim();
            if (!sameHost && (name.equalsIgnoreCase("Authorization") || name.equalsIgnoreCase("Cookie")))
              continue;
            if (dropType && name.equalsIgnoreCase("Content-Type")) continue;
            if (name.equalsIgnoreCase("User-Agent")) agent = true;
            c.addRequestProperty(name, h.substring(k + 1).trim());
          }
        }
        if (!agent) c.setRequestProperty("User-Agent", "RetroNimUI/0.16");
        if (body != null) {
          c.setDoOutput(true);
          c.setFixedLengthStreamingMode(body.length());
        }
        if (!setMethod(c, method)) return "ethis system's HTTP cannot send " + method;
        if (body != null) {
          OutputStream os = c.getOutputStream();
          InputStream in = new FileInputStream(body);
          try {
            byte[] buf = new byte[65536];
            int n;
            while ((n = in.read(buf)) > 0) os.write(buf, 0, n);
          } finally {
            try { in.close(); } catch (Throwable t) { }
            os.close();
          }
        }
        int code = c.getResponseCode();
        if (code < 0) return "enot an HTTP answer";
        if (follow && (code == 301 || code == 302 || code == 303 || code == 307 || code == 308)) {
          String loc = c.getHeaderField("Location");
          if (loc != null && loc.length() > 0) {
            drain(c);
            c.disconnect();
            c = null;
            u = new URL(u, loc);
            if ((code == 303 && !method.equals("HEAD")) ||
                ((code == 301 || code == 302) && method.equals("POST"))) {
              method = "GET";
              body = null;
              dropType = true;
            }
            continue;
          }
        }
        StringBuilder b = new StringBuilder();
        b.append(code).append('\n');
        for (int i = 0; i < 1000; i++) {
          String k = c.getHeaderFieldKey(i);
          String v = c.getHeaderField(i);
          if (k == null && v == null) break;
          if (k == null || v == null) continue;       // (the status line)
          b.append(k).append(": ").append(v.replace('\r', ' ').replace('\n', ' ')).append('\n');
        }
        long want = -1;
        try {
          String len = c.getHeaderField("Content-Length");
          // (a gzip answer HttpURLConnection unpacks has another length)
          String enc = c.getContentEncoding();
          if (len != null && (enc == null || enc.equals("identity"))) want = Long.parseLong(len.trim());
        } catch (Throwable t) { }
        long got = 0;
        InputStream in = null;
        if (!method.equals("HEAD")) {
          try {
            in = code >= 400 ? c.getErrorStream() : c.getInputStream();
          } catch (IOException e) {
            in = c.getErrorStream();
          }
        }
        if (keep) {
          // (its body read by "read" as Nim takes it: the status line says which answer)
          Kept k = new Kept();
          k.c = c;
          k.in = in;
          k.want = want;
          int id;
          synchronized (kept) { id = nextKept++; kept.put(id, k); }
          c = null;
          int nl = b.indexOf("\n");
          b.insert(nl, " " + id);
          return b.toString();
        }
        OutputStream os = new FileOutputStream(outPath);
        try {
          if (in != null) {
            byte[] buf = new byte[65536];
            int n;
            while ((n = in.read(buf)) > 0) {
              os.write(buf, 0, n);
              got += n;
            }
          }
        } finally {
          try { os.close(); } catch (Throwable t) { }
          if (in != null) try { in.close(); } catch (Throwable t) { }
        }
        if (in != null && want >= 0 && got != want)
          return "ethe answer was cut off (" + got + " of " + want + " bytes)";
        return b.toString();
      }
    } catch (java.net.SocketTimeoutException t) {
      return "eno answer from the server in " + (ms / 1000) + " s";
    } catch (Throwable t) {
      String m = t.getMessage();
      return "e" + (m != null && m.length() > 0 ? m : t.toString());
    } finally {
      if (c != null) c.disconnect();
    }
  }

  /** Reads what is left of an answer, so its connection can be used again. */
  static void drain(HttpURLConnection c) {
    InputStream in = null;
    try {
      in = c.getInputStream();
    } catch (Throwable t) {
      in = c.getErrorStream();
    }
    if (in == null) return;
    try {
      byte[] buf = new byte[8192];
      while (in.read(buf) > 0) { }
    } catch (Throwable t) {
    } finally {
      try { in.close(); } catch (Throwable t) { }
    }
  }

  static Socket sock(String n) throws IOException {
    Socket s;
    synchronized (socks) { s = socks.get(Integer.parseInt(n.trim())); }
    if (s == null) throw new IOException("the connection is closed");
    return s;
  }

  static SSLSocketFactory factory(boolean insecure) throws Exception {
    if (!insecure) return (SSLSocketFactory) SSLSocketFactory.getDefault();
    SSLContext c = SSLContext.getInstance("TLS");
    c.init(null, new TrustManager[] { new X509TrustManager() {
      public void checkClientTrusted(X509Certificate[] ch, String t) { }
      public void checkServerTrusted(X509Certificate[] ch, String t) { }
      public X509Certificate[] getAcceptedIssuers() { return new X509Certificate[0]; }
    } }, null);
    return c.getSocketFactory();
  }

  static void handshake(SSLSocket t, String host, boolean insecure) throws IOException {
    t.startHandshake();
    if (!insecure && !HttpsURLConnection.getDefaultHostnameVerifier().verify(host, t.getSession())) {
      try { t.close(); } catch (Throwable e) { }
      throw new IOException("the server's certificate is for another name");
    }
  }

  static String tls(String what, String[] a) throws Exception {
    if (what.equals("open")) {
      String host = a[0];
      int port = Integer.parseInt(a[1].trim());
      boolean tls = a[2].equals("1");
      boolean insecure = a[3].equals("1");
      int ms = Math.max(1000, Integer.parseInt(a[4].trim()));
      Socket p = new Socket();
      p.connect(new InetSocketAddress(host, port), ms);
      p.setSoTimeout(ms);
      Socket s = p;
      if (tls) {
        SSLSocket t = (SSLSocket) factory(insecure).createSocket(p, host, port, true);
        t.setSoTimeout(ms);
        handshake(t, host, insecure);
        s = t;
      }
      synchronized (socks) {
        int n = nextSock++;
        socks.put(n, s);
        return "o" + n;
      }
    }
    if (what.equals("start")) {
      Socket p = sock(a[0]);
      boolean insecure = a.length > 2 && a[2].equals("1");
      SSLSocket t = (SSLSocket) factory(insecure).createSocket(p, a[1], p.getPort(), true);
      t.setSoTimeout(p.getSoTimeout());
      handshake(t, a[1], insecure);
      synchronized (socks) { socks.put(Integer.parseInt(a[0].trim()), t); }
      return "1";
    }
    if (what.equals("write")) {
      byte[] b = android.util.Base64.decode(a[1], android.util.Base64.DEFAULT);
      OutputStream o = sock(a[0]).getOutputStream();
      o.write(b);
      o.flush();
      return "1";
    }
    if (what.equals("read")) {
      int most = Math.max(1, Integer.parseInt(a[1].trim()));
      byte[] b = new byte[most];
      int n = sock(a[0]).getInputStream().read(b);
      if (n < 0) return "c";
      return "d" + android.util.Base64.encodeToString(b, 0, n, android.util.Base64.NO_WRAP);
    }
    if (what.equals("close")) {
      Socket s;
      synchronized (socks) { s = socks.remove(Integer.parseInt(a[0].trim())); }
      if (s != null) try { s.close(); } catch (Throwable t) { }
      return "1";
    }
    return "eunknown: " + what;
  }
}
