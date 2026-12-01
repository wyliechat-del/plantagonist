--[[
	Fruit models with faces (Config/FruitModels): copies of the models
	Wylie imported into ServerStorage, coloured and laid out from a base
	point. Not a service (nothing to start); Pickups and MapBuilder use it.

	Each part keeps where it sits from the model's base (`RestOffset`) and
	its size (`RestSize`) as attributes, so the client can bounce it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local FruitModels = require(ReplicatedStorage.Shared.Config.FruitModels)

local Util = require(script.Parent.Util)

local FruitModel = {}

local warned: { [string]: boolean } = {}

-- A new copy of the fruit model for `powerUp`, or nil (with one warning)
-- if ServerStorage doesn't have it.
function FruitModel.make(powerUp: string): Model?
	local info = FruitModels.byPowerUp[powerUp]
	if info == nil then
		return nil
	end
	local source = ServerStorage:FindFirstChild(info.model)
	local body = source and source:FindFirstChild(info.body, true)
	if source == nil or body == nil or not body:IsA("BasePart") then
		if not warned[info.model] then
			warned[info.model] = true
			warn(
				`[FruitModel] ServerStorage has no model named {info.model} (with a part {info.body}); using plain fruit.`
			)
		end
		return nil
	end
	local model = source:Clone()
	for _, item in model:GetDescendants() do
		if item:IsA("LuaSourceContainer") then
			item:Destroy()
		end
	end
	local copyBody = model:FindFirstChild(info.body, true) :: BasePart
	-- The model's own base point: the body's middle less its place in the
	-- model.
	local centre = info.bodyCentre
	local origin = copyBody.CFrame * CFrame.new(-centre[1], -centre[2], -centre[3])
	local leafParts = {}
	if info.leaf then
		for _, name in info.leaf.parts do
			leafParts[name] = true
		end
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = part.Name ~= "Outline"
			local colour = info.colours[part.Name]
			if colour then
				part.Color = Util.colour(colour)
			end
			part.Material = Enum.Material.SmoothPlastic
			part:SetAttribute("RestOffset", origin:ToObjectSpace(part.CFrame))
			part:SetAttribute("RestSize", part.Size)
			if leafParts[part.Name] then
				part:SetAttribute("Leaf", true)
			end
		end
	end
	return model
end

-- Puts a fruit model's parts at rest with its base at `base` (facing the
-- way `base` looks).
function FruitModel.place(model: Instance, base: CFrame)
	for _, part in model:GetDescendants() do
		local offset = part:GetAttribute("RestOffset")
		if part:IsA("BasePart") and typeof(offset) == "CFrame" then
			part.CFrame = base * offset
		end
	end
end

return FruitModel
