--[[
	Runs a few times a second for every plant: keeps big plants out of the
	safe field, gives spawn protection on leaving it, sets walking speed
	(level, marsh, river, strangle, speed burst), hides small plants in
	hiding grass and ends timed effects.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Shared.Config.Combat)
local Levels = require(ReplicatedStorage.Shared.Config.Levels)
local Map = require(ReplicatedStorage.Shared.Config.Map)
local PlantsConfig = require(ReplicatedStorage.Shared.Config.Plants)
local PowerUpsConfig = require(ReplicatedStorage.Shared.Config.PowerUps)
local Growth = require(ReplicatedStorage.Shared.Rules.Growth)
local MapRules = require(ReplicatedStorage.Shared.Rules.Map)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local Effects = require(script.Parent.Effects)
local MapBuilder = require(script.Parent.MapBuilder)
local PlantModel = require(script.Parent.PlantModel)
local Plants = require(script.Parent.Plants)

local Zones = {}

local TICK = 0.1

local function isRaised(plant: Plants.Plant): boolean
	local origin = plant.root.Position
	local result = workspace:Raycast(
		origin,
		Vector3.new(0, -PlantsConfig.floorCheckDepth * Plants.scale(plant), 0),
		MapBuilder.raycastParams()
	)
	if result == nil then
		return false
	end
	local maxLevel = result.Instance:GetAttribute("RaisedMaxLevel")
	return type(maxLevel) == "number" and plant.level <= maxLevel
end

local function walkSpeed(plant: Plants.Plant, now: number): number
	if now < plant.holdUntil then
		return 0
	end
	if now < plant.burstUntil then
		local burst = PowerUpsConfig.creatures.centipede.effect.speedBurst
		return burst * Levels.studsPerSpeedUnit
	end
	local base = Growth.studsPerSecond(Levels.list, Levels.studsPerSpeedUnit, plant.level)
	local position = plant.root.Position
	return base * MapRules.speedFactor(Map, plant.level, position.X, position.Z, isRaised(plant))
end

local function step()
	local now = Plants.now()
	for _, plant in Plants.all() do
		local position = plant.root.Position
		local inField = MapRules.inField(Map, position.X, position.Z)
		if inField and not MapRules.canBeInField(Map, plant.level) then
			local x, z = MapRules.pushOut(Map, position.X, position.Z)
			Plants.teleport(
				plant,
				Vector3.new(x, MapBuilder.groundY(x, z) + 3 * Plants.scale(plant), z)
			)
			Effects.notify(plant.player, "You're too big for the safe field now.", "info")
			inField = false
		end
		if plant.inField and not inField then
			plant.protectedUntil =
				math.max(plant.protectedUntil, now + CombatConfig.spawnProtectionSeconds)
		end
		plant.inField = inField

		-- A jump is a burst of speed; after landing there is a short wait
		-- before the next jump.
		local inAir = plant.humanoid.FloorMaterial == Enum.Material.Air
		if plant.wasInAir and not inAir then
			plant.jumpReadyAt = now + PlantsConfig.jumpRefreshSeconds
		end
		-- No wait on the forest climbing rocks, so plants hop straight up.
		if
			not inAir
			and now < plant.jumpReadyAt
			and MapBuilder.onClimbRock(position, PlantsConfig.floorCheckDepth * Plants.scale(plant))
		then
			plant.jumpReadyAt = now
		end
		plant.wasInAir = inAir
		local speed = walkSpeed(plant, now) * (if inAir then PlantsConfig.airSpeedMultiplier else 1)
		if math.abs(plant.humanoid.WalkSpeed - speed) > 0.05 then
			plant.humanoid.WalkSpeed = speed
		end
		local canJump = now >= plant.holdUntil and now >= plant.jumpReadyAt
		local jump = if canJump then PlantsConfig.jumpHeight else 0
		if plant.humanoid.JumpHeight ~= jump then
			plant.humanoid.JumpHeight = jump
		end

		local model = plant.model
		-- A player who has become a tree stays hidden until they respawn.
		if
			model:GetAttribute("Invisible") == true
			and now >= plant.invisibleUntil
			and not plant.watchingTree
		then
			PlantModel.setInvisible(model, false)
		end
		if plant.ballUntil > 0 and now >= plant.ballUntil then
			plant.ballUntil = 0
			PlantModel.setBall(model, false)
		end
		if plant.shieldUntil > 0 and now >= plant.shieldUntil then
			plant.shieldUntil = 0
			plant.shieldFamily = nil
			PlantModel.setShield(model, nil)
		end
		if plant.stickyUntil > 0 and now >= plant.stickyUntil then
			plant.stickyUntil = 0
			PlantModel.setSting(model, false)
		end
		-- Small plants in hiding grass vanish for other players (clients
		-- hide models with this attribute; the name tag stays).
		local inGrass = MapRules.hiddenInGrass(
			Map,
			plant.level,
			position.X,
			position.Z,
			now,
			plant.grassRevealUntil
		)
		if (model:GetAttribute("InGrass") == true) ~= inGrass then
			model:SetAttribute("InGrass", inGrass)
		end
		local protected = Plants.isUntouchable(plant, now)
		if model:GetAttribute("Protected") ~= protected then
			model:SetAttribute("Protected", protected)
		end
	end
end

-- The tall tree's vine pull (build 26Y): a player's own client moves the
-- plant up; the server checks it stood on the fourth deck and tells the
-- other players, so they see the vine too.
local function listenForVinePulls()
	local info = Map.Forest.tallTree
	local layout = MapRules.forestLayout(Map)
	local tree = layout.trees[info.tree]
	if tree == nil or tree.tall == nil then
		return
	end
	local tall = tree.tall
	local lastPull: { [Player]: number } = {}
	Remotes.event("VinePull").OnServerEvent:Connect(function(player)
		local plant = Plants.forPlayer(player)
		if plant == nil then
			return
		end
		local now = os.clock()
		if now - (lastPull[player] or -math.huge) < info.pullCooldown then
			return
		end
		local position = plant.root.Position
		local above = position.Y - tall.deck.top
		if
			not MapRules.onTallDeck(Map, tall, position.X, position.Z, -info.checkMargin)
			or above < -info.checkMargin
			or above > info.checkMargin + plant.model:GetExtentsSize().Y
		then
			return
		end
		lastPull[player] = now
		Effects.sendOthers(player, "vinePull", { model = plant.model, start = position })
	end)
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		lastPull[player] = nil
	end)
end

function Zones.start()
	listenForVinePulls()
	task.spawn(function()
		while true do
			task.wait(TICK)
			step()
		end
	end)
end

return Zones
