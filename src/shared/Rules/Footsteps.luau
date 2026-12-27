--[[
	When a walking plant's feet come down, from the plant's own pose (build 47,
	Wylie: steps heard in time with the legs at every level), and where the
	steps are in a recording of walking. Numbers are Config/Footsteps.
]]
local Footsteps = {}

-- What each foot did last: how high it was, and whether it is off the ground.
export type Foot = { height: number, up: boolean }
-- How loud a recording was at a time in it.
export type Sample = { at: number, loud: number }

-- How high each foot of a pose is: its lowest bone, in the model's units over
-- the ground. `legs` lists each leg's bones near the ground.
function Footsteps.heights(legs: { { string } }, poses: any): { number }
	local heights = {}
	for i, names in legs do
		local low = math.huge
		for _, name in names do
			local pose = poses[name]
			if pose then
				low = math.min(low, pose.p.y)
			end
		end
		heights[i] = low
	end
	return heights
end

-- Call every frame with the heights now. `feet` starts empty and is kept
-- between calls. Returns how many feet come down, `lead` seconds ahead of it
-- by their speed, as a sound takes a moment to start.
function Footsteps.landed(config: any, feet: { Foot }, heights: { number }, dt: number): number
	local landed = 0
	for i, height in heights do
		local foot = feet[i]
		if foot == nil then
			feet[i] = { height = height, up = false }
			continue
		end
		local speed = (height - foot.height) / math.max(dt, 1e-4)
		foot.height = height
		if foot.up then
			if speed < 0 and height + speed * config.lead <= config.down then
				foot.up = false
				landed += 1
			end
		elseif speed > 0 and height >= config.up then
			foot.up = true
		end
	end
	return landed
end

-- Where each step starts in a recording, in seconds: where it gets loud
-- (`loudShare` of its loudest) after it was quiet (`quietShare`), at least
-- `apart` seconds after the last one. Empty if it has no clear steps.
function Footsteps.find(config: any, samples: { Sample }): { number }
	local most = 0
	for _, sample in samples do
		most = math.max(most, sample.loud)
	end
	local starts = {}
	if most <= 0 then
		return starts
	end
	-- The start of a recording counts as quiet.
	local quietAt: number? = 0
	local last = -math.huge
	for _, sample in samples do
		if sample.loud <= most * config.quietShare then
			quietAt = sample.at
		elseif quietAt and sample.loud >= most * config.loudShare then
			if sample.at - last >= config.apart then
				last = sample.at
				table.insert(starts, math.max(0, math.max(quietAt, sample.at - config.before)))
			end
			quietAt = nil
		end
	end
	return starts
end

-- How long step `i` of a recording plays: `most` seconds, or until the next.
function Footsteps.length(starts: { number }, i: number, most: number): number
	local after = starts[i + 1]
	return if after then math.min(most, after - starts[i]) else most
end

return table.freeze(Footsteps)
