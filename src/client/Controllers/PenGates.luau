--[[
	The cow pen gates (build 26Q): when a cow walking home pushes through,
	the server sets `OpenAt` on the gate (tagged penFence.gateTag) and,
	once the cow is through, `ShutAt`. The gate swings into the pen about
	its hinge end (Rules/Map.gateSwing) with the soft clunk from Wylie's
	Wood Drop sound, then swings shut with the loud clunk and a small
	bounce. Each gate keeps its shut pivot in `GateRest`, its hinge in
	`GateHinge` and which way swings it in in `GateSign`.
]]

local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Map = require(ReplicatedStorage.Shared.Config.Map)
local Sounds = require(ReplicatedStorage.Shared.Config.Sounds)
local MapRules = require(ReplicatedStorage.Shared.Rules.Map)

local PenGates = {}

local fence = Map.Grassland.penFence

type State = {
	-- The open and shut times last seen (the first look doesn't play old ones).
	openAt: number?,
	shutAt: number?,
	-- Whether the shut clunk for `shutAt` has played.
	clunked: boolean,
	shown: number?,
	sound: Sound?,
	plays: number,
}

local states: { [Model]: State } = {}

-- One Sound per gate, made and preloaded when the gate is first seen, so
-- it plays at once (as the farm gate's chain).
local function soundFor(model: Model, state: State): Sound?
	if state.sound and state.sound.Parent then
		return state.sound
	end
	local id = Sounds.ids[fence.gateSound]
	if id == nil or id == "" then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.Name = "GateClunk"
	sound.SoundId = id
	sound.RollOffMaxDistance = fence.gateSoundMaxDistance
	local anchor = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
	sound.Parent = anchor or model
	state.sound = sound
	task.spawn(function()
		ContentProvider:PreloadAsync({ sound })
	end)
	return sound
end

-- Plays part `piece` ({ from, seconds, fade }) of the gate sound.
local function play(model: Model, state: State, piece: any)
	local sound = soundFor(model, state)
	if sound == nil then
		return
	end
	state.plays += 1
	local count = state.plays
	sound.Volume = Sounds.volume * (Sounds.volumeBy[fence.gateSound] or 1)
	sound.TimePosition = piece.from
	sound:Play()
	task.delay(piece.seconds - piece.fade, function()
		if state.plays ~= count or sound.Parent == nil then
			return
		end
		TweenService:Create(sound, TweenInfo.new(piece.fade), { Volume = 0 }):Play()
		task.delay(piece.fade, function()
			if state.plays == count then
				sound:Stop()
			end
		end)
	end)
end

local function step(now: number)
	for _, model in CollectionService:GetTagged(fence.gateTag) do
		if not model:IsA("Model") then
			continue
		end
		local rest = model:GetAttribute("GateRest")
		local hinge = model:GetAttribute("GateHinge")
		local sign = model:GetAttribute("GateSign")
		if typeof(rest) ~= "CFrame" or typeof(hinge) ~= "Vector3" or type(sign) ~= "number" then
			continue
		end
		local state = states[model]
		local openAt = model:GetAttribute("OpenAt")
		local shutAt = model:GetAttribute("ShutAt")
		if state == nil then
			state = { openAt = openAt, shutAt = shutAt, clunked = true, plays = 0 }
			states[model] = state
			soundFor(model, state)
		end
		if openAt ~= state.openAt then
			state.openAt = openAt
			play(model, state, fence.gateOpenSound)
		end
		if shutAt ~= state.shutAt then
			state.shutAt = shutAt
			state.clunked = false
		end
		local degrees = MapRules.gateSwing(now, openAt, shutAt, fence)
		-- The loud clunk as it reaches shut.
		if
			not state.clunked
			and type(shutAt) == "number"
			and now >= shutAt + fence.gateShutSeconds
		then
			state.clunked = true
			if now < shutAt + fence.gateShutSeconds + fence.gateShutSound.seconds then
				play(model, state, fence.gateShutSound)
			end
		end
		if state.shown == degrees then
			continue
		end
		state.shown = degrees
		local turn = CFrame.new(hinge)
			* CFrame.Angles(0, math.rad(degrees * sign), 0)
			* CFrame.new(-hinge)
		model:PivotTo(turn * rest)
	end
end

function PenGates.start()
	CollectionService:GetInstanceRemovedSignal(fence.gateTag):Connect(function(model)
		states[model :: Model] = nil
	end)
	RunService.RenderStepped:Connect(function()
		step(workspace:GetServerTimeNow())
	end)
end

return PenGates
