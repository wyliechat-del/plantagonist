--[[
	Effects the server asks for: sounds, pushes (being tossed
	or bouncing as a blowfish), bat flight, the starting animation (or
	entry spin) and the miss puff. Pushes and flight run here
	because each player's own client moves their character.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local CombatConfig = require(ReplicatedStorage.Shared.Config.Combat)
local ControlsConfig = require(ReplicatedStorage.Shared.Config.Controls)
local Map = require(ReplicatedStorage.Shared.Config.Map)
local PlantsConfig = require(ReplicatedStorage.Shared.Config.Plants)
local Sounds = require(ReplicatedStorage.Shared.Config.Sounds)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Flight = require(ReplicatedStorage.Shared.Rules.Flight)
local MapRules = require(ReplicatedStorage.Shared.Rules.Map)
local Motion = require(ReplicatedStorage.Shared.Rules.Motion)

local Evolutions = require(script.Parent.Evolutions)
local PlantSounds = require(script.Parent.PlantSounds)
local Seedlings = require(script.Parent.Seedlings)
local Trees = require(script.Parent.Trees)

local Effects = {}

local player = Players.LocalPlayer
local HEARING_DISTANCE = 120

local function root(): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- One of each sound that skips its start, loaded and ready to play.
local ready: { [string]: Sound } = {}

local function readySound(name: string): Sound
	local sound = Instance.new("Sound")
	sound.SoundId = Sounds.ids[name]
	sound.Parent = SoundService
	return sound
end

local function playSound(name: string, position: Vector3?)
	local id = Sounds.ids[name]
	if id == nil then
		return
	end
	local volume = Sounds.volume * (Sounds.volumeBy[name] or 1)
	if position then
		local camera = workspace.CurrentCamera
		local distance = if camera then (camera.CFrame.Position - position).Magnitude else 0
		-- Sounds with their own hearing distance (build 26) are measured
		-- from the plant, the creature sounds' listener, and fade to nothing.
		local hearing = Sounds.hearingBy[name]
		if hearing then
			local plant = root()
			if plant then
				distance = (plant.Position - position).Magnitude
			end
			if distance > hearing then
				return
			end
			volume *= 1 - distance / hearing
		else
			if distance > HEARING_DISTANCE then
				return
			end
			volume *= 1 - distance / HEARING_DISTANCE * 0.7
		end
	end
	local skip = Sounds.skip[name]
	local sound
	if skip then
		sound = ready[name] or readySound(name)
		ready[name] = readySound(name)
		sound.TimePosition = math.min(skip, sound.TimeLength * Sounds.skipShare)
	else
		sound = Instance.new("Sound")
		sound.SoundId = id
	end
	sound.Volume = volume
	sound.PlaybackSpeed = (Sounds.pitchMin + math.random() * (Sounds.pitchMax - Sounds.pitchMin))
		* (Sounds.pitchBy[name] or 1)
	sound.Parent = SoundService
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	sound:Play()
	local clip = Sounds.clip[name]
	if clip then
		task.delay(clip.seconds, function()
			TweenService:Create(sound, TweenInfo.new(clip.fade), { Volume = 0 }):Play()
			task.wait(clip.fade)
			sound:Destroy()
		end)
	end
	task.delay(10, function()
		if sound.Parent then
			sound:Destroy()
		end
	end)
end

local function push(velocity: Vector3)
	local part = root()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if part == nil or humanoid == nil then
		return
	end
	humanoid:ChangeState(Enum.HumanoidStateType.FallingDown)
	part.AssemblyLinearVelocity = velocity
	task.delay(0.8, function()
		if humanoid.Parent then
			humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end)
end

-- The entry spin when the plant appears: turns round `turns` times in
-- `seconds`, slowing to a stop. The character can still move meanwhile.
local spinToken: {}? = nil
local cameraToken: {}? = nil
local savedMinZoom, savedMaxZoom = 0.5, 400

-- The entry camera (Map.Conservatory.spawn): starts above the fountain
-- looking at the plant's front, moves in close, then eases back out to the
-- standard distance in front of it and hands back to the normal camera
-- there. The zoom limits are held at the standard distance for a moment
-- so the normal camera takes it up; the player's own limits come back
-- after.
local function entryCamera(part: BasePart, facing: Vector3)
	local spawn = Map.Conservatory.spawn
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	Evolutions.stopCamera()
	Trees.letGo()
	local token = {}
	local first = cameraToken == nil
	cameraToken = token
	if first then
		savedMinZoom = player.CameraMinZoomDistance
		savedMaxZoom = player.CameraMaxZoomDistance
	end
	local flat = Vector3.new(facing.X, 0, facing.Z)
	flat = if flat.Magnitude > 0.01 then flat.Unit else Vector3.new(0, 0, -1)
	local up = Vector3.yAxis
	local startAt = Vector3.new(0, Map.groundY + spawn.cameraStartHeight, 0)
	local start = os.clock()
	local total = spawn.cameraInSeconds + spawn.cameraOutSeconds
	camera.CameraType = Enum.CameraType.Scriptable
	local connection
	connection = RunService.RenderStepped:Connect(function()
		if cameraToken ~= token or part.Parent == nil then
			connection:Disconnect()
			if camera.CameraType == Enum.CameraType.Scriptable and cameraToken == nil then
				camera.CameraType = Enum.CameraType.Custom
			end
			return
		end
		local t = os.clock() - start
		local plantAt = part.Position
		local close = plantAt + flat * spawn.cameraClose + up * spawn.cameraCloseLift
		local standard = plantAt + flat * spawn.cameraStandard + up * spawn.cameraStandardLift
		local at
		if t < spawn.cameraInSeconds then
			local share = t / spawn.cameraInSeconds
			at = startAt:Lerp(close, 1 - (1 - share) ^ 2)
		else
			local share = math.min((t - spawn.cameraInSeconds) / spawn.cameraOutSeconds, 1)
			at = close:Lerp(standard, share * share * (3 - 2 * share))
		end
		camera.CFrame = CFrame.lookAt(at, plantAt + up * spawn.cameraLookLift)
		if t >= total then
			connection:Disconnect()
			cameraToken = nil
			player.CameraMinZoomDistance = spawn.cameraStandard
			player.CameraMaxZoomDistance = spawn.cameraStandard
			camera.CameraType = Enum.CameraType.Custom
			task.delay(0.1, function()
				if cameraToken == nil then
					player.CameraMinZoomDistance = savedMinZoom
					player.CameraMaxZoomDistance = savedMaxZoom
				end
			end)
		end
	end)
end

-- Your character and its root, moved to the spawn spot `frame`. Waits a
-- moment for them if they're still arriving.
local function arrived(frame: CFrame?): (Model?, BasePart?)
	local character = player.Character or player.CharacterAdded:Wait()
	local part = character:WaitForChild("HumanoidRootPart", 5) :: BasePart?
	if part and frame then
		character:PivotTo(frame)
		part.AssemblyLinearVelocity = Vector3.zero
	end
	return character, part
end

-- The starting animation (Config/Seedling.wake) with the entry camera, once
-- the model has loaded.
local function wake(full: boolean, frame: CFrame?)
	local character, part = arrived(frame)
	if character == nil or part == nil then
		return
	end
	Seedlings.wake(character, full, function()
		entryCamera(part, if frame then frame.LookVector else part.CFrame.LookVector)
	end)
end

local function spin(seconds: number, turns: number, frame: CFrame?)
	local character, part = arrived(frame)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if part == nil or humanoid == nil then
		return
	end
	PlantSounds.playStart()
	local token = {}
	spinToken = token
	local look = part.CFrame.LookVector
	local startYaw = math.atan2(-look.X, -look.Z)
	local start = os.clock()
	humanoid.AutoRotate = false
	entryCamera(part, if frame then frame.LookVector else part.CFrame.LookVector)
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local t = os.clock() - start
		if spinToken ~= token or part.Parent == nil then
			connection:Disconnect()
			return
		end
		local yaw = startYaw + Motion.spin(t, seconds, turns)
		part.CFrame = CFrame.new(part.Position) * CFrame.Angles(0, yaw, 0)
		if t >= seconds then
			connection:Disconnect()
			spinToken = nil
			humanoid.AutoRotate = true
		end
	end)
end

-- The tall tree (its layout), worked out once when first needed.
local tallTreeLayout: any = nil
local function tallTree(): any
	if tallTreeLayout == nil then
		local layout = MapRules.forestLayout(Map)
		tallTreeLayout = layout.trees[Map.Forest.tallTree.tree] or false
	end
	return if tallTreeLayout and tallTreeLayout.tall then tallTreeLayout else nil
end

-- Bat flight: rise above the tallest plants, zoom around at speed for
-- `seconds`, then glide down. A LinearVelocity sets the whole velocity, so
-- gravity doesn't drag the plant down and the move keys steer it.
local flightToken: {}? = nil

-- A bite or a melee power up in flight (builds 46 and 47): the dive at a target, or at a point on
-- the ground, and what to do when it gets there. The flight's loop flies it.
type Swoop = { target: Instance?, point: Vector3, start: number, land: () -> () }
local swoop: Swoop? = nil

function Effects.swoop(target: Instance?, point: Vector3, land: () -> ()): boolean
	local part = root()
	if flightToken == nil or part == nil then
		return false
	end
	if swoop == nil then
		-- Not further than it can dive.
		local way = point - part.Position
		if way.Magnitude > PlantsConfig.swoopStuds then
			point = part.Position + way.Unit * PlantsConfig.swoopStuds
		end
		swoop = { target = target, point = point, start = os.clock(), land = land }
	end
	return true
end

-- Where a swoop's target is now, and how wide it is.
local function swoopTarget(dive: Swoop): (Vector3, number)
	local target = dive.target
	if target and target.Parent ~= nil then
		if target:IsA("BasePart") then
			dive.point = target.Position
			return dive.point, math.max(target.Size.X, target.Size.Z) / 2
		end
		local body = target:FindFirstChild("HumanoidRootPart")
		local level = target:GetAttribute("PlantLevel")
		if body and body:IsA("BasePart") and type(level) == "number" then
			dive.point = body.Position
			return dive.point, PlantsConfig.radiusAtScale1 * PlantsConfig.scaleByLevel[level]
		end
	end
	return dive.point, 0
end

-- The way from a plant to where its swoop ends, and the way to its target.
local function swoopWay(dive: Swoop, part: BasePart, level: number): (Vector3, Vector3)
	local at, radius = swoopTarget(dive)
	local scale = PlantsConfig.scaleByLevel[level]
	local standing = PlantsConfig.rootHeight * scale
	local from, look = part.Position, part.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	flat = if flat.Magnitude > 0.01 then flat.Unit else Vector3.zAxis
	local x, z = Flight.swoopSpot(
		PlantsConfig,
		CombatConfig.biteAreas[level],
		scale,
		from.X,
		from.Z,
		flat.X,
		flat.Z,
		at.X,
		at.Z,
		radius
	)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = {
		part.Parent :: Instance,
		workspace:FindFirstChild("Creatures") or part,
		dive.target or part,
	}
	-- From just over the target, so a deck or branches above don't count.
	local top = at.Y + standing * 2
	local ground = workspace:Raycast(Vector3.new(x, top, z), Vector3.new(0, -500, 0), params)
	local groundY = if ground then ground.Position.Y else at.Y - radius
	local reach = CombatConfig.biteHeightStuds
	local y = Flight.swoopHeight(PlantsConfig, reach, groundY, standing, at.Y)
	return Vector3.new(x, y, z) - from, at - from
end

local function fly(seconds: number)
	local part = root()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if part == nil or humanoid == nil then
		return
	end
	local token = {}
	flightToken = token
	swoop = nil
	local old = part:FindFirstChild("BatWings")
	if old then
		old:Destroy()
	end
	local attachment = part:FindFirstChild("FlyAttachment") or Instance.new("Attachment")
	attachment.Name = "FlyAttachment"
	attachment.Parent = part
	local wings = Instance.new("LinearVelocity")
	wings.Name = "BatWings"
	wings.Attachment0 = attachment :: Attachment
	wings.RelativeTo = Enum.ActuatorRelativeTo.World
	wings.MaxForce = math.huge
	wings.VectorVelocity = Vector3.zero
	wings.Parent = part
	player:SetAttribute("FlyingLocal", true)
	humanoid:ChangeState(Enum.HumanoidStateType.Freefall)

	local speed = PlantsConfig.flySpeed
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character :: Instance }
	local started = os.clock()
	-- Fly used on the tall tree's top platform (build 26Z): level for a
	-- moment, then a steady drop all the way to the ground (Rules/Flight).
	local fromTop = false
	local tree = tallTree()
	if tree then
		local at = part.Position
		fromTop = MapRules.onTopPlatform(Map, tree, at.X, at.Y, at.Z)
	end
	local startY = part.Position.Y
	local groundY = Map.groundY
	if fromTop then
		-- The ground under the take-off spot (terrain, not the platform).
		local groundParams = RaycastParams.new()
		groundParams.FilterType = Enum.RaycastFilterType.Include
		groundParams.FilterDescendantsInstances = { workspace.Terrain }
		local hit = workspace:Raycast(part.Position, Vector3.new(0, -500, 0), groundParams)
		if hit then
			groundY = hit.Position.Y
		end
		-- The drop ends with the root as high over the ground as it stood
		-- over the platform.
		groundY += startY - tree.tall.ringTop
	end
	local tall = Map.Forest.tallTree
	-- Too big for the safe field: it steers round it (build 27I).
	local fieldEdge = Map.Field.radius + PlantsConfig.flyFieldGap + part.Size.X
	local steering = false
	local function steer(on: boolean)
		if steering ~= on then
			steering = on
			humanoid.AutoRotate = not on
		end
	end
	-- Turns it to face a way, `speed` degrees a second.
	local function turn(x: number, z: number, turnSpeed: number, dt: number)
		local look = part.CFrame.LookVector
		local yaw = Motion.turnToward(
			math.atan2(-look.X, -look.Z),
			math.atan2(-x, -z),
			math.rad(turnSpeed) * dt
		)
		part.CFrame = CFrame.new(part.Position) * CFrame.Angles(0, yaw, 0)
	end
	local connection
	connection = RunService.Heartbeat:Connect(function(dt: number)
		local elapsed = os.clock() - started
		local level = player:GetAttribute("Level") or 1
		local below = workspace:Raycast(part.Position, Vector3.new(0, -500, 0), params)
		local height = if below then part.Position.Y - below.Position.Y else math.huge
		-- Down to standing height (HipHeight doesn't shrink with the plant;
		-- see Known traps), so the legs run right down to the ground.
		local scale = PlantsConfig.scaleByLevel[level]
		local standing = PlantsConfig.rootHeight * scale
		local nearGround = height < standing + PlantsConfig.flyLandingStuds
		local done = flightToken ~= token or part.Parent == nil
		local vertical
		local dive = if done then nil else swoop
		local way, toTarget = Vector3.zero, Vector3.zero
		if dive then
			way, toTarget = swoopWay(dive, part, level)
			done = Flight.swoopOver(PlantsConfig, os.clock() - dive.start, way.Magnitude)
			vertical = 0
		elseif fromTop then
			done = done
				or Flight.topOver(PlantsConfig, tall, elapsed, startY, part.Position.Y, nearGround)
			vertical =
				Flight.topVertical(PlantsConfig, tall, elapsed, startY, groundY, part.Position.Y)
		else
			local gliding = elapsed >= seconds
			done = done or Flight.timeUp(PlantsConfig, elapsed, seconds) or (gliding and nearGround)
			vertical = Flight.vertical(PlantsConfig, gliding, height)
		end
		if done then
			connection:Disconnect()
			steer(false)
			wings:Destroy()
			if flightToken == token then
				flightToken = nil
				player:SetAttribute("FlyingLocal", false)
				swoop = nil
			end
			if dive then
				part.AssemblyLinearVelocity = Vector3.zero
				if toTarget.X ~= 0 or toTarget.Z ~= 0 then
					part.CFrame =
						CFrame.lookAlong(part.Position, Vector3.new(toTarget.X, 0, toTarget.Z))
				end
				dive.land()
			end
			return
		end
		local move = humanoid.MoveDirection * speed
		if dive then
			-- No further than the end of the dive in this step.
			move = way.Unit * math.min(PlantsConfig.swoopSpeed, way.Magnitude / dt)
			vertical = move.Y
		end
		local x, z = move.X, move.Z
		local steered = false
		if not MapRules.canBeInField(Map, level) then
			local at = part.Position
			x, z, steered =
				Flight.roundField(at.X, at.Z, x, z, fieldEdge, PlantsConfig.flyFieldTurn)
		end
		steer(steered or dive ~= nil)
		if dive then
			turn(toTarget.X, toTarget.Z, PlantsConfig.swoopTurnSpeed, dt)
		elseif steered then
			-- Face the way it flies, not the way the keys point.
			turn(x, z, PlantsConfig.flyFaceSpeed, dt)
		end
		wings.VectorVelocity = Vector3.new(x, vertical, z)
	end)
