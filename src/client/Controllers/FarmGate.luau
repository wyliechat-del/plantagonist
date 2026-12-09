--[[
	The Grassland farm gate (Map.Grassland.gate): when the server's `BumpAt`
	time changes, a player's plant has walked into it. Both leaves swing
	out a few degrees (Motion.jolt) until the chain stops them, with the
	chain rattle, and swing back shut. Each leaf keeps its shut pivot in
	`HingeRest` and which way swings it out in `OpenSign`.
]]

local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Map = require(ReplicatedStorage.Shared.Config.Map)
local Sounds = require(ReplicatedStorage.Shared.Config.Sounds)
local Motion = require(ReplicatedStorage.Shared.Rules.Motion)

local FarmGate = {}

local gate = Map.Grassland.gate
-- The bump each gate last played, and the swing it was last shown at.
local heard: { [Instance]: number } = {}
local shown: { [Instance]: number } = {}

-- One Sound per gate, made and preloaded when the gate is first seen, so a
-- bump plays at once (build 25S: a new Sound each bump loaded the audio
-- first and was heard only after the gate had shut).
local sounds: { [Instance]: Sound } = {}
-- Bumps counted per gate, so an older bump's fade can't stop a newer one.
local plays: { [Instance]: number } = {}

local function chainSound(model: Model): Sound?
	local existing = sounds[model]
	if existing and existing.Parent then
		return existing
	end
	local id = Sounds.ids[gate.chainSound]
	local link = model:FindFirstChild("ChainLink", true)
	if id == nil or id == "" or link == nil then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.Name = "ChainRattle"
	sound.SoundId = id
	sound.RollOffMaxDistance = gate.soundMaxDistance
	sound.Parent = link
	sounds[model] = sound
	task.spawn(function()
		ContentProvider:PreloadAsync({ sound })
	end)
	return sound
end

local function rattle(model: Model)
	local sound = chainSound(model)
	if sound == nil then
		return
	end
	local count = (plays[model] or 0) + 1
	plays[model] = count
	local pitch = Sounds.pitchBy[gate.chainSound] or 1
	sound.PlaybackSpeed = pitch
		* (Sounds.pitchMin + math.random() * (Sounds.pitchMax - Sounds.pitchMin))
	sound.Volume = Sounds.volume * (Sounds.volumeBy[gate.chainSound] or 1)
	sound.TimePosition = gate.chainSoundStart
	sound:Play()
	-- Only `chainSoundSeconds` of it, fading out at the end.
	local fade = gate.chainFadeSeconds
	task.delay(gate.chainSoundSeconds - fade, function()
		if plays[model] ~= count or sound.Parent == nil then
			return
		end
		TweenService:Create(sound, TweenInfo.new(fade), { Volume = 0 }):Play()
		task.delay(fade, function()
			if plays[model] == count then
				sound:Stop()
			end
		end)
	end)
end

local function step(now: number)
	for _, model in CollectionService:GetTagged(gate.tag) do
		if not model:IsA("Model") then
			continue
		end
		-- Made and loaded before the first bump.
		chainSound(model)
		local bumpAt = model:GetAttribute("BumpAt")
		if type(bumpAt) ~= "number" then
			-- Never bumped yet: the first bump is new, so it rattles (build
			-- 26C; the first bump used to count as an old one, silent).
			heard[model] = heard[model] or 0
			continue
		end
		if heard[model] ~= bumpAt then
			-- The first time this gate is seen, don't play an old bump.
			if heard[model] ~= nil then
				rattle(model)
			end
			heard[model] = bumpAt
		end
		local degrees =
			Motion.jolt(now - bumpAt, gate.bumpDegrees, gate.bumpOpenSeconds, gate.bumpCloseSeconds)
		if shown[model] == degrees then
			continue
		end
		shown[model] = degrees
		for _, leaf in model:GetChildren() do
			local rest = leaf:GetAttribute("HingeRest")
			local sign = leaf:GetAttribute("OpenSign")
			if leaf:IsA("Model") and typeof(rest) == "CFrame" and type(sign) == "number" then
				leaf:PivotTo(rest * CFrame.Angles(0, math.rad(degrees * sign), 0))
			end
		end
	end
end

function FarmGate.start()
	RunService.RenderStepped:Connect(function()
		step(workspace:GetServerTimeNow())
	end)
end

return FarmGate
