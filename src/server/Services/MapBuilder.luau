--[[
	Builds the blockout map from Config/Map when the server starts: ground for
	each territory, the conservatory and safe field, the River quarter (river,
	bridges, ford, marsh, lily pads, path, gate, hiding grass), the Hills
	(rises, ramps, tunnels, cave, cliffs, cacti), forest and grassland.
	Mostly plain parts in Workspace.Map, so custom art can replace them later;
	the river water and the Hills ground and rock are terrain.

	Parts with a `RaisedMaxLevel` attribute (bridges, ford rocks, lily pads)
	cancel water and mud slowdown for plants up to that level. Lily pads also
	carry `LilyPad`, which the client uses for the frog hop.
]]

local AssetService = game:GetService("AssetService")
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Build = require(ReplicatedStorage.Shared.Config.Build)
local CreaturesConfig = require(ReplicatedStorage.Shared.Config.Creatures)
local Environment = require(ReplicatedStorage.Shared.Config.Environment)
local FruitModels = require(ReplicatedStorage.Shared.Config.FruitModels)
local HillsShape = require(ReplicatedStorage.Shared.Config.HillsShape)
local Levels = require(ReplicatedStorage.Shared.Config.Levels)
local Map = require(ReplicatedStorage.Shared.Config.Map)
local PickupsConfig = require(ReplicatedStorage.Shared.Config.Pickups)
local Sounds = require(ReplicatedStorage.Shared.Config.Sounds)
local TestArenaConfig = require(ReplicatedStorage.Shared.Config.TestArena)
local MapRules = require(ReplicatedStorage.Shared.Rules.Map)
local TestArenaRules = require(ReplicatedStorage.Shared.Rules.TestArena)

local Util = require(script.Parent.Util)

local MapBuilder = {}

local folder: Folder
-- Where chameleons may perch (build 26N), noted as the map is built and
-- turned into perches by MapBuilder.chameleonPerches.
local perchCacti: { any } = {}
local perchBoulders: { BasePart } = {}
local perchLogs: { any } = {}
local perchCaps: { { any } } = {}
local currentPen = 0
-- Each cow pen's gate model, by its Map.Grassland.cowFields entry.
local penGates: { [any]: Model } = {}
local perchList: { any }? = nil
local rayParams = RaycastParams.new()
-- What stops shots (ground and rock plus the shed's walls and roof) and
-- what stops bites (that plus the shed's window openings).
local shotParams = RaycastParams.new()
local climbParams = RaycastParams.new()
climbParams.FilterType = Enum.RaycastFilterType.Include
local biteParams = RaycastParams.new()

local GROUND = Map.groundY

-- Collision groups (build 24): one per plant level, and one per kind of
-- invisible wall, which stops only the plant levels it should: pen and
-- shed walls stop every plant, the safe field wall plants above
-- Map.Field.maxLevel, the hollow log end walls plants above
-- Map.Forest.logMaxLevel, the tunnel mouth walls plants above
-- Map.Hills.tunnelMaxLevel, and the moon bridge barriers plants above
-- Map.MoonBridge.passUnderMaxLevel. Nothing else (Default) bumps them.
local function plantGroup(level: number): string
	return Map.Grassland.penFence.plantGroupPrefix .. tostring(level)
end

local groupsReady = false
local function ensureCollisionGroups()
	if groupsReady then
		return
	end
	groupsReady = true
	local walls = {
		{ Map.Grassland.penFence.wallGroup, 0 },
		{ Map.Field.wallGroup, Map.Field.maxLevel },
		{ Map.Forest.logWallGroup, Map.Forest.logMaxLevel },
		{ Map.MoonBridge.barrierGroup, Map.MoonBridge.passUnderMaxLevel },
		{ Map.Hills.tunnelWallGroup, Map.Hills.tunnelMaxLevel },
	}
	for _, wall in walls do
		PhysicsService:RegisterCollisionGroup(wall[1])
		PhysicsService:CollisionGroupSetCollidable(wall[1], "Default", false)
	end
	for i, a in walls do
		for j = i + 1, #walls do
			PhysicsService:CollisionGroupSetCollidable(a[1], walls[j][1], false)
		end
	end
	for level = 1, #Levels.list do
		local group = plantGroup(level)
		PhysicsService:RegisterCollisionGroup(group)
		for _, wall in walls do
			PhysicsService:CollisionGroupSetCollidable(wall[1], group, level > wall[2])
		end
	end
	-- A plant being pulled up the tall tree by its vine (build 26Y) passes
	-- through everything; its own client puts it in this group.
	local pull = Map.Forest.tallTree.pullGroup
	PhysicsService:RegisterCollisionGroup(pull)
	PhysicsService:CollisionGroupSetCollidable(pull, "Default", false)
	PhysicsService:CollisionGroupSetCollidable(pull, pull, false)
	for _, wall in walls do
		PhysicsService:CollisionGroupSetCollidable(pull, wall[1], false)
	end
	for level = 1, #Levels.list do
		PhysicsService:CollisionGroupSetCollidable(pull, plantGroup(level), false)
	end
end

local BARK = Color3.fromRGB(110, 75, 45)
local LEAVES = Color3.fromRGB(50, 130, 55)

local function tree(
	parent: Instance,
	x: number,
	z: number,
	height: number,
	crown: number,
	trunk: number?
)
	local base = MapBuilder.groundY(x, z)
	local across = trunk or 2.5
	Util.part({
		Name = "Trunk",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, across, across),
		CFrame = CFrame.new(x, base + height / 2, z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = BARK,
		Material = Enum.Material.Wood,
		Parent = parent,
	})
	Util.part({
		Name = "Crown",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(crown, crown, crown),
		Position = Vector3.new(x, base + height, z),
		Color = LEAVES,
		Material = Enum.Material.Grass,
		Parent = parent,
	})
end

local function buildGround()
	local ground = Instance.new("Folder")
	ground.Name = "Ground"
	ground.Parent = folder
	local half = Map.halfSize
	for name, territory in Map.territories do
		-- The Hills ground is slate terrain (see buildHills); its part sits
		-- a little lower, as ground under the safe field there.
		local drop = if name == "Hills" then 0.2 else 0
		local part = Util.part({
			Name = name,
			Size = Vector3.new(half, 4, half),
			Position = Vector3.new(
				territory.signX * half / 2,
				GROUND - 2 - drop,
				territory.signZ * half / 2
			),
			Color = Util.colour(territory.colour),
			Material = Enum.Material.Grass,
			Parent = ground,
		})
		part:SetAttribute("StepGround", true)
	end
	-- Invisible walls round the edge.
	for _, side in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
		local sx, sz = side[1], side[2]
		Util.part({
			Name = "EdgeWall",
			Size = if sx ~= 0
				then Vector3.new(2, Map.wallHeight, half * 2)
				else Vector3.new(half * 2, Map.wallHeight, 2),
			Position = Vector3.new(sx * (half + 1), GROUND + Map.wallHeight / 2, sz * (half + 1)),
			Transparency = 1,
			Parent = ground,
		})
	end
end

local function buildField()
	local field = Instance.new("Folder")
	field.Name = "Field"
	field.Parent = folder
	local radius = Map.Field.radius
	-- Plants stand on it (build 29A: they used to sink through to the ground
	-- under it, which hid the Seedling's feet).
	local lawn = Util.part({
		Name = "Lawn",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.2, radius * 2, radius * 2),
		CFrame = CFrame.new(0, GROUND + 0.1, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(140, 210, 110),
		Material = Enum.Material.Grass,
		Parent = field,
	})
	lawn:SetAttribute("StepGround", true)
	-- Ring of trees with 12 gaps.
	local angle = 0
	while angle < 360 do
		if not MapRules.isExitAngle(Map, angle) then
			local radians = math.rad(angle)
			tree(field, math.cos(radians) * (radius + 1), math.sin(radians) * (radius + 1), 9, 7)
		end
		angle += Map.Field.treeSpacingDegrees
	end
	-- Invisible ring wall that stops plants too big for the field, gaps
	-- and all (build 24).
	ensureCollisionGroups()
	local config = Map.Field
	local pieces = config.wallPieces
	local edge = radius + config.wallThickness / 2
	local length = 2 * edge * math.tan(math.pi / pieces) + 0.2
	for i = 0, pieces - 1 do
		local a = (i + 0.5) / pieces * math.pi * 2
		local centre =
			Vector3.new(math.cos(a) * edge, GROUND + config.wallHeight / 2, math.sin(a) * edge)
		Util.part({
			Name = "FieldWall",
			Size = Vector3.new(length, config.wallHeight, config.wallThickness),
			CFrame = CFrame.lookAt(centre, Vector3.new(0, centre.Y, 0)),
			Transparency = 1,
			CanCollide = true,
			CanQuery = false,
			CanTouch = false,
			CollisionGroup = config.wallGroup,
			Parent = field,
		})
	end
end

-- Invisible walls with a doorway in each side, and a lid on top.
local function conservatoryCollision(house: Folder, visible: boolean)
	local c = Map.Conservatory
	local props = if visible
		then {
			Color = Util.colour(c.colours.Glass),
			Transparency = c.glassTransparency,
			Material = Enum.Material.Glass,
		}
		else { Transparency = 1 }
	local sideLength = c.halfSize * 2
	local segment = (sideLength - c.doorWidth) / 2
	local offset = c.halfSize - c.wallThickness / 2
	for _, facing in { 0, 90, 180, 270 } do
		local rotation = CFrame.Angles(0, math.rad(facing), 0)
		local function wall(name: string, size: Vector3, position: Vector3)
			local part = table.clone(props)
			part.Name = name
			part.Size = size
			part.CFrame = rotation * CFrame.new(position)
			part.Parent = house
			Util.part(part)
		end
		local along = c.doorWidth / 2 + segment / 2
		local wallSize = Vector3.new(segment, c.height, c.wallThickness)
		wall("Wall", wallSize, Vector3.new(-along, GROUND + c.height / 2, offset))
		wall("Wall", wallSize, Vector3.new(along, GROUND + c.height / 2, offset))
		wall(
			"Lintel",
			Vector3.new(c.doorWidth, c.height - c.doorHeight, c.wallThickness),
			Vector3.new(0, GROUND + c.doorHeight + (c.height - c.doorHeight) / 2, offset)
		)
	end
	local roof = table.clone(props)
	roof.Name = "Roof"
	roof.Size = Vector3.new(sideLength, 1, sideLength)
	roof.Position = Vector3.new(0, GROUND + c.height + 0.5, 0)
	roof.Parent = house
	Util.part(roof)
end

-- Reads a property that may not exist on this Studio version.
local function tryRead(instance: Instance, property: string): any
	local ok, value = pcall(function()
		return (instance :: any)[property]
	end)
	return if ok then value else nil
end

-- An image address from a string property or a Content property.
local function addressOf(value: any): string?
	if type(value) == "string" and value ~= "" then
		return value
	end
	if typeof(value) == "Content" then
		local uri = (value :: any).Uri
		if type(uri) == "string" and uri ~= "" then
			return uri
		end
	end
	return nil
end

-- The image on an imported part. An asset id set in Config wins; otherwise
-- look on the part, the parts and SurfaceAppearances inside it, under the
-- property names different Studio versions use.
local function imageOf(mesh: Instance, name: string): string?
	local id = Map.Conservatory.imageIds[name]
	if id and id > 0 then
		return `rbxassetid://{id}`
	end
	local candidates = { mesh }
	for _, child in mesh:GetDescendants() do
		table.insert(candidates, child)
	end
	for _, instance in candidates do
		for _, property in { "TextureID", "TextureContent", "ColorMap", "ColorMapContent" } do
			local address = addressOf(tryRead(instance, property))
			if address then
				return address
			end
		end
	end
	return nil
end

-- Swaps an imported flat image part (roof or sign) for a thin invisible part
-- with the same image as decals. Decals show the see-through parts of an
-- image; mesh textures don't.
local function asDecal(house: Folder, mesh: BasePart, name: string)
	local c = Map.Conservatory
	local image = imageOf(mesh, name)
	if image == nil then
		local found = {}
		for _, child in mesh:GetDescendants() do
			table.insert(found, child.ClassName)
		end
		warn(
			`[MapBuilder] no image found on {mesh:GetFullName()} ({mesh.ClassName}; inside: {table.concat(
				found,
				", "
			)})`
		)
		return
	end
	local size = mesh.Size
	local position = mesh.Position
	local faces: { Enum.NormalId }
	local partSize: Vector3
	if name == "Roof" then
		faces = { Enum.NormalId.Top, Enum.NormalId.Bottom }
		partSize = Vector3.new(size.X, c.decalThickness, size.Z)
		position += Vector3.new(0, c.decalOffset, 0)
	else
		-- Signs face away from the middle (outside) or towards it (inside).
		local away = if name == "SignOutside" then 1 else -1
		if size.X < size.Z then
			local direction = away * math.sign(position.X)
			faces = { if direction > 0 then Enum.NormalId.Right else Enum.NormalId.Left }
			partSize = Vector3.new(c.decalThickness, size.Y, size.Z)
			position += Vector3.new(direction * c.decalOffset, 0, 0)
		else
			local direction = away * math.sign(position.Z)
			faces = { if direction > 0 then Enum.NormalId.Back else Enum.NormalId.Front }
			partSize = Vector3.new(size.X, size.Y, c.decalThickness)
			position += Vector3.new(0, 0, direction * c.decalOffset)
		end
	end
	local holder = Util.part({
		Name = name,
		Size = partSize,
		Position = position,
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Parent = house,
	})
	for _, face in faces do
		local decal = Instance.new("Decal")
		decal.Texture = image
		decal.Face = face
		decal.Parent = holder
	end
	mesh:Destroy()
end

-- Places a copy of the imported conservatory model and styles its parts by
-- name. The model lives in the place file (ServerStorage), not in Rojo:
-- Rojo 7.5 can't read models saved by current Studio. Returns false when
-- the model hasn't been imported yet.
local function placeConservatoryModel(house: Folder): boolean
	local c = Map.Conservatory
	local source = ServerStorage:FindFirstChild(c.modelName)
	if source == nil or not source:IsA("Model") then
		return false
	end
	local model = source:Clone()
	model.Name = "ConservatoryModel"
	-- The importer may change units, so scale to the right width, then sit
	-- the model centred on the ground.
	local _, size = model:GetBoundingBox()
	local width = math.max(size.X, size.Z)
	if width > 0 then
		model:ScaleTo(model:GetScale() * c.halfSize * 2 / width)
	end
	local box, scaled = model:GetBoundingBox()
	model:TranslateBy(Vector3.new(0, GROUND + scaled.Y / 2, 0) - box.Position)
	local decals = {}
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			-- The importer names parts like "Glass_Node" or "SignOutside3";
			-- the leading letters say what the part is.
			local name = string.match(part.Name, "^%a+") or part.Name
			local colour = c.colours[name]
			if colour then
				part.Color = Util.colour(colour)
			end
			if name == "Glass" then
				part.Transparency = c.glassTransparency
				part.Material = Enum.Material.Glass
				part.CastShadow = false
			elseif name == "Roof" or name == "SignOutside" or name == "SignInside" then
				table.insert(decals, { part = part, name = name })
			end
		end
	end
	for _, item in decals do
		asDecal(house, item.part, item.name)
	end
	model.Parent = house
	return true
end

-- Spot lights under the roof in the stained glass colours.
local function roofLights(house: Folder)
	local c = Map.Conservatory
	local lights = c.roofLights
	local count = lights.perSide
	local step = c.halfSize * 2 / count
	local index = 0
	for row = 1, count do
		for column = 1, count do
			index += 1
			local x = -c.halfSize + step * (column - 0.5)
			local z = -c.halfSize + step * (row - 0.5)
			local holder = Util.part({
				Name = "RoofLight",
				Size = Vector3.new(1, 1, 1),
				Position = Vector3.new(x, GROUND + c.height - lights.belowRoof, z),
				Transparency = 1,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				Parent = house,
			})
			local light = Instance.new("SpotLight")
			light.Face = Enum.NormalId.Bottom
			light.Range = lights.range
			light.Angle = lights.angle
			light.Brightness = lights.brightness
			light.Shadows = false
			local colourIndex = lights.pattern[(index - 1) % #lights.pattern + 1]
			light.Color = Util.colour(lights.colours[colourIndex])
			light.Parent = holder
		end
	end
end

-- Conservatory inside (build 17A) -------------------------------------------

local function roundPart(props: { [string]: any }): Part
	local part = Util.part(props)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	return part
end

-- An upright cylinder standing on `bottom` (height along Y).
local function uprightCylinder(
	props: { [string]: any },
	x: number,
	bottom: number,
	z: number,
	width: number,
	height: number
): Part
	props.Shape = Enum.PartType.Cylinder
	props.Size = Vector3.new(height, width, width)
	props.CFrame = CFrame.new(x, bottom + height / 2, z) * CFrame.Angles(0, 0, math.rad(90))
	return Util.part(props)
end

local statueWarned = false

-- One statue, copied from ServerStorage, standing at its spot and facing
-- the middle, with a plain invisible box for plants to bump into. Without
-- the model, a plain marble block stands in.
local function placeStatue(parent: Instance, statue: any)
	local c = Map.Conservatory
	local x, z, faceX, faceZ = MapRules.statueSpot(Map, statue)
	local box = c.statueBox
	local blocker = Util.part({
		Name = statue.name .. "Box",
		Size = Vector3.new(box[1], box[2], box[3]),
		Position = Vector3.new(x, GROUND + box[2] / 2, z),
		Transparency = 1,
		Parent = parent,
	})
	local source = ServerStorage:FindFirstChild(statue.name, true)
	local model = if source and source:IsA("Model") then source:Clone() else nil
	local pedestal = model and model:FindFirstChild(c.statuePedestal, true)
	if model == nil or pedestal == nil or not pedestal:IsA("BasePart") then
		if not statueWarned then
			statueWarned = true
			warn(
				`[MapBuilder] statue {statue.name} (a model with a part named {c.statuePedestal}) isn't in ServerStorage; plain blocks stand in. Import models/statues/{statue.name}.glb.`
			)
		end
		blocker.Transparency = 0
		blocker.Color = Util.colour(c.statueColours.Pedestal)
		blocker.Name = statue.name .. "StandIn"
		return
	end
	local model_ = model :: Model
	model_.Name = statue.name
	-- The model's own frame: its base under the pedestal's middle, with -Z
	-- pointing at the name plate (wherever the import left it).
	local centre = c.statuePedestalCentre
	local pedestalAt = (pedestal :: BasePart).Position
	local origin = CFrame.new(pedestalAt - Vector3.new(centre[1], centre[2], centre[3]))
	local plate = model_:FindFirstChild(c.statueNamePlate, true)
	if plate and plate:IsA("BasePart") then
		local front = plate.Position - pedestalAt
		if front.X * front.X + front.Z * front.Z > 0.01 then
			origin = CFrame.new(pedestalAt.X, pedestalAt.Y - centre[2], pedestalAt.Z)
				* CFrame.Angles(0, math.atan2(-front.X, -front.Z), 0)
		end
	end
	local target = CFrame.lookAt(
		Vector3.new(x, GROUND, z),
		Vector3.new(x + faceX, GROUND, z + faceZ)
	) * CFrame.Angles(0, math.rad(c.statueTurn), 0)
	for _, item in model_:GetDescendants() do
		if item:IsA("LuaSourceContainer") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.CFrame = target * origin:ToObjectSpace(item.CFrame)
			item.Anchored = true
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			local colour = if string.sub(item.Name, 1, 7) == "Outline"
				then c.statueColours.outline
				else c.statueColours[item.Name] or c.statueColours.Marble
			item.Color = Util.colour(colour)
		end
	end
	model_.Parent = parent
end

local function pottedBush(parent: Instance, x: number, z: number)
	local b = Map.Conservatory.bush
	uprightCylinder({
		Name = "Pot",
		Color = Util.colour(b.potColour),
		Parent = parent,
	}, x, GROUND, z, b.potWidth, b.potHeight)
	Util.part({
		Name = "Plant",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * b.ballSize,
		Position = Vector3.new(x, GROUND + b.ballHeight, z),
		Color = LEAVES,
		CanCollide = false,
		Parent = parent,
	})
end

-- A potted flower: pot, stem, two leaves and one big flower facing the
-- middle of the room, tipped up.
local function flowerPot(parent: Instance, x: number, z: number, colour: { number })
	local f = Map.Conservatory.flowerPot
	local holder = Instance.new("Model")
	holder.Name = "FlowerPot"
	holder.Parent = parent
	uprightCylinder({
		Name = "Pot",
		Color = Util.colour(Map.Conservatory.bush.potColour),
		Parent = holder,
	}, x, GROUND, z, f.potWidth, f.potHeight)
	local stemColour = Util.colour(f.stemColour)
	local stemBottom = GROUND + f.potHeight
	uprightCylinder({
		Name = "Stem",
		Color = stemColour,
		CanCollide = false,
		Parent = holder,
	}, x, stemBottom, z, f.stemWidth, GROUND + f.flowerHeight - stemBottom)
	-- Facing the middle, flat.
	local length = math.sqrt(x * x + z * z)
	local inX, inZ = -x / length, -z / length
	local facing = CFrame.lookAt(Vector3.new(x, 0, z), Vector3.new(x + inX, 0, z + inZ))
	-- Leaves stick out to each side, tipped up.
	for index, height in f.leafHeights do
		local side = if index % 2 == 1 then 1 else -1
		local size = f.leafSize
		-- Turned towards the viewer (the -Z side) by leafTurn.
		local base = CFrame.new(x, GROUND + height, z)
			* facing.Rotation
			* CFrame.Angles(0, math.rad(side * f.leafTurn), 0)
		roundPart({
			Name = "Leaf",
			Size = Vector3.new(size[1], size[2], size[3]),
			CFrame = base
				* CFrame.Angles(0, 0, math.rad(side * f.leafTilt))
				* CFrame.new(side * size[1] / 2, 0, 0)
				* CFrame.Angles(-math.rad(f.leafRoll), 0, 0),
			Color = stemColour,
			CanCollide = false,
			Parent = holder,
		})
	end
	-- The flower: its face looks towards the middle, tipped up.
	local flower = CFrame.new(x, GROUND + f.flowerHeight, z)
		* facing.Rotation
		* CFrame.Angles(math.rad(f.faceTilt), 0, 0)
	local petalColour = Util.colour(colour)
	local petal = f.petalSize
	for index = 1, f.petalCount do
		local angle = (index - 1) / f.petalCount * 2 * math.pi
		roundPart({
			Name = "Petal",
			Size = Vector3.new(petal[1], petal[2], petal[3]),
			CFrame = flower * CFrame.Angles(0, 0, angle) * CFrame.new(0, f.petalDistance, 0),
			Color = petalColour,
			CanCollide = false,
			Parent = holder,
		})
	end
	local middle = f.centreSize
	roundPart({
		Name = "FlowerMiddle",
		Size = Vector3.new(middle[1], middle[2], middle[3]),
		CFrame = flower * CFrame.new(0, 0, -petal[3] / 2),
		Color = Util.colour(f.centreColour),
		CanCollide = false,
		Parent = holder,
	})
end

-- A water drop emitter: drops leave along the attachment's up axis and
-- fall.
local function dropEmitter(
	attachment: Attachment,
	speed: number,
	rate: number,
	lifetime: number,
	spread: number
)
	local f = Map.Conservatory.fountain
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Drops"
	emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
	emitter.Color = ColorSequence.new(Util.colour(f.dropColour))
	emitter.Size = NumberSequence.new(f.dropSize)
	emitter.Transparency = NumberSequence.new(0.2)
	emitter.LightEmission = 0.3
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Speed = NumberRange.new(speed * 0.85, speed)
	emitter.SpreadAngle = Vector2.new(spread, spread)
	emitter.Acceleration = Vector3.new(0, -f.dropGravity, 0)
	emitter.Rate = rate
	emitter.Lifetime = NumberRange.new(lifetime * 0.9, lifetime)
	emitter.Parent = attachment
end

-- The three-tier fountain in the middle, with moving water.
-- A looped place sound (Config/Sounds `places`) on an unseen part at
-- `position` (build 26). It plays on every player's game, fading by
-- distance from their plant.
local function placeSound(parent: Instance, place: any, position: Vector3)
	local id = Sounds.ids[place.sound]
	if id == nil or id == "" then
		return
	end
	local holder = Util.part({
		Name = "PlaceSound",
		Size = Vector3.one,
		Position = position,
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = parent,
	})
	local sound = Instance.new("Sound")
	sound.Name = place.sound
	sound.SoundId = id
	sound.Looped = true
	sound.Volume = Sounds.volume * (Sounds.volumeBy[place.sound] or 1)
	sound.RollOffMode = Enum.RollOffMode.Linear
	sound.RollOffMinDistance = place.full
	sound.RollOffMaxDistance = place.silent
	sound.Parent = holder
	sound:Play()
end

-- A place sound must never stop the map build.
local function safePlaceSound(parent: Instance, place: any, position: Vector3)
	local ok, err = pcall(placeSound, parent, place, position)
	if not ok then
		warn(`[MapBuilder] place sound {place.sound} failed: {err}`)
	end
end

local function fountain(parent: Instance)
	local f = Map.Conservatory.fountain
	local holder = Instance.new("Model")
	holder.Name = "Fountain"
	holder.Parent = parent
	local stone = Util.colour(f.stoneColour)
	local rimColour = Util.colour(f.rimColour)
	local water = Util.colour(f.waterColour)
	local tiers = f.tiers
	-- Holds the drop attachments; at the world origin so their places are
	-- world places.
	-- The plinth the fountain stands on.
	uprightCylinder({
		Name = "Plinth",
		Color = stone,
		Parent = holder,
	}, 0, GROUND, 0, f.plinthWidth, f.plinthHeight)
	local floor = GROUND + f.plinthHeight
	safePlaceSound(holder, Sounds.places.fountain, Vector3.new(0, floor + 4, 0))
	local dropHolder = Util.part({
		Name = "DropHolder",
		Size = Vector3.one,
		CFrame = CFrame.new(),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = holder,
	})
	for index, tier in tiers do
		local bottom = floor + tier.bottom
		local top = bottom + tier.height
		local radius = tier.diameter / 2
		-- Solid bowl up to the water, then the rim round it.
		local waterTop = top - f.lipHeight
		uprightCylinder({
			Name = "Basin",
			Color = stone,
			Parent = holder,
		}, 0, bottom, 0, tier.diameter, waterTop - bottom)
		uprightCylinder({
			Name = "Water",
			Color = water,
			Transparency = f.waterTransparency,
			Material = Enum.Material.Glass,
			CanCollide = false,
			CanQuery = false,
			Parent = holder,
		}, 0, waterTop - 0.05, 0, tier.diameter - f.lipWidth, 0.1)
		local ring = radius - f.lipWidth / 2
		local pieceLength = 2 * math.pi * ring / f.lipSegments * 1.08
		for segment = 1, f.lipSegments do
			local angle = (segment - 1) / f.lipSegments * 2 * math.pi
			Util.part({
				Name = "Rim",
				Size = Vector3.new(f.lipWidth, f.lipHeight, pieceLength),
				CFrame = CFrame.new(0, waterTop + f.lipHeight / 2, 0)
					* CFrame.Angles(0, angle, 0)
					* CFrame.new(ring, 0, 0),
				Color = rimColour,
				Parent = holder,
			})
		end
		-- Stem up to the next basin.
		local above = tiers[index + 1]
		if above then
			uprightCylinder({
				Name = "Stem",
				Color = stone,
				Parent = holder,
			}, 0, top, 0, f.stemWidths[index], floor + above.bottom - top)
		end
		-- Drops running over the rim (top two basins), streams round it
		-- leaving outwards.
		if index > 1 then
			for stream = 1, f.perRim do
				local angle = (stream - 0.5) / f.perRim * 2 * math.pi
				local attachment = Instance.new("Attachment")
				attachment.Name = "RimDrops"
				-- Up axis points outwards.
				attachment.CFrame = CFrame.new(
					math.cos(angle) * radius,
					top,
					math.sin(angle) * radius
				) * CFrame.fromMatrix(
					Vector3.zero,
					Vector3.new(0, 1, 0),
					Vector3.new(math.cos(angle), 0, math.sin(angle))
				)
				attachment.Parent = dropHolder
				dropEmitter(attachment, f.rimSpeed, f.rimRate, f.rimLifetime, 10)
			end
		end
	end
	-- Spout on top, throwing drops up.
	local last = tiers[#tiers]
	local spoutBottom = floor + last.bottom + last.height - f.lipHeight
	uprightCylinder({
		Name = "Spout",
		Color = rimColour,
		Parent = holder,
	}, 0, spoutBottom, 0, f.spoutWidth, f.spoutHeight)
	local attachment = Instance.new("Attachment")
	attachment.Name = "SpoutDrops"
	attachment.Position = Vector3.new(0, spoutBottom + f.spoutHeight, 0)
	attachment.Parent = dropHolder
	dropEmitter(attachment, f.spoutSpeed, f.spoutRate, f.spoutLifetime, f.spoutSpread)
end

local function conservatoryInside(house: Folder)
	for _, statue in Map.Conservatory.statues do
		placeStatue(house, statue)
	end
	for _, plant in MapRules.cornerPlants(Map) do
		if plant.kind == "bush" then
			pottedBush(house, plant.x, plant.z)
		else
			flowerPot(house, plant.x, plant.z, plant.colour)
		end
	end
	fountain(house)
end

local function buildConservatory()
	local house = Instance.new("Folder")
	house.Name = "Conservatory"
	house.Parent = folder
	local c = Map.Conservatory
	local hasModel = placeConservatoryModel(house)
	conservatoryCollision(house, not hasModel)
	if hasModel then
		roofLights(house)
	end
	conservatoryInside(house)
	if not c.castShadows then
		for _, part in house:GetDescendants() do
			if part:IsA("BasePart") then
				part.CastShadow = false
			end
		end
	end

	-- The place file's own spawn pads (like the template's square) go:
	-- plants appear in the corners.
	for _, item in workspace:GetDescendants() do
		if item:IsA("SpawnLocation") and not item:IsDescendantOf(house) then
			item:Destroy()
		end
	end
	-- Spawn points for Roblox's own first placement, one per corner (Roblox
	-- picks one); the server then sends each plant to a corner spot
	-- (MapBuilder.spawnFrame) for its entry.
	for _, corner in c.cornerColours do
		local cornerX, cornerZ = MapRules.conservatorySpawn(Map, corner.signX, corner.signZ, 0)
		local spawn = Instance.new("SpawnLocation")
		spawn.Name = "ConservatorySpawn"
		spawn.Anchored = true
		spawn.Neutral = true
		spawn.Duration = 0
		spawn.Size = Vector3.new(2, 0.2, 2)
		spawn.Position = Vector3.new(cornerX, GROUND + 0.1, cornerZ)
		spawn.Transparency = 1
		spawn.CanCollide = false
		spawn.CanQuery = false
		spawn.CanTouch = false
		spawn.Parent = house
	end
	local flagX, flagZ = c.flagCorner[1], c.flagCorner[2]
	local spawnX, spawnZ, faceX, faceZ = MapRules.conservatorySpawn(Map, flagX, flagZ, 0)

	-- Flag showing the build number, beside one corner's spawn spot.
	local poleX = spawnX + faceX * c.flagInset
	local z = spawnZ + faceZ * c.flagInset
	Util.part({
		Name = "FlagPole",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(Build.poleHeight, 0.4, 0.4),
		CFrame = CFrame.new(poleX, GROUND + Build.poleHeight / 2, z)
			* CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(230, 230, 230),
		Material = Enum.Material.Metal,
		Parent = house,
	})
	local flag = Util.part({
		Name = "BuildFlag",
		Size = Vector3.new(Build.flagWidth, Build.flagHeight, 0.2),
		Position = Vector3.new(
			poleX + Build.flagWidth / 2,
			GROUND + Build.poleHeight - Build.flagHeight / 2,
			z
		),
		Color = Color3.fromRGB(60, 140, 60),
		CanCollide = false,
		Parent = house,
	})
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.Parent = flag
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Text = `Build {Build.number}\n{Build.date}`
		label.TextScaled = true
		label.Font = Enum.Font.GothamBlack
		label.TextColor3 = Color3.new(1, 1, 1)
		label.Parent = gui
	end
end

-- A frame at ground point (x, z) whose X axis runs along (ax, az), tilted up
-- by `pitch` radians, and whose Y axis points (nearly) up.
local function alongFrame(position: Vector3, ax: number, az: number, pitch: number): CFrame
	local cos, sin = math.cos(pitch), math.sin(pitch)
	local xVector = Vector3.new(ax * cos, sin, az * cos)
	local yVector = Vector3.new(-ax * sin, cos, -az * sin)
	return CFrame.fromMatrix(position, xVector, yVector)
end

-- Direction of the river at (x, z), and the direction straight across it.
local function riverAxes(x: number, z: number): (number, number, number, number)
	local _, dx, dz = MapRules.closestOnLine(Map.River.centreLine, x, z)
	return dx, dz, -dz, dx
end

local function setTerrainWaterLook()
	local river = Map.River
	local terrain = workspace.Terrain
	terrain.WaterColor = Util.colour(river.waterColour)
	terrain.WaterTransparency = river.waterTransparency
	terrain.WaterReflectance = river.waterReflectance
	terrain.WaterWaveSize = river.waveSize
	terrain.WaterWaveSpeed = river.waveSpeed
end

local function buildRiver(parent: Instance)
	local river = Map.River
	local points = river.centreLine
	local terrain = workspace.Terrain
	local y = GROUND + river.depth / 2
	if river.terrainWater then
		setTerrainWaterLook()
	end
	for i = 1, #points do
		local px, pz = points[i][1], points[i][2]
		if river.terrainWater then
			-- Round joins between the straight pieces.
			terrain:FillCylinder(
				CFrame.new(px, y, pz),
				river.depth,
				river.width / 2,
				Enum.Material.Water
			)
		end
		if i < #points then
			local qx, qz = points[i + 1][1], points[i + 1][2]
			local length = math.sqrt((qx - px) ^ 2 + (qz - pz) ^ 2)
			local frame = alongFrame(
				Vector3.new((px + qx) / 2, y, (pz + qz) / 2),
				(qx - px) / length,
				(qz - pz) / length,
				0
			)
			if river.terrainWater then
				terrain:FillBlock(
					frame,
					Vector3.new(length, river.depth, river.width),
					Enum.Material.Water
				)
			else
				Util.part({
					Name = "River",
					Size = Vector3.new(length + river.width / 2, river.depth, river.width),
					CFrame = frame,
					Color = Util.colour(river.plainColour),
					Material = Enum.Material.Glass,
					Transparency = 0.3,
					CanCollide = false,
					CanQuery = false,
					Parent = parent,
				})
			end
		end
	end
end

-- Stone moon bridge: a steep arch of deck pieces with low walls each side.
local function buildMoonBridge(parent: Instance)
	local bridge = Map.MoonBridge
	ensureCollisionGroups()
	local model = Instance.new("Model")
	model.Name = "MoonBridge"
	model.Parent = parent
	local riverX, riverZ, ax, az = riverAxes(bridge.x, bridge.z)
	local step = bridge.span / bridge.segments
	local wallOffset = bridge.width / 2 - bridge.parapetThickness / 2
	for i = 0, bridge.segments - 1 do
		local from = -bridge.span / 2 + i * step
		local to = from + step
		local h0 = MapRules.moonBridgeHeight(Map, from)
		local h1 = MapRules.moonBridgeHeight(Map, to)
		local pitch = math.atan2(h1 - h0, step)
		local length = math.sqrt(step * step + (h1 - h0) ^ 2) + 0.2
		local middle = (from + to) / 2
		local surface =
			Vector3.new(bridge.x + ax * middle, GROUND + (h0 + h1) / 2, bridge.z + az * middle)
		local frame = alongFrame(surface, ax, az, pitch)
		local deck = Util.part({
			Name = "Deck",
			Size = Vector3.new(length, bridge.thickness, bridge.width),
			CFrame = frame * CFrame.new(0, -bridge.thickness / 2, 0),
			Color = Util.colour(bridge.colour),
			Material = Enum.Material.Cobblestone,
			Parent = model,
		})
		deck:SetAttribute("RaisedMaxLevel", 6)
		-- Invisible walls out from each side, up to just under the arch,
		-- that only big plants bump into.
		local under = math.min(h0, h1) - bridge.thickness - 0.2
		if under + bridge.barrierDepth > 1 then
			local reach = bridge.width / 2 + bridge.barrierGap
			for _, side in { -1, 1 } do
				local centre = Vector3.new(
					bridge.x + ax * middle + riverX * side * reach,
					GROUND + (under - bridge.barrierDepth) / 2,
					bridge.z + az * middle + riverZ * side * reach
				)
				Util.part({
					Name = "BridgeBarrier",
					Size = Vector3.new(step + 0.2, under + bridge.barrierDepth, 0.5),
					CFrame = alongFrame(centre, ax, az, 0),
					Transparency = 1,
					CanTouch = false,
					CollisionGroup = bridge.barrierGroup,
					Parent = model,
				})
			end
		end
		for _, side in { -1, 1 } do
			local offset = Vector3.new(riverX, 0, riverZ) * side * wallOffset
			Util.part({
				Name = "Parapet",
				Size = Vector3.new(length, bridge.parapetHeight, bridge.parapetThickness),
				CFrame = (frame + offset) * CFrame.new(0, bridge.parapetHeight / 2, 0),
				Color = Util.colour(bridge.parapetColour),
				Material = Enum.Material.Slate,
				Parent = model,
			})
		end
	end
end

-- A rope bridge: planks on a gentle sag between four posts, rope rails and
-- hangers. Planks and ropes carry `Sway`, and the model the bridge's
-- `swayTag`, so the client can rock them. `centre` is the middle of the
-- span at height 0, `along` a flat unit vector along it, `length` the plank
-- span, `endHeight` the deck height (world Y) at the ends. `posts` (four
-- flat points) default to the span's corners and stand from `postBase`
-- (world Y); `ramps` adds ramps down to the ground at each end.
local function ropeBridgeModel(options: {
	parent: Instance,
	centre: Vector3,
	along: Vector3,
	length: number,
	endHeight: number,
	sag: number,
	ramps: boolean,
	posts: { Vector3 }?,
	postBase: number,
	postDiameter: number?,
	postHeight: number?,
}): Model
	local bridge = Map.RopeBridge
	local model = Instance.new("Model")
	model.Name = "RopeBridge"
	local along, length = options.along, options.length
	local across = Vector3.new(-along.Z, 0, along.X)
	local function at(offset: number, height: number): Vector3
		return options.centre + along * offset + Vector3.yAxis * height
	end
	local function deckHeight(offset: number): number
		return MapRules.sagHeight(options.endHeight, options.sag, length, offset)
	end
	-- The deck swings like a cradle from a line high above it.
	local pivotHeight = options.endHeight + bridge.swayPivotHeight
	local pivot = CFrame.lookAt(at(0, pivotHeight), at(0, pivotHeight) + along)
	model:SetAttribute("SwayPivot", pivot)
	model:SetAttribute("SwayDegrees", MapRules.ropeBridgeSwayDegrees(Map))
	model:SetAttribute("SwaySeconds", bridge.swaySeconds)
	model:SetAttribute("SwayLength", length)

	local plankColour = Util.colour(bridge.plankColour)
	local pitchStep = bridge.plankLength + bridge.plankGap
	local count = math.floor(length / pitchStep)
	local first = -(count - 1) * pitchStep / 2
	for i = 0, count - 1 do
		local offset = first + i * pitchStep
		local top = deckHeight(offset)
		local plank = Util.part({
			Name = "Plank",
			Size = Vector3.new(bridge.plankLength, bridge.plankThickness, bridge.width),
			CFrame = alongFrame(at(offset, top - bridge.plankThickness / 2), along.X, along.Z, 0),
			Color = plankColour,
			Material = Enum.Material.WoodPlanks,
			Parent = model,
		})
		plank:SetAttribute("RaisedMaxLevel", 6)
		plank:SetAttribute("Sway", true)
		plank:SetAttribute("SwayBase", plank.CFrame)
	end
	if options.ramps then
		-- Ramps up from each bank.
		for _, direction in { -1, 1 } do
			local ramp = Instance.new("WedgePart")
			ramp.Name = "Ramp"
			ramp.Anchored = true
			ramp.Size = Vector3.new(bridge.width, options.endHeight - GROUND, bridge.rampLength)
			local foot = at(
				direction * (length / 2 + bridge.rampLength / 2),
				(options.endHeight + GROUND) / 2
			)
			-- A wedge is high at its back (+Z) and low at its front (-Z), so
			-- the front points away from the bridge.
			ramp.CFrame = CFrame.lookAt(foot, foot + along * direction)
			ramp.Color = plankColour
			ramp.Material = Enum.Material.WoodPlanks
			ramp:SetAttribute("RaisedMaxLevel", 6)
			ramp.Parent = model
		end
	end
	-- Posts (default: at the four corners).
	local postDiameter = options.postDiameter or bridge.postDiameter
	local postHeight = options.postHeight or bridge.postHeight
	local posts = options.posts
	if posts == nil then
		local postOffset = bridge.width / 2 + postDiameter / 2
		local corners = {}
		for _, direction in { -1, 1 } do
			for _, side in { -1, 1 } do
				table.insert(corners, at(direction * length / 2, 0) + across * side * postOffset)
			end
		end
		posts = corners
	end
	local postColour = Util.colour(bridge.postColour)
	for _, point in posts :: { Vector3 } do
		Util.part({
			Name = "Post",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(postHeight, postDiameter, postDiameter),
			CFrame = CFrame.new(point.X, options.postBase + postHeight / 2, point.Z)
				* CFrame.Angles(0, 0, math.rad(90)),
			Color = postColour,
			Material = Enum.Material.Wood,
			Parent = model,
		})
	end
	-- Rope rails along each side, following the sag, with hangers down to
	-- the planks.
	local ropeColour = Util.colour(bridge.ropeColour)
	local function rope(a: Vector3, b: Vector3, name: string)
		local ropeLength = (b - a).Magnitude
		local part = Util.part({
			Name = name,
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(ropeLength, bridge.ropeThickness, bridge.ropeThickness),
			CFrame = CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.rad(90), 0),
			Color = ropeColour,
			Material = Enum.Material.Fabric,
			CanCollide = false,
			CanQuery = false,
			Parent = model,
		})
		part:SetAttribute("Sway", true)
		part:SetAttribute("SwayBase", part.CFrame)
	end
	local pieces = math.max(1, math.round(length / bridge.ropePieceLength))
	for _, side in { -1, 1 } do
		local sideOffset = across * side * (bridge.width / 2)
		local previous: Vector3? = nil
		for i = 0, pieces do
			local offset = -length / 2 + i * length / pieces
			local deck = at(offset, deckHeight(offset)) + sideOffset
			local rail = deck + Vector3.yAxis * bridge.ropeHeight
			if previous then
				rope(previous, rail, "Rail")
			end
			if i > 0 and i < pieces then
				rope(deck, rail, "Hanger")
			end
			previous = rail
		end
	end
	CollectionService:AddTag(model, bridge.swayTag)
	model.Parent = options.parent
	-- The creak along the deck (build 26), outside the swaying model.
	local creak = Sounds.places.bridge
	local creaks = math.max(1, math.ceil(length / creak.spacing))
	for i = 1, creaks do
		local offset = ((i - 0.5) / creaks - 0.5) * length
		safePlaceSound(options.parent, creak, at(offset, deckHeight(offset) + 1))
	end
	return model
end

-- The swamp's rope bridge, from the marsh to the Hills, across the river.
local function buildRopeBridge(parent: Instance)
	local bridge = Map.RopeBridge
	local _, _, ax, az = riverAxes(bridge.x, bridge.z)
	ropeBridgeModel({
		parent = parent,
		centre = Vector3.new(bridge.x, 0, bridge.z),
		along = Vector3.new(ax, 0, az),
		length = bridge.length,
		endHeight = GROUND + bridge.endHeight,
		sag = bridge.sag,
		ramps = true,
		postBase = GROUND,
	})
end

-- Rock ford: rows of flat rocks across the river, touching so plants walk
-- over, plus a few small rocks around it.
local function buildFord(parent: Instance)
	local ford = Map.Ford
	local model = Instance.new("Model")
	model.Name = "Ford"
	model.Parent = parent
	local riverX, riverZ, ax, az = riverAxes(ford.x, ford.z)
	local function rock(x: number, z: number, size: number, top: number, name: string)
		local width = size * (0.85 + Util.random() * 0.3)
		local depth = size * (0.85 + Util.random() * 0.3)
		local height = top + 1
		local tilt = math.rad((Util.random() * 2 - 1) * ford.tiltDegrees)
		local part = Util.part({
			Name = name,
			Size = Vector3.new(width, height, depth),
			CFrame = CFrame.new(x, GROUND + top - height / 2, z)
				* CFrame.Angles(tilt, Util.random() * math.pi * 2, -tilt),
			Color = Util.colour(Util.pick(ford.colours)),
			Material = Enum.Material.Slate,
			Parent = model,
		})
		return part
	end
	for row = 0, ford.rows - 1 do
		local rowOffset = (row - (ford.rows - 1) / 2) * ford.spacing
		for i = 0, ford.rocksAcross - 1 do
			local acrossOffset = (i - (ford.rocksAcross - 1) / 2) * ford.spacing
			local isBank = i == 0 or i == ford.rocksAcross - 1
			local top = if isBank
				then ford.bankTop
				else ford.minTop + Util.random() * (ford.maxTop - ford.minTop)
			local size = ford.minSize + Util.random() * (ford.maxSize - ford.minSize)
			local jitter = ford.spacing * 0.15
			local x = ford.x
				+ ax * acrossOffset
				+ riverX * rowOffset
				+ (Util.random() * 2 - 1) * jitter
			local z = ford.z
				+ az * acrossOffset
				+ riverZ * rowOffset
				+ (Util.random() * 2 - 1) * jitter
			rock(x, z, size, top, "Rock"):SetAttribute("RaisedMaxLevel", 6)
		end
	end
	-- Splashes: white spray off the upstream side of some ford rocks. The
	-- river runs along (riverX, riverZ), so upstream is the other way.
	local upstreamRow = -(ford.rows - 1) / 2 * ford.spacing
	for i = 1, ford.splashRocks do
		local acrossOffset = ((i - 0.5) / ford.splashRocks - 0.5) * Map.River.width
		local spot = Util.part({
			Name = "Splash",
			Size = Vector3.new(1, 1, 1),
			Position = Vector3.new(
				ford.x + ax * acrossOffset + riverX * (upstreamRow - ford.minSize / 2),
				GROUND + Map.River.depth,
				ford.z + az * acrossOffset + riverZ * (upstreamRow - ford.minSize / 2)
			),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			Parent = model,
		})
		local spray = Instance.new("ParticleEmitter")
		spray.Texture = "rbxasset://textures/particles/smoke_main.dds"
		spray.Color = ColorSequence.new(Color3.new(1, 1, 1))
		spray.LightEmission = 0.3
		spray.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2),
			NumberSequenceKeypoint.new(1, 1),
		})
		spray.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, ford.splashSize * 0.4),
			NumberSequenceKeypoint.new(1, ford.splashSize),
		})
		spray.Rate = ford.splashRate
		spray.Lifetime = NumberRange.new(ford.splashLifetime * 0.6, ford.splashLifetime)
		spray.Speed = NumberRange.new(ford.splashSpeed * 0.6, ford.splashSpeed)
		spray.SpreadAngle = Vector2.new(35, 35)
		spray.Acceleration = Vector3.new(0, -workspace.Gravity * 0.15, 0)
		spray.EmissionDirection = Enum.NormalId.Top
		spray.Parent = spot
	end
	-- Loose rocks in the water either side.
	for _ = 1, ford.looseRocks do
		local side = if Util.random() < 0.5 then -1 else 1
		local alongRiver = side
			* (ford.rows * ford.spacing / 2 + 2 + Util.random() * (ford.looseSpread - 2))
		local acrossRiver = (Util.random() * 2 - 1) * Map.River.width / 2
		rock(
			ford.x + riverX * alongRiver + ax * acrossRiver,
			ford.z + riverZ * alongRiver + az * acrossRiver,
			ford.looseMinSize + Util.random() * (ford.looseMaxSize - ford.looseMinSize),
			Map.River.depth * (0.6 + Util.random() * 0.6),
			"LooseRock"
		)
	end
