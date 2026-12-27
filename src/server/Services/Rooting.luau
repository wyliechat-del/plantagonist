--[[
	Taking root: at `Levels.rootRings` (80) rings a player can choose to become
	a Deciduodocus (Config/Deciduodocus). It counts on the Treederboard (the
	Trees column of the player list).

	The server only says that a tree stands somewhere and since when: a tagged
	model with an invisible trunk. Every player's game shows the change, the
	tree and its end from that (client Controllers/Trees).

	The player's plant is hidden and safe. Once the change is over they look
	round the tree, can shake fruit out of it (Drop Fruit), and stay until
	they press Respawn; then they start again as a Seedling with a fruit to
	eat. The tree stands `standSeconds` more, turns to light and is gone.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BatModel = require(ReplicatedStorage.Shared.Config.BatModel)
local BatPaths = require(ReplicatedStorage.Shared.Config.BatPaths)
local Config = require(ReplicatedStorage.Shared.Config.Deciduodocus)
local HillsShape = require(ReplicatedStorage.Shared.Config.HillsShape)
local Levels = require(ReplicatedStorage.Shared.Config.Levels)
local Map = require(ReplicatedStorage.Shared.Config.Map)
local BatFlight = require(ReplicatedStorage.Shared.Rules.BatFlight)
local Growth = require(ReplicatedStorage.Shared.Rules.Growth)
local MapRules = require(ReplicatedStorage.Shared.Rules.Map)
local RootingRules = require(ReplicatedStorage.Shared.Rules.Rooting)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local Data = require(script.Parent.Data)
local Effects = require(script.Parent.Effects)
local Log = require(script.Parent.Log)
local MapBuilder = require(script.Parent.MapBuilder)
local Pickups = require(script.Parent.Pickups)
local PlantModel = require(script.Parent.PlantModel)
local Plants = require(script.Parent.Plants)
local Util = require(script.Parent.Util)

local Rooting = {}

local Rule = Config.game

type Tree = {
	model: Model,
	base: Vector3,
	plant: Plants.Plant,
	-- When its change is over, when its player left it, and the last press of
	-- Drop Fruit.
	grownAt: number,
	leftAt: number?,
	droppedAt: number?,
	-- Its fruit lying about.
	fruit: number,
}

local folder: Folder
local trees: { Tree } = {}

local function treeOf(plant: Plants.Plant): Tree?
	for _, tree in trees do
		if tree.plant == plant and tree.leftAt == nil then
			return tree
		end
	end
	return nil
end

local function tooClose(position: Vector3): boolean
	for _, tree in trees do
		if Util.flatDistance(tree.base, position) < Rule.minTreeSpacing then
			return true
		end
	end
	return false
end

-- Whether a tree may stand here: clear of bridges, platforms, the river and so
-- on (MapRules.treeRoom), and the bats can get round it.
local function hasRoom(position: Vector3): boolean
	local layout = MapRules.forestLayout(Map)
	if not MapRules.treeRoom(Map, HillsShape, layout, Rule.room, position.X, position.Z) then
		return false
	end
	local spots = {}
	for _, tree in trees do
		table.insert(spots, { tree.base.X, tree.base.Z })
	end
	local with = table.clone(spots)
	table.insert(with, { position.X, position.Z })
	local function blocked(x: number, z: number): boolean
		return MapRules.batBlocked(Map, HillsShape, layout, BatModel.wingReach, x, z)
	end
	for _, info in BatPaths.paths do
		local path = BatFlight.sample(info.points, BatPaths.step)
		local function stuck(list: { { number } }): number
			local _, count = BatFlight.bend(
				path,
				list,
				BatModel.treeClear,
				BatModel.treeBlends,
				BatModel.treeSteepest,
				blocked
			)
			return count
		end
		local after = stuck(with)
		if after > 0 and after > stuck(spots) then
			return false
		end
	end
	return true
end

-- The ground right under the plant: `MapBuilder.groundY` looks from the sky
-- and can miss the terrain (see Known traps).
local function groundUnder(position: Vector3): Vector3
	local hit = workspace:Raycast(position, Vector3.new(0, -60, 0), MapBuilder.raycastParams())
	local y = if hit then hit.Position.Y else MapBuilder.groundY(position.X, position.Z)
	return Vector3.new(position.X, y, position.Z)
end

-- What plants bump into, and what the players' games build the tree on. The
-- legs wind half a turn, so its face ends up looking the other way than the
-- plant did.
local function buildTree(plant: Plants.Plant, base: Vector3, now: number): Model
	local look = plant.root.CFrame.LookVector
	local flat = Vector3.new(-look.X, 0, -look.Z)
	flat = if flat.Magnitude > 0.01 then flat.Unit else Vector3.zAxis
	local model = Instance.new("Model")
	model.Name = `{plant.name}'s {Config.name}`
	local trunk = Util.part({
		Name = "Trunk",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(Rule.trunkHeight, Rule.trunkRadius * 2, Rule.trunkRadius * 2),
		CFrame = CFrame.new(base + Vector3.new(0, Rule.trunkHeight / 2, 0))
			* CFrame.Angles(0, 0, math.rad(90)),
		Transparency = 1,
		CastShadow = false,
		-- Not until the change is over: plants may stand there now.
		CanCollide = false,
		Parent = model,
	})
	model.PrimaryPart = trunk
	model:SetAttribute("Frame", CFrame.lookAt(base, base + flat))
	model:SetAttribute("GrowAt", now)
	model:SetAttribute("OwnerId", if plant.player then plant.player.UserId else 0)
	-- On its own upright part: a label's offset turns with its part, and the
	-- trunk lies on its side.
	local post = Util.part({
		Name = "LabelPost",
		Size = Vector3.one,
		Position = base + Vector3.new(0, Rule.labelHeight, 0),
		Transparency = 1,
		CastShadow = false,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = model,
	})
	Util.label(post, model.Name, 0)
	local label = post:FindFirstChild("Label") :: BillboardGui?
	if label then
		label.MaxDistance = 300
	end
	CollectionService:AddTag(model, Config.tag)
	model.Parent = folder
	return model
end

local function dropFruit(tree: Tree, wanted: number)
	for _ = 1, RootingRules.fruitLeft(Rule, wanted, tree.fruit) do
		tree.fruit += 1
		local fell = Pickups.dropFromTree(tree.base, Rule, function()
			tree.fruit -= 1
		end)
		if not fell then
			tree.fruit -= 1
		end
	end
end

-- Whether its player is still there, as this tree.
local function watched(tree: Tree): boolean
	return tree.leftAt == nil and tree.plant.alive and tree.plant.watchingTree
end

local function clearWatch(player: Player)
	for _, name in { "WatchTree", "RespawnReadyAt", "FruitReadyAt" } do
		player:SetAttribute(name, nil)
	end
end

-- The player leaves the tree and starts again as a Seedling.
local function leave(plant: Plants.Plant)
	if not plant.watchingTree then
		return
	end
	local tree = treeOf(plant)
	if tree then
		tree.leftAt = Plants.now()
	end
	plant.watchingTree = false
	PlantModel.setHidden(plant.model, false)
	local player = plant.player
	if player then
		clearWatch(player)
	end
	Plants.respawn(plant, "rooted")
	for _ = 1, Rule.respawnFruit do
		Pickups.dropRandomFruit(plant.root.Position, Rule.respawnKinds)
	end
end

-- The life of a tree, from its change to its end.
local function live(tree: Tree)
	local model = tree.model
	local change = Config.change
	task.wait(change.fall[1])
	dropFruit(tree, 1)
	task.wait(math.max(tree.grownAt - Plants.now(), 0))
	local trunk = model.PrimaryPart
	if trunk then
		trunk.CanCollide = true
	end
	local nextFruit = Plants.now() + Rule.fruitEverySeconds
	while true do
		task.wait(0.5)
		local now = Plants.now()
		if tree.leftAt == nil and not watched(tree) then
			-- Its player left the game, or reset their character.
			tree.leftAt = now
			local player = tree.plant.player
			if player and player.Parent then
				clearWatch(player)
			end
		end
		local goes = RootingRules.goesAt(Rule, tree.grownAt, tree.leftAt)
		if goes and now >= goes then
			break
		end
		if now >= nextFruit then
			nextFruit = now + Rule.fruitEverySeconds
			dropFruit(tree, Util.roll(Rule.fruitMin, Rule.fruitMax))
		end
	end
	model:SetAttribute("VanishAt", Plants.now())
	local post = model:FindFirstChild("LabelPost")
	if post then
		post:Destroy()
	end
	task.wait(Config.vanish.gone[1])
	if trunk then
		trunk.CanCollide = false
	end
	task.wait(Config.vanish.seconds - Config.vanish.gone[1] + 0.5)
	local index = table.find(trees, tree)
	if index then
		table.remove(trees, index)
	end
	model:Destroy()
end

local function root(player: Player)
	local plant = Plants.forPlayer(player)
	if plant == nil or plant.watchingTree or not Growth.canRoot(plant.rings, Levels.rootRings) then
		return
	end
	local position = plant.root.Position
	if MapRules.inField(Map, position.X, position.Z) then
		Effects.notify(player, "You can't take root in the safe field.", "info")
		return
	end
	if tooClose(position) then
		Effects.notify(player, "Too close to another tree. Find some space!", "info")
		return
	end
	if not hasRoom(position) then
		Effects.notify(player, "No room for a tree here", "info")
		return
	end
	local now = Plants.now()
	local base = groundUnder(position)
	local tree: Tree = {
		model = buildTree(plant, base, now),
		base = base,
		plant = plant,
		grownAt = now + Config.change.seconds,
		leftAt = nil,
		droppedAt = nil,
		fruit = 0,
	}
	table.insert(trees, tree)

	local stats = player:FindFirstChild("leaderstats")
	local count = stats and stats:FindFirstChild("Trees") :: IntValue?
	if count then
		count.Value += 1
	end
	Data.count(player, "rooted")
	Log.event(player, "Rooted", math.floor(now - plant.spawnedAt))
	Effects.notifyAll(`{plant.name} took root as a {Config.name}!`, "event")

	-- The plant is hidden, held still and safe while its player is the tree.
	plant.watchingTree = true
	plant.root.Anchored = true
	PlantModel.setHidden(plant.model, true)
	player:SetAttribute("RespawnReadyAt", tree.grownAt)
	player:SetAttribute("FruitReadyAt", tree.grownAt)
	player:SetAttribute("WatchTree", base)
	Plants.sync(plant)
	task.spawn(live, tree)
end

local function shake(player: Player)
	local plant = Plants.forPlayer(player)
	local tree = plant and treeOf(plant)
	if tree == nil then
		return
	end
	local now = Plants.now()
	if RootingRules.canDrop(Rule, now, tree.grownAt, tree.droppedAt, watched(tree)) then
		tree.droppedAt = now
		player:SetAttribute("FruitReadyAt", now + Rule.buttonSeconds)
		tree.model:SetAttribute("ShakeAt", now)
		dropFruit(tree, Rule.buttonFruit)
	end
end

function Rooting.start()
	folder = Util.folder("Trees")
	Remotes.event("Root").OnServerEvent:Connect(root)
	Remotes.event("DropFruit").OnServerEvent:Connect(shake)
	Remotes.event("Respawn").OnServerEvent:Connect(function(player)
		local plant = Plants.forPlayer(player)
		local ready = player:GetAttribute("RespawnReadyAt")
		if plant and type(ready) == "number" and Plants.now() >= ready then
			leave(plant)
		end
	end)
end

return Rooting
