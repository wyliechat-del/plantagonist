--[[
	Moves and animates the flies' models (tagged FlyModel.tag): every
	frame each model part goes to its place from the fly's root part (which
	the server moves), with the wings flapping and the legs swinging as in
	the preview. Each fly has its own place in the loop (`FlyPhase`).
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FlyModel = require(ReplicatedStorage.Shared.Config.FlyModel)
local Motion = require(ReplicatedStorage.Shared.Rules.Motion)

local Flies = {}

-- Each move's hinge, from the body's middle, before scaling.
local hinges: { Vector3 } = {}
local axes: { Vector3 } = {}
for index, move in FlyModel.moves do
	local centre = FlyModel.bodyCentre
	hinges[index] =
		Vector3.new(move.hinge[1] - centre[1], move.hinge[2] - centre[2], move.hinge[3] - centre[3])
	axes[index] = Vector3.new(move.axis[1], move.axis[2], move.axis[3])
end

local function step(now: number)
	local parts, frames = {}, {}
	for _, root in CollectionService:GetTagged(FlyModel.tag) do
		if not root:IsA("BasePart") then
			continue
		end
		local scale = root:GetAttribute("FlyScale")
		local phase = root:GetAttribute("FlyPhase")
		if type(scale) ~= "number" then
			continue
		end
		local t = now + (if type(phase) == "number" then phase else 0)
		local turns = {}
		for index, move in FlyModel.moves do
			local hinge = hinges[index] * scale
			local angle =
				math.rad(Motion.flap(t, FlyModel.loopSeconds / move.cycles, move.from, move.to))
			turns[index] = CFrame.new(hinge)
				* CFrame.fromAxisAngle(axes[index], angle)
				* CFrame.new(-hinge)
		end
		local origin = root.CFrame
		for _, part in root:GetDescendants() do
			local rest = part:GetAttribute("RestOffset")
			if not part:IsA("BasePart") or typeof(rest) ~= "CFrame" then
				continue
			end
			local move = part:GetAttribute("FlyMove")
			local turn = if type(move) == "number" then turns[move] else nil
			table.insert(parts, part)
			table.insert(frames, if turn then origin * turn * rest else origin * rest)
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function Flies.start()
	RunService.RenderStepped:Connect(function()
		step(workspace:GetServerTimeNow())
	end)
end

return Flies
