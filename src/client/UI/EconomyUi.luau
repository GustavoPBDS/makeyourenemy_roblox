-- PROVISIONAL Phase 3 interface controller: builds the potions, shop and daily
-- windows and the always-on timers, and connects them to the server (GetDaily,
-- DailyUpdate, UseConsumable, ShopAction, EconomyEvent). Holds only what the
-- server last said; every rule (prices, stock, durations, calendar, rewards,
-- progress) is the server's. A merchant's prompt (E) opens the shop.
local ProximityPromptService = game:GetService("ProximityPromptService")

local DailyWindow = require(script.Parent.DailyWindow)
local EconomyText = require(script.Parent.EconomyText)
local EconomyTimers = require(script.Parent.EconomyTimers)
local Panel = require(script.Parent.Panel)
local PotionsWindow = require(script.Parent.PotionsWindow)
local ShopWindow = require(script.Parent.ShopWindow)

local EconomyUi = {}

local DAILY_NOTICES = {
	Completed = "Missão diária concluída! Recompensa recebida.",
	DayCounted = "Dia concluído no ciclo diário!",
	CycleCompleted = "Ciclo de 7 dias completo! Reforge Crystal recebido.",
}

local function invoke(remote: RemoteFunction, ...): any
	local args = table.pack(...)
	local ok, result = pcall(function()
		return remote:InvokeServer(table.unpack(args, 1, args.n))
	end)
	return if ok then result else nil
end

-- hud: the Hud (setCoins, showToast, button hooks). Remotes: ReplicatedStorage.Remotes.
function EconomyUi.new(gui: ScreenGui, player: Player, hud: any, Remotes: Instance)
	local self = {}
	local timers = EconomyTimers.new(gui)
	local potions

	local function setBoosts(timed)
		timers.setBoosts(timed)
		potions.setBoosts(timed)
	end

	-- Any answer or push that carries the active potions or the coins.
	local function absorb(answer: any, now: number?)
		if type(answer) ~= "table" then
			return
		end
		if type(answer.coins) == "number" then
			hud.setCoins(answer.coins)
		end
		if type(answer.boosts) == "table" then
			setBoosts(EconomyText.timed(answer.boosts, if type(now) == "number" then now else Panel.serverNow()))
		end
	end

	potions = PotionsWindow.new(gui, player, {
		use = function(resourceId: string)
			return invoke(Remotes:WaitForChild("UseConsumable"), resourceId)
		end,
		onBoosts = function(answer)
			absorb(answer, nil)
		end,
		onMessage = function(text: string)
			hud.showToast(text)
		end,
	})

	local shop = ShopWindow.new(gui, {
		get = function()
			return invoke(Remotes:WaitForChild("ShopAction"), "Get")
		end,
		buy = function(offerId: string, quantity: number)
			return invoke(Remotes:WaitForChild("ShopAction"), "Buy", offerId, quantity)
		end,
		onAnswer = function(answer)
			absorb(answer, answer.now)
		end,
		onMessage = function(text: string)
			hud.showToast(text)
		end,
	})

	local daily = DailyWindow.new(gui, {
		get = function()
			return invoke(Remotes:WaitForChild("GetDaily"))
		end,
	})

	-- One economy window at a time: opening one closes the other two.
	local windows = { potions, shop, daily }
	local function show(target: any, toggle: boolean)
		local wasOpen = target.isOpen()
		for _, window in windows do
			if window ~= target and window.isOpen() then
				window.close()
			end
		end
		if wasOpen and toggle then
			target.close()
		else
			target.open()
		end
	end
	hud.onPotionsClicked = function()
		show(potions, true)
	end
	hud.onShopClicked = function()
		show(shop, true)
	end
	hud.onDailyClicked = function()
		show(daily, true)
	end

	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt)
		if type(prompt:GetAttribute("MerchantId")) == "string" then
			show(shop, false)
		end
	end)

	local economyEvent = Remotes:WaitForChild("EconomyEvent", 10) :: RemoteEvent?
	if economyEvent then
		economyEvent.OnClientEvent:Connect(function(message: any)
			if type(message) ~= "table" then
				return
			elseif message.kind == "Boosts" then
				absorb({ boosts = message.boosts }, message.now)
			elseif message.kind == "MerchantOpened" and type(message.closesAt) == "number" then
				timers.setMerchant(message.closesAt)
				hud.showToast(`O mercador viajante chegou! Vai embora em {Panel.clock(message.closesAt - Panel.serverNow())}.`, Panel.WARN_COLOR)
				shop.merchantChanged()
			elseif message.kind == "MerchantClosed" then
				timers.setMerchant(nil)
				shop.merchantChanged()
			end
		end)
	end

	local dailyUpdate = Remotes:WaitForChild("DailyUpdate", 10) :: RemoteEvent?
	if dailyUpdate then
		dailyUpdate.OnClientEvent:Connect(function(update: any)
			if type(update) ~= "table" then
				return
			end
			local notice = DAILY_NOTICES[update.kind]
			if notice then
				hud.showToast(notice, Panel.GOOD_COLOR)
			end
			daily.update()
		end)
	end

	self.potions, self.shop, self.daily, self.timers = potions, shop, daily, timers
	return self
end

return EconomyUi
