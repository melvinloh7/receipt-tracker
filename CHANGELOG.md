# Changelog

What changed in each build of the Receipts app. The newest is at the top.
Download any build from the repo's Releases page and install it over the
current app; your data stays.

Builds not listed (3–6, 13, 15, 17, 19, 30, 31, 33, 35, 36, 38, 40, 41, 43, 45, 47, 48) were repeat, failed or test builds
with no release of their own.

## Build 49 · 20 Dec 2026
- **Share to Receipts.** Take a screenshot (or pick any image in another app),
  tap Share, and choose Receipts. The image goes into the chat like a gallery
  pick (no frame crop) and starts reading, so it lands in Spending like any
  other receipt. Sharing several images at once adds each one. Works whether
  the app is open or closed.

## Build 46 · 18 Dec 2026
- **Review in the chat.** A card that needs checking now has a **Reviewed**
  button instead of "Log it" (a photo is saved the moment you snap it, so
  logging was an extra step). Once nothing is missing, one tap accepts any
  remaining AI guesses and marks it reviewed, like Mark reviewed on the edit
  screen. While the date, category or amount is missing, the button waits.
- **Tap a guess to confirm it.** Each "AI guessed" chip now has a tick: tap it
  if it's right. When the last one is confirmed and nothing is missing, the
  transaction is reviewed by itself.

