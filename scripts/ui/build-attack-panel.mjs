// Cuts Wylie's attack panel drawing (models/ui/AttackPanel.svg) into the
// pictures the game shows, and writes where each piece is.
//
//   node scripts/ui/build-attack-panel.mjs
//
// Out: models/ui/attack-panel-1.png and so on (uploaded to Roblox by hand;
// their ids go in Config/AttackPanel) and src/shared/Config/AttackPanelArt.luau.
// Every piece is white with a see-through background; the game colours it.
// Only the Venom splash has its own colours: scripts/ui/render_venom_splash.py
// makes it (run that first when the splash changes).
// Sheets stay 1024 across: Roblox may shrink bigger ones, and the pieces are
// then cut from the wrong place.
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';

const require = createRequire(import.meta.url);
const { chromium } = require('playwright');
const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '../..');
const SHEET = 1024;
const SCALE = 0.94; // picture pixels per drawing unit
const SOFT_SCALE = 0.47; // for the grey panel and the glows, which are soft
const PAD = 4;
const LINE = 7; // the white line round the shapes, in drawing units
const SMALL_LINE = 5; // round the boost strips and the number dots
const SPLASH_BOX = [276, 238, 710, 720]; // where the splash and its shadow are
const SPLASH_SCALE = 0.8;
const SPLASH_PIXELS = 2; // venom-splash.png has this many pixels per unit

const svg = fs
	.readFileSync(path.join(root, 'models/ui/AttackPanel.svg'), 'utf8')
	.replace(/<\?xml.*?\?>/, '');
const browser = await chromium.launch();
const page = await browser.newPage();
await page.setContent(`<body>${svg}</body>`);

