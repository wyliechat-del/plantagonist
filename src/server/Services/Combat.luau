--[[
	Bites and power ups. Clients ask through the Bite and UseSlot remotes;
	NPCs call `Combat.bite` and `Combat.useSlot` directly. The server checks
	every request (cooldown, reach, protection) before anything happens.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CombatConfig = require(ReplicatedStorage.Shared.Config.Combat)
local CreaturesConfig = require(ReplicatedStorage.Shared.Config.Creatures)
local Levels = require(ReplicatedStorage.Shared.Config.Levels)
local Map = require(ReplicatedStorage.Shared.Config.Map)
local PlantsConfig = require(ReplicatedStorage.Shared.Config.Plants)
local PowerUpLooks = require(ReplicatedStorage.Shared.Config.PowerUpLooks)
local PowerUpsConfig = require(ReplicatedStorage.Shared.Config.PowerUps)
local Rings = require(ReplicatedStorage.Shared.Config.Rings)
local AwardsConfig = require(ReplicatedStorage.Shared.Config.Awards)
local AwardRules = require(ReplicatedStorage.Shared.Rules.Awards)
local Aim = require(ReplicatedStorage.Shared.Rules.Aim)
local Bite = require(ReplicatedStorage.Shared.Rules.Bite)
local Growth = require(ReplicatedStorage.Shared.Rules.Growth)
local MapRules = require(ReplicatedStorage.Shared.Rules.Map)
local HitCheck = require(ReplicatedStorage.Shared.Rules.HitCheck)
local PowerUps = require(ReplicatedStorage.Shared.Rules.PowerUps)
local Slots = require(ReplicatedStorage.Shared.Rules.Slots)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local Creatures = require(script.Parent.Creatures)
local Data = require(script.Parent.Data)
local Effects = require(script.Parent.Effects)
local Log = require(script.Parent.Log)
local MapBuilder = require(script.Parent.MapBuilder)
local Pickups = require(script.Parent.Pickups)
local PlantModel = require(script.Parent.PlantModel)
local Plants = require(script.Parent.Plants)
local Util = require(script.Parent.Util)

type Plant = Plants.Plant

-- How each family's shots look.
local FAMILY_LOOKS: { [string]: any } = {
	Venom = PowerUpLooks.venom,
	BiteAndSlash = PowerUpLooks.slash,
	Strangle = PowerUpLooks.strangle,
}

local Combat = {}

-- A bot's snap at nothing goes this far ahead, past any bite area.
local MISS_AHEAD = 100

local function gapTo(attacker: Plant, position: Vector3, radius: number): number
	local a = attacker.root.Position
	return HitCheck.gap(
		a.X,
		a.Y,
		a.Z,
		Plants.radius(attacker),
		position.X,
		position.Y,
		position.Z,
		radius
	)
end

-- The way a plant faces, along the ground.
local function facing(plant: Plant): Vector3
	local look = plant.root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	return if flat.Magnitude > 0.01 then flat.Unit else Vector3.zAxis
end

-- The balls over a plant's body that shots hit (Config/Plants.bodies).
local function bodyOf(plant: Plant): { Aim.Ball }
	local at, look = plant.root.Position, facing(plant)
	return Aim.bodyAt(
		PlantsConfig.bodies[plant.level],
		Plants.scale(plant),
		PlantsConfig.rootHeight,
		at.X,
		at.Y,
		at.Z,
		look.X,
		look.Z
	)
end

-- Where a plant's bites and melee power ups reach (Config/Combat.biteAreas),
-- with `extra` studs all round.
local function biteArea(plant: Plant, extra: number, isMelee: boolean?): Aim.Area
	local at, look = plant.root.Position, facing(plant)
	return Aim.areaAt(
		if isMelee
			then Bite.meleeArea(CombatConfig, plant.level)
			else CombatConfig.biteAreas[plant.level],
		Plants.scale(plant),
		CombatConfig.biteHeightStuds + Plants.radius(plant),
		at.X,
		at.Y,
		at.Z,
		look.X,
		look.Z,
		extra
	)
end

-- Where a plant's shots reach from the ground (Config/Combat.teardrop), with
-- `extra` studs all round.
local function shotDrop(plant: Plant, extra: number): Aim.Drop
	local at, look = plant.root.Position, facing(plant)
	return Aim.dropAt(
		CombatConfig.teardrop,
		Bite.rangeStuds(CombatConfig, plant.level),
		CombatConfig.biteAreas[plant.level].ahead,
		Plants.scale(plant),
		at.X,
		at.Y,
		at.Z,
		look.X,
		look.Z,
		extra
	)
end

-- A plant using the Stick Insect: no attack can hit it.
local function isUnseen(plant: Plant): boolean
	return plant.model:GetAttribute("Invisible") == true
end

-- Attacking ends the Stick Insect's hiding (build 46, Wylie).
local function reveal(plant: Plant, now: number)
	if now < plant.invisibleUntil then
		plant.invisibleUntil = 0
		PlantModel.setInvisible(plant.model, false)
	end
end

-- A ball (a creature or cow), or a plant's whole body, for Aim.inArea.
local function ballAt(position: Vector3, radius: number): Aim.Candidate
	return { key = nil, x = position.X, y = position.Y, z = position.Z, radius = radius }
end

local function plantTarget(plant: Plant): Aim.Candidate
	local target = ballAt(plant.root.Position, Plants.radius(plant))
	target.body = bodyOf(plant)
	return target
end

-- Whether a plant's bite area, grown by `extra` studs, holds another plant,
-- or a creature; for a melee power up if `isMelee`. The bots decide with these.
function Combat.areaHoldsPlant(
	attacker: Plant,
	victim: Plant,
	extra: number,
	isMelee: boolean?
): boolean
	return Aim.inArea(biteArea(attacker, extra, isMelee), plantTarget(victim))
end

-- Whether a plant's shots from the ground reach another plant.
function Combat.dropHoldsPlant(attacker: Plant, victim: Plant, extra: number): boolean
	return Aim.inDrop(shotDrop(attacker, extra), plantTarget(victim))
end

function Combat.areaHolds(
	attacker: Plant,
	position: Vector3,
	radius: number,
	extra: number
): boolean
	return Aim.inArea(biteArea(attacker, extra), ballAt(position, radius))
end

-- The place on a plant that a shot flies at: the middle of its body, or its main
-- head (the last of its balls) for the Strangle family's vines.
local function aimSpot(plant: Plant, id: string): Vector3
	local body = bodyOf(plant)
	local atHead = PowerUps.familyOf(PowerUpsConfig, id) == "Strangle"
	local ball = body[if atHead then #body else 1]
	return Vector3.new(ball.x, ball.y, ball.z)
end

-- Is there rock (or other solid map) between two points? Bites and shots
-- don't go through cliffs or cave walls.
-- Whether something blocks the way from `from` to `to`: rock and walls
-- for shots, and the shed's window openings as well for bites.
local function rockBetween(from: Vector3, to: Vector3, forShot: boolean?): boolean
	local direction = to - from
	if direction.Magnitude < 0.01 then
		return false
	end
	local params = if forShot then MapBuilder.shotParams() else MapBuilder.biteParams()
	return workspace:Raycast(from, direction, params) ~= nil
end

-- A creature or cow out of reach of a bite: outside the plant's bite area,
-- or with rock or a wall in the way.
local function outOfReach(attacker: Plant, position: Vector3, radius: number): boolean
	return not Combat.areaHolds(attacker, position, radius, PlantsConfig.hitTolerance)
		or rockBetween(attacker.root.Position, position)
end

local forestLayout = MapRules.forestLayout(Map)

-- A bat asleep in a forest tree is in reach from anywhere on the deck under it
-- (builds 38 and 49, Wylie: plants couldn't get them into their bite area).
local function atSleepingBat(attacker: Plant, creature: any): boolean
	local roost = creature.roost
	if roost == nil then
		return false
	end
	local at = attacker.root.Position
	local feet = at.Y - PlantsConfig.rootHeight * Plants.scale(attacker)
	return MapRules.batInReach(
		Map,
		forestLayout,
		roost.tree,
		roost.fromDeck,
		roost.y,
		at.X,
		feet,
		at.Z
	)
end

-- Whether an attack can't get to a plant: "far", or "blocked" by rock or a
-- wall; nil if it can. Bites reach the attacker's bite area, melee power ups
-- a bigger one, and shots its teardrop. A shot fired in flight goes `shotRange` studs
-- to any side, from any part of the attacker's body to any part of the
-- victim's (as Aim.reaches does on its screen).
local function plantOutOfReach(
	attacker: Plant,
	victim: Plant,
	way: ("bite" | "melee" | "shot")?,
	shotRange: number?
): string?
	local forShot = way == "shot"
	local middle = victim.root.Position
	local body = bodyOf(victim)
	local near
	if shotRange then
		near = gapTo(attacker, middle, Plants.radius(victim)) <= shotRange
			or Aim.bodyGap(bodyOf(attacker), body) <= shotRange
	elseif forShot then
		near = Combat.dropHoldsPlant(attacker, victim, PlantsConfig.hitTolerance)
	else
		near = Combat.areaHoldsPlant(attacker, victim, PlantsConfig.hitTolerance, way == "melee")
	end
	if not near then
		return "far"
	end
	local from = attacker.root.Position
	if not rockBetween(from, middle, forShot) then
		return nil
	end
	-- Its middle is behind something, but the nearest part of it may not be.
	local ball = Aim.nearestBall(body, { x = from.X, y = from.Y, z = from.Z })
	return if rockBetween(from, Vector3.new(ball.x, ball.y, ball.z), forShot)
		then "blocked"
		else nil
end

-- A sound of a bite. A Seedling's own player hears it at the click instead
-- (Controllers/Effects), so the sound says whose bite it is.
local function biteSound(name: string, attacker: Plant, position: Vector3)
	Effects.sendAll("sound", { name = name, position = position, biter = attacker.model })
end

local function canAct(plant: Plant, now: number): boolean
	return plant.alive
		and not plant.watchingTree
		and now >= plant.evolvingUntil
		and now - plant.spawnedAt >= PlantsConfig.spawnBiteDelay
end

-- Bites one plant by another. `multiplier` doubles damage for Slash.
-- Returns true if the bite landed.
-- A blowfish ball can't be hurt: an attack that hits it bounces it away
-- from the attacker instead. Returns true if `victim` is a ball.
local function ballBounce(victim: Plant, attacker: Plant, now: number): boolean
	if now >= victim.ballUntil then
		return false
	end
	if attacker.level > victim.level then
		Data.count(victim.player, "blowfishEscapes")
	end
	local offset = victim.root.Position - attacker.root.Position
	local away = Vector3.new(offset.X, 0, offset.Z)
	local direction = if away.Magnitude > 0.01 then away.Unit else -victim.root.CFrame.LookVector
	Plants.push(
		victim,
		direction * PlantsConfig.ballBounceSpeed + Vector3.new(0, PlantsConfig.ballBounceLift, 0)
	)
	Effects.notify(attacker.player, `{victim.name} bounced it off!`, "info")
	return true
end

function Combat.bitePlant(
	attacker: Plant,
	victim: Plant,
	multiplier: number?,
	cause: string?,
	fixedDamage: number?
): boolean
	local now = Plants.now()
	if victim == attacker or not victim.alive then
		return false
	end
	if ballBounce(victim, attacker, now) or Plants.isProtected(victim, now) then
		return false
	end
	local victimLevel = victim.level
	victim.fightStartLevels[attacker.id] = victim.fightStartLevels[attacker.id] or victimLevel
	local floor = Growth.dropFloor(Levels.list, victimLevel)
	local result =
		Bite.resolve(CombatConfig, attacker.level, victim.rings, floor, multiplier, fixedDamage)
	if result.taken <= 0 then
		return false
	end
	local victimPosition = victim.root.Position
	local popped = Plants.setRings(victim, result.victimRings, cause or "bite")
	Plants.addRings(attacker, result.toBiter, "bitePlant")
	Pickups.dropNuts(victimPosition, result.toNuts)
	if cause == "bite" then
		biteSound("munch", attacker, victimPosition)
	else
		Effects.sound("chomp", victimPosition)
	end

	-- Big against small: chew and toss. Levels 4 to 6 lift the victim into
	-- their mouth first and toss it the way they face.
	if not result.eaten and Bite.isChewAndToss(attacker.level, victimLevel) then
		local function toss(direction: Vector3)
			local flat = Vector3.new(direction.X, 0, direction.Z)
			flat = if flat.Magnitude > 0.01 then flat.Unit else Vector3.xAxis
			Plants.leftGround(victim, "TossedAt")
			Plants.push(
				victim,
				flat * PlantsConfig.tossSpeed + Vector3.new(0, PlantsConfig.tossUpSpeed, 0)
			)
		end
		if Bite.lifts(CombatConfig, attacker.level, victimLevel) and victim.heldToken == nil then
			Plants.hold(
				victim,
				attacker,
				CombatConfig.liftSeconds,
				CombatConfig.liftHeight,
				function()
					toss(attacker.root.CFrame.LookVector)
				end
			)
		else
			toss(victimPosition - attacker.root.Position)
		end
	end

	-- Big plants stagger: a short pause and a step back from the biter.
	if not result.eaten and Bite.staggers(CombatConfig, attacker.level, victimLevel) then
		victim.holdUntil = math.max(victim.holdUntil, now + CombatConfig.staggerSeconds)
		local away = victimPosition - attacker.root.Position
		local flat = Vector3.new(away.X, 0, away.Z)
		flat = if flat.Magnitude > 0.01 then flat.Unit else -victim.root.CFrame.LookVector
		Plants.nudge(victim, flat * CombatConfig.staggerStepSpeed)
	end

	if result.droppedLevel and not result.eaten then
		victim.protectedUntil = Bite.escapeUntil(CombatConfig, now)
		if #popped > 0 and attacker.level < victimLevel then
			Data.count(attacker.player, "biggerPlantPops")
		end
	end

	if result.eaten then
		local startLevel = victim.fightStartLevels[attacker.id] or victimLevel
		Plants.addRings(attacker, Bite.eatBonus(CombatConfig, startLevel), "eatPlant")
		Effects.notify(attacker.player, `You ate {victim.name}!`, "good")
		Effects.sound("burp", attacker.root.Position)
		if startLevel >= attacker.level + AwardsConfig.giantLevelGap then
			Data.count(attacker.player, "giantsEaten")
		end
		Effects.notify(victim.player, `{attacker.name} ate you. Back to the conservatory!`, "bad")
		Log.event(victim.player, "Eaten", startLevel, `by {attacker.name}`)
		Plants.respawn(victim, "eaten")
	end
	return true
end

local function eatCreature(plant: Plant, creature: Creatures.Creature)
	Creatures.eat(creature)
	local player = plant.player
	biteSound("munch", plant, plant.root.Position)
	if creature.id == "fly" then
		local rings = Growth.flyRings(Rings, plant.rings)
		if rings == 0 then
			Effects.notify(player, "Flies are too small to fill you up now. Go hunting!", "info")
		end
		Plants.addRings(plant, rings, "fly")
		return
	end
	local info = PowerUpsConfig.creatures[creature.id]
	local rings = Growth.creatureRings(Rings, info.size, plant.fertilised, Util.roll)
	if plant.fertilised then
		plant.fertilised = false
		Effects.notify(player, `Fertilised {info.name}: +{rings} rings!`, "good")
	end
	Plants.givePowerUp(plant, creature.id)
	Plants.addRings(plant, rings, "creature")
	Data.record(player, function(progress)
		AwardRules.recordEaten(progress, creature.id)
	end)
end

-- A snap at the air: the usual wait before the next bite, and a miss effect
-- in front of the plant, toward where the player clicked.
local function miss(attacker: Plant, point: Vector3?, now: number)
	attacker.lastBiteAt = now
	local from = attacker.root.Position
	local towards = point or (from + facing(attacker) * MISS_AHEAD)
	local spot = Aim.missPoint(
		biteArea(attacker, 0),
		{ x = towards.X, y = from.Y + Plants.scale(attacker), z = towards.Z }
	)
	local position = Vector3.new(spot.x, spot.y, spot.z)
	Effects.sendAll("miss", { position = position, scale = Plants.scale(attacker) })
	biteSound("miss", attacker, position)
end

-- Big plants roar first: everyone sees the head flash and hears it, then
-- after `roarSeconds` the hit lands if the victim is still in reach and not
-- protected; otherwise it is a miss.
local function afterRoar(attacker: Plant, victim: Plant, way: "bite" | "melee", land: () -> ())
	Effects.sendAll("roar", { model = attacker.model, seconds = CombatConfig.roarSeconds })
	Effects.sound("roar", attacker.root.Position)
	task.delay(CombatConfig.roarSeconds, function()
		if not attacker.alive then
			return
		end
		local inReach = victim.alive
			and victim.root.Parent ~= nil
			and not isUnseen(victim)
			and plantOutOfReach(attacker, victim, way) == nil
		if inReach and not Plants.isProtected(victim) then
			land()
		else
			miss(attacker, victim.root.Position, Plants.now())
		end
	end)
end

-- Other players see the bite (Controllers/Seedlings): the neck shoots out to
-- `target`, or to the spot a snap at the air reaches. The biter's own game
-- shows it at the click.
local function showBite(attacker: Plant, target: Instance?, point: Vector3?)
	if PlantModel.isRigged(attacker.model) then
		Effects.sendOthers(
			attacker.player,
			"bite",
			{ model = attacker.model, target = target, point = point }
		)
	end
end

local function canBiteNow(attacker: Plant, now: number): boolean
	return canAct(attacker, now) and Bite.canBite(CombatConfig, now, attacker.lastBiteAt, nil)
end

-- Bites a target, or snaps at the air; see Combat.bite.
local function strike(attacker: Plant, target: Instance?, point: Vector3?, now: number): boolean
	-- Attacking from hiding grass gives the plant away.
	attacker.grassRevealUntil = now + Map.HidingGrass.revealSeconds

	if target == nil then
		reveal(attacker, now)
		showBite(attacker, nil, point)
		miss(attacker, point, now)
		return false
	end

	if Creatures.isCow(target) then
		local part = target :: BasePart
		local size = math.max(part.Size.X, part.Size.Z) / 2
		if outOfReach(attacker, part.Position, size) then
			return false
		end
		attacker.lastBiteAt = now
		reveal(attacker, now)
		showBite(attacker, part, part.Position)
		if attacker.level < CreaturesConfig.cows.pickUpLevel then
			Effects.notify(
				attacker.player,
				`Cows are too big to pick up until level {CreaturesConfig.cows.pickUpLevel}.`,
				"info"
			)
			miss(attacker, part.Position, now)
			return false
		end
		if Creatures.pickUpCow(part, attacker.root, Plants.scale(attacker)) then
			biteSound("munch", attacker, part.Position)
			return true
		end
		return false
	end

	local creature = Creatures.fromInstance(target)
	if creature then
		if
			not atSleepingBat(attacker, creature)
			and outOfReach(attacker, creature.part.Position, creature.radius)
		then
			return false
		end
		attacker.lastBiteAt = now
		reveal(attacker, now)
		showBite(attacker, creature.part, creature.part.Position)
		eatCreature(attacker, creature)
		return true
	end

	local victim = Plants.fromModel(target)
	if victim and victim ~= attacker then
		if victim.model:GetAttribute("Invisible") == true then
			return false
		end
		local stopped = plantOutOfReach(attacker, victim)
		if stopped then
			Effects.notify(
				attacker.player,
				if stopped == "far"
					then "Turn to it or get closer to bite that plant."
					else "Something is in the way.",
				"info"
			)
			return false
		end
		attacker.lastBiteAt = now
		reveal(attacker, now)
		showBite(attacker, victim.model, victim.root.Position)
		if ballBounce(victim, attacker, now) then
			return false
		end
		if Plants.isProtected(victim, now) then
			Effects.notify(attacker.player, `{victim.name} is safe right now.`, "info")
			return false
		end
		if Bite.roars(CombatConfig, attacker.level) then
			afterRoar(attacker, victim, "bite", function()
				Combat.bitePlant(attacker, victim, 1, "bite")
			end)
			return true
		end
		return Combat.bitePlant(attacker, victim, 1, "bite")
	end
	return false
end

-- Whether a bite (or a melee power up) at `target` would reach it from where
-- the plant is now.
local function reachesNow(attacker: Plant, target: Instance, way: "bite" | "melee"): boolean
	local victim = Plants.fromModel(target)
	if victim then
		return plantOutOfReach(attacker, victim, way) == nil
	end
	local creature = Creatures.fromInstance(target)
	if creature then
		return not outOfReach(attacker, creature.part.Position, creature.radius)
	elseif Creatures.isCow(target) then
		local part = target :: BasePart
		return not outOfReach(attacker, part.Position, math.max(part.Size.X, part.Size.Z) / 2)
	end
	return true
end

-- A player's bite or melee power up in flight comes at the end of their swoop
-- (client Effects.swoop) and ends the flight; the plant may take a moment longer
-- to show up there on the server, so `act` waits for it. Returns false if the
-- plant isn't flying.
local function afterSwoop(
	attacker: Plant,
	target: Instance?,
	way: "bite" | "melee",
	now: number,
	act: () -> ()
): boolean
	if attacker.player == nil or now >= attacker.flyUntil then
		return false
	end
	attacker.flyUntil = 0
	task.spawn(function()
		local late = now + PlantsConfig.swoopGraceSeconds
		while
			target
			and target.Parent ~= nil
			and attacker.root.Parent ~= nil
			and Plants.now() < late
			and not reachesNow(attacker, target, way)
		do
			RunService.Heartbeat:Wait()
		end
		if attacker.root.Parent ~= nil then
			act()
		end
	end)
	return true
end

-- A bite at a target (a creature part, a cow or a plant model). With no
-- target it is a miss at `point`.
function Combat.bite(attacker: Plant, target: Instance?, point: Vector3?): boolean
	local now = Plants.now()
	if not canBiteNow(attacker, now) then
		return false
	end
	local swooped = afterSwoop(attacker, target, "bite", now, function()
		local at = Plants.now()
		if canBiteNow(attacker, at) then
			strike(attacker, target, point, at)
		end
	end)
	return swooped or strike(attacker, target, point, now)
end

-- A part only for looks: no collisions, clicks or touches.
local function lookPart(props: { [string]: any }): Part
	props.CanCollide = false
	props.CanQuery = false
	props.CanTouch = false
	props.CastShadow = false
	return Util.part(props)
end

-- What a venom attack leaves on its victim (client AttackLooks): the sting of a
-- boost, the splash of a shot where it hit, or else a cloud.
local function showVenom(victim: Plant, effect: any, now: number, hitAt: Vector3?)
	local model = victim.model
	local start = if hitAt then now else now + PowerUpLooks.venom.landSeconds
	if effect.sticky then
		PlantModel.startLook(model, "Sting", start, effect.stingSeconds)
	end
	if hitAt then
		local place = victim.root.CFrame:PointToObjectSpace(hitAt)
		PlantModel.startLook(model, "Splash", start, effect.lockoutSeconds, place)
	elseif not effect.sticky then
		PlantModel.startLook(model, "Cloud", start, effect.lockoutSeconds)
	end
end

-- A power up attack lands on a victim. Defences and the Blowfish ball can
-- stop it. Returns true if it hit at all.
-- `hitAt` is where a shot hit it.
function Combat.powerUpHit(
	attacker: Plant,
	victim: Plant,
	id: string,
	boost: string?,
	hitAt: Vector3?
): boolean
	local now = Plants.now()
	if not victim.alive or victim == attacker or isUnseen(victim) then
		return false
	end
	if ballBounce(victim, attacker, now) then
		return false
	end
	if Plants.isProtected(victim, now) then
		return false
	end
	local effect = PowerUps.attackEffect(PowerUpsConfig, id, attacker.level, boost)
	local name = PowerUpsConfig.creatures[id].name
	local family = PowerUps.familyOf(PowerUpsConfig, id)
	local shielded = now < victim.shieldUntil and victim.shieldFamily == family
	if not shielded then
		local index = Slots.findDefence(victim.slots, function(defenceId)
			return PowerUps.defenceBlocks(PowerUpsConfig, defenceId, id)
		end)
		local defenceId = if index then Slots.take(victim.slots, "defence", index) else nil
		if defenceId then
			shielded = true
			victim.shieldFamily = family
			victim.shieldUntil = now + PowerUpsConfig.shieldSeconds
			PlantModel.startLook(victim.model, "Shield", now, PowerUpsConfig.shieldSeconds, family)
			local defenceName = PowerUpsConfig.creatures[defenceId].name
			Effects.notify(victim.player, `Your {defenceName} blocked a {name}!`, "good")
			Plants.sync(victim)
		end
	end
	if shielded then
		Effects.notify(attacker.player, `{victim.name}'s shield blocked your {name}.`, "info")
		return true
	end
	if effect.lockoutSeconds > 0 then
		victim.lockoutUntil = math.max(victim.lockoutUntil, now + effect.lockoutSeconds)
		Effects.notify(victim.player, `Venom! No power ups for {effect.lockoutSeconds} s.`, "bad")
		if effect.sticky then
			victim.stickyUntil = now + effect.stingSeconds
		end
		showVenom(victim, effect, now, hitAt)
	end
	if family == "BiteAndSlash" and hitAt == nil then
		local start = now + PowerUpLooks.venom.landSeconds
		PlantModel.startLook(victim.model, "RedCloud", start, PowerUpLooks.slash.cloudSeconds)
	end
	if effect.holdSeconds > 0 then
		-- The vines round its head (client AttackLooks).
		local start = if hitAt then now else now + PowerUpLooks.venom.landSeconds
		local boosted = effect.keepOnlyNewestPowerUp == true
		PlantModel.startLook(victim.model, "Vines", start, effect.holdSeconds, boosted)
		victim.holdUntil = math.max(victim.holdUntil, now + effect.holdSeconds)
		Effects.notify(
			victim.player,
			`Strangled! You can't move for {effect.holdSeconds} s.`,
			"bad"
		)
	end
	if effect.keepOnlyNewestPowerUp then
		local removed = Slots.keepNewest(victim.slots)
		if #removed > 0 then
			Effects.sound("plantDrop", victim.root.Position)
			Effects.notify(victim.player, "You dropped all but your newest power up!", "bad")
		end
		for _, lost in removed do
			Pickups.dropFruit(victim.root.Position, lost)
		end
	end
	Combat.bitePlant(attacker, victim, effect.damageMultiplier, id, effect.damage)
	Plants.sync(victim)
	return true
end

-- Ranged power ups fly at the projectile speed and can be dodged. The shot is
-- unseen: each player's screen draws the Wasp's venom, the Snake's blades or
-- the Chameleon's vines to it.
type Shot = {
	part: BasePart,
	owner: Plant,
	id: string,
	boost: string?,
	velocity: Vector3,
	travelled: number,
	range: number,
	-- Shots fired while flying home in on this plant.
	homing: Plant?,
}
local projectiles: { Shot } = {}
local projectileFolder: Folder

-- Fires at `target`, or flat toward `point` (where the player clicked) as far
-- as the teardrop goes that way, or straight ahead.
local function fireProjectile(
	attacker: Plant,
	id: string,
	target: Plant?,
	boost: string?,
	point: Vector3?
)
	local start = attacker.root.Position + Vector3.new(0, 2 * Plants.scale(attacker), 0)
	local now = Plants.now()
	local flying = now < attacker.flyUntil
	local homing: Plant? = nil
	if flying then
		homing = target
		if homing == nil and point then
			-- Guided: the plant nearest the click, if one is close to it.
			local best = PlantsConfig.guideRadius
			for _, other in Plants.all() do
				local distance = (other.root.Position - point).Magnitude - Plants.radius(other)
				local hidden = other.model:GetAttribute("Invisible") == true
					or other.model:GetAttribute("InGrass") == true
				if other ~= attacker and other.alive and not hidden and distance < best then
					homing, best = other, distance
				end
			end
		end
	end
	local towards = if target
		then aimSpot(target, id)
		else point or start + facing(attacker) * MISS_AHEAD
	local spot = Aim.dropEnd(shotDrop(attacker, 0), { x = towards.X, y = start.Y, z = towards.Z })
	local reachEnd = Vector3.new(spot.x, spot.y, spot.z)
	local aim = if target
		then aimSpot(target, id)
		elseif homing then aimSpot(homing, id)
		elseif point and flying then point
		else reachEnd
	local direction = aim - start
	-- From the ground it goes to the end of the teardrop, or to the middle of a
	-- long target that only just reaches in.
	local range = if flying
		then Bite.rangeStuds(CombatConfig, attacker.level) * PlantsConfig.guideRangeMultiplier
		else math.max((reachEnd - start).Magnitude, if target then direction.Magnitude else 0)
	direction = if direction.Magnitude > 0.01
		then direction.Unit
		else attacker.root.CFrame.LookVector
	local creature = PowerUpsConfig.creatures[id]
	local look = FAMILY_LOOKS[creature.family]
	local part = lookPart({
		Name = `Projectile_{id}`,
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 1.2,
		CFrame = CFrame.lookAt(start, start + direction),
		Color = Util.colour(PowerUpsConfig.families[creature.family].colour),
		Material = Enum.Material.Neon,
		-- Venom, blades or vines show instead of the ball.
		Transparency = if look then 1 else 0,
		Parent = projectileFolder,
	})
	if look then
		-- Each player's screen draws them from the plant to this part (client
		-- AttackLooks).
		local owner = Instance.new("ObjectValue")
		owner.Name = "Owner"
		owner.Value = attacker.model
		owner.Parent = part
		-- Boosted blades fly back to the plant.
		local usedUp = PowerUps.isUsedUp(PowerUpsConfig, id, boost)
		part:SetAttribute("Returns", not usedUp)
		-- Boosted vines are orange.
		local effect = PowerUps.attackEffect(PowerUpsConfig, id, attacker.level, boost)
		part:SetAttribute("Boosted", effect.keepOnlyNewestPowerUp == true)
		CollectionService:AddTag(part, look.tag)
	end
	table.insert(projectiles, {
		part = part,
		owner = attacker,
		boost = boost,
		id = id,
		velocity = direction * CombatConfig.projectileStudsPerSecond * (if homing
			then PlantsConfig.guideSpeedMultiplier
			else 1),
		travelled = 0,
		range = range,
		homing = homing,
	})
end

local function stepProjectiles(dt: number)
	local plants = Plants.all()
	for index = #projectiles, 1, -1 do
		local shot = projectiles[index]
		local homing = shot.homing
		if homing and homing.alive and homing.root.Parent and not isUnseen(homing) then
			local towards = aimSpot(homing, shot.id) - shot.part.Position
			if towards.Magnitude > 0.01 then
				shot.velocity = towards.Unit * shot.velocity.Magnitude
			end
		end
		local step = shot.velocity * dt
		local position = shot.part.Position + step
		local rock = if step.Magnitude > 0.01
			then workspace:Raycast(shot.part.Position, step, MapBuilder.shotParams())
			else nil
		local intoRock = rock ~= nil
		shot.travelled += step.Magnitude
		shot.part.CFrame = CFrame.lookAt(position, position + step)
		local hit: Plant? = nil
		for _, plant in plants do
			if plant == shot.owner or isUnseen(plant) then
				continue
			end
			-- Round its middle, or anywhere on its body.
			local gap = (plant.root.Position - position).Magnitude - Plants.radius(plant)
			if gap > PlantsConfig.shotSlack then
				local _, bodyGap = Aim.nearestBall(
					bodyOf(plant),
					{ x = position.X, y = position.Y, z = position.Z }
				)
				gap = bodyGap
			end
			if gap <= PlantsConfig.shotSlack then
				hit = plant
				break
			end
		end
		if intoRock then
			hit = nil
		end
		if intoRock or hit or shot.travelled >= shot.range or not shot.owner.alive then
			if hit and shot.owner.alive then
				Combat.powerUpHit(shot.owner, hit, shot.id, shot.boost, position)
			end
			shot.part:Destroy()
			table.remove(projectiles, index)
		end
	end
end

local function useSpecial(plant: Plant, id: string, now: number)
	local effect = PowerUps.selfEffect(PowerUpsConfig, id, plant.level)
	local name = PowerUpsConfig.creatures[id].name
	if effect.flySeconds > 0 then
		-- Shots stay guided while gliding down too.
		plant.flyUntil = now + effect.flySeconds + PlantsConfig.flyGlideMaxSeconds
		Plants.leftGround(plant, "FlewAt")
		if plant.player then
			Effects.send(plant.player, "fly", { seconds = effect.flySeconds })
		else
			Plants.push(plant, Vector3.new(0, PlantsConfig.flyLiftSpeed * 2, 0))
		end
	end
	if effect.ballSeconds > 0 then
		plant.ballUntil = now + effect.ballSeconds
		-- It bounces only when something hits it (ballBounce).
		PlantModel.startLook(plant.model, "Ball", now, effect.ballSeconds)
	end
	if effect.speedBurstSeconds > 0 then
		plant.burstUntil = now + effect.speedBurstSeconds
		PlantModel.startLook(plant.model, "Dash", now, effect.speedBurstSeconds)
	end
	if effect.invisibleSeconds > 0 then
		plant.invisibleUntil = now + effect.invisibleSeconds
		PlantModel.setInvisible(plant.model, true)
	end
	Effects.notify(plant.player, `{name}!`, "good")
	Data.record(plant.player, function(progress)
		AwardRules.recordUsed(progress, id)
	end)
end

-- Uses the power up in attack slot `index`. `target` is the clicked plant
-- (needed for melee, optional for ranged); `point` is where the player
-- clicked, which a ranged attack fires toward when there is no target.
function Combat.useSlot(plant: Plant, index: number, target: Instance?, point: Vector3?): boolean
	local now = Plants.now()
	if not canAct(plant, now) or type(index) ~= "number" then
		return false
	end
	local slot = plant.slots.attack[index]
	if slot == nil or slot.id == nil then
		return false
	end
	if now < plant.lockoutUntil then
		Effects.notify(plant.player, "Venom! You can't use power ups yet.", "bad")
		return false
	end
	if now < (plant.slotReadyAt[index] or 0) then
		return false
	end
	local id = slot.id
	local boost = slot.boost
	plant.grassRevealUntil = now + Map.HidingGrass.revealSeconds
	local kind = PowerUps.kindOf(PowerUpsConfig, id)
	local victim = Plants.fromModel(target)
	if victim == plant or (victim and victim.model:GetAttribute("Invisible") == true) then
		victim = nil
	end

	if kind == "melee" then
		local swooped = victim
			and afterSwoop(plant, target, "melee", now, function()
				-- Unless something took it on the way down.
				if plant.slots.attack[index] and plant.slots.attack[index].id == id then
					Combat.useSlot(plant, index, target, point)
				end
			end)
		if swooped then
			return true
		end
		if victim == nil or plantOutOfReach(plant, victim, "melee") ~= nil then
			Effects.notify(plant.player, "Get closer to a plant to use that.", "info")
			return false
		end
		reveal(plant, now)
		if ballBounce(victim :: Plant, plant, now) then
			return false
		end
		if Plants.isProtected(victim, now) then
			Effects.notify(plant.player, `{victim.name} is safe right now.`, "info")
			return false
		end
		local struck = victim :: Plant
		Effects.sendAll(
			"bite",
			{ model = plant.model, target = struck.model, point = struck.root.Position }
		)
		if Bite.roars(CombatConfig, plant.level) then
			-- Like a ranged shot, a melee hit dodged during the roar is spent.
			afterRoar(plant, struck, "melee", function()
				Combat.powerUpHit(plant, struck, id, boost)
			end)
		else
			Combat.powerUpHit(plant, struck, id, boost)
		end
	elseif kind == "range" then
		reveal(plant, now)
		local range = if now < plant.flyUntil
			then Bite.rangeStuds(CombatConfig, plant.level) * PlantsConfig.guideRangeMultiplier
				+ PlantsConfig.hitTolerance
			else nil
		if victim and plantOutOfReach(plant, victim, "shot", range) ~= nil then
			victim = nil
		end
		local family = PowerUps.familyOf(PowerUpsConfig, id)
		if family == "Venom" then
			Effects.sendAll("spit", { model = plant.model })
			fireProjectile(plant, id, victim, boost, point)
		else
			-- Blades leave the right arm, and vines the left, as it comes forward.
			local side = if family == "Strangle" then "L" else "R"
			Effects.sendAll("throw", { model = plant.model, side = side })
			task.delay(FAMILY_LOOKS[family].throw.release, function()
				if not plant.alive or plant.root.Parent == nil then
					return
				end
				local there = victim
					and victim.alive
					and victim.root.Parent ~= nil
					and not isUnseen(victim)
				fireProjectile(plant, id, if there then victim else nil, boost, point)
			end)
		end
	elseif kind == "special" then
		useSpecial(plant, id, now)
	else
		return false
	end

	-- The boost is spent with this use; a mantis keeps the power up.
	Slots.takeBoost(plant.slots, index)
	local usedUp, reuse = PowerUps.isUsedUp(PowerUpsConfig, id, boost)
	if not usedUp then
		plant.slotReadyAt[index] = now + reuse
		Effects.notify(plant.player, "Mantis kept it! Ready again in a moment.", "good")
	end
	if usedUp then
		Slots.take(plant.slots, "attack", index)
	end
	if kind ~= "special" then
		Data.record(plant.player, function(progress)
			AwardRules.recordUsed(progress, id)
		end)
	end
	Plants.sync(plant)
	return true
end

function Combat.start()
	projectileFolder = Util.folder("Projectiles")
	local function asPoint(value: any): Vector3?
		return if typeof(value) == "Vector3" then value else nil
	end
	Remotes.event("Bite").OnServerEvent:Connect(function(player, target, point)
		local plant = Plants.forPlayer(player)
		if plant and (target == nil or typeof(target) == "Instance") then
			Combat.bite(plant, target, asPoint(point))
		end
	end)
	Remotes.event("UseSlot").OnServerEvent:Connect(function(player, index, target, point)
		local plant = Plants.forPlayer(player)
		if
			plant
			and type(index) == "number"
			and (target == nil or typeof(target) == "Instance")
		then
			Combat.useSlot(plant, math.floor(index), target, asPoint(point))
		end
	end)
	RunService.Heartbeat:Connect(stepProjectiles)
end

return Combat
