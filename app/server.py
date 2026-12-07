#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.11"
# dependencies = [
#   "pyyaml>=6.0",
# ]
# ///
"""TacoDrop™ Standalone Storefront Server (one port per environment).

Run two independent instances on separate ports:
  Staging:    uv run app/server.py --env staging --port 4100
  Production: uv run app/server.py --env live    --port 4102

Polls real hosted ConfigHub (`hub.confighub.com`) for that environment's unit
(`tacodrop-staging/app` or `tacodrop-live/app`) and streams live updates via SSE.
"""

from __future__ import annotations

import argparse
import json
import os
import queue
import shutil
import sys
import threading
import time
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any

APP_DIR = Path(__file__).resolve().parent
DEMO_ROOT = APP_DIR.parent
STATIC_DIR = APP_DIR / "static"
if str(DEMO_ROOT) not in sys.path:
    sys.path.insert(0, str(DEMO_ROOT))

from shared.confighub_client import fetch_single_env_state  # noqa: E402

CUB_BIN = os.environ.get("CUB_BIN") or shutil.which("cub") or os.path.expanduser("~/.confighub/bin/cub")
OWNER_CONTEXT = os.environ.get("CONFIGHUB_OWNER_CONTEXT", "")
POLL_INTERVAL = float(os.environ.get("TACODROP_POLL_SEC", "1.5"))


class StateBroker:
    def __init__(self, env_name: str, port: int) -> None:
        self._env_name = env_name
        self._port = port
        self._lock = threading.Lock()
        self._state: dict[str, Any] = fetch_single_env_state(CUB_BIN, OWNER_CONTEXT, env_name, port)
        self._fingerprint = self._fp(self._state)
        self._subscribers: set[queue.Queue[str]] = set()

    @staticmethod
    def _fp(state: dict[str, Any]) -> str:
        comparable = {k: v for k, v in state.items() if k != "updated_at"}
        return json.dumps(comparable, sort_keys=True)

    def get_state(self) -> dict[str, Any]:
        with self._lock:
            return dict(self._state)

    def subscribe(self) -> queue.Queue[str]:
        q: queue.Queue[str] = queue.Queue(maxsize=16)
        with self._lock:
            self._subscribers.add(q)
            q.put_nowait(json.dumps(self._state))
        return q

    def unsubscribe(self, q: queue.Queue[str]) -> None:
        with self._lock:
            self._subscribers.discard(q)

    def poll_loop(self) -> None:
        while True:
            time.sleep(POLL_INTERVAL)
            try:
                fresh = fetch_single_env_state(CUB_BIN, OWNER_CONTEXT, self._env_name, self._port)
                fp = self._fp(fresh)
                with self._lock:
                    self._state = fresh
                    if fp != self._fingerprint:
                        self._fingerprint = fp
                        payload = json.dumps(fresh)
                        for q in list(self._subscribers):
                            try:
                                q.put_nowait(payload)
                            except queue.Full:
                                pass
            except Exception:
                pass


BROKER: StateBroker


class Handler(SimpleHTTPRequestHandler):
    def __init__(self, *args: Any, **kwargs: Any) -> None:
        super().__init__(*args, directory=str(STATIC_DIR), **kwargs)

    def log_message(self, fmt: str, *args: Any) -> None:
        pass

    def _send_json(self, payload: Any, status: int = 200) -> None:
        body = json.dumps(payload).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self) -> None:
        path = self.path.split("?", 1)[0]
        if path == "/healthz":
            self.send_response(200)
            self.send_header("Content-Type", "text/plain; charset=utf-8")
            self.end_headers()
            self.wfile.write(b"ok\n")
            return
        if path == "/api/state":
            self._send_json(BROKER.get_state())
            return
        if path == "/api/stream":
            self.send_response(200)
            self.send_header("Content-Type", "text/event-stream")
            self.send_header("Cache-Control", "no-cache")
            self.send_header("Connection", "keep-alive")
            self.end_headers()
            q = BROKER.subscribe()
            try:
                while True:
                    try:
                        data = q.get(timeout=15.0)
                        msg = f"data: {data}\n\n".encode("utf-8")
                    except queue.Empty:
                        msg = b": keepalive\n\n"
                    self.wfile.write(msg)
                    self.wfile.flush()
            except (BrokenPipeError, ConnectionResetError, OSError):
                pass
            finally:
                BROKER.unsubscribe(q)
            return
        if path == "/":
            self.path = "/index.html"
        super().do_GET()


def main() -> None:
    parser = argparse.ArgumentParser(description="TacoDrop™ live ConfigHub storefront")
    parser.add_argument("--env", choices=["staging", "live"], default=os.environ.get("TACODROP_ENV", "staging"))
    parser.add_argument("--port", type=int, default=int(os.environ.get("TACODROP_PORT", "4100")))
    args = parser.parse_args()

    global BROKER
    BROKER = StateBroker(args.env, args.port)
    t = threading.Thread(target=BROKER.poll_loop, daemon=True)
    t.start()
    server = ThreadingHTTPServer(("127.0.0.1", args.port), Handler)
    label = "PRODUCTION" if args.env == "live" else "STAGING"
    print(f"TacoDrop™ ({label}) listening on http://127.0.0.1:{args.port}", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
