-- PROVISIONAL potions window (Phase 3, contract section 5): the twelve potions
-- the player holds (Player attributes Resource_<id>, mirrored by the server),
-- the active one of each type with its countdown, and a Use button. Using goes
-- through UseConsumable; the server applies every rule (extension, conversion,
-- refusals) and answers with the active potions. No rule is computed here.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Consumables = require(Config:WaitForChild("Consumables"))
local EconomyText = require(script.Parent.EconomyText)
local Panel = require(script.Parent.Panel)
local Theme = require(script.Parent.Theme)

local WIDTH, HEIGHT = 520, 470
local RESOURCE_PREFIX = "Resource_"

local PotionsWindow = {}

-- callbacks.use(resourceId) -> UseConsumable answer (nil on failure);
-- callbacks.onBoosts(answer) with { boosts }; callbacks.onMessage(text).
function PotionsWindow.new(gui: ScreenGui, player: Player, callbacks)
	local self = {}
	local panel = Panel.window(gui, { name = "PotionsWindow", title = "Poções", width = WIDTH, height = HEIGHT })
	panel.note.Text = "Cada dose: 30 min de jogo online (o tempo para quando você sai). Máximo de 120 min por tipo."
	local boosts: { [string]: { tier: number, endsAt: number } } = {}
	local countdowns: { { label: TextLabel, endsAt: number, prefix: string } } = {}
	local connections: { RBXScriptConnection } = {}
	local generation = 0
	local using = false

	local function render()
		panel.clear()
		table.clear(countdowns)
		for order, typeName in Consumables.TypeOrder do
			local active = boosts[typeName]
			local card = Panel.card(panel.list, order, if active then Panel.GOOD_COLOR else nil)
			Panel.label(card, `{Consumables.Types[typeName].name}: +{EconomyText.Effects[typeName]}`, Panel.TEXT_SIZE, Theme.Text, 1)
			if active then
				local prefix = `Ativa: {EconomyText.potion(typeName, active.tier)} · resta `
				local line = Panel.label(card, prefix, Panel.SMALL_SIZE, Panel.GOOD_COLOR, 2)
				table.insert(countdowns, { label = line, endsAt = active.endsAt, prefix = prefix })
			else
				Panel.label(card, "Nenhuma ativa", Panel.SMALL_SIZE, Theme.Muted, 2)
			end
			for tier, tierName in Consumables.Tiers do
				local resourceId = typeName .. tierName
				local count = player:GetAttribute(RESOURCE_PREFIX .. resourceId)
				local owned = if type(count) == "number" then count else 0
				local row = Panel.row(card, `{EconomyText.potion(typeName, tier)}  ×{owned}`, if owned > 0 then Theme.Text else Theme.Muted, 2 + tier, 70)
				row.Name = resourceId
				Panel.button(row, "Usar", 70, owned > 0 and not using, function()
					if using then
						return
					end
					using = true
					render()
					local answer = callbacks.use(resourceId)
					using = false
					if type(answer) == "table" then
						callbacks.onBoosts(answer)
						callbacks.onMessage(if answer.ok then `{EconomyText.potion(typeName, tier)} ativada!` else EconomyText.reason(answer.reason))
					else
						callbacks.onMessage(EconomyText.reason(nil))
					end
					if panel.root.Visible then
						render()
					end
				end)
			end
		end
		Panel.label(panel.list, "Mesma poção: soma 30 min. Mais forte: substitui, convertendo o tempo restante pelo valor. Mais fraca com uma mais forte ativa: recusada, sem gastar.", Panel.SMALL_SIZE, Theme.Muted, 99)
	end

	local function tick()
		local now = Panel.serverNow()
		for _, countdown in countdowns do
			countdown.label.Text = countdown.prefix .. Panel.clock(countdown.endsAt - now)
		end
	end

	-- Active potions as the server last said ({ [type] = { tier, endsAt } }).
	function self.setBoosts(timed)
		boosts = timed
		if panel.root.Visible and not using then
			render()
			tick()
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
		generation += 1
		local mine = generation
		render()
		table.insert(connections, player.AttributeChanged:Connect(function(name)
			if string.sub(name, 1, #RESOURCE_PREFIX) == RESOURCE_PREFIX and not using then
				render()
				tick()
			end
		end))
		task.spawn(function()
			while panel.root.Visible and generation == mine do
				tick()
				task.wait(1)
			end
		end)
	end

	function self.close()
		panel.root.Visible = false
		generation += 1
		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)
		panel.clear()
		table.clear(countdowns)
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

return PotionsWindow
