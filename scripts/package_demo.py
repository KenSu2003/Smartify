#!/usr/bin/env python3
"""Rebuild the checked-in portable HTML and atomic offline cache. No dependencies."""
import base64
import hashlib
import html
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
PUBLIC = ROOT / "web/public"


def data_uri(path):
    mime = {".png": "image/png", ".jpg": "image/jpeg"}[path.suffix]
    return f"data:{mime};base64," + base64.b64encode(path.read_bytes()).decode("ascii")


def build():
    assets = sorted(p.relative_to(PUBLIC).as_posix() for p in PUBLIC.rglob("*")
                    if p.is_file() and p.name != "sw.js" and not p.name.startswith("."))
    template = (ROOT / "web/sw.template.js").read_text(encoding="utf-8")
    digest = hashlib.sha256(template.encode())
    for asset in assets:
        digest.update(asset.encode() + b"\0" + (PUBLIC / asset).read_bytes())
    version = digest.hexdigest()[:16]
    worker = template.replace("__BUILD_HASH__", version).replace("__ASSET_LIST__", json.dumps(assets))
    (PUBLIC / "sw.js").write_bytes(worker.encode("utf-8"))

    page = (PUBLIC / "index.html").read_text(encoding="utf-8")
    page = re.sub(r'\s*<link rel="manifest"[^>]+>', '', page)
    page = re.sub(r'<link rel="stylesheet" href="([^"]+)">',
                  lambda m: '<style>' + (PUBLIC / m[1]).read_text(encoding="utf-8") + '</style>', page)
    hashes = []

    def inline_script(match):
        script = (PUBLIC / match[1]).read_text(encoding="utf-8")
        if match[1] == "prototype.js":
            script = script.replace("assets/prototype-oct14.jpg", data_uri(PUBLIC / "assets/prototype-oct14.jpg"))
        if "</script" in script.lower():
            raise ValueError("Inline script contains a closing HTML tag")
        hashes.append("'sha256-" + base64.b64encode(hashlib.sha256(script.encode()).digest()).decode("ascii") + "'")
        return '<script>' + script + '</script>'

    page = re.sub(r'<script src="([^"]+)" defer></script>', inline_script, page)
    page = re.sub(r'href="(assets/[^\"]+\.png)"', lambda m: 'href="' + data_uri(PUBLIC / m[1]) + '"', page)
    csp = "default-src 'none'; script-src " + " ".join(hashes) + "; style-src 'unsafe-inline'; img-src data:; base-uri 'none'; object-src 'none'; form-action 'none'"
    page = re.sub(r'(<meta http-equiv="Content-Security-Policy" content=")[^"]+(">)',
                  lambda m: m[1] + html.escape(csp, quote=True) + m[2], page)
    output = ROOT / "web/Smartify-Demo.html"
    # Bytes preserve LF and the exact UTF-8 input to the CSP hashes on Windows too.
    output.write_bytes(page.encode("utf-8"))
    print(f"Built web/Smartify-Demo.html ({output.stat().st_size:,} bytes); offline revision {version}")


if __name__ == "__main__":
    build()
