"""Run the real handler only against disposable fixtures, never the local demo."""
import http.client
import importlib.util
from pathlib import Path
import tempfile
import threading
import unittest

ROOT = Path(__file__).resolve().parents[2]


class ServerTests(unittest.TestCase):
    def setUp(self):
        script = ROOT / "scripts/run_demo.py"
        self.assertTrue(script.exists(), "The portable local launcher is required")
        spec = importlib.util.spec_from_file_location("smartify_server", script)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        root = Path(self.temp.name) / "public"
        root.mkdir()
        (root / "index.html").write_text("<h1>Disposable server fixture</h1>")
        (root / "script.js").write_text("'use strict';")
        (root / "manifest.webmanifest").write_text('{}')
        (root / ".hidden").write_text("private")
        (root / "folder").mkdir()
        (root.parent / "secret.txt").write_text("outside-document-root")
        (root / "escape.txt").symlink_to(root.parent / "secret.txt")
        self.server = module.make_server(root, "127.0.0.1", 0)
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()
        self.addCleanup(self.stop)

    def stop(self):
        self.server.shutdown()
        self.server.server_close()
        self.thread.join()

    def request(self, path, method="GET"):
        conn = http.client.HTTPConnection(*self.server.server_address, timeout=3)
        try:
            conn.request(method, path)
            response = conn.getresponse()
            return response.status, dict(response.getheaders()), response.read()
        finally:
            conn.close()

    def test_serves_entry_and_javascript_with_no_cache_and_correct_types(self):
        status, headers, body = self.request("/")
        self.assertEqual(status, 200)
        self.assertIn(b"Disposable server fixture", body)
        self.assertEqual(headers["Cache-Control"], "no-cache")
        self.assertEqual(headers["X-Content-Type-Options"], "nosniff")
        self.assertIn("frame-ancestors 'none'", headers["Content-Security-Policy"])
        self.assertEqual(self.request("/script.js")[1]["Content-Type"], "text/javascript; charset=utf-8")
        self.assertEqual(self.request("/manifest.webmanifest")[1]["Content-Type"], "application/manifest+json")
        self.assertEqual(self.request("/index.html", "HEAD")[2], b"")

    def test_does_not_serve_repository_files_directories_or_symlink_escapes(self):
        for path in ["/../secret.txt", "/%2e%2e/secret.txt", "/escape.txt", "/.hidden", "/folder/", "/.git/config", "/bad%00name"]:
            with self.subTest(path=path):
                status, _, body = self.request(path)
                self.assertEqual(status, 404)
                self.assertNotIn(b"outside-document-root", body)

    def test_missing_asset_returns_404_instead_of_html_and_writes_are_rejected(self):
        self.assertEqual(self.request("/missing.js")[0], 404)
        self.assertEqual(self.request("/index.html", "POST")[0], 501)


if __name__ == "__main__":
    unittest.main()
