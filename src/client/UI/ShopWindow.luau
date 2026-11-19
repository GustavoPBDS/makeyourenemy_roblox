-- PROVISIONAL shop window (Phase 3, contract sections 5.4 and 6): the permanent
-- merchant's offers with the daily stock left, and the traveling merchant's
-- offers while it is open (or the time until its next visit). Prices, stock,
-- windows and times are exactly what ShopAction("Get") answered; purchases go
-- through ShopAction("Buy") and the server decides. Countdowns use only the
-- limits the server sent. Opened by the HUD button or a merchant's prompt.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local GameConfig = require(Config:WaitForChild("GameConfig"))
local EconomyText = require(script.Parent.EconomyText)
local Panel = require(script.Parent.Panel)
local Theme = require(script.Parent.Theme)

local WIDTH, HEIGHT = 560, 480
local MIN_GAP = GameConfig.Economy.ShopCooldown + 0.05
local BULK = 5 -- second button on unlimited offers
local BOUNDARY_SLACK = 2 -- seconds after a limit before asking again (the server checks every second)

local ShopWindow = {}

-- callbacks.get() / callbacks.buy(offerId, quantity) -> ShopAction answers (nil on
-- failure); callbacks.onAnswer(answer) for coins and boosts; callbacks.onMessage(text).
function ShopWindow.new(gui: ScreenGui, callbacks)
	local self = {}
	local panel = Panel.window(gui, { name = "ShopWindow", title = "Loja", badge = "PROVISÓRIO: preços e mercadores de teste (valores podem mudar)", width = WIDTH, height = HEIGHT })
	local shown: any = nil
	local countdowns: { { label: TextLabel, endsAt: number, prefix: string } } = {}
	local generation = 0
	local buying = false
	local refresh: () -> ()

	local function offerRow(parent: Instance, offer: any, order: number, canBuy: boolean)
		local stock = if type(offer.limit) == "number" then `  ·  restam {offer.left}/{offer.limit}` else "  ·  sem limite"
		local text = `{EconomyText.potion(offer.type, offer.tier)}  ·  {Theme.CoinIcon} {offer.price}{stock}`
		local soldOut = type(offer.left) == "number" and offer.left <= 0
		local unlimited = offer.limit == nil
		local row = Panel.row(parent, text, if soldOut then Theme.Muted else Theme.Text, order, if unlimited then 128 else 70)
		row.Name = offer.id
		local function buy(quantity: number)
			if buying then
				return
			end
			buying = true
			local answer = callbacks.buy(offer.id, quantity)
			buying = false
			if type(answer) == "table" then
				callbacks.onAnswer(answer)
				callbacks.onMessage(if answer.ok then `Comprado: {quantity}× {EconomyText.potion(offer.type, offer.tier)}` else EconomyText.reason(answer.reason))
			else
				callbacks.onMessage(EconomyText.reason(nil))
			end
			task.delay(MIN_GAP, refresh) -- Get and Buy share the server's rate limit
		end
		local enabled = canBuy and not soldOut
		Panel.button(row, if soldOut then "Esgotado" else "Comprar", 70, enabled, function()
			buy(1)
		end)
		if unlimited then
			Panel.button(row, `×{BULK}`, 54, enabled, function()
				buy(BULK)
			end)
		end
	end

	local function countdown(parent: Instance, prefix: string, endsAt: number, color: Color3, order: number)
		local line = Panel.label(parent, prefix, Panel.SMALL_SIZE, color, order)
		table.insert(countdowns, { label = line, endsAt = endsAt, prefix = prefix })
	end

	local function render()
		panel.clear()
		table.clear(countdowns)
		local view = shown
		if type(view) ~= "table" then
			return
		end
		local canBuy = view.persistent == true
		panel.note.Text = if canBuy
			then `Suas moedas: {Theme.CoinIcon} {view.coins}`
			else `Suas moedas: {Theme.CoinIcon} {view.coins}  ·  Sessão sem salvamento: compras desligadas`

		local permanent = Panel.card(panel.list, 1, nil)
		Panel.label(permanent, "Mercador permanente (HUB)", Panel.TEXT_SIZE, Theme.Text, 1)
		if type(view.daily) == "table" and type(view.daily.endsAt) == "number" then
			countdown(permanent, "Estoque diário das avançadas renova em ", view.daily.endsAt, Theme.Muted, 2)
		end
		for index, offer in view.permanent or {} do
			offerRow(permanent, offer, 2 + index, canBuy)
		end

		local traveling = view.traveling
		local visiting = Panel.card(panel.list, 2, if type(traveling) == "table" and traveling.active then Panel.WARN_COLOR else nil)
		Panel.label(visiting, "Mercador viajante", Panel.TEXT_SIZE, Theme.Text, 1)
		if type(traveling) ~= "table" then
			return
		end
		if traveling.active then
			countdown(visiting, "Aberto agora · vai embora em ", traveling.closesAt, Panel.WARN_COLOR, 2)
			if traveling.present then
				Panel.label(visiting, "Está em algum ponto do mapa: compre perto dele (uma unidade de cada oferta).", Panel.SMALL_SIZE, Theme.Muted, 3)
			else
				Panel.label(visiting, "Não apareceu neste servidor.", Panel.SMALL_SIZE, Theme.Muted, 3)
			end
			for index, offer in traveling.offers or {} do
				offerRow(visiting, offer, 3 + index, canBuy and traveling.present == true)
			end
		else
			countdown(visiting, "Próxima visita em ", traveling.nextOpensAt or traveling.opensAt, Theme.Muted, 2)
		end
	end

	local function tick()
		local now = Panel.serverNow()
		local due = false
		for _, entry in countdowns do
			local left = entry.endsAt - now
			entry.label.Text = entry.prefix .. Panel.clock(left)
			if left <= -BOUNDARY_SLACK then
				due = true -- a period ended: the server's answer changed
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
			callbacks.onAnswer(answer)
			render()
			tick()
		elseif type(answer) == "table" and answer.reason == "TooFast" then
			task.delay(MIN_GAP, refresh)
		else
			shown = nil
			panel.clear()
			table.clear(countdowns)
			panel.note.Text = EconomyText.reason(if type(answer) == "table" then answer.reason else nil)
		end
	end)

	-- The traveling merchant opened or closed: ask again if open.
	function self.merchantChanged()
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

return ShopWindow
