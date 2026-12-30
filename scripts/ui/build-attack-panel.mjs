// Cuts Wylie's attack panel drawings (models/ui/AttackPanel.svg, the tree's
// RootsPanel.svg and RootsMessage.svg) into the pictures the game shows, and
// writes where each piece is.
//
//   node scripts/ui/build-attack-panel.mjs
//
// Out: models/ui/attack-panel-1.png and so on (uploaded to Roblox by hand;
// their ids go in Config/AttackPanel) and src/shared/Config/AttackPanelArt.luau.
// Every piece is white with a see-through background; the game colours it.
// Only two kinds have their own colours: the Venom splash, which
// scripts/ui/render_venom_splash.py makes (run that first when the splash
// changes), and the "Raise" pieces, the light and shade that lie over a button
// to make it stand out a little.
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
// Less for soft pieces, and for the tree's big arc, so all fit on few sheets.
const PANEL_SCALE = 0.47;
const FILL_SCALE = 0.36; // enough: the edge of a fill is under its line
const RAISE_SCALE = 0.4;
const GLOW_SCALE = 0.3;
const ARC_LINE_SCALE = 0.75;
const PAD = 4;
const LINE = 7; // the white line round the shapes, in drawing units
const SMALL_LINE = 5; // round the boost strips and the number dots
const WORD_LINE = 5; // round the letters of the Roots message, on the outside
// How raised the buttons and the Roots letters are: light from the top left on
// edges `edge` wide (drawing units) and over a wider slope, and a shadow.
const RAISE = {
	button: { edge: 9, slope: 34, light: 0.62, dark: 0.5, shadow: 0.45, drop: 6 },
	word: { edge: 3.2, slope: 8, light: 0.6, dark: 0.5, shadow: 0, drop: 0 },
};
// Respawn's 1 is the dot of attack button 1 again, its digit turned by this
// many degrees (clockwise) to follow the curve there.
const RESPAWN_DIGIT_TURN = 33.5;
// And it sits this far into Respawn from the edge, clear of Drop Fruit (Wylie).
const RESPAWN_DOT_IN = 26;
const SPLASH_BOX = [276, 238, 710, 720]; // where the splash and its shadow are
const SPLASH_SCALE = 0.8;
const SPLASH_PIXELS = 2; // venom-splash.png has this many pixels per unit

const drawing = (name) =>
	fs.readFileSync(path.join(root, `models/ui/${name}.svg`), 'utf8').replace(/<\?xml.*?\?>/, '');
const browser = await chromium.launch();
const page = await browser.newPage();
await page.setContent(`<body>${['AttackPanel', 'RootsPanel', 'RootsMessage'].map(drawing).join('')}</body>`);

