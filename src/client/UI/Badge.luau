-- Small red counter on the corner of a button (or a red dot, with `dot`).
-- Display only: the number comes from Shared/Notifications.
local Theme = require(script.Parent.Theme)

local COLOR = Color3.fromRGB(225, 50, 50)
local SIZE = 20
local DOT_SIZE = 10
local MAX_SHOWN = 99

local Badge = {}

-- Returns setCount(n): n <= 0 hides it.
function Badge.attach(parent: GuiObject, dot: boolean?): (count: number) -> ()
	local size = if dot then DOT_SIZE else SIZE
	local label = Instance.new("TextLabel")
	label.Name = "Badge"
	label.AnchorPoint = Vector2.new(1, 0)
	label.Position = if dot then UDim2.new(1, -6, 0.5, -size / 2) else UDim2.new(1, 6, 0, -6)
	label.Size = UDim2.fromOffset(size, size)
	label.BackgroundColor3 = COLOR
	label.BorderSizePixel = 0
	label.Font = Theme.Font
	label.TextSize = 13
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = ""
	label.Visible = false
	label.ZIndex = parent.ZIndex + 2
	label.Parent = parent
	Theme.corner(label, size / 2)
	if not dot then
		Theme.stroke(label, Color3.new(1, 1, 1), 1)
	end

	return function(count: number)
		label.Visible = count > 0
		if not dot then
			label.Text = if count > MAX_SHOWN then `{MAX_SHOWN}+` else tostring(count)
			label.Size = UDim2.fromOffset(if count > 9 then size + 8 else size, size)
		end
	end
end

return Badge
