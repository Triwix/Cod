# Introduction, Shortcut ideas and one look

December 23, 2026. The owner approved these from a before/after mockup, then
asked for three changes: say that whole photos, videos and documents float too,
use a realistic iPhone for Back Tap, and give Shortcuts its own page.

## Introduction

Four pictures replace the text list:

1. **All of it, or just a part:** a crop beside a whole photo, video and document
2. **Float it over any app**
3. **Tap the back to snip:** Add Crop Shortcut
4. **Start it from anywhere:** Share Sheet, Siri, Action Button, NFC

It opens by itself once, on the first plain launch
(`AppSettings.hasOfferedIntroduction`). It never opens when a Shortcut, share,
file, link or notification opened Cod, and it closes if one arrives. It's an
overlay in `RootView`, not a sheet, so those can still show their own screen.
The Float tab card and Settings → Quick introduction still open it. Large
text and landscape show all four pages in one scrolling list.

The iPhone is original: `phoneback` in `Tools/example-pictures/scenes.metal`,
rendered at 1200 × 1320 with 900 samples. Apple's product photos aren't ours to
ship. It has no Apple logo.

## Shortcut ideas

`ShortcutIdeasView` opens from the introduction, the guide and Settings: Siri
phrases, the three ready-made Shortcuts, one-press ideas, automations, chains and
all 13 actions. App-open automations are left out on purpose: Cod has to open to
start a window, and going back to the app would run the automation again.

## Everything else

- **Colors:** `CodList`, `CodForm`, `codPage` and `codCard` on every screen.
- **Guide:** starts with setup. "Why these steps?" is last, word for word.
- **Pro:** plans, button, terms and Restore come before the feature list.
- **Recents:** tools show a small still of their window (`ToolThumbnail`).
- **Crop bar:** Float is blue, the other actions are white, in the same order.
- **App Store keywords:** see [the draft](app-store-draft.md).
