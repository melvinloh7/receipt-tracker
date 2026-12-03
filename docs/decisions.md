# Design decisions

Choices that were made knowingly as a trade-off, so they can be revisited.

## Camera: our own camera with a frame guide (Build 30, 3 Dec 2026)

**Status:** interim. Not ideal. Needs more extensive user testing; switching to
option 2 below is a likely future change.

The redesign (Version 2) makes the home screen a live camera, like a QR payment
app. Google's ML Kit document scanner, used for snapping up to Build 29, is only
available as a complete screen of its own (its own camera, shutter, edge
detection and crop). It cannot run inside the app's camera view, so the two
cannot be combined.

Options considered:

1. **Our own camera, cropped to an on-screen frame guide (chosen for now).**
   One tap from the home screen. The photo is cropped to the frame before
   compression, so most of the background is removed and the receipt keeps the
   full 1,600 px long side.
   Lost compared with Google's scanner: exact edge detection, auto-snap when a
   receipt is found, straightening of angled shots, auto-rotation, and
   shadow/crease clean-up.
2. **Our camera as a viewfinder; the shutter opens Google's scanner.** Same crop
   quality as Build 29, but two steps per receipt and a hand-over between
   cameras. **Likely next step** if testing shows the frame-guide crop isn't
   good enough.
3. **Our own camera, then a manual drag-the-corners crop.** Tidy results, but a
   manual step per receipt.

Why the crop matters: it doesn't change Gemini request counts or quota (every
photo is shrunk before sending, and cost depends on image size, not content),
but a receipt that fills the frame keeps more pixels, so small print reads more
reliably.

What to test before deciding:

- How often the AI misreads amounts, dates or merchants on frame-guide photos,
  compared with Build 29 scans.
- Long receipts that don't fit the frame; angled or crumpled receipts; low light.
- Whether the extra step of option 2 is acceptable in daily use.

To switch to option 2: `google_mlkit_document_scanner` is still a dependency.
The Build 29 snapping code is on the `classic-ui` branch
(`lib/screens/home_screen.dart`, `_snap`).

## Restore point before Version 2

The last pre-redesign code (Build 29) is on the `classic-ui` branch, and the
Build 29 APK stays on the Releases page.

Android won't install an older build number over a newer one. To go back
without losing anything, rebuild the `classic-ui` code through CI: it gets a
new, higher build number, so it installs over Version 2 and keeps your data
(the database and sheet layout are unchanged). The alternative, uninstalling
and installing the Build 29 APK, works too, but then restore your transactions
from the sheet in Settings.
