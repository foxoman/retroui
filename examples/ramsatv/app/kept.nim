# Ramsa TV -- what is kept between runs: settings, profiles, the words in Arabic.
# Part of ramsatv.nim (included there; not a module of its own).
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
# Ramsa TV is free software under the GNU General Public License, version 3 (LICENSE).

# ---- kept --------------------------------------------------------------------------------------------

proc anySheet(): bool =
  ## (something of the app's is over the picture: a menu, a sheet, a dialog)
  plMore or guideOpen or sleepOpen or chMenuOpen or clearAsk or pickOpen or nameOpen or dlnaOpen or
    cardOpen or pinOpen or trailerOpen

const ArStrings = @[
  ("Ramsa TV", "\u0631\u0645\u0633\u0629 \u062A\u064A \u0641\u064A"),
  ("Back", "\u0631\u062C\u0648\u0639"),
  ("Home", "\u0627\u0644\u0631\u0626\u064A\u0633\u064A\u0629"),
  ("Channels", "\u0627\u0644\u0642\u0646\u0648\u0627\u062A"),
  ("Library", "\u0627\u0644\u0645\u0643\u062A\u0628\u0629"),
  ("Settings", "\u0627\u0644\u0625\u0639\u062F\u0627\u062F\u0627\u062A"),
  ("Refresh", "\u062A\u062D\u062F\u064A\u062B"),
  ("Playlists", "\u0642\u0648\u0627\u0626\u0645 \u0627\u0644\u062A\u0634\u063A\u064A\u0644"),
  ("Live TV", "\u0627\u0644\u0628\u062B \u0627\u0644\u0645\u0628\u0627\u0634\u0631"),
  ("Movies", "\u0627\u0644\u0623\u0641\u0644\u0627\u0645"),
  ("Series", "\u0627\u0644\u0645\u0633\u0644\u0633\u0644\u0627\u062A"),
  ("Your Channels", "\u0642\u0646\u0648\u0627\u062A\u0643"),
  ("Watched Lately", "\u0634\u0648\u0647\u062F \u0645\u0624\u062E\u0631\u0627"),
  ("Recently Watched", "\u0634\u0648\u0647\u062F \u0645\u0624\u062E\u0631\u0627"),
  ("Continue Watching", "\u062A\u0627\u0628\u0639 \u0627\u0644\u0645\u0634\u0627\u0647\u062F\u0629"),
  ("Top 10 on This Playlist", "\u0623\u0641\u0636\u0644 \u0661\u0660 \u0641\u064A \u0647\u0630\u0647 \u0627\u0644\u0642\u0627\u0626\u0645\u0629"),
  ("Because You Watched", "\u0644\u0623\u0646\u0643 \u0634\u0627\u0647\u062F\u062A"),
  ("NEXT EPISODE", "\u0627\u0644\u062D\u0644\u0642\u0629 \u0627\u0644\u062A\u0627\u0644\u064A\u0629"),
  ("Next in", "\u0627\u0644\u062A\u0627\u0644\u064A\u0629 \u0628\u0639\u062F"),
  ("Play Next", "\u0634\u063A\u0651\u0644 \u0627\u0644\u062A\u0627\u0644\u064A\u0629"),
  ("Go on with it", "\u062A\u0627\u0628\u0639\u0647\u0627"),
  ("Watched", "\u062A\u0645\u062A \u0645\u0634\u0627\u0647\u062F\u062A\u0647\u0627"),
  ("Skip Intro", "\u062A\u062E\u0637\u064A \u0627\u0644\u0645\u0642\u062F\u0645\u0629"),
  ("Because You Liked", "\u0644\u0623\u0646\u0643 \u0623\u0639\u062C\u0628\u062A \u0628\u0640"),
  ("More Like This", "\u0627\u0644\u0645\u0632\u064A\u062F \u0645\u0646 \u0647\u0630\u0627"),
  ("Top 10 This Week", "\u0623\u0641\u0636\u0644 \u0661\u0660 \u0647\u0630\u0627 \u0627\u0644\u0623\u0633\u0628\u0648\u0639"),
  ("Downloads", "\u0627\u0644\u062A\u0646\u0632\u064A\u0644\u0627\u062A"),
  ("Download", "\u062A\u0646\u0632\u064A\u0644"),
  ("I Like This", "\u0623\u0639\u062C\u0628\u0646\u064A"),
  ("Not for Me", "\u0644\u064A\u0633 \u0644\u064A"),
  ("Who's watching?", "\u0645\u0646 \u064A\u0634\u0627\u0647\u062F\u061F"),
  ("New episodes", "\u062D\u0644\u0642\u0627\u062A \u062C\u062F\u064A\u062F\u0629"),
  ("Just Added", "\u0623\u0636\u064A\u0641 \u062D\u062F\u064A\u062B\u0627"),
  ("NEW", "\u062C\u062F\u064A\u062F"),
  ("Clear", "\u0645\u0633\u062D"),
  ("Clear Recently Watched", "\u0645\u0633\u062D \u0645\u0627 \u0634\u0648\u0647\u062F \u0645\u0624\u062E\u0631\u0627"),
  ("Clear Recently Watched?", "\u0645\u0633\u062D \u0645\u0627 \u0634\u0648\u0647\u062F \u0645\u0624\u062E\u0631\u0627\u061F"),
  ("Clear It", "\u0627\u0645\u0633\u062D\u0647"),
  ("Take Out of Recently Watched", "\u0625\u0632\u0627\u0644\u0629 \u0645\u0646 \u0645\u0627 \u0634\u0648\u0647\u062F \u0645\u0624\u062E\u0631\u0627"),
  ("Recordings", "\u0627\u0644\u062A\u0633\u062C\u064A\u0644\u0627\u062A"),
  ("TV Guide", "\u062F\u0644\u064A\u0644 \u0627\u0644\u0628\u0631\u0627\u0645\u062C"),
  ("My Blocks", "\u0645\u062C\u0645\u0648\u0639\u0627\u062A\u064A"),
  ("My Playlists", "\u0642\u0648\u0627\u0626\u0645\u064A"),
  ("New Block", "\u0645\u062C\u0645\u0648\u0639\u0629 \u062C\u062F\u064A\u062F\u0629"),
  ("See All", "\u0639\u0631\u0636 \u0627\u0644\u0643\u0644"),
  ("Keep Watching", "\u062A\u0627\u0628\u0639 \u0627\u0644\u0645\u0634\u0627\u0647\u062F\u0629"),
  ("Free Movie Channels", "\u0642\u0646\u0648\u0627\u062A \u0623\u0641\u0644\u0627\u0645 \u0645\u062C\u0627\u0646\u064A\u0629"),
  ("Series and Shows", "\u0645\u0633\u0644\u0633\u0644\u0627\u062A \u0648\u0628\u0631\u0627\u0645\u062C"),
  ("Movies and Series", "\u0623\u0641\u0644\u0627\u0645 \u0648\u0645\u0633\u0644\u0633\u0644\u0627\u062A"),
  ("Welcome", "\u0645\u0631\u062D\u0628\u0627"),
  ("Play", "\u062A\u0634\u063A\u064A\u0644"),
  ("Go On", "\u0645\u062A\u0627\u0628\u0639\u0629"),
  ("Trailer", "\u0627\u0644\u0625\u0639\u0644\u0627\u0646"),
  ("Star", "\u062A\u0645\u064A\u064A\u0632"),
  ("Starred", "\u0645\u0645\u064A\u0632\u0629"),
  ("Put in a Block...", "\u0625\u0636\u0627\u0641\u0629 \u0625\u0644\u0649 \u0645\u062C\u0645\u0648\u0639\u0629..."),
  ("Cancel", "\u0625\u0644\u063A\u0627\u0621"),
  ("Done", "\u062A\u0645"),
  ("OK", "\u0645\u0648\u0627\u0641\u0642"),
  ("Guide", "\u0627\u0644\u062F\u0644\u064A\u0644"),
  ("Record", "\u062A\u0633\u062C\u064A\u0644"),
  ("Stop Recording", "\u0625\u064A\u0642\u0627\u0641 \u0627\u0644\u062A\u0633\u062C\u064A\u0644"),
  ("Sleep Timer", "\u0645\u0624\u0642\u062A \u0627\u0644\u0646\u0648\u0645"),
  ("Sound and Subtitles", "\u0627\u0644\u0635\u0648\u062A \u0648\u0627\u0644\u062A\u0631\u062C\u0645\u0629"),
  ("Channel Info", "\u0645\u0639\u0644\u0648\u0645\u0627\u062A \u0627\u0644\u0642\u0646\u0627\u0629"),
  ("Send to a TV (DLNA)", "\u0625\u0631\u0633\u0627\u0644 \u0625\u0644\u0649 \u0627\u0644\u062A\u0644\u0641\u0627\u0632"),
  ("Open in Another Player", "\u0641\u062A\u062D \u0641\u064A \u0645\u0634\u063A\u0644 \u0622\u062E\u0631"),
  ("Second Channel Beside", "\u0642\u0646\u0627\u0629 \u062B\u0627\u0646\u064A\u0629 \u0628\u062C\u0627\u0646\u0628\u0647\u0627"),
  ("Close the Second Channel", "\u0625\u063A\u0644\u0627\u0642 \u0627\u0644\u0642\u0646\u0627\u0629 \u0627\u0644\u062B\u0627\u0646\u064A\u0629"),
  ("Add a Playlist...", "\u0625\u0636\u0627\u0641\u0629 \u0642\u0627\u0626\u0645\u0629..."),
  ("Add a Playlist", "\u0625\u0636\u0627\u0641\u0629 \u0642\u0627\u0626\u0645\u0629"),
  ("Change the Playlist", "\u062A\u0639\u062F\u064A\u0644 \u0627\u0644\u0642\u0627\u0626\u0645\u0629"),
  ("Your Playlists", "\u0642\u0648\u0627\u0626\u0645\u0643"),
  ("Free Movies and Shows", "\u0623\u0641\u0644\u0627\u0645 \u0648\u0628\u0631\u0627\u0645\u062C \u0645\u062C\u0627\u0646\u064A\u0629"),
  ("Free TV", "\u0642\u0646\u0648\u0627\u062A \u0645\u062C\u0627\u0646\u064A\u0629"),
  ("Added", "\u0623\u0636\u064A\u0641\u062A"),
  ("Playing", "\u0627\u0644\u062A\u0634\u063A\u064A\u0644"),
  ("Look", "\u0627\u0644\u0645\u0638\u0647\u0631"),
  ("Appearance", "\u0627\u0644\u0645\u0638\u0647\u0631"),
  ("Parental Lock", "\u0627\u0644\u0631\u0642\u0627\u0628\u0629 \u0627\u0644\u0623\u0628\u0648\u064A\u0629"),
  ("Backup", "\u0627\u0644\u0646\u0633\u062E \u0627\u0644\u0627\u062D\u062A\u064A\u0627\u0637\u064A"),
  ("Profiles", "\u0627\u0644\u0645\u0644\u0641\u0627\u062A \u0627\u0644\u0634\u062E\u0635\u064A\u0629"),
  ("New Profile...", "\u0645\u0644\u0641 \u0634\u062E\u0635\u064A \u062C\u062F\u064A\u062F..."),
  ("Fast player", "\u0627\u0644\u0645\u0634\u063A\u0644 \u0627\u0644\u0633\u0631\u064A\u0639"),
  ("Channels as posters", "\u0627\u0644\u0642\u0646\u0648\u0627\u062A \u0643\u0645\u0644\u0635\u0642\u0627\u062A"),
  ("Emerald Night", "\u0627\u0644\u0644\u064A\u0644 \u0627\u0644\u0632\u0645\u0631\u062F\u064A"),
  ("Arabic interface", "\u0627\u0644\u0648\u0627\u062C\u0647\u0629 \u0627\u0644\u0639\u0631\u0628\u064A\u0629"),
  ("Hide channels that are offline", "\u0625\u062E\u0641\u0627\u0621 \u0627\u0644\u0642\u0646\u0648\u0627\u062A \u0627\u0644\u0645\u062A\u0648\u0642\u0641\u0629"),
  ("Go on where a film was left", "\u0645\u062A\u0627\u0628\u0639\u0629 \u0627\u0644\u0641\u064A\u0644\u0645 \u0645\u0646 \u062D\u064A\u062B \u062A\u0648\u0642\u0641"),
  ("Start with the last channel", "\u0627\u0644\u0628\u062F\u0621 \u0628\u0622\u062E\u0631 \u0642\u0646\u0627\u0629"),
  ("Sound goes on when the app is left", "\u0627\u0633\u062A\u0645\u0631\u0627\u0631 \u0627\u0644\u0635\u0648\u062A \u0639\u0646\u062F \u0645\u063A\u0627\u062F\u0631\u0629 \u0627\u0644\u062A\u0637\u0628\u064A\u0642"),
  ("Lighter picture, faster start", "\u0635\u0648\u0631\u0629 \u0623\u062E\u0641 \u0648\u0628\u062F\u0621 \u0623\u0633\u0631\u0639"),
  ("Look at channels ahead", "\u0641\u062D\u0635 \u0627\u0644\u0642\u0646\u0648\u0627\u062A \u0645\u0633\u0628\u0642\u0627"),
  ("Xtream live channels as MPEG-TS", "\u0642\u0646\u0648\u0627\u062A \u0625\u0643\u0633\u062A\u0631\u064A\u0645 \u0628\u0635\u064A\u063A\u0629 MPEG-TS"),
  ("Fetch the playlist again", "\u062C\u0644\u0628 \u0627\u0644\u0642\u0627\u0626\u0645\u0629 \u0645\u062C\u062F\u062F\u0627"),
  ("Save a Backup", "\u062D\u0641\u0638 \u0646\u0633\u062E\u0629 \u0627\u062D\u062A\u064A\u0627\u0637\u064A\u0629"),
  ("Restore a Backup...", "\u0627\u0633\u062A\u0639\u0627\u062F\u0629 \u0646\u0633\u062E\u0629..."),
  ("Share Your Channels as an M3U List", "\u0645\u0634\u0627\u0631\u0643\u0629 \u0642\u0646\u0648\u0627\u062A\u0643 \u0643\u0642\u0627\u0626\u0645\u0629 M3U"),
  ("Set a PIN...", "\u062A\u0639\u064A\u064A\u0646 \u0631\u0645\u0632..."),
  ("Lock Again Now", "\u0627\u0642\u0641\u0644 \u0627\u0644\u0622\u0646"),
  ("Remove the PIN", "\u0625\u0632\u0627\u0644\u0629 \u0627\u0644\u0631\u0645\u0632"),
  ("Test the Player", "\u0627\u062E\u062A\u0628\u0627\u0631 \u0627\u0644\u0645\u0634\u063A\u0644"),
  ("What Went Wrong", "\u0633\u062C\u0644 \u0627\u0644\u0623\u062E\u0637\u0627\u0621"),
  ("About Ramsa TV", "\u062D\u0648\u0644 \u0631\u0645\u0633\u0629 \u062A\u064A \u0641\u064A"),
  ("Nothing matches", "\u0644\u0627 \u0646\u062A\u0627\u0626\u062C"),
  ("Nothing here yet", "\u0644\u0627 \u0634\u064A\u0621 \u0647\u0646\u0627 \u0628\u0639\u062F"),
  ("No playlist yet", "\u0644\u0627 \u062A\u0648\u062C\u062F \u0642\u0627\u0626\u0645\u0629 \u0628\u0639\u062F"),
  ("Loading...", "\u062C\u0627\u0631 \u0627\u0644\u062A\u062D\u0645\u064A\u0644..."),
  ("LIVE", "\u0645\u0628\u0627\u0634\u0631"),
  ("Earlier", "\u0623\u0628\u0643\u0631"),
  ("Now", "\u0627\u0644\u0622\u0646"),
  ("Later", "\u0644\u0627\u062D\u0642\u0627"),
  ("As Listed", "\u0643\u0645\u0627 \u0648\u0631\u062F\u062A"),
  ("A to Z", "\u0623 - \u064A"),
  ("Z to A", "\u064A - \u0623"),
  ("Rows", "\u0635\u0641\u0648\u0641"),
  ("Posters", "\u0645\u0644\u0635\u0642\u0627\u062A"),
  ("Try Again", "\u062D\u0627\u0648\u0644 \u0645\u062C\u062F\u062F\u0627"),
  ("Name", "\u0627\u0644\u0627\u0633\u0645"),
  ("Server", "\u0627\u0644\u062E\u0627\u062F\u0645"),
  ("User name", "\u0627\u0633\u0645 \u0627\u0644\u0645\u0633\u062A\u062E\u062F\u0645"),
  ("Password", "\u0643\u0644\u0645\u0629 \u0627\u0644\u0645\u0631\u0648\u0631"),
  ("Portal", "\u0627\u0644\u0628\u0648\u0627\u0628\u0629"),
  ("MAC address", "\u0639\u0646\u0648\u0627\u0646 MAC"),
  ("The playlist's link", "\u0631\u0627\u0628\u0637 \u0627\u0644\u0642\u0627\u0626\u0645\u0629"),
  ("Guide link (optional)", "\u0631\u0627\u0628\u0637 \u0627\u0644\u062F\u0644\u064A\u0644 (\u0627\u062E\u062A\u064A\u0627\u0631\u064A)"),
  ("Paste", "\u0644\u0635\u0642"),
  ("Choose a File...", "\u0627\u062E\u062A\u0631 \u0645\u0644\u0641\u0627..."),
  ("M3U Link", "\u0631\u0627\u0628\u0637 M3U"),
  ("File", "\u0645\u0644\u0641"),
  ("Refresh Now", "\u062A\u062D\u062F\u064A\u062B \u0627\u0644\u0622\u0646"),
  ("Change...", "\u062A\u0639\u062F\u064A\u0644..."),
  ("Remove", "\u0625\u0632\u0627\u0644\u0629"),
  ("Playlist", "\u0627\u0644\u0642\u0627\u0626\u0645\u0629"),
  ("Remove the Playlist", "\u0625\u0632\u0627\u0644\u0629 \u0627\u0644\u0642\u0627\u0626\u0645\u0629"),
  ("Keep in Your Channels", "\u0625\u0636\u0627\u0641\u0629 \u0625\u0644\u0649 \u0642\u0646\u0648\u0627\u062A\u0643"),
  ("Out of Your Channels", "\u0625\u0632\u0627\u0644\u0629 \u0645\u0646 \u0642\u0646\u0648\u0627\u062A\u0643"),
  ("Move Up", "\u062A\u062D\u0631\u064A\u0643 \u0644\u0623\u0639\u0644\u0649"),
  ("Move Down", "\u062A\u062D\u0631\u064A\u0643 \u0644\u0623\u0633\u0641\u0644"),
  ("Move to the Top", "\u0625\u0644\u0649 \u0627\u0644\u0623\u0639\u0644\u0649"),
  ("Take Out of This Block", "\u0625\u0632\u0627\u0644\u0629 \u0645\u0646 \u0627\u0644\u0645\u062C\u0645\u0648\u0639\u0629"),
  ("Delete from the Playlist", "\u062D\u0630\u0641 \u0645\u0646 \u0627\u0644\u0642\u0627\u0626\u0645\u0629"),
  ("Lock This Group", "\u0642\u0641\u0644 \u0627\u0644\u0645\u062C\u0645\u0648\u0639\u0629"),
  ("Unlock This Group", "\u0641\u062A\u062D \u0642\u0641\u0644 \u0627\u0644\u0645\u062C\u0645\u0648\u0639\u0629"),
  ("Delete This Group from the Playlist", "\u062D\u0630\u0641 \u0627\u0644\u0645\u062C\u0645\u0648\u0639\u0629 \u0645\u0646 \u0627\u0644\u0642\u0627\u0626\u0645\u0629"),
  ("Rename...", "\u0625\u0639\u0627\u062F\u0629 \u062A\u0633\u0645\u064A\u0629..."),
  ("Move Earlier", "\u062A\u0642\u062F\u064A\u0645"),
  ("Delete This Block", "\u062D\u0630\u0641 \u0627\u0644\u0645\u062C\u0645\u0648\u0639\u0629"),
  ("Share or Save Elsewhere", "\u0645\u0634\u0627\u0631\u0643\u0629 \u0623\u0648 \u062D\u0641\u0638"),
  ("Delete", "\u062D\u0630\u0641"),
  ("Off", "\u0625\u064A\u0642\u0627\u0641"),
  ("15 minutes", "15 \u062F\u0642\u064A\u0642\u0629"),
  ("30 minutes", "30 \u062F\u0642\u064A\u0642\u0629"),
  ("1 hour", "\u0633\u0627\u0639\u0629"),
  ("2 hours", "\u0633\u0627\u0639\u062A\u0627\u0646"),
  ("Speed", "\u0627\u0644\u0633\u0631\u0639\u0629"),
  ("Normal", "\u0639\u0627\u062F\u064A"),
  ("Send to a TV", "\u0625\u0631\u0633\u0627\u0644 \u0625\u0644\u0649 \u0627\u0644\u062A\u0644\u0641\u0627\u0632"),
  ("Look Again", "\u0627\u0628\u062D\u062B \u0645\u062C\u062F\u062F\u0627"),
  ("Open in YouTube", "\u0641\u062A\u062D \u0641\u064A \u064A\u0648\u062A\u064A\u0648\u0628"),
  ("Season", "\u0627\u0644\u0645\u0648\u0633\u0645"),
  ("Parental PIN", "\u0631\u0645\u0632 \u0627\u0644\u0631\u0642\u0627\u0628\u0629"),
  ("Set a PIN", "\u062A\u0639\u064A\u064A\u0646 \u0631\u0645\u0632"),
  ("Only when I ask", "\u0639\u0646\u062F \u0627\u0644\u0637\u0644\u0628 \u0641\u0642\u0637"),
  ("Every time the app starts", "\u0639\u0646\u062F \u0643\u0644 \u062A\u0634\u063A\u064A\u0644"),
  ("Every 6 hours", "\u0643\u0644 6 \u0633\u0627\u0639\u0627\u062A"),
  ("Every day", "\u0643\u0644 \u064A\u0648\u0645"),
  ("Every week", "\u0643\u0644 \u0623\u0633\u0628\u0648\u0639"),
  ("To Record", "\u0644\u0644\u062A\u0633\u062C\u064A\u0644 \u0644\u0627\u062D\u0642\u0627"),
  ("Recording Now", "\u064A\u0633\u062C\u0644 \u0627\u0644\u0622\u0646"),
  ("All Live TV", "\u0643\u0644 \u0627\u0644\u0628\u062B \u0627\u0644\u0645\u0628\u0627\u0634\u0631"),
  ("All Movies", "\u0643\u0644 \u0627\u0644\u0623\u0641\u0644\u0627\u0645"),
  ("All Series", "\u0643\u0644 \u0627\u0644\u0645\u0633\u0644\u0633\u0644\u0627\u062A"),
  ("Locked", "\u0645\u0642\u0641\u0644\u0629"),
  ("Search", "\u0628\u062D\u062B"),
  ("Channels, films, groups", "\u0642\u0646\u0648\u0627\u062A\u060C \u0623\u0641\u0644\u0627\u0645\u060C \u0645\u062C\u0645\u0648\u0639\u0627\u062A"),
  ("Search every channel", "\u0627\u0628\u062D\u062B \u0641\u064A \u0643\u0644 \u0627\u0644\u0642\u0646\u0648\u0627\u062A"),
  ("Share", "\u0645\u0634\u0627\u0631\u0643\u0629"),
  ("Clear", "\u0645\u0633\u062D"),
  ("In Your Other Playlists", "\u0641\u064A \u0642\u0648\u0627\u0626\u0645\u0643 \u0627\u0644\u0623\u062E\u0631\u0649"),
  ("Small Window", "\u0646\u0627\u0641\u0630\u0629 \u0635\u063A\u064A\u0631\u0629"),
  ("Whole Screen", "\u0645\u0644\u0621 \u0627\u0644\u0634\u0627\u0634\u0629"),
  ("Kids Profile", "\u0645\u0644\u0641 \u0644\u0644\u0623\u0637\u0641\u0627\u0644"),
  ("Play Last", "\u062A\u0634\u063A\u064A\u0644 \u0627\u0644\u0623\u062E\u064A\u0631\u0629"),
  ("Offline when last looked", "\u0645\u062A\u0648\u0642\u0641\u0629 \u0639\u0646\u062F \u0622\u062E\u0631 \u0641\u062D\u0635"),
  ("No guide for this channel.", "\u0644\u0627 \u064A\u0648\u062C\u062F \u062F\u0644\u064A\u0644 \u0644\u0647\u0630\u0647 \u0627\u0644\u0642\u0646\u0627\u0629."),
  ("Looking it up...", "\u062C\u0627\u0631 \u0627\u0644\u0628\u062D\u062B..."),
  ("Rename the Block", "\u0625\u0639\u0627\u062F\u0629 \u062A\u0633\u0645\u064A\u0629 \u0627\u0644\u0645\u062C\u0645\u0648\u0639\u0629"),
  ("New Profile", "\u0645\u0644\u0641 \u0634\u062E\u0635\u064A \u062C\u062F\u064A\u062F"),
  ("Its name:", "\u0627\u0644\u0627\u0633\u0645:"),
  ("Main", "\u0627\u0644\u0631\u0626\u064A\u0633\u064A")]
  ## The app's words in Arabic (Settings > Arabic interface); a sentence not here stays English.

