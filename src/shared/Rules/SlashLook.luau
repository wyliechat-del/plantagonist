--[[
	How the Slash family's blades look (Config/PowerUpLooks.slash): the pieces to
	draw at a moment, like Rules/VenomLook, which draws this family's cloud and
	splash too (given its colours). A blade is a crescent of flat, overlapping
	balls: `size` is how wide, thick and long each is, `along` the way its length
	lies and `up` the way out of the blade's flat side.
]]

local SlashLook = {}

export type Piece = {
	kind: "ball",
	p: vector,
	size: vector,
	along: vector,
	up: vector,
	colour: { number },
	see: number,
}

local UP = vector.create(0, 1, 0)

local function smooth(f: number): number
	local k = math.clamp(f, 0, 1)
	return k * k * (3 - 2 * k)
end

--[[
	The blades once they are `travelled` studs from `from`, flying `along` (a unit
	direction), one behind the other, each spinning in its own plane like a
	shuriken. They grow as they leave. Each is gone once it has flown `reach`
	studs; with `isHome` it flies back, and shrinks into the arm there.
]]
function SlashLook.blades(
	look: any,
	scale: number,
	from: vector,
	along: vector,
	travelled: number,
	reach: number?,
	isHome: boolean?
): { Piece }
	local B = look.blades
	local k = math.max(scale, look.leastScale)
	local pieces: { Piece } = {}
	local side = vector.cross(along, UP)
	side = if vector.magnitude(side) > 0.01 then vector.normalize(side) else vector.create(1, 0, 0)
	local up = vector.cross(side, along)
	for blade = 1, B.count do
		local place = blade - (B.count + 1) / 2
		local gone = travelled - (blade - 1) * B.apart * k
		local grown = smooth(gone / (B.growStuds * k))
		if reach and gone >= reach then
			continue
		elseif reach and isHome then
			grown *= smooth((reach - gone) / (B.growStuds * k))
		end
		if grown <= 0 then
			continue
		end
		-- They fan out: each beside the last, and leaning more.
		local lean = math.rad(B.lean + place * B.fan)
		local tall = up * math.cos(lean) + side * math.sin(lean)
		local flat = vector.cross(tall, along)
		-- The first on the outside, so they clear a big plant's own head.
		local apart = B.spread * k * grown * smooth(gone / (B.spreadStuds * k))
		local middle = from + along * gone - side * (place * apart)
		local radius = B.radius * k * grown
		-- Top edge forward, about the middle of the crescent; each a bit further
		-- round than the last.
		local spun = -(gone / (B.turnStuds * k) - blade / B.count) * math.pi * 2
		local round = along * math.cos(spun) + tall * math.sin(spun)
		local over = tall * math.cos(spun) - along * math.sin(spun)
		local step = math.rad(B.arc) / (B.parts - 1)
		for part = 1, B.parts do
			local share = (part - 1) / (B.parts - 1) * 2 - 1
			local angle = share * math.rad(B.arc) / 2
			local out = round * math.cos(angle) + over * math.sin(angle)
			local lies = over * math.cos(angle) - round * math.sin(angle)
			-- Wide in the middle, to a point at both ends.
			local wide = B.width * k * grown * math.max(0.06, (1 - share * share) ^ 0.8)
			-- The outer edge is one circle, so the width goes inward.
			local long = step * radius * 2.4
			table.insert(
				pieces,
				{
					kind = "ball",
					p = middle + out * (radius - wide / 2) - round * (radius * B.hub),
					size = vector.create(wide, B.thick * k * grown, long),
					along = lies,
					up = flat,
					colour = if blade == 2 then look.colour else look.dark,
					see = 0,
				} :: Piece
			)
			-- A bright cutting edge.
			table.insert(
				pieces,
				{
					kind = "ball",
					p = middle + out * (radius - wide * B.edge / 2) - round * (radius * B.hub),
					size = vector.create(wide * B.edge, B.thick * k * grown * 1.25, long),
					along = lies,
					up = flat,
					colour = look.shine,
					see = 0,
				} :: Piece
			)
		end
	end
	return pieces
end

-- How far the last blade is behind the first.
function SlashLook.tail(look: any, scale: number): number
	return (look.blades.count - 1) * look.blades.apart * math.max(scale, look.leastScale)
end

--[[
	The throwing arm of a level's plant, `t` seconds into a throw: how far it is
	from where it would be (see `throw.arms`), and how many degrees further its
	mouth opens. Nil once it is over. It winds up behind, then whips forward; the
	blades leave at `throw.release`.
]]
function SlashLook.throw(look: any, level: number, t: number): (vector?, number)
	local T = look.throw
	if t < 0 or t >= T.stop then
		return nil, 0
	end
	local arm = T.arms[level]
	local back = vector.create(arm.back[1], arm.back[2], arm.back[3])
	local front = vector.create(arm.front[1], arm.front[2], arm.front[3])
	if t < T.wound then
		local wound = smooth(t / T.wound)
		return back * wound, T.gape * wound
	elseif t < T.through then
		return back + (front - back) * smooth((t - T.wound) / (T.through - T.wound)), T.gape
	end
	local left = 1 - smooth((t - T.through) / (T.stop - T.through))
	return front * left, T.gape * left
end

return table.freeze(SlashLook)
