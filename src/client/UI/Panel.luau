-- Builders shared by the PROVISIONAL Phase 3 windows (potions, shop, daily
-- missions): a centered window that shrinks on small screens, labels, bars,
-- buttons, countdown text and a request gate that never asks the server
-- faster than its rate limit. Formatting only; no game rule lives here.
local Theme = require(script.Parent.Theme)

local Panel = {}

Panel.TEXT_SIZE = 14
Panel.SMALL_SIZE = 12
Panel.WINDOW_ZINDEX = 10
Panel.WARN_COLOR = Color3.fromRGB(255, 150, 40)
Panel.GOOD_COLOR = Color3.fromRGB(120, 220, 130)
Panel.INFO_COLOR = Color3.fromRGB(110, 190, 255)

-- Server Unix time (synced clock); countdowns use only limits the server sent.
function Panel.serverNow(): number
	return workspace:GetServerTimeNow()
end

-- 3725 -> "1:02:05"; 65 -> "1:05"; never negative.
function Panel.clock(seconds: number): string
	local total = math.max(0, math.floor(seconds))
	local hours, minutes, secs = total // 3600, (total % 3600) // 60, total % 60
	if hours > 0 then
		return string.format("%d:%02d:%02d", hours, minutes, secs)
	end
	return string.format("%d:%02d", minutes, secs)
end

function Panel.percent(value: number): string
	local scaled = value * 100
	return if math.abs(scaled - math.round(scaled)) < 0.05 then `{math.round(scaled)}%` else string.format("%.1f%%", scaled)
end

function Panel.label(parent: Instance, text: string, size: number, color: Color3?, order: number): TextLabel
	local item = Instance.new("TextLabel")
	item.BackgroundTransparency = 1
	item.Font = Theme.Font
	item.TextSize = size
	item.TextColor3 = color or Theme.Text
	item.TextXAlignment = Enum.TextXAlignment.Left
	item.TextYAlignment = Enum.TextYAlignment.Top
	item.TextWrapped = true
	item.Text = text
	item.AutomaticSize = Enum.AutomaticSize.Y
	item.Size = UDim2.new(1, 0, 0, size + 2)
	item.LayoutOrder = order
	item.Parent = parent
	return item
end

function Panel.bar(parent: Instance, fill: number, color: Color3, text: string, order: number): Frame
	local track = Instance.new("Frame")
	track.Name = "Bar"
	track.Size = UDim2.new(1, 0, 0, 14)
	track.BackgroundColor3 = Theme.Panel
	track.LayoutOrder = order
	track.Parent = parent
	Theme.corner(track, 6)
	local fillFrame = Instance.new("Frame")
	fillFrame.Size = UDim2.fromScale(math.clamp(fill, 0, 1), 1)
	fillFrame.BackgroundColor3 = color
	fillFrame.BorderSizePixel = 0
	fillFrame.Parent = track
	Theme.corner(fillFrame, 6)
	local caption = Instance.new("TextLabel")
	caption.BackgroundTransparency = 1
	caption.Size = UDim2.fromScale(1, 1)
	caption.Font = Theme.Font
	caption.TextSize = Panel.SMALL_SIZE - 1
	caption.TextColor3 = Theme.Text
	caption.Text = text
	caption.ZIndex = 2
	caption.Parent = track
	return track
end

-- A card: vertical list with padding and an optional colored border.
function Panel.card(parent: Instance, order: number, border: Color3?): Frame
	local frame = Instance.new("Frame")
	frame.BackgroundColor3 = Theme.Card
	frame.Size = UDim2.new(1, 0, 0, 0)
	frame.AutomaticSize = Enum.AutomaticSize.Y
	frame.LayoutOrder = order
	frame.Parent = parent
	Theme.corner(frame, 10)
	Theme.padding(frame, 8)
	if border then
		Theme.stroke(frame, border, 2)
	end
	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, 4)
	list.Parent = frame
	return frame
end

-- A line with a text on the left and buttons on the right.
-- Returns the row and its label; add buttons with Panel.button(row, ...).
function Panel.row(parent: Instance, text: string, color: Color3?, order: number, buttonsWidth: number): (Frame, TextLabel)
	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Size = UDim2.new(1, 0, 0, 28)
	row.LayoutOrder = order
	row.Parent = parent
	local text_ = Instance.new("TextLabel")
	text_.Name = "Text"
	text_.BackgroundTransparency = 1
	text_.Font = Theme.Font
	text_.TextSize = Panel.SMALL_SIZE + 1
	text_.TextColor3 = color or Theme.Text
	text_.TextXAlignment = Enum.TextXAlignment.Left
	text_.TextWrapped = true
	text_.Size = UDim2.new(1, -buttonsWidth - 6, 1, 0)
	text_.Text = text
	text_.Parent = row
	local buttons = Instance.new("Frame")
	buttons.Name = "Buttons"
	buttons.BackgroundTransparency = 1
	buttons.AnchorPoint = Vector2.new(1, 0)
	buttons.Position = UDim2.fromScale(1, 0)
	buttons.Size = UDim2.new(0, buttonsWidth, 1, 0)
	buttons.Parent = row
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Right
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, 4)
	list.Parent = buttons
	return row, text_