// Reads the pieces: { name: { d, box, soft?, glow? } } and the outlines.
const found = await page.evaluate(() => {
	const svg = document.querySelector('svg');
	const layer = (id) => {
		const g = [...svg.children].find((c) => c.id === id);
		if (!g) throw new Error(`no layer ${id} in the drawing`);
		return [...g.children];
	};
	const scratch = document.createElementNS('http://www.w3.org/2000/svg', 'path');
	svg.append(scratch);
	const boxOf = (d) => {
		scratch.setAttribute('d', d);
		const b = scratch.getBBox();
		return [b.x, b.y, b.width, b.height];
	};
	const pathOf = (el) =>
		el.tagName === 'g'
			? [...el.querySelectorAll('path')].map((p) => p.getAttribute('d')).join(' ')
			: el.getAttribute('d');
	// The outside edge of a shape drawn as a line (two loops): the bigger loop.
	const outside = (d) =>
		d
			.split(/(?<=[zZ])\s*(?=M)/)
			.map((s) => [s, boxOf(s)])
			.sort((a, b) => b[1][2] * b[1][3] - a[1][2] * a[1][3])[0][0];
	const corner = [908, 910];
	// Which place a piece sits in, from its angle round the jump corner.
	const place = (box) => {
		const x = corner[0] - box[0] - box[2] / 2;
		const y = corner[1] - box[1] - box[3] / 2;
		const angle = (Math.atan2(y, x) * 180) / Math.PI;
		const far = Math.hypot(x, y);
		if (far > 685) return angle < 45 ? 'Shield1' : 'Shield2';
		if (far < 270) return 'Jump';
		return angle < 32 ? 'Slot1' : angle < 58 ? 'Slot2' : 'Slot3';
	};
	const pieces = {};
	const add = (name, d, more = {}) => {
		if (pieces[name]) throw new Error(`two pieces called ${name}`);
		pieces[name] = { d, box: boxOf(d), ...more };
	};
	const outlines = {};
	for (const el of layer('Base_Shape')) {
		const d = pathOf(el);
		const out = outside(d);
		const box = boxOf(out);
		const name = box[2] > 800 ? 'Panel' : place(box);
		add(name === 'Panel' ? 'Panel' : `${name}Fill`, out, { soft: name === 'Panel' });
		if (name !== 'Panel') add(`${name}Line`, out, { line: 'big' });
		if (name.startsWith('Slot') || name === 'Jump') add(`${name}Glow`, out, { soft: true, glow: true });
		scratch.setAttribute('d', out);
		const n = name === 'Panel' ? 72 : 36;
		const length = scratch.getTotalLength();
		outlines[name] = Array.from({ length: n }, (_, i) => {
			const p = scratch.getPointAtLength((length * i) / n);
			return [p.x, p.y];
		});
	}
	for (const el of layer('Jump')) add('JumpIcon', outside(pathOf(el)));
	for (const id of ['Strangle', 'Venom', 'Slash'])
		for (const el of layer(id)) add(place(boxOf(pathOf(el))) + id, pathOf(el));
	for (const id of ['Fly', 'Puff', 'Dash', 'Hide']) {
		const items = layer(id).map((el) => [el, pathOf(el), boxOf(pathOf(el))]);
		for (const at of ['Slot1', 'Slot2', 'Slot3']) {
			// The word is further from the corner than its icon.
			const pair = items
				.filter((i) => place(i[2]) === at)
				.sort((a, b) => far(b[2]) - far(a[2]));
			if (pair.length !== 2) throw new Error(`${id} at ${at}: ${pair.length} pieces`);
			add(at + id, pair[0][1]);
			add(`${at}${id}Icon`, pair[1][1]);
		}
	}
	function far(b) {
		return Math.hypot(corner[0] - b[0] - b[2] / 2, corner[1] - b[1] - b[3] / 2);
	}
	for (const [id, name] of [['Melee_icon', 'melee'], ['Range_icon', 'range']])
		for (const el of layer(id)) add(`${place(boxOf(pathOf(el)))}${name}Icon`, pathOf(el));
	for (const el of layer('Boost')) {
		const d = pathOf(el);
		const at = place(boxOf(d));
		if (el.tagName === 'g') add(`${at}BoostWord`, d);
		else {
			add(`${at}BoostFill`, outside(d));
			add(`${at}BoostLine`, outside(d), { line: 'small' });
		}
	}
	const keys = layer('Hotkeys').map((el) => [pathOf(el), boxOf(pathOf(el))]);
	const rings = keys.filter((k) => k[1][2] > 45).sort((a, b) => a[1][0] - b[1][0]);
	const digits = keys.filter((k) => k[1][2] <= 45).sort((a, b) => a[1][0] - b[1][0]);
	rings.forEach((k, i) => {
		add(`Slot${i + 1}KeyFill`, outside(k[0]));
		add(`Slot${i + 1}KeyLine`, outside(k[0]), { line: 'small' });
		add(`Slot${i + 1}KeyDigit`, digits[i][0]);
	});
	return { pieces, outlines };
});

const panel = found.pieces.Panel.box;
const names = Object.keys(found.pieces);
const sprites = names.map((name) => {
	const p = found.pieces[name];
	const scale = p.soft ? SOFT_SCALE : SCALE;
	const line = p.line === 'big' ? LINE : p.line === 'small' ? SMALL_LINE : 0;
	const grow = p.glow ? 40 : 1 + line / 2; // room for the glow, or for soft edges
	const box = [p.box[0] - grow, p.box[1] - grow, p.box[2] + 2 * grow, p.box[3] + 2 * grow];
	const w = Math.ceil(box[2] * scale);
	const h = Math.ceil(box[3] * scale);
	return { name, d: p.d, glow: p.glow, line, scale, x0: box[0], y0: box[1], w, h };
});

{
	const [x0, y0, w, h] = SPLASH_BOX;
	const scale = SPLASH_SCALE;
	sprites.push({ name: 'Splash', scale, x0, y0, w: w * scale, h: h * scale });
}
const splash = `data:image/png;base64,${fs
	.readFileSync(path.join(root, 'models/ui/venom-splash.png'))
	.toString('base64')}`;

