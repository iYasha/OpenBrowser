# Governance

OpenBrowser is an independent open-source project with no company or investors behind it.

## Who decides

[OpenBrowser’s maintainer](https://github.com/iYasha) reviews changes, merges pull requests
and decides when to release them. The [original project and its contributors](README.md)
are credited separately.

## How decisions are made

- **Arc parity by default.** Where Arc had a feature, OpenBrowser matches it. Changing that needs an
  issue that makes the case ([CONTRIBUTING.md](CONTRIBUTING.md)).
- **New ideas** go to [Discussions](https://github.com/iYasha/openbrowser/discussions/categories/ideas),
  where the community upvotes them. An idea is planned, declined, or closed when it's still
  under 5 upvotes after 60 days.
- **Pull requests** are reviewed against [docs/reviewing.md](docs/reviewing.md): Arc parity,
  the layer rules in [CLAUDE.md](CLAUDE.md), and tests that fail without the change.
- **Releases** are cut by the maintainer, built and notarized for Apple silicon and Intel, and
  must pass the release gate in `scripts/release.sh`.
- **Security reports** go privately through [SECURITY.md](SECURITY.md).

Much of the day-to-day work is done with AI coding agents working under the rules in
[CLAUDE.md](CLAUDE.md). The maintainer sets those rules and is responsible for every change
that lands.

## Contributors

Anyone can contribute through issues, discussions and pull requests. Contributors are
credited by name in the release notes. Everyone in OpenBrowser's spaces follows the
[Code of Conduct](CODE_OF_CONDUCT.md).

## Continuity

See [the build instructions](README.md#build-on-macos) for the pinned upstream
engine and [the engine guide](docs/chromium-engine.md) for source builds.
