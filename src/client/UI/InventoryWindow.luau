-- Inventory + boss creator window (opened from the HUD button).
-- Owns only UI state (selected items/body). Owned items are pushed in with
-- addItem; creating a boss is delegated to callbacks.onCreate(familyId, itemIds).
-- Built once and shown/hidden, so opening and closing creates no new connections.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local GameConfig = require(Config:WaitForChild("GameConfig"))
local Items = require(Config:WaitForChild("Items"))
local Elements = require(Config:WaitForChild("Elements"))
local Rarities = require(Config:WaitForChild("Rarities"))
local BodyFamilies = require(Config:WaitForChild("BodyFamilies"))
local Theme = require(script.Parent.Theme)

local MIN_ITEMS = GameConfig.Boss.MinItems
local MAX_ITEMS = GameConfig.Boss.MaxItems

local OVERLAY_ZINDEX = 10
local OVERLAY_DIM = 0.45 -- overlay transparency when open
local OPEN_TIME = 0.18
local CLOSED_SCALE = 0.9
local MAX_WINDOW_SIZE = Vector2.new(740, 500)
local HEADER_HEIGHT = 36
local GAP = 8
local ITEMS_WIDTH = 0.62 -- share of the window used by the item grid
local CARD_MIN_WIDTH = 104
local CARD_HEIGHT = 118
local FAMILY_ROW_Y = 22
local FAMILY_ROW_HEIGHT = 56
local CREATE_HEIGHT = 48

local InventoryWindow = {}

local function getDefaultFamily(): string
	local default = BodyFamilies[GameConfig.DefaultFamily]
	if default and default.unlocked then
		return GameConfig.DefaultFamily
	end
	for familyId, family in BodyFamilies do
		if family.unlocked then
			return familyId
		end
	end
	return GameConfig.DefaultFamily
end

