"""Times the API's real outbound calls from inside the api container.

Each round, for every service: DNS lookup, TCP connect, TLS handshake and
time to the first response byte, measured separately. For the database:
DNS, then a fresh connection plus SELECT 1. Read-only; sends no data
beyond a plain GET. Run: python - < callcheck.py
"""
import os
import socket
import ssl
import statistics
import time
from datetime import datetime, timezone

ROUNDS = int(os.environ.get("ROUNDS", "40"))
HTTPS = [
    ("firebase-keys", "www.googleapis.com",
     "/robot/v1/metadata/x509/securetoken@system.gserviceaccount.com"),
    ("google-oauth2", "oauth2.googleapis.com", "/"),
    ("firebase-users", "identitytoolkit.googleapis.com", "/"),
    ("fcm-push", "fcm.googleapis.com", "/"),
    ("whatsapp", "graph.facebook.com", "/"),
    ("sarvam", "api.sarvam.ai", "/"),
]
ctx = ssl.create_default_context()


def ms(a, b):
    return (b - a) * 1000


def https_call(host, path):
    t0 = time.perf_counter()
    addr = socket.getaddrinfo(host, 443, socket.AF_INET, socket.SOCK_STREAM)[0][4]
    t1 = time.perf_counter()
    raw = socket.create_connection(addr, timeout=15)
    t2 = time.perf_counter()
    with ctx.wrap_socket(raw, server_hostname=host) as s:
        t3 = time.perf_counter()
        s.sendall(f"GET {path} HTTP/1.1\r\nHost: {host}\r\nConnection: close\r\n\r\n".encode())
        status = s.recv(64).split(b" ")[1].decode()
        t4 = time.perf_counter()
    return {"dns": ms(t0, t1), "tcp": ms(t1, t2), "tls": ms(t2, t3),
            "reply": ms(t3, t4), "total": ms(t0, t4), "status": status}


def db_call(url, host):
    import psycopg
    t0 = time.perf_counter()
    socket.getaddrinfo(host, 5432, socket.AF_INET, socket.SOCK_STREAM)
    t1 = time.perf_counter()
    with psycopg.connect(url, connect_timeout=15) as conn:
        t2 = time.perf_counter()
        conn.execute("SELECT 1").fetchone()
        t3 = time.perf_counter()
    return {"dns": ms(t0, t1), "connect": ms(t1, t2), "query": ms(t2, t3),
            "total": ms(t0, t3), "status": "ok"}


db_url = os.environ["DATABASE_URL"].replace("postgresql+psycopg://", "postgresql://", 1)
from urllib.parse import urlsplit  # noqa: E402
db_host = urlsplit(db_url).hostname

results = {name: [] for name, _, _ in HTTPS}
results["database"] = []
print(f"start {datetime.now(timezone.utc):%Y-%m-%d %H:%M:%S} UTC, {ROUNDS} rounds", flush=True)
for r in range(ROUNDS):
    for name, host, path in HTTPS:
        try:
            results[name].append(https_call(host, path))
        except Exception as e:  # a failure is a result too
            results[name].append({"error": f"{type(e).__name__}: {e}"})
    try:
        results["database"].append(db_call(db_url, db_host))
    except Exception as e:
        results["database"].append({"error": f"{type(e).__name__}: {e}"})
    print(f"round {r + 1}/{ROUNDS} done", flush=True)
    time.sleep(1)

print(f"\nend {datetime.now(timezone.utc):%Y-%m-%d %H:%M:%S} UTC\n")
print(f"{'service':15} {'ok':>4} {'fail':>4} {'median':>8} {'p95':>8} {'max':>8} {'>1s':>4}   slowest call, by phase (ms)")
for name, rows in results.items():
    ok = [x for x in rows if "total" in x]
    fails = [x["error"] for x in rows if "error" in x]
    totals = sorted(x["total"] for x in ok)
    if not totals:
        print(f"{name:15} {0:4} {len(fails):4}  all failed: {fails[:2]}")
        continue
    p95 = totals[min(len(totals) - 1, int(len(totals) * 0.95))]
    slow = max(ok, key=lambda x: x["total"])
    phases = " ".join(f"{k}={v:.0f}" for k, v in slow.items() if k not in ("total", "status"))
    print(f"{name:15} {len(ok):4} {len(fails):4} {statistics.median(totals):8.0f} {p95:8.0f} "
          f"{totals[-1]:8.0f} {sum(t > 1000 for t in totals):4}   {phases}")
    for f in sorted(set(fails)):
        print(f"{'':15} failure x{fails.count(f)}: {f}")
