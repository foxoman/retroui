package android.os;
public class UserManager {
  public static final UserManager one = new UserManager();
  public boolean open = true;
  public boolean isUserUnlocked() { return open; }
}
