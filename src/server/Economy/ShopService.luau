--!strict
-- Merchants (permanent and traveling): SKELETON delivered by the CLI with the
-- API of contract docs/design-v2/PHASE3_CONTRACT.md section 8.5. Owner from the
-- integration of the CLI foundation on: the Desktop (stage S-A), who fills in the
-- rules of section 6 (offers and stock from Config/Shop, TimeService windows,
-- `shop` section, PlayerDataService.exchange, merchant NPC by tag).
-- Until then every request is answered NotAvailable and nothing changes.
local ShopService = {}

-- Handler of ShopAction("Get" | "Buy", offerId?, quantity?).
function ShopService.handle(_player: Player, _action: any, _offerId: any, _quantity: any): any
	return { ok = false, reason = "NotAvailable" }
end

function ShopService.start() end

return ShopService
