# Contributing to OpenBrowser

Thanks for helping. Bug reports with steps to repeat them are the most useful thing
you can send. Code is welcome too, within the few rules below.

## What fits

- **Arc parity by default.** Where Arc had a feature, OpenBrowser matches it: the same layout,
  shortcuts, animations and hover states. When you change one, compare it with Arc and
  include a screenshot or clip of both. Arc isn't the only source of truth, though: if
  Arc's way is unintuitive or worse than it could be, open an issue that makes the case,
  and we'll decide it on its merits.
- **New ideas go to Discussions.** A feature Arc never had goes in
  [Ideas](https://github.com/iYasha/openbrowser/discussions/categories/ideas), where others
  can upvote it. Issues are for bugs and for Arc features OpenBrowser is missing; an idea opened as
  an issue is labelled `not now` and closed, and may be moved there. An idea is closed
  when it ships, when it's declined, or when it's still under 5 upvotes after 60 days
  (`scripts/ideas-housekeeping.py`, weekly); one labelled `planned` stays open. What makes
  a good one is under [Features Arc never had](#features-arc-never-had).
- **No cloud AI.** Arc Max-style cloud features (anything that needs an
  API key or sends pages away) are out of scope. The exception is features powered by the device's
  own on-device Apple Intelligence model, which never send anything off it. On the Mac: Ask on
  Page, Tidy Tabs, Tidy Tab Titles, Tidy Downloads, Notify Me, 5-Second Previews and Instant Links (whose
  search queries go to the search engine as a normal search would), shown only when Apple
  Intelligence is turned on. On the iPhone: Browse for Me and Summarize, shown on every iPhone
  that can run Apple Intelligence and asking to turn it on when it's off.
- **Languages.** OpenBrowser uses the system language for supported translations and falls back to
  English for missing text. See [Translating OpenBrowser](#translating-openbrowser).
- **Privacy.** OpenBrowser has no usage reporting or automatic crash uploads.
  Document network services in [the privacy notes](docs/sharing.md).
- **Native first.** The app is AppKit and SwiftUI; web content is Chromium, Chrome's own framework with a thin layer of OpenBrowser's.

For anything bigger than a bug fix, open an issue or a
[discussion](https://github.com/iYasha/openbrowser/discussions) first, so we can agree on
the shape before you spend the time.

### Features Arc never had

Parity comes first: Arc is sunset on 22 December 2026, so the first job is that everything
Arc did works in OpenBrowser, the way Arc did it. Arc is the reference, not the ceiling, though, and a
new feature fits when:

- **It solves a real problem.** Start from what gets in your way, not from a feature another
  browser has.
- **It builds on what's there.** Tabs, folders, spaces, splits and the command bar cover a
  lot. A new behaviour for one of those beats a new concept, and a new concept has to earn
  its place.
- **It looks like Arc could have shipped it.** It's built from Arc's own parts: its rows,
  pills, menus, spacing and motion. If it needs its own visual language, it probably doesn't
  fit.
- **Local features.** Keep processing on the device. Features using Apple Intelligence
  should stay hidden when it's off, like Tidy Tabs.
- **It stays out of the way.** People who never use it don't see new settings, badges or
  prompts.
- **One person can keep it working.** OpenBrowser has one maintainer and a UI that changes most
  days, which counts against anything that needs constant upkeep.

What feels out of place: anything that needs a sign-in or a server, AI that sends pages
away, a second design language, or a feature that's mostly settings.

Where OpenBrowser already differs from Arc, it's one decision at a time with a reason: favorites
belong to each space, and a collapsed space header keeps the space's icon.

To propose one, post it in
[Ideas](https://github.com/iYasha/openbrowser/discussions/categories/ideas): the problem,
which part of OpenBrowser it extends, and roughly how it would look.

## Getting set up

    git clone https://github.com/iYasha/openbrowser.git
    cd openbrowser
    scripts/build.sh          # fetches the engine on first run, builds build/OpenBrowser.app
    scripts/build.sh debug    # debug build
    scripts/dev.sh            # dev loop: debug OpenBrowserDev.app, rebuilds + relaunches on save

You need macOS 14+ on Apple silicon and Xcode 16+. With
[just](https://just.systems) (`brew install just`), `just` lists every script with what it
does, and `just build debug` runs `scripts/build.sh debug`.
[docs/development.md](docs/development.md) has the code layout, the `openbrowser://` scripting
hooks and how to run a test instance next to your daily OpenBrowser.

The iPhone app needs no Chromium, only Xcode 26 with the iOS platform
(`xcodebuild -downloadPlatform iOS`):

    scripts/ios.sh build                          # builds into build/ios
    scripts/ios.sh run -OpenBrowserOpenURL https://example.com
    scripts/ios.sh test OpenBrowserUITests/PageMenuTests  # one UI test class

It matches Arc Search where the Mac app matches Arc; [docs/ios.md](docs/ios.md) has its layout
and [docs/ios-parity.md](docs/ios-parity.md) what's done and what's missing. Bugs and requests
for either app use the same issue forms, which ask which app it is.

## Sending a change

1. Fork, branch from `main`, keep the change to one thing.
2. Match the code around you: naming, comments and structure. Doc comments say *why*,
   not what.
3. Run the app, `scripts/test.sh` and `scripts/coverage.py`. Describe what you tested and
   attach a screenshot or short clip for visible changes. For performance work include before
   and after measurements. Add a regression test for a fix that a test could have caught.
   See [the testing guide](docs/testing.md).
4. Don't touch the release pipeline, signing or the engine pin unless that's the point of
   the PR. Releases are cut by the maintainer.

[docs/reviewing.md](docs/reviewing.md) lists what a review checks, so you can check it first.

A Boost for the local gallery needs no Swift: one `boost.json` in
[boosts/](boosts/README.md), which says what a gallery Boost may do and how to send one.

## Translating OpenBrowser

OpenBrowser follows the system language on Mac and iPhone. Websites choose their own language.
A translation joins `resources/l10n/shipped.txt` when it covers 90% of the text on that platform.
A language code alone enables both platforms. Append `mac` or `ios` for just one.

1. Run `scripts/l10n.py update <code>` with a language code such as `pt-BR`.
   Edit `resources/l10n/<code>.lproj/Localizable.strings`. Keep the English key and each
   placeholder. Use `%1$@` and `%2$@` to reorder two values.
2. For plurals, copy the English entry from `resources/l10n/en.lproj/Localizable.stringsdict`
   and translate the forms your language uses.
3. Launch a local build with `OPENBROWSER_L10N_LANGUAGE=<code>` to preview it.
   Set `OPENBROWSER_PSEUDO_L10N=1` to highlight clipping or missing translations.
4. Run `scripts/l10n.py check` and `scripts/l10n.py status <code>` before submitting.

In Swift, use `L10n.tr` for visible text and `L10n.plural` for counts.

## Chromium

The engine is Chrome's own framework, built from a Chrome stable tag with OpenBrowser's layer
(`engine/chromium/openbrowser`), H.264/AAC and the patches in `engine/chromium/patches`
([docs/chromium-engine.md](docs/chromium-engine.md)). Its version is pinned in
`scripts/fetch-engine.sh`, which downloads the build from this repository's releases, so you
never need to build Chromium yourself. If your fix needs a change inside the engine, say so in
the issue first: the maintainer rebuilds the engine for it, and every patch has to be carried
through each Chrome update.

## Conduct and governance

Everyone in OpenBrowser's spaces follows the [Code of Conduct](CODE_OF_CONDUCT.md).
[GOVERNANCE.md](GOVERNANCE.md) says who decides what, and how.

## Security

Please don't open public issues for vulnerabilities. See [SECURITY.md](SECURITY.md).

## Licence

OpenBrowser is published under the [MIT licence](LICENSE). Keep the copyright and
licence notices with your changes. The [upstream agreement](CLA.md) is preserved
for reference. The upstream signing workflow only runs in the original repository.
