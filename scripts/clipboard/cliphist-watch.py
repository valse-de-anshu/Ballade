#!/usr/bin/env python3
"""
Smart Wayland clipboard watcher for cliphist.
Replaces separate text/image wl-paste watchers to:
1. Capture images cleanly without storing browser <meta><img ...> HTML noise.
2. Capture copied files (text/uri-list) reliably even when text/plain is absent.
3. Block binary/corrupted/non-UTF-8 text from appearing in cliphist.
"""

import hashlib
import json
import os
import re
import subprocess
import sys

QS_CONFIG = os.environ.get("qsConfig") or "ballade"
HASH_CACHE_PATH = os.path.expanduser("~/.cache/cliphist/img_hashes.json")

IMAGE_PRIORITY = [
    "image/png",
    "image/jpeg",
    "image/jpg",
    "image/webp",
    "image/gif",
    "image/bmp",
    "image/tiff",
    "image/avif",
]

TEXT_PRIORITY = [
    "text/plain;charset=utf-8",
    "text/plain",
    "UTF8_STRING",
    "TEXT",
    "STRING",
]


def run_cmd(cmd, input_bytes=None, timeout=3):
    return subprocess.run(
        cmd,
        input=input_bytes,
        capture_output=True,
        timeout=timeout,
    )


def get_mime_types():
    res = run_cmd(["wl-paste", "--list-types"])
    if res.returncode != 0:
        return []
    return [line.strip() for line in res.stdout.decode("utf-8", errors="ignore").splitlines() if line.strip()]


def notify_quickshell():
    try:
        subprocess.Popen(
            ["qs", "-c", QS_CONFIG, "ipc", "call", "cliphistService", "update"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    except Exception:
        pass


def store_bytes(data: bytes):
    if not data:
        return
    res = run_cmd(["cliphist", "store"], input_bytes=data, timeout=5)
    if res.returncode == 0:
        notify_quickshell()


def dedupe_and_store_image(data: bytes):
    if not data:
        return
    img_hash = hashlib.sha256(data).hexdigest()
    hashes = {}
    try:
        if os.path.exists(HASH_CACHE_PATH):
            with open(HASH_CACHE_PATH, "r") as f:
                hashes = json.load(f)
    except Exception:
        hashes = {}

    old_entry = hashes.get(img_hash)
    if old_entry:
        # Delete the previous copy so the image moves to the top instead of duplicating
        run_cmd(["cliphist", "delete"], input_bytes=(old_entry + "\n").encode("utf-8"), timeout=3)

    res = run_cmd(["cliphist", "store"], input_bytes=data, timeout=5)
    if res.returncode == 0:
        # Record the newly created top entry for future deduplication
        list_res = run_cmd(["cliphist", "list"], timeout=3)
        if list_res.returncode == 0 and list_res.stdout:
            first_line = list_res.stdout.decode("utf-8", errors="ignore").splitlines()[0].strip()
            if first_line:
                hashes[img_hash] = first_line
                # Keep cache bounded to recent 200 images
                if len(hashes) > 200:
                    for k in list(hashes.keys())[:-200]:
                        hashes.pop(k, None)
                try:
                    os.makedirs(os.path.dirname(HASH_CACHE_PATH), exist_ok=True)
                    with open(HASH_CACHE_PATH, "w") as f:
                        json.dump(hashes, f)
                except Exception:
                    pass
        notify_quickshell()


def is_clean_text(data: bytes) -> bool:
    if not data or b"\x00" in data:
        return False
    try:
        text = data.decode("utf-8")
    except UnicodeDecodeError:
        return False

    if not text.strip():
        return False

    # Reject browser HTML image-copy artifacts or raw base64 data URIs
    stripped = text.lstrip()
    if stripped.startswith("<meta http-equiv=\"content-type\"") and "<img " in stripped[:400]:
        return False
    if re.match(r"^data:image/[a-zA-Z0-9+.-]+;base64,", stripped):
        return False

    # Reject binary control characters (allow \t, \n, \r)
    ctrl_count = sum(1 for ch in text[:4096] if (ord(ch) < 32 and ch not in "\t\n\r") or ord(ch) == 127)
    if ctrl_count > 0:
        return False

    return True


def main():
    types = get_mime_types()
    if not types:
        return

    # If this came from our own cliphist-serve.py, only bump real file URIs or binary images
    is_internal = "application/x-ballade-cliphist-internal" in types
    if is_internal and "text/uri-list" in types:
        uri_res = run_cmd(["wl-paste", "--no-newline", "--type", "text/uri-list"], timeout=3)
        if uri_res.returncode == 0 and uri_res.stdout:
            uri_text = uri_res.stdout.decode("utf-8", errors="ignore").strip()
            # If it's a real user file (not our /tmp decoded cache), bump the file URI entry
            if uri_text and "/tmp/quickshell/media/cliphist/" not in uri_text and is_clean_text(uri_res.stdout):
                store_bytes(uri_res.stdout)
                return

    # 1. Image data takes priority over HTML/metadata wrappers
    chosen_img = None
    for candidate in IMAGE_PRIORITY:
        if candidate in types:
            chosen_img = candidate
            break
    if not chosen_img:
        for t in types:
            if t.startswith("image/") and t != "image/svg+xml":
                chosen_img = t
                break

    if chosen_img:
        res = run_cmd(["wl-paste", "--type", chosen_img], timeout=8)
        if res.returncode == 0 and res.stdout:
            dedupe_and_store_image(res.stdout)
        return

    # 2. Copied file(s) from file managers (Dolphin, Nautilus, Thunar, etc.)
    if "text/uri-list" in types:
        res = run_cmd(["wl-paste", "--no-newline", "--type", "text/uri-list"], timeout=3)
        if res.returncode == 0 and is_clean_text(res.stdout):
            store_bytes(res.stdout)
            return

    # 3. Plain text (skip raw text/html if no plain text is offered)
    chosen_text = None
    for candidate in TEXT_PRIORITY:
        if candidate in types:
            chosen_text = candidate
            break

    if chosen_text:
        res = run_cmd(["wl-paste", "--no-newline", "--type", chosen_text], timeout=3)
        if res.returncode == 0 and is_clean_text(res.stdout):
            store_bytes(res.stdout)


if __name__ == "__main__":
    main()
