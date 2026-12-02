--[[
	The locked forest gate (Map.Forest.gate): when the server's `BangAt`
	time changes, something has hit it from outside. Plays the bang at the
	gate and jolts both leaves open a few degrees (Motion.jolt) until the
	chain stops them and they swing back shut. Each leaf keeps its shut
	pivot in `HingeRest` and which way opens it in `OpenSign`.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Map = require(ReplicatedStorage.Shared.Config.Map)
local Sounds = require(ReplicatedStorage.Shared.Config.Sounds)
local Motion = require(ReplicatedStorage.Shared.Rules.Motion)

local ForestGate = {}

local gate = Map.Forest.gate
-- The bang each gate last played, and the opening it was last shown at.
local heard: { [Instance]: number } = {}
local shown: { [Instance]: number } = {}

local function bang(model: Model)
	local id = Sounds.ids[gate.bangSound]
	local lock = model:FindFirstChild("Padlock", true)
	if id == nil or lock == nil then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = Sounds.volume
	sound.RollOffMaxDistance = gate.soundMaxDistance
	sound.PlaybackSpeed = Sounds.pitchMin + math.random() * (Sounds.pitchMax - Sounds.pitchMin)
	sound.Parent = lock
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	sound:Play()
end

local function step(now: number)
	for _, model in CollectionService:GetTagged(gate.tag) do
		if not model:IsA("Model") then
			continue
		end
		local bangAt = model:GetAttribute("BangAt")
		if type(bangAt) ~= "number" then
			continue
		end
		if heard[model] ~= bangAt then
			-- The first time this gate is seen, don't play an old bang.
			if heard[model] ~= nil then
				bang(model)
			end
			heard[model] = bangAt
		end
		local degrees =
			Motion.jolt(now - bangAt, gate.joltDegrees, gate.joltOpenSeconds, gate.joltCloseSeconds)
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

function ForestGate.start()
	RunService.RenderStepped:Connect(function()
		step(workspace:GetServerTimeNow())
	end)
end

return ForestGate
