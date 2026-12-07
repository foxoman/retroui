#!/bin/bash
# libffmpegJNI.so: FFmpeg's sound decoders for retro_exoplayer's player (Media3's FFmpeg
# extension, whose Java is in the package's classes.dex), for arm64-v8a and x86_64 -- AC-3,
# E-AC-3, DTS, TrueHD, MP2 and more, used after the device's own decoders. FFmpeg's decoders
# alone, LGPL (no --enable-gpl): an app that ships the library gives FFmpeg's licence and source
# with it.
#
# Needs the Android NDK (r27), FFmpeg's source (6.0) and Media3's (its decoder_ffmpeg JNI):
#   NDK=~/android-ndk-r27c FF=~/ffmpeg MEDIA=~/media OUT=~/ffout bash build-ffmpeg.sh
# (ABIS="x86_64" builds that one alone.)
# Then the app is built with the folder of the libraries: retroapk ... --java:$OUT
# (OUT/lib/<abi>/libffmpegJNI.so goes in beside the app's own library).
set -e
NDK=${NDK:?the Android NDK}
FF=${FF:?the FFmpeg source}
JNI=${JNI:-${MEDIA:?the Media3 source}/libraries/decoder_ffmpeg/src/main/jni}
OUT=${OUT:-$PWD/ffout}
TC=$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin
API=24
DECODERS="ac3 eac3 dca truehd mlp mp2 mp3 flac alac vorbis opus aac"
opts="--target-os=android --enable-static --disable-shared --disable-doc --disable-programs --disable-everything
 --disable-avdevice --disable-avformat --disable-swscale --disable-postproc --disable-avfilter --disable-symver
 --enable-swresample --disable-v4l2-m2m --disable-vulkan --enable-pic --disable-debug --enable-small"
for d in $DECODERS; do opts="$opts --enable-decoder=$d"; done
build() {  # abi arch cpu triple extra
  cd "$FF"
  make distclean >/dev/null 2>&1 || true
  ./configure --prefix="$OUT/ff-$1" --libdir="$OUT/ff-$1/lib" --incdir="$OUT/ff-$1/include" --arch=$2 --cpu=$3 \
    --cross-prefix=$TC/$4$API- --cc=$TC/$4$API-clang --cxx=$TC/$4$API-clang++ \
    --nm=$TC/llvm-nm --ar=$TC/llvm-ar --ranlib=$TC/llvm-ranlib --strip=$TC/llvm-strip $5 $opts >/dev/null
  make -j"$(nproc)" >/dev/null 2>&1
  make install-libs install-headers >/dev/null 2>&1
  mkdir -p "$OUT/lib/$1"
  # (16 KB pages: what Android 15 and Google Play ask of native libraries)
  $TC/$4$API-clang++ -shared -fPIC -O2 -std=c++11 -fvisibility=hidden -fvisibility-inlines-hidden \
    -I"$OUT/ff-$1/include" -I"$FF" "$JNI/ffmpeg_jni.cc" -o "$OUT/lib/$1/libffmpegJNI.so" \
    -L"$OUT/ff-$1/lib" -lswresample -lavcodec -lavutil -landroid -llog -lm \
    -Wl,-Bsymbolic -Wl,-z,max-page-size=16384 -Wl,--gc-sections -static-libstdc++
  $TC/llvm-strip --strip-unneeded "$OUT/lib/$1/libffmpegJNI.so"
  ls -la "$OUT/lib/$1/libffmpegJNI.so"
}
# (ABIS="x86_64": one only -- the emulator's, as CI's stream check builds it)
for abi in ${ABIS:-arm64-v8a x86_64}; do
  case $abi in
    arm64-v8a) build arm64-v8a aarch64 armv8-a aarch64-linux-android "" ;;
    x86_64) build x86_64 x86_64 x86-64 x86_64-linux-android "--disable-asm" ;;
  esac
done