end

-- Path of separate pavers from the moon bridge to the gate.
local function buildPath(parent: Instance)
	local path = Map.Path
	local model = Instance.new("Model")
	model.Name = "Path"
	model.Parent = parent
	local step = path.paverSize + path.paverGap
	local perRow = math.floor((path.width + path.paverGap) / step)
	local first = -(perRow - 1) * step / 2
	for _, point in MapRules.pointsAlong(path.centreLine, step, step / 2) do
		local x, z, dx, dz = point[1], point[2], point[3], point[4]
		for i = 0, perRow - 1 do
			local offset = first + i * step
			local jitterA = (Util.random() * 2 - 1) * path.paverJitter
			local jitterB = (Util.random() * 2 - 1) * path.paverJitter
			local px = x - dz * offset + dx * jitterA + dz * jitterB
			local pz = z + dx * offset + dz * jitterA - dx * jitterB
			local turn = math.rad((Util.random() * 2 - 1) * path.paverTurnDegrees)
			local yaw = math.atan2(-dz, dx) + turn
			Util.part({
				Name = "Paver",
				Size = Vector3.new(path.paverSize, path.paverThickness, path.paverSize),
				CFrame = CFrame.new(px, GROUND + path.paverThickness / 2, pz)
					* CFrame.Angles(0, yaw, 0),
				Color = Util.colour(Util.pick(path.colours)),
				Material = (Enum.Material :: any)[path.paverMaterial],
				Parent = model,
			})
		end
	end
end

-- The marsh gate's big padlock (Map.Gate padlock settings): a brass body
-- with an iron shackle and keyhole, its middle at (x, y, z), its front
-- facing `facing` (1 or -1) along z. `solid` makes it collide. Used on
-- the marsh gate and the forest gate (build 21).
local function padlock(
	parent: Instance,
	x: number,
	y: number,
	z: number,
	facing: number,
	solid: boolean
)
	local gate = Map.Gate
	local size = gate.padlockSize
	local iron = Util.colour(gate.ironColour)
	local function piece(props: { [string]: any })
		props.Material = props.Material or Enum.Material.Metal
		props.CanCollide = solid
		props.CanQuery = solid
		props.CanTouch = false
		props.Parent = parent
		return Util.part(props)
	end
	piece({
		Name = "Padlock",
		Size = Vector3.new(size, size * 0.85, size * 0.35),
		Position = Vector3.new(x, y, z),
		Color = Util.colour(gate.padlockColour),
	})
	-- Shackle: two legs and a rounded top.
	local legHeight = size * 0.45
	local legGap = size * 0.32
	for _, side in { -1, 1 } do
		piece({
			Name = "Shackle",
			Size = Vector3.new(size * 0.13, legHeight, size * 0.13),
			Position = Vector3.new(x + side * legGap, y + size * 0.42 + legHeight / 2, z),
			Color = iron,
		})
	end
	piece({
		Name = "Shackle",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(size * 0.13, legGap * 2 + size * 0.13, legGap * 2 + size * 0.13),
		CFrame = CFrame.new(x, y + size * 0.42 + legHeight, z) * CFrame.Angles(0, math.rad(90), 0),
		Color = iron,
	})
	piece({
		Name = "Keyhole",
		Size = Vector3.new(size * 0.12, size * 0.3, 0.1),
		Position = Vector3.new(x, y - size * 0.1, z + facing * size * 0.18),
		Color = iron,
		Material = Enum.Material.SmoothPlastic,
	})
end

-- Decorative iron gate in the top wall: cream pillars with lamps, a small
-- side gate and a big double gate with an arched top rail and spear tips.
local function buildGate(parent: Instance)
	local gate = Map.Gate
	local model = Instance.new("Model")
	model.Name = "Gate"
	model.Parent = parent
	local wallZ = -Map.halfSize + gate.pillarSize / 2
	local iron = Util.colour(gate.ironColour)
	local cream = Util.colour(gate.pillarColour)
	local left = gate.x - gate.width / 2
	local pillar = gate.pillarSize
	local bigWidth = gate.width - 2 * gate.sideGateWidth - 4 * pillar

	local function block(
		name: string,
		size: Vector3,
		position: Vector3,
		colour: Color3,
		material: Enum.Material
	)
		return Util.part({
			Name = name,
			Size = size,
			Position = position,
			Color = colour,
			Material = material,
			Parent = model,
		})
	end

	local function lamp(x: number)
		local top = GROUND + gate.pillarHeight + 0.6
		block(
			"LampBase",
			Vector3.new(1, 0.4, 1),
			Vector3.new(x, top + 0.2, wallZ),
			iron,
			Enum.Material.Metal
		)
		local glass = block(
			"Lamp",
			Vector3.new(0.9, 1.3, 0.9),
			Vector3.new(x, top + 1.05, wallZ),
			Util.colour(gate.lampColour),
			Enum.Material.Neon
		)
		glass.CanCollide = false
		local light = Instance.new("PointLight")
		light.Color = Util.colour(gate.lampColour)
		light.Brightness = gate.lampBrightness
		light.Range = gate.lampRange
		light.Parent = glass
		block(
			"LampCap",
			Vector3.new(1.2, 0.3, 1.2),
			Vector3.new(x, top + 1.85, wallZ),
			iron,
			Enum.Material.Metal
		)
	end

	-- Pillars at both ends and either side of the big gate.
	local pillarXs = {
		left + pillar / 2,
		left + pillar + gate.sideGateWidth + pillar / 2,
		left + gate.width - pillar - gate.sideGateWidth - pillar / 2,
		left + gate.width - pillar / 2,
	}
	for _, x in pillarXs do
		block(
			"Pillar",
			Vector3.new(pillar, gate.pillarHeight, pillar),
			Vector3.new(x, GROUND + gate.pillarHeight / 2, wallZ),
			cream,
			Enum.Material.Plaster
		)
		block(
			"PillarCap",
			Vector3.new(pillar + 0.6, 0.6, pillar + 0.6),
			Vector3.new(x, GROUND + gate.pillarHeight + 0.3, wallZ),
			cream,
			Enum.Material.Plaster
		)
		lamp(x)
	end

	-- One iron panel from x0 to x1, with a top rail that arches by `rise`.
	local function panel(x0: number, x1: number, topHeight: number, rise: number)
		local width = x1 - x0
		local function topAt(x: number): number
			local share = (x - (x0 + x1) / 2) / (width / 2)
			return topHeight + rise * (1 - share * share)
		end
		local t = gate.barThickness
		-- Lattice at the bottom, and the bottom and middle rails.
		block(
			"Lattice",
			Vector3.new(width, 1.8, 0.15),
			Vector3.new((x0 + x1) / 2, GROUND + 1.4, wallZ),
			iron,
			Enum.Material.DiamondPlate
		)
		for _, height in { 0.5, 2.3, topHeight - 1.5 } do
			block(
				"Rail",
				Vector3.new(width, t * 1.5, t * 1.5),
				Vector3.new((x0 + x1) / 2, GROUND + height, wallZ),
				iron,
				Enum.Material.Metal
			)
		end
		-- Arched top rail in short pieces.
		local pieces = 8
		for i = 0, pieces - 1 do
			local a = x0 + i * width / pieces
			local b = a + width / pieces
			local ya, yb = GROUND + topAt(a), GROUND + topAt(b)
			local from, to = Vector3.new(a, ya, wallZ), Vector3.new(b, yb, wallZ)
			Util.part({
				Name = "TopRail",
				Size = Vector3.new((to - from).Magnitude + 0.1, t * 1.5, t * 1.5),
				CFrame = CFrame.lookAt((from + to) / 2, to) * CFrame.Angles(0, math.rad(90), 0),
				Color = iron,
				Material = Enum.Material.Metal,
				Parent = model,
			})
		end
		-- Upright bars with spear tips above the top rail.
		local count = math.max(1, math.floor(width / gate.barSpacing))
		for i = 0, count do
			local x = x0 + i * width / count
			local height = topAt(x) + 0.8
			block(
				"Bar",
				Vector3.new(t, height, t),
				Vector3.new(x, GROUND + height / 2, wallZ),
				iron,
				Enum.Material.Metal
			)
			Util.part({
				Name = "Spike",
				Size = Vector3.new(0.5, 0.5, 0.2),
				CFrame = CFrame.new(x, GROUND + height + 0.15, wallZ)
					* CFrame.Angles(0, 0, math.rad(45)),
				Color = iron,
				Material = Enum.Material.Metal,
				Parent = model,
			})
		end
	end

	local sideX0 = left + pillar
	panel(sideX0, sideX0 + gate.sideGateWidth, gate.height - 2, 0)
	local rightX1 = left + gate.width - pillar
	panel(rightX1 - gate.sideGateWidth, rightX1, gate.height - 2, 0)
	local bigX0 = sideX0 + gate.sideGateWidth + pillar
	local half = bigWidth / 2
	-- Two leaves meeting at a thicker post, arched like the photo.
	panel(bigX0, bigX0 + half, gate.height - gate.archRise, gate.archRise)
	panel(bigX0 + half, bigX0 + bigWidth, gate.height - gate.archRise, gate.archRise)
	block(
		"MiddlePost",
		Vector3.new(0.8, gate.height, 0.8),
		Vector3.new(bigX0 + half, GROUND + gate.height / 2, wallZ),
		iron,
		Enum.Material.Metal
	)

	-- Big padlock on the middle post, facing into the map.
	padlock(model, bigX0 + half, GROUND + gate.padlockHeight, wallZ + 0.8, 1, true)