## Build 44 · 15 Dec 2026
- **Dates show the year.** The edit screen always shows it ("Wed, 14 Dec
  2016"), and lists and cards add it when it isn't this year. A date from
  another year (and more than two months back) is outlined in amber with "Not
  this year: is 2016 right?", to catch typos.
- **Today button in the calendar.** Tap the date, then Today to jump to and
  pick today. The calendar shows the full date with the year on top.
- **Fixed: receipts with old dates couldn't be opened in the calendar.** It only
  went back to 2021; it now goes back to 2000, or further for an older date.
- **All in Spending:** a span of more than two years now shows one bar per
  year instead of hundreds of hair-thin monthly bars.
- **"Filters on" bar in Spending,** with Clear, so a leftover search or filter
  can't quietly hide receipts.
- **Date check: last year misread for a recent receipt** (13/12/25 snapped on
  14 Dec 2026) now becomes this year.

## Build 42 · 11 Dec 2026
- **Paid by me (or not).** Every transaction is paid by you unless you say
  otherwise: tell the chat "paid by Des" (or "Des paid"), or turn off "Paid by
  me" on the edit screen and pick who paid. The card then says "Paid by Des ·
  you owe S$62.14" (your share), Spending shows "paid by Des" on the row and
  has a "Paid by others" filter, and the Receipt Expenses sheet has a new
  "Paid by" column (Me, or the person's name). It only shows whom you owe;
  paying them back isn't tracked. "Shared with Des" still only splits the bill.
- **Date check also catches impossible years.** A receipt read as 2020 (or a
  year ahead) when you snapped it in 2026 gets the snap's year instead, then
  the day/month check runs as before. Flagged as "AI guessed" like a swap.

## Build 39 · 9 Dec 2026
- **The countdown is back, as a setting.** Settings → AI → "Wait before
  reading a new photo": don't wait (the default), 5, 10, 15 or 30 seconds.
  While a photo waits, anything you type or reply goes to the AI with the
  photo in the same request, so it costs nothing extra. The timer pauses while
  you're typing, sending a detail reads it straight away, and "Read now" or
  leaving the chat skips the wait.

## Build 37 · 9 Dec 2026
- **Reply to a transaction.** Swipe right on a photo, card or message (or
  long-press → Reply) and type: what you write goes to that transaction, even
  far up a long chat. The AI applies it ("shared with Des", "category is
  Family"), it's added to the transaction's notes, and your message shows a
  quote of what it replied to.
- **No more countdown after a snap.** Photos start reading straight away. Add
  details by replying, or just type them while it reads: words without an
  amount go to the receipt being read. If the AI hasn't started on it yet
  (another receipt ahead of it), the detail joins the note at no extra cost;
  otherwise it's applied right after the read, as one extra request.
- **Type new expenses while a receipt is being read.** The text box no longer
  locks; anything with an amount starts a new expense.
- **The chat is in time order,** so replies and results appear at the bottom
  where you're looking; cards still update in place.
- **Fixed: a chat card kept spinning after the receipt was read.** After a
  read, the app renamed the photo in Drive before telling the chat it was done,
  and a slow Drive call could hold that up indefinitely. The rename now happens
  in the background (with a time limit), and the chat also picks up the saved
  result on its own, so the spinner always stops once the read is saved.
- **Cards that need checking say "Needs review"** at the top.

## Build 34 · 7 Dec 2026
- **Day/month check on receipt dates.** A numeric date like 12/06/2026 can mean
  12 June or 6 December. The AI is now told Singapore receipts are day first,
  and after it reads the date, the app checks it for free (no extra AI
  request): if the day and month could be swapped, it keeps whichever date is
  nearer to when you snapped the receipt, and never one more than a day after.
  A swapped date shows as "AI guessed" with a short note, so you can check it.
  Dates with a month name (12 Jun 2026) or year first are left alone, and a
  date you give in a correction is never second-guessed.

## Build 32 · 3 Dec 2026 · Version 2 (major redesign)
A new, camera-first look. Your data, the AI reading, Drive uploads and the
Receipt Expenses sheet work exactly as before.

- **Capture is the home screen:** a live camera with a frame guide. Snap,
  pick from the gallery (bottom left), or tap Type, or swipe up, to type an
  expense. The old Snap / From gallery / Quick add buttons are gone.
- **One chat for everything,** with the camera as a strip on top (pull down to
  go back to it). After a snap you get a few seconds to add a note ("split with
  Des") before it reads; or tap Read now, or just leave.
- **Cards in the chat:** complete ones are logged straight away and have an
  Edit button; ones with gaps offer quick fixes (Missing date: Today?, Missing
  category: Choose) plus Log it and Edit details. Fields the AI guessed show a
  dashed outline.
- **Long-press any message** for the time it was logged, Copy message and
  Select text. App cards also offer Edit.
- **Spending replaces Logged:** total and chart for 1W, 1M, 3M, 6M, 1Y or All
  (tap a bar for that day, week or month), a category breakdown, search and
  filters. Receipts to review are always grouped at the top.
- **No account card on the home screen.** The top pill shows receipts reading
  or to review; it turns orange ("Not syncing · Sign in") only if you're signed
  out.
- **Light and dark mode** follow your phone's setting.
- **Camera, interim:** photos are cropped to the on-screen frame instead of
  Google's scanner's exact edges. Not ideal: no auto-snap, straightening or
  shadow clean-up. To be user-tested; switching the shutter to Google's scanner
  is a likely future change (see docs/decisions.md).
- **Going back:** the previous version is kept on the `classic-ui` branch and
  as Build 29 on the Releases page.

## Build 29 · 29 Nov 2026
- Transactions and categories now live in their own Google Sheet,
  "Receipt Expenses", in the Life Dashboard / Receipts folder, instead of tabs
  in the Life Dashboard ledger. Your existing rows were copied over.
- Names typed in the Who field use your saved spelling ("des" becomes "Des").

## Build 28 · 26 Nov 2026
- New default AI model: gemini-3.5-flash-lite (fast, rarely busy).
- Backups are now a list, tried in order once each if the main model is busy:
  gemini-3.5-flash, then gemini-3.8-flash. Edit the list in Settings.
- If you already changed the models in Settings, your choices are kept.

## Build 27 · 23 Nov 2026
- "Gemini is busy" messages now include Google's own reply (e.g. "503
  UNAVAILABLE: This model is currently experiencing high demand…").

## Build 26 · 23 Nov 2026
- Uses far fewer of your 20 free Gemini requests a day:
  - when Gemini is busy, at most 2 tries on the main model and 1 on the
    backup (was up to 3 + 3);
  - a failed receipt is retried automatically on opening the app at most once
    every 15 minutes (was every time you opened it).
- Settings shows how many Gemini requests this phone has used since the daily
  reset (around 4pm Singapore time), per model.

## Build 25 · 23 Nov 2026
- Fixed "This model is currently experiencing high demand" (Gemini 503):
  the app now waits longer between retries (about 5, 15 and 30 seconds), then
  tries a backup model once (gemini-3.7-flash, set in Settings; each model has
  its own free daily allowance).
- If Gemini is still busy, the receipt says so plainly and is retried
  automatically next time you open the app.

## Build 24 · 23 Nov 2026
- Settings now shows which build you have (at the bottom).
- Each download page now lists what changed in that build.
- Added this changelog.

## Build 23 · 21 Nov 2026
- Gemini rate limits handled properly: waits when Google asks for a short
  pause, stops (instead of retrying) when the daily free allowance is used up,
  and tells you which limit was hit.
- Opening the app no longer retries receipts that failed on a quota error.
- AI reads run one at a time, so a burst of receipts doesn't hit Gemini at once.

## Build 22 · 21 Nov 2026
- Fixed "Thinking level MINIMAL is not supported": if Gemini rejects a thinking
  setting, the app retries without one.

## Build 21 · 21 Nov 2026 · Phase 3
- **Ledger sync:** every transaction is copied to the Expenses tab of the Life
  Dashboard ledger a few seconds after it changes. Deletes remove the row.
  Settings has Sync now and Restore (for a new phone).
- **Splits:** Add person (from your saved people or someone new) and Split…
  (evenly, or custom amounts with a "left to assign" counter).
- **Quick add:** log an expense without a photo, e.g. "Grab to airport 32.50
  yesterday".
- **Logged:** search; filters for dates, category, status and person; running
  total of your share.
- **Catch-up:** on opening the app, cut-off AI reads resume, no-signal failures
  retry, waiting photos upload, and the ledger syncs.
- **Duplicate warning** when another receipt has the same amount and date.
- Ledger amounts are written as numbers, so the sheet can add them up.

## Build 18 · 21 Nov 2026
- Receipts are saved as soon as you tap Read receipt or send your note, and
  show "Reading receipt…" in Logged while the AI works. You can leave the chat.
- Failed reads show "AI couldn't read it · tap to retry".
- The chat's Save button is now Done; edits are kept if you just go back.
- Photos upload once the AI has named them, so Drive gets the final name.

## Build 16 · 21 Nov 2026 · Phase 2
- **AI chat after the photo:** type a note or tap Read receipt; Gemini fills in
  date, description, category, amount, who and card last 4.
- Amber = AI guess, red = missing. Fix by tapping a field or replying in chat.
- Review screen: edit, Mark reviewed, Delete photo (keeps the transaction).
- Changing date or description renames and moves the Drive file.
- People list in Settings.

## Build 14 · 21 Nov 2026
- New **From gallery** button for screenshots and e-receipts: no edge
  detection, so they're no longer warped. Snap receipt is now camera only.

## Build 12 · 18 Nov 2026
- Fixed the scanner crashing on start (PlatformException / NullPointerException).

## Build 11 · 16 Nov 2026 · Phase 1
- Snap receipt with Google's document scanner (auto-crop and straighten).
- Compression to about 100–200 KB, upload to Drive in the background, named
  `YYYYMMDD-description.jpg` in year/month folders.
- Logged list with thumbnails; receipt view with zoom and Delete.
- Compression settings in Settings.

## Build 10 · 16 Nov 2026
- Background work with a progress notification and an alert when done, so you
  can switch apps.

## Build 9 · 16 Nov 2026
- Connection test shows live progress for each check and runs them together.

## Build 8 · 16 Nov 2026
- Fixed Gemini connections dropping: replies are streamed; added a quick
  "reach Gemini" check.

## Build 7 · 16 Nov 2026
- Retries dropped connections; Settings no longer hides text behind Android's
  buttons; error messages can be copied.

## Build 2 · 14 Nov 2026
- Google sign-in works (Web client ID added).

## Build 1 · 8 Nov 2026 · Phase 0
- First version: home screen, Google sign-in, connection test for Drive, the
  ledger and Gemini, and automatic builds.