end

function Panel.button(row: Frame, text: string, width: number, enabled: boolean, onClick: () -> ()): TextButton
	local button = Instance.new("TextButton")
	button.Size = UDim2.fromOffset(width, 24)
	button.BackgroundColor3 = if enabled then Theme.Accent else Theme.Disabled
	button.AutoButtonColor = enabled
	button.Font = Theme.Font
	button.TextSize = Panel.SMALL_SIZE
	button.TextColor3 = Theme.Text
	button.Text = text
	button.Parent = row:FindFirstChild("Buttons") or row
	Theme.corner(button, 6)
	if enabled then
		button.Activated:Connect(onClick)
	end
	return button
end

-- `ask()` runs one at a time and never closer than `minGap` seconds; asks made
-- meanwhile collapse into one run afterwards. Returns the function to call.
function Panel.gate(minGap: number, ask: () -> ()): () -> ()
	local busy, again, last = false, false, -math.huge
	local run
	function run()
		if busy then
			again = true
			return
		end
		local wait = last + minGap - os.clock()
		if wait > 0 then
			busy = true
			task.delay(wait, function()
				busy = false
				run()
			end)
			return
		end
		busy, again, last = true, false, os.clock()
		ask()
		busy = false
		if again then
			again = false
			run()
		end
	end
	return run
end

-- A centered window. props: name, title, badge?, width, height.
-- Returns { root, badge, note, list, clear(), onClose(callback) }.
function Panel.window(gui: ScreenGui, props: { name: string, title: string, badge: string?, width: number, height: number })
	local panel = {}
	local root = Instance.new("Frame")
	root.Name = props.name
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Position = UDim2.fromScale(0.5, 0.5)
	root.Size = UDim2.fromOffset(props.width, props.height)
	root.BackgroundColor3 = Theme.Background
	root.Visible = false
	root.ZIndex = Panel.WINDOW_ZINDEX
	root.Parent = gui
	Theme.corner(root, 14)
	Theme.stroke(root, Theme.Card, 2)
	local fit = Instance.new("UIScale") -- shrinks on small screens
	fit.Parent = root
	local function updateScale()
		local size = gui.AbsoluteSize
		fit.Scale = math.max(0.3, math.min(1, (size.X - 16) / props.width, (size.Y - 16) / props.height))
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateScale)
	updateScale()

	local title = Theme.text(root, { Text = props.title, Position = UDim2.fromOffset(16, 10), Size = UDim2.new(1, -70, 0, 26), Font = Theme.TitleFont, MaxSize = 22, XAlign = Enum.TextXAlignment.Left })
	title.Name = "Title"

	local top = 40
	local badge = Instance.new("TextLabel")
	badge.Name = "TestBadge"
	badge.Position = UDim2.fromOffset(16, top)
	badge.Size = UDim2.new(1, -32, 0, 20)
	badge.BackgroundColor3 = Panel.WARN_COLOR
	badge.Font = Theme.TitleFont
	badge.TextSize = 12
	badge.TextColor3 = Theme.Background
	badge.Text = props.badge or ""
	badge.Visible = props.badge ~= nil
	badge.Parent = root
	Theme.corner(badge, 6)
	if props.badge then
		top += 24
	end

	local close = Instance.new("TextButton")
	close.Name = "Close"
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -10, 0, 10)
	close.Size = UDim2.fromOffset(30, 30)
	close.BackgroundColor3 = Theme.Card
	close.Font = Theme.Font
	close.TextSize = 16
	close.TextColor3 = Theme.Text
	close.Text = "X"
	close.Parent = root
	Theme.corner(close, 8)

	local note = Theme.text(root, { Position = UDim2.fromOffset(16, top), Size = UDim2.new(1, -32, 0, 18), Color = Theme.Muted, MaxSize = 13, XAlign = Enum.TextXAlignment.Left })
	note.Name = "Note"
	top += 22

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "List"
	scroll.Position = UDim2.fromOffset(12, top)
	scroll.Size = UDim2.new(1, -24, 1, -top - 12)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.CanvasSize = UDim2.new()
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Parent = root
	local scrollPadding = Instance.new("UIPadding")
	scrollPadding.PaddingRight = UDim.new(0, 10)
	scrollPadding.Parent = scroll
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 8)
	layout.Parent = scroll

	panel.root, panel.badge, panel.note, panel.list = root, badge, note, scroll
	function panel.clear()
		for _, child in scroll:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
	end
	local closeCallbacks = {}
	function panel.onClose(callback: () -> ())
		table.insert(closeCallbacks, callback)
	end
	close.Activated:Connect(function()
		for _, callback in closeCallbacks do
			callback()
		end
	end)
	return panel
end

return Panel
