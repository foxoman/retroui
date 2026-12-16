#> build-only
import retroui, retroui/[personal, jobs]

var list: Job[seq[PhotoItem]]
var pics: seq[Job[Bitmap]]
var asked = false

app "Photos", 390, 520:
  if not asked:
    asked = true
    if photosAllowed() == paAsk: askPhotos()  # the system's own question, once
  if list == nil and photosAllowed() == paYes: list = photosJob(12)
  if list != nil and list.done and pics.len == 0:
    for p in list.value: pics.add photoPictureJob(p, 720)   # each read on a worker
  for j in pics:
    if j.done and j.value != nil: drawBitmapCover(place(dp(160), dp(220)), j.value)
