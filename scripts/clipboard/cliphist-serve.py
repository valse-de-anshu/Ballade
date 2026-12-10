#!/usr/bin/env python3
"""
Multi-MIME Wayland clipboard owner using GTK4.
Serves image/png + text/uri-list + x-special/gnome-copied-files + text/plain
simultaneously so pasting works in browsers, file managers, terminals, and GUI apps.
"""

import argparse
import os
import signal
import subprocess
import sys
import urllib.parse

import gi
gi.require_version("Gtk", "4.0")
from gi.repository import Gtk, Gdk, GLib

PID_FILE = "/tmp/qs-cliphist-serve.pid"
READY_FILE = "/tmp/qs-cliphist-serve.ready"
IMAGE_EXTS = {".png", ".jpg", ".jpeg", ".webp", ".gif", ".bmp", ".svg", ".avif", ".tiff", ".tif", ".ico"}


def kill_previous():
    try:
        if os.path.exists(PID_FILE):
            with open(PID_FILE, "r") as f:
                old_pid = int(f.read().strip())
            if old_pid != os.getpid():
                os.kill(old_pid, signal.SIGTERM)
    except Exception:
        pass


def to_file_uri(path: str) -> str:
    return "file://" + urllib.parse.quote(os.path.abspath(path), safe="/")


def read_png_bytes(path: str) -> bytes | None:
    ext = os.path.splitext(path)[1].lower()
    if ext == ".png":
        try:
            with open(path, "rb") as f:
                data = f.read()
            if data.startswith(b"\x89PNG\r\n\x1a\n"):
                return data
        except Exception:
            pass

    for tool in ("magick", "convert"):
        try:
            res = subprocess.run([tool, path, "png:-"], capture_output=True, timeout=5)
            if res.returncode == 0 and res.stdout.startswith(b"\x89PNG\r\n\x1a\n"):
                return res.stdout
        except Exception:
            continue

    # Fallback: return raw file bytes if already an image
    try:
        with open(path, "rb") as f:
            return f.read()
    except Exception:
        return None


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--ready-token", default="")
    parser.add_argument("--files", nargs="+", required=True)
    args = parser.parse_args()

    valid_files = [os.path.abspath(p) for p in args.files if os.path.exists(p)]
    if not valid_files:
        sys.exit(1)

    kill_previous()
    try:
        os.remove(READY_FILE)
    except FileNotFoundError:
        pass

    with open(PID_FILE, "w") as f:
        f.write(str(os.getpid()))

    signal.signal(signal.SIGTERM, lambda *a: sys.exit(0))
    signal.signal(signal.SIGINT, lambda *a: sys.exit(0))

    Gtk.init()
    display = Gdk.Display.get_default()
    if not display:
        sys.exit(1)
    cb = display.get_clipboard()

    providers = []

    # 1. If primary file is an image, provide image/png for browsers & image editors
    first_file = valid_files[0]
    is_image = os.path.isfile(first_file) and os.path.splitext(first_file)[1].lower() in IMAGE_EXTS
    if is_image:
        png_bytes = read_png_bytes(first_file)
        if png_bytes:
            providers.append(Gdk.ContentProvider.new_for_bytes("image/png", GLib.Bytes.new(png_bytes)))

    # 2. Always provide file URIs for file managers (Dolphin, Thunar, Nautilus) & browser uploads
    uris = [to_file_uri(p) for p in valid_files]
    uri_list_bytes = ("\r\n".join(uris) + "\r\n").encode("utf-8")
    gnome_files_bytes = ("copy\n" + "\n".join(uris)).encode("utf-8")

    providers.append(Gdk.ContentProvider.new_for_bytes("text/uri-list", GLib.Bytes.new(uri_list_bytes)))
    providers.append(Gdk.ContentProvider.new_for_bytes("x-special/gnome-copied-files", GLib.Bytes.new(gnome_files_bytes)))

    # Only include plain-text path for non-image files so browser prompt/chat inputs
    # prefer image/png instead of pasting a /tmp/... file path string.
    if not is_image:
        plain_bytes = ("\n".join(valid_files)).encode("utf-8")
        providers.append(Gdk.ContentProvider.new_for_bytes("text/plain;charset=utf-8", GLib.Bytes.new(plain_bytes)))
        providers.append(Gdk.ContentProvider.new_for_bytes("text/plain", GLib.Bytes.new(plain_bytes)))
        providers.append(Gdk.ContentProvider.new_for_bytes("UTF8_STRING", GLib.Bytes.new(plain_bytes)))

    providers.append(Gdk.ContentProvider.new_for_bytes("application/x-ballade-cliphist-internal", GLib.Bytes.new(b"1")))

    union = Gdk.ContentProvider.new_union(providers)
    cb.set_content(union)

    def on_changed(clipboard):
        if not clipboard.is_local():
            sys.exit(0)

    cb.connect("changed", on_changed)

    # Flush Wayland events before signaling readiness
    ctx = GLib.MainContext.default()
    while ctx.pending():
        ctx.iteration(False)

    with open(READY_FILE, "w") as f:
        f.write(args.ready_token or str(os.getpid()))

    GLib.MainLoop().run()


if __name__ == "__main__":
    main()
