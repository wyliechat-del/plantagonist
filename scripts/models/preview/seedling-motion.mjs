// How the Seedling moves. Everything is worked out as smooth curves (neck,
// leaf arms, tentacle legs, tongue) that the bones are laid along, with
// springs on the head and leaves so they lag, overshoot and wobble.
// Plain maths only (no three.js), so it can be rewritten in Luau for the game.
//
//   const sim = simulate(info, "wake" | "move", fps)
//   sim.frames[i] = { bones: { name: 4x4 matrix, column by column }, show, shardFade, view }

// ---- Small maths ----
const add = (a, b, k = 1) => [a[0] + b[0] * k, a[1] + b[1] * k, a[2] + b[2] * k];
const sub = (a, b) => add(a, b, -1);
const mul = (a, k) => [a[0] * k, a[1] * k, a[2] * k];
const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const len = (a) => Math.hypot(...a);
const unit = (a) => mul(a, 1 / (len(a) || 1));
const lerp = (a, b, f) => a + (b - a) * f;
const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
const smooth = (f) => f * f * (3 - 2 * f);
const rad = Math.PI / 180;
const { sin, cos, PI } = Math;

// A frame is { p, x, y, z }: a place and three directions.
const turnAbout = (v, axis, a) => {
  const c = cos(a), s = sin(a), k = dot(v, axis) * (1 - c), w = cross(axis, v);
  return [0, 1, 2].map((i) => v[i] * c + w[i] * s + axis[i] * k);
};
const flat = (p = [0, 0, 0]) => ({ p, x: [1, 0, 0], y: [0, 1, 0], z: [0, 0, 1] });
const spin = (f, axis, a) => ({ p: f.p, x: turnAbout(f.x, axis, a), y: turnAbout(f.y, axis, a), z: turnAbout(f.z, axis, a) });
// Yaw (+ to the plant's +X... seen from above, towards -X), pitch (+ nose up), roll, in degrees.
const facing = (p, yaw, pitch, roll) => {
  let f = spin(flat(p), [0, 1, 0], yaw * rad);
  f = spin(f, f.x, pitch * rad);
  return spin(f, f.z, roll * rad);
};
const put = (f, v) => add(add(add(f.p, f.x, v[0]), f.y, v[1]), f.z, v[2]);
const dir = (f, v) => sub(put(f, v), f.p);
const child = (f, at, local = flat()) => ({ p: put(f, add(at, local.p)), x: dir(f, local.x), y: dir(f, local.y), z: dir(f, local.z) });
const matrix = (f) => [...f.x, 0, ...f.y, 0, ...f.z, 0, ...f.p, 1];
const restFrame = (m) => ({ x: m.slice(0, 3), y: m.slice(4, 7), z: m.slice(8, 11), p: m.slice(12, 15) });

// Keys: [[time, value], ...], eased between.
const track = (t, keys) => {
  if (t <= keys[0][0]) return keys[0][1];
  for (let i = 1; i < keys.length; i++) {
    if (t <= keys[i][0]) {
      const f = smooth((t - keys[i - 1][0]) / (keys[i][0] - keys[i - 1][0]));
      return lerp(keys[i - 1][1], keys[i][1], f);
    }
  }
  return keys.at(-1)[1];
};

// A springy number: chases its target, `rate` swings a second, `calm` 1 = no wobble.
class Spring {
  constructor(rate, calm) { this.w = rate * 2 * PI; this.c = calm; this.x = null; this.v = 0; }
  step(to, dt) {
    if (this.x === null) this.x = to;
    this.v += (this.w * this.w * (to - this.x) - 2 * this.c * this.w * this.v) * dt;
    this.x += this.v * dt;
    return this.x;
  }
}
class Spring3 {
  constructor(rate, calm) { this.s = [0, 1, 2].map(() => new Spring(rate, calm)); }
  step(to, dt) { return this.s.map((s, i) => s.step(to[i], dt)); }
}

// ---- Curves ----
const curveLength = (pts) => pts.reduce((n, p, i) => (i ? n + len(sub(p, pts[i - 1])) : 0), 0);
// A curve from p0 (leaving along t0) to p1 (arriving along t1) that is
// `length` long: the slack goes into bigger bends, as in a loose stem.
function bend(p0, t0, p1, t1, length, ease = 1, steps = 40) {
  const at = (k) => Array.from({ length: steps + 1 }, (_, i) => {
    const s = i / steps, a = s * s, b = a * s;
    const h = [2 * b - 3 * a + 1, b - 2 * a + s, -2 * b + 3 * a, b - a];
    return [0, 1, 2].map((j) => h[0] * p0[j] + h[1] * k * t0[j] + h[2] * p1[j] + h[3] * k * ease * t1[j]);
  });
  let lo = 0.01, hi = 12;
  for (let i = 0; i < 22; i++) {
    const mid = (lo + hi) / 2;
    if (curveLength(at(mid)) < length) lo = mid; else hi = mid;
  }
  return at((lo + hi) / 2);
}
const relax = (pts, times) => {
  for (let k = 0; k < times; k++) {
    pts = pts.map((p, i) => (i === 0 || i === pts.length - 1 ? p : add(mul(p, 0.5), add(pts[i - 1], pts[i + 1]), 0.25)));
  }
  return pts;
};
// Lays a chain of bones along a curve. `across` is the way its flat side runs.
function lay(out, name, count, pts, across, twist = 0) {
  const at = [0];
  for (let i = 1; i < pts.length; i++) at.push(at[i - 1] + len(sub(pts[i], pts[i - 1])));
  const total = at.at(-1) || 1e-6;
  for (let i = 0; i < count; i++) {
    const s = total * i / (count - 1);
    let k = 1;
    while (k < pts.length - 1 && at[k] < s) k++;
    const f = clamp((s - at[k - 1]) / ((at[k] - at[k - 1]) || 1e-6));
    const p = pts[k - 1].map((v, j) => lerp(v, pts[k][j], f));
    const y = unit(sub(pts[Math.min(k + 1, pts.length - 1)], pts[Math.max(k - 2, 0)]));
    let x = unit(sub(across, mul(y, dot(across, y))));
    if (twist) x = turnAbout(x, y, twist * i / (count - 1));
    out[`${name}${i + 1}`] = matrix({ p, x, y, z: cross(x, y) });
  }
}

