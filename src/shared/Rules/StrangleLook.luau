--[[
	How the Strangle family's vines look (Config/PowerUpLooks.strangle): the
	pieces to draw at a moment, like Rules/VenomLook and Rules/SlashLook. Two
	vines, one light and one dark (or orange, with a boost), each a row of long,
	overlapping balls with a few leaves.
]]

local StrangleLook = {}

export type Piece = {
	kind: "ball",
	p: vector,
	size: vector,
	along: vector,
	up: vector?,
	colour: { number },
	see: number,
}

local UP = vector.create(0, 1, 0)

local function smooth(f: number): number
	local k = math.clamp(f, 0, 1)
	return k * k * (3 - 2 * k)
end

local function colourOf(look: any, vine: number, boosted: boolean): { number }
	if vine == 1 then
		return look.colour
	end
	return if boosted then look.boost else look.dark
end

-- One vine through `points`, `thick` across at each (0 for no vine there), with
-- a leaf at every `leafEvery`th. `outOf` gives the way out of it at a point.
local function lay(
	pieces: { Piece },
	look: any,
	points: { vector },
	thick: { number },
	colour: { number },
	leafSize: number,
	outOf: (number) -> vector
)
	for i = 1, #points - 1 do
		local wide = (thick[i] + thick[i + 1]) / 2
		local way = points[i + 1] - points[i]
		local long = vector.magnitude(way)
		if wide <= 0.01 or long <= 1e-4 then
			continue
		end
		local along = way / long
		table.insert(
			pieces,
			{
				kind = "ball",
				p = (points[i] + points[i + 1]) / 2,
				size = vector.create(wide, wide, long + wide),
				along = along,
				colour = colour,
				see = 0,
			} :: Piece
		)
		if i % look.leafEvery == math.floor(look.leafEvery / 2) then
			-- Leaning out of the vine, its flat side up from it.
			local out = outOf(i)
			local lies = vector.normalize(out + along * 0.7)
			local side = vector.normalize(vector.cross(out, along))
			local flat = vector.cross(side, lies)
			local grown = leafSize * math.min(1, wide / look.leafFrom)
			table.insert(
				pieces,
				{
					kind = "ball",
					p = points[i] + lies * (grown * 0.5 + wide * 0.3),
					size = vector.create(grown * 0.5, grown * 0.12, grown),
					along = lies,
					up = flat,
					colour = look.leaf,
					see = 0,
				} :: Piece
			)
		end
	end
end

-- How long they are in flight.
function StrangleLook.length(look: any, scale: number): number
	return look.flight.long * math.max(scale, look.leastScale)
end

--[[
	The vines in flight, wound round each other, once their tips are `travelled`
	studs from `from`, flying `along` (a unit direction). What has gone further
	than `reach` studs is already round the victim.
]]
function StrangleLook.flight(
	look: any,
	scale: number,
	from: vector,
	along: vector,
	travelled: number,
	boosted: boolean,
	reach: number?
): { Piece }
	local F = look.flight
	local k = math.max(scale, look.leastScale)
	local pieces: { Piece } = {}
	local side = vector.cross(along, UP)
	side = if vector.magnitude(side) > 0.01 then vector.normalize(side) else vector.create(1, 0, 0)
	local up = vector.cross(side, along)
	local long = StrangleLook.length(look, scale)
	for vine = 1, 2 do
		local points, thick, outs = {}, {}, {}
		for i = 0, F.parts do
			local f = i / F.parts
			local gone = travelled - f * long
			if gone < 0 or (reach and gone > reach) then
				continue
			end
			-- They turn as they fly; at the tips they come together.
			local angle = (gone / F.twistStuds / k - travelled / F.turnStuds / k + vine / 2)
				* math.pi
				* 2
			local out = side * math.cos(angle) + up * math.sin(angle)
			local apart = F.apart * k * smooth(f * 5) * smooth((1 - f) * 3 + 0.3)
			table.insert(points, from + along * gone + out * apart)
			table.insert(
				thick,
				look.thick * k * math.min(1, 0.25 + f * 6) * math.min(1, 0.15 + (1 - f) * 3)
			)
			table.insert(outs, out)
		end
		lay(pieces, look, points, thick, colourOf(look, vine, boosted), F.leaf * k, function(i)
			return outs[i]
		end)
	end
	return pieces
end

--[[
	The vines round the victim's head, `t` seconds into the `lasts` they hold.
	`head` is its frame (p, x, y, z: -z is ahead), `shape` where its middle is
	from there and half its size (across, up, long), in units of `unit` studs.
	They wind on from the snout to the back, cross over and under each other,
	squeeze, and at the end go the way they came.
]]
function StrangleLook.wrap(
	look: any,
	head: any,
	shape: any,
	unit: number,
	t: number,
	lasts: number,
	boosted: boolean
): { Piece }
	local W = look.wrap
	local pieces: { Piece } = {}
	if t < 0 or t >= lasts then
		return pieces
	end
	local wound = smooth(t / W.windSeconds) * smooth((lasts - t) / W.windSeconds)
	local at, half = shape.at, shape.half
	local middle = head.p + (head.x * at[1] + head.y * at[2] + head.z * at[3]) * unit
	local thick = look.thick * W.thick * unit
	-- It pulls tight, over and over.
	local squeeze = 1 - W.squeeze * (0.5 - 0.5 * math.cos(t / W.squeezeSeconds * math.pi * 2))
	for vine = 1, 2 do
		local points, thicks, outs = {}, {}, {}
		local way = if vine == 1 then 1 else -1
		for i = 0, W.parts do
			local f = i / W.parts
			if f > wound then
				break
			end
			local turn = f * W.turns * math.pi * 2
			local angle = way * turn + vine * math.pi / 2
			-- Along the head, from the snout back, on an oval.
			local u = -W.from + f * (W.from + W.to)
			local wide = math.sqrt(math.max(0, 1 - u * u * u * u))
			-- Where they cross, one goes over and then the other.
			local over = way * math.cos(turn) * thick * W.weave
			local out = head.x * math.cos(angle) + head.y * math.sin(angle)
			local skin = (
				head.x * (math.cos(angle) * half[1]) + head.y * (math.sin(angle) * half[2])
			) * (wide * unit * squeeze)
			table.insert(
				points,
				middle + head.z * (u * half[3] * unit) + skin + out * (thick * W.lift + over)
			)
			-- To a point at both ends.
			table.insert(
				thicks,
				thick * math.min(1, 0.2 + f * 8) * math.min(1, 0.2 + (wound - f) * 8)
			)
			table.insert(outs, out)
		end
		lay(pieces, look, points, thicks, colourOf(look, vine, boosted), W.leaf * unit, function(i)
			return outs[i]
		end)
	end
	return pieces
end

return table.freeze(StrangleLook)
