-- PROVISIONAL Elemental Mastery window (Phase 2; contract
-- docs/design-v2/PROMPT_DESKTOP_MASTERY_UI.md). Read only: every value comes from
-- the GetMastery remote, the server's picture of the running track. Nothing is
-- computed here beyond formatting (percentages and the bar); there is nothing to
-- accept, complete or claim, progress and proofs are automatic on the server.
--
-- Asked when opened and, while open, every REFRESH_EVERY seconds and when the
-- player's stats change (a milestone buff). Never more often than the server's
-- ReadCooldown; never while closed. To be replaced by the final interface.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Mastery = require(Config:WaitForChild("Mastery"))
local Elements = require(Config:WaitForChild("Elements"))
local ProgressionPanel = require(script.Parent.ProgressionPanel)
local Theme = require(script.Parent.Theme)

local WIDTH, HEIGHT = 600, 470
local WINDOW_ZINDEX = 10
local REFRESH_EVERY = 3 -- seconds, only while open
local MIN_GAP = Mastery.ReadCooldown + 0.05 -- never asks faster than the server allows
local TEXT_SIZE = 14
local SMALL_SIZE = 12
local BAR_HEIGHT = 14
local TEST_COLOR = Color3.fromRGB(255, 150, 40)

-- Stats whose changes may mean a new milestone buff (Player attributes "Stat<Name>").
local STAT_PREFIX = "Stat"

local STAT_NAMES = {
	Damage = "Dano",
	MaxHealth = "Vida máx.",
	Speed = "Velocidade",
	CritChance = "Chance crít.",
	CritDamage = "Dano crít.",
	HealthRegen = "Regen. vida/s",
	DamageReduction = "Redução de dano",
}

-- States of an element, each with its look.
local STATES = {
	Max = { text = "Maestria máxima", color = Theme.Gold },
	Running = { text = "Prova em andamento", color = Color3.fromRGB(110, 190, 255) },
	ProofDone = { text = "Prova concluída — aguardando XP", color = Color3.fromRGB(120, 220, 130) },
	XpReady = { text = "XP suficiente — aguardando a prova", color = Color3.fromRGB(255, 170, 70) },
	Unavailable = { text = "Prova indisponível", color = Theme.Muted },
}

local MESSAGES = {
	NotReady = "Carregando dados...",
	MasteryOff = "Maestria ainda não disponível.",
	Failed = "Não foi possível ler a Maestria.",
}

local MasteryWindow = {}

local function isNumber(value: any): boolean
	return type(value) == "number" and value == value
end

local function whole(value: number): string
	local text = tostring(math.floor(value + 0.5))
	return (string.reverse((string.gsub(string.reverse(text), "(%d%d%d)", "%1."))):gsub("^%.", ""))
end

local function percent(value: number): string
	local text = string.format("%.2f", value * 100)
	return (string.gsub(string.gsub(text, "0+$", ""), "%.$", "")) .. "%"
end

-- "+2% Dano" / "+0,25 Velocidade" for one stat modifier value.
local function statText(stat: string, kind: string, value: number): string
	local label = STAT_NAMES[stat] or stat
	local fraction = kind == "percent" or (ProgressionPanel.STAT_LABELS[stat] and ProgressionPanel.STAT_LABELS[stat][2])
	local amount = if fraction then percent(value) else (string.gsub(string.format("%.2f", value), "%.?0+$", ""))
	return `+{amount} {label}`
end

-- Text of a reason the server gave for an unavailable proof.
local function reasonText(reason: any): string
	if type(reason) ~= "string" then
		return "Indisponível"
	elseif reason == "NotDefined" then
		return "Prova ainda não definida"
	end
	local kind, name = string.match(reason, "^(%a+):(.+)$")
	if kind == "Content" then
		return `Exige conteúdo ainda não lançado ({name})`
	elseif kind == "Capability" or kind == "Event" then
		return `Exige mecânica ainda não existente ({name})`
	end
	return reason
end

-- The state of one element, read from the server's fields only.
local function stateOf(view: any, maxLevel: number): string
	local open = view.open
	if view.level >= maxLevel then
		return "Max"
	elseif type(open) ~= "table" then
		return "ProofDone"
	elseif open.available == false then
		return "Unavailable"
	elseif view.level == open.milestone - 1 and view.need > 0 and view.xp >= view.need then
		return "XpReady"
	end
	return "Running"
end

-- `value`/`target` of one objective in the unit the server names (`format`):
-- "percent" (normalised damage) or "count"; never guessed from the numbers.
local function progressText(entry: any): string
	local value, target = entry.value, entry.target
	if not isNumber(value) or not isNumber(target) then
		return "-"
	elseif entry.format == "percent" then
		return `{percent(math.min(value, target))} / {percent(target)}`
	end
	return `{whole(math.min(value, target))} / {whole(target)}`
end

