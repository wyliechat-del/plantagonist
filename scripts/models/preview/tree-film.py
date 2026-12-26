"""Films the level 7 tree: its change out of level 6, and its end.

Usage (from the repo root), after scripts/models/tree_change.py FILM_DIR:
  python3 scripts/models/preview/tree-film.py FILM_DIR change|vanish OUT.gif
Env: AT="0,1.2,4.6" draws only those times (seconds) as one picture, OUT.png.
SIZE=560x700, FPS=20, VIEW='{"azimuth":0,"distance":20}' overrides the camera.
VINES=FILE also writes where the winding vines are, for tree_change.py.
CHROME and FFMPEG say where those programs are. Needs three.js in
preview/node_modules (npm install), nothing else.
"""
import http.server
import json
import os
import shutil
import subprocess
import sys
import tempfile
import threading

HERE = os.path.dirname(os.path.abspath(__file__))
CHROME = os.environ.get("CHROME", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
FFMPEG = os.environ.get("FFMPEG") or shutil.which("ffmpeg") or "/Applications/krita.app/Contents/MacOS/ffmpeg"
LONG = {"change": 13.4, "vanish": 13.4}


def main(film_dir, film, out, page="tree-film.html", more=None):
    fps = int(os.environ.get("FPS", 20))
    w, h = map(int, os.environ.get("SIZE", "560x700").split("x"))
    at = os.environ.get("AT")
    times = [float(t) for t in at.split(",")] if at else [i / fps for i in range(round(LONG[film] * fps))]
    job = {"film": film, "times": times, "width": w * 2, "height": h * 2, "lines": "VINES" in os.environ, "view": json.loads(os.environ.get("VIEW", "{}"))}
    if more:
        job.update(more(film, times))
    shots, done, failed = tempfile.mkdtemp(), threading.Event(), []

    class Handler(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            path = self.path.split("?")[0]
            for start, folder in (("/film/", film_dir), ("/plants/", "models/plants"), ("/", HERE)):
                if path.startswith(start):
                    file = os.path.join(folder, path[len(start):])
                    break
            body = json.dumps(job).encode() if path == "/job" else open(file, "rb").read() if os.path.isfile(file) else None
            self.send_response(200 if body is not None else 404)
            self.send_header("content-type", {".html": "text/html", ".js": "text/javascript"}.get(os.path.splitext(path)[1], "application/octet-stream"))
            self.end_headers()
            self.wfile.write(body or b"")

        def do_POST(self):
            body = self.rfile.read(int(self.headers["content-length"] or 0))
            if self.path.startswith("/frame/"):
                open(f"{shots}/{int(self.path[7:]):04d}.jpg", "wb").write(body)
            elif self.path == "/lines":
                open(os.environ["VINES"], "ab").write(body + b"\n")
            elif self.path == "/log":
                print(body.decode()[:1500], file=sys.stderr)
            else:
                if self.path == "/error":
                    failed.append(body.decode())
                done.set()
            self.send_response(200)
            self.send_header("content-length", "0")
            self.end_headers()

        def log_message(self, *a):
            pass

    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    home = tempfile.mkdtemp()
    chrome = subprocess.Popen([CHROME, "--headless=new", f"--user-data-dir={home}", "--no-first-run", "--use-angle=metal", "--disable-background-networking",
                               f"http://127.0.0.1:{server.server_port}/{page}"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    ok = done.wait(30 + len(times) * 1.5)
    chrome.terminate()
    chrome.wait()
    server.shutdown()
    shutil.rmtree(home, ignore_errors=True)
    if failed or not ok:
        sys.exit("\n".join(failed) or f"timed out with {len(os.listdir(shots))} pictures")
    base = [FFMPEG, "-y", "-loglevel", "error", "-framerate", str(fps), "-i", f"{shots}/%04d.jpg"]
    if at:
        cols = min(len(times), int(os.environ.get("COLS", 5)))
        subprocess.run(base + ["-vf", f"scale={w}:{h}:flags=lanczos,tile={cols}x{-(-len(times) // cols)}", "-frames:v", "1", out], check=True)
    else:
        subprocess.run(base + ["-filter_complex", f"scale={w}:{h}:flags=lanczos,split[a][b];[a]palettegen=max_colors=256:stats_mode=full[p];[b][p]paletteuse=dither=bayer:bayer_scale=5:diff_mode=rectangle",
                               "-loop", "0", out], check=True)
    shutil.rmtree(shots)
    print(len(times), "frames", round(os.path.getsize(out) / 1e6, 1), "MB")


if __name__ == "__main__":
    main(*sys.argv[1:4])
