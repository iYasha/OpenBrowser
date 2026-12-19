<picture>
  <source media="(prefers-color-scheme: dark)" srcset="brand/beyond/wordmark/lockup-dark.svg">
  <img alt="OpenBrowser" src="brand/beyond/wordmark/lockup-light.svg" width="340">
</picture>

https://github.com/user-attachments/assets/1470828c-1abd-4841-a4f5-b3be5d8d515c

**Moving from Arc?** This 55-second demo shows how to import spaces and pinned tabs, preview links with Peek, ask questions about a page using on-device AI, and compare tabs in Split View.

# OpenBrowser

OpenBrowser is a macOS browser with vertical tabs, spaces, pinned tabs, split view, and an Arc-style command bar. The interface uses Swift, AppKit, and SwiftUI. Chromium renders web pages.

This independent project starts from [Cra by Victor Kildahl and contributors](https://github.com/VictorKildahl/cra/tree/62eaa5cef33e05d54dc879594e18a7babba8da25). The original [MIT license](LICENSE) and third-party notices are preserved.

## Release builds

For Apple silicon and Intel Macs running macOS 14 or later, see the [installation guide](.github/release-notes-unsigned.md). The ad hoc preview has no Apple notarization. Release builds check GitHub about every eight hours and display available updates in the sidebar. Installation is user-initiated by default. Source builds made with `scripts/build.sh` or `scripts/dev.sh` stay on your local code.

## Build on macOS

Install Xcode and select its command line tools. Run these commands from the repository root. The first build downloads the pinned Chromium framework from Cra and the Sparkle dependency.

```sh
scripts/build.sh debug
scripts/run.sh
```

This produces a locally signed `build/OpenBrowser.app`. No Apple Developer certificate is needed. Run `scripts/build.sh` without arguments for an optimized build.

For a separate development profile, use `scripts/dev.sh --once` to build and launch `build/OpenBrowserDev.app`, `scripts/dev.sh` to rebuild on save, or `scripts/dev.sh --bundle` to build without launching. The dev bundle registers no URL schemes. If Keychain asks for access after each rebuild, [configure a development signing identity](docs/development.md#keychain-access-across-dev-builds).

## Privacy and storage

Both macOS builds use a random secret in the login Keychain. The personal build uses **OpenBrowser Safe** and the development build uses **OpenBrowser Test**. Both use the account **Chromium**. An ad hoc rebuild can prompt for access again. Keep the original Keychain item and use the same build type for a given data directory. If the item is missing, denied or different, startup stops.

On first launch, older OpenBrowser test profiles are migrated in place. Close other copies first. The installer does not migrate a separate upstream browser’s Keychain. Local builds require manual engine updates. **Safe Browsing requires a working API key.** The project’s public packages include one. Local builds require configuration. On a fresh profile without a working Google API key, list updates failed and Google's harmless phishing example loaded without a warning. [Configure and verify Safe Browsing](docs/release.md#safe-browsing) before using this build for everyday browsing.

OpenBrowser keeps its profile in `~/Library/Application Support/OpenBrowser`. The dev script uses `build/dev-data` and a Finder launch of the development bundle uses `~/Library/Application Support/OpenBrowserDev`. Neither imports an upstream profile automatically.

The [privacy notes](docs/sharing.md) explain local sharing and network services. OpenBrowser has no daily check-in, usage uploader or automatic crash uploads.

The bundled Chromium engine still uses upstream framework and helper filenames,
Objective-C class names and private commands. The build updates icons and translated
product names on a staged copy, preserving the vendor cache and copyright notices.
A Chromium source build uses OpenBrowser’s names directly.

## Using OpenBrowser

Use **⌘T** to open the command bar. Type `openbrowser://settings` to open Chromium settings. To customize shortcuts, choose **OpenBrowser → Settings → Shortcuts**.

| Shortcut | Action |
|---|---|
| <kbd>⌘</kbd> <kbd>T</kbd> | New tab (command bar) |
| <kbd>⌘</kbd> <kbd>L</kbd> | Edit the URL |
| <kbd>⌘</kbd> <kbd>W</kbd> | Close tab |
| <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>T</kbd> | Restore closed tab |
| <kbd>⌘</kbd> <kbd>D</kbd> | Pin or unpin tab |
| <kbd>⌘</kbd> <kbd>S</kbd> | Show or hide the sidebar |
| <kbd>⌃</kbd> <kbd>1</kbd>…<kbd>9</kbd> | Go to space |
| <kbd>⌘</kbd> <kbd>1</kbd>…<kbd>9</kbd> | Go to tab |
| <kbd>⌃</kbd> <kbd>Tab</kbd> | Switch to recent tab |
| <kbd>⌃</kbd> <kbd>⇧</kbd> <kbd>=</kbd> | Split view |
| <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>N</kbd> | New Little Window |
| <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>N</kbd> | New incognito window |
| <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>C</kbd> | Copy URL |
| <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>K</kbd> | Clear Today |
| <kbd>⌘</kbd> <kbd>Y</kbd> | History and archive |
| <kbd>⌃</kbd> <kbd>D</kbd> | Developer Mode |
| <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>I</kbd> | DevTools |

### Protected media

Some streaming services use WebKit for FairPlay playback. See the [inherited playback notes](docs/protected-media.md) for details.

## Development

```sh
swift test --package-path Packages/OpenBrowserCore
scripts/test-dev-app.sh
Tests/smoke-launch.sh
python3 Tests/check-openbrowser.py build/OpenBrowser.app
```

The macOS security checks require Node 22 or later. Run `scripts/dev.sh --bundle` before the storage check. It verifies an encrypted password and cookie across a rebuild. The Safe Browsing check contacts Google’s harmless test page.

Security checks, smoke tests and disposable scenarios use temporary app copies with a unique Keychain service per run. Both the Swift app and Chromium use the same real encryption path. The harness removes its item on exit. Tests that deliberately reuse a saved profile keep the original Keychain binding. macOS may still prompt if the login Keychain is locked.

```sh
node Tests/check-storage.mjs
node Tests/check-isolation.mjs
node Tests/check-safe-browsing.mjs
```

The Swift modules, test targets, CLI environment variables and iOS scheme use OpenBrowser names. The [engine notes](docs/chromium-engine.md) describe the bridge. The iOS and macOS icon catalogs use the [Beyond artwork](brand/README.md).

The initial OpenBrowser commit is a snapshot. To review later upstream changes, compare the upstream revision linked above with the desired revision in [Cra](https://github.com/VictorKildahl/cra). Apply selected changes locally and rerun the build and tests before publishing.
