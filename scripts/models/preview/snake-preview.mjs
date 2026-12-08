// Extra previews for the snake (build 25G):
//   head.png          close-ups of the head: front, three quarter, side
//   flee-face.png     the head close up while coiled (if fleeFaceView is set)
//   slither-flee.gif  slithering, then the flee (coil and rattle), then
//                     slithering again, with the slither easing out and in
//                     over BLEND seconds as the game does.
// Usage (from the repo root):
//   node scripts/models/preview/snake-preview.mjs models/creatures/Snake.glb OUT_DIR [BEFORE] [AFTER]
import { createRequire } from "node:module";
import { createServer } from "node:http";
import { readFileSync, mkdirSync } from "node:fs";
import { resolve, dirname, extname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { execFileSync } from "node:child_process";

const { chromium } = createRequire(import.meta.url)("playwright");
const here = dirname(fileURLToPath(import.meta.url));
const [glbPath, outDir] = process.argv.slice(2, 4).map((p) => resolve(p));
const BEFORE = Number(process.argv[4] || 1.6);
const AFTER = Number(process.argv[5] || 1.6);
const BLEND = 0.2;
const FRAME = 0.04;
const info = JSON.parse(readFileSync(glbPath.replace(/\.glb$/, ".json"), "utf8"));
mkdirSync(outDir, { recursive: true });

const types = { ".html": "text/html", ".js": "text/javascript", ".glb": "model/gltf-binary" };
const server = createServer((req, res) => {
  const url = decodeURIComponent(req.url.split("?")[0]);
  const file = url === "/model.glb" ? glbPath : join(here, url);
  try {
    res.writeHead(200, { "content-type": types[extname(file)] || "application/octet-stream" });
    res.end(readFileSync(file));
  } catch {
    res.writeHead(404).end();
  }
}).listen(0);
const SIZE = 600;
const browser = await chromium.launch({ args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
const page = await browser.newPage({ viewport: { width: SIZE, height: SIZE } });
await page.goto(`http://localhost:${server.address().port}/page.html`);
await page.waitForFunction(() => window.ready);
await page.evaluate(([i, s]) => window.setup("/model.glb", i, s), [info, SIZE]);
const tmp = join(outDir, "snake-frames");
mkdirSync(tmp, { recursive: true });
async function shot(opts, file) {
  await page.evaluate((o) => window.draw(o), opts);
  await page.screenshot({ path: file });
  return file;
}

// Head close-ups, tongue out (a quarter of the way into a flick).
const head = info.headView;
const files = [];
for (const [i, [azimuth, elevation]] of [[0, 8], [-40, 18], [-90, 0]].entries()) {
  files.push(await shot({ azimuth, elevation, aim: head.aim, zoom: head.zoom, time: 0.15, seconds: 0.3 }, join(tmp, `head-${i}.png`)));
}
execFileSync("python3", [join(here, "sheet.py"), join(outDir, "head.png"), ...files]);

// The flee face (squint, crossed eyes) close up, mid coil.
if (info.fleeFaceView) {
  const ff = [];
  for (const [i, [azimuth, elevation]] of [[0, 5], [-35, 12]].entries()) {
    ff.push(await shot({ azimuth, elevation, aim: info.fleeFaceView.aim, zoom: info.fleeFaceView.zoom,
      event: "flee", time: 0.5, seconds: 0.75 }, join(tmp, `face-${i}.png`)));
  }
  execFileSync("python3", [join(here, "sheet.py"), join(outDir, "flee-face.png"), ...ff]);
}

// Slither, flee, slither.
const flee = info.eventSeconds.flee;
const view = info.eventViews.flee;
const frames = [];
let n = 0;
const clock = (t) => (t / info.loopSeconds) % 1;
for (let t = 0; t < BEFORE - 1e-6; t += FRAME) {
  frames.push(await shot({ ...view, time: clock(t), alwaysTime: clock(t), seconds: t }, join(tmp, `f-${String(n++).padStart(3, "0")}.png`)));
}
for (let f = 0; f <= flee + 1e-6; f += FRAME) {
  const t = BEFORE + f;
  const still = Math.min(1, Math.max(0, 1 - f / BLEND, (f - (flee - BLEND)) / BLEND));
  frames.push(await shot({ ...view, event: "flee", time: Math.min(f / flee, 1), alwaysTime: clock(t),
    stillBlend: still, seconds: t }, join(tmp, `f-${String(n++).padStart(3, "0")}.png`)));
}
for (let f = 0; f < AFTER - 1e-6; f += FRAME) {
  const t = BEFORE + flee + f;
  frames.push(await shot({ ...view, time: clock(t), alwaysTime: clock(t), seconds: t }, join(tmp, `f-${String(n++).padStart(3, "0")}.png`)));
}
execFileSync("python3", [join(here, "sheet.py"), "--gif", join(outDir, "slither-flee.gif"), ...frames]);
await browser.close();
server.close();
console.log(`written to ${outDir} (${frames.length} frames)`);
