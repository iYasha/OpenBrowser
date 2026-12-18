## Install OpenBrowser on macOS 14 or later

Choose **About This Mac** from the Apple menu to check your processor.

| Mac | Installer | ZIP alternative |
| --- | --- | --- |
| Apple silicon (M series) | `OpenBrowser.dmg` | `OpenBrowser.zip` |
| Intel | `OpenBrowser-Intel.dmg` | `OpenBrowser-Intel.zip` |

This preview is ad hoc signed. Apple has not notarized it. Download only from a trusted source. You can compare the output of `shasum -a 256 OpenBrowser.dmg` with the corresponding entry in `SHA256SUMS.txt`, substituting the filename you downloaded.

1. Quit any running copy of OpenBrowser.
2. Open the disk image and drag OpenBrowser to Applications. If you chose the ZIP, extract it and move the app to Applications.
3. Launch OpenBrowser from Applications. If macOS cannot verify the developer, review [Apple’s instructions for opening downloaded apps](https://support.apple.com/en-us/102445). Only proceed if you trust the download. Stop if macOS reports malware or a damaged app.
4. If macOS asks for access to **OpenBrowser Safe**, the browser uses that Keychain item to protect saved passwords and cookies. You may see this prompt again after an update.

## Security and updates

When configured, Google Safe Browsing checks for suspected phishing and malware. Protection depends on successful list updates. It can miss dangerous sites or flag safe ones. [Advisory provided by Google](https://safebrowsing.google.com/).

OpenBrowser checks [GitHub Releases](https://github.com/iYasha/openbrowser/releases) roughly every eight hours while running. A newer version appears in the sidebar, or in a notification if the sidebar is hidden. You decide when to install by default. Choose **OpenBrowser → Check for Updates…** to check immediately. Sparkle verifies the update feed and ZIP signatures.

If you previously built OpenBrowser locally, install this release once by hand. Quit the running app first. Keep your existing profile and Keychain item.
