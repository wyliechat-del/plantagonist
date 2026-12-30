--[[
	Draws the attack panel (Config/AttackPanel), a tree's panel in its place and
	the Roots message, and tells Controls what was pressed. Its green button
	takes the place of Roblox's own jump button on phones. What shows when is in
	Rules/AttackPanel.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config.AttackPanel)
local Art = require(ReplicatedStorage.Shared.Config.AttackPanelArt)
local PowerUpLooks = require(ReplicatedStorage.Shared.Config.PowerUpLooks)
local PowerUpsConfig = require(ReplicatedStorage.Shared.Config.PowerUps)
local Rules = require(ReplicatedStorage.Shared.Rules.AttackPanel)

local Remotes = require(ReplicatedStorage.Shared.Remotes)

local DeckHop = require(script.Parent.DeckHop)
local Ui = require(script.Parent.Ui)

local AttackPanel = {}

export type Presses = {
	slot: (number) -> (),
	root: () -> (),
	dropFruit: () -> (),
	respawn: () -> (),
}
export type View = {
	-- A plant's panel, a tree's, or neither.
	panel: "plant" | "tree" | "none",
	-- One entry for each slot that the plant has.
	attacks: { Rules.Attack },
	shields: { string },
	-- The chosen attack, waiting for a click.
	chosen: number?,
	-- Server times: Venom blocks the attacks until, and fruit can drop from.
	venomUntil: number,
	fruitAt: number,
	-- Whether to show the Roots message.
	roots: boolean,
}

local player = Players.LocalPlayer
local panel: Frame
local labels: { [string]: ImageLabel } = {}
local message: TextButton
local presses: Presses
local view: View = {
	panel = "none",
	attacks = {},
	shields = {},
	venomUntil = 0,
	fruitAt = 0,
	roots = false,
}
local chosenAt = 0
-- When you last pressed jump or Drop Fruit before it was ready, and Drop Fruit
-- when it was.
local jumpRefusedAt = -math.huge
local dropRefusedAt = -math.huge
local droppedAt = -math.huge
-- When each button last got a power up.
local gotAt: { [string]: number } = {}
-- The finger or mouse button that holds jump down, and Space.
local jumpInput: InputObject? = nil
local spaceDown = false
local jumpEndedAt = -math.huge
local changed = true

local function releaseJump()
	if jumpInput then
		jumpInput = nil
		jumpEndedAt = os.clock()
	end
end

-- The server sets JumpHeight to 0 while a plant can't jump: just after landing,
-- or held by a Strangle.
local function jumpReady(): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid == nil or humanoid.JumpHeight > 0
end

local function jumpPressed()
	if view.panel == "plant" and not jumpReady() then
		jumpRefusedAt = os.clock()
	end
end

-- Also what Space and the F key do. Too soon only flashes the button.
function AttackPanel.dropFruit()
	if view.panel ~= "tree" then
		return
	end
	if workspace:GetServerTimeNow() < view.fruitAt then
		dropRefusedAt = os.clock()
	else
		droppedAt = os.clock()
		presses.dropFruit()
	end
end

-- Also what the 1 key does. Returns false when there is no tree's panel.
function AttackPanel.respawn(): boolean
	if view.panel ~= "tree" then
		return false
	end
	presses.respawn()
	return true
end

local function plantLooks(now: number): ({ [string]: Rules.Look }, boolean)
	local ready = jumpReady()
	local glow = if not ready
		then 0
		elseif jumpInput or spaceDown then 1
		else Rules.fade(Config.pressFadeSeconds, now - jumpEndedAt)
	-- As the splash on the plant does (client AttackLooks).
	local splash = Rules.splash(
		PowerUpLooks.venom.stuck.fadeSeconds,
		view.venomUntil - workspace:GetServerTimeNow()
	)
	local refused = Rules.fade(Config.refusedSeconds, now - jumpRefusedAt)
	local flash: { [string]: number } = {}
	for button, at in gotAt do
		local share = Rules.fade(Config.flashSeconds, now - at)
		flash[button] = if share > 0 then share else nil
	end
	local looks = Rules.looks(Config, PowerUpsConfig, {
		attacks = view.attacks,
		shields = view.shields,
		chosen = view.chosen,
		pulse = Rules.pulse(Config.pulseSeconds, now - chosenAt),
		jump = glow,
		jumpReady = ready,
		jumpRefused = refused,
		splash = splash,
		flash = flash,
		keys = UserInputService.KeyboardEnabled,
	})
	local busy = view.chosen ~= nil or not ready or glow > 0 or splash > 0 or refused > 0
	return looks, busy or next(flash) ~= nil
end

local function treeLooks(now: number): ({ [string]: Rules.Look }, boolean)
	local ready = workspace:GetServerTimeNow() >= view.fruitAt
	local glow = Rules.fade(Config.pressFadeSeconds, now - droppedAt)
	local refused = Rules.fade(Config.refusedSeconds, now - dropRefusedAt)
	local looks = Rules.treeLooks(Config, {
		drop = glow,
		dropReady = ready,
		dropRefused = refused,
		keys = UserInputService.KeyboardEnabled,
	})
	return looks, not ready or glow > 0 or refused > 0
end

local function paint(label: ImageLabel, look: Rules.Look?)
	label.Visible = look ~= nil
	if look then
		label.ImageColor3 = Ui.colour(look.colour)
		label.ImageTransparency = look.transparency
	end
end

-- Whether something moved in the last frame, so this one must be drawn too.
local moving = false

local function draw()
	if view.panel == "none" then
		return
	end
	-- Jump can stop being ready, or be pressed, at any moment.
	local busy = view.panel == "plant" and (jumpInput ~= nil or spaceDown or not jumpReady())
	if not (changed or moving or busy) then
		return
	end
	changed = false
	local looks
	if view.panel == "tree" then
		looks, moving = treeLooks(os.clock())
	else
		looks, moving = plantLooks(os.clock())
	end
	for name, label in labels do
		paint(label, looks[name])
	end
end

function AttackPanel.show(now: View)
	if now.panel ~= "plant" then
		releaseJump()
	end
	if now.chosen ~= view.chosen then
		chosenAt = os.clock()
	end
	view = now
	panel.Visible = view.panel ~= "none"
	message.Visible = view.roots
	changed = true
end

local function buildPiece(name: string, piece: { number }, size: { number }, parent: Instance): any
	return Ui.make("ImageLabel", {
		Name = name,
		BackgroundTransparency = 1,
		Image = Config.sheets[piece[1]],
		ImageRectOffset = Vector2.new(piece[2], piece[3]),
		ImageRectSize = Vector2.new(piece[4], piece[5]),
		Position = UDim2.fromScale(piece[6] / size[1], piece[7] / size[2]),
		Size = UDim2.fromScale(piece[8] / size[1], piece[9] / size[2]),
		Rotation = piece[10] or 0,
		ZIndex = Rules.layer(name),
		Visible = false,
		Parent = parent,
	})
end

-- Bottom middle: white letters on a raised orange box.
local function buildMessage(gui: ScreenGui)
	local art = Art.message
	message = Ui.make("TextButton", {
		Name = "PutDownRoots",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -Config.messageMargin),
		Size = UDim2.fromOffset(
			Config.messageWidth + 2 * Config.messageBorder,
			Config.messageWidth * art.size[2] / art.size[1] + 2 * Config.messageBorder
		),
		Text = "",
		AutoButtonColor = false,
		Visible = false,
		Parent = gui,
	})
	local content = Ui.box(message, Config.rootsColour, Config.messageBorder, Config.messageCorner)
	local looks = Rules.messageLooks(Config)
	for name, look in looks do
		paint(buildPiece(name, art.pieces[name], art.size, content), look)
	end
	message.Activated:Connect(function()
		presses.root()
	end)
