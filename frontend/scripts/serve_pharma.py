"""Local development server for the Maneeo Pharmacy frontend.

Serves frontend/dist-pharma/ with the same SPA fallbacks and CSP headers as
frontend/nginx.conf, and proxies /api/ and /health/ to the local pharma API.

Uses only the Python standard library.

Usage:
  python -I frontend/scripts/serve_pharma.py --port 8095 --api http://127.0.0.1:8091
"""

from __future__ import annotations

import argparse
import http.client
import json
import mimetypes
import re
import sys
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

SITE = Path(__file__).resolve().parents[1]
DEFAULT_DIST = SITE / "dist-pharma"

BASE_CSP = (
    "default-src 'self'; "
    "img-src 'self' data: blob:; "
    "style-src 'self'; "
    "script-src 'self'; "
    "font-src 'self'; "
    "connect-src 'self'; "
    "frame-ancestors 'none'; "
    "base-uri 'self'; "
    "form-action 'self'"
)

APP_CSP_BASE = (
    "default-src 'self'; "
    "img-src 'self' data: blob:; "
    "style-src 'self'; "
    "script-src 'self' https://www.google.com/recaptcha/ https://www.gstatic.com/recaptcha/; "
    "font-src 'self'; "
    "frame-src https://www.google.com/recaptcha/ https://recaptcha.google.com/recaptcha/ https://maneeo-848b2.firebaseapp.com; "
    "connect-src 'self' https://identitytoolkit.googleapis.com https://securetoken.googleapis.com https://www.google.com/recaptcha/{extra_connect}; "
    "frame-ancestors 'none'; "
    "base-uri 'self'; "
    "form-action 'self'"
)

HOP_BY_HOP = frozenset(
    {
        "connection",
        "keep-alive",
        "proxy-authenticate",
        "proxy-authorization",
        "te",
        "trailers",
        "transfer-encoding",
        "upgrade",
    }
)

mimetypes.add_type("text/javascript; charset=utf-8", ".js")
mimetypes.add_type("text/javascript; charset=utf-8", ".mjs")
mimetypes.add_type("text/css; charset=utf-8", ".css")
mimetypes.add_type("image/svg+xml", ".svg")
mimetypes.add_type("font/woff2", ".woff2")


def detect_emulator_origin(dist_dir: Path) -> str:
    app_html = dist_dir / "app" / "index.html"
    if not app_html.is_file():
        return ""
    text = app_html.read_text(encoding="utf-8", errors="ignore")
    m = re.search(
        r'<script[^>]*id="firebase-config"[^>]*>(.*?)</script>',
        text,
        re.DOTALL | re.IGNORECASE,
    )
    if not m:
        return ""
    try:
        cfg = json.loads(m.group(1))
    except json.JSONDecodeError:
        return ""
    emu = str(cfg.get("emulator", "")).strip()
    if not emu:
        return ""
    parsed = urllib.parse.urlparse(emu)
    if parsed.scheme in ("http", "https") and parsed.netloc:
        return f"{parsed.scheme}://{parsed.netloc}"
    return ""