proc applyLanguage() =
  inc viewGen
  if optArabic: setUiLanguage("ar", ArStrings)
  else: setUiLanguage("en")
  setRtlInterface(optArabic)
  ui.redraw = true

proc keepFile(): string =
  dataDir(AppKey) / (if profile.len > 0: "ramsatv-" & profile & ".json" else: "ramsatv.json")

proc logFile(): string = dataDir(AppKey) / "ramsatv-log.txt"

proc note(what: string) =
  ## Something that went wrong, kept for the log's page (Settings, What Went Wrong).
  let line = now().format("MM-dd HH:mm:ss") & "  " & what.multiReplace(("\n", " "), ("\r", ""))
  if logLines.len > 0 and logLines[^1].endsWith(line[16 .. ^1]): return     # (said just now)
  logLines.add line
  if logLines.len > 200: logLines = logLines[^150 .. ^1]
  try:
    createDir(dataDir(AppKey))
    let f = open(logFile(), fmAppend)
    f.writeLine(line)
    f.close()
  except CatchableError: discard

proc profilesFile(): string = dataDir(AppKey) / "profiles.json"

proc saveProfiles() =
  var arr = newJArray()
  for p in profiles: arr.add %*{"id": p.id, "name": p.name, "kid": p.kid}
  try:
    createDir(dataDir(AppKey))
    writeFile(profilesFile(), $(%*{"current": profile, "list": arr}))
  except CatchableError: discard

