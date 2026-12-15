# Privacy

DeskPeriscope works locally. The app has no account, analytics service, remote control server or built-in upload feature.

## What the app can see

macOS grants broad screen recording access. DeskPeriscope asks ScreenCaptureKit for available windows and displays to locate the source.

- **Display** captures the selected secondary screen, including notifications and any other windows visible there. DeskPeriscope excludes its own application from that capture.
- **Phone** captures the iPhone Mirroring window. Private messages and authentication prompts may appear in the preview.
- Audio capture is disabled. The preview processes frames in memory and doesn't write recordings or screenshots to disk. Hiding the preview stops the stream. Virtual displays remain connected.

If you're sharing a physical screen, viewers may see a preview placed on it. Hide the preview before opening sensitive material.

## What the app can change

Accessibility lets DeskPeriscope inspect and move app windows and invoke iPhone Mirroring's zoom command. The window picker reads window titles locally. Returning a selected window can activate its app and exit and restore native full screen. Auto-placement can move the phone window even while the preview is hidden. Turn it off in the menu if you want to manage placement yourself.

With **Keep new windows off Peek** enabled, DeskPeriscope periodically checks window IDs and positions locally, even while the preview is hidden. It uses Accessibility to move eligible windows that open on a Peek display, or on another app’s software display if you enable that option. It keeps the placement history in memory.

Other programs in your login session can ask the running app to add or remove a virtual monitor and to move an app’s windows between displays. See [Use from scripts and agents](README.md#use-from-scripts-and-agents). The requests are local notifications. They return display names, sizes, positions and the apps recorded for a display. They don’t expose screen contents or window titles and can’t send input.

Phone control starts off. When enabled, DeskPeriscope sends pointer events to iPhone Mirroring and may briefly activate it. The app checks the target process, window and bounds before forwarding input. It doesn't forward keyboard input. **Display** previews are read-only.

The virtual monitors run inside your existing macOS session. An app on them keeps its normal permissions and may take focus. Evaluate any automation tools you run there separately.

## What stays on the Mac

The app stores preferences such as display identifiers, desktop positions, preview size and placement options in macOS user defaults. macOS manages permissions and optional launch at login separately. The optional `--capture-stats` flag logs dimensions, frame rates and Accessibility availability locally. Keep diagnostic output private until you've reviewed it.

Apple's iPhone Mirroring manages communication with your phone. Other apps running on a virtual display may use their own network connections. DeskPeriscope doesn't change their data practices.

For removal steps, see [Uninstall](README.md#uninstall).
