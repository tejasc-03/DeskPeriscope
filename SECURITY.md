# Security reports

Please report unintended screen capture, input reaching the wrong window, or exposure of private data privately.

Use **Security → Report a vulnerability** on the GitHub repository if available. If the option is missing, open an issue requesting a private contact channel without including details of the problem. Wait for a private channel before sharing anything sensitive.

Include the commit or version, macOS version, relevant permissions, expected behavior and minimal steps using dummy data. Never include passwords, one-time codes, signing keys or unredacted desktop captures.

Reports against the latest source are most helpful. If you're on an older build, include its version and say whether you can reproduce the issue on the latest source.

## Boundaries

- A virtual monitor shares your existing Mac session. It provides no isolation for untrusted apps or agents.
- Screen recording and Accessibility grant broad access. Review the code you build and only enable permissions for a copy you trust.
- Virtual monitors and phone gestures use private macOS interfaces. If input behaves unexpectedly, hide the preview, quit DeskPeriscope and disable its Accessibility access in System Settings.
- The default local build and downloadable disk image contain an ad hoc signed app without Apple notarization. It provides no proof of publisher identity.
