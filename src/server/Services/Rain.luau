--[[
	Rain clouds: every 1 to 2 minutes a cloud comes together over one of
	its territory's spots (Environment.Rain.spots) while rings close in on
	it, then it rains and puddles grow under it. Touching the rain gives
	rings per level, once per cloud.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")

local Environment = require(ReplicatedStorage.Shared.Config.Environment)
local RainCloudModel = require(ReplicatedStorage.Shared.Config.RainCloudModel)
local Rings = require(ReplicatedStorage.Shared.Config.Rings)
local Growth = require(ReplicatedStorage.Shared.Rules.Growth)
local MapRules = require(ReplicatedStorage.Shared.Rules.Map)

local Data = require(script.Parent.Data)
local Effects = require(script.Parent.Effects)
local FruitModel = require(script.Parent.FruitModel)
local MapBuilder = require(script.Parent.MapBuilder)
local Plants = require(script.Parent.Plants)
local Util = require(script.Parent.Util)

local Rain = {}

local Rule = Environment.Rain
local folder: Folder
local warnedNoModel = false

-- A copy of Wylie's RainCloud model (ServerStorage), coloured, its preview
-- only parts removed, each part's rest place kept in attributes (see
-- FruitModel.place), or nil with one warning.
local function cloudModel(): Model?
	local source = ServerStorage:FindFirstChild(RainCloudModel.model, true)
	if source == nil or not source:IsA("Model") then
		if not warnedNoModel then
			warnedNoModel = true
			warn(
				`[Rain] ServerStorage has no model named {RainCloudModel.model}; using the plain cloud.`
			)
		end
		return nil
	end
	local model = source:Clone()
	for _, item in model:GetDescendants() do
		if item:IsA("LuaSourceContainer") or table.find(RainCloudModel.previewOnly, item.Name) then
			item:Destroy()
		end
	end
	local origin: CFrame
	local body = model:FindFirstChild(RainCloudModel.body, true)
	if body and body:IsA("BasePart") then
		local centre = RainCloudModel.bodyCentre
		-- World up and down, not the body part's own angle: Studio's import
		-- tilts each part's frame to fit its mesh.
		origin = CFrame.new(body.Position) * CFrame.new(-centre[1], -centre[2], -centre[3])
	else
		warn(
			`[Rain] {RainCloudModel.model} has no part named {RainCloudModel.body}; placing it by its box.`
		)
		origin = CFrame.new((model:GetBoundingBox()).Position)
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			local colour = RainCloudModel.colours[part.Name]
			if colour then
				part.Color = Util.colour(colour)
			end
			part.Material = Enum.Material.SmoothPlastic
			part:SetAttribute("RestOffset", origin:ToObjectSpace(part.CFrame))
			part:SetAttribute("RestSize", part.Size)
			-- Hidden until the client starts the puffs flying in.
			part.Transparency = 1
		end
	end
	return model
end

-- Starts a cloud model's event (RainCloudModel.moves) now, lasting
-- `seconds`; the client plays it.
local function startEvent(cloud: BasePart, event: string, seconds: number)
	cloud:SetAttribute("CloudEvent", event)
	cloud:SetAttribute("CloudEventStart", workspace:GetServerTimeNow())
	cloud:SetAttribute("CloudEventSeconds", seconds)
end

-- Puddles under the rain at (x, z), big ones at once and small ones popping
-- up as it goes: each grows until the rain stops, then fades and goes.
local function growPuddles(x: number, z: number)
	local puddles = Rule.puddles
	-- The lowest and highest ground under a puddle.
	local function levels(px: number, pz: number, radius: number): (number, number)
		local low = MapBuilder.groundUnderBridgesY(px, pz, false)
		local high = low
		for step = 0, 7 do
			local angle = step * math.pi / 4
			local y = MapBuilder.groundUnderBridgesY(
				px + math.cos(angle) * radius,
				pz + math.sin(angle) * radius,
				false
			)
			low, high = math.min(low, y), math.max(high, y)
		end
		return low, high
	end
	local spots = MapRules.puddleSpots(Rule, x, z, Util.random, function(px, pz, radius)
		local low, high = levels(px, pz, radius)
		return high - low <= puddles.maxSlope
	end)
	local function grow(spot: { number })
		local raining = Rule.rainSeconds - spot[6]
		local _, high = levels(spot[1], spot[2], spot[3])
		local full = Vector3.new(puddles.thickness, spot[3] * 2, spot[3] * 2 * spot[4])
		local puddle = Util.part({
			Name = "Puddle",
			Size = Vector3.new(full.X, full.Y * puddles.startShare, full.Z * puddles.startShare),
			CFrame = CFrame.new(spot[1], high + puddles.lift, spot[2])
				* CFrame.Angles(0, spot[5], 0)
				* CFrame.Angles(0, 0, math.rad(90)),
			Color = Util.colour(puddles.colour),
			Material = Enum.Material.SmoothPlastic,
			Transparency = puddles.transparency,
			Reflectance = puddles.reflectance,
			CastShadow = false,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			Parent = folder,
		})
		-- A cylinder part is always round; the mesh makes it an oval.
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Cylinder
		mesh.Parent = puddle
		TweenService:Create(
			puddle,
			TweenInfo.new(raining, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
			{ Size = full }
		):Play()
		task.delay(raining, function()
			local fade = TweenService:Create(
				puddle,
				TweenInfo.new(puddles.fadeSeconds, Enum.EasingStyle.Linear),
				{ Transparency = 1, Reflectance = 0 }
			)
			fade.Completed:Once(function()
				puddle:Destroy()
			end)
			fade:Play()
		end)
	end
	for _, spot in spots do
		task.delay(spot[6], grow, spot)
	end
end

-- A ring of glowing pieces at `radius` around (x, z).
local function ringFrames(
	x: number,
	z: number,
	y: number,
	radius: number,
	count: number
): { CFrame }
	local frames = {}
	for index = 1, count do
		local angle = (index / count) * math.pi * 2
		local position = Vector3.new(x + math.cos(angle) * radius, y, z + math.sin(angle) * radius)
		table.insert(frames, CFrame.lookAt(position, Vector3.new(x, y, z)))
	end
	return frames
end

-- Rings that sweep in from across the territory to the rain spot.
local function sweepRings(x: number, z: number, ground: number)
	local rings = {}
	for ring = 1, Rule.ringCount do
		local parts = {}
		for _ = 1, Rule.ringSegments do
			table.insert(
				parts,
				Util.part({
					Name = "RainRing",
					Size = Vector3.new(4, 0.6, 1),
					Color = Color3.fromRGB(120, 180, 255),
					Material = Enum.Material.Neon,
					Transparency = 1,
					CanCollide = false,
					CanQuery = false,
					CanTouch = false,
					Parent = folder,
				})
			)
		end
		rings[ring] = parts
	end
	local started = os.clock()
	while os.clock() - started < Rule.warningSeconds do
		local elapsed = os.clock() - started
		local allParts, allFrames = {}, {}
		for ring, parts in rings do
			-- Each ring starts a little after the last and loops.
			local offset = (ring - 1) * Rule.ringSeconds / Rule.ringCount
			local share = ((elapsed + offset) % Rule.ringSeconds) / Rule.ringSeconds
			local radius = Rule.ringStartRadius + (Rule.cloudRadius - Rule.ringStartRadius) * share
			local frames = ringFrames(x, z, ground + 1, radius, #parts)
			for index, part in parts do
				part.Transparency = 0.2 + share * 0.5
				table.insert(allParts, part)
				table.insert(allFrames, frames[index])
			end
		end
		workspace:BulkMoveTo(allParts, allFrames, Enum.BulkMoveMode.FireCFrameChanged)
		task.wait(1 / 15)
	end
	for _, parts in rings do
		for _, part in parts do
			part:Destroy()
		end
	end
end

local function lightning(x: number, z: number, ground: number)
	local top = ground + Rule.cloudHeight
	local bolt = Util.part({
		Name = "Lightning",
		Size = Vector3.new(0.8, Rule.cloudHeight, 0.8),
		Position = Vector3.new(x + (Util.random() - 0.5) * Rule.cloudRadius, (top + ground) / 2, z),
		Color = Color3.fromRGB(255, 255, 200),
		Material = Enum.Material.Neon,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = folder,
	})
	Effects.sound("thunder", Vector3.new(x, ground, z))
	task.delay(0.15, function()
		bolt:Destroy()
	end)
end

local function oneCloud()
	local territories = {}
	for name in Rule.spots do
		table.insert(territories, name)
	end
	table.sort(territories)
	local territory = Util.pick(territories)
	local spot = Util.pick(Rule.spots[territory])
	local x, z = spot[1], spot[2]
	local ground = MapBuilder.groundUnderBridgesY(x, z, false)
	Effects.notifyAll(`Rain is coming to the {territory}! Follow the rings.`, "event")

	-- The cloud is there from the start, high up, so it can be seen from afar.
	-- With Wylie's model, an unseen part marks the cloud's middle (the rain
	-- falls from it) and the model's puffs fly in and join during the
	-- warning (played by each player's client).
	local model = cloudModel()
	local cloud = Util.part({
		Name = "RainCloud",
		Shape = if model then Enum.PartType.Block else Enum.PartType.Ball,
		Size = Vector3.new(Rule.cloudRadius * 2, if model then 1 else 8, Rule.cloudRadius * 2),
		Position = Vector3.new(x, ground + Rule.cloudHeight, z),
		Color = Color3.fromRGB(80, 80, 100),
		Transparency = if model then 1 else 0,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	})
	if model then
		FruitModel.place(model, cloud.CFrame)
		model.Parent = cloud
		-- The puffs join over the whole warning.
		startEvent(cloud, "rainWarning", Rule.warningSeconds)
		CollectionService:AddTag(cloud, RainCloudModel.tag)
	end
	cloud.Parent = folder
	task.delay(math.max(Rule.warningSeconds - Rule.lightningSeconds, 0), function()
		for _ = 1, Rule.lightningFlashes do
			if cloud.Parent == nil then
				return
			end
			lightning(x, z, ground)
			task.wait(Rule.lightningSeconds / Rule.lightningFlashes)
		end
	end)
	sweepRings(x, z, ground)

	local drops = Instance.new("ParticleEmitter")
	drops.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	drops.Color = ColorSequence.new(Color3.fromRGB(150, 190, 255))
	drops.Rate = 200
	drops.Lifetime = NumberRange.new(1.5)
	drops.Speed = NumberRange.new(30)
	drops.EmissionDirection = Enum.NormalId.Bottom
	drops.SpreadAngle = Vector2.new(15, 15)
	drops.Size = NumberSequence.new(0.3)
	drops.Parent = cloud
	Effects.sound("rain", Vector3.new(x, ground, z))
	growPuddles(x, z)

	local paid: { [Plants.Plant]: boolean } = {}
	local ends = os.clock() + Rule.rainSeconds
	local centre = Vector3.new(x, ground, z)
	while os.clock() < ends do
		for _, plant in Plants.all() do
			if
				not paid[plant]
				and Util.flatDistance(plant.root.Position, centre) <= Rule.cloudRadius
			then
				paid[plant] = true
				local rings = Growth.rainRings(Rings, plant.level)
				Plants.addRings(plant, rings, "rain")
				Effects.notify(plant.player, `Rain! +{rings} rings.`, "good")
				Data.count(plant.player, "rainCaught")
			end
		end
		task.wait(0.25)
	end
	if model then
		-- The puffs shrink and fade, then it's gone.
		drops.Enabled = false
		startEvent(cloud, "rainEnd", RainCloudModel.eventSeconds.rainEnd)
		task.wait(RainCloudModel.eventSeconds.rainEnd)
	end
	cloud:Destroy()
end

function Rain.start()
	folder = Util.folder("Weather")
	task.spawn(function()
		while true do
			task.wait(Util.roll(Rule.minIntervalSeconds, Rule.maxIntervalSeconds))
			local ok, err = pcall(oneCloud)
			if not ok then
				warn(`[Rain] {err}`)
			end
		end
	end)
end

return Rain
