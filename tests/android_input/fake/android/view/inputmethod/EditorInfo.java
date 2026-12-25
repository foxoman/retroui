package android.view.inputmethod;
public class EditorInfo {
  public static final int IME_ACTION_NONE = 1, IME_ACTION_GO = 2, IME_ACTION_SEARCH = 3, IME_ACTION_SEND = 4;
  public static final int IME_ACTION_NEXT = 5, IME_ACTION_DONE = 6;
  public static final int IME_MASK_ACTION = 255, IME_ACTION_UNSPECIFIED = 0, IME_FLAG_NO_ENTER_ACTION = 0x40000000;
  public String packageName = "org.chat";
  public CharSequence hintText, actionLabel;
  public int actionId, fieldId;
  public static final int IME_FLAG_NO_FULLSCREEN = 0x2000000, IME_FLAG_NO_EXTRACT_UI = 0x10000000;
  public int inputType, imeOptions, initialSelStart = -1, initialSelEnd = -1, initialCapsMode;
}
