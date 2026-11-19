-- PROVISIONAL daily missions window (Phase 3, contract section 7): today's
-- missions with progress and reward, the 7-day cycle, missed days and the time
-- until the next reset. Everything is GetDaily's answer; rewards are granted
-- automatically by the server (there is nothing to claim here). Asked when
-- opened, when DailyUpdate arrives while open and when the day ends; never
-- faster than the server's DailyCooldown.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Consumables = require(Config:WaitForChild("Consumables"))
local Daily = require(Config:WaitForChild("Daily"))
local GameConfig = require(Config:WaitForChild("GameConfig"))
local Resources = require(Config:WaitForChild("Resources"))
local EconomyText = require(script.Parent.EconomyText)
local Panel = require(script.Parent.Panel)
local Theme = require(script.Parent.Theme)

local WIDTH, HEIGHT = 540, 480
local MIN_GAP = GameConfig.Economy.DailyCooldown + 0.05
local BOUNDARY_SLACK = 2 -- seconds after midnight before asking (the server checks every second)
local DAY_BOX = 46

local DailyWindow = {}

local function resourceName(resourceId: string): string
	local potion = Consumables.Potions[resourceId]
	if potion then
		return `Poção de {EconomyText.potion(potion.type, potion.tier)}`
	end
	local def = Resources.Definitions[resourceId]
	return if def then def.name else resourceId
end

local function bonusText(bonus: any): string
	if type(bonus) ~= "table" then
		return "-"
	end
	local parts = {}
	if type(bonus.coins) == "number" and bonus.coins > 0 then
		table.insert(parts, `{Theme.CoinIcon} {bonus.coins}`)
	end
	if type(bonus.xp) == "number" and bonus.xp > 0 then
		table.insert(parts, `{bonus.xp} XP`)
	end
	if type(bonus.item) == "string" then
		table.insert(parts, resourceName(bonus.item))
	end
	if type(bonus.resources) == "table" then
		for resourceId, amount in bonus.resources do
			table.insert(parts, `{amount}× {resourceName(resourceId)}`)
		end
	end
	return if #parts > 0 then table.concat(parts, " + ") else "-"
end

