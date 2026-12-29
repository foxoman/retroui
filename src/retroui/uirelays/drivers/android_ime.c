/* android_ime.c -- (0.99.50) an app that is a keyboard: Android's input method service (RetroIme.java) in
 * place of the activity android_glue.c starts from.
 *
 * The glue lives by an ANativeActivity: its object's class, the callbacks it puts in it, the window it is
 * handed. A service has none, so one is made here of the same public struct, the service its object; what
 * the service's window hears is passed on through those callbacks. Compiled in with -d:retroIme
 * (`retroapk --ime`).
 *
 * Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net */
#include <jni.h>
#include <stdlib.h>
#include <string.h>
#include <android/native_activity.h>
#include <android/native_window.h>
#include <android/native_window_jni.h>
#include <android/asset_manager_jni.h>

extern int uirelays_service;                   /* (android_glue.c: no activity to end, no keyboard to ask for) */

void uirelays_config_told(int night);
#define IME(ret, name) JNIEXPORT ret JNICALL Java_org_retro_RetroIme_##name

/* (the system's own part of an activity follows its public one: room for it, zeros) */
static struct { ANativeActivity a; char rest[4096]; } own;
static ANativeActivityCallbacks heard;
static ANativeWindow *shown;

IME(void, start)(JNIEnv *env, jclass cls, jobject service, jobject assets, jstring files, jint sdk) {
  (void)cls;
  jobject before = own.a.clazz;
  own.a.env = env;
  own.a.clazz = (*env)->NewGlobalRef(env, service);
  if (before) {                                /* the service made again: the program goes on, its calls to this one */
    (*env)->DeleteGlobalRef(env, before);
    return;
  }
  uirelays_service = 1;
  (*env)->GetJavaVM(env, &own.a.vm);
  const char *dir = files ? (*env)->GetStringUTFChars(env, files, NULL) : NULL;
  own.a.internalDataPath = strdup(dir ? dir : "");
  own.a.externalDataPath = own.a.internalDataPath;
  if (dir) (*env)->ReleaseStringUTFChars(env, files, dir);
  own.a.sdkVersion = sdk;
  own.a.callbacks = &heard;
  own.a.assetManager = AAssetManager_fromJava(env, (*env)->NewGlobalRef(env, assets));
  ANativeActivity_onCreate(&own.a, NULL, 0);
  if (heard.onStart) heard.onStart(&own.a);
}

/* (0.99.51: the phone unlocked for the first time since it started: the program's folder is its own again) */
IME(void, moved)(JNIEnv *env, jclass cls, jstring files) {
  (void)cls;
  const char *dir = files ? (*env)->GetStringUTFChars(env, files, NULL) : NULL;
  if (!dir) return;
  char *now = strdup(dir);                     /* (the one before is left: another thread may be reading it) */
  (*env)->ReleaseStringUTFChars(env, files, dir);
  __atomic_store_n(&own.a.internalDataPath, (const char *)now, __ATOMIC_RELEASE);
  __atomic_store_n(&own.a.externalDataPath, (const char *)now, __ATOMIC_RELEASE);
}

IME(void, window)(JNIEnv *env, jclass cls, jobject surface) {
  (void)cls;
  ANativeWindow *next = surface ? ANativeWindow_fromSurface(env, surface) : NULL;
  if (next == shown) {
    if (next) ANativeWindow_release(next);
    return;
  }
  if (shown) {                                 /* (waits until the program has let go of it) */
    if (heard.onNativeWindowDestroyed) heard.onNativeWindowDestroyed(&own.a, shown);
    ANativeWindow_release(shown);
  }
  shown = next;
  if (shown && heard.onNativeWindowCreated) heard.onNativeWindowCreated(&own.a, shown);
}

IME(void, resized)(JNIEnv *env, jclass cls) {
  (void)env; (void)cls;
  if (shown && heard.onNativeWindowResized) heard.onNativeWindowResized(&own.a, shown);
}

IME(void, configured)(JNIEnv *env, jclass cls) {
  uirelays_config_told(-1);            /* (0.99.56: the night mode, the language asked anew, once) */
  (void)env; (void)cls;
  if (heard.onConfigurationChanged) heard.onConfigurationChanged(&own.a);
}

IME(void, lowMemory)(JNIEnv *env, jclass cls) {
  (void)env; (void)cls;
  if (heard.onLowMemory) heard.onLowMemory(&own.a);
}
