## The kit's own waits as steps of a flow (`retroui/flows`): the screen lock asked, something
## bought, the user's data let, signing in, an update found and fetched, a file downloaded, a
## document's changes kept or not -- each one line in a flow, read top to bottom:
##
## .. code-block:: nim
##   discard flow("show passwords"):
##     if not unlocked("To show your saved passwords"): return
##     showPasswords = true
##
##   discard flow("close all"):                 # (a desktop's Close All: each document asked)
##     for d in docs:
##       if d.dirty and not keepChanges(d.name, saveDoc(d)): return   # (Cancel: the rest stay)
##     closeEverything()
##
## Each waits as `waitUntil` does -- the window going on meanwhile -- and gives what came. The
## system's own sheet is shown where the system has one (the screen lock, the store, the
## question for the contacts); the kit's own box where it has not (`keepChanges`' question).
## A share needs no wait: `share` returns at once. A file or a folder picked is `pickFile`
## (`fmOpen`, `fmSave`, `fmFolder`); a camera's photo comes with its view's event
## (`CameraEvent.photo`): `waitUntil` it.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, times]
import core, flows, jobs, device, personal, update, media, business
when not defined(wasm): import oauth
export flows

type
  Access* = enum
    ## A part of the user's data, or of the device, the app asks to read (`allowed`).
    acContacts, acCalendar, acPhotos, acMusic

const AskWaitMs = 120_000
  ## (how long a system's question may go unanswered before the flow takes it as a "no": the app
  ## sent to the background with the question up, a sheet that never answers)

template unlocked*(reason: string; title = "Confirm it is you"): bool =
  ## The device's owner asked to prove it is them (`askUnlock`: a fingerprint, a face, the PIN):
  ## true when they did; false when they did not, or it can't be asked here (offer the app's
  ## own password then).
  block:
    var ok = false
    if askUnlock(reason, title):
      let t0 = epochTime()
      waitUntil(unlockAnswer() != laAsking or (epochTime() - t0) * 1000 > AskWaitMs)
      ok = unlockAnswer() == laOk
    ok

template bought*(id: string): StoreEvent =
  ## The store's own sheet to buy the product `id` (`storeBuy`; ask for it first with
  ## `storeProducts`): the `sePurchase` that came for it -- give what was bought once its
  ## `state` is 1, then `storeFinish` it -- or the `seError` (`seNone`: no store here, or no
  ## answer). While it waits the flow reads the store's events (`storeEvent`): the others that
  ## come meanwhile are dropped.
  block:
    var got = StoreEvent()
    if storeBuy(id):
      let t0 = epochTime()
      waitUntil(block:
        let e = storeEvent()
        if (e.kind == sePurchase and id in e.purchase.products) or e.kind == seError: got = e
        got.kind != seNone or (epochTime() - t0) * 1000 > 10 * AskWaitMs)
    got

proc accessNow(what: Access): PersonalAllowed =
  case what
  of acContacts: contactsAllowed()
  of acCalendar: calendarAllowed()
  of acPhotos: photosAllowed()
  of acMusic: (if musicAccess(): paYes else: paAsk)

proc askAccess(what: Access) =
  case what
  of acContacts: askContacts()
  of acCalendar: askCalendar()
  of acPhotos: askPhotos()
  of acMusic: askMusicAccess()

template allowed*(what: Access): bool =
  ## The app may read `what` (the contacts, the calendar, the photos, the music): asked with the
  ## system's own question when it was not yet; true when the user let it. After a "no" only the
  ## system's settings change it (`openSettings`).
  block:
    var a = accessNow(what)
    if a == paAsk:
      askAccess(what)
      let t0 = epochTime()
      waitUntil(accessNow(what) != paAsk or (epochTime() - t0) * 1000 > AskWaitMs)
      a = accessNow(what)
    a == paYes

when not defined(wasm):
  template signedIn*(provider: OAuthProvider; loginHint = ""): OAuthFlow =
    ## Signs in with `provider` in the browser (`beginSignIn`): the sign-in once it ended --
    ## its `state` `osDone` with its `tokens`, else `osFailed` (its `error`) or `osCancelled`.
    block:
      let f = beginSignIn(provider, loginHint)
      waitUntil(f.state != osWaiting)
      f

template updateFound*(manifestUrl, publicKey, current: string): UpdateInfo =
  ## `checkForUpdate` on a worker (it waits for the network): what it found -- `available` when
  ## there is a newer version, `error` when the update file could not be read or checked.
  block:
    let (mu, pk, cur) = (manifestUrl, publicKey, current)
    onWorker(UpdateInfo, checkForUpdate(mu, pk, cur))

proc fetchedOf(u: UpdateInfo): tuple[path, error: string] {.gcsafe.} =
  # (`downloadUpdate` only counts its bytes in a global of its own, `updateFetched`: read once
  # it is done)
  try:
    {.cast(gcsafe).}:
      result = (downloadUpdate(u), "")
  except CatchableError as e: result = ("", e.msg)

template fetchedUpdate*(u: UpdateInfo): tuple[path, error: string] =
  ## `downloadUpdate` on a worker: the path of the update's file, checked against its SHA-256,
  ## or why there is none.
  block:
    let info = u
    onWorker(tuple[path, error: string], fetchedOf(info))

template downloaded*(url, dest: string; timeoutSec = 120): string =
  ## `url` into the file `dest` on a worker, straight to the disk (`downloadedSoFar(dest)` says
  ## how far it is meanwhile): "" when it is there, else what went wrong.
  block:
    let j = download(url, dest, newSeq[(string, string)](), timeoutSec)
    waitUntil(j.ended)
    if j.failed: j.error else: ""

template keepChanges*(name: string; save: untyped): bool =
  ## The question before a document with changes closes -- `saveChangesBox`'s words: Yes, No,
  ## Cancel (Save, Don't Save, Cancel in the newer looks) --: on Yes `save` runs (in the flow: it may pick a file, write on a worker) and is
  ## true when it saved. True when the document may close (saved, or its changes left); false on
  ## Cancel, or when the save did not happen.
  block:
    var close = false
    let shown = if name.len > 0: name else: "Untitled"
    let answer =
      if glassLook():               # (the words of `saveChangesBox`, in each look)
        ask("Do you want to save the changes you made to \u201C" & shown & "\u201D?\n" &
            "Your changes will be lost if you don't save them.",
            ["&Save", "Do&n't Save", "Cancel"], ui.title, miWarning)
      else:
        ask("Do you want to save the changes to \u201C" & shown & "\u201D?", ["&Yes", "&No", "Cancel"],
            ui.title, miWarning)
    case answer
    of 1: close = save
    of 2: close = true
    else: close = false
    close
