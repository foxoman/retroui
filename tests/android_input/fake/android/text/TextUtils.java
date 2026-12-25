package android.text;
public class TextUtils {
  /** (what the system's says for a sentence's start: the text's, a line's, after . ? ! and a space) */
  public static int getCapsMode(CharSequence s, int off, int modes) {
    int i = off;
    while (i > 0 && s.charAt(i - 1) == ' ') i--;
    if (i == 0 || s.charAt(i - 1) == '\n') return modes & 0x7000;
    if (i == off) return modes & 0x1000;
    return ".?!".indexOf(s.charAt(i - 1)) >= 0 ? modes & 0x7000 : modes & 0x3000;
  }
}
