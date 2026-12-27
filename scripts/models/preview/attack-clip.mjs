// Films the looks of power up attacks (attack-frames.luau runs the game's own
// Rules, so Lune must be installed) on a Seedling and a Saplodocus.
// Usage (from the repo root): node scripts/models/preview/attack-clip.mjs OUT_DIR name
// Env: FAMILY="Slash" (Venom if not given; "Special" is the Blowfish ball and the Centipede dash), LEVEL="5" (who throws the Slash blades), AT="0:0.8,1:2" draws only those scene:seconds as one contact sheet, SIZE="720x480".
import { createRequire } from "node:module";
import { createServer } from "node:http";
import { readFileSync, writeFileSync, mkdirSync, rmSync } from "node:fs";
import { join, extname } from "node:path";
import { execFileSync } from "node:child_process";
const here = new URL(".", import.meta.url).pathname;
const { chromium } = createRequire(here + "/render.mjs")("playwright");
const [outDir, name = "attack"] = process.argv.slice(2);
const plants = join(here, "../../../models/plants");
const [w, h] = (process.env.SIZE || "720x480").split("x").map(Number);
const FPS = 20;
const LEVEL = Number(process.env.LEVEL || 1);
const NAMES = ["Seedling", "Budteryx", "Saplodocus", "Shrubosaurus", "Bushiraptor", "Snaposaurus"];
const dir = join(outDir, `frames-${name}`);
rmSync(dir, { recursive: true, force: true });
mkdirSync(dir, { recursive: true });
const server = createServer((req, res) => {
  const url = decodeURIComponent(req.url.split("?")[0]);
  try {
    const body = readFileSync(url.endsWith(".glb") ? join(plants, url) : join(here, url));
    res.writeHead(200, { "content-type": { ".html": "text/html", ".js": "text/javascript" }[extname(url)] || "application/octet-stream" });
    res.end(body);
  } catch { res.writeHead(404).end(); }
}).listen(0);
const browser = await chromium.launch({ args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
const page = await browser.newPage({ viewport: { width: w, height: h } });
page.on("pageerror", (e) => console.error(e.message));
page.on("console", (m) => m.type() === "error" && console.error(m.text()));
await page.goto(`http://localhost:${server.address().port}/seedling.html`);
await page.waitForFunction(() => window.ready);
await page.evaluate(([a, b, n]) => window.setup(`/${n}.glb`, {}, a, b), [w, h, NAMES[LEVEL - 1]]);
await page.evaluate(() => window.addOther("/Saplodocus.glb"));
let { frames } = JSON.parse(execFileSync("lune", ["run", join(here, "attack-frames.luau"), String(FPS), process.env.FAMILY || "Venom", String(LEVEL)],
  { maxBuffer: 1 << 29, stdio: ["ignore", "pipe", "inherit"] }));
if (process.env.AT) frames = process.env.AT.split(",").map((k) => {
  const [scene, t] = k.split(":").map(Number);
  const of = frames.filter((f) => f.scene === scene + 1);
  return of[Math.min(of.length - 1, Math.round(t * FPS))];
});
const VIEWS = {
  28: { azimuth: 68, elevation: 9, distance: 58, aim: [0, 6, -14], wide: 24, sun: [-5, -9, 17] },
  40: { azimuth: 68, elevation: 9, distance: 80, aim: [0, 9, -17], wide: 32, sun: [-5, -9, 17] },
  22: { azimuth: 68, elevation: 9, distance: 45, aim: [0, 4.6, -13], wide: 16, sun: [-5, -9, 17] },
  // The specials: hit in the ball and bounced away, and the dash.
  23: { azimuth: 68, elevation: 9, distance: 60, aim: [0, 5, -20], wide: 26, sun: [-5, -9, 17] },
  0: { azimuth: 62, elevation: 10, distance: 22, aim: [0, 2, 2.2], wide: 9, sun: [-5, -9, 17] },
  9: { azimuth: 62, elevation: 8, distance: 34, aim: [0, 5.7, -7], wide: 12, sun: [-5, -9, 17] },
};
// The dash is filmed from further off for a bigger plant.
const view = ({ gap, zoom = 1 }) => {
  const v = VIEWS[gap];
  return { ...v, distance: v.distance * zoom, aim: v.aim.map((x) => x * zoom), wide: v.wide * zoom, sun: v.sun.map((x) => x * zoom) };
};
const files = [];
for (const [i, f] of frames.entries()) {
  const url = await page.evaluate(([p, v]) => window.frame(p, v), [f, view(f)]);
  const file = join(dir, `${String(i).padStart(3, "0")}.jpg`);
  writeFileSync(file, Buffer.from(url.split(",")[1], "base64"));
  files.push(file);
}
await browser.close();
server.close();
const font = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf";
const names = [...new Set(frames.map((f) => f.name))];
const label = names.map((n) => {
  const on = frames.map((f, i) => (f.name === n ? i : -1)).filter((i) => i >= 0);
  return `drawtext=fontfile=${font}:text='${n}':x=18:y=16:fontsize=24:fontcolor=0x3a2050:enable='between(n,${on[0]},${on.at(-1)})'`;
}).join(",");
if (process.env.AT) {
  const cols = Math.min(files.length, Number(process.env.COLS || 3));
  execFileSync("ffmpeg", ["-y", "-loglevel", "error", "-i", join(dir, "%03d.jpg"), "-vf", `tile=${cols}x${Math.ceil(files.length / cols)}`,
    "-frames:v", "1", join(outDir, `${name}.png`)]);
} else {
  execFileSync("ffmpeg", ["-y", "-loglevel", "error", "-framerate", String(FPS), "-i", join(dir, "%03d.jpg"), "-filter_complex",
    `${label},split[a][b];[a]palettegen=max_colors=256:stats_mode=full[p];[b][p]paletteuse=dither=bayer:bayer_scale=5:diff_mode=rectangle`, "-loop", "0", join(outDir, `${name}.gif`)]);
}
console.log(files.length, "frames");
