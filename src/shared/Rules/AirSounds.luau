--[[
	Which sounds a plant off the ground makes (build 29): no steps in the air,
	bat flaps while it flies (not while it glides down), and a thud as it
	lands from a flight or a toss, but not from an ordinary jump.
]]

local AirSounds = {}

export type State = {
	offSince: number?,
	-- The flight or toss it is still to land from, and the last one seen.
	expecting: string?,
	seen: { [string]: number },
	flapAt: number,
}
export type Now = {
	-- Seconds, on the clock `flewAt` and `tossedAt` use.
	time: number,
	-- Whether there is ground under its feet, and how fast it rises.
	grounded: boolean,
	rise: number,
	-- When it last took off or was tossed; nil if never, or since it
	-- started again.
	flewAt: number?,
	tossedAt: number?,
}

function AirSounds.new(): State
	return { offSince = nil, expecting = nil, seen = {}, flapAt = -math.huge }
end

--[[
	Call every frame. `config` is Config/Sounds.air. Returns whether steps are
	quiet, whether it flaps, and whether it landed with a thud just now.
]]
function AirSounds.step(config: any, state: State, now: Now): (boolean, boolean, boolean)
	for kind, at in { fly = now.flewAt or 0, toss = now.tossedAt or 0 } do
		if at ~= (state.seen[kind] or 0) then
			state.seen[kind] = at
			-- One from long ago (seen as you join) has landed already.
			if at > 0 and now.time - at < config.landWithin then
				state.expecting = kind
			elseif state.expecting == kind then
				state.expecting = nil
			end
		end
	end
	local landed = false
	if now.grounded then
		local offFor = if state.offSince then now.time - state.offSince else 0
		if state.expecting and offFor >= config.landAfter then
			landed = true
			state.expecting = nil
		end
		state.offSince = nil
	elseif state.offSince == nil then
		state.offSince = now.time
	end
	local quiet = state.offSince ~= nil and now.time - state.offSince >= config.quietAfter
	local flaps = false
	if state.expecting == "fly" and state.offSince then
		if now.rise > -config.glideSink then
			state.flapAt = now.time
		end
		flaps = now.time - state.flapAt < config.flapHold
	end
	return quiet, flaps, landed
end

return table.freeze(AirSounds)