def make_handler(dist_dir: Path, api_url: str) -> type[BaseHTTPRequestHandler]:
    parsed_api = urllib.parse.urlparse(api_url)
    api_host = parsed_api.hostname or "127.0.0.1"
    api_port = parsed_api.port or (443 if parsed_api.scheme == "https" else 80)
    api_is_https = parsed_api.scheme == "https"
    dist_resolved = dist_dir.resolve()

    class PharmaHandler(BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def log_message(self, fmt: str, *args: object) -> None:
            sys.stdout.write(f"[serve_pharma] {self.address_string()} {fmt % args}\n")
            sys.stdout.flush()

        def _is_proxy_path(self, path: str) -> bool:
            return path == "/api" or path.startswith("/api/") or path == "/health" or path.startswith("/health/")

        def _proxy(self) -> None:
            length = int(self.headers.get("Content-Length", "0") or "0")
            body = self.rfile.read(length) if length > 0 else None

            out_headers: dict[str, str] = {}
            for k, v in self.headers.items():
                lk = k.lower()
                if lk in HOP_BY_HOP or lk == "host":
                    continue
                out_headers[k] = v
            out_headers["Host"] = f"{api_host}:{api_port}"
            out_headers["X-Forwarded-Proto"] = "http"

            conn_cls = http.client.HTTPSConnection if api_is_https else http.client.HTTPConnection
            conn = conn_cls(api_host, api_port, timeout=30)
            try:
                conn.request(self.command, self.path, body=body, headers=out_headers)
                resp = conn.getresponse()
                data = resp.read()
                self.send_response(resp.status, resp.reason)
                for k, v in resp.getheaders():
                    lk = k.lower()
                    if lk in HOP_BY_HOP or lk == "content-length":
                        continue
                    self.send_header(k, v)
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                if self.command != "HEAD":
                    self.wfile.write(data)
            except OSError as exc:
                msg = json.dumps({"error": {"code": "bad_gateway", "message": str(exc)}}).encode("utf-8")
                self.send_response(502)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(msg)))
                self.end_headers()
                if self.command != "HEAD":
                    self.wfile.write(msg)
            finally:
                conn.close()

        def _security_headers(self, url_path: str) -> None:
            self.send_header("X-Content-Type-Options", "nosniff")
            self.send_header("Referrer-Policy", "strict-origin-when-cross-origin")
            self.send_header("X-Frame-Options", "DENY")
            self.send_header("Permissions-Policy", "camera=(), microphone=(), geolocation=()")
            if url_path.startswith("/app/"):
                emu = detect_emulator_origin(dist_resolved)
                extra = f" {emu}" if emu else ""
                self.send_header("Content-Security-Policy", APP_CSP_BASE.format(extra_connect=extra))
            else:
                self.send_header("Content-Security-Policy", BASE_CSP)
            if url_path.startswith("/vendor/") or url_path.startswith("/fonts/"):
                self.send_header("Cache-Control", "public, max-age=31536000, immutable")
            else:
                self.send_header("Cache-Control", "no-cache")

        def _safe_file(self, url_path: str) -> Path | None:
            rel = urllib.parse.unquote(url_path.lstrip("/"))
            if not rel:
                return None
            candidate = (dist_resolved / rel).resolve()
            try:
                candidate.relative_to(dist_resolved)
            except ValueError:
                return None
            if candidate.is_file():
                return candidate
            return None

        def _serve_file(self, file_path: Path, status: int, url_path: str) -> None:
            data = file_path.read_bytes()
            ctype, _ = mimetypes.guess_type(str(file_path))
            if not ctype:
                ctype = "application/octet-stream"
            elif ctype.startswith("text/") and "charset=" not in ctype:
                ctype = f"{ctype}; charset=utf-8"
            self.send_response(status)
            self.send_header("Content-Type", ctype)
            self.send_header("Content-Length", str(len(data)))
            self._security_headers(url_path)
            self.end_headers()
            if self.command != "HEAD":
                self.wfile.write(data)

        def _serve_static(self) -> None:
            split = urllib.parse.urlsplit(self.path)
            url_path = split.path
            qs = f"?{split.query}" if split.query else ""

            if url_path == "/app":
                self.send_response(301)
                self.send_header("Location", f"/app/{qs}")
                self.send_header("Content-Length", "0")
                self._security_headers(url_path)
                self.end_headers()
                return

            if url_path == "/":
                target = dist_resolved / "index.html"
                if target.is_file():
                    self._serve_file(target, 200, url_path)
                    return
            elif url_path.startswith("/app/"):
                target = self._safe_file(url_path) or (dist_resolved / "app" / "index.html")
                if target.is_file():
                    self._serve_file(target, 200, url_path)
                    return
            elif url_path.startswith("/p/"):
                target = self._safe_file(url_path) or (dist_resolved / "p" / "index.html")
                if target.is_file():
                    self._serve_file(target, 200, url_path)
                    return
            else:
                target = self._safe_file(url_path)
                if target is not None:
                    self._serve_file(target, 200, url_path)
                    return

            not_found = dist_resolved / "404.html"
            if not_found.is_file():
                self._serve_file(not_found, 404, url_path)
            else:
                body = b"404 Not Found\n"
                self.send_response(404)
                self.send_header("Content-Type", "text/plain; charset=utf-8")
                self.send_header("Content-Length", str(len(body)))
                self._security_headers(url_path)
                self.end_headers()
                if self.command != "HEAD":
                    self.wfile.write(body)

        def _dispatch(self) -> None:
            url_path = urllib.parse.urlsplit(self.path).path
            if self._is_proxy_path(url_path):
                self._proxy()
            elif self.command in ("GET", "HEAD"):
                self._serve_static()
            else:
                self.send_response(405)
                self.send_header("Content-Length", "0")
                self.end_headers()

        def do_GET(self) -> None:
            self._dispatch()

        def do_HEAD(self) -> None:
            self._dispatch()

        def do_POST(self) -> None:
            self._dispatch()

        def do_PUT(self) -> None:
            self._dispatch()

        def do_PATCH(self) -> None:
            self._dispatch()

        def do_DELETE(self) -> None:
            self._dispatch()

        def do_OPTIONS(self) -> None:
            self._dispatch()

    return PharmaHandler


def main() -> int:
    parser = argparse.ArgumentParser(description="Serve Maneeo Pharmacy frontend with API proxy.")
    parser.add_argument("--host", default="127.0.0.1", help="bind address (default: 127.0.0.1)")
    parser.add_argument("--port", type=int, default=8095, help="listen port (default: 8095)")
    parser.add_argument("--api", default="http://127.0.0.1:8091", help="pharma API base URL")
    parser.add_argument("--dir", type=Path, default=DEFAULT_DIST, help="built dist-pharma directory")
    args = parser.parse_args()

    if not args.dir.is_dir():
        print(f"error: {args.dir} does not exist; run build.py --only pharma first", file=sys.stderr)
        return 1

    server = ThreadingHTTPServer((args.host, args.port), make_handler(args.dir, args.api))
    print(f"serving {args.dir} on http://{args.host}:{args.port} (proxy /api -> {args.api})", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
