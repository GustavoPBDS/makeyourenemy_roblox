-- PROVISIONAL always-on timers (Phase 3): the active potions with their
-- countdowns and the traveling merchant while it is open. Fed by EconomyUi with
-- the server's limits; hidden when there is nothing to show. Updates once a
-- second only while something is shown.
local EconomyText = require(script.Parent.EconomyText)
local Panel = require(script.Parent.Panel)
local Theme = require(script.Parent.Theme)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Consumables = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Consumables"))

local LEFT, TOP = 12, 270 -- below the progression panel
local WIDTH = 230
local LINE = 18

local EconomyTimers = {}

function EconomyTimers.new(gui: ScreenGui)
	local self = {}
	local boosts: { [string]: { tier: number, endsAt: number } } = {}
	local merchantClosesAt: number? = nil
	local running = false

	local root = Instance.new("Frame")
	root.Name = "EconomyTimers"
	root.Position = UDim2.fromOffset(LEFT, TOP)
	root.Size = UDim2.fromOffset(WIDTH, 0)
	root.AutomaticSize = Enum.AutomaticSize.Y
	root.BackgroundColor3 = Theme.Panel
	root.BackgroundTransparency = 0.25
	root.Visible = false
	root.Parent = gui
	Theme.corner(root, 8)
	Theme.padding(root, 6)
	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, 2)
	list.Parent = root

	local lines: { [string]: TextLabel } = {}
	local function line(key: string, order: number, color: Color3): TextLabel
		local label = lines[key]
		if not label then
			label = Instance.new("TextLabel")
			label.Name = key
			label.BackgroundTransparency = 1
			label.Font = Theme.Font
			label.TextSize = Panel.SMALL_SIZE
			label.TextXAlignment = Enum.TextXAlignment.Left
			label.Size = UDim2.new(1, 0, 0, LINE)
			label.Parent = root
			lines[key] = label
		end
		label.LayoutOrder = order
		label.TextColor3 = color
		return label
	end

	local function draw(): boolean
		local now = Panel.serverNow()
		local used: { [string]: boolean } = {}
		if merchantClosesAt and merchantClosesAt > now then
			line("Merchant", 0, Panel.WARN_COLOR).Text = `Mercador viajante aberto · {Panel.clock(merchantClosesAt - now)}`
			used.Merchant = true
		end
		for order, typeName in Consumables.TypeOrder do
			local entry = boosts[typeName]
			if entry and entry.endsAt > now then
				line(typeName, order, Panel.GOOD_COLOR).Text = `{EconomyText.potion(typeName, entry.tier)} · {Panel.clock(entry.endsAt - now)}`
				used[typeName] = true
			end
		end
		for key, label in lines do
			if not used[key] then
				label:Destroy()
				lines[key] = nil
			end
		end
		root.Visible = next(used) ~= nil
		return root.Visible
	end

	local function start()
		if running then
			return
		end
		running = true
		task.spawn(function()
			while draw() do
				task.wait(1)
			end
			running = false
		end)
	end

	function self.setBoosts(timed)
		boosts = timed
		start()
	end

	function self.setMerchant(closesAt: number?)
		merchantClosesAt = closesAt
		start()
	end

	return self
end

return EconomyTimers
