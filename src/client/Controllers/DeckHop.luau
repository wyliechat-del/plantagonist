--[[
	Up the forest's climbing platforms in one jump each (build 38,
	Map.Forest.deckHop). A jump near the next deck, facing it, carries this
	player's plant up onto it; from the ground by the climbing rocks, onto the
	rocks, and from there onto the low deck. Any other jump is a normal one, so plants can still jump off.
	The player's own client moves the plant, as for the vine pull.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Map = require(ReplicatedStorage.Shared.Config.Map)
local Plants = require(ReplicatedStorage.Shared.Config.Plants)
local MapRules = require(ReplicatedStorage.Shared.Rules.Map)

local DeckHop = {}

local player = Players.LocalPlayer
local hop = Map.Forest.deckHop
local layout = MapRules.forestLayout(Map)
local hopping = false
local readyAt = 0

local function carry(character: Model, root: BasePart, humanoid: Humanoid, landing: Vector3)
	hopping = true
	local start = root.Position
	local from, to = { start.X, start.Y, start.Z }, { landing.X, landing.Y, landing.Z }
	local seconds = math.max(hop.seconds, (landing - start).Magnitude / hop.speed)
	-- Through the decks and rocks on the way.
	local groups = {}
	for _, item in character:GetDescendants() do
		if item:IsA("BasePart") then
			groups[item] = item.CollisionGroup
			item.CollisionGroup = Map.Forest.tallTree.pullGroup
		end
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = "DeckHop"
	attachment.Parent = root
	local mover = Instance.new("LinearVelocity")
	mover.Name = "DeckHop"
	mover.Attachment0 = attachment
	mover.RelativeTo = Enum.ActuatorRelativeTo.World
	mover.MaxForce = math.huge
	mover.VectorVelocity = Vector3.zero
	mover.Parent = root
	humanoid:ChangeState(Enum.HumanoidStateType.Freefall)

	local began = os.clock()
	local connection
	connection = RunService.Heartbeat:Connect(function(dt)
		local t = os.clock() - began
		local gone = root.Parent == nil or humanoid.Health <= 0 or root.Anchored
		if not gone and t < seconds then
			local x, y, z = MapRules.deckHopAt(from, to, hop.lift, t / seconds)
			local nx, ny, nz = MapRules.deckHopAt(from, to, hop.lift, (t + dt) / seconds)
			local here = Vector3.new(x, y, z)
			mover.VectorVelocity = (Vector3.new(nx, ny, nz) - here) / math.max(dt, 1 / 240)
				+ (here - root.Position) * hop.follow
			return
		end
		connection:Disconnect()
		mover:Destroy()
		attachment:Destroy()
		if not gone then
			character:PivotTo(character:GetPivot() + (landing - root.Position))
			root.AssemblyLinearVelocity = Vector3.zero
		end
		for item, group in groups do
			if item.Parent then
				item.CollisionGroup = group
			end
		end
		readyAt = os.clock() + hop.waitSeconds
		hopping = false
	end)
end

-- Also called by the attack panel's jump button.
function DeckHop.jump()
	if hopping or os.clock() < readyAt then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if character == nil or root == nil or humanoid == nil or humanoid.Health <= 0 then
		return
	end
	if
		root.Anchored
		or root:FindFirstChild("VinePull")
		or humanoid.WalkSpeed <= 0
		or humanoid.FloorMaterial == Enum.Material.Air
		or player:GetAttribute("HeldLocal") == true
		or player:GetAttribute("FlyingLocal") == true
	then
		return
	end
	local level = player:GetAttribute("Level")
	local scale = Plants.scaleByLevel[if type(level) == "number" then level else 1]
	if scale == nil then
		return
	end
	local at, look = root.Position, root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.01 then
		return
	end
	flat = flat.Unit
	local rootLift = Plants.rootHeight * scale
	local spot = MapRules.deckHop(
		Map,
		layout,
		at.X,
		at.Y - rootLift,
		at.Z,
		flat.X,
		flat.Z,
		Plants.radiusAtScale1 * scale
	)
	if spot then
		carry(character, root, humanoid, Vector3.new(spot[1], spot[2] + rootLift, spot[3]))
	end
end

function DeckHop.start()
	UserInputService.JumpRequest:Connect(DeckHop.jump)
end

return DeckHop
