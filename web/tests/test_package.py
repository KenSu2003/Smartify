"""Distribution contract: missing local resources must fail before teammates run it."""
import base64
from html.parser import HTMLParser
import json
from pathlib import Path
import re
import unittest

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
    def test_browser_entry_resolves_every_resource_from_downloaded_tree(self):
        entry = PUBLIC / "index.html"
        self.assertTrue(entry.exists(), "A complete browser entry is required")
        page = References(entry.read_text())
        self.assertGreater(len(page.assets), 8)
        for ref in page.assets:
            self.assertNotIn(":", ref, f"External dependency: {ref}")
            self.assertTrue((PUBLIC / ref).is_file(), ref)
        manifest = json.loads((PUBLIC / "manifest.webmanifest").read_text())
        for icon in manifest["icons"]:
            self.assertTrue((PUBLIC / icon["src"]).is_file())
        self.assertTrue((PUBLIC / "assets/prototype-oct14.jpg").is_file())

    def test_standalone_entry_is_complete_without_a_server(self):
        entry = ROOT / "web/Smartify-Demo.html"
        self.assertTrue(entry.exists(), "A directly openable desktop entry is required")
        html = entry.read_text()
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
