--[[
	The Grassland farm gate (Map.Grassland.gate): when the server's `BumpAt`
	time changes, a player's plant has walked into it. Both leaves swing
	out a few degrees (Motion.jolt) until the chain stops them, with the
	chain rattle, and swing back shut. Each leaf keeps its shut pivot in
	`HingeRest` and which way swings it out in `OpenSign`.
]]

local CollectionService = game:GetService("CollectionService")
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

local function rattle(model: Model)
	local id = Sounds.ids[gate.chainSound]
	local link = model:FindFirstChild("ChainLink", true)
	if id == nil or id == "" or link == nil then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = Sounds.volume
	sound.RollOffMaxDistance = gate.soundMaxDistance
	local pitch = Sounds.pitchBy[gate.chainSound] or 1
	sound.PlaybackSpeed = pitch
		* (Sounds.pitchMin + math.random() * (Sounds.pitchMax - Sounds.pitchMin))
	sound.Parent = link
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	sound:Play()
	-- Only the first `chainSoundSeconds` of it, fading out at the end.
	local fade = gate.chainFadeSeconds
	task.delay(gate.chainSoundSeconds - fade, function()
		if sound.Parent then
			TweenService:Create(sound, TweenInfo.new(fade), { Volume = 0 }):Play()
			task.delay(fade, function()
				sound:Destroy()
			end)
		end
	end)
end

local function step(now: number)
	for _, model in CollectionService:GetTagged(gate.tag) do
		if not model:IsA("Model") then
			continue
		end
		local bumpAt = model:GetAttribute("BumpAt")
		if type(bumpAt) ~= "number" then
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
