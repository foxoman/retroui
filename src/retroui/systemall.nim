## Everything an app asks of the system it runs on, in one import (0.99.47): notifications now and
## at a time, the count and the progress on the app's icon, sharing, what the user allows, links and
## files that open the app, one copy running, starting with the computer, work in the background,
## the tray, shortcuts of the whole desktop, the place, speech, sensors, secrets, the user's own
## contacts, calendar and photos.
##
## .. code-block:: nim
##   import retroui, retroui/systemall
##   if systemHas(sfShare) and button("&Share"): share(text = "Order 1042 is ready")
##
## What is never called is not in the program: importing all of it costs nothing. Every call is
## quick, waits on nothing, and answers "not here" (false, -1, "", `paNone`) where the system has no
## such thing -- never an error. docs/system.md has what each does on each system.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import system, device, hardware, personal, allow, notifyat, bgcheck, service, tray, shell, secrets
export system, device, hardware, personal, allow, notifyat, bgcheck, service, tray, shell, secrets
import uirelays/target
from desktop import globalHotkey, globalHotkeyTaken
export globalHotkey, globalHotkeyTaken

type SystemFeature* = enum
  ## A part of the system an app may want to know of before it offers it (`systemHas`).
  sfNotify          ## `notify`
  sfNotifyButtons   ## its buttons (`actions`, `notificationActions`)
  sfNotifyAt        ## `notifyAt`: a notification at a time, the app closed
  sfBadge           ## `setBadge`: a count on the app's icon
  sfIconProgress    ## `iconProgress`: how far work is, on the app's icon
  sfShare           ## `share`: the system's share sheet
  sfHaptic          ## `haptic`: a tap felt
  sfPlace           ## `location`
  sfSpeech          ## `speak`
  sfOpenAtLogin     ## `setOpenAtLogin`
  sfAttention       ## `requestAttention`
  sfTray            ## `trayIcon`
  sfLinks           ## `takeLink`: links that open the app
  sfOneCopy         ## `singleInstance`
  sfUnlock          ## `askUnlock`: a face, a finger, the device's code
  sfMotion          ## `motion`, `shaken`
  sfFileTypes       ## `registerFileTypes`: the app's own kinds of file
  sfBackground      ## `scheduleBackgroundCheck`: work now and then, the app closed
  sfService         ## `startService`: work that goes on with the app away
  sfDesktopKeys     ## `globalHotkey`: a shortcut of the whole desktop
  sfContacts        ## `contacts`
  sfCalendar        ## `calendarEvents`
  sfPhotos          ## `photos`

const
  desktopFeatures = {sfNotify, sfNotifyButtons, sfNotifyAt, sfBadge, sfIconProgress, sfPlace, sfSpeech,
                     sfOpenAtLogin, sfAttention, sfTray, sfLinks, sfOneCopy, sfFileTypes, sfBackground,
                     sfDesktopKeys, sfContacts, sfCalendar, sfPhotos}
  phoneFeatures = {sfNotify, sfNotifyButtons, sfNotifyAt, sfBadge, sfShare, sfHaptic, sfPlace, sfSpeech,
                   sfLinks, sfUnlock, sfMotion, sfFileTypes, sfBackground, sfContacts, sfCalendar, sfPhotos}
  systemFeatures*: set[SystemFeature] = (when androidApp: phoneFeatures + {sfService}
    elif defined(ios): phoneFeatures
    elif defined(wasm): {sfNotify, sfBadge, sfShare, sfHaptic, sfPlace, sfSpeech, sfAttention}
    elif defined(windows): desktopFeatures + {sfShare, sfUnlock}
    elif defined(macosx): desktopFeatures + {sfShare, sfHaptic, sfUnlock}
    else: desktopFeatures)
    ## (0.99.47) What the kit does on the system this program is built for: `systemHas` asks what is
    ## there as it runs as well (a desktop without a tray, a browser without a share sheet).

proc systemHas*(f: SystemFeature): bool =
  ## (0.99.47) The system the app runs on has this, as far as can be told without using it: a button
  ## for it is shown where it is true. (What the user allows is another question: `systemAllowed`.)
  if f notin systemFeatures: return false
  case f
  of sfNotify, sfNotifyButtons: notifyAvailable() or systemAllowed(spNotifications) == paAsk
  of sfUnlock: canUnlock()
  of sfBackground: true
  of sfService: canRunService()
  of sfFileTypes: canFileTypes()
  of sfContacts: canContacts()
  of sfCalendar: canCalendar()
  of sfPhotos: canPhotos()
  else: true
