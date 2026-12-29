"""Shades Wylie's flat Venom splash (models/ui/VenomSplash.svg) so that it
looks thick and wet, for the attack panel.

    python3 scripts/ui/render_venom_splash.py

Needs numpy, scipy, Pillow, and node with playwright (which draws the SVG).
Out: models/ui/venom-splash.png, the whole drawing at 2 pixels per unit.
scripts/ui/build-attack-panel.mjs then cuts it into the panel's pictures.
"""

import base64
import io
import subprocess
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[2]
SCALE = 2
PURPLE = np.array([111, 44, 145]) / 255
ROUND = 30 * SCALE  # how far in from the edge the blob stops rising
HEIGHT = 25 * SCALE
LIGHT = np.array([-0.5, -0.68, 0.54])
SHADOW = (5 * SCALE, 7 * SCALE)

DRAW = """
const { chromium } = require('playwright');
const svg = require('fs').readFileSync(process.argv[1], 'utf8').replace(/<\\?xml.*?\\?>/, '');
(async () => {
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 1060, height: 1066 }, deviceScaleFactor: %d });
  const out = [];
  for (const hide of ['svg > g', 'svg > path']) {
    await p.setContent(`<style>body{margin:0}svg{width:1059.48px;height:1065.37px;display:block}
      ${hide}{display:none}</style>` + svg);
    out.push((await p.screenshot({ omitBackground: true })).toString('base64'));
  }
  console.log(out.join('\\n'));
  await b.close();
})();
""" % SCALE


def masks():
    done = subprocess.run(
        ["node", "-e", DRAW, str(ROOT / "models/ui/VenomSplash.svg")],
        capture_output=True, text=True, check=True, cwd=ROOT,
    )
    for line in done.stdout.split():
        image = Image.open(io.BytesIO(base64.b64decode(line))).convert("RGBA")
        yield np.asarray(image)[:, :, 3].astype(np.float32) / 255


def dome(mask, reach, height, smooth):
    """Rises steeply at the edge and levels out, like a drop held by its skin."""
    deep = np.clip(ndimage.distance_transform_edt(mask > 0.5) / reach, 0, 1)
    return ndimage.gaussian_filter(height * np.sqrt(1 - (1 - deep) ** 2), smooth)


def over(top, alpha, under, under_alpha):
    total = alpha + under_alpha * (1 - alpha)
    colour = top * alpha[..., None] + under * (under_alpha * (1 - alpha))[..., None]
    return colour / np.maximum(total, 1e-4)[..., None], total


def main():
    blob, word = masks()
    high = dome(blob, ROUND, HEIGHT, 3.2 * SCALE)
    dy, dx = np.gradient(high)
    normal = np.dstack([-dx, -dy, np.ones_like(dx)])
    normal /= np.linalg.norm(normal, axis=2, keepdims=True)
    light = LIGHT / np.linalg.norm(LIGHT)
    lit = normal @ light
    half = light + np.array([0, 0, 1])
    shine = np.clip(normal @ (half / np.linalg.norm(half)), 0, 1)
    back = np.clip(normal @ np.array([0.62, 0.7, 0.35]), 0, 1)

    shade = 0.42 + 0.85 * np.clip(lit, 0, 1)
    colour = PURPLE * shade[..., None]
    # Light that comes through the far edge of the liquid.
    colour += np.array([0.62, 0.26, 0.85]) * (0.5 * back**4)[..., None]
    # The wet shine: a wide sheen and small hard spots.
    colour += np.array([0.8, 0.6, 1.0]) * (0.28 * shine**14)[..., None]
    spot = np.clip((shine**70 - 0.42) / 0.2, 0, 1)
    colour += (spot * 0.92)[..., None]
    # A thin dark rim keeps it off the purple and red buttons.
    rim = np.clip(ndimage.distance_transform_edt(blob > 0.5) / (3.5 * SCALE), 0, 1)
    colour *= (0.45 + 0.55 * rim)[..., None]

    drop = ndimage.gaussian_filter(ndimage.shift(word, (2.2 * SCALE, 1.6 * SCALE), order=1), 1.5 * SCALE)
    colour *= (1 - 0.65 * np.clip(drop, 0, 1))[..., None]
    letter = dome(word, 5 * SCALE, 4 * SCALE, 0.9 * SCALE)
    ly, lx = np.gradient(letter)
    tilt = np.clip(1 + 0.22 * (-lx * light[0] - ly * light[1]), 0.72, 1.1)
    colour, _ = over((np.array([232, 232, 232]) / 255) * tilt[..., None], word, colour, np.ones_like(word))

    shadow = ndimage.gaussian_filter(ndimage.shift(blob, SHADOW[::-1], order=1), 4 * SCALE) * 0.5
    dark = np.broadcast_to(np.array([0.09, 0.02, 0.13]), colour.shape)
    colour, alpha = over(np.clip(colour, 0, 1), blob, dark, shadow)
    colour = np.where(alpha[..., None] > 0.002, colour, dark)
    rgba = np.dstack([np.clip(colour, 0, 1), np.clip(alpha, 0, 1)])
    Image.fromarray((rgba * 255 + 0.5).astype(np.uint8)).save(ROOT / "models/ui/venom-splash.png")


main()
