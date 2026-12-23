# SlideFit — Install guide (resize photos and fill an Image Slide Show, inside OBS)

© 2026 studio dandance · All rights reserved · Free to use — do not modify, redistribute or sell ([license](https://github.com/studiodandance/slidefit/blob/main/LICENSE)) · https://github.com/studiodandance/slidefit

[한국어](https://github.com/studiodandance/slidefit/blob/main/docs/install.ko.md)

Works with OBS 30 or later on macOS and Windows. Automatically tested on macOS OBS 33.0.1 and Windows OBS 32.2.2 and 33.0.1 (swapping slideshow photos, new in 1.1.0, is automatically tested on macOS and was checked by hand on Windows OBS 33.0.3). Nothing else to install: SlideFit uses the image tools built into macOS and Windows.

## Install

1. Unzip the download. You get a `slidefit` folder. Move it somewhere it will stay.
   - macOS: avoid iCloud folders (`~/Library/Mobile Documents/…`, and Desktop/Documents if they sync to iCloud). OBS sometimes cannot open scripts there.
   - Windows: folders with non-English names are fine.
2. In OBS, open **Tools → Scripts**, press **+** and choose `slidefit.lua` at the top of the folder.
   - Do not choose files inside `core`. The top-level file picks the version and loads `core` for you.
3. The settings panel appears on the right. The script uses the OBS UI language (Korean if OBS is in Korean, English otherwise).

## How to use

1. **Photos to convert**: choose one of two ways.
   - **Photos already in the slideshow (swap in place)** (default): add photos to your Image Slide Show as usual, then choose that slideshow here. **All image slideshows** converts every one at once. The order stays the same, and photos that can't be read stay as they were.
     - If you change the size later and run it again, photos are made from the originals, not from the converted copies. So don't delete or move your originals.
     - Added more photos? Just run it again. Photos already converted are skipped.
     - A folder added to the slideshow is replaced by the photos inside it. Photos you put in that folder later must be added to the slideshow yourself.
     - If the slideshow looks a different size on the canvas afterwards, select it and use **Transform → Fit to Screen** once.
   - **Photos in a folder**: choose the photo folder and the slideshow to fill. You can turn on **Include subfolders**, and **replace** the list or **add** to its end. Choose *(only convert, don't fill a slideshow)* to just make the files.
2. **Size**: pick 1920 × 1080, 1680 × 1050, 1280 × 720, 1080 × 1920 (vertical), 3840 × 2160, your OBS canvas size, or **Custom size**.
   - **Fill the frame (crop the edges)**: no borders; the parts that don't fit are cut evenly from both sides.
   - **Show the whole photo (add borders)**: nothing is cut; borders are black, or transparent if you save as PNG.
   - **Enlarge small photos to this size** (on by default): turn it off to keep small photos at their own size. They keep the same shape as the chosen size, so the slideshow still lines up.
3. **Save**: PNG or JPG (with quality). By default a new folder is made next to your original photos, named after the size (for example `SlideFit_1920x1080`, plus `_fit` when adding borders). You can choose **Another folder** and add text before each file name. Your original photos are never changed.
4. Press **Convert and fill slideshow**. Converting runs outside OBS at low priority, so streaming and recording keep running. When it is done, the slideshow is filled by itself.
   - OBS does not redraw the script window on its own. Press **Show progress** to see how far it is.
   - **Cancel** stops converting. Photos already converted are kept.
   - Run it again with the same settings and photos that are already converted are skipped, so only new photos are made.

- Photos from a folder are taken in name order, with numbers in natural order (`2.jpg` before `10.jpg`).
- Phone photos are turned the right way up (EXIF orientation). Photos with a color profile (for example iPhone Display P3) are converted to sRGB so colors look the same in OBS.
- Reads JPG, PNG, BMP, GIF (first frame), TIFF, and on most systems WEBP and HEIC. Files that can't be read are listed in the status and in **Tools → Scripts → Script Log**; the rest still convert.
- Hotkey (**Settings → Hotkeys**): `SlideFit: Convert and fill slideshow` runs with the current settings without opening the script window.
- If you add a new slideshow source, touch any setting in the window (or press **Show progress**) to see it in the list.

## Turning updates off or rolling back

- With automatic updates on, the script checks for a new version one minute after OBS starts (then every 6 hours) and downloads it. The new version is used the next time OBS starts. Nothing is downloaded while streaming or recording. If the new version fails, the following start goes back to the previous one.
- Turn off **Automatic updates** in the script's **Updates** group.
- **Roll back (on next start)** returns to the previous version (or the bundled one) the next time OBS starts.
- Emergency switch: create an empty file named `disable` in the install folder's `update` folder. OBS will always start the bundled `core` version.

## Uninstall

In **Tools → Scripts**, select `slidefit.lua`, press **−**, then delete the `slidefit` folder. Photos you converted stay where they were saved.

## Reporting a problem

Open an [issue](https://github.com/studiodandance/slidefit/issues) with your OBS version, operating system, and the `[SlideFit]` / `[sf-upd]` lines from **Tools → Scripts → Script Log**.

---

SlideFit © 2026 studio dandance (studiodandance@gmail.com). All rights reserved. Free to use under the SlideFit License; modifying, redistributing or selling it is not allowed.
