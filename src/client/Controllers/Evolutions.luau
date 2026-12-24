--[[
	A plant changing level (Config/Evolution). Growing up (build 30): a flurry of
	leaves round it that everyone sees and, for your own plant, the camera
	swinging to a three quarter view and back. The server changes the look
	behind the leaves; Controllers/Seedlings grows the new one. Dropping a level is only a small burst of
	leaves (build 31).
]]

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config.Evolution)
local PlantsConfig = require(ReplicatedStorage.Shared.Config.Plants)
local Seedling = require(ReplicatedStorage.Shared.Config.Seedling)
local EvolutionRules = require(ReplicatedStorage.Shared.Rules.Evolution)

local PlantSounds = require(script.Parent.PlantSounds)
local Seedlings = require(script.Parent.Seedlings)

local Evolutions = {}

local player = Players.LocalPlayer

type Leaf = { part: Part, mesh: SpecialMesh, size: Vector3 }

local function colour(rgb: { number }): Color3
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

-- The leaves (and, if the pot smashes, bits of it), waiting out of sight.
-- `config` is Config/Evolution or a level's own (Rules/Evolution.forLevel).
local function makeLeaves(
	config: any,
	folder: Instance,
	tall: number,
	count: number,
	smash: boolean
): { Leaf }
	local LEAVES = config.leaves
	local list = {}
	for i = 1, count do
		local isPot = smash and i % LEAVES.potEvery == 0
		local part = Instance.new("Part")
		part.Name = "EvolveLeaf"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = Enum.Material.SmoothPlastic
		part.Color = if isPot
			then colour(LEAVES.potColour)
			else colour(LEAVES.colours[i % #LEAVES.colours + 1])
		part.Size = Vector3.one * LEAVES.width * tall
		part.Transparency = 1
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = if isPot then Enum.MeshType.Brick else Enum.MeshType.Sphere
		mesh.Parent = part
		part.Parent = folder
		-- The mesh is stretched from the part's own size.
		local long = if isPot then 1 else LEAVES.length / LEAVES.width
		local thick = LEAVES.thick / LEAVES.width * (if isPot then 2 else 1)
		table.insert(list, { part = part, mesh = mesh, size = Vector3.new(1, long, thick) })
	end
	return list
end

local function feetOf(model: Model, root: BasePart): Vector3
	return root.Position - Vector3.new(0, PlantsConfig.rootHeight * model:GetScale(), 0)
end

-- Which way the plant faces, over the ground.
local function facingOf(root: BasePart): CFrame
	local look = root.CFrame.LookVector
	return CFrame.Angles(0, math.atan2(-look.X, -look.Z), 0)
end

-- Flies `count` leaves for `seconds`, each where `place` (Rules/Evolution)
-- says, round a plant as tall as `level`, or as it grows that tall. They
-- go along with it if `follows`.
local function flyLeaves(
	config: any,
	model: Model,
	root: BasePart,
	level: number,
	count: number,
	seconds: number,
	smash: boolean,
	follows: boolean,
	place: (any, number, number) -> (vector?, vector?, number?)
)
	local camera = workspace.CurrentCamera
	if
		camera == nil
		or (camera.CFrame.Position - root.Position).Magnitude > config.leaves.seenWithin
	then
		return
	end
	local full = PlantsConfig.scaleByLevel[level]
	local tall = PlantsConfig.heightAtScale1 * full
	-- The leaves grow with a plant that grows bit by bit.
	local from = if follows and config.growSeconds > 0
		then PlantsConfig.scaleByLevel[math.max(level - 1, 1)]
		else full
	local folder = Instance.new("Folder")
	folder.Name = "EvolveLeaves"
	folder.Parent = workspace
	local leaves = makeLeaves(config, folder, tall, count, smash)
	-- The burst stays where it happened: the plant may be tossed away.
	local feet, facing = feetOf(model, root), facingOf(root)
	local start = os.clock()
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local t = os.clock() - start
		if t > seconds or root.Parent == nil then
			connection:Disconnect()
			folder:Destroy()
			return
		end
		if follows then
			feet, facing = feetOf(model, root), facingOf(root)
		end
		local grown = EvolutionRules.scaleAt(config, from, full, t) / full
		for i, leaf in leaves do
			local at, turn, size = place(config, i, t)
			if at and turn and size then
				leaf.part.CFrame = CFrame.new(feet + facing * ((at :: any) * tall * grown))
					* CFrame.Angles(turn.x, turn.y, turn.z)
				leaf.mesh.Scale = leaf.size * size * grown
				leaf.part.Transparency = 0
			else
				leaf.part.Transparency = 1
			end
		end
	end)
end

local cameraToken: {}? = nil

-- `model` has just dropped from `level`: a burst of leaves, and it goes on
-- moving. Any growing up it was still doing is over.
function Evolutions.shrink(model: Model, level: number)
	local root = model:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return
	end
	local isMine = model == player.Character
	Seedlings.stopEvolving(model, isMine)
	if isMine and cameraToken then
		Evolutions.stopCamera()
		local camera = workspace.CurrentCamera
		if camera then
			camera.CameraType = Enum.CameraType.Custom
		end
	end
	local burst = Config.burst
	flyLeaves(
		Config,
		model,
		root,
		level,
		burst.count,
		burst.seconds,
		false,
		false,
		EvolutionRules.burstLeaf
	)
end

-- Gives up the camera, for something else that is taking it.
function Evolutions.stopCamera()
	cameraToken = nil
end

local function swing(config: any, root: BasePart, level: number)
	local camera = workspace.CurrentCamera
	-- Something else has the camera (an arrival, the vine, a new tree).
	if
		camera == nil or (camera.CameraType == Enum.CameraType.Scriptable and cameraToken == nil)
	then
		return
	end
	local again = cameraToken ~= nil
	local token = {}
	cameraToken = token
	local scale = PlantsConfig.scaleByLevel[level]
	local tall = PlantsConfig.heightAtScale1 * scale
	local middle = PlantsConfig.rootHeight * scale
	-- Where the normal camera is now, round the spot it looks at.
	local focus = camera.Focus.Position
	local offset = camera.CFrame.Position - focus
	if again or offset.Magnitude < 1 then
		focus = root.Position
		offset = camera.CFrame.Position - focus
	end
	local distance = math.max(offset.Magnitude, 1)
	local from: EvolutionRules.View = {
		yaw = math.atan2(-offset.X, -offset.Z),
		pitch = math.asin(math.clamp(offset.Y / distance, -1, 1)),
		distance = distance,
		height = focus.Y - root.Position.Y,
	}
	local look = root.CFrame.LookVector
	local facing = math.atan2(-look.X, -look.Z)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { root.Parent :: Instance }
	params.RespectCanCollide = true
	params.IgnoreWater = true
	camera.CameraType = Enum.CameraType.Scriptable
	local start = os.clock()
	local connection
	connection = RunService.RenderStepped:Connect(function()
		if cameraToken ~= token then
			connection:Disconnect()
			return
		end
		local t = os.clock() - start
		if t >= config.camera.back or root.Parent == nil then
			connection:Disconnect()
			cameraToken = nil
			-- The normal camera takes it up from where it is.
			camera.CameraType = Enum.CameraType.Custom
			return
		end
		local view = EvolutionRules.camera(config, from, facing, tall, middle, t)
		local aim = root.Position + Vector3.new(0, view.height, 0)
		local flat = math.cos(view.pitch)
		local way = Vector3.new(
			-math.sin(view.yaw) * flat,
			math.sin(view.pitch),
			-math.cos(view.yaw) * flat
		)
		local far = view.distance
		local wall = workspace:Raycast(aim, way * far, params)
		if wall then
			far = math.max(wall.Distance - Config.camera.wallGap, 1)
		end
		camera.CFrame = CFrame.lookAt(aim + way * far, aim)
	end)
end

-- `model` starts growing up to `level`.
function Evolutions.play(model: Model, level: number)
	local root = model:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return
	end
	local isMine = model == player.Character
	local smash = table.find(Config.smash, level) ~= nil
	local config = EvolutionRules.forLevel(Config, level)
	local leaves, flash = config.leaves, config.flash
	flyLeaves(
		config,
		model,
		root,
		level,
		leaves.count,
		leaves.last + leaves.seconds,
		smash,
		true,
		EvolutionRules.leaf
	)
	if flash then
		-- A burst as the new look takes over.
		local bursting = table.clone(config)
		bursting.burst = flash
		flyLeaves(
			bursting,
			model,
			root,
			level,
			flash.count,
			config.flashAt + flash.seconds,
			false,
			true,
			function(all, i, t)
				return EvolutionRules.burstLeaf(all, i, t - all.flashAt)
			end
		)
	end
	Seedlings.evolve(model, level, isMine)
	if not isMine then
		return
	end
	swing(config, root, level)
	if smash then
		task.delay(math.max(0, config.swapAt - Seedling.wake.smashLead), PlantSounds.playStart)
	end
end

function Evolutions.start()
	-- Loads the looks to come, so they show at once.
	task.spawn(function()
		local looks = ReplicatedStorage:WaitForChild("PlantLooks", 60)
		if looks then
			pcall(function()
				ContentProvider:PreloadAsync({ looks })
			end)
		end
	end)
end

return Evolutions
