// Draws the rough Budteryx options (scripts/models/budteryx_options.py) as one
// PNG each: mouth shut on the left, biting on the right.
// Usage (from the repo root):
//   node scripts/models/preview/budteryx-options.mjs MODELS_DIR OUT_DIR [option numbers, e.g. 1234]
// Draft 2 (option 5): NAME=budteryx-draft-2 TITLE="Budteryx draft 2" VIEWS=shut,bite,fly
// Saplodocus (saplodocus_options.py): PRE=saplodocus-option VIEWS=shut3,open3,lip3
// Shrubosaurus (shrubosaurus_options.py): PRE=shrubosaurus-option COLS=2 VIEWS=shut4,front4,open4,fly4
// Bushiraptor (bushiraptor_options.py): PRE=bushiraptor-option COLS=2 ASPECT=1.4 VIEWS=shut5,side5,front5,fly5
// Its draft 2 (option 5): NAME=bushiraptor-draft-2 COLS=2 ASPECT=1.4 VIEWS=shut5,stand5,front5,target5,walk5,fly5
// Snaposaurus Rex (snaposaurus_options.py): PRE=snaposaurus-option COLS=2 ASPECT=1.25 VIEWS=shut6,side6,front6,face6,bite6,chest6,walk6,fly6
// Its draft 2 (option 5): NAME=snaposaurus-draft-2 COLS=3 ASPECT=1.25 SIZE=800 SCALE=1.15 VIEWS=shut6,side6,front6,face6,top6,back6,bite6,walk6,fly6
// Its draft 5 (option 6): NAME=snaposaurus-draft-5 and the same with VIEWS=shut8,side8,front8,face8,top8,chest8,bite8,walk8,fly8
// Its draft 6 (option 7): NAME=snaposaurus-draft-6 and the same with VIEWS=shut8,side8,front8,face8,ribs8,below8,bite8,walk8,fly8
// Its draft 7 (option 8): NAME=snaposaurus-draft-7 and the same with VIEWS=shut8,side8,front8,petals8,top8,hand8,bite8,walk8,fly8
// Env: SIZE=900 (each picture), SCALE=2 (pixel ratio), VIEWS=shut,bite,side,front, COLS=how many side by side,
// ASPECT=1 (width over height of each picture)
import { createRequire } from "node:module";
import { createServer } from "node:http";
import { existsSync, readFileSync, writeFileSync, mkdirSync } from "node:fs";
import { join, extname } from "node:path";
const here = new URL(".", import.meta.url).pathname;
const { chromium } = createRequire(here + "/render.mjs")("playwright");
const [models, outDir, which = "1234"] = process.argv.slice(2);
const size = Number(process.env.SIZE || 900), scale = Number(process.env.SCALE || 2);
const VIEWS = {
  shut: { model: "shut", azimuth: 48, elevation: 8, distance: 19.5, aim: [0, 3.35, 0.1], sun: [-3, -8] },
  bite: { model: "bite", azimuth: 27, elevation: 5, distance: 19.5, aim: [0, 3.35, -0.9], sun: [-3, -8] },
  reach: { model: "bite", azimuth: 50, elevation: 5, distance: 19.5, aim: [0, 3.35, -1.1], sun: [-3, -8] },
  fly: { model: "fly", azimuth: 24, elevation: 1, distance: 20.5, aim: [0, 4.3, 0.3], sun: [-3, -8], up: 1.1 },
  body: { model: "shut", azimuth: 38, elevation: 4, distance: 9, aim: [0, 2.4, 0], sun: [-3, -8] },
  face: { model: "shut", azimuth: 36, elevation: 6, distance: 8, aim: [0, 5.75, -1.6], sun: [-3, -8] },
  // Saplodocus: its open head from the front and from the side.
  shut3: { model: "shut", azimuth: 52, elevation: 7, distance: 19, aim: [0, 3.75, 0.3], sun: [-3, -8] },
  open3: { model: "bite", azimuth: 24, elevation: 4, distance: 19, aim: [0, 3.95, -0.4], sun: [-3, -8] },
  lip3: { model: "bite", azimuth: 66, elevation: 6, distance: 13, aim: [0, 5.3, -1.3], sun: [-3, -8] },
  body3: { model: "shut", azimuth: 40, elevation: 6, distance: 8, aim: [0, 2.6, 0], sun: [-3, -8] },
  yawn3: { model: "yawn", azimuth: 34, elevation: 3, distance: 20, aim: [0, 4.25, 0], sun: [-3, -8] },
  mouth3: { model: "shut", azimuth: 30, elevation: 4, distance: 8.5, aim: [0, 6.4, -2.3], sun: [-3, -8] },
  gape3: { model: "yawn", azimuth: 36, elevation: 8, distance: 9, aim: [0, 7.1, -1.3], sun: [-3, -8] },
  chest3: { model: "shut", azimuth: 22, elevation: 6, distance: 13.5, aim: [0.1, 3.0, -0.3], sun: [-3, -8] },
  hands3: { model: "shut", azimuth: 100, elevation: 14, distance: 11, aim: [0.3, 3.3, -0.4], sun: [-3, -8] },
  // Shrubosaurus: standing, mouth open, and flying seen from below.
  shut4: { model: "shut", azimuth: 48, elevation: 9, distance: 18.2, aim: [-0.15, 3.35, 0], sun: [-3, -8] },
  open4: { model: "bite", azimuth: 62, elevation: 6, distance: 18.2, aim: [0, 3.35, -0.5], sun: [-3, -8] },
  fly4: { model: "fly", azimuth: 32, elevation: -24, distance: 19.5, aim: [0, 5.3, 0], sun: [-3, -8], up: 2 },
  head4: { model: "shut", azimuth: 40, elevation: 8, distance: 9, aim: [0, 6, -1.4], sun: [-3, -8] },
  front4: { model: "shut", azimuth: 6, elevation: 5, distance: 18.8, aim: [0, 3.45, 0], sun: [-3, -8] },
  side4: { model: "shut", azimuth: 90, elevation: 5, distance: 17, aim: [0, 3.55, 0], sun: [-3, -8] },
  back4: { model: "shut", azimuth: 128, elevation: 14, distance: 19, aim: [0, 3.45, 0], sun: [5, 6] },
  under4: { model: "fly", azimuth: 32, elevation: -50, distance: 12, aim: [0, 4.3, 0], sun: [-3, -8], up: 2 },
  jaw4: { model: "bite", azimuth: 55, elevation: 4, distance: 9, aim: [0, 5.6, -1.9], sun: [-3, -8] },
  // Bushiraptor: long, so seen from further away. From the side one of its
  // small mouths strikes.
  shut5: { model: "shut", azimuth: 44, elevation: 9, distance: 22, aim: [0.3, 3.0, -1.3], sun: [-3, -8], wide: 9 },
  side5: { model: "bite", azimuth: 90, elevation: 5, distance: 29.5, aim: [0, 3.0, -0.6], sun: [4, -7], wide: 9 },
  front5: { model: "shut", azimuth: 7, elevation: 5, distance: 21, aim: [0, 3.7, 0], sun: [-3, -8], wide: 9 },
  // Draft 2: standing from the side, biting what it looks at, and mid stride.
  stand5: { model: "shut", azimuth: 90, elevation: 5, distance: 25, aim: [0, 3.3, 0.1], sun: [4, -7], wide: 9 },
  target5: { model: "bite", azimuth: 52, elevation: 12, distance: 25, aim: [0.6, 3.0, -2.6], sun: [-3, -8], wide: 11, balls: [[2.35, 2.75, -8.1, 0.55]] },
  walk5: { model: "walk", azimuth: 148, elevation: 30, distance: 25, aim: [-0.9, 2.9, 0.3], sun: [5, -2], wide: 9 },
  below5: { model: "fly", azimuth: 22, elevation: -24, distance: 26, aim: [0, 6.8, 0], sun: [-3, -8], up: 3, wide: 9 },
  back5: { model: "shut", azimuth: 132, elevation: 16, distance: 22, aim: [0, 3.4, 0.4], sun: [6, 5], wide: 9 },
  fly5: { model: "fly", azimuth: 143, elevation: 34, distance: 27, aim: [0, 6.6, -0.3], sun: [5, 3], up: 3, wide: 9 },
  side: { model: "shut", azimuth: 90, elevation: 4, distance: 19.5, aim: [0, 3.35, 0.1] },
  // Snaposaurus Rex: twice as tall again. The third sun number is its height.
  shut6: { model: "shut", azimuth: 48, elevation: 8, distance: 31, aim: [0, 5.8, -0.8], sun: [-5, -9, 17], wide: 13 },
  side6: { model: "shut", azimuth: 90, elevation: 4, distance: 34, aim: [0, 5.5, -0.4], sun: [6, -7, 17], wide: 13 },
  front6: { model: "shut", azimuth: -14, elevation: 3, distance: 29, aim: [-0.4, 5.6, -1.5], sun: [-4, -9, 17], wide: 13 },
  bite6: { model: "bite", azimuth: 52, elevation: 3, distance: 28, aim: [0, 5.9, -6.6], sun: [-5, -9, 17], wide: 13 },
  walk6: { model: "walk", azimuth: 58, elevation: 38, distance: 34, aim: [0, 4.6, -0.6], sun: [-5, -9, 17], wide: 13 },
  fly6: { model: "fly", azimuth: 34, elevation: 26, distance: 36, aim: [0, 9.0, 0], sun: [-5, -9, 22], up: 2.5, wide: 13 },
  back6: { model: "shut", azimuth: 140, elevation: 14, distance: 36, aim: [0, 5.2, 0.6], sun: [7, 6, 17], wide: 13 },
  face6: { model: "shut", azimuth: 34, elevation: 6, distance: 14, aim: [0, 3.0, -7.2], sun: [-5, -9, 17], wide: 13 },
  // Its later drafts hang a heavy head near the ground, far ahead.
  shut8: { model: "shut", azimuth: 50, elevation: 8, distance: 39, aim: [0, 6.6, -2.0], sun: [-5, -9, 17], wide: 14 },
  side8: { model: "shut", azimuth: 90, elevation: 4, distance: 40, aim: [0, 5.9, -2.0], sun: [6, -7, 17], wide: 14 },
  front8: { model: "shut", azimuth: -16, elevation: 9, distance: 36, aim: [-0.6, 5.9, -2.5], sun: [-4, -9, 17], wide: 14 },
  face8: { model: "shut", azimuth: 44, elevation: 12, distance: 12, aim: [0, 1.9, -9.0], sun: [-5, -9, 17], wide: 14 },
  top8: { model: "shut", azimuth: 112, elevation: 34, distance: 24, aim: [0, 5.6, -3.0], sun: [6, -7, 17], wide: 14 },
  chest8: { model: "shut", azimuth: 72, elevation: 2, distance: 16, aim: [0, 4.4, -3.4], sun: [-6, -7, 14], wide: 14 },
  // The rib cage from the side, and from below, where its arch shows.
  ribs8: { model: "shut", azimuth: 96, elevation: -14, distance: 11, aim: [0, 3.7, -3.2], sun: [6, -4, 9], wide: 14 },
  below8: { model: "shut", azimuth: 6, elevation: -68, distance: 13, aim: [0, 3.4, -3.0], sun: [-5, -8, 11], wide: 14 },
  // From behind, low and as a player sees it, and the hips from the side.
  behind9: { model: "shut", azimuth: 180, elevation: 2, distance: 20, aim: [0, 4.6, 0], sun: [5, 8, 14], wide: 14 },
  follow9: { model: "shut", azimuth: 172, elevation: 14, distance: 30, aim: [0, 5.4, 0], sun: [5, 8, 17], wide: 14 },
  hips9: { model: "shut", azimuth: 90, elevation: 2, distance: 17, aim: [0, 4.9, -1.6], sun: [6, -4, 14], wide: 14 },
  under9: { model: "shut", azimuth: 160, elevation: -12, distance: 15, aim: [0, 4.6, -1.0], sun: [5, 6, 8], wide: 14 },
  // The tree (tree_options.py): from the front, turned, its face and egg, and
  // from the ground in front, as a player sees it.
  front7: { model: "shut", azimuth: 0, elevation: 6, distance: 46, aim: [0, 9.7, 0], sun: [-6, -9, 20], wide: 13 },
  shut7: { model: "shut", azimuth: 42, elevation: 10, distance: 46, aim: [0, 9.7, 0], sun: [-6, -9, 20], wide: 13 },
  face7: { model: "shut", azimuth: 14, elevation: 2, distance: 19, aim: [0, 11.6, 0], sun: [-6, -9, 20], wide: 13 },
  lean7: { model: "shut", azimuth: 30, elevation: 2, distance: 20, aim: [-0.6, 11.0, -1.4], sun: [-6, -9, 20], wide: 13 },
  below7: { model: "shut", azimuth: -26, elevation: -9, distance: 36, aim: [0, 8.6, 0], sun: [-6, -9, 20], wide: 13 },
  crack7: { model: "shut", azimuth: 8, elevation: 0, distance: 9.5, aim: [0, 10.6, 0], sun: [-6, -9, 20], wide: 13 },
  hair7: { model: "shut", azimuth: 168, elevation: 14, distance: 19, aim: [0, 12.2, 0], sun: [6, 9, 20], wide: 13 },
  twist7: { model: "shut", azimuth: 0, elevation: 4, distance: 21, aim: [0, 4.2, 0], sun: [-6, -9, 20], wide: 13 },
  back7: { model: "shut", azimuth: 155, elevation: 10, distance: 46, aim: [0, 9.7, 0], sun: [6, 9, 20], wide: 13 },
  // The petals from the side, and a lower mouth.
  petals8: { model: "shut", azimuth: 90, elevation: 8, distance: 17, aim: [0, 7.4, -1.6], sun: [6, -7, 17], wide: 14 },
  hand8: { model: "shut", azimuth: 72, elevation: 6, distance: 8.5, aim: [1.7, 3.0, -4.4], sun: [-6, -7, 14], wide: 14 },
  bite8: { model: "bite", azimuth: 58, elevation: 7, distance: 34, aim: [0, 5.6, -6.6], sun: [-5, -9, 17], wide: 16 },
  walk8: { model: "walk", azimuth: 58, elevation: 34, distance: 44, aim: [0, 4.6, -2.2], sun: [-5, -9, 17], wide: 14 },
  fly8: { model: "fly", azimuth: 34, elevation: 26, distance: 40, aim: [0, 9.4, -1.2], sun: [-5, -9, 22], up: 2.5, wide: 14 },
  top6: { model: "shut", azimuth: 60, elevation: 42, distance: 17, aim: [0, 7.4, -0.8], sun: [-5, -9, 17], wide: 13 },
  chest6: { model: "shut", azimuth: 62, elevation: 0, distance: 14, aim: [0, 5.4, -2.6], sun: [-6, -7, 14], wide: 13 },
  front: { model: "shut", azimuth: 8, elevation: 5, distance: 19.5, aim: [0, 3.35, 0] },
};
const tall = Math.round(size / Number(process.env.ASPECT || 1));
const views = (process.env.VIEWS || "shut,bite").split(",");
const cols = Number(process.env.COLS || views.length);
mkdirSync(outDir, { recursive: true });
const server = createServer((req, res) => {
  const url = decodeURIComponent(req.url.split("?")[0]);
  try {
    const file = url.startsWith("/models/") ? join(models, url.slice(8)) : join(here, url);
    const body = readFileSync(file);
    res.writeHead(200, { "content-type": { ".html": "text/html", ".js": "text/javascript" }[extname(file)] || "application/octet-stream" });
    res.end(body);
  } catch { res.writeHead(404).end(); }
}).listen(0);
const browser = await chromium.launch({ args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
const identity = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];
for (const n of which) {
  const shots = [];
  for (const v of views) {
    const view = VIEWS[v];
    const page = await browser.newPage({ viewport: { width: size, height: tall } });
    page.on("pageerror", (e) => console.error(e.message));
    await page.goto(`http://localhost:${server.address().port}/seedling.html`);
    await page.waitForFunction(() => window.ready);
    await page.evaluate(([u, s, t]) => window.setup(u, {}, s, t), [`/models/option${n}-${view.model}.glb`, size * scale, tall * scale]);
    if (view.balls) await page.evaluate((b) => window.balls(b), view.balls);
    const about = join(models, `option${n}-${view.model}.json`);
    const { glow } = existsSync(about) ? JSON.parse(readFileSync(about)) : {};
    if (glow?.length) await page.evaluate(([g, up]) => window.glow(g, up), [glow, view.up ?? 0]);
    shots.push(await page.evaluate(([p, w]) => window.frame(p, w), [{ bones: { Pot: [...identity.slice(0, 13), view.up ?? 0, 0, 1] }, show: {} }, view]));
    await page.close();
  }
  const page = await browser.newPage({ viewport: { width: size * cols, height: tall * Math.ceil(views.length / cols) }, deviceScaleFactor: scale });
  await page.setContent(`<style>body{margin:0;display:flex;flex-wrap:wrap;font:700 ${size / 18}px sans-serif;color:#33402f}img{width:${size}px;height:${tall}px}b{position:absolute;left:${size / 28}px;top:${size / 32}px}</style>`
    + shots.map((s) => `<img src="${s}">`).join("") + `<b>${process.env.TITLE || `Option ${n}`}</b>`);
  await page.waitForFunction(() => [...document.images].every((i) => i.complete));
  writeFileSync(join(outDir, `${process.env.NAME || `${process.env.PRE || "budteryx-option"}-${n}`}.png`), await page.screenshot());
  await page.close();
}
await browser.close();
server.close();
