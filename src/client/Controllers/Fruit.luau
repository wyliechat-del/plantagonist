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
local PowerUps = require(ReplicatedStorage.Shared.Config.PowerUps)
local Motion = require(ReplicatedStorage.Shared.Rules.Motion)

local Fruit = {}

-- A power up's fruit settings: its own, else its family's (as on the
-- server, FruitModel.infoFor).
local function infoFor(powerUp: any): any
	local own = FruitModels.byPowerUp[powerUp]
	if own then
		return own
	end
	local creature = PowerUps.creatures[powerUp]
	local key = creature and FruitModels.byFamily[creature.family]
	if key == nil then
		return nil
	end
	return FruitModels.byPowerUp[key] or (FruitModels :: any)[key]
end

local function step(now: number)
	local bounce = FruitModels.bounce
	for _, root in CollectionService:GetTagged(FruitModels.bounceTag) do
		if not root:IsA("BasePart") or not root:GetAttribute("Landed") then
			continue
		end
		local info = infoFor(root:GetAttribute("FruitPowerUp"))
		if info == nil then
			continue
		end
		-- Each fruit's own place in the bounce (set by the server).
		local start = root:GetAttribute("BounceOffset")
		local t = now + (if type(start) == "number" then start else 0)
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
		-- The pineapple's crown fans out on each landing.
		local fan = Motion.spread(t, bounce.seconds, bounce.squashShare)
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
			local spreadIndex = part:GetAttribute("Spread")
			local spread = if type(spreadIndex) == "number" and info.spread
				then info.spread[spreadIndex]
				else nil
			if spread and fan > 0 then
				local hinge = Vector3.new(spread.hinge[1], spread.hinge[2], spread.hinge[3])
				local wide = 1 + (spread.wide - 1) * fan
				local short = 1 - (1 - spread.short) * fan
				local turn = CFrame.identity
				if spread.axis and spread.turn ~= 0 then
					local axis = Vector3.new(spread.axis[1], spread.axis[2], spread.axis[3]).Unit
					turn = CFrame.fromAxisAngle(axis, math.rad(spread.turn * fan))
				end
				local from = offset.Position - hinge
				local stretched = Vector3.new(from.X * wide, from.Y * short, from.Z * wide)
				offset = CFrame.new(hinge + turn * stretched) * turn.Rotation * offset.Rotation
				size = size * Vector3.new(wide, short, wide)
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
