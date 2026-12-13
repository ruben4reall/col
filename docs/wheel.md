# The file wheel

Start dragging a file, tap a key, and a wheel of petals opens under the pointer. Drop the file on a petal: it is
converted, edited or sent on, and what is made lands beside the original. It is off until you turn it on in Settings,
File wheel.

## The three wheels

| Key | Wheel | What it holds |
|---|---|---|
| ⇧ | Convert | The formats that make sense for the files you hold |
| ⌘ | Tools | Compress, crop, resize, adjust, annotate, redact, add a background, edit a PDF, organize its pages, protect it, trim, split, merge, mute, change the speed, take a frame… |
| ⌃ | Actions | AirDrop, copy, copy the path, move, Terminal, zip, the shelf, Float |

Tap the key once the files are moving; you can let go of it straight away. The key of another wheel switches to it. The
same key again, or Esc, puts the wheel away, and the drag goes on as if nothing had happened. The keys are yours to
change.

## What it converts

- **Pictures**: JPG, PNG, WebP, HEIC, AVIF, TIFF, GIF, BMP, SVG (to the others), raw photos (from), PDF, PowerPoint.
- **Documents**: PDF, Word, OpenDocument, RTF, Markdown, HTML, plain text, EPUB, Pages (from).
- **Spreadsheets**: Excel, OpenDocument, CSV, TSV, the tables of a PDF.
- **Presentations**: PowerPoint to PDF, pictures or text.
- **Sound and video**: MP4, MOV, WebM, MKV, AVI, WMV, GIF, MP3, M4A, WAV, FLAC, OGG, Opus, AIFF, WMA, subtitles.
- **Archives**: ZIP, TAR and GZIP; it opens those and a few others.

Rarer formats and tools are off at first, so the wheel stays short. Settings, File wheel lists every petal with its
switch, and Back to Col's Choice puts them back.

## Rules it keeps

- **The original never changes.** A result takes a new name beside it ("photo cropped.png"), and a number if that name
  is taken. Only Move moves the file, where you choose.
- **On your Mac.** Nothing is uploaded. Web pages, pictures and books are drawn offline, without their scripts.
- **No permission.** Col sees a drag the way any app can: it hears the mouse button, then reads the drag's pasteboard
  only while the button is held. Nothing runs at rest.
- **You can stop it.** The island shows the work under way, with a button to stop it. Quitting stops it too, and takes
  back the half-made file.

## Sound and video

They need [FFmpeg](https://ffmpeg.org). Col uses the one you installed (`~/.local/bin`, Homebrew, `/usr/local/bin`).
Without one, the first petal that needs it fetches Col's own build, 11.5 MB, from this repository's releases, once its
size and its SHA-256 match what the app expects. It is FFmpeg 9.0.2 under the LGPL, for Apple silicon; its sources and
its configure lines are on the same release, and `scripts/build-media-tools.sh` makes it again. Settings, File wheel
removes it.

## What it does not do

- Download videos from YouTube, Instagram and the like.
- Work on files that do not exist yet: pictures dragged out of Photos, or attachments out of Mail, are promises of a
  file. Drop them in the Finder first.
- Open password-protected archives.

## In the code

`Packages/WheelKit` has two targets. `WheelUI` is the wheel: `WheelGesture` (a pure state machine, tested), `DragWatch`
(what it hears from the Mac), `WheelLayout`, `WheelView`, `WheelPanel`. `WheelEngine` is the work behind the petals;
most of it comes from [YummyOrange](https://github.com/furqan4545/yummyorange) (MIT), with Col's own `Host/` folder
between the two: the jobs, the petals and their names, the texts, and the sound and video tools. `ColShell` joins it
to the island (`Tools/FileWheel.swift`), to the result's card and to Settings.

```sh
swift test --package-path Packages/WheelKit
```
