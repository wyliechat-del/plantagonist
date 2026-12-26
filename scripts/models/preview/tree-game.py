"""Films the Deciduodocus as the game shows it: models/plants/Deciduodocus.glb
(and Snaposaurus.glb), moved by Rules/DeciduodocusMotion.

Usage (from the repo root): python3 scripts/models/preview/tree-game.py change|vanish OUT.gif
AT, SIZE, FPS, COLS, VIEW, CHROME and FFMPEG as in tree-film.py. LUNE says
where lune is.
"""
import importlib.util
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("film", f"{HERE}/tree-film.py")
film = importlib.util.module_from_spec(spec)
spec.loader.exec_module(film)


def frames(name, times):
    out = subprocess.run([os.environ.get("LUNE", "lune"), "run", f"{HERE}/deciduodocus-frames.luau", name, ",".join(f"{t:.4f}" for t in times)], capture_output=True, text=True, check=True)
    return {"frames": json.loads(out.stdout)}


if __name__ == "__main__":
    film.main("models/plants", sys.argv[1], sys.argv[2], page="tree-game.html", more=frames)
