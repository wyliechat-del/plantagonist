--[[
	Snake tongues and chameleon tendrils (Config/PowerUpLooks.strands).
	The server flies an unseen shot tagged PowerUpLooks.strandTag, with its
	kind in `StrandKind` and the plant that fired it in its `Owner` value.
	This screen draws the strands from that plant's mouth, as this screen
	shows it, to the shot every frame, so they stay on a moving plant, and
	pulls them back into the mouth when the shot ends.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local PowerUpLooks = require(ReplicatedStorage.Shared.Config.PowerUpLooks)

local Strands = {}

type Drawn = {
	owner: Model,
	look: any,
	parts: { BasePart },
	fork: { BasePart },
	tip: Vector3,
	endedAt: number?,
}

local drawn: { [Instance]: Drawn } = {}

local function piece(name: string, colour: Color3): BasePart
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Color = colour
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Size = Vector3.one * 0.1
	part.Transparency = 1
	part.Parent = workspace.CurrentCamera
	return part
end

local function mouthOf(owner: Model): Vector3?
	local root = owner:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root == nil then
		return nil
	end
	return root.Position + Vector3.new(0, 2 * owner:GetScale(), 0)
end

local function draw(item: Drawn, tip: Vector3)
	local look = item.look
	local mouth = mouthOf(item.owner)
	local along = if mouth then tip - mouth else Vector3.zero
	local hidden = mouth == nil or along.Magnitude < 0.05
	local forward = if hidden then Vector3.zAxis else along.Unit
	local right = forward:Cross(Vector3.yAxis)
	right = if right.Magnitude > 0.01 then right.Unit else Vector3.xAxis
	local scale = item.owner:GetScale()
	local count = #item.parts
	for i, part in item.parts do
		if hidden or mouth == nil then
			part.Transparency = 1
			continue
		end
		local side = (i - (count + 1) / 2) * look.spread * scale
		local from = mouth + right * side
		local to = tip + right * side * 0.3
		local length = (to - from).Magnitude
		if length < 0.05 then
			part.Transparency = 1
			continue
		end
		part.Transparency = 0
		part.Size = Vector3.new(look.thickness, look.thickness, length)
		part.CFrame = CFrame.lookAt((from + to) / 2, to)
	end
	for i, part in item.fork do
		if hidden then
			part.Transparency = 1
			continue
		end
		part.Transparency = 0
		part.Size = Vector3.new(look.thickness * 0.7, look.thickness * 0.7, look.forkLength)
		part.CFrame = CFrame.lookAt(tip, tip + forward)
			* CFrame.Angles(0, math.rad(if i == 1 then 25 else -25), 0)
			* CFrame.new(0, 0, -look.forkLength / 2)
	end
end

local function remove(shot: Instance, item: Drawn)
	for _, part in item.parts do
		part:Destroy()
	end
	for _, part in item.fork do
		part:Destroy()
	end
	drawn[shot] = nil
end

local function start(shot: Instance)
	if drawn[shot] or not shot:IsA("BasePart") then
		return
	end
	local look = PowerUpLooks.strands[shot:GetAttribute("StrandKind") :: any]
	local ownerValue = shot:FindFirstChild("Owner")
	local owner = if ownerValue and ownerValue:IsA("ObjectValue") then ownerValue.Value else nil
	if look == nil or owner == nil or not owner:IsA("Model") then
		return
	end
	local colour = Color3.fromRGB(look.colour[1], look.colour[2], look.colour[3])
	local item: Drawn = { owner = owner, look = look, parts = {}, fork = {}, tip = shot.Position }
	for _ = 1, look.count do
		table.insert(item.parts, piece("Strand", colour))
	end
	if look.forkLength > 0 then
		for _ = 1, 2 do
			table.insert(item.fork, piece("StrandFork", colour))
		end
	end
	drawn[shot] = item
end

local function step()
	-- New shots (and any whose Owner value arrived late).
	for _, shot in CollectionService:GetTagged(PowerUpLooks.strandTag) do
		start(shot)
	end
	local now = os.clock()
	for shot, item in drawn do
		if item.endedAt == nil and shot.Parent ~= nil and shot:IsA("BasePart") then
			item.tip = shot.Position
			draw(item, item.tip)
			continue
		end
		-- The shot ended: pull back into the mouth.
		item.endedAt = item.endedAt or now
		local share = (now - item.endedAt) / PowerUpLooks.retractSeconds
		local mouth = mouthOf(item.owner)
		if share >= 1 or mouth == nil or item.owner.Parent == nil then
			remove(shot, item)
		else
			draw(item, mouth + (item.tip - mouth) * (1 - share))
		end
	end
end

function Strands.start()
	RunService.RenderStepped:Connect(step)
end

return Strands
