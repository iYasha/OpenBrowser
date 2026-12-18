"""Keep Chromium translations, credits and resource aliases intact when renaming."""
import gzip
import importlib.util
from pathlib import Path
import plistlib
import struct
import tempfile
import unittest

script = Path(__file__).resolve().parents[1] / "scripts/brand-engine.py"
spec = importlib.util.spec_from_file_location("brand_engine", script)
brand = importlib.util.module_from_spec(spec)
spec.loader.exec_module(brand)


def pack(strings, aliases=()):
    data = bytearray(struct.pack("<IB3xHH", 5, 1, len(strings), len(aliases)))
    offset = 12 + 6 * (len(strings) + 1) + 4 * len(aliases)
    for key, value in enumerate(strings, 1):
        data.extend(struct.pack("<HI", key, offset))
        offset += len(value)
    data.extend(struct.pack("<HI", 0, offset))
    for pair in aliases:
        data.extend(struct.pack("<HH", *pair))
    return bytes(data) + b"".join(strings)


class BrandingTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.path = Path(folder.name) / "locale.pak"

    def test_alert_names_in_both_helpers_and_every_language(self):
        helpers = self.path.parent
        apps = [helpers / f"Cra Helper ({role}).app" for role in ("Alerts", "Aperitif Alerts", "Renderer")]
        original = {"CFBundleDisplayName": "Cra", "NSHumanReadableCopyright": "Cra"}
        for app in apps:
            for language in ("base", "fr"):
                path = app / "Contents/Resources" / (language + ".lproj") / "InfoPlist.strings"
                path.parent.mkdir(parents=True)
                path.write_bytes(plistlib.dumps(original, fmt=plistlib.FMT_BINARY))
        for name in ("OpenBrowser", "OpenBrowserDev"):
            self.assertCountEqual(brand.brand_alerts(helpers, name), apps[:2])
            self.assertEqual(brand.brand_alerts(helpers, name), [])
            for app in apps:
                for path in app.rglob("InfoPlist.strings"):
                    expected = dict(original, CFBundleDisplayName=name) if app != apps[2] else original
                    self.assertEqual(plistlib.loads(path.read_bytes()), expected)

    def test_alert_branding_does_not_follow_links_to_vendor(self):
        vendor = self.path.parent / "vendor"
        strings = vendor / "Cra Helper (Alerts).app/Contents/Resources/base.lproj/InfoPlist.strings"
        strings.parent.mkdir(parents=True)
        original = plistlib.dumps({"CFBundleDisplayName": "Cra"})
        strings.write_bytes(original)
        helpers = self.path.parent / "Helpers"
        helpers.symlink_to(vendor, target_is_directory=True)
        with self.assertRaises(ValueError):
            brand.brand_alerts(helpers, "OpenBrowser")
        self.assertEqual(strings.read_bytes(), original)

    def test_localized_suffixes_aliases_and_credits(self):
        self.path.write_bytes(pack([b"About Cra", b"Crash", b"Copyright The Cra Authors"], [(4, 0)]))
        keys = brand.product_strings(self.path)
        self.assertEqual(keys, {1, 4})
        original = [b"Tietoja Craista", b"Crash", b"Copyright The Cra Authors"]
        self.path.write_bytes(pack(original, [(4, 0)]))
        self.assertEqual(brand.update(self.path, keys), 1)
        expected = pack([b"Tietoja OpenBrowserista", *original[1:]], [(4, 0)])
        self.assertEqual(self.path.read_bytes(), expected)
        self.assertEqual(brand.update(self.path, keys), 0)
        self.assertEqual(self.path.read_bytes(), expected)

    def test_hebrew_dock_label_names_the_app_only_in_translation(self):
        self.path.write_bytes(pack([b"Keep in Dock", b"Pencil"]))
        keys = brand.product_strings(self.path)
        label = "אני רוצה להשאיר את Cra ב-Dock".encode()
        self.path.write_bytes(pack([label, b"Crayon"]))
        self.assertEqual(brand.update(self.path, keys), 1)
        self.assertEqual(self.path.read_bytes(), pack([label.replace(b"Cra", b"OpenBrowser"), b"Crayon"]))

    def test_unrelated_alias_keeps_shared_text(self):
        original = pack([b"Cra"], [(2, 0)])
        self.path.write_bytes(original)
        self.assertEqual(brand.update(self.path, {1}), 0)
        self.assertEqual(self.path.read_bytes(), original)

    def test_chromium_search_lists_keep_provider_ids_and_filter_once(self):
        source = b'// search-engines-changed\\n' + b';'.join(brand.SEARCH_LISTS)
        edited, count = brand.settings_search(gzip.compress(source))
        self.assertEqual(count, 4)
        self.assertEqual(gzip.decompress(edited).count(brand.SEARCH_FILTER), 4)
        self.assertEqual(brand.settings_search(edited), (edited, 0))
        other = gzip.compress(b"unrelated settings")
        self.assertEqual(brand.settings_search(other), (other, 0))

    def test_corrupt_pack_rejected_without_writing(self):
        for original in [pack([b"text"])[:-1], pack([b"text"], [(2, 1)])]:
            self.path.write_bytes(original)
            with self.assertRaises(ValueError):
                brand.update(self.path, {1})
            self.assertEqual(self.path.read_bytes(), original)
