"""Writes src/shared/Config/SaplodocusModel.luau from
models/plants/Saplodocus.json (made by scripts/models/build_saplodocus.py): the
model's sizes and where each bone rests.

Usage (from the repo root):
  python3 scripts/models/saplodocus_config.py
Run it again whenever Saplodocus.json changes.
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
info = json.loads((ROOT / "models/plants/Saplodocus.json").read_text())


def num(v):
    v = round(float(v), 4)
    return str(int(v)) if v == int(v) else f"{v:.4f}".rstrip("0")


def vec(v):
    return "{ " + ", ".join(num(x) for x in v) + " }"


size, rest = info["size"], info["rest"]
head = rest["Head"][12:15]
lines = [
    "--[[",
    "\tThe Saplodocus model's sizes and where each bone rests, in the model's own",
    "\tunits. Written by scripts/models/saplodocus_config.py from",
    "\tmodels/plants/Saplodocus.json; run that again instead of editing this.",
    "]]",
    "",
    "local SaplodocusModel = {}",
    "",
    "SaplodocusModel.size = table.freeze({",
    *[f"\t{k} = {num(v)}," for k, v in size.items() if k != "legAt"],
    "})",
    "",
    "SaplodocusModel.count = table.freeze({",
    *[f"\t{k} = {num(v)}," for k, v in info["count"].items()],
    "})",
    "",
    f"SaplodocusModel.legAt = table.freeze({vec(size['legAt'])})",
    f"SaplodocusModel.tailAt = table.freeze({vec(info['tailAt'])})",
    f"SaplodocusModel.armAt = table.freeze({vec(info['armAt'])})",
    "-- The mouth is the petals, so this only holds a bone that nothing shows.",
    "SaplodocusModel.jawHinge = table.freeze({ 0, 0, 0 })",
    "",
    "-- The big chest leaves: where each grows, degrees round from the front",
    "-- (more than 0 to the plant's right) and its length.",
    "SaplodocusModel.chest = table.freeze({",
    *[f"\t{{ at = {vec(c['at'])}, turn = {num(c['turn'])}, long = {num(c['long'])} }}," for c in info["chest"]],
    "})",
    "",
    "-- The little leaves behind the flower, from its middle.",
    "SaplodocusModel.petals = table.freeze({",
]
for k in range(1, info["count"]["petal"] + 1):
    m = rest[f"Petal{k}"]
    lines += ["\ttable.freeze({", f"\t\tat = {vec([m[12 + i] - head[i] for i in range(3)])},",
              *[f"\t\t{n} = {vec(m[4 * i:4 * i + 3])}," for i, n in enumerate("xyz")], "\t}),"]
lines += [
    "})",
    "",
    "-- The big petals' bones, each from its parent: a place, then a turn (an",
    "-- axis times an angle in radians), shut, open and in a yawn. A parent",
    "-- comes before the bones that follow it.",
    "SaplodocusModel.buds = table.freeze({",
]
for petal in info["buds"]:
    lines.append("\ttable.freeze({")
    for b in petal:
        lines += ["\t\t{", f"\t\t\tname = \"{b['name']}\",", f"\t\t\tparent = \"{b['parent']}\",", f"\t\t\trow = {b['row']},",
                  f"\t\t\tmiddle = {str(b['middle']).lower()},", f"\t\t\tshut = {vec(b['shut'])},", f"\t\t\topen = {vec(b['open'])},", f"\t\t\tyawn = {vec(b['yawn'])},", "\t\t},"]
    lines.append("\t}),")
lines += ["})", "", "-- The eyes, each from the petal bone it follows: a place and a turn.", "SaplodocusModel.eyes = table.freeze({"]
for n, e in info["eyes"].items():
    lines += [f"\t{n} = {{", f"\t\tfollows = \"{e['follows']}\",", f"\t\tplace = {vec(e['place'])},", f"\t\tyawn = {vec(e['yawn'])},", "\t},"]
lines += ["})", "", "-- Each bone at rest: its place, then its x, y and z directions.", "SaplodocusModel.rest = table.freeze({"]
for name, m in rest.items():
    lines.append(f"\t{name} = {vec([*m[12:15], *m[0:3], *m[4:7], *m[8:11]])},")
lines += ["})", "", "return table.freeze(SaplodocusModel)", ""]
(ROOT / "src/shared/Config/SaplodocusModel.luau").write_text("\n".join(lines))