-- callbacks.get() -> GetDaily answer (nil on failure).
function DailyWindow.new(gui: ScreenGui, callbacks)
	local self = {}
	local provisional = next(Daily.Pool) == nil and GameConfig.DevMode == true
	local panel = Panel.window(gui, {
		name = "DailyWindow",
		title = "Missões diárias",
		badge = if provisional then "PROVISÓRIO (DevMode): catálogo de teste, recompensas provisórias" else nil,
		width = WIDTH,
		height = HEIGHT,
	})
	local shown: any = nil
	local countdowns: { { label: TextLabel, endsAt: number, prefix: string } } = {}
	local generation = 0
	local refresh: () -> ()

	local function cycleCard(view: any, order: number)
		local cycle = view.cycle
		if type(cycle) ~= "table" then
			return
		end
		local card = Panel.card(panel.list, order, nil)
		Panel.label(card, `Ciclo {cycle.number} · {cycle.n}/{cycle.length} dias concluídos`, Panel.TEXT_SIZE, Theme.Text, 1)
		local strip = Instance.new("Frame")
		strip.Name = "Days"
		strip.BackgroundTransparency = 1
		strip.Size = UDim2.new(1, 0, 0, DAY_BOX)
		strip.LayoutOrder = 2
		strip.Parent = card
		local list = Instance.new("UIListLayout")
		list.FillDirection = Enum.FillDirection.Horizontal
		list.SortOrder = Enum.SortOrder.LayoutOrder
		list.Padding = UDim.new(0, 6)
		list.Parent = strip
		for day = 1, cycle.length do
			local box = Instance.new("TextLabel")
			box.Name = `Day{day}`
			box.Size = UDim2.fromOffset(DAY_BOX, DAY_BOX)
			box.LayoutOrder = day
			local done = day <= cycle.n
			box.BackgroundColor3 = if done then Panel.GOOD_COLOR elseif day == cycle.length then Theme.Gold else Theme.Panel
			box.Font = Theme.Font
			box.TextSize = Panel.SMALL_SIZE
			box.TextColor3 = if done or day == cycle.length then Theme.Background else Theme.Text
			box.Text = if done then `✔\n{day}` else `Dia\n{day}`
			box.Parent = strip
			Theme.corner(box, 8)
		end
		local missedColor = if cycle.missed >= cycle.maxMissed then Panel.WARN_COLOR else Theme.Muted
		local rule = if cycle.missed >= cycle.maxMissed then "a próxima falta reinicia o ciclo" else `mais de {cycle.maxMissed} faltas reiniciam o ciclo`
		Panel.label(card, `Faltas neste ciclo: {cycle.missed}/{cycle.maxMissed} ({rule})`, Panel.SMALL_SIZE, missedColor, 3)
		if cycle.n == 0 then
			Panel.label(card, "O ciclo começa no primeiro dia concluído; antes disso não há faltas.", Panel.SMALL_SIZE, Theme.Muted, 4)
		end
		local done = 0
		for _, mission in view.missions or {} do
			if mission.done then
				done += 1
			end
		end
		if cycle.countedToday then
			Panel.label(card, "Hoje já contou para o ciclo ✔", Panel.SMALL_SIZE, Panel.GOOD_COLOR, 5)
		else
			Panel.label(card, `Hoje: {done}/{view.required} missões para contar o dia`, Panel.SMALL_SIZE, Theme.Text, 5)
		end
		local nextBonus = cycle.nextBonus
		if type(nextBonus) == "table" then
			Panel.label(card, `Bônus do dia {nextBonus.day}: {bonusText(nextBonus)}`, Panel.SMALL_SIZE, Theme.Gold, 6)
		end
	end

	local function render()
		panel.clear()
		table.clear(countdowns)
		local view = shown
		if type(view) ~= "table" then
			return
		end
		local prefix = "Recompensas automáticas ao concluir · novas missões em "
		panel.note.Text = prefix
		table.insert(countdowns, { label = panel.note :: any, endsAt = view.dayEndsAt, prefix = prefix })
		local missions = view.missions or {}
		if #missions == 0 then
			Panel.label(panel.list, "Nenhuma missão disponível hoje (catálogo insuficiente). Este dia não conta como falta.", Panel.TEXT_SIZE, Theme.Muted, 1)
		end
		for index, mission in missions do
			local card = Panel.card(panel.list, index, if mission.done then Panel.GOOD_COLOR else nil)
			Panel.label(card, `{if mission.done then "✔ " else ""}{mission.text}`, Panel.TEXT_SIZE, if mission.done then Panel.GOOD_COLOR else Theme.Text, 1)
			local progress = mission.progress
			if type(progress) == "table" and type(progress.value) == "number" and type(progress.target) == "number" and progress.target > 0 then
				local text = if progress.format == "percent"
					then `{Panel.percent(progress.value)} / {Panel.percent(progress.target)}`
					else `{math.floor(progress.value)} / {math.floor(progress.target)}`
				Panel.bar(card, progress.value / progress.target, if mission.done then Panel.GOOD_COLOR else Panel.INFO_COLOR, text, 2)
			end
			local reward = mission.reward
			if type(reward) == "table" then
				Panel.label(card, `Recompensa: {bonusText(reward)}{if mission.done then " (concedida ao concluir)" else ""}`, Panel.SMALL_SIZE, Theme.Muted, 3)
			end
		end
		cycleCard(view, #missions + 1)
	end

	local function tick()
		local now = Panel.serverNow()
		local due = false
		for _, entry in countdowns do
			local left = entry.endsAt - now
			entry.label.Text = entry.prefix .. Panel.clock(left)
			if left <= -BOUNDARY_SLACK then
				due = true
			end
		end
		if due then
			refresh()
		end
	end

	refresh = Panel.gate(MIN_GAP, function()
		if not panel.root.Visible then
			return
		end
		local answer = callbacks.get()
		if not panel.root.Visible then
			return
		end
		if type(answer) == "table" and answer.ok then
			shown = answer
			render()
			tick()
		elseif type(answer) == "table" and answer.reason == "TooFast" then
			task.delay(MIN_GAP, refresh)
		else
			shown = nil
			panel.clear()
			table.clear(countdowns)
			local reason = if type(answer) == "table" then answer.reason else nil
			panel.note.Text = if reason == "NotPersistent" then "Sessão sem salvamento: diárias desligadas aqui." else EconomyText.reason(reason)
		end
	end)

	-- A DailyUpdate from the server: the picture changed.
	function self.update()
		if panel.root.Visible then
			task.spawn(refresh)
		end
	end

	function self.isOpen(): boolean
		return panel.root.Visible
	end

	function self.open()
		if panel.root.Visible then
			return
		end
		panel.root.Visible = true
		panel.note.Text = EconomyText.reason("NotReady")
		generation += 1
		local mine = generation
		task.spawn(refresh)
		task.spawn(function()
			while panel.root.Visible and generation == mine do
				task.wait(1)
				if panel.root.Visible and generation == mine then
					tick()
				end
			end
		end)
	end

	function self.close()
		panel.root.Visible = false
		generation += 1
		panel.clear()
		table.clear(countdowns)
		shown = nil
	end

	function self.toggle()
		if panel.root.Visible then
			self.close()
		else
			self.open()
		end
	end

	panel.onClose(self.close)
	return self
end

return DailyWindow
