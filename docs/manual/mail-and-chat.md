# Mail and chat

IMAP, SMTP, Microsoft 365, Gmail, JMAP; XMPP.

[The manual](README.md) · before: [Maps, 3D, canvas and games](maps-canvas-3d.md) · next: [Image editing](image-editing.md)

On this page: [Mail](#mail) · [Chat](#chat)

## Mail

![Retro Mail: All Inboxes in threads, tags, the conversation in the preview pane](../mail.png)

`examples/mail.nim` is **Retro Mail 1.5.0**: Outlook Express 4 to look at and to
use, with what the new Outlook does, for Microsoft 365, Outlook.com and Gmail
-- and any other provider through IMAP (new mail the moment it comes),
POP3, JMAP (Fastmail) or a company's own Exchange (EWS). Its mail is kept
encrypted on the device; who a message is from is checked (the
provider's checks, its DKIM signature verified here), and what is there to
fool -- a sender's name that is not theirs, a look-alike domain, a link that
goes somewhere other than it says, tracking pictures -- is told or taken
out. It is the toolkit's network modules at work:

- `retroui/oauth` signs in in the system browser (OAuth 2.0, PKCE, a loopback
  address) and `retroui/secrets` keeps the tokens (DPAPI, the keychain,
  libsecret): no password is ever typed into the app.
- `retroui/http` talks to Microsoft Graph and the Gmail API from the sync
  thread (WinHTTP, libcurl, Java's HTTP on Android).
- `retroui/imap` (with IDLE: push), `retroui/pop3`, `retroui/jmap`,
  `retroui/ews` (Exchange, signed in with NTLM by `retroui/ntlm`) and
  `retroui/smtp` read and send any other provider's mail, over
  `retroui/netconn`'s connections (the system's own TLS: SChannel, Secure
  Transport, Java's, OpenSSL loaded when needed); `retroui/mailsetup` finds
  an address's servers (autoconfig, Thunderbird's list, DNS; the big
  providers' POP3 and app-password steps known).
- `retroui/mailauth` checks who a message is from: DKIM (RSA and Ed25519)
  verified here against the keys in DNS (`retroui/dnsquery`: the system's
  resolver), the provider's Authentication-Results believed from its own
  servers only, DMARC's policy; `retroui/mailsafety` takes tracking out and
  finds the links and senders made to fool, by the Public Suffix List and
  Unicode's look-alike letters (`retroui/domains`).
- `retroui/db` keeps every message in SQLite with a full-text index --
  encrypted, page by page (`openDb(path, key = ...)`): search is offline
  and instant; `retroui/mime` reads and writes the messages (base64,
  quoted-printable and charsets sixteen bytes at a time).
- `htmlView` draws the mail -- newsletters' nested tables and styles,
  hidden preheaders, quotes, Arabic -- with no browser and no script;
  pictures from the web wait until asked.
- `retroui/richedit` writes it: bold, colors, lists, quotes, links,
  signatures.

Threads with + and - boxes, Focused and Other, tags in their colors,
flags, pin, snooze, quick replies, send later, the calendar, people, to do
and notes; Undo and Undo Send, many messages at once, Quick Steps, Sweep,
Follow Up, Message Rules, meeting invitations, Automatic Replies, Local
Folders (Outlook Express's mail imported), spelling and AutoCorrect in
English and Arabic, Summarize and Translate with your own key, Print with a
preview, Properties and Message Source, Find Message, Search Folders,
Unsubscribe, Block Sender, Ignore Conversation, My Templates, the new-mail
sound; on a phone in the 3.1 look,
swipe a message right to archive it, left to delete it, hold one to choose
several, pull to refresh. On a phone or a tablet in Glass or Gloss
(a phone starts in Gloss) it is a phone's mail as 2012 drew it: Mailboxes
with each inbox's unread, a folder's messages with their blue dots, one
message with "3 of 9" and its arrows, names in capsules, sheets for Flag,
Mark as Unread and Reply, writing with Cancel and Send, Settings in groups as
a phone's (the accounts, when mail comes, reading, writing, what is kept safe,
Appearance; the rest in More Options; About Retro Mail as a phone's page); on a tablet the
list down the left, the message beside it, and Calendar, People, To Do and Notes the whole width. Adding an account is your address and Enter: the browser opens the
right sign-in page, done (`docs/retromail.md`: the app registrations a build
carries, made once); for any other provider, the password, and the servers
are found -- IMAP, POP3, JMAP or Exchange, and where the provider wants an
app password, how to make one.

How fast (`tools/mailbench.nim`, 50,000 messages, encrypted): the store
opens in under a millisecond, a folder of 3,000 shows in 9 ms, a search in
6 ms, a sync stores 28,000 headers a second.

| | |
|---|---|
| ![Retro Mail's start page and Add Account Wizard](../mail-wizard.png) | ![Retro Mail on a phone, a message swiped](../mail-phone.png) |

## Chat

`retroui/xmpp` is chat on XMPP (Jabber): an account on any public server,
talking to anyone on any XMPP app (Conversations, Gajim, Monal, Dino...).
Signing on (STARTTLS, SASL), the contact list and its groups, presence and
status notes, typing notifications, delivery receipts, the messages you
send from another device, asking to add someone, profiles with a picture,
chat rooms, files (HTTP upload), making an account from inside the app
where the server allows it, and the history the server keeps (the message
archive, XEP-0313: `askArchive` -- what you said from your other devices,
or while this one was off, a page at a time). The connection runs on a
thread of its own:

```nim
import retroui, retroui/xmpp
xmppStart("me@yax.im", "my password")
app "Chat", 400, 300:
  for e in xmppEvents():
    if e.kind == xeMessage: echo e.jid, ": ", e.text
  if button("Hello"): discard sendChat("friend@xmpp.jp", "Hello!")
  if xmppRunning(): wakeIn(250)
```

`retroui/omemo` locks the messages end to end, as Conversations, Monal,
Gajim, Dino and Siskin do (OMEMO 0.3, the Signal protocol: X3DH, then the
double ratchet -- a new key for every message): the server carries words
it cannot read. Each device has its own keys, kept in one file; trust is
blind until you verify a device's fingerprint. Files go locked too
(`encryptFile`, aesgcm://). The cryptography is OpenSSL's libcrypto
(X25519, Ed25519, AES), loaded when needed:

```nim
import retroui/omemo
let keys = omemoOpen(dataDir("chat"), "me@yax.im")
for e in xmppEvents():
  if keys.omemoHandle(e): continue                 # its own answers
  if e.kind == xeOnline: keys.omemoStart()          # this device's keys published
  if e.kind == xeMessage and isEncrypted(e):
    let (ok, words, why) = keys.omemoDecrypt(e)
discard keys.omemoSend("friend@xmpp.jp", "Hello!")  # when their keys are here
for n in keys.omemoNotes(): echo n                  # sent, could not send, devices
```

![Retro Communicator: the friends list and a talk](../communicator.png)

Build with `-d:ssl` (OpenSSL, loaded at run time). `examples/communicator.nim`
is **Retro Communicator** on it (`nimble communicator`): the friends list
with groups, a window for each talk, rooms, away messages, your profile
with a picture and a QR code to add you, files sent, the sounds of 1999 --
and the history synced from the server when you sign on (Earlier messages
in a talk goes further back), and **voice messages**: the microphone
button records (Termux:API on a phone, PulseAudio or ALSA on Linux; AAC in
an .m4a with ffmpeg, as Conversations and Monal play it) and sends it, and
a voice message that comes plays in the talk -- and **encryption**: the
lock button in a talk (on by itself when the other one's app has OMEMO),
the fingerprints in Info and My Profile, files and voice messages locked
too.

In a web page (`retrokit web --threads`) the connection is a WebSocket
(RFC 7395) to the address the server's host-meta names (Prosody's
`mod_websocket`, ejabberd's `ejabberd_http_ws`).
