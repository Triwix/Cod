# Build 38: build 37 audit fixes

The build 37 audit listed 27 findings. All are fixed here. Decisions the owner
accepted before the work: floating anything from a PDF needs Pro (cropping,
copying and saving stay free); History Off stops saving web links but keeps
recent tools; imported scripts stay separate from the user's draft.

## Saved data

- **D2** Colors outside sRGB, which iOS's picker returns, save and load. A row
  that can't be read no longer hides the rest: the readable cards, tools and
  links show, and the unreadable rows are kept (`SavedList`).
- **D3** Image cleanup at launch runs only when every list was read in full and
  the device has been unlocked since restarting.
- **D4** Imported scripts are edited separately. "Keep as My Draft" replaces
  the draft, after asking if there is one.
- **D1** Recents and Settings use one `RecentsCleaner`. Clear Recents removes
  unstarred images, videos, tools, documents and links. Delete Everything also
  removes starred items, saved cards and any unsaved script edit. The user's
  own draft and the images of a floating set are kept.
- **T2** An event without a chosen date gets a fixed one when it's created or
  first loaded, so it stops moving each day.
- **V1** Changing speed while a video floats updates its Recents item.

## Requests and Shortcuts

- **E1** Opening a file from a Shortcut no longer cancels itself.
- **E2** Starting something new stops an earlier request from opening late, and
  Home's buttons come back.
- **E3** Saving, renaming, starring or deleting refreshes the names in Shortcuts.
- **W2** The newest share wins. An older or unpaid link waits on the Float
  screen for up to a day instead of disappearing.

## Pro

- **P1** A crop keeps its PDF requirement, including later from Recents.
- **P2** The Pro screen separates web links from what works on your own videos.
- **P3** Trials show per plan, only when eligible, with a safe cancellation time.
- **P4** With Lifetime and a subscription that still renews, Cod says so and
  keeps Manage Subscription.

## Tools, video and documents

- **L1** Setting up the Speedometer uses location only with Cod open. Only the
  readings on screen are read. Denied location says so.
- **T1** Closing a timer with Keep Running off always cancels its alarm.
- **M1** Image sets are resized one at a time; a cancelled import leaves nothing.
- **M2** Long documents stop at the limit, say so and offer a page range.
- **M3** Text files with a byte order mark, UTF-8 or Windows/Latin 1 open
  correctly, and page numbers accept other digits (٣, ३).
- **V2** A video stays silent until its section is ready.
- **U1** Edit Before Floating shows a script's text.
- **U2** Pinching back to fit leaves Move mode.

## Web video

- **W1** Float on a web page and in Safari's popup says when it didn't work.
- **W3** Buttons that are off or off screen do no layout work.

## Checks

- **Q1** The verifier requires the app's web script (identical to Safari's), the
  extension's popup files and each required privacy reason.
- **Q2** Screenshot and GIF tests set up or check what they need.
- **Q3** A missing plan or trial in the local StoreKit file fails instead of
  skipping.

## Testing Pro on a phone

Debug builds on a device (Cod Test) have **Unlock Pro for testing** in Settings,
on by default. Turn it off to see the free tier or try a sandbox purchase. It
isn't compiled into Release, and `verify-store-build.sh` rejects a build that
contains it.

## Verification

- 368 unit tests: 365 pass, 3 StoreKit tests skip because Apple's local store
  doesn't start on these simulators. `Build38Tests` and `WebFloatTests` add 45,
  the second running the web scripts in a real web view.
- 89 UI tests: 85 pass and 4 skip because simulators have no Picture in Picture.
  They ran across three new iPhone simulators, plus the 13-inch iPad for the
  screenshot test. The first full run had six failures, all in the tests: one
  used an old dialog title, two assumed leftover data or a warm Photos picker,
  one scrolled past its target on iPad, and two lost a tap or timed out in iOS's
  own screens while the simulators were busy. Those were fixed and passed when
  rerun. The other two Shortcut tests failed once in a busy rerun, then all three
  passed twice on their own. The whole suite wasn't repeated afterwards.
- The Release build passes `verify-store-build.sh` and
  `verify-supported-source.sh`, and the verifier's 23 tests pass.
- Not verified: anything that needs a phone (real Picture in Picture, alarm
  sound, background GPS, early video sound, pinching), purchases in the App
  Store sandbox, and the names Siri and Shortcuts show after a save.