// ---- The plant from its controls ----
class Plant {
  constructor(info) {
    this.info = info;
    this.neckTop = new Spring3(2.1, 0.34);     // the head floats after the body
    this.headTurn = new Spring3(2.6, 0.42);
    this.leaf = { R: new Spring3(1.7, 0.26), L: new Spring3(1.55, 0.26) };
    this.petal = new Spring(3.2, 0.3);
    this.jaw = new Spring(6.5, 0.5);
    this.sprig = new Spring(2.6, 0.2);
    this.lastBody = null;
    this.bodyVel = new Spring3(5, 1);
    this.t = 0;
  }

  // c: the controls for this moment (see REST). Returns the bones.
  step(c, dt, draw) {
    const { size, count, head } = this.info;
    this.t += dt;
    const t = this.t;
    const bones = {};
    // The pot leans about its middle.
    const middle = [0, 0.9, 0];
    const lean = facing([0, 0, 0], c.yaw, c.pitch, c.roll);
    const body = { ...lean, p: sub(add(c.at, middle), dir(lean, middle)) };
    const vel = this.lastBody ? mul(sub(body.p, this.lastBody), 1 / dt) : [0, 0, 0];
    this.lastBody = body.p;
    const v = this.bodyVel.step(vel, dt);

    // Head: a springy point over the soil.
    const soil = put(body, [0, size.soilY - 0.02, 0]);
    const heading = facing([0, 0, 0], c.yaw * 0.8, 0, 0);
    const sway = c.loose;
    // The head heights below were set for a 2.1 stud neck. A longer one lifts
    // the head when it is up, and still lets it slump on the rim.
    const lift = (size.neckLength - 2.1) * 0.95 * smooth(clamp((c.head[1] - 0.75) / 0.7));
    const want = add(soil, dir(heading, [
      c.head[0] + sway * 0.07 * sin(t * 2.3), c.head[1] + lift + sway * 0.045 * sin(t * 3.1 + 1), c.head[2] + sway * 0.05 * sin(t * 1.7 + 2)]));
    let top = this.neckTop.step(want, dt);
    // The neck can stretch a little, not more.
    const off = sub(top, soil), far = size.neckLength * 1.05;
    if (len(off) > far) top = add(soil, mul(unit(off), far));
    if (top[1] < soil[1] + 0.25) top[1] = soil[1] + 0.25;
    const turn = this.headTurn.step([c.look[0] + c.yaw + sway * 3 * sin(t * 1.9), c.look[1] + sway * 2.5 * sin(t * 2.7 + 0.5) + v[1] * 3,
      c.look[2] + sway * 4 * sin(t * 1.45 + 1)], dt);
    const jaw = Math.max(this.jaw.step(c.jaw, dt), 2);
    const shake = c.tremble * 0.022;
    top = add(top, [shake * sin(t * 130), shake * sin(t * 97), 0]);
    const h = facing(top, turn[0] + c.tremble * 1.6 * sin(t * 110), turn[1] + jaw * 0.30, turn[2] + c.tremble * 1.5 * sin(t * 83));
    const petal = this.petal.step(c.petals + 6 * sway * sin(t * 2.9) - v[1] * 5, dt);
    const sprig = this.sprig.step(-v[1] * 14 + 7 * sway * sin(t * 2.1), dt);
    const arms = {}, drag = clamp(v[1] * 9, -22, 14);
    for (const [n, s] of [["R", 1], ["L", -1]]) {
      const a = c.arm[n] || c.arm;
      arms[n] = this.leaf[n].step([a.up - drag, a.curl - drag * 0.8, a.sweep], dt);
    }
    if (!draw) return null;

    bones.Pot = matrix(body);
    bones.Head = matrix(h);
    const jawFrame = child(h, head.jawHinge, facing([0, 0, 0], 0, -jaw, 0));
    bones.Jaw = matrix(jawFrame);
    // Close to the soil, some of the stem slides back into the pot, so it
    // bows instead of folding.
    const reach = Math.min(size.neckLength, len(sub(top, soil)) * 1.16 + 0.12);
    const neckIn = unit(add(mul(h.z, -1), h.y, c.nape));
    lay(bones, "Neck", count.neck, relax(bend(soil, unit(add(body.y, dir(body, c.neckLean))), top, neckIn, reach, 0.85), 36), body.x);

    // Eyes: gaze, and lids that droop at a slant.
    const look = head.eyeLook ?? {};
    for (const [n, s] of [["R", 1], ["L", -1]]) {
      const at = [head.eye[0] * s, head.eye[1], head.eye[2]];
      const eye = child(h, at);
      bones[`Eye${n}`] = matrix(child(eye, [0, 0, 0], facing([0, 0, 0], c.gaze[0] - s * (look.wide ?? c.wide), c.gaze[1], look.name === "glow" ? s * look.tilt * 0.5 : 0)));
      const e = c.eyes[n] || c.eyes;
      // open: 1 wide, 0 shut. slant: the inner end of the lid pulled down.
      if (look.tilt) {
        // Shaped lids: open 0.4 is the shape as drawn, 0 shut, 1 wide.
        const tilt = child(eye, [0, 0, 0], facing([0, 0, 0], -s * look.wide, 0, s * (look.tilt + (e.slant - 12) * 0.4)));
        const turn = e.open < 0.4 ? lerp(-46, 0, e.open / 0.4) : lerp(0, 24, (e.open - 0.4) / 0.6);
        bones[`Lid${n}`] = matrix(child(tilt, [0, 0, 0], facing([0, 0, 0], 0, turn, 0)));
        bones[`Under${n}`] = matrix(child(tilt, [0, 0, 0], facing([0, 0, 0], 0, lerp(-6, 6, e.under), 0)));
        continue;
      }
      const upper = lerp(-24, 62, e.open), lower = lerp(-26, -62, e.under);
      const tilt = facing([0, 0, 0], -s * c.wide, 0, s * e.slant);
      const lid = child(eye, [0, 0, 0], tilt);
      bones[`Lid${n}`] = matrix(child(lid, [0, 0, 0], facing([0, 0, 0], 0, upper, 0)));
      const low = child(eye, [0, 0, 0], facing([0, 0, 0], -s * c.wide, 0, -s * 5));
      bones[`Under${n}`] = matrix(child(low, [0, 0, 0], facing([0, 0, 0], 0, lower, 0)));
    }

    // Tongue: lies in the jaw, lifts and ripples when the mouth is open.
    const open = clamp(jaw / 50);
    const tp = [];
    let q = add([0, -0.04, -0.42], [0, 0, 0]), up = 6 + 20 * open;
    for (let i = 0; i <= 12; i++) {
      tp.push(put(jawFrame, sub(q, head.jawHinge)));
      const f = i / 12;
      const a = (up - 42 * f * open - 4 + open * 16 * sin(t * 24 - f * 5) * (0.3 + c.tremble)) * rad;
      q = add(q, [0, sin(a), -cos(a)], size.tongueLength / 12 * lerp(0.86, 1, open));
    }
    lay(bones, "Tongue", count.tongue, tp, h.x);

    // Collar. It never folds forward into the wide head.
    for (let k = 1; k <= count.petal; k++) {
      const r = restFrame(this.info.rest[`Petal${k}`]), at = sub(r.p, restFrame(this.info.rest.Head).p);
      const f = child(h, at, { p: [0, 0, 0], x: r.x, y: r.y, z: r.z });
      bones[`Petal${k}`] = matrix(spin(f, f.x, Math.max(petal + 5 * sway * sin(t * 3.3 + k * 1.9) + 9 * c.tremble * sin(t * 60 + k * 2), -3) * rad));
    }

    // Leaf arms: each bends along its length, with a wave running to the tip.
    for (const [n, s] of [["R", 1], ["L", -1]]) {
      const [rise, curl, sweep] = arms[n];
      const root = put(body, [0.08 * s, size.soilY, 0]);
      const steps = 24, pts = [root];
      let p = root;
      const wave = c.wave, ph = t * c.waveRate + (n === "R" ? 0 : 1.7);
      for (let i = 1; i <= steps; i++) {
        const f = i / steps;
        // Up from the soil, over, and the tip flicks up again (the sketch).
        const e = (rise + 26 * (1 - f) ** 2 + curl * (2.6 * f * f - 1.2 * f) + wave * (0.25 + 0.9 * f) * sin(ph - f * 3.4)) * rad;
        const a = (sweep + wave * 0.6 * f * sin(ph * 0.63 - f * 2.4)) * rad;
        p = add(p, dir(body, [s * cos(e) * cos(a), sin(e), -cos(e) * sin(a)]), size.leafLength * (c.stretch ?? 1) / steps);
        // Droop over the rim, not through it.
        const q = sub(p, body.p), r = Math.hypot(dot(q, body.x), dot(q, body.z)), y = dot(q, body.y);
        const floor = r < 0.8 ? size.soilY + 0.04 : r < 1.12 ? size.potHeight + 0.09 : -9;
        pts.push(y < floor ? add(p, body.y, floor - y) : p);
      }
      const a = sweep * rad;
      lay(bones, `Leaf${n}`, count.leaf, relax(pts, 5), dir(body, [sin(a), 0, s * cos(a)]), -s * c.twist * rad);
      const r = restFrame(this.info.rest[`Sprig${n}`]);
      const f = child(body, r.p);
      bones[`Sprig${n}`] = matrix(spin(f, body.x, sprig * rad * (s > 0 ? 1 : -1)));
    }

    // Legs: from the hip down to the heel, then the leaf foot along the
    // ground (or trailing in the air), smoothed into one tentacle.
    for (const [n, s] of [["R", 1], ["L", -1]]) {
      const g = c.leg[n];
      const hip = put(body, [size.legAt[0] * s, size.legAt[1], size.legAt[2]]);
      const L = Math.max(size.legLength * c.legOut, 0.06);
      const toe = unit(dir(facing([0, 0, 0], c.yaw - s * g.splay, 0, 0), [0, 0, -1]));
      const footL = L * 0.34;
      let heel = add(c.ground, dir(heading, g.at));
      if (c.legOut < 1) heel = [0, 1, 2].map((i) => lerp(hip[i], heel[i], c.legOut));
      const down = unit(dir(body, [s * g.bow, -1, -0.15 - (g.knee ?? 0)]));
      const into = unit(add(mul(toe, 1), [0, -0.35, 0]));
      const upper = bend(hip, down, heel, into, L * 0.70, 1.0, 26);
      const foot = [];
      let q = heel;
      for (let i = 1; i <= 14; i++) {
        const f = i / 14;
        const a = (g.lift * (1 - f * 0.4) + g.curl * f * f) * rad;
        q = add(q, add(mul(toe, cos(a)), [0, sin(a), 0]), footL / 14);
        foot.push(q);
      }
      let pts = relax([...upper, ...foot], 64);
      // A sideways ripple down the leg: loose, no knees.
      const side = unit(cross([0, 1, 0], toe));
      pts = pts.map((p, i) => {
        const f = i / (pts.length - 1);
        return add(add(p, toe, c.ripple * 0.8 * c.legOut * sin(PI * f) * sin(t * 9 - f * 7 + (s > 0 ? 1 : 4))), side, c.ripple * c.legOut * sin(PI * f) * sin(t * 7.5 - f * 6 + (s > 0 ? 0 : PI)));
      });
      const low = c.ground[1] + 0.055;
      pts = pts.map((p, i) => [p[0], Math.max(p[1], low * (c.legOut > 0.5 ? 1 : 0)), p[2]]);
      lay(bones, `Leg${n}`, count.leg, pts, side);
    }
    return bones;
  }
}

