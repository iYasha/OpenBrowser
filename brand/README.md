# OpenBrowser artwork

The supplied [Beyond kit](beyond/README.md) is the source for the default graphite and lime icon, the standalone marks, favicons and wordmarks. The source files are unchanged. The older theme IDs remain stable for existing preferences.

After changing a mark, run the following from the repository root to regenerate the OS catalogs and previews.

```sh
scripts/render-app-icon-preview.sh
```

The app and browser UI use the marks in `resources/brand`. The menu bar and new tab row use the monochrome PNG as a system template. The animated home mark follows the arcs and arrow in the Beyond SVG. The iOS launch screen and widget use light and dark image sets.

The build stages the matching product logos from `engine/chromium/branding/theme` in the bundled framework before signing it. Only product PNGs with known digests are replaced. A new upstream engine may require refreshing these digests.
