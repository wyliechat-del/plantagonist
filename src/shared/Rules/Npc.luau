--[[
	NPC plant decisions. Takes `Config/Npc.luau` as `npc`.

	`self` is { level, x, z, hasAttack }. `plants` and `creatures` are lists of
	{ key, level?, x, z } that the NPC can see (already filtered by sight).
	Returns an action: { kind = "flee", key }, { kind = "hunt", key },
	{ kind = "eat", key } or { kind = "wander" }.
]]

local NpcRules = {}

export type Seen = { key: any, level: number?, x: number, z: number }
export type Action = { kind: string, key: any? }

local function nearest(
	selfX: number,
	selfZ: number,
	list: { Seen },
	filter: (Seen) -> boolean
): Seen?
	local best, bestDistance = nil, math.huge
	for _, item in list do
		if filter(item) then
			local dx, dz = item.x - selfX, item.z - selfZ
			local distance = dx * dx + dz * dz
			if distance < bestDistance then
				best, bestDistance = item, distance
			end
		end
	end
	return best
end

function NpcRules.decide(
	npc: any,
	self: { level: number, x: number, z: number },
	plants: { Seen },
	creatures: { Seen }
): Action
	local threat = nearest(self.x, self.z, plants, function(plant)
		return (plant.level or 1) >= self.level + npc.fleeLevelGap
	end)
	if threat then
		return { kind = "flee", key = threat.key }
	end
	local prey = nearest(self.x, self.z, plants, function(plant)
		return (plant.level or 1) <= self.level - npc.huntLevelGap
	end)
	if prey then
		return { kind = "hunt", key = prey.key }
	end
	local food = nearest(self.x, self.z, creatures, function()
		return true
	end)
	if food then
		return { kind = "eat", key = food.key }
	end
	return { kind = "wander" }
end

export type Stuck = {
	-- Where it last got to, and when.
	x: number,
	z: number,
	since: number,
	-- How far it has turned (degrees), which way it walks to get free (a unit
	-- direction), and until when.
	turned: number,
	dirX: number,
	dirZ: number,
	detourUntil: number,
}

function NpcRules.newStuck(x: number, z: number, now: number): Stuck
	return { x = x, z = z, since = now, turned = 0, dirX = 0, dirZ = 0, detourUntil = -math.huge }
end

--[[
	Gets a stuck bot moving again. Call at each decision, with where it is and
	where it wants to go. `trying` is false while it has a reason to stand
	still. Returns the direction to walk while it is getting free, or nil to go
	where it wants to.
]]
function NpcRules.unstick(
	npc: any,
	state: Stuck,
	now: number,
	x: number,
	z: number,
	goalX: number,
	goalZ: number,
	trying: boolean
): (number?, number?)
	local moved = math.sqrt((x - state.x) ^ 2 + (z - state.z) ^ 2)
	if not trying or moved > npc.stuckStuds then
		state.x, state.z, state.since = x, z, now
	end
	if not trying then
		state.detourUntil = -math.huge
	elseif now - state.since >= npc.stuckSeconds then
		if now - state.detourUntil > npc.stuckMemory then
			state.turned = 0
		end
		state.turned = (state.turned + npc.stuckTurnDegrees) % 360
		local angle = math.atan2(goalZ - z, goalX - x) + math.rad(state.turned)
		state.dirX, state.dirZ = math.cos(angle), math.sin(angle)
		state.detourUntil = now + npc.detourSeconds
		state.x, state.z, state.since = x, z, now
	end
	if now < state.detourUntil then
		return state.dirX, state.dirZ
	end
	return nil, nil
end

return table.freeze(NpcRules)
