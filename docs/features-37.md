# Build 37: feature sweep fixes and Shortcuts actions

The owner asked for a final feature sweep before UI/UX work, then chose items
1–3 (dead ends), 4–7 (Shortcuts actions) and 9 (document text to the
teleprompter). Webpage snapshots (8) and backup/export (10) weren't chosen.

## Fixes

1. **Video playback is remembered.** A video's speed and section are stored
   with its Recents item (`Snap.videoSpeed`, `videoSectionStart`,
   `videoSectionEnd`, all optional so older Recents decode). Floating it again
   from Recents opens at the same speed and section. Unknown speeds and
   backward sections are ignored.
2. **Translations can float.** The Translate result has a Float button. After
   the system translator's Replace with Translation, the screen shows the
   translation and floats that, as a text card (Pro, like other text cards).
3. **Web video pages are in Recents.** Pages opened in Video from a Link are
   kept (`RecentLinks`, 20 unstarred, starred kept), with their title. They can
   be starred, removed, copied and cleared with the rest of Recents, and the
   newest five show on the empty web video screen. Pages are recorded when
   opened and when Float is tapped, since the video may be on a different page
   from the one first opened.

## Shortcuts actions

| Action | What it does |
|---|---|
| Stop Floating | Closes the floating window without opening Cod. Says "Nothing is floating" otherwise. |
| Float Timer With Cod | Minutes, seconds and an optional alarm (iOS 26+). Uses the last timer's look. |
| Float Tool With Cod | Stopwatch, Current Time, World Clock, Pomodoro, System Monitor or Speedometer, set up as last floated. |
| Float Video With Cod | Floats a video file straight away. |
| Open Document With Cod | Opens a PDF, Office, iWork, text or Markdown file in Cod, ready to float. |

Siri phrases were added for Float Tool and Stop Floating. Files from
Shortcuts are copied to Cod's temporary folder and removed once opened. Pro
gating is unchanged: each action goes through the same checks as the app.

## Document text to the teleprompter

The PDF screen (also used for Word, PowerPoint and the other converted
documents) has **Use Text as Teleprompter Script**. It reads the text page by
page, joins lines into paragraphs, limits it to the teleprompter's 20,000
characters and opens the Text editor with Teleprompter on. Scanned PDFs have
no text and say so.

## Verification

- 322 unit tests pass (3 StoreKit tests skip on the iOS 26 simulators).
  `CodTests/Build37Tests.swift` adds 15: stored playback, link history, timer
  and tool setup, Shortcut file cleanup and script extraction (including the
  Word fixture).
- `CodLaunchUITests/Build37UITests.swift` (3 tests, passing): a video floated
  at 1.5× reopens from Recents at 1.5×; an opened page is listed in Recents and
  reopens; a PDF's text opens as a teleprompter script.
- The App Intents metadata lists all five new actions.
- Release build passes `verify-store-build.sh`, `verify-supported-source.sh`
  and the verifier's 17 tests. The AlarmKit weak-link check now accepts a
  universal binary, where each slice lists AlarmKit (every slice must still be
  weak).
- Not verified: the Translate Float button (needs recognized text from an
  image), running the actions in the Shortcuts app, and anything on a phone.
