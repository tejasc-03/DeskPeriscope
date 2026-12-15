![DeskPeriscope](docs/media/banner.png)

# DeskPeriscope

Keep a browser, an agent's work, or your mirrored iPhone in view without giving up your main screen. DeskPeriscope creates up to three virtual monitors on your Mac and shows one source at a time in a resizable window.

**macOS 15+** · **Swift and AppKit** · **[MIT license](LICENSE)** · **[Privacy](PRIVACY.md)**

**[Download for Mac](https://github.com/tejasc-03/DeskPeriscope/releases/latest)** · [Website](https://tejasc-03.github.io/DeskPeriscope/) · [Build from source](#build-from-source) · [Setup help](docs/troubleshooting.md) · [Contribute](CONTRIBUTING.md)

**[Watch the 12-second recording](docs/media/demo.mp4)** of DeskPeriscope previewing sample data on Peek Desktop 2.

![Switching between a desktop dashboard and a phone weather screen](docs/media/demo.gif)

*The animation above uses illustrative content and sample frame rates.* [Desktop still](docs/media/desktop.png) · [Phone still](docs/media/phone.png)

## Install without Xcode

Download the file ending in `-universal.dmg` from the [latest release](https://github.com/tejasc-03/DeskPeriscope/releases/latest) for Apple Silicon or Intel. Quit any running copy, open the disk image, drag DeskPeriscope into Applications, eject the disk and launch the app from Applications.

The app is ad hoc signed and Apple hasn’t notarized it. If macOS can’t verify the developer, proceed only if you trust the download. Follow [Apple’s Open Anyway instructions](https://support.apple.com/en-us/102445) in System Settings → Privacy & Security. Stop if macOS reports malware or damage. Updates may require fresh permission grants.

## Permissions

On first launch, use **Review…** in the setup window. To return later, right-click the menu bar icon and choose **Setup & permissions…**.

Under **System Settings → Privacy & Security**, enable the permissions you need. If DeskPeriscope is missing, click **+** below the relevant list and select **Applications → DeskPeriscope**. Choose **Quit & Reopen** if prompted, then check that setup says **Allowed**. [Missing app or switch already on?](docs/troubleshooting.md#deskperiscope-is-missing-from-the-list)

| Permission | What it enables |
| --- | --- |
| Screen & System Audio Recording | Live previews. DeskPeriscope captures video with audio disabled. |
| Accessibility, also called Device Control and Data Access | Moving and retrieving windows, zooming iPhone Mirroring and relaying phone gestures. Optional for viewing. |

DeskPeriscope processes frames locally. It doesn't save or upload your screen. [How capture, input and preferences work](PRIVACY.md)

## Create your first desktop

1. Choose **New virtual desktop** in setup. You can also find it by right-clicking the picture-in-picture icon in the menu bar or clicking **…** in the preview.
2. Check the desktop arrangement in **System Settings → Displays** and drag a regular window past the edge of your main screen onto the new desktop. With Accessibility enabled, you can also choose **Move app window here** and select an app to move its first available window.
3. Pin the preview to float across Spaces, or use **⌥⌘P** to hide it while the app continues running. Hiding stops capture and keeps the desktop connected.
4. Right-click the menu bar icon and choose **Bring specific window back**. Pick the window under its display name. DeskPeriscope brings it to the main display and restores native full screen when supported. Returning iPhone Mirroring itself turns off automatic phone placement.

To retrieve several windows, select their desktop and choose **Bring other windows back**. **Bring all windows back** also moves iPhone Mirroring and disables automatic phone placement.

**Keep new windows off Peek** is optional and requires Accessibility. When an ordinary app window opens on a Peek display, DeskPeriscope tries to move it to the main display without activating it. You can still use **Move app window here** or drag an existing window over. iPhone Mirroring follows its own auto-placement setting. The check also runs when enabled and when display arrangements change. If an app is still starting and cannot answer yet, DeskPeriscope keeps trying for about 30 seconds. Full-screen windows, system dialogs and apps that block Accessibility may stay where they opened.

**Also guard other apps’ virtual displays** extends that rule to software displays DeskPeriscope didn’t create. Leave it off if you look at one of those displays: a DisplayLink dock or a similar product can present a real monitor as a software display, and new windows would leave it.

Each virtual desktop provides a 1280 × 720 workspace at 2× scale unless a script requests another size. You can also preview an existing secondary monitor. Display previews are read-only.

> [!IMPORTANT]
> Virtual desktops share your macOS login, files, cursor and keyboard focus. If an agent works in a browser on a virtual display, it can still affect your other windows. DeskPeriscope provides screen space only. It doesn't run or isolate agents.

DeskPeriscope remembers positions and tries to restore them on launch. Quitting disconnects its virtual monitors. To stop one from returning, choose **Disconnect Peek Desktop** for that monitor before quitting.

## Use from scripts and agents

A script or coding agent can ask the running app for a desktop instead of creating its own. The app’s executable takes the request, prints JSON and exits. It starts DeskPeriscope if needed and never shows the preview or takes focus.

```sh
tool=/Applications/DeskPeriscope.app/Contents/MacOS/DeskPeriscope
"$tool" display add --width 1800 --height 1200 --minutes 180   # slot, display id, position
"$tool" window move --app "TextEdit" --display 2                # or a bundle identifier
"$tool" display list
"$tool" display remove 2
```

- `display add` creates the next free Peek desktop, from 640 × 400 to 2560 × 1600 points. It skips the desktop set as the iPhone home. It disappears when DeskPeriscope quits or after `--minutes`. Add `--keep` to restore it on every launch, like a desktop created from the menu. Up to three desktops exist at once.
- `window move` uses DeskPeriscope’s Accessibility access, so the calling tool doesn’t need its own. It shrinks a window that is too large for the display and records that the app belongs there, so **Keep new windows off Peek** leaves that app’s later windows on it. `--app` on `display add` records the same thing before the app opens a window, or before it is running. Moving the app to `main` clears the record.
- `--display` takes a slot, `main`, or `id:` followed by a display id from `display list`, which also covers displays DeskPeriscope didn’t create.
- A failed request prints `{"error": …}` and exits with a nonzero status. Run `"$tool" display help` for the full syntax.

Any program in your login session can send these requests. They can add or remove Peek desktops and move windows between displays. They can’t read the screen or send input.

## Use iPhone Mirroring

Choose **Open preview** in setup, or select **Phone** in the panel. If prompted, choose **Open iPhone Mirroring** and connect your phone in Apple's app. Apple handles pairing, authentication and the device connection.

- **Keep the phone on its own desktop.** Select the desired display, choose **Use as iPhone home**, then enable **Auto-place iPhone**. You can now preview a different display without moving the phone. For a single move, choose **Move iPhone Mirroring here**.
- **Fit window to phone** resizes the preview when orientation changes. With Accessibility enabled, DeskPeriscope may also enlarge the underlying Mirroring window using **View → Zoom In**. It leaves that window enlarged.
- **Control iPhone** is opt-in. A mint border indicates that clicks, drags and scrolling inside the image go to the mirrored phone. Mirroring briefly takes focus, so finish the gesture before typing. DeskPeriscope tries to restore focus afterward. Keyboard forwarding and multitouch aren't supported.
- Hide the preview or switch to **Display** to turn off control. **Click through preview** is a different option that lets clicks reach the Mac window beneath the panel.

## Keyboard shortcuts

| Keys | Action |
| --- | --- |
| ⌥⌘P | Show or hide the preview |
| ⌃⌥⌘0 | Show iPhone Mirroring |
| ⌃⌥⌘1, ⌃⌥⌘2, ⌃⌥⌘3 | Show the corresponding connected Peek desktop |
| Esc | Exit full screen |

In full screen, move the pointer to the top edge to reveal the toolbar. Right-click the menu bar icon for controls if click-through is enabled or another app uses a shortcut.

## Troubleshooting

- [DeskPeriscope is missing from the permission list](docs/troubleshooting.md#deskperiscope-is-missing-from-the-list)
- [The switch is on but access still fails](docs/troubleshooting.md#the-switch-is-on-but-access-still-fails)
- [Updating an existing installation](docs/troubleshooting.md#after-an-update)
- [Blank previews, phone quality, window movement and frame rate](docs/troubleshooting.md#preview-issues)

The preview requests up to 60 fps and caps capture width at 3840 pixels. Actual delivery depends on the source and system load. Virtual display creation and some pointer operations use private macOS interfaces that can change with OS updates.

## Uninstall

1. Turn off **Launch at login** if enabled. Bring any windows you need back to your main display.
2. Choose **Quit DeskPeriscope** in the menu bar and move the app to the Trash.
3. Remove DeskPeriscope from the two permission lists above. To erase its saved layout and preferences too, run `defaults delete io.github.tejasc-03.DeskPeriscope` with the app closed.

## Build from source

Use Xcode 16 or later with the macOS 15 SDK or newer. In Terminal, run

```sh
git clone https://github.com/tejasc-03/DeskPeriscope.git
cd DeskPeriscope
./build.sh
open build/DeskPeriscope.app
```

The default build uses an ad hoc signature. You can also drag the built app to Applications before opening it. Quit any previous copy before replacing it. macOS may ask for permissions again after a rebuild or move.

## How it works

```mermaid
flowchart LR
    A[Menu and shortcuts] --> B[AppKit controller]
    B --> C[Virtual display bridge]
    C --> D[Peek desktop]
    D --> E[ScreenCaptureKit]
    F[Secondary monitor] --> E
    G[iPhone Mirroring window] --> E
    E --> H[Preview panel]
    H -. Optional phone gestures .-> G
```

[Bridge.m](Bridge.m) creates the monitors. [Layout.swift](Layout.swift) stores their positions. [Video.swift](Video.swift) streams the selected source to [Panel.swift](Panel.swift). [Pointer.swift](Pointer.swift) translates gestures inside the phone image to window coordinates.

## Roadmap

- Test display restoration across more Macs, docks and sleep cycles.
- Improve automatic phone zoom across macOS languages.
- Explore customizable shortcuts and a notarized download.

Have a reproducible issue or a setup to test? See [Contributing](CONTRIBUTING.md). For sensitive reports, follow [Security](SECURITY.md).
