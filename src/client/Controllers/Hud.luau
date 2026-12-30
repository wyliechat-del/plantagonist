--[[
	The HUD: the tree ring stat bar (level name, rings, progress to the next
	level) and pop-up messages.
	Values come from attributes the server sets on the local Player.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")

local Boxes = require(ReplicatedStorage.Shared.Config.Boxes)
local Controls = require(ReplicatedStorage.Shared.Config.Controls)
local Deciduodocus = require(ReplicatedStorage.Shared.Config.Deciduodocus)
local Levels = require(ReplicatedStorage.Shared.Config.Levels)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local Ui = require(script.Parent.Ui)

local Hud = {}

local MESSAGE = Boxes.message

local player = Players.LocalPlayer
local gui: ScreenGui
local ringHolder: Frame
local levelLabel: TextLabel
local fill: Frame
local fertiliserBadge: TextLabel
local messages: Frame
local nextOrder = 0

function Hud.gui(): ScreenGui
	return gui
end

-- Concentric circles, one per level, like the rings of a tree.
local function drawRings(level: number)
	ringHolder:ClearAllChildren()
	for ring = level, 1, -1 do
		local share = ring / #Levels.list
		Ui.make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(share, share),
			BackgroundColor3 = if ring % 2 == 0
				then Color3.fromRGB(200, 150, 90)
				else Color3.fromRGB(160, 110, 60),
			Parent = ringHolder,
		}, { Ui.corner() })
	end
end

local function refresh()
	local rings = player:GetAttribute("Rings") or 0
	local level = player:GetAttribute("Level") or 1
	local name = player:GetAttribute("LevelName") or Levels.list[1].name
	local low = Levels.list[level].minRings
	local nextInfo = Levels.list[level + 1]
	local high = if nextInfo then nextInfo.minRings else Levels.rootRings
	local share = math.clamp((rings - low) / math.max(high - low, 1), 0, 1)
	if typeof(player:GetAttribute("WatchTree")) == "Vector3" then
		levelLabel.Text = `{Deciduodocus.name}  ·  {rings} rings`
	elseif rings >= Levels.rootRings then
		levelLabel.Text = `{name}  ·  {rings} rings  ·  Ready to take root!`
	else
		levelLabel.Text = `Lv {level} {name}  ·  {rings} rings`
	end
	fill.Size = UDim2.fromScale(share, 1)
	drawRings(level)
	fertiliserBadge.Visible = player:GetAttribute("Fertilised") == true
end

-- How big `text` is written in a message, and how wide it then is.
local function measure(text: string, font: Font): (number, number)
	local params = Instance.new("GetTextBoundsParams")
	params.Text = text
	params.Font = font
	params.Size = MESSAGE.textSize
	-- Never so long that it wraps.
	params.Width = MESSAGE.maxText * 10
	local ok, bounds = pcall(TextService.GetTextBoundsAsync, TextService, params)
	-- It only fails when the font can't load; then leave enough room.
	local width = if ok then bounds.X else MESSAGE.maxText
	local share = math.min(1, MESSAGE.maxText / math.max(width, 1))
	return math.floor(MESSAGE.textSize * share), math.ceil(width * share)
end

local function showMessage(text: string, colour: { number }, order: number)
	local font = Font.new(MESSAGE.font, Enum.FontWeight.Bold)
	local textSize, textWidth = measure(text, font)
	local box = Ui.make("Frame", {
		Name = "Message",
		Size = UDim2.fromOffset(
			textWidth + 2 * (MESSAGE.pad + MESSAGE.border),
			MESSAGE.height + 2 * MESSAGE.border
		),
		LayoutOrder = order,
		Parent = messages,
	})
	local content = Ui.box(box, colour, MESSAGE.border, MESSAGE.corner)
	Ui.make("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = text,
		TextSize = textSize,
		FontFace = font,
		TextColor3 = Ui.colour(MESSAGE.textColour),
		Parent = content,
	})
	task.delay(Controls.messageSeconds, function()
		local info = TweenInfo.new(MESSAGE.fadeSeconds)
		local parts = box:GetDescendants()
		table.insert(parts, box)
		for _, part in parts do
			if part:IsA("TextLabel") then
				TweenService:Create(part, info, { TextTransparency = 1 }):Play()
			elseif part:IsA("Frame") then
				TweenService:Create(part, info, { BackgroundTransparency = 1 }):Play()
			end
		end
		task.wait(MESSAGE.fadeSeconds)
		box:Destroy()
	end)
	local shown = {}
	for _, child in messages:GetChildren() do
		if child:IsA("Frame") then
			table.insert(shown, child)
		end
	end
	table.sort(shown, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)
	for index = 1, #shown - MESSAGE.most do
		shown[index]:Destroy()
	end
