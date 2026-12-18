# OpenBrowser

OpenBrowser is a macOS browser with vertical tabs, spaces, pinned tabs, split view, and an Arc-style command bar. The interface uses Swift, AppKit, and SwiftUI. Chromium renders web pages.

This independent project starts from [Cra by Victor Kildahl and contributors](https://github.com/VictorKildahl/cra/tree/62eaa5cef33e05d54dc879594e18a7babba8da25). The original [MIT license](LICENSE) and third-party notices are preserved.

## Build on macOS

Install Xcode and select its command line tools. Run these commands from the repository root. The first build downloads the pinned Chromium framework from Cra and the Sparkle dependency.

```sh
scripts/build.sh debug
scripts/run.sh
```

This produces a locally signed `build/OpenBrowser.app`. No Apple Developer certificate is needed. Run `scripts/build.sh` without arguments for an optimized build.

For a separate development profile, use `scripts/dev.sh --bundle` to create `build/OpenBrowserDev.app` or `scripts/dev.sh` to launch it and rebuild on save. The dev bundle registers no URL schemes.

## Privacy and storage

**Use test data only.** New ad hoc profiles use Chromium's test key. Avoid importing real passwords, cookies, or signed-in sessions. These builds have no OpenBrowser update feed. Rebuild to pick up engine changes.

OpenBrowser keeps its profile in `~/Library/Application Support/OpenBrowser`. The dev script uses `build/dev-data` and a Finder launch of the development bundle uses `~/Library/Application Support/OpenBrowserDev`. Neither imports Cra's profile automatically.

The Help menu and project links point to this repository. Some inherited features still reference Cra services, including its sharing links. This rename is not a network or privacy audit.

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
swift test --package-path Packages/CraCore
scripts/test-dev-app.sh
Tests/smoke-launch.sh
python3 Tests/check-openbrowser.py build/OpenBrowser.app
```

The source layout, internal Swift targets such as `CraCore` and `CraCEF`, and `CRA_*` build flags follow upstream. The [engine notes](docs/chromium-engine.md) describe the bridge. The iPhone app retains its internal Xcode scheme `Cra` and displays OpenBrowser on the device. The original iOS icon catalogs need Xcode 27 for a direct build.

The initial OpenBrowser commit is a snapshot. To review later upstream changes, compare the upstream revision linked above with the desired revision in [Cra](https://github.com/VictorKildahl/cra). Apply selected changes locally and rerun the build and tests before publishing.
