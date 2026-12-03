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
local PowerUps = require(ReplicatedStorage.Shared.Config.PowerUps)

local Util = require(script.Parent.Util)

local FruitModel = {}

local warned: { [string]: boolean } = {}

-- The fruit model settings for power up `powerUp`: its own fruit (the
-- forest trees' range power ups), else its family's (build 23).
function FruitModel.infoFor(powerUp: string): any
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

local function warnOnce(key: string, message: string)
	if not warned[key] then
		warned[key] = true
		warn(`[FruitModel] {message}`)
	end
end

-- A new copy of the fruit model for `powerUp`, or nil (with one warning)
-- if ServerStorage doesn't have it. The model may be anywhere inside
-- ServerStorage (in a folder too). If its body part has another name, the
-- model's box places it instead (base at the bottom of the box).
function FruitModel.make(powerUp: string): Model?
	local info = FruitModel.infoFor(powerUp)
	if info == nil then
		return nil
	end
	local source = ServerStorage:FindFirstChild(info.model, true)
	if source == nil then
		warnOnce(
			info.model,
			`ServerStorage has nothing named {info.model}; that fruit stays a plain ball. Import models/creatures/{info.model}.glb and put it in ServerStorage with that name.`
		)
		return nil
	end
	local model: Model
	if source:IsA("Model") then
		model = source:Clone()
	elseif source:IsA("BasePart") then
		-- Imported as one mesh: wrap it (no separate leaf to flap).
		model = Instance.new("Model")
		local part = source:Clone()
		part.Parent = model
		warnOnce(info.model .. "Part", `{info.model} is a single part, so its leaf can't flap.`)
	else
		warnOnce(
			info.model .. "Class",
			`{info.model} in ServerStorage is a {source.ClassName}, not a model.`
		)
		return nil
	end
	model.Name = info.model
	for _, item in model:GetDescendants() do
		if item:IsA("LuaSourceContainer") then
			item:Destroy()
		end
	end
	local origin: CFrame
	local copyBody = model:FindFirstChild(info.body, true)
	if copyBody and copyBody:IsA("BasePart") then
		-- The model's own base point: the body's middle less its place in
		-- the model.
		local centre = info.bodyCentre
		origin = if info.worldAxes
			-- World axes (Studio's import tilts part frames), turned back
			-- the way the import faced it.
			then CFrame.new(copyBody.Position)
				* CFrame.Angles(0, math.rad(info.importTurn or 0), 0)
				* CFrame.new(-centre[1], -centre[2], -centre[3])
			else copyBody.CFrame * CFrame.new(-centre[1], -centre[2], -centre[3])
	else
		local names = {}
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") then
				table.insert(names, part.Name)
			end
		end
		warnOnce(
			info.model .. "Body",
			`{info.model} has no part named {info.body} (it has: {table.concat(names, ", ")}); placing it by its box.`
		)
		local box, size = model:GetBoundingBox()
		origin = CFrame.new(box.Position - Vector3.new(0, size.Y / 2, 0))
	end
	local leafParts = {}
	if info.leaf then
		for _, name in info.leaf.parts do
			leafParts[name] = true
		end
	end
	local spreadOf = {}
	for index, spread in info.spread or {} do
		for _, name in spread.parts do
			spreadOf[name] = index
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
			if spreadOf[part.Name] then
				part:SetAttribute("Spread", spreadOf[part.Name])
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
