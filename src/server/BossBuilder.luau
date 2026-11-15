-- Validates a boss recipe (family + power items) and builds its configuration.
-- Pure data: no instances are created here. Ownership is checked by the caller.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Shared.Config
local GameConfig = require(Config.GameConfig)
local Items = require(Config.Items)
local BodyFamilies = require(Config.BodyFamilies)

export type BossConfig = {
	familyId: string,
	itemIds: { string },
	element: string,
	maxHealth: number,
	damage: number,
	speed: number,
	abilityIds: { string },
}

local BossBuilder = {}

-- Returns (config, nil) or (nil, reasonCode).
function BossBuilder.buildConfig(familyId: any, itemIds: any): (BossConfig?, string?)
	local family = if type(familyId) == "string" then BodyFamilies[familyId] else nil
	if not family then
		return nil, "InvalidFamily"
	end
	if not family.unlocked then
		return nil, "FamilyLocked"
	end
	if type(itemIds) ~= "table" then
		return nil, "InvalidItems"
	end

	local rules = GameConfig.Boss
	local count = #itemIds
	if count < rules.MinItems or count > rules.MaxItems then
		return nil, "InvalidItemCount"
	end

	local health, damage, speed = rules.BaseHealth, rules.BaseDamage, rules.BaseSpeed
	local seen: { [string]: boolean } = {}
	local elementCount: { [string]: number } = {}
	local cleanIds, abilityIds = {}, {}
	local element, best = "", 0

	for index = 1, count do
		local itemId = itemIds[index]
		local item = if type(itemId) == "string" then Items[itemId] else nil
		if not item then
			return nil, "UnknownItem"
		end
		if seen[itemId] then
			return nil, "DuplicateItem"
		end
		seen[itemId] = true

		health += item.health
		damage += item.damage
		speed += item.speed
		table.insert(cleanIds, itemId)
		table.insert(abilityIds, item.abilityId)

		local n = (elementCount[item.element] or 0) + 1
		elementCount[item.element] = n
		if n > best then -- ties keep the earliest item's element
			element, best = item.element, n
		end
	end

	return {
		familyId = familyId,
		itemIds = cleanIds,
		element = element,
		maxHealth = math.floor(health * family.healthMult),
		damage = math.floor(damage * family.damageMult),
		speed = math.max(1, math.floor(speed * family.speedMult)),
		abilityIds = abilityIds,
	}, nil
end

return BossBuilder
