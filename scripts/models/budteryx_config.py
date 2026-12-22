"""Writes src/shared/Config/BudteryxModel.luau from
models/plants/Budteryx.json (made by scripts/models/build_budteryx.py): the
model's sizes and where each bone rests.

Usage (from the repo root):
  python3 scripts/models/budteryx_config.py
Run it again whenever Budteryx.json changes.
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
info = json.loads((ROOT / "models/plants/Budteryx.json").read_text())


def num(v):
    v = round(float(v), 4)
    return str(int(v)) if v == int(v) else f"{v:.4f}".rstrip("0")


def vec(v):
    return "{ " + ", ".join(num(x) for x in v) + " }"


size, rest = info["size"], info["rest"]
head = rest["Head"][12:15]
lines = [
    "--[[",
    "\tThe Budteryx model's sizes and where each bone rests, in the model's own",
    "\tunits. Written by scripts/models/budteryx_config.py from",
    "\tmodels/plants/Budteryx.json; run that again instead of editing this.",
    "]]",
    "",
    "local BudteryxModel = {}",
    "",
    "BudteryxModel.size = table.freeze({",
    *[f"\t{k} = {num(v)}," for k, v in size.items() if k != "legAt"],
    "})",
    "",
    "BudteryxModel.count = table.freeze({",
    *[f"\t{k} = {num(v)}," for k, v in info["count"].items()],
    "})",
    "",
    "-- Half the width of an arm at each bone along it.",
    f"BudteryxModel.leafWidth = table.freeze({vec(info['leafWidth'])})",
    f"BudteryxModel.legAt = table.freeze({vec(size['legAt'])})",
    f"BudteryxModel.tailAt = table.freeze({vec(info['tailAt'])})",
    "-- From the inner mouth's middle.",
    f"BudteryxModel.jawHinge = table.freeze({vec(info['jawHinge'])})",
    f"BudteryxModel.tongueAt = table.freeze({vec(info['tongueAt'])})",
    "",
    "-- The little leaves behind the flower, from its middle.",
    "BudteryxModel.petals = table.freeze({",
]
for k in range(1, info["count"]["petal"] + 1):
    m = rest[f"Petal{k}"]
    lines += ["\ttable.freeze({", f"\t\tat = {vec([m[12 + i] - head[i] for i in range(3)])},",
              *[f"\t\t{n} = {vec(m[4 * i:4 * i + 3])}," for i, n in enumerate("xyz")], "\t}),"]
lines += [
    "})",
    "",
    "-- The big petals' bones, each from its parent: a place, then a turn (an",
    "-- axis times an angle in radians), with the petal shut and open. A parent",
    "-- comes before the bones that follow it.",
    "BudteryxModel.buds = table.freeze({",
]
for petal in info["buds"]:
    lines.append("\ttable.freeze({")
    for b in petal:
        lines += ["\t\t{", f"\t\t\tname = \"{b['name']}\",", f"\t\t\tparent = \"{b['parent']}\",", f"\t\t\trow = {b['row']},",
                  f"\t\t\tmiddle = {str(b['middle']).lower()},", f"\t\t\tshut = {vec(b['shut'])},", f"\t\t\topen = {vec(b['open'])},", "\t\t},"]
    lines.append("\t}),")
lines += ["})", "", "-- The eyes, each from the petal bone it follows: a place and a turn.", "BudteryxModel.eyes = table.freeze({"]
for n, e in info["eyes"].items():
    lines += [f"\t{n} = {{", f"\t\tfollows = \"{e['follows']}\",", f"\t\tplace = {vec(e['place'])},", "\t},"]
lines += ["})", "", "-- Each bone at rest: its place, then its x, y and z directions.", "BudteryxModel.rest = table.freeze({"]
for name, m in rest.items():
    lines.append(f"\t{name} = {vec([*m[12:15], *m[0:3], *m[4:7], *m[8:11]])},")
lines += ["})", "", "return table.freeze(BudteryxModel)", ""]
(ROOT / "src/shared/Config/BudteryxModel.luau").write_text("\n".join(lines))
