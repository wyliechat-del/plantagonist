--[[
	Growing up a level: where the camera goes and how the leaves fly.
	`config` is Config/Evolution. Angles in and out are radians.
]]

local Evolution = {}

export type View = { yaw: number, pitch: number, distance: number, height: number }

local function smooth(f: number): number
	f = math.clamp(f, 0, 1)
	return f * f * (3 - 2 * f)
end

-- The settings for growing up to `level`: the usual ones, with that level's
-- own (config.byLevel) in their place.
function Evolution.forLevel(config: any, level: number): any
	local own = config.byLevel[level]
	if own == nil then
		return config
	end
	local all = table.clone(config)
	for name, value in own do
		if type(value) == "table" and type(config[name]) == "table" then
			local both = table.clone(config[name])
			for key, item in value do
				both[key] = item
			end
			value = both
		end
		all[name] = value
	end
	return all
end

-- A plant's scale `t` seconds into growing up from scale `from` to `to`.
-- `config` is from forLevel.
function Evolution.scaleAt(config: any, from: number, to: number, t: number): number
	if config.growSeconds <= 0 then
		return if t < config.swapAt then from else to
	end
	return from + (to - from) * smooth((t - config.swapAt) / config.growSeconds)
end

--[[
	The camera `t` seconds in: which way round the plant it is (`yaw`, 0 is
	towards -Z), how far up (`pitch`), how far away, and how far over the
	plant's middle it looks. `from` is the same for where it was before.
	`facing` is the plant's own yaw and `tall` its height in studs, with its
	middle `middle` over the ground.
]]
function Evolution.camera(
	config: any,
	from: View,
	facing: number,
	tall: number,
	middle: number,
	t: number
): View
	local C = config.camera
	local share = if t < C.leave
		then smooth(t / C.there)
		else 1 - smooth((t - C.leave) / (C.back - C.leave))
	-- To the side of the plant's front it is nearer to, the short way round.
	local function round(to: number): number
		return (to - from.yaw + math.pi) % (2 * math.pi) - math.pi
	end
	local turn = math.rad(C.turn)
	local left, right = round(facing + turn), round(facing - turn)
	local way = if math.abs(left) < math.abs(right) then left else right
	local function mix(a: number, b: number): number
		return a + (b - a) * share
	end
	return {
		yaw = from.yaw + way * share,
		pitch = mix(from.pitch, math.rad(C.lift)),
		distance = mix(from.distance, math.max(C.distance * tall, C.least)),
		height = mix(from.height, C.look * tall - middle),
	}
end

-- A number from 0 to 1 that is always the same for leaf `i` and `salt`.
local function random(i: number, salt: number): number
	local x = math.sin(i * 12.9898 + salt * 78.233) * 43758.5453
	return x - math.floor(x)
end

--[[
	Leaf `i`, `t` seconds in: its place from the plant's feet in plant
	heights, how it is turned (three angles) and its size (0 to 1). Nil when
	it isn't flying.
]]
function Evolution.leaf(config: any, i: number, t: number): (vector?, vector?, number?)
	local L = config.leaves
	local start = L.first + (L.last - L.first) * (i - 1) / L.count
	local f = (t - start) / L.seconds
	if f <= 0 or f >= 1 then
		return nil, nil, nil
	end
	local angle = 2 * math.pi * (random(i, 1) + L.turns * f * (0.7 + 0.6 * random(i, 2)))
	-- Out from the plant as it rises, and a little in again at the top.
	local away = L.near
		+ (L.far - L.near) * math.sin(math.pi * (0.15 + 0.7 * f)) * (0.5 + 0.5 * random(i, 3))
	local from = L.low + 0.45 * random(i, 4)
	local up = from + (L.high - from) * (1 - (1 - f) ^ 1.6) * (0.55 + 0.45 * random(i, 5))
	local spin = 2 * math.pi * L.tumble * (t - start)
	return vector.create(math.sin(angle) * away, up, -math.cos(angle) * away),
		vector.create(spin + 6 * random(i, 6), -angle, spin * 0.7 + 6 * random(i, 7)),
		math.min(1, f / 0.15, (1 - f) / 0.25)
end

--[[
	Leaf `i` of the burst when a plant drops a level, `t` seconds in. Returns
	the same as Evolution.leaf. Ahead of the plant is less than 0 on z.
]]
function Evolution.burstLeaf(config: any, i: number, t: number): (vector?, vector?, number?)
	local B = config.burst
	local f = t / B.seconds
	if f < 0 or f >= 1 then
		return nil, nil, nil
	end
	local angle = 2 * math.pi * (i / B.count + 0.1 * random(i, 1))
	-- Fast at first, then slowing.
	local gone = 1 - (1 - f) ^ 2.5
	local away = B.start + (B.near + (B.far - B.near) * random(i, 2) - B.start) * gone
	local from = B.middle + 0.5 * (random(i, 3) - 0.5)
	local up = math.max(0, from + B.rise * random(i, 4) * gone - B.fall * f * f)
	local spin = 2 * math.pi * config.leaves.tumble * t
	local size = B.size * math.min(1, (1 - f) / 0.3)
	-- A long plant's burst is spread from its tail to its head.
	local ahead = 0
	if B.along then
		ahead = B.along[1] + (B.along[2] - B.along[1]) * random(i, 7)
	end
	local at = vector.create(math.sin(angle) * away, up, -math.cos(angle) * away - ahead)
	local turn = vector.create(spin + 6 * random(i, 5), -angle, spin * 0.7 + 6 * random(i, 6))
	return at, turn, size
end

return Evolution
