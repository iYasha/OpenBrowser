"""Run a disposable-profile test with a unique Keychain service on macOS.

Only the temporary clone is re-signed. Neither the installed app nor its
Keychain permissions change. The app still creates and reads a random
Chromium secret through its normal Keychain code.
"""
import mmap
import os
from pathlib import Path
import plistlib
import re
import runpy
import secrets
import subprocess
import sys
import tempfile


def item(action, service):
    result = subprocess.run(["/usr/bin/security", action + "-generic-password",
                             "-s", service, "-a", "Chromium"],
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    if result.returncode not in (0, 44):  # errSecItemNotFound
        raise RuntimeError(f"Unable to {action} temporary Keychain item {service}")
    return result.returncode == 0


def stage(source, clone, service):
    if clone.exists() or not re.fullmatch(r"OBT-[A-Za-z0-9_-]{12}", service):
        raise ValueError("Expected a fresh test bundle and a unique test service")
    # This is the same fixed-width service name used by scripts/app-identity.sh.
    # Change it on both sides of the binding, before signing the test copy.
    subprocess.run(["/bin/cp", "-cR", source, clone], check=True)
    contents = clone / "Contents"
    info = plistlib.loads((contents / "Info.plist").read_bytes())
    original = b"OpenBrowser Test" if info["CFBundleIdentifier"].endswith(".dev") else b"OpenBrowser Safe"
    framework, = (contents / "Frameworks").glob("* Framework.framework")
    for binary in (contents / "MacOS" / info["CFBundleExecutable"], framework / framework.stem):
        if clone.resolve() not in binary.resolve().parents or binary.stat().st_nlink != 1:
            raise ValueError("Expected a private copy of the test binary")
        with binary.open("r+b") as f, mmap.mmap(f.fileno(), 0) as data:
            offset = data.find(original + b"\0")
            if offset < 0 or data.find(original + b"\0", offset + 1) >= 0:
                raise ValueError(f"Unexpected Keychain service layout in {binary.name}")
            data[offset:offset + len(original)] = service.encode("ascii")
    # Tests can start from an older cached app. Correct and sign only the
    # changed notification helpers in this clone before signing their parent.
    brand = runpy.run_path(str(Path(__file__).resolve().parents[1] / "scripts/brand-engine.py"))
    alerts = brand["brand_alerts"](framework / "Versions/Current/Helpers", info["CFBundleDisplayName"])
    for bundle in (*alerts, framework, clone):
        subprocess.run(["/usr/bin/codesign", "--force", "--sign", "-",
                        "--preserve-metadata=identifier,entitlements,flags,runtime", bundle], check=True)
    subprocess.run(["/usr/bin/codesign", "--verify", "--strict", "--deep", clone], check=True)


def main():
    if sys.argv[1] == "--rebuilt":
        # Storage tests exercise the newly rebuilt binary against the same
        # temporary Keychain item. Leave the first copy alone.
        source = Path("build/OpenBrowserDev.app").resolve(strict=True)
        before = Path(os.environ["OPENBROWSER_ISOLATED_APP"])
        rebuilt = before.parent / "rebuilt"
        rebuilt.mkdir(mode=0o700)
        stage(source, rebuilt / source.name, os.environ["OPENBROWSER_TEST_SERVICE"])
        return 0
    source = Path(sys.argv[1]).resolve(strict=True)
    service = "OBT-" + secrets.token_urlsafe(9)
    if item("find", service):
        raise RuntimeError("Test service already in use")
    with tempfile.TemporaryDirectory(prefix="openbrowser-test-") as tmp:
        clone = Path(tmp) / source.name
        stage(source, clone, service)
        env = dict(os.environ, OPENBROWSER_ISOLATED_APP=str(clone),
                   OPENBROWSER_APP=str(clone), OPENBROWSER_TEST_SERVICE=service)
        try:
            return subprocess.call(sys.argv[2:], env=env)
        finally:
            item("delete", service)
            if item("find", service):
                raise RuntimeError("Temporary Keychain item was not removed")


if __name__ == "__main__":
    sys.exit(main())
