# Photo Frame

A full-screen, randomly shuffled photo album for macOS 14 or later. It shows photos from a
folder you choose, including every sub-folder, and turns itself on and off at set times.

It is a native AppKit app in `swift/`, built for the Mac App Store.

> The Python version, for older Macs (macOS 10.13), is retired. It is in the
> [v1.0 release](https://github.com/jameshawkinsjr/photo-frame/releases/tag/v1.0), and the last
> commit that has it is [c013f71](https://github.com/jameshawkinsjr/photo-frame/commit/c013f71725575cb1b06f27d006f2070bc2e5f72e).

## What it does

- Shows photos from a folder you choose, **including every sub-folder**, at full screen.
- Picks them at random (every photo equally likely), or deals through the whole library
  like a deck of cards.
- Avoids repeats: a photo is not shown again within the last N photos (200 by default).
- Prints each photo's **date in the bottom-right corner**, from the photo's EXIF data where
  it has any, and from the file's date where it doesn't.
- Keeps the folder list cached and rescans it every 12 hours while the show runs, and on
  **Rescan Now**.
- Turns itself **on and off at set times**.

## Build and test

Run these from the repository root. Pull requests run the tests on GitHub's macOS runner
(`.github/workflows/ci.yml`).

```sh
swift/scripts/test.sh           # the logic tests (no windows, no Photos library)
swift/scripts/build-app.sh      # writes swift/build/Photo Frame.app, signed ad hoc
```

`build-app.sh` signs the app with the sandbox entitlements and the hardened runtime, ad hoc.

The Mac App Store build is `swift/scripts/store.sh`, run from `swift/`. It needs the Apple
Distribution and installer certificates and a provisioning profile, none of which are in the
repository, and it refuses to run without them. The steps, the store text and the upload are in
[docs/mac-app-store.md](docs/mac-app-store.md).

To try it without touching your photos, make a folder of sample pictures and choose it in
Settings:

```sh
swift scripts/make-samples.swift ~/Desktop/PhotoFrameSamples 60
```

## First run

Open Photo Frame. The Settings window appears on its own the first time. Click
**Choose Folder…** and pick the folder that holds your photos. The first scan of a large
library runs in the background, and photos start appearing as soon as the first ones are
found. The list is cached, so later starts are immediate.

## Keys in the slideshow

| Key | Does |
| --- | --- |
| `Esc` or `,` | Open Settings |
| `Space` | Pause or carry on |
| `←` `→` (or `P` `N`) | Back or forward by hand |
| `D` | Show or hide the date |
| `H` or `?` | Show the reminder of these keys |
| `Cmd-Q` | Quit |

The pointer hides itself while the show runs and comes back when you move the mouse.

## Settings

**Photos**: the folder, and how many photos were found in it. JPEG, PNG, HEIC, TIFF, GIF and
common raw formats are included. Hidden folders are skipped. If you point it at a Photos
library, it reads the originals rather than the thumbnails.

**Playback**: seconds per photo, and the length of the cross-fade between photos (0 for a
hard cut).

**Order**: *True random* or *Shuffle*. Shuffle shows every photo once, then reshuffles.

**Date caption**: whether to show the date, in which style, and how large.

**Daily schedule**: see below.

**Startup**: *Open Photo Frame when this Mac starts up* adds it to your login items.

## The daily schedule

Tick **Run only between the times below** and set, for example, on at `08:00` and off at
`22:00`. Times use the 24-hour clock. An overnight span (on at `20:00`, off at `06:00`) works.

While the show is on, the app holds the display awake. At the off time the window goes black
and the display sleeps on the Energy timer in System Settings, so set that timer yourself.

A sleeping Mac cannot start its own slideshow. To have the Mac sleep at night and wake for the
show, book it once in Terminal: a wake two minutes before your start time, and a sleep a few
minutes after your end time:

```sh
sudo pmset repeat wakeorpoweron MTWRFSU 06:58:00 sleep MTWRFSU 22:05:00
```

`pmset -g sched` shows what is booked, and `sudo pmset repeat cancel` clears it. macOS keeps
one such pair, so this replaces any you had.

## Where things are kept

The app is sandboxed, so its files live in its own container, in
`~/Library/Containers/io.devonshirelabs.photo-frame/Data/Library/Application Support/PhotoFrame/`:

- `config.json`: your settings, plain text and safe to edit by hand
- `index.json`: the cached list of photo files
- `photoframe.log`: a short log of starts, stops, scans and skipped files

Deleting any of them is harmless. They are rebuilt.

## What the sandbox limits

The app can only read the folder you choose, which it keeps as a security-scoped bookmark. It
cannot put the Mac to sleep, change the screen saver, or set a wake schedule. Those are the
`pmset` step above, and turning the screen saver off yourself in System Settings (Lock Screen,
"Start Screen Saver when inactive", Never) if it ever covers the photos.

## Minimum macOS

macOS 14.0 (`swift/Package.swift` and `swift/Resources/Info.plist`).

## License

MIT. See [LICENSE](LICENSE).