end

-- A snap at the air: a white puff that grows and fades where the bite missed.
local function missPuff(position: Vector3, scale: number)
	local size = ControlsConfig.missSize * scale
	local puff = Instance.new("Part")
	puff.Name = "MissPuff"
	puff.Shape = Enum.PartType.Ball
	puff.Anchored = true
	puff.CanCollide = false
	puff.CanQuery = false
	puff.CanTouch = false
	puff.Material = Enum.Material.Neon
	puff.Color = Color3.new(1, 1, 1)
	puff.Transparency = 0.3
	puff.Size = Vector3.one * size * 0.4
	puff.Position = position
	puff.Parent = workspace
	local tween = TweenService:Create(
		puff,
		TweenInfo.new(ControlsConfig.missSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.one * size, Transparency = 1 }
	)
	tween.Completed:Connect(function()
		puff:Destroy()
	end)
	tween:Play()
end

-- A big plant roars before it bites: its head flashes red and swells a
-- little for the roar, then goes back.
local function roar(model: Instance, seconds: number)
	local visual = model:FindFirstChild("PlantVisual")
	local head = visual and visual:FindFirstChild("PlantHead")
	if head == nil or not head:IsA("BasePart") then
		return
	end
	local colour = head.Color
	local info =
		TweenInfo.new(seconds / 2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, true)
	local tween = TweenService:Create(head, info, { Color = Color3.fromRGB(255, 40, 40) })
	tween.Completed:Connect(function()
		head.Color = colour
	end)
	tween:Play()
