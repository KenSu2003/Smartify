"""Distribution contract: missing local resources must fail before teammates run it."""
import base64
import hashlib
import html
from html.parser import HTMLParser
import importlib.util
import json
from pathlib import Path
import re
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
PUBLIC = ROOT / "web/public"


class References(HTMLParser):
    def __init__(self, html):
        super().__init__()
        self.assets = []
        self.csp = ""
        self.feed(html)

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if tag in ("script", "img") and attrs.get("src"):
            self.assets.append(attrs["src"])
        if tag == "link" and attrs.get("href"):
            self.assets.append(attrs["href"])
        if attrs.get("http-equiv") == "Content-Security-Policy":
            self.csp = attrs["content"]


class DistributionTests(unittest.TestCase):
    def test_regeneration_uses_utf8_even_with_windows_legacy_text_defaults(self):
        spec = importlib.util.spec_from_file_location("smartify_packager", ROOT / "scripts/package_demo.py")
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        with tempfile.TemporaryDirectory() as directory:
            module.ROOT = Path(directory)
            module.PUBLIC = module.ROOT / "web/public"
            module.PUBLIC.mkdir(parents=True)
            (module.PUBLIC / "index.html").write_bytes(b'<meta http-equiv="Content-Security-Policy" content="default-src none"><script src="app.js" defer></script>')
            (module.PUBLIC / "app.js").write_bytes("const name = 'Café';\n".encode("utf-8"))
            (module.ROOT / "web/sw.template.js").write_bytes(b'const version="__BUILD_HASH__"; const assets=__ASSET_LIST__;')
            read_text, write_text = Path.read_text, Path.write_text
            # Simulate Windows' legacy default only at the filesystem boundary.
            # Explicit encodings still win; all writes and the real packager run.
            def windows_read(path, encoding=None, errors=None):
                return read_text(path, encoding=encoding or "cp1252", errors=errors)
            def windows_write(path, data, encoding=None, errors=None):
                return write_text(path, data, encoding=encoding or "cp1252", errors=errors)
            with patch.object(Path, "read_text", windows_read), patch.object(Path, "write_text", windows_write):
                module.build()
            output = (module.ROOT / "web/Smartify-Demo.html").read_bytes().decode("utf-8")
            script = re.search(r'<script>(.*?)</script>', output, re.S)[1]
            expected = base64.b64encode(hashlib.sha256(script.encode("utf-8")).digest()).decode("ascii")
            self.assertIn("'sha256-" + expected + "'", html.unescape(output))
            self.assertIn("Café", script)

    def test_browser_entry_resolves_every_resource_from_downloaded_tree(self):
        entry = PUBLIC / "index.html"
        self.assertTrue(entry.exists(), "A complete browser entry is required")
        page = References(entry.read_text(encoding="utf-8"))
        self.assertGreater(len(page.assets), 8)
        for ref in page.assets:
            self.assertNotIn(":", ref, f"External dependency: {ref}")
            self.assertTrue((PUBLIC / ref).is_file(), ref)
        manifest = json.loads((PUBLIC / "manifest.webmanifest").read_text(encoding="utf-8"))
        for icon in manifest["icons"]:
            self.assertTrue((PUBLIC / icon["src"]).is_file())
        self.assertTrue((PUBLIC / "assets/prototype-oct14.jpg").is_file())

    def test_standalone_entry_is_complete_without_a_server(self):
        entry = ROOT / "web/Smartify-Demo.html"
        self.assertTrue(entry.exists(), "A directly openable desktop entry is required")
        html = entry.read_text(encoding="utf-8")
        for asset in References(html).assets:
            self.assertTrue(asset.startswith("data:"), asset)
        photos = re.findall(r"data:image/jpeg;base64,([A-Za-z0-9+/=]+)", html)
        self.assertEqual(len(photos), 1)
        self.assertEqual(base64.b64decode(photos[0]), (PUBLIC / "assets/prototype-oct14.jpg").read_bytes())
        self.assertNotIn("__PROTOTYPE_PHOTO__", html)
        self.assertNotIn("/Users/", html)
        self.assertNotIn("window.openai", html)


if __name__ == "__main__":
    unittest.main()
