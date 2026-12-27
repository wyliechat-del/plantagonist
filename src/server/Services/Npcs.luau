--[[
	NPC plants so a playtest with 3 or 4 people still feels busy (and the start
	of a solo mode). The server keeps players plus NPCs at `Npc.targetPlants`.
	NPCs wander, eat creatures, hunt smaller plants and flee bigger ones.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Shared.Config.Combat)
local CreaturesConfig = require(ReplicatedStorage.Shared.Config.Creatures)
local Map = require(ReplicatedStorage.Shared.Config.Map)
local NpcConfig = require(ReplicatedStorage.Shared.Config.Npc)
local PlantsConfig = require(ReplicatedStorage.Shared.Config.Plants)
local PowerUpsConfig = require(ReplicatedStorage.Shared.Config.PowerUps)
local Rings = require(ReplicatedStorage.Shared.Config.Rings)
local Bite = require(ReplicatedStorage.Shared.Rules.Bite)
local MapRules = require(ReplicatedStorage.Shared.Rules.Map)
local NpcRules = require(ReplicatedStorage.Shared.Rules.Npc)
local PowerUps = require(ReplicatedStorage.Shared.Rules.PowerUps)

local Combat = require(script.Parent.Combat)
local Creatures = require(script.Parent.Creatures)
local MapBuilder = require(script.Parent.MapBuilder)
local Plants = require(script.Parent.Plants)
local Util = require(script.Parent.Util)

local Npcs = {}

-- An attack waiting for its moment: a bite (`slot` nil) or a power up
-- slot, at `at` (Plants.now()).
type Pending = { at: number, slot: number? }

type Brain = {
	plant: Plants.Plant,
	wanderX: number?,
	wanderZ: number?,
	-- The plant it is hunting, and an attack on it waiting to land.
	prey: Plants.Plant?,
	pending: Pending?,
	stuck: NpcRules.Stuck?,
}

local folder: Folder
local brains: { Brain } = {}
local nameIndex = 0

local function territoryNames(): { string }
	local names = {}
	for name in Map.territories do
		table.insert(names, name)
	end
	table.sort(names)
	return names
end

-- Makes a plant without a player, its root at `frame`. Nil if it can't.
function Npcs.make(name: string, frame: CFrame): Plants.Plant?
	local ok, model = pcall(function()
		return Players:CreateHumanoidModelFromDescription(
			Instance.new("HumanoidDescription"),
			Enum.HumanoidRigType.R15
		)
	end)
	if not ok or model == nil then
		warn(`[Npcs] couldn't make an NPC: {model}`)
		return nil
	end
	model.Name = name
	model:PivotTo(frame)
	model.Parent = folder
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		pcall(function()
			root:SetNetworkOwner(nil)
		end)
	end
	local plant = Plants.register(model, nil, name)
	if plant then
		Plants.sync(plant)
	else
		model:Destroy()
	end
	return plant
end

local function spawnNpc()
	nameIndex += 1
	local name = NpcConfig.names[(nameIndex - 1) % #NpcConfig.names + 1]
	local x, z = MapRules.randomPointIn(Map, Util.pick(territoryNames()), Util.random)
	local plant = Npcs.make(name, CFrame.new(x, MapBuilder.groundY(x, z) + 4, z))
	if plant then
		table.insert(brains, { plant = plant })
	end
end

local function seen(brain: Brain): ({ NpcRules.Seen }, { NpcRules.Seen })
	local me = brain.plant
	local position = me.root.Position
	local plants, creatures = {}, {}
	for _, other in Plants.all() do
		-- Plants using the Invisible power or hiding in grass can't be seen.
		local model = other.model
		local unseen = model:GetAttribute("Invisible") == true
			or model:GetAttribute("InGrass") == true
		if other ~= me and not unseen then
			local there = other.root.Position
			if Util.flatDistance(position, there) <= NpcConfig.sightDistance then
				-- Protected plants can still scare an NPC, but aren't worth hunting.
				local level = other.level
				if Plants.isProtected(other) and level < me.level then
					level = me.level
				end
				table.insert(plants, { key = other, level = level, x = there.X, z = there.Z })
			end
		end
	end
	for _, creature in Creatures.all() do
		local there = creature.part.Position
		local isFly = creature.id == "fly"
		-- Sleeping bats hang up in the forest trees, out of an NPC's reach.
		local usable = if isFly then me.rings < Rings.fliesMaxRings else creature.roost == nil
		if usable and Util.flatDistance(position, there) <= NpcConfig.sightDistance then
			local inField = MapRules.inField(Map, there.X, there.Z)
			if not inField or MapRules.canBeInField(Map, me.level) then
				table.insert(creatures, { key = creature, x = there.X, z = there.Z })
			end
		end
	end
	return plants, creatures
end

local function loadedAttack(plant: Plants.Plant, kinds: { [string]: boolean }): number?
	for index, slot in plant.slots.attack do
		if slot.id and kinds[PowerUps.kindOf(PowerUpsConfig, slot.id)] then
			return index
		end
	end
	return nil
end

local function attackWait(): number
	return Util.between(NpcConfig.attackWaitMin, NpcConfig.attackWaitMax)
end

-- An NPC judges its bite area with this many studs added all round.
local REACH_EXTRA = PlantsConfig.hitTolerance / 2

-- Whether an NPC's prey is in reach of a bite, or of a power up slot's attack.
local function reaches(me: Plants.Plant, prey: Plants.Plant, slot: number?): boolean
	local id = if slot then me.slots.attack[slot].id else nil
	local kind = if id then PowerUps.kindOf(PowerUpsConfig, id) else nil
	if kind == "range" then
		return Combat.dropHoldsPlant(me, prey, 0)
	end
	return Combat.areaHoldsPlant(me, prey, REACH_EXTRA, kind == "melee")
end

-- Runs every `fightCheckSeconds` for an NPC hunting a plant: starts the
-- wait for a bite once the prey is in reach and the bite cooldown is over,
-- drops a waiting attack if the prey gets out of its reach, and lands it
-- when the wait is over.
local function fight(brain: Brain)
	local me, prey = brain.plant, brain.prey
	if prey == nil then
		return
	end
	if not prey.alive or prey.model.Parent == nil then
		brain.prey = nil
		brain.pending = nil
		return
	end
	local now = Plants.now()
	local pending = brain.pending
	if pending then
		local slot = pending.slot
		-- Dropped if the power up has gone or the prey got out of reach.
		local gone = slot ~= nil and me.slots.attack[slot].id == nil
		if gone or not reaches(me, prey, slot) then
			brain.pending = nil
		elseif now >= pending.at then
			brain.pending = nil
			if slot then
				Combat.useSlot(me, slot, prey.model)
			else
				Combat.bite(me, prey.model)
			end
		end
	elseif Bite.canBite(CombatConfig, now, me.lastBiteAt, nil) and reaches(me, prey) then
		brain.pending = { at = now + attackWait(), slot = nil }
	end
end

-- Walks towards `goal`, or round what it is stuck against. `arrived`: it is
-- close enough to what it wants, so standing still is fine.
local function walk(brain: Brain, goal: Vector3, arrived: boolean)
	local me = brain.plant
	local position, now = me.root.Position, Plants.now()
	local stuck = brain.stuck or NpcRules.newStuck(position.X, position.Z, now)
	brain.stuck = stuck
	local trying = not arrived
		and me.humanoid.WalkSpeed > 0
		and not me.root.Anchored
		and me.heldToken == nil
		and now >= me.holdUntil
		and now >= me.evolvingUntil
	local dx, dz =
		NpcRules.unstick(NpcConfig, stuck, now, position.X, position.Z, goal.X, goal.Z, trying)
	if dx and dz then
		goal = position + Vector3.new(dx, 0, dz) * 30
	end
	me.humanoid:MoveTo(goal)
end

local function think(brain: Brain)
	local me = brain.plant
	local position = me.root.Position
	local plants, creatures = seen(brain)
	local action = NpcRules.decide(
		NpcConfig,
		{ level = me.level, x = position.X, z = position.Z },
		plants,
		creatures
	)

	if action.kind ~= "hunt" then
		brain.prey = nil
		brain.pending = nil
	end
	if action.kind == "flee" then
		local threat = action.key :: Plants.Plant
		local away = position - threat.root.Position
		local flat = Vector3.new(away.X, 0, away.Z)
		local direction = if flat.Magnitude > 0.01 then flat.Unit else Vector3.xAxis
		walk(brain, position + direction * 30, false)
		local special = loadedAttack(me, { special = true })
		if special and Util.random() < NpcConfig.powerUpChance then
			Combat.useSlot(me, special, nil)
		end
	elseif action.kind == "hunt" then
		local prey = action.key :: Plants.Plant
		if brain.prey ~= prey then
			brain.pending = nil
		end
		brain.prey = prey
		local there = prey.root.Position
		walk(brain, there, reaches(me, prey))
		local attack = loadedAttack(me, { melee = true, range = true })
		if brain.pending == nil and attack and Util.random() < NpcConfig.powerUpChance then
			if reaches(me, prey, attack) then
				-- The attack lands after the wait (see `fight`).
				brain.pending = { at = Plants.now() + attackWait(), slot = attack }
			end
		end
	elseif action.kind == "eat" then
		local creature = action.key :: Creatures.Creature
		local there = creature.part.Position
		local near = Combat.areaHolds(me, there, creature.radius, REACH_EXTRA)
		walk(brain, there, false)
		if near then
			Combat.bite(me, creature.part)
		end
	else
		local wx, wz = brain.wanderX, brain.wanderZ
		if wx == nil or wz == nil or Util.flatDistance(position, Vector3.new(wx, 0, wz)) < 6 then
			local territory = MapRules.territoryAt(Map, position.X, position.Z)
			if territory == "Field" then
				territory = Util.pick(territoryNames())
			end
			wx, wz = MapRules.randomPointIn(Map, territory, Util.random)
			brain.wanderX, brain.wanderZ = wx, wz
		end
		walk(brain, Vector3.new(wx :: number, position.Y, wz :: number), false)
	end
end

local function balance()
	for index = #brains, 1, -1 do
		local brain = brains[index]
		if not brain.plant.alive then
			if brain.plant.model.Parent then
				brain.plant.model:Destroy()
			end
			table.remove(brains, index)
		end
	end
	local wanted = math.max(0, NpcConfig.targetPlants - #Players:GetPlayers())
	if #brains < wanted then
		spawnNpc()
	elseif #brains > wanted then
		local brain = table.remove(brains) :: Brain
		Plants.unregister(brain.plant)
		brain.plant.model:Destroy()
	end
end

function Npcs.start()
	folder = Util.folder("NPCs")
	if CreaturesConfig.chameleon.everyPerch then
		-- Chameleon test build (Wylie, build 26N): no bot plants.
		print("[Npcs] no bot plants in the chameleon placement test")
		return
	end
	if not NpcConfig.botsOn then
		print("[Npcs] bot plants are off (Config/Npc.botsOn)")
		return
	end
	task.spawn(function()
		while true do
			balance()
			task.wait(2)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(NpcConfig.thinkEverySeconds)
			for _, brain in brains do
				if brain.plant.alive then
					local ok, err = pcall(think, brain)
					if not ok then
						warn(`[Npcs] {err}`)
					end
				end
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(NpcConfig.fightCheckSeconds)
			for _, brain in brains do
				if brain.plant.alive and brain.prey then
					local ok, err = pcall(fight, brain)
					if not ok then
						warn(`[Npcs] {err}`)
					end
				end
			end
		end
	end)
end

return Npcs
