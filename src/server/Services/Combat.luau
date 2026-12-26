--[[
	Bites and power ups. Clients ask through the Bite and UseSlot remotes;
	NPCs call `Combat.bite` and `Combat.useSlot` directly. The server checks
	every request (cooldown, reach, protection) before anything happens.
]]

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")

local CombatConfig = require(ReplicatedStorage.Shared.Config.Combat)
local CreaturesConfig = require(ReplicatedStorage.Shared.Config.Creatures)
local Levels = require(ReplicatedStorage.Shared.Config.Levels)
local Map = require(ReplicatedStorage.Shared.Config.Map)
local PlantsConfig = require(ReplicatedStorage.Shared.Config.Plants)
local PowerUpLooks = require(ReplicatedStorage.Shared.Config.PowerUpLooks)
local PowerUpsConfig = require(ReplicatedStorage.Shared.Config.PowerUps)
local RainCloudModel = require(ReplicatedStorage.Shared.Config.RainCloudModel)
local Rings = require(ReplicatedStorage.Shared.Config.Rings)
local AwardsConfig = require(ReplicatedStorage.Shared.Config.Awards)
local AwardRules = require(ReplicatedStorage.Shared.Rules.Awards)
local Aim = require(ReplicatedStorage.Shared.Rules.Aim)
local Bite = require(ReplicatedStorage.Shared.Rules.Bite)
local Growth = require(ReplicatedStorage.Shared.Rules.Growth)
local MapRules = require(ReplicatedStorage.Shared.Rules.Map)
local HitCheck = require(ReplicatedStorage.Shared.Rules.HitCheck)
local Motion = require(ReplicatedStorage.Shared.Rules.Motion)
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
local function biteArea(plant: Plant, extra: number): Aim.Area
	local at, look = plant.root.Position, facing(plant)
	return Aim.areaAt(
		CombatConfig.biteAreas[plant.level],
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
-- or a creature. The bots decide with these.
function Combat.areaHoldsPlant(attacker: Plant, victim: Plant, extra: number): boolean
	return Aim.inArea(biteArea(attacker, extra), plantTarget(victim))
end

function Combat.areaHolds(
	attacker: Plant,
	position: Vector3,
	radius: number,
	extra: number
): boolean
	return Aim.inArea(biteArea(attacker, extra), ballAt(position, radius))
end

-- The middle of its body, which shots fly at.
local function bodyCentre(plant: Plant): Vector3
	local ball = bodyOf(plant)[1]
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

-- The bat asleep over the forest's top platform is in reach from anywhere on it
-- (build 38, Wylie: big plants couldn't get it into their bite area).
local function atTopBat(attacker: Plant, creature: any): boolean
	if creature.roost == nil or not creature.roost.top then
		return false
	end
	local at = attacker.root.Position
	return MapRules.onTop(Map, forestLayout, at.X, at.Y, at.Z)
end

-- Whether an attack can't get to a plant: "far", or "blocked" by rock or a
-- wall; nil if it can. Bites and melee power ups reach the attacker's bite
-- area. A shot goes `shotRange` studs, from any part of the attacker's body
-- to any part of the victim's (as Aim.reaches does on its screen).
local function plantOutOfReach(attacker: Plant, victim: Plant, shotRange: number?): string?
	local middle = victim.root.Position
	local body = bodyOf(victim)
	local near
	if shotRange then
		near = gapTo(attacker, middle, Plants.radius(victim)) <= shotRange
			or Aim.bodyGap(bodyOf(attacker), body) <= shotRange
	else
		near = Combat.areaHoldsPlant(attacker, victim, PlantsConfig.hitTolerance)
	end
	if not near then
		return "far"
	end
	local from = attacker.root.Position
	local forShot = shotRange ~= nil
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
local function afterRoar(attacker: Plant, victim: Plant, land: () -> ())
	Effects.sendAll("roar", { model = attacker.model, seconds = CombatConfig.roarSeconds })
	Effects.sound("roar", attacker.root.Position)
	task.delay(CombatConfig.roarSeconds, function()
		if not attacker.alive then
			return
		end
		local inReach = victim.alive
			and victim.root.Parent ~= nil
			and plantOutOfReach(attacker, victim) == nil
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

-- A bite at a target (a creature part, a cow or a plant model). With no
-- target it is a miss at `point`.
function Combat.bite(attacker: Plant, target: Instance?, point: Vector3?): boolean
	local now = Plants.now()
	if
		not canAct(attacker, now) or not Bite.canBite(CombatConfig, now, attacker.lastBiteAt, nil)
	then
		return false
	end
	-- Attacking from hiding grass gives the plant away.
	attacker.grassRevealUntil = now + Map.HidingGrass.revealSeconds

	if target == nil then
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
			not atTopBat(attacker, creature)
			and outOfReach(attacker, creature.part.Position, creature.radius)
		then
			return false
		end
		attacker.lastBiteAt = now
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
		showBite(attacker, victim.model, victim.root.Position)
		if ballBounce(victim, attacker, now) then
			return false
		end
		if Plants.isProtected(victim, now) then
			Effects.notify(attacker.player, `{victim.name} is safe right now.`, "info")
			return false
		end
		if Bite.roars(CombatConfig, attacker.level) then
			afterRoar(attacker, victim, function()
				Combat.bitePlant(attacker, victim, 1, "bite")
			end)
			return true
		end
		return Combat.bitePlant(attacker, victim, 1, "bite")
	end
	return false
end

-- A power up attack lands on a victim. Defences and the blowfish ball can
-- stop it. Returns true if it hit at all.
local effectsFolder: Folder

-- A part only for looks: no collisions, clicks or touches.
local function lookPart(props: { [string]: any }): Part
	props.CanCollide = false
	props.CanQuery = false
	props.CanTouch = false
	props.CastShadow = false
	props.Parent = props.Parent or effectsFolder
	return Util.part(props)
end

-- Skunk: a see-through orange cloud in the rain cloud's shape over the
-- plant (Config/PowerUpLooks.skunkCloud). It stays where it appeared and
-- fades away.
local function skunkCloud(victim: Plant)
	local look = PowerUpLooks.skunkCloud
	local colour = Util.colour(look.colour)
	local centre = victim.root.Position
	local width = Plants.radius(victim) * 2 * look.widthShare
	local cloud = Instance.new("Model")
	cloud.Name = "SkunkCloud"
	local source = ServerStorage:FindFirstChild(RainCloudModel.model, true)
	if source and source:IsA("Model") then
		local model = source:Clone()
		local points = {}
		for _, item in model:GetDescendants() do
			if
				item:IsA("LuaSourceContainer") or table.find(RainCloudModel.previewOnly, item.Name)
			then
				item:Destroy()
			elseif item:IsA("BasePart") then
				item.Anchored = true
				item.CanCollide = false
				item.CanQuery = false
				item.CanTouch = false
				item.CastShadow = false
				item.Color = colour
				item.Material = Enum.Material.SmoothPlastic
				item.Transparency = look.transparency
				table.insert(points, { item.Position.X, item.Position.Y, item.Position.Z })
			end
		end
		-- The model's ring of puffs is tipped: turn it flat.
		local up, middle = Motion.flatTilt(points)
		local axis = Vector3.new(up[1], up[2], up[3]):Cross(Vector3.yAxis)
		if axis.Magnitude > 1e-6 then
			local pivot = Vector3.new(middle[1], middle[2], middle[3])
			local turn = CFrame.new(pivot)
				* CFrame.fromAxisAngle(axis.Unit, math.acos(math.clamp(up[2], -1, 1)))
				* CFrame.new(-pivot)
			for _, part in model:GetDescendants() do
				if part:IsA("BasePart") then
					part.CFrame = turn * part.CFrame
				end
			end
		end
		local box, size = model:GetBoundingBox()
		model.WorldPivot = CFrame.new(box.Position)
		local across = math.max(size.X, size.Z)
		if across > 0 then
			model:ScaleTo(model:GetScale() * width / across)
		end
		model:PivotTo(CFrame.new(centre))
		model.Parent = cloud
	else
		for i = 1, look.plainPuffs do
			local angle = i / look.plainPuffs * math.pi * 2
			lookPart({
				Name = "SkunkPuff",
				Shape = Enum.PartType.Ball,
				Size = Vector3.one * width * 0.45,
				Position = centre + Vector3.new(math.cos(angle), 0, math.sin(angle)) * width * 0.25,
				Color = colour,
				Material = Enum.Material.SmoothPlastic,
				Transparency = look.transparency,
				Parent = cloud,
			})
		end
	end
	cloud.Parent = effectsFolder
	task.delay(look.showSeconds, function()
		for _, part in cloud:GetDescendants() do
			if part:IsA("BasePart") then
				TweenService:Create(part, TweenInfo.new(look.fadeSeconds), { Transparency = 1 })
					:Play()
			end
		end
	end)
	Debris:AddItem(cloud, look.showSeconds + look.fadeSeconds)
end

function Combat.powerUpHit(attacker: Plant, victim: Plant, id: string, boost: string?): boolean
	local now = Plants.now()
	if not victim.alive or victim == attacker then
		return false
	end
	if ballBounce(victim, attacker, now) then
		return false
	end
	if Plants.isProtected(victim, now) then
		return false
	end
	local effect = PowerUps.attackEffect(PowerUpsConfig, id, attacker.level, boost)
	local defenceIndex = Slots.findDefence(victim.slots, function(defenceId)
		return PowerUps.defenceBlocks(PowerUpsConfig, defenceId, id)
	end)
	local name = PowerUpsConfig.creatures[id].name
	if defenceIndex then
		local defenceId = Slots.take(victim.slots, "defence", defenceIndex)
		local defenceName = if defenceId
			then PowerUpsConfig.creatures[defenceId].name
			else "defence"
		Effects.notify(victim.player, `Your {defenceName} blocked a {name}!`, "good")
		if defenceId == "skunk" then
			skunkCloud(victim)
		end
		Effects.notify(
			attacker.player,
			`{victim.name}'s {defenceName} blocked your {name}.`,
			"info"
		)
		Plants.sync(victim)
		if not CombatConfig.defenceBlocksBiteDamage then
			Combat.bitePlant(attacker, victim, 1, `blocked_{id}`)
		end
		return true
	end
	if effect.lockoutSeconds > 0 then
		victim.lockoutUntil = math.max(victim.lockoutUntil, now + effect.lockoutSeconds)
		Effects.notify(victim.player, `Venom! No power ups for {effect.lockoutSeconds} s.`, "bad")
		if effect.sticky then
			victim.stickyUntil = now + effect.stingSeconds
			PlantModel.setSting(victim.model, true, attacker.root.Position)
		end
	end
	if effect.holdSeconds > 0 then
		victim.holdUntil = math.max(victim.holdUntil, now + effect.holdSeconds)
		Effects.notify(
			victim.player,
			`Strangled! You can't move for {effect.holdSeconds} s.`,
			"bad"
		)
	end
	if effect.removeOldestPowerUp then
		local slotType, index = Slots.oldest(victim.slots)
		if slotType and index then
			local removed = Slots.take(victim.slots, slotType, index)
			if removed then
				Effects.notify(
					victim.player,
					`Acid spray melted your {PowerUpsConfig.creatures[removed].name}!`,
					"bad"
				)
			end
		end
	end
	Combat.bitePlant(attacker, victim, effect.damageMultiplier, id, effect.damage)
	Plants.sync(victim)
	return true
end

-- Ranged power ups fly at the projectile speed and can be dodged: a ball,
-- the Wasp's purple squirt, or (Snake, Chameleon) an invisible tip that
-- tongues or tendrils stretch to from the plant's mouth.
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
local function isSquirt(id: string): boolean
	return table.find(PowerUpLooks.squirt.ids, id) ~= nil
end

-- The Wasp's squirt: a blob at the front and smaller drops behind, welded
-- to the blob (the part that moves), `length` long in all.
local function squirtPart(start: Vector3, direction: Vector3): BasePart
	local look = PowerUpLooks.squirt
	local colour = Util.colour(look.colour)
	local blob = lookPart({
		Name = "Projectile_squirt",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * look.blobSize,
		CFrame = CFrame.lookAt(start, start + direction),
		Color = colour,
		Material = Enum.Material.SmoothPlastic,
		Parent = projectileFolder,
	})
	local count = #look.tailSizes
	local last = look.tailSizes[count] or 0
	local reach = look.length - look.blobSize / 2 - last / 2
	for i, size in look.tailSizes do
		local drop = lookPart({
			Name = "SquirtDrop",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * size,
			CFrame = blob.CFrame * CFrame.new(0, 0, reach * i / count),
			Color = colour,
			Material = Enum.Material.SmoothPlastic,
			Anchored = false,
			Massless = true,
			Parent = blob,
		})
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = blob
		weld.Part1 = drop
		weld.Parent = drop
	end
	return blob
end

-- A missed squirt's purple splat, flat on the surface at `position` facing
-- `normal`, for a moment.
local function splat(position: Vector3, normal: Vector3)
	local look = PowerUpLooks.squirt
	local part = lookPart({
		Name = "Splat",
		Size = Vector3.new(0.1, look.splatSize, look.splatSize),
		CFrame = CFrame.lookAt(position + normal * 0.06, position + normal * 2)
			* CFrame.Angles(0, math.rad(90), 0),
		Color = Util.colour(look.colour),
		Material = Enum.Material.SmoothPlastic,
	})
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Cylinder
	mesh.Parent = part
	Debris:AddItem(part, look.splatSeconds)
end

-- Fires at `target`, or flat toward `point` (where the player clicked), or
-- straight ahead.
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
	local range = Bite.rangeStuds(CombatConfig, attacker.level)
	local homing: Plant? = nil
	if flying then
		range *= PlantsConfig.guideRangeMultiplier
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
	local aim = if target
		then bodyCentre(target)
		elseif homing then bodyCentre(homing)
		elseif point and flying then point
		elseif point then Vector3.new(point.X, start.Y, point.Z)
		else start + attacker.root.CFrame.LookVector * 10
	local direction = aim - start
	direction = if direction.Magnitude > 0.01
		then direction.Unit
		else attacker.root.CFrame.LookVector
	local creature = PowerUpsConfig.creatures[id]
	local strandLook = PowerUpLooks.strands[id]
	local part = if isSquirt(id)
		then squirtPart(start, direction)
		else lookPart({
			Name = `Projectile_{id}`,
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 1.2,
			Position = start,
			Color = Util.colour(PowerUpsConfig.families[creature.family].colour),
			Material = Enum.Material.Neon,
			-- Tongues and tendrils show instead of the ball.
			Transparency = if strandLook then 1 else 0,
			Parent = projectileFolder,
		})
	if strandLook then
		-- Each player's screen draws the tongue or tendrils from the
		-- plant's mouth to this part (client Strands controller).
		part:SetAttribute("StrandKind", id)
		local owner = Instance.new("ObjectValue")
		owner.Name = "Owner"
		owner.Value = attacker.model
		owner.Parent = part
		CollectionService:AddTag(part, PowerUpLooks.strandTag)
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
		if homing and homing.alive and homing.root.Parent then
			local towards = bodyCentre(homing) - shot.part.Position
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
			if plant == shot.owner then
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
				Combat.powerUpHit(shot.owner, hit, shot.id, shot.boost)
			elseif isSquirt(shot.id) then
				-- A miss: splat on the rock, or on the ground under it.
				if rock then
					splat(rock.Position, rock.Normal)
				else
					local ground = workspace:Raycast(
						position,
						Vector3.new(0, -100, 0),
						MapBuilder.raycastParams()
					)
					if ground then
						splat(ground.Position, ground.Normal)
					end
				end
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
		PlantModel.setBall(plant.model, true)
	end
	if effect.speedBurstSeconds > 0 then
		plant.burstUntil = now + effect.speedBurstSeconds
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
		if victim == nil or plantOutOfReach(plant, victim) ~= nil then
			Effects.notify(plant.player, "Get closer to a plant to use that.", "info")
			return false
		end
		if ballBounce(victim :: Plant, plant, now) then
			return false
		end
		if Plants.isProtected(victim, now) then
			Effects.notify(plant.player, `{victim.name} is safe right now.`, "info")
			return false
		end
		local struck = victim :: Plant
		if Bite.roars(CombatConfig, plant.level) then
			-- Like a ranged shot, a melee hit dodged during the roar is spent.
			afterRoar(plant, struck, function()
				Combat.powerUpHit(plant, struck, id, boost)
			end)
		else
			Combat.powerUpHit(plant, struck, id, boost)
		end
	elseif kind == "range" then
		local range = Bite.rangeStuds(CombatConfig, plant.level) + PlantsConfig.hitTolerance
		if victim and plantOutOfReach(plant, victim, range) ~= nil then
			victim = nil
		end
		fireProjectile(plant, id, victim, boost, point)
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
	effectsFolder = Util.folder("AttackLooks")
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
