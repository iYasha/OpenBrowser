# OpenBrowser — Beyond
The selected concept 05: a rounded open circle and outward-facing arrow. The original mark path geometry and stroke weights are preserved exactly.

## Palette
- Electric Lime — `#C5FF80`
- Graphite — `#191B22`
- Soft White (light icon tile) — `#F5F5F5`
- Monochrome — pure black and white

## Files
- **svg/** — vector standalone marks and app icons. Transparent outside each design.
- **png/** — transparent RGBA exports at 16, 24, 32, 48, 64, 128, 256, 512, and 1024 px for each mark and app icon.
- **macOS/** — dark, lime and light ICNS files; dark is the recommended default. The editable PNG iconset is included. On macOS it can also be compiled with `iconutil -c icns OpenBrowser.iconset`.
- **favicon/** — SVG, multi-size ICO, PNG variants, and opaque 180 px Apple touch icon.
- **wordmark/** — outlined Inter Bold wordmarks and horizontal logo lockups, SVG and high-resolution transparent PNGs. No installed font needed for rendering. Dark lockup means for dark backgrounds; light lockup means for light backgrounds. Standalone wordmark names refer to ink color.
- **preview.png** — visual reference.

## Integration
Use `macOS/OpenBrowser-dark.icns` as the desktop icon; set the application's resource path and bundle metadata to match your build system. The 1024 px PNG is also suitable as the master raster icon. For websites, use `favicon/favicon.svg` with `favicon/favicon.ico` as fallback and `favicon/apple-touch-icon.png` for Apple touch devices.

Use lime on graphite or other dark backgrounds, and graphite or black on light backgrounds. Use white for monochrome dark-mode UI. The symbol's clear-space is built into the square SVG canvas; avoid stretching or changing the stroke proportions. The primary icon has transparent outer padding with a graphite rounded-square tile. The asset pack has not been installed into or tested inside your browser repository.
