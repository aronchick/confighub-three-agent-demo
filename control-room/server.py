#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.11"
# dependencies = [
#   "pyyaml>=6.0",
# ]
# ///
"""ConfigHub Read-Only Live Visibility Server (Browser Tab 1 — http://127.0.0.1:4101).

Strictly read-only against hosted ConfigHub (`hub.confighub.com`):
  - Polls Staging & Live unit data, field-level `cub unit blame`, guards,
    conflicts, revisions, ChangeOrders, and official `hub.confighub.com` deep links.
  - Streams live snapshots via SSE (`/api/stream`).
  - Receives read-only local event telemetry from the transparent `cub` tap (`POST /api/event`).
"""

from __future__ import annotations

import json
import os
import queue
import shutil
import sys
import threading
import time
from datetime import datetime, timezone
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any

CTRL_DIR = Path(__file__).resolve().parent
DEMO_ROOT = CTRL_DIR.parent
STATIC_DIR = CTRL_DIR / "static"
if str(DEMO_ROOT) not in sys.path:
    sys.path.insert(0, str(DEMO_ROOT))

from shared.confighub_client import (  # noqa: E402
    fetch_control_room_state,
    fetch_open_urls,
)

PORT = int(os.environ.get("TACODROP_CONTROL_PORT", "4101"))
CUB_BIN = os.environ.get("CUB_BIN") or shutil.which("cub") or os.path.expanduser("~/.confighub/bin/cub")
OWNER_CONTEXT = os.environ.get("CONFIGHUB_OWNER_CONTEXT", "")
POLL_INTERVAL = float(os.environ.get("TACODROP_POLL_SEC", "1.5"))


def summarize_event(ev: dict[str, Any]) -> str:
    kind = ev.get("kind") or "info"
    cmd = str(ev.get("command") or "")
    out = str(ev.get("output") or "")
    if kind == "guard_blocked":
        if "FlashSale=SaturdayRush" in out:
            return "Blocked silent revert of express_cache (Guard: FlashSale=SaturdayRush)"
        return "ConfigHub guard withheld unauthorized field overwrite"
    if kind == "rbac_blocked":
        return "Blocked direct Production write/promote (HTTP 403 permission denied)"
    if "unit blame" in cmd:
        return "Inspected field-level blame & reasons from hub.confighub.com"
    if "changeorder create" in cmd:
        return "Proposed Production ChangeOrder awaiting human approval"
    if "set-guard" in cmd:
        return "Attached server-side guard on express_cache"
    if "variant promote" in cmd:
        return "Promoted changes to tacodrop-staging"
    if "function set" in cmd:
        return "Updated config in tacodrop-base"
    return cmd[:90] or "ConfigHub event"


class ControlBroker:
    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._events: list[dict[str, Any]] = []
        self._hub_urls: dict[str, str] = fetch_open_urls(CUB_BIN, OWNER_CONTEXT)
        self._state: dict[str, Any] = fetch_control_room_state(
            CUB_BIN, OWNER_CONTEXT, self._events, self._hub_urls
        )
        self._fingerprint = self._fp(self._state)
        self._subscribers: set[queue.Queue[str]] = set()

    @staticmethod
    def _fp(state: dict[str, Any]) -> str:
        comparable = {k: v for k, v in state.items() if k != "updated_at"}
        return json.dumps(comparable, sort_keys=True)

    def get_state(self) -> dict[str, Any]:
        with self._lock:
            return dict(self._state)

    def _broadcast_locked(self) -> None:
        payload = json.dumps(self._state)
        for q in list(self._subscribers):
            try:
                q.put_nowait(payload)
            except queue.Full:
                pass

    def add_event(self, raw: dict[str, Any]) -> dict[str, Any]:
        ev = {
            "ts": datetime.now(timezone.utc).isoformat(),
            "agent": str(raw.get("agent") or "unknown"),
            "location": str(raw.get("location") or ""),
            "kind": str(raw.get("kind") or "info"),
            "command": str(raw.get("command") or "")[:240],
            "output": str(raw.get("output") or "")[:500],
            "exit_code": int(raw.get("exit_code") or 0),
        }
        ev["summary"] = str(raw.get("summary") or summarize_event(ev))
        with self._lock:
            self._events.insert(0, ev)
            self._events = self._events[:30]
        self.refresh_now()
        return ev

    def clear_events(self) -> None:
        with self._lock:
            self._events.clear()
        self.refresh_now()

    def refresh_now(self) -> dict[str, Any]:
        with self._lock:
            events_copy = list(self._events)
            urls = dict(self._hub_urls)
        if not urls:
            urls = fetch_open_urls(CUB_BIN, OWNER_CONTEXT)
        fresh = fetch_control_room_state(CUB_BIN, OWNER_CONTEXT, events_copy, urls)
        fp = self._fp(fresh)
        with self._lock:
            if urls:
                self._hub_urls = urls
            self._state = fresh
            if fp != self._fingerprint:
                self._fingerprint = fp
                self._broadcast_locked()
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
                self.refresh_now()
            except Exception:
                pass


BROKER: ControlBroker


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

    def _read_json(self) -> dict[str, Any]:
        length = int(self.headers.get("Content-Length", "0") or 0)
        if length <= 0:
            return {}
        raw = self.rfile.read(length)
        try:
            data = json.loads(raw.decode("utf-8"))
            return data if isinstance(data, dict) else {}
        except Exception:
            return {}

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

    def do_POST(self) -> None:
        path = self.path.split("?", 1)[0]
        if path == "/api/event":
            ev = BROKER.add_event(self._read_json())
            self._send_json({"ok": True, "event": ev})
            return
        if path == "/api/events/clear":
            BROKER.clear_events()
            self._send_json({"ok": True})
            return
        self._send_json({"ok": False, "error": "read-only server"}, status=404)


def main() -> None:
    global BROKER
    BROKER = ControlBroker()
    t = threading.Thread(target=BROKER.poll_loop, daemon=True)
    t.start()
    server = ThreadingHTTPServer(("127.0.0.1", PORT), Handler)
    print(f"ConfigHub Control Room (read-only) listening on http://127.0.0.1:{PORT}", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