// Reads the pieces: { name: { d, box, kind?, glow?, raise?, line? } } and the outlines.
const found = await page.evaluate(() => {
	const [svg, treeSvg, messageSvg] = document.querySelectorAll('svg');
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
	const addShape = (name, out) => {
		add(name === 'Panel' ? 'Panel' : `${name}Fill`, out, { kind: name === 'Panel' ? 'panel' : 'fill' });
		if (name !== 'Panel') {
			add(`${name}Line`, out, { line: 'big', kind: name === 'Respawn' ? 'arcLine' : 'sharp' });
			add(`${name}Raise`, out, { kind: 'raise', raise: 'button' });
		}
		if (/^(Slot|Jump|Drop)/.test(name)) add(`${name}Glow`, out, { kind: 'glow', glow: true });
		scratch.setAttribute('d', out);
		const n = name === 'Panel' ? 72 : 36;
		const length = scratch.getTotalLength();
		outlines[name] = Array.from({ length: n }, (_, i) => {
			const p = scratch.getPointAtLength((length * i) / n);
			return [p.x, p.y];
		});
	};
	for (const el of layer('Base_Shape')) {
		const out = outside(pathOf(el));
		const box = boxOf(out);
		addShape(box[2] > 800 ? 'Panel' : place(box), out);
	}
	// The tree's panel: the same grey panel, an arc and a corner button, then
	// their words (one group for Respawn, two for Drop Fruit).
	const tree = [...treeSvg.children];
	const shapes = tree.filter((c) => c.tagName === 'path').map((c) => outside(pathOf(c)));
	const words = tree.filter((c) => c.tagName === 'g').map(pathOf);
	if (shapes.length !== 3 || words.length !== 3) throw new Error('the tree panel changed');
	const [treePanel, respawn, drop] = shapes.sort((a, b) => boxOf(b)[2] - boxOf(a)[2]);
	if (boxOf(treePanel).some((v, i) => Math.abs(v - pieces.Panel.box[i]) > 1))
		throw new Error("the tree's panel isn't where the attack panel is");
	addShape('Respawn', respawn);
	// Its dot goes by its inner edge, half way round (Wylie's picture).
	const around = scratch.getTotalLength();
	const [respawnKey] = Array.from({ length: 4000 }, (_, i) => {
		const p = scratch.getPointAtLength((around * i) / 4000);
		return [p.x, p.y];
	})
		.filter(([x, y]) => Math.abs(corner[0] - x - (corner[1] - y)) < 2)
		.sort((a, b) => b[0] - a[0]);
	addShape('Drop', drop);
	words.sort((a, b) => boxOf(a)[0] - boxOf(b)[0]);
	add('RespawnWord', words[0]);
	add('DropWord', `${words[1]} ${words[2]}`);
	// The Roots message: letters on a rounded grey box, which the game draws.
	const letters = pathOf([...messageSvg.children].find((c) => c.tagName === 'g'));
	const back = messageSvg.querySelector('rect');
	const [x, y, width, height, rx] = ['x', 'y', 'width', 'height', 'rx'].map((k) =>
		Number(back.getAttribute(k)),
	);
	add('RootsFill', letters, { message: true });
	add('RootsLine', letters, { message: true, line: 'word' });
	add('RootsRaise', letters, { message: true, raise: 'word' });
	const message = { box: [x, y, width, height], corner: rx / height };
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
	return { pieces, outlines, message, respawnKey };
});