const REST = {
  at: [0, 0, 0], ground: [0, 0, 0], yaw: 0, pitch: 0, roll: 0,
  head: [0, 1.5, -0.25], look: [0, 0, 0], nape: 0.25, neckLean: [0, 0, 0.35], loose: 1, tremble: 0,
  jaw: 5, petals: 0, gaze: [0, 0], wide: 8,
  eyes: { open: 0.5, under: 0.5, slant: 12 },
  arm: { up: 16, curl: 40, sweep: 8 }, wave: 13, waveRate: 3.4, twist: 0,
  legOut: 1, ripple: 0.035,
  leg: { R: { at: [0.5, 0.03, -0.02], splay: 24, lift: 0, curl: 16, bow: 0.55 }, L: { at: [-0.5, 0.03, -0.02], splay: 24, lift: 0, curl: 16, bow: 0.55 } },
};

// ---- The starting animation ----
export const WAKE = { blink: 0.8, brace: 1.95, shatter: 2.45, land: 3.0, inhale: 3.75, roar: 4.45, snap: 5.75, end: 7.2 };
const STAND = 0.80;                 // how far the legs lift the pot

function wake(t) {
  const W = WAKE, S = W.shatter;
  const c = structuredClone(REST);
  const k = (...keys) => track(t, keys);
  // Asleep, breathing. The head hangs forward over the rim.
  const awake = k([W.blink, 0], [W.blink + 0.9, 1]);
  c.loose = lerp(0.35, 1, awake);
  c.head = [
    k([0.8, 0.12], [1.5, 0], [W.inhale, 0], [W.roar - 0.1, 0], [W.end, 0.0]),
    k([0, 0.82], [0.4, 0.86], [0.8, 0.82], [1.35, 1.58], [W.brace, 1.55], [S - 0.06, 0.72], [S + 0.12, 1.75], [W.land, 1.25], [W.inhale, 1.5],
      [W.roar - 0.12, 1.55], [W.roar + 0.1, 1.15], [W.snap, 1.1], [W.snap + 0.15, 1.6], [W.snap + 0.6, 1.5]),
    k([0.8, -0.52], [1.35, -0.3], [W.brace, -0.3], [S - 0.06, -0.3], [W.inhale, -0.25], [W.roar - 0.12, 0.75], [W.roar + 0.12, -1.15],
      [W.snap, -1.05], [W.snap + 0.35, -0.3])];
  c.look = [
    k([0.8, 0], [1.35, 0], [1.5, 26], [1.7, 26], [1.86, -22], [W.brace + 0.1, -22], [W.brace + 0.25, 0], [W.snap + 0.1, 0], [W.snap + 0.6, -6]),
    k([0.8, -30], [1.35, 4], [W.brace, 2], [S - 0.06, -16], [S + 0.15, 14], [W.inhale, 0], [W.inhale + 0.16, -9], [W.roar - 0.14, 82], [W.roar + 0.1, -4],
      [W.snap, 2], [W.snap + 0.4, 3]),
    k([0.8, 12], [1.35, 0], [W.inhale, 0], [W.snap + 0.2, 0], [W.snap + 0.65, -9])];
  c.neckLean = [0, 0, k([0.8, 0.2], [1.3, 0.35], [W.inhale, 0.35], [W.roar - 0.12, -0.1], [W.roar + 0.1, 0.3], [W.snap + 0.4, 0.35])];
  c.nape = k([0.8, -0.1], [1.3, 0.25], [W.inhale + 0.2, 0.25], [W.roar - 0.15, -0.15], [W.roar + 0.1, 0.2]);
  // Mouth.
  c.jaw = k([0, 5], [0.4, 8], [0.8, 5], [S - 0.05, 3], [S + 0.1, 24], [W.land, 6], [W.inhale + 0.1, 5], [W.roar - 0.12, 9], [W.roar + 0.06, 66],
    [W.snap - 0.08, 60], [W.snap, 0], [W.snap + 0.3, 5]);
  c.tremble = k([W.roar, 0], [W.roar + 0.12, 1], [W.snap - 0.3, 0.9], [W.snap - 0.05, 0]);
  c.petals = k([0.8, 18], [1.4, 0], [S, -12], [S + 0.2, 20], [W.land, 0], [W.inhale, 0], [W.roar - 0.1, -26], [W.roar + 0.1, 42], [W.snap - 0.1, 36], [W.snap + 0.2, -8],
    [W.snap + 0.6, 0]);
  // Eyes: two sleepy blinks, then a sly look each way.
  const lids = (late) => k([W.blink + late, 0], [W.blink + 0.14 + late, 0.36], [W.blink + 0.26 + late, 0.3], [W.blink + 0.36, 0], [W.blink + 0.44, 0],
    [W.blink + 0.58, 0.95], [W.blink + 0.72, 0.95], [W.blink + 0.9, 0.38], [W.brace + 0.1, 0.38], [S - 0.1, 0.24], [S + 0.05, 1], [W.land, 0.9],
    [W.land + 0.35, 0.38], [W.inhale + 0.2, 0.34], [W.roar - 0.15, 0.05], [W.roar + 0.1, 0.5], [W.snap - 0.05, 0.46], [W.snap + 0.03, 0], [W.snap + 0.14, 0],
    [W.snap + 0.4, 0.42]);
  const slant = k([0.8, 0], [1.6, 10], [W.brace + 0.2, 20], [S + 0.05, -6], [W.land + 0.3, 12], [W.roar, 26], [W.snap, 24], [W.snap + 0.5, 14]);
  const under = k([0.8, 0.7], [1.3, 0.3], [W.brace, 0.4], [S, 0.2], [S + 0.1, 0], [W.land + 0.3, 0.45], [W.roar, 0.75], [W.snap, 0.6], [W.snap + 0.5, 0.55]);
  const cheeky = k([W.snap + 0.3, 0], [W.snap + 0.55, 1]);       // one brow goes up at the end
  c.eyes = { R: { open: lids(0) + cheeky * 0.10, under, slant: slant - cheeky * 18 }, L: { open: lids(0.05), under, slant } };
  c.gaze = [
    k([1.35, 0], [1.45, 24], [1.7, 24], [1.8, -24], [W.brace + 0.1, -24], [W.brace + 0.25, 0], [W.snap + 0.3, 0], [W.snap + 0.5, -16]),
    k([1.35, 0], [W.brace, 0], [W.brace + 0.2, -14], [S, -14], [S + 0.1, 6], [W.land + 0.2, 0])];
  // Leaves.
  const arm = (d) => ({
    up: k([0.8 + d, -4], [1.5 + d, 24], [W.brace, 24], [S - 0.06, -14], [S + 0.12, 36], [W.land + 0.05, 8], [W.land + 0.5, 26], [W.inhale, 24], [W.roar - 0.12, 6], [W.roar + 0.1, 30],
      [W.snap, 30], [W.snap + 0.3, 20], [W.end, 24]),
    curl: k([0.8 + d, 14], [1.5 + d, 42], [S - 0.06, 60], [S + 0.12, 10], [W.land + 0.3, 42], [W.inhale, 42], [W.roar - 0.12, 44], [W.roar + 0.1, -8], [W.snap, -4], [W.snap + 0.4, 44]),
    sweep: k([W.inhale, 12], [W.roar - 0.12, 30], [W.roar + 0.12, -22], [W.snap, -22], [W.snap + 0.4, 12]) });
  c.arm = { R: arm(0), L: arm(0.12) };
  c.wave = k([0.8, 4], [1.6, 13], [W.roar, 13], [W.roar + 0.1, 10], [W.snap + 0.3, 14]);
  c.waveRate = 3.4;
  // The pot: rattles, squashes down, jumps off its own bottom, lands on legs.
  const rattle = k([W.brace - 0.35, 0], [W.brace, 0.5], [S - 0.1, 1.6], [S, 0]);
  c.roll = rattle * 1.7 * sin(t * 62) + k([S, 0], [S + 0.2, -5], [W.land + 0.05, 4], [W.land + 0.4, 0]);
  c.pitch = rattle * 1.1 * sin(t * 47) + k([S, 0], [S + 0.25, -6], [W.land + 0.05, 5], [W.land + 0.45, 0], [W.inhale, 0], [W.roar - 0.1, 11], [W.roar + 0.1, -9], [W.snap, -7], [W.snap + 0.35, 0]);
  c.at = [0, k([S, 0], [S + 0.28, 1.45], [W.land, 0.80], [W.land + 0.09, 0.42], [W.land + 0.27, 0.92], [W.land + 0.45, STAND], [W.inhale, STAND], [W.roar - 0.12, STAND + 0.12],
    [W.roar + 0.08, STAND - 0.16], [W.snap, STAND - 0.12], [W.snap + 0.2, STAND + 0.06], [W.snap + 0.45, STAND]),
    k([W.inhale, 0], [W.roar - 0.12, 0.12], [W.roar + 0.08, -0.16], [W.snap, -0.12], [W.snap + 0.4, 0])];
  c.legOut = k([S - 0.02, 0], [S + 0.17, 1]);
  c.ripple = 0.035 + k([S, 0], [S + 0.1, 0.13], [W.land, 0.03], [W.land + 0.3, 0]);
  const air = k([S, 1], [S + 0.3, 1], [W.land, 0]);
  const wide = k([W.land, 0], [W.land + 0.08, 0.16], [W.land + 0.45, 0], [W.roar - 0.05, 0], [W.roar + 0.1, 0.12], [W.snap, 0.12], [W.snap + 0.3, 0]);
  for (const [n, s] of [["R", 1], ["L", -1]]) {
    const g = c.leg[n];
    g.at = [s * (0.5 + wide - 0.05 * air), 0.03 + air * Math.max(c.at[1] - 0.9, 0) * 1.0, -0.02 - 0.05 * air];
    g.lift = -58 * air;
    g.curl = lerp(16, 50, air) + 10 * sin(t * 2.2 + s);
  }
  // A cheeky foot tap at the end.
  const tap = k([W.snap + 0.55, 0], [W.snap + 0.65, 1]) * Math.max(0, sin((t - W.snap - 0.6) * 15));
  c.leg.R.lift += 24 * tap;
  c.leg.R.curl += 14 * tap;
  c.show = { PotWhole: t < W.brace, PotBroken: t >= W.brace, Cracks: t >= W.brace, Shards: t >= W.brace };
  c.shardTime = t - S;
  c.view = {
    azimuth: k([0, 40], [S - 0.2, 40], [W.inhale, 46], [W.roar + 0.1, 40], [W.snap, 36], [W.end, 34]),
    elevation: k([0, 13], [S, 11], [W.land, 9], [W.end, 8]),
    distance: k([0, 10.6], [W.brace, 11], [S + 0.06, 14], [S + 0.3, 16], [W.land, 14.6], [W.inhale, 12.8], [W.roar - 0.1, 14], [W.roar + 0.15, 12.2], [W.snap + 0.1, 12.2], [W.end, 11.4]) * k([0.8, 1], [1.4, 1.1]),
    aim: [0, k([0, 1.95], [S, 2.1], [S + 0.06, 2.6], [S + 0.3, 3.55], [W.land, 3.0], [W.inhale, 2.6], [W.roar - 0.1, 3.15], [W.roar + 0.15, 2.6], [W.end, 2.55]) + k([0.8, 0], [1.4, 0.4]) + 0.03 * c.tremble * sin(t * 88), -0.35] };
  return c;
}

