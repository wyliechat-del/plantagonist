// Blowfish previews: views.png (thin fish), puffed.png (the flee ball, same
// four views) and swim-then-flee.gif (two swim loops, the flee, a little more swim).
// Usage (from the repo root): node scripts/models/preview/blowfish-preview.mjs models/creatures/Blowfish.glb OUT_DIR
import { createRequire } from "node:module";
import { createServer } from "node:http";
import { readFileSync, mkdirSync } from "node:fs";
import { join, extname, resolve } from "node:path";
import { execFileSync } from "node:child_process";
const here = new URL(".", import.meta.url).pathname;
const { chromium } = createRequire(here + "/render.mjs")("playwright");
const [glbPath, outDir] = process.argv.slice(2).map((p) => resolve(p));
const info = JSON.parse(readFileSync(glbPath.replace(/\.glb$/, ".json"), "utf8"));
const tmp = join(outDir, "f");
mkdirSync(tmp, { recursive: true });
const server = createServer((req, res) => {
  const url = decodeURIComponent(req.url.split("?")[0]);
  const file = url === "/model.glb" ? glbPath : join(here, url);
  try { res.writeHead(200, { "content-type": { ".html": "text/html", ".js": "text/javascript" }[extname(file)] || "application/octet-stream" }); res.end(readFileSync(file)); }
  catch { res.writeHead(404).end(); }
}).listen(0);
const browser = await chromium.launch({ args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
const page = await browser.newPage({ viewport: { width: 600, height: 600 } });
await page.goto(`http://localhost:${server.address().port}/page.html`);
await page.waitForFunction(() => window.ready);
await page.evaluate(([i, s]) => window.setup("/model.glb", i, s), [{ ...info, previewBackground: "#d8eef7" }, 600]);
const shot = async (o, f) => { await page.evaluate((x) => window.draw(x), o); await page.screenshot({ path: f }); return f; };

const views = [["front", 0, 5], ["three-quarter", -40, 18], ["side", -90, 0], ["top", 180, 89]];
for (const [name, opts] of [["views", { alwaysTime: 0.1, zoom: 0.6 }], ["puffed", { event: "flee", time: 0.5, alwaysTime: 0.1, zoom: 1.0 }]]) {
  const files = [];
  for (const [v, azimuth, elevation] of views) files.push(await shot({ azimuth, elevation, ...opts }, join(tmp, `${name}-${v}.png`)));
  execFileSync("python3", [join(here, "sheet.py"), join(outDir, `${name}.png`), ...files]);
}

const fps = 25, loop = info.loopSeconds, flee = info.eventSeconds.flee;
const frames = [];
const parts = [[null, 2 * loop], ["flee", flee], [null, 0.8]];
let clock = 0;
for (const [event, seconds] of parts) {
  const N = Math.round(seconds * fps);
  for (let i = 0; i < N; i++) {
    const t = i / fps;
    const alwaysTime = ((clock + t) / loop) % 1;
    const f = join(tmp, `g${String(frames.length).padStart(3, "0")}.png`);
    frames.push(await shot({ azimuth: -50, elevation: 15, zoom: 1.0, event, time: event ? t / seconds : alwaysTime, alwaysTime }, f));
  }
  clock += seconds;
}
execFileSync("python3", [join(here, "sheet.py"), "--gif", join(outDir, "swim-then-flee.gif"), ...frames]);
await browser.close(); server.close();
console.log("written to", outDir);
