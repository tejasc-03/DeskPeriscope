# Install and troubleshoot DeskPeriscope

[First launch](#first-launch) · [Missing permission entry](#deskperiscope-is-missing-from-the-list) · [Switch is on](#the-switch-is-on-but-access-still-fails) · [Updates](#after-an-update) · [Preview issues](#preview-issues)

## First launch

1. Download the file ending in `-universal.dmg` from [GitHub Releases](https://github.com/tejasc-03/DeskPeriscope/releases/latest). It contains the Mac app for Apple Silicon and Intel. The source archives are for developers.
2. Open the disk image, drag **DeskPeriscope** into **Applications**, then eject the disk. Open **DeskPeriscope** from Applications.
3. If macOS can't verify the developer, review [Apple’s guidance on opening apps](https://support.apple.com/en-us/102445). The download is ad hoc signed and isn't notarized. Only if you trust the source, use **System Settings → Privacy & Security → Open Anyway** for this app. Stop if macOS reports malware or damage.
4. In setup, choose **Review…** for **Screen Recording** to enable live previews. You can skip **Accessibility** unless you want DeskPeriscope to move windows, zoom iPhone Mirroring or relay gestures. [Read about permissions and privacy](../PRIVACY.md).

If setup asks you to install the app first, quit the copy running from the disk image, complete step 2 and reopen from Applications.

DeskPeriscope lives in the menu bar. To return to setup, right-click its picture-in-picture icon and choose **Setup & permissions…**. If you can't see the icon, reopen DeskPeriscope from Applications to bring up its window.

## DeskPeriscope is missing from the list

You can add the app yourself even if no permission prompt appears. Each permission has its own list. An entry in one doesn't give access to the other.

1. In **System Settings → Privacy & Security**, open the list for the feature you need.
   - For live previews, choose [Screen & System Audio Recording](https://support.apple.com/guide/mac-help/control-access-screen-system-audio-recording-mchld6aa7d23/27/mac/27). Use the **screen** section above the audio-only list. DeskPeriscope disables audio capture.
   - For window movement and phone control, choose [Accessibility](https://support.apple.com/en-ie/guide/mac-help/mh43185/27/mac/27). Some macOS versions label it **Device Control and Data Access**.
2. Click **+** below that list. Authenticate if macOS asks.
3. In the file picker, press **⇧⌘G** (Shift–Command–G), enter `/Applications/DeskPeriscope.app` and press Return. Select **Open**. If you installed it elsewhere, use **Copy App Path** in setup and paste that path instead. **Show in Finder** reveals which copy is running.
4. Turn on DeskPeriscope. Choose **Quit & Reopen** if asked. If setup still shows **Review…** or **Open Settings…**, quit from the menu bar and reopen the app from Applications. Closing the preview only hides it.

## The switch is on but access still fails

Check **Setup & permissions…** for **Allowed** next to the permission. If the switch is on but the app still lacks access after a restart, macOS may have saved that approval for a previous build.

1. Bring back any windows you need on your main screen, then choose **Quit DeskPeriscope**. Eject any installer disk image.
2. In the affected permission list, select only the DeskPeriscope row and click **−** if available. Leave the other permissions and apps alone.
3. [Add the current copy](#deskperiscope-is-missing-from-the-list) and reopen it. If a work or school profile locks a control, contact the administrator.

### Check that it worked

- **Screen Recording** — choose **New virtual desktop** or an existing **Peek Desktop**. Drag a test window onto that desktop in macOS and move it. The preview should follow the movement. You don't need an iPhone for this check.
- **Accessibility** — select that desktop and use **Move app window here** with an app that has one disposable window. Check that it appears in the preview. Choose **Bring other windows back** to retrieve it. This can also move other windows on that display, so use an empty desktop for testing.

## After an update

Save your work and bring windows back before replacing the app. Quitting disconnects virtual displays. Quit the old version, drag the new copy into Applications, choose **Replace**, eject the installer and launch the updated app from Applications.

The [ad hoc signature can change between builds](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements/). macOS may ask again even if the app name and location haven't changed. Check setup before changing permissions. If a previously granted permission no longer works, [remove and re-add only that entry](#the-switch-is-on-but-access-still-fails). Keep your saved layout and preferences.

## Preview issues

| Symptom | What to try |
| --- | --- |
| Blank display | Confirm **Screen Recording** shows **Allowed**. Select a connected desktop with a visible window and choose **Retry preview**. |
| Phone is missing or paused | Reconnect in Apple's iPhone Mirroring app first. DeskPeriscope retries while visible, up to 20 seconds apart. Choose **Retry preview** to try immediately. |
| Phone image looks soft | Enlarge the source window in iPhone Mirroring. Automatic zoom looks for the English **Zoom In** menu item and may be unavailable in other languages. |
| Window won't move | Check Accessibility and unminimize the window. Use **Bring specific window back** for native full screen. If the app uses a custom player mode or refuses to move, exit full screen manually and try again. |
| Preview ignores clicks | Right-click the menu bar icon and turn off **Click through preview**. Display previews are read-only. For phone gestures, see [Control iPhone](../README.md#use-iphone-mirroring). |
| Frame counter says Idle | Move something on the selected display. A still source can stop delivering frames. The counter measures frames the renderer accepts, independently of monitor refresh rate. |

If the problem continues, [report a bug](https://github.com/tejasc-03/DeskPeriscope/issues/new?template=bug_report.yml) with the app version, macOS version, Mac chip, install method, affected permission and what setup shows. Leave out private screenshots and logs. For unintended capture or input, follow [Security](../SECURITY.md).
