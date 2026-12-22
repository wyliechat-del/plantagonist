"""Writes src/shared/Config/SeedlingModel.luau from models/plants/Seedling.json
(made by scripts/models/build_seedling.py): the model's sizes and where each
bone rests, which the game needs to move it.

Usage (from the repo root):
  python3 scripts/models/seedling_config.py
Run it again whenever Seedling.json changes.
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "models/plants/Seedling.json"
TARGET = ROOT / "src/shared/Config/SeedlingModel.luau"


def num(v):
    v = round(float(v), 4)
    if v == int(v):
        return str(int(v))
    return f"{v:.4f}".rstrip("0")


def vec(v):
    return "{ " + ", ".join(num(x) for x in v) + " }"


info = json.loads(SOURCE.read_text())
size, count, head, rest = info["size"], info["count"], info["head"], info["rest"]
at = rest["Head"][12:15]
lines = [
    "--[[",
    "\tThe Seedling model's sizes and where each bone rests, in the model's own",
    "\tunits (feet on y 0, looking along -Z). Written by",
    "\tscripts/models/seedling_config.py from models/plants/Seedling.json; run",
    "\tthat again instead of editing this. How it looks and moves in the game",
    "\tis in Config/Seedling.",
    "]]",
    "",
    "local SeedlingModel = {}",
    "",
    "SeedlingModel.size = table.freeze({",
    *[f"\t{k} = {num(size[k])}," for k in ("soilY", "potHeight", "neckLength", "legLength", "leafLength", "tongueLength")],
    "})",
    "",
    "SeedlingModel.count = table.freeze({",
    *[f"\t{k} = {num(v)}," for k, v in count.items()],
    "})",
    "",
    "-- Where each leg joins the pot (the right one), and where the jaw and the",
    "-- right eye are from the head's own middle. `tilt` and `wide` are the",
    "-- eye's slant and how far it looks outwards, in degrees.",
    f"SeedlingModel.legAt = table.freeze({vec(size['legAt'])})",
    f"SeedlingModel.jawHinge = table.freeze({vec(head['jawHinge'])})",
    "SeedlingModel.eye = table.freeze({",
    f"\tat = table.freeze({vec(head['eye'])}),",
    f"\ttilt = {num(head['eyeLook']['tilt'])},",
    f"\twide = {num(head['eyeLook']['wide'])},",
    "})",
    "-- The two small leaves on the soil.",
    f"SeedlingModel.sprigR = table.freeze({vec(rest['SprigR'][12:15])})",
    f"SeedlingModel.sprigL = table.freeze({vec(rest['SprigL'][12:15])})",
    "",
    "-- Collar petals, from the head's middle.",
    "SeedlingModel.petals = table.freeze({",
]
for k in range(1, count["petal"] + 1):
    m = rest[f"Petal{k}"]
    lines += ["\ttable.freeze({", f"\t\tat = {vec([m[12 + i] - at[i] for i in range(3)])},",
              *[f"\t\t{n} = {vec(m[4 * i:4 * i + 3])}," for i, n in enumerate("xyz")], "\t}),"]
lines += ["})", "", "-- The middle of each broken pot piece.", "SeedlingModel.shards = table.freeze({",
          *[f"\t{vec(c)}," for c in info["shards"]], "})", "",
          "-- Each bone at rest: its place, then its x, y and z directions.", "SeedlingModel.rest = table.freeze({"]
for name, m in rest.items():
    lines.append(f"\t{name} = {vec([*m[12:15], *m[0:3], *m[4:7], *m[8:11]])},")
lines += ["})", "", "return table.freeze(SeedlingModel)", ""]
TARGET.write_text("\n".join(lines))
print(TARGET.relative_to(ROOT))
