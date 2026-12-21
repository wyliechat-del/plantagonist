--[[
	River fish (build 26V): two schools of small fish swimming deep in the
	river, for looks only. They exist on this client alone (the server
	knows nothing of them), and their parts don't collide, can't be
	touched and can't be aimed at.

	Each fish is a few thin wedge parts in the shape of Wylie's drawing
	(Config/RiverFish). Rules/FishSchool moves the schools; every frame
	all the parts are placed in one BulkMoveTo.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FishSchool = require(ReplicatedStorage.Shared.Rules.FishSchool)
local Map = require(ReplicatedStorage.Shared.Config.Map)
local RiverFishConfig = require(ReplicatedStorage.Shared.Config.RiverFish)

local RiverFish = {}

-- The fish shape as wedge offsets from the fish's middle (its CFrame
-- looks the way it swims), with each wedge's size.
local function wedgeShapes(): { { offset: CFrame, size: Vector3 } }
	local config = RiverFishConfig
	-- A { forward, up } point to the fish's own space (forward is -Z).
	local function at(point: { number }): Vector3
		return Vector3.new(0, point[2], -point[1]) * config.size
	end
	local shapes = {}
	for _, corners in config.triangles do
		local p = config.points[corners[1]]
		local q = config.points[corners[2]]
		local r = config.points[corners[3]]
		for _, tri in FishSchool.rightTriangles(p, q, r) do
			local a, b, c = at(tri[1]), at(tri[2]), at(tri[3])
			-- A wedge's right angle is at its bottom back edge: one leg runs
			-- forward (-Z) along the bottom, the other up (+Y) the back.
			local length, height = (b - a).Magnitude, (c - a).Magnitude
			if length < 1e-4 or height < 1e-4 then
				continue
			end
			local back = -(b - a).Unit
			local up = (c - a).Unit
			local right = up:Cross(back)
			local middle = a + (b - a) / 2 + (c - a) / 2
			table.insert(shapes, {
				offset = CFrame.fromMatrix(middle, right, up, back),
				size = Vector3.new(
					config.thickness * config.size,
					math.max(height, config.minPartSize),
					math.max(length, config.minPartSize)
				),
			})
		end
	end
	return shapes
end

function RiverFish.start()
	local config = RiverFishConfig
	local random = Random.new()
	local function roll(): number
		return random:NextNumber()
	end

	local folder = Instance.new("Folder")
	folder.Name = "RiverFish"
	local colour = Color3.fromRGB(config.colour[1], config.colour[2], config.colour[3])
	local material = (Enum.Material :: any)[config.material]
	local shapes = wedgeShapes()
	local swimY = Map.groundY + config.swimHeight
	local line = FishSchool.line(Map.River.centreLine)
	local halfWidth = Map.River.width / 2 - config.bankMargin

	local schools = {}
	local parts: { BasePart } = {}
	-- Per part: which school, which fish, which shape.
	local owners: { { number } } = {}
	for schoolIndex, stretch in config.schools do
		local school = FishSchool.new(config, line, stretch.from, stretch.to, halfWidth, roll)
		schools[schoolIndex] = school
		for fishIndex = 1, #school.fish do
			for shapeIndex, shape in shapes do
				local part = Instance.new("WedgePart")
				part.Name = `Fish{schoolIndex}_{fishIndex}`
				part.Size = shape.size
				part.Color = colour
				part.Material = material
				part.Anchored = true
				part.CanCollide = false
				part.CanTouch = false
				part.CanQuery = false
				part.CastShadow = false
				part.TopSurface = Enum.SurfaceType.Smooth
				part.BottomSurface = Enum.SurfaceType.Smooth
				part.Parent = folder
				table.insert(parts, part)
				table.insert(owners, { schoolIndex, fishIndex, shapeIndex })
			end
		end
	end
	folder.Parent = workspace

	-- Test label over each lead fish, on the lead's first part.
	local label = config.label
	if label.show then
		local shapeCount = #shapes
		for schoolIndex = 1, #schools do
			local leadPart = parts[(schoolIndex - 1) * config.perSchool * shapeCount + 1]
			local gui = Instance.new("BillboardGui")
			gui.Name = "RiverFishLabel"
			gui.Size = UDim2.fromOffset(label.width, label.tall)
			gui.StudsOffsetWorldSpace = Vector3.new(0, label.height, 0)
			gui.AlwaysOnTop = true
			gui.Adornee = leadPart
			local text = Instance.new("TextLabel")
			text.Size = UDim2.fromScale(1, 1)
			text.BackgroundTransparency = 1
			text.Text = label.text
			text.TextScaled = true
			text.TextColor3 =
				Color3.fromRGB(label.textColour[1], label.textColour[2], label.textColour[3])
			text.TextStrokeTransparency = 0
			text.Parent = gui
			gui.Parent = leadPart
		end
	end

	local cframes: { CFrame } = table.create(#parts)
	RunService.Heartbeat:Connect(function(dt: number)
		local step = math.min(dt, config.maxStep)
		local fishFrames = {}
		for schoolIndex, school in schools do
			FishSchool.step(school, config, step, roll)
			local frames = {}
			for fishIndex, fish in school.fish do
				local position = Vector3.new(fish.x, swimY, fish.z)
				local facing = Vector3.new(math.cos(fish.heading), 0, math.sin(fish.heading))
				frames[fishIndex] = CFrame.lookAt(position, position + facing)
			end
			fishFrames[schoolIndex] = frames
		end
		for i, owner in owners do
			cframes[i] = fishFrames[owner[1]][owner[2]] * shapes[owner[3]].offset
		end
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end)
end

return RiverFish
