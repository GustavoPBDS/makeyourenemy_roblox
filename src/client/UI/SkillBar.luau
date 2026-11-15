-- PROVISIONAL combat bar: the fixed Dash (Q) and the four skill slots (Z, X, C,
-- V) with what is equipped and the time left on each cooldown. Display only;
-- input is in Combat.client and touch buttons come from ContextActionService.
-- Reads the Player attributes Loadout and Level written by the server.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Abilities = require(Config:WaitForChild("Abilities"))
local GameConfig = require(Config:WaitForChild("GameConfig"))
local Cooldowns = require(script.Parent.Parent.Cooldowns)
local Theme = require(script.Parent.Theme)

local CELL = 52
local GAP = 6
local BOTTOM_MARGIN = 10
local REFRESH = 0.1 -- seconds between cooldown text updates
local DASH_ID = "Dash"

local SkillBar = {}

function SkillBar.new(gui: ScreenGui, player: Player)
	local slotKeys, slotLevels = GameConfig.Controls.SlotKeys, GameConfig.Skills.SlotLevels
	local cellCount = #slotKeys + 1

	local root = Instance.new("Frame")
	root.Name = "SkillBar"
	root.AnchorPoint = Vector2.new(0.5, 1)
	root.Position = UDim2.new(0.5, 0, 1, -BOTTOM_MARGIN)
	root.Size = UDim2.fromOffset(cellCount * CELL + (cellCount - 1) * GAP, CELL)
	root.BackgroundTransparency = 1
	root.Parent = gui

	-- cells[index] = { id = cooldown key or nil, name = TextLabel, timer = TextLabel }
	local cells = {}
	local function addCell(index: number, keyName: string)
		local frame = Instance.new("Frame")
		frame.Position = UDim2.fromOffset((index - 1) * (CELL + GAP), 0)
		frame.Size = UDim2.fromOffset(CELL, CELL)
		frame.BackgroundColor3 = Theme.Panel
		frame.BackgroundTransparency = 0.15
		frame.Parent = root
		Theme.corner(frame, 10)
		Theme.text(frame, { Text = keyName, Position = UDim2.fromOffset(4, 2), Size = UDim2.fromOffset(14, 14), Color = Theme.Gold, MaxSize = 12 })
		local name = Theme.text(frame, { Position = UDim2.new(0, 3, 0, 16), Size = UDim2.new(1, -6, 1, -20), Color = Theme.Muted, MaxSize = 12 })
		local timer = Theme.text(frame, { Font = Theme.TitleFont, MaxSize = 22 })
		timer.BackgroundColor3 = Theme.Background
		timer.BackgroundTransparency = 0.35
		timer.Visible = false
		timer.ZIndex = 2
		Theme.corner(timer, 10)
		cells[index] = { id = nil :: string?, name = name, timer = timer }
	end
	addCell(1, GameConfig.Controls.DashKey.Name)
	for slot, key in slotKeys do
		addCell(slot + 1, key.Name)
	end
	cells[1].id = DASH_ID
	cells[1].name.Text = GameConfig.Combat.Dash.buttonTitle
	cells[1].name.TextColor3 = Theme.Text

	local function refresh()
		local level = player:GetAttribute("Level") or 1
		local loadout = string.split(player:GetAttribute("Loadout") or "", ";")
		for slot = 1, #slotKeys do
			local cell = cells[slot + 1]
			local abilityId = loadout[slot]
			local def = abilityId and Abilities[abilityId]
			if level < slotLevels[slot] then
				cell.id, cell.name.Text, cell.name.TextColor3 = nil, `{Theme.LockIcon} Lv {slotLevels[slot]}`, Theme.Disabled
			elseif def then
				cell.id, cell.name.Text, cell.name.TextColor3 = abilityId, def.buttonTitle or def.name, Theme.Text
			else
				cell.id, cell.name.Text, cell.name.TextColor3 = nil, "-", Theme.Disabled
			end
		end
	end
	player:GetAttributeChangedSignal("Loadout"):Connect(refresh)
	player:GetAttributeChangedSignal("Level"):Connect(refresh)
	refresh()

	task.spawn(function()
		while true do
			for _, cell in cells do
				local remaining = if cell.id then Cooldowns.remaining(cell.id) else 0
				if remaining > 0 then
					cell.timer.Text = if remaining >= 1 then tostring(math.ceil(remaining)) else string.format("%.1f", remaining)
					cell.timer.Visible = true
				elseif cell.timer.Visible then
					cell.timer.Visible = false
				end
			end
			task.wait(REFRESH)
		end
	end)
end

return SkillBar
