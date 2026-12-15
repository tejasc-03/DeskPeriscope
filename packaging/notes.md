Scripts and coding agents can now ask DeskPeriscope for a desktop instead of creating their own. `DeskPeriscope display add --width 1800 --height 1200` creates a Peek desktop at the requested size without showing the preview or taking focus, and `window move` places an app on it using DeskPeriscope’s Accessibility access. See [Use from scripts and agents](https://github.com/tejasc-03/DeskPeriscope#use-from-scripts-and-agents).

**Keep new windows off Peek** leaves windows alone for apps that were placed on a desktop this way. A new option, **Also guard other apps’ virtual displays**, extends the rule to software displays DeskPeriscope didn’t create. It is off by default because some docks present a real monitor as a software display.

## Install on macOS 15 or later

Download the **universal.dmg** file below for Apple Silicon or Intel. No Xcode or Terminal is required.

1. Open the disk image and drag DeskPeriscope into Applications. Quit any previous copy before replacing it.
2. Eject the disk image. Open DeskPeriscope from Applications.
3. Review screen recording access for live previews. Accessibility is optional for moving windows and phone input.

**This free build is ad hoc signed and has not been notarized by Apple.** If macOS cannot verify the developer, only proceed if you trust the source. See [Apple’s instructions](https://support.apple.com/en-us/102445) for the per-app Open Anyway option in System Settings → Privacy & Security. Stop if macOS reports malware or a damaged app.

The SHA-256 file is an optional integrity check. A checksum does not verify publisher identity. The virtual display and phone input features rely on private macOS interfaces that may change with OS updates.

If the app is missing from a permission list, use **Copy App Path** in setup, click **+** in System Settings, press **⇧⌘G** and paste the path. Updates may require fresh permission grants. See [installation and troubleshooting](https://github.com/tejasc-03/DeskPeriscope/blob/main/docs/troubleshooting.md).
