// Blowfish v2 clips in a river scene (Wylie, 2026-12-15):
//   swim-then-flee.gif  1.5 s under the surface, 1.5 s on top, a new heading at each dive,
//                       then puffs up and bounces along on top of the water, shrinks and sinks back.
//   bank-wriggle.gif    a flee bounce lands it on the grass bank; it shrinks
//                       onto the grass, turns round and wriggles back into the river.
// Usage (from the repo root):
//   python3 scripts/models/build_blowfish.py models/creatures/Blowfish.glb SCENE.glb
//   node scripts/models/preview/blowfish-river.mjs SCENE.glb OUT_DIR
// The game moves the fish itself; these paths only show what it should do.
import { createRequire } from "node:module";
import { createServer } from "node:http";
import { readFileSync, mkdirSync } from "node:fs";
import { join, extname, resolve } from "node:path";
import { execFileSync } from "node:child_process";
const here = new URL(".", import.meta.url).pathname;
const { chromium } = createRequire(here + "/render.mjs")("playwright");
const [glbPath, outDir] = process.argv.slice(2).map((p) => resolve(p));
const info = JSON.parse(readFileSync(glbPath.replace(/\.glb$/, ".json"), "utf8"));
const S = info.scene, R = info.ball.radius;
const FPS = 25, SWIM = 2.0, TURN_EASE = 0.35, DIVE_SECONDS = 1.5, SURFACE_SECONDS = 1.5, DEPTH_EASE = 0.4;
const FLEE = info.eventSeconds.flee, PUFF = info.ball.puffSeconds;
const BOUNCES = 3, BOUNCE_HIGH = 1.2, FLEE_SPEED = 3.0;
const WRIGGLE_SPEED = 2.0, WRIGGLE_TURN = 25, WRIGGLE_HZ = 4;
const fishParts = Object.keys(info.parts).filter((n) => !info.previewOnly.includes(n));
const smooth = (f) => { f = Math.min(1, Math.max(0, f)); return f * f * (3 - 2 * f); };
const rad = (d) => (d * Math.PI) / 180;

// Ball middle height that just clears what is under it (water or bank).
const floatY = (x) => S.waterY + R + 0.05 + (S.bankTop - S.waterY) * smooth((x - (S.bankEdge - 1.2)) / 1.4);
const restY = (x) => (x > S.bankEdge ? S.bankTop + S.halfHeight : S.bodyY);

// A path is a list of steps; each gives the pose over its own time.
function simulate(start, steps) {
  const poses = [];
  let p = { ...start, phase: 0 };
  for (const step of steps) {
    const N = Math.round(step.seconds * FPS);
    const from = { ...p };
    for (let i = 0; i < N; i++) {
      const t = i / FPS;
      p = step.pose(from, t, p);
      poses.push({ ...p, event: step.event || null, eventT: step.event ? t / step.seconds : null });
    }
    p = step.pose(from, step.seconds, p);
  }
  return poses;
}
const forward = (yaw) => [-Math.sin(rad(yaw)), -Math.cos(rad(yaw))];
function move(p, yaw, dist) { const [fx, fz] = forward(yaw); return { x: p.x + fx * dist, z: p.z + fz * dist }; }

// Swim (Wylie, final): DIVE_SECONDS under the water, then SURFACE_SECONDS
// at the top (body middle at the water, like the eel), then back under.
// Each dive starts with a new heading (turns given in order, one per dive).
// `at` is where in that cycle the step starts (0 = just diving).
const swim = (seconds, turns = [], at = 0) => ({ seconds, pose: (from, t, p) => {
  const cycle = DIVE_SECONDS + SURFACE_SECONDS;
  let yaw = from.yaw;
  for (let j = 0; j < turns.length; j++) {
    const dive = j * cycle - at + (at > 0 ? cycle : 0);
    yaw += turns[j] * smooth((t - dive) / TURN_EASE);
  }
  const c = (((t + at) % cycle) + cycle) % cycle;
  const up = c < DIVE_SECONDS ? 1 - smooth(c / DEPTH_EASE) : smooth((c - DIVE_SECONDS) / DEPTH_EASE);
  const target = S.bodyY + (S.waterY - S.bodyY) * up;
  const dt = 1 / FPS;
  const xz = move(p, yaw, t === 0 ? 0 : SWIM * dt);
  // Ease from wherever the last step left it (after a flee, a bank) to the swim depth.
  const settle = smooth(t / 0.6);
  const y = from.y + (target - from.y) * settle;
  return { ...p, ...xz, y, yaw, wiggle: 0, phase: from.phase + t / info.loopSeconds };
} });
// Flee: puff up to float on top, BOUNCES bounces moving away, then shrink and settle.
const flee = () => ({ seconds: FLEE, event: "flee", pose: (from, t) => {
  const speed = (tt) => (tt < PUFF || tt > FLEE - PUFF ? 1 : FLEE_SPEED);
  let dist = 0;
  for (let s = 0; s < t; s += 0.01) dist += speed(s) * Math.min(0.01, t - s);
  const xz = move(from, from.yaw, dist);
  let y;
  if (t < PUFF) y = from.y + (floatY(xz.x) - from.y) * smooth(t / PUFF);
  else if (t < FLEE - PUFF) {
    const b = (t - PUFF) / ((FLEE - 2 * PUFF) / BOUNCES);
    y = floatY(xz.x) + BOUNCE_HIGH * Math.abs(Math.sin(Math.PI * b));
  } else y = floatY(xz.x) + (restY(xz.x) - floatY(xz.x)) * smooth((t - (FLEE - PUFF)) / PUFF);
  return { ...from, ...xz, y, wiggle: 0, phase: from.phase + t / info.loopSeconds };
} });
// Stranded: turn to face the river, wriggle to it, drop in and swim on.
const turnTo = (seconds, yaw) => ({ seconds, pose: (from, t) => ({ ...from, yaw: from.yaw + (yaw - from.yaw) * smooth(t / seconds),
  wiggle: Math.sin(2 * Math.PI * WRIGGLE_HZ * t) * WRIGGLE_TURN, phase: from.phase + 2.5 * t / info.loopSeconds }) });