// Packs the biggest first, each in the first free spot (a simple skyline).
const sheets = [];
function fit(sheet, w, h) {
	let best = null;
	for (let i = 0; i + w <= SHEET; i += 2) {
		let y = 0;
		for (let j = i; j < i + w; j++) y = Math.max(y, sheet.top[j]);
		if (y + h <= SHEET && (best === null || y < best[1])) best = [i, y];
	}
	return best;
}
sprites.sort((a, b) => b.h - a.h || b.w - a.w);
for (const s of sprites) {
	const w = s.w + PAD * 2;
	const h = s.h + PAD * 2;
	let index = 0;
	let at = null;
	for (; at === null; index++) {
		sheets[index] ??= { top: new Array(SHEET).fill(0) };
		at = fit(sheets[index], w, h);
	}
	sheets[index - 1].top.fill(at[1] + h, at[0], at[0] + w);
	s.sheet = index;
	s.x = at[0] + PAD;
	s.y = at[1] + PAD;
}

for (let index = 1; index <= sheets.length; index++) {
	const url = await page.evaluate(
		async ([list, size, splash, splashPixels]) => {
			const c = document.createElement('canvas');
			c.width = c.height = size;
			const g = c.getContext('2d');
			for (const s of list.filter((s) => s.d)) {
				g.save();
				g.beginPath();
				g.rect(s.x - 1, s.y - 1, s.w + 2, s.h + 2);
				g.clip();
				g.translate(s.x, s.y);
				g.scale(s.scale, s.scale);
				g.translate(-s.x0, -s.y0);
				const p = new Path2D(s.d);
				g.fillStyle = g.strokeStyle = '#fff';
				g.lineJoin = 'round';
				if (s.glow) {
					g.filter = 'blur(6px)';
					g.lineWidth = 34;
					g.stroke(p);
					g.filter = 'none';
					g.lineWidth = 14;
					g.stroke(p);
				}
				if (s.line) {
					g.lineWidth = s.line;
					g.stroke(p);
				} else g.fill(p);
				g.restore();
			}
			// White everywhere, so no dark edge can show.
			const image = g.getImageData(0, 0, size, size);
			for (let i = 0; i < image.data.length; i += 4)
				image.data[i] = image.data[i + 1] = image.data[i + 2] = 255;
			g.putImageData(image, 0, 0);
			for (const s of list.filter((s) => !s.d)) {
				const picture = new Image();
				picture.src = splash;
				await picture.decode();
				const n = splashPixels;
				g.imageSmoothingQuality = 'high';
				g.drawImage(
					picture,
					...[s.x0 * n, s.y0 * n, (s.w / s.scale) * n, (s.h / s.scale) * n],
					...[s.x, s.y, s.w, s.h],
				);
			}
			return c.toDataURL('image/png');
		},
		[sprites.filter((s) => s.sheet === index), SHEET, splash, SPLASH_PIXELS],
	);
	fs.writeFileSync(
		path.join(root, `models/ui/attack-panel-${index}.png`),
		Buffer.from(url.split(',')[1], 'base64'),
	);
}
await browser.close();

const n = (v) => String(Math.round(v * 10) / 10);
const list = (v) => `{ ${v.map(n).join(', ')} }`;
let out = `--[[
	Where each piece of the attack panel is. Written by
	scripts/ui/build-attack-panel.mjs from models/ui/AttackPanel.svg: don't
	change it by hand.

	pieces: { sheet, x, y, width, height in the sheet, then x, y, width, height
	on the panel }. Panel places are in drawing units from its top left.
	outlines: points round the panel and round each button.
]]

local Art = {}

Art.size = ${list([panel[2], panel[3]])}
Art.sheets = ${sheets.length}

Art.pieces = table.freeze({
`;
sprites.sort((a, b) => (a.name < b.name ? -1 : 1));
for (const s of sprites)
	out += `\t${s.name} = ${list([s.sheet, s.x, s.y, s.w, s.h, s.x0 - panel[0], s.y0 - panel[1], s.w / s.scale, s.h / s.scale])},\n`;
out += '})\n\nArt.outlines = table.freeze({\n';
for (const name of Object.keys(found.outlines).sort())
	out += `\t${name} = { ${found.outlines[name].map((p) => list([p[0] - panel[0], p[1] - panel[1]])).join(', ')} },\n`;
out += '})\n\nreturn table.freeze(Art)\n';
fs.writeFileSync(path.join(root, 'src/shared/Config/AttackPanelArt.luau'), out);
console.log(`${sprites.length} pieces on ${sheets.length} sheets`);