proc loadProfiles() =
  try:
    let j = parseJson(readFile(profilesFile()))
    for p in j{"list"}.getElems: profiles.add (p{"id"}.getStr, p{"name"}.getStr, p{"kid"}.getBool)
    profile = j{"current"}.getStr
    var known = profile.len == 0
    for p in profiles:
      if p.id == profile: known = true
    if not known: profile = ""
  except CatchableError: discard
  try:
    let lines = readFile(logFile()).splitLines
    for l in lines[max(0, lines.len - 120) .. ^1]:
      if l.len > 0: logLines.add l
    if lines.len > 600: writeFile(logFile(), lines[^200 .. ^1].join("\n") & "\n")
  except CatchableError: discard

proc kidProfile(): bool =
  for p in profiles:
    if p.id == profile: return p.kid
proc cacheFile(id: string): string = dataDir(AppKey) / ("list-" & id & ".tsv")
proc recDir(): string = dataDir(AppKey) / "recordings"
proc logoDir(): string = dataDir(AppKey) / "logos"

proc curIdx(): int =
  for i in 0 ..< sources.len:
    template s: untyped = sources[i]
    if s.id == curId: return i
  -1

proc hasCur(): bool = curIdx() >= 0

proc bare(s: Source): Source =
  ## (a playlist as a worker needs it: its address and its account, none of its lists)
  Source(id: s.id, name: s.name, kind: s.kind, url: s.url, user: s.user, pass: s.pass, mac: s.mac,
         etag: s.etag, modified: s.modified)

