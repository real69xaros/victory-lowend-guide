#!/usr/bin/env python3
"""VIctory launcher report relay (Python standard library only).

The launcher sends a session report here (a short text and the report zip); the relay forwards it to the
developer's Discord channel. The Discord webhook is read from the environment (DISCORD_WEBHOOK, kept in a
chmod-600 env file on the host), never from the launcher or the repository: Discord deletes webhooks it finds
in public code, and anyone who can read one can post to or wipe the channel.

Accepted: POST /report, multipart form, text field `content` (at most 1,900 characters, starting with
"**Launcher ") and one file field `report` (a .zip, at most 8 MB). Mentions are off. At most REPORTS_PER_HOUR
reports per client address per hour (the address Cloudflare gives in CF-Connecting-IP). GET / answers "up".

Each report accepted is also kept in REPORTS_DIR (if set): <time>-<n>.txt (the summary) and .zip, the newest
KEEP_REPORTS of them (500 unless set), so the reports can be read on the host as well as in Discord.

    DISCORD_WEBHOOK=https://discord.com/api/webhooks/... RELAY_PORT=30480 python3 relay.py
"""

import email.parser
import email.policy
import json
import os
import re
import threading
import time
import urllib.error
import urllib.request
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

MAX_ZIP = 8 * 1024 * 1024
MAX_TEXT = 1900
REPORTS_PER_HOUR = 6
WEBHOOK = os.environ.get("DISCORD_WEBHOOK", "")
PORT = int(os.environ.get("RELAY_PORT", "30480"))
BIND = os.environ.get("RELAY_BIND", "0.0.0.0")
REPORTS_DIR = os.environ.get("REPORTS_DIR", "")
KEEP_REPORTS = int(os.environ.get("KEEP_REPORTS", "500"))

_seen = {}
_lock = threading.Lock()


def limited(ip):
    now = time.time()
    with _lock:
        times = [t for t in _seen.get(ip, []) if now - t < 3600]
        if len(times) >= REPORTS_PER_HOUR:
            _seen[ip] = times
            return True
        times.append(now)
        _seen[ip] = times
        if len(_seen) > 5000:
            _seen.clear()
        return False


def parse_form(content_type, body):
    """The fields of a multipart form: name -> (filename or None, bytes)."""
    msg = email.parser.BytesParser(policy=email.policy.HTTP).parsebytes(
        b"Content-Type: " + content_type.encode("latin-1") + b"\r\n\r\n" + body
    )
    if not msg.is_multipart():
        return None
    fields = {}
    for part in msg.iter_parts():
        name = part.get_param("name", header="content-disposition")
        if name:
            fields[name] = (part.get_filename(), part.get_payload(decode=True) or b"")
    return fields


_kept = [0]


def keep(content, filename, data):
    """The report into REPORTS_DIR, the oldest let go past KEEP_REPORTS. Failures only logged."""
    if not REPORTS_DIR:
        return
    try:
        os.makedirs(REPORTS_DIR, exist_ok=True)
        with _lock:
            _kept[0] += 1
            stem = time.strftime("%Y%m%d-%H%M%S") + f"-{_kept[0] % 1000:03d}"
        with open(os.path.join(REPORTS_DIR, stem + ".txt"), "w", encoding="utf-8") as f:
            f.write(f"{content}\n{filename}\n")
        with open(os.path.join(REPORTS_DIR, stem + ".zip"), "wb") as f:
            f.write(data)
        stems = sorted({n[:-4] for n in os.listdir(REPORTS_DIR) if n.endswith((".txt", ".zip"))})
        for old in stems[:-KEEP_REPORTS] if KEEP_REPORTS > 0 else []:
            for ext in (".txt", ".zip"):
                try:
                    os.remove(os.path.join(REPORTS_DIR, old + ext))
                except OSError:
                    pass
    except OSError as e:
        print("could not keep a report:", e, flush=True)


def forward(content, filename, data):
    boundary = uuid.uuid4().hex
    payload = json.dumps({"content": content, "username": "VIctory reports", "allowed_mentions": {"parse": []}})
    body = (
        f'--{boundary}\r\nContent-Disposition: form-data; name="payload_json"\r\n'
        f"Content-Type: application/json\r\n\r\n{payload}\r\n"
        f'--{boundary}\r\nContent-Disposition: form-data; name="files[0]"; filename="{filename}"\r\n'
        f"Content-Type: application/zip\r\n\r\n"
    ).encode() + data + f"\r\n--{boundary}--\r\n".encode()
    req = urllib.request.Request(
        WEBHOOK,
        data=body,
        method="POST",
        headers={"Content-Type": f"multipart/form-data; boundary={boundary}", "User-Agent": "victory-report-relay"},
    )
    try:
        with urllib.request.urlopen(req, timeout=60) as resp:
            return resp.status
    except urllib.error.HTTPError as e:
        return e.code
    except Exception:
        return 0


class Handler(BaseHTTPRequestHandler):
    server_version = "victory-report-relay"

    def answer(self, code, text):
        data = (text + "\n").encode()
        self.send_response(code)
        self.send_header("Content-Type", "text/plain")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, fmt, *args):
        # One line per request, without the client's address.
        print(time.strftime("%Y-%m-%d %H:%M:%S"), fmt % args, flush=True)

    def do_GET(self):
        if self.path == "/":
            self.answer(200, "VIctory report relay: up")
        else:
            self.answer(404, "not found")

    def do_POST(self):
        if self.path != "/report":
            return self.answer(404, "not found")
        if not WEBHOOK:
            return self.answer(503, "relay not set up (no DISCORD_WEBHOOK)")
        try:
            length = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            return self.answer(400, "bad length")
        if length <= 0 or length > MAX_ZIP + 64 * 1024:
            return self.answer(413, "too large")
        ip = self.headers.get("CF-Connecting-IP") or self.client_address[0]
        if limited(ip):
            return self.answer(429, "too many reports, try later")
        body = self.rfile.read(length)
        ctype = self.headers.get("Content-Type", "")
        if not ctype.startswith("multipart/form-data"):
            return self.answer(400, "expected a form")
        try:
            fields = parse_form(ctype, body)
        except Exception:
            fields = None
        if not fields:
            return self.answer(400, "expected a form")
        content = (fields.get("content", (None, b""))[1]).decode("utf-8", "replace")
        filename, data = fields.get("report", (None, b""))
        if not content.startswith("**Launcher ") or len(content) > MAX_TEXT:
            return self.answer(400, "not a report")
        if not filename or not filename.lower().endswith(".zip") or len(data) > MAX_ZIP or data[:2] != b"PK":
            return self.answer(400, "expected a .zip report")
        filename = re.sub(r"[^\w.\-]", "_", filename)
        keep(content, filename, data)
        status = forward(content, filename, data)
        if 200 <= status < 300:
            return self.answer(200, "sent")
        return self.answer(502, f"discord said {status}")


if __name__ == "__main__":
    print(f"report relay on {BIND}:{PORT}, webhook {'set' if WEBHOOK else 'MISSING'}", flush=True)
    ThreadingHTTPServer((BIND, PORT), Handler).serve_forever()
