// Close-up clips of the toad with the camera following it along the ground.
// Usage (from the repo root): node scripts/models/preview/creature-clip.mjs MODEL.glb OUT_DIR [gif name] [aim height] [aim z] [zoom]
// One clip: the normal loop, then the flee, then a short hold (camera follows "travel" movers if any).
import { createRequire } from "node:module";
import { createServer } from "node:http";
import { readFileSync, mkdirSync } from "node:fs";
import { join, extname } from "node:path";
import { execFileSync } from "node:child_process";
const here = new URL(".", import.meta.url).pathname;
const { chromium } = createRequire(here + "/render.mjs")("playwright");
const [glbPath, outDir] = process.argv.slice(2);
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
function travelAt(keys, t) {
  let i = 0;
  while (i < keys.length - 2 && t > keys[i + 1][0]) i++;
  const [t0, o0] = keys[i], [t1, o1] = keys[i + 1];
  let f = Math.min(1, Math.max(0, (t - t0) / (t1 - t0)));
  f = f * f * (3 - 2 * f);
  return o0[2] + (o1[2] - o0[2]) * f;
}
// One clip: a normal loop (hops, sit, tongue), then the flee (two leaps),
// then a short hold on the landing. The ground stripes are 1 stud apart and
// the hop and leap lengths are whole studs, so the toad going back to the
// start of its own path between the two is not visible.
const still = { keys: [[0, [0, 0, 0], [1, 1, 1], 0], [1, [0, 0, 0], [1, 1, 1], 0]] };
const normal = info.moving.find((m) => m.travel && !m.onEvent) || still;
const flee = info.moving.find((m) => m.travel && m.onEvent === "flee") || still;
// AZ / EL (env) set the camera's azimuth and elevation (default -65, 12).
// LOOPS=n (env) plays the normal loop n times before the flee (the bull ant's walk is short).
const loops = Number(process.env.LOOPS || 1);
const parts = [...Array(loops)].map(() => [null, normal, info.loopSeconds]).concat([
  ["flee", flee, info.eventSeconds.flee],
  ["flee", flee, 0.6],   // hold: the last flee pose
]);
const frames = [];
for (const [event, mv, seconds] of parts) {
  const hold = frames.length && seconds === 0.6;
  const N = Math.round(seconds * 25);
  for (let i = 0; i < N; i++) {
    const real = i / 25;
    const time = hold ? 0.9999 : real / seconds;
    const z = travelAt(mv.keys, time);
    const f = join(outDir, "f", `${String(frames.length).padStart(3, "0")}.png`);
    await page.evaluate((o) => window.draw(o), { azimuth: Number(process.env.AZ || -65), elevation: Number(process.env.EL || 12), zoom: Number(process.argv[7] || 1.3), aim: [0, Number(process.argv[5] || 2.0), z + Number(process.argv[6] || 0.3)], time, event, seconds: real });
    await page.screenshot({ path: f, clip: { x: 0, y: 0, width: 500, height: 500 } });   // the canvas is 500 square
    frames.push(f);
  }
}
execFileSync("python3", [join(here, "sheet.py"), "--gif", join(outDir, process.argv[4] || "normal-then-flee.gif"), ...frames]);
await browser.close(); server.close();
