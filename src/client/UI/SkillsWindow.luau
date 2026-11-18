-- PROVISIONAL skill collection window, separate from the boss inventory: every
-- skill of the catalog (owned or not), its details, and the four slots.
-- Display and requests only: the collection (attribute Skills), the loadout
-- (attribute Loadout) and the level come from the server, and every change is
-- asked through the EquipSkill remote, which the server validates.
-- How to use: pick a skill, then click a slot. Clicking a slot with nothing
-- picked (or with the skill it already holds) empties it.
-- A picked skill also shows the quests that give it (views sent by the server,
-- which leaves secret quests and hidden steps out), with their progress and
-- the button to claim or start them. Progress is never sent from here.
-- PROVISIONAL Passive Loadout control (not the final interface): a picked owned
-- skill gets one button, "Set as passive" (first empty slot of the attribute
-- Passives) or "Remove from passives", asked through the SetPassive remote. The
-- server decides slots, eligibility and level; this only shows its answer.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Abilities = require(Config:WaitForChild("Abilities"))
local Elements = require(Config:WaitForChild("Elements"))
local GameConfig = require(Config:WaitForChild("GameConfig"))
local Rarities = require(Config:WaitForChild("Rarities"))
local QuestText = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("QuestText"))
local Badge = require(script.Parent.Badge)
local ProgressionPanel = require(script.Parent.ProgressionPanel)
local Theme = require(script.Parent.Theme)

local WIDTH, HEIGHT = 540, 330
local LIST_WIDTH = 190
local ROW_HEIGHT = 30
local SLOT_HEIGHT = 40
local PAD = 10
local WINDOW_ZINDEX = 10
local DETAILS_TEXT_SIZE = 14
local QUEST_BUTTON_HEIGHT = 26

local REASONS = {
	TooFast = "Wait a moment!",
	NotReady = "Your data is still loading.",
	SlotLocked = "That slot is still locked.",
	InCombat = "You can't change skills during a battle.",
	NotOwned = "You don't have this skill yet.",
	UnknownSkill = "That skill isn't available.",
	InvalidSlot = "That slot doesn't exist.",
	NotEligible = "This skill can't be a passive.",
	SystemOff = "Passive skills are off right now.",
}

local SkillsWindow = {}

-- "+2% Max HP", "+1% Crit Chance", "+20 Max HP"
local function describeBonus(bonus): string
	local label = ProgressionPanel.STAT_LABELS[bonus.stat]
	local name = if label then label[1] else tostring(bonus.stat)
	local isFraction = bonus.kind == "percent" or (label ~= nil and label[2])
	local amount = if isFraction then `{math.floor(bonus.value * 1000 + 0.5) / 10}%` else tostring(bonus.value)
	return `{if bonus.value >= 0 then "+" else ""}{amount} {name}`
end

