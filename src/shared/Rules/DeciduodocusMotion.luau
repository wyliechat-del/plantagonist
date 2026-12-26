--!native
--!optimize 2
--[[
	How a Snaposaurus Rex turns into the Deciduodocus (level 7, the tree), and
	how the tree goes at the end. Both are worked out from the time alone, so
	every player sees the same, whenever they came.

	Lengths are in the tree model's own units: its feet at the origin, its face
	to -z. A frame is { p, x, y, z }. Bones can't change size, so what grows
	sits in cages of bones (scripts/models/build_deciduodocus.py): the bones of
	a cage move apart or together, and all turn the same way.

	`Motion` is Rules/SeedlingMotion (passed in, as Rules require nothing),
	`config` is Config/Deciduodocus, `model` is Config/DeciduodocusModel and
	`old` is Config/SnaposaurusModel.
]]

local DeciduodocusMotion = {}

local v3 = vector.create
local sin, cos, pi, atan2 = math.sin, math.cos, math.pi, math.atan2
local clamp, max, min, floor = math.clamp, math.max, math.min, math.floor
local dot, cross, len = vector.dot, vector.cross, vector.magnitude
local ORIGIN, UP, ACROSS = v3(0, 0, 0), v3(0, 1, 0), v3(1, 0, 0)
local AWAY = v3(0, -50, 0)
local SIDES = { "R", "L" }

type Frame = { p: vector, x: vector, y: vector, z: vector }

local function vec(list: { number }): vector
	return v3(list[1], list[2], list[3])
end

local function vecs(list: { { number } }): { vector }
	local out = {}
	for i, p in list do
		out[i] = vec(p)
	end
	return out
end

local function unit(a: vector): vector
	local size = len(a)
	return if size > 1e-9 then a / size else a
end

local function mix(a: any, b: any, f: number): any
	return a + (b - a) * f
end

local function ease(f: number): number
	return f * f * (3 - 2 * f)
end

local function share(t: number, span: { number }): number
	return clamp((t - span[1]) / (span[2] - span[1]), 0, 1)
end

local function span(t: number, from: number, to: number): number
	return ease(clamp((t - from) / (to - from), 0, 1))
end

local function over(t: number, times: { number }): number
	return ease(share(t, times))
end

-- A number between 0 and 1 for each k, always the same.
local function random(k: number): number
	local x = sin(k * 127.1 + 11.7) * 43758.5453
	return x - floor(x)
end

-- The shortest way round from one angle to another.
local function toward(from: number, to: number): number
	return atan2(sin(to - from), cos(to - from))
end

local function turnAbout(v: vector, axis: vector, a: number): vector
	local c = cos(a)
	return v * c + cross(axis, v) * sin(a) + axis * (dot(axis, v) * (1 - c))
end

local STILL: Frame = { p = ORIGIN, x = ACROSS, y = UP, z = v3(0, 0, 1) }

local function dir(f: Frame, v: vector): vector
	return f.x * v.x + f.y * v.y + f.z * v.z
end

local function spin(f: Frame, axis: vector, a: number): Frame
	return {
		p = f.p,
		x = turnAbout(f.x, axis, a),
		y = turnAbout(f.y, axis, a),
		z = turnAbout(f.z, axis, a),
	}
end

-- The turn that takes direction `a` to `b`, `f` of the way, put on a frame.
local function lean(frame: Frame, a: vector, b: vector, f: number): Frame
	local axis = cross(a, b)
	local size = len(axis)
	if size < 1e-6 or f <= 0 then
		return frame
	end
	return spin(frame, axis / size, atan2(size, dot(a, b)) * f)
end

-- What `inner` is, seen from `outer`.
local function within(outer: Frame, inner: Frame): Frame
	local function turn(v: vector): vector
		return v3(dot(outer.x, v), dot(outer.y, v), dot(outer.z, v))
	end
	return { p = turn(inner.p - outer.p), x = turn(inner.x), y = turn(inner.y), z = turn(inner.z) }
end

-- `inner`, seen from `f`, out where `f` is, with lengths `size` times as big.
local function carry(f: Frame, inner: Frame, size: number): Frame
	return {
		p = f.p + dir(f, inner.p) * size,
		x = dir(f, inner.x),
		y = dir(f, inner.y),
		z = dir(f, inner.z),
	}
end

local function frameAt(p: vector, y: vector, x: vector): Frame
	x = unit(x - y * dot(x, y))
	return { p = p, x = x, y = y, z = cross(x, y) }
end

