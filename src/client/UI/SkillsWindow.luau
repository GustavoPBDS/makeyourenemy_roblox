-- PROVISIONAL Skills window (contract docs/design-v2/PHASE1_CONTRACT.md section 10.2):
-- every skill of the catalog, the substats of the picked skill (quality, value at
-- 100% and value applied now: 100% active, 20% passive, 0% otherwise), the four
-- active slots and the twenty passive slots (locked ones show their level), the
-- collection milestones per rarity, coins and Reforge Crystals, and the substat
-- reroll (cost, explicit confirmation, current x new comparison, accept / keep).
--
-- Display and requests only. Every number comes from the server picture
-- (GetSkillDetails, through callbacks.getDetails); nothing is computed here but
-- the formatting. Changes go through EquipSkill, SetPassive and Reroll, which the
-- server validates; the window is then refreshed from the server. While a request
-- is running every action button is disabled (S2). A Start always carries the
-- revision of the last answer; StaleRequest refreshes the window and is never
-- repeated by itself.
--
-- How to use: pick a skill, then click a Z/X/C/V slot to equip it or a P slot to
-- make it passive. Clicking a slot with nothing picked (or with the skill it
-- already holds) empties it. A picked skill also shows the quests that give it,
-- with the button to claim or start them. Progress is never sent from here.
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

local WIDTH, HEIGHT = 760, 500
local TITLE_HEIGHT = 40
local LIST_WIDTH = 210
local ROW_HEIGHT = 28
local ACTIVE_HEIGHT = 34
local PASSIVE_HEIGHT = 24
local PASSIVES_PER_ROW = 10
local GAP = 4
local PAD = 10
local WINDOW_ZINDEX = 10
local DETAILS_TEXT_SIZE = 14
local BUTTON_HEIGHT = 28
local CRYSTAL_ICON = "💎" -- emoji placeholder, like the other Theme icons
local MILESTONES = "\0milestones" -- list entry that is not a skill
local DETAILS_RETRY = (GameConfig.Skills.DetailsCooldown or 0.5) + 0.1

-- Bottom area: active slots, then two rows of passive slots; the body ends above it.
local SLOTS_TOP = HEIGHT - PAD - 2 * PASSIVE_HEIGHT - 2 * GAP - ACTIVE_HEIGHT
local BODY_TOP = TITLE_HEIGHT
local BODY_HEIGHT = SLOTS_TOP - PAD - BODY_TOP

local REASONS = {
	TooFast = "Wait a moment!",
	NotReady = "Your data is still loading.",
	SlotLocked = "That slot is still locked.",
	InCombat = "You can't change skills during a battle.",
	NotOwned = "You don't have this skill yet.",
	UnknownSkill = "That skill isn't available.",
	InvalidSlot = "That slot doesn't exist.",
	NotEligible = "This skill has no substats to use here.",
	SystemOff = "Substats are off right now.",
	NotPersistent = "Rerolls need a saved session (nothing was spent).",
	InsufficientCoins = "Not enough coins.",
	InsufficientResource = "You need a Reforge Crystal.",
	Pending = "A reroll is already waiting for your choice.",
	PendingUnusable = "A reroll is stuck. Please contact support.",
	NoPending = "That choice was already resolved.",
	StaleRequest = "Your data changed. Check it and confirm again.",
	InvalidRequest = "That request isn't valid.",
}

local ROLE_TEXT = {
	active = "Active: substats at 100%",
	passive = "Passive: substats at 20%",
	passiveClosed = "In a locked passive slot: gives nothing now (0%)",
	none = "No role: gives no bonus now (0%)",
}

local SkillsWindow = {}

-- "1.5", "0.02", "12" (at most three decimals, no trailing zeros).
local function number(value: number): string
	local text = string.format("%.3f", value)
	text = string.gsub(text, "0+$", "")
	text = string.gsub(text, "%.$", "")
	return text
end

-- "+2% Max HP", "+0.25 Speed": kind and value always come from the server.
local function formatBonus(stat: string, kind: string?, value: number): string
	local label = ProgressionPanel.STAT_LABELS[stat]
	local name = if label then label[1] else tostring(stat)
	local isFraction = kind == "percent" or (label ~= nil and label[2])
	local amount = if isFraction then number(value * 100) .. "%" else number(value)
	return `{if value >= 0 then "+" else ""}{amount} {name}`
end

