# SlideFit — resize photos and fill an Image Slide Show, inside OBS

© 2026 studio dandance · All rights reserved · Free to use — do not modify, redistribute or sell ([SlideFit License](LICENSE)) · This is not open-source software.

[한국어](README.ko.md)

Putting photos into an OBS **Image Slide Show** usually means resizing them in another program first, so phone photos, product shots and camera photos all line up. SlideFit does that step inside OBS:

1. Choose a slideshow that already has photos (or a photo folder) and a size (1920 × 1080, vertical 1080 × 1920, your canvas, or any size).
2. Choose **Fill the frame** (crop the edges) or **Show the whole photo** (add borders).
3. Press **Convert and fill slideshow**. The photos are converted in the background and swapped into the slideshow, in the same order, when it's done.

- Runs outside OBS at low priority, so streaming and recording keep running (no dropped frames in our tests with 36 photos, including 21 at 6000 × 4000).
- Your original photos are never changed. Results go to a new folder; photos already converted with the same settings are skipped.
- Phone photos are turned the right way up, and colors are converted to sRGB.
- macOS and Windows, OBS 30 or later. Nothing else to install.
- English and Korean, a hotkey, and automatic updates (only between OBS starts, never while streaming or recording).

## Download

Get `slidefit-v<version>.zip` from [Releases](https://github.com/studiodandance/slidefit/releases/latest), then follow the [install guide](docs/install.md).

## License

Free to use for personal and commercial work, including commercial broadcasts. Modifying, redistributing or selling SlideFit is not allowed. See [LICENSE](LICENSE). Photos you make with SlideFit are yours.

Bug reports and suggestions: [issues](https://github.com/studiodandance/slidefit/issues).

---

SlideFit © 2026 studio dandance (studiodandance@gmail.com). All rights reserved.
