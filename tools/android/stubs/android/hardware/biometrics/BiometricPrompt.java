package android.hardware.biometrics;

import android.content.Context;
import android.content.DialogInterface;
import android.os.CancellationSignal;
import java.util.concurrent.Executor;

/** What RetroBiometric uses of Android 9's BiometricPrompt, to compile against the API 23
 *  android.jar: only built against, never put in the APK (the phone has the real class). */
public class BiometricPrompt {
  public static class Builder {
    public Builder(Context c) { }
    public Builder setTitle(CharSequence t) { return this; }
    public Builder setDescription(CharSequence t) { return this; }
    public Builder setNegativeButton(CharSequence t, Executor e, DialogInterface.OnClickListener l) {
      return this;
    }
    public Builder setDeviceCredentialAllowed(boolean on) { return this; }      // (Android 10)
    public Builder setAllowedAuthenticators(int which) { return this; }         // (Android 11)
    public BiometricPrompt build() { return null; }
  }
  public static class AuthenticationResult { }
  public static abstract class AuthenticationCallback {
    public AuthenticationCallback() { }
    public void onAuthenticationError(int code, CharSequence text) { }
    public void onAuthenticationHelp(int code, CharSequence text) { }
    public void onAuthenticationSucceeded(AuthenticationResult result) { }
    public void onAuthenticationFailed() { }
  }
  public void authenticate(CancellationSignal cancel, Executor executor, AuthenticationCallback callback) { }
}
