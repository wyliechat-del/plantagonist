--[[
	Every plant in the game (players and NPCs) and its state: rings, level,
	power up slots and effect timers. Other services change plants through
	these functions so levels, slots, looks and the HUD stay in step.

	Times are `workspace:GetServerTimeNow()` seconds, which clients can read
	too.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Levels = require(ReplicatedStorage.Shared.Config.Levels)
local Map = require(ReplicatedStorage.Shared.Config.Map)
local PlantsConfig = require(ReplicatedStorage.Shared.Config.Plants)
local Seedling = require(ReplicatedStorage.Shared.Config.Seedling)
local Evolution = require(ReplicatedStorage.Shared.Config.Evolution)
local PowerUpsConfig = require(ReplicatedStorage.Shared.Config.PowerUps)
local Npc = require(ReplicatedStorage.Shared.Config.Npc)
local TestArenaConfig = require(ReplicatedStorage.Shared.Config.TestArena)
local EvolutionRules = require(ReplicatedStorage.Shared.Rules.Evolution)
local Growth = require(ReplicatedStorage.Shared.Rules.Growth)
local Motion = require(ReplicatedStorage.Shared.Rules.Motion)
local PowerUps = require(ReplicatedStorage.Shared.Rules.PowerUps)
local Slots = require(ReplicatedStorage.Shared.Rules.Slots)

local Data = require(script.Parent.Data)
local Effects = require(script.Parent.Effects)
local Log = require(script.Parent.Log)
local MapBuilder = require(script.Parent.MapBuilder)
local PlantModel = require(script.Parent.PlantModel)
local Util = require(script.Parent.Util)

local Plants = {}

export type Plant = {
	id: number,
	name: string,
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	player: Player?,
	isNpc: boolean,
	alive: boolean,
	rings: number,
	level: number,
	slots: Slots.Slots,
	slotReadyAt: { [number]: number },
	lastBiteAt: number?,
	spawnedAt: number,
	protectedUntil: number,
	-- Growing up a level: safe and unable to attack until then, and set
	-- while its new look is still to come.
	evolvingUntil: number,
	evolveToken: {}?,
	lockoutUntil: number,
	holdUntil: number,
	-- Set while another plant holds this one in its mouth.
	heldToken: {}?,
	spinToken: {}?,
	-- When the plant can jump again after landing, and whether it was in the
	-- air last time Zones looked.
	jumpReadyAt: number,
	wasInAir: boolean,
	-- True while the player watches their new tree grow after rooting.
	watchingTree: boolean,
	flyUntil: number,
	ballUntil: number,
	-- A defence's shield ball: the family it stops, and until when.
	shieldFamily: string?,
	shieldUntil: number,
	burstUntil: number,
	invisibleUntil: number,
	-- Hiding grass doesn't hide a plant that attacked until this time.
	grassRevealUntil: number,
	stickyUntil: number,
	fertilised: boolean,
	inField: boolean,
	droppedSinceSpawn: boolean,
	fightStartLevels: { [number]: number },
	-- Most levels it was above each attacker at any of their bites.
	fightGaps: { [number]: number },
	-- A plant of the test arena (Services/TestArena): where its feet stay,
	-- and what is written under its name.
	home: CFrame?,
	note: string?,
}

-- Fired as (plant, oldLevel, newLevel, poppedPowerUpIds, cause).
Plants.levelChanged = Util.signal()
-- Fired as (plant, reason) after a plant respawns.
Plants.respawned = Util.signal()

local byModel: { [Model]: Plant } = {}
local byPlayer: { [Player]: Plant } = {}
local nextId = 1

function Plants.now(): number
	return workspace:GetServerTimeNow()
end

function Plants.all(): { Plant }
	local list = {}
	for _, plant in byModel do
		if plant.alive then
			table.insert(list, plant)
		end
	end
	return list
end

function Plants.fromModel(model: Instance?): Plant?
	if model == nil or not model:IsA("Model") then
		return nil
	end
	local plant = byModel[model]
	return if plant and plant.alive then plant else nil
end

function Plants.forPlayer(player: Player): Plant?
	local plant = byPlayer[player]
	return if plant and plant.alive then plant else nil
end

function Plants.scale(plant: Plant): number
	return PlantsConfig.scaleByLevel[plant.level]
end

function Plants.radius(plant: Plant): number
	return PlantsConfig.radiusAtScale1 * Plants.scale(plant)
end

function Plants.position(plant: Plant): Vector3
	return plant.root.Position
end

-- The most rings this plant may hold (NPCs stop below rooting).
function Plants.maxRings(plant: Plant): number
	if plant.home then
		return Levels.rootRings - 1
	end
	if plant.isNpc then
		local next = Levels.list[Npc.maxLevel + 1]
		return if next then next.minRings - 1 else Levels.rootRings - 1
	end
	return Levels.rootRings
end

function Plants.isProtected(plant: Plant, now: number?): boolean
	local t = now or Plants.now()
	return plant.inField
		or plant.watchingTree
		or t < plant.protectedUntil
		or t < plant.evolvingUntil
		or t < plant.ballUntil
end

-- Whether other players' clicks skip a plant because nothing can hurt it. A
-- Blowfish ball can be hit: it bounces.
function Plants.isUntouchable(plant: Plant, now: number?): boolean
	local t = now or Plants.now()
	return Plants.isProtected(plant, t) and t >= plant.ballUntil
end

local function slotIds(plant: Plant): { string }
	local ids = {}
	for _, list in { plant.slots.attack, plant.slots.defence } do
		for _, slot in list do
			if slot.id then
				table.insert(ids, slot.id)
			end
			if slot.boost then
				table.insert(ids, slot.boost)
			end
		end
	end
	return ids
end

-- Copies state to attributes the client HUD reads, and refreshes the look.
function Plants.sync(plant: Plant)
	local info = Levels.list[plant.level]
	local model = plant.model
	model:SetAttribute("PlantId", plant.id)
	model:SetAttribute("PlantLevel", plant.level)
	model:SetAttribute("Protected", Plants.isUntouchable(plant))
	if plant.note then
		local text = `Level {plant.level} {info.name}\n{plant.note}`
		PlantModel.setLabel(model, text, TestArenaConfig.label)
	else
		PlantModel.setLabel(model, `{plant.name}\n{info.name}`)
	end
	PlantModel.showPowerUps(model, slotIds(plant))
	local player = plant.player
	if player == nil then
		return
	end
	player:SetAttribute("Rings", plant.rings)
	player:SetAttribute("Level", plant.level)
	player:SetAttribute("LevelName", info.name)
	player:SetAttribute("AttackSlots", #plant.slots.attack)
	player:SetAttribute("DefenceSlots", #plant.slots.defence)
	for index = 1, 3 do
		local slot = plant.slots.attack[index]
		player:SetAttribute(`Attack{index}`, if slot and slot.id then slot.id else "")
		player:SetAttribute(`Attack{index}ReadyAt`, plant.slotReadyAt[index] or 0)
		player:SetAttribute(`Attack{index}Boost`, if slot and slot.boost then slot.boost else "")
	end
	for index = 1, 2 do
		local slot = plant.slots.defence[index]
		player:SetAttribute(`Defence{index}`, if slot and slot.id then slot.id else "")
	end
	player:SetAttribute("Fertilised", plant.fertilised)
	player:SetAttribute("LockoutUntil", plant.lockoutUntil)
	local stats = player:FindFirstChild("leaderstats")
	local rings = stats and stats:FindFirstChild("Rings") :: IntValue?
	if rings then
		rings.Value = plant.rings
	end
end

-- Each level has its own collision group, so the invisible walls (safe
-- field, hollow log ends, moon bridge) stop the right plants.
local function applyCollision(plant: Plant)
	if plant.model:GetAttribute("CollisionLevel") ~= plant.level then
		MapBuilder.setPlantLevel(plant.model, plant.level)
	end
end

-- Puts a plant that can't move back on its spot, its feet on the ground, and
-- keeps it there.
function Plants.pin(plant: Plant)
	local home = plant.home
	if home == nil then
		return
	end
	local root, model = plant.root, plant.model
	root.Anchored = true
	local place = home * CFrame.new(0, PlantsConfig.rootHeight * Plants.scale(plant), 0)
	model:PivotTo(place * root.CFrame:ToObjectSpace(model:GetPivot()))
end

local function applyScale(plant: Plant)
	-- Any change still to come has been overtaken.
	plant.evolveToken = nil
	local scale = Plants.scale(plant)
	PlantModel.setLook(plant.model, plant.level)
	if math.abs(plant.model:GetScale() - scale) > 0.001 then
		plant.model:ScaleTo(scale)
	end
	applyCollision(plant)
	Plants.pin(plant)
end

-- Growing up (Config/Evolution): every player's game plays the leaves, and
-- the plant's own the camera. Its new look comes a moment later, behind the
-- leaves, and nothing can attack it until it is over. Some levels then grow to
-- their new size bit by bit (Evolution.byLevel).
local function evolve(plant: Plant, now: number)
	local token = {}
	plant.evolveToken = token
	local times = EvolutionRules.forLevel(Evolution, plant.level)
	plant.evolvingUntil = now + times.safe
	applyCollision(plant)
	Effects.sendAll("evolve", { model = plant.model, level = plant.level })
	local function current(): boolean
		return plant.evolveToken == token and plant.alive and plant.model.Parent ~= nil
	end
	task.delay(times.swapAt, function()
		if not current() then
			return
		end
		local start = os.clock()
		local from, to = plant.model:GetScale(), Plants.scale(plant)
		if times.growSeconds > 0 then
			PlantModel.setLook(plant.model, plant.level)
			Plants.sync(plant)
			while os.clock() - start < times.growSeconds do
				task.wait(times.growStep)
				if not current() then
					return
				end
				local t = times.swapAt + os.clock() - start
				plant.model:ScaleTo(EvolutionRules.scaleAt(times, from, to, t))
			end
		end
		applyScale(plant)
		Plants.sync(plant)
	end)
end

-- Sets a plant's rings, handling level ups and level drops. Returns the
-- power ups that popped out of lost slots.
function Plants.setRings(plant: Plant, rings: number, cause: string): { string }
	local now = Plants.now()
	plant.rings = math.clamp(math.floor(rings), 0, Plants.maxRings(plant))
	local oldLevel = plant.level
	local newLevel = Growth.levelFor(Levels.list, plant.rings)
	local popped = {}
	if newLevel ~= oldLevel then
		plant.level = newLevel
		local info = Levels.list[newLevel]
		popped = Slots.resize(plant.slots, info.attackSlots, info.defenceSlots)
		if plant.home and newLevel > oldLevel then
			-- A test plant changes at once, ready to be attacked again.
			plant.evolvingUntil = 0
			applyScale(plant)
		elseif newLevel > oldLevel then
			-- Behind the leaves, a moment later.
			evolve(plant, now)
		else
			-- At once, with a small burst of leaves; it can move on.
			plant.evolvingUntil = 0
			applyScale(plant)
			Effects.sendAll("shrink", { model = plant.model, level = oldLevel })
		end
		local player = plant.player
		if newLevel > oldLevel then
			Effects.notify(player, `You grew into a {info.name}!`, "good")
			Effects.send(player, "sound", { name = "levelUp" })
			Log.event(player, `ReachedLevel{newLevel}`, math.floor(now - plant.spawnedAt), cause)
			-- Too big for the tunnels: put out at the nearest way out.
			-- Too big for a hollow log: put out past the nearer end.
			-- Too big for the potting shed: put out of the nearer door.
			local function outgrew(limit: number): boolean
				return newLevel > limit and oldLevel <= limit
			end
			local exit = if outgrew(Map.Hills.tunnelMaxLevel)
				then MapBuilder.tunnelExit(Plants.position(plant))
				else nil
			if exit == nil and outgrew(Map.Forest.logMaxLevel) then
				exit = MapBuilder.hollowLogExit(Plants.position(plant))
			end
			if exit == nil and outgrew(Map.Grassland.shed.maxLevel) then
				exit = MapBuilder.shedExit(Plants.position(plant))
			end
			if exit then
				-- Dropped from its own height, so it lands on its feet.
				local height = PlantsConfig.heightAtScale1 * Plants.scale(plant)
				Plants.teleport(plant, exit + Vector3.new(0, height, 0))
			end
			if newLevel == #Levels.list then
				Data.count(player, "reachedTopLevel")
				if not plant.droppedSinceSpawn then
					Data.count(player, "untouchable")
				end
			end
		else
			plant.droppedSinceSpawn = true
			Effects.notify(player, `You shrank to a {info.name}!`, "bad")
			Effects.sound("levelDown", Plants.position(plant))
			Log.event(player, "LevelDrop", newLevel, `cause={cause}`)
		end
		Plants.levelChanged:fire(plant, oldLevel, newLevel, popped, cause)
	end
	Plants.sync(plant)
	return popped
end

-- Plants told that only rings from other plants count now.
local toldPlantRingsOnly: { [Plant]: boolean } = setmetatable({}, { __mode = "k" }) :: any

function Plants.addRings(plant: Plant, amount: number, cause: string)
	-- A test plant keeps its level.
	if plant.home then
		return
	end
	-- With the bots off (test mode) there may be no plant to bite, so
	-- everything counts.
	local allowed = if Npc.botsOn
		then Growth.allowedRings(Levels, plant.rings, amount, cause)
		else amount
	if allowed < amount and not toldPlantRingsOnly[plant] then
		toldPlantRingsOnly[plant] = true
		Effects.notify(plant.player, "Only grow now with rings from other plants", "info")
	end
	if allowed == 0 then
		return
	end
	Plants.setRings(plant, plant.rings + allowed, cause)
end

-- A power up or boost went into this slot of the player's panel (its name in
-- Config/AttackPanelArt): the button flashes, with a bing.
local function gotPowerUp(plant: Plant, button: string)
	Effects.send(plant.player, "sound", { name = "powerUp" })
	Effects.send(plant.player, "gotPowerUp", { button = button })
end

-- Puts a power up into a slot of the right type. Returns true if it was kept.
function Plants.givePowerUp(plant: Plant, id: string): boolean
	local slotType = PowerUps.slotTypeFor(PowerUpsConfig, id)
	local name = PowerUpsConfig.creatures[id].name
	if slotType == "boost" then
		-- Boosts ride on a loaded attack of their family, or are lost.
		local boosted = Slots.addBoost(plant.slots, id, function(attackId)
			return PowerUps.canBoost(PowerUpsConfig, id, attackId)
		end)
		local familyName = PowerUpsConfig.families[PowerUpsConfig.creatures[id].family].name
		if boosted == nil then
			Effects.notify(plant.player, `{name} needs a {familyName} attack.`, "bad")
			return false
		end
		Plants.sync(plant)
		gotPowerUp(plant, `Slot{boosted}`)
		return true
	end
	local index = Slots.add(plant.slots, slotType, id)
	if index == nil then
		-- Every plant has an attack slot, so it is a shield.
		Effects.notify(plant.player, "No shield slot. Grow bigger!", "bad")
		return false
	end
	if slotType == "attack" then
		plant.slotReadyAt[index] = 0
	end
	Plants.sync(plant)
	gotPowerUp(plant, if slotType == "attack" then `Slot{index}` else `Shield{index}`)
	return true
end

-- Moves a plant to a spot (keeps it upright).
function Plants.teleport(plant: Plant, position: Vector3)
	plant.model:PivotTo(CFrame.new(position))
end

-- The starting animation (build 28, Config/Seedling.wake): the pot breaks and
-- the legs lift it. `full` is all of it, for a player's first time in this
-- game; otherwise the short one. A player's own game plays it and holds them
-- still until the legs are down; other players' games see it from the
-- attributes. The server holds a bot.
local function wake(plant: Plant, frame: CFrame, full: boolean)
	plant.model:SetAttribute("WakeFull", full)
	plant.model:SetAttribute("WakeAt", Plants.now())
	if plant.player then
		Effects.send(plant.player, "wake", { full = full, frame = frame })
		return
	end
	local token = {}
	plant.spinToken = token
	plant.root.Anchored = true
	local held = Seedling.wake.free - (if full then 0 else Seedling.wake.shortFrom)
	task.delay(held, function()
		if plant.spinToken ~= token then
			return
		end
		plant.spinToken = nil
		if plant.heldToken == nil and plant.root.Parent then
			plant.root.Anchored = false
		end
	end)
end

-- Players who have seen the whole starting animation in this game.
local hasWoken: { [Player]: boolean } = setmetatable({}, { __mode = "k" }) :: any

-- Puts a plant at a spawn spot (in a random conservatory corner) and plays the
-- starting animation. A plant with the placeholder look spins round once
-- instead (Map.Conservatory.spawn): a player's own client spins their
-- character; the server spins a bot.
function Plants.arrive(plant: Plant)
	if plant.home then
		Plants.pin(plant)
		return
	end
	local frame = MapBuilder.spawnFrame()
	plant.model:PivotTo(frame)
	if PlantModel.isSeedling(plant.model) then
		local first = plant.player ~= nil and not hasWoken[plant.player]
		if plant.player then
			hasWoken[plant.player] = true
		end
		wake(plant, frame, first)
		return
	end
	local spawn = Map.Conservatory.spawn
	if plant.player then
		-- The player's own game moves the character too: it controls the
		-- character, so a move from here alone can be overruled.
		Effects.send(
			plant.player,
			"spin",
			{ seconds = spawn.spinSeconds, turns = spawn.spinTurns, frame = frame }
		)
		return
	end
	local root = plant.root
	local token = {}
	plant.spinToken = token
	local start = os.clock()
	local base = plant.model:GetPivot()
	root.Anchored = true
	local connection
	connection = RunService.Heartbeat:Connect(function()
		local t = os.clock() - start
		local done = t >= spawn.spinSeconds
			or plant.spinToken ~= token
			or plant.heldToken ~= nil
			or root.Parent == nil
		if done then
			connection:Disconnect()
			if plant.spinToken == token then
				plant.spinToken = nil
				plant.model:PivotTo(base)
				if plant.heldToken == nil and root.Parent then
					root.Anchored = false
				end
			end
			return
		end
		local turn = Motion.spin(t, spawn.spinSeconds, spawn.spinTurns)
		plant.model:PivotTo(base * CFrame.Angles(0, turn, 0))
	end)
end

-- Pushes a plant with a velocity. Player characters are moved by their own
-- client, so the push is sent there.
function Plants.push(plant: Plant, velocity: Vector3)
	if plant.home then
		return
	elseif plant.player then
		Effects.send(plant.player, "push", { velocity = velocity })
	else
		plant.root.AssemblyLinearVelocity = velocity
	end
end

-- Says that a plant was tossed or took off just now, so every player's game
-- can play its flaps and its landing (client Controllers/PlantSounds).
function Plants.leftGround(plant: Plant, how: "TossedAt" | "FlewAt")
	if plant.home then
		return
	end
	plant.model:SetAttribute(how, Plants.now())
end

-- A small shove that doesn't knock the plant over (a step back).
function Plants.nudge(plant: Plant, velocity: Vector3)
	if plant.home then
		return
	elseif plant.player then
		Effects.send(plant.player, "nudge", { velocity = velocity })
	else
		plant.root.AssemblyLinearVelocity += velocity
	end
end

-- Holds a plant in another plant's mouth for `seconds`, then calls
-- `release`. The victim's root is anchored and moved by the server meanwhile.
-- Stops early if either plant dies or leaves.
function Plants.hold(
	victim: Plant,
	holder: Plant,
	seconds: number,
	height: number,
	release: () -> ()
)
	local root = victim.root
	local token = {}
	victim.heldToken = token
	root.Anchored = true
	local untilAt = os.clock() + seconds
	local connection
	connection = RunService.Heartbeat:Connect(function()
		local done = os.clock() >= untilAt
			or victim.heldToken ~= token
			or not victim.alive
			or not holder.alive
			or root.Parent == nil
			or holder.root.Parent == nil
		if not done then
			local mouth = holder.root.CFrame
				* CFrame.new(0, height * Plants.scale(holder), -Plants.radius(holder))
			victim.model:PivotTo(mouth)
			return
		end
		connection:Disconnect()
		local stillHeld = victim.heldToken == token
		if stillHeld then
			victim.heldToken = nil
			if root.Parent then
				root.Anchored = false
				Plants.pin(victim)
			end
		end
		if stillHeld and victim.alive and holder.alive then
			release()
		end
	end)
end

local function resetTimers(plant: Plant, now: number)
	plant.lastBiteAt = now - 10
	plant.spawnedAt = now
	plant.protectedUntil = now
	plant.evolvingUntil = 0
	plant.lockoutUntil = 0
	plant.holdUntil = 0
	plant.flyUntil = 0
	plant.ballUntil = 0
	plant.shieldFamily = nil
	plant.shieldUntil = 0
	plant.burstUntil = 0
	plant.invisibleUntil = 0
	plant.grassRevealUntil = 0
	plant.stickyUntil = 0
	plant.fertilised = false
	plant.droppedSinceSpawn = false
	plant.fightStartLevels = {}
	plant.fightGaps = {}
	plant.slotReadyAt = {}
end

-- Starts a plant again as a Seedling. It keeps its latest attack power up.
function Plants.respawn(plant: Plant, reason: string, position: Vector3?)
	local now = Plants.now()
	local kept = Slots.latestAttack(plant.slots)
	local first = Levels.list[1]
	plant.slots = Slots.new(first.attackSlots, first.defenceSlots)
	if kept then
		Slots.add(plant.slots, "attack", kept)
	end
	resetTimers(plant, now)
	plant.model:SetAttribute("TossedAt", nil)
	plant.model:SetAttribute("FlewAt", nil)
	-- Let go if another plant was holding it.
	plant.heldToken = nil
	plant.root.Anchored = false
	plant.rings = Levels.respawnRings
	plant.level = 1
	applyScale(plant)
	PlantModel.setInvisible(plant.model, false)
	PlantModel.clearLooks(plant.model)
	if position then
		Plants.teleport(plant, position)
	else
		Plants.arrive(plant)
	end
	Plants.sync(plant)
	Plants.respawned:fire(plant, reason)
end

-- Starts tracking a character as a plant.
function Plants.register(model: Model, player: Player?, name: string): Plant?
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if humanoid == nil or root == nil then
		warn(`[Plants] {model.Name} has no Humanoid or HumanoidRootPart`)
		return nil
	end
	PlantModel.dress(model)
	MapBuilder.joinPlantGroup(model)
	local first = Levels.list[1]
	local plant: Plant = {
		id = nextId,
		name = name,
		model = model,
		humanoid = humanoid,
		root = root,
		player = player,
		isNpc = player == nil,
		alive = true,
		rings = Levels.respawnRings,
		level = 1,
		slots = Slots.new(first.attackSlots, first.defenceSlots),
		slotReadyAt = {},
		lastBiteAt = nil,
		spawnedAt = 0,
		protectedUntil = 0,
		evolvingUntil = 0,
		evolveToken = nil,
		lockoutUntil = 0,
		holdUntil = 0,
		watchingTree = false,
		jumpReadyAt = 0,
		wasInAir = false,
		flyUntil = 0,
		ballUntil = 0,
		shieldFamily = nil,
		shieldUntil = 0,
		burstUntil = 0,
		invisibleUntil = 0,
		grassRevealUntil = 0,
		stickyUntil = 0,
		fertilised = false,
		inField = false,
		droppedSinceSpawn = false,
		fightStartLevels = {},
		fightGaps = {},
		home = nil,
		note = nil,
	}
	nextId += 1
	resetTimers(plant, Plants.now())
	byModel[model] = plant
	if player then
		byPlayer[player] = plant
	end
	applyScale(plant)
	Plants.sync(plant)
	humanoid.Died:Connect(function()
		Plants.unregister(plant)
	end)
	model.AncestryChanged:Connect(function()
		if not model:IsDescendantOf(workspace) then
			Plants.unregister(plant)
		end
	end)
	return plant
end

function Plants.unregister(plant: Plant)
	if not plant.alive then
		return
	end
	plant.alive = false
	byModel[plant.model] = nil
	if plant.player and byPlayer[plant.player] == plant then
		byPlayer[plant.player] = nil
	end
end

local function makeLeaderstats(player: Player)
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	local trees = Instance.new("IntValue")
	trees.Name = "Trees"
	trees.Parent = stats
	local rings = Instance.new("IntValue")
	rings.Name = "Rings"
	rings.Parent = stats
	stats.Parent = player
end

function Plants.start()
	PlantModel.shareLooks()
	local function onPlayer(player: Player)
		makeLeaderstats(player)
		player:SetAttribute("JoinedAt", Plants.now())
		player.CharacterAdded:Connect(function(character)
			-- Wait for the body parts to arrive before dressing it.
			character:WaitForChild("HumanoidRootPart", 10)
			character:WaitForChild("Humanoid", 10)
			task.wait()
			local plant = Plants.register(character, player, player.DisplayName)
			if plant then
				Plants.arrive(plant)
				Plants.respawned:fire(plant, "joined")
			end
		end)
		if player.Character then
			task.spawn(function()
				local plant = Plants.register(player.Character :: Model, player, player.DisplayName)
				if plant then
					Plants.arrive(plant)
					Plants.respawned:fire(plant, "joined")
				end
			end)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		local joined = player:GetAttribute("JoinedAt")
		if type(joined) == "number" then
			Log.event(player, "SessionEnd", math.floor(Plants.now() - joined))
		end
		local plant = byPlayer[player]
		if plant then
			Plants.unregister(plant)
		end
	end)
end

return Plants
