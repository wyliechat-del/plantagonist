--[[
	How a plant looks, on a normal Roblox character whose own body is hidden.

	Level 1 wears the imported Seedling model (build 28), level 2 the
	Budteryx one (build 30), level 3 the Saplodocus one (build 32), level 4
	the Shrubosaurus one (build 33), level 5 the Bushiraptor one (build 34)
	and level 6 the Snaposaurus one (build 36): one bendy skin moved by bones,
	which each player's game animates (client Controllers/Seedlings). `RIGS`
	lists them; each has a Config module with the same settings. A level whose
	model isn't in ServerStorage keeps the placeholder look: the character's
	legs show as brown roots (so the run animation still works) and a pot, stem and
	snapping head are welded on.

	Every look has named attachments (Head, Jaw, Back, Tail, Hands, Feet)
	where loaded power ups show, and a part called PlantHead. Looks are built at
	character scale 1; the whole character is scaled per level with
	Model:ScaleTo.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Budteryx = require(ReplicatedStorage.Shared.Config.Budteryx)
local BudteryxModel = require(ReplicatedStorage.Shared.Config.BudteryxModel)
local Deciduodocus = require(ReplicatedStorage.Shared.Config.Deciduodocus)
local Plants = require(ReplicatedStorage.Shared.Config.Plants)
local PowerUpLooks = require(ReplicatedStorage.Shared.Config.PowerUpLooks)
local PowerUps = require(ReplicatedStorage.Shared.Config.PowerUps)
local Saplodocus = require(ReplicatedStorage.Shared.Config.Saplodocus)
local SaplodocusModel = require(ReplicatedStorage.Shared.Config.SaplodocusModel)
local Seedling = require(ReplicatedStorage.Shared.Config.Seedling)
local SeedlingModel = require(ReplicatedStorage.Shared.Config.SeedlingModel)
local Shrubosaurus = require(ReplicatedStorage.Shared.Config.Shrubosaurus)
local ShrubosaurusModel = require(ReplicatedStorage.Shared.Config.ShrubosaurusModel)
local Bushiraptor = require(ReplicatedStorage.Shared.Config.Bushiraptor)
local BushiraptorModel = require(ReplicatedStorage.Shared.Config.BushiraptorModel)
local Snaposaurus = require(ReplicatedStorage.Shared.Config.Snaposaurus)
local SnaposaurusModel = require(ReplicatedStorage.Shared.Config.SnaposaurusModel)
local Rig = require(ReplicatedStorage.Shared.Rules.Rig)

local Util = require(script.Parent.Util)

local PlantModel = {}

-- The looks moved by bones: settings, and where the bones rest.
type RigLook = { config: any, rest: any }
local RIGS: { [string]: RigLook } = {
	Seedling = { config = Seedling, rest = SeedlingModel.rest },
	Budteryx = { config = Budteryx, rest = BudteryxModel.rest },
	Saplodocus = { config = Saplodocus, rest = SaplodocusModel.rest },
	Shrubosaurus = { config = Shrubosaurus, rest = ShrubosaurusModel.rest },
	Bushiraptor = { config = Bushiraptor, rest = BushiraptorModel.rest },
	Snaposaurus = { config = Snaposaurus, rest = SnaposaurusModel.rest },
}

local VISUAL = "PlantVisual"
local ROOT_COLOUR = Color3.fromRGB(120, 80, 45)
local HIDDEN = 1
local INVISIBLE = 0.85

local function isRootPart(part: BasePart): boolean
	return string.find(part.Name, "Leg") ~= nil or string.find(part.Name, "Foot") ~= nil
end

local function weldTo(part: BasePart, anchor: BasePart)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = anchor
	weld.Part1 = part
	weld.Parent = part
end

local function visualPart(
	parent: Instance,
	anchor: BasePart,
	props: { [string]: any },
	offset: CFrame
): Part
	props.Anchored = false
	props.CanCollide = false
	props.CanQuery = false
	props.CanTouch = false
	props.Massless = true
	props.CFrame = anchor.CFrame * offset
	props.Parent = parent
	local part = Util.part(props)
	weldTo(part, anchor)
	return part
end

local function attachment(parent: BasePart, name: string, position: Vector3)
	local item = Instance.new("Attachment")
	item.Name = name
	item.Position = position
	item.Parent = parent
end

-- Hides the default body, colours the legs as roots and adds the plant look.
function PlantModel.dress(character: Model)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	assert(root, "character has no HumanoidRootPart")
	for _, item in character:GetDescendants() do
		local isFace = item:IsA("Decal") and item.Parent ~= nil and item.Parent.Name == "Head"
		local isClothing = item:IsA("Accessory") or item:IsA("Clothing") or item:IsA("ShirtGraphic")
		if isFace or isClothing or item:IsA("BodyColors") then
			item:Destroy()
		end
	end
	for _, part in character:GetChildren() do
		if part:IsA("BasePart") and part ~= root then
			if isRootPart(part) then
				part.Color = ROOT_COLOUR
				part.Material = Enum.Material.Wood
			else
				part.Transparency = HIDDEN
			end
		end
	end
	-- Accessories that load later are removed too.
	character.ChildAdded:Connect(function(child)
		if child:IsA("Accessory") or child:IsA("Clothing") or child:IsA("BodyColors") then
			task.defer(function()
				child:Destroy()
			end)
		end
	end)

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end

	PlantModel.setLook(character, 1)
end

-- The placeholder: a pot, stem and ball head welded on.
local function buildPlaceholder(visual: Model, root: BasePart)
	local pot = visualPart(visual, root, {
		Name = "Pot",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(2, 2.4, 2.4),
		Color = Util.colour(Plants.potColour),
		Material = Enum.Material.Slate,
	}, CFrame.new(0, -0.2, 0) * CFrame.Angles(0, 0, math.rad(90)))
	visualPart(visual, root, {
		Name = "Stem",
		Size = Vector3.new(0.5, 1.6, 0.5),
		Color = Util.colour(Plants.stemColour),
	}, CFrame.new(0, 1.4, 0))
	local head = visualPart(visual, root, {
		-- Not Head: the character has a part called that, and Studio warns.
		Name = "PlantHead",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(2.6, 2.6, 2.6),
		Color = Util.colour(Plants.headColour),
	}, CFrame.new(0, 3, 0))
	visualPart(visual, root, {
		Name = "Mouth",
		Size = Vector3.new(2.2, 0.5, 1.3),
		Color = Util.colour(Plants.mouthColour),
	}, CFrame.new(0, 2.7, -1))
	visualPart(visual, root, {
		Name = "UpperJaw",
		Size = Vector3.new(2.3, 0.4, 1.4),
		Color = Util.colour(Plants.headColour),
	}, CFrame.new(0, 3.3, -1) * CFrame.Angles(math.rad(15), 0, 0))

	-- The pot is a cylinder turned on its side, so its local axes are rotated:
	-- local X points up, local Y points sideways.
	attachment(head, "Head", Vector3.new(0, 1.2, 0))
	attachment(head, "Jaw", Vector3.new(0, -0.3, -1.4))
	attachment(pot, "Back", Vector3.new(0.4, 0, 1.3))
	attachment(pot, "Tail", Vector3.new(-0.4, 0, 1.4))
	attachment(pot, "Hands", Vector3.new(0.3, 1.4, 0))
	attachment(pot, "Feet", Vector3.new(-1.1, 0, 0))
end

-- Where a bone rests in the world: its own offset through any bones above it.
-- (Worked out by hand: the model may not be in the workspace.)
local function boneWorld(bone: Bone): CFrame
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return boneWorld(parent) * bone.CFrame
	end
	return if parent and parent:IsA("BasePart") then parent.CFrame * bone.CFrame else bone.CFrame
end

-- How an imported model stands now (Rules/Rig), from its two leg roots and
-- the bone at its top.
local function placingOf(look: RigLook, bones: { [string]: Bone }): Rig.Placing?
	local prefix = look.config.bonePrefix
	local right = bones[prefix .. "LegR1"]
	local left = bones[prefix .. "LegL1"]
	local top = bones[prefix .. look.config.topBone]
	if not (right and left and top) then
		return nil
	end
	local rest = look.rest
	return Rig.solve(
		boneWorld(right).Position :: any,
		boneWorld(left).Position :: any,
		boneWorld(top).Position :: any,
		rest.LegR1[1],
		rest.LegR1[2],
		rest[look.config.topBone][2],
		rest.LegR1[3],
		rest[look.config.topBone][3]
	)
end

local function bonesOf(model: Instance): { [string]: Bone }
	local bones = {}
	for _, item in model:GetDescendants() do
		if item:IsA("Bone") then
			bones[item.Name] = item
		end
	end
	return bones
end

-- Tells Output once what is wrong (or right) with the imported model.
local toldAbout: { [string]: boolean } = {}
local function tellOnce(text: string, isProblem: boolean)
	if toldAbout[text] then
		return
	end
	toldAbout[text] = true
	if isProblem then
		warn(`[PlantModel] {text}`)
	else
		print(`[PlantModel] {text}`)
	end
end

-- An imported model, turned upright with its feet on the ground and welded
-- on. Returns false if it isn't there or doesn't fit.
local function buildRig(look: RigLook, visual: Model, root: BasePart, humanoid: Humanoid?): boolean
	local config = look.config
	local level = config.levels[1]
	local source = ServerStorage:FindFirstChild(config.model)
	if source == nil or not source:IsA("Model") then
		tellOnce(
			`ServerStorage has no model named {config.model}; level {level} keeps the placeholder.`,
			true
		)
		return false
	end
	local model = source:Clone()
	local bones = bonesOf(model)
	local placing = placingOf(look, bones)
	if placing == nil then
		local count = 0
		for _ in bones do
			count += 1
		end
		tellOnce(
			`{config.model} has {count} bones but its legs and {config.topBone} are missing or don't fit; level {level} keeps the placeholder.`,
			true
		)
		model:Destroy()
		return false
	end
	model:ScaleTo(model:GetScale() * config.studsPerUnit / placing.scale)
	placing = assert(placingOf(look, bones), "the model lost its shape when scaled")

	-- Only the parts and their bones are wanted, not the importer's joints.
	for _, item in model:GetDescendants() do
		if
			item:IsA("JointInstance")
			or item:IsA("Constraint")
			or item:IsA("WeldConstraint")
			or item:IsA("LuaSourceContainer")
			or item:IsA("AnimationController")
			or item.Name == "InitialPoses"
		then
			item:Destroy()
		end
	end
	local hip = if humanoid then humanoid.HipHeight else 0
	local stand = root.CFrame * CFrame.new(0, -root.Size.Y / 2 - hip, 0)
	local now = CFrame.fromMatrix(
		placing.origin :: any,
		placing.x :: any,
		placing.y :: any,
		placing.z :: any
	)
	local move = stand * now:Inverse()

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
	assert(hub, "a model with bones has parts")
	local meshes = 0
	for _, part in parts do
		part.CFrame = move * part.CFrame
		part.Anchored = false
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Massless = true
		part.Material = Enum.Material.SmoothPlastic
		local isLine = string.sub(part.Name, -#config.lineEnding) == config.lineEnding
		part.Color = if isLine then Color3.new(0, 0, 0) else Color3.new(1, 1, 1)
		part.CastShadow = not isLine
		local base = if isLine then string.sub(part.Name, 1, -#config.lineEnding - 1) else part.Name
		if part:IsA("MeshPart") then
			meshes += 1
		end
		if not part:IsA("MeshPart") or table.find(config.wakeOnly, base) then
			part.Transparency = HIDDEN
			part:SetAttribute("KeepHidden", true)
		else
			part.Transparency = 0
		end
	end
	for _, part in parts do
		part.Parent = visual
	end
	for _, part in parts do
		local weld = Instance.new("Weld")
		local anchor = if part == hub then root else hub
		weld.Part0 = anchor
		weld.Part1 = part
		weld.C0 = anchor.CFrame:ToObjectSpace(part.CFrame)
		weld.Parent = part
	end
	model:Destroy()
	-- Where the model stands: its feet, looking the way the plant looks.
	-- Each player's game places the bones from this.
	local frame = Instance.new("Attachment")
	frame.Name = "SeedlingFrame"
	frame.Parent = hub
	frame.WorldCFrame = stand

	-- Power up markers and the sting hang on parts you can't see, which the
	-- client keeps on the head and the pot.
	local anchors: { [string]: Part } = {}
	for name, info in config.anchors :: any do
		local rest = look.rest[info.bone]
		local anchor = Util.part({
			Name = name,
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * info.size * config.studsPerUnit,
			Transparency = HIDDEN,
			Anchored = false,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			Massless = true,
			CFrame = stand
				* CFrame.new(Vector3.new(rest[1], rest[2], rest[3]) * config.studsPerUnit),
			Parent = visual,
		})
		anchor:SetAttribute("KeepHidden", true)
		anchor:SetAttribute("AnchorBone", info.bone)
		local weld = Instance.new("Weld")
		weld.Name = "AnchorWeld"
		weld.Part0 = root
		weld.Part1 = anchor
		weld.C0 = root.CFrame:ToObjectSpace(anchor.CFrame)
		weld.Parent = anchor
		anchors[name] = anchor
	end
	for name, point in config.points :: any do
		attachment(
			anchors[point.anchor],
			name,
			Vector3.new(point.at[1], point.at[2], point.at[3]) * config.studsPerUnit
		)
	end

	-- What shines (only some looks have any).
	for name, info in config.lights or {} do
		attachment(
			anchors[info.anchor],
			name,
			Vector3.new(info.at[1], info.at[2], info.at[3]) * config.studsPerUnit
		)
		local light = Instance.new("PointLight")
		light.Color = Util.colour(info.colour)
		light.Brightness = info.brightness
		light.Range = info.range
		light.Parent = anchors[info.anchor]:FindFirstChild(name)
	end

	local missing = {}
	for name in look.rest :: any do
		if
			bones[config.bonePrefix .. name] == nil
			and table.find(config.unskinned, name) == nil
		then
			table.insert(missing, name)
		end
	end
	if #missing > 0 then
		tellOnce(`{config.model} is missing bones: {table.concat(missing, ", ")}`, true)
	end
	tellOnce(`{config.model} is in use: {meshes} meshes, bones in {hub.Name}.`, false)
	return true
end

-- Whether the character wears the Seedling model.
function PlantModel.isSeedling(character: Model): boolean
	return character:GetAttribute("Look") == "Seedling"
end

-- Whether the character wears a model moved by bones.
function PlantModel.isRigged(character: Model): boolean
	return RIGS[character:GetAttribute("Look") :: any] ~= nil
end

-- Puts a copy of each imported model where players' games can load it before
-- it is first worn, so a plant isn't unseen as it grows into it.
function PlantModel.shareLooks()
	local folder = Instance.new("Folder")
	folder.Name = "PlantLooks"
	for _, look in RIGS do
		local name, level = look.config.model, look.config.levels[1]
		local source = ServerStorage:FindFirstChild(name)
		if source then
			source:Clone().Parent = folder
		else
			-- Said at the start, not only once a plant gets to that level.
			local where = if workspace:FindFirstChild(name)
				then `{name} is in Workspace; move it to ServerStorage`
				else `ServerStorage has no model named {name}`
			tellOnce(`{where}. Until then level {level} keeps the placeholder.`, true)
		end
	end
	-- The tree that level 6 becomes: only the players' games build it
	-- (Controllers/Trees), so this is all the server does with its model.
	local tree = ServerStorage:FindFirstChild(Deciduodocus.model)
	if tree then
		tree:Clone().Parent = folder
	else
		tellOnce(
			`ServerStorage has no model named {Deciduodocus.model}. Until then rooted trees keep the placeholder.`,
			true
		)
	end
	folder.Parent = ReplicatedStorage
end

-- Gives the character the look of `level`, if it doesn't have it already.
function PlantModel.setLook(character: Model, level: number)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root == nil then
		return
	end
	local wanted = "Placeholder"
	for name, look in RIGS do
		if table.find(look.config.levels, level) then
			wanted = name
		end
	end
	local old = character:FindFirstChild(VISUAL)
	if old and character:GetAttribute("LookWanted") == wanted then
		return
	end
	character:SetAttribute("LookWanted", wanted)
	-- A sting stuck in the head goes into the new one.
	local sting = character:FindFirstChild("StingBall", true)
	local stingAt = if sting and sting:IsA("BasePart") then sting.Position else nil
	local scale = character:GetScale()
	character:ScaleTo(1)
	if old then
		old:Destroy()
	end
	local visual = Instance.new("Model")
	visual.Name = VISUAL
	visual.Parent = character
	local rig = RIGS[wanted]
	local isRigged = rig ~= nil
		and buildRig(rig, visual, root, character:FindFirstChildOfClass("Humanoid"))
	if not isRigged then
		buildPlaceholder(visual, root)
	end
	character:SetAttribute("Look", if isRigged then wanted else "Placeholder")
	if isRigged then
		CollectionService:AddTag(character, Seedling.tag)
	else
		CollectionService:RemoveTag(character, Seedling.tag)
	end
	character:ScaleTo(scale)
	PlantModel.refreshVisible(character)
	if stingAt then
		PlantModel.setSting(character, true, stingAt)
	end
end

-- The attachment called `name` in the look (parts can share its name).
local function lookPoint(visual: Instance, name: string): Attachment?
	for _, item in visual:GetDescendants() do
		if item.Name == name and item:IsA("Attachment") then
			return item
		end
	end
	return nil
end

-- Shows a small coloured marker at the attachment of each loaded power up.
-- `ids` is the list of power up ids in the plant's slots.
function PlantModel.showPowerUps(character: Model, ids: { string })
	local visual = character:FindFirstChild(VISUAL)
	if visual == nil then
		return
	end
	for _, item in visual:GetChildren() do
		if item.Name == "PowerUpMarker" then
			item:Destroy()
		end
	end
	local scale = character:GetScale()
	local usedAt: { [string]: number } = {}
	for _, id in ids do
		local creature = PowerUps.creatures[id]
		local point = creature and lookPoint(visual, creature.showAt)
		if creature and point and point.Parent and point.Parent:IsA("BasePart") then
			local count = (usedAt[creature.showAt] or 0) + 1
			usedAt[creature.showAt] = count
			local marker = Util.part({
				Name = "PowerUpMarker",
				Shape = Enum.PartType.Ball,
				Size = Vector3.one * 0.7 * scale,
				Color = Util.colour(PowerUps.families[creature.family].colour),
				Material = Enum.Material.Neon,
				Anchored = false,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				Massless = true,
				CFrame = point.WorldCFrame * CFrame.new((count - 1) * 0.6 * scale, 0, 0),
				Parent = visual,
			})
			weldTo(marker, point.Parent)
		end
	end
end

local function setVisible(character: Model, transparency: number)
	character:SetAttribute("LookTransparency", transparency)
	PlantModel.refreshVisible(character)
end

-- Puts every part of the look at the see-through amount last set.
function PlantModel.refreshVisible(character: Model)
	local set = character:GetAttribute("LookTransparency")
	local transparency = if type(set) == "number" then set else 0
	local visual = character:FindFirstChild(VISUAL)
	local isRigged = PlantModel.isRigged(character)
	for _, part in character:GetDescendants() do
		if part:IsA("PointLight") and visual ~= nil and part:IsDescendantOf(visual) then
			-- It would give an unseen plant away.
			part.Enabled = transparency == 0
		elseif part:IsA("BasePart") and part:GetAttribute("KeepHidden") ~= true then
			local inVisual = visual ~= nil and part:IsDescendantOf(visual)
			local isRoot = part.Parent == character and isRootPart(part)
			if inVisual or isRoot then
				-- Models moved by bones have their own legs.
				part.Transparency = if isRoot and isRigged then HIDDEN else transparency
			end
		end
	end
end

-- Stick insect: nearly invisible.
function PlantModel.setInvisible(character: Model, on: boolean)
	setVisible(character, if on then INVISIBLE else 0)
	character:SetAttribute("Invisible", on)
	local root = character:FindFirstChild("HumanoidRootPart")
	local label = root and root:FindFirstChild("Label")
	if not on and label and label:IsA("BillboardGui") then
		label.Enabled = true
	end
end

-- Fully hidden (while the player watches their new tree grow).
function PlantModel.setHidden(character: Model, on: boolean)
	setVisible(character, if on then HIDDEN else 0)
	character:SetAttribute("Invisible", on)
	local root = character:FindFirstChild("HumanoidRootPart")
	local label = root and root:FindFirstChild("Label")
	if label and label:IsA("BillboardGui") then
		label.Enabled = not on
	end
end

-- A see-through ball round the plant (Config/PowerUpLooks.ball), replacing
-- the one of that name; with no colour it only goes.
local function setRoundBall(character: Model, name: string, colour: any?)
	local existing = character:FindFirstChild(name)
	if existing then
		existing:Destroy()
	end
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if colour == nil or root == nil then
		return
	end
	local look = PowerUpLooks.ball
	local scale = character:GetScale()
	local ball = Util.part({
		Name = name,
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * look.size * scale,
		Color = Util.colour(colour),
		Transparency = look.transparency,
		Material = Enum.Material.ForceField,
		Anchored = false,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Massless = true,
		CFrame = root.CFrame * CFrame.new(0, look.up * scale, 0),
		Parent = character,
	})
	weldTo(ball, root)
end

-- The Blowfish's ball.
function PlantModel.setBall(character: Model, on: boolean)
	local colour = PowerUps.families.SpecialMove.colour
	setRoundBall(character, "BlowfishBall", if on then colour else nil)
end

-- A defence's shield ball in the colour of `family`, or none.
function PlantModel.setShield(character: Model, family: string?)
	local colour = if family then PowerUps.families[family].colour else nil
	setRoundBall(character, "ShieldBall", colour)
end

-- Bee: a sting stuck in the plant's head, sticking out towards `from`
-- (where the attacker was), with a venom ball on the end
-- (Config/PowerUpLooks.sting).
function PlantModel.setSting(character: Model, on: boolean, from: Vector3?)
	for _, name in { "Sting", "StingBall" } do
		local existing = character:FindFirstChild(name, true)
		while existing do
			existing:Destroy()
			existing = character:FindFirstChild(name, true)
		end
	end
	if not on then
		return
	end
	local visual = character:FindFirstChild(VISUAL)
	local head = visual and visual:FindFirstChild("PlantHead") :: BasePart?
	if head == nil then
		return
	end
	local look = PowerUpLooks.sting
	local centre = head.Position
	local out = if from then Vector3.new(from.X - centre.X, 0, from.Z - centre.Z) else Vector3.zero
	out = if out.Magnitude > 0.01 then out.Unit else head.CFrame.LookVector
	-- Slightly upward, like it went in from a flying bee.
	out = (out + Vector3.yAxis * 0.3).Unit
	local surface = math.min(head.Size.X, head.Size.Z) / 2
	local base = centre + out * (surface - look.sunk)
	local tip = base + out * look.length
	local sting = Util.part({
		Name = "Sting",
		Size = Vector3.new(look.thickness, look.thickness, look.length),
		CFrame = CFrame.lookAt((base + tip) / 2, tip),
		Color = Util.colour(look.colour),
		Material = Enum.Material.SmoothPlastic,
		Anchored = false,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Massless = true,
		Parent = visual,
	})
	weldTo(sting, head)
	local ball = Util.part({
		Name = "StingBall",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * look.ballSize,
		Position = tip,
		Color = Util.colour(look.ballColour),
		Material = Enum.Material.Neon,
		Anchored = false,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Massless = true,
		Parent = visual,
	})
	weldTo(ball, head)
end

-- Name and level label above the plant.
-- Writes `text` above a plant. `size` is for a longer text: { width, height,
-- farStuds }.
function PlantModel.setLabel(character: Model, text: string, size: any?)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root == nil then
		return
	end
	local gui = root:FindFirstChild("Label") :: BillboardGui?
	if gui == nil then
		Util.label(root, text, 5)
		gui = root:FindFirstChild("Label") :: BillboardGui?
	end
	if gui then
		gui.StudsOffset = Vector3.new(0, 4.5 * character:GetScale(), 0)
		if size then
			gui.Size = UDim2.fromOffset(size.width, size.height)
			gui.MaxDistance = size.farStuds
		end
		local textLabel = gui:FindFirstChildOfClass("TextLabel")
		if textLabel then
			textLabel.Text = text
		end
	end
end

return PlantModel
