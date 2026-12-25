# Introduction, Shortcut ideas and one look

December 23, 2026. The owner approved these from a before/after mockup, then
asked for three changes: say that whole photos, videos and documents float too,
use a realistic iPhone for Back Tap, and give Shortcuts its own page.

## Introduction

Five pages. The owner asked for a full guide that the question mark replays, then
for one path, then for no more than about five pages with Pro at the end
(December 24, 2026):

1. **Keep anything in view:** five screens that change by themselves: a timer on the
   Home Screen, a script scrolling over a video call, a recipe over a grocery page,
   a booking code over a check-in form and a playing video over notes. A window can only be looked at, so no example
   may suggest typing in it.
2. **Tap it, then float it:** the steps, then the same window over three apps.
3. **Float almost anything:** eight windows of the same size, one for each kind. The
   video plays and the script scrolls, unless Reduce Motion is on.
4. **Start it from anywhere:** Back Tap on a real iPhone beside the Share Sheet,
   Siri, the Action Button, Control Center, widgets, NFC and automations. Set Up
   Shortcuts opens every installer; Get Ideas opens Shortcut ideas.
5. **Unlock everything with Pro:** Free beside Pro, then the App Store's own yearly
   price and trial once they load (`ProCopy.offer`). The button opens the Pro
   screen, which has the full terms. Continue with Free leaves without it.

The apps are blank or made up, never copies of real ones.

It opens by itself once, on the first plain launch
(`AppSettings.hasOfferedIntroduction`). It never opens when a Shortcut, share,
file, link or notification opened Cod, and it closes if one arrives. It's an
overlay in `RootView`, not a sheet, so those can still show their own screen.
The Float tab card, its question mark and Shortcuts → Guide open it again, with
Close in place of Skip. Large text and landscape show all five pages in one scrolling list.

The iPhone is a real photo: [iPhone 17 Pro Max by George Lyamin](https://unsplash.com/photos/rose-gold-smartphone-resting-on-a-dark-blue-surface-RRKIzrI1ZcY),
under the [Unsplash License](https://unsplash.com/license) (free for commercial
use, credit not required), cropped to 1200 × 1320. It replaced a 3D render: Apple's
[marketing guidelines](https://developer.apple.com/app-store/marketing/guidelines/)
allow custom photography but not simulated Apple products. The tap badge sits over
the logo.

## Shortcut ideas

`ShortcutIdeasView` opens from the guide, Set up fast floating and the Shortcuts tab: Siri
phrases, the three ready-made Shortcuts, one-press ideas, automations, chains and
all 13 actions. App-open automations are left out on purpose: Cod has to open to
start a window, and going back to the app would run the automation again.

## Shortcuts tab and Settings

December 24, 2026. The owner asked for a justified fourth tab and a tidier Settings.

- **Shortcuts** (`ShortcutsView`): the three ready-made Shortcuts, Set up fast
  floating, Siri phrases, Shortcut ideas, the guide, and why sharing needs another
  step. All of it was in Settings or a page deeper.
- **Settings** keeps every option. Floating and Recents stay on the first page.
  New screenshots, Crop editor, Text recognition and Save to an album are pages that
  show their current value.
- **What Cod can and can't do** groups what works, then says what iOS doesn't allow and
  what to do instead. It ends with "Inspired by Snapper.", in exactly those words and
  without a link. The app never mentions jailbreaking.
- **Privacy** starts with three plain points. Every paragraph of the full text sits
  unchanged in a row that opens. Change the text there and in the hosted policy together.

## Everything else

- **Colors:** `CodList`, `CodForm`, `codPage` and `codCard` on every screen.
- **Set up fast floating:** starts with setup. "Why these steps?" is last, word for word.
- **Pro:** plans, button, terms and Restore come before the feature list.
- **Recents:** every card has the shape its window floated in (`RecentCard`); tools
  show a small still of their window (`ToolThumbnail`).
- **Crop bar:** Float is blue, the other actions are white, in the same order.
- **App Store keywords:** see [the draft](app-store-draft.md).
