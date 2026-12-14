![DeskPeriscope](docs/media/banner.png)

# DeskPeriscope

Keep a browser, an agent's work, or your mirrored iPhone in view without giving up your main screen. DeskPeriscope creates up to three virtual monitors on your Mac and shows one source at a time in a resizable window.

**macOS 15+** · **Swift and AppKit** · **[MIT license](LICENSE)** · **[Privacy](PRIVACY.md)**

**[Download for Mac](https://github.com/tejasc-03/DeskPeriscope/releases/latest)** · [Build from source](#build-from-source) · [First desktop](#create-your-first-desktop) · [Phone mode](#use-iphone-mirroring) · [Contribute](CONTRIBUTING.md)

![Switching between a desktop dashboard and a phone weather screen](docs/media/demo.gif)

*The demo uses the native panel with illustrative desktop and phone content and sample frame rates.* [Desktop still](docs/media/desktop.png) · [Phone still](docs/media/phone.png)

## Install without Xcode

Download the **universal.dmg** from the [latest release](https://github.com/tejasc-03/DeskPeriscope/releases/latest) for Apple Silicon or Intel. Quit any running copy, open the disk image, drag DeskPeriscope into Applications, eject the disk and launch the app from Applications.

The app is ad hoc signed and Apple hasn’t notarized it. If macOS can’t verify the developer, proceed only if you trust the download. Follow [Apple’s Open Anyway instructions](https://support.apple.com/en-us/102445) in System Settings → Privacy & Security. Stop if macOS reports malware or damage. Updates may require fresh permission grants.

## Build from source

Use Xcode 16 or later with the macOS 15 SDK or newer. In Terminal, run

```sh
git clone https://github.com/tejasc-03/DeskPeriscope.git
cd DeskPeriscope
./build.sh
open build/DeskPeriscope.app
```

The default build uses an ad hoc signature. You can also drag the built app to Applications before opening it. Quit any previous copy before replacing it. macOS may ask for permissions again after a rebuild or move.

### Permissions

On first launch, use **Review…** in the setup window. To return later, right-click the menu bar icon and choose **Setup & permissions…**.

In **System Settings → Privacy & Security**, enable the permissions you need for the copy you run. If macOS asks to quit and reopen, do so.

| Permission | What it enables |
| --- | --- |
| Screen & System Audio Recording | Live previews. DeskPeriscope captures video with audio disabled. |
| Accessibility, also called Device Control and Data Access | Moving and retrieving windows, zooming iPhone Mirroring and relaying phone gestures. Optional for viewing. |

DeskPeriscope processes frames locally. It doesn't save or upload your screen. [How capture, input and preferences work](PRIVACY.md)

## Create your first desktop

1. Choose **New virtual desktop** in setup. You can also find it by right-clicking the picture-in-picture icon in the menu bar or clicking **…** in the preview.
2. Open a regular window in an app you want to watch. In DeskPeriscope, choose **Move app window here** and select the app. This moves its first available window.
3. Pin the preview to float across Spaces, or use **⌥⌘P** to hide it while the app continues running. Hiding stops capture and keeps the desktop connected.
4. To retrieve the window, select its desktop and choose **Bring other windows back**. **Bring all windows back** also moves iPhone Mirroring and disables automatic phone placement.

Each virtual desktop provides a 1280 × 720 workspace at 2× scale. You can also preview an existing secondary monitor. Display previews are read-only.

> [!IMPORTANT]
> Virtual desktops share your macOS login, files, cursor and keyboard focus. If an agent works in a browser on a virtual display, it can still affect your other windows. DeskPeriscope provides screen space only. It doesn't run or isolate agents.

Arrange the monitors in **System Settings → Displays**. DeskPeriscope remembers positions and tries to restore them on launch. Quitting disconnects its virtual monitors. To stop one from returning, choose **Disconnect Peek Desktop** for that monitor before quitting.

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

| Symptom | What to try |
| --- | --- |
| A preview is blank | Check screen recording access for the running copy. If an older build is still listed, remove that entry and add the current app. Reopen it. |
| The phone disappears | Reconnect in Apple's app. DeskPeriscope retries automatically while visible, up to 20 seconds apart. Choose **Retry preview** to try immediately. |
| A window won't move | Check Accessibility, exit full screen and unminimize the window. Some apps restrict window movement. |
| The phone image looks soft | Enlarge the source window. Automatic zoom looks for the English **Zoom In** menu item and may be unavailable in other languages. |
| The frame counter says Idle | A still source can stop delivering frames. Move something on that display. The counter measures frames accepted by the renderer, independently of monitor refresh rate. |

The preview requests up to 60 fps and caps capture width at 3840 pixels. Actual delivery depends on the source and system load. Virtual display creation and some pointer operations use private macOS interfaces that can change with OS updates.

## Uninstall

1. Turn off **Launch at login** if enabled. Bring any windows you need back to your main display.
2. Choose **Quit DeskPeriscope** in the menu bar and move the app to the Trash.
3. Remove DeskPeriscope from the two permission lists above. To erase its saved layout and preferences too, run `defaults delete io.github.tejasc-03.DeskPeriscope` with the app closed.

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
