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
