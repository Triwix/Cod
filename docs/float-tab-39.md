# Float tab: tap to float

December 22, 2026. The owner approved this from a clickable mockup. Only the
Float tab, the bar above the tabs and one Settings section changed.

## The rule

Tap a picture or tool to float it. The smaller button on it changes it first:
Crop for pictures, settings for tools.

These open a screen instead of floating:

- every Pro tool without Pro, so nobody meets a price screen first (Timer,
  Stopwatch and Current Time are free, so they float)
- Text with an empty draft
- Countdown To until an event has been set and floated once
- Speedometer without location access
- a timer set to zero
- a tool that is already floating, which opens its controls

A tile shows and floats the tool's last setup (`ToolSetup`), and its editor
opens with the same one.

## Where things went

| Before | Now |
|---|---|
| Float and Crop buttons in rows | The picture floats; Crop sits in its corner |
| Image Set | See all, then choose two or more photos |
| Crop Photo | Crop on each picture; Crop another photo for the rest |
| Now floating, Timer alarms, Visual timers | The bar above every tab, then one tap |
| Floating guide & setup (last row) | Guide & setup, top right |
| Earlier shared images (near the end) | Top, with the other waiting items |

## Color

The owner found the gray version bare and monotone, then found a version with
a colored frame around every tool and mixed icon colors "too fruity"
(December 23, 2026). What stays is one color family:

- The page is a pale water blue in light mode and the app icon's navy in dark
  mode (`Design.swift`). Icons use the app's one accent blue.
- Tools show only their window. No colored frames or per-tool colors.
- Every screen uses the same page and card colors since the
  [intro and look update](intro-and-look-39.md).

## Example pictures

Shown when the person's own pictures are off or not allowed, and on the Safari
Video tile: a recipe screenshot, a mountain lake, dunes, and an eight-second
koi pond that loops without a jump. All were rendered for Cod from the code in
`Tools/example-pictures`, so there is no outside artwork to credit or license.

## Pictures

- The owner's grid (December 23, 2026): the newest photo or video is largest on
  the left, the next two are stacked beside it, and See all opens the library.
  Each has its own Crop button; only the largest shows the word, to explain the
  icon. Cropping a video opens its page with the crop screen up.
- The latest screenshot has its own row below, so screenshots stay out of the
  grid.
- `HomePhotos` reads the latest screenshot and the three newest other items. It needs Full Photos Access: Limited could show an old screenshot as
  the latest.
- Settings → Float tab → Show my photos turns this off. Off, or without access,
  Cod's example pictures and clip stand in, and the buttons work the same.
- Previews never download from iCloud. A video plays its first four seconds
  from a composition with no sound track, so it can't interrupt music. It stops
  off screen, while something floats, in Low Power Mode and with Reduce Motion.
- Screenshots are left out of the photo slots by checking each asset. A
  `mediaSubtype` predicate also dropped ordinary PNG pictures.

## Limits

- Videos float one at a time. If a choice includes videos, Cod asks whether to
  make a set from the photos or open the first item.
- With several items allowed, the system library needs a tap on Add, even for
  one item. The pictures on the Float tab don't.
- Simulators report Picture in Picture as unsupported, so the bar while
  something floats needs checking on an iPhone.