const wriggle = (seconds) => ({ seconds, pose: (from, t) => {
  const xz = move(from, from.yaw, WRIGGLE_SPEED * t);
  // Over the edge it drops into the water and sinks to swimming depth.
  const over = smooth((S.bankEdge + 0.3 - xz.x) / 1.2);
  const y = S.bankTop + S.halfHeight + (S.bodyY - (S.bankTop + S.halfHeight)) * over;
  return { ...from, ...xz, y, wiggle: Math.sin(2 * Math.PI * WRIGGLE_HZ * t) * WRIGGLE_TURN * (1 - over),
    phase: from.phase + (2.5 - 1.5 * over) * t / info.loopSeconds };
} });

const clips = {
  "swim-then-flee.gif": { start: { x: -14, y: S.bodyY, z: 0, yaw: 0 },
    steps: [swim(6.0, [0, 40]), flee(), swim(3.0, [-35])], azimuth: -55, zoom: 1.15 },
  "bank-wriggle.gif": { start: { x: S.bankEdge - 3.8, y: S.bodyY, z: 0, yaw: -90 },
    steps: [swim(0.6), flee(), turnTo(0.8, 90), wriggle(3.8), swim(1.0)], azimuth: 20, zoom: 1.35 },
};

const tmp = join(outDir, "f");
mkdirSync(tmp, { recursive: true });
const server = createServer((req, res) => {
  const url = decodeURIComponent(req.url.split("?")[0]);
  const file = url === "/model.glb" ? glbPath : join(here, url);
  try { res.writeHead(200, { "content-type": { ".html": "text/html", ".js": "text/javascript" }[extname(file)] || "application/octet-stream" }); res.end(readFileSync(file)); }
  catch { res.writeHead(404).end(); }
}).listen(0);
const browser = await chromium.launch({ args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
for (const [name, clip] of Object.entries(clips)) {
  const poses = simulate(clip.start, clip.steps);
  const len = poses.length / FPS;
  // The whole fish rides one outer pivot at its middle: offset and turn per frame.
  const keys = poses.map((p, i) => [i / poses.length, [p.x, p.y - S.bodyY, p.z], [1, 1, 1], p.yaw + p.wiggle]);
  keys.push([1, keys.at(-1)[1], [1, 1, 1], keys.at(-1)[3]]);
  // Listed first, so it is the outermost pivot and everything else rides on it.
  const moving = [{ parts: fishParts, hinge: [0, S.bodyY, 0], axis: [0, 1, 0], keys, linear: true, seconds: len + 1e-3 }, ...info.moving];
  const page = await browser.newPage({ viewport: { width: 600, height: 600 } });
  await page.goto(`http://localhost:${server.address().port}/page.html`);
  await page.waitForFunction(() => window.ready);
  await page.evaluate(([i, s]) => window.setup("/model.glb", i, s), [{ ...info, moving, previewBackground: "#cfe6f2" }, 600]);
  const frames = [];
  for (const [i, p] of poses.entries()) {
    const f = join(tmp, `${name}-${String(i).padStart(3, "0")}.png`);
    await page.evaluate((o) => window.draw(o), { azimuth: clip.azimuth, elevation: 14, zoom: clip.zoom,
      aim: [p.x, p.y + 0.4, p.z], time: p.event ? p.eventT : 0, event: p.event, alwaysTime: ((p.phase % 1) + 1) % 1,
      seconds: i / FPS });
    await page.screenshot({ path: f });
    frames.push(f);
  }
  execFileSync("python3", [join(here, "sheet.py"), "--gif", join(outDir, name), ...frames]);
  await page.close();
}
await browser.close(); server.close();
console.log("written to", outDir);
