"""Renders the canut figures to assets/figures (needs numpy, Pillow and Edge).

Usage: python tool/figures/render.py [quality 0-1] [name,name...]

A page in headless Edge path traces each scene of jobs.json on the graphics card
and posts the pixels back here. Scenes with mode 2 (matte, white) and mode 1
(reflections only) come in pairs: the app tints the first and lays the second,
`*_shine`, over it.
"""
import json
import os
import subprocess
import sys
import tempfile
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "assets", "figures")
EDGE = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"

quality = float(sys.argv[1]) if len(sys.argv) > 1 else 1
only = sys.argv[2].split(",") if len(sys.argv) > 2 else None
with open(os.path.join(HERE, "jobs.json")) as f:
    jobs = {j["name"]: dict(j, spp=max(4, int(j["spp"] * quality))) for j in json.load(f)}
if only:
    jobs = {n: j for n, j in jobs.items() if n in only}
done = threading.Event()


def grade(c):
    c = c * 0.82
    c = c * (1 + c / 16) / (1 + c * 0.42) * 1.05
    grey = c.mean(-1, keepdims=True)
    return grey + (c - grey) * 1.12


def save(name, w, h, data):
    job = jobs[name]
    a = np.frombuffer(data, np.float32).reshape(h, w, 4)[::-1].astype(np.float64)
    rgb, alpha = a[..., :3], np.clip(a[..., 3:], 0, 1)
    if job.get("mode") == 1:
        shine = np.clip(rgb.mean(-1, keepdims=True), 0, 1) ** (1 / 2.2)
        pixels = np.concatenate([np.ones_like(rgb), shine], -1)
    else:
        c = rgb / np.maximum(alpha, 1e-4) * job.get("exp", 1)
        c = np.clip(c if job.get("mode") == 2 else grade(c), 0, 1)
        c = np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)
        pixels = np.concatenate([c, alpha], -1)
    image = Image.fromarray((pixels * 255 + 0.5).astype(np.uint8), "RGBA")
    image = image.resize(tuple(job["out"]), Image.LANCZOS)
    image.save(os.path.join(OUT, name + ".webp"), quality=90, alpha_quality=95, method=6)


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        if self.path == "/jobs":
            body = json.dumps(list(jobs.values())).encode()
        else:
            name = "trace.frag" if self.path == "/trace.frag" else "index.html"
            with open(os.path.join(HERE, name), "rb") as f:
                body = f.read()
        self.send_response(200)
        self.send_header("Content-Type", "text/html" if self.path == "/" else "text/plain")
        self.end_headers()
        self.wfile.write(body)

    def do_POST(self):
        body = self.rfile.read(int(self.headers["Content-Length"]))
        if self.path == "/log":
            print(body.decode()[:1500], flush=True)
        else:
            name, w, h = self.path.split("?")[1].split(",")
            save(name, int(w), int(h), body)
        self.send_response(200)
        self.end_headers()
        if body == b"DONE":
            done.set()


os.makedirs(OUT, exist_ok=True)
server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
threading.Thread(target=server.serve_forever, daemon=True).start()
with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as profile:
    edge = subprocess.Popen(
        [EDGE, "--headless=new", "--use-angle=d3d11", "--no-first-run", f"--user-data-dir={profile}",
         f"http://127.0.0.1:{server.server_port}/"],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    if not done.wait(110):
        print("Timed out")
    edge.terminate()
    edge.wait(10)
