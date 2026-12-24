# Float tab: tap, then float or crop

December 22, 2026: the owner approved the redesign from a clickable mockup.
December 23, 2026: after using it on a phone, the owner replaced one-tap
floating and the small buttons on every picture and tool with one rule.

## The rule

Tap anything and it slides up from the bottom with a preview and a big Float
button. Swipe down or tap Close to leave. Pictures and videos have Crop next to
Float. Nothing on the Float tab has a second, smaller button.

- A tool opens with its last setup (`ToolSetup`), which its tile also shows. A
  tool that is already floating opens its controls instead.
- The screen closes by itself once a picture or tool is floating. A video's
  stays, because its player lives there.
- Chips under Recents still float right away, and so do shared and pasted images
  when One tap float is on in Settings.
- Every screen goes through `CaptureCoordinator.route`, so only one is open.

## Header and guide

The name sits in the bar at the top left, with a question mark at the right.
The question mark replays the five-page guide from the first launch. The guide
now teaches what the Float tab used to explain in paragraphs. Shortcuts → Set up
fast floating keeps every Shortcut and Back Tap option.

## Image sets

A set starts as **Whole picture**: the window takes the proportions most of its
photos share, so they show uncropped. Swiping the preview to another shape
crops them to fill it. The preview is the only shape picker, on every tool.
PDF pages, and sets made by earlier versions, are never cropped.

## Where things went

| Before | Now |
|---|---|
| Float and Crop buttons in rows | Tap the picture, then Float or Crop |
| Image Set | See all, then choose two or more photos |
| Crop Photo | See all, choose the photo, then Crop |
| Settings button on each tool | Tap the tool |
| Window shape list | Swipe the preview |
| Now floating, Timer alarms, Visual timers | The bar above every tab, then one tap |
| Floating guide & setup (last row) | The question mark, top right, and Shortcuts → Set up fast floating |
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

- The owner's row (December 23, 2026): the latest screenshot, the newest photo
  or video, and beside them the second newest above See all (`PictureRow`).
  Screenshots stay out of the two photo places.
- See all is a 3 by 3 grid of what comes next in the library, with its name over
  it: 2 by 2 with fewer than nine, a plain icon below four. Without photo access
  it uses pieces of Cod's own examples.
- Recents on the Float tab are one line each and fade at an edge only while more
  is scrolled past it. The Recents tab stacks the same preview cards as the
  tools, with the name, details, age and star beside each.
- Safari Video explains itself on its own page, not under the tools.
- `HomePhotos` reads the latest screenshot, the two newest other items and
  up to 12 more as tiny pictures. It needs Full Photos Access: Limited could show an old screenshot as
  the latest.
- Settings → Floating → Show my photos turns this off. Off, or without access,
  Cod's example pictures and clip stand in, and the buttons work the same.
- Previews never download from iCloud. A video plays its first four seconds
  from a composition with no sound track, so it can't interrupt music. It stops
  off screen, while something floats, in Low Power Mode and with Reduce Motion.
- Screenshots are left out of the photo slots by checking each asset. A
  `mediaSubtype` predicate also dropped ordinary PNG pictures.

## Limits

- Videos float one at a time. If a choice includes videos, Cod asks whether to
  make a set from the photos or open the first item, in an alert: a menu with
  an arrow pointed at the wrong picture.
- With several items allowed, the system library needs a tap on Add, even for
  one item. The pictures on the Float tab don't.
- Simulators report Picture in Picture as unsupported, so the bar while
  something floats needs checking on an iPhone.