end

-- Presses land on invisible strips along the curve, so they don't also bite.
local function buildStrips()
	local width, height = Art.size[1], Art.size[2]
	for _, strip in Rules.strips(Config, Art) do
		local button = Ui.make("TextButton", {
			Name = "Press",
			BackgroundTransparency = 1,
			Text = "",
			AutoButtonColor = false,
			Selectable = false,
			Position = UDim2.fromScale(strip.x / width, strip.y / height),
			Size = UDim2.fromScale(strip.width / width, strip.height / height),
			ZIndex = 20,
			Parent = panel,
		})
		button.InputBegan:Connect(function(input: InputObject)
			local isPress = input.UserInputType == Enum.UserInputType.Touch
				or input.UserInputType == Enum.UserInputType.MouseButton1
			-- A finger that slides on from elsewhere isn't a press.
			if not isPress or input.UserInputState ~= Enum.UserInputState.Begin then
				return
			end
			local at = (Vector2.new(input.Position.X, input.Position.Y) - panel.AbsolutePosition)
				/ panel.AbsoluteSize
			-- The strip it is on is sure, whatever the top bar does to Y.
			local y = math.clamp(at.Y * height, strip.y, strip.y + strip.height)
			local buttons = if view.panel == "tree" then Rules.treeButtons else Rules.buttons
			local name = Rules.buttonAt(Config, Art, buttons, at.X * width, y)
			if name == "Jump" then
				if jumpInput == nil then
					jumpInput = input
					jumpPressed()
					DeckHop.jump()
				end
			elseif name == "Drop" then
				AttackPanel.dropFruit()
			elseif name == "Respawn" then
				AttackPanel.respawn()
			elseif name then
				presses.slot(tonumber(string.sub(name, -1)) :: number)
			end
		end)
	end
