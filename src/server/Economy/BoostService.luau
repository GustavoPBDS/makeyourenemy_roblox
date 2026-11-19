--!strict
-- Consumables (potions): SKELETON delivered by the CLI with the API of contract
-- docs/design-v2/PHASE3_CONTRACT.md section 8.5. Owner from the integration of
-- the CLI foundation on: the Desktop (stage B-A), who fills in the rules of
-- section 5 (activation, extension, conversion by value, 120 min cap, time only
-- while online, `boosts` section, GainModifiers source "Potion", EconomyEvent).
-- Until then every request is answered NotAvailable and nothing changes.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BoostService = {}

-- Server -> client pushes of the economy (kind = "Boosts" | "MerchantOpened" | "MerchantClosed").
local economyEvent: RemoteEvent? = nil

-- Handler of UseConsumable(resourceId) -> { ok, reason?, boosts }.
function BoostService.use(_player: Player, _resourceId: any): any
	return { ok = false, reason = "NotAvailable", boosts = {} }
end

-- Active potions of a player: { [kind] = { tier, remaining } }.
function BoostService.get(_player: Player): { [string]: any }
	return {}
end

function BoostService.start()
	economyEvent = ReplicatedStorage:WaitForChild("Remotes"):FindFirstChild("EconomyEvent") :: RemoteEvent?
	local _ = economyEvent
end

return BoostService
