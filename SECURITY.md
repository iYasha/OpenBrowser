# Security

## Reporting a vulnerability

Please report security problems privately through
[GitHub's private vulnerability reporting](https://github.com/iYasha/openbrowser/security/advisories/new),
not in a public issue. Include the OpenBrowser version (OpenBrowser ▸ About OpenBrowser), your macOS version, and
the steps or a page that shows the problem.

OpenBrowser is made by one person, so there is no guaranteed turnaround, but reports are read
within a few days and fixes ship as a signed update that installs on its own. Reporters
are credited in the release notes unless they'd rather not be.

## Supported versions

Only the latest release is supported. OpenBrowser updates itself, and fixes are not backported.

## Scope

In scope: anything OpenBrowser adds on top of Chromium, for example

- the `openbrowser://` scheme and what pages or other apps can reach through it
- import from other browsers, and the passwords and cookies it moves
- the update feed and signature checks (Sparkle)
- extensions, native messaging hosts and the Chrome Web Store install flow
- OpenBrowser's layer and patches in the engine (`engine/chromium`) and the switches OpenBrowser starts Chromium with
- passkeys, Safe Storage and other Keychain use

Out of scope: bugs in Chromium itself, which belong with the
[Chromium project](https://www.chromium.org/Home/chromium-security/reporting-security-bugs/).
If OpenBrowser ships a Chromium version with a known, fixed vulnerability for longer than a few
days, that is worth an ordinary issue.

Read the [privacy notes](docs/sharing.md) for details about reporting.
Since 0.1.44 OpenBrowser has Google Safe Browsing, as Chrome does: a page or download on Google's phishing
and malware lists shows Chrome's warning instead.