// ---- Walking, a jump with the leaves out like wings, and landing ----
export const MOVE = { cycle: 0.8, reach: 0.52, crouch: 3.2, leap: 3.44, land: 4.72, end: 6.4 };

function move(t, state) {
  const M = MOVE, c = structuredClone(REST);
  const speed = (2 * M.reach) / (0.5 * M.cycle);
  const k = (...keys) => track(t, keys);
  const going = t < M.crouch ? 1 : t < M.land + 0.32 ? 0 : 1;      // legs stepping
  const fly = clamp((t - M.leap) / (M.land - M.leap));
  const inAir = t > M.leap && t < M.land;
  state.z -= (t > M.crouch && t < M.leap ? 0.25 : t > M.land && t < M.land + 0.32 ? 0.12 : inAir ? 1.35 : 1) * speed * state.dt;
  const ph = (t < M.crouch ? t : t - (M.land + 0.32) + 0.4) / M.cycle;
  const w = 2 * PI * ph;
  const blend = k([M.crouch - 0.05, 1], [M.crouch + 0.1, 0], [M.land + 0.2, 0], [M.land + 0.5, 1]);
  const bob = going ? 0.075 * cos(2 * w + 0.6) : 0;
  const air = inAir ? 1.75 * 4 * fly * (1 - fly) * (fly < 0.5 ? 1 : 1) : 0;
  c.ground = [0, 0, state.z];
  c.at = [0.10 * blend * sin(w), STAND + bob * blend + air + k([M.crouch, 0], [M.leap - 0.05, -0.34], [M.leap + 0.05, 0], [M.land, 0], [M.land + 0.1, -0.32], [M.land + 0.3, 0.08], [M.land + 0.5, 0]), state.z];
  c.roll = -6 * blend * sin(w);
  c.yaw = 7 * blend * cos(w);
  c.pitch = k([M.crouch, -5], [M.leap - 0.05, 4], [M.leap + 0.15, 16], [M.land - 0.4, -4], [M.land, -8], [M.land + 0.4, -5]);
  c.head = [0.10 * blend * sin(w - 0.8), k([M.crouch, 1.32], [M.leap - 0.05, 0.85], [M.leap + 0.2, 1.6], [M.land, 1.45], [M.land + 0.15, 0.85], [M.land + 0.5, 1.32]) + 0.07 * blend * cos(2 * w - 0.9),
    k([M.crouch, -0.72], [M.leap, -0.4], [M.leap + 0.25, -0.7], [M.land, -0.6], [M.land + 0.5, -0.72])];
  c.look = [-7 * blend * cos(w - 0.5), k([M.crouch, 0], [M.leap - 0.05, 10], [M.leap + 0.3, 10], [M.land - 0.3, -10], [M.land + 0.4, 0]) + 5 * blend * sin(2 * w - 0.6), 7 * blend * sin(w - 1)];
  c.jaw = k([M.leap - 0.05, 0], [M.leap + 0.15, 34], [M.land - 0.35, 30], [M.land + 0.05, 2], [M.land + 0.4, 0]) + 6 + 5 * blend * (1 + sin(2 * w));
  const sly = 0.36 + 0.08 * sin(t * 1.3);
  const blink = (at) => 1 - k([at, 0], [at + 0.07, 1], [at + 0.17, 0]);
  const shut = blink(1.3) * blink(M.land + 0.02) * blink(5.7);
  const wide = k([M.leap - 0.05, 0], [M.leap + 0.1, 0.35], [M.land - 0.2, 0.3], [M.land, 0]);
  c.eyes = { R: { open: (sly + 0.14 + wide) * shut, under: 0.5, slant: 7 }, L: { open: (sly + wide) * shut, under: 0.5, slant: 13 } };
  c.gaze = [k([0.7, 0], [0.85, 22], [1.7, 22], [1.85, -14], [2.7, -14], [2.85, 0]), k([M.leap, 0], [M.land - 0.6, -14], [M.land, 0])];
  c.petals = k([M.leap, 6], [M.leap + 0.2, 26], [M.land, 0]);
  // Arms wave as it walks; in the air they go out flat as wings, with two flaps.
  const flap = inAir ? 10 * sin((t - M.leap) / (M.land - M.leap) * 4 * PI + 0.6) : 0;
  const wing = k([M.crouch, 0], [M.leap - 0.05, 0], [M.leap + 0.12, 1], [M.land - 0.08, 1], [M.land + 0.25, 0]);
  const tuck = k([M.crouch, 0], [M.leap - 0.05, 1], [M.leap + 0.1, 0]);
  const arm = (s) => {
    const swing = s * 20 * blend * sin(w);
    return { up: lerp(20 + 10 * blend * sin(w * 2 + s) + swing * 0.4, 15 + flap, wing) - 16 * tuck, curl: lerp(34, -14 - flap * 0.4, wing) + 10 * tuck, sweep: lerp(12 + swing, 4, wing) };
  };
  c.arm = { R: arm(1), L: arm(-1) };
  c.wave = lerp(12, 3, wing);
  c.waveRate = 6.4;
  c.stretch = lerp(1, 1.18, wing);
  c.ripple = 0.055;
  for (const [n, s] of [["R", 1], ["L", -1]]) {
    const g = c.leg[n];
    if (going) {
      const p = (((ph + (s > 0 ? 0 : 0.5)) % 1) + 1) % 1;
      if (p < 0.5) {
        const f = p / 0.5;                              // planted, sliding back under it
        g.at = [s * 0.34, 0.03, lerp(-M.reach, M.reach, f) - 0.12];
        g.lift = -22 * clamp((f - 0.72) / 0.28);
        g.curl = lerp(26, 0, f);
        g.at[1] += 0.12 * clamp((f - 0.72) / 0.28) ** 2;
      } else {
        const f = (p - 0.5) / 0.5, e = smooth(f);       // whipping forward, tip trailing
        g.at = [s * (0.34 + 0.12 * sin(PI * f)), 0.03 + 0.12 * (1 - f) ** 3 + 0.42 * sin(PI * f) ** 1.2, lerp(M.reach, -M.reach, e) - 0.12];
        g.lift = track(f, [[0, -22], [0.35, -52], [0.72, 12], [1, 0]]);
        g.curl = track(f, [[0, 0], [0.35, -40], [0.7, 50], [1, 26]]);
      }
      g.splay = 8;
    } else if (inAir) {
      const trail = sin(PI * fly);
      g.at = [s * 0.4, 0.03 + Math.max(air - 0.10, 0) * 1.0, 0.42 * trail - 0.02 - 0.2 * fly + s * 0.12 * trail];
      g.lift = -78 * clamp(trail * 2.2);
      g.curl = -30 * trail + 26 * sin(t * 9 + s) * trail + 16;
      g.splay = 14;
    } else {
      g.at = [s * 0.46, 0.03, -0.06 + 0.12 * s * (t < M.leap ? 1 : 0)];
      g.splay = 20;
    }
  }
  // Ease the feet between the ways of moving, so nothing jumps.
  for (const n of ["R", "L"]) {
    const g = c.leg[n];
    const now = [...g.at, g.lift, g.curl, g.splay];
    if (state.mode !== `${going}${inAir}`) { state.from = state.feet; state.since = t; }
    const f = smooth(clamp((t - (state.since ?? -9)) / 0.11));
    const use = state.from ? now.map((v, i) => lerp(state.from[n][i], v, f)) : now;
    (state.next ??= {})[n] = use;
    Object.assign(g, { at: use.slice(0, 3), lift: use[3], curl: use[4], splay: use[5] });
  }
  state.mode = `${going}${inAir}`;
  state.feet = state.next;
  state.next = {};
  c.show = { PotWhole: false, Cracks: true, Shards: false };
  c.view = { azimuth: k([0, 52], [M.crouch, 40], [M.leap + 0.5, 22], [M.land + 0.4, 28], [M.end, 50]), elevation: k([0, 10], [M.leap + 0.4, 7], [M.end, 10]),
    distance: k([0, 11.6], [M.leap, 12.4], [M.leap + 0.15, 16], [M.leap + 0.6, 16], [M.land + 0.3, 12.6], [M.end, 11.6]) * 1.1, aim: [0, 2.7 + air * 0.85, state.z - 0.5] };
  return c;
}

