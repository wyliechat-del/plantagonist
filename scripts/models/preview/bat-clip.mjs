// The bat flying: the normal loop (flaps, then a glide) twice, then the flee
// (fast flaps up to twice its height, a 2 s glide back down), with the
// ground below (a level 2 plant's height under it) streaming past at the
// flying speed so the speed shows.
// Usage (from the repo root): node scripts/models/preview/bat-clip.mjs models/creatures/Bat.glb OUT_DIR [gif name]
// Env: AZ, EL (camera), ZOOM, AIMY (camera aim height), FLEE=0 (no flee), SPEED (studs a second), HEIGHT (studs above the ground), LOOPS.
import { createRequire } from "node:module";
import { createServer } from "node:http";
import { readFileSync, mkdirSync } from "node:fs";
import { join, extname } from "node:path";
import { execFileSync } from "node:child_process";
const here = new URL(".", import.meta.url).pathname;
const { chromium } = createRequire(here + "/render.mjs")("playwright");
const [glbPath, outDir, gifName = "bat-fly-then-flee.gif"] = process.argv.slice(2);
const info = JSON.parse(readFileSync(glbPath.replace(/\.glb$/, ".json"), "utf8"));
mkdirSync(join(outDir, "f"), { recursive: true });
const server = createServer((req, res) => {
  const url = decodeURIComponent(req.url.split("?")[0]);
  const file = url === "/model.glb" ? glbPath : join(here, url);
  try { res.writeHead(200, { "content-type": { ".html": "text/html", ".js": "text/javascript" }[extname(file)] || "application/octet-stream" }); res.end(readFileSync(file)); }
  catch { res.writeHead(404).end(); }
}).listen(0);
const browser = await chromium.launch({ args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
const page = await browser.newPage({ viewport: { width: 500, height: 500 } });
await page.goto(`http://localhost:${server.address().port}/page.html`);
await page.waitForFunction(() => window.ready);
await page.evaluate(([i, s]) => window.setup("/model.glb", i, s), [info, 500]);
const speed = Number(process.env.SPEED || 12), height = Number(process.env.HEIGHT || 6);
const loops = Number(process.env.LOOPS || 2);
const flee = process.env.FLEE !== "0";
const parts = [...Array(loops)].map(() => [null, info.loopSeconds]).concat(flee ? [["flee", info.eventSeconds.flee]] : []);
// Ground: stripes 4 studs deep, light and dark, moving back past the bat.
function ground(t) {
  const out = [];
  const shift = (t * speed) % 8;
  for (let z = -120; z <= 120; z += 8) {
    out.push({ box: [300, 0.2, 4], at: [0, -height - 0.1, z + shift], colour: [120, 170, 80] });
    out.push({ box: [300, 0.2, 4], at: [0, -height - 0.1, z + 4 + shift], colour: [100, 150, 65] });
  }
  return out;
}
const frames = [];
let clock = 0;
for (const [event, seconds] of parts) {
  const N = Math.round(seconds * 25);
  for (let i = 0; i < N; i++) {
    const f = join(outDir, "f", `${String(frames.length).padStart(3, "0")}.png`);
    await page.evaluate((o) => window.draw(o), {
      azimuth: Number(process.env.AZ || -50), elevation: Number(process.env.EL || 14), zoom: Number(process.env.ZOOM || 2.0),
      aim: [0, Number(process.env.AIMY || 1.5), 0], time: i / N, event, seconds: i / 25, extras: ground(clock),
    });
    await page.screenshot({ path: f, clip: { x: 0, y: 0, width: 500, height: 500 } });
    frames.push(f);
    clock += 1 / 25;
  }
}
execFileSync("python3", [join(here, "sheet.py"), "--gif", join(outDir, gifName), ...frames]);
await browser.close();
server.close();
console.log("written", join(outDir, gifName), frames.length, "frames");
