"""Writes src/shared/Config/ShrubosaurusModel.luau from
models/plants/Shrubosaurus.json (made by scripts/models/build_shrubosaurus.py): the
model's sizes and where each bone rests.

Usage (from the repo root):
  python3 scripts/models/shrubosaurus_config.py
Run it again whenever Shrubosaurus.json changes.
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
info = json.loads((ROOT / "models/plants/Shrubosaurus.json").read_text())


def num(v):
    v = round(float(v), 4)
    return str(int(v)) if v == int(v) else f"{v:.4f}".rstrip("0")


def vec(v):
    return "{ " + ", ".join(num(x) for x in v) + " }"


size, rest = info["size"], info["rest"]
lines = [
    "--[[",
    "\tThe Shrubosaurus model's sizes and where each bone rests, in the model's",
    "\town units. Written by scripts/models/shrubosaurus_config.py from",
    "\tmodels/plants/Shrubosaurus.json; run that again instead of editing this.",
    "]]",
    "",
    "local ShrubosaurusModel = {}",
    "",
    "ShrubosaurusModel.size = table.freeze({",
    *[f"\t{k} = {num(v)}," for k, v in size.items() if k != "legAt"],
    "})",
    "",
    "ShrubosaurusModel.count = table.freeze({",
    *[f"\t{k} = {num(v)}," for k, v in info["count"].items()],
    "})",
    "",
    "-- Where the front legs rest, under the neck, which the game measures the",
    "-- model by. hipAt is where all four really grow: out, up, and how far",
    "-- ahead of the middle or behind it.",
    f"ShrubosaurusModel.legAt = table.freeze({vec(size['legAt'])})",
    f"ShrubosaurusModel.hipAt = table.freeze({vec(info['hipAt'])})",
    f"ShrubosaurusModel.armAt = table.freeze({vec(info['armAt'])})",
    f"ShrubosaurusModel.jawHinge = table.freeze({vec(info['jawHinge'])})",
    "-- No collar behind the head (Rules/SeedlingMotion looks for one).",
    "ShrubosaurusModel.petals = table.freeze({})",
    "",
    "-- The skirt's petals: which way each points (degrees from the front, more",
    "-- than 0 to the plant's right), its length, where it starts, and its slope",
    "-- from foot to tip as it hangs and in the air. rows: how far along each of",
    "-- its bones is.",
    f"ShrubosaurusModel.rows = table.freeze({vec(info['rows'])})",
    "ShrubosaurusModel.skirt = table.freeze({",
]
for p in info["skirt"]:
    lines += ["\t{", *[f"\t\t{k} = {num(p[k])}," for k in ("way", "long", "ring", "up")], *[f"\t\t{k} = {str(p[k]).lower()}," for k in ("wing", "under")],
              *[f"\t\t{k} = {vec(p[k])}," for k in ("hang", "air")], "\t},"]
lines += ["})", "", "-- The leaves round the neck's foot, and those down the back of the neck,", "-- each from the bone it follows.", "ShrubosaurusModel.sprouts = table.freeze({"]
lines += [f"\t{vec(p)}," for p in info["sprouts"]]
lines += ["})", "ShrubosaurusModel.mane = table.freeze({"]
lines += [f"\t{{ follows = \"{m['follows']}\", at = {vec(m['at'])} }}," for m in info["mane"]]
lines += ["})", "", "-- The eyes, from the head: a place, then a turn (an axis times an angle in", "-- radians).", "ShrubosaurusModel.eyes = table.freeze({"]
lines += [f"\t{n} = {vec(e)}," for n, e in info["eyes"].items()]
lines += ["})", "", "-- Each bone at rest: its place, then its x, y and z directions.", "ShrubosaurusModel.rest = table.freeze({"]
for name, m in rest.items():
    lines.append(f"\t{name} = {vec([*m[12:15], *m[0:3], *m[4:7], *m[8:11]])},")
lines += ["})", "", "return table.freeze(ShrubosaurusModel)", ""]
(ROOT / "src/shared/Config/ShrubosaurusModel.luau").write_text("\n".join(lines))
