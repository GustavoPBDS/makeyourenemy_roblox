-- Shared look of the interface: colors, fonts, icons and small builders.
-- Icons are emoji placeholders until real image assets exist.
local Theme = {
	Background = Color3.fromRGB(18, 16, 32),
	Panel = Color3.fromRGB(30, 27, 52),
	Card = Color3.fromRGB(44, 40, 74),
	Accent = Color3.fromRGB(255, 80, 130),
	Gold = Color3.fromRGB(255, 210, 90),
	Text = Color3.fromRGB(255, 255, 255),
	Muted = Color3.fromRGB(170, 165, 200),
	Disabled = Color3.fromRGB(85, 82, 105),

	Font = Enum.Font.GothamBold,
	TitleFont = Enum.Font.GothamBlack,

	InventoryIcon = "🎒",
	CoinIcon = "💰",
	LockIcon = "🔒",
	ElementIcons = { Fire = "🔥", Water = "💧", Wind = "🍃", Earth = "🗻", Light = "✨", Darkness = "🌙" },
	FamilyIcons = { HumanoidAgile = "⚡", HumanoidTitan = "🗿" },
}

function Theme.corner(parent: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
end

function Theme.stroke(parent: Instance, color: Color3, thickness: number): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Parent = parent
	return stroke
end

function Theme.padding(parent: Instance, pixels: number)
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, pixels)
	padding.PaddingBottom = UDim.new(0, pixels)
	padding.PaddingLeft = UDim.new(0, pixels)
	padding.PaddingRight = UDim.new(0, pixels)
	padding.Parent = parent
end

-- Scaled text label capped at MaxSize. props: Text, Size, Position, AnchorPoint,
-- Color, Font, MaxSize, XAlign (all optional).
function Theme.text(parent: Instance, props): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = props.Font or Theme.Font
	label.TextColor3 = props.Color or Theme.Text
	label.Text = props.Text or ""
	label.Size = props.Size or UDim2.fromScale(1, 1)
	label.Position = props.Position or UDim2.new()
	label.AnchorPoint = props.AnchorPoint or Vector2.zero
	label.TextXAlignment = props.XAlign or Enum.TextXAlignment.Center
	label.TextScaled = true
	label.TextWrapped = true

	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = props.MaxSize or 18
	limit.MinTextSize = 6
	limit.Parent = label

	label.Parent = parent
	return label
end

return Theme
