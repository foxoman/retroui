package org.retro;

import android.app.Activity;
import android.content.DialogInterface;
import android.hardware.biometrics.BiometricPrompt;
import android.os.Build;
import android.os.CancellationSignal;
import android.os.Handler;
import android.os.Looper;
import java.util.concurrent.Executor;

/** The system's own sheet for a fingerprint or a face (Android 9 and later), with the screen
 *  lock's PIN, pattern or password beside them from Android 10: what askUnlock asks there.
 *  Loaded only on 9 and later (the class is not on older phones); where no fingerprint or face
 *  is set up, the screen lock is asked as before (RetroDevice.askKeyguard). */
class RetroBiometric {
  static final int BIOMETRIC_WEAK = 0x00FF, DEVICE_CREDENTIAL = 0x8000;
  static final int NO_HARDWARE = 1, NOT_PRESENT = 12, NONE_ENROLLED = 11;

  /** (on the UI thread) */
  static void ask(final Activity a, final String title, final String reason) {
    final Handler main = new Handler(Looper.getMainLooper());
    final Executor onMain = new Executor() { public void execute(Runnable r) { main.post(r); } };
    BiometricPrompt.Builder b = new BiometricPrompt.Builder(a).setTitle(title).setDescription(reason);
    if (Build.VERSION.SDK_INT >= 30) b.setAllowedAuthenticators(BIOMETRIC_WEAK | DEVICE_CREDENTIAL);
    else if (Build.VERSION.SDK_INT >= 29) b.setDeviceCredentialAllowed(true);
    else b.setNegativeButton(a.getString(android.R.string.cancel), onMain,
        new DialogInterface.OnClickListener() {
          public void onClick(DialogInterface d, int which) { RetroDevice.lockResult = 3; }
        });
    b.build().authenticate(new CancellationSignal(), onMain, new BiometricPrompt.AuthenticationCallback() {
      public void onAuthenticationSucceeded(BiometricPrompt.AuthenticationResult r) {
        RetroDevice.lockResult = 2;
      }
      public void onAuthenticationError(int code, CharSequence text) {
        // (no fingerprint or face on this phone, or none set up: its screen lock instead)
        if (code == NONE_ENROLLED || code == NOT_PRESENT || code == NO_HARDWARE)
          RetroDevice.askKeyguard(a, title, reason);
        else RetroDevice.lockResult = 3;
      }
    });
  }
}
