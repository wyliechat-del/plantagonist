"""Writes src/shared/Config/DeciduodocusModel.luau from
models/plants/Deciduodocus.json (made by scripts/models/build_deciduodocus.py):
the tree's sizes, its lines and where each bone rests.

Usage (from the repo root):
  python3 scripts/models/deciduodocus_config.py
Run it again whenever Deciduodocus.json or Snaposaurus.json changes.
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
info = json.loads((ROOT / "models/plants/Deciduodocus.json").read_text())
old = json.loads((ROOT / "models/plants/Snaposaurus.json").read_text())


def num(v, places=3):
    v = round(float(v), places)
    return str(int(v)) if v == int(v) else f"{v:.{places}f}".rstrip("0")


def write(v):
    if isinstance(v, dict):
        return "{ " + ", ".join(f"{k} = {write(x)}" for k, x in v.items()) + " }"
    if isinstance(v, list):
        return "{ " + ", ".join(write(x) for x in v) + " }"
    return json.dumps(v) if isinstance(v, str) else num(v)


lines = ["--[[", "\tThe Deciduodocus (level 7, the tree): its sizes, its lines and where each",
         "\tbone rests (every bone rests unturned), in the model's own units. Written by",
         "\tscripts/models/deciduodocus_config.py from models/plants/Deciduodocus.json;",
         "\trun that again instead of editing this.", "]]", "", "local DeciduodocusModel = {}"]


def put(name, note, value):
    lines.extend(["", *[f"-- {n}" for n in note], f"DeciduodocusModel.{name} = {write(value)}"])


def rows(name, note, items):
    lines.extend(["", *[f"-- {n}" for n in note], f"DeciduodocusModel.{name} = {{", *[f"\t{i}," for i in items], "}"])


put("height", ["From the ground to the top of its crown."], info["height"])
put("hips", ["The legs and the tail wind round each other below this height."], info["hips"])
put("egg", ["The middle of the heart."], info["egg"])
put("glow", ["What shines: the heart and the two eyes (x, y, z, size)."], info["glow"])
put("rows", ["How high each row of the trunk's bones is, and where one band of its", "wood ends and the next begins."], info["rows"])
put("bands", [], [1.3, 2.9, 4.5, 6.1, 7.7, 9.3, 10.9, 14])
put("feet", ["Where each foot stands."], info["feet"])
put("tail", ["The lines that the tail and the legs become, wound."], info["tail"])
put("strands", [], info["strands"])
rows("ribs", ["The ribs that open into branches: which side, and each row's middle."], [write({"side": r["side"], "points": r["points"]}) for r in info["ribs"]])
rows("vines", ["The vines from top to bottom, and how thick they are."], [write(v) for v in info["vines"]])
rows("limbs", ["The crown's limbs: the root, which way each grows and how long it is."], [write(v) for v in info["limbs"]])
rows("clumps", ["Where each clump of leaves grows from."], [write(v) for v in info["clumps"]])
rows("skirt", ["The petals round the roots: the foot and tip of each."], [write(v) for v in info["skirt"]])
rows("litter", ["The leaves on the ground."], [write(v["at"]) for v in info["litter"]])
rows("antlers", ["The Snaposaurus's antlers, on its own model, in the order of the limbs", "that grow over them, and how far its head is bowed (radians) for it."], [write(v) for v in info["antlers"]])
put("bow", [], info["bow"])
put("oldGlow", ["The Snaposaurus's own heart and eyes, on its own model."], [g[:3] for g in old["glow"]])
bark = info["bark"]
rows("barkRows", ["How far out the wood goes: rows evenly from the ground up to `barkTop`,", "each round from the front (x = sin, z = -cos)."],
     [write([max(r[i], r[i + 1], s[i], s[i + 1]) for i in range(0, len(r), 2)]) for r, s in zip(bark["far"][::2], bark["far"][1::2])])
put("barkTop", [], bark["top"])
rows("rest", ["Where each bone rests."], [f"{n} = {write(p)}" for n, p in info["rest"].items()])
lines += ["", "return table.freeze(DeciduodocusModel)", ""]
(ROOT / "src/shared/Config/DeciduodocusModel.luau").write_text("\n".join(lines))