-- A frame at each point: y along the line, x carried from point to point.
local function frames(points: { vector }): { Frame }
	local out, x, n = table.create(#points), ACROSS, #points
	for i, p in points do
		local y = unit(points[min(i + 1, n)] - points[max(i - 1, 1)])
		if math.abs(dot(x, y)) > 0.98 then
			x = v3(0, 0, 1)
		end
		local f = frameAt(p, y, x)
		x = f.x
		out[i] = f
	end
	return out
end

-- A line of points that knows how long it is.
type Line = { p: { vector }, s: { number }, long: number }

local function newLine(points: { vector }): Line
	local s = { 0 }
	for i = 2, #points do
		s[i] = s[i - 1] + len(points[i] - points[i - 1])
	end
	return { p = points, s = s, long = s[#s] }
end

local function lineAt(line: Line, d: number): vector
	d = clamp(d, 0, line.long)
	local i = 2
	while i < #line.s and line.s[i] < d do
		i += 1
	end
	local before = line.s[i - 1]
	return mix(line.p[i - 1], line.p[i], (d - before) / max(line.s[i] - before, 1e-6))
end

local function lineWay(line: Line, d: number): vector
	return unit(lineAt(line, min(d + 0.12, line.long)) - lineAt(line, max(d - 0.12, 0)))
end

local function even(points: { vector }, n: number): { vector }
	local line, out = newLine(points), table.create(n)
	for i = 1, n do
		out[i] = lineAt(line, line.long * (i - 1) / (n - 1))
	end
	return out
end

-- From one line's shape to another's: the way and length of each piece.
local function bend(
	from: { vector },
	to: { vector },
	start: vector,
	f: (number) -> number
): { vector }
	local out = { start }
	for i = 2, #from do
		local a, b, k = from[i] - from[i - 1], to[i] - to[i - 1], f((i - 2) / (#from - 2))
		local long = mix(len(a), len(b), k)
		out[i] = out[i - 1] + unit(mix(unit(a), unit(b), k)) * long
	end
	return out
end

-- The three corners of a cage's row, or the four round a clump.
local function corners(name: string, count: number): { string }
	local out = {}
	for i = 1, count do
		out[i] = `{name}_{i}`
	end
	return out
end

function DeciduodocusMotion.new(Motion: any, config: any, model: any, old: any): any
	local T = config.change
	local HIPS = model.hips
	local rest = {}
	for name, p in model.rest do
		rest[name] = vec(p)
	end
	local was: { [string]: Frame } = {}
	for name, m in old.rest do
		was[name] = {
			p = v3(m[1], m[2], m[3]),
			x = v3(m[4], m[5], m[6]),
			y = v3(m[7], m[8], m[9]),
			z = v3(m[10], m[11], m[12]),
		}
	end
	local sim: any = {
		track = Motion.track,
		config = config,
		model = model,
		old = old,
		rest = rest,
		was = was,
		-- How much higher or lower the ground is under each fallen petal
		-- and leaf (bone name to units).
		lift = {},
		egg = vec(model.egg),
		oldGlow = vecs(old.glow or model.oldGlow),
		glow = vecs(model.glow),
	}

	-- The trunk's rows, the ribs', the clumps and the limbs.
	sim.trunk = {}
	for i, y in model.rows do
		sim.trunk[i] = {
			y = y,
			names = if i == 1 then { "LegR1", "LegL1", "Trunk1_3" } else corners(`Trunk{i}`, 3),
		}
	end
	sim.feet = {}
	for _, side in SIDES do
		sim.feet[side] = { names = corners(`Root{side}`, 4), at = vec(model.feet[side]) }
	end
	sim.clumps, sim.limbs, sim.antlers = {}, {}, {}
	for i, at in model.clumps do
		sim.clumps[i] = { names = corners(`Clump{i}`, 4), at = vec(at) }
	end
	for i, limb in model.limbs do
		local antler = model.antlers[i]
		sim.limbs[i] = {
			names = corners(`Limb{i}`, 4),
			at = vec(limb.pivot),
			way = vec(limb.way),
			long = limb.long,
		}
		sim.antlers[i] = {
			names = corners(`Antler{i}`, 4),
			root = vec(antler.root),
			way = vec(antler.way),
			long = antler.long,
		}
	end
	sim.hair = { names = corners("Hair", 4), at = v3(0, 12.6, 0) }
	sim.oldHead, sim.oldJaw = corners("OldHead", 4), corners("OldJaw", 4)

	-- Where the Snaposaurus's lines go. The legs and the tail start unwound.
	local function unwound(p: vector): vector
		return turnAbout(p, UP, pi * clamp(1 - p.y / HIPS, 0, 1))
	end
	local spine = {}
	for i = 1, old.count.Spine do
		spine[i] = was[`Spine{i}`].p
	end
	sim.spine, sim.hip = spine, 13
	local tail = { v3(0, HIPS, 0) }
	for i = 2, #model.tail do
		table.insert(tail, unwound(vec(model.tail[i])))
	end
	sim.tailTo = even(tail, sim.hip)
	sim.bodyTo = even({
		v3(0, HIPS, 0),
		v3(0, 7.4, 0.05),
		v3(0, 8.9, 0.1),
		v3(0, 10.4, 0.1),
		v3(0, 11.5, 0.05),
	}, #spine - sim.hip + 1)
	sim.legTo, sim.legFrom = {}, {}
	for _, side in SIDES do
		local leg = {}
		for i, p in model.strands[side] do
			leg[i] = unwound(vec(p))
		end
		sim.legTo[side] = even(leg, 10)
		local from = {}
		for i = 1, 10 do
			from[i] = was[`Leg{side}{i}`].p
		end
		sim.legFrom[side] = from
	end
	-- What hangs on what, seen from there.
	sim.on = {}
	local function hang(name: string, from: string)
		sim.on[name] = within(was[from], was[name])
	end
	hang("Pot", "Spine13")
	hang("Chest", "Spine18")
	hang("Bloom", "Spine14")
	hang("Jaw", "Head")
	for name in was do
		if string.find(name, "^Tongue") or string.find(name, "^Eye") then
			hang(name, "Head")
		elseif
			string.find(name, "^Petal")
			or string.find(name, "^Vine")
			or string.find(name, "^Arm")
		then
			hang(name, "Bloom")
		end
	end
	for k = 1, 4 do
		hang(`Hand{k}`, `Arm{k}_12`)
	end
	sim.fins = {}
	for i = 1, 25 do
		local at, near = was[`Fin{i}`].p, 1
		for j, p in spine do
			if len(p - at) < len(spine[near] - at) then
				near = j
			end
		end
		hang(`Fin{i}`, `Spine{near}`)
		sim.fins[i] = near
	end

	-- The ribs lie shut round the chest.
	sim.ribs = {}
	for n, r in model.ribs do
		local points = vecs(r.points)
		local count, row, side = #points, (n - 1) // 2, r.side
		local shut = { points[1] }
		for i = 2, count do
			local a = mix(0.25, 3.0, (i - 2) / (count - 2))
			shut[i] = shut[i - 1]
				+ v3(side * cos(a) * 1.05, -0.10 - 0.05 * row, -sin(a) * 1.05)
					* (4.6 / (count - 1))
		end
		local names, offsets = {}, {}
		for i = 1, count do
			names[i], offsets[i] = {}, {}
			for k = 1, 3 do
				names[i][k] = `Rib{n}_{i}_{k}`
				offsets[i][k] = rest[names[i][k]] - points[i]
			end
		end
		sim.ribs[n] = {
			row = row,
			points = points,
			shut = shut,
			names = names,
			offsets = offsets,
			way = unit(points[count] - points[1]),
			frames = frames(points),
		}
	end

	-- The vines: how far along each bone is.
	sim.vines = {}
	for n, v in model.vines do
		local line = newLine(vecs(v.points))
		local names, ways = {}, {}
		for i = 1, #line.p do
			names[i], ways[i] = `Vine{n}_{i}`, lineWay(line, line.s[i])
		end
		sim.vines[n] = { line = line, r = v.r, names = names, ways = ways }
	end
	-- Which vine each arm becomes: those that are nearest round the trunk,
	-- so that no arm has to go across it.
	local best, pick = math.huge, { 1, 2, 3, 4 }
	local arms, to = {}, {}
	for k = 1, 4 do
		local p = was[`Arm{k}_9`].p
		arms[k] = atan2(p.x, if k > 2 then 0.6 else -0.6)
		local line = DeciduodocusMotion.winding(sim, k, 0, T.arms[2])
		local mid = line[#line // 2 + 3]
		to[k] = atan2(mid.x, mid.z)
	end
	for a = 1, 4 do
		for b = 1, 4 do
			for c = 1, 4 do
				local d = 10 - a - b - c
				if a ~= b and b ~= c and a ~= c and d >= 1 and d <= 4 then
					local cost = 0
					for k, v in { a, b, c, d } do
						cost += toward(arms[k], to[v]) ^ 2
					end
					if cost < best then
						best, pick = cost, { a, b, c, d }
					end
				end
			end
		end
	end
	sim.arms = pick
	return sim
end

-- How far out the wood goes at `p`'s height and side of the trunk.
local function barkAt(model: any, p: vector): number
	local rows = model.barkRows
	local round = #rows[1]
	local y = p.y / model.barkTop * #rows
	if y < 0 or y > #rows then
		return 0
	end
	local a = floor((atan2(p.x, -p.z) / (2 * pi)) % 1 * round)
	local row = floor(y)
	local most = 0
	for i = -1, 1 do
		for j = 0, 1 do
			local far = rows[min(row + j, #rows - 1) + 1][(a + i) % round + 1]
			most = max(most, far)
		end
	end
	return most
end

--[[
	Vine `n` winding on, like a rope round a post, `f` of the way: the bones
	that are on the trunk lie on their own places there, so it can't go through
	the wood; the rest runs straight off it, outwards, and is held off the
	wood. Returns where each bone is, and how many are on.
]]
function DeciduodocusMotion.winding(sim: any, n: number, f: number, t: number): ({ vector }, number)
	local vine = sim.vines[n]
	local line: Line = vine.line
	local count = #line.p
	local on = mix(0.11, 1, f) * line.long
	local loose = min(line.long - on, max(5.2 - on, 3.2))
	local from, way = lineAt(line, on), lineWay(line, on)
	local out = unit(v3(from.x, 0, from.z))
	local points, need = table.create(count), table.create(count, 0)
	local wound = 0
	for i = 1, count do
		local s = line.s[i]
		if s <= on + 1e-6 then
			points[i] = line.p[i]
			wound = i
		else
			local d = (s - on) / (line.long - on) * loose
			local free = d * d / (d + 1.2)
			local p = from
				+ way * d
				+ out * (free * (0.30 + 0.16 * sin(t * 5 + n * 2 - d * 0.9)))
				+ UP * (free * (0.16 + 0.20 * sin(t * 3.7 + n * 1.7 - d * 1.1)))
			points[i] = p
			need[i] = max(0, barkAt(sim.model, p) + vine.r * 1.1 - len(v3(p.x, 0, p.z)))
		end
	end
	local push = table.create(count, 0)
	for i = 1, count do
		for j = max(1, i - 2), min(count, i + 2) do
			push[i] = max(push[i], need[j])
		end
	end
	for i = wound + 1, count do
		if push[i] > 0 then
			local p = points[i]
			local r = max(len(v3(p.x, 0, p.z)), 1e-3)
			points[i] = v3(p.x * (1 + push[i] / r), p.y, p.z * (1 + push[i] / r))
		end
	end
	return points, wound
end

-- ---- The tree's bones ----

-- A cage of bones round something that grows from `at`: moved to `to`,
-- `size` times as big and turned like `turn`.
local function cage(
	bones: any,
	rest: any,
	names: { string },
	at: vector,
	to: vector,
	size: number,
	turn: Frame
)
	for _, name in names do
		local d = rest[name] - at
		bones[name] = { p = to + dir(turn, d) * size, x = turn.x, y = turn.y, z = turn.z }
	end
end

-- The vines' bones: at rest where they are on, else turned with the line.
local function layVine(sim: any, bones: any, n: number, points: { vector }, wound: number)
	local vine = sim.vines[n]
	local count = #points
	for i, name in vine.names do
		local f = STILL
		if i > wound then
			local y = unit(points[min(i + 1, count)] - points[max(i - 1, 1)])
			f = lean(STILL, vine.ways[i], y, 1)
		end
		bones[name] = { p = points[i], x = f.x, y = f.y, z = f.z }
	end
end

local function layRest(sim: any, bones: any, names: { string })
	for _, name in names do
		bones[name] = { p = sim.rest[name], x = STILL.x, y = STILL.y, z = STILL.z }
	end
end

-- The trunk and the roots with the legs wound `twist` of the way.
local function layTrunk(sim: any, bones: any, twist: number, roots: number)
	local HIPS = sim.model.hips
	local function angle(y: number): number
		return pi * (1 - twist) * clamp(1 - y / HIPS, 0, 1)
	end
	-- Each row turns as far as it goes round. Then what it holds goes round
	-- with it, however far out the cage's corners are.
	for _, row in sim.trunk do
		local a = angle(row.y)
		local turn = spin(STILL, UP, a)
		for _, name in row.names do
			bones[name] =
				{ p = turnAbout(sim.rest[name], UP, a), x = turn.x, y = turn.y, z = turn.z }
		end
	end
	for _, foot in sim.feet do
		local a = angle(0.4)
		local f = spin(STILL, UP, a)
		cage(bones, sim.rest, foot.names, foot.at, turnAbout(foot.at, UP, a), roots, f)
	end
end

local function layRib(bones: any, rib: any, points: { vector }, thick: number)
	local turn = lean(STILL, rib.way, unit(points[#points] - points[1]), 1)
	for i, f in frames(points) do
		local home: Frame = rib.frames[i]
		for k, name in rib.names[i] do
			local d = rib.offsets[i][k]
			local at = f.p
				+ (f.x * dot(home.x, d) + f.y * dot(home.y, d) + f.z * dot(home.z, d)) * thick
			bones[name] = { p = at, x = turn.x, y = turn.y, z = turn.z }
		end
	end
end

-- Where the fallen petals and leaves lie.
local function layGround(sim: any, bones: any)
	for name, p in sim.rest do
		if string.find(name, "^Skirt") or string.find(name, "^Litter") then
			bones[name] =
				{ p = p + UP * (sim.lift[name] or 0), x = STILL.x, y = STILL.y, z = STILL.z }
		end
	end
end

-- The tree as it stands, after its change.
function DeciduodocusMotion.stand(sim: any): any
	local bones = {}
	for name, p in sim.rest do
		bones[name] = { p = p, x = STILL.x, y = STILL.y, z = STILL.z }
	end
	layGround(sim, bones)
	return bones
end

-- ---- The change ----

-- Where the Snaposaurus's bones are. Returns them, its size, where its head,
-- its eyes and its heart are, and its flower's petals (their feet and ways).
local function poseOld(sim: any, t: number): (any, number, any)
	local T, was, track = sim.config.change, sim.was, sim.track
	local bones = {}
	local function up(a: number, b: number): number
		return span(t, T.rear[1] + a, T.rear[2] + b)
	end
	local S = mix(T.small, T.big, up(0.2, 0.1))
	local breath = sin(t * 2.6) * (1 - up(0, 0))
	local spine, HIP = sim.spine, sim.hip
	local hip = mix(spine[HIP] * T.small, v3(0, sim.model.hips, 0), up(0.1, 0))
	hip += UP * (0.05 * breath)
	local back, fore = {}, {}
	for i = HIP, 1, -1 do
		table.insert(back, spine[i] * S)
	end
	for i = HIP, #spine do
		table.insert(fore, spine[i] * S)
	end
	local tailUp, neckUp = up(0, -0.1), up(0.15, 0.1)
	local tail = bend(back, sim.tailTo, hip, function(q)
		return ease(clamp(tailUp * 1.35 - 0.35 * q, 0, 1))
	end)
	local neck = bend(fore, sim.bodyTo, hip, function(q)
		return ease(clamp(neckUp * 1.5 - 0.5 * (1 - q), 0, 1))
	end)
	local points = {}
	for i = #tail, 1, -1 do
		local p = tail[i]
		table.insert(points, v3(p.x, max(p.y, 0.25), p.z))
	end
	for i = 2, #neck do
		table.insert(points, neck[i])
	end
	local f = {}
	for i, p in points do
		local y = unit(points[min(i + 1, #points)] - points[max(i - 1, 1)])
		f[i] = frameAt(p, y, ACROSS)
		bones[`Spine{i}`] = f[i]
	end
	bones.Pot = carry(f[13], sim.on.Pot, S)

	-- The heart comes to where the tree's is.
	local chest = carry(f[18], sim.on.Chest, S)
	local glow = within(was.Chest, { p = sim.oldGlow[1], x = ACROSS, y = UP, z = STILL.z }).p
	local heart = chest.p + dir(chest, glow) * S
	local toHeart = (sim.egg - heart) * up(0.4, 0.1)
	chest.p += toHeart
	heart += toHeart
	bones.Chest = chest

	-- The leaves on its back draw in.
	for i = 1, 25 do
		local near = f[sim.fins[i]]
		local fin = carry(near, sim.on[`Fin{i}`], S)
		local away = span(t, T.front[1] + 0.2 + i * 0.03, T.front[1] + 1.1 + i * 0.03)
		fin.p = if away >= 1 then AWAY else mix(fin.p, near.p - fin.y * (0.9 * S), away)
		bones[`Fin{i}`] = fin
	end

	-- The head rises, looks up, then bows, so that its antlers stand the way
	-- the crown will before the bark comes to them.
	local keys = table.clone(T.nod)
	table.insert(keys, { T.bowAt, sim.model.bow })
	local nod = track(t, keys) + 0.035 * sin(t * 3.1)
	local turn = spin(STILL, ACROSS, nod)
	local headRest = was.Head
	local eyeRest = (sim.oldGlow[2] + sim.oldGlow[3]) / 2 - headRest.p
	local eye = dir(turn, v3(0, eyeRest.y, eyeRest.z)) * S
	local offset = dir(turn, headRest.p - spine[#spine]) * S
	local headAt = points[#points] + offset
	local eyeTo = v3(0, sim.glow[2].y, sim.glow[2].z + 0.25)
	headAt += (eyeTo - eye - sim.bodyTo[#sim.bodyTo] - offset) * up(0.8, 0.1)
	-- `head` is how the model's own axes stand at the head's bone.
	local head: Frame = { p = headAt, x = turn.x, y = turn.y, z = turn.z }
	local headBone: Frame = {
		p = headAt,
		x = dir(turn, headRest.x),
		y = dir(turn, headRest.y),
		z = dir(turn, headRest.z),
	}
	bones.Head = headBone
	local shutting = over(t, T.jaw)
	local jaw = carry(headBone, sim.on.Jaw, S)
	local jawTurn = 0.20 * shutting + (1 - shutting) * 0.03 * breath
	bones.Jaw = spin(jaw, jaw.x, jawTurn)
	local eyes = {}
	for i = 2, 3 do
		eyes[i - 1] = headAt + dir(turn, sim.oldGlow[i] - headRest.p) * S
	end
	for _, name in { "EyeR", "EyeL" } do
		if was[name] then
			bones[name] = carry(headBone, sim.on[name], S)
		end
	end
	-- The vines in its mouth draw back in.
	local draw = 1 - span(t, T.jaw[1] - 0.1, T.jaw[2] - 0.1)
	for k = 1, 4 do
		for i = 1, 10 do
			local q = (i - 1) / 9
			local at = q * 9 * draw
			local a = floor(at)
			local b = min(a + 1, 9)
			local m = carry(headBone, sim.on[`Tongue{k}_{i}`], S)
			local pa = carry(headBone, sim.on[`Tongue{k}_{a + 1}`], S).p
			local pb = carry(headBone, sim.on[`Tongue{k}_{b + 1}`], S).p
			m.p = mix(pa, pb, at - a)
				+ v3(sin(t * 2.3 + k - q * 3), sin(t * 2.9 + k * 2 - q * 3), 0)
					* (0.10 * q * draw)
			if draw <= 0 then
				m.p = AWAY
			end
			bones[`Tongue{k}_{i}`] = m
		end
	end

	-- The flower rides on the back, and sits up round the neck at the end.
	local bloom = carry(f[14], sim.on.Bloom, S)
	bones.Bloom = bloom
	local petals = {}
	local gust = 0.16 * sin(clamp((t - 1) / 1.8, 0, 1) * pi)
	for k, petal in sim.old.petals do
		local first, last, top
		for i = 1, petal.count do
			local q = (i - 1) / (petal.count - 1)
			local m = carry(bloom, sim.on[`Petal{k}_{i}`], S)
			first, last, top = first or m, m, if i == 2 then m.z else top
			bones[`Petal{k}_{i}`] =
				spin(m, m.x, 0.05 * q * sin(t * 2.2 + k * 1.3 - q * 2) + gust * q)
		end
		petals[k] = { at = first.p, way = unit(last.p - first.p), top = top }
	end
	-- The four back vines draw in as the branches open.
	local inward = 1 - span(t, T.ribs[1] - 0.6, T.ribs[1] + 0.9)
	for k = 1, 4 do
		for i = 1, 9 do
			local q = (i - 1) / 8
			local at = (i - 1) * inward
			local a = floor(at)
			local b = min(a + 1, 8)
			local m = carry(bloom, sim.on[`Vine{k}_{i}`], S)
			local pa = carry(bloom, sim.on[`Vine{k}_{a + 1}`], S).p
			local pb = carry(bloom, sim.on[`Vine{k}_{b + 1}`], S).p
			m.p = mix(pa, pb, at - a)
				+ v3(sin(t * 1.9 + k * 2 - q * 3) * 0.35, 0, cos(t * 1.6 + k - q * 3) * 0.3)
					* (q * S * inward)
			if inward <= 0 then
				m.p = AWAY
			end
			bones[`Vine{k}_{i}`] = m
		end
	end
	-- The legs unbend.
	local legs = up(0.1, 0)
	for _, side in SIDES do
		local pts = {}
		for i, p in sim.legFrom[side] do
			p *= T.small
			if i == 1 then
				p += (hip - spine[HIP] * T.small) * (1 - legs)
			end
			pts[i] = mix(p, sim.legTo[side][i], legs)
		end
		for i, p in pts do
			local y = unit(pts[min(i + 1, 10)] - pts[max(i - 1, 1)])
			bones[`Leg{side}{i}`] = frameAt(p, y, ACROSS)
		end
		-- The claws draw up into the leg as the roots grow.
		local foot = v3(pts[10].x, 0, pts[10].z)
			+ UP * (1.5 * span(t, T.roots[1] - 0.3, T.roots[1] + 0.9))
		for _, part in { "Foot", "Toes" } do
			local name = part .. side
			local m = was[name]
			bones[name] = { p = foot + (m.p - was[`Foot{side}`].p) * S, x = m.x, y = m.y, z = m.z }
		end
	end
	return bones,
		S,
		{ head = head, jaw = jawTurn, eyes = eyes, heart = heart, bloom = bloom, petals = petals }
end

-- The four arms reach out and become the vines that wind round the trunk.
local function poseArms(sim: any, t: number, S: number, info: any, was: any, tree: any)
	local T = sim.config.change
	local reach = over(t, T.arms)
	local wrap = over(t, T.wrap)
	for k = 1, 4 do
		local v = sim.arms[k]
		local points, wound = DeciduodocusMotion.winding(sim, v, wrap, t)
		local own = reach >= 1
		if own then
			layVine(sim, tree, v, points, wound)
		else
			layRest(sim, tree, sim.vines[v].names)
		end
		local line = newLine(points)
		local pts = {}
		for i = 1, 12 do
			local q = (i - 1) / 11
			local p = carry(info.bloom, sim.on[`Arm{k}_{i}`], S).p
				+ v3(
						sin(t * 2.1 + k * 1.9 - q * 3) * 0.75,
						sin(t * 1.7 + k - q * 3) * 0.6,
						cos(t * 2.4 + k * 2.3 - q * 2) * 0.5
					)
					* (q * S)
			local f = ease(clamp(reach * 1.3 - 0.3 * (1 - q), 0, 1))
			if f > 0 then
				-- Round the trunk to its new place, not through it.
				local to = lineAt(line, line.long * q)
				local a0 = atan2(p.x, p.z)
				local a = a0 + toward(a0, atan2(to.x, to.z)) * f
				local y = mix(p.y, to.y, f)
				local wood = barkAt(sim.model, v3(sin(a), min(y, 8.9), cos(a)))
				local off = (wood + 0.22)
					* min(1, q * 5)
					* sin(pi * min(f, 0.5))
					* (1 - span(f, 0.85, 1))
				local far = mix(len(v3(p.x, 0, p.z)), len(v3(to.x, 0, to.z)), f)
				far = max(far, off)
				p = v3(sin(a) * far, y, cos(a) * far)
			end
			pts[i] = p
		end
		local row = frames(pts)
		for i, m in row do
			if own then
				m.p = AWAY
			end
			was[`Arm{k}_{i}`] = m
		end
		-- The mouth at its tip.
		local tip = if own then frames(points)[#points] else row[12]
		local hand = carry(tip, sim.on[`Hand{k}`], S)
		was[`Hand{k}`] = hand
		local chew = 0.16 * (1 + sin(t * 6 + k * 2)) * (1 - span(t, T.lose[1] - 0.3, T.lose[1]))
		was[`Trap{k}1`] = spin(hand, hand.x, chew)
		was[`Trap{k}2`] = spin(hand, hand.x, -chew)
	end
end

-- The skull sinks into the trunk; the antlers don't: the brow carries them up
-- to where the crown will grow, and each limb of it grows over one.
local function poseSkull(sim: any, bones: any, t: number, S: number, info: any)
	local T, was, rest = sim.config.change, sim.was, sim.rest
	local head: Frame = info.head
	local at = was.Head.p
	local sink = 1 - 0.45 * span(t, 3.6, 4.4)
	local small = S * (1 - 0.35 * span(t, 3.9, 4.6))
	local function skull(names: { string }, jaw: number)
		for _, name in names do
			local d = rest[name] - at
			if jaw ~= 0 then
				local pivot = was.Jaw.p - at
				d = pivot + turnAbout(d - pivot, was.Jaw.x, jaw)
			end
			d = v3(d.x, d.y, d.z * sink) * small
			bones[name] = { p = head.p + dir(head, d), x = head.x, y = head.y, z = head.z }
		end
	end
	skull(sim.oldHead, 0)
	skull(sim.oldJaw, info.jaw)
	local seat, turned = span(t, 4.05, 4.6), span(t, 3.3, 4.5)
	local gone = share(t, T.over)
	for i, antler in sim.antlers do
		local limb = sim.limbs[i]
		local from = head.p + dir(head, antler.root - at) * S
		local to = limb.at - limb.way * 0.25
		local turn = lean(head, unit(dir(head, antler.way)), limb.way, turned)
		local size = S * mix(1, clamp(limb.long * 0.9 / (antler.long * S), 0.8, 1.25), turned)
		local thin = 1 - 0.85 * ease(clamp(gone * 1.4, 0, 1))
		local base = mix(from, to, seat)
		local along = unit(dir(turn, antler.way))
		for _, name in antler.names do
			local d = dir(turn, rest[name] - antler.root) * size
			local far = along * dot(d, along)
			bones[name] = { p = base + far + (d - far) * thin, x = turn.x, y = turn.y, z = turn.z }
		end
	end
end

-- The petals let go of the flower and come down round the roots.
local function posePetals(sim: any, bones: any, t: number, info: any)
	local T = sim.config.change
	local function fall(kind: string, i: number, at: vector, tip: vector?)
		local name = kind .. i
		local skirt = tip ~= nil
		local late = T.drop[1]
			+ (if skirt then 0 else 0.15)
			+ random(i + (if skirt then 0 else 50)) * (if skirt then 0.45 else 0.8)
		local f = clamp((t - late) / (if skirt then 1.25 else 1.7), 0, 1)
		if t < (if skirt then T.drop[1] else late) then
			bones[name] = { p = AWAY, x = STILL.x, y = STILL.y, z = STILL.z }
			return
		end
		at += UP * (sim.lift[name] or 0)
		local n = if skirt then i else floor(random(i + 20) * #info.petals) + 1
		local petal = info.petals[(n - 1) % #info.petals + 1]
		local from = petal.at
		if not skirt then
			from += v3(random(i) - 0.5, random(i + 2) * 1.6 - 0.8, random(i + 4))
		end
		local a0, a1 = atan2(from.x, from.z), atan2(at.x, at.z)
		local g = 1 - (1 - f) * (1 - f)
		local angle = a0 + toward(a0, a1) * g
		local r = mix(len(v3(from.x, 0, from.z)), len(v3(at.x, 0, at.z)), g)
			+ 2.2 * sin(pi * g) * (1 - 0.4 * g)
		local y = mix(from.y, at.y, f * f * (1.6 - 0.6 * f))
			+ 0.8 * sin(pi * min(1, f * 1.6)) * (1 - f)
		local swing = sin(f * pi) * sin(f * 9 + i * 2)
		local p = v3(sin(angle) * r, y, cos(angle) * r)
			+ v3(cos(angle), 0, -sin(angle)) * (swing * (if skirt then 0.3 else 0.9))
		-- From lying in the flower to lying on the ground.
		local left = 1 - ease(clamp(f * 1.15 - 0.1, 0, 1))
		local frame = STILL
		if tip then
			local flat = unit(v3(tip.x - at.x, 0, tip.z - at.z))
			frame = lean(STILL, flat, petal.way, left)
		else
			frame = spin(frame, ACROSS, random(i) * 6 * left)
			frame = spin(frame, UP, random(i + 3) * 6 * left)
		end
		frame = spin(frame, v3(cos(i), 0, sin(i)), swing * (if skirt then 0.35 else 1.6))
		bones[name] = { p = p, x = frame.x, y = frame.y, z = frame.z }
	end
	for i, petal in sim.model.skirt do
		fall("Skirt", i, vec(petal.at), vec(petal.tip))
	end
	for i, at in sim.model.litter do
		fall("Litter", i, vec(at), nil)
	end
end

--[[
	The change `t` seconds in. Returns:
	  tree, was    the bones of the tree and of the Snaposaurus (nil once gone)
	  size         how big the Snaposaurus is, in the tree's units
	  yaw          the whole scene is turned by this: the feet stay where they
	               are, and the rest turns half round over them
	  show, showWas  how solid each mesh is, 0 to 1. An outline ("Line") goes
	               with its mesh unless it is named itself.
	  heart, eyes  what shines: at, much (0 to 1 and over), size
	  lit          how far the light has come up the cracks, 0 to 1
	  face         where its face is
]]
function DeciduodocusMotion.change(sim: any, t: number): any
	local T, model = sim.config.change, sim.model
	local tree = {}
	local was: any, S: number, info: any = poseOld(sim, t)
	local twist = over(t, T.twist)
	layTrunk(sim, tree, twist, mix(0.12, 1, over(t, T.roots)))
	poseArms(sim, t, S, info, was, tree)
	poseSkull(sim, tree, t, S, info)

	-- The ribs open: the lowest first, and each from its root.
	for _, rib in sim.ribs do
		local open = clamp((t - T.ribs[1] - rib.row * 0.16) / (T.ribs[2] - T.ribs[1] - 0.48), 0, 1)
		if open >= 1 then
			for _, names in rib.names do
				layRest(sim, tree, names)
			end
		else
			local from = span(t, 3.15 + rib.row * 0.1, 3.75 + rib.row * 0.1)
			local pts = bend(rib.shut, rib.points, rib.points[1], function(q)
				return ease(clamp(open * 1.55 - 0.55 * q, 0, 1))
			end)
			layRib(tree, rib, pts, max(from * mix(0.42, 1, ease(open)), 1e-3))
		end
	end
	-- The crown grows up, then the leaves open with a little spring.
	for i, limb in sim.limbs do
		local g = span(t, T.crown[1] + i % 3 * 0.12, T.crown[2] - 0.24 + i % 3 * 0.12)
		cage(tree, sim.rest, limb.names, limb.at, limb.at, max(g, 1e-3), STILL)
	end
	local function sprout(late: number): number
		local g = clamp((share(t, T.leaves) - late * 0.62) / 0.38, 0, 1)
		return max(g * (1 + 1.1 * (1 - g) * g) * (2 - g), 1e-3)
	end
	for i, clump in sim.clumps do
		cage(tree, sim.rest, clump.names, clump.at, clump.at, sprout(random(i)), STILL)
	end
	cage(tree, sim.rest, sim.hair.names, sim.hair.at, sim.hair.at, sprout(0.2), STILL)
	posePetals(sim, tree, t, info)

	local show, showWas = {}, {}
	-- Bark comes up in bands.
	local front = if t < T.front[1] then -99 else sim.track(t, T.frontKeys)
	local low = 0
	for b, high in model.bands do
		show[`Wood{b}`] = clamp((front - low - 0.3) / 1.5, 0, 1)
		low = high
	end
	-- A band is open at the top until the next has come, and its outline
	-- would show black there.
	local bands = #model.bands
	for b = 1, bands do
		show[`Wood{b}Line`] = if show[`Wood{min(b + 2, bands)}`] >= 1 then 1 else 0
	end
	local covered = front > 15
	local swapped = t >= T.swap
	show.OldSkull = if swapped and t < 4.65 then 1 else 0
	show.Antlers = if swapped and t < T.over[2] then 1 else 0
	local ribs = if t > 3.2 then 1 else 0
	local growing = if t > T.leaves[1] then 1 else 0
	local ribVines = span(t, T.ribs[2] - 0.2, T.ribs[2] + 0.8)
	for _, side in SIDES do
		show[`Ribs{side}`] = ribs
		show[`Ribs{side}Line`] = if t > 3.9 then 1 else 0
		show[`RibVines{side}`] = ribVines
		show[`Leaves{side}`] = growing
		show[`Forks{side}`] = growing
	end
	show.Hair = growing
	show.Crown = if t > T.crown[1] then 1 else 0
	show.Vines = if t >= T.arms[2] then 1 else 0
	show.Petals = if t >= T.drop[1] then 1 else 0
	show.Litter = show.Petals
	show.Egg = if front > 9.5 then 1 else 0
	show.Eyes = if covered then 1 else 0
	showWas.Skull = if swapped then 0 else 1
	showWas.Body = if covered then 0 else 1
	showWas.Glow = showWas.Body
	showWas.Petals = 1 - show.Petals
	showWas.Plant = if t < T.arms[2] then 1 else 0
	showWas.Hands = 1 - over(t, T.lose)

	-- The heart lights bright, and the light runs up the cracks to the eyes.
	local beat = over(t, T.heart)
	local flash = beat * (1 - 0.45 * span(t, T.heart[2] + 0.2, T.heart[2] + 1.2))
	local awake = span(t, T.lit[2] - 0.15, T.lit[2] + 0.1)
	local blaze = awake * (1 - 0.5 * span(t, T.lit[2] + 0.2, T.lit[2] + 1))
	local dim = max(0.42, 1 - span(t, 5.4, 6.6), awake)
	local eyes = {}
	for i = 1, 2 do
		eyes[i] = if covered then sim.glow[i + 1] else info.eyes[i]
	end
	local face = v3(0, 11.8, -1.6)
	if t < 4.3 then
		face = (info.eyes[1] + info.eyes[2]) / 2
	end
	return {
		tree = tree,
		was = if t < T.lose[2] + 0.1 then was else nil,
		size = S,
		yaw = -pi * (1 - twist),
		show = show,
		showWas = showWas,
		heart = {
			at = info.heart,
			much = mix(0.8, 0.5, span(t, 2, 4)) + flash,
			size = mix(0.4, 0.8 + 0.55 * flash, span(t, 0.8, 3)),
			flash = flash,
		},
		eyes = { at = eyes, much = dim + blaze, size = (if covered then 1 else 0.8) + 1.4 * blaze },
		lit = share(t, T.lit),
		face = face,
	}
end

-- Where the camera is and what it looks at, before the scene's own turn.
function DeciduodocusMotion.camera(sim: any, t: number, face: vector): (vector, vector)
	local C, track = sim.config.camera, sim.track
	local base = v3(0, track(t, C.up), track(t, C.back))
	-- Its face jumps by a hair when the tree's own takes over.
	local settled = mix(face, vec(C.face), span(t, 3.8, 4.3))
	local aim = mix(base, settled, track(t, C.toFace))
	local a, e = math.rad(track(t, C.azimuth)), math.rad(track(t, C.elevation))
	local d = track(t, C.distance)
	local out = v3(cos(e) * sin(a), sin(e), -cos(e) * cos(a)) * d
	local eye = aim + out
	return v3(eye.x, max(0.6, eye.y), eye.z), aim
end

-- ---- The end ----

--[[
	The end, `t` seconds in. Returns `tree` (its bones), `show` (how solid each
	mesh is), `white` (how white each is), `heart`, `eyes`, `red` and `pale`
	(the heart's colour), `lit` (how far the white light has come), `dark` (the
	cloud, 0 to 1), `gone` (how high the wood has turned to glitter, or nil)
	and `thin` (the trunk's width).
]]
function DeciduodocusMotion.vanish(sim: any, t: number): any
	local E, model = sim.config.vanish, sim.model
	local rest = sim.rest
	local bones = {}
	local f = share(t, E.spin)
	local whirl = 15 * f * f * f + 2 * f * f
	local thinning = ease(f)
	local TALL = 19
	local gone = if t < E.gone[1] - 0.2
		then nil
		else mix(-2, 23.5, (t - E.gone[1]) / (E.gone[2] - E.gone[1]))
	local function thinAt(y: number): number
		local up = clamp(y / TALL, 0, 1.2)
		local k = span(thinning * 1.5 - up * 0.5, -0.1, 0.9) * thinning
		local thin = mix(1, 0.085 + 0.05 * max(1 - up, 0), k)
		-- What the glitter has reached is drawn out to nothing.
		if gone then
			thin *= clamp((y * 1.1 - gone) / 2.5 + 1, 0, 1)
		end
		return max(thin, 1e-4)
	end
	local function angleAt(y: number): number
		return -whirl * clamp(y / TALL, 0, 1.2)
	end
	local stretch = 1 + E.lift * thinning
	local turn = spin(STILL, UP, angleAt(7))
	local function whirled(p: vector): vector
		local thin = thinAt(p.y)
		local q = turnAbout(p, UP, angleAt(p.y))
		return v3(q.x * thin, p.y * stretch, q.z * thin)
	end
	for _, row in sim.trunk do
		for _, name in row.names do
			bones[name] = { p = whirled(rest[name]), x = turn.x, y = turn.y, z = turn.z }
		end
	end
	local function whole(names: { string }, at: vector)
		local size = thinAt(at.y)
		size = if size > 0.05 then mix(size, 1, 0.12) else size
		cage(bones, rest, names, at, whirled(at), size, spin(STILL, UP, angleAt(at.y)))
	end
	for _, foot in sim.feet do
		whole(foot.names, foot.at)
	end
	for _, group in { sim.clumps, sim.limbs } do
		for _, item in group do
			whole(item.names, item.at)
		end
	end
	whole(sim.hair.names, sim.hair.at)
	for _, rib in sim.ribs do
		for i, names in rib.names do
			local p = rib.points[i]
			local a, size = angleAt(p.y), thinAt(p.y)
			size = if size > 0.05 then mix(size, 1, 0.12) else size
			local at = whirled(p)
			local own = spin(STILL, UP, angleAt(rib.points[1].y))
			for k, name in names do
				bones[name] = {
					p = at + turnAbout(rib.offsets[i][k], UP, a) * size,
					x = own.x,
					y = own.y,
					z = own.z,
				}
			end
		end
	end
	for _, vine in sim.vines do
		for _, name in vine.names do
			local p = rest[name]
			local own = spin(STILL, UP, angleAt(p.y))
			bones[name] = { p = whirled(p), x = own.x, y = own.y, z = own.z }
		end
	end
	-- The petals and leaves on the ground blow up and away.
	local function blow(name: string, i: number)
		local home = rest[name] + UP * (sim.lift[name] or 0)
		local late = t - E.fly[1] - random(i + 90) * 1.8
		if late <= 0 then
			bones[name] = { p = home, x = STILL.x, y = STILL.y, z = STILL.z }
			return
		end
		local r = mix(len(v3(home.x, 0, home.z)), 1.6 + 2.2 * random(i * 3), span(late, 0, 2.6))
		local a = atan2(home.z, home.x) + (0.5 * late + 0.55 * late * late)
		local frame =
			spin(STILL, unit(v3(sin(i * 9), 0.6, cos(i * 5))), late * (1.6 + 2.2 * random(i + 7)))
		local p = v3(cos(a) * r, home.y + 1.1 * late + 1.75 * late * late, sin(a) * r)
		bones[name] = { p = p, x = frame.x, y = frame.y, z = frame.z }
	end
	for i in model.skirt do
		blow(`Skirt{i}`, i)
	end
	for i in model.litter do
		blow(`Litter{i}`, i + 40)
	end

	local show, white = {}, {}
	local leaves = 1 - span(t, E.fly[1] + 0.3, E.fly[2] - 0.4)
	local petals = 1 - span(t, E.fly[1] + 2.2, E.fly[2] + 0.3)
	local vines = 1 - over(t, E.vinesGone)
	local wood = over(t, E.wood)
	local solid = if t < E.gone[2] then 1 else 0
	for b, high in model.bands do
		show[`Wood{b}`], white[`Wood{b}`] = solid, wood
		if gone and gone > high * 1.1 + 2.5 then
			show[`Wood{b}`] = 0
		end
	end
	-- Thinner than a hair is nothing: a line of it would still show.
	local branches = if gone and gone > 17 then 0 else solid
	show.Crown, white.Crown = branches, wood
	for k = 1, 4 do
		show[`Crack{k}`] = if gone and gone > 5 then 0 else 1
	end
	for _, side in SIDES do
		show[`Ribs{side}`], white[`Ribs{side}`] = branches, wood
		show[`Forks{side}`], white[`Forks{side}`] = leaves, wood
		show[`Leaves{side}`], white[`Leaves{side}`] = leaves, over(t, E.leaves)
		show[`RibVines{side}`], white[`RibVines{side}`] = vines, over(t, E.vines)
	end
	show.Hair, white.Hair = leaves, over(t, E.leaves)
	show.Vines, white.Vines = vines, over(t, E.vines)
	show.Petals, white.Petals = petals, over(t, E.petals)
	show.Litter, white.Litter = petals, over(t, E.petals)
	local left = 1 - over(t, E.heartGone)
	show.Egg = if left > 0.02 then 1 else 0
	local seen = 1 - over(t, E.eyesGone)
	show.Eyes = seen
	show.OldSkull, show.Antlers = 0, 0
	local red, pale = over(t, E.red), over(t, E.white)
	local pulse = 1 + 0.10 * sin(t * 9) * red * (1 - pale)
	return {
		tree = bones,
		show = show,
		white = white,
		heart = {
			at = whirled(sim.egg),
			much = (0.6 + 0.5 * red + 0.5 * pale) * pulse * left,
			size = (1 + 0.35 * red + 0.5 * pale) * pulse,
			flash = red,
		},
		eyes = {
			at = { whirled(sim.glow[2]), whirled(sim.glow[3]) },
			much = (0.9 + 0.5 * pale) * seen,
			size = 1 + 0.4 * pale,
		},
		red = red,
		pale = pale,
		lit = if t < E.lit[1] then nil else share(t, E.lit),
		dark = over(t, E.dusk) * (1 - over(t, E.dawn)),
		gone = if gone and t < E.gone[2] + 0.2 then gone / 1.1 else nil,
		thin = thinAt(8),
	}
end

-- ---- Round the tree ----

-- The leaves shaking, `t` seconds after its player shook fruit out of it:
-- the bones of the clumps, or nil once they are still again.
function DeciduodocusMotion.shake(sim: any, t: number): any
	local S = sim.config.shake
	if t < 0 or t > S.seconds then
		return nil
	end
	local much = S.lean * (1 - t / S.seconds) ^ 2
	local bones = {}
	for i, clump in sim.clumps do
		local a = random(i) * 6.28
		local turn = spin(STILL, v3(cos(a), 0, sin(a)), much * sin(t * S.speed + i))
		cage(bones, sim.rest, clump.names, clump.at, clump.at, 1, turn)
	end
	return bones
end

-- A breeze in the leaves, `t` seconds into standing: the bones of a few
-- clumps, or nil between gusts. `seed` gives each tree its own times.
function DeciduodocusMotion.breeze(sim: any, t: number, seed: number): any
	local B = sim.config.breeze
	local gust = floor(t / B.every)
	local id = seed + gust * 13
	local into = t - gust * B.every - random(id) * B.late
	if t < 0 or into < 0 or into > B.seconds then
		return nil
	end
	local bones = {}
	local first = floor(random(id + 1) * #sim.clumps)
	local long = B.seconds - B.stagger
	for n = 1, min(B.clumps, #sim.clumps) do
		local i = (first + n - 1) % #sim.clumps + 1
		local clump = sim.clumps[i]
		local u = clamp((into - B.stagger * random(id + 1 + n)) / long, 0, 1)
		local much = B.lean * sin(u * pi) ^ 2
		local a = random(i) * 6.28
		local turn = spin(STILL, v3(cos(a), 0, sin(a)), much * sin(u * long * B.speed + i))
		cage(bones, sim.rest, clump.names, clump.at, clump.at, 1, turn)
	end
	return bones
end

-- White leaf `i` blowing away at the end: where it is, how it is turned (a
-- vector of angles) and its size (0 to 1); nil before and after its flight.
-- They set off from the tree's leaves and wind up round it.
function DeciduodocusMotion.leaf(sim: any, i: number, t: number): (vector?, vector?, number?)
	local E, L = sim.config.vanish, sim.config.look
	local first, last = E.fly[1], E.fly[2]
	local late = t - first - random(i * 7) * (last - first) * 0.7
	local u = late / L.leafSeconds
	if u <= 0 or u >= 1 then
		return nil, nil, nil
	end
	local clump = sim.clumps[i % #sim.clumps + 1]
	local from = clump.at
		+ v3(random(i * 3) - 0.5, random(i * 5) - 0.5, random(i * 11) - 0.5) * L.leafSpread
	local rise = (L.leafRise * (0.7 + 0.6 * random(i * 13))) * late * (0.4 + 0.6 * u)
	local p = turnAbout(from, UP, 0.35 * late + 0.22 * late * late)
	local wide = 1 + 0.5 * u
	local size = min(late * 3, 1) * (1 - u * u * u)
	local turn = v3(late * (1.5 + random(i)), late * (1 + random(i + 50)), i + late)
	return v3(p.x * wide, p.y + rise, p.z * wide), turn, size
end

-- Puff `k` of ring `ring` of the dark cloud, in studs from the tree's foot:
-- where, and how big across. It comes in from further out as it darkens.
function DeciduodocusMotion.puff(
	cloud: any,
	ring: any,
	k: number,
	t: number,
	dark: number
): (vector, number)
	local id = ring.up * 3 + k
	local a = (k + 0.5 * random(id)) / ring.count * 2 * pi
		+ math.rad(cloud.degreesPerSecond) * t * (0.8 + 0.4 * random(id + 40))
	local far = ring.far * (1.35 - 0.35 * dark)
	local up = ring.up + ring.size * 0.12 * sin(t * 0.7 + id)
	local size = ring.size * (0.8 + 0.4 * random(id + 80)) * (0.5 + 0.5 * dark)
	return v3(cos(a) * far, up, sin(a) * far), size
end

--[[
	How much of a puff at `at` (studs from the tree's foot) is seen from `eye`:
	1 beyond or beside the tree, 0 if it is between them or the eye is in it, so
	that the cloud never hides the tree.
]]
function DeciduodocusMotion.puffSeen(at: vector, size: number, eye: vector): number
	local flatEye, flat = v3(eye.x, 0, eye.z), v3(at.x, 0, at.z)
	local away = len(flatEye)
	local near = clamp((len(at - eye) - size * 0.5) / (size * 0.4), 0, 1)
	if away < 1 or len(flat) < 1 then
		return near
	end
	local toEye = flatEye / away
	local ahead = dot(flat, toEye)
	if ahead <= 0 or ahead > away + size then
		return near
	end
	local aside = len(flat - toEye * ahead)
	return min(near, clamp((aside - size * 0.6) / (size * 0.4), 0, 1))
end

-- The corners of lightning bolt `n`, in studs from the tree's foot, from the
-- cloud down to the ground.
function DeciduodocusMotion.bolt(cloud: any, n: number): { vector }
	local a = random(n * 17) * 2 * pi
	local far = cloud.boltFar * (0.55 + 0.45 * random(n * 29))
	local points = {}
	for i = 0, cloud.boltPieces do
		local f = i / cloud.boltPieces
		local jag = if i == 0 or i == cloud.boltPieces then 0 else cloud.boltJag
		local dx = (random(n * 31 + i) - 0.5) * 2 * jag
		local dz = (random(n * 37 + i * 3) - 0.5) * 2 * jag
		points[i + 1] = v3(cos(a) * far + dx, cloud.boltTop * (1 - f), sin(a) * far + dz)
	end
	return points
end

-- The field of view (degrees) that shows as much from `got` studs away as
-- `fov` does from `wanted`.
function DeciduodocusMotion.fovFrom(fov: number, wanted: number, got: number): number
	local half = math.tan(math.rad(fov) / 2) * wanted / max(got, 1)
	return clamp(math.deg(2 * math.atan(half)), 1, 100)
end

-- Whether a round thing hides the tree or fills the picture's edge: it is
-- `side` to the right of the middle of the view and `ahead` of the camera,
-- `radius` across its middle, and nearer than `far`. `wide` is how much the
-- picture widens to each side per stud.
function DeciduodocusMotion.inTheWay(
	side: number,
	ahead: number,
	radius: number,
	far: number,
	wide: number
): boolean
	if ahead < -radius or ahead > far then
		return false
	end
	return math.abs(side) - radius < max(ahead, 0) * wide
end

return table.freeze(DeciduodocusMotion)
