"""Writes src/shared/Config/SnaposaurasModel.luau from
models/plants/Snaposauras.json (made by scripts/models/build_snaposauras.py):
the model's sizes and where each bone rests.

Usage (from the repo root):
  python3 scripts/models/snaposauras_config.py
Run it again whenever Snaposauras.json changes.
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
info = json.loads((ROOT / "models/plants/Snaposauras.json").read_text())


def num(v):
    v = round(float(v), 4)
    return str(int(v)) if v == int(v) else f"{v:.4f}".rstrip("0")


def vec(v):
    return "{ " + ", ".join(num(x) for x in v) + " }"


def rows(name, note, items):
    return ["", *[f"-- {n}" for n in note], f"SnaposaurasModel.{name} = table.freeze({{", *[f"\t{i}," for i in items], "})"]


lines = ["--[[", "\tThe Snaposauras Rex model's sizes and where each bone rests, in the",
         "\tmodel's own units. Written by scripts/models/snaposauras_config.py from",
         "\tmodels/plants/Snaposauras.json; run that again instead of editing this.", "]]", "",
         "local SnaposaurasModel = {}"]
lines += rows("count", ["How many bones each row has."], [f"{k} = {num(v)}" for k, v in info["count"].items()])
lines += rows("shares", ["How far along the body (0 the tail's tip, 1 the head) things are."], [f"{k} = {num(v)}" for k, v in info["shares"].items()])
lines += ["", "-- The leaf spines, the same way.", f"SnaposaurasModel.fins = table.freeze({vec(info['fins'])})"]
lines += rows("legs", ["Where each leg's joint and foot rest."], [f"{n} = {{ joint = {vec(v['joint'])}, foot = {vec(v['foot'])} }}" for n, v in info["legs"].items()])
lines += ["", "-- The toes bend this far ahead of the ankle.", f"SnaposaurasModel.toesAt = {num(info['toesAt'])}",
          "", "-- The petals grow from here, from the bone Bloom, in a ring this much",
          "-- longer along the back. Each one: which way it points (degrees, 0 at the",
          "-- head), its length, how high and how far out its foot is, its bones, and",
          "-- its slope from foot to tip (90 is straight out of the back).",
          f"SnaposaurasModel.petalsAt = table.freeze({vec(info['petalsAt'])})", f"SnaposaurasModel.stretch = {num(info['stretch'])}", "SnaposaurasModel.petals = table.freeze({"]
for p in info["petals"]:
    lines += ["\t{", *[f"\t\t{k} = {num(p[k])}," for k in ("way", "long", "up", "ring", "count")], f"\t\tslope = {vec(p['slope'])},", "\t},"]
lines += ["})"]
lines += rows("rest", ["Each bone at rest: its place, then its x, y and z directions."],
              [f"{n} = {vec([*m[12:15], *m[0:3], *m[4:7], *m[8:11]])}" for n, m in info["rest"].items()])
lines += ["", "return table.freeze(SnaposaurasModel)", ""]
(ROOT / "src/shared/Config/SnaposaurasModel.luau").write_text("\n".join(lines))