end

-- Loose (dry) stone wall: a dark core with irregular stones on the inner
-- face and along the top.
local function buildStoneWall(parent: Instance)
	local wall = Map.StoneWall
	local model = Instance.new("Model")
	model.Name = "StoneWall"
	model.Parent = parent
	local function stoneColour(): Color3
		return Util.colour(Util.pick(wall.colours))
	end
	for _, run in wall.runs do
		local x0, z0, x1, z1 = run[1], run[2], run[3], run[4]
		local length = math.sqrt((x1 - x0) ^ 2 + (z1 - z0) ^ 2)
		local dx, dz = (x1 - x0) / length, (z1 - z0) / length
		-- Inward is towards the map centre.
		local nx, nz = -dz, dx
		local midX, midZ = (x0 + x1) / 2, (z0 + z1) / 2
		if nx * -midX + nz * -midZ < 0 then
			nx, nz = -nx, -nz
		end
		local frame = CFrame.fromMatrix(
			Vector3.new(midX, GROUND, midZ),
			Vector3.new(dx, 0, dz),
			Vector3.yAxis
		)
		local inward = Vector3.new(nx, 0, nz)
		-- Which local Z side faces inward.
		local faceSign = if frame.LookVector:Dot(inward) < 0 then 1 else -1
		Util.part({
			Name = "WallCore",
			Size = Vector3.new(length, wall.height - 0.4, wall.thickness - 0.6),
			CFrame = frame * CFrame.new(0, (wall.height - 0.4) / 2, 0),
			Color = Util.colour(wall.coreColour),
			Material = Enum.Material.Slate,
			Parent = model,
		})
		-- Face stones, course by course.
		local y = 0
		while y < wall.height - 0.6 do
			local course = wall.minStoneHeight
				+ Util.random() * (wall.maxStoneHeight - wall.minStoneHeight)
			course = math.min(course, wall.height - y)
			local along = -length / 2 + Util.random() * wall.minStoneLength * 0.5
			while along < length / 2 do
				local stone = wall.minStoneLength
					+ Util.random() * (wall.maxStoneLength - wall.minStoneLength)
				stone = math.min(stone, length / 2 - along)
				if stone > 0.6 then
					local depthOut = 0.4 + Util.random() * 0.4
					Util.part({
						Name = "Stone",
						Size = Vector3.new(stone - 0.15, course - 0.12, 1.2),
						CFrame = frame * CFrame.new(
							along + stone / 2,
							y + course / 2,
							faceSign * (wall.thickness / 2 - 0.6 + depthOut * 0.5)
						) * CFrame.Angles(
							math.rad((Util.random() * 2 - 1) * 3),
							math.rad((Util.random() * 2 - 1) * 4),
							math.rad((Util.random() * 2 - 1) * 3)
						),
						Color = stoneColour(),
						Material = Enum.Material.Slate,
						Parent = model,
					})
				end
				along += stone
			end
			y += course
		end
		-- Capstones along the top.
		local along = -length / 2
		while along < length / 2 do
			local stone = wall.minStoneLength
				+ Util.random() * (wall.maxStoneLength - wall.minStoneLength)
			stone = math.min(stone, length / 2 - along)
			if stone > 0.6 then
				Util.part({
					Name = "Capstone",
					Size = Vector3.new(stone - 0.1, 0.7, wall.thickness),
					CFrame = frame
						* CFrame.new(along + stone / 2, wall.height - 0.2, 0)
						* CFrame.Angles(
							0,
							math.rad((Util.random() * 2 - 1) * 4),
							math.rad((Util.random() * 2 - 1) * 3)
						),
					Color = stoneColour(),
					Material = Enum.Material.Slate,
					Parent = model,
				})
			end
			along += stone
		end
	end
end

