#!/bin/bash
# FFmpeg's audio decoders for Ramsa TV's player (Media3's FFmpeg extension), for arm64-v8a and
# x86_64: static libraries, then libffmpegJNI.so. Needs the Android NDK (r27) and FFmpeg 6.0.
# The two in ../lib were made by it from these sources:
#   FFmpeg 6.0         https://ffmpeg.org/releases/ffmpeg-6.0.tar.xz        (FF: unpacked)
#   AndroidX Media3    https://github.com/androidx/media, libraries/decoder_ffmpeg/src/main/jni
#                      (JNI: that folder -- ffmpeg_jni.cc here is its copy, Apache 2.0)
#   the Android NDK    r27c (NDK)
#
#   NDK=~/android-ndk-r27c FF=~/ffmpeg-6.0 JNI=~/media/libraries/decoder_ffmpeg/src/main/jni sh build-ffmpeg.sh
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
set -e
NDK=${NDK:-$HOME/ff/android-ndk-r27c}
FF=${FF:-$HOME/ff/ffmpeg}
JNI=${JNI:-$HOME/ff/media/libraries/decoder_ffmpeg/src/main/jni}
OUT=${OUT:-$HOME/ff/out}
TC=$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin
API=24
DECODERS="ac3 eac3 dca truehd mlp mp2 mp3 flac alac vorbis opus aac"
opts="--target-os=android --enable-static --disable-shared --disable-doc --disable-programs --disable-everything
 --disable-avdevice --disable-avformat --disable-swscale --disable-postproc --disable-avfilter --disable-symver
 --enable-swresample --disable-v4l2-m2m --disable-vulkan --enable-pic --disable-debug --enable-small"
for d in $DECODERS; do opts="$opts --enable-decoder=$d"; done
build() {  # abi arch cpu triple extra
  cd $FF
  make distclean >/dev/null 2>&1 || true
  ./configure --prefix=$OUT/ff-$1 --libdir=$OUT/ff-$1/lib --incdir=$OUT/ff-$1/include --arch=$2 --cpu=$3 \
    --cross-prefix=$TC/$4$API- --cc=$TC/$4$API-clang --cxx=$TC/$4$API-clang++ \
    --nm=$TC/llvm-nm --ar=$TC/llvm-ar --ranlib=$TC/llvm-ranlib --strip=$TC/llvm-strip $5 $opts >/dev/null
  make -j$(nproc) >/dev/null 2>&1
  make install-libs install-headers >/dev/null 2>&1
  mkdir -p $OUT/lib/$1
  # (16 KB pages: what Android 15 and Google Play ask of native libraries)
  $TC/$4$API-clang++ -shared -fPIC -O2 -std=c++11 -fvisibility=hidden -fvisibility-inlines-hidden \
    -I$OUT/ff-$1/include -I$FF $JNI/ffmpeg_jni.cc -o $OUT/lib/$1/libffmpegJNI.so \
    -L$OUT/ff-$1/lib -lswresample -lavcodec -lavutil -landroid -llog -lm \
    -Wl,-Bsymbolic -Wl,-z,max-page-size=16384 -Wl,--gc-sections -static-libstdc++
  $TC/llvm-strip --strip-unneeded $OUT/lib/$1/libffmpegJNI.so
  ls -la $OUT/lib/$1/libffmpegJNI.so
}
build arm64-v8a aarch64 armv8-a aarch64-linux-android ""
build x86_64 x86_64 x86-64 x86_64-linux-android "--disable-asm"
