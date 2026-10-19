#!/usr/bin/env python3
"""Serve only Smartify's browser assets. Python 3.9+; no package installation."""
import argparse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import ipaddress
import mimetypes
from pathlib import Path
import socket
from urllib.parse import unquote, urlsplit

PUBLIC = Path(__file__).resolve().parents[1] / "web/public"
TYPES = {".js": "text/javascript; charset=utf-8", ".css": "text/css; charset=utf-8",
         ".html": "text/html; charset=utf-8", ".webmanifest": "application/manifest+json"}


def make_server(directory, host="127.0.0.1", port=8765):
    root = Path(directory).resolve()

    class DemoHandler(BaseHTTPRequestHandler):
        def do_GET(self):
            self.serve_file()

        def do_HEAD(self):
            self.serve_file(head=True)

        def serve_file(self, head=False):
            try:
                name = unquote(urlsplit(self.path).path).lstrip("/") or "index.html"
                relative = Path(name)
                if "\\" in name or any(part.startswith(".") for part in relative.parts):
                    raise ValueError("Hidden or parent path")
                target = (root / relative).resolve()
                target.relative_to(root)
                if not target.is_file():
                    raise ValueError("No directory listing")
                data = target.read_bytes()
            except (ValueError, OSError, RuntimeError):
                self.send_error(404, "Demo file not found")
                return
            self.send_response(200)
            mime = TYPES.get(target.suffix, mimetypes.guess_type(str(target))[0] or "application/octet-stream")
            self.send_header("Content-Type", mime)
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            if not head:
                self.wfile.write(data)

        def end_headers(self):
            self.send_header("Cache-Control", "no-cache")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.send_header("Content-Security-Policy", "frame-ancestors 'none'")
            self.send_header("Referrer-Policy", "no-referrer")
            super().end_headers()

        def log_message(self, _format, *_args):
            pass

    return ThreadingHTTPServer((host, port), DemoHandler)


def lan_addresses():
    addresses = set()
    try:
        addresses.update(socket.gethostbyname_ex(socket.gethostname())[2])
    except OSError:
        pass
    try:
        # UDP connect selects a local route; no packet is sent, and no service is contacted.
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as route:
            route.connect(("192.0.2.1", 1))
            addresses.add(route.getsockname()[0])
    except OSError:
        pass
    return sorted(address for address in addresses
                  if not ipaddress.ip_address(address).is_loopback
                  and not ipaddress.ip_address(address).is_unspecified)


def main():
    parser = argparse.ArgumentParser(description="Run the private Smartify team demo. No hardware connection.")
    parser.add_argument("--lan", action="store_true", help="Allow phones on this computer's trusted local network")
    parser.add_argument("--port", type=int, default=8765, help="HTTP port (default: 8765)")
    args = parser.parse_args()
    if not 1 <= args.port <= 65535:
        parser.error("Port must be between 1 and 65535.")
    if not (PUBLIC / "index.html").is_file():
        parser.error("Missing web/public/index.html. Download and extract the complete repository ZIP.")
    try:
        server = make_server(PUBLIC, "0.0.0.0" if args.lan else "127.0.0.1", args.port)
    except OSError as error:
        parser.exit(1, f"Could not start the demo: {error}. Try --port 8766.\n")
    print(f"\nSmartify — simulated demo\nComputer: http://localhost:{args.port}/", flush=True)
    if args.lan:
        for address in lan_addresses():
            print(f"Phone (same Wi-Fi): http://{address}:{args.port}/", flush=True)
        print("LAN mode: anyone able to reach this computer's port can view these demo files.\n"
              "Use a trusted network. Keep this window open. No internet or router port forwarding is needed.\n"
              "If no phone URL appears, use this computer's Wi-Fi IPv4 address.\n"
              "HTTP phone access supports the demo; install/offline mode requires HTTPS.", flush=True)
    else:
        print("Local only. To try an iPhone or Android phone, restart with --lan.", flush=True)
    print("Stop with Ctrl+C.\n", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nSmartify demo stopped.")
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
