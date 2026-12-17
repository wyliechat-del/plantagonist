// The bombardier beetle's preview clip: it walks, a plant (a green stand-in)
// comes close, it spins tail to the plant, squirts liquid fire at it, opens
// its wing cases and flies up and away, then lands. The drops and the flight
// are drawn from BombardierBeetle.json's "squirt" and "flight", the way the
// game makes them.
// Usage (from the repo root):
//   node scripts/models/preview/beetle-clip.mjs models/creatures/BombardierBeetle.glb OUT_DIR [gif name]
// Env: AZ / EL camera angles (default -70, 18), ZOOM (default 1.7), CLOSE=1 for a still close-up of the face.
import { createRequire } from "node:module";
import { createServer } from "node:http";
import { readFileSync, mkdirSync } from "node:fs";
import { join, extname } from "node:path";
import { execFileSync } from "node:child_process";
const here = new URL(".", import.meta.url).pathname;
const { chromium } = createRequire(here + "/render.mjs")("playwright");
const [glbPath, outDir, gifName = "beetle-walk-then-flee.gif"] = process.argv.slice(2);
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
  const aim = process.env.CLOSE === "tail" ? [0, 1.0, 1.0] : [0, 1.0, -1.4];
  for (const [name, az, el] of shots) {
    await page.evaluate((o) => window.draw(o), { azimuth: az, elevation: el, zoom: process.env.CLOSE === "tail" ? 0.55 : 0.42, aim });
    await page.screenshot({ path: join(outDir, `${name}.png`), clip: { x: 0, y: 0, width: 500, height: 500 } });
  }
  await browser.close(); server.close();
  process.exit(0);
}


const Q = info.squirt, F = info.flight;
const FPS = 25;
const loops = Number(process.env.LOOPS || 4);
const walkSeconds = loops * info.loopSeconds;
const flee = info.eventSeconds.flee;
const holdSeconds = 0.8;
const speed = info.walkSpeed;
let seed = 7;
const rand = () => ((seed = (seed * 16807) % 2147483647) / 2147483647);
const stop = [0, 0, -speed * walkSeconds];
const plant = [3.0, 0, stop[2] - 3.4];
const turnTo = (Math.atan2(plant[0] - stop[0], plant[2] - stop[2]) * 180) / Math.PI;
const turnAt = (t) => {
  if (t < walkSeconds) return 0;
  let f = Math.min(1, (t - walkSeconds) / info.spinSeconds);
  f = f * f * (3 - 2 * f);
  return turnTo * f;
};
const ease = (f) => { f = Math.min(1, Math.max(0, f)); return f * f * (3 - 2 * f); };
// The flight: away from the plant (model -z after the turn) and up, as the game does.
const away = (() => { const a = (turnTo * Math.PI) / 180; return [-Math.sin(a), 0, -Math.cos(a)]; })();
const posAt = (t) => {
  const p = [0, 0, -speed * Math.min(t, walkSeconds)];
  if (t <= walkSeconds) return p;
  const u = (t - walkSeconds) / flee;
  const go = ease((u - F.start) / (F.land - F.start)) * F.distance;
  let h = 0;
  if (u > F.start && u < F.land) h = u < F.up ? ease((u - F.start) / (F.up - F.start)) : u < F.down ? 1 : 1 - ease((u - F.down) / (F.land - F.down));
  return [p[0] + away[0] * go, h * F.height, p[2] + away[2] * go];
};
const toWorld = (p, t) => {
  const a = (turnAt(t) * Math.PI) / 180, o = posAt(t);
  return [o[0] + p[0] * Math.cos(a) + p[2] * Math.sin(a), o[1] + p[1], o[2] - p[0] * Math.sin(a) + p[2] * Math.cos(a)];
};
const drops = [];
let k = 0;
for (let t = Q.start; t < Q.start + Q.seconds; t += Q.every, k++) {
  const T = walkSeconds + t;
  const at = toWorld(Q.from, T);
  const a = (turnAt(T) * Math.PI) / 180;
  const back = [Math.sin(a), 0, Math.cos(a)], side = [Math.cos(a), 0, -Math.sin(a)];
  const sx = (rand() * 2 - 1) * Q.spread, sy = (rand() * 2 - 1) * Q.spread;
  drops.push({ born: T, at, vel: [back[0] * Q.speed + side[0] * sx, Q.up + sy, back[2] * Q.speed + side[2] * sx], colour: Q.colours[k % Q.colours.length] });
}
function dropsAt(t) {
  const out = [];
  for (const d of drops) {
    const a = t - d.born;
    if (a < 0 || a > Q.life) continue;
    const at = [d.at[0] + d.vel[0] * a, Math.max(0.05, d.at[1] + d.vel[1] * a - 0.5 * Q.gravity * a * a), d.at[2] + d.vel[2] * a];
    const size = Q.size + (Q.sizeEnd - Q.size) * (a / Q.life);
    const left = 1 - a / Q.life;
    out.push({ at, r: size / 2, colour: d.colour, opacity: Math.min(1, left / Q.fade) });
  }
  return out;
}
const ground = [{ box: [60, 0.1, 60], at: [0, -0.05, -10], colour: [170, 205, 120] }];
for (let z = 10; z > -30; z -= 1) ground.push({ box: [60, 0.02, 0.1], at: [0, 0.01, z], colour: [140, 180, 95] });
const plantBits = [
  { box: [0.25, 1.6, 0.25], at: [plant[0], 0.8, plant[2]], colour: [60, 120, 50] },
  { r: 0.9, at: [plant[0], 2.2, plant[2]], colour: [80, 170, 70] },
];
const land = posAt(walkSeconds + flee);
const total = walkSeconds + flee + holdSeconds;
const frames = [];
const az = Number(process.env.AZ || -70), el = Number(process.env.EL || 28), zoom = Number(process.env.ZOOM || 3.1);
for (let i = 0; i < Math.round(total * FPS); i++) {
  const t = i / FPS;
  const walking = t < walkSeconds;
  const o = posAt(t);
  const extras = [...ground, ...dropsAt(t)];
  if (t > walkSeconds - 1.2) extras.push(...plantBits);
  const f = join(outDir, "f", `${String(i).padStart(3, "0")}.png`);
  // The camera follows along the ground, halfway up the flight.
  // Walking it follows the beetle; in the flee it holds still over the
  // middle of the plant, the turn spot and the landing spot (FOLLOW=1: it
  // stays on the beetle, close).
  const c = walking || process.env.FOLLOW ? [o[0], 0.9 + o[1], o[2]] : [(plant[0] + land[0]) / 2, 1.8, (plant[2] + land[2]) / 2];
  await page.evaluate((opt) => window.draw(opt), {
    azimuth: az, elevation: el, zoom: walking || process.env.FOLLOW ? zoom * 0.7 : zoom, aim: c,
    time: walking ? (t / info.loopSeconds) % 1 : Math.min(0.9999, (t - walkSeconds) / flee),
    event: walking ? null : "flee", seconds: t,
    place: { offset: o, turn: turnAt(t) }, extras,
  });
  await page.screenshot({ path: f, clip: { x: 0, y: 0, width: 500, height: 500 } });
  frames.push(f);
}
execFileSync("python3", [join(here, "sheet.py"), "--gif", join(outDir, gifName), ...frames]);
await browser.close(); server.close();
