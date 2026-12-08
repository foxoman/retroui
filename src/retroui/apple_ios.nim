## (0.99.12, iOS: imported by retroui/device) Picture in picture and drag and drop with other apps,
## as Android has them: `pictureInPicture`, `setAutoPip`, `pipChanged`, `inPictureInPicture`,
## `dragToApps`, `droppedFromApps` there. The parts are apple_ios_impl.nim's, there on iOS alone
## (elsewhere this module is empty).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

when defined(ios):
  include apple_ios_impl
