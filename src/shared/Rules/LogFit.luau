--!native
--!optimize 2
--[[
	Keeps a plant's look out of a hollow log's wood (build 35). Inside a log
	its head stays under the roof and off the walls, its neck bends to match,
	and petals, leaf arms and tail flatten against the wood. In a jump the whole
	look stays lower. Outside, the same parts are pushed out of the log's sides.

	Works on the bones a look's motion made (SeedlingMotion frames), just
	before they are laid. Places here are in the log's own space, in studs:
	x along the log from its middle, y up from its floor, z across.
]]

local LogFit = {}

export type Log = {
	-- Half its length, half its inside width, how high its straight walls go
	-- (the round roof starts there), and how thick the wood is.
	length: number,
	half: number,
	wall: number,
	thickness: number,
	-- How much the limits widen for each stud past its open ends.
	flare: number,
}

local v3 = vector.create
local abs, max, sqrt = math.abs, math.max, math.sqrt

-- What each bone belongs to, by its name without its numbers.
local HEAD = {
	Head = true,
	Jaw = true,
	EyeR = true,
	EyeL = true,
	LidR = true,
	LidL = true,
	UnderR = true,
	UnderL = true,
	Tongue = true,
	FlapTop = true,
	FlapLow = true,
	Mouth = true,
	Stalk = true,
}
local PETALS = { Petal = true, Bud = true }
local LOOSE = { LeafR = true, LeafL = true, ArmR = true, ArmL = true, Tail = true, Chest = true }
-- Moves as one with the hand it is on.
local HANDS = { HandR = "HandR", TrapR = "HandR", HandL = "HandL", TrapL = "HandL" }

local kinds: { [string]: string } = {}
local function kindOf(name: string): string
	local kind = kinds[name]
	if kind == nil then
		kind = string.match(name, "^%a+") or name
		kinds[name] = kind
	end
	return kind
end

-- `log` (from Map.Forest.logs) as sizes.
function LogFit.sizes(forest: any, log: any): Log
	return {
		length = log.length / 2,
		half = forest.logInnerWidth / 2,
		wall = forest.logWallHeight,
		thickness = forest.logThickness,
		flare = forest.logFit.flare,
	}
end

-- Moves the point `q` out of the wood, with `gap` studs round it: into the
-- hollow if `inside`, otherwise out past the bark.
function LogFit.clear(log: Log, q: vector, gap: number, inside: boolean): vector
	local past = max(0, abs(q.x) - log.length) * log.flare
	local up = max(0, q.y - log.wall)
	local off = sqrt(up * up + q.z * q.z)
	if inside then
		local most = max(log.half - gap, 0) + past
		if off <= most then
			return q
		end
		local share = most / off
		return v3(q.x, if up > 0 then log.wall + up * share else q.y, q.z * share)
	end
	local least = log.half + log.thickness + gap - past
	if off >= least or least <= 0 then
		return q
	elseif off < 1e-3 then
		return v3(q.x, q.y, least)
	end
	local share = least / off
	return v3(q.x, if up > 0 then log.wall + up * share else q.y, q.z * share)
end

--[[
	Moves the bones in `poses` (places in the plant's own units). `feet` is
	where the plant stands; `x`, `y` and `z` are its own directions, each one
	unit long in studs. `headGap` and `leafGap` are the studs kept round the head and the loose
	parts, `necks` how many neck bones it has.
]]
function LogFit.fit(
	log: Log,
	poses: { [string]: any },
	feet: vector,
	x: vector,
	y: vector,
	z: vector,
	headGap: number,
	leafGap: number,
	necks: number
)
	local head = poses.Head
	if head == nil then
		return
	end
	local inside = abs(feet.z) < log.half and feet.y < log.wall + log.half
	local units = vector.magnitude(x)
	local square = units * units
	local function place(p: vector): vector
		return feet + x * p.x + y * p.y + z * p.z
	end
	-- A move in studs, in the plant's own space.
	local function own(move: vector): vector
		return v3(vector.dot(move, x), vector.dot(move, y), vector.dot(move, z)) / square
	end

	-- In a jump, the look comes down first, as far as its feet can.
	local at = place(head.p)
	local over = at.y - LogFit.clear(log, at, headGap, inside).y
	if inside and over > 0 and feet.y > 0 then
		local down = own(v3(0, -math.min(over, feet.y), 0))
		for _, pose in poses do
			pose.p += down
		end
		at = place(head.p)
	end

	local shift = own(LogFit.clear(log, at, headGap, inside) - at)
	local hands: { [string]: vector } = {}
	for _, name in { "HandR", "HandL" } do
		if poses[name] then
			local hand = place(poses[name].p)
			hands[name] = own(LogFit.clear(log, hand, leafGap * 2, inside) - hand)
		end
	end
	for name, pose in poses do
		local kind = kindOf(name)
		if HEAD[kind] then
			pose.p += shift
		elseif kind == "Neck" then
			local share = (tonumber(string.sub(name, 5)) or 0) / necks
			pose.p += shift * (share * share)
		elseif PETALS[kind] or LOOSE[kind] then
			if PETALS[kind] then
				pose.p += shift
			end
			local now = place(pose.p)
			pose.p += own(LogFit.clear(log, now, leafGap, inside) - now)
		elseif HANDS[kind] then
			pose.p += hands[HANDS[kind]] or v3(0, 0, 0)
		end
	end
end

return table.freeze(LogFit)
