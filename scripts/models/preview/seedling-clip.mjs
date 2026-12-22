// Films the Seedling: the starting animation ("wake") or walking and
// jumping ("move"). Usage (from the repo root):
//   node scripts/models/preview/seedling-clip.mjs models/plants/Seedling.glb OUT_DIR wake|move [name]
// Env: AT="0,1.2,4.6" draws only those times (seconds) as one contact sheet,
// SIZE="640x640", VIEW='{"azimuth":0,"distance":6}' overrides the camera.
import { createRequire } from "node:module";
import { createServer } from "node:http";
import { readFileSync, writeFileSync, mkdirSync, rmSync } from "node:fs";
import { join, extname } from "node:path";
import { execFileSync } from "node:child_process";
import { simulate } from "./seedling-motion.mjs";
const here = new URL(".", import.meta.url).pathname;
const { chromium } = createRequire(here + "/render.mjs")("playwright");
const [glbPath, outDir, clip = "wake", name = clip] = process.argv.slice(2);
const info = JSON.parse(readFileSync(glbPath.replace(/\.glb$/, ".json"), "utf8"));
const [w, h] = (process.env.SIZE || "640x640").split("x").map(Number);
const FPS = 25;
const dir = join(outDir, `frames-${name}`);
rmSync(dir, { recursive: true, force: true });
mkdirSync(dir, { recursive: true });
const server = createServer((req, res) => {
  const url = decodeURIComponent(req.url.split("?")[0]);
  try {
    const file = url === "/model.glb" ? glbPath : join(here, url);
    const body = readFileSync(file);
    res.writeHead(200, { "content-type": { ".html": "text/html", ".js": "text/javascript" }[extname(file)] || "application/octet-stream" });
    res.end(body);
  } catch { res.writeHead(404).end(); }
}).listen(0);
const browser = await chromium.launch({ args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
const page = await browser.newPage({ viewport: { width: w, height: h } });
page.on("pageerror", (e) => console.error(e.message));
await page.goto(`http://localhost:${server.address().port}/seedling.html`);
await page.waitForFunction(() => window.ready);
await page.evaluate(([i, a, b]) => window.setup("/model.glb", i, a, b), [info, w, h]);
let { frames } = simulate(info, clip, FPS);
if (process.env.AT) frames = process.env.AT.split(",").map((t) => frames[Math.min(frames.length - 1, Math.round(t * FPS))]);
const extra = JSON.parse(process.env.VIEW || "{}");
const files = [];
for (const [i, f] of frames.entries()) {
  const url = await page.evaluate(([p, v]) => window.frame(p, v), [f, { ...f.view, ...extra }]);
  const file = join(dir, `${String(i).padStart(3, "0")}.jpg`);
  writeFileSync(file, Buffer.from(url.split(",")[1], "base64"));
  files.push(file);
}
await browser.close();
server.close();
if (process.env.AT) {
  const cols = Math.min(files.length, Number(process.env.COLS || 4));
  execFileSync("ffmpeg", ["-y", "-loglevel", "error", "-i", join(dir, "%03d.jpg"), "-vf", `tile=${cols}x${Math.ceil(files.length / cols)}`,
    "-frames:v", "1", join(outDir, `${name}.png`)]);
} else {
  execFileSync("ffmpeg", ["-y", "-loglevel", "error", "-framerate", String(FPS), "-i", join(dir, "%03d.jpg"), "-filter_complex",
    "split[a][b];[a]palettegen=max_colors=128:stats_mode=full[p];[b][p]paletteuse=dither=bayer:bayer_scale=5:diff_mode=rectangle", "-loop", "0", join(outDir, `${name}.gif`)]);
}
console.log(files.length, "frames");
