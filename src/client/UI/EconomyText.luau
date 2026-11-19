-- Display text of the PROVISIONAL Phase 3 interfaces: potion names and the
-- server's refusal reasons. Bonuses and prices are read from the config only to
-- be shown; the server decides everything.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Consumables = require(Config:WaitForChild("Consumables"))

local EconomyText = {}

-- What each potion type raises (contract 4.2).
EconomyText.Effects = {
	Experience = "XP de vitórias",
	Wealth = "moedas de vitórias",
	Fortune = "chance de drop (relativa)",
	Mastery = "MXP natural",
}

EconomyText.Reasons = {
	TooFast = "Calma! Tente de novo em instantes.",
	NotReady = "Carregando seus dados...",
	NotPersistent = "Sessão sem salvamento: economia desligada aqui.",
	NotAvailable = "Ainda não disponível.",
	NoItem = "Você não tem essa poção.",
	UnknownItem = "Item inválido.",
	StrongerActive = "Já há uma poção mais forte desse tipo ativa. Nada foi gasto.",
	DurationCap = "Passaria de 120 min. Nada foi gasto: use quando restarem até 90 min.",
	InsufficientCoins = "Moedas insuficientes.",
	SoldOut = "Esgotado.",
	Closed = "O mercador viajante não está aberto.",
	NotOffered = "Essa oferta não está disponível agora.",
	TooFar = "Chegue perto do mercador viajante para comprar.",
	MerchantAbsent = "O mercador viajante não apareceu neste servidor.",
	UnknownOffer = "Oferta inválida.",
	InvalidQuantity = "Quantidade inválida.",
	InvalidAction = "Pedido inválido.",
}

function EconomyText.reason(reason: any): string
	return EconomyText.Reasons[reason] or "Não foi possível agora. Tente de novo."
end

-- "Experiência Avançada (+25%)".
function EconomyText.potion(typeName: string, tier: number): string
	local def = Consumables.Types[typeName]
	local bonus = Consumables.Bonus[typeName] and Consumables.Bonus[typeName][tier]
	local name = `{if def then def.name else typeName} {Consumables.TierNames[tier] or "?"}`
	return if bonus then `{name} (+{math.round(bonus * 100)}%)` else name
end

-- Active potions from a server message: { [type] = { tier, endsAt } } in server
-- Unix time. `now` is the server time the message was built (or the synced clock).
function EconomyText.timed(boosts: any, now: number): { [string]: { tier: number, endsAt: number } }
	local timed = {}
	if type(boosts) == "table" then
		for typeName, entry in boosts do
			if Consumables.Types[typeName] and type(entry) == "table" and type(entry.tier) == "number" and type(entry.remaining) == "number" then
				timed[typeName] = { tier = entry.tier, endsAt = now + entry.remaining }
			end
		end
	end
	return timed
end

return EconomyText
