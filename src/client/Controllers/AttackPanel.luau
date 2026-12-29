--[[
	Draws the attack panel (Config/AttackPanel) and tells Controls which attack
	button was pressed. Its green button takes the place of Roblox's own jump
	button on phones. What shows when is in Rules/AttackPanel.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config.AttackPanel)
local Art = require(ReplicatedStorage.Shared.Config.AttackPanelArt)
local PowerUpsConfig = require(ReplicatedStorage.Shared.Config.PowerUps)
local Rules = require(ReplicatedStorage.Shared.Rules.AttackPanel)

local DeckHop = require(script.Parent.DeckHop)
local Ui = require(script.Parent.Ui)

local AttackPanel = {}

local player = Players.LocalPlayer
local panel: Frame
local labels: { [string]: ImageLabel } = {}
local attacks: { Rules.Attack } = {}
local shields: { string } = {}
local chosen: number? = nil
local chosenAt = 0
local splash = false
-- Since when you can't jump: just after landing, or held by a Strangle.
local jumpOffAt: number? = nil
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

-- The server sets JumpHeight to 0 while a plant can't jump.
local function watchJump()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.JumpHeight <= 0 then
		jumpOffAt = jumpOffAt or os.clock()
	elseif jumpOffAt then
		jumpOffAt = nil
		changed = true
	end
end

local function jumpGlow(): number
	if jumpOffAt then
		return 0
	end
	if jumpInput or spaceDown then
		return 1
	end
	return math.clamp(1 - (os.clock() - jumpEndedAt) / Config.jumpFadeSeconds, 0, 1)
end

local wasGlowing = false

local function draw()
	watchJump()
	local glow = jumpGlow()
	if not (changed or chosen or jumpOffAt or glow > 0 or wasGlowing) then
		return
	end
	changed = false
	wasGlowing = glow > 0
	local looks = Rules.looks(Config, PowerUpsConfig, {
		attacks = attacks,
		shields = shields,
		chosen = chosen,
		pulse = Rules.pulse(Config.pulseSeconds, os.clock() - chosenAt),
		jump = glow,
		jumpOff = if jumpOffAt
			then Rules.pulse(Config.jumpFlashSeconds, os.clock() - jumpOffAt)
			else 0,
		splash = splash,
		keys = UserInputService.KeyboardEnabled,
	})
	for name, label in labels do
		local look = looks[name]
		label.Visible = look ~= nil
		if look then
			label.ImageColor3 = Ui.colour(look.colour)
			label.ImageTransparency = look.transparency
		end
	end
end

-- Shows these slots: one entry for each that the plant has. `now` is the
-- chosen attack, waiting for a click; `nowSplash` is while Venom blocks them.
function AttackPanel.show(
	visible: boolean,
	nowAttacks: { Rules.Attack },
	nowShields: { string },
	now: number?,
	nowSplash: boolean
)
	if not visible then
		releaseJump()
	end
	panel.Visible = visible
	if now ~= chosen then
		chosen = now
		chosenAt = os.clock()
	end
	attacks, shields, splash = nowAttacks, nowShields, nowSplash
	changed = true
end

local function buildPieces()
	local width, height = Art.size[1], Art.size[2]
	for name, piece in Art.pieces do
		labels[name] = Ui.make("ImageLabel", {
			Name = name,
			BackgroundTransparency = 1,
			Image = Config.sheets[piece[1]],
			ImageRectOffset = Vector2.new(piece[2], piece[3]),
			ImageRectSize = Vector2.new(piece[4], piece[5]),
			Position = UDim2.fromScale(piece[6] / width, piece[7] / height),
			Size = UDim2.fromScale(piece[8] / width, piece[9] / height),
			ZIndex = Rules.layer(name),
			Visible = false,
			Parent = panel,
		})
	end
end

-- Presses land on invisible strips along the curve, so they don't also bite.
local function buildStrips(pressSlot: (number) -> ())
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
			local name = Rules.buttonAt(Config, Art, at.X * width, y)
			if name == "Jump" then
				if jumpInput == nil then
					jumpInput = input
					DeckHop.jump()
				end
			elseif name then
				pressSlot(tonumber(string.sub(name, -1)) :: number)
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

function AttackPanel.start(gui: ScreenGui, pressSlot: (number) -> ())
	panel = Ui.make("Frame", {
		Name = "AttackPanel",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -Config.margin, 1, -Config.margin),
		Size = UDim2.fromOffset(Config.size, Config.size),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	buildPieces()
	buildStrips(pressSlot)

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
			spaceDown = true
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
	RunService.RenderStepped:Connect(draw)
end

return AttackPanel
