# Contributing to DeskPeriscope

Bug reports from different Macs, display layouts and system languages are especially useful. For sensitive issues, use the [security reporting instructions](SECURITY.md).

## Local development

Use Xcode 16 or later with the macOS 15 SDK or newer. From the repository root, run

```sh
./build.sh
./test.sh
open build/DeskPeriscope.app
```

The default build signs locally with an ad hoc signature. If you already have a signing identity in your keychain, you can use it for repeated local builds with `SIGNING_IDENTITY='Your signing identity' ./build.sh`. Keep keys and certificates outside the checkout. An ad hoc rebuild can trigger fresh macOS permission prompts.

The headless test script checks shell syntax, tests capture sizing and pointer mapping, and type-checks the interactive harnesses. It doesn't create displays or require screen recording permission.

## Interactive checks

Save your work and quit DeskPeriscope first. Use a spare login session if you need to preserve an existing arrangement. Run only the checks that apply to your change.

| Command | What changes |
| --- | --- |
| `./test-monitor.sh` | Temporarily adds and removes a virtual monitor. macOS may move windows. |
| `./test-spaces.sh` | Moves a test panel between windowed, floating and full-screen modes. It briefly switches Spaces. |
| `./test-preview.sh` | Registers shortcuts and previews a test receiver. It sends pointer events to the receiver and checks reconnection after a missing source. |

macOS may ask for screen recording access for interactive tests. The preview receiver stands in for iPhone Mirroring. To check real phone behavior, use non-sensitive content and a reversible gesture like scrolling a public page. Verify that hiding the preview stops capture and disables control.

## Verify installation and updates

Keep the [installation guide](docs/troubleshooting.md) open. Record the macOS version, processor, app version, how you installed it and which steps you actually tested. Use non-sensitive test windows. A separate login tests fresh preferences and permissions. A second Mac also tests other hardware.

The [installation harness](Tests/install-runner.sh) runs only on a fresh GitHub-hosted macOS runner. It checks first launch, setup after replacing the previous app, and a hidden launch with setup complete. Browser security prompts, live permission grants and display layout still need the manual checks below.

### First installation

1. Use a spare Mac or a fresh login with no DeskPeriscope permissions. Download the release DMG through a browser so the test includes the normal first-open checks. A local build or command-line download can miss these checks.
2. Copy to Applications, eject the disk and launch. Verify that setup is visible on the main display. Check the instructions for missing permissions before granting them.
3. Allow Screen Recording only. Confirm a moving test window updates in the preview while Accessibility stays off. Check that hiding and showing the preview works.
4. If testing window movement, grant Accessibility separately. Move and retrieve a test window. Quit and reopen, then check the desktop layout and each granted capability again.

### Upgrade an existing installation

1. On the earlier build, note which permissions work, the selected source and the arrangement of two virtual desktops. Bring important windows back and quit the app.
2. Replace the app at the same path. Record whether each permission still works **before** changing any switches. Check the running app's permission labels and repeat the moving-window test.
3. If a permission fails, record whether its row was missing, off or already on. Try the [per-app recovery steps](docs/troubleshooting.md#the-switch-is-on-but-access-still-fails) and report the result separately from permission retention.
4. Test public DMG upgrades separately from local builds signed with a consistent identity. A signature check alone can't tell you whether macOS actually granted access.

## Before submitting

- Keep the change focused and describe the behavior before and after.
- Run `./build.sh` and `./test.sh`. List any interactive checks you ran and any you couldn't run.
- For display changes, check that quitting leaves physical screens intact. For input changes, check the target window, letterboxing, focus and what happens when the source closes.
- For a UI change, share a small screenshot or recording using sample data. Crop out notifications, window titles, device names and personal information.
- Leave generated app bundles, local preferences, screenshots of private content and signing material out of commits.

By contributing, you agree that your contribution is available under the project's [MIT license](LICENSE).

## Package a release

Run `./build.sh --universal && ./test.sh && ./package.sh` on macOS with Xcode and Python 3. Packaging installs hash-pinned Python wheels in a temporary environment. It mounts the image, checks the Applications link, copies the app out and verifies the signature, both architectures and deployment targets. The disk image and SHA-256 file appear in `build/`.

After CI passes on main, tag the version from Info.plist with a leading v and push that tag. The release workflow checks the version and ancestry, rebuilds and tests, then uploads the image and checksum to a draft GitHub release. Download both files, run `shasum -a 256 -c *.dmg.sha256` in their directory, inspect the Finder layout and launch a copy after ejecting. Publish the reviewed draft manually. Use a new version for corrections to published releases.