end

-- Shows a short message near the top of the screen, in capitals like the
-- panel's words.
function Hud.message(text: string, kind: string?)
	nextOrder += 1
	-- Measuring the text can wait for the font.
	local colour = MESSAGE.colourBy[kind or ""] or MESSAGE.colour
	task.spawn(showMessage, string.upper(text), colour, nextOrder)
end

local function updateScale(scale: UIScale)
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	local size = camera.ViewportSize
	local short = math.min(size.X, size.Y)
	scale.Scale = math.clamp(short / Controls.referenceShortSide, 0.75, Controls.maxUiScale)
end

function Hud.start()
	gui = Ui.make("ScreenGui", {
		Name = "PlantagonistHud",
		ResetOnSpawn = false,
		-- Full screen, so the flash covers everything.
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = player:WaitForChild("PlayerGui"),
	})
	local scale = Ui.make("UIScale", { Parent = gui })
	updateScale(scale)
	local camera = workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			updateScale(scale)
		end)
	end

	local bar = Ui.make("Frame", {
		Name = "TreeRingBar",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.fromOffset(300, 44),
		BackgroundColor3 = Color3.fromRGB(60, 40, 25),
		BackgroundTransparency = 0.2,
		Parent = gui,
	}, { Ui.corner(UDim.new(0, 12)) })
	local ringIcon = Ui.make("Frame", {
		Position = UDim2.fromOffset(4, 4),
		Size = UDim2.fromOffset(36, 36),
		BackgroundColor3 = Color3.fromRGB(230, 190, 130),
		Parent = bar,
	}, { Ui.corner() })
	ringHolder = Ui.make("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = ringIcon,
	})
	levelLabel = Ui.make("TextLabel", {
		Position = UDim2.fromOffset(46, 3),
		Size = UDim2.new(1, -52, 0, 22),
		BackgroundTransparency = 1,
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = Enum.Font.GothamBold,
		TextColor3 = Color3.new(1, 1, 1),
		Text = "",
		Parent = bar,
	})
	local track = Ui.make("Frame", {
		Position = UDim2.fromOffset(46, 28),
		Size = UDim2.new(1, -56, 0, 10),
		BackgroundColor3 = Color3.fromRGB(30, 20, 10),
		Parent = bar,
	}, { Ui.corner() })
	fill = Ui.make("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Color3.fromRGB(120, 210, 90),
		Parent = track,
	}, { Ui.corner() })
	fertiliserBadge = Ui.make("TextLabel", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(1, 6, 0.5, 0),
		Size = UDim2.fromOffset(90, 22),
		BackgroundColor3 = Color3.fromRGB(110, 75, 40),
		Text = "Fertilized",
		TextScaled = true,
		Font = Enum.Font.GothamBold,
		TextColor3 = Color3.fromRGB(255, 230, 150),
		Visible = false,
		Parent = bar,
	}, { Ui.corner(UDim.new(0, 8)) })

	messages = Ui.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 62),
		Size = UDim2.fromOffset(420, 120),
		BackgroundTransparency = 1,
		Parent = gui,
	}, {
		Ui.make("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, MESSAGE.gap),
		}),
	})

	for _, name in { "Rings", "Level", "LevelName", "Fertilised", "WatchTree" } do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
	refresh()

	Remotes.event("Notify").OnClientEvent:Connect(function(text, kind)
		if type(text) == "string" then
			Hud.message(text, if type(kind) == "string" then kind else nil)
		end
	end)
end

return Hud
