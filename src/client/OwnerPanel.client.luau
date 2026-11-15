-- Owner Panel (PROVISIONAL interface): administration for the game owner, key F4.
--
-- This script is only a view. It asks the server once whether it may exist; the
-- server answers yes only to the owner (Admin/AdminConfig.OwnerUserId), and for
-- everyone else nothing is built and nothing is bound. Even for the owner, every
-- button only SENDS a request: the server authorizes and validates each one
-- again (AdminService), so editing this script grants nothing.
--
-- The panel is drawn from the catalog of actions the server sends, so a new
-- administrative action needs no change here.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Theme = require(script.Parent.UI.Theme)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local request = Remotes:WaitForChild("AdminRequest", 10)
if not request then
	return -- remote missing from the place (rojo serve not restarted)
end

local TOGGLE_KEY = Enum.KeyCode.F4
local WIDTH, HEIGHT = 660, 430
local PLAYERS_WIDTH = 150
local PAD = 8
local ROW_HEIGHT = 28
local TEXT_SIZE = 14
local CONFIRM_TIME = 4 -- seconds a destructive button waits for the second click
local DANGER = Color3.fromRGB(200, 60, 60)
local CATEGORIES = { "Progression", "Skills", "Inventory", "Quests", "Player", "Arena", "Log" }
local SLOT_NAMES = { "Z", "X", "C", "V" }

local function call(action: string, targetUserId: number?, value: any, confirm: boolean?)
	local ok, result = pcall(function()
		return request:InvokeServer(action, targetUserId, value, confirm)
	end)
	return if ok and type(result) == "table" then result else { ok = false, reason = "NoAnswer" }
end

local first = call("Refresh")
if not first.ok or type(first.data) ~= "table" then
	return -- not the owner (or administration off): no panel, no key
end

local localPlayer = Players.LocalPlayer
local data = first.data
local selectedUserId = localPlayer.UserId
local category = CATEGORIES[1]
local inputs: { [string]: any } = {} -- per action: typed text, or index of the chosen option
local confirming: string? = nil
local busy = false

---------------------------------------------------------------- frame
local gui = Instance.new("ScreenGui")
gui.Name = "OwnerPanel"
gui.ResetOnSpawn = false
gui.DisplayOrder = 50
gui.Enabled = false

local root = Instance.new("Frame")
root.AnchorPoint = Vector2.new(0.5, 0.5)
root.Position = UDim2.fromScale(0.5, 0.5)
root.Size = UDim2.fromOffset(WIDTH, HEIGHT)
root.BackgroundColor3 = Theme.Background
root.Parent = gui
Theme.corner(root, 12)
Theme.stroke(root, DANGER, 2)

local function makeText(parent: Instance, text: string, color: Color3): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = Theme.Font
	label.TextSize = TEXT_SIZE
	label.TextColor3 = color
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.Size = UDim2.new(1, -8, 0, 0)
	label.Text = text
	label.Parent = parent
	return label
end

local function makeButton(parent: Instance, text: string, color: Color3): TextButton
	local button = Instance.new("TextButton")
	button.BackgroundColor3 = color
	button.Font = Theme.Font
	button.TextSize = TEXT_SIZE
	button.TextColor3 = Theme.Text
	button.TextTruncate = Enum.TextTruncate.AtEnd
	button.Text = text
	button.AutoButtonColor = true
	button.Parent = parent
	Theme.corner(button, 6)
	return button
end

local function makeList(position: UDim2, size: UDim2): ScrollingFrame
	local frame = Instance.new("ScrollingFrame")
	frame.Position = position
	frame.Size = size
	frame.BackgroundColor3 = Theme.Panel
	frame.BorderSizePixel = 0
	frame.ScrollBarThickness = 4
	frame.AutomaticCanvasSize = Enum.AutomaticSize.Y
	frame.CanvasSize = UDim2.new()
	frame.Parent = root
	Theme.corner(frame, 8)
	Theme.padding(frame, 6)
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = frame
	return frame
end

local function clear(frame: Instance)
	for _, child in frame:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local title = makeText(root, "Owner Panel  (F4)", Theme.Text)
title.Position = UDim2.fromOffset(PAD, 6)
title.Size = UDim2.fromOffset(200, 20)
title.AutomaticSize = Enum.AutomaticSize.None

local closeButton = makeButton(root, "X", Theme.Card)
closeButton.AnchorPoint = Vector2.new(1, 0)
closeButton.Position = UDim2.new(1, -PAD, 0, 4)
closeButton.Size = UDim2.fromOffset(28, 24)

local refreshButton = makeButton(root, "Refresh", Theme.Card)
refreshButton.AnchorPoint = Vector2.new(1, 0)
refreshButton.Position = UDim2.new(1, -PAD - 34, 0, 4)
refreshButton.Size = UDim2.fromOffset(70, 24)