proc flatText(s: string): string = s.multiReplace(("\t", " "), ("\n", " "), ("\r", ""))

proc saveText(): string =
  ## What is kept, as the file's text.
  var arr = newJArray()
  for s in sources:
    var favs, rec = newJArray()
    for c in s.favs: favs.add toJson(c)
    for c in s.recent: rec.add toJson(c)
    arr.add %*{"id": s.id, "name": s.name, "kind": ord(s.kind), "url": s.url, "user": s.user,
               "pass": s.pass, "mac": s.mac, "favs": favs, "recent": rec, "hidden": s.hidden,
               "removed": s.removed, "guide": s.guide, "updated": s.updated, "count": s.count,
               "etag": s.etag, "modified": s.modified}
  var pos = newJObject()
  for k, v in positions: pos[k] = %v
  var blks = newJArray()
  for b in blocks:
    var items = newJArray()
    for c in b.items: items.add toJson(c)
    blks.add %*{"name": b.name, "items": items}
  var ds = newJObject()
  for k, v in durs: ds[k] = %v
  var vars = newJObject()
  for k, v in variants: vars[k] = %v
  var tms = newJArray()
  for t in timers: tms.add %*{"name": t.name, "url": t.url, "start": t.start, "stop": t.stop}
  let j = %*{"tmdb": tmdbKey, "bg": optBg, "auto": optAuto, "shape": plShape, "pin": pinHash, "locked": lockedGroups, "hideOff": optHideOff,
             "arabic": optArabic, "timers": tms, "blocks": blks, "durs": ds, "probe": optProbe, "light": optLight, "cardTrailer": optCardTrailer, "wifiOnly": optWifiOnly, "onPicture": optOnPicture, "autoPip": optAutoPip, "gpu": optGpu, "trailerSound": optTrailerSound, "exo": optExo, "side": optSide, "variants": vars, "sources": arr, "current": curId, "ts": optTs, "refreshMode": optRefresh,
             "resume": optResume, "grid": optGrid, "v": 12, "positions": pos,
             "liked": toSeq(liked), "disliked": toSeq(disliked), "likedLast": (if likedLast.text.len > 0: toJson(likedLast) else: newJNull()),
             "intros": intros, "seenDay": seenDay,
             "lastEps": lastEps, "audioLang": optAudioLang, "subLang": optSubLang,
             "omdb": omdbKey, "subSize": optSubSize, "subBg": optSubBg, "subYellow": optSubYellow}
  $j