function InventoryWindow.new(gui: ScreenGui, callbacks)
	local self = {}
	local selected: { string } = {}
	local familyId = getDefaultFamily()
	local itemStrokes: { [string]: UIStroke } = {}
	local familyStrokes: { [string]: UIStroke } = {}
	local busy = false
	local summonEnabled = false -- true only while this player holds the arena reservation
	local opened = false
	local animationToken = 0

	-- Dimmed backdrop: blocks game clicks while open; tapping it closes the window.
	local overlay = Instance.new("TextButton")
	overlay.Name = "InventoryOverlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Color3.new(0, 0, 0)
	overlay.BackgroundTransparency = 1
	overlay.AutoButtonColor = false
	overlay.Text = ""
	overlay.Visible = false
	overlay.ZIndex = OVERLAY_ZINDEX
	overlay.Parent = gui

	local window = Instance.new("Frame")
	window.Name = "Window"
	window.Active = true -- clicks on the window do not reach the backdrop/game
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	window.Position = UDim2.fromScale(0.5, 0.5)
	window.Size = UDim2.fromScale(0.94, 0.9)
	window.BackgroundColor3 = Theme.Panel
	window.Parent = overlay
	Theme.corner(window, 18)
	Theme.padding(window, 14)
	Theme.stroke(window, Theme.Accent, 2).Transparency = 0.4
	local sizeLimit = Instance.new("UISizeConstraint")
	sizeLimit.MaxSize = MAX_WINDOW_SIZE
	sizeLimit.Parent = window
	local scale = Instance.new("UIScale")
	scale.Scale = CLOSED_SCALE
	scale.Parent = window

	-- Header -------------------------------------------------------------------
	Theme.text(window, {
		Text = "CREATE YOUR ENEMY",
		Font = Theme.TitleFont,
		Size = UDim2.new(1, -HEADER_HEIGHT - GAP, 0, HEADER_HEIGHT),
		MaxSize = 24,
		XAlign = Enum.TextXAlignment.Left,
	})

	local closeButton = Instance.new("TextButton")
	closeButton.Name = "Close"
	closeButton.AnchorPoint = Vector2.new(1, 0)
	closeButton.Position = UDim2.fromScale(1, 0)
	closeButton.Size = UDim2.fromOffset(HEADER_HEIGHT, HEADER_HEIGHT)
	closeButton.BackgroundColor3 = Theme.Card
	closeButton.Font = Theme.TitleFont
	closeButton.TextSize = 18
	closeButton.TextColor3 = Theme.Text
	closeButton.Text = "X"
	closeButton.Parent = window
	Theme.corner(closeButton, HEADER_HEIGHT / 2)

	local body = Instance.new("Frame")
	body.BackgroundTransparency = 1
	body.Position = UDim2.fromOffset(0, HEADER_HEIGHT + GAP)
	body.Size = UDim2.new(1, 0, 1, -HEADER_HEIGHT - GAP)
	body.Parent = window

	-- Item grid (left) ---------------------------------------------------------
	local grid = Instance.new("ScrollingFrame")
	grid.Name = "Items"
	grid.BackgroundColor3 = Theme.Background
	grid.BorderSizePixel = 0
	grid.Size = UDim2.new(ITEMS_WIDTH, -GAP / 2, 1, 0)
	grid.CanvasSize = UDim2.new()
	grid.AutomaticCanvasSize = Enum.AutomaticSize.Y
	grid.ScrollingDirection = Enum.ScrollingDirection.Y
	grid.ScrollBarThickness = 4
	grid.ScrollBarImageColor3 = Theme.Muted
	grid.Parent = body
	Theme.corner(grid, 12)
	Theme.padding(grid, GAP)

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.CellPadding = UDim2.fromOffset(GAP, GAP)
	gridLayout.Parent = grid

	-- As many columns as fit (at least 2), so cards stay readable on any screen.
	local function updateColumns()
		local width = grid.AbsoluteSize.X - GAP * 2
		local columns = math.max(2, math.floor((width + GAP) / (CARD_MIN_WIDTH + GAP)))
		gridLayout.CellSize = UDim2.new(1 / columns, -GAP, 0, CARD_HEIGHT)
	end
	grid:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateColumns)
	updateColumns()

	-- Body + preview + create (right) --------------------------------------------
	local side = Instance.new("Frame")
	side.BackgroundTransparency = 1
	side.Position = UDim2.new(ITEMS_WIDTH, GAP / 2, 0, 0)
	side.Size = UDim2.new(1 - ITEMS_WIDTH, -GAP / 2, 1, 0)
	side.Parent = body

	Theme.text(side, {
		Text = "BODY",
		Color = Theme.Muted,
		Size = UDim2.new(1, 0, 0, FAMILY_ROW_Y - 6),
		MaxSize = 13,
		XAlign = Enum.TextXAlignment.Left,
	})

	local familyRow = Instance.new("Frame")
	familyRow.BackgroundTransparency = 1
	familyRow.Position = UDim2.fromOffset(0, FAMILY_ROW_Y)
	familyRow.Size = UDim2.new(1, 0, 0, FAMILY_ROW_HEIGHT)
	familyRow.Parent = side
	local familyLayout = Instance.new("UIListLayout")
	familyLayout.FillDirection = Enum.FillDirection.Horizontal
	familyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	familyLayout.Padding = UDim.new(0, GAP)
	familyLayout.Parent = familyRow

	local previewTop = FAMILY_ROW_Y + FAMILY_ROW_HEIGHT + GAP
	local preview = Instance.new("Frame")
	preview.Name = "Preview"
	preview.BackgroundColor3 = Theme.Background
	preview.Position = UDim2.fromOffset(0, previewTop)
	preview.Size = UDim2.new(1, 0, 1, -previewTop - CREATE_HEIGHT - GAP)
	preview.Parent = side
	Theme.corner(preview, 12)
	Theme.padding(preview, 6)

	local previewIcon = Theme.text(preview, { Size = UDim2.fromScale(1, 0.5), MaxSize = 64 })
	local previewName = Theme.text(preview, { Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromScale(1, 0.18), MaxSize = 16 })
	local previewItems = Theme.text(preview, { Position = UDim2.fromScale(0, 0.68), Size = UDim2.fromScale(1, 0.17), MaxSize = 18 })
	local previewCount = Theme.text(preview, { Position = UDim2.fromScale(0, 0.85), Size = UDim2.fromScale(1, 0.15), MaxSize = 13, Color = Theme.Muted })

	local createButton = Instance.new("TextButton")
	createButton.Name = "Create"
	createButton.AnchorPoint = Vector2.new(0, 1)
	createButton.Position = UDim2.fromScale(0, 1)
	createButton.Size = UDim2.new(1, 0, 0, CREATE_HEIGHT)
	createButton.AutoButtonColor = false
	createButton.Font = Theme.TitleFont
	createButton.TextColor3 = Theme.Text
	createButton.TextScaled = true
	createButton.Text = "CREATE BOSS!"
	createButton.Parent = side
	Theme.corner(createButton, 12)
	Theme.padding(createButton, 10)

	-- State -> visuals ---------------------------------------------------------
	local function refresh()
		for itemId, stroke in itemStrokes do
			stroke.Enabled = table.find(selected, itemId) ~= nil
		end
		for id, stroke in familyStrokes do
			stroke.Enabled = id == familyId
		end

		local family = BodyFamilies[familyId]
		previewIcon.Text = Theme.FamilyIcons[familyId] or "?"
		previewName.Text = if family then family.name else familyId

		local icons = {}
		for _, itemId in selected do
			table.insert(icons, Theme.ElementIcons[Items[itemId].element] or "?")
		end
		previewItems.Text = table.concat(icons, " ")
		previewCount.Text = if #selected == 0 then `Pick up to {MAX_ITEMS} items` else `{#selected}/{MAX_ITEMS} items`

		local canCreate = summonEnabled and #selected >= MIN_ITEMS and not busy
		createButton.BackgroundColor3 = if canCreate then Theme.Accent else Theme.Disabled
		createButton.Text = if not summonEnabled then "SUMMON AT THE BOSS GATE" elseif busy then "CREATING..." else "CREATE BOSS!"
	end

	local function toggleItem(itemId: string)
		local index = table.find(selected, itemId)
		if index then
			table.remove(selected, index)
		elseif #selected < MAX_ITEMS then
			table.insert(selected, itemId)
		end
		refresh()
	end

	-- Family buttons (config order) ----------------------------------------------
	local familyIds = {}
	for id in BodyFamilies do
		table.insert(familyIds, id)
	end
	table.sort(familyIds, function(a, b)
		return BodyFamilies[a].order < BodyFamilies[b].order
	end)
	for _, id in familyIds do
		local family = BodyFamilies[id]
		local button = Instance.new("TextButton")
		button.Name = id
		button.Size = UDim2.new(1 / #familyIds, -GAP * (#familyIds - 1) / #familyIds, 1, 0)
		button.BackgroundColor3 = Theme.Card
		button.BackgroundTransparency = if family.unlocked then 0 else 0.6
		button.AutoButtonColor = family.unlocked
		button.Text = ""
		button.LayoutOrder = family.order
		button.Parent = familyRow
		Theme.corner(button, 12)
		Theme.text(button, {
			Text = if family.unlocked then Theme.FamilyIcons[id] or "?" else Theme.LockIcon,
			Position = UDim2.fromOffset(0, 4),
			Size = UDim2.new(1, 0, 0.55, 0),
			MaxSize = 26,
		})
		Theme.text(button, {
			Text = family.name,
			Color = if family.unlocked then Theme.Text else Theme.Muted,
			Position = UDim2.new(0, 4, 0.6, 0),
			Size = UDim2.new(1, -8, 0.4, -4),
			MaxSize = 12,
		})
		local stroke = Theme.stroke(button, Theme.Accent, 3)
		stroke.Enabled = false
		familyStrokes[id] = stroke

		if family.unlocked then
			button.Activated:Connect(function()
				familyId = id
				refresh()
			end)
		end
	end

	-- Public API ---------------------------------------------------------------

	-- Adds an owned item card (ignored if unknown or already listed).
	function self.addItem(itemId: string)
		local item = Items[itemId]
		if not item or itemStrokes[itemId] then
			return
		end
		local elementColor = Elements[item.element] or Theme.Muted
		local rarity = Rarities[item.rarity]

		local card = Instance.new("TextButton")
		card.Name = itemId
		card.BackgroundColor3 = Theme.Card
		card.Text = ""
		card.LayoutOrder = item.order
		card.Parent = grid
		Theme.corner(card, 12)

		local icon = Instance.new("Frame")
		icon.AnchorPoint = Vector2.new(0.5, 0)
		icon.Position = UDim2.new(0.5, 0, 0, 8)
		icon.Size = UDim2.fromOffset(40, 40)
		icon.BackgroundColor3 = elementColor
		icon.Parent = card
		Theme.corner(icon, 20)
		Theme.padding(icon, 6)
		Theme.text(icon, { Text = Theme.ElementIcons[item.element] or "?", MaxSize = 28 })

		Theme.text(card, { Text = item.name, Position = UDim2.fromOffset(4, 52), Size = UDim2.new(1, -8, 0, 26), MaxSize = 13 })
		Theme.text(card, { Text = item.element, Color = elementColor, Position = UDim2.fromOffset(4, 79), Size = UDim2.new(1, -8, 0, 13), MaxSize = 11 })

		local rarityTag = Theme.text(card, {
			Text = string.upper(item.rarity),
			Color = Theme.Background,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 6, 1, -6),
			Size = UDim2.new(1, -12, 0, 16),
			MaxSize = 10,
		})
		rarityTag.BackgroundTransparency = 0
		rarityTag.BackgroundColor3 = if rarity then rarity.color else Theme.Muted
		Theme.corner(rarityTag, 8)

		local stroke = Theme.stroke(card, Theme.Accent, 3)
		stroke.Enabled = false
		itemStrokes[itemId] = stroke

		card.Activated:Connect(function()
			toggleItem(itemId)
		end)
	end

	function self.setBusy(value: boolean)
		busy = value
		refresh()
	end

	function self.setSummonEnabled(value: boolean)
		summonEnabled = value
		refresh()
	end

	function self.isOpen(): boolean
		return opened
	end

	local function animate(open: boolean)
		opened = open
		animationToken += 1
		local token = animationToken
		local info = TweenInfo.new(OPEN_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		if open then
			overlay.Visible = true
		end
		TweenService:Create(overlay, info, { BackgroundTransparency = if open then OVERLAY_DIM else 1 }):Play()
		TweenService:Create(scale, info, { Scale = if open then 1 else CLOSED_SCALE }):Play()
		if not open then
			task.delay(OPEN_TIME, function()
				if token == animationToken then
					overlay.Visible = false
				end
			end)
		end
	end

	function self.open()
		if not opened then
			animate(true)
		end
	end

	function self.close()
		if opened then
			animate(false)
			if callbacks.onClosed then
				callbacks.onClosed()
			end
		end
	end

	function self.toggle()
		if opened then
			self.close()
		else
			self.open()
		end
	end

	closeButton.Activated:Connect(self.close)
	overlay.Activated:Connect(self.close)
	createButton.Activated:Connect(function()
		if summonEnabled and not busy and #selected >= MIN_ITEMS then
			callbacks.onCreate(familyId, table.clone(selected))
		end
	end)

	refresh()
	return self
end

return InventoryWindow
