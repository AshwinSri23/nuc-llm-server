#!/usr/bin/env python3
"""Warm OVMS's prefix cache at service start: send each saved request prefix once (max_tokens 1) so a client's first
real request reuses the cached system prompt + tool schemas instead of processing thousands of tokens cold.
Standard library only. Does nothing if no prefixes are saved.
Usage: ovms_warm.py PATH [...]   (each PATH is a JSON file or a directory of them: {"messages": [...], "tools": [...]})
"""
import datetime
import glob
import os
import json
import re
import sys
import time
import urllib.request

BASE = "http://127.0.0.1:8000/v3"


def served_model(timeout=900):
    """The served model's name, once it is loaded (the REST port answers with an empty list while loading)."""
    t0 = time.time()
    while time.time() - t0 < timeout:
        try:
            with urllib.request.urlopen(f"{BASE}/models", timeout=3) as r:
                data = json.loads(r.read()).get("data") or []
                if data:
                    return data[0]["id"]
        except Exception:  # noqa: BLE001 - server still starting
            pass
        time.sleep(2)
    return None


def refresh(text: str, model: str) -> str:
    """Agents often stamp 'Conversation started: <UTC date>' and 'Model: <name>' into their system prompt, before the
    tool schemas, so a stale date would stop the cache match early: patch both to what the client will send today."""
    today = datetime.datetime.now(datetime.timezone.utc).strftime("%A, %B %d, %Y")
    text = re.sub(r"Conversation started: [^(\n]*\(UTC, UTC\+00:00\)", f"Conversation started: {today} (UTC, UTC+00:00)", text)
    return re.sub(r"(?m)^Model: .*$", f"Model: {model}", text)


def main():
    paths = []
    for arg in sys.argv[1:]:
        paths += sorted(glob.glob(os.path.join(arg, "*.json"))) if os.path.isdir(arg) else [arg]
    if not paths:
        return 0                                     # nothing saved to warm
    model = served_model()
    if not model:
        print("ovms_warm: server not ready, skipping", flush=True)
        return 0                                     # never fail the service because of warm-up
    for path in paths:
        req = json.load(open(path))
        for m in req["messages"]:
            if m.get("role") == "system":
                m["content"] = refresh(m["content"], model)
        body = {"model": model, "messages": req["messages"], "max_tokens": 1, "temperature": 0, "stream": False,
                "chat_template_kwargs": {"enable_thinking": False}}
        if req.get("tools"):
            body["tools"] = req["tools"]
        t0 = time.time()
        try:
            urllib.request.urlopen(urllib.request.Request(f"{BASE}/chat/completions", data=json.dumps(body).encode(),
                                   headers={"Content-Type": "application/json"}), timeout=600).read()
            print(f"ovms_warm: {path} warmed in {time.time() - t0:.1f} s", flush=True)
        except Exception as e:  # noqa: BLE001
            print(f"ovms_warm: {path} failed: {e}", flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
