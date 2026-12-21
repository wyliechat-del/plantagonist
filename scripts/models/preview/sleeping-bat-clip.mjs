// The sleeping bat hanging from a branch: stills (START, frames listed in
// STILLS) or one whole loop as a GIF (rocks, then the wing stretch).
// Usage (from the repo root): node scripts/models/preview/sleeping-bat-clip.mjs models/creatures/SleepingBat.glb OUT_DIR [gif name]
// Env: AZ, EL (camera), ZOOM, AIMY (camera aim height), FPS (GIF frames a second), STILLS ("t1,t2,..." seconds: PNGs only).
import { createRequire } from "node:module";
import { createServer } from "node:http";
import { readFileSync, mkdirSync } from "node:fs";
import { join, extname } from "node:path";
import { execFileSync } from "node:child_process";
const here = new URL(".", import.meta.url).pathname;
const { chromium } = createRequire(here + "/render.mjs")("playwright");
const [glbPath, outDir, gifName = "sleeping-bat.gif"] = process.argv.slice(2);
const info = JSON.parse(readFileSync(glbPath.replace(/\.glb$/, ".json"), "utf8"));
mkdirSync(join(outDir, "f"), { recursive: true });
const server = createServer((req, res) => {
  const url = decodeURIComponent(req.url.split("?")[0]);
  const file = url === "/model.glb" ? glbPath : join(here, url);
  try { res.writeHead(200, { "content-type": { ".html": "text/html", ".js": "text/javascript" }[extname(file)] || "application/octet-stream" }); res.end(readFileSync(file)); }
  catch { res.writeHead(404).end(); }
}).listen(0);
const size = 500;
const browser = await chromium.launch({ args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
const page = await browser.newPage({ viewport: { width: size, height: size } });
await page.goto(`http://localhost:${server.address().port}/page.html`);
await page.waitForFunction(() => window.ready);
await page.evaluate(([i, s]) => window.setup("/model.glb", i, s), [info, size]);
// The branch the feet hold (preview only).
const branch = [{ box: [7, 0.3, 0.3], at: [0, 0.2, 0.05], colour: [110, 78, 48] }];
const view = (t) => ({
  azimuth: Number(process.env.AZ || -30), elevation: Number(process.env.EL || 8), zoom: Number(process.env.ZOOM || 1.6),
  aim: [0, Number(process.env.AIMY || -1.4), 0], time: (t % info.loopSeconds) / info.loopSeconds, seconds: t, extras: branch,
});
if (process.env.STILLS) {
  for (const t of process.env.STILLS.split(",").map(Number)) {
    const f = join(outDir, `still-${t}.png`);
    await page.evaluate((o) => window.draw(o), view(t));
    await page.screenshot({ path: f, clip: { x: 0, y: 0, width: size, height: size } });
    console.log("written", f);
  }
} else {
  const fps = Number(process.env.FPS || 12.5);
  const frames = [];
  const N = Math.round(info.loopSeconds * fps);
  for (let i = 0; i < N; i++) {
    const f = join(outDir, "f", `${String(i).padStart(3, "0")}.png`);
    await page.evaluate((o) => window.draw(o), view(i / fps));
    await page.screenshot({ path: f, clip: { x: 0, y: 0, width: size, height: size } });
    frames.push(f);
  }
  const gif = "import sys\nfrom PIL import Image\nf=[Image.open(x).convert('RGB') for x in sys.argv[3:]]\nf[0].save(sys.argv[1],save_all=True,append_images=f[1:],duration=int(sys.argv[2]),loop=0)";
  execFileSync("python3", ["-c", gif, join(outDir, gifName), String(Math.round(1000 / fps)), ...frames]);
  console.log("written", join(outDir, gifName), frames.length, "frames");
}
await browser.close();
server.close();
