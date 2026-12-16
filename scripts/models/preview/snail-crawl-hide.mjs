// One clip of the snail crawling, then hiding in its shell (Wylie, build 25D):
// `CRAWL` seconds of crawl, the fright hop into the shell, `HIDE` seconds
// hidden and shaking, then coming back out. The crawl eases out over
// `BLEND` seconds as the fright starts, as in the game.
// Usage (from the repo root):
//   node scripts/models/preview/snail-crawl-hide.mjs models/creatures/Snail.glb OUT.gif [CRAWL] [HIDE]
import { createRequire } from "node:module";
import { createServer } from "node:http";
import { readFileSync, mkdirSync } from "node:fs";
import { resolve, dirname, extname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { execFileSync } from "node:child_process";

const { chromium } = createRequire(import.meta.url)("playwright");
const here = dirname(fileURLToPath(import.meta.url));
const [glbPath, outGif] = process.argv.slice(2, 4).map((p) => resolve(p));
const CRAWL = Number(process.argv[4] || 1.5);
const HIDE = Number(process.argv[5] || 1);
const BLEND = 0.2;   // SnailModel.blendSeconds
const FRAME = 0.04;  // 40 ms a frame (sheet.py)
const info = JSON.parse(readFileSync(glbPath.replace(/\.glb$/, ".json"), "utf8"));
const total = info.eventSeconds.fright;              // hop + shake + out
const hop = info.hopSeconds ?? 0.4, out = info.outSeconds ?? 0.5;
const outStart = total - out;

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

// Frame list: [crawl seconds, crawl blend, fright seconds or null].
const plan = [];
for (let t = 0; t < CRAWL - 1e-6; t += FRAME) plan.push([t, 1, null]);
// Fright: the hop and `HIDE` seconds hidden, then a jump to the way out.
for (let f = 0; f < hop + HIDE - 1e-6; f += FRAME) plan.push([CRAWL + f, Math.max(0, 1 - f / BLEND), f]);
for (let f = outStart; f <= total + 1e-6; f += FRAME) plan.push([0, 0, Math.min(f, total)]);

const tmp = join(dirname(outGif), "crawl-hide-frames");
mkdirSync(tmp, { recursive: true });
const view = info.eventViews?.fright || { azimuth: -30, elevation: 10 };
const frames = [];
for (const [i, [crawl, blend, fright]] of plan.entries()) {
  const f = join(tmp, `f-${String(i).padStart(3, "0")}.png`);
  await page.evaluate((o) => window.draw(o), {
    ...view,
    hide: info.previewOnly?.filter((n) => n !== "PreviewGround") || [],
    // Fright share 0 is its rest pose, with the preview ground showing.
    event: "fright",
    time: (fright ?? 0) / total,
    alwaysTime: (crawl / info.loopSeconds) % 1,
    alwaysBlend: blend,
  });
  await page.screenshot({ path: f });
  frames.push(f);
}
execFileSync("python3", [join(here, "sheet.py"), "--gif", outGif, ...frames]);
await browser.close();
server.close();
console.log(`${frames.length} frames (${(frames.length * FRAME).toFixed(2)} s) written to ${outGif}`);
