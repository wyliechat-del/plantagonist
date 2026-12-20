// The cow's preview clip: it walks along the ground with the camera
// following, then stands still while the camera goes once round it.
// Usage (from the repo root):
//   node scripts/models/preview/cow-clip.mjs models/creatures/Cow.glb OUT_DIR [gif name]
// Env: AZ / EL camera angles (default -60, 14), ZOOM (default 1.25),
// WALK seconds of walking (default 3), ORBIT seconds going round (default 4),
// CLOSE=1 for still close-ups of the face instead, CLOSE=pause for a GIF of the face in the pause.
import { createRequire } from "node:module";
import { createServer } from "node:http";
import { readFileSync, mkdirSync } from "node:fs";
import { join, extname } from "node:path";
import { execFileSync } from "node:child_process";
const here = new URL(".", import.meta.url).pathname;
const { chromium } = createRequire(here + "/render.mjs")("playwright");
const [glbPath, outDir, gifName = "cow-walk-and-turn.gif"] = process.argv.slice(2);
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
const ground = [{ box: [80, 0.1, 80], at: [0, -0.05, -10], colour: [170, 205, 120] }];
for (let z = 20; z > -40; z -= 2) ground.push({ box: [80, 0.02, 0.12], at: [0, 0.01, z], colour: [140, 180, 95] });

if (process.env.CLOSE) {
  if (process.env.CLOSE === "pause") {
    // The face through the pause, to see the ears wiggle.
    const frames = [];
    for (let i = 0; i < Math.round(info.eventSeconds.pause * 25); i++) {
      const f = join(outDir, "f", `p${String(i).padStart(3, "0")}.png`);
      await page.evaluate((o) => window.draw(o), { azimuth: 0, elevation: 4, zoom: 0.36, aim: [0, 3.15, -2.3], extras: ground,
                                                   time: i / 25 / info.eventSeconds.pause, event: "pause" });
      await page.screenshot({ path: f, clip: { x: 0, y: 0, width: 500, height: 500 } });
      frames.push(f);
    }
    execFileSync("python3", [join(here, "sheet.py"), "--gif", join(outDir, gifName), ...frames]);
    await browser.close(); server.close();
    process.exit(0);
  }
  for (const [name, az, el, zoom, aim] of [["face-front", 0, 8, 0.45, [0, 3.0, -2.5]], ["face-three-quarter", -40, 12, 0.5, [0, 3.0, -2.4]],
                                          ["underside", -70, -8, 0.8, [0, 1.6, 0.6]]]) {
    await page.evaluate((o) => window.draw(o), { azimuth: az, elevation: el, zoom, aim, extras: ground });
    await page.screenshot({ path: join(outDir, `${name}.png`), clip: { x: 0, y: 0, width: 500, height: 500 } });
  }
  await browser.close(); server.close();
  process.exit(0);
}
const FPS = 25;
// v2 (Wylie): walk 3 s, pause 3 s (tail swoosh, ears wiggle), then picked
// up: lifted and turned upside down, legs waving and the tail flopped over.
const walk = Number(process.env.WALK || 3), pause = info.eventSeconds.pause;
const flip = 0.4, held = Number(process.env.HELD || 2.6);
const az = Number(process.env.AZ || -60), el = Number(process.env.EL || 14), zoom = Number(process.env.ZOOM || 1.25);
const stop = [0, 0, -info.walkSpeed * walk];
const frames = [];
const smooth = (f) => f * f * (3 - 2 * f);
const PAUSE_AZ = Number(process.env.PAUSE_AZ || -125);
for (let i = 0; i < Math.round((walk + pause + flip + held) * FPS); i++) {
  const t = i / FPS;
  let opt;
  if (t < walk) {
    const o = [0, 0, -info.walkSpeed * t];
    opt = { time: (t / info.loopSeconds) % 1, place: { offset: o }, aim: [o[0], 2.0, o[2]] };
  } else if (t < walk + pause) {
    opt = { time: (t - walk) / pause, event: "pause", place: { offset: stop }, aim: [0, 2.0, stop[2]] };
  } else {
    const h = t - walk - pause;
    const f = smooth(Math.min(1, h / flip));
    // Turned over about its middle (y 2), the middle lifted 2.5 studs.
    // Rolling by r about z moves the middle (0, 2) to (-2 sin r, 2 cos r).
    const roll = 180 * f, r = (roll * Math.PI) / 180, mid = 2 + 2.5 * f;
    opt = { time: (h % info.eventSeconds.held) / info.eventSeconds.held, event: "held",
            place: { offset: [2 * Math.sin(r), mid - 2 * Math.cos(r), stop[2]], roll }, aim: [0, mid, stop[2]] };
  }
  const f = join(outDir, "f", `${String(i).padStart(3, "0")}.png`);
  // The camera swings round behind during the pause (to see the tail and
  // ears), and back for the pick up.
  const k = t < walk ? 0 : t < walk + pause ? smooth(Math.min(1, (t - walk) / 0.6)) : 1 - smooth(Math.min(1, (t - walk - pause) / flip));
  await page.evaluate((o) => window.draw(o), { azimuth: az + (PAUSE_AZ - az) * k, elevation: el + 6 * k, zoom: zoom - 0.3 * k, extras: ground, ...opt });
  await page.screenshot({ path: f, clip: { x: 0, y: 0, width: 500, height: 500 } });
  frames.push(f);
}
execFileSync("python3", [join(here, "sheet.py"), "--gif", join(outDir, gifName), ...frames]);
await browser.close(); server.close();
