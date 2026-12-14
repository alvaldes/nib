<p align="center">
  <img src="Resources/AppIcon-preview.png" width="128" alt="Nib icon">
</p>

<h1 align="center">Nib</h1>

<p align="center">
  A native macOS driver for the <strong>LetSketch WP9620C</strong> drawing tablet.<br>
  Pressure, pen buttons, express keys and per-app profiles, without the vendor driver.
</p>

---

The LetSketch driver for macOS works, but it feels foreign: a non-native settings window, a
device it holds exclusively, and very little you can configure. Nib replaces it with a small
menu bar app that talks to the tablet directly and makes the pen behave like a first-class
macOS input device.

## Supported hardware

| | |
|---|---|
| Tablet | LetSketch **WP9620C** (reports itself as `LetSketch`) |
| USB ID | `6161:4D15` |
| Active area | 254 × 158.75 mm (50800 × 31750 units) |
| Pressure | 8192 levels |
| Controls | 2 pen buttons, 5 express keys |

Other tablets built on the same UC-Logic based firmware with the same USB ID (the WP9622C, for
example) will probably work, but only the WP9620C has been tested.

## Features

- **Native tablet events.** The pen posts real macOS tablet events (proximity, tablet-point
  subtype, pressure), so apps that support pressure (Krita, Photoshop, Affinity, Pixelmator…)
  just work. Double and triple clicks follow the system click interval.
- **Pressure curve.** Feel (soft ↔ firm), activation threshold and full-pressure point, with
  a live preview of where your pen is on the curve.
- **Click stability.** Tip jitter does not turn taps into drags: the pointer holds still when
  the tip lands until the pen moves or stays down a moment.
- **Active area and display.** Use any part of the tablet, keep proportions or stretch, and
  map it to the main display, a specific display (remembered by UUID), or all displays,
  even when they only touch at a corner.
- **Orientation.** Express keys left, top, right (left-handed) or bottom.
- **Pen or mouse mode.** Absolute positioning for drawing, or relative movement like a mouse
  (the cursor moves by the pen's travel and does not jump when you lift it), with adjustable
  speed.
- **Buttons and express keys.** Bind each one to a click, a keyboard shortcut (recorded by
  pressing it, Esc included), or **scroll**: hold the button and move the pen to scroll, with
  adjustable speed.
- **Per-app profiles.** Different bindings per app, switched automatically when the frontmost
  app changes. A key held while you switch apps is released exactly as it was pressed.
- **Feels like macOS.** Menu bar app, SwiftUI Settings window, launch at login, permission
  status with shortcuts to System Settings, hot-plug and display changes handled.

## Requirements

- macOS 14 or later
- Xcode or the Swift 6 toolchain, to build

## Install

```sh
git clone https://github.com/alvaldes/nib.git
cd nib
scripts/bundle.sh --install
```

This builds a release `Nib.app`, signs it with your first *Apple Development* identity (or
ad-hoc if you have none; set `NIB_SIGN_IDENTITY` to choose), copies it to `/Applications` and
launches it.

> **Quit the LetSketch driver first.** It holds the tablet exclusively, and Nib cannot open it
> while it runs.

### Permissions

On first launch macOS asks for:

- **Accessibility**, to move the pointer and press shortcuts. Required.
- **Input Monitoring**, which macOS may ask for. The tablet's vendor interface does not
  strictly need it; Settings shows the tablet as readable once it is connected.

After granting a permission, quit Nib and open it again. With a stable signing identity the
grants survive rebuilds; with ad-hoc signing you need to grant them again after each build.

## Usage

Click the pencil in the menu bar for the status, the current profile, an **Enabled** switch to
pause the tablet, and **Settings…** (`⌘,`):

| Tab | What it configures |
|---|---|
| General | Tablet status, launch at login, permissions |
| Area | Pen or mouse mode, display, active area (drag to move, drag corners to resize), proportions, orientation |
| Pen | Pressure curve |
| Buttons | Profiles, pen buttons, express keys, scroll speed |

Default bindings: pen buttons → right and middle click; express keys → `⌘Z`, `⇧⌘Z`, `[`, `]`
and `Space` (hold to pan in most drawing apps).

Settings are plain JSON in `~/Library/Application Support/Nib/` (`bindings.json`,
`profiles.json`, `pressure.json`, `area.json`). A missing or unreadable file falls back to the
defaults.

### Command-line driver

For debugging, `nib-driver` runs the same driver without the app:

```sh
swift run nib-driver
```

`nib-probe` dumps raw HID reports from every tablet interface, which is how the protocol below
was worked out:

```sh
swift run nib-probe            # activate full mode and dump reports
swift run nib-probe --no-activate
swift run nib-probe --click full   # post one click where the pointer is (plain|pressure|subtype|full)
```

Run both from your own terminal: processes started by some tools and sandboxes can open HID
devices but never receive their reports.

## How it works

Out of the box the tablet behaves as a basic digitizer: the pen moves the cursor, but pen
buttons are not reported and express keys arrive as keyboard events. Reading USB string
descriptors **250** and **200** switches the firmware to *full mode* (the same initialization
[OpenTabletDriver](https://github.com/OpenTabletDriver/OpenTabletDriver) uses), and from then
on everything arrives as 12-byte vendor reports on usage page `0xFF00`:

```
08 <flags> <x u16le> <y u16le> <pressure u16le> 00 00 00 00
```

| `flags` | Meaning |
|---|---|
| `0x80` bit set | pen in range; bit 0 tip, bit 1 pen button 1, bit 2 pen button 2 |
| `0x00` | pen out of range |
| `0xE0` | express key; byte 4 is the key index 1–5, `0` on release |

There is no tilt: bytes 8–11 are always zero. Full mode persists until the tablet loses power,
and the system cursor stops following the pen, so Nib synthesizes every event itself.

```
Sources/
├── NibCore/     Pure logic: report parser, area mapping, pressure curve, bindings, profiles
├── NibDevice/   IOKit/IOUSBHost device access, CGEvent emitter, driver controller
├── NibApp/      SwiftUI menu bar app and Settings
├── nib-driver/  Command-line driver
└── nib-probe/   Raw HID report dumper
```

## Development

```sh
swift test                      # NibCore test suite
swift build --product Nib       # app executable
scripts/bundle.sh               # .build/Nib.app
swift scripts/make-icon.swift   # regenerate Resources/AppIcon.icns
```

The parser tests use bytes captured from a real WP9620C.

## Uninstall

1. Quit Nib and turn off **Launch at login** in Settings → General.
2. Delete `/Applications/Nib.app` and `~/Library/Application Support/Nib`.
3. Unplug and reconnect the tablet to return it to its default mode.

## Acknowledgments

The initialization sequence and the WP9620C specifications come from the
[OpenTabletDriver](https://github.com/OpenTabletDriver/OpenTabletDriver) tablet
configurations.

## License

[MIT](LICENSE)
