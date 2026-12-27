#!/bin/sh
# A command of a CI job that fetches something, tried again when a site does not answer:
#
#   sh tools/retry.sh git clone -q https://github.com/FFmpeg/FFmpeg.git build/ffsrc
#
# Four tries, 20 to 60 seconds apart (0.99.53). Ubuntu's packages: tools/apt.sh.
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
for try in 1 2 3 4; do
  "$@" && exit 0
  code=$?
  [ "$try" = 4 ] && exit "$code"
  echo "retry: try $try of $1 failed ($code); again in $((try * ${RETRO_RETRY_WAIT:-20})) s"
  sleep $((try * ${RETRO_RETRY_WAIT:-20}))
done
