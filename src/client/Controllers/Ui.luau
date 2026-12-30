--[[
	Small helpers for building the HUD in code.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config.Boxes)
local Rules = require(ReplicatedStorage.Shared.Rules.Boxes)

local Ui = {}

function Ui.make(className: string, props: { [string]: any }, children: { Instance }?): any
	local item = Instance.new(className)
	for key, value in props do
		if key ~= "Parent" then
			(item :: any)[key] = value
		end
	end
	for _, child in children or {} do
		child.Parent = item
	end
	item.Parent = props.Parent
	return item
end

function Ui.corner(radius: UDim?): UICorner
	return Ui.make("UICorner", { CornerRadius = radius or UDim.new(0.5, 0) })
end

function Ui.stroke(colour: Color3, thickness: number): UIStroke
	return Ui.make("UIStroke", { Color = colour, Thickness = thickness })
end

function Ui.colour(rgb: { number }): Color3
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

-- Turns `item` into a raised box (Config/Boxes): its own background becomes the
-- see-through grey border, `border` wide, round a box of this colour. Returns
-- the frame that covers the box, to put things on.
function Ui.box(item: GuiObject, colour: { number }, border: number, corner: number): Frame
	item.BackgroundColor3 = Ui.colour(Config.borderColour)
	item.BackgroundTransparency = Config.borderTransparency
	item.BorderSizePixel = 0
	Ui.corner(UDim.new(0, corner + border)).Parent = item
	local rings = Rules.rings(Config.raise, colour)
	for index, ring in rings do
		local inset = border + index - 1
		Ui.make("Frame", {
			Name = "Ring",
			Position = UDim2.fromOffset(inset, inset),
			Size = UDim2.new(1, -2 * inset, 1, -2 * inset),
			-- The gradient gives the colour.
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
			ZIndex = index,
			Parent = item,
		}, {
			Ui.corner(UDim.new(0, math.max(corner - index + 1, 0))),
			Ui.make("UIGradient", {
				Rotation = 90,
				Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, Ui.colour(ring.top)),
					ColorSequenceKeypoint.new(0.5, Ui.colour(ring.middle)),
					ColorSequenceKeypoint.new(1, Ui.colour(ring.bottom)),
				}),
			}),
		})
	end
	return Ui.make("Frame", {
		Name = "Content",
		Position = UDim2.fromOffset(border, border),
		Size = UDim2.new(1, -2 * border, 1, -2 * border),
		BackgroundTransparency = 1,
		ZIndex = #rings + 1,
		Parent = item,
	})
end

return Ui