// ---- Broken pot pieces: thrown out, tumble, land flat, fade ----
function shards(info, t, bones) {
  const { shard, floor } = info.count;
  info.shards.forEach((c, k) => {
    const f0 = flat(c);
    const name = `Shard${k + 1}`;
    const rnd = (n) => { const x = sin(k * 12.9898 + n * 78.233) * 43758.5453; return x - Math.floor(x); };
    if (t <= 0) {
      const gap = clamp((t + 0.45) / 0.45) * 0.012;
      const out = unit([c[0], 0, c[2]]);
      bones[name] = matrix({ ...f0, p: add(c, out, k < shard ? gap : 0) });
      return;
    }
    const out = unit([c[0] + 0.001, 0, c[2]]), piece = k < shard + floor, slab = piece && k >= shard;
    const speed = piece ? 1.7 + 1.5 * rnd(1) : 1.0 + 2.6 * rnd(1), up = piece ? 2.2 + 2.2 * rnd(2) : 2.5 + 3 * rnd(2), g = 15;
    const rest = slab ? 0.04 : piece ? 0.09 : 0.05;
    const fall = (up + Math.sqrt(up * up + 2 * g * Math.max(c[1] - rest, 0.01))) / g;
    // One flight, a little second hop, then still.
    const hop = fall * 0.45, a = Math.min(t, fall), b = clamp(t - fall, 0, hop);
    const y = t < fall ? c[1] + up * a - g / 2 * a * a : rest + (g / 2) * b * (hop - b) * 0.8;
    const travel = speed * (a + b * 0.45);
    const p = [c[0] + out[0] * travel, Math.max(y, rest), c[2] + out[2] * travel];
    const turns = piece ? 1 : 2;
    const q = clamp(t / (fall + hop)), flip = slab ? 360 : piece ? (k % 2 === 0 ? -90 - 360 * turns : 90 + 360 * turns) : 720;
    const axis = unit(cross(out, [0, 1, 0]));
    bones[name] = matrix(spin({ ...flat(), p }, axis, flip * (1 - (1 - q) ** 1.6) * rad));
  });
}

export function simulate(info, clip, fps = 25) {
  const plant = new Plant(info), dt = 1 / 200, state = { z: 0, dt };
  const end = clip === "wake" ? WAKE.end : MOVE.end;
  const frames = [];
  const every = Math.round(200 / fps);
  // Let the springs settle before the first frame.
  for (let i = 0; i < 400; i++) plant.step(clip === "wake" ? wake(0) : move(0, { z: 0, dt: 0 }), dt, false);
  for (let i = 0; i < Math.round(end * 200); i++) {
    const t = i * dt;
    const c = clip === "wake" ? wake(t) : move(t, state);
    const draw = i % every === 0;
    const bones = plant.step(c, dt, draw);
    if (!draw) continue;
    shards(info, c.shardTime ?? 9, bones);
    frames.push({ t, bones, show: { ...c.show, ...(c.shardTime > 2 ? { Shards: false } : {}) },
      shardFade: clamp((2 - (c.shardTime ?? 9)) / 0.6), view: c.view });
  }
  return { frames };
}
