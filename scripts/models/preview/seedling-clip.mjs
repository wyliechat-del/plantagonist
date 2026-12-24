// Films the Seedling moving as it does in the game (seedling-frames.luau runs
// the game's own Rules/SeedlingMotion, so Lune must be installed): the
// starting animation ("wake", or "short" as after being eaten), walking,
// running and jumping ("move"), three bites ("bite"),
// standing bored ("bored") or a flight ("fly").
// Usage (from the repo root):
//   node scripts/models/preview/seedling-clip.mjs models/plants/Seedling.glb OUT_DIR wake|short|move|bite|bored|fly [name]
// Budteryx (budteryx-frames.luau): models/plants/Budteryx.glb OUT_DIR show|slow|idle|evolve [name]
// Saplodocus (saplodocus-frames.luau): models/plants/Saplodocus.glb OUT_DIR show|slow|idle|evolve [name]
// Shrubosaurus (shrubosaurus-frames.luau): models/plants/Shrubosaurus.glb OUT_DIR walk|show|idle|evolve [name]
// Bushiraptor (bushiraptor-frames.luau): models/plants/Bushiraptor.glb OUT_DIR walk|show|idle|evolve [name]
// Snaposauras Rex (snaposauras-frames.luau): models/plants/Snaposauras.glb OUT_DIR walk|bite|fly|sleep|evolve|rest [name]
// Env: AT="0,1.2,4.6" draws only those times (seconds) as one contact sheet,
// SIZE="640x640", VIEW='{"azimuth":0,"distance":6}' overrides the camera.
import { createRequire } from "node:module";
import { createServer } from "node:http";
import { readFileSync, writeFileSync, mkdirSync, rmSync } from "node:fs";
import { join, extname, basename, dirname } from "node:path";
import { execFileSync } from "node:child_process";
const here = new URL(".", import.meta.url).pathname;
const { chromium } = createRequire(here + "/render.mjs")("playwright");
const [glbPath, outDir, clip = "wake", name = clip] = process.argv.slice(2);
const info = JSON.parse(readFileSync(glbPath.replace(/\.glb$/, ".json"), "utf8"));
const [w, h] = (process.env.SIZE || "640x640").split("x").map(Number);
const FPS = 25;
const plant = basename(glbPath, ".glb").toLowerCase();
// These are filmed growing out of the plant before them.
const BEFORE = { shrubosaurus: "Saplodocus", bushiraptor: "Shrubosaurus", snaposauras: "Bushiraptor" }[plant];
const dir = join(outDir, `frames-${name}`);
rmSync(dir, { recursive: true, force: true });
mkdirSync(dir, { recursive: true });
const server = createServer((req, res) => {
  const url = decodeURIComponent(req.url.split("?")[0]);
  try {
    const file = url === "/model.glb" ? glbPath : url === "/other.glb" ? join(dirname(glbPath), `${BEFORE}.glb`) : join(here, url);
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
if (BEFORE && clip === "evolve") await page.evaluate(() => window.addOther("/other.glb"));
if (info.glow) await page.evaluate(([g, r]) => window.glowOn(g, r), [info.glow, info.rest]);
let { frames, bites } = JSON.parse(execFileSync("lune", ["run", join(here, `${plant}-frames.luau`), clip, String(FPS)],
  { maxBuffer: 1 << 28, stdio: ["ignore", "pipe", "inherit"] }));
if (bites) await page.evaluate((b) => window.balls(b), bites);
// Eased between keys [[time, value], ...].
const track = (t, keys) => {
  const i = keys.findIndex((k) => t <= k[0]);
  if (i <= 0) return i ? keys.at(-1)[1] : keys[0][1];
  const f = (t - keys[i - 1][0]) / (keys[i][0] - keys[i - 1][0]);
  return keys[i - 1][1] + (keys[i][1] - keys[i - 1][1]) * f * f * (3 - 2 * f);
};
function camera({ t, at }) {
  const k = (...keys) => track(t, keys);
  if (plant === "saplodocus") {
    if (clip === "show") return { azimuth: k([0, 42], [3, 62], [5.2, 62], [6, 40], [7.4, 48], [8.6, 30], [10.6, 34], [12.4, 60]), elevation: 6,
      distance: k([0, 21.5], [7.4, 23], [8.6, 26], [12, 24]), aim: [0, 3.9 + at[1] * 0.8, at[2] - k([0, 0], [2.9, 0.4], [3.2, 1.8], [5.3, 1.8], [5.8, 0.2])] };
    if (clip === "idle") return { azimuth: 24, elevation: 5, distance: 20, aim: [0, 4.4, -0.2] };
    return { azimuth: 50, elevation: 6, distance: 20, aim: [0, 4, -2] };
  }
  if (plant === "bushiraptor") {
    if (clip === "evolve") return { azimuth: k([0, 38], [2.2, 38], [4.4, 58]), elevation: 8, distance: k([0, 19], [1.2, 19], [3.8, 27]), aim: [0, k([0, 3], [1.9, 2.8], [3.8, 3.7]), k([0, 0], [2, 0], [3.6, -1.4])], wide: 12 };
    if (clip === "idle") return { azimuth: 14, elevation: 6, distance: 21, aim: [0, 4.3, -2.4], wide: 12 };
    if (clip === "walk") return { azimuth: k([0, 90], [2.2, 90], [4.2, 148], [5.6, 148]), elevation: k([0, 5], [2.2, 5], [4.2, 20]), distance: 27, aim: [0, 3.5, at[2] - 0.6], wide: 11 };
    return { azimuth: k([0, 40], [5.4, 40], [6.6, 78], [8.6, 78], [10.4, 118], [11.4, 118], [13.4, 48]), elevation: k([0, 8], [8.6, 8], [10.4, 20], [11.4, 20], [13.4, 9]),
      distance: k([0, 26], [5.4, 26], [6.6, 27], [8.6, 27], [10.2, 31], [13.4, 26]), aim: [0, 3.7 + at[1] * 0.95, at[2] - k([0, 3], [5.2, 3], [6.4, 0.8])], wide: 12 };
  }
  if (plant === "snaposauras") {
    const base = { wide: 15, sun: [-5, -9, 17] };
    if (clip === "bite") return { ...base, azimuth: 66, elevation: 8, distance: 45, aim: [0, 5.2, -6.6] };
    if (clip === "fly") return { ...base, azimuth: k([0, 58], [2, 58], [4.2, 118], [6.2, 118], [8, 58]), elevation: k([0, 8], [2, 8], [4.2, 22], [6.2, 22], [8, 8]),
      distance: k([0, 42], [2, 42], [3.6, 46], [6.2, 46], [8, 42]), aim: [0, 5.2 + at[1] * 0.9, at[2] - 1.2] };
    if (clip === "sleep") return { ...base, azimuth: 52, elevation: 12, distance: 41, aim: [0, 4.6, -1.8] };
    if (clip === "evolve") return { ...base, azimuth: 58, elevation: 8, distance: k([0, 33], [1.6, 33], [3.6, 42]), aim: [0, k([0, 4], [1.7, 4], [3.6, 5.6]), -1.8] };
    if (clip === "walk") return { ...base, azimuth: k([0, 56], [2.8, 56], [5.2, 90], [8, 90]), elevation: k([0, 9], [2.8, 9], [5.2, 5]), distance: 41, aim: [0, 5.4, at[2] - 1.6] };
    return { ...base, azimuth: 60, elevation: 8, distance: 41, aim: [0, 5.4, -1.8] };
  }
  if (plant === "shrubosaurus") {
    if (clip === "walk") return { azimuth: k([0, 16], [1.4, 16], [3.0, 84], [5.6, 84], [7.1, 50]), elevation: 8, distance: 20, aim: [0, 3.6, at[2] - 0.4] };
    if (clip === "evolve") return { azimuth: 34, elevation: 8, distance: k([0, 17], [0.6, 17], [1.7, 20], [3, 24.5], [3.5, 24.5], [4.9, 21.5]), aim: [0, k([0, 2.8], [0.6, 2.8], [1.7, 3.6], [3, 4.6], [3.5, 4.6], [4.9, 3.8]), -0.3] };
    if (clip === "idle") return { azimuth: 12, elevation: 7, distance: 19.5, aim: [0, 3.9, 0] };
    return { azimuth: k([0, 52], [3.2, 52], [4.2, 44], [5.9, 44], [7.4, 26], [9, 30], [10.8, 46]), elevation: k([0, 6], [5.9, 6], [7.4, -14], [8.6, -14], [9.8, 5], [10.8, 7]),
      distance: k([0, 22], [5.9, 23], [7.4, 25], [10.8, 22]), aim: [0, 3.7 + at[1] * 0.85, at[2] - k([0, 1.6], [3.2, 1.6], [4, 0.2])] };
  }
  if (clip === "show") return { azimuth: k([0, 42], [3, 58], [5.4, 58], [6, 68], [7.4, 68], [9, 58], [10.6, 66], [12.4, 60]), elevation: 7,
    distance: k([0, 19], [7.4, 21], [8.6, 24], [12, 22]), aim: [0, 3.3 + at[1] * 0.8, at[2] - k([0, 0.2], [2.9, 0.6], [3.2, 1.8], [5.3, 1.8], [5.8, 0.4])] };
  if (clip === "idle") return { azimuth: 14, elevation: 9, distance: 15, aim: [0, 3.9, -0.4] };
  if (clip === "evolve") return { azimuth: 38, elevation: 9, distance: 17, aim: [0, 3.4, -0.4] };
  if (clip === "slow") return { azimuth: 50, elevation: 6, distance: 17.5, aim: [0, 3.7, -2] };
  if (clip === "move") return { azimuth: 62, elevation: 9, distance: 15.5, aim: [0, 2.7 + at[1] * 0.6, at[2] - 0.5] };
  if (clip === "fly") return { azimuth: 62, elevation: 7, distance: 17, aim: [0, 2.7 + at[1], at[2] - 0.3] };
  if (clip === "bored") return { azimuth: 12, elevation: 14, distance: 12.5, aim: [0, 2.8, -0.35] };
  if (clip === "bite") return { azimuth: 28, elevation: 16, distance: 30, aim: [0, 2.8, -2.5] };
  return { azimuth: k([0, 40], [2.25, 40], [3.75, 46], [4.55, 40], [5.75, 36], [7.2, 34]), elevation: k([0, 13], [2.45, 11], [3, 9], [7.2, 8]),
    distance: k([0, 10.6], [1.95, 11.4], [2.51, 15.4], [2.75, 17.6], [3, 16], [3.75, 14], [4.35, 15.4], [4.6, 13.4], [7.2, 12.5]),
    aim: [0, k([0, 1.95], [0.8, 1.95], [2.45, 2.5], [2.51, 3], [2.75, 3.95], [3, 3.4], [3.75, 3], [4.35, 3.55], [4.6, 3], [7.2, 2.95]), -0.35] };
}
if (process.env.AT) frames = process.env.AT.split(",").map((t) => frames[Math.min(frames.length - 1, Math.round(t * FPS))]);
const extra = JSON.parse(process.env.VIEW || "{}");
const files = [];
for (const [i, f] of frames.entries()) {
  const url = await page.evaluate(([p, v]) => window.frame(p, v), [f, { ...camera(f), ...extra }]);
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
    "split[a][b];[a]palettegen=max_colors=256:stats_mode=full[p];[b][p]paletteuse=dither=bayer:bayer_scale=5:diff_mode=rectangle", "-loop", "0", join(outDir, `${name}.gif`)]);
}
console.log(files.length, "frames");
