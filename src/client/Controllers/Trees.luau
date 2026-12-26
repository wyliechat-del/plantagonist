--[[
	The Deciduodocus (level 7, build 37): the server says where a tree stands
	and since when (Services/Rooting), and this shows it: the Snaposaurus Rex
	turning into it, the tree, and its end in white light under a dark cloud.
	Everything follows the server's clock (Rules/DeciduodocusMotion), so all
	players see the same, and one who comes later finds the tree standing.

	For the player who took root it also runs the camera: the film of the
	change, then a camera they move themselves, until they respawn.
]]

local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config.Deciduodocus)
local ModelConfig = require(ReplicatedStorage.Shared.Config.DeciduodocusModel)
local Snaposaurus = require(ReplicatedStorage.Shared.Config.Snaposaurus)
local SnaposaurusModel = require(ReplicatedStorage.Shared.Config.SnaposaurusModel)
local Sounds = require(ReplicatedStorage.Shared.Config.Sounds)
local Motion = require(ReplicatedStorage.Shared.Rules.DeciduodocusMotion)
local Rig = require(ReplicatedStorage.Shared.Rules.Rig)
local SeedlingMotion = require(ReplicatedStorage.Shared.Rules.SeedlingMotion)

local Evolutions = require(script.Parent.Evolutions)

local Trees = {}

local player = Players.LocalPlayer
local Look, Cloud = Config.look, Config.cloud
local UNITS = Config.heightStuds / ModelConfig.height
local HIDDEN = 1

type Row = { bone: Bone, name: string, before: CFrame, after: CFrame }
type Mesh = {
	part: MeshPart,
	base: string,
	isLine: boolean,
	glow: Highlight?,
	white: boolean,
	-- When it turned white (os.clock).
	whiteAt: number,
}
-- A model whose bones are placed from the Rules' frames.
type Puppet = {
	model: Model,
	config: any,
	-- The rest frames of its bones, in its own units.
	restOf: { [string]: CFrame },
	bones: { [string]: { Bone } },
	rows: { Row },
	meshes: { Mesh },
	-- Studs per unit now.
	units: number,
}
type Tree = {
	model: Model,
	frame: CFrame,
	growAt: number,
	folder: Folder,
	sim: any,
	puppet: Puppet?,
	was: Puppet?,
	-- Standing still: nothing to do each frame but the heart's beat.
	settled: boolean,
	shaking: boolean,
	rustling: boolean,
	-- The Snaposaurus's size, and when that was last changed.
	sized: number,
	sizeStep: number,
	played: { [any]: boolean },
	playing: { Sound },
	speaker: BasePart,
	heart: BasePart,
	eyes: { BasePart },
	leaves: { BasePart }?,
	puffs: { { part: BasePart, gui: BillboardGui, tint: Color3, ring: any, k: number } }?,
	glitter: { ParticleEmitter }?,
	glitterPart: BasePart?,
	struck: { [number]: boolean },
	flashedAt: number,
	connections: { RBXScriptConnection },
	-- How dark it makes the world for this player (0 to 1).
	dark: number,
}

local trees: { [Model]: Tree } = {}

local function colour(rgb: { number }): Color3
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

local ORANGE, RED, GOLD, WHITE =
	colour(Look.orange), colour(Look.red), colour(Look.gold), colour(Look.white)
local LINE, WHITE_LINE = colour(Look.line), colour(Look.whiteLine)

local function vec(v: any): Vector3
	return v :: any
end

local function scaled(frame: CFrame, scale: number): CFrame
	return frame.Rotation + frame.Position * scale
end

-- ---- The models ----

-- Where a bone rests in the world, moved bones or not.
local function boneWorld(bone: Bone): CFrame
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return boneWorld(parent) * bone.CFrame
	end
	return if parent and parent:IsA("BasePart") then parent.CFrame * bone.CFrame else bone.CFrame
end

-- How the puppet lies now: its scale and its frame (Rules/Rig).
local function placingOf(puppet: Puppet): (number?, CFrame?)
	local bones, restOf = puppet.bones, puppet.restOf
	local topName = puppet.config.topBone
	local right, left, top = bones.LegR1, bones.LegL1, bones[topName]
	if right == nil or left == nil or top == nil then
		return nil, nil
	end
	local leg, high = restOf.LegR1.Position, restOf[topName].Position
	local found = Rig.solve(
		boneWorld(right[1]).Position :: any,
		boneWorld(left[1]).Position :: any,
		boneWorld(top[1]).Position :: any,
		leg.X,
		leg.Y,
		high.Y,
		leg.Z,
		high.Z
	)
	if found == nil then
		return nil, nil
	end
	return found.scale,
		CFrame.fromMatrix(vec(found.origin), vec(found.x), vec(found.y), vec(found.z))
end

-- Makes the puppet `units` studs a unit, with its feet at `frame`.
local function place(puppet: Puppet, frame: CFrame, units: number): boolean
	local scale = placingOf(puppet)
	if scale == nil then
		return false
	end
	puppet.model:ScaleTo(puppet.model:GetScale() * units / scale)
	local _, now = placingOf(puppet)
	if now == nil then
		return false
	end
	local move = frame * now:Inverse()
	puppet.model:PivotTo(move * puppet.model:GetPivot())
	-- Moving the model's own frame from rest to new turns a bone that rests
	-- at `at` from the feet by at^-1 * new * rest^-1 * at.
	puppet.units, puppet.rows = units, {}
	local toFrame = frame:Inverse()
	for name, list in puppet.bones do
		local rest = puppet.restOf[name]
		if rest then
			for _, bone in list do
				local at = toFrame * boneWorld(bone)
				table.insert(puppet.rows, {
					bone = bone,
					name = name,
					before = at:Inverse(),
					after = scaled(rest, units):Inverse() * at,
				})
			end
		end
	end
	return true