local function describe(abilityId: string, owned: boolean): string
	local def = Abilities[abilityId]
	local lines = { def.name, `{def.element or "No element"}  ·  {def.rarity or "No rarity"}  ·  {if owned then "Unlocked" else "Locked"}` }
	if def.provisional then
		table.insert(lines, "Test skill (not part of the collection)")
	end
	table.insert(lines, "")
	table.insert(lines, def.description or "")
	table.insert(lines, "")
	table.insert(lines, `Damage {def.damage or "-"}   Cooldown {def.cooldown or "-"}s`)
	if def.status then
		table.insert(lines, `{def.status.id}: {def.status.damage} damage every {def.status.interval}s for {def.status.duration}s`)
	end
	local bonuses = {}
	for _, bonus in def.bonuses or {} do
		table.insert(bonuses, describeBonus(bonus))
	end
	table.insert(lines, "Permanent bonus: " .. (if #bonuses > 0 then table.concat(bonuses, ", ") else "none"))
	local sources = {}
	for _, sourceId in def.obtain or {} do
		table.insert(sources, GameConfig.Skills.Sources[sourceId] or sourceId)
	end
	table.insert(lines, "How to get: " .. (if def.starter then "Starter skill (everyone has it)" elseif #sources > 0 then table.concat(sources, ", ") else "not announced yet"))
	if def.requirements and def.requirements.level then
		table.insert(lines, `Requires level {def.requirements.level}`)
	end
	return table.concat(lines, "\n")
end

-- callbacks.onMessage(text): short feedback for the player (toast).
-- callbacks.equip(slot, abilityId?) -> { ok, reason }: asks the server (yields).
-- callbacks.setPassive(slot, abilityId?) -> { ok, reason }: asks the server (yields).
-- callbacks.questAction(action, questId) -> { ok, reason, quest, granted }: "Claim"
--   or "Activate", asked to the server (yields).
-- callbacks.onQuestsChanged(views): the quest views this window knows changed
--   (the controller derives the pending-reward counters from them).
function SkillsWindow.new(gui: ScreenGui, player: Player, callbacks)
	local self = {}
	local slotKeys, slotLevels = GameConfig.Controls.SlotKeys, GameConfig.Skills.SlotLevels
	local selected: string? = nil
	local quests: { [string]: any } = {} -- quest id -> view from the server
	local questBusy = false

	local root = Instance.new("Frame")
	root.Name = "SkillsWindow"
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Position = UDim2.fromScale(0.5, 0.5)
	root.Size = UDim2.fromOffset(WIDTH, HEIGHT)
	root.BackgroundColor3 = Theme.Background
	root.Visible = false
	root.ZIndex = WINDOW_ZINDEX
	root.Parent = gui
	Theme.corner(root, 14)
	Theme.stroke(root, Theme.Card, 2)
	local fit = Instance.new("UIScale") -- shrinks on small screens
	fit.Parent = root
	local function updateScale()
		local size = gui.AbsoluteSize
		fit.Scale = math.min(1, (size.X - 16) / WIDTH, (size.Y - 16) / HEIGHT)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateScale)
	updateScale()

	Theme.text(root, { Text = "Skills", Position = UDim2.fromOffset(PAD, 6), Size = UDim2.fromOffset(120, 24), Font = Theme.TitleFont, MaxSize = 20, XAlign = Enum.TextXAlignment.Left })
	local close = Instance.new("TextButton")
	close.Text = "X"
	close.Font = Theme.Font
	close.TextSize = 16
	close.TextColor3 = Theme.Text
	close.BackgroundColor3 = Theme.Card
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -PAD, 0, 6)
	close.Size = UDim2.fromOffset(28, 24)
	close.Parent = root
	Theme.corner(close, 8)

	local list = Instance.new("ScrollingFrame")
	list.Position = UDim2.fromOffset(PAD, 36)
	list.Size = UDim2.fromOffset(LIST_WIDTH, HEIGHT - 36 - SLOT_HEIGHT - PAD * 2)
	list.BackgroundColor3 = Theme.Panel
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 4
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.Parent = root
	Theme.corner(list, 8)
	local listLayout = Instance.new("UIListLayout")
	listLayout.Padding = UDim.new(0, 4)
	listLayout.Parent = list
	Theme.padding(list, 4)

	-- Details: the picked skill, then one block per quest that gives it.
	local details = Instance.new("ScrollingFrame")
	details.Position = UDim2.fromOffset(PAD * 2 + LIST_WIDTH, 36)
	details.Size = UDim2.fromOffset(WIDTH - LIST_WIDTH - PAD * 3, HEIGHT - 36 - SLOT_HEIGHT - PAD * 2)
	details.BackgroundTransparency = 1
	details.BorderSizePixel = 0
	details.ScrollBarThickness = 4
	details.AutomaticCanvasSize = Enum.AutomaticSize.Y
	details.CanvasSize = UDim2.new()
	details.Parent = root
	local detailsLayout = Instance.new("UIListLayout")
	detailsLayout.Padding = UDim.new(0, 8)
	detailsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	detailsLayout.Parent = details
	local detailsOrder = 0

	local function clearDetails()
		detailsOrder = 0
		for _, child in details:GetChildren() do
			if child ~= detailsLayout then
				child:Destroy()
			end
		end
	end

	local function addText(text: string, color: Color3)
		detailsOrder += 1
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Font = Theme.Font
		label.TextSize = DETAILS_TEXT_SIZE
		label.TextColor3 = color
		label.TextWrapped = true
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextYAlignment = Enum.TextYAlignment.Top
		label.AutomaticSize = Enum.AutomaticSize.Y
		label.Size = UDim2.new(1, -8, 0, 0)
		label.LayoutOrder = detailsOrder
		label.Text = text
		label.Parent = details
	end

	local refreshList -- defined below

	-- Provisional: the passive slot holding this skill (attribute Passives,
	-- written by the server), or the first empty one to try.
	local passiveBusy = false
	local function addPassiveButton(abilityId: string)
		local passives = string.split(player:GetAttribute("Passives") or "", ";")
		local holding = table.find(passives, abilityId)
		local slot = holding or table.find(passives, "") or 1
		detailsOrder += 1
		local button = Instance.new("TextButton")
		button.Size = UDim2.new(1, -8, 0, QUEST_BUTTON_HEIGHT)
		button.LayoutOrder = detailsOrder
		button.BackgroundColor3 = Theme.Panel
		button.Font = Theme.Font
		button.TextSize = DETAILS_TEXT_SIZE
		button.TextColor3 = Theme.Text
		button.Text = if holding then `Remove from passives (slot {holding})` else "Set as passive"
		button.Parent = details
		Theme.corner(button, 6)
		button.Activated:Connect(function()
			if passiveBusy then
				return
			end
			passiveBusy = true
			local result = callbacks.setPassive(slot, if holding then nil else abilityId)
			passiveBusy = false
			if type(result) ~= "table" or not result.ok then
				callbacks.onMessage(REASONS[type(result) == "table" and result.reason] or "Couldn't change the passives.")
			end
		end)
	end

	local function addQuestButton(text: string, action: string, questId: string)
		detailsOrder += 1
		local button = Instance.new("TextButton")
		button.Size = UDim2.new(1, -8, 0, QUEST_BUTTON_HEIGHT)
		button.LayoutOrder = detailsOrder
		button.BackgroundColor3 = Theme.Accent
		button.Font = Theme.Font
		button.TextSize = DETAILS_TEXT_SIZE
		button.TextColor3 = Theme.Text
		button.Text = text
		button.Parent = details
		Theme.corner(button, 6)
		button.Activated:Connect(function()
			if questBusy then
				return
			end
			questBusy = true
			local result = callbacks.questAction(action, questId)
			questBusy = false
			if type(result) ~= "table" or not result.ok then
				callbacks.onMessage(QuestText.reason(type(result) == "table" and result.reason))
				return
			end
			if type(result.quest) == "table" then
				quests[result.quest.id] = result.quest
				callbacks.onQuestsChanged(quests)
			end
			local received = type(result.granted) == "table" and QuestText.granted(result.granted)
			callbacks.onMessage(if action == "Claim" then (received or "Quest reward claimed.") else "Quest started!")
			refreshList()
		end)
	end

	-- Quests whose reward is this skill, in a stable order.
	local function questsFor(abilityId: string): { any }
		local list = {}
		for _, view in quests do
			if type(view.rewards) == "table" and type(view.rewards.abilities) == "table" and table.find(view.rewards.abilities, abilityId) then
				table.insert(list, view)
			end
		end
		table.sort(list, function(a, b)
			return a.id < b.id
		end)
		return list
	end

	local function ownedSet(): { [string]: boolean }
		local owned = {}
		for _, abilityId in string.split(player:GetAttribute("Skills") or "", ";") do
			owned[abilityId] = true
		end
		return owned
	end

	-- Catalog rows: every skill, owned or not. Test content only in development.
	local rows: { [string]: TextButton } = {}
	local rowDots: { [string]: (count: number) -> () } = {} -- red dot: a quest of this skill has a reward waiting
	local ids = {}
	for abilityId, def in Abilities do
		if not def.provisional or GameConfig.DevMode then
			table.insert(ids, abilityId)
		end
	end
	table.sort(ids)

	function refreshList()
		local owned = ownedSet()
		local waiting = QuestText.claimable(quests)
		local waitingSkills: { [string]: boolean } = {}
		for _, view in waiting do
			for _, abilityId in (type(view.rewards) == "table" and view.rewards.abilities) or {} do
				waitingSkills[abilityId] = true
			end
		end
		for _, abilityId in ids do
			rowDots[abilityId](if waitingSkills[abilityId] then 1 else 0)
			local def, row = Abilities[abilityId], rows[abilityId]
			local rarity = def.rarity and Rarities[def.rarity]
			row.Text = `{if owned[abilityId] then "" else Theme.LockIcon .. " "}{Theme.ElementIcons[def.element] or ""} {def.name}`
			row.TextColor3 = if not owned[abilityId] then Theme.Disabled elseif rarity then rarity.color else Theme.Text
			row.BackgroundColor3 = if abilityId == selected then Theme.Accent else Theme.Card
		end
		clearDetails()
		if #ids == 0 then
			addText("No skills exist yet.", Theme.Muted)
		elseif selected then
			addText(describe(selected, owned[selected] == true), (Abilities[selected].element and Elements[Abilities[selected].element]) or Theme.Muted)
			if owned[selected] and Abilities[selected].rarity then
				addPassiveButton(selected)
			end
			for _, view in questsFor(selected) do
				addText(QuestText.describe(view), Theme.Text)
				if view.canClaim then
					addQuestButton("Claim reward", "Claim", view.id)
				elseif view.canActivate then
					addQuestButton("Start quest", "Activate", view.id)
				end
			end
		else
			addText("Pick a skill to see it.\nThen click a slot below to equip it.\nClick a slot with nothing picked to empty it.", Theme.Muted)
			-- Every reward waiting, so whatever lit the indicator can be found
			-- here even when it is not tied to a skill of the list.
			if #waiting > 0 then
				addText(`Rewards waiting: {#waiting}`, Theme.Gold)
				for _, view in waiting do
					addText(QuestText.describe(view), Theme.Text)
					addQuestButton("Claim reward", "Claim", view.id)
				end
			end
		end
	end

	for index, abilityId in ids do
		local row = Instance.new("TextButton")
		row.Size = UDim2.new(1, -4, 0, ROW_HEIGHT)
		row.LayoutOrder = index
		row.Font = Theme.Font
		row.TextSize = 14
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.AutoButtonColor = false
		row.Parent = list
		Theme.corner(row, 6)
		Theme.padding(row, 6)
		rows[abilityId] = row
		rowDots[abilityId] = Badge.attach(row, true)
		row.Activated:Connect(function()
			selected = if selected == abilityId then nil else abilityId
			refreshList()
		end)
	end

	-- Slot buttons along the bottom.
	local slotButtons: { TextButton } = {}
	local slotWidth = (WIDTH - PAD * (#slotKeys + 1)) / #slotKeys
	local busy = false

	local function refreshSlots()
		local level = player:GetAttribute("Level") or 1
		local loadout = string.split(player:GetAttribute("Loadout") or "", ";")
		for slot, button in slotButtons do
			local def = loadout[slot] and Abilities[loadout[slot]]
			if level < slotLevels[slot] then
				button.Text = `{slotKeys[slot].Name}:  {Theme.LockIcon} level {slotLevels[slot]}`
				button.TextColor3 = Theme.Disabled
			else
				button.Text = `{slotKeys[slot].Name}:  {if def then def.name else "empty"}`
				button.TextColor3 = if def then Theme.Text else Theme.Muted
			end
		end
	end

	local function onSlot(slot: number)
		local level = player:GetAttribute("Level") or 1
		if busy then
			return
		elseif level < slotLevels[slot] then
			callbacks.onMessage(`This slot unlocks at level {slotLevels[slot]}.`)
			return
		end
		local current = string.split(player:GetAttribute("Loadout") or "", ";")[slot]
		local abilityId = if selected and selected ~= current then selected else nil
		if abilityId == nil and (current == nil or current == "") then
			callbacks.onMessage("Pick a skill first.")
			return
		end
		busy = true
		local result = callbacks.equip(slot, abilityId)
		busy = false
		if type(result) ~= "table" or not result.ok then
			callbacks.onMessage(REASONS[type(result) == "table" and result.reason] or "Couldn't change that slot.")
		end
	end

	for slot in slotKeys do
		local button = Instance.new("TextButton")
		button.Position = UDim2.fromOffset(PAD + (slot - 1) * (slotWidth + PAD), HEIGHT - SLOT_HEIGHT - PAD)
		button.Size = UDim2.fromOffset(slotWidth, SLOT_HEIGHT)
		button.BackgroundColor3 = Theme.Panel
		button.Font = Theme.Font
		button.TextSize = 14
		button.Parent = root
		Theme.corner(button, 8)
		slotButtons[slot] = button
		button.Activated:Connect(function()
			onSlot(slot)
		end)
	end

	player:GetAttributeChangedSignal("Skills"):Connect(refreshList)
	player:GetAttributeChangedSignal("Passives"):Connect(refreshList)
	player:GetAttributeChangedSignal("Loadout"):Connect(refreshSlots)
	player:GetAttributeChangedSignal("Level"):Connect(refreshSlots)
	refreshList()
	refreshSlots()

	-- Every quest view the server lets this player see (replaces what was known).
	function self.setQuests(views: { any })
		table.clear(quests)
		for _, view in views do
			if type(view) == "table" and type(view.id) == "string" then
				quests[view.id] = view
			end
		end
		callbacks.onQuestsChanged(quests)
		refreshList()
	end

	-- One quest changed (progress, completion, a secret quest revealed).
	function self.updateQuest(view: any)
		if type(view) == "table" and type(view.id) == "string" then
			quests[view.id] = view
			callbacks.onQuestsChanged(quests)
			refreshList()
		end
	end

	function self.isOpen(): boolean
		return root.Visible
	end

	function self.open()
		root.Visible = true
	end

	function self.close()
		root.Visible = false
	end

	function self.toggle()
		root.Visible = not root.Visible
	end

	close.Activated:Connect(self.close)
	return self
end

return SkillsWindow