const SCALES = {
	panel: PANEL_SCALE,
	fill: FILL_SCALE,
	raise: RAISE_SCALE,
	glow: GLOW_SCALE,
	arcLine: ARC_LINE_SCALE,
};
const panel = found.pieces.Panel.box;
const names = Object.keys(found.pieces);
const sprites = names.map((name) => {
	const p = found.pieces[name];
	const scale = SCALES[p.kind] ?? SCALE;
	const line = { big: LINE, small: SMALL_LINE, word: WORD_LINE * 2 }[p.line] ?? 0;
	// Room for the glow, the shadow, or for soft edges.
	const grow = p.glow ? 40 : p.raise === 'button' ? 18 : 1 + line / 2;
	const box = [p.box[0] - grow, p.box[1] - grow, p.box[2] + 2 * grow, p.box[3] + 2 * grow];
	const w = Math.ceil(box[2] * scale);
	const h = Math.ceil(box[3] * scale);
	const raise = p.raise && RAISE[p.raise];
	return { name, d: p.d, glow: p.glow, message: p.message, raise, line, scale, x0: box[0], y0: box[1], w, h };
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
			for (const s of list.filter((s) => s.d && !s.raise)) {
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
			// Light and shade: how steep the blurred shape is toward the light.
			for (const s of list.filter((s) => s.raise)) {
				const R = s.raise;
				const shape = (blur, shift) => {
					const m = document.createElement('canvas');
					m.width = s.w;
					m.height = s.h;
					const mg = m.getContext('2d', { willReadFrequently: true });
					if (blur) mg.filter = `blur(${blur * s.scale}px)`;
					mg.scale(s.scale, s.scale);
					mg.translate(shift - s.x0, shift - s.y0);
					mg.fill(new Path2D(s.d));
					const data = mg.getImageData(0, 0, s.w, s.h).data;
					return (x, y) =>
						x < 0 || y < 0 || x >= s.w || y >= s.h ? 0 : data[(y * s.w + x) * 4 + 3] / 255;
				};
				const slope = (blur) => {
					const h = shape(blur, 0);
					// 1 on a straight edge that faces the light.
					const full = 1 / (Math.sqrt(2 * Math.PI) * blur * s.scale);
					return (x, y) =>
						(h(x + 1, y) - h(x - 1, y) + h(x, y + 1) - h(x, y - 1)) / 2 / Math.SQRT2 / full;
				};
				const mask = shape(0, 0);
				const edge = slope(R.edge);
				const wide = slope(R.slope);
				const under = R.shadow ? shape(4, R.drop) : () => 0;
				const out = g.createImageData(s.w, s.h);
				for (let y = 0; y < s.h; y++)
					for (let x = 0; x < s.w; x++) {
						const lit = Math.max(-1, Math.min(1, 0.7 * edge(x, y) + 0.4 * wide(x, y)));
						const on = mask(x, y);
						const light = lit > 0;
						const alpha =
							on * (light ? lit * R.light : -lit * R.dark) +
							(1 - on) * under(x, y) * R.shadow;
						const i = (y * s.w + x) * 4;
						out.data[i] = out.data[i + 1] = out.data[i + 2] = light && on > 0.5 ? 255 : 0;
						out.data[i + 3] = Math.round(alpha * 255);
					}
				g.putImageData(out, s.x, s.y);
			}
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
	scripts/ui/build-attack-panel.mjs from models/ui/AttackPanel.svg,
	RootsPanel.svg and RootsMessage.svg: don't change it by hand.

	pieces: { sheet, x, y, width, height in the sheet, then x, y, width, height
	on the panel, and degrees to turn it by, if any }. Panel places are in
	drawing units from its top left.
	outlines: points round the panel and round each button.
	message: the size of the Roots message's grey box, how round its corners are
	(a share of its height) and its pieces, placed from the box's top left.
]]

local Art = {}

Art.size = ${list([panel[2], panel[3]])}
Art.sheets = ${sheets.length}

Art.pieces = table.freeze({
`;
const dot = sprites.find((s) => s.name === 'Slot1KeyFill');
for (const part of ['KeyFill', 'KeyLine', 'KeyDigit']) {
	const s = sprites.find((s) => s.name === `Slot1${part}`);
	const middle = (at) => [at.x0 + at.w / at.scale / 2, at.y0 + at.h / at.scale / 2];
	// The digit isn't quite in the middle of its dot; here it goes there.
	const off = part === 'KeyDigit' ? [0, 0] : [0, 1].map((i) => middle(s)[i] - middle(dot)[i]);
	sprites.push({
		...s,
		name: `Respawn${part}`,
		x0: found.respawnKey[0] - RESPAWN_DOT_IN / Math.SQRT2 + off[0] - s.w / s.scale / 2,
		y0: found.respawnKey[1] - RESPAWN_DOT_IN / Math.SQRT2 + off[1] - s.h / s.scale / 2,
		turn: part === 'KeyDigit' ? RESPAWN_DIGIT_TURN : undefined,
	});
}
sprites.sort((a, b) => (a.name < b.name ? -1 : 1));
const lineOf = (s, from) =>
	`\t${s.name} = ${list([s.sheet, s.x, s.y, s.w, s.h, s.x0 - from[0], s.y0 - from[1], s.w / s.scale, s.h / s.scale, ...(s.turn ? [s.turn] : [])])},\n`;
for (const s of sprites.filter((s) => !s.message)) out += lineOf(s, panel);
out += '})\n\nArt.outlines = table.freeze({\n';
for (const name of Object.keys(found.outlines).sort())
	out += `\t${name} = { ${found.outlines[name].map((p) => list([p[0] - panel[0], p[1] - panel[1]])).join(', ')} },\n`;
const { box, corner } = found.message;
out += `})\n\nArt.message = table.freeze({\n\tsize = ${list([box[2], box[3]])},\n\tcorner = ${Math.round(corner * 1000) / 1000},\n\tpieces = table.freeze({\n`;
for (const s of sprites.filter((s) => s.message)) out += '\t' + lineOf(s, box);
out += '\t}),\n})\n\nreturn table.freeze(Art)\n';
fs.writeFileSync(path.join(root, 'src/shared/Config/AttackPanelArt.luau'), out);
console.log(`${sprites.length} pieces on ${sheets.length} sheets`);
