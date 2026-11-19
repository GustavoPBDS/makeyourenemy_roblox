-- Minimal always-on HUD: inventory button, coin counter and toast messages.
-- Holds no game state; the controller (Interface.client) pushes values in.
local Badge = require(script.Parent.Badge)
local Theme = require(script.Parent.Theme)

local TOAST_TIME = 4
local TOAST_ZINDEX = 20 -- above the inventory window
local RETURN_TEXT = "Voltar ao HUB"
local RETURN_SIZE = Vector2.new(124, 30)
local QUEUE_WIDTH = 150
local BAR_WIDTH = 680

local Hud = {}

function Hud.new(gui: ScreenGui)
	local self = {
		onInventoryClicked = nil :: (() -> ())?,
		onSkillsClicked = nil :: (() -> ())?,
		onMasteryClicked = nil :: (() -> ())?,
		onPotionsClicked = nil :: (() -> ())?,
		onShopClicked = nil :: (() -> ())?,
		onDailyClicked = nil :: (() -> ())?,
		onReturnClicked = nil :: (() -> ())?,
		onQueueClicked = nil :: (() -> ())?,
	}

	local bar = Instance.new("Frame")
	bar.BackgroundTransparency = 1
	bar.Position = UDim2.new(0, 12, 0, 8)
	bar.Size = UDim2.new(0, BAR_WIDTH, 0, 44)
	bar.Parent = gui
	local barFit = Instance.new("UIScale") -- the row of buttons shrinks on narrow screens
	barFit.Parent = bar
	local function fitBar()
		barFit.Scale = math.clamp((gui.AbsoluteSize.X - 24) / BAR_WIDTH, 0.4, 1)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitBar)
	fitBar()

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 8)
	layout.Parent = bar

	local inventoryButton = Instance.new("TextButton")
	inventoryButton.Name = "InventoryButton"
	inventoryButton.Size = UDim2.new(0, 48, 0, 44)
	inventoryButton.BackgroundColor3 = Theme.Accent
	inventoryButton.Font = Theme.Font
	inventoryButton.TextSize = 26
	inventoryButton.Text = Theme.InventoryIcon
	inventoryButton.LayoutOrder = 1
	inventoryButton.Parent = bar
	Theme.corner(inventoryButton, 12)
	inventoryButton.Activated:Connect(function()
		if self.onInventoryClicked then
			self.onInventoryClicked()
		end
	end)

	-- Skill collection and loadout (separate from the boss inventory).
	local skillsButton = Instance.new("TextButton")
	skillsButton.Name = "SkillsButton"
	skillsButton.Size = UDim2.new(0, 64, 0, 44)
	skillsButton.BackgroundColor3 = Theme.Card
	skillsButton.Font = Theme.Font
	skillsButton.TextSize = 16
	skillsButton.TextColor3 = Theme.Text
	skillsButton.Text = "Skills"
	skillsButton.LayoutOrder = 2
	skillsButton.Parent = bar
	Theme.corner(skillsButton, 12)
	skillsButton.Activated:Connect(function()
		if self.onSkillsClicked then
			self.onSkillsClicked()
		end
	end)

	-- Elemental Mastery (provisional read-only window).
	local masteryButton = Instance.new("TextButton")
	masteryButton.Name = "MasteryButton"
	masteryButton.Size = UDim2.new(0, 84, 0, 44)
	masteryButton.BackgroundColor3 = Theme.Card
	masteryButton.Font = Theme.Font
	masteryButton.TextSize = 16
	masteryButton.TextColor3 = Theme.Text
	masteryButton.Text = "Mastery"
	masteryButton.LayoutOrder = 3
	masteryButton.Parent = bar
	Theme.corner(masteryButton, 12)
	masteryButton.Activated:Connect(function()
		if self.onMasteryClicked then
			self.onMasteryClicked()
		end
	end)

	-- Phase 3 economy (provisional windows): potions, shop, daily missions.
	local function economyButton(name: string, text: string, order: number, hook: string)
		local button = Instance.new("TextButton")
		button.Name = name
		button.Size = UDim2.new(0, 70, 0, 44)
		button.BackgroundColor3 = Theme.Card
		button.Font = Theme.Font
		button.TextSize = 15
		button.TextColor3 = Theme.Text
		button.Text = text
		button.LayoutOrder = order
		button.Parent = bar
		Theme.corner(button, 12)
		button.Activated:Connect(function()
			local callback = (self :: any)[hook]
			if callback then
				callback()
			end
		end)
	end
	economyButton("PotionsButton", "Poções", 4, "onPotionsClicked")
	economyButton("ShopButton", "Loja", 5, "onShopClicked")
	economyButton("DailyButton", "Diárias", 6, "onDailyClicked")

	-- Pending-reward counters, one per notification channel that has a button.
	-- A future button joins by adding its channel here.
	local badges: { [string]: (count: number) -> () } = {
		Inventory = Badge.attach(inventoryButton),
		Skills = Badge.attach(skillsButton),
	}

	-- `channel` is a key of Shared/Notifications.Channels; channels without a
	-- button yet are ignored.
	function self.setBadge(channel: string, count: number)
		local setCount = badges[channel]
		if setCount then
			setCount(count)
		end
	end

	local coins = Instance.new("TextLabel")
	coins.Name = "Coins"
	coins.AutomaticSize = Enum.AutomaticSize.X
	coins.Size = UDim2.new(0, 0, 0, 34)
	coins.BackgroundColor3 = Theme.Panel
	coins.BackgroundTransparency = 0.15
	coins.Font = Theme.Font
	coins.TextSize = 18
	coins.TextColor3 = Theme.Gold
	coins.LayoutOrder = 7
	coins.Parent = bar
	Theme.corner(coins, 17)
	local coinsPadding = Instance.new("UIPadding")
	coinsPadding.PaddingLeft = UDim.new(0, 12)
	coinsPadding.PaddingRight = UDim.new(0, 12)
	coinsPadding.Parent = coins

	-- Shown only while the player is in the arena.
	local returnButton = Instance.new("TextButton")
	returnButton.Name = "ReturnToHub"
	returnButton.Position = UDim2.new(0, 12, 0, 58)
	returnButton.Size = UDim2.fromOffset(RETURN_SIZE.X, RETURN_SIZE.Y)
	returnButton.BackgroundColor3 = Theme.Panel
	returnButton.BackgroundTransparency = 0.15
	returnButton.Font = Theme.Font
	returnButton.TextSize = 14
	returnButton.TextColor3 = Theme.Muted
	returnButton.Text = RETURN_TEXT
	returnButton.Visible = false
	returnButton.Parent = gui
	Theme.corner(returnButton, 10)
	returnButton.Activated:Connect(function()
		if self.onReturnClicked then
			self.onReturnClicked()
		end
	end)

	-- Summon queue: shown in the arena, or anywhere while the player is waiting.
	local queueButton = Instance.new("TextButton")
	queueButton.Name = "SummonQueue"
	queueButton.Position = UDim2.new(0, 12 + RETURN_SIZE.X + 8, 0, 58)
	queueButton.Size = UDim2.fromOffset(QUEUE_WIDTH, RETURN_SIZE.Y)
	queueButton.BackgroundColor3 = Theme.Panel
	queueButton.BackgroundTransparency = 0.15
	queueButton.Font = Theme.Font
	queueButton.TextSize = 14
	queueButton.TextColor3 = Theme.Muted
	queueButton.Visible = false
	queueButton.Parent = gui
	Theme.corner(queueButton, 10)
	queueButton.Activated:Connect(function()
		if self.onQueueClicked then
			self.onQueueClicked()
		end
	end)

	local inArena = false
	local queuePosition = 0
	local function refreshArena()
		returnButton.Visible = inArena
		queueButton.Visible = inArena or queuePosition > 0
		queueButton.Position = UDim2.new(0, if inArena then 12 + RETURN_SIZE.X + 8 else 12, 0, 58)
		queueButton.Text = if queuePosition > 0 then `In line: #{queuePosition}  (leave)` else "Request a turn"
		queueButton.TextColor3 = if queuePosition > 0 then Theme.Gold else Theme.Muted
	end

	function self.setArenaState(isInArena: boolean, position: number)
		inArena = isInArena
		queuePosition = position
		refreshArena()
	end

	local toast = Instance.new("TextLabel")
	toast.Name = "Toast"
	toast.AnchorPoint = Vector2.new(0.5, 0)
	toast.Position = UDim2.new(0.5, 0, 0, 8)
	toast.Size = UDim2.new(0.6, 0, 0, 36)
	toast.BackgroundColor3 = Theme.Panel
	toast.BackgroundTransparency = 0.1
	toast.Font = Theme.Font
	toast.TextColor3 = Theme.Text
	toast.TextScaled = true
	toast.Visible = false
	toast.ZIndex = TOAST_ZINDEX
	toast.Parent = gui
	Theme.corner(toast, 12)
	Theme.padding(toast, 8)
	local toastWidth = Instance.new("UISizeConstraint")
	toastWidth.MaxSize = Vector2.new(420, math.huge)
	toastWidth.Parent = toast

	function self.setCoins(amount: number)
		coins.Text = `{Theme.CoinIcon} {amount}`
	end

	-- Extra space above the toast (the boss bar uses the top center while visible).
	function self.setToastOffset(pixels: number)
		toast.Position = UDim2.new(0.5, 0, 0, 8 + pixels)
	end

	local toastToken = 0
	function self.showToast(text: string, color: Color3?)
		toastToken += 1
		local token = toastToken
		toast.Text = text
		toast.TextColor3 = color or Theme.Text
		toast.Visible = true
		task.delay(TOAST_TIME, function()
			if token == toastToken then
				toast.Visible = false
			end
		end)
	end

	self.setCoins(0)
	return self
end

return Hud
