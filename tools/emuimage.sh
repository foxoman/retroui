#!/bin/sh
# The emulator's Android for a CI job, fetched before the emulator wants it (0.99.54):
#
#   sh tools/retry.sh sh tools/emuimage.sh 36
#
# The emulator's action asks for it once: the download broke in its middle ("Premature EOF") and Android 16's whole
# job went with it, nothing of the kit tried. Here a broken one is asked for again; the action finds it there.
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
api=${1:?the Android API level, as 36}
sdk=${ANDROID_HOME:-$ANDROID_SDK_ROOT}
mgr=$sdk/cmdline-tools/latest/bin/sdkmanager
[ -x "$mgr" ] || mgr=$(command -v sdkmanager) || { echo "emuimage: no sdkmanager in $sdk"; exit 1; }
at=$sdk/system-images/android-$api/google_apis/x86_64
[ -s "$at/system.img" ] && [ -s "$at/package.xml" ] && exit 0
yes 2> /dev/null | "$mgr" --licenses > /dev/null 2>&1
"$mgr" --install "system-images;android-$api;google_apis;x86_64" > /dev/null
[ -s "$at/system.img" ] && [ -s "$at/package.xml" ] || { echo "emuimage: Android $api's image did not come whole"; exit 1; }
echo "emuimage: Android $api's image is there"
