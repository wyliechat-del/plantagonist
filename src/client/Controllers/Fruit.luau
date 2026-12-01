--[[
	Bounces the forest trees' fruit (tagged FruitModels.bounceTag) the way
	the creature previews showed it: a hop, a squish on landing, and the
	leaf flapping. Only once a fruit has landed (its `Landed` attribute);
	while it falls the server moves it. Each part's resting place comes from
	its `RestOffset` and `RestSize` attributes.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FruitModels = require(ReplicatedStorage.Shared.Config.FruitModels)
local Motion = require(ReplicatedStorage.Shared.Rules.Motion)

local Fruit = {}

local function step(now: number)
	local bounce = FruitModels.bounce
	for _, root in CollectionService:GetTagged(FruitModels.bounceTag) do
		if not root:IsA("BasePart") or not root:GetAttribute("Landed") then
			continue
		end
		local info = FruitModels.byPowerUp[root:GetAttribute("FruitPowerUp") :: any]
		if info == nil then
			continue
		end
		-- Each fruit's own place in the bounce (set by the server).
		local offset = root:GetAttribute("BounceOffset")
		local t = now + (if type(offset) == "number" then offset else 0)
		local hop, squash =
			Motion.bounce(t, bounce.seconds, bounce.height, bounce.squash, bounce.squashShare)
		local base = root.CFrame * CFrame.new(0, -FruitModels.height / 2, 0)
		local leafTurn = CFrame.identity
		local leaf = info.leaf
		if leaf then
			local hinge = Vector3.new(leaf.hinge[1], leaf.hinge[2], leaf.hinge[3])
			local axis = Vector3.new(leaf.axis[1], leaf.axis[2], leaf.axis[3])
			local angle = math.rad(Motion.flap(t, bounce.seconds, leaf.from, leaf.to))
			leafTurn = CFrame.new(hinge) * CFrame.fromAxisAngle(axis, angle) * CFrame.new(-hinge)
		end
		for _, part in root:GetDescendants() do
			local offset = part:GetAttribute("RestOffset")
			local size = part:GetAttribute("RestSize")
			if
				not part:IsA("BasePart")
				or typeof(offset) ~= "CFrame"
				or typeof(size) ~= "Vector3"
			then
				continue
			end
			if part:GetAttribute("Leaf") then
				offset = leafTurn * offset
			end
			-- Squished from the base, then lifted by the hop.
			local position = offset.Position
			local moved = Vector3.new(position.X, position.Y * squash + hop, position.Z)
			part.CFrame = base * (CFrame.new(moved) * offset.Rotation)
			part.Size = Vector3.new(size.X, size.Y * squash, size.Z)
		end
	end
end

function Fruit.start()
	RunService.RenderStepped:Connect(function()
		step(workspace:GetServerTimeNow())
	end)
end

return Fruit
