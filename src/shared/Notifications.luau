--!strict
-- Pending-reward counters for the interface: how many things are waiting to be
-- claimed behind each HUD button. Pure (no Roblox services), so it is tested.
--
-- Nothing here is saved or remembered: a count is always DERIVED by its owner
-- from the real state it already has (quest views, inventory...) and pushed
-- with `set` whenever that state changes. Opening a window never clears one;
-- only the reward ceasing to be claimable does.
--
--   channel  the interface the count belongs to (a HUD button)
--   source   who is counting inside that channel; a channel shows the sum of
--            its sources, so two systems can share one button without knowing
--            about each other
--
-- To connect a future system: see docs/ARCHITECTURE.md section 13.
local Notifications = {}

-- Channels known so far and planned. Only Skills has a source today.
Notifications.Channels = {
	Skills = "Skills",
	Inventory = "Inventory",
	DailyRewards = "DailyRewards",
	WeeklyContracts = "WeeklyContracts",
	Achievements = "Achievements",
	Relics = "Relics",
	ElementalMastery = "ElementalMastery",
	Awakening = "Awakening",
	Events = "Events",
}

export type Store = {
	set: (channel: string, source: string, count: number) -> (),
	get: (channel: string) -> number,
	onChanged: (callback: (channel: string, total: number) -> ()) -> (),
}

function Notifications.new(): Store
	local sources: { [string]: { [string]: number } } = {}
	local listeners: { (channel: string, total: number) -> () } = {}

	local function total(channel: string): number
		local sum = 0
		for _, count in sources[channel] or {} do
			sum += count
		end
		return sum
	end

	local store = {}

	-- Replaces what `source` counts in `channel`. Anything that is not a whole
	-- number >= 1 counts as nothing. Listeners hear only real changes of the total.
	function store.set(channel: string, source: string, count: number)
		assert(Notifications.Channels[channel], `unknown notification channel: {tostring(channel)}`)
		local clean = if type(count) == "number" and count == count and count >= 1 and count ~= math.huge then math.floor(count) else 0
		local before = total(channel)
		sources[channel] = sources[channel] or {}
		sources[channel][source] = if clean > 0 then clean else nil
		local after = total(channel)
		if after ~= before then
			for _, callback in listeners do
				callback(channel, after)
			end
		end
	end

	function store.get(channel: string): number
		return total(channel)
	end

	function store.onChanged(callback: (channel: string, total: number) -> ())
		table.insert(listeners, callback)
	end

	return store
end

return Notifications