var saveJob: Job[int]

proc save() =
  ## Kept now, on this thread: when the app closes, before a backup.
  if saveJob != nil:
    var waited = 0
    while not saveJob.ended and waited < 800:   # (one being written: after it, never under it)
      sleep(5)
      waited += 5
    saveJob = nil
  try:
    createDir(dataDir(AppKey))
    writeFile(keepFile() & ".new", saveText())
    moveFile(keepFile() & ".new", keepFile())
  except CatchableError: discard
  dirty = false
  savedAt = ui.now

proc saveLater() =
  ## Kept on a worker (2.9.3): the file's writing was 5 to 7 ms of a frame while a film played.
  if saveJob != nil and not saveJob.ended: return     # (still dirty: asked again in a moment)
  let text = saveText()
  let (dir, dest) = (dataDir(AppKey), keepFile())
  saveJob = job(proc (): int {.gcsafe.} =
    try:
      createDir(dir)
      writeFile(dest & ".new", text)
      moveFile(dest & ".new", dest)
    except CatchableError: discard
    0)
  dirty = false
  savedAt = ui.now

proc load() =
  try:
    let j = parseJson(readFile(keepFile()))
    for s in j{"sources"}.getElems:
      var src = Source(id: s{"id"}.getStr, name: s{"name"}.getStr,
                       kind: SourceKind(clamp(s{"kind"}.getInt, 0, 3)), url: s{"url"}.getStr,
                       user: s{"user"}.getStr, pass: s{"pass"}.getStr, mac: s{"mac"}.getStr,
                       guide: s{"guide"}.getStr, updated: s{"updated"}.getBiggestInt, count: s{"count"}.getInt,
                       etag: s{"etag"}.getStr, modified: s{"modified"}.getStr)
      for c in s{"favs"}.getElems: src.favs.add channelOf(c)
      for c in s{"recent"}.getElems: src.recent.add channelOf(c)
      for h in s{"hidden"}.getElems: src.hidden.add h.getStr
      for h in s{"removed"}.getElems: src.removed.add h.getStr
      for b in s{"blocks"}.getElems:
        # (1.4 and before: a playlist's own blocks -- now everyone's, each channel with its playlist)
        var blk = Block(name: b{"name"}.getStr)
        for c in b{"items"}.getElems:
          var ch = channelOf(c)
          if ch.src.len == 0: ch.src = src.id
          blk.items.add ch
        blocks.add blk
      if src.id.len > 0: sources.add src
    for b in j{"blocks"}.getElems:
      var blk = Block(name: b{"name"}.getStr)
      for c in b{"items"}.getElems: blk.items.add channelOf(c)
      blocks.add blk
    if j{"durs"} != nil:
      for k, v in j{"durs"}: durs[k] = v.getInt
    curId = j{"current"}.getStr
    optTs = j{"ts"}.getBool
    optRefresh = clamp(j{"refreshMode"}.getInt(1), 0, RefreshNames.high)
    optResume = j{"resume"}.getBool(true)
    optGrid = j{"grid"}.getBool(true)
    optProbe = j{"probe"}.getBool(true)
    optLight = j{"light"}.getBool
    if j{"trailerSound"} != nil: optTrailerSound = j{"trailerSound"}.getBool
    if j{"gpu"} != nil: optGpu = clamp(j{"gpu"}.getInt, 0, 2)
    if j{"autoPip"} != nil: optAutoPip = j{"autoPip"}.getBool
    if j{"onPicture"} != nil: optOnPicture = j{"onPicture"}.getBool
    if j{"wifiOnly"} != nil: optWifiOnly = j{"wifiOnly"}.getBool
    if j{"cardTrailer"} != nil: optCardTrailer = j{"cardTrailer"}.getBool
    optExo = j{"exo"}.getBool(true)
    tmdbKey = j{"tmdb"}.getStr
    optBg = j{"bg"}.getBool
    optAuto = j{"auto"}.getBool
    plShape = clamp(j{"shape"}.getInt, 0, 2)
    pinHash = j{"pin"}.getStr
    for g in j{"locked"}.getElems: lockedGroups.add g.getStr
    optHideOff = j{"hideOff"}.getBool
    optArabic = j{"arabic"}.getBool
    for t in j{"timers"}.getElems:
      timers.add (t{"name"}.getStr, t{"url"}.getStr, t{"start"}.getBiggestInt.int64, t{"stop"}.getBiggestInt.int64)
    optSide = j{"side"}.getBool(true)
    if j{"variants"} != nil:
      for k, v in j{"variants"}: variants[k] = v.getStr
    if j{"v"}.getInt < 12 and sources.len > 0:
      # (1.2: iptv-org's list is the one to start with -- added beside what is there, and opened)
      let (_, name, url) = Starters[DefaultStarter]
      var have = ""
      for s in sources:
        if s.url == url: have = s.id
      if have.len == 0:
        have = "org" & $getTime().toUnix
        sources.add Source(id: have, name: name, kind: skM3u, url: url)
      curId = have
      markDirty()
    omdbKey = j{"omdb"}.getStr
    optSubSize = clamp(j{"subSize"}.getInt(1), 0, 2)
    optSubBg = j{"subBg"}.getBool(true)
    optSubYellow = j{"subYellow"}.getBool
    optAudioLang = j{"audioLang"}.getStr
    optSubLang = j{"subLang"}.getStr
    for x in j{"liked"}.getElems: liked.incl x.getStr
    for x in j{"disliked"}.getElems: disliked.incl x.getStr
    if j{"likedLast"} != nil and j{"likedLast"}.kind == JObject: likedLast = channelOf(j{"likedLast"})
    if j{"intros"} != nil and j{"intros"}.kind == JObject:
      for k, v in j{"intros"}: intros[k] = v.getInt
    if j{"seenDay"} != nil and j{"seenDay"}.kind == JObject:
      for k, v in j{"seenDay"}: seenDay[k] = v.getInt
    if j{"lastEps"} != nil and j{"lastEps"}.kind == JObject:
      for k, v in j{"lastEps"}: lastEps[k] = v.getStr
    if j{"positions"} != nil:
      for k, v in j{"positions"}: positions[k] = v.getInt
  except CatchableError: discard


const TvCinema = Theme(
  window: color(10, 10, 11), text: color(245, 245, 247),
  face: color(26, 26, 28), light: color(44, 44, 47),
  shadow: color(0, 0, 0), frame: color(46, 46, 50),
  select: color(229, 0, 43), selectText: color(255, 255, 255),
  gray: color(142, 142, 147), field: color(26, 26, 28),
  fieldText: color(245, 245, 247), scroll: color(18, 18, 20),
  tip: color(38, 38, 41), tipText: color(245, 245, 247),
  line: color(34, 34, 37), edge: color(48, 48, 52), link: color(255, 92, 108),
  hover: color(36, 36, 39), face2: color(34, 34, 37),
  inactiveTitle: color(10, 10, 11), inactiveTitleText: color(142, 142, 147))
  ## Cinema (2.9): a dark room and one red -- black pages, cards of dark gray with wide round
  ## corners, white words, the pictures doing the talking; drawn in the kit's Harmony look.

proc applyColors() =
  ## The app's look: Cinema, the only one (the Store and Emerald Glass looks went in 2.9 and 1.0).
  mobileStyle.bar = Color()
  uiLook = lookHarmony
  ui.theme = TvCinema
  ui.redraw = true