local tabsTop = 34
local bodyLeft = PAD * 2 + PLAYERS_WIDTH
local bodyWidth = WIDTH - bodyLeft - PAD
local playersList = makeList(UDim2.fromOffset(PAD, tabsTop), UDim2.fromOffset(PLAYERS_WIDTH, HEIGHT - tabsTop - 34))
local body = makeList(UDim2.fromOffset(bodyLeft, tabsTop + ROW_HEIGHT + 4), UDim2.fromOffset(bodyWidth, HEIGHT - tabsTop - ROW_HEIGHT - 38))

local status = makeText(root, "", Theme.Muted)
status.Position = UDim2.new(0, PAD, 1, -26)
status.Size = UDim2.new(1, -PAD * 2, 0, 20)
status.AutomaticSize = Enum.AutomaticSize.None
status.TextWrapped = false
status.TextTruncate = Enum.TextTruncate.AtEnd

local tabButtons: { [string]: TextButton } = {}
local render: () -> ()
for index, name in CATEGORIES do
	local tabWidth = (bodyWidth - (#CATEGORIES - 1) * 4) / #CATEGORIES
	local tab = makeButton(root, name, Theme.Card)
	tab.Position = UDim2.fromOffset(bodyLeft + (index - 1) * (tabWidth + 4), tabsTop)
	tab.Size = UDim2.fromOffset(tabWidth, ROW_HEIGHT)
	tab.TextSize = 12
	tabButtons[name] = tab
	tab.Activated:Connect(function()
		category = name
		confirming = nil
		render()
	end)
end

---------------------------------------------------------------- text of each category
local function nameOf(userId: number?): string
	for _, entry in data.players do
		if entry.userId == userId then
			return entry.name
		end
	end
	return if userId then tostring(userId) else "-"
end

local function namesOf(userIds: { number }): string
	local names = {}
	for _, userId in userIds do
		table.insert(names, nameOf(userId))
	end
	return if #names > 0 then table.concat(names, ", ") else "none"
end

local function listOf(ids: { string }): string
	return if #ids > 0 then table.concat(ids, ", ") else "none"
end

local function describe(): string
	local target = data.target
	if category == "Arena" then
		local arena = data.arena
		local lines = { `State: {arena.state}`, `Encounter: {arena.encounterId or "-"}`, `Reserved by: {nameOf(arena.reservedBy)}` }
		if arena.boss then
			table.insert(lines, `Boss: {arena.boss.element} ({arena.boss.familyId}; {listOf(arena.boss.itemIds)})  {math.floor(arena.boss.health)} / {math.floor(arena.boss.maxHealth)} HP`)
		else
			table.insert(lines, "Boss: none")
		end
		table.insert(lines, "Participants: " .. namesOf(arena.participants))
		table.insert(lines, "Queue: " .. namesOf(arena.queue))
		return table.concat(lines, "\n")
	elseif category == "Log" then
		local lines = {}
		for index = #data.log, 1, -1 do
			local entry = data.log[index]
			local change = if entry.before ~= nil or entry.after ~= nil then `  [{entry.before or "-"} -> {entry.after or "-"}]` else ""
			table.insert(lines, `{os.date("%H:%M:%S", entry.at)}  {entry.action}{if entry.value then " " .. entry.value else ""}  on {nameOf(entry.target)}{change}  {if entry.ok then "OK" else "refused: " .. tostring(entry.reason)}`)
		end
		return if #lines > 0 then table.concat(lines, "\n") else "No administrative action yet in this server."
	elseif not target.ready then
		return `{target.name}: data still loading.`
	elseif category == "Progression" then
		local lines = { `Level {target.level}   XP {target.xp}   ({target.xpToNext} to the next level)`, `Stage: {target.stage}   Skill slots open: {target.openSlots}`, "Final stats:" }
		local names = {}
		for stat in target.stats do
			table.insert(names, stat)
		end
		table.sort(names)
		for _, stat in names do
			table.insert(lines, `  {stat}: {math.floor(target.stats[stat] * 10000 + 0.5) / 10000}`)
		end
		return table.concat(lines, "\n")
	elseif category == "Skills" then
		local slots = {}
		for slot, abilityId in target.loadout do
			table.insert(slots, `{SLOT_NAMES[slot]}: {if abilityId ~= "" then abilityId else "-"}`)
		end
		return `Unlocked ({#target.skills}): {listOf(target.skills)}\nLoadout: {table.concat(slots, "   ")}\nOfficial skills in the catalog: {#data.options.skill}`
	elseif category == "Inventory" then
		return `Coins: {target.coins}\nItems: {listOf(target.items)}`
	elseif category == "Quests" then
		local lines = {}
		for _, quest in target.quests do
			table.insert(lines, `{quest.id}: {quest.status}{if quest.rewardTaken then " (reward taken)" else ""}{if quest.secret then " [secret]" else ""}`)
			for _, objective in quest.objectives do
				table.insert(lines, "    " .. objective)
			end
		end
		return if #lines > 0 then table.concat(lines, "\n") else "No quest in the catalog."
	end
	return `{target.name}   UserId {target.userId}\nData saved in this session: {if target.persistent then "yes" else "NO (session only)"}\nIn an active encounter: {if target.inCombat then "yes" else "no"}`
end

---------------------------------------------------------------- requests
local function show(result: any, actionLabel: string?)
	if type(result.data) == "table" then
		data = result.data
	end
	if actionLabel then
		local saved = if result.saved == "Pending"
			then "  (applied; save pending)"
			elseif result.saved == "Confirmed" then "  (save confirmed)"
			elseif result.saved == "SessionOnly" then "  (applied; this session is NOT saved)"
			else ""
		status.Text = if result.ok then `{actionLabel}: OK{saved}` else `{actionLabel}: refused ({tostring(result.reason)})`
		status.TextColor3 = if result.ok then Theme.Text else DANGER
	end
	render()
end

local function refresh()
	if not busy then
		busy = true
		local result = call("Refresh", selectedUserId)
		busy = false
		show(result)
	end
end

-- The value the action will be sent with, or (nil, problem).
local function valueFor(action: any): (any, string?)
	local spec = action.arg
	if not spec then
		return nil, nil
	elseif spec.kind == "number" then
		local number = tonumber(inputs[action.name])
		if not number then
			return nil, "type a number first"
		end
		return number, nil
	end
	local options = data.options[spec.kind] or {}
	local choice = options[inputs[action.name] or 1]
	if not choice then
		return nil, `no {spec.kind} to choose`
	end
	return choice, nil
end

local function run(action: any)
	if busy then
		return
	end
	local value, problem = valueFor(action)
	if problem then
		status.Text = `{action.label}: {problem}`
		status.TextColor3 = DANGER
		return
	end
	if action.destructive and confirming ~= action.name then
		confirming = action.name -- destructive: ask for a second click
		render()
		task.delay(CONFIRM_TIME, function()
			if confirming == action.name then
				confirming = nil
				render()
			end
		end)
		return
	end
	confirming = nil
	busy = true
	local result = call(action.name, selectedUserId, value, action.destructive or nil)
	busy = false
	show(result, action.label)
end

---------------------------------------------------------------- drawing
local function drawAction(action: any, order: number)
	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Size = UDim2.new(1, -8, 0, ROW_HEIGHT)
	row.LayoutOrder = order
	row.Parent = body

	local waiting = confirming == action.name
	local button = makeButton(row, if waiting then "Confirm: " .. action.label .. "?" else action.label, if waiting or action.destructive then DANGER else Theme.Accent)
	button.Size = UDim2.new(0.55, 0, 1, 0)
	button.Activated:Connect(function()
		run(action)
	end)

	local spec = action.arg
	if not spec then
		return
	elseif spec.kind == "number" then
		local box = Instance.new("TextBox")
		box.Position = UDim2.new(0.55, 6, 0, 0)
		box.Size = UDim2.new(0.45, -6, 1, 0)
		box.BackgroundColor3 = Theme.Card
		box.Font = Theme.Font
		box.TextSize = TEXT_SIZE
		box.TextColor3 = Theme.Text
		box.PlaceholderText = `{spec.min} to {spec.max}`
		box.ClearTextOnFocus = false
		box.Text = inputs[action.name] or ""
		box.Parent = row
		Theme.corner(box, 6)
		box:GetPropertyChangedSignal("Text"):Connect(function()
			inputs[action.name] = box.Text
		end)
		return
	end
	-- A choice among existing ids: click to see the next one.
	local options = data.options[spec.kind] or {}
	local index = math.clamp(inputs[action.name] or 1, 1, math.max(1, #options))
	inputs[action.name] = index
	local chooser = makeButton(row, if #options > 0 then `{options[index]}  ({index}/{#options})` else `(no {spec.kind})`, Theme.Card)
	chooser.Position = UDim2.new(0.55, 6, 0, 0)
	chooser.Size = UDim2.new(0.45, -6, 1, 0)
	chooser.Activated:Connect(function()
		if #options > 0 then
			inputs[action.name] = index % #options + 1
			render()
		end
	end)
end

function render()
	clear(playersList)
	for index, entry in data.players do
		local button = makeButton(playersList, entry.name .. (if entry.userId == localPlayer.UserId then " (you)" else ""), if entry.userId == selectedUserId then Theme.Accent else Theme.Card)
		button.Size = UDim2.new(1, -8, 0, ROW_HEIGHT)
		button.LayoutOrder = index
		button.Activated:Connect(function()
			selectedUserId = entry.userId
			confirming = nil
			refresh()
		end)
	end
	for name, tab in tabButtons do
		tab.BackgroundColor3 = if name == category then Theme.Accent else Theme.Card
	end
	clear(body)
	makeText(body, describe(), Theme.Muted).LayoutOrder = 1
	local order = 1
	for _, action in data.actions do
		if action.category == category then
			order += 1
			drawAction(action, order)
		end
	end
end

closeButton.Activated:Connect(function()
	gui.Enabled = false
end)
refreshButton.Activated:Connect(refresh)

UserInputService.InputBegan:Connect(function(input, processed)
	if processed or input.KeyCode ~= TOGGLE_KEY then
		return
	end
	gui.Enabled = not gui.Enabled
	if gui.Enabled then
		confirming = nil
		task.spawn(refresh)
	end
end)

render()
gui.Parent = localPlayer:WaitForChild("PlayerGui")
