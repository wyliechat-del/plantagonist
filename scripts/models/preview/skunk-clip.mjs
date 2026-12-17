// The skunk's preview clip: it trots along leaving its orange trail, a
// plant (a green stand-in) comes close, it spins tail to the plant, lifts
// its tail and sprays. The puffs are drawn from Skunk.json's "puffs" the
// way the game makes them.
// Usage (from the repo root):
//   node scripts/models/preview/skunk-clip.mjs models/creatures/Skunk.glb OUT_DIR [gif name]
// Env: AZ / EL camera angles (default -70, 18), ZOOM (default 1.7), CLOSE=1 for a still close-up of the face.
import { createRequire } from "node:module";
import { createServer } from "node:http";
import { readFileSync, mkdirSync } from "node:fs";
import { join, extname } from "node:path";
import { execFileSync } from "node:child_process";
const here = new URL(".", import.meta.url).pathname;
const { chromium } = createRequire(here + "/render.mjs")("playwright");
const [glbPath, outDir, gifName = "skunk-walk-then-flee.gif"] = process.argv.slice(2);
const info = JSON.parse(readFileSync(glbPath.replace(/\.glb$/, ".json"), "utf8"));
mkdirSync(join(outDir, "f"), { recursive: true });
const server = createServer((req, res) => {
  const url = decodeURIComponent(req.url.split("?")[0]);
  const file = url === "/model.glb" ? glbPath : join(here, url);
  try { res.writeHead(200, { "content-type": { ".html": "text/html", ".js": "text/javascript" }[extname(file)] || "application/octet-stream" }); res.end(readFileSync(file)); }
  catch { res.writeHead(404).end(); }
}).listen(0);
const browser = await chromium.launch({ args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
const page = await browser.newPage({ viewport: { width: 700, height: 500 } });
await page.goto(`http://localhost:${server.address().port}/page.html`);
await page.waitForFunction(() => window.ready);
await page.evaluate(([i, s]) => window.setup("/model.glb", i, s), [info, 500]);

if (process.env.CLOSE) {
  // CLOSE=1: the face; CLOSE=tail: where the back stripe meets the tail.
  const shots = process.env.CLOSE === "tail"
    ? [["tail-side", -90, 10], ["tail-back", -140, 30], ["tail-top", -60, 45]]
    : [["face-front", 0, 8], ["face-three-quarter", -35, 12]];
  const aim = process.env.CLOSE === "tail" ? [0, 1.8, 1.2] : [0, 1.7, -1.6];
  for (const [name, az, el] of shots) {
    await page.evaluate((o) => window.draw(o), { azimuth: az, elevation: el, zoom: process.env.CLOSE === "tail" ? 0.55 : 0.42, aim });
    await page.screenshot({ path: join(outDir, `${name}.png`), clip: { x: 0, y: 0, width: 500, height: 500 } });
  }
  await browser.close(); server.close();
  process.exit(0);
}

const P = info.puffs;
const see = 1 - P.transparency;
const FPS = 25;
const loops = Number(process.env.LOOPS || 5);
const walkSeconds = loops * info.loopSeconds;
const flee = info.eventSeconds.flee;
const holdSeconds = 1.2;
const speed = info.walkSpeed;
// Seeded random, so the clip is the same every run.
let seed = 7;
const rand = () => ((seed = (seed * 16807) % 2147483647) / 2147483647);
const stop = [0, 0, -speed * walkSeconds];          // where the walk ends
const plant = [3.2, 0, stop[2] - 3.4];               // the stand-in plant
// Facing away from the plant: forward (0, 0, -1) turned by t degrees about
// up is (-sin t, 0, -cos t), so t = atan2(dx, dz) of the plant's offset.
const turnTo = (Math.atan2(plant[0] - stop[0], plant[2] - stop[2]) * 180) / Math.PI;
const turnAt = (t) => {
  if (t < walkSeconds) return 0;
  let f = Math.min(1, (t - walkSeconds) / info.spinSeconds);
  f = f * f * (3 - 2 * f);
  return turnTo * f;
};
const posAt = (t) => [0, 0, -speed * Math.min(t, walkSeconds)];
const toWorld = (p, t) => {
  const a = (turnAt(t) * Math.PI) / 180, o = posAt(t);
  // three.js turn about +y: x' = x cos + z sin, z' = -x sin + z cos
  return [o[0] + p[0] * Math.cos(a) + p[2] * Math.sin(a), o[1] + p[1], o[2] - p[0] * Math.sin(a) + p[2] * Math.cos(a)];
};
// Puffs: { born, at, vel, stopAt, size, sizeEnd, life, rise }.
const puffs = [];
const tr = P.trail;
for (let t = 0; t < walkSeconds; t += tr.every) {
  const at = toWorld(tr.from, t);
  at[0] += (rand() * 2 - 1) * tr.spread;
  at[1] += (rand() * 2 - 1) * tr.spread * tr.upShare;
  at[2] += (rand() * 2 - 1) * tr.spread;
  puffs.push({ born: t, at, vel: [0, tr.rise, 0], stopAt: tr.life, size: tr.size, sizeEnd: tr.sizeEnd, life: tr.life, grow: tr.life, fade: tr.fade });
}
const sp = P.spray;
for (let t = sp.start; t < sp.start + sp.seconds; t += sp.every) {
  const T = walkSeconds + t;
  const at = toWorld(sp.from, T);
  const a = (turnAt(T) * Math.PI) / 180;
  const back = [Math.sin(a), 0, Math.cos(a)];      // model +z in the world
  const side = [Math.cos(a), 0, -Math.sin(a)];
  const s = (rand() * 2 - 1) * sp.spread;
  const vel = [back[0] * sp.speed + side[0] * s * sp.sideSpread, sp.up + (rand() * 2 - 1) * sp.spread * sp.upSpread, back[2] * sp.speed + side[2] * s * sp.sideSpread];
  puffs.push({ born: T, at, vel, stopAt: sp.reach / sp.speed, size: sp.size, sizeEnd: sp.sizeEnd, life: sp.life, grow: sp.reach / sp.speed, fade: sp.fade });
}
function puffsAt(t) {
  const out = [];
  for (const p of puffs) {
    const a = t - p.born;
    if (a < 0 || a > p.life) continue;
    const m = Math.min(a, p.stopAt);
    const at = p.at.map((v, i) => v + p.vel[i] * m);
    const g = Math.min(1, a / p.grow);
    const d = p.size + (p.sizeEnd - p.size) * Math.sqrt(g);
    // Full strength, then fading out over the last `fade` of its life.
    const left = 1 - a / p.life;
    out.push({ at, r: d / 2, colour: P.colour, opacity: see * Math.min(1, left / p.fade) });
  }
  return out;
}
const ground = [{ box: [60, 0.1, 60], at: [0, -0.05, -10], colour: [170, 205, 120] }];
for (let z = 10; z > -30; z -= 2) ground.push({ box: [60, 0.02, 0.12], at: [0, 0.01, z], colour: [140, 180, 95] });
const plantBits = [
  { box: [0.25, 1.6, 0.25], at: [plant[0], 0.8, plant[2]], colour: [60, 120, 50] },
  { r: 0.9, at: [plant[0], 2.2, plant[2]], colour: [80, 170, 70] },
];
const total = walkSeconds + flee + holdSeconds;
const frames = [];
const az = Number(process.env.AZ || -70), el = Number(process.env.EL || 18), zoom = Number(process.env.ZOOM || 1.7);
for (let i = 0; i < Math.round(total * FPS); i++) {
  const t = i / FPS;
  const walking = t < walkSeconds;
  const o = posAt(t);
  // The plant slides in from off screen during the last second of the walk.
  const extras = [...ground, ...puffsAt(t)];
  if (t > walkSeconds - 1.2) extras.push(...plantBits);
  const f = join(outDir, "f", `${String(i).padStart(3, "0")}.png`);
  await page.evaluate((opt) => window.draw(opt), {
    azimuth: az, elevation: el, zoom,
    aim: [o[0] + (walking ? 0 : plant[0] * 0.3), 1.4, o[2] + (walking ? 0 : (plant[2] - o[2]) * 0.3)],
    time: walking ? (t / info.loopSeconds) % 1 : Math.min(0.9999, (t - walkSeconds) / flee),
    event: walking ? null : "flee",
    place: { offset: o, turn: turnAt(t) }, extras,
  });
  await page.screenshot({ path: f, clip: { x: 0, y: 0, width: 500, height: 500 } });
  frames.push(f);
}
execFileSync("python3", [join(here, "sheet.py"), "--gif", join(outDir, gifName), ...frames]);
await browser.close(); server.close();