end

-- Plays sound `name` (Sounds.ids) once, at `position` if given (fading
-- with distance as server sounds do). Used by other controllers (the cow
-- poo squelch, the moo; build 26R).
function Effects.playSound(name: string, position: Vector3?)
	playSound(name, position)
end

-- When your own bite last sounded at the click (its game doesn't wait for the
-- server), and whether the server's sound for it is still to come.
local bitAt = -math.huge
local bitHeard = false

-- Your plant's bite, heard at the click: a munch, a miss, or an ugh at a cow.
function Effects.biteSound(name: "munch" | "miss" | "ugh", position: Vector3)
	local now = os.clock()
	if now - bitAt < CombatConfig.biteCooldown then
		-- Too soon after the last bite: the server won't count it.
		return
	end
	bitAt, bitHeard = now, true
	playSound(name, position)
end

function Effects.start()
	for name in Sounds.skip :: any do
		ready[name] = readySound(name)
	end
	Remotes.event("Effect").OnClientEvent:Connect(function(kind, data)
		local info = if type(data) == "table" then data else {}
		if kind == "sound" and type(info.name) == "string" then
			local at = if typeof(info.position) == "Vector3" then info.position else nil
			local isMine = info.biter ~= nil and info.biter == player.Character
			if isMine and bitHeard and os.clock() - bitAt < CombatConfig.biteCooldown then
				-- Already heard at the click.
				bitHeard = false
			else
				playSound(info.name, at)
			end
		elseif kind == "push" and typeof(info.velocity) == "Vector3" then
			push(info.velocity)
		elseif kind == "nudge" and typeof(info.velocity) == "Vector3" then
			local part = root()
			if part then
				part.AssemblyLinearVelocity += info.velocity
			end
		elseif kind == "roar" and typeof(info.model) == "Instance" then
			roar(info.model, if type(info.seconds) == "number" then info.seconds else 0.25)
		elseif kind == "miss" and typeof(info.position) == "Vector3" then
			missPuff(info.position, if type(info.scale) == "number" then info.scale else 1)
		elseif kind == "fly" and type(info.seconds) == "number" then
			fly(info.seconds)
		elseif kind == "wake" then
			task.spawn(
				wake,
				info.full == true,
				if typeof(info.frame) == "CFrame" then info.frame else nil
			)
		elseif kind == "evolve" and typeof(info.model) == "Instance" then
			if info.model:IsA("Model") and type(info.level) == "number" then
				Evolutions.play(info.model, info.level)
			end
		elseif kind == "shrink" and typeof(info.model) == "Instance" then
			if info.model:IsA("Model") and type(info.level) == "number" then
				Evolutions.shrink(info.model, info.level)
			end
		elseif kind == "bite" and typeof(info.model) == "Instance" then
			Seedlings.bite(
				info.model,
				if typeof(info.target) == "Instance" then info.target else nil,
				if typeof(info.point) == "Vector3" then info.point else nil
			)
		elseif kind == "spit" and typeof(info.model) == "Instance" then
			Seedlings.spit(info.model)
		elseif kind == "throw" and typeof(info.model) == "Instance" then
			Seedlings.throw(info.model, if info.side == "L" then "L" else "R")
		elseif kind == "spin" and type(info.seconds) == "number" then
			task.spawn(
				spin,
				info.seconds,
				if type(info.turns) == "number" then info.turns else 1,
				if typeof(info.frame) == "CFrame" then info.frame else nil
			)
		end
	end)
end

return Effects