end

-- A copy of the look `config.model` that stands at `frame`, or nil if Studio
-- hasn't got it (or its bones don't fit).
local function newPuppet(
	config: any,
	restOf: { [string]: CFrame },
	frame: CFrame,
	units: number,
	parent: Instance
): Puppet?
	local looks = ReplicatedStorage:FindFirstChild("PlantLooks")
	local source = looks and looks:FindFirstChild(config.model)
	if source == nil or not source:IsA("Model") then
		return nil
	end
	local model = source:Clone()
	local puppet: Puppet = {
		model = model,
		config = config,
		restOf = restOf,
		bones = {},
		rows = {},
		meshes = {},
		units = units,
	}
	local ending = Config.lineEnding
	-- The part with the most bones holds the rest together.
	local parts: { BasePart } = {}
	local hub: BasePart? = nil
	local most = -1
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			table.insert(parts, item)
			local count = 0
			for _, below in item:GetDescendants() do
				if below:IsA("Bone") then
					count += 1
				end
			end
			if count > most then
				hub, most = item, count
			end
		end
	end
	for _, item in model:GetDescendants() do
		if item:IsA("Bone") then
			local name = string.sub(item.Name, #Config.bonePrefix + 1)
			puppet.bones[name] = puppet.bones[name] or {}
			table.insert(puppet.bones[name], item)
		elseif item:IsA("BasePart") then
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.Massless = true
			item.Material = Enum.Material.SmoothPlastic
			local isLine = string.sub(item.Name, -#ending) == ending
			item.Color = if isLine then LINE else Color3.new(1, 1, 1)
			item.CastShadow = not isLine
			item.Transparency = HIDDEN
			if item:IsA("MeshPart") then
				local base = if isLine then string.sub(item.Name, 1, -#ending - 1) else item.Name
				table.insert(puppet.meshes, {
					part = item,
					base = base,
					isLine = isLine,
					glow = nil,
					white = false,
					whiteAt = 0,
				})
			end
		elseif
			item:IsA("JointInstance")
			or item:IsA("Constraint")
			or item:IsA("WeldConstraint")
			or item:IsA("LuaSourceContainer")
			or item:IsA("AnimationController")
		then
			item:Destroy()
		end
	end
	if hub == nil then
		model:Destroy()
		return nil
	end
	-- A mesh finds its bones through the joints to the part that has them.
	-- Anchored one by one, without joints, the meshes never moved (build 37).
	for _, part in parts do
		if part ~= hub then
			local weld = Instance.new("Weld")
			weld.Part0 = hub
			weld.Part1 = part
			weld.C0 = hub.CFrame:ToObjectSpace(part.CFrame)
			weld.Parent = part
		end
		part.Anchored = part == hub
	end
	model.PrimaryPart = hub
	model.Parent = parent
	if not place(puppet, frame, units) then
		model:Destroy()
		warn(`[Trees] {config.model}'s legs and {config.topBone} are missing or don't fit.`)
		return nil
	end
	return puppet
end

-- Puts the bones where `poses` (Rules frames, in the tree's units) says,
-- the whole turned by `turn` round its feet.
local function pose(puppet: Puppet, poses: any, turn: CFrame)
	for _, row in puppet.rows do
		local f = poses[row.name]
		if f then
			-- The poses already have the plant's size in them, so not
			-- `puppet.units`: that shrank it toward its feet (build 37A).
			local new = CFrame.fromMatrix(vec(f.p) * UNITS, vec(f.x), vec(f.y), vec(f.z))
			row.bone.Transform = row.before * turn * new * row.after
		end
	end
end

-- A mesh's own picture away, so that its part's colour shows.
local function plain(part: MeshPart)
	part.TextureID = ""
	for _, item in part:GetChildren() do
		if item:IsA("SurfaceAppearance") then
			item:Destroy()
		end
	end
end

-- How solid and how white each mesh is (both by its name, 0 to 1). White comes
-- in as a Highlight, as a texture can't be faded, and only a few can show at
-- once: a mesh gives its own up as soon as it is all white.
local function dress(puppet: Puppet, show: any, white: any?)
	for _, mesh in puppet.meshes do
		local part = mesh.part
		local solid = show[part.Name] or show[mesh.base] or 1
		local see = 1 - math.clamp(solid, 0, 1)
		if math.abs(part.Transparency - see) > 1e-3 then
			part.Transparency = see
		end
		local much = if white then white[mesh.base] or 0 else 0
		if much <= 0 or mesh.white then
			-- The flat white goes softly, and the light shapes the white.
			local old = mesh.glow
			if old and mesh.white then
				local gone = (os.clock() - mesh.whiteAt) / Look.whiteSeconds
				old.FillTransparency = Look.whiteLeft + (1 - Look.whiteLeft) * math.min(gone, 1)
				if gone >= 1 or solid <= 0.01 then
					old:Destroy()
					mesh.glow = nil
				end
			end
			continue
		end
		if mesh.isLine then
			part.Color = LINE:Lerp(WHITE_LINE, much)
			mesh.white = much >= 1
			continue
		end
		if much >= 1 or solid <= 0.01 then
			plain(part)
			part.Color = WHITE
			mesh.white = true
			mesh.whiteAt = os.clock()
			continue
		end
		local glow = mesh.glow
		if glow == nil then
			glow = Instance.new("Highlight")
			glow.Name = "Whitening"
			glow.DepthMode = Enum.HighlightDepthMode.Occluded
			glow.OutlineTransparency = 1
			glow.FillColor = WHITE
			glow.Adornee = part
			glow.Parent = puppet.model
			mesh.glow = glow
		end
		glow.FillTransparency = 1 - much * (1 - Look.whiteLeft)
	end
end

local TREE_REST: { [string]: CFrame } = {}
for name, p in ModelConfig.rest do
	TREE_REST[name] = CFrame.new(p[1], p[2], p[3])
end
local OLD_REST: { [string]: CFrame } = {}
for name, r in SnaposaurusModel.rest do
	OLD_REST[name] = CFrame.fromMatrix(
		Vector3.new(r[1], r[2], r[3]),
		Vector3.new(r[4], r[5], r[6]),
		Vector3.new(r[7], r[8], r[9]),
		Vector3.new(r[10], r[11], r[12])
	)
end

-- ---- Light ----

local function smallPart(name: string, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = Vector3.one * 0.2
	part.Transparency = HIDDEN
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = parent
	return part
end

-- A soft round glow, `across` studs wide at size 1: circles inside each other.
local HALO_RINGS = 10
-- How solid a halo and a puff of the cloud are, from the middle (0) to the
-- edge (1).
local function haloAt(far: number): number
	return Look.haloSolid * (1 - far) ^ 2.6
end
local function puffAt(far: number): number
	return Cloud.solid * (1 - far * far) ^ 1.5
end

-- A round soft spot that always faces the camera, `across` studs wide, made
-- of circles on each other: each adds what is missing there.
local function newDisc(
	part: BasePart,
	across: number,
	solidAt: (number) -> number,
	rings: number
): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.LightInfluence = 0
	gui.MaxDistance = Look.farStuds
	gui.Size = UDim2.fromScale(across, across)
	for i = 1, rings do
		local ring = Instance.new("Frame")
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.Position = UDim2.fromScale(0.5, 0.5)
		ring.Size = UDim2.fromScale(i / rings, i / rings)
		ring.BorderSizePixel = 0
		local here = solidAt((i - 0.5) / rings)
		local beyond = if i == rings then 0 else solidAt((i + 0.5) / rings)
		ring:SetAttribute("Solid", 1 - (1 - here) / (1 - beyond))
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = ring
		ring.Parent = gui
	end
	gui.Parent = part
	return gui
end

local function showDisc(gui: BillboardGui, tint: Color3, much: number)
	gui.Enabled = much > 0.02
	if not gui.Enabled then
		return
	end
	-- The cloud has hundreds of circles: leave them alone while they look the
	-- same.
	local shown = gui:GetAttribute("Shown")
	if gui:GetAttribute("Tint") == tint and shown and math.abs(shown - much) < 0.01 then
		return
	end
	gui:SetAttribute("Tint", tint)
	gui:SetAttribute("Shown", much)
	for _, ring in gui:GetChildren() do
		if ring:IsA("Frame") then
			ring.BackgroundColor3 = tint
			local solid = ring:GetAttribute("Solid") :: number
			ring.BackgroundTransparency = 1 - math.clamp(much, 0, 1) * solid
		end
	end
end

local function newGlow(name: string, across: number, range: number, parent: Instance): BasePart
	local part = smallPart(name, parent)
	part:SetAttribute("Across", across)
	local light = Instance.new("PointLight")
	light.Range = range
	light.Shadows = false
	light.Parent = part
	local gui = newDisc(part, across, haloAt, HALO_RINGS)
	gui.Name = "Halo"
	-- In front of what it shines from.
	gui.StudsOffset = Vector3.new(0, 0, 3)
	return part
end

local function shine(
	part: BasePart,
	at: CFrame,
	tint: Color3,
	much: number,
	size: number,
	bright: number
)
	part.CFrame = at
	local across = part:GetAttribute("Across") :: number
	local light = part:FindFirstChildOfClass("PointLight")
	local gui = part:FindFirstChildOfClass("BillboardGui")
	if light and gui then
		light.Color = tint
		light.Brightness = bright * much
		light.Enabled = much > 0.02
		gui.Size = UDim2.fromScale(across * size, across * size)
		showDisc(gui, tint, much)
	end
end

-- The light of the heart and the eyes, for what the Rules say (`s`).
-- As it turns white (`pale`) the heart lights up all of the tree.
local function lights(tree: Tree, s: any, turn: CFrame, tint: Color3, pale: number?)
	local white = pale or 0
	local heartLight = tree.heart:FindFirstChildOfClass("PointLight")
	if heartLight then
		heartLight.Range = Look.heartRange + (Look.whiteRange - Look.heartRange) * white
	end
	local frame = tree.frame * turn
	-- Out of the wood, toward the front.
	local front = Vector3.new(0, 0, -0.6)
	shine(
		tree.heart,
		frame * CFrame.new((vec(s.heart.at) + front) * UNITS),
		tint,
		s.heart.much,
		s.heart.size * (1 + (Look.whiteHalo - 1) * white),
		Look.heartBrightness + (Look.whiteBrightness - Look.heartBrightness) * white
	)
	for i, eye in tree.eyes do
		shine(
			eye,
			frame * CFrame.new((vec(s.eyes.at[i]) + front * 0.5) * UNITS),
			tint,
			s.eyes.much,
			s.eyes.size,
			Look.eyeBrightness
		)
	end
end

-- The light in the cracks: each lights as it is reached.
local CRACKS = 4
local function crackLight(show: any, lit: number)
	for k = 1, CRACKS do
		show[`Crack{k}`] = if lit * 1.15 > k / CRACKS then 1 else 0
	end
end

local function lightCracks(puppet: Puppet)
	for _, mesh in puppet.meshes do
		if string.find(mesh.base, "^Crack") then
			plain(mesh.part)
			mesh.part.Material = Enum.Material.Neon
			mesh.part.Color = ORANGE
			mesh.part.CastShadow = false
		end
	end
end

-- ---- Sounds ----

local function newSound(name: string, parent: Instance): Sound
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = Sounds.ids[name]
	sound.Volume = Sounds.volume * (Sounds.volumeBy[name] or 1)
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = Config.sounds.nearStuds
	sound.RollOffMaxDistance = Config.sounds.farStuds
	sound.Parent = parent
	return sound
end

-- Plays what is due `t` seconds in; what a late player missed stays unheard.
local function playDue(tree: Tree, list: any, t: number)
	for _, item in list do
		if t >= item.at and not tree.played[item] then
			tree.played[item] = true
			if t < item.at + 1 then
				local sound = newSound(item.name, tree.speaker)
				table.insert(tree.playing, sound)
				sound:Play()
			end
		end
	end
end

local function fadeSounds(tree: Tree)
	for _, sound in tree.playing do
		TweenService:Create(sound, TweenInfo.new(Config.sounds.fadeSeconds), { Volume = 0 }):Play()
		task.delay(Config.sounds.fadeSeconds, sound.Destroy, sound)
	end
	tree.playing = {}
end

-- ---- The end: leaves, glitter, cloud and lightning ----

local function makeEnd(tree: Tree)
	local leaves = {}
	local size = Look.leafSize
	for i = 1, Look.flyingLeaves do
		local leaf = smallPart("WhiteLeaf", tree.folder)
		leaf.Size = Vector3.new(size[1], size[2], size[3])
		leaf.Material = Enum.Material.Neon
		leaf.Color = WHITE
		-- Oval, as a leaf is.
		local oval = Instance.new("SpecialMesh")
		oval.MeshType = Enum.MeshType.Sphere
		oval.Parent = leaf
		leaves[i] = leaf
	end
	tree.leaves = leaves

	local puffs = {}
	for _, ring in Cloud.rings do
		for k = 1, ring.count do
			local puff = smallPart("DarkPuff", tree.folder)
			-- Balls looked like glass (build 37B): soft spots instead.
			local gui = newDisc(puff, ring.size, puffAt, Cloud.circles)
			gui.Enabled = false
			table.insert(puffs, {
				part = puff,
				gui = gui,
				tint = colour(Cloud.colours[(k - 1) % #Cloud.colours + 1]),
				ring = ring,
				k = k,
			})
		end
	end
	tree.puffs = puffs

	local source = smallPart("Glitter", tree.folder)
	tree.glitterPart = source
	tree.glitter = {}
	-- One emitter gives 400 sparks a second at most.
	local kinds = {}
	for _, kind in
		{
			{ tint = WHITE, rate = Look.glitter * (1 - Look.goldShare) },
			{ tint = GOLD, rate = Look.glitter * Look.goldShare },
		}
	do
		local count = math.ceil(kind.rate / Look.emitterMost)
		for _ = 1, count do
			table.insert(kinds, { tint = kind.tint, rate = kind.rate / count })
		end
	end
	for _, kind in kinds do
		local emitter = Instance.new("ParticleEmitter")
		emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		emitter.Color = ColorSequence.new(kind.tint)
		emitter.LightEmission = Look.glitterGlow
		-- Round: the part's own box shape showed.
		emitter.Shape = Enum.ParticleEmitterShape.Sphere
		emitter.LightInfluence = 0
		emitter.Lifetime = NumberRange.new(Look.glitterSeconds * 0.5, Look.glitterSeconds)
		emitter.Speed = NumberRange.new(2, 9)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.Acceleration = Vector3.new(0, 3, 0)
		emitter.Rotation = NumberRange.new(0, 360)
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, Look.glitterSize),
			NumberSequenceKeypoint.new(0.5, Look.glitterSize * 0.7),
			NumberSequenceKeypoint.new(1, 0),
		})
		emitter.Rate = kind.rate
		emitter:SetAttribute("Rate", kind.rate)
		emitter.Enabled = false
		emitter.Parent = source
		table.insert(tree.glitter :: any, emitter)
	end
end

local function flyLeaves(tree: Tree, t: number)
	-- Moved all at once, and only the ones in the air: it runs lighter.
	local parts, frames = {}, {}
	for i, leaf in tree.leaves or {} do
		local at, turn, size = Motion.leaf(tree.sim, i, t)
		if at and turn and size then
			table.insert(parts, leaf)
			table.insert(
				frames,
				tree.frame
					* CFrame.new(vec(at) * UNITS)
					* CFrame.Angles((turn :: any).x, (turn :: any).y, (turn :: any).z)
			)
			local see = 1 - size
			if math.abs(leaf.Transparency - see) > 0.02 then
				leaf.Transparency = see
			end
		elseif leaf.Transparency < 1 then
			leaf.Transparency = 1
		end
	end
	workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

local function sparkle(tree: Tree, t: number, gone: number?, thin: number)
	local source = tree.glitterPart
	-- A little round the crown while its leaves fly, then all of it as the
	-- wood goes.
	local E = Config.vanish
	local crown = gone == nil and t >= E.fly[1] and t < E.gone[1]
	if source and crown then
		local wide = Look.crownGlitterWide * Config.heightStuds
		source.Size = Vector3.new(wide, wide / 2, wide)
		source.CFrame = tree.frame * CFrame.new(0, Look.crownGlitterUp * Config.heightStuds, 0)
	elseif source and gone then
		-- As wide as the trunk was there, not as thin as it is now.
		local wide = math.max(4 * thin * UNITS, Look.glitterWide)
		source.Size = Vector3.new(wide, wide / 2, wide)
		source.CFrame = tree.frame * CFrame.new(0, math.max(gone, 0) * UNITS, 0)
	end
	for _, emitter in tree.glitter or {} do
		emitter.Enabled = crown or gone ~= nil
		local most = emitter:GetAttribute("Rate") :: number
		emitter.Rate = if crown then most * Look.crownGlitter else most
	end
end

local function drawCloud(tree: Tree, t: number, dark: number, eye: Vector3)
	local toEye = eye - tree.frame.Position
	for _, puff in tree.puffs or {} do
		if dark <= 0 then
			puff.gui.Enabled = false
			continue
		end
		local at, size = Motion.puff(Cloud, puff.ring, puff.k, t, dark)
		if math.abs(puff.gui.Size.X.Scale - size) > 0.1 then
			puff.gui.Size = UDim2.fromScale(size, size)
		end
		puff.part.Position = tree.frame.Position + vec(at)
		local seen = Motion.puffSeen(at, size, toEye :: any)
		showDisc(puff.gui, puff.tint, dark * seen)
	end
end

local function strike(tree: Tree, n: number)
	local points = Motion.bolt(Cloud, n)
	local folder = Instance.new("Folder")
	folder.Name = "Bolt"
	folder.Parent = tree.folder
	for i = 1, #points - 1 do
		local a = tree.frame.Position + vec(points[i])
		local b = tree.frame.Position + vec(points[i + 1])
		local piece = smallPart("BoltPiece", folder)
		piece.Size =
			Vector3.new(Cloud.boltWidth, Cloud.boltWidth, (b - a).Magnitude + Cloud.boltWidth)
		piece.CFrame = CFrame.lookAt((a + b) / 2, b)
		piece.Material = Enum.Material.Neon
		piece.Color = colour(Cloud.boltColour)
		piece.Transparency = 0
	end
	tree.flashedAt = workspace:GetServerTimeNow()
	task.delay(Cloud.boltSeconds, folder.Destroy, folder)
end

-- The world's own light, kept while any tree darkens it.
local daylight: any = nil
local tint: ColorCorrectionEffect? = nil

local function darken(dark: number)
	if dark <= 0 then
		if daylight then
			for name, value in daylight do
				(Lighting :: any)[name] = value
			end
			daylight = nil
			if tint then
				tint:Destroy()
				tint = nil
			end
		end
		return
	end
	if daylight == nil then
		daylight = {
			Ambient = Lighting.Ambient,
			OutdoorAmbient = Lighting.OutdoorAmbient,
			Brightness = Lighting.Brightness,
			ExposureCompensation = Lighting.ExposureCompensation,
		}
		local effect = Instance.new("ColorCorrectionEffect")
		effect.Name = "TreeDusk"
		effect.Parent = Lighting
		tint = effect
	end
	local ambient = colour(Cloud.ambient)
	Lighting.Ambient = daylight.Ambient:Lerp(ambient, dark)
	Lighting.OutdoorAmbient = daylight.OutdoorAmbient:Lerp(ambient, dark)
	Lighting.Brightness = daylight.Brightness + (Cloud.brightness - daylight.Brightness) * dark
	Lighting.ExposureCompensation = daylight.ExposureCompensation + Cloud.exposure * dark
	if tint then
		tint.TintColor = Color3.new(1, 1, 1):Lerp(colour(Cloud.tint), dark)
	end
end

-- ---- A tree, frame by frame ----

-- How much higher or lower the ground is under each petal and leaf that will
-- lie on it.
local MOST_LIFT = 2.5
local function feelGround(tree: Tree)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local skip: { Instance } = { tree.model, tree.folder }
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(skip, other.Character)
		end
	end
	params.FilterDescendantsInstances = skip
	params.IgnoreWater = true
	params.RespectCanCollide = true
	local high = MOST_LIFT * UNITS
	for name, rest in TREE_REST do
		if string.find(name, "^Skirt") or string.find(name, "^Litter") then
			local spot = (tree.frame * CFrame.new(rest.X * UNITS, 0, rest.Z * UNITS)).Position
			local hit = workspace:Raycast(
				spot + Vector3.new(0, high, 0),
				Vector3.new(0, -2 * high, 0),
				params
			)
			if hit then
				tree.sim.lift[name] = (hit.Position.Y - spot.Y) / UNITS
			end
		end
	end
end

local function dropOld(tree: Tree)
	if tree.was then
		tree.was.model:Destroy()
		tree.was = nil
	end
end

local function drawChange(tree: Tree, puppet: Puppet, t: number)
	local s = Motion.change(tree.sim, t)
	local turn = CFrame.Angles(0, s.yaw, 0)
	crackLight(s.show, s.lit)
	pose(puppet, s.tree, turn)
	dress(puppet, s.show)
	local was = tree.was
	if was and s.was then
		-- Scaling moves every part, so it goes in steps.
		local step = math.floor(t * Config.change.sizeSteps)
		if s.size ~= tree.sized and step ~= tree.sizeStep then
			tree.sized, tree.sizeStep = s.size, step
			place(was, tree.frame, s.size * UNITS)
		end
		pose(was, s.was, turn)
		dress(was, s.showWas)
	elseif was then
		dropOld(tree)
	end
	lights(tree, s, turn, ORANGE)
	playDue(tree, Config.sounds.change, t)
end

-- The heart's slow beat in a standing tree.
local function beat(tree: Tree, now: number)
	local much = 1 + Look.beat * math.sin(now * Look.beatsPerSecond * 2 * math.pi)
	shine(
		tree.heart,
		tree.heart.CFrame,
		ORANGE,
		0.75 * much,
		0.95 + 0.1 * (much - 1),
		Look.heartBrightness
	)
end

local function settle(tree: Tree, puppet: Puppet)
	tree.settled = true
	dropOld(tree)
	fadeSounds(tree)
	local s = Motion.change(tree.sim, Config.change.seconds)
	crackLight(s.show, 1)
	pose(puppet, Motion.stand(tree.sim), CFrame.identity)
	dress(puppet, s.show)
	lights(tree, s, CFrame.identity, ORANGE)
end

local function drawVanish(tree: Tree, puppet: Puppet, t: number, eye: Vector3)
	local s = Motion.vanish(tree.sim, t)
	pose(puppet, s.tree, CFrame.identity)
	dress(puppet, s.show, s.white)
	local shineOf = ORANGE:Lerp(RED, s.red):Lerp(WHITE, s.pale)
	for _, mesh in puppet.meshes do
		local part = mesh.part
		local crack = string.match(mesh.base, "^Crack(%d)")
		if crack then
			local reached = s.lit and s.lit * 1.15 > (tonumber(crack) :: number) / CRACKS
			part.Color = if reached then WHITE else ORANGE
		elseif mesh.base == "Egg" and not mesh.isLine and s.red > 0 then
			-- The heart is one plain light from here on.
			if part.Material ~= Enum.Material.Neon then
				plain(part)
				part.Material = Enum.Material.Neon
			end
			part.Color = shineOf
		elseif mesh.base == "Eyes" and s.pale > 0 then
			if part.Material ~= Enum.Material.Neon then
				plain(part)
				part.Material = Enum.Material.Neon
			end
			part.Color = ORANGE:Lerp(WHITE, s.pale)
		end
	end
	lights(tree, s, CFrame.identity, shineOf, s.pale)
	flyLeaves(tree, t)
	sparkle(tree, t, s.gone, s.thin)
	drawCloud(tree, t, s.dark, eye)
end

local function drawTree(tree: Tree, now: number, eye: Vector3)
	local far = (eye - tree.frame.Position).Magnitude
	local vanishAt = tree.model:GetAttribute("VanishAt")
	local t = now - tree.growAt
	tree.dark = 0
	local puppet = tree.puppet
	if type(vanishAt) == "number" then
		local v = now - vanishAt
		if not tree.settled and puppet then
			settle(tree, puppet)
		end
		if tree.leaves == nil then
			makeEnd(tree)
		end
		if puppet then
			drawVanish(tree, puppet, v, eye)
		else
			drawCloud(tree, v, Motion.vanish(tree.sim, v).dark, eye)
			for _, item in tree.folder:GetChildren() do
				if item:GetAttribute("Plain") and item:IsA("BasePart") then
					item.Transparency = math.clamp((v - Config.vanish.wood[1]) / 3, 0, 1)
				end
			end
		end
		playDue(tree, Config.sounds.vanish, v)
		if v > Config.vanish.seconds - Config.sounds.fadeSeconds and #tree.playing > 0 then
			fadeSounds(tree)
		end
		for n, at in Cloud.bolts do
			if v >= at and not tree.struck[n] then
				tree.struck[n] = true
				if v < at + 1 then
					strike(tree, n)
				end
			end
		end
		local E = Config.vanish
		local dusk = math.clamp((v - E.dusk[1]) / (E.dusk[2] - E.dusk[1]), 0, 1)
		local dawn = math.clamp((v - E.dawn[1]) / (E.dawn[2] - E.dawn[1]), 0, 1)
		local close = math.clamp((Cloud.farStuds - far) / (Cloud.farStuds - Cloud.nearStuds), 0, 1)
		local flash = math.clamp(1 - (now - tree.flashedAt) / Cloud.boltSeconds, 0, 1) * Cloud.flash
		tree.dark = dusk * (1 - dawn) * close * (1 - flash)
	elseif puppet == nil then
		return
	elseif t < Config.change.seconds then
		if far < Look.farStuds then
			drawChange(tree, puppet, t)
		end
	else
		if not tree.settled then
			settle(tree, puppet)
		end
		if far > Look.farStuds then
			return
		end
		beat(tree, now)
		local shakeAt = tree.model:GetAttribute("ShakeAt")
		if type(shakeAt) == "number" then
			local bones = Motion.shake(tree.sim, now - shakeAt)
			if bones then
				tree.shaking = true
				pose(puppet, bones, CFrame.identity)
			elseif tree.shaking then
				tree.shaking = false
				pose(puppet, Motion.stand(tree.sim), CFrame.identity)
			end
			if bones then
				return
			end
		end
		-- A breeze now and then, at this tree's own times.
		local seed = math.floor(tree.growAt * 10) % 1000
		local breeze = if far < Config.breeze.farStuds
			then Motion.breeze(tree.sim, t - Config.change.seconds, seed)
			else nil
		if breeze then
			tree.rustling = true
			pose(puppet, breeze, CFrame.identity)
		elseif tree.rustling then
			tree.rustling = false
			pose(puppet, Motion.stand(tree.sim), CFrame.identity)
		end
	end
end

-- Without the model: a plain trunk and crown.
local function plainTree(tree: Tree)
	local height = Config.game.trunkHeight
	local trunk = smallPart("PlainTrunk", tree.folder)
	trunk.Shape = Enum.PartType.Cylinder
	trunk.Size = Vector3.new(height, Config.game.trunkRadius * 2, Config.game.trunkRadius * 2)
	trunk.CFrame = tree.frame * CFrame.new(0, height / 2, 0) * CFrame.Angles(0, 0, math.pi / 2)
	trunk.Color = colour(Look.wood)
	trunk.Material = Enum.Material.Wood
	local crown = smallPart("PlainCrown", tree.folder)
	crown.Shape = Enum.PartType.Ball
	crown.Size = Vector3.one * (Config.heightStuds - height) * 1.6
	crown.CFrame = tree.frame * CFrame.new(0, height + crown.Size.Y / 4, 0)
	crown.Color = colour(Look.leaf)
	crown.Material = Enum.Material.Grass
	for _, part in { trunk, crown } do
		part.Transparency = 0
		part:SetAttribute("Plain", true)
	end
end

local function forget(model: Model)
	local tree = trees[model]
	if tree then
		trees[model] = nil
		for _, connection in tree.connections do
			connection:Disconnect()
		end
		tree.folder:Destroy()
	end
end

local function build(model: Model)
	local frame, growAt = model:GetAttribute("Frame"), model:GetAttribute("GrowAt")
	if trees[model] or typeof(frame) ~= "CFrame" or type(growAt) ~= "number" then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "TreeLook"
	folder.Parent = workspace
	local speaker = smallPart("Speaker", folder)
	speaker.CFrame = frame * CFrame.new(0, Config.camera.restHeight, 0)
	local tree: Tree = {
		model = model,
		frame = frame,
		growAt = growAt,
		folder = folder,
		sim = Motion.new(SeedlingMotion, Config, ModelConfig, SnaposaurusModel),
		puppet = nil,
		was = nil,
		settled = false,
		shaking = false,
		rustling = false,
		sized = Config.change.small,
		sizeStep = 0,
		played = {},
		playing = {},
		speaker = speaker,
		heart = newGlow("HeartGlow", Look.heartHalo, Look.heartRange, folder),
		eyes = {
			newGlow("EyeGlow", Look.eyeHalo, Look.eyeRange, folder),
			newGlow("EyeGlow", Look.eyeHalo, Look.eyeRange, folder),
		},
		leaves = nil,
		puffs = nil,
		glitter = nil,
		glitterPart = nil,
		struck = {},
		flashedAt = 0,
		connections = {},
		dark = 0,
	}
	trees[model] = tree
	feelGround(tree)
	tree.puppet = newPuppet(Config, TREE_REST, frame, UNITS, folder)
	if tree.puppet then
		lightCracks(tree.puppet)
		if workspace:GetServerTimeNow() - growAt < Config.change.lose[2] then
			tree.was = newPuppet(Snaposaurus, OLD_REST, frame, Config.change.small * UNITS, folder)
		end
	else
		plainTree(tree)
	end
end

-- ---- The camera of the player who took root ----

-- One of the map's own trees: it goes out of sight whole.
type Wood = { parts: { BasePart }, middle: Vector3, radius: number }

type View = {
	base: Vector3,
	began: number,
	from: CFrame,
	fromFov: number,
	free: boolean,
	subject: BasePart?,
	minZoom: number,
	maxZoom: number,
	fov: number,
	-- What stands between the camera and the tree, unseen meanwhile, and how
	-- far gone it is (0 to 1).
	cleared: { [BasePart]: number },
	woods: { Wood },
	clearedAt: number,
}
local view: View? = nil

local function treeAt(base: Vector3): Tree?
	for _, tree in trees do
		if (tree.frame.Position - base).Magnitude < 1 then
			return tree
		end
	end
	return nil
end

-- The map's trees: the big ones are models, the others a trunk with a crown
-- right over it.
local function findWoods(): { Wood }
	local woods: { Wood } = {}
	local map = workspace:FindFirstChild("Map")
	if map == nil then
		return woods
	end
	local trunks: { [string]: BasePart } = {}
	local crowns: { BasePart } = {}
	local function spot(part: BasePart): string
		return `{math.round(part.Position.X * 10)},{math.round(part.Position.Z * 10)}`
	end
	for _, item in map:GetDescendants() do
		if item:IsA("Model") and string.match(item.Name, "^BigTree%d+$") then
			local parts: { BasePart } = {}
			for _, part in item:GetDescendants() do
				if part:IsA("BasePart") then
					table.insert(parts, part)
				end
			end
			local box, size = item:GetBoundingBox()
			table.insert(woods, {
				parts = parts,
				middle = box.Position,
				radius = math.max(size.X, size.Z) / 2,
			})
		elseif item:IsA("BasePart") and item.Parent and item.Parent:IsA("Folder") then
			if item.Name == "Trunk" then
				trunks[spot(item)] = item
			elseif item.Name == "Crown" then
				table.insert(crowns, item)
			end
		end
	end
	for _, crown in crowns do
		local trunk = trunks[spot(crown)]
		table.insert(woods, {
			parts = if trunk then { crown, trunk } else { crown },
			middle = crown.Position,
			radius = crown.Size.X / 2,
		})
	end
	return woods
end

-- Hides the parts in `now` from this player only, and shows the others again,
-- both softly.
local function clearView(v: View, now: { [BasePart]: boolean })
	local clock = os.clock()
	local step = (clock - v.clearedAt) / Config.camera.clearSeconds
	v.clearedAt = clock
	for part in now do
		if v.cleared[part] == nil then
			v.cleared[part] = 0
		end
	end
	local camera = workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else Vector3.zero
	for part, gone in v.cleared do
		-- At once if the camera is about to go through it.
		local near = part.Size.Magnitude / 2 + Config.camera.clear
		local inside = (part.Position - eye).Magnitude < near
		gone = math.clamp(gone + (if now[part] then (if inside then 1 else step) else -step), 0, 1)
		part.LocalTransparencyModifier = gone
		v.cleared[part] = if gone > 0 or now[part] then gone else nil
	end
end

local function showAll(v: View)
	for part in v.cleared do
		part.LocalTransparencyModifier = 0
	end
	v.cleared = {}
end

-- The trees between the camera and the tree, in the picture or not far off it.
local function woodsBetween(v: View, camera: Camera): { [BasePart]: boolean }
	local found: { [BasePart]: boolean } = {}
	local size = camera.ViewportSize
	local wide = math.tan(math.rad(camera.FieldOfView) / 2) * size.X / math.max(size.Y, 1)
	local frame = camera.CFrame
	local far = -frame:PointToObjectSpace(v.base).Z
	for _, wood in v.woods do
		local at = frame:PointToObjectSpace(wood.middle)
		if Motion.inTheWay(at.X, -at.Z, wood.radius, far - Config.camera.clearBefore, wide) then
			for _, part in wood.parts do
				found[part] = true
			end
		end
	end
	return found
end

-- Gives the camera back (the player respawns, or something else takes it).
function Trees.letGo()
	local old = view
	if old == nil then
		return
	end
	view = nil
	showAll(old)
	local camera = workspace.CurrentCamera
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if old.subject then
		old.subject:Destroy()
	end
	player.CameraMinZoomDistance = old.minZoom
	player.CameraMaxZoomDistance = old.maxZoom
	if camera then
		camera.FieldOfView = old.fov
		if humanoid then
			camera.CameraSubject = humanoid
		end
		camera.CameraType = Enum.CameraType.Custom
	end
end

local function watch()
	local base = player:GetAttribute("WatchTree")
	local camera = workspace.CurrentCamera
	if typeof(base) ~= "Vector3" or camera == nil then
		Trees.letGo()
		return
	end
	if view then
		return
	end
	Evolutions.stopCamera()
	view = {
		base = base,
		began = os.clock(),
		from = camera.CFrame,
		fromFov = camera.FieldOfView,
		free = false,
		subject = nil,
		minZoom = player.CameraMinZoomDistance,
		maxZoom = player.CameraMaxZoomDistance,
		fov = camera.FieldOfView,
		cleared = {},
		woods = findWoods(),
		clearedAt = os.clock(),
	}
	camera.CameraType = Enum.CameraType.Scriptable
end

-- Hands the camera to the player: Roblox's own, round the middle of the tree.
local function free(v: View, camera: Camera)
	local C = Config.camera
	v.free = true
	local subject = smallPart("TreeCameraSubject", workspace)
	subject.Position = v.base + Vector3.new(0, C.restHeight, 0)
	v.subject = subject
	-- Held at the distance it has, so that it doesn't jump.
	player.CameraMaxZoomDistance = C.startZoom
	player.CameraMinZoomDistance = C.startZoom
	camera.CameraSubject = subject
	camera.CameraType = Enum.CameraType.Custom
	task.delay(0.1, function()
		if view == v then
			player.CameraMaxZoomDistance = C.maxZoom
			player.CameraMinZoomDistance = C.minZoom
		end
	end)
end

local function smooth(f: number): number
	f = math.clamp(f, 0, 1)
	return f * f * (3 - 2 * f)
end

local function moveCamera(now: number)
	local v = view
	local camera = workspace.CurrentCamera
	if v == nil or camera == nil then
		return
	end
	if v.free then
		clearView(v, woodsBetween(v, camera))
		return
	end
	local tree = treeAt(v.base)
	if tree == nil then
		return
	end
	local C = Config.camera
	local t = now - tree.growAt
	local shown = math.min(t, Config.change.seconds)
	local s = Motion.change(tree.sim, shown)
	local eye, aim = Motion.camera(tree.sim, shown, s.face)
	local scene = tree.frame * CFrame.Angles(0, s.yaw, 0)
	local at, look = scene * (vec(eye) * UNITS), scene * (vec(aim) * UNITS)
	local fov = C.fov
	-- Past the end it draws in to where the player takes it over.
	local settled = smooth((t - Config.change.seconds) / C.settleSeconds)
	if settled > 0 then
		local rest = v.base + Vector3.new(0, C.restHeight, 0)
		local out = (at - look).Unit
		look = look:Lerp(rest, settled)
		local wanted = (at - scene * (vec(aim) * UNITS)).Magnitude
		at = look + out * (wanted + (C.startZoom - wanted) * settled)
		fov += (C.restFov - fov) * settled
	end
	-- Trees and the like in the way go out of sight; for a hill it comes
	-- nearer, but shows as much.
	local out = at - look
	local skip: { Instance } = { tree.folder, tree.model }
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(skip, other.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	params.IgnoreWater = true
	local hit = workspace:Raycast(look, out, params)
	if hit then
		local got = math.max(hit.Distance - C.clear, C.minZoom)
		if got < out.Magnitude then
			fov = Motion.fovFrom(fov, out.Magnitude, got)
			at = look + out.Unit * got
		end
	end
	local goal = CFrame.lookAt(at, look)
	local eased = smooth((os.clock() - v.began) / C.easeSeconds)
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = v.from:Lerp(goal, eased)
	camera.FieldOfView = v.fromFov + (fov - v.fromFov) * eased
	local between = woodsBetween(v, camera)
	local up = Vector3.yAxis * Config.heightStuds
	local points = { v.base + up * 0.15, v.base + up * 0.5, v.base + up * 0.85, look }
	for _, part in camera:GetPartsObscuringTarget(points, skip) do
		if part:IsA("BasePart") and part ~= workspace.Terrain then
			between[part] = true
		end
	end
	clearView(v, between)
	if settled >= 1 then
		free(v, camera)
	end
end

function Trees.start()
	CollectionService:GetInstanceAddedSignal(Config.tag):Connect(function(model)
		build(model :: Model)
	end)
	CollectionService:GetInstanceRemovedSignal(Config.tag):Connect(function(model)
		forget(model :: Model)
	end)
	for _, model in CollectionService:GetTagged(Config.tag) do
		task.spawn(build, model :: Model)
	end
	player:GetAttributeChangedSignal("WatchTree"):Connect(watch)
	watch()

	RunService:BindToRenderStep("Trees", Enum.RenderPriority.Camera.Value + 1, function()
		local camera = workspace.CurrentCamera
		if camera == nil then
			return
		end
		local now = workspace:GetServerTimeNow()
		local dark = 0
		for _, tree in trees do
			drawTree(tree, now, camera.CFrame.Position)
			dark = math.max(dark, tree.dark)
		end
		darken(dark)
		moveCamera(now)
	end)

	-- The model and the sounds are there before the first tree.
	task.spawn(function()
		local looks = ReplicatedStorage:WaitForChild("PlantLooks", 60)
		local sounds = Instance.new("Folder")
		local wanted: { Instance } = {}
		for _, list in { Config.sounds.change, Config.sounds.vanish } do
			for _, item in list do
				table.insert(wanted, newSound(item.name, sounds))
			end
		end
		local model = looks and looks:WaitForChild(Config.model, 5)
		if model then
			table.insert(wanted, model)
		end
		pcall(function()
			ContentProvider:PreloadAsync(wanted)
		end)
	end)
end

return Trees
