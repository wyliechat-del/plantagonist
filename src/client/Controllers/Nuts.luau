--[[
	Rocks the spilled nuts' models (tagged NutModel.tag) as in the preview:
	side to side about the base, a little smaller at each end of the swing.
	Each part's resting place from the base comes from its `RestOffset`
	and `RestSize` attributes; each nut has its own place in the rock
	(`RockPhase`).
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local NutModel = require(ReplicatedStorage.Shared.Config.NutModel)
local Motion = require(ReplicatedStorage.Shared.Rules.Motion)

local Nuts = {}

local function step(now: number)
	for _, root in CollectionService:GetTagged(NutModel.tag) do
		if not root:IsA("BasePart") then
			continue
		end
		local phase = root:GetAttribute("RockPhase")
		local t = now + (if type(phase) == "number" then phase else 0)
		local angle, size = Motion.rock(t, NutModel.rockSeconds, NutModel.swing, NutModel.shrink)
		local base = root.CFrame
			* CFrame.new(0, -root.Size.Y / 2, 0)
			* CFrame.Angles(0, 0, math.rad(angle))
		for _, part in root:GetDescendants() do
			local rest = part:GetAttribute("RestOffset")
			local restSize = part:GetAttribute("RestSize")
			if
				not part:IsA("BasePart")
				or typeof(rest) ~= "CFrame"
				or typeof(restSize) ~= "Vector3"
			then
				continue
			end
			part.CFrame = base * (CFrame.new(rest.Position * size) * rest.Rotation)
			part.Size = restSize * size
		end
	end
end

function Nuts.start()
	RunService.RenderStepped:Connect(function()
		step(workspace:GetServerTimeNow())
	end)
end

return Nuts