local function shareText(share: number): string
	return `{number((share or 0) * 100)}%`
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

local function skillName(abilityId: string?): string
	local def = abilityId and Abilities[abilityId]
	return if def then def.name else tostring(abilityId)
end

-- callbacks.onMessage(text): short feedback for the player (toast).
-- callbacks.getDetails() -> server picture (GetSkillDetails) or { ok = false, reason } (yields).
-- callbacks.equip(slot, abilityId?) / callbacks.setPassive(slot, abilityId?) -> { ok, reason } (yields).
-- callbacks.reroll(action, arg?, rev?) -> { ok, reason, pending, confirmed, rev } (yields).
-- callbacks.onDetails(details): the controller mirrors coins and the pending indicator.
-- callbacks.questAction(action, questId) -> { ok, reason, quest, granted }: "Claim"
--   or "Activate", asked to the server (yields).
-- callbacks.onQuestsChanged(views): the quest views this window knows changed
--   (the controller derives the pending-reward counters from them).
function SkillsWindow.new(gui: ScreenGui, player: Player, callbacks)
	local self = {}
	local slotKeys = GameConfig.Controls.SlotKeys
	local selected: string? = nil
	local quests: { [string]: any } = {} -- quest id -> view from the server
	local data: any = nil -- last GetSkillDetails picture
	local busy = false -- a change request is running: every action button is off
	local confirming: string? = nil -- skill whose reroll cost is being confirmed
	local note: string? = nil -- inline status of the last reroll answer
	local fetching, fetchAgain = false, false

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
		fit.Scale = math.max(0.3, math.min(1, (size.X - 16) / WIDTH, (size.Y - 16) / HEIGHT))
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateScale)
	updateScale()

	Theme.text(root, { Text = "Skills", Position = UDim2.fromOffset(PAD, 8), Size = UDim2.fromOffset(120, 24), Font = Theme.TitleFont, MaxSize = 20, XAlign = Enum.TextXAlignment.Left })
	local wallet = Theme.text(root, { Text = "", Position = UDim2.fromOffset(140, 8), Size = UDim2.fromOffset(WIDTH - 140 - 50, 24), MaxSize = 16, XAlign = Enum.TextXAlignment.Right, Color = Theme.Gold })
	wallet.Name = "Wallet"
	local close = Instance.new("TextButton")
	close.Name = "Close"
	close.Text = "X"
	close.Font = Theme.Font
	close.TextSize = 16
	close.TextColor3 = Theme.Text
	close.BackgroundColor3 = Theme.Card
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -PAD, 0, 8)
	close.Size = UDim2.fromOffset(28, 24)
	close.Parent = root
	Theme.corner(close, 8)

	-- Body: the list and the details, both clipped, both ending above the slots.
	local list = Instance.new("ScrollingFrame")
	list.Name = "List"
	list.Position = UDim2.fromOffset(PAD, BODY_TOP)
	list.Size = UDim2.fromOffset(LIST_WIDTH, BODY_HEIGHT)
	list.BackgroundColor3 = Theme.Panel
	list.BorderSizePixel = 0
	list.ClipsDescendants = true
	list.ScrollBarThickness = 4
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.Parent = root
	Theme.corner(list, 8)
	local listLayout = Instance.new("UIListLayout")
	listLayout.Padding = UDim.new(0, GAP)
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Parent = list
	Theme.padding(list, 4)

	local details = Instance.new("ScrollingFrame")
	details.Name = "Details"
	details.Position = UDim2.fromOffset(PAD * 2 + LIST_WIDTH, BODY_TOP)
	details.Size = UDim2.fromOffset(WIDTH - LIST_WIDTH - PAD * 3, BODY_HEIGHT)
	details.BackgroundTransparency = 1
	details.BorderSizePixel = 0
	details.ClipsDescendants = true
	details.ScrollBarThickness = 6
	details.AutomaticCanvasSize = Enum.AutomaticSize.Y
	details.CanvasSize = UDim2.new()
	details.Parent = root
	local detailsLayout = Instance.new("UIListLayout")
	detailsLayout.Padding = UDim.new(0, 6)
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

	local function makeLabel(parent: Instance, text: string, color: Color3): TextLabel
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Font = Theme.Font
		label.TextSize = DETAILS_TEXT_SIZE
		label.TextColor3 = color
		label.TextWrapped = true
		label.RichText = false
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextYAlignment = Enum.TextYAlignment.Top
		label.AutomaticSize = Enum.AutomaticSize.Y
		label.Size = UDim2.new(1, -8, 0, 0)
		label.Text = text
		label.Parent = parent
		return label
	end

	local function addText(text: string, color: Color3)
		detailsOrder += 1
		makeLabel(details, text, color).LayoutOrder = detailsOrder
	end

	-- A details button; disabled ones are grey and do nothing.
	local function addButton(text: string, color: Color3, enabled: boolean, onClick: () -> ())
		detailsOrder += 1
		local button = Instance.new("TextButton")
		button.Size = UDim2.new(1, -8, 0, BUTTON_HEIGHT)
		button.LayoutOrder = detailsOrder
		button.BackgroundColor3 = if enabled then color else Theme.Card
		button.AutoButtonColor = enabled
		button.Font = Theme.Font
		button.TextSize = DETAILS_TEXT_SIZE
		button.TextColor3 = if enabled then Theme.Text else Theme.Disabled
		button.Text = text
		button.Parent = details
		Theme.corner(button, 6)
		button.Activated:Connect(function()
			if enabled and not busy then
				onClick()
			end
		end)
		return button
	end

	-- Two columns side by side (current x new).
	local function addColumns(left: string, right: string)
		detailsOrder += 1
		local row = Instance.new("Frame")
		row.BackgroundColor3 = Theme.Panel
		row.Size = UDim2.new(1, -8, 0, 0)
		row.AutomaticSize = Enum.AutomaticSize.Y
		row.LayoutOrder = detailsOrder
		row.Parent = details
		Theme.corner(row, 6)
		Theme.padding(row, 6)
		local a = makeLabel(row, left, Theme.Muted)
		a.Size = UDim2.new(0.5, -4, 0, 0)
		local b = makeLabel(row, right, Theme.Text)
		b.Size = UDim2.new(0.5, -4, 0, 0)
		b.Position = UDim2.new(0.5, 4, 0, 0)
	end

	---------------------------------------------------------------- server picture
	local render -- defined below

	local function skillInfo(abilityId: string?): any?
		if not data or not abilityId then
			return nil
		end
		for _, skill in data.skills do
			if skill.id == abilityId then
				return skill
			end
		end
		return nil
	end

	-- Asks the server for the picture; one request at a time, TooFast retried once the interval passed.
	local function refresh()
		if fetching then
			fetchAgain = true
			return
		end
		fetching = true
		task.spawn(function()
			local result = callbacks.getDetails()
			fetching = false
			if type(result) == "table" and result.ok then
				data = result
				callbacks.onDetails(result)
				render()
			elseif type(result) == "table" and result.reason == "TooFast" then
				fetchAgain = true
			end
			if fetchAgain then
				fetchAgain = false
				task.delay(DETAILS_RETRY, refresh)
			end
		end)
	end

	-- Runs one change request with every button off, then refreshes from the server.
	local function act(request: () -> any, onResult: (result: any) -> ())
		if busy then
			return
		end
		busy = true
		render()
		local result = request()
		busy = false
		onResult(result)
		render()
		refresh()
	end

	local function reasonText(result: any, fallback: string): string
		return REASONS[type(result) == "table" and result.reason] or fallback
	end

	---------------------------------------------------------------- reroll
	local function startReroll(abilityId: string)
		act(function()
			return callbacks.reroll("Start", abilityId, data.reroll.rev)
		end, function(result)
			confirming = nil
			if type(result) ~= "table" then
				callbacks.onMessage("Couldn't reach the server. Nothing was confirmed.")
			elseif result.ok then
				note = "New substats rolled. Compare and choose."
			elseif result.reason == "NotConfirmed" then
				note = "Paid; the new roll is saved here but the save is not confirmed yet."
				callbacks.onMessage(note)
			elseif result.reason == "Pending" and type(result.pending) == "table" then
				selected = result.pending.abilityId
				callbacks.onMessage(REASONS.Pending)
			else
				callbacks.onMessage(reasonText(result, "Couldn't reroll."))
			end
		end)
	end

	local function resolveReroll(action: string, txn: string)
		act(function()
			return callbacks.reroll(action, txn)
		end, function(result)
			if type(result) ~= "table" then
				callbacks.onMessage("Couldn't reach the server.")
			elseif result.ok then
				local done = if action == "Accept" then "New substats applied." else "Kept your current substats."
				note = if result.confirmed then nil else done .. " Save not confirmed yet."
				callbacks.onMessage(note or done)
			else
				callbacks.onMessage(reasonText(result, "Couldn't do that."))
			end
		end)
	end

	local function statLines(title: string, stats: { any }, share: number): string
		local lines = { title }
		if #stats == 0 then
			table.insert(lines, "(none)")
		end
		for _, entry in stats do
			table.insert(lines, `{formatBonus(entry.stat, entry.kind, entry.applied)}  (q {number(entry.q / 100)}%, {formatBonus(entry.stat, entry.kind, entry.full)} at 100%)`)
		end
		table.insert(lines, `Applied at {shareText(share)}`)
		return table.concat(lines, "\n")
	end

	-- The visible pending: comparison, or the C2 discard for an unusable one.
	local function addPendingBlock(abilityId: string)
		local reroll = data.reroll
		local pending = reroll.pending
		if pending.unusable then
			addText(`Reroll of {skillName(pending.abilityId)}: this choice can't be applied.`, Theme.Accent)
			addButton("Discard (no refund)", Theme.Card, not busy, function()
				resolveReroll("Decline", pending.txn)
			end)
			return
		end
		local compare = reroll.compare
		addText(`Reroll waiting for your choice (role now: {compare and ROLE_TEXT[compare.role] or "?"})`, Theme.Gold)
		if note then
			addText(note, Theme.Gold)
		end
		if compare and compare.abilityId == abilityId then
			addColumns(statLines("Current", compare.current, compare.share), statLines("New", compare.candidate, compare.share))
		end
		addButton("Accept new substats", Theme.Accent, not busy, function()
			resolveReroll("Accept", pending.txn)
		end)
		addButton("Keep current substats", Theme.Card, not busy, function()
			resolveReroll("Decline", pending.txn)
		end)
	end

	local function addRerollBlock(abilityId: string, skill: any)
		local reroll = data.reroll
		local pending = reroll.pending
		if reroll.unusable and not pending then
			addText(REASONS.PendingUnusable, Theme.Accent)
			return
		elseif pending and pending.abilityId == abilityId then
			addPendingBlock(abilityId)
			return
		elseif pending then
			addText(`A reroll of {skillName(pending.abilityId)} is waiting for your choice.`, Theme.Gold)
			addButton("Open it", Theme.Card, not busy, function()
				selected = pending.abilityId
				render()
			end)
			return
		end
		local coins = reroll.costs[skill.rarity]
		if not skill.eligible or not coins then
			return
		end
		addText(`Reroll: {coins} coins + {reroll.crystalCost} Reforge Crystal (you have {reroll.coins} coins, {reroll.crystals} {CRYSTAL_ICON}). Spent whether you keep the new roll or not.`, Theme.Muted)
		local blocker = if not data.systemOn then REASONS.SystemOff
			elseif not reroll.saved then REASONS.NotPersistent
			elseif reroll.coins < coins then REASONS.InsufficientCoins
			elseif reroll.crystals < reroll.crystalCost then REASONS.InsufficientResource
			else nil
		if confirming == abilityId and not blocker then
			addText(`Spend {coins} coins and {reroll.crystalCost} Reforge Crystal on {skillName(abilityId)}? This can't be undone.`, Theme.Gold)
			addButton("Confirm reroll", Theme.Accent, not busy, function()
				startReroll(abilityId)
			end)
			addButton("Cancel", Theme.Card, not busy, function()
				confirming = nil
				render()
			end)
			return
		end
		if blocker then
			addText(blocker, Theme.Muted)
		end
		addButton("Reroll substats…", Theme.Accent, blocker == nil and not busy, function()
			confirming = abilityId
			render()
		end)
	end

	---------------------------------------------------------------- details
	local addQuestButton -- defined below

	-- Quests whose reward is this skill, in a stable order.
	local function questsFor(abilityId: string): { any }
		local found = {}
		for _, view in quests do
			if type(view.rewards) == "table" and type(view.rewards.abilities) == "table" and table.find(view.rewards.abilities, abilityId) then
				table.insert(found, view)
			end
		end
		table.sort(found, function(a, b)
			return a.id < b.id
		end)
		return found
	end

	local function renderMilestones()
		addText("Collection milestones: every 10 skills of one rarity give a bonus to all seven stats.", Theme.Gold)
		if not data then
			addText("Loading…", Theme.Muted)
			return
		end
		for _, milestone in data.milestones do
			local rarity = Rarities[milestone.rarity]
			local bonus = {}
			for _, modifier in milestone.modifiers do
				table.insert(bonus, formatBonus(modifier.stat, modifier.kind, modifier.value))
			end
			addText(`{milestone.rarity}: {milestone.owned} owned · {milestone.reached} milestone(s) · next in {milestone.next}`, if rarity then rarity.color else Theme.Text)
			addText(if #bonus > 0 then "Bonus now: " .. table.concat(bonus, ", ") else "Bonus now: none", Theme.Muted)
		end
	end

	local function renderSkill(abilityId: string)
		local skill = skillInfo(abilityId)
		local def = Abilities[abilityId]
		addText(describe(abilityId, skill ~= nil), (def.element and Elements[def.element]) or Theme.Muted)
		if skill then
			local where = if skill.role == "active" and skill.slot then ` ({slotKeys[skill.slot].Name})`
				elseif skill.slot then ` (passive slot {skill.slot})`
				else ""
			addText(ROLE_TEXT[skill.role] .. where, if skill.role == "active" or skill.role == "passive" then Theme.Gold else Theme.Muted)
			if #skill.stats > 0 then
				local lines = { "Substats (applied now · quality · value at 100%):" }
				for _, entry in skill.stats do
					table.insert(lines, `{formatBonus(entry.stat, entry.kind, entry.applied)}  ·  q {number(entry.q / 100)}%  ·  {formatBonus(entry.stat, entry.kind, entry.full)}`)
				end
				addText(table.concat(lines, "\n"), Theme.Text)
			elseif not skill.eligible then
				addText("No substats (starter or test skill).", Theme.Muted)
			end
			if skill.eligible then
				addText("Click Z/X/C/V below to equip it, or a P slot to make it passive.", Theme.Muted)
				addRerollBlock(abilityId, skill)
			end
		end
		for _, view in questsFor(abilityId) do
			addText(QuestText.describe(view), Theme.Text)
			if view.canClaim then
				addQuestButton("Claim reward", "Claim", view.id)
			elseif view.canActivate then
				addQuestButton("Start quest", "Activate", view.id)
			end
		end
	end

	local function renderDetails()
		clearDetails()
		local waiting = QuestText.claimable(quests)
		if selected == MILESTONES then
			renderMilestones()
		elseif selected and Abilities[selected] then
			renderSkill(selected)
		else
			addText("Pick a skill to see its substats.\nThen click Z/X/C/V to equip it or a P slot to make it passive.\nClick a slot with nothing picked to empty it.", Theme.Muted)
			if data and data.reroll.pending then
				addRerollBlock(data.reroll.pending.abilityId, skillInfo(data.reroll.pending.abilityId) or { eligible = false })
			end
			if #waiting > 0 then
				addText(`Rewards waiting: {#waiting}`, Theme.Gold)
				for _, view in waiting do
					addText(QuestText.describe(view), Theme.Text)
					addQuestButton("Claim reward", "Claim", view.id)
				end
			end
		end
	end

	---------------------------------------------------------------- list
	local rows: { [string]: TextButton } = {}
	local rowDots: { [string]: (count: number) -> () } = {}
	local ids = {}
	for abilityId, def in Abilities do
		if not def.provisional or GameConfig.DevMode then
			table.insert(ids, abilityId)
		end
	end
	table.sort(ids)

	local function makeRow(key: string, order: number): TextButton
		local row = Instance.new("TextButton")
		row.Name = if key == MILESTONES then "Milestones" else key
		row.Size = UDim2.new(1, -4, 0, ROW_HEIGHT)
		row.LayoutOrder = order
		row.Font = Theme.Font
		row.TextSize = 13
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.TextTruncate = Enum.TextTruncate.AtEnd
		row.AutoButtonColor = false
		row.Parent = list
		Theme.corner(row, 6)
		Theme.padding(row, 6)
		rows[key] = row
		row.Activated:Connect(function()
			selected = if selected == key then nil else key
			confirming = nil
			note = nil
			render()
		end)
		return row
	end
	makeRow(MILESTONES, 0)
	for index, abilityId in ids do
		rowDots[abilityId] = Badge.attach(makeRow(abilityId, index), true)
	end

	local function roleTag(skill: any?): string
		if not skill then
			return ""
		elseif skill.role == "active" and skill.slot then
			return `[{slotKeys[skill.slot].Name}] `
		elseif skill.role == "passive" then
			return `[P{skill.slot}] `
		elseif skill.role == "passiveClosed" then
			return `[P{skill.slot}{Theme.LockIcon}] `
		end
		return ""
	end

	local function renderList()
		local owned = {}
		for _, abilityId in string.split(player:GetAttribute("Skills") or "", ";") do
			owned[abilityId] = true
		end
		local waitingSkills: { [string]: boolean } = {}
		for _, view in QuestText.claimable(quests) do
			for _, abilityId in (type(view.rewards) == "table" and view.rewards.abilities) or {} do
				waitingSkills[abilityId] = true
			end
		end
		local milestones = rows[MILESTONES]
		milestones.Text = "★ Collection milestones"
		milestones.TextColor3 = Theme.Gold
		milestones.BackgroundColor3 = if selected == MILESTONES then Theme.Accent else Theme.Card
		local pendingId = data and data.reroll.pending and data.reroll.pending.abilityId
		for _, abilityId in ids do
			rowDots[abilityId](if waitingSkills[abilityId] or abilityId == pendingId then 1 else 0)
			local def, row = Abilities[abilityId], rows[abilityId]
			local rarity = def.rarity and Rarities[def.rarity]
			local isOwned = owned[abilityId] or skillInfo(abilityId) ~= nil
			row.Text = `{if isOwned then "" else Theme.LockIcon .. " "}{roleTag(skillInfo(abilityId))}{Theme.ElementIcons[def.element] or ""} {def.name}`
			row.TextColor3 = if abilityId == selected then Theme.Text -- readable on the highlight
				elseif not isOwned then Theme.Disabled
				elseif rarity then rarity.color
				else Theme.Text
			row.BackgroundColor3 = if abilityId == selected then Theme.Accent else Theme.Card
		end
	end

	---------------------------------------------------------------- slots
	local activeButtons: { TextButton } = {}
	local passiveButtons: { TextButton } = {}

	local function slotButton(x: number, y: number, width: number, height: number, textSize: number): TextButton
		local button = Instance.new("TextButton")
		button.Position = UDim2.fromOffset(x, y)
		button.Size = UDim2.fromOffset(width, height)
		button.BackgroundColor3 = Theme.Panel
		button.Font = Theme.Font
		button.TextSize = textSize
		button.TextTruncate = Enum.TextTruncate.AtEnd
		button.Parent = root
		Theme.corner(button, 6)
		return button
	end

	local function holder(role: string, slot: number): string?
		if not data then
			return nil
		end
		for _, skill in data.skills do
			if skill.slot == slot and (if role == "active" then skill.role == "active" else skill.role == "passive" or skill.role == "passiveClosed") then
				return skill.id
			end
		end
		return nil
	end

	local function renderSlots()
		local slots = data and data.slots
		for slot, button in activeButtons do
			local key = slotKeys[slot].Name
			local level = slots and slots.activeLevels[slot]
			local current = holder("active", slot)
			if not slots then
				button.Text = `{key}: …`
				button.TextColor3 = Theme.Muted
			elseif slot > slots.activeOpen then
				button.Text = `{key}: {Theme.LockIcon} level {level}`
				button.TextColor3 = Theme.Disabled
			else
				button.Text = `{key}: {if current then skillName(current) else "empty"}`
				button.TextColor3 = if current then Theme.Text else Theme.Muted
			end
			button.AutoButtonColor = not busy
		end
		for slot, button in passiveButtons do
			local current = holder("passive", slot)
			if not slots then
				button.Text = `P{slot}`
				button.TextColor3 = Theme.Muted
			elseif slot > slots.passiveOpen then
				button.Text = `{Theme.LockIcon} L{slots.passiveLevels[slot]}{if current then " " .. skillName(current) else ""}`
				button.TextColor3 = Theme.Disabled
			else
				button.Text = if current then `P{slot} {skillName(current)}` else `P{slot}`
				button.TextColor3 = if current then Theme.Gold else Theme.Muted
			end
			button.AutoButtonColor = not busy
		end
	end

	-- Equip / make passive the picked skill, or empty the slot.
	local function onSlot(role: string, slot: number)
		local slots = data and data.slots
		if busy or not slots then
			return
		end
		local open = if role == "active" then slots.activeOpen else slots.passiveOpen
		local level = if role == "active" then slots.activeLevels[slot] else slots.passiveLevels[slot]
		if slot > open then
			callbacks.onMessage(`This slot unlocks at level {level}.`)
			return
		end
		local current = holder(role, slot)
		local abilityId = if selected and selected ~= MILESTONES and selected ~= current then selected else nil
		if abilityId == nil and current == nil then
			callbacks.onMessage("Pick a skill first.")
			return
		end
		act(function()
			return if role == "active" then callbacks.equip(slot, abilityId) else callbacks.setPassive(slot, abilityId)
		end, function(result)
			if type(result) ~= "table" or not result.ok then
				callbacks.onMessage(reasonText(result, "Couldn't change that slot."))
			end
		end)
	end

	local activeWidth = (WIDTH - PAD * 2 - GAP * (#slotKeys - 1)) / #slotKeys
	for slot in slotKeys do
		local button = slotButton(PAD + (slot - 1) * (activeWidth + GAP), SLOTS_TOP, activeWidth, ACTIVE_HEIGHT, 14)
		button.Name = `Active{slot}`
		activeButtons[slot] = button
		button.Activated:Connect(function()
			onSlot("active", slot)
		end)
	end
	local passiveCount = #GameConfig.Skills.PassiveSlotLevels
	local passiveWidth = (WIDTH - PAD * 2 - GAP * (PASSIVES_PER_ROW - 1)) / PASSIVES_PER_ROW
	for slot = 1, passiveCount do
		local column, line = (slot - 1) % PASSIVES_PER_ROW, (slot - 1) // PASSIVES_PER_ROW
		local y = SLOTS_TOP + ACTIVE_HEIGHT + GAP + line * (PASSIVE_HEIGHT + GAP)
		local button = slotButton(PAD + column * (passiveWidth + GAP), y, passiveWidth, PASSIVE_HEIGHT, 11)
		button.Name = `Passive{slot}`
		passiveButtons[slot] = button
		button.Activated:Connect(function()
			onSlot("passive", slot)
		end)
	end

	---------------------------------------------------------------- quests
	local questBusy = false
	function addQuestButton(text: string, action: string, questId: string)
		addButton(text, Theme.Accent, not questBusy, function()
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
			render()
			refresh()
		end)
	end

	---------------------------------------------------------------- render
	function render()
		if data then
			wallet.Text = `{Theme.CoinIcon} {data.reroll.coins}    {CRYSTAL_ICON} {data.reroll.crystals} Reforge Crystal{if data.reroll.crystals == 1 then "" else "s"}`
		end
		renderList()
		renderSlots()
		renderDetails()
	end

	-- The server picture follows what the server publishes; asked only while open
	-- (opening always asks again).
	local function changed()
		if root.Visible then
			refresh()
		end
	end
	for _, attribute in { "Skills", "Loadout", "Passives", "Level", "Resource_ReforgeCrystal" } do
		player:GetAttributeChangedSignal(attribute):Connect(changed)
	end
	render()

	-- Every quest view the server lets this player see (replaces what was known).
	function self.setQuests(views: { any })
		table.clear(quests)
		for _, view in views do
			if type(view) == "table" and type(view.id) == "string" then
				quests[view.id] = view
			end
		end
		callbacks.onQuestsChanged(quests)
		render()
	end

	-- One quest changed (progress, completion, a secret quest revealed).
	function self.updateQuest(view: any)
		if type(view) == "table" and type(view.id) == "string" then
			quests[view.id] = view
			callbacks.onQuestsChanged(quests)
			render()
		end
	end

	-- A picture asked by the controller (on join): a waiting reroll opens on its skill.
	function self.setDetails(picture: any)
		if type(picture) == "table" and picture.ok then
			data = picture
			if data.reroll.pending and selected == nil then
				selected = data.reroll.pending.abilityId
			end
			render()
		end
	end

	function self.isOpen(): boolean
		return root.Visible
	end

	function self.open()
		root.Visible = true
		note = nil
		if data and data.reroll.pending and selected == nil then
			selected = data.reroll.pending.abilityId
		end
		refresh() -- reopening always asks the server again (the saved candidate, exactly)
		render()
	end

	function self.close()
		root.Visible = false
		confirming = nil
	end

	function self.toggle()
		if root.Visible then
			self.close()
		else
			self.open()
		end
	end

	close.Activated:Connect(self.close)
	return self
end

return SkillsWindow
