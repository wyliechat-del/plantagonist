"""Writes src/shared/Config/BushiraptorModel.luau from
models/plants/Bushiraptor.json (made by scripts/models/build_bushiraptor.py):
the model's sizes and where each bone rests.

Usage (from the repo root):
  python3 scripts/models/bushiraptor_config.py
Run it again whenever Bushiraptor.json changes.
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
info = json.loads((ROOT / "models/plants/Bushiraptor.json").read_text())


def num(v):
    v = round(float(v), 4)
    return str(int(v)) if v == int(v) else f"{v:.4f}".rstrip("0")


def vec(v):
    return "{ " + ", ".join(num(x) for x in v) + " }"


def rows(name, note, items):
    return ["", *[f"-- {n}" for n in note], f"BushiraptorModel.{name} = table.freeze({{", *[f"\t{i}," for i in items], "})"]


lines = ["--[[", "\tThe Bushiraptor model's sizes and where each bone rests, in the model's",
         "\town units. Written by scripts/models/bushiraptor_config.py from",
         "\tmodels/plants/Bushiraptor.json; run that again instead of editing this.", "]]", "",
         "local BushiraptorModel = {}"]
lines += rows("size", [], [f"{k} = {num(v)}" for k, v in info["size"].items()])
lines += rows("count", [], [f"{k} = {num(v)}" for k, v in info["count"].items()])
lines += ["", "-- Where the right leg rests, and how far along the body (0 the tail's",
          "-- tip, 1 the neck) the hips are.",
          f"BushiraptorModel.legAt = table.freeze({vec(info['legAt'])})",
          f"BushiraptorModel.hipShare = {num(info['hipShare'])}",
          f"BushiraptorModel.jawHinge = table.freeze({vec(info['jawHinge'])})"]
lines += rows("spine", ["The body as it stands, from the tail's tip to the neck, evenly spaced:", "how far up from the hips, and how far back."], [vec(p) for p in info["spine"]])
lines += ["", "-- The leaf arms: where they grow (out, up) from the body's middle, how far",
          "-- along each row of bones is, and its half width as a share of the widest.",
          f"BushiraptorModel.wingAt = table.freeze({vec(info['wingAt'])})",
          f"BushiraptorModel.wingRows = table.freeze({vec(info['wingRows'])})",
          f"BushiraptorModel.wingHalf = table.freeze({vec(info['wingHalf'])})"]
lines += rows("fins", ["The leaf spines: how far along the body, and how high over its middle."], [vec(p) for p in info["fins"]])
lines += ["", "-- The mane's petals: which way each points (degrees from the top), its",
          "-- length, how far ahead it starts, and its slope from foot to tip (90 is",
          "-- straight ahead). rows: how far along each of its bones is.",
          f"BushiraptorModel.rows = table.freeze({vec(info['rows'])})", "BushiraptorModel.mane = table.freeze({"]
for p in info["mane"]:
    lines += ["\t{", *[f"\t\t{k} = {num(p[k])}," for k in ("way", "long", "up")], f"\t\tslope = {vec(p['slope'])},", "\t},"]
lines += ["})"]
lines += rows("eyes", ["The eyes, from the head: a place, then a turn (an axis times an angle in", "radians)."], [f"{n} = {vec(e)}" for n, e in info["eyes"].items()])
lines += rows("rest", ["Each bone at rest: its place, then its x, y and z directions."],
              [f"{n} = {vec([*m[12:15], *m[0:3], *m[4:7], *m[8:11]])}" for n, m in info["rest"].items()])
lines += ["", "return table.freeze(BushiraptorModel)", ""]
(ROOT / "src/shared/Config/BushiraptorModel.luau").write_text("\n".join(lines))
