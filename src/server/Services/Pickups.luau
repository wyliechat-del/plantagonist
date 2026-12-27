--[[
	Nuts, fruit and cow poo on the ground. A plant eats one by touching it
	with its feet down at the same level, not flying or jumping over it.

	- Nut: rings (spilled from bites).
	- Fruit: a power up (popped from a lost slot, or dropped by a rooted tree)
	  plus a ring. Coloured by its power up's family.
	- Cow poo: sets the Fertiliser flag, so the next creature gives 2 to 6
	  rings.
- Tree fruit: each forest big tree keeps a couple of range fruit on its
  decks. They pop out of the leaves, stay until eaten, and the next one
  falls a moment after.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Combat = require(ReplicatedStorage.Shared.Config.Combat)
local CowPooModel = require(ReplicatedStorage.Shared.Config.CowPooModel)
local Creatures = require(ReplicatedStorage.Shared.Config.Creatures)
local FruitModels = require(ReplicatedStorage.Shared.Config.FruitModels)
local Map = require(ReplicatedStorage.Shared.Config.Map)
local Npc = require(ReplicatedStorage.Shared.Config.Npc)
local NutModel = require(ReplicatedStorage.Shared.Config.NutModel)
local PickupsConfig = require(ReplicatedStorage.Shared.Config.Pickups)
local PlantsConfig = require(ReplicatedStorage.Shared.Config.Plants)
local PowerUps = require(ReplicatedStorage.Shared.Rules.PowerUps)
local PowerUpsConfig = require(ReplicatedStorage.Shared.Config.PowerUps)
local Rings = require(ReplicatedStorage.Shared.Config.Rings)
local MapRules = require(ReplicatedStorage.Shared.Rules.Map)
local Rooting = require(ReplicatedStorage.Shared.Rules.Rooting)

local Data = require(script.Parent.Data)
local Effects = require(script.Parent.Effects)
local FruitModel = require(script.Parent.FruitModel)
local MapBuilder = require(script.Parent.MapBuilder)
local Plants = require(script.Parent.Plants)
local Util = require(script.Parent.Util)

local Pickups = {}

type Pickup = {
	part: BasePart,
	kind: string,
	powerUp: string?,
	readyAt: number,
	expires: number,
	-- Height of the ground it was put on: a plant's feet must be near it.
	lies: number,
	-- Up on a deck: only plants at about its height can touch it.
	raised: boolean?,
	-- Called once it is gone (eaten, or expired).
	onGone: (() -> ())?,
}

local folder: Folder
local pickups: { Pickup } = {}

-- The ground at (x, z) under `height`, so something dropped in a tunnel lands
-- on its floor and not on the hill over it.
local function groundUnder(x: number, height: number, z: number): number
	local from = Vector3.new(x, height, z)
	local hit = workspace:Raycast(from, Vector3.new(0, -400, 0), MapBuilder.raycastParams())
	return if hit then hit.Position.Y else MapBuilder.groundY(x, z)
end

local function landingSpot(origin: Vector3): Vector3
	local floor = groundUnder(origin.X, origin.Y, origin.Z)
	local x, z = MapRules.dropSpot(
		Map,
		origin.X,
		origin.Z,
		PickupsConfig.scatterRadius,
		PickupsConfig.scatterTries,
		Util.random,
		function(sx, sz)
			if groundUnder(sx, origin.Y, sz) - floor > PickupsConfig.scatterRise then
				return false
			end
			-- No wall, log or cliff between it and the plant.
			local way = Vector3.new(sx - origin.X, 0, sz - origin.Z)
			return way.Magnitude < 0.01
				or workspace:Raycast(origin, way, MapBuilder.shotParams()) == nil
		end,
		PickupsConfig.scatterFrom
	)
	return Vector3.new(x, groundUnder(x, origin.Y, z), z)
end

local function add(
	kind: string,
	part: BasePart,
	ground: Vector3,
	lifetime: number,
	powerUp: string?,
	readyIn: number?,
	raised: boolean?,
	onGone: (() -> ())?
)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part:SetAttribute("Pickup", kind)
	part.Parent = folder
	local now = Plants.now()
	table.insert(pickups, {
		part = part,
		kind = kind,
		powerUp = powerUp,
		readyAt = now + (readyIn or PickupsConfig.readyDelay),
		expires = now + lifetime,
		lies = ground.Y,
		raised = raised,
		onGone = onGone,
	})
end

local nutWarned = false

-- Dresses a nut's root part (the invisible ball a plant touches) with a
-- copy of the Nut model from ServerStorage, scaled to NutModel.height and
-- standing on the ball's bottom. Each model part keeps its place from the
-- base (`RestOffset`) and size (`RestSize`); the client rocks it. Leaves
-- the plain ball (with one warning) without the model.
local function dressNut(root: BasePart)
	local source = ServerStorage:FindFirstChild(NutModel.model, true)
	if source == nil or not source:IsA("Model") then
		if not nutWarned then
			nutWarned = true
			warn(
				`[Pickups] ServerStorage has no model named {NutModel.model}; nuts stay plain balls. Import models/creatures/{NutModel.model}.glb.`
			)
		end
		return
	end
	local model = source:Clone()
	model.Name = "NutModel"
	local scale = NutModel.height / NutModel.modelHeight
	model:ScaleTo(model:GetScale() * scale)
	local body = model:FindFirstChild(NutModel.body, true)
	local centre = if body and body:IsA("BasePart")
		then body.Position
		else (model:GetBoundingBox()).Position
	-- The model's base under the body's middle, on world axes (Studio's
	-- import tilts part frames), turned back to face the front.
	local base = CFrame.new(centre - Vector3.new(0, NutModel.bodyCentre[2] * scale, 0))
		* CFrame.Angles(0, math.rad(NutModel.importTurn), 0)
	local rootBase = root.CFrame * CFrame.new(0, -root.Size.Y / 2, 0)
	for _, item in model:GetDescendants() do
		if item:IsA("LuaSourceContainer") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			local colour = NutModel.colours[item.Name]
			if colour then
				item.Color = Util.colour(colour)
			end
			local rest = base:ToObjectSpace(item.CFrame)
			item:SetAttribute("RestOffset", rest)
			item:SetAttribute("RestSize", item.Size)
			item.CFrame = rootBase * rest
		end
	end
	root:SetAttribute("RockPhase", Util.random() * NutModel.rockSeconds)
	root.Transparency = 1
	model.Parent = root
	CollectionService:AddTag(root, NutModel.tag)
end

function Pickups.dropNuts(origin: Vector3, count: number)
	if count > 0 then
		Effects.sound("plantDrop", origin)
	end
	for _ = 1, count do
		local spot = landingSpot(origin)
		local nut = Util.part({
			Name = "Nut",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(1, 1, 1),
			CFrame = CFrame.new(spot + Vector3.new(0, 0.5, 0))
				* CFrame.Angles(0, Util.random() * 2 * math.pi, 0),
			Color = Color3.fromRGB(150, 100, 50),
			Material = Enum.Material.Wood,
		})
		dressNut(nut)
		add("nut", nut, spot, PickupsConfig.nutLifetime)
	end
end

local function fruitPart(powerUp: string, position: Vector3): BasePart?
	local creature = PowerUpsConfig.creatures[powerUp]
	if creature == nil then
		return nil
	end
	local size = PickupsConfig.fruitSize
	local fruit = Util.part({
		Name = `Fruit_{powerUp}`,
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * size,
		Position = position + Vector3.new(0, size / 2, 0),
		Color = Util.colour(PowerUpsConfig.families[creature.family].colour),
		Material = Enum.Material.SmoothPlastic,
	})
	Util.label(fruit, creature.name, size / 2 + 1)
	return fruit
end

-- A forest tree's fruit with a face (FruitModel), or a plain fruit if
-- ServerStorage doesn't have the model. Its base sits at `base`, facing
-- the way `base` looks. Returns the part plants touch (the model hangs off
-- it) and the height from its middle down to its base.
local function treeFruitPart(powerUp: string, base: CFrame): (BasePart?, number)
	local model = FruitModel.make(powerUp)
	if model == nil then
		local fruit = fruitPart(powerUp, base.Position)
		return fruit, if fruit then fruit.Size.Y / 2 else 0
	end
	local creature = PowerUpsConfig.creatures[powerUp]
	local height = FruitModels.height
	local root = Util.part({
		Name = `Fruit_{powerUp}`,
		Size = Vector3.new(PickupsConfig.fruitSize, height, PickupsConfig.fruitSize),
		CFrame = base * CFrame.new(0, height / 2, 0),
		Transparency = 1,
	})
	root:SetAttribute("FruitPowerUp", powerUp)
	FruitModel.place(model, base)
	model.Parent = root
	Util.label(root, creature.name, height / 2 + 1)
	return root, height / 2
end

-- A fruit on the ground bounces, if it has its model (a plain ball doesn't).
local function bounce(fruit: BasePart)
	if fruit:FindFirstChildOfClass("Model") then
		fruit:SetAttribute("Landed", true)
		fruit:SetAttribute("BounceOffset", Util.random() * FruitModels.bounce.seconds)
		CollectionService:AddTag(fruit, FruitModels.bounceTag)
	end
end

-- A dropped power up: its family's bouncing fruit with a face (build 23),
-- or a plain ball while the model isn't in ServerStorage.
function Pickups.dropFruit(origin: Vector3, powerUp: string)
	local spot = landingSpot(origin)
	local angle = Util.random() * math.pi * 2
	local base = CFrame.lookAt(spot, spot + Vector3.new(math.cos(angle), 0, math.sin(angle)))
	local fruit = treeFruitPart(powerUp, base)
	if fruit == nil then
		return
	end
	add("fruit", fruit, spot, PickupsConfig.fruitLifetime, powerUp)
	bounce(fruit)
	Effects.sound("fruitLand", spot)
end

-- A forest tree's fruit: pops out of the leaves at height `fromY` over
-- `landing` (a spot on a deck), falls onto it facing `facing` (flat) and
-- stays until eaten (or for `lifetime` seconds), then calls `onGone`. Once landed it bounces (the
-- client moves its parts; see FruitModels.bounceTag).
function Pickups.dropTreeFruit(
	fromY: number,
	landing: Vector3,
	facing: Vector3,
	powerUp: string,
	onGone: () -> (),
	lifetime: number?
)
	local function baseAt(y: number): CFrame
		local position = Vector3.new(landing.X, y, landing.Z)
		return CFrame.lookAt(position, position + facing)
	end
	local fruit, lift = treeFruitPart(powerUp, baseAt(fromY))
	if fruit == nil then
		return
	end
	local forest = Map.Forest
	add(
		"fruit",
		fruit,
		landing,
		lifetime or math.huge,
		powerUp,
		forest.fruitFallSeconds,
		true,
		onGone
	)
	local model = fruit:FindFirstChildOfClass("Model")
	if model then
		-- Each fruit starts its bounce at its own point, so they don't
		-- bounce together.
		fruit:SetAttribute("BounceOffset", Util.random() * FruitModels.bounce.seconds)
		CollectionService:AddTag(fruit, FruitModels.bounceTag)
	end
	local started = os.clock()
	local connection
	connection = RunService.Heartbeat:Connect(function()
		local share = (os.clock() - started) / forest.fruitFallSeconds
		if fruit.Parent == nil then
			connection:Disconnect()
			return
		end
		local y = MapRules.fruitFallHeight(
			fromY,
			landing.Y,
			forest.fruitPopHeight,
			forest.fruitPopShare,
			share
		)
		local base = baseAt(y)
		fruit.CFrame = base * CFrame.new(0, lift, 0)
		if model then
			FruitModel.place(model, base)
		end
		if share >= 1 then
			connection:Disconnect()
			fruit:SetAttribute("Landed", true)
			Effects.sound("fruitLand", landing)
		end
	end)
end

-- A random power up, of one of `kinds` if given.
local function randomPowerUp(kinds: { string }?): string
	return Util.pick(PowerUps.idsOf(PowerUpsConfig, kinds))
end

-- A fruit with a random power up, of one of `kinds` if given.
function Pickups.dropRandomFruit(origin: Vector3, kinds: { string }?)
	Pickups.dropFruit(origin, randomPowerUp(kinds))
end

-- A fruit of any kind that falls out of the Deciduodocus standing at `base`
-- (Config/Deciduodocus.game), on any side of it. Calls `onGone` once it is
-- eaten or gone. Returns false if there is nowhere for it to land.
function Pickups.dropFromTree(base: Vector3, game: any, onGone: () -> ()): boolean
	local limit = Map.halfSize - Map.edgeMargin
	local pen = MapRules.cowPenAt(Map, base.X, base.Z)
	local ground = base.Y
	local dx, dz = Rooting.fruitSpot(game, Util.random, function(x, z)
		local sx, sz = base.X + x, base.Z + z
		if
			math.max(math.abs(sx), math.abs(sz)) > limit
			or MapRules.cowPenAt(Map, sx, sz) ~= pen
		then
			return false
		end
		ground = groundUnder(sx, base.Y + game.fruitRise, sz)
		return math.abs(ground - base.Y) < game.fruitRise
	end)
	if dx == nil or dz == nil then
		return false
	end
	local from = base.Y + Util.between(game.fruitFrom[1], game.fruitFrom[2])
	Pickups.dropTreeFruit(
		from,
		Vector3.new(base.X + dx, ground, base.Z + dz),
		Vector3.new(dx, 0, dz).Unit,
		randomPowerUp(),
		onGone,
		PickupsConfig.fruitLifetime
	)
	return true
end

local pooWarned = false

-- Dresses a cow poo's root part (the disc a plant touches) with a copy of
-- the CowPoo model from ServerStorage, CowPooModel.width across, its base
-- on the ground at `spot`. Each part keeps its place from the base
-- (`RestOffset`), size (`RestSize`) and move (`PooMove`); the client plays
-- the run over splat. Leaves the plain disc (with one warning) without
-- the model.
local function dressPoo(root: BasePart, spot: Vector3)
	local source = ServerStorage:FindFirstChild(CowPooModel.model, true)
	if source == nil or not source:IsA("Model") then
		if not pooWarned then
			pooWarned = true
			warn(
				`[Pickups] ServerStorage has no model named {CowPooModel.model}; cow poo stays a plain disc. Import models/creatures/{CowPooModel.model}.glb.`
			)
		end
		return
	end
	local model = source:Clone()
	model.Name = "CowPooModel"
	local scale = CowPooModel.width / CowPooModel.modelWidth
	model:ScaleTo(model:GetScale() * scale)
	local body = model:FindFirstChild(CowPooModel.body, true)
	local centre = if body and body:IsA("BasePart")
		then body.Position
		else (model:GetBoundingBox()).Position
	-- The model's base under the body's middle, on world axes (Studio's
	-- import tilts part frames).
	local base = CFrame.new(centre - Vector3.new(0, CowPooModel.bodyCentre[2] * scale, 0))
	-- Which way the import left the model's x and z, so the blobs fly
	-- out where the preview has them.
	local function sign(info: any, axis: string): number
		local part = model:FindFirstChild(info.name, true)
		if not part or not part:IsA("BasePart") then
			return 1
		end
		local placed = (base:PointToObjectSpace(part.Position) :: any)[axis]
		return if placed * info.centre < 0 then -1 else 1
	end
	local signX, signZ = sign(CowPooModel.xPart, "X"), sign(CowPooModel.zPart, "Z")
	local moveOf, hidden = {}, {}
	for index, move in CowPooModel.moves do
		for _, name in move.parts do
			moveOf[name] = index
			hidden[name] = move.hiddenAtRest == true
		end
	end
	local ground = CFrame.new(spot)
	for _, item in model:GetDescendants() do
		if item:IsA("LuaSourceContainer") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.CastShadow = false
			local colour = CowPooModel.colours[item.Name]
			if colour then
				item.Color = Util.colour(colour)
			end
			local rest = base:ToObjectSpace(item.CFrame)
			item:SetAttribute("RestOffset", rest)
			item:SetAttribute("RestSize", item.Size)
			if moveOf[item.Name] then
				item:SetAttribute("PooMove", moveOf[item.Name])
			end
			item.Transparency = if hidden[item.Name] then 1 else 0
			item.CFrame = ground * rest
		end
	end
	root:SetAttribute("PooBase", ground)
	root:SetAttribute("PooScale", scale)
	root:SetAttribute("PooSignX", signX)
	root:SetAttribute("PooSignZ", signZ)
	root.Transparency = 1
	model.Parent = root
	CollectionService:AddTag(root, CowPooModel.tag)
end

function Pickups.dropPoo(origin: Vector3)
	local count = 0
	for _, pickup in pickups do
		if pickup.kind == "poo" then
			count += 1
		end
	end
	if count >= Creatures.cows.pooCap then
		return
	end
	local spot = Vector3.new(origin.X, MapBuilder.groundY(origin.X, origin.Z), origin.Z)
	local width = CowPooModel.width
	local poo = Util.part({
		Name = "CowPoo",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.6, width, width),
		CFrame = CFrame.new(spot + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(90, 60, 30),
		Material = Enum.Material.Mud,
	})
	dressPoo(poo, spot)
	add("poo", poo, spot, PickupsConfig.pooLifetime)
end

-- The Golden Apple of the test mode (Config/Pickups.goldenApple), standing at
-- `spot`. It comes back a moment after it is eaten.
local function dropApple(spot: Vector3)
	local config = PickupsConfig.goldenApple
	local apple = Util.part({
		Name = "GoldenApple",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * config.size,
		Position = spot + Vector3.new(0, config.size / 2, 0),
		Color = Util.colour(config.colour),
		Material = Enum.Material.SmoothPlastic,
	})
	Util.label(apple, config.name, config.size / 2 + 1)
	add("apple", apple, spot, math.huge, nil, 0, nil, function()
		task.delay(config.refillSeconds, dropApple, spot)
	end)
end

-- Waits for the top of the terrain grass at (x, z), which can answer late while
-- the map is built. Nil if there is none.
local function grassTop(x: number, z: number): number?
	local config = PickupsConfig.goldenApple
	local y = MapBuilder.terrainY(x, z, config.lookFrom)
	for _ = 1, config.lookTries do
		if y then
			break
		end
		task.wait(config.lookSeconds)
		y = MapBuilder.terrainY(x, z, config.lookFrom)
	end
	return y
end

-- A fruit that stands at (x, z) facing `facing` (flat) and is back
-- `refillSeconds` after it is eaten (the test arena's).
function Pickups.keepFruit(
	x: number,
	z: number,
	facing: Vector3,
	powerUp: string,
	refillSeconds: number
)
	local spot = Vector3.new(x, grassTop(x, z) or MapBuilder.groundY(x, z), z)
	local function drop()
		local fruit = treeFruitPart(powerUp, CFrame.lookAt(spot, spot + facing))
		if fruit == nil then
			return
		end
		add("fruit", fruit, spot, math.huge, powerUp, 0, nil, function()
			task.delay(refillSeconds, drop)
		end)
		bounce(fruit)
	end
	drop()
end

-- Finds the top of the grass for the Golden Apple, then puts it there.
local function startApple()
	local config = PickupsConfig.goldenApple
	local height = grassTop(config.x, config.z) or Map.groundY + Map.HidingGrass.clumpLift
	print(string.format("[Pickups] Golden Apple at height %.1f", height))
	dropApple(Vector3.new(config.x, height, config.z))
end

local function eat(plant: Plants.Plant, pickup: Pickup)
	local player = plant.player
	if pickup.kind == "nut" or pickup.kind == "fruit" or pickup.kind == "apple" then
		-- The same chomp as a bite that lands (build 31, Wylie).
		Effects.send(player, "sound", { name = "munch" })
	end
	if pickup.kind == "nut" then
		Plants.addRings(plant, Combat.ringsPerNut, "nut")
	elseif pickup.kind == "fruit" and pickup.powerUp then
		Plants.givePowerUp(plant, pickup.powerUp)
		Plants.addRings(plant, PickupsConfig.ringsPerFruit, "fruit")
	elseif pickup.kind == "apple" then
		Plants.addRings(plant, PickupsConfig.goldenApple.rings, "goldenApple")
	elseif pickup.kind == "poo" then
		plant.fertilised = true
		Plants.sync(plant)
		Effects.notify(
			player,
			`Fertilised! Your next creature gives {Rings.fertilisedMin} to {Rings.fertilisedMax} rings.`,
			"good"
		)
		-- The squelch plays from Controllers/CowPoo with the splat (build
		-- 26R, Wylie: the placeholder fart that played first is gone); a
		-- plain disc poo (no CowPoo model) has no splat, so it plays here.
		if not pickup.part:GetAttribute("PooBase") then
			Effects.sound("squelch", pickup.part.Position)
		end
		Data.count(player, "pooEaten")
	end
end

-- Whether a plant's feet are on something, at about the height `lies`: not
-- flying or jumping over it (build 36C, Wylie). Water counts as something.
local footParams = RaycastParams.new()
footParams.FilterType = Enum.RaycastFilterType.Exclude
footParams.RespectCanCollide = true
footParams.IgnoreWater = false
local function isDownAt(plant: Plants.Plant, lies: number): boolean
	local from = plant.root.Position
	local height = PlantsConfig.rootHeight * Plants.scale(plant)
	if not MapRules.feetDownAt(from.Y, height, lies, PickupsConfig.levelHeight) then
		return false
	end
	footParams.FilterDescendantsInstances = { plant.model }
	local down = Vector3.new(0, -height - PickupsConfig.feetHeight, 0)
	return workspace:Raycast(from, down, footParams) ~= nil
end

local function step()
	local now = Plants.now()
	local plants = Plants.all()
	for index = #pickups, 1, -1 do
		local pickup = pickups[index]
		local taken, eaten = false, false
		if now >= pickup.expires or pickup.part.Parent == nil then
			taken = true
		elseif now >= pickup.readyAt then
			local position = pickup.part.Position
			for _, plant in plants do
				local reach = Plants.radius(plant) + PickupsConfig.touchDistance
				local outOfReach = pickup.raised
					and not MapRules.canTouchRaised(
						plant.root.Position.Y,
						PlantsConfig.heightAtScale1 * Plants.scale(plant),
						position.Y,
						PickupsConfig.raisedTouchShare
					)
				local changing = pickup.kind == "apple" and now < plant.evolvingUntil
				if
					not outOfReach
					and not changing
					-- The test arena's plants leave the food to the players.
					and plant.home == nil
					-- Someone who is a tree now leaves its fruit to others.
					and not plant.watchingTree
					and Util.flatDistance(plant.root.Position, position) <= reach
					and isDownAt(plant, pickup.lies)
				then
					eat(plant, pickup)
					taken, eaten = true, true
					break
				end
			end
		end
		if taken then
			local part = pickup.part
			if eaten and part.Parent and part:GetAttribute("PooBase") then
				-- Run over: the client plays the splat, then it goes.
				part:SetAttribute("PooEvent", workspace:GetServerTimeNow())
				task.delay(CowPooModel.eventSeconds, function()
					part:Destroy()
				end)
			else
				part:Destroy()
			end
			table.remove(pickups, index)
			if pickup.onGone then
				pickup.onGone()
			end
		end
	end
end

function Pickups.start()
	folder = Util.folder("Pickups")
	-- Power ups in lost slots pop out as fruit.
	Plants.levelChanged:connect(function(plant, _old, _new, popped)
		if #popped > 0 then
			Effects.sound("plantDrop", plant.root.Position)
		end
		for _, id in popped do
			Pickups.dropFruit(plant.root.Position, id)
		end
	end)
	if not Npc.botsOn then
		task.spawn(startApple)
	end
	-- Each forest big tree keeps its fruit on its decks.
	local layout = MapRules.forestLayout(Map)
	for index, tree in layout.trees do
		local powerUp = Map.Forest.treeFruit[index]
		local function drop()
			local x, top, z = MapRules.forestFruitSpot(Map, tree, Util.random)
			if x == nil or top == nil or z == nil then
				return
			end
			local fromY = MapRules.forestFruitStart(Map, tree, x, top, z)
			-- Its face looks out from the trunk.
			local out = Vector3.new(x - tree.trunk[1], 0, z - tree.trunk[2])
			local facing = if out.Magnitude > 0.01 then out.Unit else Vector3.zAxis
			Pickups.dropTreeFruit(fromY, Vector3.new(x, top, z), facing, powerUp, function()
				task.delay(Map.Forest.fruitRefillSeconds, drop)
			end)
		end
		for _ = 1, Map.Forest.fruitWaiting do
			drop()
		end
	end
	task.spawn(function()
		while true do
			task.wait(PickupsConfig.checkEverySeconds)
			step()
		end
	end)
end

return Pickups