-- Marsh mud: strips that follow the outline, so the marsh has the right
-- shape without one part per stud.
-- One reed standing at (x, z), sometimes with a cattail near its top.
local function reed(parent: Instance, x: number, z: number)
	local marsh = Map.Marsh
	local height = 3.5 + Util.random() * 3
	local lean = CFrame.Angles(
		math.rad((Util.random() * 2 - 1) * 8),
		0,
		math.rad((Util.random() * 2 - 1) * 8)
	)
	local base = CFrame.new(x, GROUND, z) * lean
	Util.part({
		Name = "Reed",
		Size = Vector3.new(0.25, height, 0.25),
		CFrame = base * CFrame.new(0, height / 2, 0),
		Color = Util.colour(marsh.reedColour),
		Material = Enum.Material.Grass,
		CanCollide = false,
		CanQuery = false,
		Parent = parent,
	})
	if Util.random() < 0.5 then
		Util.part({
			Name = "Cattail",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(1.3, 0.55, 0.55),
			CFrame = base * CFrame.new(0, height - 0.8, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Util.colour(marsh.cattailColour),
			Material = Enum.Material.Fabric,
			CanCollide = false,
			CanQuery = false,
			Parent = parent,
		})
	end
end

-- A clump of 4 to 7 reeds round (x, z), or `count` reeds if it isn't 0.
local function reedClump(parent: Instance, x: number, z: number, count: number)
	if count == 1 then
		reed(parent, x, z)
		return
	end
	for _ = 1, if count > 0 then count else Util.roll(4, 7) do
		reed(parent, x + (Util.random() * 2 - 1) * 1.5, z + (Util.random() * 2 - 1) * 1.5)
	end
end

local function buildMarsh(parent: Instance)
	local marsh = Map.Marsh
	local model = Instance.new("Model")
	model.Name = "Marsh"
	model.Parent = parent
	local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	for _, point in marsh.outline do
		minX, maxX = math.min(minX, point[1]), math.max(maxX, point[1])
		minZ, maxZ = math.min(minZ, point[2]), math.max(maxZ, point[2])
	end
	local row = marsh.stripWidth
	local z = minZ + row / 2
	while z < maxZ do
		local runStart: number? = nil
		local x = minX
		while x <= maxX + 1 do
			local inside = x <= maxX and MapRules.inMarsh(Map, x, z)
			if inside and runStart == nil then
				runStart = x
			elseif not inside and runStart ~= nil then
				-- Plants stand on it, not on the ground under it.
				local mud = Util.part({
					Name = "Mud",
					Size = Vector3.new(x - runStart, 0.2, row),
					Position = Vector3.new((x + runStart) / 2, GROUND + 0.1, z),
					Color = Util.colour(marsh.colour),
					Material = Enum.Material.Mud,
					Parent = model,
				})
				mud:SetAttribute("StepGround", true)
				runStart = nil
			end
			x += 1
		end
		z += row
	end
	-- Reed clumps with cattails, away from the lily pads.
	local placed, tries = 0, 0
	while placed < marsh.reedClumps and tries < marsh.reedClumps * 20 do
		tries += 1
		local cx = minX + Util.random() * (maxX - minX)
		local cz = minZ + Util.random() * (maxZ - minZ)
		local clear = MapRules.inMarsh(Map, cx, cz)
		for _, pad in Map.LilyPads.positions do
			if (pad[1] - cx) ^ 2 + (pad[2] - cz) ^ 2 < (Map.LilyPads.size * 1.5) ^ 2 then
				clear = false
			end
		end
		if clear then
			placed += 1
			reedClump(model, cx, cz, 0)
		end
	end
end

-- One lily pad shape with the classic wedge cut, made once and cloned.
-- Falls back to a plain disc if the cut fails.
local function lilyPadShape(parent: Instance, size: number, colour: Color3): BasePart
	local pads = Map.LilyPads
	local disc = Util.part({
		Parent = parent,
		Name = "LilyPad",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(pads.thickness, size, size),
		CFrame = CFrame.Angles(0, 0, math.rad(90)),
		Color = colour,
		Material = Enum.Material.SmoothPlastic,
	})
	-- Two flat wedges back to back make the V, with its point at the middle.
	local radial = Vector3.xAxis
	local length = size / 2 + 1
	local spread = length * math.tan(math.rad(pads.notchDegrees / 2))
	local cutters = {}
	for _, side in { 1, -1 } do
		local xVector = Vector3.yAxis * side
		local yVector = Vector3.zAxis * side
		local wedge = Instance.new("WedgePart")
		wedge.Anchored = true
		wedge.Size = Vector3.new(pads.thickness + 1, spread, length)
		wedge.CFrame =
			CFrame.fromMatrix(yVector * spread / 2 + radial * length / 2, xVector, yVector, radial)
		wedge.Parent = parent
		table.insert(cutters, wedge)
	end
	local ok, result = pcall(function()
		return disc:SubtractAsync(cutters)
	end)
	for _, cutter in cutters do
		cutter:Destroy()
	end
	if ok and result then
		disc:Destroy()
		result.Name = "LilyPad"
		result.Anchored = true
		result.UsePartColor = true
		result.Color = colour
		result.Parent = nil
		return result
	end
	disc.Parent = nil
	return disc
end

-- A white water lily (decoration only): two rings of pointed petals
-- opening upwards round a yellow middle. `base` is the pad's top surface.
local function waterLily(parent: Instance, base: CFrame)
	local pads = Map.LilyPads
	local white = Util.colour(pads.petalColour)
	local tip = Util.colour(pads.petalTipColour)
	local spot = base * CFrame.Angles(0, Util.random() * math.pi * 2, 0)
	local rings = {
		{ count = 8, length = 1.5, width = 0.6, lean = 30, turn = 0, colour = tip },
		{ count = 8, length = 1.2, width = 0.5, lean = 55, turn = 22.5, colour = white },
	}
	for _, ring in rings do
		for i = 0, ring.count - 1 do
			local angle = math.rad(i * 360 / ring.count + ring.turn)
			-- Each petal starts at the middle, points outwards and leans up.
			local petalFrame = spot
				* CFrame.Angles(0, angle, 0)
				* CFrame.Angles(0, 0, math.rad(ring.lean))
				* CFrame.new(ring.length / 2, 0.1, 0)
			local petal = Util.part({
				Name = "Petal",
				Size = Vector3.new(ring.length, 0.12, ring.width),
				CFrame = petalFrame,
				Color = ring.colour,
				Material = Enum.Material.SmoothPlastic,
				CanCollide = false,
				CanQuery = false,
				CastShadow = false,
				Parent = parent,
			})
			-- Pointed tip: a small turned square at the outer end.
			Util.part({
				Name = "PetalTip",
				Size = Vector3.new(ring.width * 0.7, 0.12, ring.width * 0.7),
				CFrame = petal.CFrame
					* CFrame.new(ring.length / 2, 0, 0)
					* CFrame.Angles(0, math.rad(45), 0),
				Color = ring.colour,
				Material = Enum.Material.SmoothPlastic,
				CanCollide = false,
				CanQuery = false,
				CastShadow = false,
				Parent = parent,
			})
		end
	end
	Util.part({
		Name = "LilyMiddle",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.5, 0.8, 0.8),
		CFrame = spot * CFrame.new(0, 0.35, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Util.colour(pads.flowerCentreColour),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		CanQuery = false,
		Parent = parent,
	})
end

local function buildLilyPads(parent: Instance)
	local pads = Map.LilyPads
	local model = Instance.new("Model")
	model.Name = "LilyPads"
	model.Parent = parent
	-- The shapes are made at the world origin; their frames there say how to
	-- place a copy at each pad (the cut may change the part's own frame).
	local padShape = lilyPadShape(model, pads.size, Util.colour(pads.colour))
	local rimShape = lilyPadShape(model, pads.size + 0.5, Util.colour(pads.rimColour))
	local padFrame, rimFrame = padShape.CFrame, rimShape.CFrame
	local layout = MapRules.lilyPadLayout(Map)
	for index, position in layout do
		local scale = 1 + (Util.random() * 2 - 1) * pads.sizeVariation
		local turn = CFrame.Angles(0, Util.random() * math.pi * 2, 0)
		local top = GROUND + pads.thickness + 0.2
		local centre = CFrame.new(position[1], top - pads.thickness / 2, position[2]) * turn

		local rim = rimShape:Clone()
		rim.Name = "LilyPadRim"
		rim.Size *= scale
		rim.CFrame = centre * CFrame.new(0, -0.15, 0) * rimFrame
		rim.CanCollide = false
		rim.CanQuery = false
		rim.Parent = model

		local pad = padShape:Clone()
		pad.Size *= scale
		pad.CFrame = centre * padFrame
		pad:SetAttribute("LilyPad", true)
		pad:SetAttribute("RaisedMaxLevel", 6)
		pad.Parent = model

		-- White water lilies by the first pads (the guide positions), on the
		-- water beside the pad.
		if index <= pads.lilyFlowers then
			local x, z = MapRules.lilyFlowerSpot(Map, layout, index, pads.size / 2 * scale)
			waterLily(model, CFrame.new(x, GROUND + 0.2, z))
		end
	end
	padShape:Destroy()
	rimShape:Destroy()
end

-- The grass clump every hiding grass clump is copied from: Wylie's own
-- copy in ServerStorage if there is one, otherwise made from the mesh id.
-- nil (with a warning) if neither works.
local clumpTemplate: MeshPart? = nil
local function grassClumpTemplate(): MeshPart?
	if clumpTemplate then
		return clumpTemplate
	end
	local grass = Map.HidingGrass
	local saved = ServerStorage:FindFirstChild(grass.clumpTemplateName)
	if saved and saved:IsA("MeshPart") then
		clumpTemplate = saved:Clone()
	else
		local ok, made = pcall(function()
			return AssetService:CreateMeshPartAsync(grass.clumpMeshId)
		end)
		if ok and made then
			clumpTemplate = made
		else
			warn(
				"[MapBuilder] Couldn't make the grass mesh; drag assets/grass.rbxm into ServerStorage:",
				made
			)
			return nil
		end
	end
	local template = clumpTemplate :: MeshPart
	template.Anchored = true
	template.CanCollide = false
	template.CanQuery = false
	template.CanTouch = false
	template.CastShadow = false
	template.Material = Enum.Material.SmoothPlastic
	template.TextureID = ""
	return template
end

-- One grass clump standing at (x, z): a copy of the grass mesh, turned any
-- way, sized and coloured at random. It keeps its foot in a `BladeBase`
-- attribute so clients can wave it.
local function grassClump(
	parent: Instance,
	x: number,
	z: number,
	sizeScale: number?,
	exactHeight: number?
)
	local template = grassClumpTemplate()
	if template == nil then
		return
	end
	local grass = Map.HidingGrass
	local shape = grass.clumpShape
	local height = exactHeight
		or grass.height
			* Util.between(grass.sizeRange[1], grass.sizeRange[2])
			* (sizeScale or 1)
	local scale = height / shape[2]
	local base = CFrame.new(x, GROUND + grass.clumpLift, z)
		* CFrame.Angles(0, Util.random() * math.pi * 2, 0)
	local clump = template:Clone()
	clump.Name = "GrassClump"
	clump.Color = Util.colour(Util.pick(grass.bladeColours))
	clump.Size = Vector3.new(shape[1], shape[2], shape[3]) * scale
	clump.CFrame = base * CFrame.new(0, height / 2 - grass.clumpSunk, 0)
	clump:SetAttribute("BladeBase", base)
	clump.Parent = parent
end

-- The height of the terrain grass surface at (x, z), found with a ray
-- down onto the terrain (the flat ground plus `clumpLift` if it misses).
local function grassSurfaceY(x: number, z: number): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	local hit = workspace:Raycast(Vector3.new(x, GROUND + 50, z), Vector3.new(0, -100, 0), params)
	return if hit then hit.Position.Y else GROUND + Map.HidingGrass.clumpLift
end

-- Fills a hiding grass `circle` with grass clumps, with a soft shadow
-- round its edge.
local function fillGrassCircle(parent: Instance, circle: any)
	local grass = Map.HidingGrass
	local colour = Util.colour(grass.shadowColour)
	local surface = grassSurfaceY(circle.x, circle.z)
	for ring = 1, grass.shadowRings do
		local radius = circle.radius + grass.shadowReach * ring / grass.shadowRings
		Util.part({
			Name = "GrassShadow",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.1, radius * 2, radius * 2),
			CFrame = CFrame.new(
				circle.x,
				surface + grass.shadowLift + 0.02 * (grass.shadowRings - ring),
				circle.z
			) * CFrame.Angles(0, 0, math.rad(90)),
			Color = colour,
			Material = Enum.Material.SmoothPlastic,
			Transparency = grass.shadowTransparency,
			CastShadow = false,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			Parent = parent,
		})
	end
	for _, spot in MapRules.grassClumpSpots(Map, circle, Util.random) do
		grassClump(parent, spot[1], spot[2])
	end
end

-- Hiding grass: circles filled with grass clumps, tall enough
-- to hide a level 3 plant. Nothing in it blocks clicks or movement.
local function buildHidingGrass(parent: Instance)
	local grass = Map.HidingGrass
	local model = Instance.new("Model")
	model.Name = "HidingGrass"
	model.Parent = parent
	for _, circle in grass.circles do
		fillGrassCircle(model, circle)
	end
end

-- The River quarter: river, crossings and marsh go in `River` (walkable, so
-- the ground ray sees them); path, gate, grass and reeds go in `RiverDecor`.
-- Grass terrain over the River quarter's ground, in rows of 4 stud cells
-- (the terrain cell size). None next to the safe field (it has its own
-- grass) or under the path (terrain grass blades would poke through).
-- Terrain grass (Map.River's ground material and colour) over one
-- quarter's ground, `signX`, `signZ` saying which, on each cell where
-- `grassy(x, z)` says so, and never in the safe field.
local function grassGround(signX: number, signZ: number, grassy: (number, number) -> boolean)
	local river = Map.River
	local terrain = workspace.Terrain
	local material = (Enum.Material :: any)[river.groundMaterial]
	terrain:SetMaterialColor(material, Util.colour(river.groundColour))
	local cell = Map.Hills.terrainCell
	local count = math.ceil(Map.halfSize / cell)
	local fieldClear = Map.Field.radius + cell
	for j = 1, count do
		local z = signZ * (j - 0.5) * cell
		local start = nil
		for i = 1, count + 1 do
			local x = signX * (i - 0.5) * cell
			local fill = i <= count and x * x + z * z > fieldClear * fieldClear and grassy(x, z)
			if fill and start == nil then
				start = i
			elseif not fill and start ~= nil then
				local x0, x1 = signX * (start - 1) * cell, signX * (i - 1) * cell
				terrain:FillBlock(
					CFrame.new((x0 + x1) / 2, GROUND - cell / 2, z),
					Vector3.new(math.abs(x0 - x1), cell, cell),
					material
				)
				start = nil
			end
		end
	end
end

-- The River quarter's ground away from the marsh: terrain grass, except
-- under the path and near the river, marsh and hiding grass.
local function riverGround()
	grassGround(-1, -1, function(x, z)
		return not MapRules.onPath(Map, x, z) and not MapRules.keepGrassGroundOff(Map, x, z)
	end)
end

-- Reed clumps and single reeds along both river banks.
local function buildRiverReeds(parent: Instance)
	local model = Instance.new("Model")
	model.Name = "RiverReeds"
	model.Parent = parent
	for _, spot in MapRules.riverReedSpots(Map) do
		reedClump(model, spot[1], spot[2], spot[3])
	end
end

-- One gaslight with its base at (x, z): a black iron post with a fluted
-- base and a crossbar, and a glass lantern with a glowing flame inside.
-- With `postHeight` it is a lamp for a pillar top instead: just a short
-- iron post and the lantern, standing on height `floor`.
local function pathLight(
	parent: Instance,
	x: number,
	z: number,
	floor: number?,
	postHeight: number?
)
	local lights = Map.PathLights
	local y0 = GROUND + (floor or 0)
	local iron = Util.colour(lights.ironColour)
	local model = Instance.new("Model")
	model.Name = "PathLight"
	model.Parent = parent
	local function piece(name: string, size: Vector3, y: number, props: { [string]: any }?)
		local part = Util.part({
			Name = name,
			Size = size,
			CFrame = CFrame.new(x, y0 + y, z),
			Color = iron,
			Material = Enum.Material.Metal,
			Parent = model,
		})
		for key, value in props or {} do
			(part :: any)[key] = value
		end
		return part
	end
	local function upright(name: string, diameter: number, height: number, y: number)
		local part = piece(name, Vector3.new(height, diameter, diameter), y + height / 2)
		part.Shape = Enum.PartType.Cylinder
		part.CFrame = CFrame.new(x, y0 + y + height / 2, z) * CFrame.Angles(0, 0, math.rad(90))
		return part
	end
	local base, post = lights.baseDiameter, lights.postDiameter
	local bottom = lights.lanternBottom
	if postHeight then
		bottom = postHeight
		upright("Post", post, bottom, 0)
	else
		upright("Foot", base * 1.15, 0.4, 0)
		upright("Base", base, lights.baseHeight, 0.4)
		upright("BaseRing", base * 1.1, 0.3, 0.4 + lights.baseHeight)
		local postBottom = 0.7 + lights.baseHeight
		upright("Post", post, bottom - postBottom, postBottom)
		upright("Collar", post * 1.5, 0.3, lights.crossbarHeight - 0.8)
		piece("Crossbar", Vector3.new(lights.crossbarLength, 0.2, 0.2), lights.crossbarHeight)
	end
	local top = bottom + lights.height - lights.lanternBottom
	-- Lantern: a tray, glass sides with black corner posts, and a roof.
	local size, tall = lights.lanternSize, lights.lanternHeight
	piece("LanternTray", Vector3.new(size * 0.8, 0.25, size * 0.8), bottom + 0.125)
	piece("Glass", Vector3.new(size, tall, size), bottom + 0.25 + tall / 2, {
		Color = Util.colour(lights.glassColour),
		Material = Enum.Material.Glass,
		Transparency = lights.glassTransparency,
		CanCollide = false,
	})
	for _, corner in { { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } } do
		local part = piece("LanternFrame", Vector3.new(0.12, tall, 0.12), bottom + 0.25 + tall / 2)
		part.CFrame = CFrame.new(
			x + corner[1] * size / 2,
			y0 + bottom + 0.25 + tall / 2,
			z + corner[2] * size / 2
		)
	end
	local flame = piece("Flame", Vector3.new(0.5, 0.7, 0.5), bottom + 0.25 + tall * 0.45, {
		Color = Util.colour(lights.flameColour),
		Material = Enum.Material.Neon,
		CanCollide = false,
		CastShadow = false,
	})
	local light = Instance.new("PointLight")
	light.Color = Util.colour(lights.flameColour)
	light.Brightness = lights.lightBrightness
	light.Range = lights.lightRange
	light.Shadows = false
	light.Parent = flame
	local roofY = bottom + 0.25 + tall
	piece("Roof", Vector3.new(size * 1.3, 0.25, size * 1.3), roofY + 0.125)
	piece("RoofTop", Vector3.new(size * 0.8, 0.35, size * 0.8), roofY + 0.425)
	local finial = top - (roofY + 0.6)
	upright("FinialStem", 0.2, finial * 0.6, roofY + 0.6)
	local ball = piece("Finial", Vector3.new(0.4, 0.4, 0.4), top - 0.2)
	ball.Shape = Enum.PartType.Ball
end

-- Four short stone towers at the moon bridge's ends, one either side of
-- the deck, each with a gas lamp on top (build 15B).
local function buildBridgeTowers(parent: Instance)
	local bridge = Map.MoonBridge
	local towers = bridge.towers
	local model = Instance.new("Model")
	model.Name = "BridgeTowers"
	model.Parent = parent
	local riverX, riverZ, ax, az = riverAxes(bridge.x, bridge.z)
	local along = bridge.span / 2 - towers.size / 2
	local across = bridge.width / 2 + towers.size / 2
	for _, endSide in { -1, 1 } do
		for _, side in { -1, 1 } do
			local x = bridge.x + ax * along * endSide + riverX * across * side
			local z = bridge.z + az * along * endSide + riverZ * across * side
			local middle = Vector3.new(x, GROUND + towers.height / 2, z)
			Util.part({
				Name = "BridgeTower",
				Size = Vector3.new(towers.size, towers.height, towers.size),
				CFrame = CFrame.lookAt(middle, middle + Vector3.new(ax, 0, az)),
				Color = Util.colour(bridge.parapetColour),
				Material = Enum.Material.Slate,
				Parent = model,
			})
			pathLight(model, x, z, towers.height, towers.lampPost)
		end
	end
end

local function buildPathLights(parent: Instance)
	local model = Instance.new("Model")
	model.Name = "PathLights"
	model.Parent = parent
	for _, spot in MapRules.pathLightSpots(Map) do
		pathLight(model, spot[1], spot[2])
	end
end

-- Runs one part of the map build. If it fails, the error goes to Output
-- (with "[MapBuilder] <name> failed") and the rest of the map still gets
-- built (build 26A: one failure used to stop everything after it).
local function buildStep(name: string, build: () -> ())
	local ok, err = xpcall(build, debug.traceback)
	if not ok then
		warn(`[MapBuilder] {name} failed, the rest of the map carries on: {err}`)
	end
end

local function buildRiverQuarter()
	local wet = Instance.new("Folder")
	wet.Name = "River"
	wet.Parent = folder
	local decor = Instance.new("Folder")
	decor.Name = "RiverDecor"
	decor.Parent = folder
	buildStep("riverGround", riverGround)
	buildStep("buildRiver", function()
		buildRiver(wet)
	end)
	-- The river's sound, at points along its middle (build 26).
	buildStep("river sound", function()
		local flow = Sounds.places.river
		for _, spot in MapRules.pointsAlong(Map.River.centreLine, flow.spacing, flow.spacing / 2) do
			safePlaceSound(wet, flow, Vector3.new(spot[1], GROUND + Map.River.depth, spot[2]))
		end
	end)
	for _, part in
		{
			{ "buildMoonBridge", buildMoonBridge, wet },
			{ "buildBridgeTowers", buildBridgeTowers, wet },
			{ "buildRopeBridge", buildRopeBridge, wet },
			{ "buildFord", buildFord, wet },
			{ "buildLilyPads", buildLilyPads, wet },
			{ "buildMarsh", buildMarsh, decor },
			{ "buildPath", buildPath, decor },
			{ "buildPathLights", buildPathLights, decor },
			{ "buildRiverReeds", buildRiverReeds, decor },
			{ "buildGate", buildGate, decor },
			{ "buildStoneWall", buildStoneWall, decor },
			{ "buildHidingGrass", buildHidingGrass, decor },
		}
	do
		buildStep(part[1], function()
			part[2](part[3])
		end)
	end
end

-- Hills quarter ------------------------------------------------------------
-- Terrain for the slate ground and the rock of the rises, from the traced
-- outlines in Config/HillsShape; parts for the arched tunnel roofs, the
-- leaning cliff slabs, ramps, the bottom left hill and the edge cliff wall.

local RISE_MATERIALS = { Enum.Material.Sandstone, Enum.Material.Rock, Enum.Material.Basalt }

local function variedColour(rgb: { number }, amount: number): Color3
	local shift = (Util.random() * 2 - 1) * amount
	return Color3.fromRGB(
		math.clamp(rgb[1] + shift, 0, 255),
		math.clamp(rgb[2] + shift, 0, 255),
		math.clamp(rgb[3] + shift, 0, 255)
	)
end

local function inHillsQuarter(x: number, z: number): boolean
	local limit = Map.halfSize - 1
	return x > 1 and x < limit and z < -1 and z > -limit and not MapRules.inField(Map, x, z)
end

local function hasRock(entry: { number }): boolean
	return entry[2] > 0
end

-- A ray onto the built Hills, for setting things on the real surface. It
-- hits everything except the Hills decor (set by buildHills). An Include
-- list with the terrain in it missed the terrain in Studio (build 11), so
-- this leaves things out instead.
local surfaceParams = RaycastParams.new()
surfaceParams.FilterType = Enum.RaycastFilterType.Exclude
surfaceParams.IgnoreWater = true
local surfaceMisses = 0

-- Height of the surface at (x, z), from above.
local function surfaceY(x: number, z: number): number
	local result =
		workspace:Raycast(Vector3.new(x, GROUND + 200, z), Vector3.new(0, -400, 0), surfaceParams)
	if result == nil then
		surfaceMisses += 1
		return GROUND
	end
	return result.Position.Y
end

-- Calls `fill(i0, i1, j, value)` for each run of cells in a row that share
-- the same non-nil `valueAt(i, j)` (compared with `key`).
local function rowRuns(
	count: number,
	valueAt: (i: number, j: number) -> any,
	fill: (i0: number, i1: number, j: number, value: any) -> ()
)
	for j = 1, count do
		local start, current = nil, nil
		for i = 1, count + 1 do
			local value = if i <= count then valueAt(i, j) else nil
			if value ~= current then
				if current ~= nil then
					fill(start :: number, i - 1, j, current)
				end
				start, current = i, value
			end
		end
	end
end

-- Slate ground (not under the safe field), grass patches, and sand round
-- the foot of the cliffs.
local function hillsGround(terrain: Terrain, grid: { { { number } } }, caveRocks: { { number } })
	local hills = Map.Hills
	local cell = hills.terrainCell
	local count = #grid
	terrain:SetMaterialColor(Enum.Material.Slate, Util.colour(hills.groundColour))
	terrain:SetMaterialColor(Enum.Material.Sand, Util.colour(hills.sandColour))
	terrain:SetMaterialColor(Enum.Material.Grass, Util.colour(hills.grassColour))
	local function middle(i: number, j: number): (number, number)
		return (i - 0.5) * cell, -(j - 0.5) * cell
	end
	local function fillRun(i0: number, i1: number, j: number, material: Enum.Material)
		local x0, x1 = (i0 - 1) * cell, i1 * cell
		terrain:FillBlock(
			CFrame.new((x0 + x1) / 2, GROUND - cell / 2, -(j - 0.5) * cell),
			Vector3.new(x1 - x0, cell, cell),
			material
		)
	end
	-- The safe field keeps its grass: no terrain where a cell's middle is
	-- inside it.
	rowRuns(count, function(i, j)
		local x, z = middle(i, j)
		return if MapRules.inField(Map, x, z) then nil else Enum.Material.Slate
	end, fillRun)
	-- Is any point within `reach` of (x, z) in a tunnel or on the bottom
	-- left hill? (Neither is in the rock grid, so check them by shape.)
	local function nearTunnel(x: number, z: number, reach: number): boolean
		local step = cell / 2
		for dx = -reach, reach, step do
			for dz = -reach, reach, step do
				if dx * dx + dz * dz <= reach * reach then
					local px, pz = x + dx, z + dz
					if
						MapRules.inTunnel(Map, HillsShape, px, pz)
						or MapRules.onFirstHill(Map, HillsShape, px, pz)
					then
						return true
					end
				end
			end
		end
		return false
	end
	for _ = 1, hills.grassPatches do
		local x, z = MapRules.randomPointIn(Map, "Hills", Util.random)
		local radius = Util.roll(hills.patchMinRadius, hills.patchMaxRadius)
		-- Only on open ground: not under or next to rock, and clear of the
		-- cave, the tunnels and the bottom left hill.
		local clear = radius + cell
		if
			MapRules.distanceFromCentre(x, z) > Map.Field.radius + radius
			and MapRules.distanceToCells(Map, grid, x, z, clear, hasRock, false) >= clear
			and not nearTunnel(x, z, clear)
		then
			terrain:FillCylinder(
				CFrame.new(x, GROUND - cell / 2, z),
				cell,
				radius,
				Enum.Material.Grass
			)
		end
	end
	-- Sand round the rocks in front of the cliff cave, like the foot of a
	-- rise: whole ground cells, laid like the slate (a thinner fill that
	-- only part filled a cell lost to the slate, build 25H).
	for _, spot in caveRocks do
		local reach = spot[3] / 2 + hills.cave.sandBorder
		local i0, i1 =
			math.floor((spot[1] - reach) / cell) + 1, math.floor((spot[1] + reach) / cell) + 1
		local j0, j1 =
			math.floor((-spot[2] - reach) / cell) + 1, math.floor((-spot[2] + reach) / cell) + 1
		for j = math.max(1, j0), math.min(count, j1) do
			for i = math.max(1, i0), math.min(count, i1) do
				local x, z = middle(i, j)
				if (x - spot[1]) ^ 2 + (z - spot[2]) ^ 2 <= reach * reach then
					fillRun(i, i, j, Enum.Material.Sand)
				end
			end
		end
	end
	-- Cells under the bottom left hill's ramps, so they get sand round
	-- them like the foot of a cliff.
	local hillRamps: { { { number } } } = {}
	for j = 1, count do
		hillRamps[j] = {}
		for i = 1, count do
			local x, z = middle(i, j)
			local onRamp = false
			for _, section in MapRules.rampSections(Map, HillsShape) do
				if section.firstHill == 1 then
					local rx, rz = x - section.x, z - section.z
					local along = rx * section.ax + rz * section.az
					local across = -rx * section.az + rz * section.ax
					if
						math.abs(along) <= section.length / 2
						and math.abs(across) <= section.width / 2
					then
						onRamp = true
					end
				end
			end
			hillRamps[j][i] = { if onRamp then 1 else 0 }
		end
	end
	local function isHillRamp(entry: { number }): boolean
		return entry[1] > 0
	end
	rowRuns(count, function(i, j)
		local x, z = middle(i, j)
		if
			hasRock(grid[j][i])
			or MapRules.inField(Map, x, z)
			or MapRules.rampAt(Map, HillsShape, x, z) ~= nil
			or MapRules.onFirstHill(Map, HillsShape, x, z)
		then
			return nil
		end
		local reach = hills.cliffSandMaxWidth + 1
		local distance = math.min(
			MapRules.distanceToCells(Map, grid, x, z, reach, hasRock, false),
			MapRules.distanceToCells(Map, hillRamps, x, z, reach, isHillRamp, false)
		)
		return if distance <= MapRules.cliffSandWidth(Map, x, z) then Enum.Material.Sand else nil
	end, fillRun)
end

-- The rock of the rises, filled in terrain cells (merged into rectangles
-- of the same shape).
local function hillsRock(terrain: Terrain, grid: { { { number } } })
	local hills = Map.Hills
	local cell = hills.terrainCell
	for layer, material in RISE_MATERIALS do
		terrain:SetMaterialColor(material, Util.colour(hills.riseColours[layer]))
	end
	type Rect = { i0: number, i1: number, j0: number, j1: number, entry: { number } }
	local finished: { Rect } = {}
	local open: { [string]: Rect } = {}
	local rowJ = 0
	local row: { [string]: Rect } = {}
	local function closeRow()
		local nextOpen = {}
		for key, rect in row do
			local above = open[key]
			if above then
				above.j1 = rect.j1
				nextOpen[key] = above
				open[key] = nil
			else
				nextOpen[key] = rect
			end
		end
		for _, rect in open do
			table.insert(finished, rect)
		end
		open, row = nextOpen, {}
	end
	rowRuns(#grid, function(i, j)
		local entry = grid[j][i]
		return if entry[2] > entry[1] then `{entry[1]}:{entry[2]}:{entry[3]}` else nil
	end, function(i0, i1, j, key)
		if j ~= rowJ then
			closeRow()
			-- A row with no rock between ends every rectangle.
			if j > rowJ + 1 then
				closeRow()
			end
			rowJ = j
		end
		row[`{i0}:{i1}:{key}`] = { i0 = i0, i1 = i1, j0 = j, j1 = j, entry = grid[j][i0] }
	end)
	closeRow()
	closeRow()
	for _, rect in open do
		table.insert(finished, rect)
	end
	for _, rect in finished do
		local bottom, top, layer = rect.entry[1], rect.entry[2], rect.entry[3]
		local x0, x1 = (rect.i0 - 1) * cell, rect.i1 * cell
		local z0, z1 = -(rect.j1 * cell), -((rect.j0 - 1) * cell)
		local function fill(to: number, material: Enum.Material)
			terrain:FillBlock(
				CFrame.new((x0 + x1) / 2, GROUND + (bottom + to) / 2, (z0 + z1) / 2),
				Vector3.new(x1 - x0, to - bottom, z1 - z0),
				material
			)
		end
		-- The whole column in the top rise's rock, then the lower rises'
		-- rock over it, so cliff faces show the layers. Each fill runs
		-- from the bottom, as terrain keeps the fuller of two fills.
		fill(top, RISE_MATERIALS[layer])
		local x, z = (x0 + x1) / 2, (z0 + z1) / 2
		for lower = layer - 1, 1, -1 do
			local height = MapRules.riseHeight(Map, lower, x, z)
			if height > bottom then
				fill(height, RISE_MATERIALS[lower])
			end
		end
	end
end

-- Arched roofs over the tunnels and the cave: squares of `archStep`
-- studs, each from the arch height (lower near a wall) up to the rock.
local function hillsArches(parent: Instance, grid: { { { number } } })
	local hills = Map.Hills
	local cell, step = hills.terrainCell, hills.archStep
	local per = cell // step
	local colour = Util.colour(hills.riseColours[1])
	local count = #grid
	-- Arch height for each small square, row by row.
	local rows = per * count
	local function heightAt(si: number, sj: number): { number }?
		local i, j = (si - 1) // per + 1, (sj - 1) // per + 1
		local entry = grid[j][i]
		if entry[1] == 0 then
			return nil
		end
		local x, z = (si - 0.5) * step, -(sj - 0.5) * step
		local cave = entry[1] == hills.caveRockBottom
		local wall = if cave then hills.caveWallHeight else hills.tunnelWallHeight
		local clearance = if cave then hills.caveClearance else hills.tunnelClearance
		local reach = if cave then hills.caveArchReach else hills.tunnelArchReach
		local distance = MapRules.distanceToCells(Map, grid, x, z, reach, MapRules.isWallCell, true)
		local arch = MapRules.archHeight(wall, clearance, reach, distance)
		return { math.floor(arch * 4 + 0.5) / 4, entry[1] }
	end
	local cache: { [number]: { [number]: { number }? } } = {}
	rowRuns(rows, function(si, sj)
		cache[sj] = cache[sj] or {}
		local value = heightAt(si, sj)
		cache[sj][si] = value
		return if value then `{value[1]}:{value[2]}` else nil
	end, function(i0, i1, sj)
		local value = cache[sj][i0] :: { number }
		local arch, top = value[1], value[2]
		local x0, x1 = (i0 - 1) * step, i1 * step
		Util.part({
			Name = "TunnelRoof",
			Size = Vector3.new(x1 - x0, top - arch, step),
			Position = Vector3.new((x0 + x1) / 2, GROUND + (arch + top) / 2, -(sj - 0.5) * step),
			Color = colour,
			Material = Enum.Material.Sandstone,
			Parent = parent,
		})
	end)
end

-- Leaning rock slabs along the cliff edges of each rise. None in front of
-- tunnels, ramps or the bottom left hill, or along the map edge.
local function hillsSlabs(parent: Instance)
	local hills = Map.Hills
	local function blocked(x: number, z: number): boolean
		return not inHillsQuarter(x, z)
			or MapRules.inTunnel(Map, HillsShape, x, z)
			or MapRules.rampAt(Map, HillsShape, x, z) ~= nil
	end
	-- Each rise's outlines, and the bottom left hill (a First Rise hill).
	local edges: { { layer: number, outline: { { number } } } } = {}
	for layer, outlines in HillsShape.rises do
		for _, outline in outlines do
			table.insert(edges, { layer = layer, outline = outline })
		end
	end
	table.insert(edges, { layer = 1, outline = hills.firstHill.outline })
	for _, edge in edges do
		local layer, outline = edge.layer, edge.outline
		for k = 1, #outline do
			local a, b = outline[k], outline[k % #outline + 1]
			local ex, ez = b[1] - a[1], b[2] - a[2]
			local length = math.sqrt(ex * ex + ez * ez)
			local count = math.floor(length / hills.slabSpacing)
			if count > 0 then
				ex, ez = ex / length, ez / length
				for n = 0, count - 1 do
					local share = (n + 0.5) / count
					local x, z = a[1] + ex * length * share, a[2] + ez * length * share
					-- Outward is the side that isn't this rise.
					local ox, oz = -ez, ex
					if MapRules.inPolygon(outline, x + ox * 2, z + oz * 2) then
						ox, oz = -ox, -oz
					end
					local width = Util.roll(hills.slabMinWidth, hills.slabMaxWidth)
					local thickness = Util.roll(hills.slabMinThickness, hills.slabMaxThickness)
					local half = width / 2
					if
						not blocked(x, z)
						and not blocked(x + ex * half, z + ez * half)
						and not blocked(x - ex * half, z - ez * half)
						and not blocked(x + ox * 4, z + oz * 4)
					then
						local base = if layer > 1
							then MapRules.riseHeight(Map, layer - 1, x, z)
							else 0
						local slabTop = MapRules.riseHeight(Map, layer, x, z) - Util.roll(0.2, 1)
						local bottom = base - 1
						local height = slabTop - bottom
						local centre = Vector3.new(
							x + ox * thickness * 0.25,
							GROUND + bottom + height / 2,
							z + oz * thickness * 0.25
						)
						local frame = CFrame.lookAt(centre, centre + Vector3.new(ox, 0, oz))
							* CFrame.Angles(
								0,
								math.rad(Util.roll(-1, 1) * hills.slabMaxTurnDegrees),
								0
							)
							* CFrame.Angles(
								math.rad(Util.roll(-1, 1) * hills.slabMaxTiltDegrees),
								0,
								0
							)
						Util.part({
							Name = "CliffSlab",
							Size = Vector3.new(width, height, thickness),
							CFrame = frame,
							Color = variedColour(
								hills.riseColours[layer],
								hills.slabColourVariation
							),
							Material = Enum.Material.Slate,
							Parent = parent,
						})
					end
				end
			end
		end
	end
end

-- A boulder of Second Rise rock sitting on whatever is under it.
local function boulder(parent: Instance, x: number, z: number, maxSize: number)
	local hills = Map.Hills
	local size = Util.roll(hills.boulderMinSize, maxSize)
	-- None in or at the edge of the river (they looked like they floated
	-- on the water).
	for _, offset in { { 0, 0 }, { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
		if MapRules.inRiver(Map, x + offset[1] * size, z + offset[2] * size) then
			return
		end
	end
	local dimensions =
		Vector3.new(size, size * Util.between(0.55, 0.9), size * Util.between(0.7, 1.2))
	local base = surfaceY(x, z)
	local part = Util.part({
		Name = "Boulder",
		Size = dimensions,
		CFrame = CFrame.new(x, base + dimensions.Y * 0.3, z) * CFrame.Angles(
			math.rad(Util.roll(-15, 15)),
			Util.random() * math.pi * 2,
			math.rad(Util.roll(-15, 15))
		),
		Color = variedColour(hills.riseColours[2], hills.slabColourVariation),
		Material = Enum.Material.Slate,
		Parent = parent,
	})
	-- A chameleon perch (build 26N).
	table.insert(perchBoulders, part)
end

-- Ramps up to the First Rise, in pieces turned a little from each other
-- (like fallen rock), with a landing at the top. Boulders come later
-- (hillsBoulders), once there is a surface to set them on.
local function hillsRamps(parent: Instance)
	local hills = Map.Hills
	local colour = Util.colour(hills.riseColours[1])
	local sections = MapRules.rampSections(Map, HillsShape)
	local function block(name: string, size: Vector3, frame: CFrame)
		Util.part({
			Name = name,
			Size = size,
			CFrame = frame,
			Color = colour,
			Material = Enum.Material.Sandstone,
			Parent = parent,
		})
	end
	for index, section in sections do
		local uphill = Vector3.new(section.ax, 0, section.az)
		local centre = Vector3.new(section.x, GROUND, section.z)
		local facing = CFrame.lookAt(centre, centre + uphill)
		if section.low > 0 then
			block(
				"RampBase",
				Vector3.new(section.width, section.low, section.length),
				facing * CFrame.new(0, section.low / 2, 0)
			)
		end
		local rise = section.high - section.low
		if rise > 0 then
			local middle = centre + Vector3.new(0, section.low + rise / 2, 0)
			local wedge = Instance.new("WedgePart")
			wedge.Name = "Ramp"
			wedge.Anchored = true
			wedge.Size = Vector3.new(section.width, rise, section.length)
			-- A wedge is high at its back and low at its front.
			wedge.CFrame = CFrame.lookAt(middle, middle - uphill)
			wedge.Color = colour
			wedge.Material = Enum.Material.Sandstone
			wedge.Parent = parent
		end
		-- The bottom left hill's ramps: ragged broken pieces sticking out
		-- of the low end.
		if section.firstHill == 1 and section.low == 0 then
			local toe = hills.firstHill
			local foot = centre - uphill * (section.length / 2)
			local acrossVector = Vector3.new(-section.az, 0, section.ax)
			for n = 1, toe.toePieces do
				local share = (n - 0.5) / toe.toePieces - 0.5
				local length = Util.roll(toe.toeLength[1], toe.toeLength[2])
				local turn = math.rad(Util.roll(-1, 1) * toe.toeTurnDegrees)
				local outward = CFrame.Angles(0, turn, 0):VectorToWorldSpace(-uphill)
				local start = foot + acrossVector * section.width * share
				local middle = start
					+ outward * (length / 2 - 0.5)
					+ Vector3.new(0, toe.toeHeight / 2, 0)
				local piece = Instance.new("WedgePart")
				piece.Name = "RampToe"
				piece.Anchored = true
				piece.Size = Vector3.new(
					section.width / toe.toePieces * Util.roll(0.7, 1.2),
					toe.toeHeight,
					length
				)
				piece.CFrame = CFrame.lookAt(middle, middle + outward)
				piece.Color = variedColour(hills.riseColours[1], 6)
				piece.Material = Enum.Material.Sandstone
				piece.Parent = parent
			end
		end
		-- The last piece of each ramp: a landing past the top covers any
		-- gap to the rise.
		if index % 3 == 0 then
			local top = centre + uphill * (section.length / 2 + hills.terrainCell / 2 - 0.5)
			block(
				"RampTop",
				Vector3.new(section.width, section.high, hills.terrainCell),
				CFrame.lookAt(top, top + uphill) * CFrame.new(0, section.high / 2, 0)
			)
		end
	end
end

-- The tunnel through the bottom left hill: side walls and a flat roof
-- with an arched underside, as parts. The rest of the hill is terrain
-- rock (hillsRock), meeting the outside of the walls.
local function hillsRidge(parent: Instance)
	local hills = Map.Hills
	local ridge = HillsShape.ridge
	local colour = Util.colour(hills.riseColours[1])
	local centre = Vector3.new(ridge.x, GROUND, ridge.z)
	local along = Vector3.new(ridge.dx, 0, ridge.dz)
	-- Local X runs across the hill, Z along it.
	local frame = CFrame.lookAt(centre, centre + along)
	local height, clearance = hills.riseHeights[1], hills.tunnelClearance
	local tunnel, wall = hills.ridgeTunnelWidth, hills.ridgeWallWidth
	local band = MapRules.ridgeBandHalf(Map) * 2
	local function block(name: string, size: Vector3, offset: Vector3)
		Util.part({
			Name = name,
			Size = size,
			CFrame = frame * CFrame.new(offset),
			Color = colour,
			Material = Enum.Material.Sandstone,
			Parent = parent,
		})
	end
	block(
		"HillTop",
		Vector3.new(band, height - clearance, ridge.length),
		Vector3.new(0, clearance + (height - clearance) / 2, 0)
	)
	-- The arch: strips along the tunnel, lower near the walls.
	local strip = 1
	local across = -tunnel / 2
	while across < tunnel / 2 - 0.01 do
		local middle = across + strip / 2
		local fromWall = tunnel / 2 - math.abs(middle) - strip / 2
		local arch =
			MapRules.archHeight(hills.tunnelWallHeight, clearance, hills.tunnelArchReach, fromWall)
		if arch < clearance - 0.05 then
			block(
				"TunnelRoof",
				Vector3.new(strip, clearance - arch, ridge.length),
				Vector3.new(middle, (arch + clearance) / 2, 0)
			)
		end
		across += strip
	end
	for _, side in { -1, 1 } do
		block(
			"TunnelWall",
			Vector3.new(wall, clearance, ridge.length),
			Vector3.new(side * (tunnel / 2 + wall / 2), clearance / 2, 0)
		)
	end
end

-- Invisible walls across the tunnel mouths: only plants too big for the
-- tunnels bump them.
local function hillsTunnelWalls(parent: Instance)
	local hills = Map.Hills
	ensureCollisionGroups()
	for _, wall in MapRules.tunnelWalls(Map, HillsShape) do
		local middle = Vector3.new(wall.x, GROUND + hills.tunnelClearance / 2, wall.z)
		local across = Vector3.new(wall.dx, 0, wall.dz)
		Util.part({
			Name = "TunnelMouthWall",
			Size = Vector3.new(wall.width, hills.tunnelClearance, hills.tunnelWallThickness),
			CFrame = CFrame.fromMatrix(middle, across, Vector3.yAxis),
			Transparency = 1,
			CanCollide = true,
			CanQuery = false,
			CanTouch = false,
			CollisionGroup = hills.tunnelWallGroup,
			Parent = parent,
		})
	end
end

-- A miner's lantern on a bracket, on a wall at (x, z) facing (nx, nz),
-- hanging at `y` (world height).
local function wallLantern(
	parent: Instance,
	x: number,
	z: number,
	nx: number,
	nz: number,
	y: number
)
	local hills = Map.Hills
	local size = hills.lanternSize
	local frameColour = Util.colour(hills.lanternFrameColour)
	local model = Instance.new("Model")
	model.Name = "Lantern"
	model.Parent = parent
	local out = Vector3.new(nx, 0, nz)
	local wallPoint = Vector3.new(x, y, z)
	local reach = size * 0.5 + 0.6 + hills.lanternWallGap
	local hang = wallPoint + out * reach
	local function piece(
		name: string,
		sizeOf: Vector3,
		frame: CFrame,
		colour: Color3,
		material: Enum.Material
	)
		return Util.part({
			Name = name,
			Size = sizeOf,
			CFrame = frame,
			Color = colour,
			Material = material,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Parent = model,
		})
	end
	-- The bracket runs from a little inside the rock out over the lantern.
	local bracketMiddle = wallPoint + out * ((reach - 1) / 2) + Vector3.new(0, size * 0.5 + 0.5, 0)
	piece(
		"Bracket",
		Vector3.new(0.2, 0.2, reach + 1),
		CFrame.lookAt(bracketMiddle, bracketMiddle + out),
		frameColour,
		Enum.Material.Metal
	)
	piece(
		"Cap",
		Vector3.new(size, 0.25, size),
		CFrame.new(hang + Vector3.new(0, size * 0.5 + 0.15, 0)),
		frameColour,
		Enum.Material.Metal
	)
	local glass = piece(
		"Glass",
		Vector3.new(size * 0.7, size, size * 0.7),
		CFrame.new(hang),
		Util.colour(hills.lanternColour),
		Enum.Material.Neon
	)
	piece(
		"Base",
		Vector3.new(size, 0.2, size),
		CFrame.new(hang - Vector3.new(0, size * 0.5 + 0.1, 0)),
		frameColour,
		Enum.Material.Metal
	)
	local light = Instance.new("PointLight")
	light.Color = Util.colour(hills.lanternColour)
	light.Range = hills.lanternRange
	light.Brightness = hills.lanternBrightness
	light.Shadows = true
	light.Parent = glass
end

local function hillsLanterns(parent: Instance)
	local hills = Map.Hills
	-- The nearest wall from (x, z) along (dx, dz) at height y: the point on
	-- the rock's surface, or nil when there's none within `reach`.
	local function findWall(
		x: number,
		y: number,
		z: number,
		dx: number,
		dz: number,
		reach: number
	): Vector3?
		local result =
			workspace:Raycast(Vector3.new(x, y, z), Vector3.new(dx, 0, dz) * reach, surfaceParams)
		return if result then result.Position else nil
	end
	-- The cave: lanterns on its two long walls, placed from the map data
	-- (where the solid rock cells start).
	local caveY = GROUND + hills.caveLanternHeight
	local spots = MapRules.caveLanternSpots(Map, HillsShape, MapRules.hillsGrid(Map, HillsShape))
	for _, spot in spots do
		wallLantern(parent, spot[1], spot[2], spot[3], spot[4], caveY)
	end
	print(`Hills: {#spots} cave lanterns placed`)
	-- Tunnels under rock: one every so often on the nearest wall.
	local spacing = hills.tunnelLanternSpacing
	local tunnelY = GROUND + hills.tunnelLanternHeight
	local x = spacing / 2
	while x < Map.halfSize do
		local z = -spacing / 2
		while z > -Map.halfSize do
			local bottom = MapRules.hillsRock(Map, HillsShape, x, z)
			if bottom == hills.tunnelRockBottom then
				local best: Vector3?, bestDx, bestDz, bestDistance = nil, 0, 0, math.huge
				for _, direction in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
					local wall = findWall(x, tunnelY, z, direction[1], direction[2], 10)
					if wall then
						local distance = (wall - Vector3.new(x, tunnelY, z)).Magnitude
						if distance < bestDistance then
							best, bestDx, bestDz, bestDistance =
								wall, direction[1], direction[2], distance
						end
					end
				end
				if best then
					wallLantern(parent, best.X, best.Z, -bestDx, -bestDz, tunnelY)
				end
			end
			z -= spacing
		end
		x += spacing
	end
	-- Along the tunnel through the bottom left hill, on alternate walls.
	local ridge = HillsShape.ridge
	local acrossX, acrossZ = -ridge.dz, ridge.dx
	local along = -ridge.length / 2 + spacing / 2
	local side = 1
	while along < ridge.length / 2 do
		local offset = side * (hills.ridgeTunnelWidth / 2)
		wallLantern(
			parent,
			ridge.x + ridge.dx * along + acrossX * offset,
			ridge.z + ridge.dz * along + acrossZ * offset,
			-acrossX * side,
			-acrossZ * side,
			GROUND + hills.tunnelLanternHeight
		)
		along += spacing
		side = -side
	end
end

-- A part shaped as an ellipsoid of the given size.
local function ellipsoid(
	parent: Instance,
	name: string,
	size: Vector3,
	frame: CFrame,
	colour: Color3
): Part
	local part = Util.part({
		Name = name,
		Size = size,
		CFrame = frame,
		Color = colour,
		Material = Enum.Material.Grass,
		CanCollide = false,
		CanQuery = false,
		Parent = parent,
	})
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	return part
end

-- A barrel cactus: a round ball of ribs with a pale top and pale spines.
-- It stands on `base`, a nearly round ball like a golden barrel cactus,
-- widest half way up.
local function barrelCactus(model: Model, base: CFrame, colour: Color3, radius: number)
	local hills = Map.Hills
	local middle = radius * 0.95
	ellipsoid(
		model,
		"Body",
		Vector3.new(radius * 1.9, radius * 1.9, radius * 1.9),
		base * CFrame.new(0, middle, 0),
		colour
	)
	local spineColour = Util.colour(hills.spineColour)
	local ribs = hills.barrelRibs
	for n = 1, ribs do
		local angle = n / ribs * math.pi * 2
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local ribCentre = (base * CFrame.new(out * radius * 0.62 + Vector3.new(0, middle, 0))).Position
		local outward = base:VectorToWorldSpace(out)
		ellipsoid(
			model,
			"Rib",
			Vector3.new(radius * 0.42, radius * 1.8, radius * 0.75),
			CFrame.lookAt(ribCentre, ribCentre + outward),
			if n % 2 == 0 then colour else colour:Lerp(Color3.new(0, 0, 0), 0.12)
		)
		for k = 1, hills.barrelSpinesPerRib do
			local up = radius * (0.45 + 1.0 * (k - 0.5) / hills.barrelSpinesPerRib)
			local root = ribCentre + outward * radius * 0.33 + Vector3.new(0, up - middle, 0)
			local length = radius * 0.45
			local direction = (outward + Vector3.new(0, 0.5, 0)).Unit
			Util.part({
				Name = "Spine",
				Size = Vector3.new(0.08, 0.08, length),
				CFrame = CFrame.lookAt(root + direction * length / 2, root + direction * length),
				Color = spineColour,
				CanCollide = false,
				CanQuery = false,
				CastShadow = false,
				Parent = model,
			})
		end
	end
	ellipsoid(
		model,
		"Top",
		Vector3.new(radius * 1.1, radius * 0.35, radius * 1.1),
		base * CFrame.new(0, radius * 1.8, 0),
		Util.colour(hills.barrelTopColour)
	)
end

-- A cylinder between two points (for cactus arms).
local function cylinderBetween(
	parent: Instance,
	a: Vector3,
	b: Vector3,
	diameter: number,
	colour: Color3
)
	local up = math.abs((b - a).Unit.Y) > 0.99
	Util.part({
		Name = "Stem",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new((b - a).Magnitude, diameter, diameter),
		CFrame = if up
			then CFrame.new((a + b) / 2) * CFrame.Angles(0, 0, math.rad(90))
			else CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.rad(90), 0),
		Color = colour,
		Material = Enum.Material.Grass,
		CanCollide = false,
		CanQuery = false,
		Parent = parent,
	})
	Util.part({
		Name = "Tip",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(diameter, diameter, diameter),
		Position = b,
		Color = colour,
		Material = Enum.Material.Grass,
		CanCollide = false,
		CanQuery = false,
		Parent = parent,
	})
end

-- One cactus: "Ball", "Short" (two arms) or "Tall" (three arms).
local function cactus(parent: Instance, kind: string, base: CFrame, radius: number): Model
	local hills = Map.Hills
	local custom = ServerStorage:FindFirstChild("Cacti")
	local template = custom and custom:FindFirstChild(kind)
	if template and template:IsA("Model") then
		local copy = template:Clone()
		copy:PivotTo(base)
		copy.Parent = parent
		return copy
	end
	local model = Instance.new("Model")
	model.Name = `Cactus{kind}`
	model.Parent = parent
	local colour = variedColour(hills.cactusColour, 10)
	local function at(x: number, y: number, z: number): Vector3
		return (base * CFrame.new(x, y, z)).Position
	end
	if kind == "Ball" then
		barrelCactus(model, base, colour, radius)
		return model
	end
	local range = if kind == "Tall" then hills.tallCactusHeight else hills.shortCactusHeight
	local height = Util.roll(range[1], range[2])
	local trunk = if kind == "Tall" then 1.9 else 1.5
	cylinderBetween(model, at(0, 0, 0), at(0, height, 0), trunk, colour)
	-- Each arm: sideways out from the trunk, then up. Side angle, height
	-- up the trunk, and how far up it reaches.
	local arms = if kind == "Tall"
		then { { 0, 0.4, 0.3 }, { 180, 0.55, 0.25 }, { 90, 0.7, 0.2 } }
		else { { 0, 0.4, 0.3 }, { 180, 0.5, 0.25 } }
	local armSize = trunk * 0.7
	for _, arm in arms do
		local turn = math.rad(arm[1])
		local dx, dz = math.cos(turn), math.sin(turn)
		local out = trunk * 1.1
		local y = height * arm[2]
		local elbow = at(dx * out, y, dz * out)
		cylinderBetween(model, at(dx * trunk * 0.3, y, dz * trunk * 0.3), elbow, armSize, colour)
		cylinderBetween(model, elbow, at(dx * out, y + height * arm[3], dz * out), armSize, colour)
	end
	return model
end

-- One cactus of the next kind at (x, z), standing on the surface. On the
-- ground it gets a patch of sand round its foot.
local cactusKinds = { "Ball", "Short", "Tall" }
local cactusCount = 0
local cactusLowest, cactusHighest = math.huge, -math.huge
local function placeCactus(
	parent: Instance,
	x: number,
	z: number,
	wanted: string?
): (Model, string, CFrame)
	local hills = Map.Hills
	local cell = hills.terrainCell
	if not MapRules.onFirstHill(Map, HillsShape, x, z) then
		-- Sand in whole terrain cells round the foot (a terrain cell only
		-- changes material when a fill covers it fully).
		local radius = Util.roll(hills.cactusSandMin, hills.cactusSandMax) / 2
		local reach = radius + cell / 2
		local i0, i1 = math.floor((x - reach) / cell), math.floor((x + reach) / cell)
		local j0, j1 = math.floor((-z - reach) / cell), math.floor((-z + reach) / cell)
		for i = i0, i1 do
			for j = j0, j1 do
				local cx, cz = (i + 0.5) * cell, -(j + 0.5) * cell
				local _, top = MapRules.hillsRock(Map, HillsShape, cx, cz)
				if
					(cx - x) ^ 2 + (cz - z) ^ 2 <= reach * reach
					and top == 0
					and inHillsQuarter(cx, cz)
					and MapRules.rampAt(Map, HillsShape, cx, cz) == nil
				then
					workspace.Terrain:FillBlock(
						CFrame.new(cx, GROUND - cell / 2, cz),
						Vector3.new(cell, cell, cell),
						Enum.Material.Sand
					)
				end
			end
		end
	end
	-- Stand on the surface. Tall and short cacti are set in a little so
	-- they look planted. A barrel cactus sits on the highest ground under
	-- its whole ball (rays round its edge as well as its middle), lifted
	-- by `barrelLift`, so no part of it is buried.
	cactusCount += 1
	local kind = wanted or cactusKinds[(cactusCount - 1) % #cactusKinds + 1]
	local radius = Util.roll(hills.ballCactusSize[1], hills.ballCactusSize[2]) / 2
	local y
	if kind == "Ball" then
		y = surfaceY(x, z)
		for n = 1, 8 do
			local angle = n / 8 * math.pi * 2
			y = math.max(y, surfaceY(x + math.cos(angle) * radius, z + math.sin(angle) * radius))
		end
		if cactusCount == 1 then
			-- What the ray stands barrels on, to check against the ground
			-- seen in Studio.
			local hit = workspace:Raycast(
				Vector3.new(x, GROUND + 200, z),
				Vector3.new(0, -400, 0),
				surfaceParams
			)
			print(
				string.format(
					"Hills: first barrel ray hit %s (%s) at %.2f",
					if hit then hit.Instance:GetFullName() else "nothing",
					if hit then hit.Material.Name else "-",
					if hit then hit.Position.Y else 0
				)
			)
		end
		y += hills.barrelLift
	elseif kind == "Short" then
		y = surfaceY(x, z) + hills.shortCactusLift
	else
		y = surfaceY(x, z) - hills.cactusSink
	end
	cactusLowest, cactusHighest = math.min(cactusLowest, y), math.max(cactusHighest, y)
	local base = CFrame.new(x, y, z) * CFrame.Angles(0, Util.random() * math.pi * 2, 0)
	return cactus(parent, kind, base, radius), kind, base
end

-- A chameleon's perch on one of its cacti (build 26N): on top of a ball
-- cactus (the top of its bounding box), or clinging, head up, to the side
-- of a short or tall one's trunk at `sideHeight` (Wylie: sitting on top,
-- it went through the middle). The side is found with rays from
-- `sideRays` directions in towards the cactus's middle; the hit nearest
-- the middle is the trunk (the others hit arms). The cactus's parts are
-- made queryable for the rays (Creator Store cacti may not be).
local function cactusPerch(model: Model, kind: string, base: CFrame): any
	local config = CreaturesConfig.chameleon
	local box, size = model:GetBoundingBox()
	if kind == "Ball" then
		local angle = Util.random() * math.pi * 2
		return {
			kind = "cactus",
			position = box.Position + Vector3.new(0, size.Y / 2, 0),
			up = Vector3.yAxis,
			forward = Vector3.new(math.cos(angle), 0, math.sin(angle)),
		}
	end
	local axis = Vector3.new(base.Position.X, base.Position.Y + config.sideHeight, base.Position.Z)
	local queryable = {}
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			queryable[part] = part.CanQuery
			part.CanQuery = true
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { model }
	local best, bestDistance = nil, math.huge
	for n = 1, config.sideRays do
		local angle = (n - 1) / config.sideRays * math.pi * 2
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local hit =
			workspace:Raycast(axis + out * config.sideRayStart, -out * config.sideRayStart, params)
		if hit then
			local distance = (Vector3.new(hit.Position.X, axis.Y, hit.Position.Z) - axis).Magnitude
			if distance < bestDistance then
				best, bestDistance = { position = hit.Position, out = out }, distance
			end
		end
	end
	for part, was in queryable do
		part.CanQuery = was
	end
	if best == nil then
		local out = base:VectorToWorldSpace(Vector3.new(0, 0, -1))
		out = Vector3.new(out.X, 0, out.Z).Unit
		best = { position = axis + out * config.trunkRadiusFallback, out = out }
	end
	return { kind = "cactus", position = best.position, up = best.out, forward = Vector3.yAxis }
end

local function hillsCacti(parent: Instance, caveRocks: { { number } })
	local hills = Map.Hills
	local clear = hills.cactusClearance
	-- Not on or by the rocks in front of the cliff cave (they floated).
	local function byCaveRock(x: number, z: number): boolean
		for _, spot in caveRocks do
			local reach = spot[3] / 2 + hills.cave.sandBorder + clear
			if (x - spot[1]) ^ 2 + (z - spot[2]) ^ 2 <= reach * reach then
				return true
			end
		end
		return false
	end
	local function isOpen(x: number, z: number): boolean
		local open = MapRules.areaAt(Map, x, z, HillsShape) == "Land" and not byCaveRock(x, z)
		for _, offset in { { 0, 0 }, { clear, 0 }, { -clear, 0 }, { 0, clear }, { 0, -clear } } do
			local px, pz = x + offset[1], z + offset[2]
			if
				MapRules.hillsHeight(Map, HillsShape, px, pz) > 0
				or MapRules.inTunnel(Map, HillsShape, px, pz)
				or MapRules.onFirstHill(Map, HillsShape, px, pz)
			then
				open = false
			end
		end
		return open
	end
	-- The chameleons' own cacti (Wylie, build 26N): always there, at
	-- fixed spots spread over the open desert.
	local config = CreaturesConfig.chameleon
	local planted = config.cactusSpots
	for index, spot in planted do
		local model, kind, base = placeCactus(parent, spot[1], spot[2], config.cactusKinds[index])
		model.Name = `ChameleonCactus{index}`
		table.insert(perchCacti, cactusPerch(model, kind, base))
	end
	local function byPlanted(x: number, z: number): boolean
		for _, spot in planted do
			if (x - spot[1]) ^ 2 + (z - spot[2]) ^ 2 <= clear * clear * 4 then
				return true
			end
		end
		return false
	end
	local placed, tries = 0, 0
	while placed < hills.cacti and tries < hills.cacti * 20 do
		tries += 1
		local x, z = MapRules.randomPointIn(Map, "Hills", Util.random)
		if
			isOpen(x, z)
			and not byPlanted(x, z)
			and TestArenaRules.isClear(Map, TestArenaConfig, x, z, clear)
		then
			placeCactus(parent, x, z)
			placed += 1
		end
	end
end

-- Second Rise boulders round and on the ramps (keeping a clear path up
-- the middle), and in clusters on top of the bottom left hill.
local function hillsBoulders(rock: Instance)
	local hills = Map.Hills
	local sections = MapRules.rampSections(Map, HillsShape)
	for index = 3, #sections, 3 do
		local first, last = sections[index - 2], sections[index]
		local startX = first.x - first.ax * first.length / 2
		local startZ = first.z - first.az * first.length / 2
		local endX = last.x + last.ax * last.length / 2
		local endZ = last.z + last.az * last.length / 2
		local ax, az = endX - startX, endZ - startZ
		local total = math.sqrt(ax * ax + az * az)
		ax, az = ax / total, az / total
		local width = last.width
		local function place(along: number, out: number, maxSize: number)
			local x = startX + ax * along - az * out
			local z = startZ + az * along + ax * out
			if inHillsQuarter(x, z) and not MapRules.inTunnel(Map, HillsShape, x, z) then
				boulder(rock, x, z, maxSize)
			end
		end
		for _ = 1, hills.rampBoulders do
			local side = if Util.random() < 0.5 then -1 else 1
			place(
				Util.random() * total,
				side * (width / 2 + Util.roll(-3, 4)),
				hills.boulderMaxSize
			)
		end
		for _ = 1, hills.rampSurfaceBoulders do
			local side = if Util.random() < 0.5 then -1 else 1
			place(
				Util.between(0.1, 0.9) * total,
				side * width * Util.between(0.15, 0.42),
				hills.surfaceBoulderMaxSize
			)
		end
	end
	-- Clusters of boulders on the bottom left hill's rock patches.
	for _, patch in hills.firstHill.rockPatches do
		local area, minX, maxX, minZ, maxZ = 0, math.huge, -math.huge, math.huge, -math.huge
		for k, a in patch do
			local b = patch[k % #patch + 1]
			area += a[1] * b[2] - b[1] * a[2]
			minX, maxX = math.min(minX, a[1]), math.max(maxX, a[1])
			minZ, maxZ = math.min(minZ, a[2]), math.max(maxZ, a[2])
		end
		local count = math.max(1, math.floor(math.abs(area) / 2 / hills.firstHill.patchBoulderArea))
		local placed, tries = 0, 0
		while placed < count and tries < count * 20 do
			tries += 1
			local x, z = Util.roll(minX, maxX), Util.roll(minZ, maxZ)
			if MapRules.inPolygon(patch, x, z) then
				boulder(rock, x, z, hills.boulderMaxSize)
				placed += 1
			end
		end
	end
end

-- Cliff wall round the top and right edges, from the river bank to a tall
-- pillar where the Hills meet the Grassland.
local function hillsCliffWall(parent: Instance)
	local hills = Map.Hills
	local edge = Map.halfSize
	local thickness = hills.cliffThickness
	-- Most of the wall's thickness is outside the arena.
	local line = edge - thickness * 0.2
	local function rock(name: string, centre: Vector3, along: Vector3, size: Vector3)
		local frame = CFrame.lookAt(centre, centre + along)
			* CFrame.Angles(0, math.rad(Util.roll(-4, 4)), 0)
			* CFrame.Angles(0, 0, math.rad(Util.roll(-1, 1) * hills.cliffMaxTiltDegrees))
		Util.part({
			Name = name,
			Size = size,
			CFrame = frame,
			Color = variedColour(hills.cliffColour, hills.slabColourVariation),
			Material = Enum.Material.Slate,
			Parent = parent,
		})
		-- Grass on top.
		Util.part({
			Name = "CliffGrass",
			Size = Vector3.new(size.X * 0.85, 0.8, size.Z * 0.9),
			CFrame = frame * CFrame.new(0, size.Y / 2 + 0.2, 0),
			Color = variedColour(hills.cliffGrassColour, 8),
			Material = Enum.Material.Grass,
			CanCollide = false,
			Parent = parent,
		})
	end
	-- Blocks from `from` to `to`, leaving out `gap` ({ from, to }) if given.
	local function run(
		from: number,
		to: number,
		place: (position: number, length: number) -> (),
		gap: { number }?
	)
		local position = from
		while position < to do
			if gap and position >= gap[1] and position < gap[2] then
				position = gap[2]
				continue
			end
			local stop = if gap and position < gap[1] then math.min(to, gap[1]) else to
			local length =
				math.min(Util.roll(hills.cliffMinLength, hills.cliffMaxLength), stop - position)
			place(position + length / 2, length + 2)
			position += length
		end
	end
	local function height(): number
		return Util.roll(hills.cliffMinHeight, hills.cliffMaxHeight)
	end
	-- Top edge (local Z along the edge, so X is the thickness).
	run(hills.cliffStartX, edge, function(x, length)
		local tall = height()
		rock(
			"CliffWall",
			Vector3.new(x, GROUND + tall / 2 - 1, -line),
			Vector3.xAxis,
			Vector3.new(thickness, tall + 2, length)
		)
	end)
	-- Right edge, stopping at the pillar, with a gap for the cave.
	local cave = hills.cave
	run(hills.pillarSize, edge, function(z, length)
		local tall = height()
		rock(
			"CliffWall",
			Vector3.new(line, GROUND + tall / 2 - 1, -z),
			Vector3.zAxis,
			Vector3.new(thickness, tall + 2, length)
		)
	end, { -cave.z - cave.sectionLength / 2, -cave.z + cave.sectionLength / 2 })
	local size = hills.pillarSize
	rock(
		"CliffPillar",
		Vector3.new(edge - size / 2 + 2, GROUND + hills.pillarHeight / 2 - 1, -size / 2),
		Vector3.zAxis,
		Vector3.new(size, hills.pillarHeight + 2, size)
	)
end

-- Rocks piled against the cliff cave's mouth: { x, z, size }.
local function caveRockSpots(): { { number } }
	local cave = Map.Hills.cave
	-- The wall's face (as in hillsCliffWall: the wall's middle line is
	-- 0.2 of its thickness in from the edge). Build 25J measured from 5
	-- studs further out, which left a gap.
	local front = Map.halfSize - Map.Hills.cliffThickness * 0.7
	local spots = {}
	for _ = 1, cave.rocks do
		local size = Util.between(cave.rockMinSize, cave.rockMaxSize)
		table.insert(spots, {
			-- From touching the wall out to rockReach studs from it.
			front - Util.between(size * 0.35, cave.rockReach),
			cave.z + Util.between(-cave.rockSpread, cave.rockSpread),
			size,
		})
	end
	return spots
end

-- One pair of the cave's eyes (Wylie's design): each eye an orange almond
-- (the bottom of a glowing ellipse, its top cut off by a slanted strip in
-- the back wall's colour, high at the outside) with a black slit pupil.
-- `centre` is the middle of the pair on the back wall's face, `width`
-- both eyes across. The glowing parts are named Glow and Pupil, so the
-- client can light them; they start dark.
local function caveEyePair(parent: Instance, centre: Vector3, width: number)
	local cave = Map.Hills.cave
	local model = Instance.new("Model")
	model.Name = "CaveEyePair"
	-- Facing out of the wall (-x): right along +z, up +y, depth along x.
	local right, up = Vector3.zAxis, Vector3.yAxis
	local eye = width * 0.42
	local function oval(
		name: string,
		middle: Vector3,
		size: Vector3,
		colour: { number },
		glow: boolean
	)
		local part = Util.part({
			Name = name,
			Size = size,
			CFrame = CFrame.fromMatrix(middle, right, up),
			Color = Util.colour(colour),
			Material = if glow then Enum.Material.Neon else Enum.Material.SmoothPlastic,
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Parent = model,
		})
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = part
	end
	for _, side in { -1, 1 } do
		local middle = centre + right * side * (width - eye) / 2
		oval(
			"Glow",
			middle - Vector3.xAxis * 0.1,
			Vector3.new(eye, eye * 0.75, 0.1),
			cave.eyeColour,
			true
		)
		oval(
			"Pupil",
			middle - Vector3.xAxis * 0.16 - up * eye * 0.06 - right * side * eye * 0.06,
			Vector3.new(eye * 0.17, eye * 0.6, 0.1),
			cave.pupilColour,
			false
		)
		-- The lid strip: its bottom edge runs down from the outside of the
		-- eye to the inside, through the oval's middle.
		local slant = math.rad(12)
		local inward = right * -side
		local along = inward * math.cos(slant) - up * math.sin(slant)
		local normal = up * math.cos(slant) + inward * math.sin(slant)
		local lid = eye * 0.8
		Util.part({
			Name = "Lid",
			Size = Vector3.new(eye * 1.4, lid, 0.06),
			CFrame = CFrame.fromMatrix(
				middle - Vector3.xAxis * 0.22 + normal * (lid / 2 - eye * 0.04),
				along,
				normal
			),
			Color = Util.colour(cave.backColour),
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Parent = model,
		})
	end
	model.Parent = parent
	CollectionService:AddTag(model, cave.eyeTag)
end

-- The cave in the right cliff wall (Map.Hills.cave): two tall blocks round
-- an opening that goes back the wall's thickness to a dark back wall with
-- eyes on it, rough rocks round the opening's edge, an invisible wall
-- across the mouth, and brown rocks on the sand in front (`caveRocks`;
-- the sand is laid with the ground).
local function hillsCave(parent: Instance, caveRocks: { { number } })
	local hills = Map.Hills
	local cave = hills.cave
	local thickness = hills.cliffThickness
	local line = Map.halfSize - thickness * 0.2
	local front = line - thickness / 2
	local back = line + thickness / 2
	local width, high = cave.mouthWidth, cave.mouthHeight
	local section = cave.sectionLength
	local tall = cave.blockHeight
	local function block(name: string, centre: Vector3, size: Vector3)
		Util.part({
			Name = name,
			Size = size,
			CFrame = CFrame.new(centre),
			Color = variedColour(hills.cliffColour, hills.slabColourVariation),
			Material = Enum.Material.Slate,
			Parent = parent,
		})
	end
	-- The two blocks either side of the opening (each to the section's
	-- end), and the rock over it, with grass on top like the rest.
	local side = (section - width) / 2
	for _, sign in { -1, 1 } do
		block(
			"CaveSide",
			Vector3.new(line, GROUND + tall / 2 - 1, cave.z + sign * (width + side) / 2),
			Vector3.new(thickness, tall + 2, side + 1)
		)
	end
	block(
		"CaveTop",
		Vector3.new(line, GROUND + (high + tall) / 2, cave.z),
		Vector3.new(thickness, tall - high, width)
	)
	Util.part({
		Name = "CliffGrass",
		Size = Vector3.new(thickness * 0.85, 0.8, section * 0.95),
		CFrame = CFrame.new(line, GROUND + tall + 0.2, cave.z),
		Color = variedColour(hills.cliffGrassColour, 8),
		Material = Enum.Material.Grass,
		CanCollide = false,
		Parent = parent,
	})
	-- Dark back wall and floor.
	local dark = Util.colour(cave.backColour)
	local backFace = back - 1
	Util.part({
		Name = "CaveBack",
		Size = Vector3.new(1, high + 1, width + 1),
		CFrame = CFrame.new(back - 0.5, GROUND + high / 2, cave.z),
		Color = dark,
		Material = Enum.Material.Slate,
		Parent = parent,
	})
	Util.part({
		Name = "CaveFloor",
		Size = Vector3.new(thickness, 1, width),
		CFrame = CFrame.new(line, GROUND - 0.5, cave.z),
		Color = dark,
		Material = Enum.Material.Slate,
		Parent = parent,
	})
	-- Rough edge: chunks of rock overlapping the opening's sides and top.
	for index = 1, cave.rimRocks do
		local size = Util.between(cave.rimRockMinSize, cave.rimRockMaxSize)
		local share = (index - 0.5) / cave.rimRocks
		-- Up the left side, across the top, down the right side.
		local run = high * 2 + width
		local along = share * run
		local y, z
		if along < high then
			y, z = along, cave.z - width / 2
		elseif along < high + width then
			y, z = high, cave.z - width / 2 + (along - high)
		else
			y, z = high - (along - high - width), cave.z + width / 2
		end
		Util.part({
			Name = "CaveRim",
			Size = Vector3.new(size * Util.between(0.6, 0.9), size, size * Util.between(0.7, 1)),
			CFrame = CFrame.new(front + size * 0.15, GROUND + y, z) * CFrame.Angles(
				math.rad(Util.roll(-25, 25)),
				math.rad(Util.roll(-25, 25)),
				math.rad(Util.roll(-25, 25))
			),
			Color = variedColour(hills.cliffColour, hills.slabColourVariation),
			Material = Enum.Material.Slate,
			Parent = parent,
		})
	end
	-- Nothing goes in: an invisible wall across the mouth.
	Util.part({
		Name = "CaveBarrier",
		Size = Vector3.new(1, high + 2, width + 2),
		CFrame = CFrame.new(front - 0.5, GROUND + high / 2, cave.z),
		Transparency = 1,
		CanQuery = false,
		Parent = parent,
	})
	-- Eyes on the back wall.
	for _, spot in MapRules.caveEyeSpots(cave, Util.random) do
		caveEyePair(parent, Vector3.new(backFace, GROUND + spot[2], cave.z + spot[1]), spot[3])
	end
	-- Rocks piled against the mouth: each lands on the ground or on the
	-- rocks already there (the surface ray hits them), no higher than
	-- pileHeight.
	for _, spot in caveRocks do
		local size = spot[3]
		local dimensions =
			Vector3.new(size, size * Util.between(0.55, 0.9), size * Util.between(0.7, 1.2))
		local hit = surfaceY(spot[1], spot[2])
		-- A hit high up is the rough rock over the opening, not the pile.
		local base = if hit > GROUND + cave.pileHeight
			then GROUND
			else math.min(hit, GROUND + cave.pileHeight - dimensions.Y)
		Util.part({
			Name = "CaveRock",
			Size = dimensions,
			CFrame = CFrame.new(spot[1], base + dimensions.Y * 0.5, spot[2]) * CFrame.Angles(
				math.rad(Util.roll(-15, 15)),
				Util.random() * math.pi * 2,
				math.rad(Util.roll(-15, 15))
			),
			Color = variedColour(hills.riseColours[2], hills.slabColourVariation),
			Material = Enum.Material.Slate,
			Parent = parent,
		})
	end
end

-- The Hills: walkable rock goes in `Hills` (seen by the ground ray, with
-- the terrain); cacti and lanterns in `HillsDecor`.
local function buildHills()
	local hills = Instance.new("Folder")
	hills.Name = "Hills"
	hills.Parent = folder
	local decor = Instance.new("Folder")
	decor.Name = "HillsDecor"
	decor.Parent = folder
	local terrain = workspace.Terrain
	local grid = MapRules.hillsGrid(Map, HillsShape)
	local caveRocks = caveRockSpots()
	hillsGround(terrain, grid, caveRocks)
	hillsRock(terrain, grid)
	hillsArches(hills, grid)
	hillsSlabs(hills)
	hillsRamps(hills)
	hillsRidge(hills)
	hillsTunnelWalls(hills)
	hillsCliffWall(hills)
	-- Things set on the built surface.
	surfaceParams.FilterDescendantsInstances = { decor }
	hillsLanterns(decor)
	hillsBoulders(hills)
	hillsCave(hills, caveRocks)
	hillsCacti(decor, caveRocks)
	print(
		string.format(
			"Hills: %d cacti, feet from %.1f to %.1f studs high; %d surface rays missed",
			cactusCount,
			cactusLowest,
			cactusHighest,
			surfaceMisses
		)
	)
end

-- A flat octagon deck of wooden planks, `size` across, top at `top`, a flat
-- side facing along `out`: a middle strip, a piece each end of it, and four
-- corner wedges (no pieces overlap, so the plank texture doesn't flicker).
local function octagonDeck(
	parent: Instance,
	centre: Vector3,
	out: Vector3,
	size: number,
	thickness: number,
	top: number,
	colour: Color3
)
	local face = size * math.tan(math.rad(22.5))
	local corner = (size - face) / 2
	local frame = CFrame.lookAt(
		Vector3.new(centre.X, top - thickness / 2, centre.Z),
		Vector3.new(centre.X, top - thickness / 2, centre.Z) + out
	)
	local function piece(offsetX: number, offsetZ: number, sizeX: number, sizeZ: number)
		Util.part({
			Name = "Deck",
			Size = Vector3.new(sizeX, thickness, sizeZ),
			CFrame = frame * CFrame.new(offsetX, 0, offsetZ),
			Color = colour,
			Material = Enum.Material.WoodPlanks,
			Parent = parent,
		})
	end
	piece(0, 0, size, face)
	local endOffset = face / 2 + corner / 2
	piece(0, endOffset, face, corner)
	piece(0, -endOffset, face, corner)
	-- Corner wedges lie flat: the wedge's X axis points up, its right angle
	-- sits at the inner corner of each quarter.
	for _, signX in { -1, 1 } do
		for _, signZ in { -1, 1 } do
			local yAxis, zAxis
			if signX == signZ then
				yAxis, zAxis = Vector3.new(signX, 0, 0), Vector3.new(0, 0, -signZ)
			else
				yAxis, zAxis = Vector3.new(0, 0, signZ), Vector3.new(-signX, 0, 0)
			end
			local wedge = Instance.new("WedgePart")
			wedge.Name = "Deck"
			wedge.Anchored = true
			wedge.Size = Vector3.new(thickness, corner, corner)
			local corner_ = CFrame.fromMatrix(
				Vector3.new(signX * endOffset, 0, signZ * endOffset),
				Vector3.yAxis,
				yAxis,
				zAxis
			)
			wedge.CFrame = frame * corner_
			wedge.Color = colour
			wedge.Material = Enum.Material.WoodPlanks
			wedge.TopSurface = Enum.SurfaceType.Smooth
			wedge.BottomSurface = Enum.SurfaceType.Smooth
			wedge.Parent = parent
		end
	end
end

-- A cylinder from a to b.
local function beam(
	parent: Instance,
	name: string,
	a: Vector3,
	b: Vector3,
	diameter: number,
	colour: Color3,
	material: Enum.Material
)
	return Util.part({
		Name = name,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new((b - a).Magnitude, diameter, diameter),
		CFrame = CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.rad(90), 0),
		Color = colour,
		Material = material,
		Parent = parent,
	})
end

-- A leaf ball for looks: plants and shots pass through it.
local function leafBall(parent: Instance, name: string, position: Vector3, size: number)
	Util.part({
		Name = name,
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(size, size, size),
		Position = position,
		Color = LEAVES,
		Material = Enum.Material.Grass,
		CanCollide = false,
		CanQuery = false,
		Parent = parent,
	})
end

-- The tall tree's extra parts (build 26Y, Map.Forest.tallTree): one more
-- trunk piece as big as the upper trunk, a branch with its puff, a leaf
-- tuft on top with still fruit balls, a fourth deck with autumn leaves
-- lying on it, and a round platform round the new trunk piece.
local function buildTallTree(
	model: Model,
	bigTree: any,
	fruitColour: Color3,
	fruitSize: number,
	deckColour: Color3
)
	local forest = Map.Forest
	local info = forest.tallTree
	local tall = bigTree.tall
	local trunkX, trunkZ = bigTree.trunk[1], bigTree.trunk[2]
	beam(
		model,
		"TopTrunk",
		Vector3.new(trunkX, tall.base, trunkZ),
		Vector3.new(trunkX, tall.top, trunkZ),
		forest.upperTrunkDiameter,
		BARK,
		Enum.Material.Wood
	)
	local branch = tall.branch
	local tip = Vector3.new(branch.tip[1], branch.tip[2], branch.tip[3])
	beam(
		model,
		"Branch",
		Vector3.new(branch.base[1], branch.base[2], branch.base[3]),
		tip,
		branch.thickness,
		BARK,
		Enum.Material.Wood
	)
	leafBall(model, "BranchLeaves", tip, branch.puff)
	local tuft = tall.tuft
	local tuftAt = Vector3.new(tuft.x, tuft.y, tuft.z)
	leafBall(model, "Tuft", tuftAt, tuft.size)
	-- Still fruit balls round the tuft's sides and underside, like the
	-- tree's other fruit for looks.
	for i = 1, info.tuftFruit do
		local angle = (i + Util.between(-0.3, 0.3)) / info.tuftFruit * math.pi * 2
		local up = Util.between(forest.decorFruitLowest, forest.decorFruitHighest)
		local across = math.sqrt(1 - up * up)
		local direction = Vector3.new(math.cos(angle) * across, up, math.sin(angle) * across)
		local distance = tuft.size / 2 + fruitSize / 2 - fruitSize * forest.decorFruitSink
		Util.part({
			Name = "LeafFruit",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * fruitSize,
			Position = tuftAt + direction * distance,
			Color = fruitColour,
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			Parent = model,
		})
	end
	-- The fourth deck, with a scattering of autumn leaves on it.
	local deck = tall.deck
	local centre = Vector3.new(deck.x, 0, deck.z)
	octagonDeck(
		model,
		centre,
		Vector3.new(deck.out[1], 0, deck.out[2]),
		forest.deckSize,
		forest.deckThickness,
		deck.top,
		deckColour
	)
	local leaves = Instance.new("Model")
	leaves.Name = "DeckLeaves"
	local half = forest.deckSize / 2
	local placed = 0
	for i = 1, info.deckLeaves * 20 do
		if placed >= info.deckLeaves then
			break
		end
		local lx = deck.x + Util.between(-half, half)
		local lz = deck.z + Util.between(-half, half)
		local fromTrunk = math.sqrt((lx - trunkX) ^ 2 + (lz - trunkZ) ^ 2)
		if
			MapRules.onTallDeck(Map, tall, lx, lz, 1)
			and fromTrunk > forest.trunkDiameter / 2 + 0.5
		then
			placed += 1
			local length = if Util.random() < forest.bigLeafShare
				then Util.between(forest.leafMaxLength, forest.bigLeafMaxLength)
				else Util.between(forest.leafMinLength, forest.leafMaxLength)
			local tilt = math.rad(forest.leafTiltDegrees)
			local leaf = Util.part({
				Name = "Leaf",
				Size = Vector3.new(0.1, length, length * forest.leafWidthShare),
				-- Each a hair above the last, so overlapping leaves don't flicker.
				CFrame = CFrame.new(lx, deck.top + forest.leafLift + 0.002 * i, lz)
					* CFrame.Angles(0, Util.random() * math.pi * 2, 0)
					* CFrame.Angles(Util.between(-tilt, tilt), 0, math.rad(90)),
				Color = Util.colour(Util.pick(forest.leafColours)),
				Material = Enum.Material.SmoothPlastic,
				CastShadow = false,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				Parent = leaves,
			})
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Cylinder
			mesh.Parent = leaf
		end
	end
	leaves.Parent = model
	-- The round platform: a flat disc round the new trunk piece.
	Util.part({
		Name = "TopPlatform",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(info.ringThickness, info.ringDiameter, info.ringDiameter),
		CFrame = CFrame.new(trunkX, tall.ringTop - info.ringThickness / 2, trunkZ)
			* CFrame.Angles(0, 0, math.rad(90)),
		Color = deckColour,
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})
end

-- The forest's three big trees: trunk and crown, a branch and a deck for
-- each level with leaves under it, and a rock to climb up to the low deck.
local function buildBigTrees(parent: Instance, layout: any)
	local forest = Map.Forest
	-- The climbing rocks, in their own folder (no wait between jumps on
	-- them; see MapBuilder.onClimbRock).
	local climbRocks = Instance.new("Folder")
	climbRocks.Name = "ClimbRocks"
	climbRocks.Parent = parent
	climbParams.FilterDescendantsInstances = { climbRocks }
	local deckColour = Util.colour(forest.deckColour)
	for index, bigTree in layout.trees do
		local model = Instance.new("Model")
		model.Name = "BigTree" .. index
		local trunkX, trunkZ = bigTree.trunk[1], bigTree.trunk[2]
		beam(
			model,
			"Trunk",
			Vector3.new(trunkX, GROUND, trunkZ),
			Vector3.new(trunkX, GROUND + forest.trunkTop, trunkZ),
			forest.trunkDiameter,
			BARK,
			Enum.Material.Wood
		)
		local topOfTrunk = GROUND + forest.trunkTop + forest.upperTrunkLength
		beam(
			model,
			"UpperTrunk",
			Vector3.new(trunkX, GROUND + forest.trunkTop, trunkZ),
			Vector3.new(trunkX, topOfTrunk, trunkZ),
			forest.upperTrunkDiameter,
			BARK,
			Enum.Material.Wood
		)
		leafBall(
			model,
			"Crown",
			Vector3.new(trunkX, GROUND + forest.trunkTop, trunkZ),
			forest.crownSize
		)
		leafBall(
			model,
			"TopCrown",
			Vector3.new(trunkX, topOfTrunk + forest.topCrownLift, trunkZ),
			forest.topCrownSize
		)
		-- Branches up the tree, the first pointing away from the high deck,
		-- each next one turned further round, each ending in a leaf puff.
		for i, branch in bigTree.branches do
			local base = Vector3.new(branch.base[1], branch.base[2], branch.base[3])
			local tip = Vector3.new(branch.tip[1], branch.tip[2], branch.tip[3])
			beam(model, "Branch", base, tip, branch.thickness, BARK, Enum.Material.Wood)
			leafBall(model, "BranchLeaves", tip, forest.branches[i].puff)
		end
		-- Fruit in the leaves for looks (build 16Y: plain balls, the colour
		-- of the tree's fruit model's body, as big as the fruit to eat),
		-- still, on the puffs' sides and undersides.
		local fruitInfo = FruitModels.byPowerUp[forest.treeFruit[index]]
		local fruitColour = Util.colour(fruitInfo.colours[fruitInfo.body])
		local fruitSize = FruitModels.height
		for _ = 1, forest.decorFruit do
			local puff = Util.pick(bigTree.puffs)
			local angle = Util.random() * math.pi * 2
			local up = Util.between(forest.decorFruitLowest, forest.decorFruitHighest)
			local across = math.sqrt(1 - up * up)
			local direction = Vector3.new(math.cos(angle) * across, up, math.sin(angle) * across)
			local distance = puff.size / 2 + fruitSize / 2 - fruitSize * forest.decorFruitSink
			Util.part({
				Name = "LeafFruit",
				Shape = Enum.PartType.Ball,
				Size = Vector3.one * fruitSize,
				Position = Vector3.new(puff.x, puff.y, puff.z) + direction * distance,
				Color = fruitColour,
				Material = Enum.Material.SmoothPlastic,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				Parent = model,
			})
		end
		for _, deck in bigTree.decks do
			local centre = Vector3.new(deck.x, 0, deck.z)
			local out = Vector3.new(deck.out[1], 0, deck.out[2])
			octagonDeck(
				model,
				centre,
				out,
				forest.deckSize,
				forest.deckThickness,
				deck.top,
				deckColour
			)
		end
		local tall = bigTree.tall
		if tall then
			buildTallTree(model, bigTree, fruitColour, fruitSize, deckColour)
		end
		-- The rock pile beside the low deck, running out from it.
		local rocks = bigTree.rocks
		local start = Vector3.new(rocks.x, GROUND + forest.rockLift, rocks.z)
		local pileFrame = CFrame.lookAt(start, start + Vector3.new(rocks.out[1], 0, rocks.out[2]))
		for _, piece in forest.rockPile do
			Util.part({
				Name = "Rock",
				Size = Vector3.new(piece.width, piece.height, piece.depth),
				CFrame = pileFrame * CFrame.new(
					piece.side + Util.between(-forest.rockJitter, forest.rockJitter),
					piece.height / 2,
					-piece.out + Util.between(-forest.rockJitter, forest.rockJitter)
				) * CFrame.Angles(
					0,
					math.rad(Util.between(-forest.rockTurnDegrees, forest.rockTurnDegrees)),
					0
				),
				Color = variedColour(Map.Hills.riseColours[2], Map.Hills.slabColourVariation),
				Material = Enum.Material.Slate,
				Parent = climbRocks,
			})
		end
		-- A thin shard leaning in on the big block's side.
		local shard = forest.rockShard
		local lean = math.rad(shard.leanDegrees)
		Util.part({
			Name = "Rock",
			Size = Vector3.new(shard.width, shard.height, shard.depth),
			CFrame = pileFrame
				* CFrame.new(shard.side, shard.height / 2 * math.cos(lean), -shard.out)
				* CFrame.Angles(0, 0, lean),
			Color = variedColour(Map.Hills.riseColours[2], Map.Hills.slabColourVariation),
			Material = Enum.Material.Slate,
			Parent = climbRocks,
		})
		-- Loose rocks round the sides.
		for _ = 1, Util.roll(forest.looseRocksMin, forest.looseRocksMax) do
			local size = Util.between(forest.looseRockMinSize, forest.looseRockMaxSize)
			local side = Util.between(forest.looseRockMinSide, forest.looseRockMaxSide)
				* (if Util.random() < 0.5 then -1 else 1)
			local out = Util.between(forest.looseRockMinOut, forest.looseRockMaxOut)
			local height = size
				* Util.between(forest.looseRockMinHeightShare, forest.looseRockMaxHeightShare)
			Util.part({
				Name = "LooseRock",
				Size = Vector3.new(size, height, size),
				-- Sunk a little into the ground.
				CFrame = pileFrame
					* CFrame.new(side, height / 2 - forest.looseRockSink, -out)
					* CFrame.Angles(0, Util.random() * math.pi * 2, 0),
				Color = variedColour(Map.Hills.riseColours[2], Map.Hills.slabColourVariation),
				Material = Enum.Material.Slate,
				Parent = climbRocks,
			})
		end
		model.Parent = parent
	end
	local forestCfg = Map.Forest
	for _, bridge in layout.bridges do
		local from = Vector3.new(bridge.from[1], 0, bridge.from[2])
		local to = Vector3.new(bridge.to[1], 0, bridge.to[2])
		ropeBridgeModel({
			parent = parent,
			centre = (from + to) / 2,
			along = (to - from).Unit,
			length = (to - from).Magnitude,
			endHeight = bridge.top,
			sag = forestCfg.bridgeSag,
			ramps = false,
			postBase = bridge.top + forestCfg.bridgeSink,
			postDiameter = forestCfg.bridgePostDiameter,
			postHeight = forestCfg.bridgePostHeight,
		})
	end
end

-- One hollow log: an arched shell of bark round a tunnel-sized inside
-- with a flat floor on the ground, lined with lighter wood inside and on
-- the cut ends, with a broken branch stub or two.
local function hollowLog(parent: Instance, log: any, layout: any, index: number)
	local forest = Map.Forest
	local model = Instance.new("Model")
	model.Name = "HollowLog"
	local axis = if log.alongZ then Vector3.zAxis else Vector3.xAxis
	local across = if log.alongZ then Vector3.xAxis else Vector3.zAxis
	local origin = Vector3.new(log.x, GROUND, log.z)
	local function point(p: { number }): Vector3
		return across * p[1] + Vector3.yAxis * p[2]
	end
	-- A block filling each piece between two matching lines of the cross
	-- section, `length` long, its middle `shift` along the log.
	local function ring(
		inner: { { number } },
		outer: { { number } },
		length: number,
		shift: number,
		colour: Color3,
		name: string
	)
		for i = 1, #inner - 1 do
			local startMid = (point(inner[i]) + point(outer[i])) / 2
			local endMid = (point(inner[i + 1]) + point(outer[i + 1])) / 2
			local innerMid = (point(inner[i]) + point(inner[i + 1])) / 2
			local outerMid = (point(outer[i]) + point(outer[i + 1])) / 2
			local chord = endMid - startMid
			local thickness = (outerMid - innerMid).Magnitude
			local xVector = chord.Unit
			local yVector = (outerMid - innerMid).Unit
			-- Square the thickness direction to the chord.
			yVector = (yVector - xVector * yVector:Dot(xVector)).Unit
			local centre = origin + (startMid + endMid) / 2 + axis * shift
			-- A little longer than the chord so the pieces meet with no gaps.
			Util.part({
				Name = name,
				Size = Vector3.new(chord.Magnitude + forest.logLining, thickness, length),
				CFrame = CFrame.fromMatrix(centre, xVector, yVector),
				Color = colour,
				Material = Enum.Material.Wood,
				Parent = model,
			})
		end
	end
	local bark = Util.colour(forest.barkColour)
	local inside = Util.colour(forest.logInsideColour)
	local tunnel, liningOuter = MapRules.hollowLogSection(Map, 0)
	local shellInner, shellOuter = MapRules.hollowLogSection(Map, -forest.logLining)
	ring(shellInner, shellOuter, log.length, 0, bark, "Bark")
	ring(tunnel, shellInner, log.length, 0, inside, "Inside")
	local chameleon = CreaturesConfig.chameleon
	local spotKind = chameleon.logSpots[index] or "top"
	if spotKind == "top" then
		-- A chameleon's perch (build 26N): on top, `logAlong` of the way
		-- from the middle to an end (clear of the branches), facing along it.
		local top = 0
		for _, p in shellOuter do
			top = math.max(top, p[2])
		end
		table.insert(perchLogs, {
			kind = "log",
			position = origin + axis * (chameleon.logAlong * log.length / 2) + Vector3.yAxis * top,
			up = Vector3.yAxis,
			forward = axis,
		})
	end
	for _, side in { -1, 1 } do
		ring(
			tunnel,
			liningOuter,
			forest.logLining,
			side * (log.length / 2 + forest.logLining / 2),
			inside,
			"CutEnd"
		)
		-- Invisible wall across the opening: only plants too big for the
		-- log bump it.
		ensureCollisionGroups()
		Util.part({
			Name = "LogEndWall",
			Size = across * forest.logInnerWidth
				+ Vector3.yAxis * forest.logClearance
				+ axis * forest.logLining,
			Position = origin
				+ Vector3.yAxis * (forest.logClearance / 2)
				+ axis * side * (log.length / 2 + forest.logLining / 2),
			Transparency = 1,
			CanCollide = true,
			CanQuery = false,
			CanTouch = false,
			CollisionGroup = forest.logWallGroup,
			Parent = model,
		})
	end
	-- Branches leaning towards the top end, thickest at the bottom end.
	local branchPerch = spotKind == "lowBranch"
	for _, branch in forest.logBranches do
		local around = MapRules.logBranchAround(Map, layout, log, branch)
		local base, tip = MapRules.logBranch(Map, log, branch, around)
		if branchPerch and branch.low then
			-- Chameleon on top of the first low branch, facing out along it.
			branchPerch = false
			local from = Vector3.new(base[1], base[2], base[3])
			local to = Vector3.new(tip[1], tip[2], tip[3])
			table.insert(perchLogs, {
				kind = "log",
				position = from:Lerp(to, chameleon.logBranchShare)
					+ Vector3.yAxis * (branch.thickness / 2),
				up = Vector3.yAxis,
				forward = (to - from).Unit,
			})
		end
		beam(
			model,
			"Branch",
			Vector3.new(base[1], base[2], base[3]),
			Vector3.new(tip[1], tip[2], tip[3]),
			branch.thickness,
			bark,
			Enum.Material.Wood
		)
	end
	-- The broken off top lying past the top end: one even log on the
	-- ground, a lighter cut at its near end, and one branch.
	local topBase, topTip = MapRules.logTopPiece(Map, log)
	local wide = Vector3.new(topBase[1], GROUND, topBase[2])
	local narrow = Vector3.new(topTip[1], GROUND, topTip[2])
	local direction = (narrow - wide).Unit
	local topDiameter = forest.logTopDiameter
	local lift = Vector3.yAxis * (topDiameter / 2)
	beam(model, "FallenTop", wide + lift, narrow + lift, topDiameter, bark, Enum.Material.Wood)
	if spotKind == "fallenTop" then
		-- Chameleon on top of the broken off piece, facing along it.
		table.insert(perchLogs, {
			kind = "log",
			position = wide:Lerp(narrow, chameleon.fallenTopAlong) + Vector3.yAxis * topDiameter,
			up = Vector3.yAxis,
			forward = direction,
		})
	end
	Util.part({
		Name = "FallenTopCut",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(
			forest.logLining,
			topDiameter - forest.logLining,
			topDiameter - forest.logLining
		),
		CFrame = CFrame.lookAt(wide + lift, wide + lift + direction)
			* CFrame.new(0, 0, forest.logLining / 2)
			* CFrame.Angles(0, math.rad(90), 0),
		Color = inside,
		Material = Enum.Material.Wood,
		Parent = model,
	})
	local branchShare = forest.logTopBranchAlong
	local branchDiameter = topDiameter
	-- Out of the side away from the hollow log, level with the ground at
	-- the piece's middle height, sunk by the piece's radius, angled
	-- towards the narrow end.
	local side = Vector3.new(-direction.Z, 0, direction.X)
	if side:Dot(wide - origin) < 0 then
		side = -side
	end
	local branchBase = wide
		+ direction * (forest.logTopLength * branchShare)
		+ Vector3.yAxis * (branchDiameter / 2)
	local turn = math.rad(forest.logTopBranchTurnDegrees)
	local branchDirection = direction * math.cos(turn) + side * math.sin(turn)
	beam(
		model,
		"Branch",
		branchBase,
		branchBase + branchDirection * forest.logTopBranchLength,
		forest.logTopBranchThickness,
		bark,
		Enum.Material.Wood
	)
	model.Parent = parent
end

local function buildHollowLogs()
	local logs = Instance.new("Folder")
	logs.Name = "HollowLogs"
	logs.Parent = folder
	local layout = MapRules.forestLayout(Map)
	for index, log in Map.Forest.logs do
		hollowLog(logs, log, layout, index)
	end
end

-- Flat stacked ovals (like the potting shed's mud), `across` wide at the
-- bottom, each `shrink` smaller, lying `lift` above the grass at (x, z).
local function groundStain(
	parent: Instance,
	name: string,
	x: number,
	z: number,
	across: number,
	rings: number,
	shrink: number,
	lift: number
)
	local shed = Map.Grassland.shed
	local y = grassSurfaceY(x, z) + lift
	local size = 1
	for ring = 1, rings do
		local mud = Util.part({
			Name = name,
			Size = Vector3.new(0.1, across * size, across * size),
			CFrame = CFrame.new(x, y + 0.02 * ring, z) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Util.colour(shed.floorColour),
			Material = (Enum.Material :: any)[shed.floorMaterial],
			Transparency = shed.mudTransparency,
			CastShadow = false,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			Parent = parent,
		})
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Cylinder
		mesh.Parent = mud
		size *= shrink
	end
end

-- Fallen autumn leaves round a big tree's trunk at (x, z): flat ovals of
-- varied sizes, thicker near the trunk, on the grass. `inner` (default the
-- trunk's radius) is where they start; with `maxZ` only leaves on the
-- smaller z side of it are kept (the forest gate's leaves stay inside).
local function leafCircle(parent: Instance, x: number, z: number, inner: number?, maxZ: number?)
	local forest = Map.Forest
	local model = Instance.new("Model")
	model.Name = "FallenLeaves"
	local from = inner or forest.trunkDiameter / 2
	for i = 1, forest.leafCount do
		local lx, lz
		repeat
			local angle = Util.random() * math.pi * 2
			local distance = from
				+ (forest.leafRingRadius - from) * Util.random() ^ forest.leafCrowding
			lx, lz = x + math.cos(angle) * distance, z + math.sin(angle) * distance
		until maxZ == nil or lz <= maxZ
		local length = if Util.random() < forest.bigLeafShare
			then Util.between(forest.leafMaxLength, forest.bigLeafMaxLength)
			else Util.between(forest.leafMinLength, forest.leafMaxLength)
		local tilt = math.rad(forest.leafTiltDegrees)
		local leaf = Util.part({
			Name = "Leaf",
			Size = Vector3.new(0.1, length, length * forest.leafWidthShare),
			-- Each a hair above the last, so overlapping leaves don't flicker.
			CFrame = CFrame.new(lx, grassSurfaceY(lx, lz) + forest.leafLift + 0.002 * i, lz)
				* CFrame.Angles(0, Util.random() * math.pi * 2, 0)
				* CFrame.Angles(Util.between(-tilt, tilt), 0, math.rad(90)),
			Color = Util.colour(Util.pick(forest.leafColours)),
			Material = Enum.Material.SmoothPlastic,
			CastShadow = false,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			Parent = model,
		})
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Cylinder
		mesh.Parent = leaf
	end
	model.Parent = parent
end

local function buildForest()
	local forest = Instance.new("Folder")
	forest.Name = "Forest"
	forest.Parent = folder
	local config = Map.Forest
	-- Terrain grass first, so the leaves and mud can sit on it.
	local territory = Map.territories.Forest
	grassGround(territory.signX, territory.signZ, function(x, z)
		return MapRules.forestGrassGround(Map, x, z)
	end)
	local layout = MapRules.forestLayout(Map)
	buildBigTrees(forest, layout)
	for _, bigTree in layout.trees do
		leafCircle(forest, bigTree.trunk[1], bigTree.trunk[2])
	end
	local apple = PickupsConfig.goldenApple
	local placed = 0
	local tries = 0
	while placed < config.trees and tries < config.trees * 20 do
		tries += 1
		local x, z = MapRules.randomPointIn(Map, "Forest", Util.random)
		local height = if Util.random() < config.bigTreeShare
			then Util.between(config.bigTreeMinHeight, config.bigTreeMaxHeight)
			else Util.between(config.treeMinHeight, config.treeMaxHeight)
		local crown = height
			* config.treeCrownShare
			* (1 + Util.between(-config.treeCrownJitter, config.treeCrownJitter))
		local fromApple = math.sqrt((x - apple.x) ^ 2 + (z - apple.z) ^ 2)
		if
			MapRules.forestTreeClear(Map, layout, x, z, crown)
			and fromApple > apple.clear + crown / 2
			and TestArenaRules.isClear(Map, TestArenaConfig, x, z, crown / 2)
		then
			tree(forest, x, z, height, crown, height * config.treeTrunkShare)
			groundStain(
				forest,
				"TreeMud",
				x,
				z,
				crown * config.treeMudShare,
				config.treeMudRings,
				config.treeMudShrink,
				Map.Grassland.shed.mudLift
			)
			placed += 1
		end
	end
end

-- The collision group for a plant's parts: its level's (the
-- `CollisionLevel` attribute, set by `setPlantLevel`).
local function plantGroupOf(model: Model): string
	local level = model:GetAttribute("CollisionLevel")
	return plantGroup(if type(level) == "number" then level else 1)
end

-- Puts a plant's parts (and any added later) in its level's collision
-- group, so the invisible walls stop the right plants.
function MapBuilder.joinPlantGroup(model: Model)
	ensureCollisionGroups()
	local function join(item: Instance)
		if item:IsA("BasePart") then
			item.CollisionGroup = plantGroupOf(model)
		end
	end
	for _, item in model:GetDescendants() do
		join(item)
	end
	model.DescendantAdded:Connect(join)
end

-- Moves a plant's parts to the collision group of its `level`.
function MapBuilder.setPlantLevel(model: Model, level: number)
	ensureCollisionGroups()
	model:SetAttribute("CollisionLevel", level)
	local group = plantGroupOf(model)
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			item.CollisionGroup = group
		end
	end
end

-- A copy of a model kept in ServerStorage, with any scripts taken out
-- (Creator Store models can carry them), or nil with a warning.
local function storedModel(name: string): Model?
	local source = ServerStorage:FindFirstChild(name)
	if source == nil or not source:IsA("Model") then
		warn(`[MapBuilder] ServerStorage has no model named {name}; using plain stand-ins.`)
		return nil
	end
	local model = source:Clone()
	for _, item in model:GetDescendants() do
		if item:IsA("LuaSourceContainer") then
			item:Destroy()
		end
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
		end
	end
	return model
end

-- The parts copied to build a pen fence, by kind (post, cap, rail,
-- picket), from the fence model. nil if the model or a piece is missing.
local fencePieces: { [string]: BasePart }? = nil
local fencePiecesTried = false
local function penFencePieces(): { [string]: BasePart }?
	if fencePiecesTried then
		return fencePieces
	end
	fencePiecesTried = true
	local fence = Map.Grassland.penFence
	local model = storedModel(fence.modelName)
	if model == nil then
		return nil
	end
	local pieces = {}
	for kind, name in fence.pieces do
		local part = model:FindFirstChild(name, true)
		if part == nil or not part:IsA("BasePart") then
			warn(`[MapBuilder] The fence model has no part named {name}; using plain posts.`)
			return nil
		end
		pieces[kind] = part
	end
	fencePieces = pieces
	return pieces
end

-- Height above the flat ground of the middle of the visible pen post: the
-- rails, pickets and gate centre on it.
local function penFenceMiddle(pieces: { [string]: BasePart }, heightScale: number?): number
	local fence = Map.Grassland.penFence
	local postTop = pieces.post.Size.Y * (heightScale or fence.heightScale)
	return (fence.groundShow + postTop) / 2
end

-- One straight run of pen fence from (x0, z0) to (x1, z1): posts with caps
-- at each end of each section, two rails and pickets between, and an
-- invisible wall the plants can't walk through.
local function penFenceRun(
	parent: Instance,
	run: { number },
	pieces: { [string]: BasePart }?,
	heightScale: number?
)
	local fence = Map.Grassland.penFence
	local x0, z0, x1, z1 = run[1], run[2], run[3], run[4]
	local length = math.sqrt((x1 - x0) ^ 2 + (z1 - z0) ^ 2)
	if length < 0.01 then
		return
	end
	-- Facing along the run: the pieces' long side is their x.
	local turn = CFrame.lookAt(Vector3.zero, Vector3.new(x1 - x0, 0, z1 - z0))
		* CFrame.Angles(0, math.rad(90), 0)
	local function at(share: number, height: number): CFrame
		return CFrame.new(x0 + (x1 - x0) * share, GROUND + height, z0 + (z1 - z0) * share)
			* turn.Rotation
	end
	Util.part({
		Name = "PenWall",
		Size = Vector3.new(length, fence.wallHeight, fence.wallThickness),
		CFrame = at(0.5, fence.wallHeight / 2),
		Transparency = 1,
		CanCollide = true,
		CanTouch = false,
		CollisionGroup = fence.wallGroup,
		Parent = parent,
	})
	local up, thick = heightScale or fence.heightScale, fence.thicknessScale
	if pieces == nil then
		local count = math.max(1, math.round(length / fence.plainPostStep))
		for i = 0, count do
			Util.part({
				Name = "FencePost",
				Size = Vector3.new(0.6, 3, 0.6),
				CFrame = at(i / count, 1.5),
				Color = Color3.fromRGB(200, 180, 140),
				Material = Enum.Material.Wood,
				CanCollide = false,
				Parent = parent,
			})
		end
		return
	end
	local function piece(kind: string, share: number, height: number, long: number?, lift: number?)
		local source = pieces[kind]
		local copy = source:Clone()
		local size = source.Size
		copy.Size = Vector3.new(long or size.X * thick, size.Y * up, size.Z * thick)
		copy.CFrame = at(share, height * up + (lift or 0))
		copy.Parent = parent
	end
	local beamLift = penFenceMiddle(pieces, up) - fence.beamMiddle * up
	local sections = math.max(1, math.round(length / fence.sectionLength))
	local section = length / sections
	for i = 0, sections do
		local share = i / sections
		piece("post", share, pieces.post.Size.Y / 2)
		piece("cap", share, fence.capCentre)
	end
	for i = 0, sections - 1 do
		local middle = (i + 0.5) / sections
		local topRail = -math.huge
		for _, height in fence.railHeights do
			piece("rail", middle, height, section, beamLift)
			topRail = math.max(topRail, height)
		end
		-- A chameleon's perch (build 26N, Wylie): on the top rail, in the
		-- middle of the section (over the white pickets), facing along it.
		local list = perchCaps[currentPen]
		if list then
			table.insert(list, {
				kind = "fence",
				position = at(middle, topRail * up + beamLift).Position
					+ Vector3.yAxis * (pieces.rail.Size.Y * up / 2),
				up = Vector3.yAxis,
				forward = Vector3.new(x1 - x0, 0, z1 - z0).Unit,
			})
		end
		for k = 1, fence.picketsPerSection do
			local share = (i + (k - 0.5) / fence.picketsPerSection) / sections
			piece("picket", share, fence.picketCentre, nil, beamLift)
		end
	end
end

-- The fence round a cow pen, with a shut gate in the side facing the map's
-- middle. The gate fills its gap and has its own invisible wall.
local function buildPenFence(parent: Instance, field: any)
	ensureCollisionGroups()
	currentPen += 1
	perchCaps[currentPen] = {}
	local fence = Map.Grassland.penFence
	local model = Instance.new("Model")
	model.Name = "PenFence"
	model.Parent = parent
	local pieces = penFencePieces()
	local gate = if pieces then storedModel(fence.gateModelName) else nil
	local gateWidth = 0
	if gate then
		gate:ScaleTo(gate:GetScale() * fence.gateScale)
		local _, size = gate:GetBoundingBox()
		gateWidth = math.max(size.X, size.Z)
	end
	local runs, middle, alongX = MapRules.penFenceRuns(field, gateWidth)
	for _, run in runs do
		penFenceRun(model, run, pieces)
	end
	if gate then
		local box, size = gate:GetBoundingBox()
		-- Turn the gate so its long side runs along the fence.
		local longAlongX = size.X >= size.Z
		local spin = if longAlongX == alongX then 0 else math.rad(90)
		local target = CFrame.new(middle[1], GROUND + penFenceMiddle(pieces :: any), middle[2])
			* CFrame.Angles(0, spin, 0)
		gate:PivotTo(target * box:ToObjectSpace(gate:GetPivot()))
		gate.Name = "PenGate"
		-- A cow walking home pushes it open (build 26Q): it swings about
		-- its hinge end (`GateHinge`) from its shut pivot (`GateRest`),
		-- `GateSign` the way that turns it into the pen. The server sets
		-- `OpenAt` and `ShutAt`; Controllers/PenGates swings it.
		local _, out, along = MapRules.penGate(field)
		local hinge = Vector3.new(
			middle[1] - along[1] * gateWidth / 2,
			GROUND,
			middle[2] - along[2] * gateWidth / 2
		)
		gate:SetAttribute("GateHinge", hinge)
		gate:SetAttribute("GateRest", gate:GetPivot())
		gate:SetAttribute("GateSign", MapRules.gateSwingSign(along, out))
		CollectionService:AddTag(gate, fence.gateTag)
		penGates[field] = gate
		gate.Parent = model
		Util.part({
			Name = "PenWall",
			Size = Vector3.new(gateWidth, fence.wallHeight, fence.wallThickness),
			CFrame = CFrame.new(middle[1], GROUND + fence.wallHeight / 2, middle[2])
				* CFrame.Angles(0, if alongX then 0 else math.rad(90), 0),
			Transparency = 1,
			CanCollide = true,
			CanTouch = false,
			CollisionGroup = fence.wallGroup,
			Parent = model,
		})
	end
end

-- Hay bale stacks: each bale a block of yellow wood (its grain gives the
-- sides stripes) with a yellow grass cap on each end.
local function buildHayBales(parent: Instance)
	local hay = Map.Grassland.hayBales
	local model = Instance.new("Model")
	model.Name = "HayBales"
	model.Parent = parent
	local long, wide, high = hay.baleSize[1], hay.baleSize[2], hay.baleSize[3]
	local cap = hay.capThickness
	local baleColour = Util.colour(hay.baleColour)
	local capColour = Util.colour(hay.capColour)
	for _, spot in MapRules.hayBaleSpots(hay) do
		-- The bale's long side (its x) along the row.
		local base = CFrame.new(spot[1], GROUND + hay.baseLift + spot[2], spot[3])
			* CFrame.Angles(0, -math.rad(spot[4]), 0)
		Util.part({
			Name = "HayBale",
			Size = Vector3.new(long - cap * 2, wide, high),
			CFrame = base,
			Color = baleColour,
			Material = Enum.Material.Wood,
			Parent = model,
		})
		for _, side in { -1, 1 } do
			Util.part({
				Name = "HayBaleEnd",
				Size = Vector3.new(cap, wide, high),
				CFrame = base * CFrame.new(side * (long - cap) / 2, 0, 0),
				Color = capColour,
				Material = Enum.Material.Grass,
				Parent = model,
			})
		end
	end
end

-- The potting shed: sage green walls with cream trim, a shingle roof, a
-- plank floor, a doorway with an open glazed door in each end and open
-- windows with glazed panels swung out in each long side. Walls and roof
-- go in `ShedWalls` (they stop shots and bites); invisible panes in the
-- windows go in `ShedWindows` (they stop bites only). Invisible walls
-- that only plants bump into keep plant bodies out of the walls. Pots,
-- grass and a bush stand on the north side, bushes on the south.
local function buildShed(parent: Instance)
	local shed = Map.Grassland.shed
	local model = Instance.new("Model")
	model.Name = "PottingShed"
	model.Parent = parent
	local walls = Instance.new("Folder")
	walls.Name = "ShedWalls"
	walls.Parent = folder
	local windows = Instance.new("Folder")
	windows.Name = "ShedWindows"
	windows.Parent = folder
	local wallColour = Util.colour(shed.wallColour)
	local trimColour = Util.colour(shed.trimColour)
	local base = GROUND + shed.floorTop
	local top = base + shed.wallHeight
	local thick = shed.wallThickness
	local cx, cz = (shed.x0 + shed.x1) / 2, (shed.z0 + shed.z1) / 2
	local length, width = shed.x1 - shed.x0, shed.z1 - shed.z0

	local function block(props: { [string]: any }): Part
		props.Parent = props.Parent or walls
		return Util.part(props)
	end
	-- A box from (x0, y0, z0) to (x1, y1, z1).
	local function box(
		x0: number,
		y0: number,
		z0: number,
		x1: number,
		y1: number,
		z1: number,
		props: { [string]: any }
	)
		props.Size = Vector3.new(math.abs(x1 - x0), math.abs(y1 - y0), math.abs(z1 - z0))
		props.Position = Vector3.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
		return block(props)
	end
	-- A wall piece, and its plants-only wall `plantGap` thicker on each
	-- face (`acrossX`: the wall's faces look along x, else along z).
	local fence = Map.Grassland.penFence
	ensureCollisionGroups()
	local function wall(
		x0: number,
		y0: number,
		z0: number,
		x1: number,
		y1: number,
		z1: number,
		acrossX: boolean
	)
		if math.abs(x1 - x0) > 0.01 and math.abs(y1 - y0) > 0.01 and math.abs(z1 - z0) > 0.01 then
			box(x0, y0, z0, x1, y1, z1, {
				Name = "ShedWall",
				Color = wallColour,
				Material = Enum.Material.WoodPlanks,
			})
			local gap = shed.plantGap
			local gx, gz = if acrossX then gap else 0, if acrossX then 0 else gap
			box(
				math.min(x0, x1) - gx,
				y0,
				math.min(z0, z1) - gz,
				math.max(x0, x1) + gx,
				y1,
				math.max(z0, z1) + gz,
				{
					Name = "ShedPlantWall",
					Transparency = 1,
					CanTouch = false,
					CollisionGroup = fence.wallGroup,
					Parent = model,
				}
			)
		end
	end
	-- A glazed panel (window panel or door) hinged at `hinge` (its bottom
	-- corner), `wide` across and `high` tall, lying along `direction`
	-- from the hinge: a frame, an optional cross or solid lower part, glass.
	local glassColour = Util.colour(shed.glassColour)
	local function glazedPanel(
		name: string,
		hinge: Vector3,
		direction: Vector3,
		wide: number,
		high: number,
		thickness: number,
		bar: number,
		cross: number?,
		solidShare: number?,
		collide: boolean
	)
		local middle = hinge + direction * (wide / 2) + Vector3.new(0, high / 2, 0)
		local frame = CFrame.lookAt(middle, middle + direction)
		local function piece(size: Vector3, offset: Vector3, glass: boolean?)
			Util.part({
				Name = name,
				Size = size,
				CFrame = frame * CFrame.new(offset),
				Color = if glass then glassColour else trimColour,
				Material = if glass then Enum.Material.Glass else Enum.Material.SmoothPlastic,
				Transparency = if glass then shed.glassTransparency else 0,
				CanCollide = collide and not glass,
				CanTouch = false,
				Parent = model,
			})
		end
		-- Local z runs along the panel, y up, x through it.
		piece(Vector3.new(thickness, bar, wide), Vector3.new(0, (high - bar) / 2, 0))
		piece(Vector3.new(thickness, bar, wide), Vector3.new(0, -(high - bar) / 2, 0))
		piece(Vector3.new(thickness, high, bar), Vector3.new(0, 0, (wide - bar) / 2))
		piece(Vector3.new(thickness, high, bar), Vector3.new(0, 0, -(wide - bar) / 2))
		local glassBottom = -high / 2
		if solidShare then
			local solid = high * solidShare
			piece(
				Vector3.new(thickness * 0.8, solid, wide),
				Vector3.new(0, -high / 2 + solid / 2, 0)
			)
			piece(Vector3.new(thickness, bar, wide), Vector3.new(0, -high / 2 + solid, 0))
			glassBottom = -high / 2 + solid
		end
		local glassHigh = high / 2 - glassBottom
		if cross then
			local glassMiddle = Vector3.new(0, glassBottom + glassHigh / 2, 0)
			piece(Vector3.new(thickness * 0.8, glassHigh, cross), glassMiddle)
			piece(Vector3.new(thickness * 0.8, cross, wide), glassMiddle)
		end
		piece(
			Vector3.new(thickness * 0.3, glassHigh, wide),
			Vector3.new(0, glassBottom + glassHigh / 2, 0),
			true
		)
	end
	local function trim(x0: number, y0: number, z0: number, x1: number, y1: number, z1: number)
		box(x0, y0, z0, x1, y1, z1, {
			Name = "ShedTrim",
			Color = trimColour,
			Material = Enum.Material.SmoothPlastic,
		})
	end

	-- Floor, under the walls.
	box(shed.x0, GROUND - 1, shed.z0, shed.x1, base, shed.z1, {
		Name = "ShedFloor",
		Color = Util.colour(shed.floorColour),
		Material = (Enum.Material :: any)[shed.floorMaterial],
		Parent = model,
	})

	-- Long walls (north z0, south z1) with windows.
	local w = shed.windowWidth / 2
	local sill, head = base + shed.windowSill, base + shed.windowSill + shed.windowHeight
	local windowSpots = table.clone(shed.windows)
	table.sort(windowSpots)
	local panelOpen = math.rad(shed.panelOpen)
	for _, z in { shed.z0, shed.z1 } do
		local z0, z1 = z - thick / 2, z + thick / 2
		local outward = if z == shed.z0 then -1 else 1
		local from = shed.x0
		for _, along in windowSpots do
			local wx = cx + along
			wall(from, base, z0, wx - w, top, z1, false)
			wall(wx - w, base, z0, wx + w, sill, z1, false)
			wall(wx - w, head, z0, wx + w, top, z1, false)
			from = wx + w
			local t = shed.trimWidth
			local o0, o1 = z0 - t / 2, z1 + t / 2
			trim(wx - w - t, sill - t, o0, wx + w + t, sill, o1)
			trim(wx - w - t, head, o0, wx + w + t, head + t, o1)
			trim(wx - w - t, sill, o0, wx - w, head, o1)
			trim(wx + w, sill, o0, wx + w + t, head, o1)
			box(wx - w, sill, z0, wx + w, head, z1, {
				Name = "ShedWindowPane",
				Transparency = 1,
				CanCollide = false,
				CanTouch = false,
				Parent = windows,
			})
			-- Two panels, hinged at the hole's sides, swung outward.
			local face = z + outward * (thick / 2 + t / 2 + shed.panelThickness / 2)
			for _, side in { -1, 1 } do
				local direction =
					Vector3.new(-side * math.cos(panelOpen), 0, outward * math.sin(panelOpen))
				glazedPanel(
					"ShedWindowPanel",
					Vector3.new(wx + side * w, sill, face),
					direction,
					w,
					shed.windowHeight,
					shed.panelThickness,
					shed.panelBar,
					shed.panelCross,
					nil,
					false
				)
			end
		end
		wall(from, base, z0, shed.x1, top, z1, false)
	end

	-- End walls (west x0, east x1) with a doorway, and the gable above.
	local d = shed.doorWidth / 2
	local doorTop = base + shed.doorHeight
	local doorOpen = math.rad(shed.doorOpen)
	for _, x in { shed.x0, shed.x1 } do
		local x0, x1 = x - thick / 2, x + thick / 2
		wall(x0, base, shed.z0, x1, top, cz - d, true)
		wall(x0, base, cz + d, x1, top, shed.z1, true)
		wall(x0, doorTop, cz - d, x1, top, cz + d, true)
		local t = shed.trimWidth
		local o0, o1 = x0 - t / 2, x1 + t / 2
		trim(o0, doorTop, cz - d - t, o1, doorTop + t, cz + d + t)
		trim(o0, base, cz - d - t, o1, doorTop, cz - d)
		trim(o0, base, cz + d, o1, doorTop, cz + d + t)
		-- The door, hinged at the doorway's north side (shut, it would run
		-- south across it), swung outward most of the way to the wall.
		local outward = if x == shed.x0 then -1 else 1
		local face = x + outward * (thick / 2 + t / 2 + shed.doorThickness / 2)
		glazedPanel(
			"ShedDoor",
			Vector3.new(face, base, cz - d),
			Vector3.new(outward * math.sin(doorOpen), 0, math.cos(doorOpen)),
			shed.doorWidth,
			shed.doorHeight,
			shed.doorThickness,
			shed.doorBar,
			shed.doorCross,
			shed.doorPanelShare,
			true
		)
		-- Mud on the grass outside: ovals centred on the wall line, so only
		-- their outer half shows (the floor covers the rest), `mudLift`
		-- above the terrain grass surface.
		local mudY = grassSurfaceY(x + outward * shed.mudOut / 2, cz) + shed.mudLift
		local size = 1
		for ring = 1, shed.mudRings do
			local mud = Util.part({
				Name = "ShedMud",
				Size = Vector3.new(0.1, shed.mudOut * 2 * size, shed.mudAcross * size),
				CFrame = CFrame.new(x, mudY + 0.02 * ring, cz) * CFrame.Angles(0, 0, math.rad(90)),
				Color = Util.colour(shed.floorColour),
				Material = (Enum.Material :: any)[shed.floorMaterial],
				Transparency = shed.mudTransparency,
				CastShadow = false,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				Parent = model,
			})
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Cylinder
			mesh.Parent = mud
			size *= shed.mudShrink
		end
		-- The gable: two wedges, high edge (their +z) at the middle.
		for _, side in { -1, 1 } do
			local wedge = Instance.new("WedgePart")
			wedge.Name = "ShedGable"
			wedge.Anchored = true
			wedge.Size = Vector3.new(thick, shed.roofRise, width / 2)
			wedge.CFrame = CFrame.new(x, top + shed.roofRise / 2, cz + side * width / 4)
				* CFrame.Angles(0, if side < 0 then 0 else math.pi, 0)
			wedge.Color = wallColour
			wedge.Material = Enum.Material.WoodPlanks
			wedge.TopSurface = Enum.SurfaceType.Smooth
			wedge.BottomSurface = Enum.SurfaceType.Smooth
			wedge.Parent = walls
		end
	end
	-- Corner trim.
	for _, x in { shed.x0, shed.x1 } do
		for _, z in { shed.z0, shed.z1 } do
			local t = thick / 2 + shed.trimWidth
			trim(x - t, base, z - t, x + t, top, z + t)
		end
	end

	-- Roof: two sloping slabs from the ridge out past the eaves.
	local ridge = Vector3.new(cx, top + shed.roofRise, cz)
	local slope = shed.roofRise / (width / 2)
	for _, side in { -1, 1 } do
		local out = width / 2 + shed.roofOverhang
		local eave = Vector3.new(cx, ridge.Y - slope * out, cz + side * out)
		local middle = (ridge + eave) / 2
		local along = (ridge - eave).Magnitude
		local frame = CFrame.lookAt(middle, ridge)
		block({
			Name = "ShedRoof",
			Size = Vector3.new(length + shed.roofOverhang * 2, shed.roofThickness, along),
			CFrame = frame * CFrame.new(0, shed.roofThickness / 2, 0),
			Color = Util.colour(shed.roofColour),
			Material = (Enum.Material :: any)[shed.roofMaterial],
		})
	end

	-- Pots on the north side, some piled up, some on their sides.
	local potColour = Util.colour(shed.potColour)
	for _, pot in shed.pots do
		local along, out, layer, tipped = pot[1], pot[2], pot[3], pot[4]
		local h, r = shed.potHeight, shed.potRadius
		local foot = Vector3.new(cx + along, GROUND + shed.potLift + layer * h, shed.z0 - out)
		local frame = if tipped
			then CFrame.new(foot + Vector3.new(0, r, 0)) * CFrame.Angles(
				0,
				Util.random() * math.pi * 2,
				0
			)
			else CFrame.new(foot + Vector3.new(0, h / 2, 0)) * CFrame.Angles(
				0,
				0,
				math.rad(90)
			)
		Util.part({
			Name = "Pot",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(h, r * 1.7, r * 1.7),
			CFrame = frame,
			Color = potColour,
			Material = Enum.Material.Slate,
			Parent = model,
		})
		Util.part({
			Name = "PotRim",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(h * 0.25, r * 2, r * 2),
			CFrame = frame * CFrame.new(h * 0.4, 0, 0),
			Color = potColour,
			Material = Enum.Material.Slate,
			Parent = model,
		})
	end
	-- Grass along the north wall, and in among the pots.
	for _, along in shed.northGrass do
		grassClump(model, cx + along, shed.z0 - shed.grassOut, shed.grassScale)
	end
	for _, spot in shed.potGrass do
		grassClump(model, cx + spot[1], shed.z0 - spot[2], shed.grassScale)
	end
	-- A bush of a few leafy balls centred at (x, z), up to `spread` off.
	local function bush(x: number, z: number, spread: number)
		for _ = 1, shed.bushBalls do
			local size = Util.between(shed.bushBallSize[1], shed.bushBallSize[2])
			Util.part({
				Name = "Bush",
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(size, size, size),
				Position = Vector3.new(
					x + Util.between(-spread, spread),
					GROUND + shed.floorTop + size * 0.35,
					z + Util.between(-spread / 2, spread / 2)
				),
				Color = Util.colour(Util.pick(shed.bushColours)),
				Material = Enum.Material.Grass,
				CanCollide = false,
				Parent = model,
			})
		end
	end
	bush(cx + shed.potBush[1], shed.z0 - shed.potBush[2], shed.potBushSpread)
	-- Bushes along the south wall.
	for _, along in shed.bushes do
		bush(cx + along, shed.z1 + shed.bushOut, 2)
	end
end

-- The forest palisade's model, ready to copy: coloured, its pivot at the
-- middle of its feet with x along the section, scaled so it is
-- `modelLength` long. nil (with one warning) until Wylie imports it.
local function palisadeTemplate(): Model?
	local palisade = Map.Forest.palisade
	local model = storedModel(palisade.model)
	if model == nil then
		return nil
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			local colour = palisade.colours[part.Name]
			if colour then
				part.Color = Util.colour(colour)
			end
			part.CastShadow = part.Name ~= "Outline"
		end
	end
	local box, size = model:GetBoundingBox()
	local body = model:FindFirstChild(palisade.body, true)
	-- World up, not the part's own angle (Studio's import tilts part frames).
	local origin = if body and body:IsA("BasePart")
		then CFrame.new(body.Position - Vector3.new(0, palisade.bodyCentre[2], 0))
		else CFrame.new(box.Position - Vector3.new(0, size.Y / 2, 0))
	if size.Z > size.X then
		origin *= CFrame.Angles(0, math.rad(90), 0)
	end
	model.WorldPivot = origin
	local length = math.max(size.X, size.Z)
	if length > 0 then
		model:ScaleTo(model:GetScale() * palisade.modelLength / length)
	end
	return model
end

-- The palisade of sharp posts along the forest's left and bottom edges,
-- with an invisible wall (pen wall group) along each edge.
local function buildPalisade(parent: Instance)
	ensureCollisionGroups()
	local palisade = Map.Forest.palisade
	local fence = Map.Grassland.penFence
	local model = Instance.new("Model")
	model.Name = "Palisade"
	model.Parent = parent
	local template = palisadeTemplate()
	for i, section in MapRules.palisadeSections(Map) do
		local x, z, alongX, length = section[1], section[2], section[3], section[4]
		local flip = if palisade.flipEveryOther and i % 2 == 0 then math.pi else 0
		local turn = CFrame.Angles(0, (if alongX then 0 else math.pi / 2) + flip, 0)
		local y = grassSurfaceY(x, z) - palisade.sink
		if template then
			local copy = template:Clone()
			copy:ScaleTo(template:GetScale() * length / palisade.sectionLength)
			copy:PivotTo(CFrame.new(x, y, z) * turn)
			copy.Name = "PalisadeSection"
			copy.Parent = model
		else
			local plain = palisade.plainSize
			Util.part({
				Name = "PalisadeSection",
				Size = Vector3.new(length, plain[2], plain[3]),
				CFrame = CFrame.new(x, y + plain[2] / 2, z) * turn,
				Color = Util.colour(palisade.plainColour),
				Material = Enum.Material.Wood,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				Parent = model,
			})
		end
	end
	local line = Map.halfSize - palisade.inset
	local half = Map.halfSize
	for _, wall in
		{
			{ Vector3.new(-line, 0, half / 2), Vector3.new(palisade.wallThickness, 0, half) },
			{ Vector3.new(-half / 2, 0, line), Vector3.new(half, 0, palisade.wallThickness) },
		}
	do
		Util.part({
			Name = "PalisadeWall",
			Size = wall[2] + Vector3.new(0, palisade.wallHeight, 0),
			Position = wall[1] + Vector3.new(0, GROUND + palisade.wallHeight / 2, 0),
			Transparency = 1,
			CanCollide = true,
			CanQuery = false,
			CanTouch = false,
			CollisionGroup = fence.wallGroup,
			Parent = model,
		})
	end
end

-- The locked forest gate (Map.Forest.gate) in the palisade's bottom edge:
-- two leaves of round topped logs on posts, arrow hinges, and the marsh
-- gate's padlock where they meet. Each leaf is a model pivoting on its hinge
-- part, with `HingeRest` (its shut pivot) and `OpenSign` (which way turns
-- it into the forest); the client jolts them when `BangAt` changes.
local function buildForestGate(parent: Instance)
	local gate = Map.Forest.gate
	local line = Map.halfSize - Map.Forest.palisade.inset
	local gx = gate.x
	local d = gate.logDiameter
	local bottom = grassSurfaceY(gx, line - gate.leafWidth / 2) - gate.sink
	local model = Instance.new("Model")
	model.Name = "ForestGate"
	local plain = {
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	}
	local function props(extra: { [string]: any }): { [string]: any }
		local all = table.clone(plain)
		for key, value in extra do
			all[key] = value
		end
		return all
	end
	-- Inside face (towards the arena) of the logs, and of the boards on it.
	local logFace = line - d / 2
	local boardFace = logFace - gate.braceSize[2]
	-- Posts with round tops.
	for _, side in { -1, 1 } do
		local px = gx + side * (gate.leafWidth + gate.postDiameter / 2)
		uprightCylinder(
			props({
				Name = "GatePost",
				Color = Util.colour(gate.logColour),
				Material = Enum.Material.Wood,
				Parent = model,
			}),
			px,
			bottom,
			line,
			gate.postDiameter,
			gate.postHeight
		)
		roundPart(props({
			Name = "GatePostTop",
			Size = Vector3.one * gate.postDiameter,
			Position = Vector3.new(px, bottom + gate.postHeight, line),
			Color = Util.colour(gate.logTopColour),
			Material = Enum.Material.Wood,
			Parent = model,
		}))
	end
	for _, side in { -1, 1 } do
		local hingeX = gx + side * gate.leafWidth
		local leaf = Instance.new("Model")
		leaf.Name = if side < 0 then "LeftLeaf" else "RightLeaf"
		local hinge = Util.part(props({
			Name = "Hinge",
			Size = Vector3.one * 0.2,
			Position = Vector3.new(hingeX, bottom, line),
			Transparency = 1,
			Parent = leaf,
		}))
		leaf.PrimaryPart = hinge
		-- Logs from the post to the middle, taller towards the middle.
		for i = 1, gate.logsPerLeaf do
			local lx = hingeX - side * (i - 0.5) * d
			local u = math.clamp(math.abs(lx - gx) / gate.leafWidth, 0, 1)
			local height = gate.sideHeight + gate.middleRise * math.sqrt(1 - u * u)
			uprightCylinder(
				props({
					Name = "GateLog",
					Color = Util.colour(gate.logColour),
					Material = Enum.Material.Wood,
					Parent = leaf,
				}),
				lx,
				bottom,
				line,
				d,
				height
			)
			roundPart(props({
				Name = "GateLogTop",
				Size = Vector3.one * d,
				Position = Vector3.new(lx, bottom + height, line),
				Color = Util.colour(gate.logTopColour),
				Material = Enum.Material.Wood,
				Parent = leaf,
			}))
		end
		local leafMiddle = hingeX - side * gate.leafWidth / 2
		for _, height in gate.braceHeights do
			Util.part(props({
				Name = "GateBoard",
				Size = Vector3.new(gate.leafWidth - 0.2, gate.braceSize[1], gate.braceSize[2]),
				Position = Vector3.new(
					leafMiddle,
					bottom + height,
					logFace - gate.braceSize[2] / 2
				),
				Color = Util.colour(gate.braceColour),
				Material = Enum.Material.Wood,
				Parent = leaf,
			}))
			-- Arrow hinge: a strap from the post with a diamond head
			-- pointing to the middle, and a barrel on the post.
			local strapZ = boardFace - 0.1
			Util.part(props({
				Name = "HingeStrap",
				Size = Vector3.new(gate.hingeLength, gate.hingeWidth, 0.2),
				Position = Vector3.new(
					hingeX - side * gate.hingeLength / 2,
					bottom + height,
					strapZ
				),
				Color = Util.colour(gate.hingeColour),
				Material = Enum.Material.CorrodedMetal,
				Parent = leaf,
			}))
			Util.part(props({
				Name = "HingeArrow",
				Size = Vector3.new(gate.arrowSize, gate.arrowSize, 0.2),
				CFrame = CFrame.new(hingeX - side * gate.hingeLength, bottom + height, strapZ)
					* CFrame.Angles(0, 0, math.rad(45)),
				Color = Util.colour(gate.hingeColour),
				Material = Enum.Material.CorrodedMetal,
				Parent = leaf,
			}))
			uprightCylinder(
				props({
					Name = "HingeBarrel",
					Color = Util.colour(gate.hingeColour),
					Material = Enum.Material.CorrodedMetal,
					Parent = leaf,
				}),
				hingeX,
				bottom + height - gate.hingeWidth,
				strapZ,
				gate.hingeBarrel,
				gate.hingeWidth * 2
			)
		end
		-- The marsh gate's padlock where the leaves meet, facing into the
		-- map; it jolts with the left leaf.
		if side < 0 then
			padlock(
				leaf,
				gx,
				bottom + gate.sink + Map.Gate.padlockHeight,
				boardFace - Map.Gate.padlockSize * 0.35 / 2,
				-1,
				false
			)
		end
		leaf:SetAttribute("HingeRest", hinge.CFrame)
		leaf:SetAttribute("OpenSign", -side)
		leaf.Parent = model
	end
	model.Parent = parent
	CollectionService:AddTag(model, gate.tag)
	-- Fallen leaves on the inside at the gate's foot.
	leafCircle(parent, gx, line, 0, line - d)
	-- Something hits the gate from outside every `bangSeconds`; the client
	-- jolts the leaves and plays the bang.
	task.spawn(function()
		while model.Parent do
			task.wait(gate.bangSeconds)
			model:SetAttribute("BangAt", workspace:GetServerTimeNow())
		end
	end)
end

-- The forest's outer edges: the palisade and its locked gate (build 19).
local function buildForestEdge()
	local forest = folder:FindFirstChild("Forest") or folder
	buildPalisade(forest)
	buildForestGate(forest)
end

-- The Grassland's shut farm gate in the right edge fence (build 25L):
-- square posts, two leaves of flat rails with stiles and a brace, a steel
-- chain round the middle stiles, mud in front, a tree to its left
-- and grass clumps (put in `clumps` so they sway) to its right. The gate
-- is on an x = `line` fence, with the arena towards -x.
local function buildFarmGate(parent: Instance, clumps: Instance)
	local gate = Map.Grassland.gate
	local fence = Map.Grassland.penFence
	local line, gz = gate.line, gate.z
	local base = grassSurfaceY(line - 1, gz)
	local model = Instance.new("Model")
	model.Name = "FarmGate"
	local function piece(extra: { [string]: any }, into: Instance?): Part
		extra.CanCollide = false
		extra.CanTouch = false
		extra.Parent = into or model
		return Util.part(extra)
	end
	local wood = Util.colour(gate.woodColour)
	local railTall, railThick = gate.railSize[1], gate.railSize[2]
	-- Posts, sunk half a stud into the ground.
	for _, side in { -1, 1 } do
		piece({
			Name = "GatePost",
			Size = Vector3.new(gate.postSize, gate.postHeight + 0.5, gate.postSize),
			Position = Vector3.new(
				line,
				base + (gate.postHeight - 0.5) / 2,
				gz + side * (gate.leafWidth + gate.postSize / 2)
			),
			Color = Util.colour(gate.postColour),
			Material = Enum.Material.Wood,
		})
	end
	local railSpan = gate.railTop - gate.railBottom
	-- Each leaf is a model turning on a hinge part at its post (for the
	-- bump; see Controllers/FarmGate), with its shut pivot in `HingeRest`
	-- and which way swings it out of the arena in `OpenSign`.
	local leaves: { [number]: Model } = {}
	for _, side in { -1, 1 } do
		local leaf = Instance.new("Model")
		leaf.Name = if side < 0 then "LeftLeaf" else "RightLeaf"
		leaves[side] = leaf
		local hinge = piece({
			Name = "Hinge",
			Size = Vector3.one * 0.2,
			Position = Vector3.new(line, base, gz + side * gate.leafWidth),
			Transparency = 1,
		}, leaf)
		leaf.PrimaryPart = hinge
		leaf:SetAttribute("HingeRest", hinge.CFrame)
		leaf:SetAttribute("OpenSign", -side)
		leaf.Parent = model
		local middle = gz + side * gate.leafWidth / 2
		for i = 0, gate.rails - 1 do
			piece({
				Name = "GateRail",
				Size = Vector3.new(railThick, railTall, gate.leafWidth - 0.1),
				Position = Vector3.new(
					line,
					base + gate.railBottom + railSpan * i / (gate.rails - 1),
					middle
				),
				Color = wood,
				Material = Enum.Material.Wood,
			}, leaf)
		end
		-- Stiles at the hinge end and the middle end.
		for _, from in { gate.leafWidth - gate.stileWidth / 2 - 0.05, gate.stileWidth / 2 + 0.05 } do
			piece({
				Name = "GateStile",
				Size = Vector3.new(railThick + 0.06, railSpan + railTall, gate.stileWidth),
				Position = Vector3.new(
					line,
					base + (gate.railBottom + gate.railTop) / 2,
					gz + side * from
				),
				Color = wood,
				Material = Enum.Material.Wood,
			}, leaf)
		end
		-- The brace on the arena face, from the hinge foot to the middle top.
		local braceX = line - railThick
		local foot = Vector3.new(
			braceX,
			base + gate.railBottom,
			gz + side * (gate.leafWidth - gate.stileWidth)
		)
		local top = Vector3.new(braceX, base + gate.railTop, gz + side * gate.stileWidth)
		piece({
			Name = "GateBrace",
			Size = Vector3.new(railThick, gate.braceWidth, (top - foot).Magnitude),
			CFrame = CFrame.lookAt((foot + top) / 2, top),
			Color = wood,
			Material = Enum.Material.Wood,
		}, leaf)
	end
	-- The chain: open links round an oval about the two middle stiles,
	-- alternately flat and edge on. Each link is two sides and two ends.
	-- It swings with the left leaf.
	local rz = gate.stileWidth + 0.05 + gate.chainReach
	local rx = railThick / 2 + 0.03 + gate.chainReach
	local long, wide, bar = gate.linkSize[1], gate.linkSize[2], gate.linkSize[3]
	local steel = Util.colour(gate.chainColour)
	for k = 0, gate.chainLinks - 1 do
		local a = 2 * math.pi * k / gate.chainLinks
		local at =
			Vector3.new(line + rx * math.cos(a), base + gate.chainHeight, gz + rz * math.sin(a))
		local tangent = Vector3.new(-rx * math.sin(a), 0, rz * math.cos(a))
		local frame = CFrame.lookAt(at, at + tangent)
		if k % 2 == 1 then
			frame *= CFrame.Angles(0, 0, math.rad(90))
		end
		for _, s in { -1, 1 } do
			piece({
				Name = "ChainLink",
				Size = Vector3.new(bar, bar, long),
				CFrame = frame * CFrame.new(s * (wide - bar) / 2, 0, 0),
				Color = steel,
				Material = Enum.Material.Metal,
				Reflectance = gate.chainReflectance,
			}, leaves[-1])
			piece({
				Name = "ChainLink",
				Size = Vector3.new(wide, bar, bar),
				CFrame = frame * CFrame.new(0, 0, s * (long - bar) / 2),
				Color = steel,
				Material = Enum.Material.Metal,
				Reflectance = gate.chainReflectance,
			}, leaves[-1])
		end
	end
	-- Nothing walks through the gap (the fence's own walls stop at it).
	local halfGap = gate.leafWidth + gate.postSize / 2
	Util.part({
		Name = "PenWall",
		Size = Vector3.new(fence.wallThickness, fence.wallHeight, 2 * halfGap),
		Position = Vector3.new(line, GROUND + fence.wallHeight / 2, gz),
		Transparency = 1,
		CanCollide = true,
		CanTouch = false,
		CollisionGroup = fence.wallGroup,
		Parent = model,
	})
	-- A player's plant walking into the gate bumps it (build 25P): an
	-- unseen part just in front sets `BumpAt`, at most once every
	-- `bumpCooldown` seconds; the client swings the leaves and rattles the
	-- chain. Creatures and bots (no player) don't.
	local bumper = Util.part({
		Name = "GateBumper",
		Size = Vector3.new(gate.bumpDepth, fence.wallHeight, 2 * gate.leafWidth),
		Position = Vector3.new(line - gate.bumpDepth / 2, GROUND + fence.wallHeight / 2, gz),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = true,
		Parent = model,
	})
	local lastBump = -math.huge
	bumper.Touched:Connect(function(hit: BasePart)
		local character = hit:FindFirstAncestorOfClass("Model")
		if character == nil or Players:GetPlayerFromCharacter(character) == nil then
			return
		end
		local now = workspace:GetServerTimeNow()
		if now - lastBump < gate.bumpCooldown then
			return
		end
		lastBump = now
		model:SetAttribute("BumpAt", now)
	end)
	-- Mud in front, like the potting shed's: `mudRings` stacked
	-- see-through half ovals, each `mudShrink` of the one under it, the
	-- biggest as wide as the gate.
	local shed = Map.Grassland.shed
	local mudY = grassSurfaceY(line - gate.mudOut / 2, gz) + gate.mudLift
	local size = 1
	for ring = 1, shed.mudRings do
		local halfWidth = gate.leafWidth * size
		local stripWidth = 2 * halfWidth / gate.mudStrips
		for _, strip in MapRules.halfOvalStrips(gate.mudOut * size, halfWidth, gate.mudStrips) do
			local out = strip[2]
			if out > 0.05 then
				piece({
					Name = "GateMud",
					Size = Vector3.new(out, gate.mudThickness, stripWidth + 0.02),
					Position = Vector3.new(line - out / 2, mudY + 0.02 * ring, gz + strip[1]),
					Color = Util.colour(shed.floorColour),
					Material = (Enum.Material :: any)[shed.floorMaterial],
					Transparency = shed.mudTransparency,
					CastShadow = false,
					CanQuery = false,
				})
			end
		end
		size *= shed.mudShrink
	end
	model.Parent = parent
	CollectionService:AddTag(model, gate.tag)
	tree(
		parent,
		line - gate.tree[1],
		gz + gate.tree[2],
		gate.treeHeight,
		gate.treeCrown,
		gate.treeTrunk
	)
	for _, spot in gate.grass do
		grassClump(clumps, line - spot[1], gz + spot[2], nil, spot[3])
	end
end

local function buildGrassland()
	local grass = Instance.new("Folder")
	grass.Name = "Grassland"
	grass.Parent = folder
	grassGround(1, 1, function(x, z)
		return MapRules.grasslandGrassGround(Map, x, z)
	end)
	-- Hiding grass circles, filled with grass clumps.
	local clumps = Instance.new("Model")
	clumps.Name = "HidingGrass"
	clumps.Parent = grass
	for _, circle in Map.Grassland.grassCircles do
		fillGrassCircle(clumps, circle)
	end
	for _, field in Map.Grassland.cowFields do
		local dirt = Util.part({
			Name = "PenDirt",
			Size = Vector3.new(field.size, 0.2, field.size),
			Position = Vector3.new(field.x, GROUND + 0.1, field.z),
			Color = Util.colour(Map.Grassland.penDirtColour),
			Material = Enum.Material.Ground,
			Parent = grass,
		})
		dirt:SetAttribute("StepGround", true)
		buildPenFence(grass, field)
	end
	-- The pen fence along the outer edges (build 19).
	ensureCollisionGroups()
	local edgeFence = Instance.new("Model")
	edgeFence.Name = "EdgeFence"
	edgeFence.Parent = grass
	local gate = Map.Grassland.gate
	local fence = Map.Grassland.penFence
	local pieces = penFencePieces()
	-- Taller than the pen fences: its top rail level with the gate's.
	local edgeScale = fence.edgeHeightScale
	if pieces then
		local gateTop = grassSurfaceY(gate.line - 1, gate.z)
			- GROUND
			+ gate.railTop
			+ gate.railSize[1] / 2
		edgeScale = MapRules.fenceScaleForTop(
			gateTop,
			fence.groundShow,
			pieces.post.Size.Y,
			fence.beamMiddle,
			fence.railHeights[#fence.railHeights],
			pieces.rail.Size.Y
		)
	end
	local halfGap = gate.leafWidth + gate.postSize / 2
	for _, run in
		MapRules.fenceRunsWithGap(Map.Grassland.edgeFence, gate.line, gate.z, halfGap, 0.5)
	do
		penFenceRun(edgeFence, run, pieces, edgeScale)
	end
	buildFarmGate(grass, clumps)
	buildHayBales(grass)
	buildShed(grass)
end

-- The ground height at (x, z), found with a ray down onto the map.
-- The gate model of cow pen `field` (Map.Grassland.cowFields), if built.
function MapBuilder.penGate(field: any): Model?
	return penGates[field]
end

function MapBuilder.groundY(x: number, z: number): number
	if folder == nil then
		return GROUND
	end
	local result =
		workspace:Raycast(Vector3.new(x, GROUND + 200, z), Vector3.new(0, -400, 0), rayParams)
	return if result then result.Position.Y else GROUND
end

-- The material of the ground `groundY` finds at (x, z) (a terrain
-- material, or the part's), or nil before the map is built or off it.
function MapBuilder.groundMaterial(x: number, z: number): Enum.Material?
	if folder == nil then
		return nil
	end
	local result =
		workspace:Raycast(Vector3.new(x, GROUND + 200, z), Vector3.new(0, -400, 0), rayParams)
	return if result then result.Material else nil
end

-- Like `groundY`, but stops on water too (the river's surface).
local waterParams: RaycastParams? = nil
function MapBuilder.groundOrWaterY(x: number, z: number): number
	if folder == nil then
		return GROUND
	end
	if waterParams == nil then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = rayParams.FilterDescendantsInstances
		params.IgnoreWater = false
		waterParams = params
	end
	local result =
		workspace:Raycast(Vector3.new(x, GROUND + 200, z), Vector3.new(0, -400, 0), waterParams)
	return if result then result.Position.Y else GROUND
end

-- The height of the terrain at (x, z), looking down from `lookFrom` studs over
-- the flat ground, or nil if the ray meets no terrain (it can miss it just
-- after the map is built). It leaves nothing out, as a list with the terrain
-- in it has missed the terrain (see surfaceParams).
function MapBuilder.terrainY(x: number, z: number, lookFrom: number): number?
	local hit =
		workspace:Raycast(Vector3.new(x, GROUND + lookFrom, z), Vector3.new(0, -2 * lookFrom, 0))
	return if hit and hit.Instance == workspace.Terrain then hit.Position.Y else nil
end

-- Like `groundY` (or `groundOrWaterY` with `water`), but looks through the
-- river's bridges to the ground or water under them, so the rain's
-- rings and puddles lie on the real ground, not on a bridge deck.
local BRIDGES = { "MoonBridge", "RopeBridge", "BridgeTowers" }
function MapBuilder.groundUnderBridgesY(x: number, z: number, water: boolean): number
	if folder == nil then
		return GROUND
	end
	local params = rayParams
	if water then
		MapBuilder.groundOrWaterY(x, z) -- makes waterParams the first time
		params = waterParams :: RaycastParams
	end
	local top = GROUND + 200
	for _ = 1, 8 do
		local bottom = GROUND - 200
		local result =
			workspace:Raycast(Vector3.new(x, top, z), Vector3.new(0, bottom - top, 0), params)
		if result == nil then
			return GROUND
		end
		local onBridge = false
		for _, name in BRIDGES do
			local model = result.Instance:FindFirstAncestor(name)
			if model and model:IsDescendantOf(folder) then
				onBridge = true
				break
			end
		end
		if not onBridge then
			return result.Position.Y
		end
		top = result.Position.Y - 0.05
	end
	return GROUND
end

-- A random spot inside the conservatory, where plants spawn.
-- Where a plant (re)appears: in a random conservatory corner, in front of
-- the corner bush, facing the middle.
function MapBuilder.spawnFrame(): CFrame
	local c = Map.Conservatory
	local corner = Util.pick(c.cornerColours)
	local x, z, faceX, faceZ =
		MapRules.conservatorySpawn(Map, corner.signX, corner.signZ, Util.random() * 2 - 1)
	local position = Vector3.new(x, GROUND + c.spawn.lift, z)
	return CFrame.lookAt(position, position + Vector3.new(faceX, 0, faceZ))
end

-- Where a plant at `position` gets out of a tunnel or the cave (on the
-- ground there), or nil when it isn't in one.
function MapBuilder.tunnelExit(position: Vector3): Vector3?
	local x, z = MapRules.tunnelExit(Map, HillsShape, position.X, position.Z)
	if x == nil or z == nil then
		return nil
	end
	return Vector3.new(x, MapBuilder.groundY(x, z), z)
end

-- Whether a plant whose root is at `position` stands on a forest
-- climbing rock (looking down up to `depth` studs).
function MapBuilder.onClimbRock(position: Vector3, depth: number): boolean
	return workspace:Raycast(position, Vector3.new(0, -depth, 0), climbParams) ~= nil
end

function MapBuilder.raycastParams(): RaycastParams
	return rayParams
end

function MapBuilder.shotParams(): RaycastParams
	return shotParams
end

-- The hollow logs' folder (the flying bats go over them), or nil before
-- the map is built.
function MapBuilder.hollowLogs(): Instance?
	return folder:FindFirstChild("HollowLogs")
end

function MapBuilder.biteParams(): RaycastParams
	return biteParams
end

-- Where a plant in the shed is put out (outside the nearer door), or nil.
-- Where a plant grown too big inside a hollow log goes: past the nearer
-- end. Nil when the plant isn't in a log.
function MapBuilder.hollowLogExit(position: Vector3): Vector3?
	local x, z = MapRules.hollowLogExit(Map, position.X, position.Y - GROUND, position.Z)
	if x == nil or z == nil then
		return nil
	end
	return Vector3.new(x, MapBuilder.groundY(x, z), z)
end

function MapBuilder.shedExit(position: Vector3): Vector3?
	local x, z = MapRules.shedExit(Map, position.X, position.Z)
	if x == nil or z == nil then
		return nil
	end
	return Vector3.new(x, MapBuilder.groundY(x, z), z)
end

-- Keeps the sun still (Config/Environment Lighting): holds the time of
-- day and turns off Roblox's moving clouds. Warns once if something else
-- moves the time.
local function holdSun()
	local settings = Environment.Lighting
	Lighting.ClockTime = settings.clockTime
	if settings.hideClouds then
		local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
		if clouds then
			clouds.Enabled = false
		end
	end
	task.spawn(function()
		local warned = false
		while true do
			task.wait(settings.checkSeconds)
			if math.abs(Lighting.ClockTime - settings.clockTime) > 0.01 then
				if not warned then
					warned = true
					warn(
						"[MapBuilder] something moved the time of day; holding it at "
							.. settings.clockTime
					)
				end
				Lighting.ClockTime = settings.clockTime
			end
		end
	end)
end

-- The chameleons' series of perches (build 26N, Wylie's spots), in order:
-- on their own cacti in the desert (a ball one's top, the others' trunk
-- side), on the flattest spot of the Second Rise boulders standing
-- furthest out of the ground, on top of each forest log, on
-- the pen fences' top rails (`fencePerPen` on each pen) and on the side of
-- River path lamp posts. Each: { kind, position (where the middle of its
-- feet goes), up (out from the surface), forward (which way it faces) }.
function MapBuilder.chameleonPerches(): { any }
	if perchList then
		return perchList
	end
	local config = CreaturesConfig.chameleon
	local counts = config.perchCounts
	local list = {}
	for _, perch in perchCacti do
		table.insert(list, perch)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.IgnoreWater = true
	local function cast(
		kind: string,
		target: Instance,
		from: Vector3,
		ray: Vector3,
		forward: Vector3
	): any
		params.FilterDescendantsInstances = { target }
		local hit = workspace:Raycast(from, ray, params)
		if hit == nil then
			return nil
		end
		local up = hit.Normal
		-- Square the facing to the surface.
		local look = forward - up * forward:Dot(up)
		if look.Magnitude < 0.01 then
			look = up:Cross(Vector3.xAxis)
		end
		return { kind = kind, position = hit.Position, up = up, forward = look.Unit }
	end
	-- Boulders (Wylie: placed so it doesn't sink into the rock): the ones
	-- standing furthest out of the ground first; on each, the spot and
	-- facing where the rock under its feet and tail is flattest, its feet
	-- at the highest of those points so nothing pokes through it.
	local terrainParams = RaycastParams.new()
	terrainParams.FilterType = Enum.RaycastFilterType.Include
	terrainParams.FilterDescendantsInstances = { workspace.Terrain }
	local rocks = {}
	for _, rock in perchBoulders do
		if rock.Parent then
			local top = rock.Position + Vector3.new(0, rock.Size.Magnitude, 0)
			local ground =
				workspace:Raycast(top, Vector3.new(0, -rock.Size.Magnitude * 3, 0), terrainParams)
			local base = if ground then ground.Position.Y else GROUND
			table.insert(rocks, { part = rock, out = rock.Position.Y + rock.Size.Y / 2 - base })
		end
	end
	table.sort(rocks, function(a: any, b: any)
		return a.out > b.out
	end)
	params.FilterDescendantsInstances = {}
	local function rockPerch(rock: BasePart): any
		params.FilterDescendantsInstances = { rock }
		local reach = math.min(rock.Size.X, rock.Size.Z) / 2
		local best, bestSpread = nil, config.rockFlatness
		for gx = -2, 2 do
			for gz = -2, 2 do
				local middle = rock.Position + Vector3.new(gx, 0, gz) * (reach / 3)
				for n = 0, 7 do
					local angle = n / 8 * math.pi * 2
					local look = Vector3.new(math.cos(angle), 0, math.sin(angle))
					local side = Vector3.new(-look.Z, 0, look.X)
					local low, high = math.huge, -math.huge
					for _, point in config.footprint do
						local at = middle + side * point[1] - look * point[2]
						local hit = workspace:Raycast(
							at + Vector3.new(0, rock.Size.Magnitude, 0),
							Vector3.new(0, -rock.Size.Magnitude * 2, 0),
							params
						)
						if hit == nil then
							high = math.huge
							break
						end
						low, high = math.min(low, hit.Position.Y), math.max(high, hit.Position.Y)
					end
					if high < math.huge and high - low < bestSpread then
						bestSpread = high - low
						best = {
							kind = "rock",
							position = Vector3.new(middle.X, high, middle.Z),
							up = Vector3.yAxis,
							forward = look,
						}
					end
				end
			end
		end
		return best
	end
	local found = 0
	for _, rock in rocks do
		if found >= counts.rock then
			break
		end
		local perch = rockPerch(rock.part)
		if perch then
			table.insert(list, perch)
			found += 1
		end
	end
	for _, perch in perchLogs do
		table.insert(list, perch)
	end
	for pen, caps in perchCaps do
		for _, perch in
			MapRules.pickPerches(caps, { fence = config.fencePerPen[pen] or 0 }, { "fence" })
		do
			table.insert(list, perch)
		end
	end
	-- Lamp posts: clinging to the post's side, head up.
	local lamps = {}
	local lights = folder:FindFirstChild("PathLights", true)
	if lights then
		for _, light in lights:GetChildren() do
			local post = light:FindFirstChild("Post")
			if post and post:IsA("BasePart") then
				local angle = Util.random() * math.pi * 2
				local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
				local from = Vector3.new(
					post.Position.X,
					GROUND + config.sideHeight,
					post.Position.Z
				) + out * config.sideRayStart
				local perch = cast("lamp", post, from, -out * config.sideRayStart, Vector3.yAxis)
				if perch then
					table.insert(lamps, perch)
				end
			end
		end
	end
	for _, perch in MapRules.pickPerches(lamps, { lamp = counts.lamp }, { "lamp" }) do
		table.insert(list, perch)
	end
	perchList = list
	return list
end

function MapBuilder.start()
	holdSun()
	perchCacti, perchBoulders, perchList = {}, {}, nil
	perchLogs, perchCaps, currentPen = {}, {}, 0
	local existing = workspace:FindFirstChild("Map")
	if existing then
		existing:Destroy()
	end
	folder = Instance.new("Folder")
	folder.Name = "Map"
	folder.Parent = workspace
	rayParams.FilterType = Enum.RaycastFilterType.Include

	buildStep("buildGround", buildGround)
	buildStep("buildHills", buildHills)
	buildStep("buildRiverQuarter", buildRiverQuarter)
	-- The ground ray only looks at walkable ground, not trees or grass
	-- (terrain is the Hills rock; water is skipped).
	rayParams.IgnoreWater = true
	rayParams.FilterDescendantsInstances = {
		workspace.Terrain,
		folder:FindFirstChild("Ground") :: Instance,
		folder:FindFirstChild("Hills") :: Instance,
		folder:FindFirstChild("River") :: Instance,
	}
	buildStep("buildField", buildField)
	buildStep("buildConservatory", buildConservatory)
	buildStep("buildForest", buildForest)
	buildStep("buildHollowLogs", buildHollowLogs)
	buildStep("buildGrassland", buildGrassland)
	buildStep("buildForestEdge", buildForestEdge)
	local blockers = table.clone(rayParams.FilterDescendantsInstances)
	-- Attacks don't go through the hollow logs' wood.
	table.insert(blockers, folder:FindFirstChild("HollowLogs") :: Instance)
	table.insert(blockers, folder:FindFirstChild("ShedWalls") :: Instance)
	for _, params in { shotParams, biteParams } do
		params.FilterType = Enum.RaycastFilterType.Include
		params.IgnoreWater = true
	end
	shotParams.FilterDescendantsInstances = blockers
	local biteBlockers = table.clone(blockers)
	table.insert(biteBlockers, folder:FindFirstChild("ShedWindows") :: Instance)
	biteParams.FilterDescendantsInstances = biteBlockers
end

return MapBuilder
