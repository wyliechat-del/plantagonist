--[[
	The power up test arena (Config/TestArena): one plant of each level round
	the safe field that can't move, with power ups that never run out, and one
	fruit of every power up between them.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config.TestArena)
local Levels = require(ReplicatedStorage.Shared.Config.Levels)
local Map = require(ReplicatedStorage.Shared.Config.Map)
local PowerUpsConfig = require(ReplicatedStorage.Shared.Config.PowerUps)
local PowerUps = require(ReplicatedStorage.Shared.Rules.PowerUps)
local Rules = require(ReplicatedStorage.Shared.Rules.TestArena)
local Slots = require(ReplicatedStorage.Shared.Rules.Slots)

local Combat = require(script.Parent.Combat)
local MapBuilder = require(script.Parent.MapBuilder)
local Npcs = require(script.Parent.Npcs)
local Pickups = require(script.Parent.Pickups)
local Plants = require(script.Parent.Plants)
local Util = require(script.Parent.Util)

local TestArena = {}

type Post = {
	plant: Plants.Plant,
	kit: Rules.Kit,
	level: number,
	-- Its rings when it was last looked at, and when it last lost some.
	rings: number,
	hurtAt: number,
	-- When it may attack next, or nil while no player is in reach.
	attackAt: number?,
	lastAttackAt: number,
}

local rayParams = RaycastParams.new()

-- The top of the terrain's grass at (x, z), or nil if the ray meets something
-- else or nothing (some spots have no terrain).
local function grassAt(x: number, z: number): number?
	local from = Vector3.new(x, Map.groundY + Config.lookFrom, z)
	local hit = workspace:Raycast(from, Vector3.new(0, -2 * Config.lookFrom, 0), rayParams)
	return if hit and hit.Instance == workspace.Terrain then hit.Position.Y else nil
end

-- Where a plant's feet belong, looking out from the field.
-- The second result says whether that is on grass.
local function homeOf(post: any): (CFrame, boolean)
	local x, z, lookX, lookZ = Rules.spot(Map, post)
	local grass = grassAt(x, z)
	local feet = Vector3.new(x, grass or MapBuilder.groundY(x, z), z)
	return CFrame.lookAt(feet, feet + Vector3.new(lookX, 0, lookZ)), grass ~= nil
end

local function fill(post: Post)
	local plant = post.plant
	local note = Rules.note(PowerUpsConfig, post.kit, #plant.slots.attack, #plant.slots.defence)
	local changed = Slots.fill(plant.slots, post.kit.attack, post.kit.defence)
	if changed or plant.note ~= note then
		plant.note = note
		Plants.sync(plant)
	end
end

local function reaches(plant: Plants.Plant, victim: Plants.Plant, id: string): boolean
	return if PowerUps.kindOf(PowerUpsConfig, id) == "range"
		then Combat.dropHoldsPlant(plant, victim, 0)
		else Combat.areaHoldsPlant(plant, victim, 0, true)
end

-- The attacks that reach a player now: a slot and who it would hit.
local function chances(plant: Plants.Plant): { { slot: number, victim: Plants.Plant } }
	local list = {}
	for _, victim in Plants.all() do
		local unseen = victim.model:GetAttribute("Invisible") == true
			or victim.model:GetAttribute("InGrass") == true
		if victim.player and not unseen and not Plants.isUntouchable(victim) then
			for index, slot in plant.slots.attack do
				if slot.id and reaches(plant, victim, slot.id) then
					table.insert(list, { slot = index, victim = victim })
				end
			end
		end
	end
	return list
end

local function attack(post: Post, now: number)
	local plant = post.plant
	local list = chances(plant)
	if #list == 0 then
		post.attackAt = nil
		return
	end
	local attackAt = post.attackAt
		or math.max(now + Config.firstAttackSeconds, post.lastAttackAt + Config.attackEverySeconds)
	post.attackAt = attackAt
	if now < attackAt or now < plant.lockoutUntil then
		return
	end
	local chance = Util.pick(list)
	local victim = chance.victim
	if Combat.useSlot(plant, chance.slot, victim.model, victim.root.Position) then
		post.lastAttackAt = now
		post.attackAt = nil
	end
end

local function step(post: Post)
	local plant = post.plant
	local now = Plants.now()
	if plant.rings < post.rings then
		post.hurtAt = now
	end
	post.rings = plant.rings
	local own = Rules.rings(Levels, post.level)
	if plant.rings < own and now - post.hurtAt >= Config.regrowSeconds then
		Plants.setRings(plant, own, "testArena")
		post.rings = plant.rings
	end
	fill(post)
	attack(post, now)
	fill(post)
end

local function plantOne(config: any)
	local level = Levels.list[config.level]
	local home, onGrass = homeOf(config)
	local plant = Npcs.make(level.name, home)
	if plant == nil then
		return
	end
	local rings = Rules.rings(Levels, config.level)
	plant.home = home
	Plants.setRings(plant, rings, "testArena")
	Plants.pin(plant)
	local post: Post = {
		plant = plant,
		kit = Rules.kit(PowerUpsConfig, level, Util.random),
		level = config.level,
		rings = rings,
		hurtAt = 0,
		attackAt = nil,
		lastAttackAt = 0,
	}
	fill(post)
	print(`[TestArena] {level.name}: {string.gsub(plant.note or "", "\n", "; ")}`)
	-- The grass can answer late: stand on it once it does.
	while plant.alive do
		task.wait(Config.checkSeconds)
		if not onGrass and plant.heldToken == nil then
			home, onGrass = homeOf(config)
			if onGrass then
				plant.home = home
				Plants.pin(plant)
			end
		end
		local ok, err = pcall(step, post)
		if not ok then
			warn(`[TestArena] {level.name}: {err}`)
		end
	end
end

function TestArena.start()
	if not Config.on then
		return
	end
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = { Util.folder("NPCs") }
	for _, config in Config.posts do
		task.spawn(plantOne, config)
	end
	for _, fruit in Config.fruit do
		local x, z, lookX, lookZ = Rules.spot(Map, fruit)
		local facing = Vector3.new(lookX, 0, lookZ)
		task.spawn(Pickups.keepFruit, x, z, facing, fruit.powerUp, Config.fruitRefillSeconds)
	end
end

return TestArena