local function label(parent: Instance, text: string, size: number, color: Color3?, order: number): TextLabel
	local item = Instance.new("TextLabel")
	item.BackgroundTransparency = 1
	item.Font = Theme.Font
	item.TextSize = size
	item.TextColor3 = color or Theme.Text
	item.TextXAlignment = Enum.TextXAlignment.Left
	item.TextYAlignment = Enum.TextYAlignment.Top
	item.TextWrapped = true
	item.RichText = false
	item.Text = text
	item.AutomaticSize = Enum.AutomaticSize.Y
	item.Size = UDim2.new(1, 0, 0, size + 2)
	item.LayoutOrder = order
	item.Parent = parent
	return item
end

local function bar(parent: Instance, fill: number, color: Color3, text: string, order: number)
	local track = Instance.new("Frame")
	track.Name = "Bar"
	track.Size = UDim2.new(1, 0, 0, BAR_HEIGHT)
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
	caption.TextSize = SMALL_SIZE - 1
	caption.TextColor3 = Theme.Text
	caption.Text = text
	caption.ZIndex = 2
	caption.Parent = track
	Theme.stroke(caption, Theme.Background, 1).ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
end

-- One element card. `view` = GetMastery's elements[element].
local function card(parent: Instance, element: string, view: any, mastery: any, order: number)
	local color = Elements[element] or Theme.Text
	local maxLevel = if isNumber(mastery.maxLevel) then mastery.maxLevel else Mastery.MaxLevel
	local step = if isNumber(mastery.step) then mastery.step else Mastery.Step
	local state = stateOf(view, maxLevel)
	local look = STATES[state]

	local frame = Instance.new("Frame")
	frame.Name = element
	frame.BackgroundColor3 = Theme.Card
	frame.Size = UDim2.new(1, 0, 0, 0)
	frame.AutomaticSize = Enum.AutomaticSize.Y
	frame.LayoutOrder = order
	frame.Parent = parent
	Theme.corner(frame, 10)
	Theme.padding(frame, 10)
	Theme.stroke(frame, look.color, if state == "Running" then 1 else 2)
	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, 4)
	list.Parent = frame

	local icon = Theme.ElementIcons[element] or ""
	label(frame, `{icon} {element}  ·  Nível {view.level}/{maxLevel}  ·  {view.stage or "-"}`, TEXT_SIZE + 2, color, 1)
	local status = label(frame, look.text, TEXT_SIZE, look.color, 2)
	status.Name = "State"

	-- Mastery XP of the current level (need = 0 at the top).
	if view.need > 0 then
		bar(frame, view.xp / view.need, color, `{whole(view.xp)} / {whole(view.need)} MXP`, 3)
	else
		bar(frame, 1, Theme.Gold, "MXP máxima", 3)
	end
	local atLimit = type(view.open) == "table" and view.level == view.open.milestone - 1 -- the open proof blocks the next level
	if isNumber(view.reserve) and (view.reserve > 0 or atLimit) and isNumber(view.reserveCap) and view.reserveCap > 0 then
		local full = view.reserve >= view.reserveCap
		label(frame, `Reserva: {whole(view.reserve)} / {whole(view.reserveCap)} MXP{if full then " (reserva cheia: o excedente é descartado)" else ""}`, SMALL_SIZE, if full then TEST_COLOR else Theme.Muted, 4)
	end

	-- Permanent buff (server's numbers) and the next one.
	local buff = view.buff
	if type(buff) == "table" and isNumber(buff.perMilestone) and isNumber(buff.total) then
		label(frame, `Buff permanente: {statText(buff.stat, buff.kind, buff.total)} ({statText(buff.stat, buff.kind, buff.perMilestone)} por marco)`, SMALL_SIZE, Theme.Text, 5)
		if state == "Max" then
			label(frame, "Próximo buff: todos obtidos", SMALL_SIZE, Theme.Muted, 6)
		else
			local nextLevel = ((view.milestones or 0) + 1) * step
			label(frame, `Próximo buff: {statText(buff.stat, buff.kind, buff.perMilestone)} no nível {nextLevel}`, SMALL_SIZE, Theme.Muted, 6)
		end
	end

	-- Proof of mastery.
	local open = view.open
	if state == "Max" then
		label(frame, "Todas as provas de domínio concluídas.", SMALL_SIZE, Theme.Gold, 7)
	elseif type(open) ~= "table" then
		label(frame, `Prova do marco {view.gate} concluída. A próxima abre com mais XP.`, SMALL_SIZE, Theme.Muted, 7)
	else
		local title = if type(open.name) == "string" then `Prova do marco {open.milestone}: {open.name}` else `Prova do marco {open.milestone}`
		label(frame, title, TEXT_SIZE, Theme.Text, 7)
		if type(open.description) == "string" and open.description ~= "" then
			label(frame, open.description, SMALL_SIZE, Theme.Muted, 8)
		end
		if open.available == false then
			label(frame, `Motivo: {reasonText(open.reason)}`, SMALL_SIZE, STATES.Unavailable.color, 9)
		end
		local order = 10
		if type(open.progress) == "table" then
			local ids = {}
			for id in open.progress do
				table.insert(ids, id)
			end
			table.sort(ids)
			for _, id in ids do
				label(frame, `• {id}: {progressText(open.progress[id])}`, SMALL_SIZE, Theme.Text, order)
				order += 1
			end
		end
		if type(open.requirements) == "table" then
			for _, requirement in open.requirements do
				if type(requirement) == "table" then
					local mark = if requirement.met then "✔" else "✖"
					label(frame, `{mark} {requirement.text}`, SMALL_SIZE, if requirement.met then Theme.Text else Theme.Muted, order)
					order += 1
				end
			end
		end
	end
end

-- callbacks.request() -> the GetMastery answer (or nil when the call failed).
function MasteryWindow.new(gui: ScreenGui, player: Player, callbacks)
	local self = {}
	local connections: { RBXScriptConnection } = {}
	local generation = 0 -- bumps on every open and close: stale loops stop
	local busy, again, lastAsk = false, false, -math.huge
	local shown: any = nil -- last picture shown (kept on TooFast)

	local root = Instance.new("Frame")
	root.Name = "MasteryWindow"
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

	local title = Theme.text(root, { Text = "Maestria Elemental", Position = UDim2.fromOffset(16, 10), Size = UDim2.new(1, -150, 0, 26), Font = Theme.TitleFont, MaxSize = 22, XAlign = Enum.TextXAlignment.Left })
	title.Name = "Title"

	-- The DevMode track: synthetic progress must never look official.
	local testBadge = Instance.new("TextLabel")
	testBadge.Name = "TestBadge"
	testBadge.Position = UDim2.fromOffset(16, 40)
	testBadge.Size = UDim2.new(1, -32, 0, 22)
	testBadge.BackgroundColor3 = TEST_COLOR
	testBadge.Font = Theme.TitleFont
	testBadge.TextSize = 13
	testBadge.TextColor3 = Theme.Background
	testBadge.Text = "TESTE (DevMode): trilha de teste, progresso não oficial"
	testBadge.Visible = false
	testBadge.Parent = root
	Theme.corner(testBadge, 6)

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

	local note = Theme.text(root, { Position = UDim2.fromOffset(16, 66), Size = UDim2.new(1, -32, 0, 18), Color = Theme.Muted, MaxSize = 13, XAlign = Enum.TextXAlignment.Left })
	note.Name = "Note"

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "Elements"
	scroll.Position = UDim2.fromOffset(12, 88)
	scroll.Size = UDim2.new(1, -24, 1, -100)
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

	local function clearCards()
		for _, child in scroll:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
	end

	local function render()
		clearCards()
		local mastery = shown
		testBadge.Visible = type(mastery) == "table" and mastery.track == "test"
		if type(mastery) ~= "table" or type(mastery.elements) ~= "table" then
			return
		end
		note.Text = if mastery.track == "test" then "Provas e buffs de teste. Nada aqui vale para a trilha oficial." else "Progresso automático: não há missão para aceitar nem buff para resgatar."
		for index, element in Mastery.Elements do -- the six, in order, with or without skills
			local view = mastery.elements[element]
			if type(view) == "table" and isNumber(view.level) and isNumber(view.xp) and isNumber(view.need) then
				card(scroll, element, view, mastery, index)
			end
		end
	end

	-- One question at a time, never closer than MIN_GAP; a request made meanwhile
	-- runs once afterwards. Only while open.
	local function refresh()
		if not root.Visible then
			return
		end
		if busy then
			again = true
			return
		end
		local wait = lastAsk + MIN_GAP - os.clock()
		if wait > 0 then
			again = true
			busy = true
			task.delay(wait, function()
				busy = false
				if again then
					again = false
					refresh()
				end
			end)
			return
		end
		busy, again = true, false
		lastAsk = os.clock()
		local answer = callbacks.request()
		busy = false
		if not root.Visible then
			return
		end
		if type(answer) ~= "table" then
			note.Text = MESSAGES.Failed
		elseif answer.ok and type(answer.mastery) == "table" then
			shown = answer.mastery
			render()
		elseif answer.reason == "TooFast" then
			again = true -- keep the last picture and ask again after the gap
		else
			shown = nil
			clearCards()
			testBadge.Visible = false
			note.Text = MESSAGES[answer.reason] or MESSAGES.Failed
		end
		if again then
			again = false
			refresh()
		end
	end

	local function disconnectAll()
		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)
	end

	function self.isOpen(): boolean
		return root.Visible
	end

	function self.open()
		if root.Visible then
			return
		end
		root.Visible = true
		generation += 1
		local mine = generation
		note.Text = MESSAGES.NotReady
		-- A milestone buff changes the player's stats: ask again.
		table.insert(connections, player.AttributeChanged:Connect(function(name)
			if string.sub(name, 1, #STAT_PREFIX) == STAT_PREFIX then
				task.spawn(refresh)
			end
		end))
		task.spawn(function()
			while root.Visible and generation == mine do
				refresh()
				task.wait(REFRESH_EVERY)
			end
		end)
	end

	function self.close()
		root.Visible = false
		generation += 1
		disconnectAll()
		clearCards()
		shown = nil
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

return MasteryWindow