end

-- Roblox makes its jump button when the first touch control starts, and
-- shows it again after every respawn.
local function hideRobloxJump(item: Instance)
	if item.Name ~= "JumpButton" or not item:IsA("GuiButton") then
		return
	end
	item.Visible = false
	item:GetPropertyChangedSignal("Visible"):Connect(function()
		if item.Visible then
			item.Visible = false
		end
	end)
end

function AttackPanel.start(gui: ScreenGui, onPress: Presses)
	presses = onPress
	panel = Ui.make("Frame", {
		Name = "AttackPanel",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -Config.margin, 1, -Config.margin),
		Size = UDim2.fromOffset(Config.size, Config.size),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	for name, piece in Art.pieces do
		labels[name] = buildPiece(name, piece, Art.size, panel)
	end
	buildStrips()
	buildMessage(gui)

	if table.find(Config.sheets, "") then
		warn("[AttackPanel] the pictures' ids are missing in Config/AttackPanel")
	else
		local playerGui = player:WaitForChild("PlayerGui")
		playerGui.DescendantAdded:Connect(hideRobloxJump)
		for _, item in playerGui:GetDescendants() do
			hideRobloxJump(item)
		end
	end

	UserInputService.InputBegan:Connect(function(input)
		-- Roblox's own jump takes Space first, so it always counts as used.
		if input.KeyCode == Enum.KeyCode.Space and UserInputService:GetFocusedTextBox() == nil then
			if view.panel == "tree" then
				AttackPanel.dropFruit()
				return
			end
			spaceDown = true
			jumpPressed()
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Space and spaceDown then
			spaceDown = false
			jumpEndedAt = os.clock()
		end
		local held = jumpInput
		if
			held
			and (
				input == held
				or (
					held.UserInputType == Enum.UserInputType.MouseButton1
					and input.UserInputType == Enum.UserInputType.MouseButton1
				)
			)
		then
			releaseJump()
		end
	end)
	local function letGo()
		spaceDown = false
		releaseJump()
	end
	GuiService.MenuOpened:Connect(letGo)
	UserInputService.WindowFocusReleased:Connect(letGo)
	UserInputService:GetPropertyChangedSignal("KeyboardEnabled"):Connect(function()
		changed = true
	end)

	-- Just after Roblox's controls, which set Jump every frame too.
	RunService:BindToRenderStep("AttackPanelJump", Enum.RenderPriority.Input.Value + 1, function()
		if jumpInput and player:GetAttribute("HeldLocal") ~= true then
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if humanoid then
				humanoid.Jump = true
			end
		end
	end)
	Remotes.event("Effect").OnClientEvent:Connect(function(kind, data)
		if kind == "gotPowerUp" and type(data) == "table" and type(data.button) == "string" then
			gotAt[data.button] = os.clock()
			changed = true
		end
	end)
	RunService.RenderStepped:Connect(draw)
end

return AttackPanel
